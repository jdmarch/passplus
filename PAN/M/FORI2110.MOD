IMPLEMENTATION MODULE ForI2110;
(*
Copyright (c) Delta Software, 1992-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  October 26, 2000 2:55PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - NK-EEG-2110

	Based on format specification in file 21FFmt.doc, revised 1/19/2000 by Ryuzo,
  provided with sample files to Delta Software under confidentiality agreement by
  Kazuteru Yanagihara, Neurology Division, Engineering Operations
  Nihon Kohden Corporation, 1-31-4, Nishiochiai Shinjuku-ku,
  Tokyo 161-8560, JAPAN; Phone: 81-3-5996-8066  Fax: 81-3-5996-8103
  mailto:Kazuteru_Yanagihara@mb6.nkc.co.jp

  The NK-EEG-2110 data file usually consists of variable-length headers
	followed by the data, but the actual structure is more complex, because
	the file can contain multiple non-contiguous sections of data:

	Device block (128 bytes)
	Control block EEG1 (896 bytes)
  Control block EEG21 (18+20*255 bytes) (designed to repeat, but not in EEG2110)
	Repeat: Data block EEG1y (variable header + data)

	Each data block contains:
   a fixed header (39 bytes)
	 Plus a 10 byte header per channel.
	 Plus a huge number of cycles. Each cycle consists of one sample from
	  each channel, followed by an event/marker field.

  The samples are unsigned calibrated 2-byte integers, centered at 32K LSB.

	A given run of PASS PLUS only takes samples from a single data block
	(because PP does not support non-contiguous data). The user may specify
  y (data block number) as a command line parameter. The default is y = 1.

  Command line parameters:
    /NKBLK n
    /NKDCSCALE n

  This module treats the selected data block as containing a header and a bunch
  of same-size blocks, each containing an integer number of cycles. The tail end
  of the data block, which may not fill a "block", is processed correctly.

  Input is double buffered--not for parallelism, but because all channels
  are stored in the same input file, so a block will often need to be
  re-read for another channel soon.
  Since the data may be read backwards as well as forwards, the selection
  of which buffer to use must be done carefully.

  Because the NK-EEG-2110 data are stored unipolar (and many channels), and
  PASS normally handles bipolar samples, there is one level of indirection
  involved here. Each PASS channel refers to either one NK-EEG-2110 channels
  (called unipolar channel definition) or two channels (bipolar). In either case,
  the channel numbers bear no necessary relation to the PASS channel number.

Revision History:
  February 13-March 8, 2000 - new, patterned after ForIEEG and ForIBRQ.
    But BRQuick is 8-bit, and EEGSYS is 16-bit signed uncalibrated,
    so this (16-bit unsigned, calibrated) is considerably different.
  May 28, 2000 - add LFN support for dig file access.
  October 12, 2000 - also support "DAE-2100D", not just "EEG-2100 " device string.
    Increase max length of electrode string constants from 3 to 4 so that
    DCo1 etc can be listed without abbreviation. (Since February, I increased
    the electrode string lengths for Grass Gamma).
  October 23-25, 2000 - moreover, for DC recording, bypass check of calibration
    values, because it's meaningless in a DC file which was converted from EEG file.
    Also, support "QI-403A" device string. God knows why this is in use too.
    Fix bug: was dividing duration by 100, should have been by 10!
  October 26, 2000 - support "#nn" in Source/Reference electrode code, to bypass
    the NK electrode codes and just refer to the channel position (1-based).

*)
(*$A-*)

FROM SYSTEM IMPORT ADDRESS, ADR, SIZE, BYTE;
IMPORT FileIO, M2Strings, StringIO, Numbers, LowLevel, StrEdit, PosUtils,
  StrConv;
IMPORT FileModes, StrEdit2, Numbers2, OsInterface, Environ2;
IMPORT DiagLog;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO,
  PassBegEnd;


  (* NK-EEG-2110 header definitions. *)
CONST
	MaxControlBlocks = 1;
	MaxDataBlocks = 255;  (* per control block *)
  MaxNK2110Chan  = 255;
	MaxNKDataPerCycle = MaxNK2110Chan + 1;   (* plus an event marker *)
  NK2110EEGExtension = "EEG";
  SamplesPerMarkEvent = 1; (* i.e. 2 bytes mark/event per cycle. *)

TYPE
  (* This enumeration defines the NK2110 electrode code table : *)
  ElectrodeEnum =
    (FP1,FP2,F3,F4,C3,C4,P3,P4,O1,O2,F7,F8,T3,T4,T5,T6,FZ,CZ,PZ,E,
     PG1,PG2,A1,A2,T1,T2,X1,X2,X3,X4,X5,X6,X7,X8,X9,X10,X11,DUM1,DUM2,DUM3,
     DUM4,DUM5,D01,D02,D03,D04,D05,D06,D07,D08,D09,D10,D11,D12,D13,D14,D15,D16,D17,D18,
     D19,D20,D21,D22,D23,D24,D25,D26,D27,D28,D29,D30,D31,D32,BN1,BN2,MK1,MK2);
    (*  Note MK1 & MK2 are signed 16-bit data. *)

