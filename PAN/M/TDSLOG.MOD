MODULE TDSLog;
(*
System:     PASS PLUS
Last Edit:  January 7, 1992 7:10 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Read TDS log file, which contains, among other things, the visually
  scored sleep stage for each 30-second epoch.

  Usage: TDSLOG infile outfile
  infile is a TDS .LOG file
  outfile is a text file. *** Later, should make it be a dbase file.

  Log file format for Event/Stage Record:
    32 bytes/record; record 0 not used.

  typedef struct EventLog
	  {
	  unsigned char pgMarker;
	  unsigned char  Stage;
	  unsigned char  Event1;
	  unsigned char  Event2;
	  unsigned char  Event3;
	  unsigned char  Pos;
	  unsigned char  maxO2;
	  unsigned char  minO2;
	  unsigned char  Asecs;
	  unsigned char  Note;
	  unsigned char  CPAP;
	  char           Enote[21];
	  } ;

  Contents of Stage field: 1c to 7c (binary)
    1=awake, 2=movement, 3:6=stage1:4, 7=rem.

  Output file:
    One char per line, one line per record.
    Char is just ascii value of stage field: "1" to "7".

Revision History:
  January 7, 1992 - new
*)
FROM SYSTEM IMPORT ADR, SIZE;
IMPORT FileIO, StringIO, EnvironUtils;
IMPORT PassTypes;


CONST
  InRecSize = 32;
  OutRecSize = 3;
  RecsPerBuf = 100;
  OutBufSize = OutRecSize * RecsPerBuf;
  StagePos = 1;              (* position in input record. *)

TYPE
  InRec = ARRAY [0..InRecSize-1] OF CHAR;

VAR
  inbuf : ARRAY [0..RecsPerBuf-1] OF InRec;
  outbuf: ARRAY [0..OutBufSize-1] OF CHAR;
  infile, outfile : PassTypes.LongFileName;
  inhandle, outhandle : CARDINAL;
  inRemaining : LONGINT;
  readSize, i, j : CARDINAL;

CONST
  InSize = SIZE(inbuf);

BEGIN (* module TDSLog *) 
  IF ODD(InRecSize) THEN
    HALT;                    (* because aligment won't work. *)
  END; (* if ODD *)
  IF EnvironUtils.ParsedParam(1, infile) AND
     EnvironUtils.ParsedParam(2, outfile)
  THEN
    StringIO.PrintMessage(FileIO.OpenFile( inhandle, infile));
    FileIO.SetFilePtr( inhandle, FileIO.FromStart, VAL(LONGINT,InRecSize) );
    inRemaining := FileIO.FileLength(inhandle);
    DEC(inRemaining, InRecSize);
    readSize := InSize;
    StringIO.PrintMessage(FileIO.CreateFile( outhandle, outfile));
    WHILE inRemaining > 0L DO
      IF inRemaining < VAL(LONGINT,InSize) THEN
        readSize := VAL(CARDINAL, inRemaining);
      END; (* if inRemaining *)
      StringIO.PrintMessage(FileIO.BlockRead( inhandle, ADR(inbuf), readSize));
      DEC(inRemaining, readSize);
      j := 0;
      FOR i := 0 TO readSize DIV InRecSize - 1 DO
        outbuf[ j    ] := CHR( ORD(inbuf[i, StagePos]) + ORD("0"));
        outbuf[ j + 1] := 15C; (* CRLF *)
        outbuf[ j + 2] := 12C;
        INC(j, 3);
      END; (* for *)
      StringIO.PrintMessage(FileIO.BlockWrite( outhandle, ADR(outbuf), j));
    END; (* while inRemaining *)
  END; (* if *)
END TDSLog. (* module *)

(* CRC = 58643; 92 01 07 19 10 56 *)
