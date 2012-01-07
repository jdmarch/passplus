IMPLEMENTATION MODULE ForICNS2;
(*
Copyright (c) Delta Software, 1991-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:21PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - CNS SleepLab 200

  **** This version only reads file segment 0 (normally this is all
  ***  that there is).

  Developed for Highland Drive (Pittsburgh) VAMC (Nofzinger, Van Kamen),
  using information supplied by Leslie Scharpen, Sr. Software Engineer,
  Aequitron Medical (Plymouth, MN, 800-497-4979, fax 612-557-8200) to
  Bob Gismondi.

  There are three foreign files to be considered. All three are assumed
  to have be in the same subdirectory; they have the same filename, but
  different extensions.

  Relevant fields are listed here; see Aequitron docs for full layout.

  1. filename.MON (montage file)
  ---------------
  Note: M = 74 * channel number
  Offset  Size
  ------  ----
  44      2   Number of channels (up to 32?)
  60+M    2   Data type: 0800x + ?, where ? is defined as follows (decimal):
              1 EEG; 2 EOG; 3 EMG; 4 Resp flow; 5 ECG; 6 Intercostal EMG;
              7 NPT; 10 Resp effort; 11 pulse; 12 pH; 13 Temp;
              14 snore; 15 generic DC; 16 CPAP; 17 Position; 18 Activity;
              19 BiPAP flow; 20 Tidal volume; 21 Pulm effort; 22 Heart rate;
              23 Resp effort sum; 24 CO2 flow.
              or 2008x for O2 sat...
  74+M    2   Sample rate (usually 64 or 128)
  90+M    2   Gain (in sample, is 22 for EEG/EOG, 24 for EMG. Meaning?)
              ("The SleepLabs have the ability to reduce the signal strength
              for each channel as it enters the system. Some AC signals could
              exceed the digitizer's voltage range and need to be attenuated
              before entering the digitizer. The 'gain' is the amount of
              reduction that the signal received.")

  (Only sample rate is used). Total filesize = 2428 bytes.

  Note: 4/13/97 - channel numbers need not be consecutive. In at least one
  test file, there are 9 consecutive channels, then SaO2 in channel 24.

  2. filename.IDX (index to raw data file)
  ---------------
  Note: M = 10 * file segment number
  Offset  Size
  ------  ----
  4       2   Number of file segments
  8+M     4   Byte index of file segment (0 for segment 0)
  12+M    4   Number of records (seconds) in segment
  16+M    2   Size of each record (bytes per segment)

  Only file segment 0 is accessed now. Total filesize = 2048 bytes.

  "Multiple file segments may be created during the recovery of data
  acquisition after a system crash. The purpose... is to keep the first
  record of a segment at the beginning of a sector... Otherwise, records
  could be out of sequence or not synchronized." (recording to WORM, where
  a sector, once written, could not be filled in later).


  3. filename. (no extension; raw data file)
  ------------
  Assuming just one file segment:

  The data file itself consists of a stream of samples. First come all
  the samples for the 1st second for the first channel. Then come all the
  samples for the 1st second for the second channel, up to the last channel.
  We call this data the 1st sec's "cycle" of data. This is followed by
  the 2nd sec's cycle, etc.

  (The first second is calibration, see below; by default it is considered
  to be a header, not data and not part of the first block.)

  This module treats the file as being composed of a bunch of same-size
  blocks, each containing an integer number of cycles (secs). The tail end
  of the file, which does not fill a cycle, is ignored.

  Samples: The samples are allegedly 16 bits signed. However the sample data
  all fit in 15 bits, except as noted below (in the first 1 sec of data).
  Because the samples are 15-bit, the bottom 3 bits must be dropped to use
  in Pass Plus.

  A few samples in the first cycle (second) are sometimes outside of
  this 15-bit range.

  The first cycle (1 second) appears to be calibration. For each channel,
  the first sample in the first cycle is D527H. This is followed by about
  1/8 seconds of what appears to be baseline calibration. The rest of the
  first cycle is a 16 Hz square wave which appears to be about 30 uV ptp.
  It appears that the amps are being dynamically adjusted to make the square
  wave go from F0F0H to 0F0FH (which are the modal sample values during
  this calibration cycle).

  However Aequitron doesn't appear to be aware of this signal as of 10/4/96.

  Some calib samples (usually the last sample before a transition)
  are different (especially in the first (EEG) channel in the test file)
  probably from amp noise but perhaps part of some deeper plan. Some of these
  samples are outside the 15-bit data range; the only such in the file.

  switches
    /CNSCAL will treat the calib as part of the signal so you can see it
    on screen. Otherwise, treat it as a header.

    /CNS16 will use the full 16-bit range of the data. In this case,
    the bottom 4 bits (not 3) are dropped, and the interpretation of
    full-scale range will change accordingly. (I.e. if you run normal 15-bit
    data with this switch, they will be measured at half their previous
    amplitude.)

Revision History:
  September 6-10, 1996 - new. Modeled on FORISNT.MOD.
    Only accesses 1 file segment.
    Assumes samples are 15 bits; scales them down to 12 bits.
  September 25-26, 1996 - the file has an undefined tail, so must use the
    number of seconds field in the index file.
    Use all complete cycles (seconds), not just all full blocks.
    By default, don't consider 1-sec calib to be data (use /CNSCAL switch
    to consider it as data).
  October 8-9, 1996 - update comments. Add /CNS16 switch.
  April 13-14, 1997  - allow for nonconsecutive CNS channel numbers (BROWGE_3
    has 9 consecutive channels, then nothing until SaO2 in chan 24).
    (Changes are in procs ValidateEachCNSChannel & ValidateEachPassChannel.)
  May 28, 2000 - add LFN support for dig file access.
