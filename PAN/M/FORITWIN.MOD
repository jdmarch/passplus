IMPLEMENTATION MODULE ForITwin;
(*
Copyright (c) Delta Software, 1992-2010. All rights reserved.
System:     PASS PLUS
Last Edit:  May 7, 2010
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Grass-Telefactor Twin data, for Feinberg / Campbell lab.

  Grass/Telefactor Twin REF file format:
  --------------------------------------
  Summary:
  --------
  4-second (or other fixed integer?) sequentially numbered files, each
  beginning with full headers which are identical, file-to-file, except for
  start/end time. Then come the samples in repeated cycles, each cycle
  beginning with a small header followed by one sample for each channel:
      AC & DC sample cycle (AC samples followed by DC samples).
      AC data cycle (repeated)
      AC & DC data cycle
      AC data cycle (repeated)
      etc...

  A "cycle" contains one sample per channel (possibly including DC channels),
    and a tiny cycle header.
  A "DC chunk" contains all the cycles from one set of DC samples up to the next.
  A "block" consists of multiple DC chunks. We read data in blocks.
  An integer number of blocks make up 1 second of data.
  An integer number of seconds of data make up one file.

  The sample values are 12-bit unsigned packed, 2 samples /  3 bytes.

  The sample values are unipolar, referred, during digitization, to a common
  "virtual reference" which is the mean of all specified channels (typically
  the source channels C3,C4,O1,O2,FZ,CZ,LOC,ROC). Therefore the sample values
  for the source channels will often be small and apparently noisy. Only when
  the sourece channels are referred to the reference channels (A1,A2,FH), which
  were also digitized against the "virtual reference") does a clear signal
  emerge.

  In the sample files, there are 32 AC channels and 2 DC channels, whether or
  not these are all actually used.

  The header file contains a calibration factor for each channel, based on
  periodic internal calibration of the units. If the user specifies a calib ptp
  value equal to the nominal Amplifier sensitivity (1000, 2000, or 4000 uV) for
  each AC channel, then this is equivalent to using the internal calibration
  factor. Otherwise, the user can perform a standard Pass Plus calibration
  using an external calibration signal: the result should be close to the
  Amplifier Sensitivity value.

  Sources:
  --------
  (From 2 CPP source files provided to Ian Campbell by Alfredo Bustamante,
  Grass, at the request of Guy A. Casler, Northwest Manager, Business
  Development, Grass- Telefactor, GCasler@astromed.com, see
  http://www.grass-telefactor.com Source files:
    \Foreign\Grass-Telefactor\Specifications\REFDATA.H
    \Foreign\Grass-Telefactor\Specifications\D_TUFF.CPP

  Format confirmed and clarified by Snoopy.exe exploration of sample data files
  provided by Ian Campbell to JDM.

  Additional detail:
  ------------------
  Packing method 1 is so-called "Beehive", where the 3 bytes are mapped into
  2 12-bit samples as follows:
    Samp1High8   Samp2High8 Samp1Low4 : Samp2Low4

  The file header specifies a sample rate separately for each channel,
  but the Telefactor code in D_TUFF.CPP assumes that all AC channels are
  sampled at one rate, and all DC channels at one rate which divides the AC
  rate, and that all DC channels follow all AC channels in the channel list.

  Therefore this module makes the same assumption, but verifies it during
  header validation.

  The fixed file duration is specified in the header. I assume that it is
  always an integer number of seconds. Don't know if the final file in sequence
  can be shorter than the others.

  Filenames are TMSP0001.REF, TMSP0002.REF, etc. (But support other filename
  bases, just in case.)

  Questions:
  ----------
  Is maxSampling rate the max sampling rate in this recording, as I'm assuming,
  or the max sampling rate possible with these amplifiers?

  Can there ever be more than one data block in a file? The file header format
  implies yes; observation implies no.

  Implementation notes:
  ---------------------

  Input is double buffered--not for parallelism, but because all channels are
  stored in the same input file, so a block will often need to be re-read for
  another channel soon. Since the data may be read backwards as well as
  forwards, the selection of which buffer to use must be done carefully.

  Because the samples are stored unipolar, and PASS handles (normally) bipolar
  samples, there is one level of indirection involved here. Each PASS channel
  refers to either one (unipolar) or two (bipolar) digitized channels, whose
  channel numbers bear no necessary relation to the PASS channel number.

  Support missing files, as well as starting later than file sequence 0001.

  Validate start time in first header vs in digGroup.

  No need to scale both input signals (source/ref), just the source, because
  it is generally much smaller, since it's already referred to an average
  which includes itself.

  I think better to truncate than lose resolution to compensate for bipolar
  subtraction.

  To minimize opening/closing of input files, we'll maintain an array of
  open files.

Revision History:
  October 23-29, 2002 - new, patterned after
    ForIEEGS which is 16-bit bipolar signed with calibration facator,
    and FORI2110, which is 16-bit bipolar unsiqned, pre-calibrated,
    plus start time validation from ForIBin2.
  October 30, 2002 - fix bug: can't assume Grass electrode names are upper case.
  November 1, 2002 - Warn but don't block operation if calfactor or caloffset are
    not as expected.
  November 26, 2002 - Support command line param /TWINIGNORE nnnn to permit
    program to proceed after nnnn normally fatal errors.
  November 30, 2002 - support command line param /TWINFRAC0 to ignore nonzero
    fraction time.
  January 21, 2003 - command line param /TWINSIG0 to ignore recording system
    signature. Always ignore samplingMethod field. (When Grass recovers a file
    manually, they change these 2 fields, and the last one seems unneeded.)
  January 28, 2003-
    Force reporting the first DOS open error of a given type, even mid-file.
    Reduce MaxOpenInputFiles from 30 to 20 to fix file handle shortage bug
    during analysis: if user analyzes 32 channels, then there are 32 open
    output files, plus 6 standard system and log and DSP files. Given the
    standard Pass configuration of FILES=60, this only leaves 22 handles
    for open dig files. So say 20 to leave a little room for error.
  February 10, 2003 - command line param /TWINANY "cod1,cod2,Telefactor Corp"
    to ignore any errors whose code is cod1 or cod2 or whose
    "expected value" equals one of the specified strings ("Telefactor Corp" in
    this example).
  July 30, 2008 - fix old bug where CTI.calibrateScale is rescaled each time this
    is re-run. Fix by using new CTI.calibScaleOriginal.
  August 5, 2008 - change usage of calibScaleOriginal so that other modules
    (notably RunSmoc) can tell whether  calibrateScale has been set in the
    foreign file filter.
  May 5-7, 2010 - support Twin files recorded direct to local hard disk
    See code references to variable localDisk
*)
(*$A-*)

