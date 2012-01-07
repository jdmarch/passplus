MODULE RegCRC;
(*
Copyright (c) Delta Software, 1993. All rights reserved.
System:     PASS PLUS
Last Edit:  November 11, 1993 7:14 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Compute a CRC from two lines of customer registration.
  Output the CRC to standard output.

Revision History:
  November 11, 1993 - new
*)
IMPORT SYSTEM;
IMPORT DebugPMD;
IMPORT CRC, M2Strings, Terminal, CardinalIO, ASCII;
CONST
  StrLength = 80;
VAR
  crc1 : CARDINAL;
  reg1, reg2, dumstr : ARRAY [0..StrLength-1] OF CHAR;

PROCEDURE StringCRC( VAR str : ARRAY OF CHAR);
BEGIN
  crc1 := CRC.CalcCRCChain( crc1, SYSTEM.ADR( str), M2Strings.Length(str));
END StringCRC;

PROCEDURE Read( VAR str : ARRAY OF CHAR) : BOOLEAN;
  VAR
    i : CARDINAL;
    ch: CHAR;
BEGIN
  i := 0;
  WHILE Terminal.KeyPressed() DO
    Terminal.Read( ch);
    IF ch # ASCII.lf THEN
      IF (ch = ASCII.EOL) OR (i = StrLength-1) THEN
        str[i] := 0C;
        RETURN TRUE;
      ELSE
        str[i] := ch;
      END;
      INC(i);
    END; (* if ch *)
  END;
  RETURN FALSE;
END Read;


BEGIN
  IF Read( reg1) AND Read( reg2) THEN
    WHILE Read( dumstr) DO
    END;
    Terminal.WriteString( reg1); Terminal.WriteLn;
    Terminal.WriteString( reg2); Terminal.WriteLn;
  END;
  crc1 := 1000;              (* arbitrary, but must match PassRegister.MOD *)
  StringCRC( reg1);
  StringCRC( reg2);
  CardinalIO.WriteCardinal( crc1, 1); Terminal.WriteLn;
END RegCRC.
(* CRC = 99999; 99 99 99 99 99 99 *)

