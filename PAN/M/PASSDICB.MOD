MODULE PassDicBuild;
(*
System:     PASS
Last Edit:  April 8, 1991 4:52 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Pass data dictionary build: normal overlay main module.

Revision History
  April 8, 1991 - new
*)
IMPORT PDBMain;

BEGIN (* Module *)
  PDBMain.DictionaryBuild( TRUE);   (* program is overlaid. *)
END PassDicBuild. (* module *)
(* CRC = 27816; 91 04 08 16 52 52 *)
