IMPLEMENTATION MODULE PrintIO;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     General library
Last Edit:  February 27, 1995 10:04 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Print Text.

Revision History:
  February 25-27, 1995 - new
  February 27, 1995 - don't do new page after Break. Let higher module
    (e.g. VGAPrint) do this.
*)
IMPORT SYSTEM;
IMPORT M2Strings, FileIO, StringIO, StrEdit, VStorage, EnvironUtils;
IMPORT PassError, Break2;

CONST
  PrintHandle = 4;           (* standard DOS constant. *)
  ReturnChar = 15C;
  LineFeed   = 12C;
  FormFeed   = 14C;
  EOFChar    = 32C;
  
VAR
  printerFailed : BOOLEAN;


PROCEDURE Reset;
  (* If any of the print procs fail, or if Control-Break key is pressed, 
     then an error msg will be displayed.
     None of the print procs will print again until Reset is called.
     Reset will also set Break2.BreakHasHappened FALSE.
  *)
BEGIN
  printerFailed := FALSE;
  Break2.BreakHasHappened := FALSE;
END Reset;


PROCEDURE Failed() : BOOLEAN;
  (* Inquire whether the last print proc failed. If so, all other print
    procs will be ignored until Reset is called again.
  *)
BEGIN
  RETURN printerFailed;
END Failed;


PROCEDURE Block( addr : SYSTEM.ADDRESS; length : CARDINAL);
  VAR
    newErms : StringIO.ErrorMessage;
BEGIN
  IF printerFailed THEN
    RETURN;
  END;
  IF Break2.BreakHasHappened THEN
    printerFailed := TRUE;
    PassError.MessageBox1( "Printing interrupted by Control-Break keystroke");
    RETURN;
  END;
  newErms := FileIO.BlockWrite( PrintHandle, addr, length);
  IF newErms = StringIO.NoError THEN
    RETURN;
  END;
  printerFailed := TRUE;
  PassError.MessageBox1( "Printer is not ready");
END Block;


PROCEDURE String( str : ARRAY OF CHAR);
BEGIN
  Block( SYSTEM.ADR(str), M2Strings.Length( str));
END String;


PROCEDURE Char( ch : CHAR);
BEGIN
  Block( SYSTEM.ADR(ch), 1);
END Char;



PROCEDURE StringEOL( str : ARRAY OF CHAR);
  VAR
    string : ARRAY [0..200] OF CHAR;
BEGIN
  M2Strings.Assign( str, string);
  StrEdit.Append( string, ReturnChar);
  StrEdit.Append( string, LineFeed);
  String( string);
END StringEOL;


PROCEDURE NewPage;
BEGIN
  Char( FormFeed);
END NewPage;


PROCEDURE File( filename : ARRAY OF CHAR);
  (* Note: does not do any special CR/LF filtering. *)
  CONST
    MaxBufSize = 4096;
  VAR
    bufPtr  : POINTER TO ARRAY [1..MaxBufSize] OF CHAR;
    bufSize : CARDINAL;
    handle  : CARDINAL;
    erms    : StringIO.ErrorMessage;
    bytesLeft : LONGINT;
    readSize: CARDINAL;

  PROCEDURE Error;
  BEGIN
    PassError.ShowDosError("Can't read file ", filename, erms);
  END Error;

BEGIN
  erms := FileIO.OpenFile( handle, filename);
  IF erms # StringIO.NoError THEN
    Error;
    RETURN;
  END;
  bytesLeft := FileIO.FileLength( handle);

  bufSize := MaxBufSize;
  IF NOT VStorage.DosAvail( bufSize) THEN
    bufSize := EnvironUtils.MemAvail(100)
  END;
  VStorage.DosAlloc( bufPtr, bufSize);
  readSize := bufSize;
  WHILE bytesLeft > 0L DO
    IF bytesLeft <= VAL(LONGINT, bufSize) THEN
      readSize := VAL(CARDINAL, bytesLeft);
    END;
    erms := FileIO.BlockRead( handle, bufPtr, readSize);
    DEC(bytesLeft, readSize);
    IF erms = StringIO.NoError THEN
      (* Don't print a terminating EOF char if any. *)
      IF (bytesLeft = 0L) AND (bufPtr^[readSize] = EOFChar) THEN
        DEC(readSize);
      END;
      IF readSize # 0 THEN
        Block( bufPtr, readSize);
        IF printerFailed THEN
          bytesLeft := 0L;
        END;
      END;
    ELSE
      Error;
      bytesLeft := 0L;
    END;
  END;
  erms := FileIO.CloseHandle( handle);
  VStorage.DosDealloc( bufPtr, bufSize);
END File;

BEGIN
  Reset;
END PrintIO.
(* CRC = 28144; 95 02 27 22 04 02 *)
