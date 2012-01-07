MODULE RunDigs;
(*
Copyright (c) Delta Software, 1990-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  To run PassDigs freestanding.
    PassDigs mode switches (if not /RESTART): /ANAL, /SMOO, /DISP, /DIGI.
  Diagnostic command line switches :
    /NOEMS, /LEAK, /MEMCHECK,
    /BROWSE, /NORMAL (default), /MAINT, /DANGER, /MEMSTAT.

Revision History:
  October 19, 1990 - new
  November 26, 1990 - mbc.  Init and wrapup code moved to PassBegEnd;
  November 27, 1990 - mbc.  Restore necessary IMPORTS.
  November 29, 1990 - change Standalone to PassBegEnd.
  March 9,14, 1991 - must init digsEntry, to distinguish from re-anal setup.
    Don't need to import KeyProcess.
  March 18, 1991 - /ANAL switch to run reanalysis setup.
  April 5, 1991 - call SetAuthLevelNormal after CommonInit.
    Some imports from PDSMode now, not PassOptions.
  April 8, 1991 - import not DbaseDi1, but DbaseDi2: restores dict from mailbox
  December 26, 1992 - more switches, reflecting new PDSMode settings
    of SetupGenV and SetupForn, now processed by PDSMain.
    Remove unused imports which are now all in PassBegEnd.
  January 5, 1993 - remove /FORN switch: instead, check PassOptions.foreignFile.
  January 7, 1993 - call OptionsFromMailBox; not called in CommonInit!
  November 11, 1993 - add call to PassRegister.Init;
  July 9-10, 2008 - Eliminating all overlays, so this is now the standard way
    to run Digs. So don't default to mode SetupDigi (require explicit switch,
    as with other modes.)
   For consistency, require explicit /ANAL even for foreign files.
   Check for /Restart before DigsMode switches, and give errmsg if none found.
   Consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd;

(* DbaseDi2 is imported because PDSMain needs it but can't import it *)
(* because in normal version, it is overlaid. *)
IMPORT PDSMain, DbaseDi2, PassOptions, PDSMode, PGVMode, OsInterface;
IMPORT PosUtils;

VAR
  foreign : BOOLEAN;

BEGIN (* module RunDigs *)
  PassBegEnd.CommonInit;
  PassOptions.SetAuthLevelNormal;
  foreign := NOT PosUtils.IsBlank( PassOptions.OPT.foreignFile);

  IF OsInterface.CheckCommandLine( "/RESTART") THEN
    ; (* PDSMode should already have been set *)
  ELSIF OsInterface.CheckCommandLine("/SMOO") THEN
    PDSMode.digsMode := PDSMode.SetupGenV;
    PGVMode.genVMode := PGVMode.SetSmoothVars;
    PGVMode.SaveGenVMode;
  ELSIF OsInterface.CheckCommandLine("/DISP") THEN
    PDSMode.digsMode := PDSMode.SetupGenV;
    PGVMode.genVMode := PGVMode.SetupDisp;
    PGVMode.SaveGenVMode;
  ELSIF OsInterface.CheckCommandLine("/ANAL") THEN
    IF foreign THEN
      PDSMode.digsMode := PDSMode.SetupForn;
    ELSE
      PDSMode.digsMode := PDSMode.SetupAnal;
    END;
  ELSIF OsInterface.CheckCommandLine("/DIGI") THEN
    IF foreign THEN
      PassBegEnd.SuddenStop(
      "RunDigs command line switch /DIGI is not allowed for foreign files");
    END;
    PDSMode.digsMode := PDSMode.SetupDigi;
  ELSE
    PassBegEnd.SuddenStop(
    "RunDigs did not find expected command line switch /RESTART, /ANAL, /SMOO, /DISP, or /DIGI");
  END; (* if OsInterface.CheckCommandLine *)

  PDSMain.DigSetup(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END RunDigs. (* module *)
(* CRC = 08324;108 07 10 12 21 28 *)
