MODULE RunDisp;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Standalone version of PassDisp - non-foreign.
  Diagnostic command line switches:
    /NOEMS, /LEAK, /MEMCHECK

Revision History:
  June 8, 1991 - new
  December 30, 1991 - import DTDigIO1.
  December 27, 1992 - remove imports which are now in PassBegEnd.
  January 7, 1993 - call OptionsFromMailBox; not called in CommonInit!
  November 11, 1993 - add call to PassRegister.Init;
  November 12, 1993 - import DigScop1 (now overlaid in PDDMain).
  July 9, 2008 - consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd, PDDMain;
IMPORT DigScop1;             (* in lieu of overlay. *)
IMPORT DTDigIO1;

BEGIN (* module RunDisp *)
  PassBegEnd.CommonInit;
  PDDMain.PDDControl(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END RunDisp. (* module *)
(* CRC = 28193;108 07 09 21 26 34 *)
