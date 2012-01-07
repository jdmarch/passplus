MODULE TestLabl;
(*
System:     
Last Edit:  October 4, 1990 12:35 AM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Test relative speeds of two coding techniques for the TrimLabels proc
  in DigScope.

Revision History:

*)
IMPORT TimerIO, WriteOut;
IMPORT InitLogitech, StrEdit, Strings;

VAR
  labelWidth : CARDINAL;
  subjectLabel : ARRAY [0..12] OF CHAR;
  signalLabel : ARRAY [0..12] OF CHAR;
  calibrateLabel : ARRAY [0..12] OF CHAR;
  ratio,interval1, interval2 : REAL;
  loop1, loop2 : CARDINAL;


PROCEDURE Method1;
  (* in-line code *)
BEGIN (* procedure Method1 *)
  IF labelWidth <= Strings.Length( subjectLabel ) THEN
    StrEdit.SetLength( subjectLabel, labelWidth-1 );
  END; (* if labelWidth *)
  IF labelWidth <= Strings.Length( signalLabel ) THEN
    StrEdit.SetLength( signalLabel, labelWidth-1 );
  END; (* if labelWidth *)
  IF labelWidth <= Strings.Length( calibrateLabel ) THEN
    StrEdit.SetLength( calibrateLabel, labelWidth-1 );
  END; (* if labelWidth *)
END Method1; (* procedure *)

PROCEDURE Method2;
  (* jm's approach *)
  PROCEDURE SetWidth( VAR label : ARRAY OF CHAR );
  BEGIN (* procedure SetWidth *)
    IF labelWidth <= Strings.Length( label ) THEN
      StrEdit.SetLength( label, labelWidth-1 );
    END; (* if labelWidth *)
  END SetWidth; (* procedure *)
BEGIN (* procedure Method2 *)
  SetWidth( subjectLabel );
  SetWidth( signalLabel );
  SetWidth( calibrateLabel );
END Method2; (* procedure *)

BEGIN (* module TestLabl *) 
  labelWidth := 6;
  TimerIO.ResetTimer;
  FOR loop1 := 1 TO 3 DO
    FOR loop2 := 1 TO 50000 DO
      (* init strings *)
      subjectLabel   := "Subject";
      signalLabel    := "Signal";
      calibrateLabel := "Calibrate";
      Method1;
    END; (* for loop2 *)
  END; (* for loop1 *)
  interval1 := TimerIO.GetTimer();

  TimerIO.ResetTimer;
  FOR loop1 := 1 TO 3 DO
    FOR loop2 := 1 TO 50000 DO
      (* init strings *)
      subjectLabel   := "Subject";
      signalLabel    := "Signal";
      calibrateLabel := "Calibrate";
      Method2;
    END; (* for loop2 *)
  END; (* for loop1 *)
  interval2 := TimerIO.GetTimer();

  ratio := interval1 / interval2;

  WriteOut.WriteSRE( "int 1 ", interval1, 10, 5);
  WriteOut.WriteSRE( "int 2 ", interval2, 10, 5);
  WriteOut.WriteSRE( "ratio ", ratio, 10, 7);
END TestLabl. (* module *)

(* CRC = 04645; 90 10 03 23 46 52 *)
