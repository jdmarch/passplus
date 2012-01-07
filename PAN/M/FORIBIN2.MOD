IMPLEMENTATION MODULE ForIBin2;
(*
Copyright (c) Delta Software, 1992-2002. All rights reserved.
System:     PASS PLUS
Last Edit:  September 16, 2002
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - generic binary file (1 file per channel)

  Written to read files first exported by Neurotrac system (used by
  Dr Kim Hardin, UC Davis) then converted to binary by JDM's program
  NTBinary (Neurotrac Binary Conversion)

  Each BIN file consists of a header, 18 bytes long, followed by 2-byte
  signed samples (for a single channel.)
  Filenames: *cc.BIN, where * is arbitrary and cc is channel number.

  This initial version is not really generic.
  Later could incorporate some switches used in FORIBin1, and/or
  other switches for various header formats (fields moved or missing).


Revision History:
  August 23-29, 2002 - new, from FORIEXB, also borrowing from FORI2110.MOD.
    The main difference from FORIEXB is the ability to scale the data points
    based on the user-specified calibration scale.
    Considered doing EDF instead, but not worth the extra time right now.
  September 16, 2002 - change RawForeignRange from 0FFFFx to 10000x.
    fix bug: I computed the scaling factor wrong.
 *)

IMPORT SYSTEM;
IMPORT FileIO, M2Strings, StringIO, FileModes, StrEdit, Drectory, StrEdit2,
  StrConv, Numbers2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  (* foreign filename specs: *)
  ChanStringLength = 2;
  BinaryExtension = ".BIN";
  HeaderVersionNumber = 1;
  SecondsPerDay = 3600L * 24L;

TYPE
  FilePointer = LONGINT;
  (*$A-*)
  FileHeader = RECORD
      headerSize : CARDINAL; (* bytes in header = 18 *)
      versionNum : CARDINAL; (* initially = 1 *)
      sampleFreq : CARDINAL; (*  For validation *)
      startTime : LONGINT; (* start time in seconds, from midnight. *)
      scale : REAL;        (* multiply times integer sample value to get uVolt sample *)
    END; (* record *)
  (*$A=*)

   ForeignChannelInfo =
    RECORD
    DIO : RECORD             (* this extra qualifer used as shorthand. *)
      digHandle  : CARDINAL;   (* digitization file. Open if not 0. *)
      samplesInFile : PassTypes.SampleCount;
      (* The following are used to convert the 16 bit signed sample to a 12-bit unsigned sample: *)
      multiplier, divisor : CARDINAL; (* used with MulDiv *)
      scaledMin, scaledMax, scaledBaselineMinusNativeBaseline : CARDINAL;
    END; (* record  *)
    END; (* record  *)
CONST
  (* foreign file internal format: *)
  FileHeaderSize = VAL(LONGINT,SYSTEM.SIZE(FileHeader)); (* 18 *)
  FileSampleSize = 2;
  LongFileSampleSize = 2L;
  RawForeignRange = 256.0 * 256.0; (* really 0FFFFx, but NT uses 10000x *)
  RawNativeRange = PassTypes.MaxRawSample - PassTypes.MinRawSample +1;
  RawForeignBaselineUnsigned = 8000H; (* equivalent to 0 signed *)

