MODULE Patcher;
(*
Copyright (c) Delta Software, 1993-1997. All rights reserved.
System:     General utility
Last Edit:  September 10, 1997 10:35 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Patch specified bytes of a binary file.

Revision History:
  September 15, 1993 - new, for converting "N" field in DBF to "C" type.
  September 10, 1997 - better error handling, and permit 2-byte and 4-byte
    data contents. See Usage.
*)
IMPORT SYSTEM;
IMPORT InitLogitech, EnvironUtils, FileIO, StringIO, ErrorCode,
  M2Strings;
VAR
  filename : ARRAY [0..80] OF CHAR;
  filesize : LONGINT;
  handle : CARDINAL;
  erms : StringIO.ErrorMessage;
  errstring : ARRAY [0..80] OF CHAR;
  modified : BOOLEAN;

PROCEDURE Line( str : ARRAY OF CHAR);
BEGIN 
  StringIO.WriteEol( StringIO.ErrorOutp, str);
END Line;


PROCEDURE Usage;
BEGIN
  Line(
  "PATCHER. Copyright Delta Software 1993-1997. May be freely distributed.");
  Line(
  "Usage: Patcher filename   addr1 [prefix] data1   addr2 [prefix] data2 .... ");
  Line(
  "  Addresses and data values are non-negative decimal integers.");
  Line(
  "  Data length is 1, 2, or 4 bytes depending on size of data value:");
  Line(
  "    0-255: 1 byte.  256 - 65 535: 2 bytes.  65 536 - 2 147 483 647: 4 bytes.");
  Line(
  "  Or use optional prefix B, W, or L to force 1, 2, or 4 byte data length");
  Line(
  "  Least significant bytes precede most significant bytes.");
  Line(
  "  Example:  1000 L 25 is equivalent to 1000 25  1001 0  1002 0  1003 0.");
END Usage;


PROCEDURE Error( str1, str2, str3 : ARRAY OF CHAR);
BEGIN (* procedure Error *)
  StringIO.WriteStr( StringIO.ErrorOutp, " **** Error **** ");
  StringIO.WriteStr( StringIO.ErrorOutp, str1);
  StringIO.WriteStr( StringIO.ErrorOutp, str2);
  Line( str3);
  IF modified THEN
    Line( "  File has been partially modified.");
  ELSE
    Line( "  File has not been modified.");
  END;
  Line("");
  Usage;
  ErrorCode.SetErrorCode( 1);
  ErrorCode.ExitToOS;
END Error; (* procedure *)

PROCEDURE DoIt(writeEnable : BOOLEAN);
  VAR
    pnum     : CARDINAL;
    numstr   : ARRAY [0..20] OF CHAR;
    location : LONGINT;
    contentsL : LONGINT;
    prefix    : CHAR;
    length    : CARDINAL;

  PROCEDURE CheckPrefix( actualLength : CARDINAL);
    VAR
      str : ARRAY [0..40] OF CHAR;
  BEGIN
    IF actualLength > length THEN
      IF length # 0 THEN
        M2Strings.Concat("Data contents is too large for prefix ", prefix, str);
        Error( str, ": ", numstr);
      END;
      length := actualLength;
    END;
  END CheckPrefix;

  PROCEDURE ReadLong( VAR str : ARRAY OF CHAR; VAR num : LONGINT) : BOOLEAN;
    VAR
      i : CARDINAL;
      dig : LONGINT;
      ch : CHAR;
  BEGIN
    num := 0L;
    FOR i := 1 TO M2Strings.Length(str) DO
      ch := str[i-1];
      IF (ch < "0") OR (ch > "9") THEN
        RETURN FALSE;
      END;
      dig := VAL(LONGINT, ORD(ch) - ORD("0"));
      IF (MAX(LONGINT) - dig) DIV 10L >= num THEN
        num := num * 10L + dig
      ELSE
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END ReadLong;


BEGIN
  pnum := 2;
  WHILE EnvironUtils.ParsedParam(pnum, numstr) DO
    IF NOT ReadLong( numstr, location) THEN
      Error( "Invalid address: ", numstr, "");
    END;
    IF location >= filesize THEN
      Error( "Address is bigger than file size: ", numstr, "");
    END;
    INC(pnum);
    IF NOT EnvironUtils.ParsedParam(pnum, numstr) THEN
      Error( "New data contents is missing for final address.", "", "");
    END;
    prefix := CAP(numstr[0]);
    CASE prefix OF
      "B" : length := 1; |
      "W" : length := 2; |
      "L" : length := 4;
      ELSE  length := 0; prefix := " ";
    END;
    IF length > 0 THEN
      IF M2Strings.Length(numstr) = 1 THEN
        INC(pnum);
        IF NOT EnvironUtils.ParsedParam(pnum, numstr) THEN
          Error( "New data contents is missing for final address.", "", "");
        END;
      ELSE
        M2Strings.Delete(numstr, 0, 1);
      END;
    END; (* if length *)
    IF NOT ReadLong( numstr, contentsL) THEN
      Error( "Invalid contents: ", numstr, "");
    END;

    IF contentsL >= 65536L THEN
      CheckPrefix(4);
    ELSIF contentsL >= 256L THEN
      CheckPrefix(2);
    ELSE
      CheckPrefix(1);
    END;

    IF location+VAL(LONGINT,length) > filesize THEN
      Error( "New contents too large to fit at end of file: ", prefix, numstr);
    END;
    FileIO.SetFilePtr( handle, FileIO.FromStart, location);
    IF writeEnable THEN
      modified := TRUE;
      StringIO.PrintMessage( FileIO.BlockWrite(handle,SYSTEM.ADR(contentsL),length));
    ELSE
      StringIO.PrintMessage( FileIO.BlockRead(handle,SYSTEM.ADR(contentsL),length));
    END; (* if *)
    INC(pnum);
  END; (* while *)
  IF pnum = 2 THEN
    Error( "No changes specified to file ", filename, "");
  END;
END DoIt;



BEGIN (* module Patcher *) 
  modified := FALSE;
  IF NOT EnvironUtils.ParsedParam(1, filename) THEN
    Usage;
  ELSE
    erms := FileIO.OpenFile( handle, filename);
    IF erms # StringIO.NoError THEN
      StringIO.ErrorMsgToStr( erms, errstring);
      Error(errstring, ": ", filename);
    END;
    filesize := FileIO.FileLength( handle);
    DoIt( FALSE);
    DoIt( TRUE);
  END;
END Patcher.
(* CRC = 50177; 97 09 10 10 35 54 *)

