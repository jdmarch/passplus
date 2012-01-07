IMPLEMENTATION MODULE SmooPr0;
(*
Copyright (c) Delta Software, 1990-2004. All rights reserved.
System:     Smooth
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Interface between module SmooDraw and overlay SmooPrOver.

Revision History:
  March 19, 1990 - new
  November 28, 1990 - mbc.  Move overlay installation to SmoMain.
  November 29, 1990 - renamed from SmooDra2 to SmooPr0.
  April 7, 1993 - replace SmooErrors with PassError.
	January 26, 2004 - add SaveScreen init.
*)
IMPORT PassError;

BEGIN  (* module SmooPr0 *)
  PrintScreen := PassError.Beep;   (* default; beeps if can't print. *)
  SaveScreen  := PassError.Beep;
END SmooPr0. (* implementation module *)
(* CRC = 49227; 93 04 07 21 18 52 *)