IMPLEMENTATION MODULE PassReport;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  January 28, 1995 10:01 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Report utilities, for use from any PASS component.

  For all procs, if handle is zero, writes header using TextOut.

Revision History:
  January 27-28, 1995 - new: procs WriteDateTimeAndTitle, WriteReg, and
    FullHeading.
*)
IMPORT StrConv, StrEdit, StringIO, EnvironUtils;
IMPORT StrEdit2, TextOut;
IMPORT PassBegEnd;

VAR
  newLine : ARRAY [0..2] OF CHAR;      (* constant valued. *)

PROCEDURE Output( handle : CARDINAL; VAR str : ARRAY OF CHAR);
BEGIN
  IF handle = 0 THEN
    TextOut.StringOut( str);
  ELSE
    StringIO.WriteStr( handle, str);
  END;
END Output;


PROCEDURE WriteDateTimeAndTitle( handle : CARDINAL; title : ARRAY OF CHAR);
  (* Write date, time, and title header.  *)
  VAR
    str      : ARRAY [0..80] OF CHAR;

  PROCEDURE Append( add : ARRAY OF CHAR);
  BEGIN
    StrEdit.Append( str, add);
  END Append;

BEGIN
  EnvironUtils.GetDateTimeStr( TRUE, str);
  IF title[0] # 0C THEN
    Append("  ");
    Append( title);
  END;
  Append( newLine);
  Output( handle, str);
END WriteDateTimeAndTitle;

  
PROCEDURE WriteReg( handle : CARDINAL);
  (* Write PASS version and user registration header. *)
  VAR
    numstr : ARRAY [0..5] OF CHAR;
    str    : ARRAY [0..300] OF CHAR;

  PROCEDURE Append( add : ARRAY OF CHAR);
  BEGIN
    StrEdit.Append( str, add);
  END Append;

  PROCEDURE AppendEOL( add : ARRAY OF CHAR);
  BEGIN
    Append( add);
    Append( newLine);
  END AppendEOL;

BEGIN
  StrConv.CardinalToStr( PassBegEnd.serial, 1, numstr);
  StrEdit2.Concat4( "PASS PLUS version ",     PassBegEnd.Version,
                    ", registration number ", numstr, str);
  AppendEOL("");
  Append( "Licensed to ");
  AppendEOL( PassBegEnd.register1);
  AppendEOL( PassBegEnd.register2);
  Output( handle, str);
END WriteReg;


PROCEDURE FullHeading( handle : CARDINAL; title : ARRAY OF CHAR);
  (* Writes a full header (includes date, time, title, registration. *)

  PROCEDURE NewLine;
  BEGIN
    Output( handle, newLine);
  END NewLine;

BEGIN
  WriteDateTimeAndTitle( handle, title);
  NewLine;
  WriteReg( handle);
  NewLine;
END FullHeading;

BEGIN
  newLine[0] := 15C;
  newLine[1] := 12C;
  newLine[2] :=  0C;
END PassReport.
(* CRC = 03535; 95 01 28 10 01 30 *)


