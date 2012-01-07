IMPLEMENTATION MODULE ForISNT;
(*
Copyright (c) Delta Software, 1991-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:18PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Sysnet (Bixler lab)

  There are two SysNet files to be considered:

  1. The "temp file" contains a number of identification and configuration
  parameters. These params are derived from the SysNet databases, which
  are not accessed by PASS PLUS. It is the user's responsibility to create
  a temp file before running PASS PLUS. This is done as follows (according
  to Majid Matinrazm of Sysnet):

    User selects a patient, and a visit number. This pulls up the
    montage for that night's recording. User acts as if they were
    going to re-record it.  That creates the temp file for that
    night. The temp file is in the root of their program drive.

    There is a default path\name for the temp file. User can also
    specify this explicitly with the an environment variable
    **** (would a command line switch be better than an environ var?)

  The (partial) contents of the temp file is as follows.
  First there 22 lines, delimited by LF but no CR, each containing
  a field, mostly ID stuff which is ignored for now (user's responsibility
  to use normal PASS PLUS ID databases).

    Line  Contents
    ----  --------
    2     data filename (8 characters: .SRT extension not included.)
          This is validated against the filename from PASS setup.
    5     Last Name (can be used as a double check)

  Then there is one line per channel (again w/LF, not CR); the last
  channel is followed by a line with a hyphen by itself.
  There can be up to 32 channels.
  Each channel line consists of a number of fields, delimited by blanks,
  which describe that channel. Only a few of these fields are relevant:

    Field
    -----
    1     Channel number (starting with 1)
    4     Data type (usually "EEG").
    6     Sample rate (Hz).


  2. The data file itself consists of a stream of samples. First come all
  the samples for the 1st second for the first channel. Then come all the
  samples for the 1st second for the second channel, up to the last channel.
  We call this data the 1st sec's "cycle" of data. This is followed by
  the 2nd sec's cycle, etc.

  This module treats the file as being composed of a bunch of same-size
  blocks, each containing an integer number of cycles (secs). The tail end
  of the file, which does not fill a "block", is ignored.

Revision History:
  July 6, 1994-August 26, 1994  - new. modelled on ForITDS.
  September 7, 1994 - fix bugs closing input files.
  February 14, 1995 - error message, not abort, when error reading file.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 19, 1995 - GetPos and ReadData return false when file error,
    not ask user whether to abort.
  May 28, 2000 - add LFN support for dig file access. **** May be incomplete
*)
FROM SYSTEM IMPORT ADDRESS, ADR;
IMPORT FileIO, M2Strings, StringIO, PosUtils, StrEdit, EnvironUtils,
  LowLevel, StrConv, VStorage;
IMPORT FileModes, StrEdit2, Environ2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  DefaultTempFileName = "C:\TEMP.DMG";
  TempFileEnvironName = "SYSNETTEMP";
  DigFileExtension    = "SRT";
  MaxTempFileLineLength = 80;          (* actually more like 50 or 60 *)
  NumberHeaderLines = 22;
  DigFilenameLineNum = 2;
  LastNameLineNum = 5;
  ChanNumFieldNum = 1;
  SampleRateFieldNum = 6;
  FirstSysNetChanNum = 1;
  LengthOfLastChanLine = 1;
  MaxChans  = 32;
  MaxTempFileSize = MaxTempFileLineLength * (NumberHeaderLines + MaxChans);
  TempFileLineDelim  = 12C;  (* line feed *)
  TempFileFieldDelim = " ";
  BytesPerSample = 2;
  MinSysnetSample = -2048;
  MaxSysnetSample =  2047;

  FileHeaderSize = 0;
  FileHeaderSizeLong = VAL(LONGINT, FileHeaderSize);

TYPE
  TempFileLineType = ARRAY [0..MaxTempFileLineLength] OF CHAR;
  LookupInfo =
    RECORD
      LUI:                   (* shorthand *)
      RECORD
        perCycle : CARDINAL; (* samples per cycle *)
        posInCycle : CARDINAL; (* starting position in cycle *)
        perBuf   : LONGINT; (* samples per buffer *)
        samplesInFile : LONGINT;
      END;
    END;


VAR
  chanInfo : ARRAY PassTypes.ChannelRange OF LookupInfo;
  fileName: PassTypes.LongFileName;
  fileHandle : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;
  bytesPerCycle : CARDINAL;
  totalSamplesPerSecond : CARDINAL;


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