CONST
  (* This string associates a lookup name with each of the above enumerations: *)
  ElectrodeNames1 =
  "\FP1\\FP2\\F3\\\F4\\\C3\\\C4\\\P3\\\P4\\\O1\\\O2\\\F7\\\F8\\\T3\\\T4\\\T5\\\T6\\";
  ElectrodeNames2 =
  "\FZ\\\CZ\\\PZ\\\E\\\\PG1\\PG2\\A1\\\A2\\\T1\\\T2\\\X1\\\X2\\\X3\\\X4\\\X5\\\X6\\";
  ElectrodeNames3 =
  "\X7\\\X8\\\X9\\\X10\\X11\\\\\\\\\\\\\\\\\\\\\\\\\\\DC01\DC02\DC03\DC04\DC05\DC06";
  ElectrodeNames4 =
  "\DC07\DC08\DC09\DC10\DC11\DC12\DC13\DC14\DC15\DC16\DC17\DC18\DC19\DC20\DC21\DC22";
  ElectrodeNames5 =
  "\DC23\DC24\DC25\DC26\DC27\DC28\DC29\DC30\DC31\DC32\BN1\\BN2\\MRK1\MRK2\";
  (* NK system uses longer names for some electrodes: Mark1, and Mark2.
    But  PP user must specify the shorter (2-4 digit) codes listed above. *)

	Delimiter      = "\";
  ChannelNameLength = 4;
  SizeOfEntry = ChannelNameLength + 1; (* includes a delimiter. *)
  SizeOfElectrodeNameString = SizeOfEntry * (ORD(MAX(ElectrodeEnum))+1)+1;

TYPE
  (*$A-*)  (* alignment off (pre-defined file structure) *)
  ChannelPosRange   = [0..MaxNKDataPerCycle-1];
  ForeignSample = CARDINAL;
  SampleCycle = ARRAY ChannelPosRange OF ForeignSample;

	DeviceName = ARRAY [0..9] OF CHAR;
  FilePos = LONGINT;  (* actually unsigned 4-byte in NK files ****)

	DeviceTypeType =  (* 16 bytes *)
		RECORD
			name : DeviceName;
			version : ARRAY [0..5] OF CHAR;
    END;

	DeviceBlockType =  (* 128 bytes *)
    RECORD
      deviceType : DeviceTypeType;   (* "EEG-2100  V01.00"  or "DAE-2100D V0.2.30" *)
			dummy : ARRAY [1..112] OF BYTE;
    END;

	ControlBlock2PointerType =  (* 20 bytes *)
		RECORD
			pos : FilePos;  (* position of control block 2 in file. *)
			name : DeviceName;  (* ="EEG2100   " *)
			yymmdd : ARRAY [0..5] OF CHAR;
		END;

	ControlBlock1Type =  (* 896 bytes *)
    RECORD
			blockID : BYTE;  (* = 0 fixed *)
      deviceType : DeviceTypeType;   (* "EEG-2100  V01.00"   or "DAE-2100D V0.2.30" *)
			blockCount : BYTE;  (* 1 to MaxControlBlocks *)
			blockPointers : ARRAY [1..MaxControlBlocks] OF ControlBlock2PointerType;
			reserved : ARRAY [1..18] OF BYTE;
    END;

	DataBlockPointerType =  (* 20 bytes *)
		RECORD
			pos : FilePos;  (* position of data block in file. *)
      name : DeviceName;  (* ="EEG2100   "   or "DAE2100D " *)
			hhmmss : ARRAY [0..5] OF CHAR;
		END;

	ControlBlock2Type =  (* 18 + 20*255 bytes *)
    RECORD
			blockID : BYTE;  (* = 0 fixed *)
      dataFormat : ARRAY [0..15] OF CHAR;  (* ="EEG2100 INTEL   "  or "DAE2100DINTEL" *)
			blockCount : BYTE;  (* 1 to MaxDataBlocks *)
			blockPointers : ARRAY [1..MaxDataBlocks] OF DataBlockPointerType;
    END;

	DataBlockHeaderType =  (* 39 bytes *)
    RECORD
      blockID : BYTE;  (* = 1 fixed *)
      name : DeviceTypeType; (* same as above *)
			dataType : BYTE;  (* = 0 fixed *)
			bytesPerData : BYTE;  (* = 2 fixed *)
			bytesPerEvent : BYTE;  (* = 2 fixed *)
			ymdhms : ARRAY [0..5] OF BYTE;  (* bcd, 2 digits per byte *)
      sampleRateCode : CARDINAL;  (* bit 15:14 = 3;  bits 13:0 = sample rate (Hz) *)
      durationSecsTimes10 : LONGINT;  (**** actually unsigned 32 in NK file.  *)
			zeroOffset : CARDINAL;  (* = 8000h *)
			oneDivisionCode : CARDINAL;  (* 200h if AC, 555h if DC *)
			bitsPerData : BYTE;  (* = 16 fixed *)
			compression : BYTE;  (* = 0 fixed *)
      channelCount : BYTE;
    END;

		NKChannelInfoType =  (* 10 bytes *)
      RECORD NCI : RECORD
				electrodeCode : BYTE;
				nameContinued : ARRAY [1..7] OF BYTE;  (* all zero *)
				sensitivityCode : BYTE;
				 (* high nibble: time constant code; low nibble: sensitivity code.

			 	   If sensitivity code is 0, then AC is 200h LSB (9 bits) / 50 uV.
             -> 6400 uV full NK scale (unipolar 16 bit limit), or twice this
             (17 bits) for the bipolar limit, or 400 uV in PP 12-bit range.
             So the user-specified effective range must be a multiple of 400 uV,
             up to 6400 (unipolar) or 12800 (bipolar); whatever this multiplier
             is (1 to 32), that will be the factor by which we will divide the
             raw NK sample value to get the 12-bit PP sample value.

           If sensitivity code is 1, then AC is 100h LSB / 50 uV (telemetry),
             so all voltages are double the above values.

					 Whatever the sensitivity code, DC data are 555h / 500 mV.
             -> 24006 full scale.
             Probably best to let users specify whatever range and offset they
             want for DC (e.g. temperature, or O2 saturation). And we'll always
             just scale down by 16.

          Evidently (October 24, 2000) the data may also be stored in DC format,
             if the EEG was digitized from an analog recording.
			 	 *)
				unitCode : BYTE;  (* coded size of calibration signal, if any. Ignore. *)
      END; END;

    NKChannelInfoArrayType =  (* 10 bytes per channel *)
      ARRAY [0..MaxNK2110Chan-1] OF NKChannelInfoType;
  (*$A=*)

