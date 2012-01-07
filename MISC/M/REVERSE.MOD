MODULE Reverse;
(*
Copyright (c) Delta Software, 1993. All rights reserved.
System:     PASS PLUS
Last Edit:  March 4, 1994 2:39 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  simple substitution: a for z, b for y, etc.

Revision History:
  February 8, 1994 - new.
  March 4, 1994 - multiple lines. Stop on empty line.
*)
IMPORT Terminal;

VAR
  string : ARRAY [0..80] OF CHAR;
  i : CARDINAL;
  ch : CHAR;

BEGIN (* module Reverse *) 
  Terminal.WriteString( "Enter lines to reverse. Hit return twice to stop: ");
  REPEAT
    Terminal.WriteLn;
    Terminal.ReadString( string);       Terminal.WriteLn;
    i := 0;
    REPEAT
      ch := string[i];
      IF (ch >= "a") AND (ch <= "z") THEN
        DEC(ch, ORD("a") - ORD("A"));
      END;
      IF (ch >= "A") AND (ch <= "Z") THEN
        ch := CHR( ORD("A") + ORD("Z") - ORD(ch));
      END;
      string[i] := ch;
      INC(i);
    UNTIL ch = 0C;
    Terminal.WriteString( string);
  UNTIL i=1;
END Reverse. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