PROCEDURE ProcessTempFile() : BOOLEAN;
  (* Validates temp file against some fields from PASS setup table.
    Computes LUI.perCycle and LUI.posInCycle.
  *)
  VAR
    tempFileName : PassTypes.LongFileName;
    tempFileHandle : CARDINAL;
    sysnetDataFilename : PassTypes.ShortFileName;
    sysnetLastName     : DTChannels.SubjectLabelType;
    tempFileLength : CARDINAL;
    bufferPtr : POINTER TO ARRAY [0..MaxTempFileSize] OF CHAR;
    currentLineNumber : CARDINAL;      (* next line number *)
    currentBufferIndex : CARDINAL;     (* index in bufferPtr^ of start of line *)
    numberSysnetChannels : CARDINAL;


  PROCEDURE OpenTempFile() : BOOLEAN;
    CONST
      TempFileMode = FileModes.ReadAccess + FileModes.ShareRead;
  BEGIN
    EnvironUtils.ReadEnvironment( TempFileEnvironName, tempFileName);
    StrEdit.CrunchBlanks( tempFileName);
    StrEdit.CAPstr( tempFileName);
    IF PosUtils.IsBlank( tempFileName) THEN
      StrEdit.AssignStr( DefaultTempFileName, tempFileName);
    END;
    RETURN FileOpOK(
          FileModes.OpenWithModeLFN( tempFileHandle, tempFileName, TempFileMode),
          "Cannot open Sysnet temp file ", tempFileName)
  END OpenTempFile;


  PROCEDURE CloseTempFile;
    VAR
      dumbool : BOOLEAN;
  BEGIN
    dumbool := FileOpOK( FileIO.CloseHandle( tempFileHandle),
                         "Cannot close SysNet temp file ", tempFileName);
  END CloseTempFile;


  PROCEDURE CorruptedTempFile( msg : ARRAY OF CHAR);
  BEGIN
    PassError.MessageBox4("Sysnet temp file, ", tempFileName,
      ", has been corrupted: ", msg);
  END CorruptedTempFile;


  PROCEDURE ReadTempFileIntoBuffer() : BOOLEAN;
    VAR
      lenLong : LONGINT;
      ok : BOOLEAN;
  BEGIN
    lenLong := FileIO.FileLength( tempFileHandle);
    IF lenLong > VAL(LONGINT, MaxTempFileSize) THEN
      CorruptedTempFile( "File is too long");
      CloseTempFile;
      RETURN FALSE;
    END;
    tempFileLength := VAL(CARDINAL, lenLong);
    VStorage.DosAlloc( bufferPtr, tempFileLength);
    currentLineNumber := MAX(CARDINAL); (* to cause reset of lineNum, Index *)

    ok:= FileOpOK( FileIO.BlockRead( tempFileHandle, bufferPtr, tempFileLength),
                   "Cannot read Sysnet temp file ", tempFileName);
    CloseTempFile;
    RETURN ok;
  END ReadTempFileIntoBuffer;


  PROCEDURE DiscardTempFileBuffer;
  BEGIN
    VStorage.DosDealloc( bufferPtr, tempFileLength);
  END DiscardTempFileBuffer;


  PROCEDURE ReadLine( lineNum : CARDINAL; VAR dest : ARRAY OF CHAR) : BOOLEAN;
    (* Also removes excess blanks, and capitalizes. *)
    VAR
      rawLine : TempFileLineType;
      startOfLine, lineLength : CARDINAL; (* not counting the EOL char *)
  BEGIN
    IF currentLineNumber > lineNum THEN
      currentLineNumber := 1;
      currentBufferIndex := 0;
    END;

    REPEAT
      IF currentBufferIndex >= tempFileLength THEN
        CorruptedTempFile( "File contains too few lines");
        RETURN FALSE;
      END;
      startOfLine := currentBufferIndex;
      lineLength := LowLevel.ScanEQ( tempFileLength - currentBufferIndex,
                                     TempFileLineDelim,
                                     ADR(bufferPtr^[currentBufferIndex])
                                   );
      INC( currentBufferIndex, lineLength + 1);  (* to start of next line *)
      INC( currentLineNumber);
    UNTIL currentLineNumber > lineNum;
    M2Strings.Copy( bufferPtr^, startOfLine, lineLength, rawLine);

    StrEdit.CrunchBlanks( rawLine);
    StrEdit.CAPstr( rawLine);
    M2Strings.Assign( rawLine, dest);
    RETURN TRUE;
  END ReadLine;


  PROCEDURE ValidateEachSysnetChannel() : BOOLEAN;
    VAR
      chan, chan2, passChan, lineNum : CARDINAL;
      chanLine : TempFileLineType;
      freqTot, thisFreq : CARDINAL;

    PROCEDURE ReadField( fieldNum : CARDINAL; VAR field : ARRAY OF CHAR
                       ) : BOOLEAN;
      VAR
        i : CARDINAL;
        chanLine2 : TempFileLineType;
    BEGIN
      chanLine2 := chanLine;
      FOR i := 1 TO fieldNum DO
        IF NOT StrEdit2.ExtractToDelimiter( chanLine2, TempFileFieldDelim, field) THEN
          CorruptedTempFile( "Channel line has too few fields");
          RETURN FALSE;
        END;
      END;
      RETURN TRUE;
    END ReadField;


    PROCEDURE ReadNumField( fieldNum : CARDINAL; VAR num : CARDINAL) : BOOLEAN;
      VAR
        field : TempFileLineType;
    BEGIN
      IF NOT ReadField( fieldNum, field) THEN
        RETURN FALSE;
      END;
      IF NOT StrConv.StrToCardinal( field, 0, num) THEN
        CorruptedTempFile( "Invalid numeric field on channel line");
        RETURN FALSE;
      END;
      RETURN TRUE;
    END ReadNumField;

  BEGIN
    chan := FirstSysNetChanNum;
    passChan := PassTypes.MinChanNum;
    lineNum := NumberHeaderLines+1;
    freqTot := 0;
    LOOP
      IF NOT ReadLine( lineNum, chanLine) THEN
        RETURN FALSE;
      END;
      IF M2Strings.Length( chanLine) = LengthOfLastChanLine THEN
        EXIT;
      END;
      IF NOT ReadNumField( ChanNumFieldNum, chan2) THEN
        RETURN FALSE;
      END;
      IF chan2 # chan THEN
        CorruptedTempFile( "Channel number incorrect");
        RETURN FALSE;
      END;
      IF NOT ReadNumField( SampleRateFieldNum, thisFreq) THEN
        RETURN FALSE;
      END;
      WITH chanInfo[ passChan] DO
        LUI.perCycle := thisFreq;
        LUI.posInCycle := freqTot * BytesPerSample;
      END;
      INC( freqTot, thisFreq);
      INC(chan);
      INC(passChan);
      INC(lineNum);
    END; (* loop  *)
    numberSysnetChannels := chan - FirstSysNetChanNum;
    totalSamplesPerSecond := freqTot;
    RETURN TRUE;
  END ValidateEachSysnetChannel;


  PROCEDURE ValidateEachPassChannel() : BOOLEAN;
    VAR
      chan : PassTypes.ChannelRange;
      chanstr, freqstr : ARRAY [0..5] OF CHAR;
      sysnetFreq : CARDINAL;
      CHT : DTChannels.ChannelTempInfoType;
  BEGIN
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH *)
        IF OCH.inUse THEN
          IF chan >= numberSysnetChannels THEN
            StrConv.CardinalToStr( numberSysnetChannels, 1, chanstr);
            PassError.MessageBox3(
              "Channel number(s) in PASS channel table are too high. The highest ",
              "PASS channel number allowed with this Sysnet data file is ",
              chanstr);
            RETURN FALSE;
          END;
          StrConv.CardinalToStr( chan, 1, chanstr);
          sysnetFreq := chanInfo[chan].LUI.perCycle;
          IF OCH.sampleFreq # sysnetFreq THEN
            StrConv.CardinalToStr( sysnetFreq, 1, freqstr);
            PassError.MessageBox4(
              "Sampling frequency in PASS channel ", chanstr,
              " does not match the sample frequency in the Sysnet data file: ",
              freqstr);
            RETURN FALSE;
          END;
          DTChannels.GetChanTemp(chan, CHT);
          StrEdit.CAPstr( CHT.subjectLabel);
          IF NOT PosUtils.Equal( sysnetLastName, CHT.subjectLabel) THEN
            PassError.MessageBox4(
              "Subject last name in PASS channel ", chanstr,
              " does not match the last name in the Sysnet temp file: ",
              sysnetLastName);
            RETURN FALSE;
          END;
        END; (* if OCH.inUse *)
      END; (* with DTChannels.CHI.ChannelInfo *)
    END; (* for chan *)
    RETURN TRUE;
  END ValidateEachPassChannel;


