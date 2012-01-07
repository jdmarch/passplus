IMPLEMENTATION MODULE PDDExport;
(*
Copyright (c) Delta Software, 1993-1997. All rights reserved.
System:     PASS PLUS
Last Edit:  September 18, 1998 10:21PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Export dig data
	Switch : /SBINEXP - signed binary export.

Revision History:
  March 21-22, 1993 - new. Outputs to smooth file path, extension .EXP.
    Appends to existing file of that name.
  April 13, 1993 - add digChan param to ExportChunk, to remove
    dependency on DigScope0 and DTMonSpecs.
  July 14, 1994 - export filenames now in a VirtualArray, avoid huge
    overallocation because of larger MaxChanNum now.
  July 20, 1994 - ExportChunk return false if export file error,
    instead of aborting.
  March 7, 1995 - add type FormatEnum, and param "format", to support
    binary export also. Add error messages to all error returns.
  March 21, 1996 - fix bug: binary export scaling factor is too high
    by a factor of DecPrescale = 1000.
  March 7, 1997 - fix bug: var filename is uninitialized in BeginBinary.
  August 9-10, 1997 - add format enum NamedBinaryFormat, to support multiple
    binary exports within the same group. Add proc SpecifyFormat,
    and remove format param from proc ExportChunk.
    Move vars previouslyOpened & contiguous from global to within proc
    ExportChunk (this seems to have been accidental; no effect, but bad style).
	September 15, 1998 - add switch /SBINEXP for SignedBinaryExport
	September 18, 1998 - use new CTI.calibOffset for text output.
*)
IMPORT SYSTEM;
IMPORT FileIO, StringIO, StrEdit, M2Strings, LowLevel, Numbers, PosUtils;
IMPORT Environ2, Numbers2, FileModes, OvlTermProc, PassError, StrEdit2,
	OsInterface;
IMPORT PassTypes, DTChannels, DTConfig, VirtArrays;

