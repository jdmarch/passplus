MODULE RunAnal;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 9, 2008
Author:     Jonathan March / Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description:
  Runs Pass Digitization freestanding.
  Diagnostic command line switches:
    /NOEMS, /LEAK, /MEMCHECK,
    /BROWSE, /NORMAL (default), /MAINT, /DANGER.

Revision History:
  March 14, 1991 - new, from rundigi.mod
  March 18, 1991 - check userAuthorizeLevel rather than /DANGER switch
    for override of SetupOkSwitch. (same effect, switch checked in PassBegEnd.)
  April 5, 1991 - add .OPT to import from PassOptions.
  June 2, 1991 - adapt to change in DTConfig switch handling.
  December 30, 1991 - import DTDigIO1.
  December 27, 1992 - remove imports which are now in PassBegEnd.
  January 7, 1993 - call OptionsFromMailBox; not called in CommonInit!
  November 11, 1993 - add call to PassRegister.Init;
  July 9, 2008 - consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd, PassOptions, DTConfig, PANMain;

(* For now, foreign file imports are not supported: *)
IMPORT DTDigIO1;

BEGIN (* module RunAnal *)
  PassBegEnd.CommonInit;
  IF PassOptions.OPT.userAuthorizeLevel = PassOptions.Danger THEN
    DTConfig.TurnSwitch( TRUE);
  END;
  PANMain.AnalysisControl(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END RunAnal. (* module *)
(* CRC = 19332;108 07 09 21 15 32 *)
