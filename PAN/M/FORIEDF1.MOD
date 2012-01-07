IMPLEMENTATION MODULE ForIEDF1;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 30, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - EDF data file (uninterrupted recording)
		(cf EDF-plus format, not yet supported, which permits multiple
		 recorded segments).

For EDF spec, see:
 http://www.hsr.nl/edf/specs/edf.html

"One data file contains one uninterrupted digitized polygraphic recording. A
data file consists of a header record followed by data records. The
variable-length header record identifies the patient and specifies the
technical characteristics of the recorded signals. The data records contain
consecutive fixed-duration epochs of the polygraphic recording.

"Following the header record, each of the subsequent data records contains
'duration' seconds of 'ns' signals, with each signal being represented by the
specified (in the header) number of samples... each sample value is represented
as a 2-byte integer in 2's complement format.

We use the term "Cycle" to refer to what EDF spec calls a "record".

SIGNAL SIZE: EDF data are 16-bit signed. Optional per-channel setting
CTI.foreignScaleDivisor specifies a factor between 1 and 16, used to scale
samples to 12-bit range. For 16-bit samples with no truncation (factor of 16
rounding), specify 16. For 16-bit samples with truncation, specify 8,4,2, or 1.
For 12-bit samples (no rounding), specify 1. The default value (when
CTI.foreignScaleDivisor is 0 or blank) is 4 (14 bit samples, or 16-bit samples
with factor of 4 (2 bits) truncation, and factor of 4 (2 bits) rounding).

CHANNEL MATCHING: Can be either unipolar or bipolar. The Pass Plus Signal's
Source/Ref Electrode name is matched with the first 5 characters of the EDF
signal label. Or, if the electrode name begins with "#" and digits, then those
digits are taken as the EDF channel number (first channel is 1, not 0).

CALIBRATION: If the Pass setup channel table's calibration value is 1, then
the EDF native values are used. Otherwise, the value in the setup table is used.
Likewise, if the DC offset value is 1, then the offset is calculated from the
EDF native values.
 Note: for AC channels, 0 offset should be used (**** Reconsider this? ***).
 Note: if non-EDF-native calibration values are used, the full-scale recorded
range must be divided by 16/foreignScale before entering in the Pass Plus
channel table. E.g. if foreignScale=1, then there is no scaling, just
truncation, so the calibration range entered in the table should be 1/16 of
what it would be if foreignScale=16 (no truncation, just scaling).
 Note: For bipolar channels we do NOT double the calibration range (even though
the theoretical range of sample differences is doubled, we prefer to keep a
consistent scale; thus this could in theory result in more truncations, but
this is unlikely for actual samples.)

**** Not addressed: different calibration scales in src and ref elecrodes.

The following foreign file modules support unipolar-bipolar conversion and
served as partial models, but also as sources of incorrect assumptions!:
	FORI2110.MOD - supports either electrode name or channel # - unsigned.
	FORIEEGS.MOD -  not support #nn? - signed 16(??)-bit uncalibrated.

Revision History:
  October 7-13, 2005 - new, based on ForIMEDL, ForI2100, and ForIEEGS.
		Does not yet check date/time stamp, nor EDF calibration values.
	October 13, 2005 - fix bugs in ReadData when FIFO does not fit in one cycle.
		Ellocate edfChanInfo on heap instead of using global static memory.
		Ensure that Pass Plus group Sleep Date/time matches the EDF file value.
		Check that EDF cycle duration is an integer fraction of a second in length.
	October 14, 2005 -	Support /EDFSCALE switch [but see below!], default = 4
		Use	EDF calibration values for range when channel table calib scale is 1.
		Use	EDF calibration values for offset when channel table offset is 1.
	October 23-25, 2005 - instead of all-channel /EDFSCALE switch, support new
	 per-channel field CTI.foreignScaleDivisor.
	 Support new CTI.useForeignCalibScale to signal that CTI.calibrateScale came
	 from foreign file, not from channel table.
	 Correct slight error in calculation of 12-bit CTI.calibrateScale from
	 EDF 16-bit physical range. See long note in CheckSensitivityAndRange.
	October 28, 2005 - for Compumedics exported data file:
		Allow any data range, not just full-scale 16-bit.
		Don't assume or require physMin<physMax, nor digMin<digMax.
	February 13, 2006 - fix bug in ValidateFileHeader, test "Rec Duration" - should
	  have been testing for integer, but actually was validating for reciprocal of
	  integer.
  July 30, 2008 - instead of using CTI.useForeignCalibScale to ensure that
    CTI.calibrateScale will be set correctly each time (i.e. even if the foreign
    file's calibration has changed between runs), use new CTI.calibScaleOriginal.
  August 5, 2008 - change usage of calibScaleOriginal so that other modules
    (notably RunSmoc) can tell whether  calibrateScale has been set in the
    foreign file filter.

   **** TO DO:
		*** Does not handle all polarity correctly. In particular, if the digital
		*** and physical min-max are of opposite polarities, I think it will produce
		*** results which are negative the actual values. Only relevant for exported
		*** samples and for DC analysis. (This occurs in Colraine exported Compumedics
		*** recordings.)
		*** Different calibration scales in src and ref elecrodes.
		*** In error msg, list channels whose freqs do not match (& give expected values).

*)
FROM SYSTEM IMPORT ADDRESS, ADR, BYTE, SIZE;
IMPORT FileIO, M2Strings, StringIO, StrConv, StrEdit, PosUtils, Numbers,
	VStorage;
