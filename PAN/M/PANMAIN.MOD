IMPLEMENTATION MODULE PANMain;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 29, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Permits either overlaid or non-overlaid version of PassAnalysis.
  When overlays are used, AnalysisControl is called with a TRUE argument
  which causes it to load suboverlays.  When linked to a stand-alone
  main program, it is called with FALSE, and the main program must
  already have linked in all the overlaid code.

  All analysis output is initialized, and all dig input files are opened;
  then the channels are analyzed one at a time.

Revision History:
  February 13-15, 1991 - new
  February 20, 1991 - remove temporary defaults for dig start time & duration.
  March 12-13, 1991 - decode TC channel, calling DTimeDecode. Use OvlTermProc.
  March 17, 1991 - analyze in chunks of 2000, not 4000 (response time slow.)
  March 18, 1991 - adjust percent completed when we learn run is shorter.
  April 26, 1991 - don't reset SetupOkSwitch if only testing.
  April 27, 1991 - disable memory avail key while keyprocess is active;
    it needs 6KB, so will overflow keyprocess stack.
  May 2, 1991 - "please wait" while closing files and terminating.
  May 3, 1991 - Set normal colors before ClearScreen.
  May 15, 1991 - add static buffer from 30 to 50K to fill most of ovl layer.
  May 27, 1991 - remove unused code for overlay call, & 2 unref'd imports.
    Call DTimeDecode.Init in a clearer location (not in InitAnalysis.)
  June 2, 1991 - adapt to change in DTConfig switch handling.
  December 30, 1991 - import & use DTForeign (DTDigIO supports foreign files.)
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  December 14, 1992 - removing spaces before please wait msg (auto center now).
  December 15, 1992 - only open DiagLog if requested.
  December 16, 1992 - Open DiagLog before OvlTermProcs.
  December 27, 1992 - use simplified PassError.PleaseWait1,2.
    Remove obsolete ref to Break2.
  January 10-11, 1993 - use NSamplesInFile to pre-compute percentage done
    factors, so don't need boolean percentAdjusted any more. Also in computing
    number of samples expected, must adjust if analysis does not start at
    beginning. Permit parallel analysis of multiple channels stored in the same
    digitized data file.
  November 13, 1993 - add calls to CheckForPirate and Corruption.
  November 15, 1993 - add DisplayCount calls during InitAnalysis.
  May 9, 1994 - at end of run, instead of turning switch off, we switch
    to ReadData (SetupDisp) mode, so we can score immediately.
  July 19, 1994 - fix bug: wantedNow is now turned on for all channels, so
    that the same setup can be used for visual scoring without repeating
    PASSDIGSetup. But this means that we have to change our method of
    determining which channels to analyze and which to ignore. As part of
    this, new internal proc AdjustChannelsWanted;
  September 8, 1994 - in non-parallel mode (i.e. native files), close each
    output file when it is done (so it will be fully network accessible).
  November 15, 1994 - call FileIO.FailAllCriticalErrors to avoid critical
    error dialog when KeyProcess is active.
  November 16, 1994 - call Critical.ChangeQueryUntilTerm instead of
    FileIO.FailAllCriticalErrors.
  November 28, 1994 - replace module DTStatus with PANStatus.
  December 22, 1994 - ClearScreen now from VWindows.
  February 12, 1995 - remove call to Critical.ChangeQueryUntilTerm, because
    critical error handler no longer is incompatible with KeyProcess.
  February 15, 1995 - if ReadData returns false, don't assume that the
    file is over: just zero-fill buffer and continue. (So we are robust
    against file errors and corruption).
  February 16-17, 1995 - DiagLog now init'd in PassBegEnd, not here.
    DTPAN.Analyze now returns an error value; so report and log error,
    and shut down the channel. ShowDosError now includes ": " implicitly.
  February 19, 1995 - err msg to log file when ReadData fails.
  March 29, 1995 - increase OvlTermProc.Init params to allow for FFT memory.
    (increase maxHandles param from 30 to 150: 32 chans * 4 handles).
  April 4, 1997 - add termproc call to CleanupInitPan, to fix leak when
    error during DTDigIO initialization.
  January 23, 2003 - if dig file errors found, tell user at end of run
    (new variable errorHappened).
  July 29, 2008 - remove overlay references.

