MODULE RunSump;
(*
Copyright (c) Delta Software, 1994-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 10, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  To run PassSump freestanding.
    PassSump mode switches (if no /RESTART): /SMOOTH, /VISUAL, /CYCTOT.
  Diagnostic command line switches :
    /NOEMS, /LEAK, /MEMCHECK,
    /BROWSE, /NORMAL (default), /MAINT, /DANGER, /MEMSTAT.

Revision History:
  May 4, 1994 - new
  July 9-10, 2008 - consolidate multiple startup calls into call to CommonInit.
    Check for /Restart before PSUMode switches, and give errmsg if none found.
*)
IMPORT PassBegEnd;

(* DbaseDi2 is imported because PSUMain needs it but can't import it *)
(* because in normal version, it is overlaid. *)
IMPORT PSUMain, PSUMode, DbaseDi2, PassOptions, OsInterface;

BEGIN (* module RunSump *)
  PassBegEnd.CommonInit;
  PassOptions.SetAuthLevelNormal;

  IF OsInterface.CheckCommandLine( "/RESTART") THEN
    ; (* PSUMode should already have been set *)
  ELSIF OsInterface.CheckCommandLine("/SMOOTH") THEN
    PSUMode.mode := PSUMode.AutoSmooth;
    PSUMode.Save;
  ELSIF OsInterface.CheckCommandLine("/VISUAL") THEN
    PSUMode.mode := PSUMode.VisualScore;
    PSUMode.Save;
  ELSIF OsInterface.CheckCommandLine("/CYCTOT") THEN
    PSUMode.mode := PSUMode.CycleTotal;
    PSUMode.Save;
  ELSE
    PassBegEnd.SuddenStop(
    "RunSump did not find expected command line switch /RESTART, /SMOOTH, /VISUAL, or /CYCTOT");
  END;
  PSUMain.SpecSetup(FALSE);   (* no overlays *)

  PassBegEnd.ShutDownAtEnd;
END RunSump. (* module *)
(* CRC = 29076;108 07 10 12 21 06 *)
