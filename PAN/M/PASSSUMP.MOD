MODULE PassSumParams;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  May 4, 1994 1:25 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86

Description:
  Pass Summary Parameter Setup: normal overlay main module.

Revision History
  May 4, 1994 - new.
*)
IMPORT PSUMain;

BEGIN
  PSUMain.SpecSetup( TRUE);   (* program is overlaid. *)
END PassSumParams.
(* CRC = 60605; 94 05 04 13 25 00 *)
