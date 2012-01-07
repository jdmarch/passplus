IMPLEMENTATION MODULE ForIEEGS;
(*
Copyright (c) Delta Software, 1993-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:21PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - EEGSYS (NIMH software by John Hartwell)

  The EEGSYS data file consists of a header of variable length, followed by
  a huge number of cycles. Since all channels are sampled at the same rate,
  each cycle just consists of one sample from each channel.

  NOTE that the channels are stored in reverse montage order: first comes
  the last channel in the montage, then on down to the first one.

  The samples are signed uncalibrated 2-byte integers (centered at approx
  0 LSB, see offset below).

  There is also a calibration database file, keyed to field CALIBRAT,
  (the desired key value is in the dig file header).
  The calibration record contains the offset and gain for each channel.
  Offset is in AD units, and should be subtracted from the sample value.
  Gain is of form real(8.5) and is multiplied times the (offset-adjusted)
  sample, to give microvolt value. It is approximately 0.05. If it is
  negative, then the amplifiers are inverted (normal for EEG collection.)
  If there are more than 32 channels digitized, then there is a continuation
  record whose key is in the CONTINUATI field of the original record.

  The calibration file is required to be in the same subdirectory as
  the data file.

  This module treats the file as being composed of a header and a bunch of
  same-size blocks, each containing an integer number of cycles. The tail end
  of the file, which may not fill a "block", is processed correctly.

  Input is double buffered--not for parallelism, but because all channels
  are stored in the same input file, so a block will often need to be
  re-read for another channel soon.
  Since the data may be read backwards as well as forwards, the selection
  of which buffer to use must be done carefully.

  Because the EEGSYS data are stored unipolar, up to 128 channels, and
  PASS handles (normally) bipolar samples, there is one level of indirection
  involved here. Each PASS channel refers to either one (unipolar) or two
  (bipolar) EEGSYS channels, whose channel numbers bear no necessary relation
  to the PASS channel number.

  The way that this correspondence is made is by using the EEGSYS MONTAGE.DBF
  file, which is always in the C:\EEGSYS subdirectory. It contains the
  channel code for each channel digitized. It is those channel codes that
  PASS PLUS uses (in its SIGNAL.DBF record) to decide which EEGSYS channels
  to assign to each PASS channel.

Revision History:
  November 17, 1993 - new, patterned after ForIBRQ.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 19, 1995 - GetPos and ReadData return false when file error,
    not ask user whether to abort.
  May 28, 2000 - add LFN support for dig file access.
*)
(*$A-*)

FROM SYSTEM IMPORT ADDRESS, ADR, SIZE, BYTE;
IMPORT FileIO, M2Strings, StringIO, Numbers, LowLevel, StrEdit, PosUtils,
  StrConv, VStorage;
IMPORT FileModes, StrEdit2, Numbers2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;
IMPORT DBMisc, ModBase3;


  (* EEGSYS header record definition. Source of this info:
     File EEGSYS.H, provided by Dr. Neto at John Hartwell's instruction.
     Also sample data files provided by Dr. Neto, summer 93.
   *)
CONST
  Delimiter      = "\";
  MaxEEGSYSChan  = 128;
  ChannelNameLength = 4;
  SizeOfEntry = ChannelNameLength + 1; (* includes a delimiter. *)
  AllDelimiters = "\\\\\";   (* to force-fill channel names. *)
  MontageStringLength = 1 + MaxEEGSYSChan * SizeOfEntry; (* delimiter at start
                                                       and after each name. *)

