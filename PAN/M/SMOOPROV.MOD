MODULE SmooPrOverlay;
(*
Copyright (c) Delta Software, 1986-2004. All rights reserved.
System:     Smooth.
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Smooth loadable overlay to print or save the contents of the graphics screen.

  Initializes a procedure variable which prints graphics screen.

Revision History:
  March 19, 1990 - new
  November 28, 1990 - mbc.  Made into a skeleton module; code moved to
    SmooPr1.
	January 26, 2004 - eliminating SmooPr1, adding references to PassPGraph
		and PassSGraph.
*)
IMPORT SmooPr0, PassPGraph, PassSGraph;

BEGIN  (* module *)
  SmooPr0.PrintScreen := PassPGraph.PrintScreen;
	SmooPr0.SaveScreen  := PassSGraph.SaveScreen;
END SmooPrOverlay. (* module *)
(* CRC = 48525;104 01 26 20 22 56 *)