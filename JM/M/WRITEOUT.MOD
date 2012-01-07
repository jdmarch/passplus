IMPLEMENTATION MODULE WriteOut;
(*
System:     General library
Last Edit:  May 6, 1988 2:20 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Routines to write simple output to terminal, followed by EOL.

Revision History:
  May 6, 1988 - first draft
*)
FROM LongIO IMPORT WriteLongInt;
IMPORT RealConversions;
FROM InOut IMPORT  WriteString, WriteLn, Write, WriteCard, WriteInt;

PROCEDURE WriteSE( str : ARRAY OF CHAR);
  (* write a string and EOL *)
BEGIN (* procedure WriteSE *)
  WriteString(str);
  WriteLn;
END WriteSE; (* procedure *)

PROCEDURE WriteS2E( str1, str2 : ARRAY OF CHAR);
  (* write 2 strings and EOL *)
BEGIN (* procedure WriteS2E *)
  WriteString(str1);
  WriteString(str2);
  WriteLn;
END WriteS2E; (* procedure *)

PROCEDURE WriteS3E( str1, str2, str3 : ARRAY OF CHAR);
  (* write 3 strings and EOL *)
BEGIN (* procedure WriteS3E *)
  WriteString(str1);
  WriteString(str2);
  WriteString(str3);
  WriteLn;
END WriteS3E; (* procedure *)

PROCEDURE WriteSCE( str : ARRAY OF CHAR; num : CARDINAL; len : CARDINAL);
  (* write a string, a Cardinal, and an End of Line *)
BEGIN (* procedure WriteSCE *)
  WriteString(str);
  WriteCard(num, len);
  WriteLn;
END WriteSCE; (* procedure *)


PROCEDURE WriteSIE( str : ARRAY OF CHAR; num : INTEGER; len : CARDINAL);
  (* write a string, an Integer, and an End of Line *)
BEGIN (* procedure WriteSIE *)
  WriteString(str);
  WriteInt(num, len);
  WriteLn;
END WriteSIE; (* procedure *)


PROCEDURE WriteSLE( str : ARRAY OF CHAR; num : LONGINT; len : CARDINAL);
  (* write a string, a LongInt, and an End of Line *)
BEGIN (* procedure WriteSLE *)
  WriteString(str);
  WriteLongInt( num, len);
  WriteLn;
END WriteSLE; (* procedure *)


PROCEDURE WriteReal( r : REAL; width, digits : INTEGER);
  VAR
    str : ARRAY [0..30] OF CHAR;
    ok  : BOOLEAN;
    i   : CARDINAL;
BEGIN (* procedure WriteReal *)
  RealConversions.RealToString( r, digits, width, str, ok);
  IF ok THEN
    WriteString( str);
  ELSE
    FOR i := 1 TO width DO
      Write("*");
    END; (* for i *)
  END; (* if ok *)
END WriteReal; (* procedure *)


PROCEDURE WriteSRE( str : ARRAY OF CHAR; num : REAL; width, digits : INTEGER);
  (* write a string, a Real, and and End of Line *)
BEGIN (* procedure WriteSRE *)
  WriteString(str);
  WriteReal( num, width, digits);
  WriteLn;
END WriteSRE; (* procedure *)

END WriteOut. (* implementation module *)

