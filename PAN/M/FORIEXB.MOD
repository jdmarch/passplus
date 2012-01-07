IMPLEMENTATION MODULE ForIEXB;
(*
Copyright (c) Delta Software, 1997-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:22PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Pass Plus binary export files (1 file per channel).
  The EXB file consists of a header, 12 bytes long, followed by 2-byte
  unsigned samples (for a single channel.)
  Filenames: ggggAcc.EXB

Revision History:
  3/8-9/97 - new, almost identical to ForIPDG. Differences:
    file extension, validates header (start time), and adjusts calibrationScale
    based on header (as in ForiEEGS.MOD).
  May 28, 2000 - add LFN support for dig file access.  **** Incomplete
*)

IMPORT SYSTEM;
IMPORT FileIO, M2Strings, StringIO, FileModes, StrEdit, Drectory, StrEdit2,
  StrConv, Numbers2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  (* foreign filename specs: *)
  ForeignFileLength = 5;
  ForeignFileLengthMsg = "exactly 5 characters long";
  ChanStringLength = 2;
  EXBExtension = ".EXB";

TYPE
  FilePointer = LONGINT;
  (*$A-*)
  FileHeader = RECORD
      startTime : LONGINT;
      scale : REAL;
    END; (* record *)
  (*$A=*)
CONST
  (* foreign file internal format: *)
  FileHeaderSize = VAL(LONGINT,SYSTEM.SIZE(FileHeader)); (* 12 *)
  FileSampleSize = 2;
  LongFileSampleSize = 2L;

VAR
  DigIOInfo : ARRAY PassTypes.ChannelRange OF
    RECORD
    DIO : RECORD             (* this extra qualifer used as shorthand. *)
      digHandle  : CARDINAL;   (* digitization file. Open if not 0. *)
      samplesInFile : PassTypes.SampleCount;
    END; (* record  *)
    END; (* record  *)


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
    header : FileHeader;
    firstUse : BOOLEAN;
    samFreq : REAL;
    startTime, chanStartTime : REAL;

    PROCEDURE ModifyFileName( chan : CARDINAL; VAR filename : ARRAY OF CHAR);
      (* Filename must be patched together using existing path, foreign *)
      (* filename root, channel number, and standard extension. *)
      VAR
        drive    : CHAR;
        path, name : PassTypes.LongFileName;
        chanString : ARRAY [0..ChanStringLength] OF CHAR;

    BEGIN (* procedure ModifyFileName *)
      Drectory.GetDrivePathAndName( filename, drive, path, name);
      StrEdit2.Concat4( drive, ":", path, DTConfig.COI.ForeignFile, name);
      StrEdit2.CardinalToZeroStr( chan, ChanStringLength, chanString);
      StrEdit2.Concat4( name, chanString, EXBExtension, "", filename);
    END ModifyFileName; (* procedure *)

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
    PassError.MessageBox4( "Foreign file name specified during setup, ",
        DTConfig.COI.ForeignFile,  ", is incorrect; should be ",
        ForeignFileLengthMsg)
  END; (* if M2Strings.Length *)

  firstUse := TRUE;
  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DigIOInfo[channel] DO                      (* shorthand is DIO *)
      WITH DTChannels.CHI.ChannelInfo[channel] DO   (* shorthand is OCH *)
        useChan := OCH.saveDigData AND OCH.wantedNow;
        samFreq := FLOAT(OCH.sampleFreq);
      END; (* with DTChannels.CHI.ChannelInfo *)
      IF useChan THEN
        DTChannels.GetChanTemp( channel, CTI);
        ModifyFileName( channel, CTI.digFileName);
        IF NOT FileOpOK( FileModes.OpenWithModeLFN( DIO.digHandle,  CTI.digFileName,
                                FileModes.ReadAccess + FileModes.ShareRead),
                        "Can't open digitization file ", CTI.digFileName)
           OR NOT FileOpOK( FileIO.BlockRead( DIO.digHandle, SYSTEM.ADR(header),
                                              SYSTEM.SIZE(header)),
                         "Can't read from digitization file ", CTI.digFileName)
        THEN
          DIO.digHandle := 0;
          RETURN FALSE;
        END; (* if *)
        chanStartTime := Numbers2.FloatLongInt(header.startTime) / samFreq;
        IF firstUse THEN
          startTime := chanStartTime;
          firstUse := FALSE;
        ELSIF ABS(chanStartTime - startTime) > 0.001 THEN
          PassError.Beep;
          PassError.LogNextMessage;
          PassError.MessageBox3( "Digitization file ", CTI.digFileName,
            " begins at a different time than previous file(s)");
          RETURN FALSE;
        END; (* if *)
        IF header.scale <= 0.001 THEN
          PassError.Beep;
          PassError.LogNextMessage;
          PassError.MessageBox3( "Digitization file ", CTI.digFileName,
                                 " is corrupted");
          RETURN FALSE;
        END; (* if *)
        CTI.calibrateScale := header.scale *
                  FLOAT( PassTypes.MaxRawSample - PassTypes.MinRawSample);
        fileSize := FileIO.FileLength( DIO.digHandle);
        DIO.samplesInFile:=(fileSize - FileHeaderSize) DIV LongFileSampleSize;
        DTChannels.PutChanTemp( channel, CTI);
      END; (* if useChan *)
    END; (* with DigIOInfo *)
  END; (* for channel *)
  RETURN TRUE;
END InitDigFiles; (* procedure *)


PROCEDURE CloseDigFiles;
  (* Close digitization files. Also done automatically on overlay termination*)
  VAR
    channel : PassTypes.ChannelRange;
    fileError : StringIO.ErrorMessage;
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
    chanStr      : ARRAY [0..3] OF CHAR;
    fileError : StringIO.ErrorMessage;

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

    fileError := FileIO.BlockRead( DIO.digHandle, dest,
                                   count * FileSampleSize);
    IF fileError # StringIO.NoError THEN
      count := 0;
      StrConv.CardinalToStr( chan, 1, chanStr);
      PassError.Beep;
      PassError.LogNextMessage;
      PassError.ShowDosError( "Error reading from channel ", chanStr,
                              fileError);
      RETURN FALSE;
    END;
    RETURN ok;
  END; (* with DigIOInfo *)
END ReadData;


BEGIN  (* module ForIEXB *)
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFiles;
END ForIEXB. (* implementation module *)
(* CRC = 31838;100 05 28 21 22 26 *)