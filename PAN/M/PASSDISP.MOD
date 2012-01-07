MODULE PassDisp;
(*
System:     PASS PLUS
Last Edit:  June 1, 1991 3:24 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Main overlay module for Pass off-line signal display. (PDD)
  This is just a skeleton - working code is in PANMain.  This allows
  use of the code by both overlaid and non-overlaid programs.

Revision History:
  June 1, 1991 - new
*)
IMPORT PDDMain;

BEGIN (* module PassDisp *) 
  PDDMain.PDDControl( TRUE );           (* indicate overlaid *)
END PassDisp. (* module *)
(* CRC = 18069; 91 06 01 15 24 24 *)
