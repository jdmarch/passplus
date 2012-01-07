MODULE TstSerModem;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  September 6, 1993 10:57 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test serial port access using IBM PC ROM BIOS int 14H.
  For use with a modem or other device that sends back complete (but short)
  lines rapidly. Not suitable for slow character operation.

  Send a command to modem, receive and display rapid response, then
  return to let user enter another command.

Revision History:
  September 5, 1993 - new
*)
IMPORT Terminal;
IMPORT SerTest;

VAR
  buffer  : ARRAY [0..80] OF CHAR;
  Port    : CARDINAL;

BEGIN (* module TstSerModem *) 
  SerTest.Start( Port);
  LOOP
    SerTest.ConfirmEmpty;
    Terminal.WriteString("- ");
    Terminal.ReadString( buffer);
    Terminal.WriteLn;
    SerTest.WriteLine( buffer);
    WHILE SerTest.WaitBriefly() DO
      SerTest.ReadLine( buffer);
      Terminal.WriteString( buffer);
      Terminal.WriteLn;
    END; (* while WaitBrieflyForChar *)
  END; (* loop  *)

END TstSerModem. (* module *)
(* CRC = 27718; 93 09 06 22 57 18 *)

