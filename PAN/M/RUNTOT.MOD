MODULE RunTot;
(*
Copyright (c) Delta Software, 1994-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Standalone version of PassTot.
  Diagnostic command line switches:
    /NOEMS, /LEAK, /MEMCHECK

Revision History:
  April 5, 1994 - new.
  July 9, 2008 - consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd, PCTMain;

BEGIN (* module RunTot *)
  PassBegEnd.CommonInit;
  PCTMain.PCTControl(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END RunTot. (* module *)
(* CRC = 40608;108 07 09 21 23 04 *)
