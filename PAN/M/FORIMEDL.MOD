IMPLEMENTATION MODULE ForIMedL;
(*
Copyright (c) Delta Software, 1991-2002. All rights reserved.
System:     PASS PLUS
Last Edit:  March 28, 2002 4:18PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Medilog W95.

  **** This version only reads file segment 1 (normally this is all
  ***  that there is).
  ***  Also only supports 1-second packets (see proc ReadBuf).

  Developed for San Francisco VAMC (Neylan) using information supplied by
    Steven H. Woodward" <woodward@ICON.PALO-ALTO.MED.VA.GOV>

Revision History:
  October 22, 1998 - new, based on ForiCNS2.
  May 28, 2000 - add LFN support for dig file access.
  March 28, 2002 - add /CALOVERRIDE switch to not restrict the calib range.
*)
FROM SYSTEM IMPORT ADDRESS, ADR, BYTE, SIZE;
IMPORT FileIO, M2Strings, StringIO, StrConv;
IMPORT FileModes, OsInterface;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  MinMEDLChanNum = 1;
  MaxMEDLChanNum = 32;  (* other channels will be ignored *)
  BytesPerSample = 2;   (* other channels will be ignored *)

  MinMEDLSample = -4*1024;
  MaxMEDLSample =  -(MinMEDLSample+1);  (* other channels will be ignored *)
  ScalerMEDLtoPass = 2;       (**** Non-portable? *)

  DigFileMode = FileModes.ReadAccess + FileModes.ShareRead;

TYPE
  LookupInfo =
    RECORD LUI: RECORD
      perCycle : CARDINAL; (* samples per cycle *)
      posInCycle : CARDINAL; (* starting position in cycle *)
      perBuf   : LONGINT; (* samples per buffer *)
      samplesInFile : LONGINT;
    END; END;

  (*$A-*)
  String17 = ARRAY [0..16] OF CHAR;
  String20 = ARRAY [0..19] OF CHAR;
  MediNum  = String17;
  DateTime = String20;

