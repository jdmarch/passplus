IMPLEMENTATION MODULE PassReg2;
(*
Copyright (c) Delta Software, 1995-1999. All rights reserved.
System:     PASS PLUS
Last Edit:  July 22, 1999 5:49PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Construct user registration string

Revision History:
  January 3, 1995 - new; extracted from PDDScInfo.MOD
  July 22, 1999 - tweak GetRegString so final word won't always be removed.
*)
IMPORT StrEdit, Numbers, PosUtils, M2Strings;
IMPORT StrEdit2;
IMPORT PassBegEnd;

PROCEDURE GetRegString( VAR str : ARRAY OF CHAR; len : CARDINAL);
  (* returns a string suitable for displaying. *)
  CONST
    Paren = "(";
    Blank = " ";
    Comma = ",";
    BlankComma = ", ";
  VAR
    register1Local : PassBegEnd.RegisterString;
    maxLength : CARDINAL;
    break : CARDINAL;
    dumbool : BOOLEAN;
BEGIN
  register1Local := PassBegEnd.register1;
  dumbool := StrEdit2.ExtractToDelimiter( register1Local, Paren, str);
  StrEdit.CutTrailingChars( Blank, str);
  StrEdit2.Concat4( "Licensed user: ", str, ", ", PassBegEnd.register2, str);
  StrEdit.Append(str, " "); (* so BreakPoint won't always remove final word *)
  maxLength := Numbers.Min( M2Strings.Length( str), len);
  break := PosUtils.BreakPoint( str, maxLength, BlankComma);
  StrEdit.SetLength( str, break);
  StrEdit.CutTrailingChars( Blank, str);
  StrEdit.CutTrailingChars( Comma, str);
END GetRegString;

END PassReg2.
(* CRC = 45135; 99 07 22 17 49 40 *)