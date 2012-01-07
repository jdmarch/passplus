IMPLEMENTATION MODULE ForIBRQ;
(*
Copyright (c) Delta Software, 1992-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:20PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Brain Quick (BRQ)

  The BRQ file consists of a header of variable length, followed by
  a huge number of cycles.
  Each cycle contains the same interleaved pattern of 1-byte samples, one
  sample per channel. The samples are unsigned bytes, centered at 128.

  Some important values in the header are described below.

  This module treats the file as being composed of a header and a bunch of
  same-size blocks, each containing an integer number of cycles. The tail end
  of the file, which may not fill a "block", is processed correctly.

  Input is double buffered--not for parallelism, but because all channels
  are stored in the same input file, so a block will often need to be
  re-read for another channel soon.
  Since the data may be read backwards as well as forwards, the selection
  of which buffer to use must be done carefully.

Revision History:
  June 9, 1992 - new, based on ForITDS (but quite different).
  December 19-20, 1992 - finish first draft.
  December 21, 1992 - begin to use reference channels.
  December 27, 1992 - fix typo.
  January 5-8, 1993 - use new DTChannels.source, ref to identify channels.
    Don't require # channels in table to equal # channels digitized.
    MKR, not AUX, is first channel in cycle.
  January 8, 1993 - Adjust bipolar gains (and check of calib value) to
    reflect the fact that the difference of two 8-bit values is 9-bits.
  January 10, 1993 - intialize new var DTDigIO.ParallelAccess.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 19, 1995 - GetPos and ReadData return false when file error,
    not ask user whether to abort.
  May 28, 2000 - add LFN support for dig file access.
*)

FROM SYSTEM IMPORT ADDRESS, ADR, SIZE;
IMPORT FileIO, M2Strings, StringIO, Numbers, LowLevel, StrEdit, PosUtils,
  StrConv;
IMPORT FileModes, StrEdit2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;


  (* Brain Quick header record definition. Source of this info:
     document "Brain Quick file structure", undated, received 8/91,
     as amended by letter from Cristiano Rizzo to JDM, 5/29/92.
   *)
TYPE
  (* This enumeration defines the Brain Quick signal definition codes 0-25: *)
  ElectrodeEnum = (GND,FP1,FP2, F3, F4, F7, F8, FZ, C3, C4,
                    CZ, P3, P4, PZ, O1, O2, T3, T4, T5, T6,
                    EOG,EMG,ECG,PNG,AUX,MKR);
CONST
  Delimiter = "/";
  (* This string associates a name with each of the above enumerations: *)
  ElectrodeNames1 = "/GND/FP1/FP2/F3//F4//F7//F8//FZ//C3//C4//CZ//P3//P4/";
  ElectrodeNames2 = "/PZ//O1//O2//T3//T4//T5//T6//EOG/EMG/ECG/PNG/AUX/MKR/";
  SizeOfEntry = 4;           (* e.g. "/GND" or "/F3/". *)
  SizeOfElectrodeNameString = SizeOfEntry * (ORD(MAX(ElectrodeEnum))+1)+1;
  (* This string establishes the default order of signals in the data file;
     this is always correct for file types C20, C20P, A20, and A20P.
     (1 represents FP1, etc): *)
  MaxNumChannels = 24;       (* numbered from 0 to MaxNumChannels-1 *)
  MissingChanPos = MaxNumChannels;
  DefaultElectrodeOrder =
    "25/1/2/5/3/7/4/6/16/8/10/9/17/18/11/13/12/19/14/15/20/21/22/23";

TYPE
  ChannelPosRange = [0..MissingChanPos]; (* highest value means not there *)
  SigRefEnum = (REF,SIGNAL); (* low and high bytes of electrode spec *)
  ElectrodeType = ARRAY SigRefEnum OF ElectrodeEnum;
  DateTimeEnum = (Month,Day,Year,Hour,Minute,Second);
      (* relative indices of date and time. *)

  BRQHeaderType =
    RECORD
          dum1 : ARRAY [0..7] OF CHAR;
      sampleRate : CARDINAL;
          dum2 : CARDINAL;
      maxUVrange : CARDINAL;(* max range uV, peak-to-peak. 2,4,6,or 800 *)
      electrodeTable : ARRAY [0..31] OF ElectrodeType;
        (* note: this table can be incorrect in early versions of BQ,
           so for C20(P) & A20(P) it is better to use above default list. *)
          dum3 : ARRAY [0..97] OF CHAR;
      fileType : CARDINAL;
          dum4 : ARRAY [0..3] OF CHAR;
      dataIndex : CARDINAL;
      numStoredChans : CARDINAL;
      recordingDateTime : ARRAY DateTimeEnum OF CHAR;
    END; (* record  *)

