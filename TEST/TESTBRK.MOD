MODULE TestBrk;
(*
Last Edit:  March 16, 1988 11:14 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3
Description:Testing Break handler

*)
IMPORT Break, Delay;
FROM InOut IMPORT Write, WriteCard;

PROCEDURE MyBreak;
BEGIN (* procedure MyBreak *)
  HALT;
END MyBreak; (* procedure *)

VAR
  count : CARDINAL;

BEGIN;
(*  Break.InstallBreak(MyBreak);*)
(*  Break.EnableBreak;*)
  FOR count := 1 TO 100 DO
    Write(15c);              (* CR *)
    INC( count);
    WriteCard( count, 5);
    Delay.Delay(100);
  END; (* for count *)
END TestBrk. (* module *)


