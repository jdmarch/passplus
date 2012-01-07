IMPLEMENTATION MODULE DTAnalysis;
(*
Copyright (c) Delta Software, 1988-1995. All rights reserved.
System:     PASS Digitization
Last Edit:  February 18, 1995 8:24 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Does the analysis of the digitized data, real time or as soon
  thereafter as possible.
  As now implemented, the priority is to get the analysis done on 
  the early channels. If this means delaying, ignoring, or even 
  cancelling the analysis on some channels, so be it; the first channels 
  will be analyzed as close to real time as possible. 
  This way, even if the run is cancelled after digitization is complete, 
  at least some channels will have been fully analyzed, not truncated. 
  It may also help make the analysis output files less fragmented.

  Note: this module simply sets up the analysis; it calls on lower level
  modules to do the period/amplitude or other analyses.

Revision History:
  May 16-19, 1988 - first draft
  May 25, 1988 - replace PercentAnal with AnalStatus.
    change analysis interface with ReadData, to prevent long delays reading.
    New offLineStatus.
  July 8, 1988 - AnalyzeAllSamples call Analyze with digChan, not anChan ****
  July 11, 1988 - don't go through analysis ops for channels not analyzed!
     Crude adjustment in AnalStatus. Call InitPan.
  October 31, 1989 - fix bug; OffLineBufP was being used as if it were
    laid out like a FIFObuf, but it was sized like a disk buf. Now, we
    will use and size it like a 1-channel piece of a FIFO buf.
    In the process, remove InitAnalysis param.
  November 14, 1989 - adjust AnalStatus to remove spurious "0 chans done":
    Use an explicit check whether CheckAnalysis has been called.
  November 16, 1989 - prevent CheckAnalysis from hogging too much consecutive
    time: check KeyCheck and MonitorActive before looping.
    Use new SeqOfLastSplit instead of FIFOBuffers.SequenceOfLastFilled.
    Change CheckAnalysis and change AnalyzeAllSamples to AnalyzeOneChanBuf,
    so that they will not loop, but will return after each piece of analysis,
    so that other processes will have more opportunity to run.
  November 19-21, 1989 Further simplification; move more checking up a level.
    Export AnalHasCaughtUp; CheckAnalysis+AnalyzeOneChanBuf becomes simpler
    AnalyzeSome, only called when NOT AnalHasCaughtUp.
  November 23, 1989 - DTDigIO.SplitAndOutput now does not return bool.
  December 2, 1989 - add TotChanBufsAnalyzed.
  January 27, 1990 - add calls to CleanupInitPan;
  February 2, 1990 - in AnalyzeSome, check for no analysis at all.
  February 11, 1990 - add offLineDataAvail, because if dig data is not
    being saved (or is being saved to tape?) then can't reread it real time.
    Also adjust AnalStatus not to count as done, cancelled channels.
  August 30, 1990 - change DTChannels references to include qualifier .CHI.
    remove some '88-'89 comments
  October 21, 1990 - include .OCH qualifier in DTChannels references.
  November 2, 1990 - use PDITermProc instead of RTSMain.

  February 6, 1991 - import SplitAndOutput from DTDMABuffers, not DTDigIO.
  February 14, 1991 - use new OCH.doAnalysis instead of calibScale.
  February 15, 1991 - move call to CheckCheckSums from DTPAN to here (2x)
  February 15, 1991 - if DTDigIO.ReadData returns false, just cancel channel.
  March 9-12, 1991 - when all chans analyzed, reset analChan to 0 before
    returning, to avoid error when AnalyzeSome re-called when there's no more
    to analyze. Qualify imports.
  March 13, 1991 - replace PDITermProc with OvlTermProc.
  April 21, 1991 - change DTDMABuf.DMAHasFreeTime to DTDigIO.TimeAvailable.
  October 18, 1991 - in AnalyzeSome, set AnalHasCaughtUp true when no analysis.
  October 25, 1991 - when no channels being analyzed, prevent div0 in initanal.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Qualify PassTypes imports.
  December 16, 1992 - show channel number during initialization.
  February 16-18, 1995 - add proc RegisterAnalErrorProc; call error proc
    when DTPAN returns file error.
    Eliminate tryToReadOnLine: it's been feckless since rev 1.16 (2/15/91).
  February 18, 1995 - add proc ReportIfChanAnalActive. Add CAI qualifier
    to ChannelAnalInfoType.
*)
FROM SYSTEM  IMPORT ADDRESS;
IMPORT Numbers, Numbers2, StringIO;