CONST
  (* File types: *)
  CFIX = 128;
  C20P = 64;
  C20  = 66;
  AFIX = 129;
  A20P = 65;
  A20  = 67;

  SampleMultiplier = 16;     (* BRQ is only 8 bits, PASS is 12. *)
  (* However the difference of two samples occupies 9 bits!: *)
  BipolarMultiplier = SampleMultiplier DIV 2;

VAR
  fileName: PassTypes.LongFileName;
  fileHandle : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;
    (* contains the position (0+) of this channel in the cycle of dig data. *)
  bytesPerCycle: CARDINAL;
  cyclesPerBuf : CARDINAL;
  cyclesPerBufLong : LONGINT;
  cyclesInFile : LONGINT;
  blocksInFile : LONGINT;
  posOfLastBlock  : LONGINT;
  cyclesInLastBlock : CARDINAL;
  sizeOfLastBlock : CARDINAL;
  fileHeaderSizeLong : LONGINT;
  electrodeNameString : ARRAY [0..SizeOfElectrodeNameString] OF CHAR;
  positionOfSignal : ARRAY ElectrodeEnum OF ChannelPosRange;
  fileHead    : BRQHeaderType;

  sourcePos, refPos : ARRAY PassTypes.ChannelRange OF ChannelPosRange;


PROCEDURE InitChanConsts;
  (* Startup only; initializes arrays electrodeNameString & positionOfSignal *)
  VAR
    enumIndex : ElectrodeEnum;
    index     : CARDINAL;
    tempStr   : ARRAY [0..SizeOfElectrodeNameString] OF CHAR; (* too long, ok *)
    numStr    : ARRAY [0..3] OF CHAR;
    num       : CARDINAL;
    dumbool   : BOOLEAN;
BEGIN
  (* This line not necessary when string constants can be concatenated: *)
 M2Strings.Concat( ElectrodeNames1, ElectrodeNames2, electrodeNameString);

 (* These lines not necessary when constant arrays supported: *)
 FOR enumIndex := MIN(ElectrodeEnum) TO MAX(ElectrodeEnum) DO
  positionOfSignal[enumIndex] := MissingChanPos;
 END; (* for enumIndex *)

 StrEdit.AssignStr( DefaultElectrodeOrder, tempStr);
 index := 0;
 WHILE StrEdit2.ExtractToDelimiter( tempStr, Delimiter, numStr) DO
   dumbool := StrConv.StrToCardinal( numStr, 0, num);
   positionOfSignal[ VAL(ElectrodeEnum, num)] := index;
   INC(index);
 END; (* while StrEdit2.ExtractToDelimiter *)
END InitChanConsts;


PROCEDURE ValidateElectrodeName( str : ARRAY OF CHAR; VAR which : ElectrodeEnum)
                          : BOOLEAN;
  (* given an electrode name, find which electrode enumeration it names. *)
  VAR
    str2 : ARRAY [0..5] OF CHAR;
    index : CARDINAL;
BEGIN
  StrEdit.CrunchBlanks( str);
  StrEdit.CAPstr( str);
  StrEdit2.Concat4( Delimiter, str, Delimiter, "", str2);
  IF NOT PosUtils.PresentPos( str2, electrodeNameString, index) THEN
    RETURN FALSE;
  END; (* if NOT *)
  which := VAL(ElectrodeEnum, index DIV SizeOfEntry);
  RETURN TRUE;
END ValidateElectrodeName;



