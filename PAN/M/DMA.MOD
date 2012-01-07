IMPLEMENTATION MODULE DMA;
(*
Copyright (c) Delta Software, 1988-1996. All rights reserved.
System:     General library - low level
Last Edit:  May 30, 1996 10:10 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Control AT DMA access - 16-bit transfer to/from DMA channels 5,6, or 7.
  References :
    Intel, Microprocessor & Peripheral Handbook, Vol 1; re DMA Controller.
    Micro Systems Journal, June, 1988, p 38-41.
  *** Note:  Does segment arithmetic, so not portable.

Revision History:
  April 20, 1988 - first draft (extracted from dt.mod)
  April 21, 1988 - took out FillWord on PrepareWrite (temporarily??)
  April 29, 1988 - correct assumption that ALLOCATEd address is on seg boundry.
    change nWords to wordHi (nWords-1), fixing bug of too-long DMA transfer.
  May 6, 1988 - Apparently can't even assume that Allocate gives even bound!
  July 5, 1988 - DiscardBuffer used wrong size & address and count.        
  August 14, 1989 - correct deallocation size in InitBuffer;
  August 25, 1989 - replace Storage with VStorage
  August 28, 1989 - fix bug; Reject List address in Init was wrong.
  October 31, 1989 - temp: fill buffers with 700 900 if /SIMULATE option.
  August 25, 1990 - remove buffer fill when initialized (including when
    simulated.) This now done at higher level (DTDMABuffers.)
    Mask out DMA channel at start of PrepareWrite; apparently not needed,
    but presumably safer.
  May 30, 1996 - call OvlTermProc to use static memory for buffers when
    available.
*)
IMPORT SYSTEM;
IMPORT VStorage;
IMPORT OvlTermProc;
(*IMPORT DiagLog;              (************ TEMP TEST *)*)

CONST
  (* DMA Register definitions: *)
  PageReg5 =  8bh;         (* DMA Page Select, channel 5,6, or 7 *)
  PageReg6 =  89h;
  PageReg7 =  8ah;

  BaseReg5 = 0c4h;         (* DMA Base Addr, Word Count, channel 5,6,7 *)
  CountReg5= 0c6h;
  BaseReg6 = 0c8h;
  CountReg6= 0cah;
  BaseReg7 = 0cch;
  CountReg7= 0ceh;

  MaskReg  = 0d4h;         (* DMA Mask Register *)
  ModeReg  = 0d6h;         (* DMA Mode Register *)
  FlipFlop = 0d8h;         (* DMA Byte Pointer Flip/Flop *)

  (* additive values for DMA Mode Register *)
  DMAWrite = 40h;            (* + channel 5..7 *)
  DMARead  = 44h;            (* + channel 5..7 *)
  DMAAutoInit = 10h;
  DMANoAuto   = 0;

VAR
  ChanRegs  : ARRAY Channel OF
    RECORD
      PageReg, BaseReg, CountReg : CARDINAL;
    END; (* record  *)




