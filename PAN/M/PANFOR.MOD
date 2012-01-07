IMPLEMENTATION MODULE PanFor;
(*
Copyright (c) Delta Software, 2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Common code for Foreign standalone analysis programs.

Revision History:
  July 9, 2008 - new
*)
IMPORT PassBegEnd, PassOptions, DTConfig, PANMain;

PROCEDURE Run;
BEGIN
  PassBegEnd.CommonInit;
  PANMain.AnalysisControl(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END Run;

END PanFor. (* module *)
(* CRC = 48346;108 07 09 21 27 48 *)
