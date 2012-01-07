MODULE TstSerNum;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 6, 1993 11:00 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test serial port access using IBM PC ROM BIOS int 14H.

  Sends a number, then waits for and prints a response, then sends
  the next number, etc. For use with TstSerEcho.MOD.

  The response must come on one or more rapid lines, once it starts.
  Escape key ends program (while waiting only).

Revision History:
  September 5, 1993 - new
*)
IMPORT Terminal, CardinalIO, Conversions, Delay;
IMPORT SerTest;

VAR
  buffer  : ARRAY [0..80] OF CHAR;
  Port    : CARDINAL;
  nextOut : CARDINAL;
  ch      : CHAR;

BEGIN (* module TstSerNum *) 
  SerTest.Start( Port);
  Terminal.WriteString( "First output number: ");
  CardinalIO.ReadCardinal( nextOut);
  Terminal.WriteLn;
  LOOP
    Conversions.ConvertCardinal( nextOut, 5, buffer);
    INC( nextOut);
    SerTest.WriteLine( buffer);
    buffer := "";
    WHILE NOT SerTest.ReadyToRead() DO
      SerTest.EscapeCheck;
    END; (* while NOT *)
    REPEAT
      SerTest.ReadLine( buffer);
      Terminal.WriteString( buffer);
      Terminal.WriteLn;
    UNTIL NOT SerTest.WaitBriefly();
  END; (* loop  *)

END TstSerNum. (* module *)
(* CRC = 19264; 93 09 06 23 00 24 *)

