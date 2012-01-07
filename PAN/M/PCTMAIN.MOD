IMPLEMENTATION MODULE PCTMain;
(*
Copyright (c) Delta Software, 1994-2009. All rights reserved.
System:     PASS PLUS
Last Edit:  February 4, 2009
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Main action module for PASS program to total Analysis results by
  sleep cycle and/or hour.

  Sums all fields in an SMD file by cycle and stage. Writes the results
  to a DBF file whose structure should be similar to the original analysis
  output database, but also contains subject-night identification.

  There are two modes: cycle total and fixed period total. In either case,
  the successive times from which data is derived are referred to as
  either periods or cycles.

  **** Note (8/97) that there is no way to check the scoring page length, so it
  ***  is up to the user to ensure that it matches the analysis epoch length.

  Here's the flow:

    Initialize
    Read scoring file into array of cycle & stage (indexed by epoch).
      Record the number of epochs in each period (cycle or fixed period).
    Open SMD file. Create array of all its variables, and their ranges.
    Check if output file exists; if it does, check its structure.
    For each SMD variable record:
      For each cycle (period):
        get pointer to array of sums for this cycle.
        For each epoch in cycle (go until epoch count exhausted):
          sum this variable into the slot within the cycle by stage & var.
    For each cycle:
      For each stage:
        Output all veriables in one dbase record.

  Multiple uses of STARTEVENT parameter:
    * Permit totaling of specified stages only, by overloading the use of
    STARTEVENT ("=1234N" to total NREM only in fixed periods (counting
    artifacts in the period), "==1234N" if not including artifacts in the
    period.)

    * Permit totaling of repeated events:
    @EV1 from each event1 until just before next event1
    @EV1:EV2 from each event1 through event2
    @EV1:# from each event1 for specified period duration (literal ":" and "#")
    @EV1:## from each event1 for specified period duration not including artifacts.
    @EV1:=sss like "#" but only for specified stages.
    @EV1:==sss like "##" but only for specified stages.

  Command-line option for backward compatibility:
    /ExcludeArtifactPagenums - causes firstPageInCycle and lastPageInCycle to
      not include artifact pages. This can be confusing because all pages
      included in the count NEPART may not be included; i.e. it gives less
      info about where period was located, but more info about the locus of
      the non-artifact pages.)


Revision History:
  April 1-5, 1994 - new
  April 6, 1994 - fix bug in ValidateSpecs: need to check OCH.inUse!
    Expand User field to 15 chars.
  May 4-9, 1994 - rename PCTSpec to PCTParms. Remove validation to
    new PCTParms.Validate, and rename ValidateSpecs (what's left of it)
    to AssembleFilenames. Change output HOUR field to PERIODNUM, add output
    fields FIRST/LASTEPPER. Support totalling by time slices as well as cycles.
  May 11, 1994 - fix bug in AssembleFilename (leading blanks in group name
    must become zeros!) Also check that output filename is valid before
    trying to open it.
  May 12, 1994 - check for empty score file, and initialize lastScoredPage.
  November 16, 1994 - adapt to new params for Environ2.ValidFilename.
  November 27, 1994 - new proc TurnLogOffIfNotAlwaysOn, so that log will
    not be on when it is not needed on.
  December 22, 1994 - ClearScreen now from VWindows.
  January 12, 1995 - study and condition codes now from DTChannels not COI.
  February 16, 1995 - use new DiagLog.MoreLog, LessLog.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 21, 1995 - rename COI.DigiDateTime to COI.SleepDateTime.
  March 6, 1995 - put success message in log after all done.
    Selective processing of artifacts; wildcard or artifact list.
    (Note this adds the header field ARTIFACTS to the dbf).
  April 3, 1995 - Including scaling of FFT variable POW.
  April 5-6, 1995 - import decimal field widths, and variable prefix
    constants, from new PassVarDefs.
  May 29, 1996 - don't require AnalysisMode = DTConfig.ReadData. So now user
    can run this after Test digi/anal... for better or for worse? Problem
    was that Passover was permitting this, but then nothing would happen
    b/c this module would return.
  3/10-12/97 - add ANALCODE (analysis spec code) to header so user can be
    confident that freq bands for different groups have the same meaning.
    Permit totalling of specified stages only, by overloading the use of
    STARTEVENT ("=1234N" to total NREM only in fixed periods (counting
    artifacts in the period), "==1234N" if not including artifacts in the
    period.)
    Also increase output header field STARTEVENT from 5 to 10 chars
    (the input field is already 10 chars).
  August 16-24, 1997 - When re-analysis does not start at the beginning of
    digitization, need to ignore preceding scoring info. Also, add ANALSTART to
    header for use in this same situation (for documentation, and so that epoch
    numbers can be reconciled to scoring page numbers).
    Get scoring page length from PDDParms and validate vs epoch length.
    Support short epochs (multiple epochs per scoring page).
    Add TOTALTIME (time now) and SCORECODE (visual parameter name) to header.
    Permit analysis files that are shorter than scoring files.
    Allocate arrays from OvlTermProc, and increase static mem from 5k to 45k
    When interval total on whole record, start on first scored page rather than
    on first page. Never count unstaged pages at end of score file.
    Use enumerated totalMode instead of many booleans.
    Can no longer insist that the first cycle number be low, since it may
    start in mid-scorefile. So have minCycle as well as maxCycle.
  August 25, 1997 - use header fieldname TIMEOFTOT instead of TOTALTIME.
  September 22, 1997 - fix serious typo from 8/97: SCORECODE sb C20, not N20!
	August 20, 2003 - Change so the same stage records are output for each cycle,
		even for stages which did not occur in that cycle. This is for consistency
		in the output file, to make it easier to align multiple cycles.
  January 20-28, 2009 - allow totaling repeated events by event code, using one
    of the following modes, as indicated by the specified contents of the
    parameter Event Code:
      from event1 until just before next event1 - @EVENT1
      from event1 through event2 - @EVENT1:EVENT2
      from event1 for duration x counting all epochs - @EVENT1:#
      from event1 for duration x not counting artifact epochs - @EVENT1:##
      ("#" is literal; the duration x is in the parameter Pages Per Period.)
  February 3-4, 2009 - add repeated events with page counts based on filter:
    from event1 for duration x counting specified stages - @EVENT1:=N123
    from event1 for duration x counting specified stages but not
      artifact epochs - @EVENT1:==N123
    Introduce flag skipArtifacts instead of 3 extra totaling modes.
    Fix buglet: firstPageInCycle and lastPageInCycle were undefined for periods
      containing no pages (e.g. no pages fit filter).
    By default, make firstPageInCycle and lastPageInCycle include non-skipped
    artifact pages. But use new option /ExcludeArtifactPagenums for backward
    compatibility (this gives less info about where period was located, but
    more about the locus of the included pages.)

*)
IMPORT SYSTEM, TimeDate;
IMPORT VStorage, StrEdit, PosUtils, ModBase3, DBFields, M2Strings, StrConv,
  LowLevel, GenLists, Numbers, NdxBones, NdxTypes, NdxFiles, StringIO,
  VWindows;
IMPORT DiagLog, OvlTermProc, Numbers2, StrEdit2, DBMisc,
  DBCreat2, FileModes, SavePMD, Environ2, OsInterface;
IMPORT PassError, PassBegEnd;
IMPORT PassTypes, DTConfig, DTChannels, DTPanSpecs, PassVarDefs;
IMPORT PCTParms, PDDParms;

FROM PassVarDefs IMPORT PrefixEnum;

CONST
  SecsPerMin = 60.0;
  REALEpsilon = 1.0E-12;
  SigFigsInTotal = 8;   (* width of MAXCARD * 1000 *)

TYPE
  StageChar = PDDParms.StageChar;
  (**** from PDDScore : *)
  ScoreFieldEnum    = (DBEpoch, DBCycle, DBStage, DBArtifact, DBEM, DBEvent);