IMPORT DTChannels, DTCheckSums, DTDMABuffers, OvlTermProc, DTPAN,
  PassError, DTDigIO, FIFOBuffers, PassTypes;

TYPE
  ChannelAnalInfoType =
    RECORD CAI: RECORD 
      (* The following are taken direct from ChannelInfo; they don't change *)
      digChan           : PassTypes.ChannelRange;(*Digitization channel number*)
      samplesPerBuf     : CARDINAL;    (* n samples for channnel in FIFObuf.*)
      bufOffset         : CARDINAL;    (* offset for channel in buffers. *)
      (* The following describe the changing state of analysis of channel. *)
      nxtBufToAnalyze   : DTDMABuffers.BufferCount;
                                       (* seq num (1+) of next to analyze *)
      sampleNumber      : PassTypes.SampleCount;(*num (0+) of 1st samp in buf*)
      channelCancelled  : BOOLEAN;     (* analysis on this channel stopped. *)
      offLineDataAvail  : BOOLEAN;     (* when not in mem, can still get? *)
    END; END;

VAR
  NumChannelsToAnalyze : [0..PassTypes.MaxNumChans];
  PercentFactor   : REAL;    (* 100/samples to analyze per buffer *)
  OffLineBufP     : PassTypes.PSamples; (* ptr to static off line data buf, *)
    (* which holds the equivalent of 1 channel's data from 1 FIFO buffer. *)
  OffLineBufSize  : CARDINAL;          (* size of static off line buf *)
  TotSamplesAnalyzed  : PassTypes.SampleCount;(* running total of all samples*)
  PrevLastSplit   : DTDMABuffers.BufferCount; 
                                       (* sequence num of last split buf *)
  analWasChecked  : BOOLEAN;           (* helps tell status of analysis *)
  analChan        : [0..PassTypes.MaxNumChans];  (* chan analyzed. *)
  nChansCaughtUp  : [0..PassTypes.MaxNumChans];  (* # channels fully analyzed*)

  ChannelAnalInfo : ARRAY PassTypes.ChannelRange OF ChannelAnalInfoType;

  AnalErrorHandler : FileErrHandlerType;


PROCEDURE InitAnalysis;
  (* External procedure, initializes the analysis information. *)
  VAR
    chan : PassTypes.ChannelRange;
    anChan : [0..PassTypes.MaxNumChans];
    totSamps, maxSamplesPerBuf : CARDINAL;
BEGIN
  TotChanBufsAnalyzed  := DTDMABuffers.BufferCount0;
  TotSamplesAnalyzed   := PassTypes.SampleCount0;
  PrevLastSplit        := DTDMABuffers.BufferCount0;
  AnalHasCaughtUp      := TRUE;
  analWasChecked       := FALSE;
  analChan             := 0;
  nChansCaughtUp       := 0;
  totSamps             := 0;
  anChan               := 0;
  maxSamplesPerBuf     := 0;

  PassError.DisplayCountMsg( "Opening analysis output file for channel","","");
  FOR chan := 0 TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO
      IF OCH.inUse AND OCH.doAnalysis THEN
        PassError.DisplayCount( chan);
        WITH ChannelAnalInfo[anChan] DO
          CAI.digChan         := chan;
          CAI.samplesPerBuf   := OCH.nSamplesPerBuf;
          CAI.bufOffset       := OCH.splitBufOffset;
          CAI.nxtBufToAnalyze := VAL(DTDMABuffers.BufferCount,1);
          CAI.sampleNumber    := PassTypes.SampleCount0;
          CAI.channelCancelled:= NOT DTPAN.InitPan( chan);
          CAI.offLineDataAvail:= OCH.saveDigData;
          IF NOT CAI.channelCancelled THEN
            INC( totSamps, CAI.samplesPerBuf);
            maxSamplesPerBuf := Numbers.Max( CAI.samplesPerBuf,
                                             maxSamplesPerBuf);
          END;
        END;
        INC(anChan);
      END;
    END;
  END; (* for chan *)
  DTPAN.CleanupInitPan;
  PassError.StopWaitingPlease;

  OffLineBufSize := 2* maxSamplesPerBuf;
  OvlTermProc.AllocateAuto( OffLineBufP, OffLineBufSize, 
           "Buffer for rereading from digitized data file. ");

  NumChannelsToAnalyze := anChan;
  IF totSamps = 0 THEN
    (* will happen if there are no channels to be analyzed. *)
    PercentFactor := 0.0;
  ELSE
    PercentFactor := 100.0 / FLOAT(totSamps);
  END;
END InitAnalysis;


PROCEDURE RegisterAnalErrorProc( errProc : FileErrHandlerType);
  (* tell DTAnalysis what proc should handle output errors during analysis. *)
BEGIN
  AnalErrorHandler := errProc;
END RegisterAnalErrorProc;




PROCEDURE AnalyzeSome;
  (* Performs another chunk of analysis (as time permits). *)
  (* Should only be called when AnalHasCaughtUp is false. *)

  (* Early channels are always analyzed before later channels. Thus when the
    last channel has been fully analyzed, we know that all channels have been.
    If a block is no longer available, it will be read and decompressed from
    the output file. This may take several calls to AnalyzeSome to complete.
    Updates in ChannelAnalInfo: CAI.sampleNumber,CAI.nxtBufToAnalyze.
  *)
  VAR 
    bufP : PassTypes.PSamples; (* will point to a FIFO buffer if on line. *)
    fileError : StringIO.ErrorMessage;
    analOK    : BOOLEAN;

BEGIN
  analWasChecked := TRUE;    (* so status will know we are keeping up. *)
  IF NumChannelsToAnalyze = 0 THEN
    AnalHasCaughtUp := TRUE;
    RETURN;
  END;
  IF PrevLastSplit < DTDMABuffers.SeqOfLastSplit THEN
    analChan := 0;  (* new split data exist, so restart with first channel. *)
    nChansCaughtUp := 0;
  END;
  PrevLastSplit := DTDMABuffers.SeqOfLastSplit;

  (* Find next channel that is not all analyzed. *)
  WHILE  ChannelAnalInfo[ analChan].CAI.channelCancelled OR
        (ChannelAnalInfo[ analChan].CAI.nxtBufToAnalyze > PrevLastSplit)
  DO
    IF NOT ChannelAnalInfo[ analChan].CAI.channelCancelled THEN
      INC( nChansCaughtUp);
    END;
    INC(analChan);
    IF analChan = NumChannelsToAnalyze THEN
      (* all data have been analyzed. *)
      analChan := 0;      (**** ADDED 3/9/91. POSSIBLE SIDE EFFECTS?? *)
      AnalHasCaughtUp := TRUE;
      RETURN;
    END;
  END;

  (* Channel #analChan has unanalyzed data; try to find and analyze it. *)
  WITH ChannelAnalInfo[ analChan] DO
    IF FIFOBuffers.GetBufferBySequence( DTDMABuffers.SplitBufs,
                                        CAI.nxtBufToAnalyze, bufP)
    THEN
      (* buffer is still available on line, can be analyzed immediately. *)
      DTCheckSums.CheckCheckSum( CAI.digChan, 
                                 ADDRESS(bufP) + CAI.bufOffset, 
                                 CAI.samplesPerBuf);
      analOK := DTPAN.Analyze( CAI.digChan, ADDRESS(bufP) + CAI.bufOffset, 
                               CAI.samplesPerBuf, fileError);
      FIFOBuffers.ReleaseBuffer( DTDMABuffers.SplitBufs);
      IF NOT analOK THEN
        AnalErrorHandler( CAI.digChan, CAI.nxtBufToAnalyze, fileError);
        CAI.channelCancelled := TRUE;
        RETURN;
      END;
    (* Buffer is not available on line; try to read it from disk. *)
    ELSIF NOT ( CAI.offLineDataAvail AND
         DTDigIO.ReadData( CAI.digChan, CAI.sampleNumber, CAI.samplesPerBuf,
                           OffLineBufP)
              )
    THEN
      CAI.channelCancelled := TRUE;        (* sorry, can't keep up. *)
      RETURN;
    ELSE
      (* Successfully read from disk and decompressed. Before analyzing, *)
      (* ensure that we don't cause a DMA backlog during this delay *)
      IF NOT DTDigIO.TimeAvailable THEN
        DTDMABuffers.SplitAndOutput;
      END;
      DTCheckSums.CheckCheckSum( CAI.digChan, OffLineBufP, CAI.samplesPerBuf);
      analOK := DTPAN.Analyze( CAI.digChan, OffLineBufP, CAI.samplesPerBuf, 
                               fileError);
      IF NOT analOK THEN
        AnalErrorHandler( CAI.digChan, CAI.nxtBufToAnalyze, fileError);
        CAI.channelCancelled := TRUE;
        RETURN;
      END;
    END; (* if *)

    (* Analysis was successfully done, whether online or off. *)
    INC( CAI.sampleNumber, CAI.samplesPerBuf);
    INC( TotSamplesAnalyzed, CAI.samplesPerBuf);
    INC( CAI.nxtBufToAnalyze);
    INC( TotChanBufsAnalyzed);
  END; (* with ChannelAnalInfo *)
END AnalyzeSome;


PROCEDURE AnalStatus( VAR numAllAnal, percentAnal : CARDINAL);
  (* Report # of channels that are fully analyzed, and  *)
  (* what percent of all analyzeable digitized data *)
  (* has actually been analyzed. *)
  (* = 100/(samples/buf) * samplesAnalyzed / nbufs = 100*analyzed/digitized *)
BEGIN
  IF DTDMABuffers.SeqOfLastSplit = DTDMABuffers.BufferCount0 THEN
    percentAnal := 0;
  ELSE
    percentAnal := TRUNC( 0.5 + 
     PercentFactor * Numbers2.FloatLongInt( TotSamplesAnalyzed) /
     Numbers2.FloatLongInt(DTDMABuffers.SeqOfLastSplit));
  END;
  numAllAnal := nChansCaughtUp;
  (* If there has not been time to call AnalyzeSome recently, *)
  (* then nChansCaughtUp no longer tells us how many channels are analyzed: *)
  IF analWasChecked THEN
    analWasChecked := FALSE;
  ELSIF NOT AnalHasCaughtUp THEN
    numAllAnal := 0;
  END;
END AnalStatus;


PROCEDURE ReportIfChanAnalActive( chan : PassTypes.NativeChanRange) : BOOLEAN;
  (* Report whether analysis is (still) active on this channel. *)
  VAR
    analChan : CARDINAL;
BEGIN
  IF NumChannelsToAnalyze # 0 THEN
    FOR analChan := 0 TO NumChannelsToAnalyze-1 DO
      WITH ChannelAnalInfo[ analChan] DO
        IF CAI.digChan = chan THEN
          RETURN NOT CAI.channelCancelled;
        END;
      END;
    END;
  END;
  RETURN FALSE;
END ReportIfChanAnalActive;


END DTAnalysis. (* implementation module *)
(* CRC = 52511; 95 02 18 20 24 20 *)