*)
IMPORT SYSTEM;
IMPORT VWindows, UserOps, DspFiles, ScrnUtl1, LowLevel, StringIO,
  StrConv;
IMPORT KeyProcess, Numbers2, SavePMD, Timing2, OvlTermProc, DiagLog;
IMPORT DTChannels, DTConfig, DTPAN, DTPanSpecs, DTimeCode, DTDigIO,
  PassError, PanDialog, PANStatus, PassTypes, DTimeDecode, PassBegEnd,
  PGVMode;

(* imported in lieu of overlaying to ensure it is linked with DTPAN: *)
IMPORT DTPAN1;

CONST
  MaxSamplesInBuf = 2000;    (* 4000 made response time unpleasantly slow *)

VAR
  (** The following will be used by OvlTermProc. *)
  (** It should be large enough to fill most of the overlay layer. *)
  staticMem : ARRAY [1..50000] OF CHAR;
  saveMemKey : CARDINAL;

  SampleBuffer      : ARRAY [1..MaxSamplesInBuf] OF PassTypes.SAMPLE;
  pSampBuf          : PassTypes.PSamples;    (* will always ^ to SampleBuffer *)

  analInfo : ARRAY PassTypes.ChannelCount OF
    (* for each channel being analyzed: *)
    RECORD
      AI : RECORD
        sampleNumber,              (* position of next samp to be analyzed *)
        sampsRemaining : LONGINT;  (* how many more samps to analyze? *)
        chunkSize      : CARDINAL; (* analyze how many samps together? *)
        ADchanNum     : PassTypes.ChannelRange;
                         (* what is the (AD) channel number of this channel? *)
      END; (* record  *)
    END; (* record  *)
  sampsAnalyzedSoFar: LONGINT;
  percentMultiplier : REAL;
  nChansDone        : CARDINAL;
  nChansToDo        : CARDINAL;
  timeCodeChannel   : CARDINAL;        (* = MAX(CARDINAL) if none. *)
  errorHappened     : BOOLEAN;



PROCEDURE AdjustChannelsWanted;
  VAR
    chan  : CARDINAL;
BEGIN
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH. *)
      OCH.wantedNow := OCH.inUse AND OCH.saveDigData AND OCH.wantedNow AND
                       (OCH.doAnalysis OR (chan = timeCodeChannel) );
    END;
  END;
END AdjustChannelsWanted;


PROCEDURE InitAnalysis;
  CONST
    SecsPerMinute = 60L;
  VAR
    durationSecs : LONGINT;
    chan  : CARDINAL;
    nSampsWanted, nSampsAvail : LONGINT;
    totSampsExpected : LONGINT;  (* sum of individual expectations. *)
    startSampNum     : LONGINT;
