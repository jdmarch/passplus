MODULE Smooth2;
(*
Copyright (c) Delta Software, 1986-2008. All rights reserved.
System:     Smooth
Last Edit:  July 31, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Free-standing version of Smooth; replaces SMOOTH1.EXE.
  Note: the command line switches such as /NOEMS, /SIMULATE, etc. are not
  permitted here, as Smooth2 has its own parameters that it processes.

Revision History:
  November 26, 1990 - mbc.  Created.
  November 27, 1990 - mbc.  Restore IMPORTS.
  November 28, 1990 - mbc.  Changes to link in previously overlaid code.
  November 29, 1990 - change Standalone to PassBegEnd. Add imports.
  April 19, 1991 - init printer setting during startup.
  January 16, 1993 - remove imports that are included in PassBegEnd.
    Initialization order may be the cause of mystery freeze on startup.
  November 11, 1993 - add call to PassRegister.Init;
  February 4, 1995 - import new SmooFor2.
  April 7, 1995 - assignment of Editor to VEditor is unnecessary;
    this is done in Editor.MOD
  February 24, 1996 - check switches (changing SMOSUBST.MOD too)
  July 15, 1999 - don't link in SmooFor2 (it is overlaid even in smooth2 now,
    which is otherwise too large to link.
	January 26, 2004 - eliminating SmooPr1, adding references to SmooPr0,
 		PassPGraph, and PassSGraph.
	March 10, 2005 - disable if registration line contains "analysis only".
  July 22-23, 2008 - Import SMooFor2 (links ok under DosBox) and remove the references
    which it needed.
    Most startup calls are now included in PassBegEnd.CommonInit.
  July 27, 2008 - fix bug from recent cleanup.
    Must import SmooFor2, SmooDb1, Editor.
  July 31, 2008 - call PassBegEnd.DontRequirePassDbfs before CommonInit.

    *** Later could remove the intermediate modules
    ** SmooFor0, SmooDb0, Editor0? Print0?
    ** and just do direct refs, save a little memory.
*)
IMPORT SYSTEM;
IMPORT PassBegEnd, SmoMain, PassOptions;
IMPORT PosUtils;
IMPORT SmooPr0, PassPGraph, PassSGraph;
IMPORT SmooFor2, SmooDb1, Editor; (* need because not explicitly linked elsewhere (formerly in overlays) *)

BEGIN (* module *)
  SmooPr0.PrintScreen := PassPGraph.PrintScreen;
	SmooPr0.SaveScreen  := PassSGraph.SaveScreen;

  PassBegEnd.DontRequirePassDbfs;
  PassBegEnd.CommonInit;
  IF NOT PosUtils.Present("analysis only", PassBegEnd.register1) THEN
      SmoMain.SmoothControl( FALSE );
  END;
  PassBegEnd.ShutDownAtEnd;
END Smooth2. (* module *)
(* CRC = 39892;108 07 31 13 04 22 *)
