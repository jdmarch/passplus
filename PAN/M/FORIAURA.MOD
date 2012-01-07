IMPLEMENTATION MODULE ForIAura;
(*
Copyright (c) Delta Software, 1992-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  August 5, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Grass-Telefactor Twin data, for Feinberg / Campbell lab.
  AURA (Twin 3.8 and later) - adapated from ForITWIN.MOD

  Notes on setup:
  ---------------

  1. In "Foreign scaling factor", put a divisor which will scale the 16-bit
  digitized values down to Pass Plus's 12-bit range. This is just like with
  EDF. If it is 16, then there will be no truncation but you lose a factor of
  16 resolution. If it is 1, then there will be no loss of resolution but you
  will truncate any samples which are bigger than 12 bits. The default is 4.

  2. In the very unlikely event that the foreign file is changed (and its
  calibration differs) but DigSetup is not re-run, the calibration scaling
  will not be correct, because the switch useForeignCalibScale prevents
  the scale from being repeatedly adjusted. This could be fixed by having
  separate values for the Digs table calib value, and the actual value used
  after adjustment (in which case the switch useForeignCalibScale would not
  be needed.) (Now the variable calibrateScale serves both these purposes
  at different times.) In ForIEDF1, the variable useForeignCalibScale partially
  works around this, but here we use that variable differently.


  Grass/Telefactor Twin REF file format:
  --------------------------------------
  Summary of Pre-Aura format (see below for differences with Aura format):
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
  AURA: 16-bit signed (beginning April 20, 2007)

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

  Sources: (previous version)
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

  The file header specifies a sample rate separately for each channel,
  but the Telefactor code in D_TUFF.CPP assumes that all AC channels are
  sampled at one rate, and all DC channels at one rate which divides the AC
  rate, and that all DC channels follow all AC channels in the channel list.

  Therefore this module makes the same assumption, but verifies it during
  header validation.

  The fixed file duration is specified in the header. I assume that it is
  always an integer number of seconds. Don't know if the final file in sequence
  can be shorter than the others.

  [pre-Aura:] Filenames are TMSP0001.REF, TMSP0002.REF, etc. (But support other filename
  bases, just in case.)
  [Aura:] begin with 0000.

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

  Differences between Grass/Twin (older version) and Grass/Astromed (version 3.8)
  -------------------------------------------------------------------------------
  __ Biggest difference: 16 bit signed samples vs 12-bit beehive unsigned samples.

  OK for now - In Aura, there are not necessarily DC channels recorded, so for now we
   do not distinguish AC and DC, just require all channels to be sampled at same rate.

  na Filenames start with 0000 not 0001, but no code change needed for this.
  __ First file duration can be shorter (so for now, just skip it) **** xxxx

  In File Header:
  ok RecordingSystemSignature,'EEG  AURA'
  na Recent (Aura) format version (aka software serial number)
    should be 4700
  na InputAmpliferDevice is now 1024
  na (already) Ignore SamplingMethod
  ok NumberOfBits now 16
  ok PackedData now 0
  ok DescriptorLength (after TOD_End_Time) is now 32 (prev 0 meant 6)
  na (already) Don't check EndHeader Signature. New (Aura) specs say not reliable.
     Amplifier Sensitivity is always 4000

  In Data Block Header:
  ok NumberOfBits was 12 now 16
  ok BipolarData was 0 now 1 (?? or is this just a setup error by Ian? Is it even relevant?)

  InputDescriptor Table:
 ok selector was 2 bytes, now is 4, and has different interpretation which for now we
    are simply ignoring.
 ok CalFactor was approx 1, now seems to be always 2.
  now must calculate the length of each entry as 14 + DescriptorLength
   (initially just assuming DescriptorLength = 32 as in sample files).

 Source for Aura/Twin 3.8 format:
 ---------------------------------
 f:\BigData\FOREIGN\Grass-Astromed\
  Grass-Twin-File Structure Guide08-12-04 RevD2b-password-twin-unlocked.doc
 provided under NDA by Marc Paliotta, Grass, June 13, 2005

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
  April 18-May 1, 2007 - adapting for Aura (Twin 3.8; NB 16-bit signed instead of
     12-bit unsigned data; other smaller changes too.)
     FIXED BUG (which is also in TWIN version; other similar bugs may still exist: dataOffset
     was a global, assumed to be equal for all files, but that's not true (notably when
     the display montage is changed during recording, so number of output channels changes.)
     So I moved it into inputFileInfo[]
  September 7, 2007 - add workaround for version 3.8/3.9 bug where secondsinfile
     may be wrong, so we need to compute it from the start/stop times.
  September 12, 2007 - add additional workaround for aura A24 bug, where initial
    value of sync word seems arbitrary (so use new var cycleSyncWordOffset
    to compensate.)
  September 13, 2007 - fix bug in unipolar data retrieval (ref value was undefined).
  December 19, 2007 - workaround another aura bug: when recorder is plugged into
    computer other than the one that began recording, the resulting ref file has
    16-char descriptors instead of 32. Solution: use a variable record format internally.
    Also:
    Under same conditions, the REF file saves 400 Hz dig rate instead of 200.
    This problem could be addressed by decimation or averaging. For now, leave
    it to the user to use a different signal definition.
  July 30, 2008 - fix old bug where CTI.calibrateScale is rescaled each time this
    is re-run. Fix by using new CTI.calibScaleOriginal.
  August 2, 2008 - DiagLog2 is now part of DiagLog.
  August 5, 2008 - change usage of calibScaleOriginal so that other modules
    (notably RunSmoc) can tell whether  calibrateScale has been set in the
    foreign file filter.
  *)