PROCEDURE InitBuffer
          ( VAR header       : BufferHeader;     (* out *)
                wordSize     : CARDINAL          (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* This must be called to allocate buffer storage and set up the header, *)
  (* before other operations can be performed. *)
  (* Gets a buffer which falls entirely within a 128Kbyte page. *)
  (* May take several attempts to avoid page overlap. *)
  (* Fills buffer with ffffh as a diagnostic aid. *)
  CONST
    BytesPerPara = 16;
    WordsPerPara = BytesPerPara DIV 2;
    ParasPerPage = 8192;    (* 128K /16 *)
    MaxAddr = 0ffffh;
    MaxRejects = 20;         (* how many times to try to allocate buffer? *)
  VAR
    bufBytes, allocSize : CARDINAL;
    lastReject : CARDINAL;
    RejectList : ARRAY [1..MaxRejects] OF SYSTEM.ADDRESS;
    ok : BOOLEAN;

    (**
  PROCEDURE DiagAdd( str : ARRAY OF CHAR; add : SYSTEM.ADDRESS; size : CARDINAL);
  BEGIN
    DiagLog.Msg(str);
    DiagLog.Card( add.SEGMENT);
    DiagLog.Msg(":");
    DiagLog.Card( add.OFFSET);
    DiagLog.MsgCardEOL(", size: ", size);
  END DiagAdd;
  **)


  PROCEDURE TestMem( tryAdd : SYSTEM.ADDRESS) : BOOLEAN;
    (* See if this address (+1 if odd) can be a DMA buffer address; if so,
      fill in the header and return true. *)
    VAR
      para, modpara : CARDINAL;
  BEGIN
    header.addr := tryAdd;
    IF ODD(header.addr.OFFSET) THEN  (* ensure buffer addr is even *)
      INC( header.addr);
    END;
    (* normalize the address to para:modpara, where modpara is <15 *)
    para := header.addr.SEGMENT + header.addr.OFFSET DIV BytesPerPara;
    modpara := header.addr.OFFSET MOD BytesPerPara;
    (* compute base address (words) relative to start of page. *)
    header.offset := (para MOD ParasPerPage ) * WordsPerPara + modpara DIV 2;

    (* To fit in DMA page, must have offset+wordHi <= max *)
    IF header.offset <= MaxAddr - header.wordHi THEN
      header.page:= para DIV ParasPerPage * 2;        (* page is in bits 1-7 *)
      RETURN TRUE;
    END;
    (* Doesn't fit: i.e. the end of the trial buffer is more than 64K words
      past the start of the last page, i.e. there is a new page boundary
      somewhere in the trial buffer. It will be up to proc BytesUntilPage
      to find that page boundary.
    *)
    RETURN FALSE;
  END TestMem;


  PROCEDURE TryStatic() : BOOLEAN;
    (**** First see if the request can be satisfied from OvlTermProc's
      *** static dos mem area. For now, we use whatever's available here,
      *** even if it means wasting a big chunk, because we don't have a
      *** better use for it.
      *** We indicate static mem by setting header.allocAddr to NIL.
    *)
    VAR
      staticAdd : SYSTEM.ADDRESS;
      staticSize, offsetIncrement : CARDINAL;

    PROCEDURE TestThisStatic( sizeNow : CARDINAL) : BOOLEAN;
    BEGIN
      IF TestMem( staticAdd) THEN
        OvlTermProc.AllocateAuto( staticAdd, sizeNow, "");
(*        DiagLog.MsgCardEOL("Using static size ", sizeNow);*)
        header.allocAddr := NIL;
        RETURN TRUE;
      END;
      RETURN FALSE;
    END TestThisStatic;

    PROCEDURE BytesUntilPage( add : SYSTEM.ADDRESS) : CARDINAL;
      (* How many bytes between this address and a DMA page boundary?
        Must only be called if we already know that there is a DMA page
        boundary following the address (w/the same segment address).
        We will know this is true if TestMem returned false with this
        address.
      *)
    BEGIN
      RETURN (ParasPerPage - add.SEGMENT MOD ParasPerPage) * BytesPerPara -
            add.OFFSET;
    END BytesUntilPage;


  BEGIN
    OvlTermProc.MemAvail( staticAdd, staticSize);
(*    DiagAdd( "Static: ", staticAdd, staticSize);*)
    IF staticSize >= allocSize THEN
      IF TestThisStatic( allocSize) THEN
        RETURN TRUE;
      END;
      (* locate the next DMA page boundary *)
      offsetIncrement := BytesUntilPage( staticAdd);
      IF offsetIncrement <= staticSize - bufBytes THEN
        INC(staticAdd, offsetIncrement);
        IF NOT TestThisStatic( offsetIncrement + bufBytes) THEN HALT END;
        RETURN TRUE;
      END;
    END; (* if staticSize *)
(*    DiagLog.MsgEOL("Static doesn't fit");*)
    RETURN FALSE;
  END TryStatic;


BEGIN (* procedure InitBuffer *)
  bufBytes   := wordSize * 2;
  allocSize  := bufBytes + 2; (* = wordSize*2 + 2  *)
  header.wordHi := wordSize-1;
  IF TryStatic() THEN
    RETURN TRUE;
  END;
  lastReject := 0;
  ok := FALSE;
  LOOP
    IF NOT VStorage.DosAvail(allocSize) THEN
      EXIT;
    END;
    VStorage.DosAlloc( header.allocAddr, allocSize);
    IF TestMem( header.allocAddr) THEN
(*      DiagAdd( "Heap ok : ", header.allocAddr, allocSize);*)
      ok := TRUE;
      EXIT;
    END;
(*    DiagAdd( "Heap reject : ", header.allocAddr, allocSize);*)
    (* we won't use this memory, but we'll keep it for now and release it 
      later after we get some that works ok. *)
    INC(lastReject);
    RejectList[lastReject] := header.allocAddr;
    IF lastReject = MaxRejects THEN
      EXIT;              (* Reject List is full. *)
    END;
  END; (* loop  *)
  (* Now release the memory from the unsuccessful allocations. *)
  WHILE lastReject > 0 DO
    VStorage.DosDealloc( RejectList[lastReject], allocSize);
    DEC(lastReject);
  END;
  RETURN ok;
END InitBuffer; (* procedure *)



PROCEDURE DiscardBuffer( VAR header  : BufferHeader);    (* in/out *)
  (* deallocates the buffer storage *)
BEGIN
  IF header.allocAddr # NIL THEN
    VStorage.DosDealloc( header.allocAddr, 
                         2*(header.wordHi+2) ); (* = 2*(wordsize+1) *)
  END;
  header.page   := 0ffh;          (* error value *)
  header.offset := 0ffffh;
  header.wordHi := 0;
END DiscardBuffer;



(* Associate the predefined buffer with the specified channel, so that DMA *)
(* writes to (reads from) memory on this channel will go to this buffer. *)
(* autoInit is TRUE if DMA should cycle back to the start of the buffer. *)
(* when it reaches the end. *)
(* Note: Don't call this routine if DMA is not actually going to be used, *)
(* e.g. when simulating an IO device; it can cause buffer to fill with FFFF. *)

PROCEDURE PrepareWrite
          ( VAR header       : BufferHeader;     (* in *)
                channel      : Channel;          (* in - which channel *)
                autoInit     : BOOLEAN);         (* in - use autoinit mode? *)
  (* Note: All the register commands use that fact that channel is 5-7. *)
BEGIN (* procedure PrepareWrite *)
(*    FillWord( addr, wordHi+1, 0ffffh);             (* for diagnostic *)*)
  SYSTEM.OUTBYTE( MaskReg, channel);               (* mask out DMA channel *)
  IF autoInit THEN
    SYSTEM.OUTBYTE( ModeReg, DMAWrite + channel + DMAAutoInit);
  ELSE
    SYSTEM.OUTBYTE( ModeReg, DMAWrite + channel + DMANoAuto);
  END; (* if autoInit *)
  SYSTEM.OUTBYTE( FlipFlop, 0);                    (* reset flip-flop??? *)
  WITH ChanRegs[channel] DO
    SYSTEM.OUTBYTE( BaseReg,  header.offset);      (* low byte *)
    SYSTEM.OUTBYTE( BaseReg,  header.offset DIV 100h);    (* hi byte *)
    SYSTEM.OUTBYTE( CountReg, header.wordHi);             (* low byte *)
    SYSTEM.OUTBYTE( CountReg, header.wordHi DIV 100h);    (* hi byte *)
    SYSTEM.OUTBYTE( PageReg,  header.page);
  END; (* with ChanRegs *)
  SYSTEM.OUTBYTE( MaskReg, channel-4);             (* enable DMA channel *)
END PrepareWrite; (* procedure *)


PROCEDURE PrepareRead
          ( VAR header       : BufferHeader;     (* in *)
                channel      : Channel;          (* in - which channel *)
                autoInit     : BOOLEAN);         (* in - use autoinit mode? *)
  
BEGIN (* procedure PrepareRead *)
  HALT;                      (* NOT IMPLEMENTED YET. *)
END PrepareRead; (* procedure *)


BEGIN  (* module DMA *)
  WITH ChanRegs[5] DO
    BaseReg := BaseReg5;
    PageReg := PageReg5;
    CountReg:= CountReg5;
  END; (* with ChanRegs *)
  WITH ChanRegs[6] DO
    BaseReg := BaseReg6;
    PageReg := PageReg6;
    CountReg:= CountReg6;
  END; (* with ChanRegs *)
  WITH ChanRegs[7] DO
    BaseReg := BaseReg7;
    PageReg := PageReg7;
    CountReg:= CountReg7;
  END; (* with ChanRegs *)
END DMA. (* implementation module *)
(* CRC = 10906; 96 05 30 22 10 32 *)