IMPORT FileModes, Numbers2, StrEdit2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

TYPE
	EDFRawSampleType = INTEGER;
CONST
  MaxEDFChanNum = 256;  (* arbitrary; channels are accessed randomly. *)
  BytesPerSample = 2;
	MaxEDFCycleSize = 61440; (* max bytes, suggested in EDF spec. *)
	MaxEDFSampleCount = MaxEDFCycleSize DIV BytesPerSample;

  DigFileMode = FileModes.ReadAccess + FileModes.ShareRead;

	MaxElectrodeNameSize = 5;  (***** Should come from config DB, not be constant ***** *)
		(**** This is a problem: different foreign file modules make different assumptions.
		*** At present (10/2005) the dictionary sets a limit of 5 chars. But in DTChannels,
		*** the string is 0..5 (i.e. 6 chars long) which would permit 6. This all should
    *** be rationalized. *)

TYPE
	ElectrodeName = ARRAY [0..MaxElectrodeNameSize-1] OF CHAR;

  RunTimeParmsForChan =
    (* for a particular Pass Plus "channel" *)
    RECORD
      samplesInFile : LONGINT;
		  samplesPerBufLong : LONGINT;
      srcPos,
      refPosIncrement : CARDINAL;   (* use what positions in data cycle? *)
      divisor   : CARDINAL;   (* to scale foreign sample down to 12 bits *)
      posLim,                 (* first foreign sample that truncates positive *)
      negLimAbs : CARDINAL;   (* first foreign sample that truncates negative *)
      posRound,               (* to pre-add to pos sample before scaling *)
      negRound : CARDINAL;    (* to pre-add to absNeg sample before scaling *)
      bipolar : BOOLEAN;      (* converted sample is the diff of 2 samples. *)
		  samplesPerCycle : CARDINAL;
    END;


  (*$A-*)
TYPE
	(* ======= Layout of header in EDF file: ============ *)

	NumString = ARRAY [0..7] OF CHAR;
	NumStringShort = ARRAY [0..3] OF CHAR;
	EDFFileHeader =
		RECORD EFH : RECORD
			Version   	: NumString; (* = 0 *)
			PatientID 	: ARRAY [0..79] OF CHAR;
			RecordingID : ARRAY [0..79] OF CHAR;
			StartDate 	: ARRAY [0..7]  OF CHAR; (* dd.mm.yy *)
			StartTime 	: ARRAY [0..7]  OF CHAR; (* hh.mm.ss *)
			HeaderSize  : NumString;
			Reserved1   : ARRAY [0..43] OF CHAR;
			numDataCycles	: NumString; (* -1 if unknown *)
			cycleDuration	: NumString; (* seconds *)
			NumSignals	: NumStringShort;
		END; END; (* record = 256 bytes*)

	 (* The rest of the header is per-signal (total bytes = ns * 256):
			ns * 16 ascii : ns *   label (e.g. EEG FpzCz or Body temp)
			ns * 80 ascii : ns *   transducer type (e.g. AgAgCl electrode)
			ns * 8 ascii :  ns *   physical dimension (e.g. uV or degreeC)
			ns * 8 ascii :  ns *   physical minimum (e.g. -500 or 34)
			ns * 8 ascii :  ns *   physical maximum (e.g. 500 or 40)
			ns * 8 ascii :  ns *   digital minimum (e.g. -2048)
			ns * 8 ascii :  ns *   digital maximum (e.g. 2047)
			ns * 80 ascii : ns *   prefiltering (e.g. HP:0.1Hz LP:75Hz)
			ns * 8 ascii :  ns *   number of samples in each data record (cycle)
			ns * 32 ascii : ns *   reserved
    *)
  EDFLabel = ARRAY [0..15] OF CHAR;

CONST
	SkipAfterLabel = 88;  (* ignore transduce and dimension arrays *)
	SkipAfterMinMax = 80; (* ignore prefiltering array *)
	FixedHeaderLength = VAL(LONGINT,SIZE(EDFFileHeader)); (* 256 *)
	HeaderLengthPerSignal = 256L;

  (*$A=*)