*)
FROM SYSTEM IMPORT ADDRESS, ADR, BYTE, SIZE;
IMPORT FileIO, M2Strings, StringIO, StrConv;
IMPORT FileModes, Environ2, OsInterface;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  DigFileExtension    = "";
  MontageFileExtension= "MON";
  IndexFileExtension  = "IDX";

  FirstCNSChanNum = 0;
  MaxCNSChanNum = 31;
  BytesPerSample = 2;


  MinCNSSample = -16*1024;
  MaxCNSSample =  -(MinCNSSample+1);
  ScalerCNStoPass = 8;       (**** Non-portable? *)

  MinCNS16Sample = INTEGER(8000H);
  ScalerCNS16toPass = 16;

  MinSegNum = 0;
  MaxSegNum = 9;

  DigFileMode = FileModes.ReadAccess + FileModes.ShareRead;

TYPE
  LookupInfo =
    RECORD LUI: RECORD
      perCycle : CARDINAL; (* samples per cycle *)
      posInCycle : CARDINAL; (* starting position in cycle *)
      perBuf   : LONGINT; (* samples per buffer *)
      samplesInFile : LONGINT;
    END; END;

  (*$A-*)
  MontageFileContents =
    RECORD MFC : RECORD
      dum1 : ARRAY [1..44] OF BYTE;
      numChannels : CARDINAL;
      dum2 : ARRAY [1..14] OF BYTE;
      chans : ARRAY [FirstCNSChanNum..MaxCNSChanNum] OF
        RECORD OMC : RECORD
          typeNum : CARDINAL;
          dum3 : ARRAY [1..12] OF BYTE;
          sampleRate : CARDINAL;
          dum4 : ARRAY [1..14] OF BYTE;
          gain : CARDINAL;
          dum5 : ARRAY [1..42] OF BYTE;
        END; END;
    END; END;
  (*$A=*)
  (*$A-*)
  IndexFileContents =
    RECORD IFC : RECORD
      dum1 : ARRAY [1..4] OF BYTE;
      numSegments : CARDINAL;
      dum2 : ARRAY [1..2] OF BYTE;
      segs : ARRAY [MinSegNum..MaxSegNum] OF
        RECORD OSG : RECORD
          offset  : LONGINT;
          numRecs : LONGINT;
          recSize : CARDINAL;
        END; END;
    END; END;
  (*$A=*)