BEGIN (* procedure InitAnalysis *)
  durationSecs := VAL( LONGINT, DTConfig.COI.AnalDuration) * SecsPerMinute;
  totSampsExpected   := 0L;
  sampsAnalyzedSoFar := 0L;
  nChansDone         := 0;
  nChansToDo         := 0;
  pSampBuf := PassTypes.PSamples( SYSTEM.ADR(SampleBuffer));
  PassError.DisplayCountMsg( "Opening analysis output file for channel","","");

  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH. *)
      IF OCH.wantedNow THEN
        PassError.DisplayCount( chan);
        startSampNum:= DTConfig.COI.StartAnalSecs * VAL(LONGINT,OCH.sampleFreq);
        WITH analInfo[ nChansToDo] DO  (* shorthand AI *)
          AI.sampleNumber := startSampNum;
          nSampsWanted := VAL(LONGINT, OCH.sampleFreq) * durationSecs;
          nSampsAvail := DTDigIO.NSamplesInFile( chan) - startSampNum;
          IF nSampsAvail < nSampsWanted THEN
            nSampsWanted := nSampsAvail;
          END;
          AI.sampsRemaining := nSampsWanted;
          IF nSampsWanted > 0L THEN
            IF OCH.doAnalysis AND NOT DTPAN.InitPan( chan) THEN
              OCH.wantedNow := FALSE;    (* can't analyze channel; turn off. *)
            END;
            IF OCH.wantedNow THEN
              (* either anal or time code channel: *)
              totSampsExpected := totSampsExpected + nSampsWanted;
              AI.ADchanNum := chan;
              IF DTDigIO.ParallelAccess THEN
                AI.chunkSize := OCH.nSamplesPerBuf;
              ELSE
                AI.chunkSize := MaxSamplesInBuf;
              END;
              INC(nChansToDo);
            END;
          END; (* if nSampsWanted *)
        END; (* with analInfo *)
      END; (* if OCH.wantedNow *)
    END; (* with DTChannels.CHI.ChannelInfo *)
  END; (* for chan *)
  DTPAN.CleanupInitPan;
  PassError.StopWaitingPlease;
  IF nChansToDo # 0 THEN
    percentMultiplier := 100.0 / Numbers2.FloatLongInt( totSampsExpected);
  END;
END InitAnalysis;


PROCEDURE AnalysisStatus( VAR numChansComplete, percentComplete : CARDINAL);
  (* Returns the status of analysis. Called from PANStatus (as proc var). *)
BEGIN (* procedure AnalysisStatus *)
  numChansComplete := nChansDone;
  percentComplete := TRUNC( 0.5 + Numbers2.FloatLongInt(sampsAnalyzedSoFar) *
                                  percentMultiplier);
END AnalysisStatus;


PROCEDURE AnalyzeChunk( analSeq : PassTypes.ChannelCount);
  (**** NOTE: at present this requires that time code channel precede others *)
  (* Else the time codes will not be known when the channel is analyzed. *)
  VAR
    samCount, samCountTemp : CARDINAL;
    fileError : StringIO.ErrorMessage;
    chanStr : ARRAY [0..3] OF CHAR;
BEGIN
  WITH analInfo[ analSeq] DO (* shorthand AI *)
    IF AI.sampsRemaining > VAL(LONGINT, AI.chunkSize) THEN
      samCount := AI.chunkSize;
    ELSE
      samCount := VAL(CARDINAL, AI.sampsRemaining);
      IF samCount = 0 THEN
        RETURN;                (* just in case, when parallel processing. *)
      END; (* if samCount *)
    END;
    DEC( AI.sampsRemaining, samCount);
    samCountTemp := samCount;

    IF NOT DTDigIO.ReadData( AI.ADchanNum, AI.sampleNumber, samCountTemp,
                             pSampBuf)
    THEN
      errorHappened := TRUE;
      DiagLog.MoreLog;
      DiagLog.Msg( " ...dig file error in channel ");
      DiagLog.Card( AI.ADchanNum);
      DiagLog.MsgLongEOL( " at sample number ", AI.sampleNumber);
      DiagLog.LessLog;
      IF samCountTemp < samCount THEN
        (* zero-fill the portion of the output buffer that was not filled. *)
        LowLevel.FillWord( SYSTEM.ADR(pSampBuf^[samCountTemp]),
                           samCount - samCountTemp, PassTypes.OffsetRawSample);
      END;
    END;

    INC( AI.sampleNumber, samCount);
    IF DTChannels.CHI.ChannelInfo[AI.ADchanNum].OCH.doAnalysis THEN
      IF NOT DTPAN.Analyze( AI.ADchanNum, pSampBuf, samCount, fileError) THEN
        errorHappened := TRUE;
        StrConv.CardinalToStr( AI.ADchanNum, 1, chanStr);
        PassError.Beep;
        PassError.LogNextMessage;
        PassError.ShowDosError(
          "Error writing analysis output file for channel ", chanStr,
          fileError);
        AI.sampsRemaining := 0L;       (* shut off analysis on this channel. *)
      END;
      INC(sampsAnalyzedSoFar, samCount);
      IF AI.sampsRemaining = 0L THEN
        INC(nChansDone);
      END;
    ELSE
      DTimeDecode.Analyze( pSampBuf, samCount);
    END;
  END; (* with analInfo *)
END AnalyzeChunk;


PROCEDURE Analyze();
  VAR
    parallel : BOOLEAN;
    analSeq   : PassTypes.ChannelCount;
BEGIN
  parallel := DTDigIO.ParallelAccess;
  IF parallel THEN
    analSeq  := nChansToDo;
  ELSE
    analSeq  := 0;
  END;
  WHILE nChansDone < nChansToDo DO
    IF KeyProcess.ReadyForKeyCheck THEN
      KeyProcess.KeyCheck;
      IF PanDialog.StopRequested THEN
        RETURN;
      END;
    ELSE
      IF PanDialog.MonitorActive THEN
        ; (* here update monitor *)
      ELSE
        PANStatus.ShowStatus;
      END;
      IF parallel THEN
        INC( analSeq);
        IF analSeq >= nChansToDo THEN
          analSeq := 0;
        END;
      ELSIF nChansDone > analSeq THEN
        (**** Will this ever skip over any output files? If so, the only
         *** harm will be they won't be closed until end of run. *)
        DTPAN.CloseOutputFile( analInfo[analSeq].AI.ADchanNum);
        analSeq := nChansDone;
      END;
      AnalyzeChunk( analSeq);
    END; (* if KeyProcess.ReadyForKeyCheck *)
  END; (* while *)
END Analyze;


PROCEDURE AnalysisControl( (*vestigial*) overlaid : BOOLEAN );
  (* Off-line signal analysis top level procedure.  *)
  VAR
    pirate : BOOLEAN;
    setupok : BOOLEAN;
BEGIN
  OvlTermProc.Init( staticMem, 15, 200, 150);
  OvlTermProc.Install( DTPAN.CleanupInitPan);

  (* Check that Digitization setup was completed; restore the setup specs. *)
  setupok :=
    ( DTConfig.Restore() AND
      DTChannels.Restore() AND
      (DTConfig.COI.AnalysisMode = DTConfig.Analysis) AND
      DTPanSpecs.Restore()  AND
      DTimeCode.Restore()
    );
  IF NOT setupok OR
    (DTConfig.COI.AnalDuration = 0)
  THEN
    RETURN;
  END;

  ScrnUtl1.SetNormalColors( DspFiles.MainFrame);
  VWindows.ClearScreen;
  PassError.PleaseWait1( "Initializing analysis");


  IF DTimeCode.TCI.Decoding THEN
    DTimeDecode.Init;
    timeCodeChannel := DTimeCode.TCI.ADChanIn;
  ELSE
    timeCodeChannel := MAX(CARDINAL);
  END;
  pirate := PassBegEnd.CheckForPirate();
  AdjustChannelsWanted;
  IF NOT DTDigIO.InitDigFiles() THEN
    RETURN;
  END;
  InitAnalysis;
  DTChannels.DisposeChanTemp;  (* not needed after initing DTDigIO and Anal *)

  KeyProcess.ReserveKeyProcessMem( 2500);   (**** trial; 2000 bad, 2500 ok. *)

  PANStatus.StatusInit( "AnalysisStatus", AnalysisStatus);
  (* To avoid KeyProcess freezeup: *)
  Timing2.ResetTimer();
  saveMemKey := UserOps.TimeKey;
  UserOps.TimeKey := 0FFFFH;  (* disable to prevent KeyProcess stack overflow *)
  KeyProcess.BeginKeyProcess( PanDialog.DialogManager);
  PANStatus.StatusBegin;

  IF pirate THEN PassError.Corruption END;

  SavePMD.Install;

  errorHappened := FALSE;
  Analyze;                  (** ** This where it all happens, folks ** **)
  PanDialog.EndDialogManager;
  PassError.PleaseWait1( "Cleaning up after analysis");
  UserOps.TimeKey := saveMemKey;  (* restore *)
  IF errorHappened THEN
    PassError.MessageBox1(
      "There were file errors during analysis. Please see PASS.LOG for details");
  END; (* if *)

  (* Successful run, so (unless testing) we switch into readData mode: *)
  IF NOT DTConfig.COI.Testing THEN
    DTConfig.COI.AnalysisMode := DTConfig.ReadData;
    DTConfig.Save;           (* turns switch on also. *)
    PGVMode.genVMode := PGVMode.SetupDisp;
    PGVMode.SaveGenVMode;
  END;
END AnalysisControl;

END PANMain.
(* CRC = 28443;108 07 29 15 42 06 *)
