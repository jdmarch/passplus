MODULE TstSerSend;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 6, 1993 11:04 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test serial port access using IBM PC ROM BIOS int 14H.

  Send each character as it is typed.

Revision History:
  September 6, 1993 - new
*)
IMPORT Terminal;
IMPORT SerTest;

VAR
  Port    : CARDINAL;
  ch      : CHAR;

BEGIN (* module TstSerSend *) 
  SerTest.Start( Port);
  LOOP
    Terminal.Read(ch);
    Terminal.Write( ch);
    SerTest.WriteChar( ch);
  END; (* loop  *)

END TstSerSend. (* module *)
(* CRC = 27767; 93 09 06 23 04 14 *)

