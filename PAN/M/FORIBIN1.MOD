IMPLEMENTATION MODULE ForIBin1;
(*
Copyright (c) Delta Software, 1997-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:25PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - generic binary file.

  The data file holds samples from many channels, each at the same sample
  rate, interleaved in ascending channel order (first sample for each channel,
  then second sample for each channel, etc).

  Assumes that the last channel is always listed in the channel table,
  unless otherwise specified with /GBCHANS.

  The samples are uncalibrated. Default: Intel (Little Endian), signed,
  16 bit (so must drop lower 4 bits), no header.

  Switches:
    /GBHEAD n: number of bytes in file header (will be skipped); default is 0.
    /GBCHANS n: number of channels in file; default is 1 + last channel in setup
     table (because channels are numbered from 0).
    /GBZERO n: sample value at 0 volts; Default is 0, for signed samples.
     For unsigned 16, 14, or 12-bit samples, specify 32768, 8192, or 2048.
    /GBSCALE n factor between 1 and 16, used to scale samples to 12-bit range.
     Default is 16 (16-bit samples with no truncation). For 16-bit samples
     with truncation, specify 8,4,2, or 1. For 12-bit samples, specify 1.
    /GBBIGEND for Big Endian format (high byte first). Default is Little
     Endian (Intel, low byte first).


  Since all channels are sampled at the same rate, each cycle just consists
  of one sample from each channel.

Revision History:
  April 22 - May 27, 1997 - new as TEAC (from EEGSYS)
  May 27-28, 1997 - renamed to Bin1 and made generic.
  May 28, 2000 - add LFN support for dig file access.
*)
(*$A-*)

FROM SYSTEM IMPORT ADDRESS, SIZE, GETREG, SETREG, CODE, AX;
IMPORT FileIO, M2Strings, StringIO, Numbers;
IMPORT FileModes, OsInterface;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;


TYPE
  ForeignSample = INTEGER;
  SamplePtr = POINTER TO ForeignSample;

CONST
  ForeignSampleSize = SIZE( ForeignSample);
  MinimumSample = 0FFFFH;


VAR
  fileName: PassTypes.LongFileName;
  fileHandle : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;
  bytesPerCycle: CARDINAL;
  cyclesPerBuf : CARDINAL;
  cyclesPerBufLong : LONGINT;
  cyclesInFile : LONGINT;
  blocksInFile : LONGINT;
  posOfLastBlock  : LONGINT;
  cyclesInLastBlock : CARDINAL;
  sizeOfLastBlock : CARDINAL;
  fileHeaderSizeLong : LONGINT;
  nDigChans : CARDINAL;
  bigEndianGlobal : BOOLEAN;
  scaleGlobal : CARDINAL;
  zeroAdjustGlobal : CARDINAL;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)

  VAR
    temp : CARDINAL;
    sampleRate, channel : CARDINAL;

  PROCEDURE OpenDigFile() : BOOLEAN;
    (* sets global variables fileName and fileHandle. *)
    VAR
       CTI     : DTChannels.ChannelTempInfoType;
      access  : FileModes.FileMode;
      fileError : StringIO.ErrorMessage;
  BEGIN
    DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
    (* read filename from the first channel specified: *)
    access := FileModes.ReadAccess + FileModes.ShareRead;
    (* create filename from path + filename (which includes extension). *)
    M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);
    fileError := FileModes.OpenWithModeLFN( fileHandle, fileName, access);
    IF fileError  # StringIO.NoError THEN
      fileHandle := 0;
      PassError.ShowDosError( "Cannot open binary digitized data file ",
                              fileName, fileError);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END OpenDigFile;


