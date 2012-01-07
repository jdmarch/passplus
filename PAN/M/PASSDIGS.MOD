MODULE PassDigSetup;
(*
System:     PASS
Last Edit:  October 19, 1990 8:33 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Pass Digitization Setup: normal overlay main module.

Revision History
  October 19, 1990 - reduced to a bare shell. Guts removed to PDSMain.
*)
IMPORT PDSMain;

BEGIN (* Module *)
  PDSMain.DigSetup( TRUE);   (* program is overlaid. *)
END PassDigSetup. (* module *)
(* CRC = 05290; 90 10 19 08 33 06 *)
