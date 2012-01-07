IMPLEMENTATION MODULE TimerIO;
(*
System:			Development utility
Last Edit:  July 8, 1988 5:21 PM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	Procedures for simple timing of draft procs.

Revision History: October 14, 1986, V1
  April 21-22, 1988 - add GetTimer, and change WriteTimer to have an argument.
  July 8, 1988 - GetTimer and ResetTimer now from Timing2.

*)
  FROM WriteOut IMPORT WriteReal;
  FROM InOut IMPORT WriteString, WriteLn;
  IMPORT Timing2;

  PROCEDURE ResetTimer();
  BEGIN (* procedure ResetTimer *)
  	Timing2.ResetTimer;
  END ResetTimer; (* procedure  *)

  PROCEDURE GetTimer() : REAL;
  BEGIN (* procedure GetTimer *)
    RETURN Timing2.GetTimer();
  END GetTimer; (* procedure *)

  PROCEDURE WriteTimer( seconds : REAL);
  	(* to Terminal, as a real number.	*)
  BEGIN (* procedure WriteTimer *)
    WriteReal( seconds, 8, 2);
    WriteString(" seconds");
    WriteLn;
  END WriteTimer; (* procedure  *)

END  TimerIO. (* implementation module *)

