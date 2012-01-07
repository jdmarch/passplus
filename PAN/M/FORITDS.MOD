IMPLEMENTATION MODULE ForITDS;
(*
Copyright (c) Delta Software, 1991-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  May 28, 2000 9:24PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Foreign Input - TDS
  The TDS file consists of a 20-char ASCII header, followed by a large
  number of what I call cycles. Each cycle contains the same interleaved pattern
  of 1-byte samples. The cycles occur every 0.1 sec.
  This module treats the file as being composed of a header and a bunch of
  same-size blocks, each containing an even number of cycles. The tail end
  of the file, which does not fill a "block", is ignored.

Revision History:
  December 30, 1991 - new; same procs as DTDigIO1; different method.
    Quick and dirty for now, not very efficient access method.
  January 6, 1992 - small bug fix.
  November 11-15, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use GetChanTemp CTI instead of CHT.
  January 11, 1993 - intialize new var DTDigIO.ParallelAccess.
  February 14, 1995 - error message, not abort, when error reading file.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 19, 1995 - GetPos and ReadData return false when file error,
    not ask user whether to abort.
  May 28, 2000 - add LFN support for dig file access.
*)

FROM SYSTEM IMPORT ADDRESS, BYTE;
IMPORT FileIO, M2Strings, StringIO, PosUtils, StrEdit;
IMPORT FileModes, StrEdit2;
IMPORT DTChannels, DTConfig, OvlTermProc, PassError, PassTypes, DTDigIO;

CONST
  TableSize = 20;
  FileHeaderSize = 20;
  FileHeaderSizeLong = VAL(LONGINT, FileHeaderSize);
  CycleLength = 145;
  CycleLengthLong = VAL(LONGINT, CycleLength);
  SampleMultiplier = 16;     (* TDS is only 8 bits, PASS is 12. *)

TYPE
  Table = ARRAY [0..TableSize-1] OF CARDINAL; (* pos of samps in cycle *)
  LookupInfo =
    RECORD
      LUI:                   (* shorthand *)
      RECORD
        perCycle : CARDINAL; (* number of samples per cycle *)
        perBuf   : LONGINT; (* samples per buffer *)
        table    : Table;
        samplesInFile : LONGINT;
      END; (* record  *)
    END; (* record  *)
  CycleType = ARRAY [0..CycleLength-1] OF BYTE;
  PCycleType = POINTER TO CycleType;


VAR
  chanInfo : ARRAY PassTypes.ChannelRange OF LookupInfo;
  fileName: PassTypes.LongFileName;
  fileHandle : CARDINAL;
  maxChan    : CARDINAL;
  readBuf, readBuf1, readBuf2 : ADDRESS;
  posInBuf1, posInBuf2 : LONGINT;
  buf1 : BOOLEAN;            (* buf1 most recently used? *)
  bufBytes   : CARDINAL;
  bufBytesLong : LONGINT;

PROCEDURE InitLookup;
  (* Initialize fields table and perCycle in the lookup table; these *)
  (* describe TDS's staggered channel layout. *)
  (* Note: TDS numbers their channels 1-16; we number then 0-15. *)
  (* Local proc, called by InitDigFiles. *)
  VAR
    chan, i : CARDINAL;
    pattern, pattern4 : ARRAY [0..150] OF CHAR;
    ch : CHAR;
BEGIN
  pattern := "012301234567801230123456789a";
  StrEdit2.Concat4(pattern,  pattern, pattern, pattern, pattern4);
  StrEdit2.Concat4(pattern4, pattern, "bcdef", "", pattern);
  IF M2Strings.Length(pattern) # CycleLength THEN
    HALT;                    (* diagnostic only *)
  END; (* if M2Strings.Length *)
  FOR chan := 0 TO maxChan DO
    chanInfo[chan].LUI.perCycle := 0;
  END; (* for chan *)
  FOR i := 0 TO CycleLength -1 DO
    ch := pattern[i];
    IF PosUtils.IsNumericChar(ch) THEN
      chan := ORD(ch) - ORD('0');
    ELSE
      chan := ORD(ch) - ORD('a') + 10;
    END; (* if PosUtils.IsNumericChar *)
    WITH chanInfo[chan] DO
      LUI.table[LUI.perCycle] := i;
      INC(LUI.perCycle);
    END; (* with chanInfo *)
  END; (* for i *)
END InitLookup;


PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files, and initializes one buffer per dig channel. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)
  (* This routine will be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data. *)
  VAR
    channel : PassTypes.ChannelRange;
    access  : FileModes.FileMode;
    cyclesPerBuf : CARDINAL;
    blocksInFile : LONGINT;
    chan    : CARDINAL;
    fileError : StringIO.ErrorMessage;
    CTI : DTChannels.ChannelTempInfoType;
