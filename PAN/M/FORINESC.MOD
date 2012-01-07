IMPLEMENTATION MODULE ForINeSc;
(*
Copyright (c) Delta Software, 1997-2005. All rights reserved.
System:     PASS PLUS
Last Edit:  December 8, 2005
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Neuroscan .CNT file (tweaked Generic binary).

	Header specs from sethead.h provided by Ian Colrain, SRI, saved in
	Neuroscan-sethead.h.txt.

  After a header, the data file holds samples from many channels, each at the
	same sample rate, interleaved in ascending channel order (first sample for
	each channel, then second sample for each channel, etc).

  The samples are uncalibrated.

  Switches:
    /GBSCALE n factor between 1 and 16, used to scale samples to 12-bit range.
     Default is 16 (16-bit samples with no truncation). For 16-bit samples
     with truncation, specify 8,4,2, or 1. For 12-bit samples, specify 1.
		 Default 4 (16-bit samples with factor of 4 truncation, factor of 4 rounding)

  Since all channels are sampled at the same rate, each cycle just consists
  of one sample from each channel.

Revision History:
	March 4-11, 2005 - modelled loosely on GGam.
	December 8, 2005 - ignore field "fileType" (was checking that it = 1, but
		this was apparently spurious); instead check field "saveMode" = 3.
		(Add this new field between unused6a and 6b.)
*)
(*$A-*)

FROM SYSTEM IMPORT ADDRESS, SIZE, GETREG, SETREG, CODE, AX, BYTE, ADR;
IMPORT FileIO, M2Strings, StringIO, Numbers, VStorage, StrEdit, StrConv,
  PosUtils, LowLevel;
IMPORT FileModes, OsInterface;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;


TYPE
  ForeignSample = INTEGER;
  SamplePtr = POINTER TO ForeignSample;
  RunTimeParmsForChan =
    (* for a particular Pass Plus "channel" *)
    RECORD
      srcPos    : CARDINAL;   (* use what positions in data cycle? *)
    END;

CONST
  ForeignSampleSize = SIZE( ForeignSample);
  MaxNumNSChans = 64; (* Unknown. *)
  (* when matching PASS source electrode name to NS signal name, never
    require more than how many characters? (This must not be greater than
    the length of the field "source" in SIGNAL.DBF.) *)
  MaxRequiredSignalNameLength = 5;
