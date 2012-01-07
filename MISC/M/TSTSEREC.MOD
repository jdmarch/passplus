MODULE TstSerEcho;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 6, 1993 11:01 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test serial port access using IBM PC ROM BIOS int 14H.

  Wait for input, display it, then echo it back. Repeat. 
  For use with TstSerNum.MOD.

  The line of input, once it comes, must be rapid.
  Then there must be a pause until the next line begins.

Revision History:
  September 5, 1993 - new
  September 5, 1993 - removing dot print and timing bios call during idle; 
    could those be interfering?
  September 6, 1993 - echo each line (with lead-in) plus OK line.
*)
IMPORT Terminal;
IMPORT SerTest;

VAR
  buffer  : ARRAY [0..80] OF CHAR;
  Port    : CARDINAL;

BEGIN (* module TstSerEcho *) 
  SerTest.Start( Port);
  LOOP
    WHILE NOT SerTest.ReadyToRead() DO
      SerTest.EscapeCheck;
    END; (* while NOT *)
    SerTest.ReadLine( buffer);
    Terminal.WriteString(buffer); Terminal.WriteLn;
    SerTest.WriteChar( ">");
    SerTest.WriteLine( buffer);
    SerTest.WriteLine( ">OK");
  END; (* loop  *)

END TstSerEcho. (* module *)
(* CRC = 13865; 93 09 06 23 01 44 *)