BEGIN
  maxChan := PassTypes.MaxChanNum;
  InitLookup;
  (* All buffers are the same size; typically 2K, but user-defined. *)
  cyclesPerBuf := DTConfig.COI.DigFileBufSize DIV CycleLength;
  bufBytes := cyclesPerBuf * CycleLength;
  bufBytesLong := VAL(LONGINT, bufBytes);

  OvlTermProc.AllocateAuto( readBuf1, bufBytes, "dig read buffer 1");
  OvlTermProc.AllocateAuto( readBuf2, bufBytes, "dig read buffer 2");
  posInBuf1 := -1L;
  posInBuf2 := -1L;
  buf1      := FALSE;

  OvlTermProc.Install( CloseDigFile);
  access := FileModes.ReadAccess + FileModes.ShareRead;

  DTChannels.GetChanTemp( DTChannels.CHI.ChanNums[0], CTI);
  M2Strings.Concat( CTI.digFileName, DTConfig.COI.ForeignFile, fileName);

  fileError := FileModes.OpenWithModeLFN( fileHandle, fileName, access);
  IF fileError  # StringIO.NoError THEN
    fileHandle := 0;
    PassError.MessageBox2( "Can't open digitization file ", fileName);
    RETURN FALSE;
  END; (* if CreateFile *)
  blocksInFile := ( FileIO.FileLength( fileHandle) - FileHeaderSizeLong ) DIV
               bufBytesLong;
  FOR chan := 0 TO maxChan DO
    WITH chanInfo[chan] DO
      LUI.perBuf := VAL(LONGINT, LUI.perCycle) * VAL(LONGINT, cyclesPerBuf);
      LUI.samplesInFile := blocksInFile * LUI.perBuf;
    END; (* with chanInfo *)
  END; (* for chan *)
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

  FileIO.SetFilePtr( fileHandle, FileIO.FromStart, posWanted);
  erms := FileIO.BlockRead(fileHandle, readBuf, bufBytes);
  IF (erms # StringIO.NoError) AND (erms # StringIO.PartialRead) THEN
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.ShowDosError( "Error reading TDS data file ", fileName ,erms);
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
  VAR
    ok : BOOLEAN;
    maxCount : LONGINT;
    localTable : Table;
    localPerCycle : CARDINAL;
    lastCycleOffset : CARDINAL; (* offset of start of last cycle in buffer. *)
    outIndex  : CARDINAL;
    cycleAddress, byteAddress : ADDRESS;
    cycleNumInBuf, indexInCycle, countInBuf : CARDINAL;
    posWanted : LONGINT;
    pcycle : PCycleType;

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
    END; (* if VAL *)
    posWanted := (sampPos DIV LUI.perBuf) * bufBytesLong + FileHeaderSizeLong;
    IF NOT GetPos(posWanted) THEN
      count := 0;
      RETURN FALSE;
    END;
    lastCycleOffset := readBuf.OFFSET + (bufBytes - CycleLength);
    localPerCycle := LUI.perCycle;
    localTable := LUI.table;
    countInBuf := VAL(CARDINAL, sampPos MOD LUI.perBuf);
  END; (* with chanInfo *)
  cycleNumInBuf := countInBuf DIV localPerCycle;
  indexInCycle  := countInBuf MOD localPerCycle;
  cycleAddress := readBuf + cycleNumInBuf * CycleLength;
  pcycle := PCycleType( cycleAddress);

  (* requires full buffer, with cycleAddress and indexInCycle set. *)
  FOR outIndex := 0 TO count-1 DO
    (**** inefficient but relatively clear retrieval of interleaved samples. *)
    IF indexInCycle >= localPerCycle THEN
      IF cycleAddress.OFFSET >= lastCycleOffset THEN
        INC(posWanted, bufBytes);
        IF NOT GetPos(posWanted) THEN
          count := outIndex;
          RETURN FALSE;
        END;
        lastCycleOffset := readBuf.OFFSET + (bufBytes - CycleLength);
        cycleAddress := readBuf;
      ELSE
        INC(cycleAddress, CycleLength);
      END; (* if cycleAddress.OFFSET *)
      pcycle := PCycleType( cycleAddress);
      indexInCycle := 0;
    END; (* if indexInCycle *)
    dest^[outIndex] := ORD( pcycle^[localTable[indexInCycle]]) *
                       SampleMultiplier;
    INC(indexInCycle);
  END; (* for outIndex *)
  RETURN ok;
END ReadData;

BEGIN  (* module ForITDS *)
  DTDigIO.ParallelAccess := TRUE;
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFile;
END ForITDS. (* implementation module *)
(* CRC = 31661;100 05 28 21 24 44 *)