CONST
  MaxSensitivityCode = 1; (* see NKChannelInfoType.NCI.sensitivityCode *)
  NKSensitivityUnit = 50; (* NK specifies sensitivity in LSB per 50 uV *)
  NKSensitivityElectrode = 200H; (* 512 LSB / 50 uV *)
  NKSensitivityTelemetry = 100H; (* 256 LSB / 50 uV *)
  PPMaxLSB = PassTypes.MaxRawSample - PassTypes.MinRawSample + 1; (* 4096 *)
  NKMinRangeElectrodeData = PPMaxLSB DIV NKSensitivityElectrode * NKSensitivityUnit;
    (* 400 *)
  NKMinRangeTelemetryData = PPMaxLSB DIV NKSensitivityTelemetry * NKSensitivityUnit;
    (* 800 *)
  NKdivPPrange = 16; (* 64K / 4K *)
  NKSampleRateMaskDivisor = 4000H; (* to peel off bits 15:14 *)
  NKZeroOffset = 8000H;
  MaxScaler = NKdivPPrange; (* automatically avoid truncation for DC. *)
  MaxScalerString = "16";

TYPE
  RunTimeParmsForChan =
    (* for a particular Pass Plus "channel" *)
    RECORD
      srcPos,
      refPos    : ChannelPosRange;   (* use what positions in data cycle? *)
      divisor   : CARDINAL;          (* to scale NK sample down to 12 bits *)
      posLim,                        (* first NK sample that truncates positive *)
      negLimAbs : CARDINAL;          (* first NK sample that truncates negative *)
      posRound,                      (* to pre-add to pos sample before scaling *)
      negRound : CARDINAL;           (* to pre-add to absNeg sample before scaling *)
      bipolar : BOOLEAN;             (* converted sample is the diff of 2 samples. *)
      signedUnipolar : BOOLEAN;      (* channel is signed unipolar - MK1 or MK2 *)
    END;

CONST
  ForeignSampleSize = SIZE( ForeignSample);

VAR
  fileName: PassTypes.LongFileName;
  fileHandle : CARDINAL;
  fileLength : LONGINT;
  NKBlockNum : CARDINAL; (* default is 1 *)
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
  filePosFirstSampleLong : LONGINT;
	deviceBlock : DeviceBlockType;
	controlBlock1 : ControlBlock1Type;
	controlBlock2 : ControlBlock2Type;
	dataBlockHeader : DataBlockHeaderType;
  dataBlockChannelInfo : NKChannelInfoArrayType;
  chanParms  : ARRAY PassTypes.ChannelRange OF RunTimeParmsForChan;
  electrodeNameString : ARRAY [0..SizeOfElectrodeNameString] OF CHAR;



