IMPLEMENTATION MODULE Timing2;
(*
System:			Development utility
Last Edit:  July 8, 1988 5:04 PM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	Procedures for simple timing of draft procs.

Revision History: October 14, 1986, V1
  July 8, 1988 - extracted from TimerIO.

*)
  FROM Timing IMPORT BeginTimer, ReadTimer;

  PROCEDURE ResetTimer();
  BEGIN (* procedure ResetTimer *)
  	BeginTimer;
  END ResetTimer; (* procedure  *)

  PROCEDURE GetTimer() : REAL;
   	VAR
      hout, mout, sout, hunout : CARDINAL;
  BEGIN (* procedure GetTimer *)
  	ReadTimer(hout, mout, sout, hunout);
    RETURN FLOAT(hout*3600 + mout*60 + sout) +FLOAT(hunout)*0.01;
  END GetTimer; (* procedure *)

END  Timing2. (* implementation module *)

