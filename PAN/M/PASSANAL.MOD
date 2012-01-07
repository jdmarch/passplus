MODULE PassAnalysis;
(*
System:     PASS PLUS
Last Edit:  February 13, 1991 2:05 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Main overlay module for Pass off-line signal Analysis.
  This is just a skeleton - working code is in PANMain.  This allows
  use of the Analysis code by both overlaid and non-overlaid programs.

Revision History:
  February 13, 1991 - new
*)
IMPORT PANMain;

BEGIN (* module PassAnalysis *) 
  PANMain.AnalysisControl( TRUE );           (* indicate overlaid *)
END PassAnalysis. (* module *)
(* CRC = 23888; 91 02 13 14 05 50 *)