PROCEDURE InitChanConsts;
  (* Startup only; initializes array electrodeNameString *)
BEGIN
  (* This line not necessary when string constants can be concatenated: *)
 StrEdit2.Concat4( ElectrodeNames1, ElectrodeNames2, ElectrodeNames3,
                   ElectrodeNames4, electrodeNameString);
 StrEdit.Append( electrodeNameString, ElectrodeNames5);
END InitChanConsts;


PROCEDURE Normalize( VAR str : ARRAY OF CHAR);
BEGIN
  StrEdit.CAPstr( str);
  StrEdit.CrunchBlanks( str);
END Normalize;


PROCEDURE ReadDigFile( addr : ADDRESS; count : CARDINAL) : BOOLEAN;
  (* LOCAL proc. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  IF electrodeNameString[0] # Delimiter THEN
    HALT;
  END; (* if *)
  erms := FileIO.BlockRead(fileHandle, addr, count);
  IF electrodeNameString[0] # Delimiter THEN
    HALT;
  END; (* if *)
  IF erms # StringIO.NoError THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading NK-EEG-2110 data file ", fileName, erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END ReadDigFile;

PROCEDURE ReadDigFileRec( VAR rec : ARRAY OF BYTE ) : BOOLEAN;
BEGIN
  RETURN ReadDigFile( ADR(rec), SIZE(rec));
END ReadDigFileRec;


PROCEDURE IsMark( whichElectrode : ElectrodeEnum ) : BOOLEAN;
BEGIN
  RETURN whichElectrode >= MK1;
END IsMark;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)
	(* Note: to understand the calculations here, first read proc ReadData *)
  VAR
    sampleFreq  : CARDINAL;    (* same for all channels. *)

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
    (* create filename from path + filename  + extension. *)
    M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);
    Environ2.DefaultExtension( fileName, NK2110EEGExtension);
    fileError := FileModes.OpenWithModeLFN( fileHandle, fileName, access);
    IF fileError  # StringIO.NoError THEN
      fileHandle := 0;
      PassError.ShowDosError( "Cannot open NK-EEG-2110 data file ", fileName,
                              fileError);
      RETURN FALSE;
    END;
    fileLength := FileIO.FileLength( fileHandle);
    RETURN TRUE;
  END OpenDigFile;


  PROCEDURE ReadAndValidateHeader() : BOOLEAN;
    VAR
      blockName : ARRAY [0..20] OF CHAR; (* for use in error msgs *)
      numStr : ARRAY [0..5] OF CHAR; (* for error msg *)
      DCrecording : BOOLEAN;
      scaleGlobal : CARDINAL;

    PROCEDURE HeadErr( str : ARRAY OF CHAR) : BOOLEAN;
      VAR
        str2 : ARRAY [0..200] OF CHAR;
    BEGIN
      StrEdit2.Concat4(": invalid ", str, " in ", blockName, str2);
      PassError.MessageBox3( "Corrupted or unsupported NK-EEG-2110 file ",
                             fileName, str2);
      RETURN FALSE;
    END HeadErr;


    PROCEDURE SetDigFilePos( pos : LONGINT ) : BOOLEAN;
      (* Enforces that new position must be within file length,
        not backward from current position. **** This latter test does not
			 *** seem to be done correctly (subtracting a small number from pos does
			 *** not cause error msg); maybe current file pointer is not
			 *** after last read as I thought? But it's not critical since a bad
			 *** read pointer will cause a subsequent test to fail anyway.
      *)
    BEGIN
      IF (pos < FileIO.GetFilePtr(fileHandle)) OR (pos >= fileLength) THEN
        RETURN HeadErr("block address");
      END;
      FileIO.SetFilePtr(fileHandle, FileIO.FromStart, pos);
      RETURN TRUE;
    END SetDigFilePos;


    PROCEDURE ValidateBool( ok : BOOLEAN; msg : ARRAY OF CHAR ) : BOOLEAN;
    BEGIN
      IF NOT ok THEN
         RETURN HeadErr( msg);
      END;
      RETURN TRUE;
    END ValidateBool;

    PROCEDURE ValidateString( str1, str2a, str2b, str2c, msg : ARRAY OF CHAR ) : BOOLEAN;
      (* string1 must be equal to str2a or 2b or 2c *)
    BEGIN
      RETURN ValidateBool(
        PosUtils.EqualVal(str1, str2a) OR
        PosUtils.EqualVal(str1, str2b) OR
        PosUtils.EqualVal(str1, str2c) ,
        msg);
    END ValidateString;

    PROCEDURE ValidateDevice( VAR dev : DeviceTypeType ) : BOOLEAN;
    BEGIN
      RETURN ValidateString( dev.name,
                             "QI-403A   ",
                             "EEG-2100  ",
                             "DAE-2100D ",
                             "device type");
    END ValidateDevice;

    PROCEDURE SetupErr( str1, str2, str3 : ARRAY OF CHAR);
    BEGIN
      PassError.MessageBox4(
      "PASS PLUS setup channel table is incorrect for NK-EEG-2110 file: ",
      str1, str2, str3);
    END SetupErr;

    PROCEDURE CheckEachChannel() : BOOLEAN;
      VAR
        passChan, passChanSeq    : PassTypes.ChannelRange;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        electrodeErr : BOOLEAN;
        bipolarError : BOOLEAN;
        rangeError : BOOLEAN;
        electrodeStr : ARRAY [0..2*SizeOfElectrodeNameString] OF CHAR;
                       (* list of electrode names not found. *)
        bipolarStr : ARRAY [0..50] OF CHAR; (* arbitrary length *)
                        (* list of inappropriate bipolar pairings. *)


      PROCEDURE ValidateElectrodeName( str : ARRAY OF CHAR; VAR which : ElectrodeEnum)
                                : BOOLEAN;
        (* given an electrode name, find which electrode enumeration it names. *)
        VAR
          str2 : ARRAY [0..ChannelNameLength+2] OF CHAR;
          index : CARDINAL;
      BEGIN
        StrEdit2.Concat4( Delimiter, str, Delimiter, "", str2);
        IF NOT PosUtils.PresentPos( str2, electrodeNameString, index) THEN
          RETURN FALSE;
        END;
        which := VAL(ElectrodeEnum, index DIV SizeOfEntry);
        RETURN TRUE;
      END ValidateElectrodeName;


      PROCEDURE CheckChannelNumber( str : ARRAY OF CHAR; VAR montChan : ChannelPosRange
         ) : BOOLEAN;
        (* User may specify an NK channel by its position in the list of
         recorded channels *)
        CONST
          NumberSign = "#";
          FirstCharPos = 0; (* in str *)
          ChanCountingBase = 1; (* from user's perspective *)
        VAR
          numVal : CARDINAL;
      BEGIN
        IF (str[FirstCharPos]=NumberSign) AND
           StrConv.StrToCardinal( str, FirstCharPos+1, numVal) AND
           (numVal >= ChanCountingBase) AND
           (numVal < ORD(dataBlockHeader.channelCount) + ChanCountingBase)
        THEN
          montChan := numVal - ChanCountingBase;
          RETURN TRUE;
        END;
        RETURN FALSE;
      END CheckChannelNumber;


      PROCEDURE LookupElectrodeName( str : ARRAY OF CHAR;
                                     VAR montChan : ChannelPosRange;
                                     VAR whichElectrode : ElectrodeEnum;
                                     VAR sensitivity : CARDINAL ) : BOOLEAN;
        (* if input error, sets electrodeErr, modifies electrodeStr for msg,
           and sets sensitivity to Max Cardinal, but returns true.
           If file corrupted, show msg and return false. *)

          PROCEDURE ValidateSensitivityCode( sensitivityCode : BYTE) : BOOLEAN;
          VAR
            erms : ARRAY [0..40] OF CHAR;
        BEGIN
          sensitivity := ORD(sensitivityCode) MOD 16;
          IF sensitivity > MaxSensitivityCode THEN
            M2Strings.Concat("sensitivity code in NK channel ", str, erms);
            RETURN HeadErr(erms);
          END;
          RETURN TRUE;
        END ValidateSensitivityCode;

      BEGIN
        Normalize( str);
        IF CheckChannelNumber( str, montChan) THEN
          RETURN ValidateSensitivityCode(
            dataBlockChannelInfo[montChan].NCI.sensitivityCode);
        END;
        IF ValidateElectrodeName( str, whichElectrode) THEN
          montChan := 0;
          WHILE montChan < ORD(dataBlockHeader.channelCount) DO
             WITH dataBlockChannelInfo[montChan] DO
              IF ORD(NCI.electrodeCode) = ORD(whichElectrode) THEN
                RETURN ValidateSensitivityCode( NCI.sensitivityCode);
              END;
             END;
             INC(montChan);
          END;
        END;
        (* record that an invalid electrode was specified.  *)
        montChan     := 0;   (* avoid range error for caller. *)
        electrodeErr := TRUE;
        sensitivity := MAX(CARDINAL);
        IF PosUtils.IsBlank( str) THEN
          StrEdit.Append( electrodeStr, " (blank)");
        ELSE
          StrEdit.Append( electrodeStr, " ");
          StrEdit.Append( electrodeStr, str);
        END;
        RETURN TRUE;
      END LookupElectrodeName;


      PROCEDURE CheckSensitivityAndRange() : BOOLEAN;
        (* returns false only if EEG file is corrupt.
           Sets rangeError if calib scale is invalid.
           Otherwise sets divisor such that NK full-word samples are converted
           to PP 12-bit samples (with resolution & truncation depending on
           user-specified calibrateScale.)
          *)
        VAR
          CTI        : DTChannels.ChannelTempInfoType;
          chanParm   : RunTimeParmsForChan;
          srcSensitivity, refSensitivity : CARDINAL;
          minimumRange : CARDINAL; (* lowest allowable PP calibrateScale *)
          maximumDivisor : CARDINAL;
          srcElectrode, refElectrode : ElectrodeEnum;
          divisorReal : REAL;
      BEGIN
        DTChannels.GetChanTemp( passChan, CTI);
        IF NOT LookupElectrodeName( CTI.source, chanParm.srcPos, srcElectrode,
                                    srcSensitivity)
        THEN
          RETURN FALSE;
        END;
        IF srcSensitivity = 0 THEN
          minimumRange := NKMinRangeElectrodeData;
        ELSE
          minimumRange := NKMinRangeTelemetryData;
        END;
        maximumDivisor := NKdivPPrange; (* unipolar; will double if bipolar *)

        chanParm.bipolar := NOT PosUtils.IsBlank(CTI.ref);
        IF chanParm.bipolar THEN
          chanParm.signedUnipolar := FALSE;
          IF NOT LookupElectrodeName( CTI.ref, chanParm.refPos, refElectrode,
                                      refSensitivity)
          THEN
            RETURN FALSE;
          END;
          IF (srcSensitivity = MAX(CARDINAL)) OR (refSensitivity = MAX(CARDINAL))
          THEN
            RETURN TRUE;  (* at least one of the electrodes was nonexistent. *)
          END;
          IF IsMark(srcElectrode) OR IsMark(refElectrode) OR
             (srcSensitivity # refSensitivity)
          THEN
            bipolarError := TRUE;
            StrEdit2.Concat4( bipolarStr, CTI.source, ":", CTI.ref, bipolarStr);
            StrEdit.Append(bipolarStr, " ");
            RETURN TRUE;
          END;
          maximumDivisor := maximumDivisor * 2; (* range of bipolar differences
                                             is twice range of unipolar values. *)
        ELSE
          chanParm.signedUnipolar := IsMark(srcElectrode);
        END; (* if  bipolar *)
        IF DCrecording THEN
          chanParm.divisor := scaleGlobal;
          IF chanParm.bipolar THEN
            chanParm.divisor := chanParm.divisor * 2;
          END;
        ELSE
          divisorReal := CTI.calibrateScale / FLOAT(minimumRange);
          chanParm.divisor := TRUNC(divisorReal * 1.000001);
          IF (divisorReal < 1.0) OR (divisorReal > FLOAT(maximumDivisor))
            OR (ABS(divisorReal / FLOAT(chanParm.divisor) - 1.0) > 1.0E-6)
          THEN
            rangeError := TRUE;
            RETURN TRUE;
          END;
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

        RETURN TRUE;
      END CheckSensitivityAndRange;

    BEGIN (* procedure CheckEachChannel *)
      sampError  := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      bipolarError := FALSE;
      rangeError   := FALSE;
      electrodeStr := "";
      bipolarStr := "";

      FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        passChan := DTChannels.CHI.ChanNums[passChanSeq];

        IF NOT CheckSensitivityAndRange() THEN
          RETURN FALSE; (* corrupted EEG file *)
        END;

        WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
          IF (OCH.sampleFreq # sampleFreq) THEN
            sampError := TRUE;
          END;
          IF NOT OCH.saveDigData THEN
            pathError := TRUE;
          END;
        END;
      END; (* for passChanSeq *)

      IF sampError THEN
				StrConv.CardinalToStr( sampleFreq, 4, numStr);
        SetupErr("The sampling rate specified in each channel of the setup table must ",
        "correspond to the sampling rate in the NK-EEG-2110 data file, which is ",
				numStr);
      END;
      IF pathError THEN
        SetupErr("You must include a digitization file path for each channel",
                 "", "");
      END;
      IF electrodeErr THEN
        SetupErr(
          "The recording does not contain the following electrode(s) you requested: ",
          electrodeStr, "");
      END;
      IF bipolarError THEN
        SetupErr(
          "You may not combine source and reference electrodes of different categories: ",
          bipolarStr, "");
      END;
      IF rangeError THEN
        SetupErr(
        "For AC electrode channels, 'max uVolts calib' must be a multiple of 400, up to 6400 ",
        "(unipolar) or 12800 (bipolar). For AC telemetry channels, it must be a multiple of 400, ",
				"up to 12800 (unipolar) or 25600 (bipolar). Higher values give lower resolution");
      END;
      RETURN NOT (sampError OR pathError OR electrodeErr OR bipolarError OR rangeError);
    END CheckEachChannel;


  BEGIN (* procedure ReadAndValidateHeader *)
    blockName := "device block EEG1";
    IF NOT ( ReadDigFileRec( deviceBlock) AND
             ValidateDevice( deviceBlock.deviceType)
           )
    THEN
      RETURN FALSE;
    END;

    blockName := "control block EEG1";
    IF NOT ( ReadDigFileRec( controlBlock1) AND
             ValidateBool( ORD(controlBlock1.blockID) = 0, "block ID") AND
             ValidateDevice( controlBlock1.deviceType) AND
             ValidateBool( ORD(controlBlock1.blockCount) # 0, "block count") AND
             SetDigFilePos(controlBlock1.blockPointers[1].pos)
            )
    THEN
      RETURN FALSE;
    END;

    blockName := "control block EEG21";
    IF NOT ( ReadDigFileRec( controlBlock2) AND
             ValidateBool( ORD(controlBlock2.blockID) = 0, "block ID") AND
             ValidateString( controlBlock2.dataFormat,
                             "QI403A  INTEL   ",
                             "EEG2100 INTEL   ",
                             "DAE2100DINTEL   ",
                             "data format") AND
             ValidateBool( ORD(controlBlock2.blockCount) # 0, "block count")
           )
    THEN
      RETURN FALSE;
    END;

    IF NKBlockNum > ORD(controlBlock2.blockCount) THEN
      StrConv.CardinalToStr( ORD(controlBlock2.blockCount), 3, numStr);
      SetupErr(
      "The highest recording block number in this NK file is ",
        numStr, "");
      RETURN FALSE;
    END;

    IF NOT SetDigFilePos( controlBlock2.blockPointers[NKBlockNum].pos)
    THEN
      RETURN FALSE;
    END;

    blockName := "waveform data block";
    IF NOT ( ReadDigFileRec(dataBlockHeader) AND
             ValidateBool( ORD(dataBlockHeader.blockID) = 1, "block ID") AND
             ValidateDevice( dataBlockHeader.name) AND
             ValidateBool( ORD(dataBlockHeader.dataType) = 0, "data type")
           )
    THEN
      RETURN FALSE;
    END;
    IF NOT ( ValidateBool( ORD(dataBlockHeader.bytesPerEvent) = ForeignSampleSize,
                           "event length") AND
             ValidateBool( ORD(dataBlockHeader.bytesPerData) = ForeignSampleSize,
                           "byte length") AND
             ValidateBool( dataBlockHeader.zeroOffset = NKZeroOffset, "zero offset") AND
             ValidateBool( (dataBlockHeader.oneDivisionCode = 555H) OR
                           (dataBlockHeader.oneDivisionCode = 200H),
                           "division size (")
            )
    THEN
      RETURN FALSE;
    END;
    DCrecording := dataBlockHeader.oneDivisionCode = 555H;

    IF NOT ( ValidateBool( ORD(dataBlockHeader.bitsPerData) = 16, "data bit length") AND
             ValidateBool( ORD(dataBlockHeader.compression) = 0, "compression")
            )
    THEN
      RETURN FALSE;
    END;
    sampleFreq := dataBlockHeader.sampleRateCode MOD NKSampleRateMaskDivisor;
    IF NOT ( ValidateBool( ORD(dataBlockHeader.channelCount) # 0, "channel count") AND
             ValidateBool(
               (dataBlockHeader.sampleRateCode DIV NKSampleRateMaskDivisor = 3) AND
               (sampleFreq # 0), "sample rate") AND
             ValidateBool(dataBlockHeader.durationSecsTimes10 > 0L, "duration")
           )
    THEN
      RETURN FALSE;
    END;

    IF NOT
      ReadDigFile( ADR(dataBlockChannelInfo),
                   ORD(dataBlockHeader.channelCount) * SIZE(NKChannelInfoType))
    THEN
      RETURN FALSE;
    END;

    scaleGlobal := MaxScaler; (* defaults to max scaling: no truncation, low res *)
    IF OsInterface.CheckCommandLineNum("/NKDCSCALE", scaleGlobal) THEN
      IF (scaleGlobal < 1) OR (scaleGlobal > MaxScaler) THEN
        PassError.MessageBox2(
          "/NKDCSCALE switch must be followed by a number between 1 and ",
          MaxScalerString
          );
        RETURN FALSE;
      END; (* if *)
    ELSE
      scaleGlobal := MaxScaler;
    END; (* if *)

		filePosFirstSampleLong := FileIO.GetFilePtr(fileHandle);
    RETURN CheckEachChannel();
  END ReadAndValidateHeader;

  PROCEDURE CheckRecordingDuration( VAR cyclesInFile : LONGINT );
    (* checks both specified duration and actual filelength, so pgm won't
       crash if file was truncated. *)
    VAR
      cyclesInFileTemp : LONGINT;
  BEGIN
    (* NK-specified duration: *)
    cyclesInFile := Numbers.R8ToL(
        Numbers2.FloatLongInt( dataBlockHeader.durationSecsTimes10) / 10.0
        * FLOAT(sampleFreq) + 0.5);
    (* duration based on actual file length: *)
    cyclesInFileTemp := ( FileIO.FileLength( fileHandle) - filePosFirstSampleLong ) DIV
                     VAL(LONGINT, bytesPerCycle);
    IF cyclesInFileTemp < cyclesInFile THEN
      cyclesInFile := cyclesInFileTemp;
    END;
  END CheckRecordingDuration;

BEGIN (* procedure InitDigFiles *)
  IF NOT PosUtils.Present( "(with NK)", PassBegEnd.register2) THEN
    PassError.MessageBox2(
    "A special license, with the permission of Nihon Kohden, is required for ",
    "you to use PASS PLUS to read NK EEG-2110 digitized data files");
    RETURN FALSE;
  END;
  IF NOT OsInterface.CheckCommandLineNum("/NKBLK", NKBlockNum)
     OR (NKBlockNum < 1)
  THEN
    NKBlockNum := 1; (* default *)
  END;
  IF NOT OpenDigFile() OR
     NOT ReadAndValidateHeader()
  THEN
    RETURN FALSE;
  END; (* if NOT *)

  (* Next set up the read buffers. *)

  (* All buffers are the same size; typically 2K, but user-defined. *)
  bytesPerCycle := (ORD(dataBlockHeader.channelCount)+SamplesPerMarkEvent) *
                   ForeignSampleSize;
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

  CheckRecordingDuration( cyclesInFile);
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
  posOfLastBlock := filePosFirstSampleLong + (blocksInFile-1L) * bufBytesLong;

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
    PassError.ShowDosError( "Error reading NK-EEG-2110 data file ", fileName, erms);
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

    Note: NK-EEG-2110 samples are unsigned integers centered at 32K:
	  this proc returns an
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
    chanParm : RunTimeParmsForChan;
    cycleBuf : SampleCycle;
    sample1, sample2 : CARDINAL;
    result : INTEGER;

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
               filePosFirstSampleLong;
  cyclesToSkipInBuf := VAL(CARDINAL, sampPos MOD cyclesPerBufLong);
  outIndex := 0;
  chanParm := chanParms[chan];

  IF (chanParm.srcPos >= ORD(dataBlockHeader.channelCount)) OR
     (chanParm.bipolar AND (chanParm.refPos >= ORD(dataBlockHeader.channelCount)))
  THEN
    HALT;            (* just in case, so can disable checks below: *)
  END;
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
    IF chanParm.signedUnipolar THEN
      sample2 := 0;
    ELSE
      sample2 := NKZeroOffset;  (* value used only for unipolar channel. *)
    END;
    (*$R-*)
    (*$T-*)
    (*$S-*)
    FOR i := 1 TO countInThisBuf DO
      LowLevel.Move(readBuf, ADR(cycleBuf), bytesPerCycle);
      sample1 := cycleBuf[chanParm.srcPos];
      IF chanParm.bipolar THEN
        sample2 := cycleBuf[chanParm.refPos];
      END;
       (* To transform (scale to PP 12 bits and translate to be centered at 2K)
         the difference of two 16-bit numbers, which is logically 17 bits long,
         compute pos & neg differences separately.
         Rounding positive scaled diffs is straightforward (pre-add divisor div 2).
         Rounding absolute value of negative scaled diffs uses slightly smaller
         pre-add: (divisor-1) div 2. (Because if divisor is 16, we want to
         scale -8 to +7 (16 values) to zero, not -7 to +7.)
         Note that rounding results in extra values being truncated positive,
         and fewer values being truncated negative.
        *)
      IF sample1 >= sample2 THEN
        (* difference is positive, so check vs maximum before scaling. *)
        DEC(sample1, sample2);
        IF sample1 >= chanParm.posLim THEN
          result := PassTypes.MaxRawSample;
        ELSE
          result := PassTypes.OffsetRawSample
                    + (sample1 + chanParm.posRound) DIV chanParm.divisor;
        END; (* if *)
      ELSE
        (* use abs value of negative difference; check vs minimum before scaling.  *)
        sample1 := sample2 - sample1;
        IF sample1 >= chanParm.negLimAbs THEN
          result := PassTypes.MinRawSample;
        ELSE
          result := PassTypes.OffsetRawSample
                    - (sample1 + chanParm.negRound) DIV chanParm.divisor;
        END; (* if *)
      END; (* if *)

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

BEGIN  (* module ForI2110 *)
  InitChanConsts;
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForI2110. (* implementation module *)
(* CRC = 52313;100 10 26 14 55 54 *)
