IMPLEMENTATION MODULE ForIPDG;
(*
Copyright (c) Delta Software, 1992-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:15PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - PDG (PDP-11 output from PDG, filtered to 1 file/channel.)
  The PDG file consists of a header, 2000H bytes long, followed by 2-byte
  samples (for a single channel.)
  Filenames: xxxxCC.PDG.

Revision History:
  January 22, 1992 - new, skeleton is from DTDigIO1.
  November 11-15, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use Get/PutChanTemp CTI instead of CHT.
  February 14, 1995 - add error msg when read error.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  May 28, 2000 - add LFN support for dig file access. **** May be incomplete.

*)

IMPORT FileIO, M2Strings, StringIO, FileModes, StrEdit, Drectory, StrEdit2,
  StrConv;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  (* foreign filename specs: *)
  ForeignFileLength = 5;
  ForeignFileLengthMsg = "exactly 5 characters long";
  ChanStringLength = 2;
  PDGExtension = ".PDG";

  (* foreign file internal format: *)
  FileHeaderSize = VAL(LONGINT,2000H);
  FileSampleSize = 2;
  LongFileSampleSize = 2L;

TYPE
  FilePointer = LONGINT;

VAR
  DigIOInfo : ARRAY PassTypes.ChannelRange OF
    RECORD
    DIO : RECORD             (* this extra qualifer used as shorthand. *)
      digHandle  : CARDINAL;   (* digitization file. Open if not 0. *)
      samplesInFile : PassTypes.SampleCount;
    END; (* record  *)
    END; (* record  *)

  (* kept global for diagnostics only: *)
  fileError : StringIO.ErrorMessage;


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
      StrEdit2.Concat4( name, chanString, PDGExtension, "", filename);
    END ModifyFileName; (* procedure *)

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

  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DigIOInfo[channel] DO                      (* shorthand is DIO *)
      WITH DTChannels.CHI.ChannelInfo[channel] DO   (* shorthand is OCH *)
        useChan := OCH.saveDigData AND OCH.wantedNow;
      END; (* with DTChannels.CHI.ChannelInfo *)
      IF useChan THEN
        DTChannels.GetChanTemp( channel, CTI);
        ModifyFileName( channel, CTI.digFileName);
        fileError := FileModes.OpenWithModeLFN( DIO.digHandle, CTI.digFileName,
                                FileModes.ReadAccess + FileModes.ShareRead);
        IF fileError  # StringIO.NoError THEN
          DIO.digHandle := 0;
          PassError.MessageBox2( "Can't open digitization file ",
                                   CTI.digFileName);
          RETURN FALSE;
        END; (* if CreateFile *)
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


BEGIN  (* module ForIPDG *)
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFiles;
END ForIPDG. (* implementation module *)
(* CRC = 19643;100 05 28 21 17 46 *)
