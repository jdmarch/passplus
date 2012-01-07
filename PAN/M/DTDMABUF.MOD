IMPLEMENTATION MODULE DTDMABuffers;
(*
Copyright (c) Delta Software, 1988-1995. All rights reserved.
System:     PASS Digitization.
Last Edit:  February 16, 1995 8:26 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 

Defines DMA buffers, into which raw digitization takes place,
and Split buffers, into which channels are divided.
One DMA buffer is split into one Split buffer. The differences are
 1) In DMA, samples are chronological, i.e. channels interlaced.
    In Split, samples are grouped by channel, with appropriate channels
    discarded for channels with low requested sample rate.
 2) DMA buffers are in DOS memory. Split can be in EMS.


Backlog errors:
---------------

A backlog error is detected when proc IncrementBufferCounts is called
during an AD ISR (either via HandleFullBuffer or via ResetDMABuffers). We
are about to put a DMA buffer into the AD pipeline, and we find that all
buffers still contain unsplit data. So we set var Backlogged to signal
this. Then when it is time to Split a DMA buffer, we see that its data
have been overwritten, so we substitute null data.

NFreeDMABufs is defined as being the number of DMA buffers that have
been split but have not been put back into a DMA channel.
For example, if there are 3 DMA bufs total, then we immediately put two
of these buffers into the DMA pipeline, leaving one free. When this is
zero, then every buffer either is unsplit or is in the pipeline. When it
goes negative, then we are putting an unsplit buffer into the pipeline,
which is a backlog.

**** Temporary shortcut: for now, clear the entire output FIFO buffer if
***  a backlog happens anywhere in the FIFO buffer. This is actually not
***  necessary; typically only the first DMA buffer within the FIFO buffer
would actually have been overwritten. But this is clear and easy and
will result in quicker processing of the data at a time when we can use
all the speed we can get.

Note: It would be possible to get one or two more DMA buffers worth of
time before a backlog error is detected, which might slightly reduce the
number of backlog errors, but only with certain sacrifices of code
robustness and clarity.  It would be possible because usually a buffer
does not actually get new data until some time after it is put into the
DMA pipeline. (It is typically put into the pipeline just after its
predecessor starts filling).

But we would have to forego our current practice of clearing each DMA
buffer before putting it in the pipeline (because it is this clearing
which immediately and definitively overwrites the old data in it, long
before new digitized data comes in.) This clearing is a trouble-shooting
advantage.

Moreover, we would either have to forego putting NotASampleValue in the
first word of each buffer when putting it in the pipeline, or else put
in some tricky conditional code which saved the first word, and made
it available to Split when necessary. This adds an unpleasant level
of complexity.


AD errors
---------

Effective August 19, 1994, we have a proc ResetDMABuffers which is called
from the AD Error handler in PDIMain. Its function is to reset the DMA
channels. This happens after the AD converter is stopped, and before it is
restarted.

There is a complication: whether the last 2 DMA buffers assigned to the AD
board by calling proc SetupBuf, have already filled with data, or whether
the error occurred before they filled, in which case they would need to be
re-used.

See my testing notes from August 1994 in PENTIUM.GV. Here is my
interpretation of those confusing notes:

On a normal computer, if an AD Error occurs, two buffers will have been
filled, because the AD error only happens if the program did not respond
to a normal interrupt request (e.g. because of being overworked), and then
it was time for another interrupt, which causes the error, so we have two
unprocessed buffers.

However, on a Dell with a buggy bus that produces frequent AD Errors,
typically two buffers have not been filled. I don't know why this is. It
seems that the timing is most correct if the buffers are dropped. This
implies that on the Dell, the AD Error happened for some different reason,
immediately after the last normal AD interrupt happened: i.e. either when
the AD register was tickled (in DT2821.MOD), or when the next DMA channel
was set up (in this module). The latter seems more likely. Maybe due to
some intermittent DMA conflict.

We see if a buffer has been used by looking at its first word.  If it is
NotASampleValue, then that buffer was never filled after being put into
the pipeline, and should be discarded. We then perform the same check on
the previous buffer. We may end up discarding 0, 1, or 2 buffers.

We begin by checking the latest, newest, of the buffers, and work
back. The first buffer that we check that has been touched, we keep,
and of course keep all its predecessors also. Note that a buffer
may have been touched but only partly filled; thus its tail may
contain just default zero-baseline data.

**** An alternative approach would be to keep the buffer if it
***  had been at least half filled, or if it was entirely filled.
***  But if the two scenarios described here are typical, that
***  would not make a big difference.


Interaction between AD and Backlog Errors
-----------------------------------------

The conservative approach that we take to backlog errors means that
no DMA buffer split is used if it was put in the pipeline to the AD
converter before its split was completed. It makes no difference
whether it was put in the pipeline during a regular AD interrupt
or when handling an AD Error.

If we did try the flashy approach to backlog errors discussed above, this
would get trickier, because after a normal AD Error, two new buffers
are quickly put into the pipeline, and detecting this would be
trickier.