BEGIN
  IF NOT OpenTempFile() THEN
    RETURN FALSE;
  END;
  IF NOT ReadTempFileIntoBuffer() THEN
    RETURN FALSE;
  END;
  IF NOT ReadLine( DigFilenameLineNum, sysnetDataFilename) OR
     NOT ReadLine( LastNameLineNum, sysnetLastName)
  THEN
    DiscardTempFileBuffer;
    RETURN FALSE;
  END;
  StrEdit.CAPstr( DTConfig.COI.ForeignFile);
  IF NOT PosUtils.Equal( sysnetDataFilename, DTConfig.COI.ForeignFile) THEN
    PassError.MessageBox4(
      "Data file name in PASS Group record, ",DTConfig.COI.ForeignFile,
      ", does not match the data file name in the SysNet temp file, ",
      sysnetDataFilename);
    DiscardTempFileBuffer;
    RETURN FALSE;
  END;
  IF NOT (ValidateEachSysnetChannel() AND
          ValidateEachPassChannel()
         )
  THEN
    DiscardTempFileBuffer;
    RETURN FALSE;
  END;

  DiscardTempFileBuffer;
  RETURN TRUE;
END ProcessTempFile;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files, and initializes one buffer per dig channel. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)
  CONST
    DigFileMode = FileModes.ReadAccess + FileModes.ShareRead;
  VAR
    cyclesPerBuf : CARDINAL;
    blocksInFile : LONGINT;
    chan    : CARDINAL;
    CTI : DTChannels.ChannelTempInfoType;