(*$A-*)

FROM SYSTEM IMPORT ADDRESS, ADR, SIZE, CODE;
IMPORT FileIO, M2Strings, StringIO, Numbers, LowLevel, StrEdit, PosUtils,
  StrConv, VStorage;
IMPORT FileModes, StrEdit2, Numbers2, Environ2, OsInterface;
IMPORT DiagLog;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  FileSeqNumLength = 4; (* length of seq number in "TMSP0001.REF"  *)
  MaxTwinChans  = 34; (* if necessary, should be able to increase and re-compile. *)
  MaxAuraChannelLabelSize = 32;
  MaxOpenInputFiles = 20; (* bigger improves performance but uses more memory & handles. *)
  DefaultGrassCalibrationFactor = 2.0; (* was 1.0 with pre-Aura - is this correct? use when stored calib factor is garbage. *)
  AuraAmplifierSensitivity = 4000; (* bad name: is actually the full scale range in uV *)
  AuraSamplesFullScale = 65536.0;

TYPE
  REAL4 = LONGINT;
  ChannelPosRange   = [0..MaxTwinChans-1];

  (* Twin REF Header format *)

  CompanySignatureType = ARRAY [0..15] OF CHAR;
  FileTypeSignatureType = ARRAY [0..13] OF CHAR;
  RecordingSystemSignatureType = ARRAY [0..15] OF CHAR;
  SoftwareVersionSignatureType = ARRAY [0..7] OF CHAR;
  SamplingMethodType = ARRAY [0..15] OF CHAR;
  CTime = LONGINT; (* LONGCARD better if it existed. Seconds since 1/1/1970 *)

  InitialSignaturesType =
    RECORD
      companySignature : CompanySignatureType; (* "Telefactor Corp" *)
      fileTypeSignature : FileTypeSignatureType; (* "Referential" *)
    END; (* record *)

  FileHeaderType =
    RECORD
      initialSignatures : InitialSignaturesType;
      FHheaderSize : CARDINAL; (* 4096 ? *)
      recordingSystemSignature : RecordingSystemSignatureType; (* "EPIWalker" ? *)
      sofwareVersionSignature : SoftwareVersionSignatureType; (* "4.24" *)
      softwareSerialNumber : LONGINT; (* 4700 with Aura  *)
      inputAmplifierDevice : CARDINAL; (* 1 *)
      samplingMethod : SamplingMethodType; (* "HZ" *)
      DCNotesOffset : CARDINAL; (* 1024 ? *)
      amplifierSensitivity : CARDINAL; (* 4000 only for Aura *)
      mainsFrequency : CARDINAL; (* 50 or 60 ? *)
      numInputAmplifiers : CARDINAL; (* 34: 32 AC + 2 DC ? *)
      maxSamplingRate : CARDINAL; (* should = AC rate for all channels. *)
      numberOfBits : CARDINAL; (* 12 *)
      packedData : CARDINAL; (* 0, means 2 bytes/sample *)
      secondsInFile : LONGINT; (* 4 ? **** Buggy in Aura - see secondsInFile2 workaround *)
      startTime : CTime;
      endTime : CTime;
      eventTime : CTime; (* N/A *)
      eventCode : CARDINAL; (* N/A *)
      syncLength : CARDINAL; (* 2 - affects format of sample cycle header *)
      alarmLength : CARDINAL; (* 2 - affects format of sample cycle header *)
      TOD_Start_Time : CTime; (* N/A *)
      TOD_End_Time : CTime; (* N/A *)
      descriptorLabelLength : LONGINT; (* usually 32 for Aura but can be 16 under strange conditions. *)
      syncAlarmRate : LONGINT; (* 0 -> Sync/Alarm header in every sample packet. *)
      (* ignore the rest of this header; FWIW, the final 2 bytes are:
        endHeaderSignature : CARDINAL; *)
    END; (* record *)

  DataBaseHeaderType =
    RECORD
      initialSignatures : InitialSignaturesType;
      DBAheaderSize : CARDINAL; (* 1024 ? *)
      (* ignore the rest of this header. *)
    END; (* record *)

  DataBlockHeaderType =
    RECORD
      syncWord1, syncWord2 : CARDINAL; (* = 0AEAEAEAEH *)
      changeFlag : CARDINAL; (* 0 -> no significant changes in header *)
      DBLheaderSize : CARDINAL; (* Including input and output descriptors: 1216 ? *)
      blockSize : LONGINT; (* including headers and samples *)
      blockNumber : LONGINT; (* 0-based within file. = 0 *)
      systemTime : CTime; (* = startTime (maybe useful in multi-block file *)
      fractionTime : CARDINAL; (* 0 (nonzero sample count within second) *)
      VCRtime : CTime; (* N/A *)
      VCRframeCount : LONGINT; (* N/A *)
      numInputs : CARDINAL; (* 34 ? *)
      numberOfBits : CARDINAL; (* 16 but not used - instead, see *)
      bipolarData : CARDINAL; (* 1 = signed *)
      packedData : CARDINAL; (* 0, as above *)
      inputDescriptorOffset : CARDINAL; (* 44 ? - offset relative to this header start *)
      numOutputsDisplayed : CARDINAL; (* N/A *)
      outputDescriptorOffset : CARDINAL; (* N/A *)
    END; (* record *)

  InputDescriptorType =
   (* maximum, not actual size of this record, because label may be shorter. *)
    RECORD
      selector : LONGINT; (* high nibble of low word: 1=special, 2=EEG, 4=DC, 8=AC not EEG *)
      sampleRate : CARDINAL; (* should = maxSamplingRate, for A/C channels *)
      calFactor : REAL4; (* between 0.8 and 1.2. multiply this times sample value *)
      calOffset : REAL4; (* 0.0 for AC. DC not supported. *)
      Label : ARRAY [0..MaxAuraChannelLabelSize-1] OF CHAR;  (**** Note this is the maximum, not actual size of this field. *)
    END; (* record *)
 CONST
    SizeOfInputDescriptorWithoutLabel = SIZE(InputDescriptorType) - MaxAuraChannelLabelSize;
    InputDescriptorBufferSize = SIZE(InputDescriptorType) * MaxTwinChans; (* usually longer than needed *)

  (* end of Twin REF header format  *)

 TYPE
  RunTimeParmsForChan =
    (* for a particular Pass Plus "channel" *)
    RECORD
      srcOffset,
      refOffset    : ChannelPosRange; (* packed sample starts at what byte offset? *)
      top, bottom : CARDINAL;        (* MulDiv factors for ref adjustment *)
      offset : INTEGER;             (* combined offset in LSB *)
      bipolar : BOOLEAN;             (* are ref*, top, bottom defined? *)

      (* The following added April 26, 2007 from ForIEDF.MOD for 16-bit signed samples: *)
      divisor   : CARDINAL;   (* to scale foreign sample down to 12 bits *)
      posLim,                 (* first foreign sample that truncates positive *)
      negLimAbs : CARDINAL;   (* first foreign sample that truncates negative *)
      posRound,               (* to pre-add to pos sample before scaling *)
      negRound : CARDINAL;    (* to pre-add to absNeg sample before scaling *)
    END;

VAR
  permittedErrors : CARDINAL; (* initially 1 greater than param from /TWINIGNORE nnnn *)
  ignoreFrac : BOOLEAN; (*  set from /TWINFRAC0  *)
  ignoreSig  : BOOLEAN;
  ignoreDur  : BOOLEAN;
  ignoreAnyString : ARRAY [0..100] OF CHAR;
  (* these are set during the validation of the headers in the first file: *)
  recordingStartTime, recordingEndTime : CTime; (* first file *)
  sampleRateAC, sampleRateDC : CARDINAL;
  cyclesPerDCchunk : CARDINAL;
  numChansAC, numChansDC : CARDINAL;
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
      dataOffset : LONGINT;
  END; (* record *)

  firstFileSeq,
  lastFileSeq : CARDINAL;

  fileNameBase : PassTypes.LongFileName; (* not including seq num & extension *)
  fileExtension : ARRAY [0..4] OF CHAR;
  addrInputDescriptorBuffer : ADDRESS;
  arrayOfInputDescriptorPtrs : ARRAY [0..MaxTwinChans-1] OF POINTER TO InputDescriptorType;

  fileName : PassTypes.LongFileName;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  blockNumInBuf1, blockNumInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bytesPerBlock   : CARDINAL;
  cyclesPerBlock : CARDINAL;
  cyclesInFile : LONGINT;
  chanParms  : ARRAY PassTypes.ChannelRange OF RunTimeParmsForChan;
  lastFileError : StringIO.ErrorMessage;
  cycleSyncWordInitialized : BOOLEAN; (* for aura a24 bug workaround *)
  cycleSyncWordOffset : CARDINAL; (* for aura a24 bug workaround *)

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
  If it is true, then addrInputDescriptorBuffer^ must already have been allocated,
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
    secondsInFile2 : LONGINT; (* to workaround bug in header field secondsInFile,
                               we compute it from start/end times *)
    fullDescriptorLength : CARDINAL; (* including both fixed part and variable descriptorLabelLength *)
    addrNextDescriptor : ADDRESS; (* used temporarily to compute array of descriptor pointers *)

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

  PROCEDURE CheckL_LE( in1, in2 : LONGINT; id : ARRAY OF CHAR );
    (* in1 must be <= in2 *)
    VAR
      numStr : ARRAY [0..10] OF CHAR;
  BEGIN
    StrConv.LongIntegerToStr(in1, 1, numStr);
    Check( in1 <= in2, ". Field ", id, " equals ", numStr);
  END CheckL_LE;

  PROCEDURE CheckB( ok : BOOLEAN; id : ARRAY OF CHAR);
  BEGIN
    Check(ok, "Error in field ", id, "","");
  END CheckB;

  PROCEDURE CheckSigs( VAR sigs : InitialSignaturesType );
  BEGIN
    CheckS( sigs.companySignature, "Telefactor Corp");
    StrEdit.CrunchBlanks(sigs.fileTypeSignature);
    CheckS( sigs.fileTypeSignature, "Referential"); (* Prev version had spaces at end! *)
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

  BEGIN (* proc ValidateTime *)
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
  cycleSyncWordInitialized := FALSE; (* workaround aura a24 bug *)
  fileOffset := 0L;
  IF NOT ReadDigFile( ADR(fileHeader), fileOffset, SIZE(fileHeader),
      "Error reading file header" )
  THEN
    RETURN FALSE;
  END;
  error := FALSE;
  WITH fileHeader DO
    CheckSigs( initialSignatures);
    CheckB(FHheaderSize > SIZE(fileHeader), "1HSI");
    IF NOT ignoreSig THEN
      (*  Manually rescued files may have this different: *)
      CheckS( recordingSystemSignature, "EEG  AURA");
    END;
    CheckC( amplifierSensitivity, AuraAmplifierSensitivity, "1ASE");
    CheckC( numberOfBits, 16, "1NBI");
    CheckC( packedData, 0, "1PDA");
    (*$R-*)
    secondsInFile2 := endTime - startTime;
    (*$R=*)
    IF NOT ignoreDur THEN
      CheckL( secondsInFile, secondsInFile2, "1SIF");
    END;
    CheckC( syncLength, 2, "1SLE");
    CheckC( alarmLength, 2, "1ALE");
    CheckL_LE( descriptorLabelLength, VAL(LONGINT,MaxAuraChannelLabelSize), "1DLE");
    CheckL( syncAlarmRate, 0L, "1SAL");
    INC(fileOffset, FHheaderSize);
    IF firstTime THEN
      secondsPerFile := secondsInFile2; (**** Assuming fixed-length files. *)
      sampleRateAC := maxSamplingRate;
      recordingStartTime := startTime;
    ELSE
      (* ensure that subsequent files are consistent with first file. *)
      (**** Assuming no missing or irregular data in recording. *)
      IF fileSeq=lastFileSeq THEN
        recordingEndTime := endTime;
        CheckB( secondsInFile2 <= secondsPerFile, "1SPF");
      ELSE
        CheckL( secondsInFile2, secondsPerFile, "1SPF");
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
    CheckB(DBAheaderSize > SIZE(dataBaseHeader), "2HSI");
    INC(fileOffset, DBAheaderSize);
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
    CheckC( numberOfBits, 16, "3NBI");
    CheckC( bipolarData, 1, "3BIP");
    CheckC( packedData, 0, "3PDA");
    CheckB( (inputDescriptorOffset >= SIZE(dataBlockHeader)) AND
            (inputDescriptorOffset < DBLheaderSize), "3HSI");
    inputFileInfo[ fileSeq MOD MaxOpenInputFiles].dataOffset :=
      fileOffset + VAL(LONGINT, DBLheaderSize);
    INC(fileOffset, inputDescriptorOffset);
    IF firstTime THEN
      CheckB( (numInputs >= 8) AND (numInputs <= MaxTwinChans),  "3NIN");
    ELSE
      CheckC( numInputs, numChansAC + numChansDC, "3NIT");
    END;

    IF firstTime THEN
      fullDescriptorLength := SizeOfInputDescriptorWithoutLabel + VAL(CARDINAL,fileHeader.descriptorLabelLength);
      IF error OR
        NOT ReadDigFile( addrInputDescriptorBuffer, fileOffset, fullDescriptorLength * numInputs,
          "Error reading input descriptors")
      THEN
        RETURN FALSE;
      END;
      numChansAC := 0;
      numChansDC := 0;
      sampleRateDC := 0;
      calibError := FALSE;
      addrNextDescriptor := addrInputDescriptorBuffer;
      FOR chan := 0 TO numInputs-1 DO
        arrayOfInputDescriptorPtrs[chan] := addrNextDescriptor;
        INC(addrNextDescriptor, fullDescriptorLength);
        WITH arrayOfInputDescriptorPtrs[chan]^ DO
          Normalize(Label);
          (**** In pre-Aura, two low-sampling rate DC channels were present, even if not used,
           ***  so they had to be taken into account. In Aura, this is not true, so for now
           ***  we simply require that all Aura channels be sampled at the same rate.
           *)
          IF (TRUE) THEN
            INC(numChansAC);
            CheckC(numChansDC, 0, "4DCAC"); (* all AC chans must precede all DC *)
            CheckC( sampleRate, sampleRateAC, "4SRA");

            tempCal := ConvertSingleToDouble(calFactor);
            (* xxxx Not sure whether this test is relevant for Aura calib, which is still unclear: *)
            IF (tempCal < 0.8 * DefaultGrassCalibrationFactor) OR (tempCal > 1.2 * DefaultGrassCalibrationFactor) THEN
              CalErr(Label, " has unexpected calibration factor ", 5);
              calFactor := 0L; (* standin for single float 0; will be treated as 1.0, below. *)
            END;

            tempCal := ConvertSingleToDouble(calOffset);
            IF tempCal # 0.0 THEN
              (* not used by PASS, just a warning. *)
              CalErr(Label, " has nonzero calibration offset ", 9);
            END; (* if *)
          ELSE
            (***
            (* pre-Aura DC *)
            INC(numChansDC);
            CheckB( (sampleRate > 0) AND (sampleRateAC MOD sampleRate = 0) AND
                    ((sampleRateDC=0) OR (sampleRate = sampleRateDC)), "4SRD");
            sampleRateDC := sampleRate;
            (**** not validating or saving DC information in this version, other
            *** than sample rate, which is required to locate AC data. *)
            ***)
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
        (**** This could lead to unnecessarily large chunks *)
      END;
      cyclesPerDCchunk := sampleRateAC DIV sampleRateDC;

      CheckB(numChansAC > 0, "4NAC");
      cycleHeaderSize := fileHeader.syncLength + fileHeader.alarmLength;  (* = 4 *)
      sizeCycleACDC := cycleHeaderSize + (numChansAC + numChansDC) * 2;
      sizeCycleAC   := cycleHeaderSize + (numChansAC             ) * 2;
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

  WITH inputFileInfo[ fileSeq MOD MaxOpenInputFiles] DO
    CheckL( VAL(LONGINT, size1Second) * secondsInFile2 + dataOffset,
        FileIO.FileLength(fileHandle), "5SIZ");
  END;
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

    VAR
      retBool : BOOLEAN;

    PROCEDURE CheckEachPassChannel() : BOOLEAN;
      (* for each channel check that the table range equals the header range.*)
      VAR
        passChan, passChanSeq    : PassTypes.ChannelRange;
        srcChanNum, refChanNum : CARDINAL;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        electrodeErr : BOOLEAN;
        CTI        : DTChannels.ChannelTempInfoType;
        electrodeStr : ARRAY [0..30] OF CHAR;
        chanParm : RunTimeParmsForChan;
        srcCalib, refCalib : REAL;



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
          IF PosUtils.Equal(str, arrayOfInputDescriptorPtrs[which]^.Label) THEN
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

      (* This proc adapted from ForiEDF1.MOD : *)
      PROCEDURE CheckSensitivityAndRange();
        (* Sets rangeError if calib scale is invalid. *)
        CONST
          FullScaleDivisor = 16; (* To scale full 16-bit to 12-bit Pass Plus samples *)
          DefaultForeignScaleDivisor = 4;
      BEGIN (* CheckSensitivityAndRange *)

        (************* STILL NEED TO ADDRESS:
           How to use built-in calib factors when using user-specified calibration
           for bipolar channel?
        *********************)

        chanParm.divisor := CTI.foreignScaleDivisor;
        IF chanParm.divisor = 0 THEN
          chanParm.divisor := DefaultForeignScaleDivisor;
        ELSIF chanParm.divisor > FullScaleDivisor THEN
          chanParm.divisor := FullScaleDivisor; (**** Better to give error msg? *)
        END;

        IF CTI.calibScaleOriginal = 1.0 THEN
          CTI.calibrateScale := srcCalib *
            FLOAT(AuraAmplifierSensitivity) / AuraSamplesFullScale
            * FLOAT(chanParm.divisor)
            * FLOAT(PassTypes.MaxRawSample - PassTypes.MinRawSample);
          CTI.calibOffset := 0.0; (* xxxx **** This should come from the Grass Calibration value *)
        END; (* if *)

        (* pos and negative rounding values are the same if divisor is odd,
          so, e.g., -7 / 15 and + 7 / 15 both round to zero.
          But if divisor is even, the negative rounder is slightly smaller
          than the positive rounder,
          so that, e.g. -8 / 16 rounds to 0 whereas 8 / 16 rounds to +1.
          (See notes in proc ReadData.)
          *)
        chanParm.posRound := chanParm.divisor DIV 2;
        chanParm.negRound := (chanParm.divisor-1) DIV 2;
        chanParm.posLim :=
          (PassTypes.MaxRawSample - PassTypes.OffsetRawSample) * chanParm.divisor
          - chanParm.posRound;
        (* equivalent computation, but avoiding multiplication overflow for
          the largest value of divisor (32 at present),
          since the negative range is one greater than the positive range.
          Done by subtracting one before multiplying, then adding back "divisor".
          **** Delphi: Beware of optimizing compiler restoring the dangerous code!
        *)
        chanParm.negLimAbs :=
          (PassTypes.OffsetRawSample - PassTypes.MinRawSample - 1) * chanParm.divisor
          - chanParm.posRound + chanParm.divisor;
        chanParms[passChan] := chanParm;
      END CheckSensitivityAndRange;

    BEGIN (* procedure CheckEachPassChannel *)
      sampError  := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      electrodeStr := "";

      FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        passChan := DTChannels.CHI.ChanNums[passChanSeq];
        DTChannels.GetChanTemp( passChan, CTI);

        LookupElectrodeName(CTI.source, srcChanNum);

        srcCalib := ConvertSingleToDouble(arrayOfInputDescriptorPtrs[srcChanNum]^.calFactor);
        IF srcCalib = 0.0 THEN
          srcCalib := DefaultGrassCalibrationFactor;
        END;
        chanParm.srcOffset  := cycleHeaderSize + srcChanNum * 2;
        chanParm.bipolar := NOT PosUtils.IsBlank(CTI.ref);

        IF CTI.calibScaleOriginal = 0.0 THEN
          CTI.calibScaleOriginal := CTI.calibrateScale; (* indicates that this filter has run *)
        END;

        IF NOT chanParm.bipolar  THEN
          CTI.calibrateScale := CTI.calibScaleOriginal * srcCalib;
          WITH chanParm DO
            (* these won't be used, just tidying up: *)
            refOffset := 0;
            offset := -1;
            top := MAX(CARDINAL);
            bottom := MAX(CARDINAL);
          END;
        ELSE
          LookupElectrodeName( CTI.ref, refChanNum);
          refCalib := ConvertSingleToDouble(arrayOfInputDescriptorPtrs[refChanNum]^.calFactor);
          IF refCalib = 0.0 THEN
            refCalib := DefaultGrassCalibrationFactor;
          END;
          chanParm.refOffset := cycleHeaderSize + refChanNum * 2;


          (**** the following is not being used now... a problem??? *)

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
        END; (* if bipolar *)

        WITH chanParm DO
          DiagLog.MsgCard("passch=", passChan);
          DiagLog.MsgCard(" srcch=", srcChanNum);
          DiagLog.MsgCard(" refch=", refChanNum);
          DiagLog.MsgCard(" pLim=", posLim);
          DiagLog.MsgCard(" nLimA=",negLimAbs);
          DiagLog.MsgCard(" pRnd=", posRound);
          DiagLog.MsgCard(" nRnd=", negRound);
          DiagLog.MsgCard(" div=",  divisor);
          DiagLog.MsgRealEOL(" scale=",CTI.calibrateScale, 3);
        END;


        chanParms[passChan] := chanParm;
        WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
          IF OCH.sampleFreq # sampleRateAC THEN
            sampError := TRUE;
          END;
          IF NOT OCH.saveDigData THEN
            pathError := TRUE;
          END;
        END;
        CheckSensitivityAndRange;
        DTChannels.PutChanTemp( passChan, CTI);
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
    END CheckEachPassChannel;

  BEGIN (* procedure ReadAndValidateHeader *)
    IF NOT ConstructFileNameBase() THEN
      PassError.LogNextMessage;
      PassError.MessageBox2(
        " first TWIN REF filename must end in 4-digit sequence number, not ",
        fileNameBase);
       RETURN FALSE;
    END;
    LowLevel.Fill( ADR(inputFileInfo), SIZE(inputFileInfo), 0C);
    VStorage.DosAlloc( addrInputDescriptorBuffer, InputDescriptorBufferSize);
    retBool := OpenAndValidateFile( firstFileSeq, TRUE) AND
        OpenAndValidateLastFile() AND
        CheckEachPassChannel();
    VStorage.DosDealloc( addrInputDescriptorBuffer, InputDescriptorBufferSize);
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
    (**** With initial Aura implementation (no DC, all cycles same) this forces 1-sec chunks
     ***  which could be too rigid but is probably ok for now. *)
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
  ignoreDur  := OsInterface.CheckCommandLine("/TWINDUR");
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

  WITH inputFileInfo[ fileSeq MOD MaxOpenInputFiles] DO
    IF sequenceNum = fileSeq THEN
      IF fileHandle = 0 THEN
        DiagLog.MoreLog;
        DiagLog.Msg("Dig file not available ");
        DiagLog.LessLog;
        RETURN FALSE; (* file is not available. *)
      END; (* if  fileHandle*)
      (* file is already open *)
    ELSIF NOT OpenAndValidateFile( fileSeq, FALSE) THEN
        DiagLog.MoreLog;
        DiagLog.Msg("Dig file not valid ");
        DiagLog.LessLog;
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
    posInFile := dataOffset +
               (blockWanted MOD VAL(LONGINT, blocksPerFile)) *
               VAL(LONGINT,bytesPerBlock);
  (****
        DiagLog.MoreLog;
        fvmDiagLog.MsgLongEOL("dataOffset = ",   dataOffset);
        DiagLog.LessLog;
  ****)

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
    result : INTEGER;
    sample1Card, sample2Card : CARDINAL;
    cycleNumInSecond : CARDINAL; (* 0-based. *)
    cyclesUntilDC : CARDINAL;


  PROCEDURE GetSample( packedOffset : CARDINAL ) : CARDINAL;
    (* for Aura format, just extract a 16-bit sample *)
    VAR
      ptr : ADDRESS;
  BEGIN
    ptr := readBuf + packedOffset;
    RETURN ORD(ptr^);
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
    sample2Card := 0;
    FOR i := 1 TO countInThisBuf DO
      (* Successive samples are accessed by readbuf being incremented by cycle length *)
      (**** work around a new bug in aura files version 3.8, 3.9 in A24 mode *)
      IF NOT cycleSyncWordInitialized THEN
        cycleSyncWordInitialized := TRUE;
        cycleSyncWordOffset :=
          (CARDINAL(readBuf^) + sampleRateAC - cycleNumInSecond) MOD sampleRateAC;
      END;
      IF (cycleNumInSecond + cycleSyncWordOffset) MOD sampleRateAC <> CARDINAL(readBuf^)
      THEN
        count := 0; (* Sync word at start of cycle is incorrect; corrupted data *)
        DiagLog.MoreLog;
        DiagLog.Msg("Synch word is ");
        DiagLog.Card(CARDINAL(readBuf^));
        DiagLog.MsgCardEOL(", expected", cycleNumInSecond);
        DiagLog.LessLog;
        RETURN FALSE;
      END; (* if *)
      sample1Card := GetSample( chanParm.srcOffset);
      IF chanParm.bipolar THEN
        sample2Card := GetSample( chanParm.refOffset);
        (* compensate for the source and ref having different gains. *)

        (**** xxxx temporarily don't do this, to expedite testing: *****
  This would permit source and ref channels to have different gains:
        sample1Card := Numbers2.MulDiv( CARDINAL(sample1Card),
                                    chanParm.top, chanParm.bottom);
        ***)

      END; (* if chanParm.bipolar *)

      (* the variables are card but the samples are integer *)
      IF INTEGER(sample1Card) >= INTEGER(sample2Card) THEN
        (* difference is positive, so check vs maximum before scaling. *)
        DEC(sample1Card, sample2Card);
        IF sample1Card >= chanParm.posLim THEN
          result := PassTypes.MaxRawSample;
        ELSE
          result := PassTypes.OffsetRawSample
                    + (sample1Card + chanParm.posRound) DIV chanParm.divisor;
        END; (* if *)
      ELSE
        (* use abs value of negative difference; check vs minimum before scaling.  *)
        sample1Card := sample2Card - sample1Card;
        IF sample1Card >= chanParm.negLimAbs THEN
          result := PassTypes.MinRawSample;
        ELSE
          result := PassTypes.OffsetRawSample
                    - (sample1Card + chanParm.negRound) DIV chanParm.divisor;
        END; (* if *)
      END; (* if *)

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
END ForIAura. (* implementation module *)
(* CRC = 11848;108 08 05 21 50 50 *)