VAR
  DigIOInfo : ARRAY PassTypes.ChannelRange OF ForeignChannelInfo;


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
      StrEdit2.Concat4( name, chanString, BinaryExtension, "", filename);
    END ModifyFileName; (* procedure *)

  PROCEDURE FileOpOK( errMsg : StringIO.ErrorMessage; s1: ARRAY OF CHAR
                    ) : BOOLEAN;
    (* Displays error message and returns false if error. *)
  BEGIN
    IF errMsg # StringIO.NoError THEN
      PassError.Beep;
      PassError.LogNextMessage;
      PassError.ShowDosError( s1, CTI.digFileName, errMsg);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END FileOpOK;

  PROCEDURE ErrorMsg(s1,s2,s3 : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.MessageBox4( s1, s2, s3, CTI.digFileName);
    RETURN FALSE;
  END ErrorMsg;

  PROCEDURE ValidateCard
    ( ok : BOOLEAN;
      s1 : ARRAY OF CHAR;
      num : CARDINAL;
      s2 : ARRAY OF CHAR
    ) : BOOLEAN;
    VAR
      numstr : ARRAY [0..10] OF CHAR;
  BEGIN
    IF NOT ok THEN
      StrConv.CardinalToStr(num, 1, numstr);
      RETURN ErrorMsg(s1, numstr, s2);
    END;
    RETURN TRUE;
  END ValidateCard;


  PROCEDURE ValidateTime() : BOOLEAN;
    CONST
      StrLen = 2;
    VAR
      seconds : CARDINAL;
      erms : ARRAY [0..StrLen*3+2] OF CHAR;

    PROCEDURE Append( str : ARRAY OF CHAR );
    BEGIN
      StrEdit.Append(erms, str);
    END Append;

    PROCEDURE AppendInteger( num : CARDINAL );
    VAR
      numStr : ARRAY [0..StrLen] OF CHAR;
    BEGIN
      StrEdit2.CardinalToZeroStr( num, StrLen, numStr);
      Append(numStr);
    END AppendInteger;

  BEGIN
    IF header.startTime = DTConfig.COI.ClockTimeSecs THEN
      RETURN TRUE;
    END;
    seconds := VAL(CARDINAL, header.startTime MOD 3600L);
    AppendInteger(Numbers2.LongDivCard( header.startTime, 3600) MOD 24);
    Append(":");
    AppendInteger(seconds DIV 60);
    Append(":");
    AppendInteger(seconds MOD 60);
    RETURN ErrorMsg(
      "Specified digitization start time ('Sleep time') does not match ",
      erms, ", in file ")
  END ValidateTime;


  PROCEDURE ValidateScale( ) : BOOLEAN;
    CONST
      NumWidth = 6;
      NumDec = NumWidth-2;
      MaxCalNum = 999999.0; (* 6 digit num *)
      MinCalNum = 0.1;
    VAR
      minCalib, maxCalib : REAL;
      minStr, maxStr : ARRAY [0..NumWidth] OF CHAR;
      erms : ARRAY [0..NumWidth*3] OF CHAR;
      scaledBaseline : CARDINAL;
  BEGIN
    (* Since the raw input samples are 16 bits and Pass uses 12 bit samples, we
      permit the user to specify, by the calibration setting, a range anywhere
      between 12 bits of raw data (where everything bigger is truncated) and
      the full 16 bits of raw data (where resolution is lost).
      But there is no point in permitting a calibration range larger than the
      full 16 bit rance (which would lose resolution) or smaller than 12 bit
      range (where the increased resolution would be spurious and pointless
      truncation could occur).
    *)
    minCalib := header.scale * FLOAT(RawNativeRange);
    maxCalib := header.scale * RawForeignRange;

    IF (CTI.calibrateScale < minCalib) OR (CTI.calibrateScale > maxCalib)
    THEN
      IF (minCalib < MinCalNum) OR (maxCalib > MaxCalNum)
      THEN
        RETURN ErrorMsg( "Amplitude scaling field is corrupted in file ","","");
      END;
      Numbers2.RealToStr(minCalib, NumDec, NumWidth, TRUE, minStr);
      Numbers2.RealToStr(maxCalib, NumDec, NumWidth, TRUE, maxStr);
      StrEdit2.Concat4( minStr, " and ", maxStr, "", erms);
      RETURN ErrorMsg( "Max uVolts (calib) must be between ", erms,
        ", for compatibility with file ");
    END; (* if *)

    WITH DigIOInfo[channel] DO (* shorthand is DIO *)
      Numbers2.ApproximateRatio( minCalib / CTI.calibrateScale,
        DIO.multiplier, DIO.divisor);
      (* Ensure that zero maps to zero: *)
       scaledBaseline := Numbers2.MulDiv( RawForeignBaselineUnsigned,
                          DIO.multiplier, DIO.divisor);
      (*$R-*)
      (*$T-*)
      (*$S-*)
       DIO.scaledMin := VAL(INTEGER, scaledBaseline) + PassTypes.MinSignedSample;
       DIO.scaledMax := scaledBaseline + PassTypes.MaxSignedSample;
       DIO.scaledBaselineMinusNativeBaseline :=
        scaledBaseline - PassTypes.OffsetRawSample;
      (*$R=*)
      (*$T=*)
      (*$S=*)
    END; (* with DIO *)
    RETURN TRUE;
  END ValidateScale;


BEGIN (* procedure InitDigFiles *)
  DTDigIO.TimeAvailable := TRUE; (* will always be true, except in digi mode. *)

  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DigIOInfo[channel] DO
      DIO.digHandle := 0;
    END; (* with DigIOInfo *)
  END; (* for channel *)
  OvlTermProc.Install( CloseDigFiles);

  StrEdit.CrunchBlanks( DTConfig.COI.ForeignFile);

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
        IF NOT FileOpOK( FileModes.OpenWithModeLFN( DIO.digHandle, CTI.digFileName,
                                FileModes.ReadAccess + FileModes.ShareRead),
                        "Can't open digitization file ")
           OR NOT FileOpOK( FileIO.BlockRead( DIO.digHandle, SYSTEM.ADR(header),
                                              SYSTEM.SIZE(header)),
                         "Can't read from digitization file ")
           OR NOT ValidateCard( header.headerSize = SYSTEM.SIZE(header),
                          "Header size field is ", header.headerSize,
                          " corrupted in file ")
        THEN
          DIO.digHandle := 0;
          RETURN FALSE;
        END; (* if *)

        IF NOT ValidateCard( header.versionNum = HeaderVersionNumber,
                          "Version number field is ", header.versionNum,
                          " corrupted in file ")
           OR NOT ValidateCard( FLOAT(header.sampleFreq) = samFreq,
              "Specified digitization sampling rate does not match ",
              header.sampleFreq, " in file ")
           OR NOT ValidateTime()
           OR NOT ValidateScale()
        THEN
          DIO.digHandle := 0;
          RETURN FALSE;
        END;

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
    localDIO : ForeignChannelInfo;
    scaledSample : CARDINAL;
    i : CARDINAL;

BEGIN
  localDIO := DigIOInfo[ chan];
  sampPosition := VAL(FilePointer, sampPos) * LongFileSampleSize +
                  FileHeaderSize;
  available := localDIO.DIO.samplesInFile - sampPos;
  ok := available >= VAL(PassTypes.SampleCount, count);
  IF NOT ok THEN
    IF available <= 0L THEN
      count := 0;
      RETURN FALSE;
    END;
    count := VAL(CARDINAL, available);
  END;

  FileIO.SetFilePtr( localDIO.DIO.digHandle,FileIO.FromStart, sampPosition);

  fileError := FileIO.BlockRead( localDIO.DIO.digHandle, dest,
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
  (*$R-*)
  (*$T-*)
  (*$S-*)
  FOR i := 0 TO count-1 DO
    scaledSample := Numbers2.MulDiv(
                  (VAL(CARDINAL,dest^[i]) + RawForeignBaselineUnsigned),
                  localDIO.DIO.multiplier, localDIO.DIO.divisor);
    IF scaledSample >= localDIO.DIO.scaledMax THEN
      scaledSample := PassTypes.MaxRawSample;
    ELSIF scaledSample <= localDIO.DIO.scaledMin THEN
      scaledSample := PassTypes.MinRawSample;
    ELSE
      DEC(scaledSample, localDIO.DIO.scaledBaselineMinusNativeBaseline);
    END;
    dest^[i] := scaledSample;
  END; (* for *)
  (*$R=*)
  (*$T=*)
  (*$S=*)
  RETURN ok;
END ReadData;


BEGIN  (* module ForIEXB *)
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFiles;
END ForIBin2. (* implementation module *)
(* CRC = 54322;102 09 16 21 49 12 *)