VAR
  chanInfo : ARRAY PassTypes.ChannelRange OF LookupInfo;
  fileName: PassTypes.LongFileName;
  digFileHandle : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;
  bytesPerCycle : CARDINAL;
  totalSamplesPerSecond : CARDINAL;
  secondsInRecord : LONGINT;
  FileHeaderSizeLong : LONGINT;
  CNS15 : BOOLEAN;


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


PROCEDURE OpenFile( extension : ARRAY OF CHAR; VAR handle : CARDINAL) : BOOLEAN;
BEGIN
  Environ2.RemoveExtension( fileName);
  Environ2.DefaultExtension( fileName, extension);
  IF NOT FileOpOK( FileModes.OpenWithModeLFN( handle, fileName, DigFileMode),
                   "Cannot open SleepLab file ", fileName)
  THEN
    handle := 0;
    RETURN FALSE;
  END;
  RETURN TRUE;
END OpenFile;


PROCEDURE CloseFile( VAR handle : CARDINAL);
  VAR
    dumbool : BOOLEAN;
BEGIN
  dumbool := FileOpOK( FileIO.CloseHandle( handle), "Cannot close CNS file ",
                       fileName);
END CloseFile;


PROCEDURE ReadFile( handle : CARDINAL; VAR buffer : ARRAY OF BYTE) : BOOLEAN;
  VAR
    ok : BOOLEAN;
BEGIN
  ok:= FileOpOK( FileIO.BlockRead( handle, ADR(buffer), SIZE(buffer)),
                  "Cannot read CNS file ", fileName);
  CloseFile( handle);
  RETURN ok;
END ReadFile;


