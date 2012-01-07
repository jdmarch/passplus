MODULE PassDigitization;
(*
System:     PASS + Digitization.
Last Edit:  November 23, 1990 11:34 AM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Main overlay module for Pass Digitization.
  This is just a skeleton - code has been moved to PDIMain.  This was done
  to allow use of the Digitization code by both overlaid and non-overlaid
  programs.

Revision History:
  Created November 20, 1990.  mbc.
*)
IMPORT PDIMain;
BEGIN (* module PassDigitization *) 
  PDIMain.DigitizationControl( TRUE );           (* indicate overlaid *)
END PassDigitization. (* module *)

(* CRC = 32953; 90 11 23 11 34 32 *)