Revision History:
  May 9, 1988 - first draft (extracted from DTF.MOD)
  (some history removed here.)
  September 3, 1990 - add simulation check in proc SetupBuf, to prevent
    DMA being hit by HandleFullBuffer when called from ISR.
  September 6, 1990 - some vars moved from DTChannels to DTConfig.
  October 18, 1990 - rewrite procs AllDMABuffersSplit and SplitDMABuffer(s)
    to permit multiple DMA buffers per FIFO buffer.
    Also qualify most imports.
  October 19, 1990 - temporarily, put in infantile TC generation:
    namely, square wave, with transitions for every dig buf.
  October 21, 1990 - change DTChannel refs to allow for qualifier .OCH
  November 6, 1990 - triangle wave, not just 2 values, during simulation.
  December 1, 1990 - Fix: when dma/fifo > 1, wasn't adjusting dma counts right,
    in AllDMABuffersSplit critical section.
  February 6, 1991 - don't export AllDMABuffersSplit(); instead bring
    SplitAndOutput() and NSplitBuffersWritten here from DTDigIO.
    Slightly slower, but much better module partitioning.
  March 9, 1991 - actual time code output code.
  March 12, 1991 - time code decoding when buffer is split.
  April 9, 1991 - optimize and remove runchecks on inner split loop.
  April 21, 1991 - change DTDMABuf.DMAHasFreeTime to DTDigIO.TimeAvailable.
    Also insist on more free bufs before considering TimeAvailable true.
    (new: const MinFreeBufsForComfort = 5.)
  May 3, 1991 - extract OutputSplitBuf from DTDigIO, to permit compress/output
    to be postponed between channels, so that more splitting and monitoring
    can happen if desired.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  March 6-8, 1993 - include more checks for consistency of channel/buffer
    size, speed, etc. Mostly in new proc ValidateBufferInfo.
    At end of run, bring generated Time Code signal back down to baseline.
    Remove some revision history.
  March 9, 1993 - correct wrong value for baseline on Time Code signal.
  July 22, 1994 - fix bug: when a channel's sample rate is less than the
    DMA buffer rate, then we can't assume that the channel has a sample
    in each buffer (in proc SplitDMABuffers, change REPEAT...UNTIL to
    WHILE...END.)
  August 18-19, 1994 - new proc ResetDMABuffers for when digitization must
    be restarted in mid-run. Use OvlTermProc.Install instead of 
    RTSMain.InstallTermProc.
    Fill DMA buffer with baseline value after it is split, except
    for first word, which we use to decide whether a buffer has been
    filled at all when processing an AD Error.
  November 23, 1994 - MonitorActive is now in module PDIMenus, not DTDialog.
  November 28-30, 1994 - to support Backlog error handler, add BacklogHandler
    param to proc SetupDMABuffers, remove proc GetDMABacklogCount,
    remove var DMAFinished. Add many comments in module header, about
    error handling.
    Fix significant thrashing bug in proc OutputSplitBuf, when ReadyToSplit
    is true because output is behind and there were no FIFOs to split into.
    Remove var NFilledDMABuffers (this is always equal to NBufs - 2 - NFree).
    Use OvlTermProc instead of VStorage.DosAlloc/dealloc.
    Include warning chirp when not TimeAvailable.
  January 4, 1995 - 2 phases; first NOT Recording, then Recording.
    New exports: proc StartRecording, vars Recording, DigitizingDone.
    Rename NBuffersDigitized to NBuffersRecorded.
    Don't export NSplitBuffersWritten. But keep it for diagnostics.
  January 14, 1995 - add type SetOfChannels, and procs NotifyWhichChansAreOff
    and ReportWhichChansAreOff, to define and manipulate new global 
    DigOffSwitches. Use this in SplitDMABufffers to shut off requested
    channels.
  February 16, 1995 - DTCompress.Compress now says if there was an output
    error; pass this info back to FileErrHandlerProc.
    

  **** types may still be overly specific.
*)

FROM SYSTEM IMPORT SIZE, ENABLE, DISABLE, ADDRESS, WORD, ADR;
IMPORT OvlTermProc;
IMPORT LowLevel, Speaker, StringIO;
IMPORT DMA, FIFOBuffers, DTChannels, DTConfig, PassTypes, DTAnalysis,
  PassError, DTDigIO, PDIMenus, DTCompress, DTCheckSums, DTMonitor;
IMPORT DT2821, DTimeGen, DTimeDecode;     (* for time code output/input. *)
FROM DTimeCode IMPORT TCI;
FROM DTConfig IMPORT COI;


TYPE  BufArrayPtr    = POINTER TO ARRAY [0..999] OF DMA.BufferHeader;

CONST
  MinFreeBufsForComfort = 5;
  SampleSize       = SIZE(PassTypes.SAMPLE);
  BufArrayElemSize = (SIZE(DMA.BufferHeader) + 1) DIV 2 * 2;
  BaselineSample = PassTypes.OffsetRawSample;
  NotASampleValue = 0FFFFH;
  WarningBeepFreq = 2000;    (* Hz. *)
  NumDMAsBetweenBeeps = 20;

