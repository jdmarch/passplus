MODULE SmooDbOverlay;
(*
System:     Smooth
Last Edit:  November 28, 1990 11:28 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Top of overlay to smooth that contains Dbase routines.
  Purpose is to make smooth overlay to pass smaller, so that
  it can load in smaller mem chunk.

Revision History:
  March 11, 1990 - new
  November 28, 1990 - mbc.  Code moved to SmooDb1 to allow non-overlaid
    version of Smooth to link to it.
*)
IMPORT SmooDb1;   
END SmooDbOverlay. (* module *)

(* CRC = 47552; 90 11 28 11 28 34 *)
