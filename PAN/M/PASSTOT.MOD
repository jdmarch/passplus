MODULE PassTot;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  April 5, 1994 6:49 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Main overlay module for Pass cycle & hour totalling program (PCT...)
  This is just a skeleton - working code is in PCTMain.  This allows
  use of the code by both overlaid and non-overlaid programs.

Revision History:
  April 4-5, 1994 - new
*)
IMPORT PCTMain;

BEGIN (* module PassTot *) 
  PCTMain.PCTControl( TRUE );           (* indicate overlaid *)
END PassTot.
(* CRC = 23429; 94 04 05 18 49 10 *)