PROCEDURE ProcessMontageFile() : BOOLEAN;
  (* Validates montage file.
    Computes LUI.perCycle and LUI.posInCycle.
  *)
  VAR
    montageFileHandle : CARDINAL;
    montageContents : MontageFileContents;


  PROCEDURE CorruptedMontageFile( msg : ARRAY OF CHAR);
  BEGIN
    PassError.MessageBox4("CNS montage file, ", fileName,
      ", has been corrupted: ", msg);
  END CorruptedMontageFile;


  PROCEDURE ValidateEachCNSChannel() : BOOLEAN;
    CONST
      MaxFreqTot = MAX(CARDINAL) DIV BytesPerSample;
    VAR
      chan, passChan : CARDINAL;
      freqTot, thisFreq : CARDINAL;
      chanCount : CARDINAL;
  BEGIN
    passChan := PassTypes.MinChanNum;
    freqTot := 0;
    chanCount := 0;
    WITH montageContents DO  (* shorthand MFC *)
      FOR chan := FirstCNSChanNum TO MaxCNSChanNum DO
        thisFreq := MFC.chans[chan].OMC.sampleRate;
        WITH chanInfo[ passChan] DO
          LUI.perCycle := thisFreq;
          LUI.posInCycle := freqTot * BytesPerSample;
        END;
        INC(passChan);
        IF thisFreq # 0 THEN
          INC(chanCount);
          IF MaxFreqTot - freqTot < thisFreq THEN
            CorruptedMontageFile("Impossibly high sample rates are listed");
            RETURN FALSE;
          END; (* if *)
          INC( freqTot, thisFreq);
        END; (* if *)
      END; (* for *)
      IF MFC.numChannels # chanCount THEN
        CorruptedMontageFile(
          "'Number of active channels' does not match CNS channel definitions");
        RETURN FALSE;
      END; (* if *)
    END; (* with *)
    totalSamplesPerSecond := freqTot;
    (* All buffers are the same size: user-defined, but integer seconds. *)
    bytesPerCycle := totalSamplesPerSecond * BytesPerSample;
    RETURN TRUE;
  END ValidateEachCNSChannel;


  PROCEDURE ValidateEachPassChannel() : BOOLEAN;
    VAR
      chan : PassTypes.ChannelRange;
      chanstr, freqstr : ARRAY [0..5] OF CHAR;
      CNSFreq : CARDINAL;
  BEGIN
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH *)
        IF OCH.inUse THEN
          StrConv.CardinalToStr( chan, 1, chanstr);
          CNSFreq := chanInfo[chan].LUI.perCycle;
          IF (chan - PassTypes.MinChanNum > MaxCNSChanNum - FirstCNSChanNum) OR
             (CNSFreq = 0)
          THEN
            PassError.MessageBox3(
              "PASS channel ", chanstr,
              " is not allowed; it is not in use in this CNS data file");
            RETURN FALSE;
          END; (* if *)
          IF OCH.sampleFreq # CNSFreq THEN
            StrConv.CardinalToStr( CNSFreq, 1, freqstr);
            PassError.MessageBox4(
              "Sampling frequency in PASS channel ", chanstr,
              " does not match the sample frequency in the CNS data file: ",
              freqstr);
            RETURN FALSE;
          END;
          (**** Omit LastName check, b/c it may actually be a user-defined
           ***  label, not the real last name. Also it's easier (one less CNS
           ***  file to read).
            DTChannels.GetChanTemp(chan, CHT);
            StrEdit.CAPstr( CHT.subjectLabel);
            IF NOT PosUtils.Equal( CNSLastName, CHT.subjectLabel) THEN
              PassError.MessageBox4(
                "Subject last name in PASS channel ", chanstr,
                " does not match the last name in the CNS case file: ",
                CNSLastName);
              RETURN FALSE;
            END;
          **)
        END; (* if OCH.inUse *)
      END; (* with DTChannels.CHI.ChannelInfo *)
    END; (* for chan *)
    RETURN TRUE;
  END ValidateEachPassChannel;

BEGIN
  RETURN
    OpenFile( MontageFileExtension, montageFileHandle) AND
    ReadFile( montageFileHandle, montageContents) AND
    ValidateEachCNSChannel() AND
    ValidateEachPassChannel();
END ProcessMontageFile;


PROCEDURE ProcessIndexFile() : BOOLEAN;
  VAR
    indexContents : IndexFileContents;
    indexFileHandle : CARDINAL;

  PROCEDURE ValidateIndexFile() : BOOLEAN;
  BEGIN
    WITH indexContents DO    (* shorthand IFC *)
      IF (IFC.numSegments # 1) THEN
        PassError.MessageBox4(
          "The CNS system crashed during this recording. Pass Plus will only ",
          "read the data which was recorded before the crash. Please contact ",
          "Delta Software for information about accessing the remainder of ",
          "the recording");
        RETURN FALSE;
      END;
      WITH IFC.segs[MinSegNum] DO      (* shortcut OSG *)
        IF OSG.offset # 0L THEN
          PassError.MessageBox2(
            "Please contact Delta Software. ",
            "Unexpected offset value in CNS index file");
          RETURN FALSE;
        END;
        IF OSG.recSize # bytesPerCycle THEN
          PassError.MessageBox2(
            "Please contact Delta Software. ",
            "Record size in CNS index file does not match CNS montage file");
          RETURN FALSE;
        END;
        secondsInRecord := OSG.numRecs;
      END;
    END; (* with indexContents *)
    RETURN TRUE;
  END ValidateIndexFile;

BEGIN
  RETURN
    OpenFile( IndexFileExtension, indexFileHandle) AND
    ReadFile( indexFileHandle, indexContents) AND
    ValidateIndexFile();
END ProcessIndexFile;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files, and initializes one buffer per dig channel. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)
  VAR
    cyclesPerBuf : CARDINAL;
    cyclesInFile : LONGINT;
    chan    : CARDINAL;
    CTI : DTChannels.ChannelTempInfoType;
