IMPLEMENTATION MODULE FIFOBuffers;
(*
Copyright (c) Delta Software, 1988-1995. All rights reserved.
System:     PASS PLUS Digitization and data storage
Last Edit:  January 5, 1995 5:52 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Keeps a FIFO list of buffers of a specified size
  Buffers may be stored in virtual or EMS memory, so can only be
  accessed when requested.
  A given buffer is initially free and empty. Then it is filled,
  and is not free. Then it is Freed, but until it is actually taken to
  be refilled, the data in it can still be accessed.
  Access to a given list is not re-entrant; strictly synchronous.
  Access to the list to fill a buffer or to free it is strictly 
   circular sequential. Access to read the data is random access, by
   buffer sequence number (first buffer filled has sequence 1.)
  Switch:
    /FIFOSTATS to track FIFO stats (if DiagLog open, as it is in PassDigi.)

Revision History:
  May 5, 1988 - first draft, conventional mem only.
  August 25, 1989 - replace Storage with VStorage.
    Fix serious memory leak; buffer dealloc size was not byteSize.
    Use VStorage memory handles, so EMS will be used for bufs if available.
    Remove unnecesary VAR from params of type BufList.
    Add NumBufsInList.
  November 14, 1989 - using module DiagLog, track useful length of
    buffer list (relative location of buffer got by SeqNo.)
    Improve DisposeList to Unlock buffer if need be.
  November 30, 1989 - eliminate div by zero in diagnostic code
  November 5, 1990 - convert to array, not list implementation.
  March 14, 1991 - referenced name changed: DiagLog.LongInt to .Long.
  May 3, 1991 - add proc DontMakeBufferFreeYet.
  August 18, 1994 - only track FIFO depth stats if /FIFOSTATS is on.
  January 1-5, 1995 - to support large numbers of fifo bufs, change to
    a 2-level array of buffer headers, instead of just one.
    Add qualifiers BLH and BHD to record definitions, for shorthand use.
    Add proc Reset.
  January 5, 1995 - consolidate buffer header to have checkVal
    instead of seqno and free. (2 bytes instead of 5, times possibly
    50 thousand buffer heads)

    **** NOTE: (1/95) Should comment out checkVal in a few months
*)
IMPORT SYSTEM;
IMPORT VStorage;
IMPORT DiagLog, OsInterface, OvlTermProc;

CONST
  (* product of these two must be less than MaxCard.
    There is no point in the product, times buffer header size, being
    more than dos avail memory, i.e. than about 200 KB.
    I.e. the product of these two can be about 60K.
  *)
  MaxLevel1 = 400;           (* implies 1.6 KB buf list header *)
  MaxLevel2 = 150;           (* implies 900 byte buf head arrays. *)

  FreeBit = 15;              (* in BHD.bits. *)
  Free = TRUE;

