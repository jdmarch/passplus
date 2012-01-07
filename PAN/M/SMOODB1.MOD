IMPLEMENTATION MODULE SmooDb1;
(*
Copyright (c) Delta Software, 1990-1996. All rights reserved.
System:     Smooth
Last Edit:  March 25, 1996 5:07 AM 
Author:     Jonathan March/Mike Carter
Language:   Logitech Modula-2/86

Description: 
  Contains code from overlay module SmooDbov.  Purpose is to allow stand-
  alone version of Smooth, Smooth2, to link in this code.

Revision History:
  November 28, 1990 - mbc.  Created.
  March 25, 1996 - Qualify imports. Add DbaseWrite, AssertCount.

*)
IMPORT SmooDb0, SmooDbase3;

CONST
  AssertCount = 0 DIV ORD(SmooDb0.NProcVars = 4);

BEGIN  (* module SmooDb1 *)
  SmooDb0.DbaseOpen  := SmooDb0.DbaseOpenProcType( SmooDbase3.DbaseOpen);
  SmooDb0.DbaseRead  := SmooDb0.DbaseReadProcType( SmooDbase3.DbaseRead);
  SmooDb0.DbaseClose := SmooDb0.DbaseCloseProcType(SmooDbase3.DbaseClose);
  SmooDb0.DbaseWrite := SmooDb0.DbaseWriteProcType(SmooDbase3.DbaseWrite);
END SmooDb1. (* implementation module *)
(* CRC = 41986; 96 03 25 05 07 38 *)