TYPE
  (* Because of the backward multiplexing of samples, there is an negative
    relationship between channel number (in EEGSYS montage) and channel pos.
    So if there are 32 channels, then montage 32 is in pos 0, montage 31 is
    in pos 1, ... and montage 1 is in pos 31.
  *)
  ForeignSample = INTEGER;
  EEGSYSChannelRange = [1..MaxEEGSYSChan];
  ChannelPosRange   = [0..MaxEEGSYSChan-1];
  SampleCycle = ARRAY ChannelPosRange OF ForeignSample;

  Real4 = ARRAY [0..3] OF BYTE;

  ProgName     = ARRAY [0..8] OF CHAR;
  DateOrTime   = ARRAY [0..8] OF CHAR;
  KeyFieldType = ARRAY [0..20] OF CHAR;
  ShortFileName= ARRAY [0..12] OF CHAR;

  EEGSYSHeaderType =
    RECORD
      filetype  : ProgName;            (* should = "EEG" *)
      progname  : ProgName;            (* NA *)
      datatype  : CHAR;                (* should = 0C. *)
      dum1      : CHAR;                (* NA *)
      splits    : CHAR;                (* NA *)
      latencies : CHAR;                (* NA *)
      freqint   : Real4;               (* NA *)
      samint    : CARDINAL;            (* sample interval, microsecs *)
      epochlen  : CARDINAL;            (* NA *)
      nDigChans : CARDINAL;            (* number of channels digitized *)
      reclen    : CARDINAL;            (* NA *)
      nrec      : CARDINAL;            (* NA *)
      time      : DateOrTime;          (* NA *)
      date      : DateOrTime;          (* NA *)
      montage   : KeyFieldType;        (* key into montage file *)
      calRec    : KeyFieldType;        (* key into calibration file *)
      acquisit  : KeyFieldType;        (* NA *)
      analysis  : KeyFieldType;        (* NA *)
      filename  : ShortFileName;       (* name of this file (double check) *)
      assocfile : ShortFileName;       (* NA *)
      parentfile: ShortFileName;       (* NA *)
      rawdatfile: ShortFileName;       (* NA *)
      xforms    : CHAR;                (* NA *)
      addBlocks : CHAR;     (* number of additional 512-byte header blocks *)
    END; (* record  *)

  ChannelName = ARRAY [0..ChannelNameLength] OF CHAR;
    (* this will be force-filled with Delimiter, so its length will end
       up being ChannelNameLength + 1.
    *)

  (* Modified info from calibration database, for one channel.
    The original (EEGSYS) offset is to be subtracted from the raw sample.
    Our modified offset is to be added to the sample after inversion.
    Inversion is indicated by a negative gain in EEGSYS.
    We have always a positive gain, with an inversion flag.
  *)
  CalibRecord =
    RECORD
      gain   : REAL;         (* ABS(gain in database) *)
      offset : INTEGER;      (* add this number to sample after inversion *)
      invert : BOOLEAN;      (* whether to negate sample immediately. *)
    END;

  RunTimeParmsForChan =
    (* for a particular Pass Plus "channel" *)
    RECORD
      srcPos,
      refPos    : ChannelPosRange;   (* use what positions in data cycle? *)
      top, bottom : CARDINAL;        (* MulDiv factors for ref adjustment *)
      offset : INTEGER;              (* combined offset *)
      bipolar,                       (* are ref*, top, bottom defined? *)
      srcInvert,
      refInvert : BOOLEAN;           (* whether to invert samples. *)
    END;