BEGIN (* procedure InitDigFiles *)
  bigEndianGlobal := OsInterface.CheckCommandLine("/GBBIGEND");
  scaleGlobal := 16;
  IF OsInterface.CheckCommandLineNum("/GBSCALE", temp) THEN
    IF (temp >= 1) AND (temp <= 16) THEN
      scaleGlobal := temp;
    ELSE
      PassError.MessageBox1(
        "/GBSCALE switch must be followed by a number between 1 and 16");
      RETURN FALSE;
    END; (* if *)
  END; (* if *)

  IF NOT OsInterface.CheckCommandLineNum("/GBZERO", temp) THEN
    temp := 0;
  END;
  (*$R-*)
  zeroAdjustGlobal := 2048 * scaleGlobal - temp;
  (*$R=*)

  IF NOT OsInterface.CheckCommandLineNum("/GBHEAD", temp) THEN
    temp := 0;
  END;
  fileHeaderSizeLong := VAL(LONGINT, temp);

  IF NOT OpenDigFile() THEN
    RETURN FALSE;
  END; (* if NOT *)

  (**** We assume that the last channel defined in the PP group is also
    *** the last channel of the data file. *)
  nDigChans := DTChannels.CHI.ChanNums[ DTConfig.COI.NumChannels - 1] + 1;
  IF OsInterface.CheckCommandLineNum("/GBCHANS", temp) THEN
    IF temp < nDigChans THEN
       PassError.MessageBox1(
        "/GBCHANS switch value is too small for this channel table");
       RETURN FALSE;
    END; (* if *)
    IF temp > DTConfig.COI.DigFileBufSize DIV ForeignSampleSize THEN
       PassError.MessageBox1(
        "/GBCHANS switch value is too large for your dig buffer size");
       RETURN FALSE;
    END; (* if *)
    nDigChans := temp;
  END; (* if *)

  sampleRate := 0;
  FOR channel := 0 TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[channel] DO   (* shorthand is OCH *)
      IF OCH.inUse THEN
        IF sampleRate = 0 THEN
          sampleRate := OCH.sampleFreq;
        ELSIF sampleRate # OCH.sampleFreq THEN
          PassError.MessageBox2(
            "For Generic Binary files, all channels must have ",
            "the same sample rate");
          RETURN FALSE;
        END; (* if *)
      END; (* if *)
    END; (* with DTChannels.CHI.ChannelInfo *)
  END; (* for *)

  (* Next set up the read buffers. *)
  (* All buffers are the same size; typically 2K, but user-defined. *)
  bytesPerCycle := nDigChans * ForeignSampleSize;
  cyclesPerBuf := DTConfig.COI.DigFileBufSize DIV bytesPerCycle;
  cyclesPerBufLong := VAL(LONGINT, cyclesPerBuf);
  bufBytes := cyclesPerBuf * bytesPerCycle;
  bufBytesLong := VAL(LONGINT, bufBytes);

  OvlTermProc.AllocateAuto( readBuf1, bufBytes, "dig read buffer 1");
  OvlTermProc.AllocateAuto( readBuf2, bufBytes, "dig read buffer 2");
  posInBuf1 := -1L;
  posInBuf2 := -1L;
  buf1      := FALSE;

  OvlTermProc.Install( CloseDigFile);

  cyclesInFile := ( FileIO.FileLength( fileHandle) - fileHeaderSizeLong ) DIV
                  VAL(LONGINT, bytesPerCycle);
  IF cyclesInFile < 0L THEN
    cyclesInFile := 0L;
  END;
  blocksInFile := cyclesInFile DIV VAL(LONGINT, cyclesPerBuf);
  cyclesInLastBlock := VAL(CARDINAL,
                           cyclesInFile MOD VAL(LONGINT, cyclesPerBuf) );
  IF cyclesInLastBlock = 0 THEN
    sizeOfLastBlock := bufBytes;
    cyclesInLastBlock := cyclesPerBuf;
  ELSE
    INC(blocksInFile);
    sizeOfLastBlock := cyclesInLastBlock * bytesPerCycle;
  END; (* if cyclesInLastBlock *)
  posOfLastBlock := fileHeaderSizeLong + (blocksInFile-1L) * bufBytesLong;

  RETURN TRUE;
END InitDigFiles;



PROCEDURE CloseDigFile;
  (* Close digitization files. Also done automatically on overlay termination *)
  VAR
    fileError : StringIO.ErrorMessage;
BEGIN
  fileError := FileIO.CloseHandle( fileHandle);
END CloseDigFile;



PROCEDURE NSamplesInFile( chan : PassTypes.ChannelRange)
                    : PassTypes.SampleCount;
  (* Before reading a pre-existing dig files, tells you how big the file *)
  (* actually is. (Not required, but useful.) *)
BEGIN
  RETURN cyclesInFile;
END NSamplesInFile;


PROCEDURE GetPos( posWanted : LONGINT) : BOOLEAN;
  (* LOCAL proc, called by ReadData. *)
  (* Get the required buffer; read it only if necessary. *)
  VAR
    readSize : CARDINAL;
    erms     : StringIO.ErrorMessage;