CONST
  (* Control header and record header are at start of file: *)
  MedilogControlHeaderLength = 615; (* at BOF; we don't use this. *)
TYPE
  MedilogRecordHeader =
    RECORD MRH : RECORD
      RawFileFormat : String17;
      RawDataOffset : MediNum; (* Size of all headers combined. *)
      dum1 : ARRAY [1..16] OF CHAR;
      StartRecording, EndRecording, StartFragment, EndFragment : DateTime;
      SecondsPerPacket, PacketBytes, NumChannels : MediNum;
      dum2 : ARRAY [1..58] OF CHAR;
      NumSections : MediNum;
    END; END; (* record *)

  (* Then comes one section header per section (only support first, now): *)
  MedilogSectionHeader =
    RECORD MSH : RECORD
      StartSection, EndSection : DateTime;
      BlankOrData : MediNum; (* =1 if data *)
    END; END; (* record *)

  (* Then comes padding of unknown length, then all the channel headers.
    These should be located by counting backwards from MRH.RawDataOffset.
   *)
  MedilogChannelHeader =
    RECORD MCH : RECORD
      ChanNum :MediNum;
      ChanType : MediNum; (* "13" for EMG, EEG, EOG, 6 for EKG, 11 for event *)
      ChanName : String20;
      AttribType : MediNum; (* "4" for all normal AC signals. *)
      Units : String20;
      MinVal, MaxVal : MediNum; (* must match calibrated values. *)
      DataType : MediNum; (* "2" for all normal AC signals. *)
      MinDigVal, MaxDigVal : MediNum; (* -4096 to 4095 for AC signals. *)
      SampleBytes : MediNum; (* 2 for AC signals *)
      SamplesPerPacket : MediNum;
      dum : ARRAY [1..107] OF CHAR;
    END; END; (* record *)

  (* The channel headers are followed immediately by the first data packet. *)

  (*$A=*)

VAR
  chanInfo : ARRAY PassTypes.ChannelRange OF LookupInfo;
  fileName: PassTypes.LongFileName;
  digFileHandle : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
 (* All buffers are the same size: user-defined, but integer seconds: *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;
  bytesPerCycle : CARDINAL;
  secondsInRecord : LONGINT;
  FileHeaderSizeLong : LONGINT;


PROCEDURE FileOpOK( errMsg : StringIO.ErrorMessage; s1, s2 : ARRAY OF CHAR
                  ) : BOOLEAN;
  (* Displays error message and returns false if error. *)
BEGIN
  IF errMsg # StringIO.NoError THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( s1, s2, errMsg);
    RETURN FALSE;
  END;
  RETURN TRUE;
END FileOpOK;


PROCEDURE OpenFile( VAR handle : CARDINAL) : BOOLEAN;
BEGIN
  IF NOT FileOpOK( FileModes.OpenWithModeLFN( handle, fileName, DigFileMode),
                   "Cannot open Medilog file ", fileName)
  THEN
    handle := 0;
    RETURN FALSE;
  END;
  RETURN TRUE;
END OpenFile;


PROCEDURE CloseFile( VAR handle : CARDINAL);
  VAR
    dumbool : BOOLEAN;
BEGIN
  dumbool := FileOpOK( FileIO.CloseHandle( handle), "Cannot close Medilog file ",
                       fileName);
END CloseFile;


PROCEDURE ReadFile( handle : CARDINAL; VAR buffer : ARRAY OF BYTE) : BOOLEAN;
  VAR
    ok : BOOLEAN;
BEGIN
  ok:= FileOpOK( FileIO.BlockRead( handle, ADR(buffer), SIZE(buffer)),
                  "Cannot read Medilog file ", fileName);
  RETURN ok;
END ReadFile;


PROCEDURE ProcessHeaders() : BOOLEAN;
  (* Validates header.
    Computes LUI.perCycle and LUI.posInCycle.
  *)
  VAR
    numMEDLChans : CARDINAL;
    (* these vars are read, then checked later: *)
    bytesPerPacket : CARDINAL;
    calMinVals, calMaxVals : ARRAY PassTypes.ChannelRange OF REAL;


  PROCEDURE CorruptedFileHeader( msg : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    PassError.MessageBox4("The header of Medilog data file, ", fileName,
      ", has been corrupted: ", msg);
    RETURN FALSE;
  END CorruptedFileHeader;

  PROCEDURE TestNum( VAR name : ARRAY OF CHAR; ok : BOOLEAN ) : BOOLEAN;
  BEGIN
    IF ok THEN
      RETURN TRUE;
    END;
    RETURN CorruptedFileHeader(name);
  END TestNum;

  PROCEDURE ReadLong( name : ARRAY OF CHAR;
                      VAR instr : MediNum; VAR result : LONGINT ) : BOOLEAN;
  BEGIN
    RETURN TestNum(name, StrConv.StrToLongInteger( instr, 0, result));
  END ReadLong;

  PROCEDURE ReadCard( name : ARRAY OF CHAR;
                      VAR instr : MediNum; VAR result : CARDINAL ) : BOOLEAN;
  BEGIN
    RETURN TestNum(name, StrConv.StrToCardinal( instr, 0, result));
  END ReadCard;

  PROCEDURE ReadReal( name : ARRAY OF CHAR;
                      VAR instr : MediNum; VAR result : REAL ) : BOOLEAN;
  BEGIN
    RETURN TestNum(name, StrConv.StrToReal( instr, 0, result));
  END ReadReal;

  PROCEDURE ValidateRecordHeader() : BOOLEAN;
    VAR
      recordHeader : MedilogRecordHeader;
      secPerPacket : REAL;
      numSects : CARDINAL;
  BEGIN
    FileIO.SetFilePtr( digFileHandle, FileIO.FromStart,
                       VAL(LONGINT,MedilogControlHeaderLength));
    IF NOT ReadFile( digFileHandle, recordHeader) THEN
      RETURN FALSE;
    END;
    WITH recordHeader DO
      IF NOT (
        ReadLong("RawDataOffset", MRH.RawDataOffset, FileHeaderSizeLong) AND
        ReadReal("SecondsPerPacket", MRH.SecondsPerPacket, secPerPacket) AND
        ReadCard("PacketBytes", MRH.PacketBytes, bytesPerPacket) AND
        ReadCard("NumChans", MRH.NumChannels, numMEDLChans) AND
        ReadCard("NumSects", MRH.NumSections, numSects)
        )
      THEN
        RETURN FALSE;
      END; (* if *)
    END; (* with *)
    IF FileHeaderSizeLong <
      VAL(LONGINT, MedilogControlHeaderLength) +
      VAL(LONGINT, SIZE(MedilogRecordHeader)) +
      VAL(LONGINT, SIZE(MedilogSectionHeader) * numSects) +
      VAL(LONGINT, SIZE(MedilogChannelHeader)) *
      VAL(LONGINT, SIZE(numMEDLChans))
    THEN
      RETURN CorruptedFileHeader("Inconsistent header size");
    END;
    IF secPerPacket # 1.0 THEN
      PassError.MessageBox2(
      "This Medilog data file uses a non-standard packet length, which PASS PLUS ",
      "cannot read. Please contact Delta Software for support of this format"
      );
      RETURN FALSE;
    END;
    IF numSects # 1 THEN
      PassError.MessageBox3(
        "This Medilog data file contains more than one section. Only the ",
        "data in the first section will be correctly synchronized. Please ",
        "contact Delta Software for support of multiple sections");
    END;
    (**** secondsInRecord should be initialized from StartSection and EndSection. *)
    secondsInRecord := MAX(LONGINT);
    RETURN TRUE;
  END ValidateRecordHeader;


  PROCEDURE ValidateEachMEDLChannel() : BOOLEAN;
    VAR
      chan, passChan : CARDINAL;
      chanCount : CARDINAL;
      chanHeader : MedilogChannelHeader;
      minVal, maxVal : REAL;
      minDig, maxDig : LONGINT;
      sampBytes, sampsPerPacket : CARDINAL;
  BEGIN
    FOR passChan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      chanInfo[ passChan].LUI.perCycle := 0;
    END;
    (* Guaranteed to be > section headers, (validated above): *)
    FileIO.SetFilePtr( digFileHandle, FileIO.FromStart,
        FileHeaderSizeLong -
        VAL(LONGINT, numMEDLChans) *
        VAL(LONGINT, SIZE(MedilogChannelHeader)));
    bytesPerCycle := 0;
    FOR chanCount := 1 TO numMEDLChans DO
      IF NOT ReadFile( digFileHandle, chanHeader) THEN
        RETURN FALSE;
      END;
      WITH chanHeader DO  (* shorthand MCH *)
        IF NOT (
          ReadCard("ChanNum", MCH.ChanNum, chan) AND
          ReadReal("MinVal", MCH.MinVal, minVal) AND
          ReadReal("MaxVal", MCH.MaxVal, maxVal) AND
          ReadLong("MinDig", MCH.MinDigVal, minDig) AND
          ReadLong("MaxDig", MCH.MaxDigVal, maxDig)
          )
        THEN
          RETURN FALSE;
        END;
        IF NOT (
          ReadCard("SampleBytes", MCH.SampleBytes, sampBytes) AND
          ReadCard("SampsPerPacket", MCH.SamplesPerPacket, sampsPerPacket)
          )
        THEN
          RETURN FALSE;
        END; (* if *)
      END; (* with *)
      IF (sampBytes = 0) OR (sampsPerPacket = 0) THEN
        RETURN CorruptedFileHeader("sample size or count is zero");
      END;
      IF (sampsPerPacket > MAX(CARDINAL) DIV sampBytes) OR
          (MAX(CARDINAL) - sampsPerPacket * sampBytes < bytesPerCycle)
      THEN
        PassError.MessageBox1(
            "Total sample rate in Medilog file is too high to process");
        RETURN FALSE;
      END;
      IF (chan >= MinMEDLChanNum) AND (chan<= MaxMEDLChanNum) AND
          (sampBytes = BytesPerSample) AND
          (minDig = VAL(LONGINT,MinMEDLSample)) AND
          (maxDig = VAL(LONGINT,MaxMEDLSample))
      THEN
        (* otherwise, the channel will be tolerated but can't be used *)
        passChan := chan + PassTypes.MinChanNum - MinMEDLChanNum;
        WITH chanInfo[ passChan] DO
          LUI.perCycle := sampsPerPacket;
          LUI.posInCycle := bytesPerCycle;
        END;
        calMinVals[passChan] := minVal;
        calMaxVals[passChan] := maxVal;
      END; (* if *)
      INC(bytesPerCycle, sampsPerPacket * sampBytes);
    END; (* for *)
    IF bytesPerCycle # bytesPerPacket THEN
      RETURN CorruptedFileHeader("Inconsistent packet size");
    END;
    RETURN TRUE;
  END ValidateEachMEDLChannel;


  PROCEDURE ValidateEachPassChannel() : BOOLEAN;
    VAR
      chan : PassTypes.ChannelRange;
      chanstr, freqstr : ARRAY [0..5] OF CHAR;
      MEDLFreq : CARDINAL;
      CTI : DTChannels.ChannelTempInfoType;
      calOverride : BOOLEAN;
  BEGIN
    calOverride := OsInterface.CheckCommandLine("/CALOVERRIDE");
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH *)
        IF OCH.inUse THEN
          StrConv.CardinalToStr( chan, 1, chanstr);
          WITH chanInfo[chan] DO (* shortcut LUI*)
            MEDLFreq := LUI.perCycle;
          END;
          IF MEDLFreq = 0 THEN
            PassError.MessageBox4(
              "PASS channel ", chanstr,
              " is not allowed; either it is not in present in this Medilog ",
              "data file or it is an unsupported data type");
            RETURN FALSE;
          END;
          IF OCH.sampleFreq # MEDLFreq THEN
            StrConv.CardinalToStr( MEDLFreq, 1, freqstr);
            PassError.MessageBox4(
              "Sampling frequency in PASS channel ", chanstr,
              " does not match the sample frequency in the Medilog data file: ",
              freqstr);
            RETURN FALSE;
          END;
          DTChannels.GetChanTemp( chan, CTI);
          IF ( ABS(calMinVals[chan] + CTI.calibrateScale * 0.5 - CTI.calibOffset)+
              ABS(calMaxVals[chan] - CTI.calibrateScale * 0.5 - CTI.calibOffset)
              > CTI.calibrateScale * 1.0E-6)
             AND NOT calOverride
          THEN
            PassError.MessageBox3(
              "Calibration values for PASS channel ", chanstr,
" do not match the minimum and maximum data values specified in the Medilog data file");
            RETURN FALSE;
          END; (* if *)
        END; (* if OCH.inUse *)
      END; (* with DTChannels.CHI.ChannelInfo *)
    END; (* for chan *)
    RETURN TRUE;
  END ValidateEachPassChannel;

BEGIN
  RETURN
    ValidateRecordHeader() AND
    ValidateEachMEDLChannel() AND
    ValidateEachPassChannel();
END ProcessHeaders;



PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files, and initializes one buffer per dig channel. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)
  VAR
    cyclesPerBuf : CARDINAL;
    cyclesInFile : LONGINT;
    chan    : CARDINAL;
    CTI : DTChannels.ChannelTempInfoType;
BEGIN
  DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
  M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);

  OvlTermProc.Install( CloseDigFile);
  IF NOT OpenFile( digFileHandle) THEN
    RETURN FALSE;
  END;

  IF NOT ProcessHeaders() THEN
    RETURN FALSE;
  END;
  cyclesPerBuf := DTConfig.COI.DigFileBufSize DIV bytesPerCycle;
  IF cyclesPerBuf = 0 THEN
    INC(cyclesPerBuf);
  END;

  bufBytes := cyclesPerBuf * bytesPerCycle;
  bufBytesLong := VAL(LONGINT, bufBytes);

  OvlTermProc.AllocateAuto( readBuf1, bufBytes, "dig read buffer 1");
  OvlTermProc.AllocateAuto( readBuf2, bufBytes, "dig read buffer 2");
  posInBuf1 := -1L;
  posInBuf2 := -1L;
  buf1      := FALSE;

  cyclesInFile :=
      ( FileIO.FileLength( digFileHandle) - FileHeaderSizeLong ) DIV
      VAL(LONGINT, bytesPerCycle);
  IF cyclesInFile > secondsInRecord THEN
    cyclesInFile := secondsInRecord;   (* don't analyze undefined tail if any *)
  END;
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH chanInfo[chan] DO
      LUI.perBuf := VAL(LONGINT, LUI.perCycle) * VAL(LONGINT, cyclesPerBuf);
      LUI.samplesInFile := VAL(LONGINT, LUI.perCycle) * cyclesInFile;
    END;
  END;
  RETURN TRUE;
END InitDigFiles;


PROCEDURE CloseDigFile;
  (* Close digitization files. Also done automatically on overlay termination *)
  VAR
    fileError : StringIO.ErrorMessage;
BEGIN
  IF digFileHandle # 0 THEN
    fileError := FileIO.CloseHandle( digFileHandle);
    digFileHandle := 0;
  END;
END CloseDigFile;



PROCEDURE NSamplesInFile( chan : PassTypes.ChannelRange)
                    : PassTypes.SampleCount;
  (* Before reading a pre-existing dig files, tells you how big the file *)
  (* actually is. (Not required, but useful.) *)
BEGIN
  RETURN chanInfo[chan].LUI.samplesInFile;
END NSamplesInFile;


PROCEDURE GetPos( posWanted : LONGINT) : BOOLEAN;
  (* Get the required buffer; read it only if necessary. *)
  (* Local proc, called by ReadData. *)
  VAR
    erms     : StringIO.ErrorMessage;
BEGIN
  IF posInBuf1 = posWanted THEN
    buf1 := TRUE;
    readBuf := readBuf1;
    RETURN TRUE;
  END;
  IF posInBuf2 = posWanted THEN
    buf1 := FALSE;
    readBuf := readBuf2;
    RETURN TRUE;
  END;

  (* need to read it from disk. Read into least recently used buffer. *)
  buf1 := NOT buf1;
  IF buf1 THEN
    posInBuf1 := posWanted;
    readBuf   := readBuf1;
  ELSE
    posInBuf2 := posWanted;
    readBuf   := readBuf2;
  END;

  FileIO.SetFilePtr( digFileHandle, FileIO.FromStart, posWanted);
  erms := FileIO.BlockRead(digFileHandle, readBuf, bufBytes);
  IF (erms # StringIO.NoError) AND (erms # StringIO.PartialRead) THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading Medilog data file ", fileName, erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END GetPos;


PROCEDURE ReadData
          (   chan           : PassTypes.ChannelRange;(* channel to read. *)
              sampPos        : PassTypes.SampleCount;  (* samp # in file (0+)*)
          VAR count          : CARDINAL;          (* num samples to read. *)
              dest           : PassTypes.PSamples (* output pointer. *)
          )                  : BOOLEAN;           (* data read ok. *)
  (* Read samples from the digitization file. *)
  (* If ReadData returns false, then count will be smaller upon return, *)
  (* indicating the actual # samples that were obtained. *)
  (* For convenience, we only consider the file to extend as far as its *)
  (* last full block. *)
  (* **** 8/94 Assuming that each call to ReadData will only access
     ***  data within a single cycle (valid assumption in fact because
     ***  a cycle is a second and calling modules (pan and pdd) only
     ***  read a fifobuf at a time, and fifobufs never cross 1-sec boundaries.
     ***  But not very robust for the future; when I generalize foreign
     ***  file access, I'll want to be able to concatenate data from
     ***  several cycles in one call of ReadData (as we now can with most
     ***  foreign file modules, of necessity).
   *)
  VAR
    ok : BOOLEAN;
    maxCount : LONGINT;
    localPerCycle : CARDINAL;
    localPosInCycle : CARDINAL;
    cycleAddress : ADDRESS;
    cycleNumInBuf, indexInCycle, countInBuf : CARDINAL;
    posWanted : LONGINT;
    pData : PassTypes.PSamples;
    sample : PassTypes.SAMPLE;
    ii : CARDINAL;

BEGIN
  WITH chanInfo[chan] DO   (* LUI shorthand *)
    maxCount := LUI.samplesInFile - sampPos;
    IF maxCount <= 0L THEN
      count := 0;
      RETURN FALSE;
    END; (* if maxCount *)
    IF VAL(LONGINT, count) > maxCount THEN
      count := VAL(CARDINAL, maxCount);
      ok := FALSE;
    ELSE
      ok := TRUE;
    END;
    posWanted := (sampPos DIV LUI.perBuf) * bufBytesLong + FileHeaderSizeLong;
    IF NOT GetPos(posWanted) THEN
      count := 0;
      RETURN FALSE;
    END;

    localPerCycle := LUI.perCycle;
    localPosInCycle := LUI.posInCycle;
    countInBuf := VAL(CARDINAL, sampPos MOD LUI.perBuf);
  END; (* with *)
  cycleNumInBuf := countInBuf DIV localPerCycle;
  indexInCycle  := countInBuf MOD localPerCycle;
  IF indexInCycle + count > localPerCycle THEN
    (**** see asterisked note at start of procedure. Assume is all in 1 cycle. *)
    PassError.FatalError1("Logic error 1 in ForiMEDL");
  END;
  cycleAddress := readBuf + cycleNumInBuf * bytesPerCycle;
  pData := PassTypes.PSamples( cycleAddress + localPosInCycle +
                               indexInCycle*BytesPerSample);
  FOR ii := 0 TO count-1 DO
    sample := pData^[ii];
    IF sample < MinMEDLSample THEN
      sample := MinMEDLSample;
    ELSIF sample > MaxMEDLSample THEN
      sample := MaxMEDLSample;
    END;
    (*$R-*)
    dest^[ii] := (sample - MinMEDLSample) DIV ScalerMEDLtoPass; (**** Non-portable *)
    (*$R=*)
  END; (* for ii *)
  RETURN ok;
END ReadData;

BEGIN  (* module ForIMEDL *)
  digFileHandle := 0;
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForIMedL. (* implementation module *)
(* CRC = 53890;102 03 28 17 18 46 *)
