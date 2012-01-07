IMPLEMENTATION MODULE PddFor;
(*
Copyright (c) Delta Software, 2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Common code for Foreign standalone display/scoring programs.

Revision History:
  July 9, 2008 - new; extracted from old Runxxxx foreign display mods.
    consolidate multiple startup calls into call to CommonInit.
*)

IMPORT PassBegEnd, PDDMain;
IMPORT DigScop1;             (* in lieu of overlay. *)

PROCEDURE Run;
BEGIN
  PassBegEnd.CommonInit;
  PDDMain.PDDControl(FALSE);   (* no overlays *)
  PassBegEnd.ShutDownAtEnd;
END Run;

END PddFor. (* module *)
(* CRC = 06200;108 07 09 21 22 02 *)