PROCEDURE ReadDigFile( addr : ADDRESS; count : CARDINAL) : BOOLEAN;
  (* LOCAL proc. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  erms := FileIO.BlockRead(fileHandle, addr, count);
  IF erms # StringIO.NoError THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Cannot read Brain Quick data file ", fileName,
                            erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END ReadDigFile;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)



  PROCEDURE OpenDigFile() : BOOLEAN;
    (* sets global variables fileName and fileHandle. *)
  VAR
    access  : FileModes.FileMode;
    fileError : StringIO.ErrorMessage;
    CTI     : DTChannels.ChannelTempInfoType;
  BEGIN
    (* read filename from the first channel specified: *)
    DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
    access := FileModes.ReadAccess + FileModes.ShareRead;
    (* create filename from path + filename (which includes extension). *)
    M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);
    fileError := FileModes.OpenWithModeLFN( fileHandle, fileName, access);
    IF fileError  # StringIO.NoError THEN
      fileHandle := 0;
      PassError.ShowDosError( "Cannot open Brain Quick data file ", fileName,
                              fileError);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END OpenDigFile;



  PROCEDURE ReadAndValidateHeader() : BOOLEAN;

    VAR
      ok      : BOOLEAN;

    PROCEDURE HeadErr( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.MessageBox4("Corrupted Brain Quick file header in ", fileName,
                             ": invalid ", str);
      RETURN FALSE;
    END HeadErr;


    PROCEDURE CheckEachChannel() : BOOLEAN;
      (* for each channel check that the table range equals the header range.*)
      VAR
        chan, chanSeq : CARDINAL;
        rangeError : BOOLEAN;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        unipolar   : BOOLEAN;
        rangeReal  : REAL;
        electrodeErr : BOOLEAN;
        electrodeStr : ARRAY [0..2*SizeOfElectrodeNameString] OF CHAR;
        CTI        : DTChannels.ChannelTempInfoType;


      PROCEDURE SetupErr( str1, str2 : ARRAY OF CHAR);
      BEGIN
        PassError.MessageBox3(
        "PASS PLUS setup channel table is incorrect for Brain Quick file: ",
        str1, str2);
      END SetupErr;


      PROCEDURE LookupElectrodeName( str : ARRAY OF CHAR;
                                     VAR pos : ChannelPosRange);
        (* if error, sets electrodeErr and modifies electrodeStr. *)
        VAR
          which : ElectrodeEnum;
      BEGIN
        IF ValidateElectrodeName( str, which) THEN
          pos := positionOfSignal[which];
          IF (pos # MissingChanPos) AND (pos < fileHead.numStoredChans) THEN
            RETURN;          (* all is well. *)
          END; (* if pos *)
        END; (* if ValidateElectrodeName *)
        (* record that an error happened. *)
        electrodeErr := TRUE;
        IF PosUtils.IsBlank( str) THEN
          StrEdit.Append( electrodeStr, " (blank)");
        ELSE
          StrEdit.Append( electrodeStr, " ");
          StrEdit.Append( electrodeStr, str);
        END; (* if PosUtils.IsBlank *)
      END LookupElectrodeName;


    BEGIN (* procedure CheckEachChannel *)
      sampError  := FALSE;
      rangeError := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      electrodeStr := "";
      FOR chanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        chan := DTChannels.CHI.ChanNums[chanSeq];
        DTChannels.GetChanTemp( chan, CTI);
        LookupElectrodeName(CTI.source, sourcePos[chan]);
        unipolar := PosUtils.IsBlank(CTI.ref);
        rangeReal :=  FLOAT(fileHead.maxUVrange);
        IF unipolar  THEN
          refPos[chan] := MissingChanPos;
        ELSE
          LookupElectrodeName( CTI.ref, refPos[chan]);
          rangeReal := rangeReal * 2.0; (* because difference of 2 samples. *)
        END; (* if NOT *)
        rangeError := rangeError OR (CTI.calibrateScale # rangeReal);
        WITH DTChannels.CHI.ChannelInfo[chan] DO    (* shorthand OCH *)
          sampError  := sampError  OR (OCH.sampleFreq # fileHead.sampleRate);
          pathError  := pathError  OR NOT OCH.saveDigData;
        END; (* with CHI.ChannelInfo *)
      END; (* for chanSeq *)
      IF rangeError THEN
        rangeError := NOT PassError.AskYesNo(
"Some 'Max uVolts (calib)' settings in PASS setup table do not match Brain Quick ",
"gain values (if bipolar, Pass value must be double BRQ's). Continue anyway?");
      END; (* if rangeError *)
      IF sampError THEN
        SetupErr("The sampling rate specified in the setup table must be the ",
        "same as in the Brain Quick file");
      END; (* if sampError *)
      IF pathError THEN
        SetupErr("You must include a digitization file path for each channel",
                 "");
      END; (* if pathError *)
      IF electrodeErr THEN
        SetupErr(
"Source or Reference electrode names are undefined or not in Brain Quick file:",
        electrodeStr);
      END; (* if electrodeErr *)
      RETURN NOT (rangeError OR pathError OR sampError OR electrodeErr);
    END CheckEachChannel;


  BEGIN (* procedure ReadAndValidateHeader *)
    IF NOT ReadDigFile( ADR(fileHead), SIZE(fileHead) ) THEN
      RETURN FALSE;
    END;

    IF (fileHead.sampleRate # 128) OR (fileHead.maxUVrange MOD 200 # 0) THEN
      RETURN HeadErr("sample rate or signal gain");
    END; (* if fileHead.sampleRate *)
    CASE fileHead.fileType OF
      C20P, A20P: ok := fileHead.numStoredChans = 24; |
      C20,  A20 : ok := fileHead.numStoredChans = 20;
      ELSE
        PassError.MessageBox2(
        "Only Brain Quick file types C20, C20P, A20, and A20P are supported. ",
        "Please contact Delta Software for support of other file types");
        ok := FALSE;
    END; (* case fileHead.fileType *)
    IF NOT ok THEN
      RETURN HeadErr("file type or channel count");
    END; (* if numStoredChans *)
    IF (ORD(fileHead.recordingDateTime[Month ]) > 12) OR
       (ORD(fileHead.recordingDateTime[Month ]) =  0) OR
       (ORD(fileHead.recordingDateTime[Day   ]) > 31) OR
       (ORD(fileHead.recordingDateTime[Day   ]) =  0) OR
       (ORD(fileHead.recordingDateTime[Hour  ]) > 23) OR
       (ORD(fileHead.recordingDateTime[Minute]) > 59) OR
       (ORD(fileHead.recordingDateTime[Second]) > 59)
    THEN
      RETURN HeadErr("recording date or time");
    END; (* if recordingDateTime *)
    IF (fileHead.dataIndex < 2400) OR (fileHead.dataIndex > 15000) THEN
      RETURN HeadErr("data address");
    END; (* if dataIndex *)
    fileHeaderSizeLong := VAL(LONGINT, fileHead.dataIndex);
    RETURN CheckEachChannel();
  END ReadAndValidateHeader;



BEGIN (* procedure InitDigFiles *)

  IF NOT OpenDigFile() OR
     NOT ReadAndValidateHeader()
  THEN
    RETURN FALSE;
  END; (* if NOT *)

  (* Next set up the read buffers. *)

  (* All buffers are the same size; typically 2K, but user-defined. *)
  bytesPerCycle := fileHead.numStoredChans;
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
    PassError.ShowDosError( "Error reading Brain Quick data file ",
                            fileName, erms);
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
  (* Read samples from the digitization file. *)
  (* If ReadData returns false, then count will be smaller upon return, *)
  (* indicating the actual # samples that were obtained. *)
  (* For convenience, we only consider the file to extend as far as its *)
  (* last full block. *)
  VAR
    fullCount : BOOLEAN;
    maxCount : LONGINT;
    cyclesToSkipInBuf: CARDINAL;
    countRemaining : CARDINAL;
    countInThisBuf : CARDINAL;
    outIndex  : CARDINAL;
    posWanted : LONGINT;
    i : CARDINAL;
    chan1, chan2 : ChannelPosRange;
    bipolar : BOOLEAN;
    cycleBuf : ARRAY PassTypes.ChannelRange OF CHAR;
    sample1, sample2, result : INTEGER;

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

  chan1 := sourcePos[chan];
  chan2 := refPos[chan];
  bipolar := chan2 # MissingChanPos;
  IF (chan1 > bytesPerCycle) OR (bipolar AND (chan2 > bytesPerCycle)) THEN
    HALT;            (* just in case, so can disable checks below: *)
  END; (* if chan1 *)
  REPEAT
    (* sets readBuf to start of cycle: *)
    IF NOT GetPos(posWanted) THEN
      count := 0;
      RETURN FALSE;
    END;
    INC(readBuf, cyclesToSkipInBuf*bytesPerCycle);
    (* The following will be ok at end of file because of countRemaining: *)
    countInThisBuf := Numbers.Min( cyclesPerBuf-cyclesToSkipInBuf,
                                   countRemaining);
    (*$R-*)
    (*$T-*)
    (*$S-*)
    FOR i := 1 TO countInThisBuf DO
      LowLevel.Move(readBuf, ADR(cycleBuf), bytesPerCycle);
      sample1 := INTEGER(ORD(cycleBuf[chan1]));
      IF bipolar THEN
        (* difference is zero-based, so need to adjust offset. *)
        sample2 := INTEGER(ORD(cycleBuf[chan2]));
        result := (sample1 - sample2) * BipolarMultiplier +
                  PassTypes.OffsetRawSample;
      ELSE
        (* unipolar: BRQ sample value simply scales into PASS value. *)
        result := sample1 * SampleMultiplier;
      END; (* if bipolar *)
      dest^[outIndex] := result;
      INC(readBuf,  bytesPerCycle);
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


BEGIN  (* module ForIBRQ *)
  InitChanConsts;
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForIBRQ. (* implementation module *)
(* CRC = 44164;100 05 28 21 20 36 *)