BEGIN
  IF NOT ProcessTempFile() THEN
    RETURN FALSE;
  END;
  (* All buffers are the same size: user-defined, but integer seconds. *)
  bytesPerCycle := totalSamplesPerSecond * BytesPerSample;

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

  OvlTermProc.Install( CloseDigFile);

  DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
  M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);
  Environ2.DefaultExtension( fileName, DigFileExtension);
  IF NOT FileOpOK( FileModes.OpenWithModeLFN( fileHandle, fileName, DigFileMode),
                   "Cannot open Sysnet digitization file ", fileName)
  THEN
    fileHandle := 0;
    RETURN FALSE;
  END;
  blocksInFile := ( FileIO.FileLength( fileHandle) - FileHeaderSizeLong ) DIV
                  bufBytesLong;
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH chanInfo[chan] DO
      LUI.perBuf := VAL(LONGINT, LUI.perCycle) * VAL(LONGINT, cyclesPerBuf);
      LUI.samplesInFile := blocksInFile * LUI.perBuf;
    END;
  END;
  RETURN TRUE;
END InitDigFiles;


PROCEDURE CloseDigFile;
  (* Close digitization files. Also done automatically on overlay termination *)
  VAR
    fileError : StringIO.ErrorMessage;
BEGIN
  IF fileHandle # 0 THEN
    fileError := FileIO.CloseHandle( fileHandle);
    fileHandle := 0;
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

  FileIO.SetFilePtr( fileHandle, FileIO.FromStart, posWanted);
  erms := FileIO.BlockRead(fileHandle, readBuf, bufBytes);
  IF (erms # StringIO.NoError) AND (erms # StringIO.PartialRead) THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading Sysnet data file ", fileName, erms);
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
    PassError.FatalError1("Logic error 1 in ForiSNT");
  END;
  cycleAddress := readBuf + cycleNumInBuf * bytesPerCycle;
  pData := PassTypes.PSamples( cycleAddress + localPosInCycle +
                               indexInCycle*BytesPerSample);
  FOR ii := 0 TO count-1 DO
    sample := pData^[ii];
    IF sample < MinSysnetSample THEN
      sample := MinSysnetSample;
    ELSIF sample > MaxSysnetSample THEN
      sample := MaxSysnetSample;
    END;
    INC(sample, PassTypes.MinRawSample - MinSysnetSample);
    dest^[ii] := sample;
  END; (* for ii *)
  RETURN ok;
END ReadData;

BEGIN  (* module ForISNT *)
  fileHandle := 0;
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForISNT. (* implementation module *)
(* CRC = 28925;100 05 28 21 19 12 *)