TYPE
  (*$A-*)
  BufferHeader =
    (* in array implementation, this is an array entry. *)
    RECORD BHD : RECORD
      mHan     : VStorage.MemHandle;  (* normally unchanging: *)
      checkVal : BITSET;              (* contains freebit, & low15(seqno) *)
    END; END; (* record  *)

  BufHeadArray    = ARRAY [0..MaxLevel2] OF BufferHeader;
  BufHeadArrayPtr = POINTER TO BufHeadArray;
  BufHeadPtr      = POINTER TO BufferHeader;
  BufferIndex     = CARDINAL;
  BufferCoord =
    RECORD
      BHP : BufHeadPtr;      (* points to buffer header (array element) *)
      INX : BufferIndex;     (* index (0+) in virtual circular buf list  *)
      IX1 : CARDINAL;        (* index in top level array of pointers. *)
      IX2 : CARDINAL;        (* index in array of buffer headers (level 2) *)
    END;

  StatusEnum = (StatusIdle, StatusFilling, StatusFreeing, StatusUsing);

  BufListHeader = 
    RECORD BLH: RECORD       (* shorthand *)
      byteSize : CARDINAL;             (* size of each buffer. never changes *)
      nBuffers : BufferIndex;          (* normally doesn't change *)
      nFreeBufs: BufferIndex;          (* always changing: *)
      lastSeq  : BufSeqNum;            (* seq of most recently filled buf *)
      firstSeq : BufSeqNum;            (* seq of oldest buf still available *)
      status   : StatusEnum;           (* keeps track of prev operation. *)
      wrapping : BOOLEAN;              (* new bufs are overwriting old *)
      lastFilled : BufferCoord;        (* corresponds to lastSeq *)
      nextToFree : BufferCoord;        (* filled, not yet freed *)
      bufUsing   : BufferCoord;        (* locked buffer *)
      nArrays    : CARDINAL;           (* n buf head arrays allocated so far *)
      bufHeadAPA : ARRAY [0..MaxLevel1] OF BufHeadArrayPtr;
    END; END;
    (* Note that lastFilled+1 is next free buf and is oldest good data. *)
    (* Also that the oldest good data has seqno: lastSeq-nBuffers+1 *)
  BufList = POINTER TO BufListHeader;

  (*$A=*)

CONST
  HeadArrSize = SYSTEM.SIZE( BufHeadArray);
  Seq0 = VAL(BufSeqNum, 0);
  MemErrStr = "FIFO bufs";

VAR
  trackFIFO : BOOLEAN;
  listDepth, trackDepthMax : CARDINAL;
  trackDepthSum, trackDepthCount : LONGINT;


(* The following procs manipulate checkVal; they are only for checking
  program logic/integrity, and do not hold necessary user data.
  They replace the more natural previous operations which used a full
  seqno (LONGINT) and free (BOOLEAN) but thereby used too much memory
  (now that we are supporting large numbers of FIFO buffers.)
*)

PROCEDURE MakeCheckVal( seqno : BufSeqNum; isFree : BOOLEAN) : BITSET;
  VAR
    mixed :
      RECORD
        CASE CARDINAL OF
          1 : long   : LONGINT; |
          2 : lo, hi : BITSET;
        END;
      END;
BEGIN 
  mixed.long := seqno;
  IF isFree THEN
    INCL( mixed.lo, FreeBit);
  ELSE
    EXCL( mixed.lo, FreeBit);
  END;
  RETURN mixed.lo;
END MakeCheckVal;


PROCEDURE IsFree( checkVal : BITSET) : BOOLEAN;
BEGIN
  RETURN FreeBit IN checkVal;
END IsFree;


PROCEDURE SetFree( VAR checkVal : BITSET);
BEGIN
  INCL( checkVal, FreeBit);
END SetFree;


PROCEDURE CalcBufferCoords
          ( VAR bufs : BufList;        (* in *)
                  nn : BufferIndex;    (* in *)
            VAR coord : BufferCoord    (* out *)
          );
  (* Given coord.INX, calculate the other parts of the coordinates *)
BEGIN
  coord.INX := nn;
  coord.IX1 := nn DIV (MaxLevel2 + 1);
  IF coord.IX1 > MaxLevel1 THEN HALT END;
  coord.IX2 := nn MOD (MaxLevel2 + 1);
  (* Disable range/address checks here for when array is not yet init'd: *)
  (*$T-*)(*$R-*)
  coord.BHP := SYSTEM.ADR(bufs^.BLH.bufHeadAPA[coord.IX1]^[coord.IX2]);
  (*$T=*)(*$R=*)
END CalcBufferCoords;


PROCEDURE IncBufferCoord( VAR bufs : BufList; VAR coord : BufferCoord);
BEGIN
  INC(coord.INX);
  IF coord.INX = bufs^.BLH.nBuffers THEN
    coord.INX := 0;
  END;
  CalcBufferCoords( bufs, coord.INX, coord);
END IncBufferCoord;


PROCEDURE InitList( VAR bufs : BufList; bufsize : CARDINAL);
  (* define a new list of buffers. All buffers in the list are same size. *)
  (* Starts list with one buffer; more can be added with AddBufsToList. *)
  VAR
    i : CARDINAL;
BEGIN 
  trackFIFO := OsInterface.CheckCommandLine( "/FIFOSTATS" );
  OvlTermProc.AllocateAuto( bufs, SYSTEM.SIZE(bufs^), MemErrStr);
  WITH bufs^ DO              (* shorthand BLH *)
    BLH.byteSize  := bufsize;
    BLH.nBuffers  := 1;
    BLH.nFreeBufs := 1;
    BLH.lastSeq   := Seq0;
    BLH.firstSeq  := Seq0;
    BLH.status    := StatusIdle;
    BLH.wrapping  := FALSE;
    FOR i := 1 TO MaxLevel1 DO
      BLH.bufHeadAPA[i] := NIL;
    END;
    OvlTermProc.AllocateAuto( BLH.bufHeadAPA[0], HeadArrSize, MemErrStr);
    BLH.nArrays   := 1;
    WITH BLH.bufHeadAPA[0]^[0] DO      (* shorthand BHD *)
      OvlTermProc.AllocateAutoHandle( BHD.mHan, BLH.byteSize, MemErrStr);
      BHD.checkVal := MakeCheckVal( Seq0, Free);
    END;
    CalcBufferCoords( bufs, 0, BLH.lastFilled);
    CalcBufferCoords( bufs, 0, BLH.nextToFree);
  END; (* with bufs^ *)
END InitList; 


PROCEDURE DisposeList( VAR bufs : BufList);
  (* Dispose of all storage associated with this list.
    NOTE that bufs^, and first bufHeadArray, and first buffer, are all
    allocd through AllocAuto, not VStorage.
  *)
  VAR
    n : BufferIndex;
    coords : BufferCoord;
    iArray : CARDINAL;
BEGIN 
  (* First, be sure that no buffer is locked into EMS. 
    After the following case stmt, status will always be StatusIdle.
  *)
  CASE bufs^.BLH.status OF
      StatusFilling :
        FreeBufIsFilled( bufs);
    | StatusFreeing :
        MakeBufferFree( bufs);
    | StatusUsing :
        ReleaseBuffer( bufs);
    ELSE ;
  END;
  WITH bufs^ DO              (* shorthand BLH *)
    FOR n := 1 TO BLH.nBuffers-1 DO
      (* Note: we don't dealloc first buffer (OvlTermProc does) *)
      CalcBufferCoords( bufs, n, coords);
      VStorage.DeallocMem( coords.BHP^.BHD.mHan, BLH.byteSize);
    END;
    FOR iArray := 1 TO BLH.nArrays-1 DO
      (* Note: we don't dealloc first array (OvlTermProc does) *)
      VStorage.DosDealloc( BLH.bufHeadAPA[iArray], HeadArrSize);
    END;
    BLH.nBuffers := 0;       (* actually is still 1 *)
    BLH.nFreeBufs:= 0;
    BLH.nArrays  := 0;       (* actually is still 1 *)
  END;

  (****** START OF DIAGNOSTICS ******)
  IF trackFIFO AND (trackDepthCount # 0L) THEN
    trackDepthSum := trackDepthSum DIV trackDepthCount;
    DiagLog.MsgCardEOL( "Mean FIFO depth", VAL(CARDINAL, trackDepthSum));
  END;
  (****** END OF DIAGNOSTICS ******)
END DisposeList; 



PROCEDURE AddBufsToList( bufs : BufList; nToAdd : CARDINAL) : BOOLEAN;
  (* Create more buffers to be part of this list. Can be called again. *)
  (* If fewer buffers can be added because of insufficient memory, adds *)
  (* what it can and returns FALSE. *)
  (** Note: assumes setup is all done before use. Adding buffers during
   ** use is not implemented now, though would not be hard.
  *)
  VAR
    maxToAdd : BufferIndex;
    enough : BOOLEAN;
    i : CARDINAL;
    coords : BufferCoord;
  CONST
    MaxBufs = VAL(BufferIndex, MaxLevel1+1) * VAL(BufferIndex, MaxLevel2 + 1);
   
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    maxToAdd := MaxBufs - BLH.nBuffers;
    enough := nToAdd <= maxToAdd;
    IF NOT enough THEN
      nToAdd := maxToAdd;
    END;
    FOR i := 1 TO nToAdd DO
      CalcBufferCoords( bufs, BLH.nBuffers, coords);
      IF coords.IX2 = 0 THEN
        (* first element in a new header array. *)
        IF NOT VStorage.DosAvail( HeadArrSize) THEN
          RETURN FALSE;
        END;
        VStorage.DosAlloc( BLH.bufHeadAPA[coords.IX1], HeadArrSize);
        INC(BLH.nArrays);
        (* recalc coords so that BHP will be meaningful now, after alloc. *)
        CalcBufferCoords( bufs, BLH.nBuffers, coords);
      END;

      WITH coords.BHP^ DO  (* shorthand BHD *)
        IF NOT VStorage.AllocMem( BHD.mHan, BLH.byteSize) THEN
          IF coords.IX2 = 0 THEN
            (* This deallocation is not essential, but if we can't use it,
              we should return it:
            *)
            VStorage.DosDealloc( BLH.bufHeadAPA[coords.IX1], HeadArrSize);
            DEC(BLH.nArrays);
          END;
          RETURN FALSE;
        END;
        BHD.checkVal := MakeCheckVal( Seq0, Free);
      END; (* with BLH.bufHeadAPA *)
      BLH.lastFilled := coords;
      INC( BLH.nBuffers);
      INC( BLH.nFreeBufs);
    END; (* for i *)
  END; (* with bufs^ *)
  RETURN enough;
END AddBufsToList; 


PROCEDURE Reset( bufs : BufList);
  (* effectively clear all buffers and start next buffer as seq 0. *)
BEGIN
  WITH bufs^ DO              (* shorthand BLH *)
    IF BLH.status # StatusIdle THEN HALT END;

    (* Free all unfree bufs: *)
    WHILE BLH.nFreeBufs < BLH.nBuffers DO
      WITH BLH.nextToFree.BHP^ DO    (* shorthand BHD *)
        IF IsFree(BHD.checkVal) THEN HALT END;
        SetFree( BHD.checkVal);
      END;
      IncBufferCoord( bufs, BLH.nextToFree);
      INC(BLH.nFreeBufs);
    END;

    BLH.lastSeq   := Seq0;
    BLH.firstSeq  := Seq0;
    BLH.wrapping  := FALSE;
    CalcBufferCoords( bufs, BLH.nBuffers-1, BLH.lastFilled);
    CalcBufferCoords( bufs, 0, BLH.nextToFree);
    CalcBufferCoords( bufs, 0, BLH.bufUsing);
  END;
END Reset;



PROCEDURE NumBufsInList( bufs : BufList) : CARDINAL;
  (* tell how many bufs are in the list now. *)
BEGIN 
  RETURN bufs^.BLH.nBuffers;
END NumBufsInList; 


PROCEDURE FreeBufAvailable(bufs : BufList) : BOOLEAN;
  (* Is there a buffer available for filling? *)
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    IF BLH.status # StatusIdle THEN
      HALT;                  (* illegal call *)
    END;
    RETURN BLH.nFreeBufs > 0;
  END;
END FreeBufAvailable; 


PROCEDURE TakeFreeBuf( bufs : BufList; VAR buf : SYSTEM.ADDRESS);
  (* return address of next free buffer. Next call to this list *)
  (* must be: FreeBufIsFilled. *)
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    IF (BLH.status#StatusIdle) OR (BLH.nFreeBufs=0) THEN
      HALT;                  (* should have checked FreeBufAvailable first! *)
    END;
    DEC(BLH.nFreeBufs);
    INC(BLH.lastSeq);
    (* firstSeq bumps up to 1 on the first buffer, then doesn't change again *)
    (* until the new buffers wrap around and start displacing the first ones.*)
    IF BLH.wrapping OR (BLH.firstSeq = Seq0) THEN
      INC( BLH.firstSeq);
    ELSE 
      (* next time, will we be wrapping? *)
      BLH.wrapping := BLH.lastSeq = VAL(BufSeqNum, BLH.nBuffers);
    END;
    BLH.status := StatusFilling;
    IncBufferCoord( bufs, BLH.lastFilled);
    WITH BLH.lastFilled.BHP^ DO        (* shorthand BHD *)
      IF NOT IsFree( BHD.checkVal) THEN HALT END;
      BHD.checkVal := MakeCheckVal( BLH.lastSeq, NOT Free);
      buf   := VStorage.LockMem(BHD.mHan);
    END;
  END; (* with bufs^ *)
END TakeFreeBuf; 



PROCEDURE UnlockBuf
          ( VAR status       : StatusEnum;              (* in/out *)
                statusValue  : StatusEnum;              (* in - status must = *)
            VAR coord        : BufferCoord              (* in - which buf? *)
          );
  (* aborts if status # statusValue, unlocks buffer, and sets StatusIdle. *)
BEGIN
  IF status # statusValue THEN
    HALT;                  (* called out of sequence. *)
  END;
  VStorage.UnLockMem( coord.BHP^.BHD.mHan);
  status := StatusIdle;
END UnlockBuf;


PROCEDURE FreeBufIsFilled( bufs : BufList);
  (* Indicate that the buffer has been filled and can be put away. *)
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    UnlockBuf( BLH.status, StatusFilling, BLH.lastFilled);
  END;
END FreeBufIsFilled; 


PROCEDURE GetBufferToFree( bufs : BufList; VAR buf : SYSTEM.ADDRESS) : BOOLEAN;
  (* Get the oldest buffer that has not yet been freed. The next call *)
  (* to this list must be to MakeBufferFree. *)
  VAR
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    IF BLH.status # StatusIdle THEN
      HALT;                  (* illegal call *)
    END;
    IF BLH.nFreeBufs >= BLH.nBuffers THEN
      RETURN FALSE;          (* all are freed already. *)
    END;
    WITH BLH.nextToFree.BHP^ DO    (* shorthand BHD *)
      IF IsFree( BHD.checkVal) THEN HALT END;
      buf := VStorage.LockMem( BHD.mHan);
    END;
    BLH.status := StatusFreeing;
  END;
  RETURN TRUE;
END GetBufferToFree; 


PROCEDURE MakeBufferFree( bufs : BufList);
  (* Permits buffer, already got with GetBufferToFree, *)
  (* to be available for re-filling. *)
  VAR
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    UnlockBuf( BLH.status, StatusFreeing, BLH.nextToFree);
    SetFree( BLH.nextToFree.BHP^.BHD.checkVal);
    IncBufferCoord( bufs, BLH.nextToFree);
    INC(BLH.nFreeBufs);
  END;
END MakeBufferFree; 



PROCEDURE DontMakeBufferFreeYet( bufs : BufList);
  (* Leaves the buffer, already got with GetBufferToFree, as still the *)
  (* oldest buffer that has not yet been freed. Other Fifobuf operations *)
  (* can be done; next time that GetBufferToFree is called, the same *)
  (* buffer will be got. *)
  VAR
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    UnlockBuf( BLH.status, StatusFreeing, BLH.nextToFree);
  END;
END DontMakeBufferFreeYet; 


PROCEDURE SequenceOfLastFilled( bufs : BufList) : BufSeqNum;
  (* Return the sequence number of the last free buf that was filled. *)
BEGIN 
  RETURN bufs^.BLH.lastSeq;
END SequenceOfLastFilled; 


PROCEDURE SequenceOfFirstRemaining( bufs : BufList) : BufSeqNum;
  (* Return the sequence number of the first buf that still has data. *)
  (* Returns 0 if no buffers have been filled yet. *)
BEGIN 
  RETURN bufs^.BLH.firstSeq;
END SequenceOfFirstRemaining; 


PROCEDURE GetBufferBySequence(  bufs : BufList; seq : BufSeqNum;
                                VAR buf : SYSTEM.ADDRESS) : BOOLEAN;
  (* Get a buffer that has already been filled. If the buffer has not yet *)
  (* been Made Free and taken with TakeFreeBuf, it will be available.  *)
  (* Otherwise, returns FALSE. *)
  VAR
    howFarBack : BufSeqNum;
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    IF BLH.status # StatusIdle THEN
      HALT;                  (* illegal sequence of operations. *)
    END;
    howFarBack := BLH.lastSeq - seq;
    IF (seq < BLH.firstSeq) OR (howFarBack < Seq0) THEN
      RETURN FALSE;
    END;
    CalcBufferCoords( bufs,
          (BLH.lastFilled.INX + BLH.nBuffers - VAL(BufferIndex, howFarBack))
          MOD BLH.nBuffers,
         BLH.bufUsing);
    WITH BLH.bufUsing.BHP^ DO     (* shorthand BHD *)
      IF BHD.checkVal # MakeCheckVal(seq, IsFree(BHD.checkVal)) THEN
        HALT
      END;
      buf := VStorage.LockMem( BHD.mHan);
    END;
    BLH.status := StatusUsing;

    (****** START OF DIAGNOSTICS ******)
    IF trackFIFO THEN
      listDepth := VAL(CARDINAL,howFarBack) + 1;
      INC( trackDepthSum, listDepth);
      INC( trackDepthCount);
      IF trackDepthMax < listDepth THEN
        trackDepthMax := listDepth;
        DiagLog.Long( trackDepthCount);
        DiagLog.MsgCardEOL( ": FIFO depth ", listDepth);
      END;
    END;
    (****** END OF DIAGNOSTICS ******)

    RETURN TRUE;
  END; (* with bufs^ *)
END GetBufferBySequence; 


PROCEDURE ReleaseBuffer( bufs : BufList);
  (* Permits buffer, already Gotten, to be put away. *)
  VAR
BEGIN 
  WITH bufs^ DO              (* shorthand BLH *)
    UnlockBuf( BLH.status, StatusUsing, BLH.bufUsing);
  END;
END ReleaseBuffer; 

BEGIN
  trackDepthMax := 0;
  trackDepthSum := 0L;
  trackDepthCount := 0L;
END FIFOBuffers. (* implementation module *)
(* CRC = 22374; 95 01 05 17 52 28 *)