TYPE
  REAL4 = LONGINT;
	(*$A-*) (* ensure header fields are not word-aligned *)
	NScanHeader =
		RECORD
			versionStr : ARRAY [0..7] OF CHAR; (* "Version "*)
			versionNumStr : ARRAY [0..3] OF CHAR;      (* "3.0\0" *)
			offsetToNextFile : LONGINT;				(* *** do not understand this field *)
			offsetToPrevFile : LONGINT;				(* = 0 *)
			fileType : BYTE;										(* = 1 (EEG) *)
				unused1 : ARRAY [1..204] OF BYTE;
			sessionDateStr : ARRAY [0..9] OF CHAR; (* dd/mm/yyyy apparently unvalidated *)
			sessionTimeStr : ARRAY [0..11] OF CHAR; (* hh:mm:ss \0\0\0\0 *)
				unused2 : ARRAY [1..123] OF BYTE;
			nActiveChans : CARDINAL;
				unused3 : CARDINAL;
			acquisitionDomain : BYTE;						(* = 0 (TIME, not freq) *)
				unused4 : BYTE;
			samplingRate : CARDINAL;						(* "D to A rate" in docs !!????? *)
			calibScaleFactor : REAL;						(* apparently = 1 *)
				unused5 : ARRAY [1..52] OF BYTE;
				externalAmpGain : REAL4;
				loPassFilterToggle, hiPassFilterToggle,notchFilterToggle : BYTE;
				unused6a : ARRAY [1..93] OF BYTE;
				saveMode : BYTE; (* = 3 (Continuous mode) *)
				unused6b : ARRAY [1..146] OF BYTE;
			nAdditionalFiles : LONGINT;
				unused7 : ARRAY [1..115] OF BYTE;
				minorRevisionNum : BYTE;
				unused8 : CARDINAL;
			dataCompression : BYTE;							(* zero *)
				unused9 : ARRAY [1..56] OF BYTE;
				nSamplesInContinuousFile : LONGINT; (* apparently unused !!??? *)
				filterFlag : BYTE;
				loFreqCutoff : REAL4;
				loFreqNPoles : CARDINAL;
				hiFreqCutoff : REAL4;
				hiFreqNPoles : CARDINAL;
				filterType : BYTE;          (* Bandpass=0 Notch=1 Highpass=2 Lowpass=3 *)
				filterDomain : BYTE; 			(* freq=0, time=1 *)
				unused10 : ARRAY [1..3] OF BYTE;
			positionOfEventTableInFile : LONGINT; (* *** effective file length *)
				unused11 : ARRAY [1..10] OF BYTE;
		END; (* NScanHeader *)

	NScanChanHeader =
	(* *** Note, LT M2 apparently can't align an array of odd-sized records *)
		(* uV per AD units = channelSensitivity * channelCalibCoefficient / 204.8	*)
		RECORD
			electrodeLabel : ARRAY [0..9] OF CHAR; (* in practice usually 2-4 chars *)
			refElectrodeNum : BYTE;                (* apparently = 255 *)
				unused1 : LONGINT;
				nObservationsPerElectrode : CARDINAL;  (* ignore *)
				unused2 : ARRAY [1..30] OF BYTE;
			baselineOffsetInADUnits : INTEGER;
						(* This baseline offset value, if used, would be subtracted from
							 the raw sample before any scaling was done. Or it could
							 be inverted and used to set CTI.calibOffset, which is
							 the uV value of the zero sample.
						*)
				unused3 : ARRAY [1..10] OF BYTE;
			channelSensitivity : REAL4;							 (* see comment *)
				ampGain, hiPassValue, loPassValue, displayPage, windowDisplaySize,
				impedenceTest,
				physicalChannelUsed,
				rectify : BYTE;
			channelCalibCoefficient : REAL4;         (* see comment *)
		END; (* NScanChanHeader *)

	(*$A=*)

CONST  (* check that header size is as expected. *)
	assert1 = 1 DIV ORD(SIZE(NScanHeader)=900);
	assert2 = 1 DIV ORD(SIZE(NScanChanHeader)=75);

TYPE
  NScanElectrodeName = ARRAY [0..MaxRequiredSignalNameLength] OF CHAR;

VAR
  fileName: PassTypes.LongFileName;
  fileHandle : CARDINAL;
	fileLength : LONGINT;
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
  chanParms  : ARRAY PassTypes.ChannelRange OF RunTimeParmsForChan;


PROCEDURE ConvertSingleToDouble( in : REAL4 ) : REAL;
  (* Because Logitech M2 has no single type, we use a longint to stand in
      for it.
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


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)

  VAR
    temp : CARDINAL;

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
      PassError.ShowDosError( "Cannot open Neuroscan digitized data file ",
                              fileName, fileError);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END OpenDigFile;

	PROCEDURE ReadDigFile( addr : ADDRESS; count : CARDINAL) : BOOLEAN;
  	(* LOCAL proc. *)
  	VAR
    	erms : StringIO.ErrorMessage;
	BEGIN
  	erms := FileIO.BlockRead(fileHandle, addr, count); (* moves file ptr too *)
  	IF erms # StringIO.NoError THEN
    	PassError.Beep;
    	PassError.LogNextMessage;
    	PassError.ShowDosError( "Error reading Neuroscan data file ", fileName, erms);
    	RETURN FALSE;
  	END;
  	RETURN TRUE;
	END ReadDigFile;

  PROCEDURE ReadAndValidateHeader() : BOOLEAN;
    VAR
      sampleFreq  : CARDINAL;    (* same for all channels. *)
      NScanChanNames : ARRAY [0..MaxNumNSChans-1] OF NScanElectrodeName;


    PROCEDURE AssignElectrodeName( inStr : ARRAY OF CHAR; VAR outStr : ARRAY OF CHAR );
    BEGIN
      StrEdit.CrunchBlanks(inStr);
			StrEdit.CAPstr(inStr);
      M2Strings.Assign( inStr, outStr);
      (* ensure that the string is no longer than the max required *)
      outStr[ MaxRequiredSignalNameLength] := 0C;
      (* ensure that the previous step did not leave a trailing blank: *)
      StrEdit.CrunchBlanks(outStr);
    END AssignElectrodeName;


    PROCEDURE HeadErr( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.MessageBox4(
							"Corrupted header or unsupported version of Neuroscan in file ",
							fileName, ". Please report error code = ", str);
      RETURN FALSE;
    END HeadErr;


		PROCEDURE ReadAndValidateGeneralHeader() : BOOLEAN;
			VAR
				PNSH : POINTER TO NScanHeader;
				result : BOOLEAN;
			PROCEDURE HeaderSub() : BOOLEAN;
			BEGIN
				IF NOT ReadDigFile(PNSH, SIZE(PNSH^)) THEN
					RETURN FALSE;
				END;
				WITH PNSH^ DO
					IF NOT PosUtils.EqualVal(versionStr, "Version ")
						 OR (versionNumStr[0] <> "3")
					THEN
						RETURN HeadErr("VER3");
					END;
					IF offsetToPrevFile <> 0L THEN
						RETURN HeadErr("OFP0");
					END;
					IF ORD(saveMode) <> 3 THEN
						RETURN HeadErr("FSM3");
					END;
					IF (nActiveChans = 0) OR (nActiveChans > MaxNumNSChans) THEN
						RETURN HeadErr("NACX");
					END;
					nDigChans := nActiveChans;
					IF ORD(acquisitionDomain) <> 0 THEN
						RETURN HeadErr("AQD0");
					END;
					sampleFreq := samplingRate;
					IF calibScaleFactor <> 1.0 THEN
						RETURN HeadErr("CAL1");
					END;
					IF nAdditionalFiles <> 0L THEN
						RETURN HeadErr("NAF0");
					END;
					IF ORD(dataCompression) <> 0 THEN
						RETURN HeadErr("DAC0");
					END;
					IF positionOfEventTableInFile < fileLength THEN
						fileLength := positionOfEventTableInFile;
					END;
				END; (* with *)
				RETURN TRUE;
			END HeaderSub;
		BEGIN (* procedure ReadAndValidateGeneralHeader *)
    	VStorage.DosAlloc( PNSH, SIZE(PNSH^));
			result := HeaderSub();
    	VStorage.DosDealloc( PNSH, SIZE(PNSH^));
			RETURN result;
		END ReadAndValidateGeneralHeader;


    PROCEDURE CheckEachChannel() : BOOLEAN;
			(* Validate the NScan channel headers vs the PP channel table.

       There are two possible approaches to channel assignment. One,
       which is used in ForiBin1.MOD (generic binary), and which I used
       in the first version of ForIGGAM.MOD, is that Pass
       channel numbers must match the foreign channel numbers. This approach had
			 the disadvantage that we can't access Neuroscan channels past 31 (the 32nd
       position). Also it was hard for users to discover the foreign channel numbers.

       The way around this, which is used in ForiEEGS.MOD, Fori2500,
			 ForIGGAM, and here,
			 is to remove the association of channel numbers. Instead, the channel's
       identity is deduced from the source electrode string. (In ForIEEGS and
       Fori2500, We also permit two foreign channels to be subtracted, allowing
       differential display & analysis, but we don't do that here at present.)
			 *)
      VAR
				pChannelHeaders : ADDRESS;
				pChannelHeader :
  				RECORD
  				    CASE : CARDINAL OF
  				        1 : PNSCH : POINTER TO NScanChanHeader;
  				      | 2 : adr : ADDRESS;
  				    END ;
  				  END ;

        NScanChan : CARDINAL;
				chanHeaderSize : CARDINAL;
        passChan, passChanSeq    : PassTypes.ChannelRange;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        electrodeErr : BOOLEAN;
        electrodeStr :
          ARRAY [0..2*SIZE(DTChannels.ElectrodeName)*PassTypes.MaxNumChans] OF CHAR;

      PROCEDURE SetupErr( str1, str2 : ARRAY OF CHAR);
      BEGIN
        PassError.MessageBox3(
        "PASS PLUS setup channel table is incorrect for Neuroscan file: ",
        str1, str2);
      END SetupErr;


      PROCEDURE FindElectrodeName( passChanNum : CARDINAL);
        (* Take the Pass source electrode name, and look for it in the Neuroscan
          file. If not found, sets electrodeErr and appends info to electrodeStr. *)
				CONST
					ChanStrWidth = 2;
				VAR
          CTI       : DTChannels.ChannelTempInfoType;
          numStr    : ARRAY [0..ChanStrWidth] OF CHAR;
          NScanChan : CARDINAL;
          passName  : NScanElectrodeName;
      BEGIN
        DTChannels.GetChanTemp( passChanNum, CTI);
        StrEdit.CAPstr( CTI.source);
        AssignElectrodeName(CTI.source, passName);
        FOR NScanChan := 0 TO nDigChans-1 DO
					pChannelHeader.adr := pChannelHeaders + SIZE(NScanChanHeader) * NScanChan;
					WITH pChannelHeader DO
						(* normalize channel label - inefficient to repeat this each time. *)
      		  AssignElectrodeName(PNSCH^.electrodeLabel, PNSCH^.electrodeLabel);
          	IF PosUtils.Equal(passName, PNSCH^.electrodeLabel) THEN
          	  chanParms[passChanNum].srcPos := NScanChan;
        			CTI.calibrateScale :=
								ConvertSingleToDouble(PNSCH^.channelSensitivity)
								* ConvertSingleToDouble(PNSCH^.channelCalibCoefficient)
								/ 204.8
								* FLOAT( PassTypes.MaxRawSample - PassTypes.MinRawSample)
								* FLOAT(scaleGlobal);
							(* Also see comment for baseLineOffsetInADUnits, not now used. *)
        			DTChannels.PutChanTemp( passChanNum, CTI);
          	  RETURN;
						END; (* if *)
          END; (* with *)
        END; (* for *)
        (* Not found; record the error for later reporting. *)
        electrodeErr := TRUE;
        StrConv.CardinalToStr(passChanNum, 1, numStr);
				StrEdit.Append( electrodeStr, numStr);
        StrEdit.Append( electrodeStr, "(");
        StrEdit.Append( electrodeStr, passName);
        StrEdit.Append( electrodeStr, ") ");
      END FindElectrodeName;

    BEGIN (* procedure CheckEachChannel *)
	(* *** Note, LT M2 apparently can't align an array of odd-sized records *)
			chanHeaderSize := nDigChans * SIZE(NScanChanHeader);
    	VStorage.DosAlloc( pChannelHeaders, chanHeaderSize);
			fileHeaderSizeLong := VAL(LONGINT,SIZE(NScanHeader) + chanHeaderSize);
			IF NOT ReadDigFile( pChannelHeaders, chanHeaderSize) THEN
    		VStorage.DosDealloc( pChannelHeaders, chanHeaderSize);
				RETURN FALSE;
			END;

      sampError  := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      electrodeStr := "";

      FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        passChan := DTChannels.CHI.ChanNums[passChanSeq];
        FindElectrodeName( passChan);

        WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
          IF OCH.sampleFreq # sampleFreq THEN
            sampError := TRUE;
          END;
          IF NOT OCH.saveDigData THEN
            pathError := TRUE;
          END;
        END;
      END; (* for passChanSeq *)
    	VStorage.DosDealloc( pChannelHeaders, chanHeaderSize);

      IF sampError THEN
        SetupErr("The sampling rate specified for each channel in the setup table ",
				"must correspond to the rate in the Neuroscan data file");
      END;
      IF pathError THEN
        SetupErr("You must include a digitization file path for each channel",
                 "");
      END;
      IF electrodeErr THEN
        SetupErr(
          "Source electrode names not found in the Neuroscan data file. Channels ",
          electrodeStr);
      END;
      RETURN NOT (sampError OR pathError OR electrodeErr);
    END CheckEachChannel;


  BEGIN (* procedure ReadAndValidateHeader *)
    fileLength := FileIO.FileLength( fileHandle);
		RETURN
			ReadAndValidateGeneralHeader() AND
    	CheckEachChannel();
  END ReadAndValidateHeader;


BEGIN (* procedure InitDigFiles *)
  bigEndianGlobal := FALSE;   (* was /GBBIGEND *)
  scaleGlobal := 4;        (* default for /GBSCALE *)
  IF OsInterface.CheckCommandLineNum("/GBSCALE", temp) THEN
    IF (temp >= 1) AND (temp <= 16) THEN
      scaleGlobal := temp;
    ELSE
      PassError.MessageBox1(
        "/GBSCALE switch must be followed by a number between 1 and 16");
      RETURN FALSE;
    END; (* if *)
  END; (* if *)

  temp := 0;  (* was /GBZERO *)
  (*$R-*)
  zeroAdjustGlobal := 2048 * scaleGlobal - temp;
  (*$R=*)

  IF NOT ( OpenDigFile() AND
  				 ReadAndValidateHeader() )
  THEN
    RETURN FALSE;
  END;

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

  cyclesInFile := ( fileLength - fileHeaderSizeLong ) DIV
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
    PassError.ShowDosError( "Error reading Neuroscan data file ", fileName, erms);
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

	(* not actually used in Neuroscan, but kept for GB consistency *)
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
                  cyclesToSkipInBuf * bytesPerCycle +
                  chanParms[chan].srcPos * ForeignSampleSize);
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
				(* not actually used in Neuroscan, but kept for GB consistency *)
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

BEGIN  (* module  *)
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForINeSc. (* implementation module *)
(* CRC = 09491;105 12 08 20 30 10 *)