FROM SYSTEM IMPORT ADDRESS, ADR, SIZE, BYTE, CODE;
IMPORT FileIO, M2Strings, StringIO, Numbers, LowLevel, StrEdit, PosUtils,
  StrConv, VStorage;
IMPORT FileModes, StrEdit2, Numbers2, Environ2, OsInterface;
IMPORT DiagLog;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  FileSeqNumLength = 4; (* length of seq number in "TMSP0001.REF"  *)
  MaxTwinChans  = 34; (* if necessary, should be able to increase and re-compile. *)
  ChannelNameLength = 5;
  MaxOpenInputFiles = 20; (* bigger improves performance but uses more memory & handles. *)
  DefaultGrassCalibrationFactor = 1.0; (* use when stored calib factor is garbage. *)

TYPE
  REAL4 = LONGINT;
  ForeignSample = CARDINAL;
  FornChannelRange = [1..MaxTwinChans];
  ChannelPosRange   = [0..MaxTwinChans-1];

  (* Twin REF Header format *)

  CompanySignatureType = ARRAY [0..15] OF CHAR;
  FileTypeSignatureType = ARRAY [0..13] OF CHAR;
  RecordingSystemSignatureType = ARRAY [0..15] OF CHAR;
  SoftwareVersionSignatureType = ARRAY [0..7] OF CHAR;
  SamplingMethodType = ARRAY [0..15] OF CHAR;
  ChannelNameType = ARRAY [0..ChannelNameLength] OF CHAR;
  CTime = LONGINT; (* LONGCARD better if it existed. Seconds since 1/1/1970 *)

  InitialSignaturesType =
    RECORD
      companySignature : CompanySignatureType; (* "Telefactor Corp" *)
      fileTypeSignature : FileTypeSignatureType; (* "Referential" *)
    END; (* record *)

  FileHeaderType =
    RECORD
      initialSignatures : InitialSignaturesType;
      headerSize : CARDINAL; (* 4096 ? *)
      recordingSystemSignature : RecordingSystemSignatureType; (* "EPIWalker" ? *)
      sofwareVersionSignature : SoftwareVersionSignatureType; (* "4.24" ? *)
      softwareSerialNumber : LONGINT; (* 4100 ? *)
      inputAmplifierDevice : CARDINAL; (* 1 *)
      samplingMethod : SamplingMethodType; (* "HZ" *)
      DCNotesOffset : CARDINAL; (* 1024 ? *)
      amplifierSensitivity : CARDINAL; (* 1000, 2000, or 4000 *)
      mainsFrequency : CARDINAL; (* 50 or 60 ? *)
      numInputAmplifiers : CARDINAL; (* 34: 32 AC + 2 DC ? *)
      maxSamplingRate : CARDINAL; (* should = AC rate for all channels. *)
      numberOfBits : CARDINAL; (* 12 *)
      packedData : CARDINAL; (* 1 -> 2 samples per 3 bytes *)
      secondsInFile : LONGINT; (* 4 ? *)
      startTime : CTime;
      endTime : CTime;
      eventTime : CTime; (* N/A *)
      eventCode : CARDINAL; (* N/A *)
      syncLength : CARDINAL; (* 2 - affects format of sample cycle header *)
      alarmLength : CARDINAL; (* 2 - affects format of sample cycle header *)
      TOD_Start_Time : CTime; (* N/A *)
      TOD_End_Time : CTime; (* N/A *)
      descriptorLength : LONGINT; (* 0 (if nonzero or non-6, then would need variable ChannelNameType *)
      syncAlarmRate : LONGINT; (* 0 -> Sync/Alarm header in every sample packet. *)
      (* ignore the rest of this header; FWIW, the final 2 bytes are:
        endHeaderSignature : CARDINAL; *)
    END; (* record *)

  DataBaseHeaderType =
    RECORD
      initialSignatures : InitialSignaturesType;
      headerSize : CARDINAL; (* 1024 ? *)
      (* ignore the rest of this header. *)
    END; (* record *)

  DataBlockHeaderType =
    RECORD
      syncWord1, syncWord2 : CARDINAL; (* = 0AEAEAEAEH *)
      changeFlag : CARDINAL; (* 0 -> no significant changes in header *)
      headerSize : CARDINAL; (* Including input and output descriptors: 1216 ? *)
      blockSize : LONGINT; (* including headers and samples *)
      blockNumber : LONGINT; (* 0-based within file. = 0 *)
      systemTime : CTime; (* = startTime (maybe useful in multi-block file *)
      fractionTime : CARDINAL; (* 0 (nonzero sample count within second) *)
      VCRtime : CTime; (* N/A *)
      VCRframeCount : LONGINT; (* N/A *)
      numInputs : CARDINAL; (* 34 ? *)
      numBits : CARDINAL; (* 12 *)
      bipolarData : CARDINAL; (* 0 = unsigned *)
      packedData : CARDINAL; (* 1, as above *)
      inputDescriptorOffset : CARDINAL; (* 44 ? - offset relative to this header start *)
      numOutputsDisplayed : CARDINAL; (* N/A *)
      outputDescriptorOffset : CARDINAL; (* N/A *)
    END; (* record *)

  InputDescriptorType =
    RECORD
      selector : CARDINAL; (* small for A/C, large ( >60000) for DC
                            for localDisk, no pattern observed. *)
      sampleRate : CARDINAL; (* should = maxSamplingRate, for A/C channels *)
      calFactor : REAL4; (* between 0.8 and 1.2. multiply this times sample value *)
      calOffset : REAL4; (* 0.0 for AC. DC not supported. *)
      Label : ChannelNameType; (* assuming descriptorLength = 0 -> default *)
    END; (* record *)

  (* If descriptorLength <> 0 or 6, we can't use a static array type, because
   the length of the array elements will be determined at runtime. *)
  InputDescriptorArrayType = ARRAY [0..MaxTwinChans-1] OF InputDescriptorType;

  (* end of Twin REF header format  *)

  RunTimeParmsForChan =
    (* for a particular Pass Plus "channel" *)
    RECORD
      srcOffset,
      refOffset    : ChannelPosRange; (* packed sample starts at what byte offset? *)
      srcOddParity,
      refOddParity : BOOLEAN;        (* parity of position of packed samples *)
      top, bottom : CARDINAL;        (* MulDiv factors for ref adjustment *)
      offset : INTEGER;             (* combined offset in LSB *)
      bipolar : BOOLEAN;             (* are ref*, top, bottom defined? *)
    END;

VAR
  permittedErrors : CARDINAL; (* initially 1 greater than param from /TWINIGNORE nnnn *)
  ignoreFrac : BOOLEAN; (*  set from /TWINFRAC0  *)
  ignoreSig  : BOOLEAN;
  ignoreAnyString : ARRAY [0..100] OF CHAR;
  (* these are set during the validation of the headers in the first file: *)
  dataOffset : LONGINT;
  recordingStartTime, recordingEndTime : CTime; (* first file *)
  sampleRateAC, sampleRateDC : CARDINAL;
  cyclesPerDCchunk : CARDINAL;
  numChansAC, numChansDC, numChansUnused : CARDINAL; (* numChanUsed added for localDisk format *)
  sizeCycleAC,
  sizeCycleACDC : CARDINAL; (* bytes per single sample cycle, including cycle headers *)
  extraBytesPerDCcycle : CARDINAL; (* compared to a "normal" AC cycle. *)
  size1Second : CARDINAL; (* bytes, including cycle headers *)
  secondsPerFile : LONGINT;
  blocksPerFile : CARDINAL;
  cycleHeaderSize : CARDINAL; (* = sync length + alarm length = 4 *)

  (* Open input files: *)
  inputFileInfo : ARRAY [0..MaxOpenInputFiles-1] OF
    (* Circular buffer. Thus if file N is open, then
     inputFileInfo[ N MOD MaxOpenInputFiles].sequenceNum  = N *)
    RECORD
      fileHandle : CARDINAL;
      sequenceNum : CARDINAL; (* 0 if not open. *)
    END; (* record *)

  firstFileSeq,
  lastFileSeq : CARDINAL;

  fileNameBase : PassTypes.LongFileName; (* not including seq num & extension *)
  fileExtension : ARRAY [0..4] OF CHAR;
  pInputDescriptorArray : POINTER TO InputDescriptorArrayType;

  fileName : PassTypes.LongFileName;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  blockNumInBuf1, blockNumInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bytesPerBlock   : CARDINAL;
  cyclesPerBlock : CARDINAL;
  cyclesInFile : LONGINT;
  chanParms  : ARRAY PassTypes.ChannelRange OF RunTimeParmsForChan;
  lastFileError : StringIO.ErrorMessage;
  localDisk : BOOLEAN; (* recorded direct to local hard disk -> format differences *)

PROCEDURE ConvertSingleToDouble( in : REAL4 ) : REAL;
  (* Because Logitech M2 has no single (REAL4) type, we use a longint to stand in
      for it. (Lazy, should define type).
    Note that when this proc is local, the locations of n and result are
    [BP+4] and [BP+8] respectively. When exported, these are 2 greater.
    Also note that the local version uses a RET (0C2H), and the exported
    version uses RETF (0CAH). Confusingly the disassemblers call them both
    "RET". See Numbers2.FloatLongInt.
  *)
BEGIN
  CODE( 0D9h, 46h, 4h);      (* FLD   DWORD PTR [BP+0004] *)
  CODE( 0DDH,05EH,008H);     (* FSTP  QWORD PTR [BP+08] *) (* return value *)
  CODE( 0C9h);               (* LEAVE *)
  CODE( 0C2h, 4h, 0);        (* RET   4 *)
END ConvertSingleToDouble;


PROCEDURE Normalize( VAR str : ARRAY OF CHAR);
BEGIN
  StrEdit.CAPstr( str);
  StrEdit.CrunchBlanks( str);
END Normalize;


(* ---------------------------- *)

PROCEDURE ConstructFilename( fileSeq : CARDINAL );
  (* sets global variable fileName *)
  VAR
    numStr : ARRAY [0..FileSeqNumLength] OF CHAR;
BEGIN
  StrEdit2.CardinalToZeroStr(fileSeq, FileSeqNumLength, numStr);
  StrEdit2.Concat4( fileNameBase, numStr, fileExtension, "", fileName);
END ConstructFilename;

PROCEDURE OpenAndValidateFile( fileSeq : CARDINAL; firstTime : BOOLEAN ) : BOOLEAN;
(* Opens and validates a file. firstTime is only true when the first file
  is opened for the first time, during initialization.
  If it is true, then pInputDescriptorArray^ must already have been allocated,
  and ready to read into.
 *)
  VAR
    fileHeader : FileHeaderType;
    dataBaseHeader : DataBaseHeaderType;
    dataBlockHeader :  DataBlockHeaderType;
    fileOffset : LONGINT;
    error : BOOLEAN;
    chan : CARDINAL;
    tempCal : REAL;
    calibError : BOOLEAN;

  PROCEDURE OpenDigFile() : BOOLEAN;
    (* if successful, sets inputFileInfo[..],
     and global variables fileName, fileHandle. *)
    VAR
      access  : FileModes.FileMode;
      fileError : StringIO.ErrorMessage;
  BEGIN
    ConstructFilename( fileSeq);
    WITH inputFileInfo[ fileSeq MOD MaxOpenInputFiles] DO
      IF fileHandle # 0 THEN
        IF sequenceNum = fileSeq THEN
          IF fileSeq # lastFileSeq THEN (* why are we opening an open file?? ****)
            PassError.LogNextMessage;
            PassError.MessageBox2(
              "Please report non-fatal program error 1 opening file ", fileName);
          END; (* if *)
          RETURN TRUE;
        END; (* if *)
        CloseFileBySeq( sequenceNum);
      END;
      sequenceNum := fileSeq;
      access := FileModes.ReadAccess + FileModes.ShareRead;
      fileError := FileModes.OpenWithModeLFN( fileHandle, fileName, access);
      IF fileError  # StringIO.NoError THEN
        fileHandle := 0;
        (* don't report the same mid-recording error repeatedly. *)
        IF (fileError # lastFileError) OR firstTime OR
           (fileSeq = firstFileSeq) OR (fileSeq = lastFileSeq)
        THEN
          lastFileError := fileError;
          PassError.Beep;
          PassError.LogNextMessage;
          PassError.ShowDosError( "Cannot open Twin REF file ", fileName,
                                  fileError);
        END;
        RETURN FALSE;
      END;
    END; (* with *)
    RETURN TRUE;
  END OpenDigFile;


PROCEDURE ReadDigFile( addr : ADDRESS; readOffset : LONGINT; count : CARDINAL;
  msg : ARRAY OF CHAR) : BOOLEAN;
  (* LOCAL proc. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  WITH inputFileInfo[ fileSeq MOD MaxOpenInputFiles] DO
    FileIO.SetFilePtr( fileHandle, FileIO.FromStart, readOffset);
    erms := FileIO.BlockRead(fileHandle, addr, count);
  END;
  IF erms # StringIO.NoError THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( msg, fileName, erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END ReadDigFile;


  PROCEDURE Check( ok : BOOLEAN; str1, str2, str3, str4 : ARRAY OF CHAR);
    VAR
      ermsg, errorID : ARRAY [0..100] OF CHAR;
  BEGIN
    IF error OR ok THEN
      RETURN;
    END;
    M2Strings.Assign(str2, errorID);
    StrEdit.CAPstr(errorID);
    IF PosUtils.Present(errorID, ignoreAnyString) THEN
      RETURN;
    END;
    PassError.Beep;
    PassError.LogNextMessage;
    StrEdit2.Concat4( str1, str2, str3, str4, ermsg);
    PassError.MessageBox3("Corrupted or unsupported REF file ", fileName, ermsg);
    IF permittedErrors > 0 THEN
      DEC(permittedErrors);
      IF permittedErrors > 0 THEN
        RETURN;
      ELSE
        PassError.MessageBox1("Too many errors found: aborting");
      END; (* if *)
    END; (* if *)
    error := TRUE;
  END Check;

  PROCEDURE CheckS( in1, in2 : ARRAY OF CHAR );
  BEGIN
    Check( PosUtils.Equal( in1, in2), ". Expected ", in2, " but found ", in1);
  END CheckS;

  PROCEDURE CheckC( in1, in2 : CARDINAL; id : ARRAY OF CHAR );
  BEGIN
    IF in1 # in2 THEN
        CheckL( VAL(LONGINT, in1), VAL(LONGINT, in2), id);
    END;
  END CheckC;

  PROCEDURE CheckL( in1, in2 : LONGINT; id : ARRAY OF CHAR );
    VAR
      numStr : ARRAY [0..10] OF CHAR;
  BEGIN
    StrConv.LongIntegerToStr(in1, 1, numStr);
    Check( in1 = in2, ". Field ", id, " equals ", numStr);
  END CheckL;

  PROCEDURE CheckB( ok : BOOLEAN; id : ARRAY OF CHAR);
  BEGIN
    Check(ok, "Error in field ", id, "","");
  END CheckB;

  PROCEDURE CheckSigs( VAR sigs : InitialSignaturesType );
  BEGIN
    CheckS( sigs.companySignature, "Telefactor Corp");
    StrEdit.CrunchBlanks( sigs.fileTypeSignature);
    CheckS( sigs.fileTypeSignature, "Referential");
  END CheckSigs;


  PROCEDURE ValidateTime() : BOOLEAN;
    CONST
      StrLen = 2;
    VAR
      startTimeInDay : LONGINT;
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
    erms := "";
    startTimeInDay := recordingStartTime MOD (24L*3600L);
    IF startTimeInDay = DTConfig.COI.ClockTimeSecs THEN
      RETURN TRUE;
    END;
    seconds := VAL(CARDINAL, startTimeInDay MOD 3600L);
    AppendInteger(Numbers2.LongDivCard( startTimeInDay , 3600) MOD 24);
    Append(":");
    AppendInteger(seconds DIV 60);
    Append(":");
    AppendInteger(seconds MOD 60);
    PassError.LogNextMessage;
    PassError.MessageBox4(
      "Specified digitization start time ('Sleep time') does not match ",
      erms, ", in file ", fileName);
    RETURN FALSE;
  END ValidateTime;

  PROCEDURE CalErr( Label, msg : ARRAY OF CHAR; digs : CARDINAL );
    VAR
      erms : ARRAY [0..200] OF CHAR;
  BEGIN
    IF PosUtils.Present(Label, "SAO2 HR DC3 DC4 DC5 DC6 DC7 DC8") THEN
      RETURN (* Workaround for localDisk unused channels **** Very kludgy **** *)
    END; (* if *)
    DiagLog.MoreLog;
    StrEdit2.Concat4( Label, " channel in Grass-TWIN file ", fileName, "", erms);
    DiagLog.MsgEOL( erms);
    DiagLog.MsgRealEOL(msg, tempCal, digs);
    DiagLog.LessLog;
    calibError := TRUE;
  END CalErr;


BEGIN (* procedure OpenAndValidateFile *)
  IF NOT OpenDigFile() THEN
    RETURN FALSE;
  END;
  fileOffset := 0L;
  IF NOT ReadDigFile( ADR(fileHeader), fileOffset, SIZE(fileHeader),
      "Error reading file header" )
  THEN
    RETURN FALSE;
  END;
  error := FALSE;
  WITH fileHeader DO
    CheckSigs( initialSignatures);
    CheckB(headerSize > SIZE(fileHeader), "1HSI");
    localDisk := PosUtils.EqualVal(recordingSystemSignature, "EEG  H2O"); (* NB 2 spaces *)
    IF NOT (localDisk OR ignoreSig) THEN
      (*  Manually rescued files may have this different: *)
      CheckS( recordingSystemSignature, "EPIWalker");
    END;
    (* Manually rescued files may have this different, and its point is unclear:
      CheckS( samplingMethod, "HZ");
    *)
    CheckB( amplifierSensitivity MOD 1000 = 0, "1ASE");
    CheckC( numberOfBits, 12, "1NBI");
    CheckC( packedData, 1, "1PDA");
    (*$R-*)
    CheckL( secondsInFile, endTime - startTime, "1SIF");
    (*$R=*)
    CheckC( syncLength, 2, "1SLE");
    CheckC( alarmLength, 2, "1ALE");
    (* next line tweaked for localDisk, which specifies length rather than "0" for default: *)
    CheckB( (descriptorLength=0L) OR (descriptorLength=VAL(LONGINT,ChannelNameLength+1)), "1DLE");
    CheckL( syncAlarmRate, 0L, "1SAL");
    INC(fileOffset, headerSize);
    IF firstTime THEN
      secondsPerFile := secondsInFile; (**** Assuming fixed-length files. *)
      sampleRateAC := maxSamplingRate;
      recordingStartTime := startTime;
    ELSE
      (* ensure that subsequent files are consistent with first file. *)
      (**** Assuming no missing or irregular data in recording. *)
      IF fileSeq=lastFileSeq THEN
        recordingEndTime := endTime;
        CheckB( secondsInFile <= secondsPerFile, "1SPF");
      ELSE
        CheckL( secondsInFile, secondsPerFile, "1SPF");
      END; (* if *)
      (*$R-*)
      CheckL(startTime,
        recordingStartTime + secondsPerFile* VAL(LONGINT, fileSeq-firstFileSeq),
        "1STM");
      (*$R=*)
      CheckC(maxSamplingRate, sampleRateAC, "1SRA");
    END; (* if *)
  END; (* with *)

  IF error OR
    NOT ReadDigFile( ADR(dataBaseHeader), fileOffset, SIZE(dataBaseHeader),
      "Error reading DB header")
  THEN
    RETURN FALSE;
  END;
  WITH dataBaseHeader DO
    CheckSigs( initialSignatures);
    CheckB(headerSize > SIZE(dataBaseHeader), "2HSI");
    INC(fileOffset, headerSize);
  END; (* with *)

  IF error OR
    NOT ReadDigFile( ADR(dataBlockHeader), fileOffset, SIZE(dataBlockHeader),
      "Error reading DB header")
  THEN
    RETURN FALSE;
  END;
  WITH dataBlockHeader DO
    CheckC( syncWord1, 0AEAEH, "3SYW");
    CheckC( syncWord2, 0AEAEH, "3SYW");
    CheckC( changeFlag, 0, "3CHF");
    CheckL( blockNumber, 0L, "3BLN");
    IF NOT ignoreFrac THEN
      CheckC( fractionTime, 0, "3FRT");
    END;
    CheckC( numBits, 12, "3NBI");
    CheckC( bipolarData, 0, "3BIP");
    CheckC( packedData, 1, "3PDA");
    CheckB( (inputDescriptorOffset >= SIZE(dataBlockHeader)) AND
            (inputDescriptorOffset < headerSize), "3HSI");
    dataOffset := fileOffset + VAL(LONGINT, headerSize);
    INC(fileOffset, inputDescriptorOffset);
    IF firstTime THEN
      CheckB( (numInputs >= 8) AND (numInputs <= MaxTwinChans),  "3NIN");
    ELSE
      CheckC( numInputs, numChansAC + numChansDC + numChansUnused, "3NIT");
    END;

    IF firstTime THEN
      IF error OR
        NOT ReadDigFile( pInputDescriptorArray, fileOffset,
          SIZE(InputDescriptorType) * numInputs,
          "Error reading input descriptors")
      THEN
        RETURN FALSE;
      END;
      numChansAC := 0;
      numChansDC := 0;
      numChansUnused := 0;
      sampleRateDC := 0;
      calibError := FALSE;
      FOR chan := 0 TO numInputs-1 DO
        WITH pInputDescriptorArray^[chan] DO
          Normalize(Label);
          (* It seems that when localDisk, all channels are stored at same rate,
           except some that are listed in channel list but have selector 0 and 0 (no) sample rate.
           Experience may prove this to be false.
           *)
          IF (NOT localDisk AND (selector < 1000))
            OR (localDisk AND (selector # 0))
          THEN
            (* AC *)
            INC(numChansAC);
            CheckC(numChansDC, 0, "4DCAC"); (* all AC chans must precede all DC *)
            CheckC( sampleRate, sampleRateAC, "4SRA");

            tempCal := ConvertSingleToDouble(calFactor);
            IF (tempCal < 0.8) OR (tempCal > 1.2) THEN
              CalErr(Label, " has unexpected calibration factor ", 5);
              calFactor := 0L; (* will be treated as 1.0, below. *)
            END;

            tempCal := ConvertSingleToDouble(calOffset);
            IF tempCal # 0.0 THEN
              (* not used by PASS, just a warning. *)
              CalErr(Label, " has nonzero calibration offset ", 9);
            END; (* if *)
          ELSIF NOT localDisk THEN
            INC(numChansDC);
            CheckB( (sampleRate > 0) AND (sampleRateAC MOD sampleRate = 0) AND
                    ((sampleRateDC=0) OR (sampleRate = sampleRateDC)), "4SRD");
            sampleRateDC := sampleRate;
            (**** not validating or saving DC information in this version, other
            *** than sample rate, which is required to locate AC data. *)
          ELSE
            (* numChansUnused added for localDisk format*)
            INC(numChansUnused);
          END; (* if selector (AC/DC) *)
        END; (* with *)
      END; (* for chan*)
      IF calibError THEN
        PassError.LogNextMessage;
        PassError.MessageBox3(
        "Warning: there is at least one invalid calibration factor or offset in ",
        fileName, " See PASS.LOG for details. PASS will use default calibration values");
      END; (* if *)

      IF numChansDC = 0 THEN
        sampleRateDC := 1; (* avoid divide by zero *)
      END;
      cyclesPerDCchunk := sampleRateAC DIV sampleRateDC;

      CheckB(numChansAC > 0, "4NAC");
      cycleHeaderSize := fileHeader.syncLength + fileHeader.alarmLength;
      sizeCycleACDC := cycleHeaderSize + ((numChansAC + numChansDC + 1) DIV 2) * 3;
      sizeCycleAC   := cycleHeaderSize + ((numChansAC              + 1) DIV 2) * 3;
      extraBytesPerDCcycle := sizeCycleACDC - sizeCycleAC;
      CheckB(
        (sizeCycleAC < MAX(CARDINAL) DIV 2 DIV (sampleRateAC - sampleRateDC)) AND
        (sizeCycleACDC < MAX(CARDINAL) DIV 2 DIV sampleRateDC), "4SSZ");
      size1Second := sizeCycleAC * (sampleRateAC - sampleRateDC) +
                      sizeCycleACDC * sampleRateDC;
      IF error OR NOT ValidateTime() THEN
        RETURN FALSE;
      END;
    END; (* if  firstTime *)
  END; (* with *)

  CheckL( VAL(LONGINT, size1Second) * fileHeader.secondsInFile + dataOffset,
      FileIO.FileLength( inputFileInfo[ fileSeq MOD MaxOpenInputFiles].fileHandle),
      "5SIZ");
  RETURN NOT error;
END OpenAndValidateFile;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)

  PROCEDURE ConstructFileNameBase() : BOOLEAN;
    (* Based on user-specified D:\path\BASE0001.EXT
     sets global variables fileNameBase, fileExtension, and firstFileSeq.
     Returns false if input filename does not end in 4-digit number.
     *)
    VAR
      CTI     : DTChannels.ChannelTempInfoType;
      i, baseLen : CARDINAL;
      ch : CHAR;
  BEGIN
    (* read filename from the first channel specified: *)
    DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
    (* create filename from path + filename (which includes extension). *)
    M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileNameBase);
    Environ2.GetExtension( fileNameBase, fileExtension);
    M2Strings.Insert(".", fileExtension, 0);
    Environ2.RemoveExtension( fileNameBase); (* removes period too. *)
    baseLen := M2Strings.Length(fileNameBase);
    IF baseLen <= FileSeqNumLength THEN
      RETURN FALSE;
    END;
    firstFileSeq := 0;
    DEC(baseLen, FileSeqNumLength);
    FOR i := baseLen TO baseLen + FileSeqNumLength-1 DO
      ch := fileNameBase[i];
      IF PosUtils.IsNumericChar( ch) THEN
        firstFileSeq := firstFileSeq * 10 + ORD(ch) - ORD("0");
      ELSE
        RETURN FALSE;
      END;
    END; (* for *)
    StrEdit.SetLength( fileNameBase, baseLen);
    RETURN TRUE;
  END ConstructFileNameBase;


  PROCEDURE OpenAndValidateLastFile() : BOOLEAN;
    VAR
      secondsRequested, secondsFound : LONGINT;
  BEGIN
    secondsRequested := VAL(LONGINT, DTConfig.COI.DigDuration)* 60L;
    lastFileSeq := firstFileSeq + VAL(CARDINAL,
      (secondsRequested + secondsPerFile -1L) DIV secondsPerFile) - 1;
    IF NOT OpenAndValidateFile( lastFileSeq, FALSE) THEN
      PassError.LogNextMessage;
      PassError.MessageBox1(
     "Perhaps digitization duration specified in PASS group setup is too large");
      RETURN FALSE;
    END;
    secondsFound := recordingEndTime - recordingStartTime;
    IF secondsRequested > secondsFound THEN
      secondsRequested := secondsFound;
    END;
    cyclesInFile := secondsRequested * VAL(LONGINT, sampleRateAC);
    RETURN TRUE;
  END OpenAndValidateLastFile;


  PROCEDURE ReadAndValidateHeader() : BOOLEAN;
    CONST
      FullScale = PassTypes.MaxRawSample - PassTypes.MinRawSample;

    VAR
      retBool : BOOLEAN;

    PROCEDURE HeadErr( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.LogNextMessage;
      PassError.MessageBox4("Corrupted file header in ", fileName,
                             ": invalid ", str);
      RETURN FALSE;
    END HeadErr;


    PROCEDURE CheckEachChannel() : BOOLEAN;
      (* for each channel check that the table range equals the header range.*)
      VAR
        passChan, passChanSeq    : PassTypes.ChannelRange;
        srcChanNum, refChanNum : CARDINAL;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        electrodeErr : BOOLEAN;
        CTI        : DTChannels.ChannelTempInfoType;
        electrodeStr : ARRAY [0..2*ChannelNameLength] OF CHAR;


      PROCEDURE SetupErr( str1, str2 : ARRAY OF CHAR);
      BEGIN
        PassError.LogNextMessage;
        PassError.MessageBox3(
        "PASS PLUS setup channel table is incorrect for file: ",
        str1, str2);
      END SetupErr;


      PROCEDURE ValidateElectrodeName
                (     str          : ARRAY OF CHAR;              (* in *)
                  VAR which        : CARDINAL          (* out *)
                )                  : BOOLEAN;
        (* given an electrode name, find which channel it names.
          Returns a foreign channel number (1+)
        *)
      BEGIN
        Normalize( str); (* CAP and Trim *)
        which := 0;
        WHILE which < numChansAC DO
          IF PosUtils.Equal(str, pInputDescriptorArray^[which].Label) THEN
            RETURN TRUE;
          END;
          INC(which);
        END;
        RETURN FALSE;
      END ValidateElectrodeName;


      PROCEDURE LookupElectrodeName( str : ARRAY OF CHAR;
                                     VAR montChan : CARDINAL);
        (* if error, sets electrodeErr and modifies electrodeStr. *)
      BEGIN
        IF ValidateElectrodeName( str, montChan) THEN
          RETURN;            (* ok. *)
        END;
        (* record that an error happened. *)
        montChan     := 1;   (* just to ensure that it is in range. *)
        electrodeErr := TRUE;
        IF PosUtils.IsBlank( str) THEN
          StrEdit.Append( electrodeStr, " (blank)");
        ELSE
          StrEdit.Append( electrodeStr, " ");
          StrEdit.Append( electrodeStr, str);
        END;
      END LookupElectrodeName;

      VAR
        chanParm : RunTimeParmsForChan;
        srcCalib, refCalib : REAL;

    BEGIN (* procedure CheckEachChannel *)
      sampError  := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      electrodeStr := "";

      FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        passChan := DTChannels.CHI.ChanNums[passChanSeq];
        DTChannels.GetChanTemp( passChan, CTI);

        LookupElectrodeName(CTI.source, srcChanNum);

        srcCalib := ConvertSingleToDouble(pInputDescriptorArray^[srcChanNum].calFactor);
        IF srcCalib = 0.0 THEN
          srcCalib := DefaultGrassCalibrationFactor;
        END;
        chanParm.srcOddParity := ODD(srcChanNum);
        chanParm.srcOffset  := cycleHeaderSize + (srcChanNum *3) DIV 2; (* 0,1, 3,4, 6,7,.. *);
        chanParm.bipolar := NOT PosUtils.IsBlank(CTI.ref);

        IF CTI.calibScaleOriginal = 0.0 THEN
          CTI.calibScaleOriginal := CTI.calibrateScale; (* indicates that this filter has run *)
        END;

        IF NOT chanParm.bipolar  THEN
          CTI.calibrateScale := CTI.calibScaleOriginal * srcCalib;
          WITH chanParm DO
            (* these won't be used, just tidying up: *)
            refOddParity := FALSE;
            refOffset := 0;
            offset := -1;
            top := MAX(CARDINAL);
            bottom := MAX(CARDINAL);
          END;
        ELSE
          LookupElectrodeName( CTI.ref, refChanNum);
          refCalib := ConvertSingleToDouble(pInputDescriptorArray^[refChanNum].calFactor);
          IF refCalib = 0.0 THEN
            refCalib := DefaultGrassCalibrationFactor;
          END;
          chanParm.refOddParity := ODD(refChanNum);
          chanParm.refOffset := cycleHeaderSize + (refChanNum * 3) DIV 2;
          (*  We expect source values to be smaller than ref values, because
           they were digitized with reference to themselves (sort of).
           So we'll do the integer arithmetic scaling on the source sample, and
           let the higher-level routines scale the analyzed results in floating
           point, using the ref calibration value.

           Let: s=sample, g=gain, 1=source, 0=ref.

           We want to return X, an unsigned (2048-based) differential sample,
           such that
             g0 * (X - 2048) = g1 * (s1 - 2048) - g0 * (s0 - 2048)

           Then:
              X = (g1/g0) * s1 - s0 + [2048 * (2 - g1/g0)]

             g0 is incorporated into CTI.calibrateScale.
             The {g0/g1} factor is done as a MulDiv.
             The offset in [ ] is constant.
          *)
          Numbers2.ApproximateRatio( srcCalib / refCalib,
                                     chanParm.top, chanParm.bottom );
          chanParm.offset := TRUNC( 0.5 +
              FLOAT(PassTypes.OffsetRawSample) * (2.0 - srcCalib/refCalib));

          CTI.calibrateScale := CTI.calibScaleOriginal * refCalib;
        END; (* if not bipolar else *)
        chanParms[passChan] := chanParm;
        DTChannels.PutChanTemp( passChan, CTI);

        WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
          IF OCH.sampleFreq # sampleRateAC THEN
            sampError := TRUE;
          END;
          IF NOT OCH.saveDigData THEN
            pathError := TRUE;
          END;
        END;
      END; (* for passChanSeq *)

      IF sampError THEN
        SetupErr("The sampling rate specified in the setup table must ",
        "correspond to the sample rate  in the TWIN REF file");
      END;
      IF pathError THEN
        SetupErr("You must include a digitization file path for each channel",
                 "");
      END;
      IF electrodeErr THEN
        SetupErr(
          "The TWIN recording does not contain the electrode(s) you requested: ",
          electrodeStr);
      END;
      RETURN NOT (sampError OR pathError OR electrodeErr);
    END CheckEachChannel;

  BEGIN (* procedure ReadAndValidateHeader *)
    IF NOT ConstructFileNameBase() THEN
      PassError.LogNextMessage;
      PassError.MessageBox2(
        " first TWIN REF filename must end in 4-digit sequence number, not ",
        fileNameBase);
       RETURN FALSE;
    END;
    LowLevel.Fill( ADR(inputFileInfo), SIZE(inputFileInfo), 0C);
    VStorage.DosAlloc( pInputDescriptorArray, SIZE(pInputDescriptorArray^));
    retBool := OpenAndValidateFile( firstFileSeq, TRUE) AND
        OpenAndValidateLastFile() AND
        CheckEachChannel();
    VStorage.DosDealloc( pInputDescriptorArray, SIZE(pInputDescriptorArray^));
    RETURN retBool;
  END ReadAndValidateHeader;

  PROCEDURE ComputeBlockSize;
    (* blocksize must be a multiple of a DC chunk and a divisor of one second.
      Use the largest blocksize which meets this criterion, but is no larger
      than the user specifies (if possible).
     *)
    VAR
      bytesPerDCchunk : CARDINAL; (* = from one DC cycle up to the next. *)
      DCchunksPerBlock : CARDINAL;
  BEGIN
    bytesPerDCchunk := sizeCycleAC * cyclesPerDCchunk + extraBytesPerDCcycle;
    (* first approximation: *)
    DCchunksPerBlock := DTConfig.COI.DigFileBufSize DIV bytesPerDCchunk;
    IF DCchunksPerBlock = 0 THEN
      DCchunksPerBlock := 1;
    ELSIF DCchunksPerBlock > sampleRateDC THEN
      DCchunksPerBlock := sampleRateDC;
    ELSE
      WHILE sampleRateDC MOD DCchunksPerBlock # 0 DO
        DEC(DCchunksPerBlock);
      END;
    END; (* if *)
    cyclesPerBlock := DCchunksPerBlock * cyclesPerDCchunk;
    bytesPerBlock       := DCchunksPerBlock * bytesPerDCchunk;
  END ComputeBlockSize;

BEGIN (* procedure InitDigFiles *)
  lastFileError := StringIO.NoError;
  permittedErrors := 0;
  ignoreFrac := OsInterface.CheckCommandLine("/TWINFRAC0");
  ignoreSig  := OsInterface.CheckCommandLine("/TWINSIG0");
  (* note the following is returned in upper case: *)
  IF NOT OsInterface.CheckCommandLineString("/TWINANY", ignoreAnyString) THEN
    ignoreAnyString := "";
  END;
  IF OsInterface.CheckCommandLineNum( "/TWINIGNORE", permittedErrors) THEN
    INC(permittedErrors);
  END;
  IF NOT ReadAndValidateHeader() THEN
    RETURN FALSE;
  END; (* if NOT *)
  (* Next set up the read buffers. *)
  ComputeBlockSize;
  blocksPerFile := VAL(CARDINAL,
    secondsPerFile * VAL(LONGINT, sampleRateAC) DIV VAL(LONGINT, cyclesPerBlock));
  OvlTermProc.AllocateAuto( readBuf1, bytesPerBlock, "dig read buffer 1");
  OvlTermProc.AllocateAuto( readBuf2, bytesPerBlock, "dig read buffer 2");
  blockNumInBuf1 := -1L;
  blockNumInBuf2 := -1L;
  buf1      := FALSE;
  OvlTermProc.Install( CloseDigFiles);
  RETURN TRUE;
END InitDigFiles;


PROCEDURE CloseFileByIndex( fileArrayIndex : CARDINAL );
  VAR
    fileError : StringIO.ErrorMessage;
BEGIN
  WITH inputFileInfo[ fileArrayIndex ] DO
    IF fileHandle > 0 THEN
      fileError := FileIO.CloseHandle( fileHandle);
      fileHandle := 0;
    END; (* if *)
  END; (* with *)
END CloseFileByIndex;


PROCEDURE CloseFileBySeq( fileSeq : CARDINAL );
  VAR
    index : CARDINAL;
BEGIN
  index := fileSeq MOD MaxOpenInputFiles;
  IF (fileSeq > 0) AND (inputFileInfo[ index ].sequenceNum = fileSeq) THEN
    CloseFileByIndex( index );
  END;
END CloseFileBySeq;


PROCEDURE CloseDigFiles;
  (* Close digitization files. Also called automatically on overlay termination *)
  VAR
    i : CARDINAL;
BEGIN
  FOR i := 0 TO MaxOpenInputFiles-1 DO
    CloseFileByIndex( i);
  END;
END CloseDigFiles;


PROCEDURE NSamplesInFile( chan : PassTypes.ChannelRange)
                    : PassTypes.SampleCount;
  (* Before reading a pre-existing dig files, tells you how big the file *)
  (* actually is. (Not required, but useful.) *)
BEGIN
  RETURN cyclesInFile;
END NSamplesInFile;


PROCEDURE GetPos( blockWanted : LONGINT) : BOOLEAN;
  (* LOCAL proc, called by ReadData. *)
  (* Get the required buffer; read it only if necessary. *)
  VAR
    readSize : CARDINAL;
    erms     : StringIO.ErrorMessage;
    fileSeq  : CARDINAL;
    posInFile : LONGINT;
BEGIN
  IF blockNumInBuf1 = blockWanted THEN
    buf1 := TRUE;
    readBuf := readBuf1;
    RETURN TRUE;
  END; (* if blockNumInBuf1 *)
  IF blockNumInBuf2 = blockWanted THEN
    buf1 := FALSE;
    readBuf := readBuf2;
    RETURN TRUE;
  END; (* if blockNumInBuf1 *)

  (* need to read it from disk.  *)
  fileSeq := firstFileSeq +
    VAL(CARDINAL, blockWanted DIV VAL(LONGINT, blocksPerFile));
  posInFile := dataOffset +
               (blockWanted MOD VAL(LONGINT, blocksPerFile)) *
               VAL(LONGINT,bytesPerBlock);
  WITH inputFileInfo[ fileSeq MOD MaxOpenInputFiles] DO
    IF sequenceNum = fileSeq THEN
      IF fileHandle = 0 THEN
        RETURN FALSE; (* file is not available. *)
      END; (* if  fileHandle*)
      (* file is already open *)
    ELSIF NOT OpenAndValidateFile( fileSeq, FALSE) THEN
      CloseFileBySeq( fileSeq);
      RETURN FALSE;
    END; (* if *)
    (* File is now open. Try to read into least recently used buffer. *)
    buf1 := NOT buf1;
    IF buf1 THEN
      blockNumInBuf1 := blockWanted;
      readBuf   := readBuf1;
    ELSE
      blockNumInBuf2 := blockWanted;
      readBuf   := readBuf2;
    END; (* if buf1 *)

    FileIO.SetFilePtr( fileHandle, FileIO.FromStart, posInFile);
    readSize := bytesPerBlock;
    erms := FileIO.BlockRead(fileHandle, readBuf, readSize);
    IF (erms # StringIO.NoError) THEN
      PassError.Beep;
      PassError.LogNextMessage;
      PassError.ShowDosError( "Error reading TWIN REF file ", fileName, erms);
      CloseFileBySeq( fileSeq);
      IF buf1 THEN
        blockNumInBuf1 := -1L;
      ELSE
        blockNumInBuf2 := -1L;
      END; (* if buf1 *)
      RETURN FALSE;
    END;
  END; (* with *)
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
    For convenience, we only consider the file to extend as far as its
    last full block.
  *)
  VAR
    fullCount : BOOLEAN;
    maxCount : LONGINT;
    cyclesToSkipInBuf: CARDINAL;
    countRemaining : CARDINAL;
    countInThisBuf : CARDINAL;
    outIndex  : CARDINAL;
    blockWanted : LONGINT;
    i : CARDINAL;
    chanParm : RunTimeParmsForChan;
    sample1, sample2, result : INTEGER;
    cycleNumInSecond : CARDINAL; (* 0-based. *)
    cyclesUntilDC : CARDINAL;

  PROCEDURE GetSample( packedOffset : CARDINAL; oddParity : BOOLEAN  ) : CARDINAL;
    (* Unpack a 12-bit sample. There are 2 samples in 3 bytes: HighA, HighB, LoA:LoB *)
    VAR
      ptr : POINTER TO ARRAY [0..999] OF BYTE;
  BEGIN
    ptr := readBuf + packedOffset;
    IF oddParity THEN
      RETURN ORD(ptr^[0])*16 + ORD(ptr^[1]) MOD 16;
    ELSE
      RETURN ORD(ptr^[0])*16 + ORD(ptr^[2]) DIV 16;
    END; (* if *)
  END GetSample;

BEGIN (* proc ReadData *)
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
  (* which block in the file is required? *)
  blockWanted := sampPos DIV VAL(LONGINT, cyclesPerBlock);
  cyclesToSkipInBuf := VAL(CARDINAL, sampPos MOD VAL(LONGINT, cyclesPerBlock));

  cycleNumInSecond := VAL(CARDINAL, sampPos MOD VAL(LONGINT, sampleRateAC));
  cyclesUntilDC := (sampleRateAC - cycleNumInSecond) MOD sampleRateDC;

  outIndex := 0;
  chanParm := chanParms[chan];

  REPEAT
    (* sets readBuf to start of cycle: *)
    IF NOT GetPos(blockWanted) THEN
      count := 0;
      RETURN FALSE;
    END;
    cycleNumInSecond := cycleNumInSecond MOD sampleRateAC;
    IF cyclesToSkipInBuf > 0 THEN
      INC(readBuf,
          cyclesToSkipInBuf * sizeCycleAC +
          ((cyclesToSkipInBuf-1) MOD cyclesPerDCchunk + 1) *
            extraBytesPerDCcycle );
    END; (* if *)
    (* The following will be ok at end of file because of countRemaining: *)
    countInThisBuf := Numbers.Min( cyclesPerBlock-cyclesToSkipInBuf,
                                   countRemaining);
    (*$R-*)
    (*$T-*)
    (*$S-*)
    FOR i := 1 TO countInThisBuf DO
      IF cycleNumInSecond <> CARDINAL(readBuf^) THEN
        count := 0; (* Sync word at start of cycle is incorrect; corrupted data *)
        RETURN FALSE;
      END; (* if *)
      sample1 := GetSample( chanParm.srcOffset, chanParm.srcOddParity);
      IF chanParm.bipolar THEN
        sample2 := GetSample( chanParm.refOffset, chanParm.refOddParity);
        (* compensate for the source and ref having different gains. *)
        sample1 := Numbers2.MulDiv( CARDINAL(sample1),
                                    chanParm.top, chanParm.bottom);
        (* this subtraction is why result must be integer not cardinal type: *)
        result := sample1 - sample2 + chanParm.offset;
      ELSE
        result := sample1;
      END; (* if chanParm.bipolar *)

      (**** The following are (and must be, if result < 0) signed comparisons: *)
      IF result < PassTypes.MinRawSample THEN
        result := PassTypes.MinRawSample;
      ELSIF result > PassTypes.MaxRawSample THEN
        result := PassTypes.MaxRawSample;
      END;

      dest^[outIndex] := result;
      INC(outIndex);
      INC(cycleNumInSecond);
      IF cyclesUntilDC = 0 THEN
        INC(readBuf, sizeCycleACDC);
        cyclesUntilDC := cyclesPerDCchunk-1;
      ELSE
        INC(readBuf,  sizeCycleAC);
        DEC(cyclesUntilDC);
      END; (* if *)
    END; (* for i *)
    (*$R=*)
    (*$T=*)
    (*$S=*)
    DEC(countRemaining, countInThisBuf);
    INC(blockWanted);
    cyclesToSkipInBuf := 0;
  UNTIL countRemaining = 0;
  RETURN fullCount;
END ReadData;


BEGIN  (* module *)
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFiles;
END ForITwin. (* implementation module *)
(* CRC = 02054;110 05 07 12 57 56 *)
