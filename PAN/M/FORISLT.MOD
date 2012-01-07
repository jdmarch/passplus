IMPLEMENTATION MODULE ForISLT;
(*
Copyright (c) Delta Software, 1992-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:15PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - SLT (Sleep Trace).
  The SLT file has no header. It consists of 2-byte signed samples, each
  with 12 significant bits and 4 low-order zero bits.
  Filenames: CAPSxxx\Dcc.xxx, where cc is the decimal channel number
  and xxx is an arbitrary 3-character string which is in the foreign filename
  field.

Revision History:
  March 25, 1997 - new - based on PDG.
  4/1-4/97 - use PROTOCOL.xxx file to check sample frequency. Use subdirectory
    CAPSxxx within specified path. Use proc FileOpOK (from ForICNS2) to
    test fileio results.
  May 28, 2000 - add LFN support for dig file access. **** May be incomplete.
*)
IMPORT SYSTEM;
IMPORT FileIO, M2Strings, StringIO, FileModes, StrEdit, Drectory, StrEdit2,
  StrConv, VStorage;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  DigFileMode = FileModes.ReadAccess + FileModes.ShareRead;

  (* foreign filename specs: *)
  ForeignFileLength = 3;
  ForeignFileLengthMsg = "exactly 3 characters long";
  ChanStringLength = 2;
  SLTPathPrefix = "CAPS"; (* ...\CAPSxxx\ *)
  SLTFilenameRoot = "D";
  PathSep = "\";

  (* foreign file internal format: *)
  FileHeaderSize = 0L;
  FileSampleSize = 2;
  LongFileSampleSize = 2L;

  (* protocol file format *)
  ProtocolFilename = "PROTOCOL";
  BaseSampleRate = 256;        (* divide this by each channel's divisor. *)
  SampleDivisorOffset0 = 41Ch; (* file offset to rate divisor for chan 0. *)
  SampleDivisorInterval = 6Ch; (* interval from divisor 0 to 1, 1 to 2, etc *)
  MaxSLTChan = 15;
  ProtocolReadLength = SampleDivisorOffset0 + 1 +
    (MaxSLTChan-1) * SampleDivisorInterval + 1;

TYPE
  FilePointer = LONGINT;
  ProtocolBufferType = ARRAY [0..ProtocolReadLength-1] OF SYSTEM.BYTE;

VAR
  DigIOInfo : ARRAY PassTypes.ChannelRange OF
    RECORD
    DIO : RECORD             (* this extra qualifer used as shorthand. *)
      digHandle  : CARDINAL;   (* digitization file. Open if not 0. *)
      samplesInFile : PassTypes.SampleCount;
      chanStr      : ARRAY [0..3] OF CHAR;
    END; (* record  *)
    END; (* record  *)

  (* kept global for diagnostics only: *)
  fileError : StringIO.ErrorMessage;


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


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file. *)

  (* This routine will be called during setup for reanalysis, redisplay, etc. *)
  (* for opening digitization input files. *)
  VAR
    channel : PassTypes.ChannelRange;
    useChan : BOOLEAN;
    fileSize : LONGINT;
    CTI : DTChannels.ChannelTempInfoType;
    sampleRate : CARDINAL;
    pProtocolBuffer : POINTER TO ProtocolBufferType;

  PROCEDURE ModifyFileName
            ( VAR fileAndPath : ARRAY OF CHAR;    (* in/out *)
                  newName     : ARRAY OF CHAR     (* in *)
            );
    (* changes D:\pppp\filename.ext to D:\pppp\CAPSxxx\newName.xxx *)
    VAR
      drive    : CHAR;
      path, name : PassTypes.LongFileName;
  BEGIN
    Drectory.GetDrivePathAndName( fileAndPath, drive, path, name);
    StrEdit2.Concat4( drive, ":", path, SLTPathPrefix, fileAndPath);
    StrEdit2.Concat4( fileAndPath, DTConfig.COI.ForeignFile, PathSep, newName,
                      name);
    StrEdit2.Concat4( name, ".", DTConfig.COI.ForeignFile, "", fileAndPath);
  END ModifyFileName;

  PROCEDURE ModifyFileNameForChan( chan : CARDINAL;
                                    VAR fileAndPath : ARRAY OF CHAR);
    (* Filename must be patched together using existing path, foreign *)
    (* filename root, channel number, and standard extension. *)
    VAR
      chanString : ARRAY [0..ChanStringLength] OF CHAR;
      name : PassTypes.LongFileName;
  BEGIN
    StrEdit2.CardinalToZeroStr( chan, ChanStringLength, chanString);
    M2Strings.Concat( SLTFilenameRoot, chanString, name);
    ModifyFileName( fileAndPath, name);
  END ModifyFileNameForChan; (* procedure *)

  PROCEDURE ReadProtocolFile(VAR fileNameBase : ARRAY OF CHAR) : BOOLEAN;
    VAR
      filename : PassTypes.LongFileName;
      handle : CARDINAL;
      ok, dumbool : BOOLEAN;
  BEGIN (* procedure ReadProtocolFile *)
    IF pProtocolBuffer # NIL THEN
      RETURN TRUE; (* already read *)
    END;
    IF NOT VStorage.DosAvail( ProtocolReadLength) THEN
      PassError.MemoryShortage("SleepTrace protocol data", TRUE); (* aborts *)
    END; (* if *)
    VStorage.DosAlloc( pProtocolBuffer, ProtocolReadLength);

    M2Strings.Assign( fileNameBase, filename);
    ModifyFileName( filename, ProtocolFilename);
    IF NOT FileOpOK( FileModes.OpenWithModeLFN( handle, filename, DigFileMode),
                     "Cannot open SleepTrace file ", filename)
    THEN
      RETURN FALSE;
    END; (* if *)
    ok := FileOpOK(
            FileIO.BlockRead( handle, pProtocolBuffer, ProtocolReadLength),
            "Cannot read SleepTrace file ", filename);
    dumbool := FileOpOK( FileIO.CloseHandle( handle),
                         "Error closing ", filename);
    RETURN ok;
  END ReadProtocolFile;

  PROCEDURE DisposeProtocolBuf;
  BEGIN
    VStorage.DosDealloc(pProtocolBuffer, ProtocolReadLength);
  END DisposeProtocolBuf;

  PROCEDURE CheckSampleRate
            ( channel     : PassTypes.ChannelRange;
              sampleRate  : CARDINAL
            )             : BOOLEAN;
    VAR
      divisor : CARDINAL;
      chanString : ARRAY [0..ChanStringLength] OF CHAR;
      rate : CARDINAL;
      rateString : ARRAY [0..3] OF CHAR;
  BEGIN (* procedure CheckSampleRate *)
    StrConv.CardinalToStr( channel, 1, chanString);
    IF channel > MaxSLTChan THEN
      PassError.MessageBox3("Channel ", chanString,
       " is not supported: channel number too high for SleepTrace recording");
      RETURN FALSE;
    END; (* if *)
    divisor :=
      ORD(
        pProtocolBuffer^[SampleDivisorOffset0 + channel * SampleDivisorInterval]
        );
    IF (divisor = 0) OR (BaseSampleRate MOD divisor # 0) THEN
      PassError.MessageBox2(
      "SleepTrace Protocol file is corrupted; invalid sample rate for channel ",
        chanString);
      RETURN FALSE;
    END; (* if *)
    rate := BaseSampleRate DIV divisor;
    IF  rate # sampleRate THEN
      StrConv.CardinalToStr( rate, 1, rateString);
      PassError.MessageBox4(
        "The sample frequency specified during group setup does not match the sample rate (",
        rateString,
        " Hz) specified in the SleepTrace Protocol file, for channel ",
        chanString);
      RETURN FALSE;
    END; (* if *)
    RETURN TRUE;
  END CheckSampleRate;

BEGIN (* procedure InitDigFiles *)
  DTDigIO.TimeAvailable := TRUE; (* will always be true, except in digi mode. *)

  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DigIOInfo[channel] DO
      DIO.digHandle := 0;
    END; (* with DigIOInfo *)
  END; (* for channel *)
  OvlTermProc.Install( CloseDigFiles);

  StrEdit.CrunchBlanks( DTConfig.COI.ForeignFile);
  IF M2Strings.Length( DTConfig.COI.ForeignFile) # ForeignFileLength THEN
    PassError.MessageBox4( "'Foreign file name' specified during setup, ",
        DTConfig.COI.ForeignFile,  ", is incorrect; should be ",
        ForeignFileLengthMsg)
  END; (* if M2Strings.Length *)

  pProtocolBuffer := NIL  ;
  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DigIOInfo[channel] DO                      (* shorthand is DIO *)
      WITH DTChannels.CHI.ChannelInfo[channel] DO   (* shorthand is OCH *)
        useChan := OCH.saveDigData AND OCH.wantedNow;
        sampleRate := OCH.sampleFreq;
      END; (* with DTChannels.CHI.ChannelInfo *)
      IF useChan THEN
        DTChannels.GetChanTemp( channel, CTI);
        IF NOT ReadProtocolFile(CTI.digFileName) THEN
          DisposeProtocolBuf;
          RETURN FALSE;
        END; (* if *)
        IF NOT CheckSampleRate( channel, sampleRate) THEN
          VStorage.DosDealloc(pProtocolBuffer, ProtocolReadLength);
          RETURN FALSE;
        END; (* if *)
        ModifyFileNameForChan( channel, CTI.digFileName);
        IF NOT FileOpOK(
          FileModes.OpenWithModeLFN( DIO.digHandle, CTI.digFileName, DigFileMode),
          "Can't open digitization file ", CTI.digFileName)
        THEN
          DIO.digHandle := 0;
          DisposeProtocolBuf;
          RETURN FALSE;
        END; (* if *)
        fileSize := FileIO.FileLength( DIO.digHandle);
        DIO.samplesInFile:=(fileSize - FileHeaderSize) DIV LongFileSampleSize;
        StrConv.CardinalToStr( channel, 1, DIO.chanStr);
        DTChannels.PutChanTemp( channel, CTI);
      END; (* if useChan *)
    END; (* with DigIOInfo *)
  END; (* for channel *)
  DisposeProtocolBuf;
  RETURN TRUE;
END InitDigFiles; (* procedure *)


PROCEDURE CloseDigFiles;
  (* Close digitization files. Also done automatically on overlay termination*)
  VAR
    channel : PassTypes.ChannelRange;
BEGIN (* procedure CloseDigFiles *)
  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DigIOInfo[channel] DO
      IF DIO.digHandle # 0 THEN
        fileError := FileIO.CloseHandle( DIO.digHandle);
        DIO.digHandle := 0;
      END; (* if DIO.digHandle *)
    END; (* with DigIOInfo *)
  END; (* for channel *)
END CloseDigFiles; (* procedure *)


PROCEDURE NSamplesInFile( chan : PassTypes.ChannelRange)
                    : PassTypes.SampleCount;
  (* Before reading a pre-existing dig files, tells you how big the file *)
  (* actually is.  *)
BEGIN (* procedure NSamplesInFile *)
  RETURN DigIOInfo[chan].DIO.samplesInFile;
END NSamplesInFile; (* procedure *)


PROCEDURE ReadData
          (   chan           : PassTypes.ChannelRange;(* channel to read. *)
              sampPos        : PassTypes.SampleCount;  (* samp # in file (0+)*)
          VAR count          : CARDINAL;          (* num samples to read. *)
              dest           : PassTypes.PSamples (* output pointer. *)
          )                  : BOOLEAN;           (* data read ok. *)
  (* Read samples from the digitization file.
    If ReadData returns false, then count will be smaller upon return,
    indicating the actual # samples that were obtained.
 *)

  VAR
    ok             : BOOLEAN;
    sampPosition : FilePointer;
    available    : PassTypes.SampleCount;
    ii : CARDINAL;

BEGIN
  WITH DigIOInfo[ chan] DO
    sampPosition := VAL(FilePointer, sampPos) * LongFileSampleSize +
                    FileHeaderSize;
    available := DIO.samplesInFile - sampPos;
    ok := available >= VAL(PassTypes.SampleCount, count);
    IF NOT ok THEN
      IF available <= 0L THEN
        count := 0;
        RETURN FALSE;
      END;
      count := VAL(CARDINAL, available);
    END;

    FileIO.SetFilePtr( DIO.digHandle,FileIO.FromStart, sampPosition);


    IF NOT FileOpOK( FileIO.BlockRead( DIO.digHandle, dest,
                                       count * FileSampleSize),
                     "Error reading from channel ", DIO.chanStr)
    THEN
      count := 0;
      RETURN FALSE;
    END;
    FOR ii := 0 TO count-1 DO
      dest^[ii] := dest^[ii] DIV 16 + PassTypes.OffsetRawSample;
    END; (* for *)
    RETURN ok;
  END; (* with DigIOInfo *)
END ReadData;


BEGIN  (* module ForISLT *)
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFiles;
END ForISLT. (* implementation module *)
(* CRC = 45946;100 05 28 21 17 12 *)
