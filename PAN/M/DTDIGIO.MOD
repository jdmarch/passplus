IMPLEMENTATION MODULE DTDigIO;
(*
System:     Pass Plus
Last Edit:  January 10, 1993 11:34 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Read/write files of digitized data.
  Procedure variables must be initialized to actual procedures.

Revision History:
  December 30, 1991 - new, adaped from old DTDigIO (now DTDigIO1) for
    foreign file processing.
  January 10, 1993 - new var ParallelAccess.
*)

BEGIN  (* module DTDigIO *)
  TimeAvailable  := TRUE;
  ParallelAccess := FALSE;
  InitDigFiles   := InitType(NIL);
  NSamplesInFile := NSamplesType(NIL);
  ReadData       := ReadDataType(NIL);
  CloseDigFiles  := CloseType(NIL);
END DTDigIO. (* implementation module *)
(* CRC = 61422; 93 01 10 23 34 12 *)
