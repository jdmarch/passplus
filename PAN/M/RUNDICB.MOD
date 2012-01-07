MODULE RunDicb;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  To run PassDicBuild freestanding.
  Diagnostic command line switches :
    /NOEMS, /LEAK, /MEMCHECK,
    /BROWSE, /NORMAL (default), /MAINT, /DANGER.

Revision History:
  April 8, 1991 - new
  April 9, 1991 - change module name from RunDicBuild to RunDicb: consistency.
  December 27, 1992 - remove imports which are now in PassBegEnd.
  January 7, 1993 - call OptionsFromMailBox; not called in CommonInit!
    (although it is actually not used in this program.)
  November 11, 1993 - add call to PassRegister.Init;
  July 9, 2008 - consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd, PDBMain, PassOptions;

BEGIN (* module RunDicb *)
  PassBegEnd.CommonInit;
  PassOptions.SetAuthLevelNormal;
  PDBMain.DictionaryBuild(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END RunDicb. (* module *)
(* CRC = 04518;108 07 09 21 20 50 *)
