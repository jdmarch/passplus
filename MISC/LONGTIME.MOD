MODULE LongTime;
(*
System:     
Last Edit:  April 9, 1991 8:36 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Given a long number (file date/time) from Environ2, output the time.

Revision History:
  April 9, 1991 - new
*)
IMPORT Params, WriteOut;

VAR
  long : LONGINT;
  low, hour, min, sec : CARDINAL;
BEGIN (* module LongTime *) 
  IF Params.GetLongInt(1, long) THEN
    low := VAL(CARDINAL, long MOD 10000H);
    hour := low DIV 2048;
    low  := low MOD 2048;
    min  := low DIV 32;
    sec  := (low MOD 32) * 2;
    WriteOut.WriteSCE("H:", hour, 2);
    WriteOut.WriteSCE("M:", min, 2);
    WriteOut.WriteSCE("S:", sec, 2);
  END; (* if Params.GetLongInt *)
END LongTime. (* module *)

