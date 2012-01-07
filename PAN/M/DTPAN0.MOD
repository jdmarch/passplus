IMPLEMENTATION MODULE DTPAN0;
(*
System:     PASS
Last Edit:  December 4, 1990 10:02 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Interface between DTPAN and its overlaid initialization module,
  DTPAN1.

Revision History:
  November 29, 1990 - new.
*)

BEGIN  (* module DTPAN0 *)
  InitPanProc := InitPanProcType(NIL);
  CleanupInitPanProc := CleanupInitPanProcType(NIL);
END DTPAN0. (* implementation module *)


(* CRC = 55880; 90 12 04 22 02 34 *)