CONST (**** from PDDPageContents.DEF: (but don't import; imports PDDScore!) *)
  ArtifactLen = 2;
  NoStage     = " ";

CONST
  ScoreFieldString =
            "EPOCH N5, CYCLE N2, STAGE C1, ARTIFACT C2, EM N2, EVENT C10";

TYPE
  DBHeaderEnum =   (DBHStudy, DBHCond, DBHGroup, DBHChan, DBHSignal,
                    DBHSubject, DBHDateTime, DBHAnalStart, DBHAnalCode,
                    DBHScoreCode, DBHScorer, DBHArtifacts,
                    DBHUserField, DBHTotalTime,
                    DBHStartEvent,
                    DBHCycle, DBHPeriodNum, DBHPeriodFirstEp, DBHPeriodLastEp,
                    DBHStage, DBHNEpochs, DBHNEpArt);
CONST
  NHeaderFields = ORD(MAX(DBHeaderEnum)) - ORD(MIN(DBHeaderEnum)) + 1;
    CONST
      TotalDBFields1 =
"STUDY C10,CONDITION C10,GROUP C5,CHAN N2,SIGNAL C10,SUBJECT C10,DATETIME C17,ANALSTART N8 2,";
      TotalDBFields2 =
"ANALCODE C10,SCORECODE C20,SCORER C2,ARTIFACTS C37, USERFIELD C15,TIMEOFTOT C17,STARTEVENT C10,";
      TotalDBFields3 =
"CYCLE N2,PERIODNUM N4,FIRSTEPPER N4,LASTEPPER N4,STAGE C1,NEPOCHS N4,NEPART N4";
      MaxCharsInTotalStrings = 290;      (* at least the sum of the above *)

CONST
  MaxPeriods = 100; (* keep under 256 so cycleNum can be kept in a byte. *)
  MaxPages  = 16000; (**** just has to be big enough to match SMD files, which
                       *** are presently limited to 15K points per variable. *)
  MaxSMDEpochs = 16*1024;
  MaxStages = 20;
  MaxVariables = ModBase3.MaxField - NHeaderFields;
  MaxDBFields = NHeaderFields + MaxVariables;
  MaxTotalsPerCycle = MaxStages * MaxVariables;
  MaxCardFloat = 65535.0;
  LN10 = 2.302585093;
  ScoreFileMode  = FileModes.ReadAccess + FileModes.ShareRead;
  SMDFileMode    = FileModes.ReadAccess + FileModes.ShareRead;
  OutputFileMode = FileModes.RWAccess   + FileModes.ShareRead;

(*
    A smooth internal file is stored as a Repertoire index file.

    The records are indexed in reverse sort order.

    One record is named "FileHeader" and has only the field FileHeader
    present, containing file header info, including identifier info.

    All other records are data records, named the same as the original
    raw variable whose data is being stored; these each have 2 fields:
      VariHeader, containing the information about the data;
      DataField, containing the actual data array.
    Note that all the records in one internal file should come from
    the same source file, so will have the same identifier info.
    This could change in future designs.

    The way we read the structure of an NdxFile is to get each
    element of its Ndx list in turn, read into an NdxElement,
    and look at RecName.

    The problem with just reading these with SmooNdxFiles, is that
    this would have dragged in 40 KB of smooth code that we don't need.

*)
CONST
  FileHeader = "FileHeader";
  VariHeader = "VariHeader";
  DataField  = "DataField";
  HeaderRecName = "SmoothFileHeader"; (* key value for header record. *)
  FileTypeCode = 1;
  VariTypeCode = 2;
  DataTypeCode = 3;

  (* Note: the SMD records to skip are spread throughut the index: *)
  NRecordsInHeader = 1;
  NVariablesToSkip = 2; (* epoch number and time code *)
  NRecordsToSkip   = NRecordsInHeader + NVariablesToSkip;
  RecordNamesToSkip = " SmoothFileHeader TIMECODE EPOCHNUM ";


TYPE
  (*$A-*)
  DataElementType = CARDINAL;
  FileHeaderType =
    RECORD
      subject : CARDINAL;
      night   : CARDINAL;
      condition : CHAR;
      interval  : REAL;
    END ; (* record  *)
  (*$A=*)
  VariableHeaderType =
    RECORD
      low     : REAL;
      high    : REAL;
      nPoints : CARDINAL;
    END ; (* record  *)

TYPE
  TotalElementType = LONGINT;
  CycleTotBufPointer = POINTER TO
                         ARRAY [1..MaxTotalsPerCycle] OF TotalElementType;


CONST
	TotalElementZero = VAL(TotalElementType,0);
  DataElementSize = SYSTEM.SIZE(DataElementType);
  TotalElementSize = SYSTEM.SIZE( TotalElementType);
  BlankChar = " ";

VAR
  (** The following will be used by OvlTermProc. *)
  (** It should be large enough to fill most of the overlay layer. *)
  staticMem : ARRAY [1..45000] OF CHAR;
  totalMode : (* how to total? *)
    (tmByCycles, (* by NREM/REM cycles *)
     tmFixedAllStages, (* by fixed period, from first to last staged page *)
     tmFixedFromEvent, (* by fixed period, from a specified event *)
     tmRepeatEvent1, (* @EV from each event until just before next occurence *)
     tmRepeatEvent2, (* @EV1:EV2 from each EV1 through EV2 *)
     tmRepeatEventFixed, (* @EV1:# from each EV1 a fixed num epochs (## to skip artifacts) *)
     tmRepeatEventFilterStages, (* @EV1:=RN123 like "#" but only counts specified stages  (== to skip artifacts) *)
     tmFilterStages (* =RN123 by fixed period, count specified stages only (== to skip artifacts) *)
    );
  skipArtifacts : BOOLEAN; (* modifier for all counting modes *)
  filterStageString : PCTParms.UserEvent;
  startingPage : CARDINAL;

  thisSignal  : DTChannels.SignalLabelType;
  thisSubject : DTChannels.SubjectIDType;
  thisStudy   : DTChannels.StudyCodeType;
  thisCond    : DTChannels.CondCodeType;
  thisAnal    : DTChannels.AnalCodeType;

  scoreFileName : PassTypes.LongFileName;
  firstPageInCycle, lastPageInCycle : ARRAY [1..MaxPeriods] OF CARDINAL;
  pCyclesInPages,
  pStagesInPages : POINTER TO ARRAY [1..MaxPages] OF CHAR;
  minCycle, maxCycle : CARDINAL;
  stageIndex : ARRAY StageChar OF CARDINAL;
  numStages  : CARDINAL;
  pageCounts : ARRAY [1..MaxPeriods], [1..MaxStages] OF
    RECORD
      clean, artifact : CARDINAL;
      exists : BOOLEAN;
    END; (* record  *)

  smdFileName   : PassTypes.LongFileName;
  smdFilePtr    : NdxTypes.NdxFileType;
  smdFileIsOpen : BOOLEAN;
  smdFileNRecs  : CARDINAL;
  nVariablesToTotal : CARDINAL;
  smdHighRanges : ARRAY [1..MaxVariables] OF REAL;

  cycleTotBufHandle : ARRAY [1..MaxPeriods] OF VStorage.MemHandle;
  cycleTotBufSize   : CARDINAL;        (* bytes per cycle *)
  cycleTotBufsAllocd : BOOLEAN;

  outputDBP      : DBMisc.PDBF;
  outputFileIsOpen : BOOLEAN;
  dbFieldNums : ARRAY [1..MaxDBFields] OF CARDINAL;

  omitAllArtifacts : BOOLEAN;
  nPagesInScoreFile : CARDINAL;
  nEpochsInSMD  : CARDINAL;
  epochLength   : REAL;
  nPagesToSkip  : CARDINAL; (* number of score pages not covered by epochs*)
  nEpochsToSkip : CARDINAL; (* number of epochs before first covered score page *)
  epochsPerPage : CARDINAL;
  repeatEvent1,
  repeatEvent2 : PCTParms.UserEvent;
  excludeArtifactPagenums : BOOLEAN;

PROCEDURE Disposal;
  (* Clean up memory on exit. *)
BEGIN
  DiagLog.Save;
  CloseSMDFile;
  CloseOutputFile;
  DisposeCycleTotBuffers;
END Disposal; (* procedure *)



(* -------------------------------------------------------------------- *)
PROCEDURE BasicInit( overlaid : BOOLEAN) : BOOLEAN;
  (* Everything here is general in the sense that it uses general modules
     that are used in Digi or Anal etc. Returns FALSE if can't init.
   *)
BEGIN
  OvlTermProc.Init( staticMem, 15, 200, 20);

  smdFileIsOpen := FALSE;
  outputFileIsOpen := FALSE;
  cycleTotBufsAllocd := FALSE;
  OvlTermProc.Install(Disposal);
  SavePMD.Install;
  excludeArtifactPagenums := OsInterface.CheckCommandLine("/EXCLUDEARTIFACTPAGENUMS");
  (* Check that setup was completed; restore the setup specs. *)
  IF NOT (  DTConfig.Restore() AND DTChannels.Restore()
         (****   AND (DTConfig.COI.AnalysisMode = DTConfig.ReadData) *)
           AND DTPanSpecs.Restore()
           AND PCTParms.Restore() AND PCTParms.Validate()
           AND PDDParms.Restore() AND PDDParms.Validate()
         )
  THEN
    RETURN FALSE;
  END;
  VWindows.ClearScreen;
  RETURN TRUE;
END BasicInit; (* procedure *)


(* -------------------------------------------------------------------- *)
PROCEDURE CheckParms() : BOOLEAN;

VAR
  eventParamCopy : PCTParms.UserEvent;

CONST
  FilterStagesLeadChar = "=";  (* if at beginning of StartEvent parameter *)
  RepeatEventLeadChar = "@";   (* if at beginning of StartEvent parameter *)
  RepeatEventDelimiter = ":";  (* following the first event code *)
  RepeatEventDurationIndicator = "#";  (* following first event code and delimiter *)
  ErrMsg1 = "Error in cycle total parameter: ";

  PROCEDURE CheckEpochLength() : BOOLEAN;
    (* Look up and validate epochLength.
      Compute epochOffset, the num of epoch durations before first actual
      analyzed epoch (usually 0).
    *)
    VAR
      pPSP : DTPanSpecs.PanSpecPtrType;
  BEGIN
    IF NOT DTPanSpecs.GetSpecPtr( PCTParms.CTS.chanNum, pPSP) THEN
      PassError.MessageBox1("This channel had no analysis specified");
      RETURN FALSE;
    END;

    epochLength := pPSP^.PSP.epochLength;
    epochsPerPage := TRUNC( FLOAT(PDDParms.CYP.secsPerPage) / epochLength + 0.5);
    IF ABS(epochLength * FLOAT(epochsPerPage) / FLOAT(PDDParms.CYP.secsPerPage)
             - 1.0) > REALEpsilon
    THEN
      PassError.MessageBox1(
        "Score page length must be a multiple of analysis epoch length");
      RETURN FALSE;
    END;
    RETURN TRUE;
  END CheckEpochLength;

  PROCEDURE CheckAndDeleteFirstChar( c : CHAR) : BOOLEAN;
  BEGIN
    IF eventParamCopy[0] = c THEN
      M2Strings.Delete( eventParamCopy, 0, 1);
      RETURN TRUE;
    END;
    RETURN FALSE;
  END CheckAndDeleteFirstChar;

  PROCEDURE CheckFilterIndicator() : BOOLEAN;
  BEGIN
    IF CheckAndDeleteFirstChar( FilterStagesLeadChar) THEN
      skipArtifacts := CheckAndDeleteFirstChar( FilterStagesLeadChar);
      filterStageString := eventParamCopy;
      RETURN TRUE;
    END;
    RETURN FALSE;
  END CheckFilterIndicator;

  PROCEDURE FirstCharIsRepeatEventIndicator() : BOOLEAN;
  BEGIN
    RETURN CheckAndDeleteFirstChar( RepeatEventLeadChar);
  END FirstCharIsRepeatEventIndicator;

  PROCEDURE CheckDurationIndicator() : BOOLEAN;
  BEGIN
    IF CheckAndDeleteFirstChar( RepeatEventDurationIndicator) THEN
      skipArtifacts := CheckAndDeleteFirstChar(RepeatEventDurationIndicator);
      RETURN TRUE;
    END;
    RETURN FALSE;
  END CheckDurationIndicator;

BEGIN (* procedure CheckParms *)
  IF NOT CheckEpochLength() THEN
    RETURN FALSE;
  END;
  startingPage := 0;      (* still unknown *)
  skipArtifacts := FALSE;
  StrEdit.CrunchBlanks( PCTParms.CTS.startAtEvent);
  IF PosUtils.IsBlank(PCTParms.CTS.startAtEvent) THEN
    IF PCTParms.CTS.pagesToTot = 0 THEN
      startingPage := 1; (* later, will be incremented by nPagesToSkip. *)
      totalMode := tmByCycles;
    ELSE
      totalMode := tmFixedAllStages;
    END;
  ELSE (* start event paramter is not blank. Look for special characters at start. *)
    StrEdit.CAPstr( PCTParms.CTS.startAtEvent);
    eventParamCopy := PCTParms.CTS.startAtEvent;
    IF CheckFilterIndicator() THEN
      totalMode := tmFilterStages;              (* =STAGES or ==STAGES *)
    ELSIF NOT FirstCharIsRepeatEventIndicator() THEN
      totalMode := tmFixedFromEvent;              (* STARTEVENT *)
    (* So it is one of the repeat event modes *)
    ELSIF NOT StrEdit2.ExtractToDelimiter( eventParamCopy, RepeatEventDelimiter, repeatEvent1) THEN
      PassError.MessageBox2(ErrMsg1, "Event Code is '@'");
      RETURN FALSE;
    ELSIF PosUtils.IsBlank(eventParamCopy) THEN
      totalMode := tmRepeatEvent1;                (* @REVENT1 *)
    ELSIF CheckDurationIndicator() THEN
      totalMode := tmRepeatEventFixed;   (* @REVENT1:#  or @REVENT1:## *)
    ELSIF CheckFilterIndicator() THEN
      totalMode := tmRepeatEventFilterStages; (* @REVENT1:=STAGES or @REVENT1:==STAGES *)
    ELSE
      totalMode := tmRepeatEvent2;
      repeatEvent2 := eventParamCopy;
    END;
    IF (totalMode = tmRepeatEvent1) OR (totalMode = tmRepeatEvent2) THEN
      IF PCTParms.CTS.pagesToTot # 0 THEN
        PassError.MessageBox2(ErrMsg1, "Pages per Period must be zero when periods are bounded by event codes");
        RETURN FALSE;
      END;
    ELSE
      IF PCTParms.CTS.pagesToTot = 0  THEN
        PassError.MessageBox2(ErrMsg1, "Pages per Period cannot be zero unless periods are bounded by event codes");
        RETURN FALSE;
      END;
    END;
  END; (* if *)
  omitAllArtifacts := PosUtils.EqualVal( PCTParms.CTS.artifactList,
                                         PCTParms.WildCard);
  RETURN TRUE;
END CheckParms;


(* -------------------------------------------------------------------- *)
PROCEDURE AssembleFilenames() : BOOLEAN;
  (* Validate the specifications, and assemble scoreFileName, smdFileName.
    For now, we do not validate outputFileName, though it is
    used to assemble filenames.
    Note: PCTParms.Validate will already have been called, from BasicInit,
    and CTS.chanNum will have been set.
  *)
  VAR
    tempInfo  : DTChannels.ChannelTempInfoType;

  PROCEDURE AssembleScoreFilename; (**** Should be common w/PDDMulti *)
    (* d:\path\   gggg   A   XX   S.DBF *)
    CONST
      ScoreFileSuffix = "S.DBF"; (**** should be common w/PDDMulti. *)
    VAR
      groupNumStr : DTConfig.GroupNameType;
      subjSeqChar : CHAR;
  BEGIN
    (* don't use the final character of group name (the analysis code) *)
    M2Strings.Copy( DTConfig.COI.GroupName, 0, DTConfig.GroupNameLen-1,
                    groupNumStr);
    StrEdit.ReplaceStr( " ", "0", groupNumStr);
    subjSeqChar  := CHR( ORD("A") - 1 + PCTParms.CTS.subjectSeqNum);
    StrEdit2.Concat4( tempInfo.scorePathName, groupNumStr, subjSeqChar,
                      PCTParms.CTS.scoreCode, scoreFileName);
    StrEdit.Append( scoreFileName, ScoreFileSuffix);
  END AssembleScoreFilename;


  PROCEDURE AssembleSMDFilename;
    (* d:\path\ggggAcc.SMD *)
    CONST
      SMDFileSuffix = ".SMD";
  BEGIN
    M2Strings.Concat( tempInfo.smooFileName, SMDFileSuffix, smdFileName);
  END AssembleSMDFilename;

BEGIN
  DTChannels.GetChanTemp( PCTParms.CTS.chanNum, tempInfo);
  thisSignal  := tempInfo.signalLabel;
  thisSubject := tempInfo.subjectID;
  thisStudy   := tempInfo.studyCode;
  thisCond    := tempInfo.condCode;
  thisAnal    := tempInfo.analCode;
  AssembleScoreFilename;
  AssembleSMDFilename;
  RETURN TRUE;
END AssembleFilenames;


(* -------------------------------------------------------------------- *)
PROCEDURE SetFieldNumbers
          (     db           : DBMisc.PDBF;                (* in *)
                fieldStr     : ARRAY OF CHAR;              (* in *)
            VAR fldNums      : ARRAY OF CARDINAL           (* out *)
          )                  : BOOLEAN;                    (* out - ok? *)
  (* set the field numbers based on the field definition string. *)
  (**** Should be in DBMisc2. (Is already also in PDDScore. *)
  VAR
    whichField : CARDINAL;
    fieldName  : ARRAY [0..20] OF CHAR;

  PROCEDURE Extract;
  BEGIN
    IF NOT StrEdit2.ExtractToDelimiter( fieldStr, " ", fieldName) THEN HALT END;
  END Extract;

BEGIN
  FOR whichField := 0 TO HIGH(fldNums) DO
    Extract;                 (* extract field name *)
    IF NOT DBMisc.DBFieldNumber( db, fieldName, fldNums[whichField]) THEN
      RETURN FALSE;
    END;
    (**** Here we should validate field type and size also, not just name. *)
    Extract;                 (* get rid of size and type info. *)
  END;
  RETURN TRUE;
END SetFieldNumbers;


PROCEDURE ReadScoreFile() : BOOLEAN;
  (* read all scored pages into array of cycle and stage. Record the
    first epoch and number of epochs in each cycle.
    **** Lots of duplication here with PDDScore.
  *)
  VAR
    dbScore : DBMisc.PDBF;
    scoreFieldNums : ARRAY ScoreFieldEnum OF CARDINAL;
    stage    : CHAR;
    artifact : ARRAY [0..ArtifactLen + 2] OF CHAR;
    eventHere : PCTParms.UserEvent;
    pageNum, pageCount : CARDINAL;
    cycleNum : CARDINAL;
    repeatEventNum : CARDINAL; (* only used for tmRepeatEventModes; will
                                  transfer into cycleNum. *)
    inRepeatEvent : BOOLEAN; (* in tmRepeatEvent2, keeps track of state *)
    periodPageCount : CARDINAL; (* in tmRepeatEventFixed..., keep track of period duration *)
    filterCount : CARDINAL;
    nPagesReadFromScoreFile : CARDINAL;
    lastScoredPage : CARDINAL;

  PROCEDURE BadScoreFile( pageNum : CARDINAL);
    VAR
      numStr : ARRAY [0..5] OF CHAR;
  BEGIN
    DBMisc.DisposeDBFile( dbScore);
    StrConv.CardinalToStr( pageNum, 1, numStr);
    PassError.MessageBox4("Scoring file ", scoreFileName,
                          " is corrupted, incomplete, or inconsistent at page ", numStr);
  END BadScoreFile;


  PROCEDURE ReadPageFromScoreFile( recno  : CARDINAL) : BOOLEAN;
    VAR
      epoch  : CARDINAL;

    PROCEDURE GetField( fldEnum : ScoreFieldEnum; VAR contents : ARRAY OF CHAR);
    BEGIN
      DBMisc.GetRequiredField( dbScore, scoreFieldNums[fldEnum], contents);
    END GetField;

    PROCEDURE GetNumField( fldEnum : ScoreFieldEnum; VAR contents : CARDINAL
                             ) : BOOLEAN;
      (* returns 0 and false if bad number, 0 and true if blank. *)
    BEGIN
      RETURN DBMisc.GetDBCardinal( dbScore, scoreFieldNums[fldEnum], contents);
    END GetNumField;

  BEGIN
    ModBase3.ReadDBRec( dbScore^, VAL(LONGINT, recno));
    IF NOT GetNumField( DBEpoch, epoch) OR (epoch # recno) THEN
      RETURN FALSE;
    END;
    GetField( DBStage   , stage);
    stage := CAP(stage);
    IF (stage < MIN(StageChar)) OR (stage > MAX(StageChar)) THEN
      RETURN FALSE;
    END;
    GetField( DBArtifact, artifact);
    GetField( DBEvent   , eventHere);
    StrEdit.CAPstr(eventHere);
    IF totalMode = tmByCycles THEN
      RETURN
        GetNumField( DBCycle, cycleNum) AND
        (cycleNum <= MaxPeriods) AND
        ( (cycleNum = 0) OR (maxCycle = 0) OR
           Numbers.CardIsBetween( maxCycle, cycleNum+1, maxCycle+2)
              (* error if cycle number jumps wildly; but (as of 8/97) permit
                first cycle number to be arbitrarily large. *)
        );
    END;
    RETURN TRUE; (* total by fixed periods; doesn't use DBCycle field. *)
  END ReadPageFromScoreFile;


  PROCEDURE CheckFixedPeriodNumber() : BOOLEAN;
    (* if we are not yet in a period,  sets cycleNum = 0.
      Otherwise, sets it to the sequence number of the current period.
      Returns false if contradictory repeat events found.
    *)
    PROCEDURE ComputeCycleNum( relativePage : CARDINAL );
    BEGIN
      cycleNum := relativePage DIV PCTParms.CTS.pagesToTot + 1;
      IF cycleNum > MaxPeriods THEN
        cycleNum := MaxPeriods;
      END;
    END ComputeCycleNum;

    PROCEDURE IncRepeatNum;
    BEGIN
      IF repeatEventNum < MaxPeriods THEN
        INC(repeatEventNum);
      END;
    END IncRepeatNum;

    PROCEDURE IsEvent( VAR ev : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      RETURN PosUtils.Present( ev, eventHere);
    END IsEvent;


  BEGIN (* CheckFixedPeriodNumber *)
    CASE totalMode OF
        tmByCycles: ;

      | tmFixedAllStages:
          IF stage # NoStage THEN
            IF startingPage = 0 THEN
              startingPage := pageNum; (* first staged page here. *)
            END;
          ELSIF startingPage = 0 THEN
            cycleNum := 0;
            RETURN TRUE; (* still haven't found first staged page. *)
          END;
          ComputeCycleNum( pageNum - startingPage);

      | tmFixedFromEvent:
          IF startingPage = 0 THEN
            IF NOT IsEvent( PCTParms.CTS.startAtEvent)  THEN
              cycleNum := 0;
              RETURN TRUE; (* still haven't found the starting event. *)
            END;
            startingPage := pageNum;
          END; (* if *)
          ComputeCycleNum( pageNum - startingPage);

      | tmFilterStages:
          IF PosUtils.Present(stage, filterStageString) AND
            NOT ( skipArtifacts AND InArtifactList())
          THEN
            (* meets criteria for inclusion in period: stage filter and not a skipped artifact page *)
            INC(filterCount);
            ComputeCycleNum( filterCount - 1);
          ELSE
            cycleNum := 0;
          END;

      (* NB: startingPage is irrelevant for all tmRepeat modes.
         We always set cycleNum because it would have been zeroized
         (in a kludge) if the previous page was an artifact. *)

      | tmRepeatEvent1:
          (* each period goes from each event1 until just before the next one *)
          IF IsEvent( repeatEvent1)  THEN
            IncRepeatNum;
          END;
          cycleNum := repeatEventNum;

      | tmRepeatEvent2:
          (* each period goes from each event1 through the next event2 *)
          IF IsEvent( repeatEvent1) THEN
            IF inRepeatEvent THEN
              PassError.MessageBox1("Cannot have two start event codes precede a stop event");
              RETURN FALSE;
            END;
            IncRepeatNum;
            inRepeatEvent := TRUE;
            cycleNum := repeatEventNum;
          ELSIF IsEvent( repeatEvent2) THEN
            IF NOT inRepeatEvent THEN
              PassError.MessageBox1("Cannot have a stop event code without a preceding start event");
              RETURN FALSE;
            END;
            inRepeatEvent := FALSE;
            cycleNum := repeatEventNum;
          ELSIF inRepeatEvent THEN
            cycleNum := repeatEventNum;
          ELSE
            cycleNum := 0;
          END;

      | tmRepeatEventFixed,
        tmRepeatEventFilterStages:
          (* each period goes from each event1 for x pages (of specified stages if any),
              or until another event1, whichever occurs first. *)
          IF IsEvent( repeatEvent1) THEN
            IncRepeatNum;
            periodPageCount := 0;
          END;
          IF (periodPageCount >= PCTParms.CTS.pagesToTot) OR
             (skipArtifacts AND InArtifactList()) OR
             ( (totalMode=tmRepeatEventFilterStages) AND
               NOT PosUtils.Present(stage, filterStageString)
             )
          THEN
            cycleNum := 0;
          ELSE
            (* meets criteria for inclusion in period: within count and not a skipped artifact page *)
            INC(periodPageCount);
            cycleNum := repeatEventNum;
          END;

    END; (* case *)
    RETURN TRUE;
  END CheckFixedPeriodNumber;


  PROCEDURE InArtifactList() : BOOLEAN;
    (* See if current artifact is in the artifact list; pad it front and back
      with blanks before searching, to avoid false match if it is short.
      Could be done more quickly at lower level, but insignificant.
    *)
  BEGIN
    IF PosUtils.IsBlank( artifact) THEN
      RETURN FALSE;
    END;
    IF omitAllArtifacts THEN
      RETURN TRUE;
    END;
    StrEdit.CrunchBlanks(artifact);
    StrEdit.CAPstr( artifact);
    M2Strings.Insert( BlankChar, artifact, 0);
    StrEdit.Append( artifact, BlankChar);
    RETURN PosUtils.Present( artifact, PCTParms.CTS.artifactList);
  END InArtifactList;


  PROCEDURE RegisterThisPage() : BOOLEAN;
    (* This page is part of a period to be totalled.
      Check for new stage character, increment count of clean or artifact
      epochs. Keep track of first and last page in cycle/period.
      Leaves cycleNum = 0 if artifact.
    *)
    PROCEDURE RegisterPageNum();
    BEGIN
      IF lastPageInCycle[cycleNum] = 0 THEN
        firstPageInCycle[cycleNum] := pageNum;
      END;
      lastPageInCycle[cycleNum] := pageNum;
      lastScoredPage := pageNum;
    END RegisterPageNum;

  BEGIN (* procedure RegisterThisPage *)
    IF stageIndex[stage] = 0 THEN
      (* we've found a new stage: register it: *)
      INC(numStages);
      IF numStages > MaxStages THEN
        PassError.MessageBox1( "Too many different stages in score file");
        BadScoreFile(pageNum);
        RETURN FALSE;
      END; (* if numStages *)
      stageIndex[stage] := numStages;
    END;
    pageCounts[ cycleNum, stageIndex[stage]].exists := TRUE;

    (* if skipArtifacts, we've already checked for artifacts, would not be here if artifact. *)
    IF skipArtifacts OR NOT InArtifactList() THEN
      INC(pageCounts[ cycleNum, stageIndex[stage]].clean);
      RegisterPageNum;
    ELSE (* mark this page as artifact *)
      INC(pageCounts[ cycleNum, stageIndex[stage]].artifact);
      IF NOT excludeArtifactPagenums THEN
        RegisterPageNum;
      END;
      cycleNum := 0;         (**** inflexible short-term solution; don't do this until page is regustered. *)
    END;
    RETURN TRUE;
  END RegisterThisPage;


  PROCEDURE CheckStartBoundary() : BOOLEAN;
    (* The totalling will begin at the first score page which is wholly covered
      by analyzed epochs. Compute nPagesToSkip and nEpochsToSkip, which are
      the counts of pages and epochs which precede this common start point.
      Compute and vet nPagesReadFromScoreFile.
      Adjust startingPage by nPagesToSkip.
    *)
    VAR
      remainderSecs : CARDINAL;
  BEGIN
    IF DTConfig.COI.StartAnalSecs >
         ( VAL(LONGINT, nPagesInScoreFile)-1L) *
         VAL(LONGINT, PDDParms.CYP.secsPerPage)
    THEN
      PassError.MessageBox1(
        "Start of analysis is past the end of visual scoring");
      RETURN FALSE;
    END;
    nPagesToSkip := Numbers2.LongDivCard( DTConfig.COI.StartAnalSecs,
                                          PDDParms.CYP.secsPerPage);
    remainderSecs :=
      VAL(CARDINAL,
          DTConfig.COI.StartAnalSecs -
            VAL(LONGINT, nPagesToSkip) * VAL(LONGINT, PDDParms.CYP.secsPerPage)
         );
    IF remainderSecs = 0 THEN
      nEpochsToSkip := 0;
    ELSE
      INC(nPagesToSkip);
      remainderSecs := PDDParms.CYP.secsPerPage - remainderSecs;
      nEpochsToSkip := TRUNC( FLOAT(remainderSecs) / epochLength + 0.5);
      IF ABS(FLOAT(nEpochsToSkip) * epochLength / FLOAT(remainderSecs) - 1.0)
        > REALEpsilon
      THEN
        PassError.MessageBox1(
        "The analysis epoch boundaries do not match the score page boundaries ");
        RETURN FALSE;
      END; (* if *)
    END; (* if *)
    IF startingPage = 1 THEN
      INC(startingPage, nPagesToSkip);
    END;

    (* The following result will be positive, because:
      nPagesInScoreFile - 1 >= StartAnalSecs / secsPerPage > nPagesToSkip - 1
      where the first inequality is from the first validation in this proc.
      and the second inequality is from the computation of nPagesToSkip, above.
     *)
    nPagesReadFromScoreFile := nPagesInScoreFile - nPagesToSkip;
    IF nEpochsInSMD < nEpochsToSkip + epochsPerPage THEN
      PassError.MessageBox1("Too few epochs were analyzed");
      RETURN FALSE;
    END;
    nPagesReadFromScoreFile :=
      Numbers.Min( nPagesReadFromScoreFile,
                   (nEpochsInSMD - nEpochsToSkip) DIV epochsPerPage);
    IF nPagesReadFromScoreFile > MaxPages THEN
      HALT; (* should not be possible because of limits on SMD record size. *)
    END;
    RETURN TRUE;
  END CheckStartBoundary;

BEGIN (* procedure ReadScoreFile *)
  IF NOT DBMisc.NewDBFile( dbScore, scoreFileName, "", ScoreFileMode) THEN
    PassError.MessageBox2( "Can't open scoring file ", scoreFileName);
    RETURN FALSE;
  END;
  nPagesInScoreFile := VAL(CARDINAL, dbScore^.numofrecords);
  IF NOT CheckStartBoundary() THEN
    DBMisc.DisposeDBFile( dbScore);
    RETURN FALSE;
  END; (* if *)

  IF NOT SetFieldNumbers( dbScore, ScoreFieldString, scoreFieldNums) THEN
    BadScoreFile(0);
    RETURN FALSE;
  END;

  IF (totalMode = tmFixedAllStages) OR (totalMode = tmFixedFromEvent) THEN
    (* remove unstaged pages at end of record from consideration: *)
    INC(nPagesReadFromScoreFile);
    pageNum := nPagesToSkip + nPagesReadFromScoreFile;
    REPEAT
      DEC(nPagesReadFromScoreFile);
      IF nPagesReadFromScoreFile=0 THEN
        PassError.MessageBox1( "No scored pages have been analyzed");
        BadScoreFile( pageNum);
        RETURN FALSE;
      END;
      DEC(pageNum);
      IF NOT ReadPageFromScoreFile( pageNum) THEN
        BadScoreFile(pageNum);
        RETURN FALSE;
      END;
    UNTIL stage # NoStage;
  END; (* if *)

  OvlTermProc.AllocateAuto( pStagesInPages,
      nPagesReadFromScoreFile * SYSTEM.SIZE(CHAR), "scoring stages");
  OvlTermProc.AllocateAuto( pCyclesInPages,
      nPagesReadFromScoreFile * SYSTEM.SIZE(CHAR), "scoring cycles");

  FOR stage := MIN(StageChar) TO MAX(StageChar) DO
    stageIndex[stage] := 0;
  END;
  numStages := 0;
  minCycle := MAX(CARDINAL);
  maxCycle := 0;
  filterCount := 0;
  LowLevel.Fill( SYSTEM.ADR(pageCounts), SYSTEM.SIZE(pageCounts), 0C);
  FOR cycleNum := 1 TO MaxPeriods DO
    (* initialize here not in page loop to ensure cycles are initialized even when empty *)
    firstPageInCycle[cycleNum] := 1;
    lastPageInCycle[cycleNum]  := 0;       (* initialize to "No pages" *)
  END;

  PassError.PleaseWait1("Reading and checking scoring database...");
  (**** We are only going to summarize up to the last scored page (although
    *** (oddly?) we may summarize before the first scored page.
    *** We force the first page (of analyzed data) to be considered as scored.
    *** Not sure if this is the most useful approach.
  *)
  lastScoredPage := nPagesToSkip + 1;
  pageNum := nPagesToSkip;
  inRepeatEvent := FALSE;
  repeatEventNum := 0;
  periodPageCount := MAX(CARDINAL);
  FOR pageCount := 1 TO nPagesReadFromScoreFile DO
    INC(pageNum);
    (* One or both of the following will set cycleNum. It may be reset to 0
      at various points in the loop, when the page is to be skipped.
    *)
    IF NOT ReadPageFromScoreFile( pageNum)
      OR NOT CheckFixedPeriodNumber()
    THEN
      BadScoreFile(pageNum);
      RETURN FALSE;
    END;

    IF cycleNum > maxCycle THEN
      IF cycleNum < minCycle THEN
        minCycle := cycleNum;
      END;
      maxCycle := cycleNum;
    END;
    (* Process this page as long as its cycle number is positive: *)
    IF (cycleNum # 0) AND NOT RegisterThisPage() THEN
      RETURN FALSE;
    END;
    pStagesInPages^[pageCount] := stage;
    pCyclesInPages^[pageCount] := CHR( cycleNum);
  END; (* for pageNum *)
  nEpochsInSMD := (lastScoredPage - nPagesToSkip) * epochsPerPage +
                  nEpochsToSkip;
  DBMisc.DisposeDBFile( dbScore);
  DiagLog.MoreLog;
  DiagLog.Msg( "Scoring database is ");
  DiagLog.MsgEOL( scoreFileName);
  DiagLog.LessLog;
  RETURN TRUE;
END ReadScoreFile;
(* -------------------------------------------------------------------- *)

PROCEDURE CloseSMDFile;
BEGIN
  IF smdFileIsOpen THEN
    NdxFiles.CloseNdxFile( smdFilePtr);
    smdFileIsOpen := FALSE;
  END;
END CloseSMDFile;

PROCEDURE SMDErrMsg( msg1, msg2 : ARRAY OF CHAR  );
BEGIN
  PassError.MessageBox4( "Smooth data file ", smdFileName, msg1, msg2);
END SMDErrMsg;


PROCEDURE BadSMDFile(recName : ARRAY OF CHAR);
BEGIN
  CloseSMDFile;
  SMDErrMsg(" has been damaged at record ", recName);
END BadSMDFile;


(* -------------------------------------------------------------------- *)
PROCEDURE OpenSMDFile() : BOOLEAN;
  (* Open SMD file, and set nEpochsInSMD. *)
  VAR
    fileHeaderRecord : FileHeaderType;
    typeCode : CARDINAL;
    smdRecNum : CARDINAL;
    dbFieldName : NdxTypes.RecNameStr;
    varHead     : VariableHeaderType;
    variableNum : CARDINAL;
BEGIN (* procedure OpenSMDFile *)
  (* Open the file, and read and check the file header record. *)
  FileModes.SetMode( SMDFileMode);
  IF NOT NdxBones.OpenNdxFile( smdFilePtr, smdFileName)  THEN
    FileModes.RestoreMode;
    SMDErrMsg( " doesn't exist or is damaged", "");
    RETURN FALSE;
  END;
  FileModes.RestoreMode;
  smdFileIsOpen := TRUE;

  (* Read and check the file header record. *)
  IF NOT  NdxFiles.GetField( smdFilePtr, HeaderRecName, FileHeader, typeCode,
                    fileHeaderRecord)  OR
     (typeCode # FileTypeCode)
  THEN
    BadSMDFile(HeaderRecName);
    RETURN FALSE;
  END;
  IF ABS(fileHeaderRecord.interval * SecsPerMin / epochLength - 1.0)
     > REALEpsilon
  THEN
    CloseSMDFile;
    SMDErrMsg( "",
    " must be re-created; its epoch length doesn't match the current analysis");
  END; (* if *)
  smdFileNRecs := GenLists.ListLength(smdFilePtr^.Ndx);
  nVariablesToTotal := smdFileNRecs - NRecordsToSkip;


  (* The following largely duplicates code in OpenOrCreateOutputFile, whence
    it was extracted (8/97), but we want to do it here so that when we read
    the score file, we know when to stop (so starting and ending page numbers
    per cycle will be correct).
  *)
  (* How many epochs? We only use epochs which exist for all variables. *)
  nEpochsInSMD := MAX(CARDINAL);
  variableNum := 0;
  FOR smdRecNum := 1 TO smdFileNRecs DO
    IF variableNum < nVariablesToTotal THEN
      GetNdxRecordName( smdRecNum, dbFieldName);
      IF NOT PosUtils.Present( dbFieldName, RecordNamesToSkip) THEN
        INC(variableNum);
        IF NOT GetVariableHeader( dbFieldName, varHead) THEN
          BadSMDFile( dbFieldName);
          RETURN FALSE;
        END;
        IF nEpochsInSMD > varHead.nPoints THEN
          nEpochsInSMD := varHead.nPoints; (* running minimum *)
        END;
      END; (* if variableNum *)
    END;
  END; (* for smdRecNum *)
  IF variableNum < nVariablesToTotal THEN
    HALT; (* where did they go?? *)
  END;
  RETURN TRUE;
END OpenSMDFile;


(* -------------------------------------------------------------------- *)

PROCEDURE GetNdxRecordName( recno : CARDINAL; VAR name : NdxTypes.RecNameStr);
  VAR
    dumSize, dumType : CARDINAL;
    ndxElemPtr : POINTER TO NdxTypes.NdxElement;
BEGIN
  GenLists.GetElmtAdr( smdFilePtr^.Ndx, recno, ndxElemPtr, dumSize, dumType);
  name := ndxElemPtr^.RecName;
END GetNdxRecordName;


PROCEDURE GetVariableHeader
          (     varName : NdxTypes.RecNameStr;
            VAR varHead : VariableHeaderType
          )             : BOOLEAN;
  VAR
    typeCode : CARDINAL;
BEGIN
  RETURN
    NdxFiles.GetField( smdFilePtr, varName, VariHeader, typeCode, varHead)
    AND (typeCode=VariTypeCode)
    AND (varHead.nPoints > 0)
    AND (varHead.low < varHead.high);
END GetVariableHeader;


PROCEDURE GetVariableData
          ( varName : NdxTypes.RecNameStr;
            adr     : SYSTEM.ADDRESS;
            size    : CARDINAL
          )         : BOOLEAN;
  VAR
    typeCode : CARDINAL;
    recAddr  : SYSTEM.ADDRESS;
    recSize  : CARDINAL;

BEGIN
  IF NdxFiles.GetFieldAdr( smdFilePtr, varName, DataField, typeCode,
                           recAddr, recSize)
     AND (typeCode=DataTypeCode) AND (recSize >= size)
  THEN
    LowLevel.Move( recAddr, adr, size);
    RETURN TRUE;
  ELSE
    RETURN FALSE;
  END;
END GetVariableData;

(* -------------------------------------------------------------------- *)

PROCEDURE InitCycleTotBuffers;
  VAR
    cycleNum : CARDINAL;
    handle : VStorage.MemHandle;
    addr   : SYSTEM.ADDRESS;
BEGIN
  cycleTotBufSize := nVariablesToTotal * numStages * TotalElementSize;
  cycleTotBufsAllocd := TRUE;
  FOR cycleNum := minCycle TO maxCycle DO
    IF NOT VStorage.AllocMem( handle, cycleTotBufSize) THEN
      maxCycle := cycleNum -1;    (* so allocd buffers get zapped in termproc.*)
      PassError.MemoryShortage( "cycle total buffers", TRUE);
      HALT;                  (* never reaches here. *)
    END;
    addr := VStorage.LockMem( handle);
    LowLevel.Fill( addr, cycleTotBufSize, 0);
    VStorage.UnLockMem( handle);
    cycleTotBufHandle[ cycleNum] := handle;
  END;
END InitCycleTotBuffers;


PROCEDURE DisposeCycleTotBuffers;
  VAR
    cycleNum : CARDINAL;
BEGIN
  IF cycleTotBufsAllocd THEN
    cycleTotBufsAllocd := FALSE;
    FOR cycleNum := minCycle TO maxCycle DO
      VStorage.DeallocMem( cycleTotBufHandle[ cycleNum], cycleTotBufSize);
    END;
  END;
END DisposeCycleTotBuffers;


(* -------------------------------------------------------------------- *)


PROCEDURE ReadSMDFile() : BOOLEAN;
  VAR
    variableNum : CARDINAL;
    dbFieldName : NdxTypes.RecNameStr;
    smdBufferPtr : POINTER TO ARRAY [1..MaxSMDEpochs] OF DataElementType;
    smdBufferSize: CARDINAL;
    cycle : CARDINAL;
    index0ThisVar  : CARDINAL; (* base index for current variable in cycle buf
                                 (is added to stage index, for each stage.) *)

  PROCEDURE DeallocSMDBuf;
  BEGIN
    VStorage.DosDealloc( smdBufferPtr, smdBufferSize);
  END DeallocSMDBuf;


  PROCEDURE SumVariableForCycle( cycle : CARDINAL);
    VAR
      pageNum, pageCount, epochNum, epochCount : CARDINAL;
      cycleTotBufPtr : CycleTotBufPointer;
      thisStageIndex : CARDINAL;
      overflow : ARRAY [1..MaxStages] OF BOOLEAN;
      msg : ARRAY [0..80] OF CHAR;
      iStage : CARDINAL;
      epochValue : DataElementType;
  BEGIN
    FOR iStage := 1 TO numStages DO
      overflow[iStage] := FALSE;
    END;
    cycleTotBufPtr := VStorage.LockMem( cycleTotBufHandle[ cycle]);
    DiagLog.MoreLog;
    pageNum := firstPageInCycle[cycle];
    pageCount := pageNum-nPagesToSkip-1;
    epochNum := pageCount*epochsPerPage + nEpochsToSkip;
                (* will be incremented before use. *)
    FOR pageNum := pageNum TO lastPageInCycle[cycle] DO
      INC( pageCount);
      IF pCyclesInPages^[pageCount] = CHR(cycle) THEN
        thisStageIndex := stageIndex[ pStagesInPages^[pageCount] ];
        FOR epochCount := 1 TO epochsPerPage DO
          INC(epochNum);
          epochValue := smdBufferPtr^[epochNum];
          IF epochValue = MAX(DataElementType) THEN
            overflow[thisStageIndex] := TRUE;
            StrEdit2.Concat4(dbFieldName, " overflowed in stage ",
                            pStagesInPages^[pageCount], ", epoch ", msg);
            DiagLog.Msg( msg);
            DiagLog.Card( epochNum);
            DiagLog.Msg( ", page ");
            DiagLog.Card( pageNum);
            DiagLog.MsgCardEOL( ", cycle ", cycle);
          ELSE
            INC( cycleTotBufPtr^[ index0ThisVar + thisStageIndex], epochValue);
          END; (* if epochValue *)
        END; (* for *)
      ELSE
        INC(epochNum, epochsPerPage);
      END;
    END; (* for *)
    DiagLog.LessLog;
    VStorage.UnLockMem( cycleTotBufHandle[ cycle] );
    FOR iStage := 1 TO numStages DO
      IF overflow[iStage] THEN
        cycleTotBufPtr^[ index0ThisVar + iStage] := MAX(TotalElementType);
      END;
    END;
  END SumVariableForCycle;


BEGIN (* procedure ReadSMDFile *)
  InitCycleTotBuffers;
  DiagLog.MoreLog;
  DiagLog.Msg( "Summarizing variables from analysis file ");
  DiagLog.MsgEOL( smdFileName);
  DiagLog.LessLog;

  smdBufferSize := DataElementSize * nEpochsInSMD;
    (* nEpochsInSMD was already set in OpenOrCreateOutputFile. *)
  VStorage.DosAlloc( smdBufferPtr, smdBufferSize);
  index0ThisVar := 0;

  PassError.DisplayCountMsg( "Reading analysis results (SMD) file, variable ",
                             "","");
  FOR variableNum := 1 TO nVariablesToTotal DO
    PassError.DisplayCount( variableNum);
    GetNameOfVarN( variableNum, dbFieldName);
    IF NOT GetVariableData( dbFieldName, smdBufferPtr, smdBufferSize) THEN
      PassError.StopWaitingPlease;
      PassError.MessageBox4( "Data for variable ", dbFieldName,
                             " are corrupted in file ", smdFileName);
      DeallocSMDBuf;
      RETURN FALSE;
    END;
    FOR cycle := minCycle TO maxCycle DO
      SumVariableForCycle(cycle);
    END;
    INC(index0ThisVar, numStages);
  END;
  PassError.StopWaitingPlease;
  DeallocSMDBuf;
  CloseSMDFile;
  RETURN TRUE;
END ReadSMDFile;

(* -------------------------------------------------------------------- *)

PROCEDURE CloseOutputFile;
BEGIN
  IF outputFileIsOpen THEN
    DBMisc.DisposeDBFile( outputDBP);
    outputFileIsOpen := FALSE;
  END;
END CloseOutputFile;


PROCEDURE GetNameOfVarN( varNum : CARDINAL; VAR name : NdxTypes.RecNameStr);
  (* Gets name from dbf field list, which must have been set up. *)
BEGIN
  M2Strings.Assign(
      outputDBP^.fieldlist^[ dbFieldNums[ NHeaderFields + varNum]].name, name);
END GetNameOfVarN;


PROCEDURE PrepareAppend( db : DBMisc.PDBF);
  (* Set a db file to prepare for appending a record to end of file.
    This code was copied from ModBase3.AppendBlank, but without the
    call to WriteDBRec, because we don't actually  want to write it,
    just prepare it for writing.
    **** Should be in DBMisc or DBMisc2. Also in PDDScore.MOD.
    **** Even this is inefficient, because I think it only permits
    ***  one record at a time in the modbase buffer, where we should be
    ***  able to fit many tens of records. But with caching, that may
    ***  not be the end of the world..
  *)
BEGIN (* procedure PrepareAppend *)
  WITH db^ DO
    NumRecords:=1;
    BufferOffset := 0;
    INC( numofrecords );
    currentrecnum := numofrecords;
    start := numofrecords;
    LowLevel.Fill(  currentrec, length, " " );
  END; (* with db *)
END PrepareAppend; (* procedure *)



(* -------------------------------------------------------------------- *)
PROCEDURE OpenOrCreateOutputFile() : BOOLEAN;
  (* This database has the following required fields:
    Same for all records per subject-night:
      Study
      Condition
      Group number
      Channel number
      Signal label/code
      Subject ID
      Sleep date & time
      User-defined (blank)
    Varying with each record:
      cycle number
      hour number
      sleep stage
      number of epochs summed in this cycle for this stage.
      number of epochs not summed because of artifacts (this cycle, this stage).
  *)
  VAR
    totalDBFieldString : ARRAY [0..MaxCharsInTotalStrings] OF CHAR;
    fieldListPtr : DBCreat2.FieldListPointer;
    dbFieldNum, smdRecNum : CARDINAL;
    dbFieldName : NdxTypes.RecNameStr;
    varHead     : VariableHeaderType;
    outputFList : DBCreat2.FieldList;
    variableNum : CARDINAL;
    erms : StringIO.ErrorMessage;


  PROCEDURE InitFieldList;
    (* side effect: will reduce nVariablesToTotal if there are too many
       variables to fit in an output file (including header fields).
    *)
    VAR
      dumCard, nFieldsAvail : CARDINAL;
  BEGIN
    StrEdit2.Concat4( TotalDBFields1, TotalDBFields2, TotalDBFields3, "",
                      totalDBFieldString);
    IF NOT DBCreat2.InitFieldList( outputFList, MaxDBFields) OR
      NOT DBCreat2.AddFields( outputFList, totalDBFieldString)
    THEN
      HALT;
    END;
    DBCreat2.GetFieldListPointer( outputFList, fieldListPtr,
                                  dumCard, nFieldsAvail);
    nVariablesToTotal := Numbers.Min( nVariablesToTotal, nFieldsAvail);
  END InitFieldList;


  PROCEDURE RemoveFieldList;
  BEGIN
    DBCreat2.RemoveFieldList( outputFList);
  END RemoveFieldList;


  PROCEDURE AddFieldToList;
    (* calculates field width.decimals, then adds to DBF field list. *)
    VAR
      width     : CARDINAL;
      nDecimals : INTEGER;
      panPrefixes    : ARRAY [0..PassVarDefs.PrefixStrLen] OF CHAR;
      variablePrefix : ARRAY [0..PassVarDefs.PrefixLength-1] OF CHAR;
  BEGIN
    (**** Not sure what's best way to calc field width & decimals.
     ***  We want to avoid producing insignificant digits.
    *)
    panPrefixes := PassVarDefs.VarPrefixes;
    M2Strings.Assign( dbFieldName, variablePrefix);
    width := SigFigsInTotal + 1;
    CASE VAL( PassVarDefs.PrefixEnum,
              PosUtils.Pos( variablePrefix, panPrefixes) DIV
              (PassVarDefs.PrefixLength+1))
    OF
      vIAM       : nDecimals := PassVarDefs.IAMdecim; |
      vCUL, vDCL : nDecimals := PassVarDefs.CULdecim; |
      vTIM, vDTM : nDecimals := PassVarDefs.TIMdecim; |
      vMIN, vMAX,
            vAVG : nDecimals := PassVarDefs.DCdecim;  |
      vPOW       : nDecimals := PassVarDefs.FFTdecim;
                   width     := PassVarDefs.FFTwidth;

      ELSE   nDecimals := 0; DEC(width);
    END; (* case PosUtils.Pos *)

   (****
    for now, not using the following "smart" calculation of field widths:

    IF varHead.high = MaxCardFloat THEN
      (* integer-valued variable; no need to worry about rounding. *)
      width := SigFigsInTotal;
      nDecimals := 0;
    ELSE
      (* we'll give it an extra decimal place, to avoid rounding errors: *)
      nDecimals := - MathLib0.entier(
                        MathLib0.ln(varHead.high/MaxCardFloat) / LN10
                        ) + 1;
      IF nDecimals <= 0 THEN
        (* integer results; be sure we can hold big enough totals: *)
        width := SigFigsInTotal + CARDINAL(-nDecimals);
        nDecimals := 0;
      ELSE
        (* Fraction, so must have at least one whole digit and decimal point. *)
        width := Numbers.Max( SigFigsInTotal, nDecimals + 1) + 1;
      END;
    END;

   ****)

    IF NOT DBCreat2.AddField( outputFList, dbFieldName, "N", width, nDecimals) THEN
      HALT;
    END;
  END AddFieldToList;


BEGIN (* procedure OpenOrCreateOutputFile *)
  IF NOT Environ2.ValidFilename( PCTParms.CTS.outputFileName, erms) THEN
    PassError.ShowDosError( PCTParms.CTS.outputFileName,
      " is not a valid filename for the totals output database",
      erms);
    RETURN FALSE;
  END;
  PassError.PleaseWait1("Opening or creating output database...");
  InitFieldList;
  variableNum := 0;

  FOR smdRecNum := smdFileNRecs TO 1 BY -1 DO (* because they're reverse sort *)
    IF variableNum < nVariablesToTotal THEN
      GetNdxRecordName( smdRecNum, dbFieldName);
      IF NOT PosUtils.Present( dbFieldName, RecordNamesToSkip) THEN
        INC(variableNum);
        IF NOT GetVariableHeader( dbFieldName, varHead) THEN
          HALT; (* we already checked this in OpenSMDFile. *)
        END;
        AddFieldToList;
        smdHighRanges[variableNum] := varHead.high;
      END; (* if variableNum *)
    END;
  END; (* for smdRecNum *)

  IF DBMisc.NewDBFile( outputDBP, PCTParms.CTS.outputFileName, "",
                       OutputFileMode)
  THEN
    outputDBP^.Safety := FALSE;
  ELSIF NOT DBCreat2.CreateFile( PCTParms.CTS.outputFileName, outputFList,
                                 outputDBP)
  THEN
    HALT;
  END;
  outputFileIsOpen := TRUE;

  (* If the file is new, the following is a bit redundant, but the field
    numbers need to be filled in one way or another!
  *)
  FOR dbFieldNum := 1 TO NHeaderFields + nVariablesToTotal DO
    (* For each dbf field (in the order we would have created them): *)
    M2Strings.Assign( fieldListPtr^[dbFieldNum].name, dbFieldName);
    (* find out where in the actual database it is: *)
    IF NOT DBMisc.DBFieldNumber( outputDBP, dbFieldName,
                                 dbFieldNums[dbFieldNum] )
    THEN
      RemoveFieldList;
      PassError.MessageBox4("Already existing database ",
                            PCTParms.CTS.outputFileName,
                "does not contain required field ", dbFieldName);
      RETURN FALSE;
    END;
  END;
  RemoveFieldList;
  RETURN TRUE;
END OpenOrCreateOutputFile;


PROCEDURE MakeCurrentDateTimeString( VAR str : ARRAY OF CHAR);
  (**** copied from PDSMain. *)
  VAR
    dateTimeNow : TimeDate.Time;
BEGIN
  TimeDate.GetTime( dateTimeNow);
  TimeDate.TimeToString( dateTimeNow, str);
END MakeCurrentDateTimeString;


PROCEDURE WriteOutputFile() : BOOLEAN;
  VAR
    recCount : CARDINAL;
    totIndex : CARDINAL;
    cycleNum, thisStageIndex : CARDINAL;
    thisStage : CHAR;
    variableNum : CARDINAL;
    cycleTotBufPtr : CycleTotBufPointer;
    totalTime : DTConfig.DateTimeType;
    outputParms :
      ARRAY [1..MaxVariables] OF
        RECORD OPA : RECORD  (* shorthand *)
          scale : REAL;
          width : CARDINAL;
          dec   : CARDINAL;
          fieldNum : CARDINAL;
        END; END;


  PROCEDURE HeadFieldNum( whichField : DBHeaderEnum) : CARDINAL;
  BEGIN
    RETURN dbFieldNums[ ORD(whichField) + (1 - ORD(MIN(DBHeaderEnum)))];
  END HeadFieldNum;


  PROCEDURE OutputHeadString( whichField : DBHeaderEnum; str : ARRAY OF CHAR);
  BEGIN
    DBFields.Replace( outputDBP^, HeadFieldNum( whichField), str);
  END OutputHeadString;


  PROCEDURE OutputHeadCard( whichField : DBHeaderEnum; num : CARDINAL );
  BEGIN
    DBMisc.PutDBCardinal( outputDBP, HeadFieldNum( whichField), num);
  END OutputHeadCard;


  (** **
    PROCEDURE PutDBLongInt
              (   dbp           : DBMisc.PDBF;      (* in *)
                  fieldNum      : CARDINAL;         (* in *)
                  num           : LONGINT           (* in *)
              );
      (**** based on DBMisc.PutDBCardinal. Should be in DBMisc. *)
      VAR
        str : ARRAY [0..10] OF CHAR;
    BEGIN
      (* LongIntegerToStr pads left with blanks. If width is not enough,
      it will exceed width, if it can without overflowing str size. *)
      StrConv.LongIntegerToStr( num, dbp^.fieldlist^[fieldNum].size, str);
      DBFields.Replace( dbp^, fieldNum, str);
    END PutDBLongInt;

    PROCEDURE OutputHeadLong( whichField : DBHeaderEnum; num : LONGINT );
    BEGIN
      PutDBLongInt( outputDBP, HeadFieldNum( whichField), num);
    END OutputHeadLong;
  ** **)

    PROCEDURE OutputHeadReal( whichField : DBHeaderEnum; num : REAL );
      (** Assumes that the number is valid for this field. *)
      VAR
        realStatus : DBMisc.RealNumType;
        fieldNum : CARDINAL;
    BEGIN
      fieldNum := HeadFieldNum( whichField);
      DBMisc.PutDBReal( outputDBP, fieldNum,
               (**** This (decimals) param of PutDBReal should be eliminated : *)
                        outputDBP^.fieldlist^[fieldNum].decplaces,
                        num, realStatus);
    END OutputHeadReal;

  PROCEDURE OutputHeaderFields;
  BEGIN
    OutputHeadString( DBHStudy,     thisStudy);
    OutputHeadString( DBHCond,      thisCond);
    OutputHeadString( DBHGroup,     DTConfig.COI.GroupName);
    OutputHeadString( DBHSignal,    thisSignal);
    OutputHeadString( DBHSubject,   thisSubject);
    OutputHeadString( DBHDateTime,  DTConfig.COI.SleepDateTime);
    OutputHeadString( DBHScoreCode, PDDParms.CYP.parmName);
    OutputHeadString( DBHScorer,    PCTParms.CTS.scoreCode);
    OutputHeadReal(   DBHAnalStart, Numbers2.FloatLongInt(
                                    DTConfig.COI.StartAnalSecs) / SecsPerMin);
    OutputHeadString( DBHAnalCode,  thisAnal);
    OutputHeadString( DBHArtifacts, PCTParms.CTS.artifactList);
    OutputHeadString( DBHUserField, PCTParms.CTS.userField);
    OutputHeadString( DBHTotalTime, totalTime);
    OutputHeadString( DBHStartEvent,PCTParms.CTS.startAtEvent);
    OutputHeadString( DBHStage,     thisStage);

    OutputHeadCard( DBHChan,  PCTParms.CTS.chanNum);
    IF totalMode = tmByCycles THEN
      OutputHeadCard( DBHCycle,        cycleNum);
      OutputHeadCard( DBHPeriodNum,    0);
    ELSE
      OutputHeadCard( DBHCycle,        0);
      OutputHeadCard( DBHPeriodNum,    cycleNum);
    END;
    OutputHeadCard( DBHPeriodFirstEp, firstPageInCycle[cycleNum]);
    OutputHeadCard( DBHPeriodLastEp,   lastPageInCycle[cycleNum]);
    WITH pageCounts[ cycleNum, thisStageIndex] DO
      OutputHeadCard( DBHNEpochs, clean);
      OutputHeadCard( DBHNEpArt,  artifact);
    END;
  END OutputHeaderFields;


  PROCEDURE InitializeOPA;
    (* initialize outputParms array (OPA) *)
    VAR
      variableNum : CARDINAL;
      dbFieldName : NdxTypes.RecNameStr;
  BEGIN
    FOR variableNum := 1 TO nVariablesToTotal DO
      GetNameOfVarN( variableNum, dbFieldName);
      WITH outputParms[variableNum] DO   (* shorthand OPA *)
        OPA.fieldNum := dbFieldNums[ NHeaderFields + variableNum];
        WITH outputDBP^.fieldlist^[OPA.fieldNum] DO
          OPA.width := size;
          OPA.dec   := decplaces;
        END;
        OPA.scale := Numbers2.PowerOfTen( OPA.dec) *
                     smdHighRanges[variableNum] / MaxCardFloat;
      END;
    END;
  END InitializeOPA;


  PROCEDURE OutputOneTotal( numOut : TotalElementType);
    VAR
      numStr : ARRAY [0..20] OF CHAR;
  BEGIN
    WITH outputParms[variableNum] DO   (* shorthand OPA *)
      IF numOut = MAX(TotalElementType) THEN
        numStr := "********************";
      ELSE
        (* Note: the "FALSE" param here means that the number
            has already been scaled to integer magnitude: *)
        Numbers2.RealToStr( Numbers2.FloatLongInt(numOut) * OPA.scale,
                             OPA.dec, OPA.width, FALSE, numStr);
      END;
      DBFields.Replace( outputDBP^, OPA.fieldNum, numStr);
    END;
  END OutputOneTotal;

  PROCEDURE SuccessMsg;
    VAR
      numstr : ARRAY [0..5] OF CHAR;
      msg : ARRAY [0..80] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( recCount, 1, numstr);
    StrEdit2.Concat4( "Summary completed. Wrote ", numstr, " records to ",
                      PCTParms.CTS.outputFileName, msg);
    IF NOT PassBegEnd.batchMode THEN
      PassError.MessageBox1( msg);
    END;
    DiagLog.MoreLog;
    DiagLog.MsgEOL( msg);
    DiagLog.LessLog;
  END SuccessMsg;

BEGIN (* procedure WriteOutputFile *)
  InitializeOPA;
  MakeCurrentDateTimeString( totalTime);
  recCount := 0;
  PassError.DisplayCountMsg( "Writing output database record ","","");
  FOR cycleNum := minCycle TO maxCycle DO
    cycleTotBufPtr := VStorage.LockMem( cycleTotBufHandle[ cycleNum]);
    FOR thisStage := MIN(StageChar) TO MAX(StageChar) DO
      thisStageIndex := stageIndex[thisStage];
      totIndex := thisStageIndex;      (* will be incremented for variables. *)
      IF totIndex # 0 THEN (* if this stage occurred in some cycle *)
        INC(recCount);
        PrepareAppend( outputDBP);
        PassError.DisplayCount( recCount);
        OutputHeaderFields;
        IF pageCounts[ cycleNum, thisStageIndex].exists THEN
        	FOR variableNum := 1 TO nVariablesToTotal DO
        	  OutputOneTotal( cycleTotBufPtr^[ totIndex]);
        	  INC(totIndex, numStages);
        	END;
				(* August 20, 2003 - for consistency in output records, write a record
				   even for stages which did not exist in this cycle: *)
				ELSE
        	FOR variableNum := 1 TO nVariablesToTotal DO
        	  OutputOneTotal( TotalElementZero);
        	END;
        END;
        ModBase3.WriteDBRec( outputDBP^);
      END; (* if totIndex *)
    END; (* for thisStage *)
    VStorage.UnLockMem( cycleTotBufHandle[ cycleNum] );
  END; (* for cycleNum *)
  PassError.StopWaitingPlease;
  IF recCount=0 THEN
    PassError.LogNextMessage;
    PassError.MessageBox1("No pages were found to total");
    RETURN FALSE;
  END;
  SuccessMsg;
  RETURN TRUE;
END WriteOutputFile;



(* -------------------------------------------------------------------- *)
(* -------------------------------------------------------------------- *)

PROCEDURE PCTControl( overlaid : BOOLEAN );
  (* Run the cycle total program.
    If not overlaid, don't install suboverlays - caller must be linked
    to them in this case.
  *)
  VAR
    ok : BOOLEAN;
BEGIN
  ok :=
    BasicInit( overlaid)     AND
    CheckParms()             AND
    AssembleFilenames()      AND
    OpenSMDFile()            AND (* 8/97 moved to before ReadScoreFile *)
    ReadScoreFile()          AND
    OpenOrCreateOutputFile() AND
    ReadSMDFile()            AND
    WriteOutputFile();
  Disposal;
END PCTControl;


END PCTMain.
(* CRC = 45237;109 02 04 22 24 08 *)
