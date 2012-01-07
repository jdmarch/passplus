IMPLEMENTATION MODULE PDDBuffers;
(*
Copyright (c) Delta Software, 1991-1995. All rights reserved.
System:     Pass Plus
Last Edit:  February 19, 1995 2:41 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  PassDigDisplay buffer interface.
  Produces buffers of multi-channel digitized data from disk; also
  tries to anticipate what buffers will be requested, and have
  them ready ahead of time.
  The night of data is considered to be divided into equal chunks,
  for example, each of 1 second length. The chunks are numbered
  starting at 1, and a chunk is retrieved by its chunk number.

  Circular list of buffers implemented as a wraparound array of MemHandles.

  Buffer Layout:
  -------------_
  For initial implementation, the buffers will be defined with room
  for all of the original channels, whether or not each channel is actually 
  being used; this saves the trouble of having to recompute buffer offsets
  etc, but can be quite inefficient.
  They also use the original FIFObuff durations, since these are at present
  hard-coded into DigScope (a mistake.) This is also less efficient, but
  easier.

  Checking which chunk is a given buffer:
  ---------------------------------------
  (Explaining why it's ok for chunkChecks to be only ChunkNumCheckType 
  (15 bits) even though ChunkNumber type is 32 bits):
  We enforce that there are an odd number of buffers (not counting buf 0
  which has a special function). Call this number p.
  Chunk N is always assigned to buffer (N MOD p) + 1.
  We save the lower 2 bytes of N (= N MOD 32K) in chunkChecks.
  If two chunks, numbers N and M, assigned to the same buffer, also have
  the same chunkChecks, this implies that:
    M - N = 0, MOD p
    M - N = 0, MOD 32K.
  But p, being odd, is relatively prime to 32K. Therefore:
    M - N = 0, MOD (p*32K)
  Since p is constrained to be at least 11 (and will usually be much higher),
  this means that there can be confusion between buffers no more than every
  11*32K buffers = 50 hours (assuming 2 buffers/sec), and even then only
  if we happened to jump directly from time X to exactly time X + p*32K.

  But just to be sure, if there IS a huge jump in chunk number, the
  module invalidates all buffers, which means that it is impossible to 
  have a mistaken identity.

  Selective reading of DIG files:
  -------------------------------
  **** 1/14/95: assumes that we only need channels in current DigScope montage.
  Here is the logic of this selective reading:
  Internal proc FillBuffer is the only proc that accesses the dig file. It is
  only called from exported proc LockChunk, which is also called, indirectly,
  from exported proc LookAhead.
  So LockChunk checks whether the montage has been changed. 
  If it has, it looks up the channels in the montage.
  Within the FIFO buf itself, the data are set to an impossible value
  for any channel which is not being read.

  **** WARNING: non-portable use of BIOS absolute address, for speed:
    See clock info from Dettman, DOS Pgmrs Ref, 2nd Ed.
    See: Int 1Ah (p 504), and Appendix B (p 793)

Revision History:
  May 25, 1991 - new
  June 7-8, 1991 - prevent hasty return from look ahead when no data avail.
    For now, don't test ReadyForKeyCheck; use dos, instead; safer.
  June 10-11, 1991 - use new DTDigIO.NSamplesInFile during init.
    Then simplify by having one buffer (#0) serve as the universal empty.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  August 16, 1993 - use ReadyForKeyCheck instead of KeyStruck, because
    PDDMain is now coprocessed, so sometimes need to stop lookahead to
    continue with work in the key process.
    Comment out the many DiagLog calls.
  August 29, 1993 - give up buffer space if VStorage is running out of
    room. New proc GetNumChunksAvail.
  October 10, 1993 - Init no longer has return value.
  November 30, 1994 - allocate bufHandles and chunkNums dynamically
    not statically, to keep PDD overlay size down. Use OvlTermProc,
    not RTSMain, for module term proc (necessary, so term proc will
    run before memory is gone.)
  January 14, 1995 - for faster operation, only read data for channels
    in current montage. (Assumes that only these channels are used).
    Also, use an INTEGER array, chunkChecks instead of a LONG array, 
    chunkNum, to identify which chunk is in each buffer.
  February 13-16, 1995 - delete the (already commented out) DiagLog calls.
    Add proc AsynchronousTrigger, and make proc TriggerHappened sensitive
    to its call.
    Fix old bug in FillBuffer: nSamps may be set to 0 by ReadData, so
    then can't be used as count to fill buffer.
    When ReadData returns error, log error info to DiagLog.
  February 19, 1995 - add channel number to error msg in proc FillBuffer.
*)

IMPORT SYSTEM;
IMPORT LowLevel, VStorage;
IMPORT KeyProcess, OvlTermProc, DiagLog;
IMPORT DTDigIO, PassTypes, PassError, ScopMontage, DigScope;
FROM DTConfig IMPORT COI;
FROM DTChannels IMPORT CHI;

TYPE
  TimeType =
    RECORD
      CASE BOOLEAN OF
        TRUE : 
          low, high : CARDINAL; |
        FALSE :
          long : LONGINT;
      END;
    END; (* record  *)
  PTimeType = POINTER TO TimeType;
  ChunkNumCheckType = INTEGER;         (* must include -1 *)
  SetOfChannels = SET OF PassTypes.ChannelRange;

CONST
  BIOSTimePtr = PTimeType(0:046CH);
  MaxBufs = 500;          (* more than enough, yes? *)
  SampleSize = SYSTEM.SIZE(PassTypes.SAMPLE);
  NotASampleValue = 0FFFFH;
  MinBufs = 11;           (* arbitrary, but must be odd. *)
  MinAllocs = MinBufs+1; (* counting buf 0. *)
  CheckModLong = VAL( ChunkNumber, 8000H);
  BigChunkJump = VAL( ChunkNumber, MinBufs-1) * CheckModLong;
TYPE
  BufNumRange = [0..MaxBufs];

VAR
  originalAlloc   : VStorage.AllocProc; (* saves VStorage.AllocMem. *)
  PBIOSTime       : PTimeType;
  bufBytes        : CARDINAL;
  nBuffers        : INTEGER;          (* does not include buf 0 *) 
  nBufsLong       : ChunkNumber;       (* = nBuffers. *)
  nAllocs         : CARDINAL;          (* includes buf 0 (= nBuffers+1) *)
  (* Mem Handles to the chunk buffers. *)
  (* Buffer 0 is used only for empty chunks. *)
  bufHandles      : POINTER TO ARRAY BufNumRange OF VStorage.MemHandle;
  (* chunk checks are initially -1. meaning no data in buffer. See
     discussion in module header of how they are used.
  *)
  chunkChecks     : POINTER TO ARRAY BufNumRange OF ChunkNumCheckType;
  bufferLocked    : BOOLEAN;
  lockedBufferNum : CARDINAL;          (* only defined if bufferLocked. *)
  lookInfo        : LookAheadInfo;
  chunksInChan    : ARRAY PassTypes.ChannelRange OF ChunkNumber;
  maxChunkNum     : ChunkNumber;  (* = max of all the above. *)
  prevChunkNum    : ChunkNumber;  (* so we can tell when big jump happens. *)
  CurrentMontageNum : CARDINAL;   (* used to determine channelsNeededNow *)
  ChannelsNeededNow : SetOfChannels; (* actually read which chans from disk? *)
  asynchTrigger   : BOOLEAN;


PROCEDURE GetNumChunksAvail() : ChunkNumber;
  (* Returns the number of chunks available: a chunk is considered *)
  (* available if ANY (doesn't have to be ALL) channel has data. *)
  (* Can be called before Init. *)
  (* Internal side effect: sets maxChunkNum, and array chunksInChan. *)
  VAR
    nChunks : ChunkNumber;
    chan    : CARDINAL;
BEGIN 
  (* compute the largest available chunk number *)
  IF maxChunkNum = 0L THEN
    FOR chan := 0 TO PassTypes.MaxChanNum DO
      WITH CHI.ChannelInfo[ chan] DO
        IF OCH.inUse AND OCH.saveDigData THEN
          nChunks := DTDigIO.NSamplesInFile(chan) DIV 
                     VAL( ChunkNumber, OCH.nSamplesPerBuf);
          chunksInChan[chan] := nChunks;
          IF nChunks > maxChunkNum THEN
            maxChunkNum := nChunks;
          END;
        END;
      END; (* with CHI.ChannelInfo *)
    END; (* for chan *)
  END; (* if maxChunkNum *)
  RETURN maxChunkNum;
END GetNumChunksAvail; 


PROCEDURE Init;
  (* Allocates and initializes the buffer pool. *)
  (* Should be called after most other memory has been allocated, *)
  (* because will take everything it can get. *)
  (* In particular, all the input files should already have been *)
  (* opened and initialized. *)
  (* But note that module will release EMS when allocation request is made. *)
  (* This is done transparently. *)
  VAR
    dumChunk : PassTypes.ChunkNumber;
BEGIN 
  OvlTermProc.Install(Dispose);
  OvlTermProc.AllocateAuto( bufHandles, SYSTEM.SIZE(bufHandles^),
                            "PDDBuffers handles");
  OvlTermProc.AllocateAuto( chunkChecks, SYSTEM.SIZE(chunkChecks^),
                            "PDDBuffers chunk checks");
  bufBytes := COI.FIFOBufSize * SampleSize;
  WHILE (nAllocs <= MaxBufs) AND
        VStorage.AllocMem( bufHandles^[ nAllocs], bufBytes)
  DO
    chunkChecks^[nAllocs] := -1;
    INC(nAllocs);
  END;
  nBuffers := INTEGER(nAllocs) - 1;
  nBufsLong := VAL(ChunkNumber, nBuffers);

  IF nAllocs < MinAllocs THEN
    PassError.MemoryShortage( "digitized data read buffers", TRUE);
  END;
  (* buf 0 will just be used for empty chunks; set count of active bufs. *)

  IF NOT ODD(nBuffers) THEN
    DeallocLastBuf;
  END;

  (* allows VStorage to get memory back from buffers if it needs it. *)
  originalAlloc := VStorage.AllocMem;
  VStorage.AllocMem := GenerousAlloc;

  LowLevel.FillWord( VStorage.LockMem( bufHandles^[0]), COI.FIFOBufSize,
                     PassTypes.OffsetRawSample);
  VStorage.UnLockMem( bufHandles^[0]);

  lookInfo.strategy  := MoveManual;
  lookInfo.startChunk  := 1L;
  lookInfo.widthChunks := 1;
  lookInfo.chunksPerPage := 1;
  lookInfo.delayTicks := 18;
  dumChunk := GetNumChunksAvail();
  prevChunkNum := 1L;
  CurrentMontageNum := MAX(CARDINAL);  (* so change will be detected immed. *)
  ChannelsNeededNow := SetOfChannels{};
END Init; 


PROCEDURE DeallocLastBuf;
  (* Internal. *)
BEGIN 
  DEC(nAllocs);
  DEC(nBuffers);
  DEC(nBufsLong);
  VStorage.DeallocMem( bufHandles^[nAllocs], bufBytes);
END DeallocLastBuf; 


PROCEDURE InvalidateAllBufferData;
  VAR
    i : INTEGER;
BEGIN
  FOR i := 1 TO nBuffers DO
    chunkChecks^[i] := -1;
  END;
END InvalidateAllBufferData;


PROCEDURE ReleaseLastBuffer() : BOOLEAN;
  (* Internal. If possible, release the last two buffers for use by VStorage.
    (We want to keep the number of buffers even).
    Return false if not possible.
  *)
BEGIN 
  IF nAllocs <= MinAllocs THEN
    RETURN FALSE;
  END;
  DeallocLastBuf;
  DeallocLastBuf;            (* keep the number of buffers odd. *)

  (**** For now, we just invalidate all buffers; they'll be
   ***  re-read when next needed. It would be neater to rotate the
   ***  remaining buffers (bufHandles and chunkChecks) so that they matched
   again, but this must be done with care, since the MODulus which assigns
   chunks to buffers has now changed.
   Note, however, that it would work well, since nBuffers has decreased
   by 2 (and is odd) so is relatively prime to its previous value. Therefore
   (I think) that the old chunks would map almost one-to-one onto the
   new buffer numbers.
  *)
  InvalidateAllBufferData;
  RETURN TRUE;
END ReleaseLastBuffer; 


PROCEDURE GenerousAlloc
          ( VAR handle       : VStorage.MemHandle;      (* out *)
                size         : CARDINAL                 (* in *)
          )                  : BOOLEAN;                 (* out - success? *)
  (* Temporary replacement for default VStorage.AllocMem. *)
  (* Gives up buffers to try to satisfy request if necessary. *)
BEGIN 
  LOOP
    IF VStorage.IsAvailable( size) THEN
      IF NOT originalAlloc( handle, size) THEN
        HALT;                  (* you said it was available!! *)
      END;
      RETURN TRUE;
    END;
    IF NOT ReleaseLastBuffer() THEN
      RETURN FALSE;
    END;
  END; (* loop  *)
END GenerousAlloc; 




PROCEDURE Dispose;
  (* Return VStorage proc var back to its original value. *)
  (* Release all memory in the buffer pool. *)
  (* It's ok; this will be called before the AllocateAuto stuff is deallocated. *)
BEGIN 
  IF originalAlloc # VStorage.AllocProc( NIL) THEN
    VStorage.AllocMem := originalAlloc;
    originalAlloc := VStorage.AllocProc( NIL);
  END;
  UnlockChunk;
  WHILE nAllocs > 0 DO
    DeallocLastBuf;
  END;
END Dispose; 


PROCEDURE BufNumForChunk
          (     chunk        : ChunkNumber;      (* in *)
            VAR bufNum       : CARDINAL;         (* out *)
            VAR chunkCheck   : ChunkNumCheckType (* out *)
          );
  (* Sets bufNum to 1..nBuffers; or to 0 if chunk is out of range.
     1->2, 2->3, ... , nBuffers->1, ... 
  *)
BEGIN 
  IF (chunk <= 0L) OR (chunk > maxChunkNum) THEN
    bufNum := 0;
    chunkCheck := 0;
  ELSE
    IF ABS(chunk - prevChunkNum) > BigChunkJump THEN
      InvalidateAllBufferData;
    END;
    prevChunkNum := chunk;
    bufNum     := VAL( CARDINAL,          chunk MOD nBufsLong    ) + 1;
    chunkCheck := VAL( ChunkNumCheckType, chunk MOD CheckModLong );
  END;
END BufNumForChunk; 


PROCEDURE CheckChannelNumbersNeeded;
  (* If montage has changed, updates global ChannelsNeededNow. *)
  VAR
    montageNow : ScopMontage.MontageRange;
    montChan   : ScopMontage.MontChanRange;
    digChan    : PassTypes.ChannelRange;
BEGIN
  montageNow := DigScope.ReportCurrentMontage();
  IF montageNow = CurrentMontageNum THEN
    RETURN;
  END;
  CurrentMontageNum := montageNow;
  ChannelsNeededNow := SetOfChannels{};
  FOR montChan := ScopMontage.MinMontChan TO DigScope.ReportLastChan() DO
    digChan := DigScope.DigChanNum( montChan);
    INCL( ChannelsNeededNow, digChan);
  END;
END CheckChannelNumbersNeeded;


PROCEDURE FillBuffer
          (     chunkNo        : ChunkNumber;  (* in *)
                bufAddr      : SYSTEM.ADDRESS  (* in^out - buffer addr. *)
          );
  (* Internal procedure.
    chunkNo must be in the range 1..maxNumChunks.
    For each required channel, checks if data are already in buffer.
    If they are not, then reads and decompresses the specified chunk from disk.
    Each channel must be read from its own file.
    If data is not found on a channel, it is zero-filled. 
  *)
  VAR
    chan    : CARDINAL;
    nSamps, nSamps2  : CARDINAL;
    pos     : LONGINT;
    ptr     : PassTypes.PSamples;

  PROCEDURE FillBuff;
    (* if inaccessible data requested, just return off-scale value. *)  
  BEGIN 
    LowLevel.FillWord( ptr, nSamps2, PassTypes.MinRawSample);
  END FillBuff;

BEGIN 
  CheckChannelNumbersNeeded;
  FOR chan := 0 TO PassTypes.MaxChanNum DO
    WITH CHI.ChannelInfo[ chan] DO               (* shorthand OCH *)
      IF OCH.inUse AND OCH.saveDigData AND (chan IN ChannelsNeededNow) THEN
        ptr := PassTypes.PSamples( bufAddr + OCH.splitBufOffset);
        (*$R-*)
        IF VAL( CARDINAL, ptr^[0]) = NotASampleValue THEN
        (*$R=*)
          nSamps := OCH.nSamplesPerBuf;
          nSamps2 := nSamps;
          pos := (chunkNo - 1L) * VAL(LONGINT, nSamps);
          IF (chunkNo > chunksInChan[chan]) THEN
            FillBuff;
          ELSIF NOT DTDigIO.ReadData( chan, pos, nSamps, ptr) THEN
            DiagLog.MoreLog;
            DiagLog.Msg( " ...dig file error in channel ");
            DiagLog.Card( chan);
            DiagLog.MsgLongEOL( " at sample number ", pos);
            DiagLog.LessLog;
            FillBuff;
          END;
        END;
      END;
    END; (* with CHI.ChannelInfo *)
  END; (* for chan *)
END FillBuffer; 


PROCEDURE LockChunk
          (     chunkNo        : ChunkNumber;    (* in *)
            VAR addr         : SYSTEM.ADDRESS    (* out *)
          )                  : BOOLEAN;          (* out - chunk exists. *)    
  (* Provides a locked address to a chunk of data. *)
  (* The first chunk of the night is numbered 1, but any chunkNo may *)
  (* be requested: if it is non-positive, or too large, then a chunk *)
  (* of all zeros will be returned (also locked). *)
  (* Must be followed by UnlockChunk. *)
  VAR
    bufNum : CARDINAL;
    chunkCheck : ChunkNumCheckType;
BEGIN 
  IF bufferLocked THEN
    HALT;                    (* programming error. *)
  END;
  BufNumForChunk( chunkNo, bufNum, chunkCheck);
  addr := VStorage.LockMem( bufHandles^[ bufNum]);
  lockedBufferNum := bufNum;
  bufferLocked := TRUE;
  IF bufNum = 0 THEN
    RETURN FALSE;
  ELSE
    IF chunkChecks^[bufNum] # chunkCheck THEN
      LowLevel.FillWord( addr, COI.FIFOBufSize, NotASampleValue);
      chunkChecks^[bufNum] := chunkCheck;
    END;
    FillBuffer( chunkNo, addr );
  END;
  RETURN TRUE;
END LockChunk; 


PROCEDURE UnlockChunk;
  (* Makes the address, obtained by LockChunk, be undefined. *)
BEGIN 
  IF bufferLocked THEN
    VStorage.UnLockMem( bufHandles^[ lockedBufferNum]);
    bufferLocked := FALSE;
  END;
END UnlockChunk; 


PROCEDURE InitLookAhead( VAR info : LookAheadInfo (* in *) );
  (* Must be called whenever display location or strategy changes, *)
  (* after display is done, but before LookAhead itself is called, *)
BEGIN 
  lookInfo := info;
END InitLookAhead; 


PROCEDURE LookAhead;
  (* Call when no more data are needed for the moment, while
     waiting for a user keystroke or a specified duration.
     Looks ahead to the extent possible (mem and time), then returns. 
     Will also be stopped by a call to AsynchronousTrigger (would
     be called indirectly from a critical error handler).

     The fact that no more data are needed for the moment is assumed
     to imply that the current display has already been read. 
  *)
  VAR
    bufsAvailable : INTEGER;
    triggerTime   : TimeType;
    dumBool : BOOLEAN;

  PROCEDURE InitDelay;
  BEGIN 
    triggerTime := PBIOSTime^;
    INC(triggerTime.long, lookInfo.delayTicks);
  END InitDelay; 

  PROCEDURE TriggerHappened() : BOOLEAN;
    (* Return true if key was struck or the timed wait is over, else false. *)
    VAR
      timeNow : TimeType;
  BEGIN 
    IF asynchTrigger OR KeyProcess.ReadyForKeyCheck THEN
      RETURN TRUE;
    END;
    IF lookInfo.strategy # MoveManual THEN
      timeNow := PBIOSTime^;
      IF (triggerTime.low <= timeNow.low) OR (triggerTime.high # timeNow.high)
      THEN
        (* About once an hour (when time.high triggers), this may return *)
        (* too quickly. This should be fixed, but not today! *)
        RETURN TRUE;  
      END;
    END; (* if lookStrat *)
    RETURN FALSE;
  END TriggerHappened; 


  PROCEDURE ReadRelativePage( relPage : INTEGER) : BOOLEAN;
    (* Read page whose number, relative to the current disp page, is given. *)
    (* Returns false if key hit, or time out. *)
    (* If no data available in requested direction, just waits for key/time. *)
    VAR
      chunk   : ChunkNumber;
      count   : CARDINAL;
      ok      : BOOLEAN;
      dumAddr : SYSTEM.ADDRESS;
  BEGIN 
    chunk := lookInfo.startChunk +
               VAL(LONGINT, relPage * VAL(INTEGER,lookInfo.chunksPerPage));
    FOR count := 1 TO lookInfo.chunksPerPage DO
      IF (bufsAvailable <= 0) THEN
        RETURN FALSE;
      END;
      IF TriggerHappened() THEN
        RETURN FALSE;
      END;
      ok := LockChunk( chunk, dumAddr);
      UnlockChunk;
      IF NOT ok THEN
        RETURN FALSE;        (* no more data available. *)
      END;
      DEC(bufsAvailable);
      INC(chunk);
    END; (* for count *)
    RETURN TRUE;
  END ReadRelativePage; 


  PROCEDURE PreserveRelativePage( relPage : INTEGER) : BOOLEAN;
    (* Preserve page whose number, relative to current disp page, is given. *)
    (* Preserves means that if the chunks are no longer available, no *)
    (* action is taken, but if they are, then the available buffer count *)
    (* is decremented. This is done starting from the end of the page *)
    (* closest to the display page. *)
    (* Return true if entire page is available (if you wanted, you could *)
    (* then preserve the next page over.) *)
    (* Returns false if not available or not in file. *)
    VAR
      chunk   : ChunkNumber;
      count   : CARDINAL;
      bufNum  : CARDINAL;
      chunkCheck : ChunkNumCheckType;
      forward : BOOLEAN;
      increment : INTEGER;
  BEGIN 
    chunk := lookInfo.startChunk +
               VAL(LONGINT, relPage * VAL(INTEGER,lookInfo.chunksPerPage));
    forward := relPage > 0;
    IF forward THEN
      increment := 1;
    ELSE
      INC(chunk, lookInfo.chunksPerPage-1);
      increment := -1;
    END;
    FOR count := 1 TO lookInfo.chunksPerPage DO
      IF (bufsAvailable <= 0) OR (chunk <= 0L) THEN
        RETURN FALSE;
      END;
      BufNumForChunk( chunk, bufNum, chunkCheck);
      IF chunkChecks^[bufNum] # chunkCheck THEN
        RETURN FALSE;
      END;
      DEC(bufsAvailable);
      INC(chunk, increment);
    END;
    RETURN TRUE;
  END PreserveRelativePage; 


  PROCEDURE ReadMultiplePages( firstPage , pageInc : INTEGER);
  BEGIN 
    WHILE ReadRelativePage( firstPage) DO
      firstPage := firstPage + pageInc;
    END;
  END ReadMultiplePages; 

BEGIN (* procedure LookAhead *)
  asynchTrigger := FALSE;
  bufsAvailable := nBuffers - VAL(INTEGER, lookInfo.widthChunks);
  (**** Note: we would be able to use buffers more efficiently by not *)
  (*** decrementing bufsAvailable repeatedly when reading negative pages. *)
  CASE lookInfo.strategy OF
    MoveManual :
      IF ReadRelativePage( 1) AND 
         ( (lookInfo.startChunk <= 1L ) OR ReadRelativePage( -1)) AND
        ReadRelativePage(2) AND ReadRelativePage(3)
      THEN
        dumBool := PreserveRelativePage(-2);
        ReadMultiplePages( 4, 1);
      END;
  | MoveAutoForward :
      InitDelay;
      dumBool := PreserveRelativePage(-1);
      ReadMultiplePages( 1, 1);
  | MoveAutoReverse :
      InitDelay;
      dumBool := PreserveRelativePage( 1);
      ReadMultiplePages( -1, -1);
  END; (* case lookStrat *)
  REPEAT ;
    (* nothing else to do right now, so just burn cycles. *)
  UNTIL TriggerHappened();
END LookAhead; 


PROCEDURE AsynchronousTrigger;
  (* Causes LookAhead to terminate without timeout or keystroke. *)
BEGIN
  asynchTrigger := TRUE;
END AsynchronousTrigger;



BEGIN  (* module PDDBuffers *)
  PBIOSTime := BIOSTimePtr;
  maxChunkNum := 0L;
  nAllocs := 0;
  bufferLocked := FALSE;
  originalAlloc := VStorage.AllocProc( NIL);
END PDDBuffers.
(* CRC = 36415; 95 02 19 14 41 16 *)