CONST
  ForeignSampleSize = SIZE( ForeignSample);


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
  fileHead    : EEGSYSHeaderType;
  chanParms  : ARRAY PassTypes.ChannelRange OF RunTimeParmsForChan;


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
  erms := FileIO.BlockRead(fileHandle, addr, count);
  IF erms # StringIO.NoError THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading EEGSYS data file ", fileName, erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END ReadDigFile;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)

  VAR
    (* contents of montage database: looks like: \AAAA\AAA\\A\\\\AA\\\ etc, *)
    montageString : ARRAY [0..MontageStringLength] OF CHAR;

    (* contents of calibration database for this recording (in montage order,
      not the (reversed) data storage order.
    *)
    pCalibArray : POINTER TO ARRAY EEGSYSChannelRange OF CalibRecord;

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
      PassError.ShowDosError( "Cannot open EEGSYS data file ", fileName,
                              fileError);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END OpenDigFile;


  PROCEDURE ProcessDBFs() : BOOLEAN;
    (* Opens, processes, and closes the EEGSYS calibrat and montage dbfs.
      Since only one of these is open at once, we make do with one PDBF
      and don't bother to pass it to each local proc.
    *)
    CONST
      CalibFileName        = "CALIBRAT.DBF";
      CalKeyFieldName      = "CALIBRAT";
      CalOffsetFieldBase   = "OFFSET";           (* fields OFFSET01..OFFSET32 *)
      CalGainFieldBase     = "GAIN";             (* fields GAIN01...GAIN32 *)
      CalFillerChar        = "0";                (* leading zero char *)
      NChansPerCalRecord   = 32;

      MontagePathName      = "C:\EEGSYS\";
      MontageFileName      = "MONTAGE.DBF";
      MontKeyFieldName     = "MONTAGE";
      MontChanFieldBase    = "CH";               (* fields CH_1...CH32 *)
      MontFillerChar       = "_";                (* leading zero char (!!) *)
      NChansPerMontRecord  = 32;

      ContinuationFieldName = "CONTINUATI";

    VAR
      dbfName : PassTypes.LongFileName;
      dbp     : DBMisc.PDBF;
      (* there is not a consistent way that channels 1-9 are represented:
        in CALIBRAT, they are like "01", but in MONTAGE, they are like "_1"
        There must be some rasty history there; blech.
      *)
      fillerChar : CHAR;
      seqFieldName : ARRAY [0..20] OF CHAR;      (* here for error msgs. *)

    PROCEDURE DBaseError2( s1, s2 : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.MessageBox4( s1, s2, ". EEGSYS database: ", dbfName);
      RETURN FALSE;
    END DBaseError2;

    PROCEDURE DBaseError1( s1 : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      RETURN DBaseError2( s1, "");
    END DBaseError1;

    PROCEDURE FieldMissing( fieldname : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      RETURN DBaseError2( "Missing field ", fieldname);
    END FieldMissing;

    PROCEDURE SeqFieldErr( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      RETURN DBaseError2( str, seqFieldName);
    END SeqFieldErr;

    PROCEDURE BadSeqFieldNumber() : BOOLEAN;
    BEGIN
      RETURN SeqFieldErr( "Non-numeric data in numeric field: ");
    END BadSeqFieldNumber;


    PROCEDURE OpenDBFile( path, name : ARRAY OF CHAR) : BOOLEAN;
      (* opens dbp, sets full filename into dbfName. *)
    BEGIN
      (* create full calibration filename *)
      M2Strings.Concat( path, name, dbfName);
      IF NOT DBMisc.NewDBFile( dbp, dbfName, "",
                               FileModes.ReadAccess + FileModes.ShareRead
                             )
      THEN
        RETURN DBaseError1( "Not found or not a dbase file");
      END;
      PassError.PleaseWait2( "Reading database ", name);
      RETURN TRUE;
    END OpenDBFile;


    PROCEDURE CloseDBFile;
    BEGIN
      DBMisc.DisposeDBFile( dbp);
    END CloseDBFile;


    PROCEDURE SearchForRecord( keyFieldName : ARRAY OF CHAR;
                               firstKey     : KeyFieldType;
                               firstChanInRec : CARDINAL
                             ) : BOOLEAN;
      (* If firstChanInRec = 1, then searches in open PDBF for contents
        of field "keyFieldName" = "firstKey". Otherwise, reads the
        continuation field in the current record, and uses that as the
        key to search for.
      *)
      VAR
        keyFieldNum : CARDINAL;
        recno       : LONGINT;
        keyField    : KeyFieldType;
        keyToFind   : KeyFieldType;
        dumbool     : BOOLEAN;
    BEGIN
      IF NOT DBMisc.DBFieldNumber( dbp, keyFieldName, keyFieldNum) THEN
        RETURN FieldMissing( keyFieldName);
      END;
      (* set keyToFind for either first or continuation record: *)
      IF firstChanInRec = 1 THEN
        keyToFind := firstKey;
      ELSIF NOT DBMisc.GetFieldByName( dbp, ContinuationFieldName, keyToFind)
      THEN
        RETURN FieldMissing( ContinuationFieldName);
      ELSIF PosUtils.IsBlank( keyToFind) THEN
        RETURN DBaseError2( "Too few continuations for record ", firstKey);
      END;
      (**** very inefficient to read entire database for each continuation. *)
      Normalize( keyToFind);
      recno := 1L;
      WHILE recno <= dbp^.numofrecords DO
        ModBase3.ReadDBRec( dbp^, recno);
        ModBase3.GetField( dbp^, keyFieldNum, keyField, dumbool);
        Normalize( keyField);
        IF PosUtils.Equal( keyField, keyToFind) THEN
          RETURN TRUE;
        END;
        INC(recno);
      END; (* while recno *)
      RETURN DBaseError2( "Could not find record ", keyToFind);
    END SearchForRecord;


    PROCEDURE GetField( field: ARRAY OF CHAR; VAR str: ARRAY OF CHAR): BOOLEAN;
    BEGIN
      IF NOT DBMisc.GetFieldByName( dbp, field, str) THEN
        RETURN FieldMissing( field);
      END;
      RETURN TRUE;
    END GetField;


    PROCEDURE GetSeqField( field: ARRAY OF CHAR; seq : CARDINAL;
                           VAR str: ARRAY OF CHAR
                         ): BOOLEAN;
      (* look up a field whose name is of the form AAAAAA09 or AAAA_9.
         uses semi-global "fillerChar" to fill in leading zeros.
      *)
    BEGIN
      IF seq > 99 THEN HALT END;
      IF seq < 10 THEN
        seqFieldName[0] := fillerChar;
      ELSE
        seqFieldName[0] := CHR( ORD("0") +  seq DIV 10 );
      END;
      seqFieldName[1]   := CHR( ORD("0") +  seq MOD 10 );
      seqFieldName[2] := 0C;
      M2Strings.Insert( field, seqFieldName, 0);
      RETURN GetField( seqFieldName, str);
    END GetSeqField;

    PROCEDURE GetGain( seq: CARDINAL; VAR gain : REAL) : BOOLEAN;
      VAR
        str : ARRAY [0..20] OF CHAR;
    BEGIN
      IF NOT GetSeqField( CalGainFieldBase, seq, str) THEN
        RETURN FALSE;
      END;
      IF NOT StrConv.StrToReal( str, 0, gain) THEN
        RETURN BadSeqFieldNumber();
      END;
      RETURN TRUE;
    END GetGain;

    PROCEDURE GetOffset( seq: CARDINAL; VAR offset : INTEGER) : BOOLEAN;
      VAR
        str : ARRAY [0..20] OF CHAR;
    BEGIN
      IF NOT GetSeqField( CalOffsetFieldBase, seq, str) THEN
        RETURN FALSE;
      END;
      IF NOT StrConv.StrToInteger( str, 0, offset) THEN
        RETURN BadSeqFieldNumber();
      END;
      RETURN TRUE;
    END GetOffset;

    PROCEDURE GetMontCh( seq: CARDINAL; VAR chanName : ChannelName) : BOOLEAN;
    BEGIN
      IF NOT GetSeqField( MontChanFieldBase, seq, chanName) THEN
        RETURN FALSE;
      END;
      IF PosUtils.IsBlank( chanName) THEN
        RETURN SeqFieldErr( "Channel name is blank: field ");
      END;
      RETURN TRUE;
    END GetMontCh;


    PROCEDURE ProcessCalibRecord( VAR nextChan : CARDINAL) : BOOLEAN;
      (* See the notes by the declaration of type CalibRecord. *)
      VAR
        seq  : CARDINAL;     (* 1 to 32 *)
        signedGain : REAL;
        localCalib : CalibRecord;
    BEGIN
      seq  := 1;
      WHILE (seq <= NChansPerCalRecord) AND (nextChan <= fileHead.nDigChans) DO
        IF NOT GetOffset( seq, localCalib.offset) OR
           NOT GetGain(   seq, signedGain)
        THEN
          RETURN FALSE;
        END;
        IF (localCalib.offset < -2000) OR (localCalib.offset > 2000) THEN
          RETURN DBaseError1( "Offset out of range");
        END;
        localCalib.gain := ABS(signedGain);
        IF (localCalib.gain < 0.0005) OR (localCalib.gain > 5.00) THEN
          RETURN DBaseError1( "Gain out of range");
        END;
        localCalib.invert := signedGain < 0.0;

        (* EEGSYS offset is to be subtracted from the sample, before
          inversion. We want an offset which is to be added to the sample,
          after inversion. So we negate the offset normally, negate it again
          for inversion (i.e. no change).
        *)
        IF NOT localCalib.invert THEN
          localCalib.offset := - localCalib.offset;
        END;
        pCalibArray^[nextChan] := localCalib;
        INC( seq);
        INC( nextChan);
      END; (* while seq *)
      RETURN TRUE;
    END ProcessCalibRecord;


    PROCEDURE ProcessMontRecord( VAR nextChan : CARDINAL) : BOOLEAN;
      (* constructs montageString, of the form \AAAA\AAA\\AA\\\A\\\\ etc,
        so that the components are evenly spaced.
      *)
      VAR
        seq  : CARDINAL;     (* 1 to 32 *)
        chanName : ChannelName;
    BEGIN
      seq  := 1;
      WHILE (seq <= NChansPerMontRecord) AND (nextChan <= fileHead.nDigChans) DO
        IF NOT GetMontCh( seq, chanName) THEN
          RETURN FALSE;
        END;
        Normalize( chanName);
        StrEdit.Append( chanName, AllDelimiters);          (* fill it up *)
        StrEdit.Append( montageString, chanName);
        INC( seq);
        INC( nextChan);
      END; (* while *)
      RETURN TRUE;
    END ProcessMontRecord;


    PROCEDURE ProcessCalibFile() : BOOLEAN;
      (* Opens and checks calib file, sets global array pCalibArray^,
        and closes calib file.
        Assumes that nDigChans has already been validated.
      *)
      VAR
        CTI     : DTChannels.ChannelTempInfoType;
        nextChan  : CARDINAL;
    BEGIN
      DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
      IF NOT OpenDBFile( CTI.digFileName, CalibFileName) THEN
        RETURN FALSE;
      END;
      fillerChar := CalFillerChar;
      nextChan := 1;
      WHILE nextChan <= fileHead.nDigChans DO
        IF NOT SearchForRecord( CalKeyFieldName, fileHead.calRec, nextChan) OR
           NOT ProcessCalibRecord( nextChan)
        THEN
          CloseDBFile;
          RETURN FALSE;
        END;
      END;
      CloseDBFile;
      RETURN TRUE;
    END ProcessCalibFile;


    PROCEDURE ProcessMontageFile() : BOOLEAN;
      (* Sets up the array of channel names for the entire montage.
        Assumes that nDigChans has already been validated.
      *)
      VAR
        nextChan  : CARDINAL;
    BEGIN
      IF NOT OpenDBFile( MontagePathName, MontageFileName) THEN
        RETURN FALSE;
      END;
      montageString := Delimiter;
      fillerChar := MontFillerChar;
      nextChan := 1;
      WHILE nextChan <= fileHead.nDigChans DO
        IF NOT SearchForRecord( MontKeyFieldName, fileHead.montage, nextChan) OR
           NOT ProcessMontRecord(nextChan)
        THEN
          CloseDBFile;
          RETURN FALSE;
        END;
      END;
      CloseDBFile;
      IF M2Strings.Length(montageString) # 1 + SizeOfEntry * fileHead.nDigChans
      THEN
        HALT;
      END;
      RETURN TRUE;
    END ProcessMontageFile;


  BEGIN
    RETURN
      ProcessCalibFile() AND
      ProcessMontageFile();
  END ProcessDBFs;



  PROCEDURE ReadAndValidateHeader() : BOOLEAN;
    CONST
      FullScale = PassTypes.MaxRawSample - PassTypes.MinRawSample;

    VAR
      sampleFreq  : CARDINAL;    (* same for all channels. *)
      retBool : BOOLEAN;

    PROCEDURE HeadErr( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.MessageBox4("Corrupted EEGSYS file header in ", fileName,
                             ": invalid ", str);
      RETURN FALSE;
    END HeadErr;


    PROCEDURE CheckEachChannel() : BOOLEAN;
      (* for each channel check that the table range equals the header range.*)
      VAR
        passChan, passChanSeq    : PassTypes.ChannelRange;
        srcMontChan, refMontChan : EEGSYSChannelRange;
        pathError  : BOOLEAN;
        sampError  : BOOLEAN;
        electrodeErr : BOOLEAN;
        CTI        : DTChannels.ChannelTempInfoType;
        electrodeStr : ARRAY [0..2*MontageStringLength] OF CHAR;


      PROCEDURE SetupErr( str1, str2 : ARRAY OF CHAR);
      BEGIN
        PassError.MessageBox3(
        "PASS PLUS setup channel table is incorrect for EEGSYS file: ",
        str1, str2);
      END SetupErr;


      PROCEDURE ValidateElectrodeName
                (     str          : ARRAY OF CHAR;              (* in *)
                  VAR which        : EEGSYSChannelRange          (* out *)
                )                  : BOOLEAN;
        (* given an electrode name, find which channel it names.
          Returns a channel number (1+)
        *)
        VAR
          str2 : ARRAY [0..SizeOfEntry+1] OF CHAR;
          index : CARDINAL;
      BEGIN
        Normalize( str);
        StrEdit2.Concat4( Delimiter, str, Delimiter, "", str2);
        IF NOT PosUtils.PresentPos( str2, montageString, index) THEN
          RETURN FALSE;
        END; (* if NOT *)
        which := index DIV SizeOfEntry + 1;
        IF which > fileHead.nDigChans THEN HALT END;  (* should not be possible. *)
        RETURN TRUE;
      END ValidateElectrodeName;


      PROCEDURE LookupElectrodeName( str : ARRAY OF CHAR;
                                     VAR montChan : EEGSYSChannelRange);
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
        srcCalib, refCalib : CalibRecord;
        tempOffset : INTEGER;

    BEGIN (* procedure CheckEachChannel *)
      sampError  := FALSE;
      pathError  := FALSE;
      electrodeErr := FALSE;
      electrodeStr := "";

      FOR passChanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
        passChan := DTChannels.CHI.ChanNums[passChanSeq];
        DTChannels.GetChanTemp( passChan, CTI);

        LookupElectrodeName(CTI.source, srcMontChan);
        srcCalib := pCalibArray^[srcMontChan];
        chanParm.srcInvert := srcCalib.invert;
        chanParm.srcPos  := fileHead.nDigChans - srcMontChan;
        chanParm.bipolar := NOT PosUtils.IsBlank(CTI.ref);

        IF NOT chanParm.bipolar  THEN
          chanParm.offset := srcCalib.offset + PassTypes.OffsetRawSample;
        ELSE
          LookupElectrodeName( CTI.ref, refMontChan);
          refCalib := pCalibArray^[refMontChan];
          chanParm.refInvert := refCalib.invert;
          chanParm.refPos := fileHead.nDigChans - refMontChan;

          (* (Assuming all inversions (negations) have already been handled,
             and all raw offsets have been made additive, not subtractive):

             Let: s=sample, g=gain, f=offset, 1=source, 0=ref. Then:
             bipolar calibrated sample =
             g1 * (s1 + f1) - g0 * (s0 + f0) =

             {g1} * [s1 - s0 * {g0/g1} + {f1 - f0*(g0/g1)} ]

             where the terms in {} are invariant.
             The outer {g1} is incorporated into CTI.calibrateScale,
             and is independent of the reference electrode calibration.
             The {g0/g1} factor is done as a MulDiv.
             The longer {f1 - etc} is an adjusted offset.

             In addition, we must consider the fact that the native
             samples are signed integers, and our result will be (effectively)
             unsigned (though stored in a signed value to ease calculation.)
             That is easy to account for in the unipolar case, done above.
             In this bipolar case, it is more complex, because the (perhaps
             inverted) reference sample is translated to a positive value
             to promote scaling. In effect, we then translate it back to a
             signed sample by subtracting {g0/g1} * OffsetRawSample, then
             subtract it from the source value, then add back OffsetRawSample.
             In practice, we will combine these two translations into
             one offset.
          *)

          Numbers2.ApproximateRatio( refCalib.gain / srcCalib.gain,
                                     chanParm.top, chanParm.bottom );

          (* scale the signed ref offset (f0) by {g0/g1}: *)
          tempOffset := Numbers2.MulDiv( ABS(refCalib.offset),
                                         chanParm.top, chanParm.bottom);
          IF refCalib.offset < 0 THEN
            tempOffset := - tempOffset;
          END;
          chanParm.offset :=
              srcCalib.offset - tempOffset +
              INTEGER(Numbers2.MulDiv( PassTypes.OffsetRawSample,
                                      chanParm.top, chanParm.bottom)) +
              PassTypes.OffsetRawSample;

        END; (* if NOT *)

        chanParms[passChan] := chanParm;

        CTI.calibrateScale := FLOAT(FullScale) * pCalibArray^[srcMontChan].gain;
        DTChannels.PutChanTemp( passChan, CTI);

        WITH DTChannels.CHI.ChannelInfo[passChan] DO    (* shorthand OCH *)
          IF (OCH.sampleFreq > sampleFreq + 1) OR
             (OCH.sampleFreq < sampleFreq - 1)
          THEN
            (* allow for small rounding error, but no more *)
            sampError := TRUE;
          END;
          IF NOT OCH.saveDigData THEN
            pathError := TRUE;
          END;
        END;
      END; (* for passChanSeq *)

      IF sampError THEN
        SetupErr("The sampling rate specified in the setup table must ",
        "correspond to the sample interval in the EEGSYS data file");
      END;
      IF pathError THEN
        SetupErr("You must include a digitization file path for each channel",
                 "");
      END;
      IF electrodeErr THEN
        SetupErr(
          "EEGSYS's montage does not contain the electrode(s) you requested: ",
          electrodeStr);
      END;
      RETURN NOT (sampError OR pathError OR electrodeErr);
    END CheckEachChannel;


  BEGIN (* procedure ReadAndValidateHeader *)
    IF NOT ReadDigFile( ADR(fileHead), SIZE(fileHead) ) THEN
      RETURN FALSE;
    END;

    Normalize( DTConfig.COI.ForeignFile);
    Normalize( fileHead.filename);
    IF NOT PosUtils.Equal( DTConfig.COI.ForeignFile, fileHead.filename) THEN
      RETURN HeadErr( "file name");
    END;

    IF NOT PosUtils.EqualVal( fileHead.filetype, "EEG") THEN
      RETURN HeadErr("file type");
    END;

    IF fileHead.datatype # 0C THEN
      RETURN HeadErr("data type");
    END;

    IF (fileHead.nDigChans = 0) OR (fileHead.nDigChans > MaxEEGSYSChan) THEN
      RETURN HeadErr("number of channels");
    END; (* if fileHead.nDigChans *)

    IF fileHead.samint < 100 THEN
      RETURN HeadErr("sample interval");
    END;
    sampleFreq := Numbers2.MulDiv( 1000, 1000, fileHead.samint);

    IF ORD(fileHead.addBlocks) > 7 THEN
      RETURN HeadErr("additional blocks");
    END;
    fileHeaderSizeLong := VAL(LONGINT, 512 * (1 + ORD(fileHead.addBlocks)));

    VStorage.DosAlloc( pCalibArray, SIZE(pCalibArray^));
    retBool := ProcessDBFs() AND
               CheckEachChannel();
    VStorage.DosDealloc( pCalibArray, SIZE(pCalibArray^));
    RETURN retBool;
  END ReadAndValidateHeader;



BEGIN (* procedure InitDigFiles *)
  IF NOT OpenDigFile() OR
     NOT ReadAndValidateHeader()
  THEN
    RETURN FALSE;
  END; (* if NOT *)

  (* Next set up the read buffers. *)

  (* All buffers are the same size; typically 2K, but user-defined. *)
  bytesPerCycle := fileHead.nDigChans * ForeignSampleSize;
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
    PassError.ShowDosError( "Error reading EEGSYS data file ", fileName, erms);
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
    For convenience, we only consider the file to extend as far as its
    last full block.

    Note: EEGSYS samples are signed integers: this proc returns an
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
  chanParm := chanParms[chan];

  IF (chanParm.srcPos >= fileHead.nDigChans) OR
     (chanParm.bipolar AND (chanParm.refPos >= fileHead.nDigChans))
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
    (*$R-*)
    (*$T-*)
    (*$S-*)
    FOR i := 1 TO countInThisBuf DO
      LowLevel.Move(readBuf, ADR(cycleBuf), bytesPerCycle);
      sample1 := cycleBuf[chanParm.srcPos];
      IF chanParm.srcInvert THEN
        sample1 := -sample1;
      END;
      IF chanParm.bipolar THEN
        (* difference is zero-based, so need to adjust offset. *)
        sample2 := cycleBuf[chanParm.refPos];
        IF chanParm.refInvert THEN
          sample2 := -sample2;
        END;
        (* compensate for the source and ref having different gains. *)
        sample2 :=
          Numbers2.MulDiv( CARDINAL(sample2) + PassTypes.OffsetRawSample,
                           chanParm.top, chanParm.bottom);
        (* We have already incorporated a constant offset just above. *)
        result := sample1 - sample2 + chanParm.offset;
      ELSE
        (* whereas in this case, all offset is included right here: *)
        result := sample1 + chanParm.offset;
      END; (* if chanParm.bipolar *)

      (**** The following are (and must be) signed comparisons: *)
      IF result < PassTypes.MinRawSample THEN
        result := PassTypes.MinRawSample;
      ELSIF result > PassTypes.MaxRawSample THEN
        result := PassTypes.MaxRawSample;
      END;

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

BEGIN  (* module ForIEEGS *)
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForIEEGS. (* implementation module *)
(* CRC = 00639;100 05 28 21 21 46 *)