CONST
  SampDec = 3;               (* won't use all decs if needed for hi order *)
  DecPrescale = 1000.0;   (* 10^SampDec *)
  NumWidth  = 8;
  TextExtension   = ".EXP";
  BinaryExtension = ".EXB";
  TimeDec = 3;

TYPE
  ExportChannelInfo =
    RECORD
      ECI :                  (* shorthand *)
        RECORD
          scale     : REAL;  (* actually = scale factor * DecPrescale *)
					offset    : REAL;  (**** Still only used for text export. *)
          handle    : CARDINAL;
          format    : FormatEnum;
          lastChunk : PassTypes.ChunkNumber;
        END; (* record  *)
    END; (* record  *)

VAR
  exportChanInfo : ARRAY PassTypes.ChannelRange OF ExportChannelInfo;
  exportFilenames : VirtArrays.VirtualArray;
  globalFormat : FormatEnum;
  globalNameRoot : NameRootType;
	signedBinaryExport : BOOLEAN;


PROCEDURE CloseHandle( VAR handle : CARDINAL);
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  erms := FileIO.CloseHandle( handle);
  handle := 0;
END CloseHandle;


PROCEDURE CloseFiles;
  VAR
    chan : CARDINAL;
BEGIN
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH exportChanInfo[chan] DO
      IF ECI.handle # 0 THEN
        CloseHandle( ECI.handle);
      END;
    END;
  END;
  VirtArrays.Dispose( exportFilenames);
END CloseFiles;


PROCEDURE Init;
  (* Must be called while ChanTemp is still available.
    Don't open or even check output files here, since usually unused.
  *)
  VAR
    chan : CARDINAL;
    chanTemp : DTChannels.ChannelTempInfoType;
    filename : PassTypes.LongFileName;
BEGIN
	signedBinaryExport := OsInterface.CheckCommandLine("/SBINEXP") ;
  VirtArrays.New( exportFilenames, PassTypes.MaxChanNum);
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH exportChanInfo[chan] DO
      ECI.handle := 0;
      WITH DTChannels.CHI.ChannelInfo[chan] DO  (* shorthand OCH *)
        IF OCH.saveDigData THEN
          DTChannels.GetChanTemp( chan, chanTemp);
          filename := chanTemp.smooFileName; (* has no extension yet *)
          VirtArrays.Put( exportFilenames, chan, filename);
					(* scale is used in text output, and in the binary header.
						 offset is used in text output only. *)
          ECI.scale := DecPrescale * chanTemp.calibrateScale /
                    FLOAT( PassTypes.MaxRawSample - PassTypes.MinRawSample);
					ECI.offset := chanTemp.calibOffset * DecPrescale
							          - FLOAT(PassTypes.OffsetRawSample) * ECI.scale;
        ELSE
          ECI.scale := 0.0;
        END;
      END;
    END; (* with exportChanInfo *)
  END; (* for chan *)
  OvlTermProc.Install( CloseFiles);
END Init;


PROCEDURE SpecifyFormat( format : FormatEnum; nameRoot : NameRootType  );
  (* Call this before calling ExportChunk.
    nameRoot is only used for NamedBinaryFormat. *)
  VAR
    chan : CARDINAL;
BEGIN
  globalFormat := format;
  IF (format = NamedBinaryFormat) AND
      NOT PosUtils.Equal( nameRoot, globalNameRoot)
  THEN
    globalNameRoot := nameRoot;
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      WITH exportChanInfo[chan] DO
        IF (ECI.format = NamedBinaryFormat) AND (ECI.handle # 0) THEN
          CloseHandle( ECI.handle);
        END;
      END;
    END;
  END;
END SpecifyFormat;


PROCEDURE ExportChunk
          ( digChan          : PassTypes.ChannelRange;
            chunknum         : PassTypes.ChunkNumber;
            addr             : SYSTEM.ADDRESS
          )                  : BOOLEAN;
  (* Given the identity  and address of a chunk of digitized data,
    export each dig data point in the chunk, in the format which was
    specified in the previous call to SpecifyFormat.
    In text format, if the chunk is not the immediate successor to the
    last chunk exported from this channel, then first writes a header.
    In binary format, writes a header only at the start of the file,
    and refuses to output non-contiguous data.
    Return false if export file error.
  *)
  CONST
    BufSize = 1024;
    UpperLimit = BufSize - NumWidth - 2;
  TYPE
    PAD = POINTER TO ARRAY [0..20000] OF PassTypes.SAMPLE;
  VAR
    ptrDataLoc : PAD;         (* points to data passed in *)
    scale, offset : REAL;
    numStr : ARRAY [0..NumWidth] OF CHAR;
    chunkM1 : PassTypes.ChunkNumber;
    inIndex : CARDINAL;
    outBuf : ARRAY [0..BufSize-1] OF CHAR;
    outInx : CARDINAL;
    filename : PassTypes.LongFileName;
    info : ExportChannelInfo;          (* for this channel. *)
    bytesRemaining : CARDINAL;
    outCount : CARDINAL;
    addr2 : SYSTEM.ADDRESS;
    previouslyOpened, contiguous : BOOLEAN;
		outBufAddr : SYSTEM.ADDRESS;


  PROCEDURE InitBuf;
  BEGIN
    outInx := 0;
    outBuf := "";
  END InitBuf;


  PROCEDURE GetFilename;
    CONST
      ChanStringLength = 2; (**** Should be exported from PassTypes. *)
    VAR
      extension : ARRAY [0..4] OF CHAR;
    VAR
      chanStr : ARRAY [0..ChanStringLength] OF CHAR;
  BEGIN
    IF NOT VirtArrays.Get( exportFilenames, digChan, filename) THEN
      HALT;
    END;
    extension := BinaryExtension;
    CASE info.ECI.format OF
        TextFormat   : extension := TextExtension;
      | BinaryFormat : ;
      | NamedBinaryFormat :
          Environ2.RemoveFilenameFromPath( filename);
          StrEdit.Append( filename, globalNameRoot);
          StrEdit2.CardinalToZeroStr( digChan, ChanStringLength, chanStr);
          StrEdit.Append( filename, chanStr);
    END;
    StrEdit.Append( filename, extension);
  END GetFilename;


  PROCEDURE FileError( erms : StringIO.ErrorMessage) : BOOLEAN;
    (* Displays error msg and returns true if erms # NoError *)
  BEGIN
    IF erms = StringIO.NoError THEN
      RETURN FALSE;
    END;
    GetFilename;
    PassError.ShowDosError( "Can't write export file ", filename, erms);
    RETURN TRUE;
  END FileError;


  PROCEDURE OpenExportFile( VAR handle : CARDINAL; forceErase : BOOLEAN
                          ) : BOOLEAN;
    VAR
      access : FileModes.FileMode;
  BEGIN
    GetFilename;
    access := FileModes.RWAccess + FileModes.ShareRead;
    IF FileIO.FileExists( filename) THEN
      IF NOT (forceErase OR PassError.AskYesNo( filename,
              " (export file) already exists. Delete it and re-create it?"))
      THEN
        IF globalFormat = BinaryFormat THEN
          PassError.MessageBox2(
"Channel not exported: cannot append to pre-existing binary export file: ",
          filename);
          RETURN FALSE;
        END;
        (* append to text format file: *)
        IF FileError( FileModes.OpenWithMode( handle, filename, access)) THEN
          RETURN FALSE;
        END;
        FileIO.SetFilePtr( handle, FileIO.FromEnd, 0L);
        RETURN TRUE;
      END;
    END;
    RETURN NOT FileError( FileModes.CreateWithMode( handle, filename, access));
  END OpenExportFile;


  PROCEDURE WriteBlock( adr : SYSTEM.ADDRESS; size : CARDINAL) : BOOLEAN;
  BEGIN
    RETURN NOT FileError( FileIO.BlockWrite( info.ECI.handle, adr, size));
  END WriteBlock;


  PROCEDURE FlushBuf() : BOOLEAN;
  BEGIN
    IF (outInx > 0) AND NOT WriteBlock( SYSTEM.ADR(outBuf), outInx) THEN
      RETURN FALSE;
    END;
    InitBuf;
    RETURN TRUE;
  END FlushBuf;


  PROCEDURE HeaderString( str : ARRAY OF CHAR);
    (* no need to check if it fits; this is near beginning of buffer. *)
  BEGIN
    StrEdit.Append( outBuf, str);
    INC(outInx, M2Strings.Length(str));
  END HeaderString;


  PROCEDURE OutputNum() : BOOLEAN;
    VAR
      i : CARDINAL;
  BEGIN
    FOR i := 0 TO NumWidth-1 DO
      outBuf[outInx+i] := numStr[i];
    END; (* for i *)
    outBuf[outInx+NumWidth]   := 15C;
    outBuf[outInx+NumWidth+1] := 12C;
    INC(outInx,    NumWidth+2);
    IF outInx > UpperLimit THEN
      RETURN FlushBuf();
    END;
    RETURN TRUE;
  END OutputNum;


  PROCEDURE SaveInfo;
  BEGIN
    exportChanInfo[digChan] := info;
  END SaveInfo;


  PROCEDURE ErrorReturn() : BOOLEAN;
  BEGIN
    IF info.ECI.handle # 0 THEN
      CloseHandle( info.ECI.handle);
    END;
    SaveInfo;
    RETURN FALSE;
  END ErrorReturn;


  PROCEDURE BeginText() : BOOLEAN;
  BEGIN
    IF NOT (previouslyOpened AND contiguous) THEN
      (* Write text header. *)
      HeaderString( 15C); HeaderString( 12C);
      HeaderString("******** Time (min) = ");
      Numbers2.RealToStr(
          Numbers2.FloatLongInt( chunkM1) /
                  (FLOAT( DTConfig.COI.NFIFOBufsPerSec) * 60.0),
          TimeDec, NumWidth, TRUE, numStr);
      RETURN OutputNum();
    END;
    RETURN TRUE;
  END BeginText;


  PROCEDURE BeginBinary() : BOOLEAN;
    VAR
      (*$A-*)
      binaryHeader :
        RECORD
          time : LONGINT;
          scale: REAL;
        END;
      (*$A=*)
  BEGIN
    IF previouslyOpened THEN
      IF contiguous THEN
        RETURN TRUE;
      END;
      GetFilename;
      IF NOT PassError.AskYesNo( filename,
" contents is not adjacent to current page. Erase it and start again here?")
      THEN
        RETURN FALSE;
      END;
      CloseHandle( info.ECI.handle);     (* sets handle to 0 *)
      IF NOT OpenExportFile( info.ECI.handle, TRUE) THEN
        RETURN FALSE;
      END;
    END;
    (* Write binary header at start of file. *)
    binaryHeader.time := chunkM1 *
          VAL(LONGINT, DTChannels.CHI.ChannelInfo[digChan].OCH.nSamplesPerBuf);
    binaryHeader.scale := info.ECI.scale / DecPrescale;
    RETURN WriteBlock( SYSTEM.ADR(binaryHeader), SYSTEM.SIZE(binaryHeader))
  END BeginBinary;


BEGIN (* procedure ExportChunk *)
  InitBuf;
  info := exportChanInfo[digChan];
  scale := info.ECI.scale;   (* not used in binary export *)
  IF scale = 0.0 THEN HALT END;
	offset := info.ECI.offset; (* not used in binary export *)

  previouslyOpened := info.ECI.handle # 0;
  IF previouslyOpened AND (info.ECI.format # globalFormat) THEN
    (* user requesting different format, so close file and start fresh. *)
    CloseHandle( info.ECI.handle);     (* sets handle to 0 *)
    previouslyOpened := FALSE;
  END;

  IF NOT previouslyOpened THEN
    info.ECI.format := globalFormat;
    IF NOT OpenExportFile( info.ECI.handle, FALSE) THEN
      RETURN ErrorReturn();
    END;
  END;

  chunkM1 := chunknum - 1L;
  contiguous := info.ECI.lastChunk = chunkM1;
  IF globalFormat = TextFormat THEN
    IF NOT BeginText() THEN
      RETURN ErrorReturn();
    END;
  ELSIF NOT BeginBinary() THEN
    RETURN ErrorReturn();
  END;
  info.ECI.lastChunk := chunknum;

  WITH DTChannels.CHI.ChannelInfo[digChan] DO  (* shorthand OCH *)
    addr2 := addr + OCH.splitBufOffset;
    IF globalFormat = TextFormat THEN
      ptrDataLoc := PAD( addr2);        (**** COERCION *)
      FOR inIndex := 0 TO OCH.nSamplesPerBuf-1 DO
        Numbers2.RealToStr( FLOAT(ptrDataLoc^[ inIndex])  * scale + offset,
                            SampDec, NumWidth, FALSE, numStr);
        IF NOT OutputNum() THEN
          RETURN ErrorReturn();
        END;
      END;
      IF NOT FlushBuf() THEN
        RETURN ErrorReturn();
      END;

    ELSE
      (* binary format; copy FIFO buffer to output buffer, to avoid possible
        data corruption due to writing from EMS.
      *)
      bytesRemaining := OCH.nSamplesPerBuf *  SYSTEM.SIZE( PassTypes.SAMPLE);
      REPEAT
        outCount := Numbers.Min( BufSize, bytesRemaining);
        LowLevel.Move( addr2, SYSTEM.ADR(outBuf), outCount);
				IF signedBinaryExport THEN
					outBufAddr := SYSTEM.ADR(outBuf);
					FOR outInx := 0 TO outCount DIV SYSTEM.SIZE( PassTypes.SAMPLE) -1 DO
						outBufAddr^ :=
							SYSTEM.WORD( INTEGER(outBufAddr^) - PassTypes.OffsetRawSample);
						INC(outBufAddr, 2);
					END; (* for *)
				END; (* if *)
        IF NOT WriteBlock( SYSTEM.ADR(outBuf), outCount) THEN
          RETURN ErrorReturn();
        END;
        INC( addr2, outCount);
        DEC(bytesRemaining, outCount);
      UNTIL bytesRemaining = 0;
    END;
  END;
  SaveInfo;
  RETURN TRUE;
END ExportChunk;

END PDDExport. (* implementation module *)
(* CRC = 07344; 98 09 18 22 21 24 *)