VAR
  fileName: PassTypes.LongFileName;
  digFileHandle : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  cyclesPerBuf : CARDINAL;
	cyclesPerBufLong : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)

 (* All buffers are the same size *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;
  bytesPerCycle : CARDINAL;
  cyclesInFile : LONGINT;
  fileHeaderSizeLong : LONGINT;
  chanParms  : ARRAY PassTypes.ChannelRange OF RunTimeParmsForChan;
		(* we don't use shortcut notation for chanParms because we usually work
			 with a local record copy, not the global array, so no subscripts. *)


		edfChanInfoPtr : POINTER TO ARRAY [1..MaxEDFChanNum] OF
			RECORD ECI : RECORD
				label   : ElectrodeName;
				physMin : REAL;
				physMax : REAL;
				digMin  : EDFRawSampleType;
				digMax  : EDFRawSampleType;
				sampsPerCycle : CARDINAL;
				freq : CARDINAL;
				posOfChanInCycle : CARDINAL; (* byte offset *)
			END; END; (* record *)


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


PROCEDURE OpenFile( VAR handle : CARDINAL) : BOOLEAN;
BEGIN
  IF NOT FileOpOK( FileModes.OpenWithModeLFN( handle, fileName, DigFileMode),
                   "Cannot open EDF file ", fileName)
  THEN
    handle := 0;
    RETURN FALSE;
  END;
  RETURN TRUE;
END OpenFile;


PROCEDURE ReadFile(
		handle : CARDINAL;
		VAR buffer : ARRAY OF BYTE;
		size : CARDINAL
	) : BOOLEAN;
  VAR
    ok : BOOLEAN;
BEGIN
  ok:= FileOpOK( FileIO.BlockRead( handle, ADR(buffer), size),
                  "Cannot read EDF file ", fileName);
  RETURN ok;
END ReadFile;

PROCEDURE Normalize( VAR str : ARRAY OF CHAR);
BEGIN
  StrEdit.CAPstr( str);
  StrEdit.CrunchBlanks( str);
END Normalize;


PROCEDURE ProcessHeaders() : BOOLEAN;
  (* Validates header.  *)
  VAR
    	(* these vars are read, then checked later: *)

    fileHeader : EDFFileHeader;
		numDataCycles : LONGINT;
		numEDFChans : CARDINAL;
		cycleDuration : REAL;  (* seconds per cycle *)
		retval : BOOLEAN;


  PROCEDURE CorruptedFileHeader( VAR msg : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    PassError.MessageBox4("The header of EDF data file, ", fileName,
      ", has been corrupted or is unsupported: ", msg);
    RETURN FALSE;
  END CorruptedFileHeader;

  PROCEDURE TestHeader( name : ARRAY OF CHAR; ok : BOOLEAN ) : BOOLEAN;
  BEGIN
    IF ok THEN
      RETURN TRUE;
    END;
    RETURN CorruptedFileHeader(name);
  END TestHeader;

  PROCEDURE ReadLong( name : ARRAY OF CHAR;
                      VAR instr : NumString; VAR result : LONGINT ) : BOOLEAN;
  BEGIN
    RETURN TestHeader(name, StrConv.StrToLongInteger( instr, 0, result));
  END ReadLong;

  PROCEDURE ReadCard( name : ARRAY OF CHAR;
                      VAR instr : NumString; VAR result : CARDINAL ) : BOOLEAN;
  BEGIN
    RETURN TestHeader(name, StrConv.StrToCardinal( instr, 0, result));
  END ReadCard;


  PROCEDURE ReadCardShort( name : ARRAY OF CHAR;
                      VAR instr : NumStringShort; VAR result : CARDINAL ) : BOOLEAN;
  BEGIN
    RETURN TestHeader(name, StrConv.StrToCardinal( instr, 0, result));
  END ReadCardShort;

  PROCEDURE ReadInt( name : ARRAY OF CHAR;
                      VAR instr : NumString; VAR result : INTEGER ) : BOOLEAN;
  BEGIN
    RETURN TestHeader(name, StrConv.StrToInteger( instr, 0, result));
  END ReadInt;

  PROCEDURE ReadReal( name : ARRAY OF CHAR;
                      VAR instr : NumString; VAR result : REAL ) : BOOLEAN;
  BEGIN
    RETURN TestHeader(name, StrConv.StrToReal( instr, 0, result));
  END ReadReal;

	PROCEDURE SkipHeaderArray( bytesPerChan : CARDINAL );
	BEGIN
  	FileIO.SetFilePtr( digFileHandle, FileIO.FromCurrent, VAL(LONGINT,numEDFChans * bytesPerChan));
	END SkipHeaderArray;


  PROCEDURE ValidateFileHeader() : BOOLEAN;
    VAR
			edfVersionNum : LONGINT;

  BEGIN
    IF NOT ReadFile( digFileHandle, fileHeader, SIZE(fileHeader)) THEN
      RETURN FALSE;
    END;

    WITH fileHeader DO
      IF NOT (
        ReadLong(  "EDF version", EFH.Version, edfVersionNum) AND
				TestHeader("EDF version", edfVersionNum = 0L) AND
        ReadLong(  "Num Records", EFH.numDataCycles, numDataCycles) AND
				TestHeader("Num Records", (numDataCycles >= -1L))
        )
      THEN
        RETURN FALSE;
      END; (* if *)

      IF NOT (
        ReadCardShort("Num Signals", EFH.NumSignals, numEDFChans) AND
				TestHeader("Num Signals", (numEDFChans > 0) AND (numEDFChans <= MaxEDFChanNum))
					(* important to validate numEDFChans to avoid buffer overruns reading channel headers *)
        )
      THEN
        RETURN FALSE;
      END; (* if *)

      IF NOT (
        ReadLong(  "Header Size", EFH.HeaderSize, fileHeaderSizeLong) AND
				TestHeader("HeaderSize", fileHeaderSizeLong >=
					FixedHeaderLength  + VAL(LONGINT,numEDFChans) * HeaderLengthPerSignal)
        )
      THEN
        RETURN FALSE;
      END; (* if *)

      IF NOT (
        ReadReal(  "Rec Duration", EFH.cycleDuration, cycleDuration) AND
				TestHeader("Rec Duration",
					(* was: ABS(FLOAT(TRUNC(1.0/cycleDuration+0.5))-cycleDuration) < 1.0E-5) *)
					ABS(FLOAT(TRUNC(cycleDuration+0.5))-cycleDuration) < 1.0E-5)
        )
      THEN
        RETURN FALSE;
      END; (* if *)
    END; (* with *)
    RETURN TRUE;
  END ValidateFileHeader;


  PROCEDURE ValidateEachEDFChannel() : BOOLEAN;
    VAR
      edfChanNum : CARDINAL;
      sampsPerCycleTotal : CARDINAL;

		PROCEDURE ReadLabels() : BOOLEAN;
			VAR
				edfLabels : ARRAY [1..MaxEDFChanNum] OF EDFLabel;
			  chan : CARDINAL;
		BEGIN
			IF NOT ReadFile(digFileHandle, edfLabels, numEDFChans * SIZE(EDFLabel)) THEN
				RETURN FALSE;
			END;
			FOR chan := 1 TO numEDFChans  DO
				WITH edfChanInfoPtr^[chan] DO
					M2Strings.Assign( edfLabels[chan], ECI.label);
					Normalize(ECI.label);
				END; (* with *)
			END; (* for *)
			RETURN TRUE;
		END ReadLabels;


		PROCEDURE ReadAllNumbers() : BOOLEAN;
			VAR
				edfNumbers : ARRAY [1..MaxEDFChanNum] OF NumString;
				chan : CARDINAL;
				maxAbs : REAL;

			PROCEDURE ReadNumbers() : BOOLEAN;
			BEGIN
				RETURN ReadFile(digFileHandle, edfNumbers, numEDFChans * SIZE(NumString));
			END ReadNumbers;

		BEGIN
			SkipHeaderArray(SkipAfterLabel);

			IF NOT ReadNumbers() THEN RETURN FALSE; END;
			FOR chan := 1 TO numEDFChans  DO
				IF NOT ReadReal("Phys Min", edfNumbers[chan], edfChanInfoPtr^[chan].ECI.physMin)
				THEN
					RETURN FALSE;
				END;
			END; (* for *)

			IF NOT ReadNumbers() THEN RETURN FALSE; END;
			FOR chan := 1 TO numEDFChans  DO
				IF NOT ReadReal("Phys Max", edfNumbers[chan], edfChanInfoPtr^[chan].ECI.physMax)
				THEN
					RETURN FALSE;
				END;
			END; (* for *)

			IF NOT ReadNumbers() THEN RETURN FALSE; END;
			FOR chan := 1 TO numEDFChans  DO
				IF NOT ReadInt("Dig Min", edfNumbers[chan], edfChanInfoPtr^[chan].ECI.digMin)
				THEN
					RETURN FALSE;
				END;
			END; (* for *)

			IF NOT ReadNumbers() THEN RETURN FALSE; END;
			FOR chan := 1 TO numEDFChans  DO
				IF NOT ReadInt("Dig Max", edfNumbers[chan], edfChanInfoPtr^[chan].ECI.digMax)
				THEN
					RETURN FALSE;
				END;
			END; (* for *)

			SkipHeaderArray(SkipAfterMinMax);

			IF NOT ReadNumbers() THEN RETURN FALSE; END;
			FOR chan := 1 TO numEDFChans  DO
				IF NOT ReadCard("NSamples", edfNumbers[chan], edfChanInfoPtr^[chan].ECI.sampsPerCycle)
				THEN
					RETURN FALSE;
				END;
			END; (* for *)

			(* Now validate all these numbers. *)
			FOR chan := 1 TO numEDFChans  DO
				WITH edfChanInfoPtr^[chan] DO (* ECI *)
					maxAbs := Numbers2.MaxReal( ABS(ECI.physMin), ABS(ECI.physMax) );
					IF NOT TestHeader("Phys Max/Min",
						(maxAbs > 0.0) AND (ABS(ECI.physMax - ECI.physMin)/maxAbs >= 1.0E-2))
							(**** This limit is a bit arbitrary.  *)
					THEN
						RETURN FALSE;
					END; (* if *)

					(**** Currently supporting only 16-bit signed samples ****)
					(*** This should be enhanced to support arbitrary variants. *)

					ECI.freq := TRUNC(FLOAT(ECI.sampsPerCycle)/cycleDuration + 0.5);
					IF NOT
						( TestHeader("Digital Max/Min", (ECI.digMin # ECI.digMax)) AND
							TestHeader("Sample count",
								(ECI.sampsPerCycle > 0) AND
								(ECI.sampsPerCycle <= MaxEDFSampleCount)
							)
						 )
				  THEN
						RETURN FALSE;
					END; (* if *)
				END; (* with *)
			END; (* for *)
			RETURN TRUE;
		END ReadAllNumbers;

  BEGIN
		IF NOT (ReadLabels() AND ReadAllNumbers()) THEN
			RETURN FALSE;
		END;
		sampsPerCycleTotal := 0;
    FOR edfChanNum := 1 TO numEDFChans DO
			WITH edfChanInfoPtr^[edfChanNum] DO (* ECI *)
				ECI.posOfChanInCycle := sampsPerCycleTotal * BytesPerSample;
				IF NOT TestHeader("Data records too large",
							ECI.sampsPerCycle < MaxEDFSampleCount - sampsPerCycleTotal)
				THEN
      	  RETURN FALSE;
      	END;
      	INC(sampsPerCycleTotal, ECI.sampsPerCycle);
			END; (* with *)
    END; (* for *)
		bytesPerCycle := sampsPerCycleTotal * BytesPerSample;

  	cyclesInFile :=
  		  ( FileIO.FileLength( digFileHandle) - fileHeaderSizeLong ) DIV
  		  VAL(LONGINT, bytesPerCycle);
  	IF cyclesInFile > numDataCycles THEN
  		cyclesInFile := numDataCycles;   (* don't analyze undefined tail if any *)
  	END;

    RETURN TRUE;
  END ValidateEachEDFChannel;


  PROCEDURE SetupErr( str1, str2 : ARRAY OF CHAR);
  BEGIN
    PassError.MessageBox4(
    "PASS PLUS setup channel table is incorrect for EDF file: ", fileName,
    str1, str2);
  END SetupErr;

	PROCEDURE CheckDateTime() : BOOLEAN;
		(* Ensure that Pass Plus group Sleep Date/time matches the EDF file value. *)
		VAR
			EDFDateTime : DTConfig.DateTimeType;

		PROCEDURE NormalizeDateTime( VAR dateTime : DTConfig.DateTimeType );
		BEGIN (* procedure NormalizeDateTime *)
			dateTime[2] := "-";
			dateTime[5] := "-";
			dateTime[8] := " ";
			dateTime[11] := ":";
			dateTime[14] := ":";
		END NormalizeDateTime;

	BEGIN
		WITH fileHeader DO (* shortcut EFH *)
			StrEdit2.Concat4( EFH.StartDate, " ", EFH.StartTime, "", EDFDateTime);
			EDFDateTime[6] := EFH.StartDate[0];
			EDFDateTime[7] := EFH.StartDate[1];
			EDFDateTime[0] := EFH.StartDate[6];
			EDFDateTime[1] := EFH.StartDate[7];
		END; (* with *)
		NormalizeDateTime(EDFDateTime);
		NormalizeDateTime(DTConfig.COI.SleepDateTime);

		IF NOT PosUtils.Equal(EDFDateTime, DTConfig.COI.SleepDateTime) THEN
			SetupErr(
				". The setup Sleep date & time do not match the EDF file value = (YY-MM-DD HH:MM:SS)  ",
				EDFDateTime);
			RETURN FALSE;
		END;
		RETURN TRUE;
	END CheckDateTime;

  PROCEDURE CheckEachPassChannel() : BOOLEAN;
		CONST
			StringOfElectrodeNamesSize =
				2*MaxElectrodeNameSize*(ORD(MAX(PassTypes.ChannelRange))+1);
    VAR
      passChan, passChanSeq    : PassTypes.ChannelRange;
      pathError  : BOOLEAN;
      sampError  : BOOLEAN;
      electrodeErr : BOOLEAN;
      rangeError : BOOLEAN;
      electrodeStr : ARRAY [0..StringOfElectrodeNamesSize] OF CHAR;
                     (* list of electrode names not found. *)
		TYPE
		  ChannelPosRange   = [0..MaxEDFChanNum-1];


    PROCEDURE CheckChannelNumber( str : ARRAY OF CHAR; VAR montChan : ChannelPosRange
       ) : BOOLEAN;
      (* User may specify a foreign channel by its position in the list of
       recorded channels, beginning with "#1" *)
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
         (numVal <= numEDFChans)
      THEN
        montChan := numVal - ChanCountingBase;
        RETURN TRUE;
      END;
      RETURN FALSE;
    END CheckChannelNumber;


    PROCEDURE LookupElectrode( str : ARRAY OF CHAR;
                               VAR montChan : ChannelPosRange;
															 VAR chanPos, freq : CARDINAL
                                   );
      (* if input error, sets electrodeErr, modifies electrodeStr for msg. *)

    BEGIN
      Normalize( str);
      IF CheckChannelNumber( str, montChan) THEN
        RETURN;
      END;
      montChan := 1;
      WHILE montChan <= numEDFChans DO
         WITH edfChanInfoPtr^[montChan] DO (* shortcut ECI *)
          IF PosUtils.Equal(ECI.label, str) THEN
						chanPos := ECI.posOfChanInCycle;
						freq := ECI.freq;
            RETURN;
          END;
         END; (* with *)
         INC(montChan);
      END; (* while *)
      (* record that an invalid electrode was specified.  *)
      montChan     := 0;   (* avoid range error for caller. *)
			chanPos := 0;
      electrodeErr := TRUE;
      IF PosUtils.IsBlank( str) THEN
        StrEdit.Append( electrodeStr, " (blank)");
      ELSE
        StrEdit.Append( electrodeStr, " ");
        StrEdit.Append( electrodeStr, str);
      END;
    END LookupElectrode;


    PROCEDURE CheckSensitivityAndRange() : BOOLEAN;
      (* returns false only if EEG file is corrupt.
         Sets rangeError if calib scale is invalid.
       *)
			CONST
				FullScaleDivisor = 16; (* To scale full 16-bit EDF to 12-bit Pass Plus samples *)
				DefaultForeignScaleDivisor = 4;
      VAR
        CTI        : DTChannels.ChannelTempInfoType;
        chanParm   : RunTimeParmsForChan;
				srcChan, refChan : CARDINAL;
				srcFreq, refFreq : CARDINAL;
				refPos : CARDINAL;
				saveCTI : BOOLEAN;
    BEGIN
      DTChannels.GetChanTemp( passChan, CTI);

      IF CTI.calibScaleOriginal = 0.0 THEN
        CTI.calibScaleOriginal := CTI.calibrateScale; (* indicates that this filter has run *)
      END;

      chanParm.divisor := CTI.foreignScaleDivisor;
			IF chanParm.divisor = 0 THEN
				chanParm.divisor := DefaultForeignScaleDivisor;
			ELSIF chanParm.divisor > FullScaleDivisor THEN
				chanParm.divisor := FullScaleDivisor; (**** Better to give error msg? *)
			END;
      LookupElectrode( CTI.source, srcChan, chanParm.srcPos, srcFreq);

			WITH edfChanInfoPtr^[srcChan] DO (* shorthand ECI *)
				chanParm.samplesPerCycle := ECI.sampsPerCycle;
        IF CTI.calibScaleOriginal = 1.0 THEN
          (* use calibration from EDF file rather than from Pass Plus table *)
					(* Recall that a 12-bit Pass Plus sample value (signed, after
						zero-shifting) is converted to physical units by multiplying it by
						calibrateScale/4095.

						So (considering only scaling units, not translation) we have:
							physical/calibrateScale = sample12 / PassPlusFullRange
							and physical/EDF_Physical_Range = sample16 / EDF_DigitalRange
							and sample12 = sample16 / chanParm.divisor

						Combining these 3 equations and simplifying:
						calibrateScale = physical * PassPlusFullRange / sample12
							 = physical * PassPlusFullRange * chanParm.divisor / sample16
							 = physical/sample16 * PassPlusFullRange * chanParm.divisor
							 = EDF_PhysicalRange / EDF_Digital_Range *
								 * PassPlusDigitalRange * chanParm.divisor

						Note this is very close to, but not exactly the same as the naive
						view that to get the 12-bit calibration range one just divides
						the 16-bit calibration range by the appropriate integer divisor.
						The difference stems from the fact that the 16-bit physical range
						is not an integral multiple of the 12-bit physical range, because
						the extra bits make it proportionately slightly wider.

						**** Also note: Calibration scale at present is always positive,
						*** which cannot handle cases where digmin-digmax and physmin-physmax
						*** are of opposite polarities. But I think this will only affect
						*** export and analysis of DC signals.
				 *)
					CTI.calibrateScale :=
						ABS( ECI.physMax - ECI.physMin)
						/ ABS(FLOAT(ECI.digMax) - FLOAT(ECI.digMin))
						* FLOAT(chanParm.divisor)
						* FLOAT(PassTypes.MaxRawSample - PassTypes.MinRawSample);
					saveCTI := TRUE;
				END; (* if *)
				IF CTI.calibOffset = 1.0 THEN
					WITH ECI DO
						(* physical interpretation of digital zero. This will be correct
							 in all cases. *)
						CTI.calibOffset :=
							(FLOAT(digMax) * physMin - FLOAT(digMin) * physMax  ) /
							(FLOAT(digMax) - FLOAT(digMin))
					END; (* with *)
					saveCTI := TRUE;
				END; (* if *)

			END; (* with *)
			IF saveCTI THEN
        DTChannels.PutChanTemp( passChan, CTI);
			END;

		  chanParm.samplesPerBufLong :=
				VAL(LONGINT, chanParm.samplesPerCycle * cyclesPerBuf);
  		chanParm.samplesInFile :=
					VAL(LONGINT,chanParm.samplesPerCycle) * cyclesInFile;


      chanParm.bipolar := NOT PosUtils.IsBlank(CTI.ref);
      IF chanParm.bipolar THEN
        LookupElectrode( CTI.ref, refChan, refPos, refFreq);
				(*$R-*)
				  chanParm.refPosIncrement := refPos - chanParm.srcPos;
				(*$R=*)
				(* ***** Need to check that ref calibration matches src *** *)
			ELSE
				refFreq := srcFreq;
				chanParm.refPosIncrement := 0;
      END; (* if  bipolar *)
      WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
        IF (OCH.sampleFreq # srcFreq) OR (srcFreq # refFreq) THEN
          sampError := TRUE;
        END;
        IF NOT OCH.saveDigData THEN
          pathError := TRUE;
        END;
      END;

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

  BEGIN (* procedure CheckEachPassChannel *)
  	cyclesPerBuf := DTConfig.COI.DigFileBufSize DIV bytesPerCycle;
  	IF cyclesPerBuf = 0 THEN
  	  INC(cyclesPerBuf);
  	END;
  	cyclesPerBufLong := VAL(LONGINT, cyclesPerBuf);
  	bufBytes := cyclesPerBuf * bytesPerCycle;
  	bufBytesLong := VAL(LONGINT, bufBytes);

    sampError  := FALSE;
    pathError  := FALSE;
    electrodeErr := FALSE;
    rangeError   := FALSE;
    electrodeStr := "";

    FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
      passChan := DTChannels.CHI.ChanNums[passChanSeq];

      IF NOT CheckSensitivityAndRange() THEN
				(* This first matches the Pass channel with EDF channel(s) *)
        RETURN FALSE; (* corrupted foreign file *)
      END;
    END; (* for passChanSeq *)

    IF sampError THEN
			(**** Should itemize the non-matching channels *)
      SetupErr(
			". The EDF sampling frequencies do not match those in the PASS channels",
      "");
    END;
    IF pathError THEN
      SetupErr(
				". You must include a digitization file path for each channel",
               "");
    END;
    IF electrodeErr THEN
      SetupErr(
        ". The recording does not contain the following electrode(s) you requested: ",
        electrodeStr);
    END;
    IF rangeError THEN
      SetupErr( "Error in calibration range value",
      ""
			);
    END;
    RETURN CheckDateTime() AND NOT (sampError OR pathError OR electrodeErr OR rangeError);
  END CheckEachPassChannel;

BEGIN
  VStorage.DosAlloc( edfChanInfoPtr, SIZE( edfChanInfoPtr^ ));
	retval :=
    ValidateFileHeader() AND
    ValidateEachEDFChannel() AND
    CheckEachPassChannel();
  VStorage.DosDealloc( edfChanInfoPtr, SIZE( edfChanInfoPtr^ ));
	RETURN retval;
END ProcessHeaders;



PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files, and initializes one buffer per dig channel. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)
  VAR
    CTI : DTChannels.ChannelTempInfoType;
BEGIN
  DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
  M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);

  OvlTermProc.Install( CloseDigFile);
  IF NOT OpenFile( digFileHandle) THEN
    RETURN FALSE;
  END;

  IF NOT ProcessHeaders() THEN
    RETURN FALSE;
  END;

  OvlTermProc.AllocateAuto( readBuf1, bufBytes, "dig read buffer 1");
  OvlTermProc.AllocateAuto( readBuf2, bufBytes, "dig read buffer 2");
  posInBuf1 := -1L;
  posInBuf2 := -1L;
  buf1      := FALSE;

  RETURN TRUE;
END InitDigFiles;


PROCEDURE CloseDigFile;
  (* Close digitization files. Also done automatically on overlay termination *)
  VAR
    fileError : StringIO.ErrorMessage;
BEGIN
  IF digFileHandle # 0 THEN
    fileError := FileIO.CloseHandle( digFileHandle);
    digFileHandle := 0;
  END;
END CloseDigFile;



PROCEDURE NSamplesInFile( chan : PassTypes.ChannelRange)
                    : PassTypes.SampleCount;
  (* Before reading a pre-existing dig files, tells you how big the file *)
  (* actually is. (Not required, but useful.) *)
BEGIN
  RETURN chanParms[chan].samplesInFile;
END NSamplesInFile;


PROCEDURE GetPos( posWantedInFile : LONGINT) : BOOLEAN;
  (* Get the required buffer; read it only if necessary. *)
  (* Local proc, called by ReadData. *)
  VAR
    erms     : StringIO.ErrorMessage;
BEGIN
  IF posInBuf1 = posWantedInFile THEN
    buf1 := TRUE;
    readBuf := readBuf1;
    RETURN TRUE;
  END;
  IF posInBuf2 = posWantedInFile THEN
    buf1 := FALSE;
    readBuf := readBuf2;
    RETURN TRUE;
  END;

  (* need to read it from disk. Read into least recently used buffer. *)
  buf1 := NOT buf1;
  IF buf1 THEN
    posInBuf1 := posWantedInFile;
    readBuf   := readBuf1;
  ELSE
    posInBuf2 := posWantedInFile;
    readBuf   := readBuf2;
  END;

  FileIO.SetFilePtr( digFileHandle, FileIO.FromStart, posWantedInFile);
  erms := FileIO.BlockRead(digFileHandle, readBuf, bufBytes);
  IF (erms # StringIO.NoError) AND (erms # StringIO.PartialRead) THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading EDF data file ", fileName, erms);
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

    Note: EDF samples are signed 16-bit integers centered at 0:
	  this proc returns an array of integer,
		but the range of sample values is 0 to 4095, centered at 2048.
  *)
  (* For convenience, we only consider the file to extend as far as its *)
  (* last full block. *)

	(* Fully tested under normal conditions, which each call is for a single
		 fifo buf, all of whose data is contained within one cycle.
		 **** Partially tested (by inserting INC(sampPos,99) at start of this proc)
		 *** for the more general case when there is no fixed relationship between
		 *** the desired data and the cycles or buffers in the foreign file.
 *)
  VAR
    fullCount : BOOLEAN;
    maxCount : LONGINT;
    countRemaining : CARDINAL;
    outIndex  : CARDINAL;
    posWantedInFile : LONGINT;
    i : CARDINAL;
    chanParm : RunTimeParmsForChan;
    sample1, sample2 : CARDINAL; (* actually integer samples *)
    result : INTEGER;
		readBufRef : ADDRESS;
		bufNum : LONGINT;
		samIndexInBuf : CARDINAL;
		cycleIndexInBuf : CARDINAL;
		samIndexInCycle : CARDINAL;
    cyclesToSkipInBuf: CARDINAL;
    countInThisCycle : CARDINAL;

BEGIN
  chanParm := chanParms[chan];
  maxCount := chanParm.samplesInFile - sampPos;  (* maximum possible given file size *)
  IF maxCount <= 0L THEN
    count := 0;
    RETURN FALSE;
  END; (* if maxCount *)
  fullCount := VAL(LONGINT, count) <= maxCount;
  IF NOT fullCount THEN
    count := VAL(CARDINAL, maxCount);
  END;
  countRemaining := count;
  outIndex := 0;

  REPEAT
		(* This loop will not actually be repeated, assuming that the number of PASS
			 fifobufs per second is a multiple of the number of EDF records (cycles)
			 per second, which is usually 1.
			 So it's ok that the following computations are not optimized for
			 repeated looping.
    *)
    (* sets readBuf to first source sample: *)
		(* samPos should really be named samIndex (its units are samples, not bytes) *)

		bufNum := sampPos DIV chanParm.samplesPerBufLong;
		samIndexInBuf := Numbers2.LongToCard(
											sampPos - bufNum * chanParm.samplesPerBufLong);
		cycleIndexInBuf := (samIndexInBuf DIV chanParm.samplesPerCycle);
		samIndexInCycle := (samIndexInBuf MOD chanParm.samplesPerCycle);
		countInThisCycle :=
			Numbers.Min( chanParm.samplesPerCycle - samIndexInCycle, countRemaining);

  	posWantedInFile := bufNum * bufBytesLong + fileHeaderSizeLong;
  	cyclesToSkipInBuf := VAL(CARDINAL, sampPos MOD cyclesPerBufLong);

    IF NOT GetPos(posWantedInFile) THEN
      count := 0;
      RETURN FALSE;
    END;
    INC(readBuf,
			  cycleIndexInBuf * bytesPerCycle +
        samIndexInCycle * BytesPerSample +
				chanParm.srcPos);

    sample2 := 0;
    (*$R-*)
    (*$T-*)
    (*$S-*)
		readBufRef := readBuf + chanParm.refPosIncrement;
    FOR i := 1 TO countInThisCycle DO
			sample1 := ORD(readBuf^);
			INC(readBuf,2);
      IF chanParm.bipolar THEN
        sample2 := ORD(readBufRef^);
				INC(readBufRef,2);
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
      IF INTEGER(sample1) >= INTEGER(sample2) THEN   (**** COERCION *)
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
      INC(outIndex);
    END; (* for i *)
    (*$R=*)
    (*$T=*)
    (*$S=*)
		INC(sampPos, countInThisCycle);
    DEC(countRemaining, countInThisCycle);
  UNTIL countRemaining = 0;
  RETURN fullCount;
END ReadData;


BEGIN  (* module ForIEDF1 *)
  digFileHandle := 0;
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForIEDF1. (* implementation module *)
(* CRC = 64708;108 08 05 21 51 00 *)