BEGIN
  IF posInBuf1 = posWanted THEN
    buf1 := TRUE;
    readBuf := readBuf1;
    RETURN TRUE;
  END; (* if posInBuf1 *)
  IF posInBuf2 = posWanted THEN
    buf1 := FALSE;
    readBuf := readBuf2;
    RETURN TRUE;
  END; (* if posInBuf1 *)

  (* need to read it from disk. Read into least recently used buffer. *)
  buf1 := NOT buf1;
  IF buf1 THEN
    posInBuf1 := posWanted;
    readBuf   := readBuf1;
  ELSE
    posInBuf2 := posWanted;
    readBuf   := readBuf2;
  END; (* if buf1 *)

  FileIO.SetFilePtr( fileHandle, FileIO.FromStart, posWanted);
  IF posWanted = posOfLastBlock THEN
    readSize := sizeOfLastBlock;
  ELSE
    readSize := bufBytes;
  END; (* if posWanted *)

  erms := FileIO.BlockRead(fileHandle, readBuf, readSize);
  IF (erms # StringIO.NoError) AND (erms # StringIO.PartialRead) THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading Bin1 data file ", fileName, erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END GetPos;


PROCEDURE ReadData
          (   chan           : PassTypes.ChannelRange;(* channel to read. *)
              sampPos        : PassTypes.SampleCount;  (* samp # in file (0+)*)
          VAR count          : CARDINAL;          (* in/out: # samples read. *)
              dest           : PassTypes.PSamples (* output pointer. *)
          )                  : BOOLEAN;           (* full count read ok. *)
  (* Read samples from the digitization file.
    If ReadData returns false, then count will be smaller upon return,
    indicating the actual # samples that were obtained.

    Note: the samples are 16-bit integers: this proc returns an
    integer type, but the scale is 0 to 4095, centered at 2048.
  *)
  VAR
    fullCount : BOOLEAN;
    maxCount : LONGINT;
    cyclesToSkipInBuf: CARDINAL;
    countRemaining : CARDINAL;
    countInThisBuf : CARDINAL;
    outIndex  : CARDINAL;
    posWanted : LONGINT;
    i : CARDINAL;
    pSample : SamplePtr;
    sampleCard : CARDINAL;
    bigEndianLocal : BOOLEAN;
    scaleLocal : CARDINAL;
    zeroAdjustLocal : CARDINAL;
    bytesPerCycleLocal : CARDINAL;
    result : INTEGER;

  PROCEDURE SwapBytes( num : CARDINAL ) : CARDINAL;
  BEGIN
    SETREG( AX, num);
    CODE( 0C1H, 0C8H, 008H); (* ROR AX, 8*)
    GETREG( AX, num);
    RETURN num;
  END SwapBytes;

BEGIN
  maxCount := cyclesInFile - sampPos;  (* maximum possible given file size *)
  IF maxCount <= 0L THEN
    count := 0;
    RETURN FALSE;
  END; (* if maxCount *)
  fullCount := VAL(LONGINT, count) <= maxCount;
  IF NOT fullCount THEN
    count := VAL(CARDINAL, maxCount);
  END; (* if NOT *)
  countRemaining := count;
  (* compute file pointer size of buffer to start in: *)
  posWanted := (sampPos DIV cyclesPerBufLong) * bufBytesLong +
               fileHeaderSizeLong;
  cyclesToSkipInBuf := VAL(CARDINAL, sampPos MOD cyclesPerBufLong);
  outIndex := 0;
  bigEndianLocal := bigEndianGlobal;
  scaleLocal := scaleGlobal;
  zeroAdjustLocal := zeroAdjustGlobal;
  bytesPerCycleLocal := bytesPerCycle;

  REPEAT
    (* sets readBuf to start of cycle: *)
    IF NOT GetPos(posWanted) THEN
      count := 0;
      RETURN FALSE;
    END;
    pSample := SamplePtr(readBuf + (**** coercion *)
                  cyclesToSkipInBuf * bytesPerCycle + chan * ForeignSampleSize);
    (* The following will be ok at end of file because of countRemaining: *)
    countInThisBuf := Numbers.Min( cyclesPerBuf-cyclesToSkipInBuf,
                                   countRemaining);
    (*$R-*)
    (*$T-*)
    (*$S-*)
    FOR i := 1 TO countInThisBuf DO
      (* We must add before scaling, to avoid clumping; otherwise, everything
         from -15 to +15 will scale to 0, though it should be just from
        -7 to +8. *)
      IF bigEndianLocal THEN
        sampleCard := SwapBytes(CARDINAL(pSample^));
      ELSE
        sampleCard := CARDINAL(pSample^); (**** coerce *)
      END; (* if *)
      result := (sampleCard + zeroAdjustLocal) DIV scaleLocal;

      (**** The following are (and must be) signed comparisons: *)
      IF result < PassTypes.MinRawSample THEN
        result := PassTypes.MinRawSample;
      ELSIF result > PassTypes.MaxRawSample THEN
        result := PassTypes.MaxRawSample;
      END;

      dest^[outIndex] := result;
      pSample := SamplePtr( ADDRESS(pSample) + bytesPerCycleLocal);
      INC(outIndex);
    END; (* for i *)
    (*$R=*)
    (*$T=*)
    (*$S=*)
    DEC(countRemaining, countInThisBuf);
    INC(posWanted, bufBytes);
    cyclesToSkipInBuf := 0;
  UNTIL countRemaining = 0;
  RETURN fullCount;
END ReadData;

BEGIN  (* module ForIBin1 *)
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForIBin1. (* implementation module *)
(* CRC = 42970;100 05 28 21 25 42 *)
