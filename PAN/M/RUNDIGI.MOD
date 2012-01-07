MODULE RunDigi;
(*
Copyright (c) Delta Software, 1990-2008. All rights reserved.
System:     PASS Plus
Last Edit:  July 9, 2008
Author:     Jonathan March / Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description:
  Runs Pass Digitization freestanding.
  Diagnostic command line switches: /SIMULATE,
    /NOEMS, /LEAK, /MEMCHECK,
    /BROWSE, /NORMAL (default), /MAINT, /DANGER.

Revision History:
  November 21, 1990 - mbc.  Created.  Initial code from RunDigs.
  November 23, 1990 - mbc.  Add code from PassOver to use "Danger" auth level.
  November 27, 1990 - mbc.  Use common init/wrapup procs.  Restore imports.
  November 29, 1990 - change Standalone to PassBegEnd.
  December 4, 1990 - import DTPAN1 (now is in overlay).
  January 28, 1991 - adjust to 12/15 changes in PassOptions (new PassOptDialog.)
  February 8, 1991 - SetupOkSwitch now from DTConfig, not DTChannels.
  March 14, 1991 - use /danger switch instead of calling options menu.
    Don't need to import KeyProcess (it's used in PDIMain.)
  March 18, 1991 - check userAuthorizeLevel rather than /DANGER switch
    for override of SetupOkSwitch. (same effect, switch checked in PassBegEnd.)
  April 5, 1991 - add .OPT to import from PassOptions.
  June 2, 1991 - adapt to change in DTConfig switch handling.
  December 27, 1992 - remove imports which are now in PassBegEnd.
  January 7, 1993 - call OptionsFromMailBox; not called in CommonInit!
  November 11, 1993 - add call to PassRegister.Init;
  July 9, 2008 - consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd;

(* DigScop1 and DTPAN1 are imported because PDIMain needs them but can't *)
(* import them because in normal version, they are overlaid. *)
IMPORT DigScop1, DTPAN1;

IMPORT PassOptions, DTConfig, PDIMain;

BEGIN (* module RunDigi *)
  PassBegEnd.CommonInit;

  IF PassOptions.OPT.userAuthorizeLevel = PassOptions.Danger THEN
    DTConfig.TurnSwitch( TRUE);
  END;
  PDIMain.DigitizationControl(FALSE);   (* no overlays *)

  PassBegEnd.ShutDownAtEnd;
END RunDigi. (* module *)
(* CRC = 33281;108 07 09 21 19 46 *)
