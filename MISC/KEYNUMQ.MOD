MODULE test;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  December 6, 1994 4:02 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT DebugPMD, InitLogitech, KbdInput, InOut;
VAR
  cc : CARDINAL;
BEGIN
  cc := KbdInput.KeyHit(KbdInput.AnyKeyNum);
  InOut.WriteCard( cc, 5);
  InOut.WriteLn;
END test.
(* CRC = 99999; 99 99 99 99 99 99 *)