BEGIN
  DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
  M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);

  IF NOT (ProcessMontageFile() AND ProcessIndexFile()) THEN
    RETURN FALSE;
  END;

  IF OsInterface.CheckCommandLine( "/CNSCAL") THEN
    FileHeaderSizeLong := 0L;     (* treat 1-sec calib as data *)
  ELSE
    FileHeaderSizeLong := VAL(LONGINT, bytesPerCycle);
    DEC(secondsInRecord);
  END;

  CNS15 := OsInterface.CheckCommandLine( "/CNS15");

  cyclesPerBuf := DTConfig.COI.DigFileBufSize DIV bytesPerCycle;
  IF cyclesPerBuf = 0 THEN
    INC(cyclesPerBuf);
  END;

  bufBytes := cyclesPerBuf * bytesPerCycle;
  bufBytesLong := VAL(LONGINT, bufBytes);

  OvlTermProc.AllocateAuto( readBuf1, bufBytes, "dig read buffer 1");
  OvlTermProc.AllocateAuto( readBuf2, bufBytes, "dig read buffer 2");
  posInBuf1 := -1L;
  posInBuf2 := -1L;
  buf1      := FALSE;

  OvlTermProc.Install( CloseDigFile);

  IF NOT OpenFile( DigFileExtension, digFileHandle) THEN
    RETURN FALSE;
  END;
  (* For sample file:
    bytes in file: 17 215 488
    bytes per second: 640
    seconds per block: 3
    bytes per block: 1920
    blocks in file: 8966.4
    full blocks in file: 8966 = 26898 seconds = 896.6 pages
    bytes in full blocks: 17 214 720
    But number of records in header: 26867: 31 seconds less.
  *)
  cyclesInFile :=
      ( FileIO.FileLength( digFileHandle) - FileHeaderSizeLong ) DIV
      VAL(LONGINT, bytesPerCycle);
  IF cyclesInFile > secondsInRecord THEN
    cyclesInFile := secondsInRecord;   (* don't analyze undefined tail if any *)
  END;
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH chanInfo[chan] DO
      LUI.perBuf := VAL(LONGINT, LUI.perCycle) * VAL(LONGINT, cyclesPerBuf);
      LUI.samplesInFile := VAL(LONGINT, LUI.perCycle) * cyclesInFile;
    END;
  END;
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
  RETURN chanInfo[chan].LUI.samplesInFile;
END NSamplesInFile;


PROCEDURE GetPos( posWanted : LONGINT) : BOOLEAN;
  (* Get the required buffer; read it only if necessary. *)
  (* Local proc, called by ReadData. *)
  VAR
    erms     : StringIO.ErrorMessage;
BEGIN
  IF posInBuf1 = posWanted THEN
    buf1 := TRUE;
    readBuf := readBuf1;
    RETURN TRUE;
  END;
  IF posInBuf2 = posWanted THEN
    buf1 := FALSE;
    readBuf := readBuf2;
    RETURN TRUE;
  END;

  (* need to read it from disk. Read into least recently used buffer. *)
  buf1 := NOT buf1;
  IF buf1 THEN
    posInBuf1 := posWanted;
    readBuf   := readBuf1;
  ELSE
    posInBuf2 := posWanted;
    readBuf   := readBuf2;
  END;

  FileIO.SetFilePtr( digFileHandle, FileIO.FromStart, posWanted);
  erms := FileIO.BlockRead(digFileHandle, readBuf, bufBytes);
  IF (erms # StringIO.NoError) AND (erms # StringIO.PartialRead) THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading CNS data file ", fileName, erms);
    RETURN FALSE;
  END;
  RETURN TRUE;
END GetPos;


PROCEDURE ReadData
          (   chan           : PassTypes.ChannelRange;(* channel to read. *)
              sampPos        : PassTypes.SampleCount;  (* samp # in file (0+)*)
          VAR count          : CARDINAL;          (* num samples to read. *)
              dest           : PassTypes.PSamples (* output pointer. *)
          )                  : BOOLEAN;           (* data read ok. *)
  (* Read samples from the digitization file. *)
  (* If ReadData returns false, then count will be smaller upon return, *)
  (* indicating the actual # samples that were obtained. *)
  (* For convenience, we only consider the file to extend as far as its *)
  (* last full block. *)
  (* **** 8/94 Assuming that each call to ReadData will only access
     ***  data within a single cycle (valid assumption in fact because
     ***  a cycle is a second and calling modules (pan and pdd) only
     ***  read a fifobuf at a time, and fifobufs never cross 1-sec boundaries.
     ***  But not very robust for the future; when I generalize foreign
     ***  file access, I'll want to be able to concatenate data from
     ***  several cycles in one call of ReadData (as we now can with most
     ***  foreign file modules, of necessity).
   *)
  VAR
    ok : BOOLEAN;
    maxCount : LONGINT;
    localPerCycle : CARDINAL;
    localPosInCycle : CARDINAL;
    cycleAddress : ADDRESS;
    cycleNumInBuf, indexInCycle, countInBuf : CARDINAL;
    posWanted : LONGINT;
    pData : PassTypes.PSamples;
    sample : PassTypes.SAMPLE;
    ii : CARDINAL;

BEGIN
  WITH chanInfo[chan] DO   (* LUI shorthand *)
    maxCount := LUI.samplesInFile - sampPos;
    IF maxCount <= 0L THEN
      count := 0;
      RETURN FALSE;
    END; (* if maxCount *)
    IF VAL(LONGINT, count) > maxCount THEN
      count := VAL(CARDINAL, maxCount);
      ok := FALSE;
    ELSE
      ok := TRUE;
    END;
    posWanted := (sampPos DIV LUI.perBuf) * bufBytesLong + FileHeaderSizeLong;
    IF NOT GetPos(posWanted) THEN
      count := 0;
      RETURN FALSE;
    END;

    localPerCycle := LUI.perCycle;
    localPosInCycle := LUI.posInCycle;
    countInBuf := VAL(CARDINAL, sampPos MOD LUI.perBuf);
  END; (* with *)
  cycleNumInBuf := countInBuf DIV localPerCycle;
  indexInCycle  := countInBuf MOD localPerCycle;
  IF indexInCycle + count > localPerCycle THEN
    (**** see asterisked note at start of procedure. Assume is all in 1 cycle. *)
    PassError.FatalError1("Logic error 1 in ForiCNS2");
  END;
  cycleAddress := readBuf + cycleNumInBuf * bytesPerCycle;
  pData := PassTypes.PSamples( cycleAddress + localPosInCycle +
                               indexInCycle*BytesPerSample);
  IF CNS15 THEN
    FOR ii := 0 TO count-1 DO
      sample := pData^[ii];
      IF sample < MinCNSSample THEN
        sample := MinCNSSample;
      ELSIF sample > MaxCNSSample THEN
        sample := MaxCNSSample;
      END;
      (*$R-*)
      dest^[ii] := (sample - MinCNSSample) DIV ScalerCNStoPass; (**** Non-portable *)
      (*$R=*)
    END; (* for ii *)
  ELSE
    FOR ii := 0 TO count-1 DO
      sample := pData^[ii];
      (*$R-*)
      dest^[ii] := INTEGER(
                     CARDINAL(sample - MinCNS16Sample) DIV
                     ScalerCNS16toPass
                   ); (**** Non-portable *)
      (*$R=*)
    END; (* for ii *)
  END; (* if CNS16 *)
  RETURN ok;
END ReadData;

BEGIN  (* module ForICNS2 *)
  digFileHandle := 0;
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForICNS2. (* implementation module *)
(* CRC = 32328;100 05 28 21 21 08 *)
