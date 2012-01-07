MODULE TstSerWait;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 6, 1993 11:03 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test serial port access using IBM PC ROM BIOS int 14H.

  When serial port has char ready to read, print it and return.
  Escape terminates.

Revision History:
  September 6, 1993 - new from TstSerEcho.
*)
IMPORT Terminal;
IMPORT SerTest;

VAR
  Port    : CARDINAL;
  ch      : CHAR;

BEGIN (* module TstSerWait *) 
  SerTest.Start( Port);
  WHILE NOT SerTest.ReadyToRead() DO 
    SerTest.EscapeCheck;
  END;
  SerTest.ReadChar( ch);
  Terminal.Write( ch);
  Terminal.WriteLn;
END TstSerWait. (* module *)
(* CRC = 54640; 93 09 06 23 03 00 *)

