IMPLEMENTATION MODULE ForIGGam;
(*
Copyright (c) Delta Software, 1997-2001. All rights reserved.
System:     PASS PLUS
Last Edit:  March 9, 2001 7:59AM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - Grass Gamma file (tweaked Generic binary).

  The data file holds samples from many channels, each at the same sample
  rate, interleaved in ascending channel order (first sample for each channel,
  then second sample for each channel, etc).

  The samples are uncalibrated.

  Switches:
    /GBSCALE n factor between 1 and 16, used to scale samples to 12-bit range.
     Default is 16 (16-bit samples with no truncation). For 16-bit samples
     with truncation, specify 8,4,2, or 1. For 12-bit samples, specify 1.
        ***** default changed to 1
  /GGID xxxxxx or
  /GGID "xxxx xxxx xxx"
  Check that the xxx.. string is present in the patient info section of the
    file header.

  Since all channels are sampled at the same rate, each cycle just consists
  of one sample from each channel.

Revision History:
  April 22 - May 27, 1997 - new as TEAC (from EEGSYS)
  May 27-28, 1997 - renamed to Bin1 and made generic.
  April 6-April 20, 2000 - new GGam for partial support of Grass Gamma var header
  May 26-28, 2000 - replace OpenWithMode call with OpenWithModeLFN
    for Long File Name support.
    Add subproc CheckIDString to support /GGID xxxxx switch.
    Makes channel identification by signal name, not by channel number
  March 9, 2001 - fix bug in subproc AssignElectrodeName - could leave a
    trailing blank on the electrode name, that was originally imbedded in
    a long Grass electrode name.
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
  MaxNumGrassChans = 64; (* Unknown. may only be 36. *)
  (* when matching PASS source electrode name to Grass signal name, never
    require more than how many characters? (This must not be greater than
    the length of the field "source" in SIGNAL.DBF.) *)
  MaxRequiredSignalNameLength = 5;
TYPE
  GrassElectrodeName = ARRAY [0..MaxRequiredSignalNameLength] OF CHAR;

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


PROCEDURE ConvertSingleToDouble( in : LONGINT ) : REAL;
  (* Because Logitech M2 has no single type, we use a longint to stand in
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
      PassError.ShowDosError( "Cannot open Grass digitized data file ",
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
    	PassError.ShowDosError( "Error reading Grass data file ", fileName, erms);
    	RETURN FALSE;
  	END;
  	RETURN TRUE;
	END ReadDigFile;


	PROCEDURE ReadNum4(VAR num4 : LONGINT ) : BOOLEAN;
  	VAR
    	bigEndNum, litEndNum : ARRAY [0..3] OF BYTE;
	BEGIN
		IF NOT ReadDigFile( ADR(bigEndNum), SIZE(bigEndNum)) THEN
			RETURN FALSE;
		END;
  	litEndNum[0] := bigEndNum[3];
  	litEndNum[1] := bigEndNum[2];
  	litEndNum[2] := bigEndNum[1];
  	litEndNum[3] := bigEndNum[0];
  	num4 := LONGINT(litEndNum);
  	RETURN TRUE;
	END ReadNum4;


  PROCEDURE ReadAndValidateHeader() : BOOLEAN;
    VAR
      sampleFreq  : CARDINAL;    (* same for all channels. *)
      GrassChanNames : ARRAY [0..MaxNumGrassChans-1] OF GrassElectrodeName;

    PROCEDURE AssignElectrodeName( VAR inStr : ARRAY OF CHAR; VAR outStr : GrassElectrodeName );
    BEGIN
      StrEdit.CrunchBlanks(inStr);
      M2Strings.Assign( inStr, outStr);
      (* ensure that the string is no longer than the max required *)
      outStr[ MaxRequiredSignalNameLength] := 0C;
      (* ensure that the previous step did not leave a trailing blank: *)
      StrEdit.CrunchBlanks(outStr);
    END AssignElectrodeName;


    PROCEDURE HeadErr( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.MessageBox4(
							"Corrupted header or unsupported version of Grass Gamma in file ",
							fileName, ": invalid ", str);
      RETURN FALSE;
    END HeadErr;

  	PROCEDURE ReadHeaderSize() : BOOLEAN;
  	BEGIN
			IF NOT ReadNum4( fileHeaderSizeLong) THEN (* includes err msg *)
				RETURN FALSE;
			ELSE
				INC(fileHeaderSizeLong, 4);
				IF fileHeaderSizeLong > fileLength THEN
    			RETURN HeadErr("header size");
				END;
			END;
			RETURN TRUE;
  	END ReadHeaderSize;

		PROCEDURE GetSampleFreq() : BOOLEAN;
			VAR
				tempSingle : LONGINT;
		BEGIN
			IF NOT ReadNum4( tempSingle) THEN
				RETURN FALSE;
			END;
			sampleFreq := TRUNC(ConvertSingleToDouble(tempSingle) + 0.5);
			RETURN TRUE;
		END GetSampleFreq;

		PROCEDURE CheckIDString() : BOOLEAN;
      (* NOT case-sensitive. *)
			CONST
				MaxIDSize = 200; (* arbitrary *)
			VAR
				remaining : LONGINT;
        targetSize, sourceSize : CARDINAL;
        i,j : CARDINAL;
        IDtarget, IDsource : ARRAY [0..MaxIDSize] OF CHAR;
		BEGIN
      IF NOT OsInterface.CheckCommandLineString("/GGID", IDtarget) OR
         PosUtils.IsBlank(IDtarget)
      THEN
        RETURN TRUE; (* ID validation not requested. *)
      END;
			remaining := fileHeaderSizeLong - FileIO.GetFilePtr(fileHandle);
			IF (remaining <= 0L) THEN
        RETURN HeadErr("missing header ID");
			END;
			IF (remaining < VAL(LONGINT, MaxIDSize))  THEN
        sourceSize := VAL(CARDINAL, remaining);
			ELSE
        sourceSize := MaxIDSize;
			END;
      IF NOT ReadDigFile( ADR(IDsource), sourceSize) THEN
				RETURN FALSE;
			END;
      targetSize := M2Strings.Length(IDtarget);
      IF targetSize <= sourceSize THEN
        (* Note that the source buffer is not a single string, and may contain
          embedded null characters. The source however is a proper string. *)
        StrEdit.CAPstr(IDtarget);(* redundant, but done here for robustness: *)
        FOR i := 0 TO sourceSize-targetSize DO
          j := 0;
          WHILE IDtarget[j]= IDsource[i+j] DO
            INC(j);
            IF j=targetSize THEN
              RETURN TRUE;
            END;
          END;
        END; (* for *)
      END; (* if *)
      PassError.MessageBox2(IDtarget,
        " patient ID (specified with /GGID) not found in Grass Gamma file");
      RETURN FALSE;
		END CheckIDString;

		PROCEDURE ValidateSectionSize( VAR size : CARDINAL;
																   VAR position : LONGINT;
																	 requireNonZero : BOOLEAN
															   ) : BOOLEAN;
			(* returns file position of start of section (after size field). *)
			VAR
				sizeLong : RECORD
					CASE BOOLEAN OF
						TRUE : long : LONGINT;
				  | FALSE : lo, hi : CARDINAL;
					END; (* case *)
				END;
		BEGIN
			position := FileIO.GetFilePtr(fileHandle);
			IF NOT ReadNum4(sizeLong.long) THEN
				RETURN FALSE;
			END;
			INC(position, 4);
      IF (requireNonZero AND (sizeLong.long = 0L)) OR
         (sizeLong.long < 0L) OR
         (position + sizeLong.long > fileHeaderSizeLong)
      THEN
				RETURN HeadErr("header section length");
			END;
			size := sizeLong.lo;
			RETURN TRUE;
		END ValidateSectionSize;

		PROCEDURE SkipNHeaderSections( N : CARDINAL ) : BOOLEAN;
			VAR
				count, sectionSize : CARDINAL;
				position : LONGINT;
		BEGIN
			FOR count := 1 TO N DO
        IF NOT ValidateSectionSize(sectionSize, position, FALSE) THEN
					RETURN FALSE;
				END;
				INC(position, sectionSize);
      	FileIO.SetFilePtr(fileHandle, FileIO.FromStart, position);
			END;
      RETURN TRUE;
		END SkipNHeaderSections;

		PROCEDURE ReadRecordingSettings( ) : BOOLEAN;
			CONST
				BytesToIgnorePerChannel = 22; (* signal type and amp settings *)
				MaxStrSize = 30; (* should actually be much less *)
			VAR
        sectionSize : CARDINAL; (* guaranteed to be positive *)
				position : LONGINT;
			  sectionPtr : ADDRESS;
				ok :  BOOLEAN;

			PROCEDURE ReadSub() : BOOLEAN;
				VAR
					dataPtr : ADDRESS;
					chanCount, chanSeq : CARDINAL;
					strSize, strIndex : CARDINAL;
					chanIsOn : BOOLEAN;
					chanStr : ARRAY [0..MaxStrSize] OF CHAR;

				PROCEDURE RecordSetErr() : BOOLEAN;
				BEGIN
					RETURN HeadErr("Inconsistent recording settings structure");
				END RecordSetErr;

				PROCEDURE Next() : BYTE;
					TYPE
						BytePointer = POINTER TO BYTE;
					VAR
						bp : BytePointer;
				BEGIN
          IF (dataPtr.OFFSET < sectionPtr.OFFSET) OR
             (dataPtr.OFFSET > sectionPtr.OFFSET + (sectionSize -1) )
          THEN
						RETURN 0FFH; (* will trigger an error eventually... *)
					END;
					bp := BytePointer(dataPtr);
					INC(dataPtr);
					RETURN bp^;
				END Next;

				PROCEDURE Next2() : CARDINAL;
					(* big endian *)
				BEGIN
					RETURN ORD(Next()) * 100H + ORD(Next());
				END Next2;

			BEGIN (* proc ReadSub *)
				IF NOT ReadDigFile( sectionPtr, sectionSize) THEN
					RETURN FALSE;
				END;
				dataPtr := sectionPtr;
				IF Next2() # 0 THEN  (* high bytes of channel count *)
					RETURN RecordSetErr();
				END;
        LowLevel.Fill(ADR(GrassChanNames), SIZE(GrassChanNames), 0c);
				nDigChans := 0; (* count of channels actually digitized - turned on *)
				chanCount := Next2();  (* count of channels listed in record settings table *)
				FOR chanSeq := 0 TO chanCount-1 DO
					INC(dataPtr, BytesToIgnorePerChannel);
					chanIsOn := Next2() # 0;
					IF chanIsOn THEN
						INC(nDigChans);
					END;
					IF Next2() # 0 THEN (* high bytes of string length *)
						RETURN RecordSetErr();
					END;
					strSize := Next2();
					IF strSize = 0 THEN
						chanIsOn := FALSE;
					ELSE
						IF strSize > MaxStrSize THEN
							RETURN RecordSetErr();
						END;
						FOR strIndex := 0 TO strSize-1 DO
              chanStr[strIndex] := CAP(CHAR(Next()));
							chanStr[strIndex+1] := 0C; (* wasteful but easy. *)
						END;
					END; (* if *)
          IF chanIsOn AND (nDigChans <= MaxNumGrassChans) THEN
            AssignElectrodeName( chanStr, GrassChanNames[nDigChans-1]);
					END;
				END; (* for *)
				RETURN TRUE;
			END ReadSub;

		BEGIN (* procedure ReadRecordingSettings *)
      IF NOT ValidateSectionSize( sectionSize, position, TRUE) THEN
				RETURN FALSE;
			END;
    	VStorage.DosAlloc( sectionPtr, sectionSize);
			ok := ReadSub();
    	VStorage.DosDealloc( sectionPtr, sectionSize);
			RETURN ok;
		END ReadRecordingSettings;

    PROCEDURE CheckEachChannel() : BOOLEAN;
			(* Validate the Recording settings array vs the channel table.

       There are two possible approaches to channel assignment. One,
       which is used in ForiBin1.MOD (generic binary), and which I used
       in the first version of ForIGGAM.MOD (the present module), is that Pass
       channel numbers must match the foreign channel numbers. This approach had
			 the disadvantage that we can't access Grass channels past 31 (the 32nd
       position). Also it was hard for users to discover the Grass channel numbers.

       The way around this, which is used in ForiEEGS.MOD, Fori2500, and here,
			 is to remove the association of channel numbers. Instead, the channel's
       identity is deduced from the source electrode string. (In ForIEEGS and
       Fori2500, We also permit two foreign channels to be subtracted, allowing
       differential display & analysis, but we don't do that here at present.)
			 *)
      VAR
        passChan, passChanSeq    : PassTypes.ChannelRange;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        electrodeErr : BOOLEAN;
        electrodeStr :
          ARRAY [0..2*SIZE(DTChannels.ElectrodeName)*PassTypes.MaxNumChans] OF CHAR;


      PROCEDURE SetupErr( str1, str2 : ARRAY OF CHAR);
      BEGIN
        PassError.MessageBox3(
        "PASS PLUS setup channel table is incorrect for Grass Gamma file: ",
        str1, str2);
      END SetupErr;


      PROCEDURE FindElectrodeName( passChanNum : CARDINAL);
        (* Take the Pass source electrode name, and look for it in the Grass
          file. If not found, sets electrodeErr and appends info to electrodeStr. *)
				CONST
					ChanStrWidth = 2;
				VAR
          CTI       : DTChannels.ChannelTempInfoType;
          numStr    : ARRAY [0..ChanStrWidth] OF CHAR;
          grassChan : INTEGER;
          passName  : GrassElectrodeName;
      BEGIN
        DTChannels.GetChanTemp( passChan, CTI);
        StrEdit.CAPstr( CTI.source);
        AssignElectrodeName(CTI.source, passName);
        FOR grassChan := 0 TO INTEGER(nDigChans)-1 DO
          IF PosUtils.Equal(passName, GrassChanNames[grassChan]) THEN
            chanParms[passChanNum].srcPos := grassChan;
            RETURN;
          END;
        END;
        (* Not found; record the error for later reporting. *)
        electrodeErr := TRUE;
        StrConv.CardinalToStr(passChanNum, 1, numStr);
				StrEdit.Append( electrodeStr, numStr);
        StrEdit.Append( electrodeStr, "(");
        StrEdit.Append( electrodeStr, passName);
        StrEdit.Append( electrodeStr, ") ");
      END FindElectrodeName;

    BEGIN (* procedure CheckEachChannel *)
      sampError  := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      electrodeStr := "";

      FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        passChan := DTChannels.CHI.ChanNums[passChanSeq];
        FindElectrodeName( passChan);

				(**** Consider (as in ForiEEGS) using the native calibration and saving
				 *** it into CTI. *)

        WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
          IF OCH.sampleFreq # sampleFreq THEN
            sampError := TRUE;
          END;
          IF NOT OCH.saveDigData THEN
            pathError := TRUE;
          END;
        END;
      END; (* for passChanSeq *)

      IF sampError THEN
        SetupErr("The sampling rate specified for each channel in the setup table ",
				"must correspond to the rate in the Grass data file");
      END;
      IF pathError THEN
        SetupErr("You must include a digitization file path for each channel",
                 "");
      END;
      IF electrodeErr THEN
        SetupErr(
          "Source electrode names not found in the Grass data file. Channels ",
          electrodeStr);
      END;
      RETURN NOT (sampError OR pathError OR electrodeErr);
    END CheckEachChannel;


  BEGIN (* procedure ReadAndValidateHeader *)
		(* Header format:
			The entire header is preceded by its length.
			Within the header, each of the following sections is preceded by its length:
				(i.e. the length does not include itself)
			1. Version - if present, skip next one too.
			2. Version Number - ignore if present
			3. Full Scale array - ignore
			4. Display view names - ignore
			5. Calibration - ignore for now; uninterpretable
			6. Channel List - ignore (empty in exported file)
			7. Recording Settings - use to validate channel IDs, pos, and #s.
			8. Display views - ignore

			Then sample rate (4 byte float)
			Then either one (per spec) or two (per sample files) 4-byte float numbers
			Then the spec says there is an ASCII string of the time at the start of
		 		the record, but I see no trace of this in any sample files.
			What actually follows is several ASCII identification strings, separated
				by CR characters, which we can optionally search for a specified match.
		 *)
    fileLength := FileIO.FileLength( fileHandle);

		(**** It would be better to validate the version sections, because they were
			*** absent in GG version 2, but not crucial since I don't need to support it. *)
    IF NOT ( ReadHeaderSize() AND
						 SkipNHeaderSections(6) AND
						 	 (* version, version, fullscale, dispnames, calib, chanList *)
						 ReadRecordingSettings() AND
						 SkipNHeaderSections(1) AND (* dispviews *)
						 GetSampleFreq() AND
						 CheckIDString()
					 )
		THEN
      RETURN FALSE;
    END;
    RETURN CheckEachChannel();
  END ReadAndValidateHeader;


BEGIN (* procedure InitDigFiles *)
  bigEndianGlobal := TRUE;   (* was /GBBIGEND *)
  scaleGlobal := 1;        (* changed default for /GBSCALE *)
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
    PassError.ShowDosError( "Error reading Grass data file ", fileName, erms);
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
END ForIGGam. (* implementation module *)
(* CRC = 28823;101 03 09 07 59 56 *)