VAR
  (* The following variables are not changed after initialization: *)
  NumDMABuffers : CARDINAL;
  BufWords      : CARDINAL;            (* samples per DMA buffer. *)
  MaxFreeWhenSplitable : INTEGER;      (* see notes in SetupDMABuffers *)
  ReportConstant : INTEGER;            (* see note in ReportBacklog *)
  BacklogHandlerProc : BacklogHandlerType;
  FileErrHandlerProc : FileErrHandlerType;
  SimulateDT    : BOOLEAN;   (* when no actual AD board, don't hit DMA regs *)
  NBuffersToRecord : BufferCount;      (* only checked when Recording TRUE *)
  SaveTCGenerating : BOOLEAN;          (* holds value until Recording TRUE *)

  (* The following vars are accessed both from the AD ISR and from Split,
    so we must be careful with critical sections.
    (Same is true of DTDigIO.TimeAvailable and exported NBuffersRecorded.)
  *)
  NFreeDMABufs  : INTEGER;   (* see notes in module header. *)
  DMAbuffers    : BufArrayPtr;(* contains pointers to critical buffers. *)
  ReadyToSplit  : BOOLEAN;   (* not actually a problem; see notes below. *)
  Backlogged    : BOOLEAN;   (* only used in down-to-the-wire cases. *)

  (* The following are only accessed in Split, so there is no conflict.
   (Same is true of exported SplitBufs, NSplitBuffersWritten, SeqOfLastSplit.)
  *)
  DMAbufferToSplit  : CARDINAL;
  timeCodeBufOffset  : CARDINAL;       (* offset of TC data in FIFO buffer *)
  timeCodeBufCount   : CARDINAL;       (* # TC samples in each FIFO buffer *)
  NSplitBuffersWritten : BufferCount;
  DigOffSwitches       : SetOfChannels;


  (* The following are only accessed via AD ISR, so no conflict. *)
  DMAchan1, DMAchan2 : DMA.Channel;
  lastBufB      : BOOLEAN;
  nextDMAbufNum : CARDINAL;      (* next buffer to set to DMA. *)
  pulseCount    : CARDINAL;  (* # of DMA interrupts left in timecode pulse *)
  WarningBeepCounter : CARDINAL;



PROCEDURE SetupBuf( DMAn : DMA.Channel);
  (* local procedure called during init, and during AD ISR. *)
  TYPE
    BufHeadPtr = POINTER TO DMA.BufferHeader;
  VAR
    bufHeadPtr : BufHeadPtr;
BEGIN
  (* DMA won't actually be used if AD board is being simulated: *)
  IF NOT SimulateDT THEN
    bufHeadPtr := BufHeadPtr(ADR( DMAbuffers^[nextDMAbufNum] ));
    ClearBuf( bufHeadPtr^.addr);
    DMA.PrepareWrite( bufHeadPtr^, DMAn, FALSE);
  END;
  nextDMAbufNum := (nextDMAbufNum + 1) MOD NumDMABuffers;
END SetupBuf; 


PROCEDURE SetupBothBufs;
  (* local procedure called during init, and during AD ISR. *)
BEGIN
  SetupBuf( DMAchan1);
  SetupBuf( DMAchan2);
  lastBufB := FALSE;
END SetupBothBufs;


PROCEDURE ClearBuf( ad : ADDRESS);
  (* 8/94: before, we filled this with FFFFH so that we'd get
     a failure if it wasn't replaced. Now we're going for resiliency.
     Called during setup and from Split.
  *)
BEGIN 
  LowLevel.FillWord(ad, BufWords, BaselineSample);
  ad^ := WORD(NotASampleValue);
END ClearBuf;


PROCEDURE SetupDMABuffers( nBufs, nWords : CARDINAL; (* # and size of bufs *)
                           DMA1, DMA2    : DMA.Channel; (* DMA chan #s used *)
                           backlogHandler: BacklogHandlerType;
                           fileErrHandler: FileErrHandlerType;
                           nBufsToRecord : BufferCount;
                           simulated     : BOOLEAN      (* simulated AD *)
                    );
  (* Allocate the DMA buffers; assign the first 2 to the DMA channels. *)
  (* All buffers are initialized to 0FFFF, unless simulation mode,  *)
  (* in which case initialized to crude signal simulation. *)
  (* Also initializes time code output. *)
  VAR  
    buf     : CARDINAL;

  PROCEDURE PreFillBuffer;
    (* If simulation, then fill with a triangle wave. *)
    VAR  
      bufAddr : ADDRESS;
      i       : CARDINAL;
      simSamp, simSampInc : INTEGER;       (* used to make simulated signal. *)

  BEGIN 
    simSamp := BaselineSample;
    simSampInc := 1;
    bufAddr := DMAbuffers^[buf].addr;
    IF simulated THEN
      (* simulated wave is a triangle wave across all channels. *)
      FOR i := 1 TO BufWords DO
        bufAddr^ := WORD(simSamp);
        INC( bufAddr, 2);
        INC( simSamp, simSampInc);
        IF simSamp = 900H THEN
          simSampInc := -1;
        ELSIF simSamp = 700H THEN
          simSampInc := 1;
        END;
      END;
    ELSE
      ClearBuf( bufAddr);
    END;
  END PreFillBuffer; 


  PROCEDURE TimeCodeInit;
    (* Initialize time code generation or time code decoding, *)
    (* as desired. Generation happens on AD interrupt. *)
    (* Decoding happens when DMA buffer is split. *)
    (* Note: see end of CloseDMABuffers for generated TC final setting. *)
  BEGIN 
    (* Initialize output time code if needed *)
    SaveTCGenerating := TCI.Generating;
    IF TCI.Generating THEN
      DTimeGen.Init;
      DT2821.DAconvert(  TCI.DAChanOut, DTimeGen.NextPulse( pulseCount) );
      (* until Recording is TRUE, indicate TC is off, so DigScopD won't 
        falsely display time code number.
      *)
      TCI.Generating := FALSE; 
    ELSE
      pulseCount := MAX(CARDINAL);
      IF TCI.Decoding THEN
        DTimeDecode.Init;
        WITH DTChannels.CHI.ChannelInfo[TCI.ADChanIn] DO
          timeCodeBufOffset := OCH.splitBufOffset;
          timeCodeBufCount  := OCH.nSamplesPerBuf;
        END;
      END;
    END;
  END TimeCodeInit; 


  PROCEDURE ValidateBufferInfo;
    (* checks that DMA and FIFO buffer info is consistent. *)
    VAR
      chanSeq, fifoTot, chan : CARDINAL;
  BEGIN 
    IF COI.NDMABuffers < 3 THEN
      HALT;
    END;
    IF COI.DMABufSize MOD COI.NumChannels # 0 THEN
      HALT;
    END;
    IF COI.EffectiveBaseFreq MOD COI.NDMABufsPerSec # 0 THEN
      HALT;
    END;
    IF COI.DMABufSize DIV COI.NumChannels #
       COI.EffectiveBaseFreq DIV COI.NDMABufsPerSec
    THEN
      HALT;
    END;
    fifoTot := 0;
    chanSeq := 0;
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      WITH DTChannels.CHI.ChannelInfo[chan] DO    (* shorthand OCH *)
        IF OCH.inUse THEN
          IF DTChannels.CHI.ChanNums[chanSeq] # chan THEN
            HALT;
          END;
          INC(chanSeq);
          IF chanSeq > COI.NumChannels THEN
            HALT;
          END;
          IF OCH.sampleFreq * OCH.skipInterval #
             COI.EffectiveBaseFreq * COI.NumChannels
          THEN
            HALT;
          END;
          IF fifoTot*SampleSize # OCH.splitBufOffset THEN
            HALT;
          END;
          INC(fifoTot, OCH.nSamplesPerBuf);
        END; (* if OCH.inUse *)
      END;
    END; (* for chan *)
    IF chanSeq # COI.NumChannels THEN
      HALT;
    END;
    IF fifoTot # COI.FIFOBufSize THEN
      HALT;
    END;
  END ValidateBufferInfo; 



BEGIN (* procedure SetupDMABuffers *)
  ValidateBufferInfo;
  BacklogHandlerProc := backlogHandler;
  FileErrHandlerProc := fileErrHandler;
  SimulateDT    := simulated;
  BufWords      := COI.DMABufSize;
  DMAchan1      := DMA1;
  DMAchan2      := DMA2;
  NBuffersToRecord := nBufsToRecord;
  OvlTermProc.AllocateAuto( DMAbuffers, COI.NDMABuffers * BufArrayElemSize,
                            "DMA buf head array");
  NumDMABuffers := 0;
  FOR buf := 0 TO COI.NDMABuffers-1 DO
    IF NOT DMA.InitBuffer( DMAbuffers^[buf], BufWords) THEN
      PassError.MemoryShortage(" DMA buffers for digitization. ",
                               TRUE (*fatal*) );
      HALT;
    END;
    INC(NumDMABuffers);      (* so termProc CloseDMABuffers will work ok. *)
    PreFillBuffer;
  END;
  nextDMAbufNum    := 0;

  (* The number of recognizably filled DMA buffers (i.e. for which an
    AD interrupt has registered DMADone), plus the number of certifiably
    free buffers (see module header notes) will always sum to NumBufs - 2.
    I.e. there are always 2 buffers in the DMA pipeline, where we can't
    say that they are full but they aren't free.

    Therefore when we want to see whether there are enough DMA buffers
    to split, we will want to check that:
      NDMAsPerFIFO <= NfilledDMABufs = NumDMABuffers - 2 - NFreeDMABUfs,
    i.e. that:
      NFreeDMABufs <= NumDMABuffers - 2 - NDMAsPerFIFO.
  *)
  NFreeDMABufs   := NumDMABuffers-2;   (* # bufs empty & w/no pending DMA. *)
  MaxFreeWhenSplitable := NumDMABuffers - 2 - COI.NDMAsPerFIFO;
  ReportConstant := INTEGER(NumDMABuffers + COI.NDMAsPerFIFO) - 3;
  Backlogged := FALSE;
  SetupBothBufs;
  WarningBeepCounter := 0;

  DigOffSwitches   := SetOfChannels{};
  Recording        := FALSE;
  DigitizingDone   := FALSE;
  DMAbufferToSplit := 0;
  NBuffersRecorded := BufferCount0;
  SeqOfLastSplit   := BufferCount0;
  OvlTermProc.Install( CloseDMABuffers);
  TimeCodeInit;
END SetupDMABuffers; 


PROCEDURE CloseDMABuffers;
  (* Deallocate all memory for DMA buffers and pointers. *)
  (* Also ensure that TC signal is left at zero at end of run. *)
  VAR
    i : CARDINAL;
BEGIN 
  Speaker.StopNoise;
  IF DMAbuffers # NIL THEN
    FOR i := 0 TO NumDMABuffers-1 DO
      DMA.DiscardBuffer( DMAbuffers^[i]);
    END;
    DMAbuffers := NIL;
  END;
  IF SaveTCGenerating THEN
    DT2821.DAconvert(  TCI.DAChanOut, TCI.NonPulse );
  END;
END CloseDMABuffers; 



PROCEDURE CheckWarningBeep;
  (* If the beep is on, turn it off. Otherwise, if time is tight,
    check if we've warned recently; if not, turn beep on.
  *)
BEGIN
  IF WarningBeepCounter = 0 THEN
    Speaker.StopNoise;
    WarningBeepCounter := NumDMAsBetweenBeeps;
  ELSIF NOT DTDigIO.TimeAvailable THEN
    DEC( WarningBeepCounter);
    IF WarningBeepCounter = 0 THEN
      Speaker.StartNoise( WarningBeepFreq);
    END;
  END;
END CheckWarningBeep;




PROCEDURE IncrementBufferCounts;
  (* Called via AD ISR only (including when handling AD Error).
     Adjust NFreeDMABufs, TimeAvailable, ReadyToSplit, DBuffersDigitized,
     and NBuffersRecorded.
     Note: TimeAvailable can only get worse here (i.e. go false).
     (Note that ReadyToSplit is only used in proc OutputSplitBuf. It is used
     there as a rough indicator that time is passing, so should monitor.
     So it is irrelevant if no time available.)
  *)
BEGIN
  IF Recording THEN
    INC( NBuffersRecorded);
    IF NBuffersRecorded >= NBuffersToRecord THEN
      DigitizingDone := TRUE;
    END;
  END;
  DEC( NFreeDMABufs);
  IF NFreeDMABufs < 0 THEN
    Backlogged := TRUE;
  ELSIF DTDigIO.TimeAvailable THEN
    IF NFreeDMABufs <= MinFreeBufsForComfort THEN
      DTDigIO.TimeAvailable := FALSE;
    ELSIF NFreeDMABufs <= MaxFreeWhenSplitable THEN
      ReadyToSplit := TRUE;
    END;
  END;
END IncrementBufferCounts;


PROCEDURE CheckTimeCodeGeneration;
  (* Called via AD ISR only. *)
BEGIN
  IF Recording THEN
    (* start new time code output pulse if needed *)
    DEC( pulseCount);
    IF pulseCount=0 THEN
      IF SaveTCGenerating THEN
        (* change the time code output signal level and reset pulse count. *)
        DT2821.DAconvert(  TCI.DAChanOut, DTimeGen.NextPulse( pulseCount) );
      ELSE
        pulseCount := MAX(CARDINAL);
      END;
    END;
  END;
END CheckTimeCodeGeneration;



PROCEDURE HandleFullBuffer( bufB : BOOLEAN) : BOOLEAN;
  (* called from the DT2821 Interrupt Service Routine when each DMA *)
  (* buffer has been filled. Main task is to set up the next DMA channel. *)
BEGIN 
  IF lastBufB=bufB THEN
    HALT;                    (* parity of DMA channels is off. *)
  END;
  lastBufB := bufB;          (* just a reliability check. *)

  IncrementBufferCounts;     (* decrements NFreeDMABufs et al. *)

  (* see which DMA channel we are on. If on Buffer B, set first channel *)
  IF bufB THEN
    SetupBuf( DMAchan1);
  ELSE
    SetupBuf( DMAchan2);
  END;

  CheckTimeCodeGeneration;
  CheckWarningBeep;

  RETURN TRUE;
END HandleFullBuffer; 



PROCEDURE ResetDMABuffers;
  (* Assign the next two DMA buffers to the DMA channels. Used when
    digitization has been restarted in mid-run.
    This is called from the ADError handler in PDIMain. This handler is
    called just after the AD board has been stopped, just before it
    is restarted. See AD Error notes in this module's header.
  *)
  VAR
    prevDMAbufNum : CARDINAL;
    pBuf : ADDRESS;
    nToAccept : CARDINAL;

BEGIN
  nToAccept := 2;
  REPEAT
    (* Was last buffer touched? If it was touched,
       then we accept "nToAccept" buffers as full. 
    *)
    prevDMAbufNum := (nextDMAbufNum + NumDMABuffers - 1) MOD NumDMABuffers;
    pBuf := DMAbuffers^[prevDMAbufNum].addr;
    IF CARDINAL(pBuf^) = NotASampleValue THEN
      (* the prev buffer was never used, so let's recycle it. *)
      nextDMAbufNum := prevDMAbufNum;
      DEC(nToAccept);
    ELSE
      (* yes, it was touched, so we accept this and all others before it. *)
      WHILE nToAccept > 0 DO
        IncrementBufferCounts;     (* decrements NFreeDMABufs. *)
        CheckTimeCodeGeneration;
        DEC(nToAccept);
      END;
    END;
  UNTIL nToAccept = 0;
  SetupBothBufs;
END ResetDMABuffers;



PROCEDURE CloseSplitBufs;
  (* Deallocate the Split Buffers. Normally done automatically. *)
  (* Note; ok if called twice; second call will have no effect. *)
BEGIN 
  FIFOBuffers.DisposeList( SplitBufs);
END CloseSplitBufs; 


PROCEDURE SetupSplitBuffers( fewest, most : CARDINAL);
  (* Allocate the Split Buffers (next stage after DMA buffers.) *)
BEGIN 
  NSplitBuffersWritten := BufferCount0;
  IF BufWords=0 THEN
    HALT;                    (* programming sequence error. *)
  END;
  FIFOBuffers.InitList( SplitBufs, COI.FIFOBufSize * SampleSize);
  OvlTermProc.Install( CloseSplitBufs);
  IF NOT FIFOBuffers.AddBufsToList( SplitBufs, fewest-1) THEN
    PassError.MemoryShortage("required FIFO buffers. ", TRUE (*fatal*) );
    HALT
  END;
  SetupOptionalSplitBuffers( most);
END SetupSplitBuffers; 


PROCEDURE SetupOptionalSplitBuffers( mostTotal : CARDINAL);
  (* Allocate as many additional split buffers as possible, up to *)
  (* specified total number, but no error if can't find any. *)
  VAR
    dumbool : BOOLEAN;
    nSplitAlready : CARDINAL;
BEGIN 
  nSplitAlready := FIFOBuffers.NumBufsInList( SplitBufs);
  IF nSplitAlready < mostTotal THEN
    dumbool := FIFOBuffers.AddBufsToList( SplitBufs, mostTotal-nSplitAlready);
  END;
END SetupOptionalSplitBuffers; 


PROCEDURE StartRecording;
  (* Says that henceforth, digitized data should not only be split,
    but should be written to disk. Also resets buffer counts to zero.
    Henceforth, checks digi buf count against nBufsToRecord, and will
    set DigitizingDone when the count is reached.

    Note: this was written such that if it is called before digitizing
    actually begins, then the effect is the same (on all vars except
    Recording, of course) as if it had not been called, i.e. all will
    be the same as in previous version in which Recording was (implicitly)
    always on.
  *)
  VAR
    nFilledBufs : CARDINAL;
BEGIN
  (* If there are any unsplit DMA buffers, skip over them. *)
  DISABLE;      (* critical section. *)
    (* Note that NFreeDMABufs can never get larger than NumDMABuffers - 2 *)
    nFilledBufs  := INTEGER(NumDMABuffers) - 2 - NFreeDMABufs;
    NFreeDMABufs := NumDMABuffers - 2; (* so nFilled (implicit) becomes 0 *)
    ReadyToSplit := FALSE;
    Backlogged   := FALSE;
  ENABLE;
  DMAbufferToSplit := (DMAbufferToSplit + CARDINAL(nFilledBufs)) MOD
                      NumDMABuffers;
  Recording := TRUE;
  FIFOBuffers.Reset( SplitBufs);
  SeqOfLastSplit   := BufferCount0;
  TCI.Generating   := SaveTCGenerating;
END StartRecording;


PROCEDURE SplitDMABuffers( pOut : PassTypes.PSamples);
  (* Local procedure (called only from AllDMABuffersSplit.)
    Splits 1 or more (whole) DMA buffers, to fill a single FIFO buffer.
    Reorders digitized samples. For example, if sample rates are 2, 1, & 4.
    Then the input samples are: abc abc abc abc abc abc abc abc
    and the output samples are aaaa bb cccc cccc (spaces for readability).
  *)
  VAR
    chanSeq, chan : PassTypes.ChannelRange;
    pIn : PassTypes.PSamples;
    dmaCount, iIn, iOut, interval  : CARDINAL;
    chanPos   : ARRAY PassTypes.ChannelRange OF
      RECORD
        CP : (* shorthand *)
          RECORD
            nextInDMA  : CARDINAL; (* index to sample to use in next DMA buf *)
            nextInFIFO : CARDINAL; (* indx where sample will go in nxt FIFObuf*)
            skip       : CARDINAL; (* interval between used samples in DMAbuf *)
            isOff      : BOOLEAN;  (* force this channel to baseline volts? *)
          END;
      END;
BEGIN 
  FOR chanSeq := 0 TO COI.NumChannels-1 DO
    chan     := DTChannels.CHI.ChanNums[chanSeq];
    WITH chanPos[chanSeq] DO
      CP.isOff      := chan IN DigOffSwitches;
      CP.nextInDMA  := chanSeq;
      WITH DTChannels.CHI.ChannelInfo[ chan] DO
        CP.nextInFIFO := OCH.splitBufOffset DIV SampleSize;
        CP.skip       := OCH.skipInterval;
      END;
    END;
  END;
  (* The point of the following is to treat the multiple DMA buffers as
    completely contiguous, while splitting their contents into a single
    FIFO buffer. Each DMA buffer contains an integer number of sets of
    DIGITIZED samples; however, it does not, in general, contain an integer
    number of sets of REQUESTED samples. Thus the samples that will be used
    do not start at the same position in each DMA buffer.
  *)
  FOR dmaCount := 1 TO COI.NDMAsPerFIFO DO
    pIn := PassTypes.PSamples(DMAbuffers^[ DMAbufferToSplit].addr);(****COERCE*)
    DMAbufferToSplit := (DMAbufferToSplit + 1) MOD NumDMABuffers;
    FOR chanSeq := 0 TO COI.NumChannels-1 DO
      WITH chanPos[chanSeq] DO         (* shorthand CP *)
        iIn := CP.nextInDMA;
        iOut:= CP.nextInFIFO;
        interval := CP.skip;
        (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)
        IF CP.isOff THEN
          WHILE iIn < BufWords DO
            pOut^[iOut] := BaselineSample;
            INC(iIn, interval);
            INC(iOut);
          END;
        ELSE
          WHILE iIn < BufWords DO
            pOut^[iOut] := pIn^[iIn];
            INC(iIn, interval);
            INC(iOut);
          END;
        END;
        (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)
        CP.nextInDMA  := iIn - BufWords;
        CP.nextInFIFO := iOut;
      END;
    END; (* for chanSeq *)
    DISABLE;                 (* critical section for NFreeDMABufs. *)
      INC(NFreeDMABufs);
    ENABLE;
  END; (* for dmaCount *)
  IF iOut > COI.FIFOBufSize THEN
    HALT;
  END;
END SplitDMABuffers; 



PROCEDURE AllDMABuffersSplit() : BOOLEAN;
  (* Split all filled DMA buffers if possible. If not possible because no *)
  (* available split (destination) buffers, then return FALSE, even if *)
  (* some buffers were successfully split. *)
  (* RETURNS TRUE if there are no unsplit buffers left at time of return. *)
  (* If splitting happens, sets DTAnalysis.AnalHasCaughtUp= FALSE *)

  PROCEDURE ReportBacklog;
    (* Calculate and report the number of the DMA buffer (relative to the
      start of the night) that was to have been split.
    *)
    VAR
      bufNum : BufferCount;
  BEGIN
    DISABLE; (* critical section for NBuffersRecorded and NFreeDMABufs. *)
      IF Recording THEN
        bufNum := 
          NBuffersRecorded + VAL(BufferCount, NFreeDMABufs - ReportConstant);
      ELSE
        bufNum := BufferCount0;
      END;
      (* Note: ReportConstant := NumDMABuffers + NDMAsPerFIFO - 3;
      Example: 
          NFreeDMABufs is initialized to: NumDMABuffers - 2
          So before split it equals:      NumDMABuffers - 2 - NBuffersRecorded
          And after the first split, equals:
                NumDMABuffers - 2 - NBuffersRecorded + NDMAsPerFIFO
              = ReportConstant + 1 - NBuffersRecorded
         so bufNum := NBuffersRecorded + NFreeDMABufs - ReportConstant = 1
         And for each DMA buffer that has been split, NFreeBuffers is one
         bigger, so bufNum is also.
         **** I'm not confident that this calculation is necessarily correct
         ***  now that it uses NBuffersRecorded instead of NBuffersDigitized.
      *)
    ENABLE;
    BacklogHandlerProc( bufNum);
  END ReportBacklog;


  PROCEDURE FillOneFIFOBuf;
    VAR
      pOut     : PassTypes.PSamples;
  BEGIN
    FIFOBuffers.TakeFreeBuf( SplitBufs, pOut);
    IF Backlogged THEN
      DMAbufferToSplit := 
        (DMAbufferToSplit + COI.NDMAsPerFIFO) MOD NumDMABuffers;
      DISABLE;             (* critical section; interrupts must be off *)
        INC(NFreeDMABufs  , COI.NDMAsPerFIFO);
      ENABLE;
    ELSE
      SplitDMABuffers( pOut);
    END;
    IF Backlogged THEN
      ReportBacklog;
      LowLevel.FillWord(pOut, COI.FIFOBufSize, BaselineSample);
    END;
    DISABLE;    (* critical section for NFree, TimeAvail, and Backlogged. *)
      IF NFreeDMABufs >= 0 THEN
        Backlogged := FALSE;
        IF NFreeDMABufs > MinFreeBufsForComfort THEN
          DTDigIO.TimeAvailable := TRUE;
        END;
      END;
    ENABLE;

    IF TCI.Decoding THEN
      DTimeDecode.Analyze( ADDRESS(pOut) + timeCodeBufOffset, timeCodeBufCount);
    END;
    FIFOBuffers.FreeBufIsFilled(SplitBufs);
  END FillOneFIFOBuf;

BEGIN 
  LOOP
    IF NFreeDMABufs > MaxFreeWhenSplitable THEN
      RETURN TRUE;           (* too few DMA bufs filled to split. *)
    ELSIF NOT FIFOBuffers.FreeBufAvailable( SplitBufs) THEN
      RETURN FALSE;          (* no FIFO bufs free to split into. *)
    ELSE
      FillOneFIFOBuf;
      INC( SeqOfLastSplit);
      IF Recording THEN
        DTAnalysis.AnalHasCaughtUp := FALSE;
      END;
    END;
  END; (* loop  *)
END AllDMABuffersSplit; 




PROCEDURE SplitAndOutput;
  (* External procedure. *)
  (* Split all DMA buffers, and try to output a buffer. *)
  (* Note: will write more than one buffer if necessary to make the *)
  (* room to split all DMA buffers. *)
  VAR
    nextOutputChan: CARDINAL;  (* used in OutputSplitBuf for postponements *)
    pSplitBuf : ADDRESS;
    allSplit : BOOLEAN;

  PROCEDURE OutputSplitBuf( pSplitBuf : ADDRESS) : BOOLEAN;
    (* Given a split buffer, compress and output all the channels in it. *)
    (* Note: "output" means add to output buffer; actually writes when full. *)
    (* Returns FALSE when all channels were not actually compressed because *)
    (* a pause was needed to split more and/or monitor etc. In this case, *)
    (* the var nextOutputChan will have been set to the next chan to resume *)
    (* compress and output at. *)

    VAR
      channel   : PassTypes.ChannelRange;
      tryToMonitor : BOOLEAN;
      fileErr : StringIO.ErrorMessage;
  BEGIN 
    (* If not allSplit, it is because we weren't able to split any more
      because of having no free FIFOs, i.e. we are behind on output.
      So don't even think about stopping to monitor until we get this
      entire buffer output. 
      
      If allsplit, then a moment ago, almost all DMA buffers were free,
      so we certainly have TimeAvailable, don't even need to check it.

      If ReadyToSplit goes true in the course of the loop, then we want
      to stop and monitor, because it signals the passage of a FIFO buf
      interval, and we want to keep the display fresh.

    *)
    tryToMonitor := allSplit AND PDIMenus.MonitorActive;
    ReadyToSplit := FALSE;      (* will only be checked if tryToMonitor *)
    FOR channel := nextOutputChan TO PassTypes.MaxChanNum DO
      WITH DTChannels.CHI.ChannelInfo[channel] DO
        IF OCH.saveDigData THEN
          IF DTCompress.Compress( channel, pSplitBuf+OCH.splitBufOffset,
                                 OCH.nSamplesPerBuf, fileErr)
          THEN
            (**** TEMPORARY: *)
            DTCheckSums.SetCheckSum( channel, pSplitBuf+OCH.splitBufOffset,
                             OCH.nSamplesPerBuf);
          ELSE
            (* File output error; Don't try to write here any more. *)
            OCH.saveDigData := FALSE;
            FileErrHandlerProc( channel, NSplitBuffersWritten + 1L, fileErr);
          END;
          IF tryToMonitor AND ReadyToSplit THEN
            (* Time has passed; let's update the display if we can. *)
            IF DTDigIO.TimeAvailable THEN
              (* now go split and monitor, then come back to output next chan *)
              nextOutputChan := channel+1;
              RETURN FALSE;
            END;
            (* whoops, somehow we've run out of time; don't try to monitor! *)
            tryToMonitor := FALSE;
          END;
        END;
      END; (* with *)
    END; (* for *)
    RETURN TRUE;
  END OutputSplitBuf; 

BEGIN 
  nextOutputChan := 0;
  REPEAT
    allSplit := AllDMABuffersSplit();       (* Split all DMAs if possible. *)
    IF allSplit AND PDIMenus.MonitorActive THEN
      DTMonitor.CheckMonitor;        (* keep monitor display smooth. *)
    END;
    IF  FIFOBuffers.GetBufferToFree( SplitBufs, pSplitBuf) THEN
      IF NOT Recording OR OutputSplitBuf( pSplitBuf) THEN
        (* The whole FIFO buffer has been output. *)
        nextOutputChan := 0;
        FIFOBuffers.MakeBufferFree(SplitBufs);
        INC( NSplitBuffersWritten);
      ELSE
        (* We didn't finish outputting this FIFO buffer. *)
        FIFOBuffers.DontMakeBufferFreeYet( SplitBufs);
        allSplit := FALSE;   (* ensures we repeat the loop. *)
      END;
    END;
    (* We can only leave the REPEAT loop when
        1) all DMA bufs were split and
        2) either all FIFOs have been written, or one was totally written. 
    *)
  UNTIL allSplit;
END SplitAndOutput; 


PROCEDURE NotifyWhichChansAreOff( offSwitches : SetOfChannels);
  (* Instructs this module which channels should be turned off temporarily.
    All the rest are on.
  *)
BEGIN
  DigOffSwitches := offSwitches;
END NotifyWhichChansAreOff;


PROCEDURE ReportWhichChansAreOff( VAR offSwitches : SetOfChannels);
  (* Tell the caller which dig chans have digitization turned off temporarily *)
  
BEGIN
  offSwitches := DigOffSwitches;
END ReportWhichChansAreOff;


BEGIN  (* module DTDMABuffers *)
  BufWords   := 0;
  DMAbuffers := NIL;
END DTDMABuffers. (* implementation module *)
(* CRC = 08884; 95 02 16 20 26 50 *)
