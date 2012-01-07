IMPLEMENTATION MODULE SmooDb0;
(*
Copyright (c) Delta Software, 1990-1996. All rights reserved.
System:     Smooth
Last Edit:  March 25, 1996 5:04 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Serves as an interface to the overlay that contains
  SmooDbase3, whose interface is almost identical to this.

Revision History:
  March 11, 1990 - new.
  November 28, 1990 - mbc.  Renamed to SmooDb0 from SmooDbo1 for consistency
    with other Pass modules.  Removed overlay installation to SmoMain.
  November 29, 1990 - pre-initialize vars to NIL in case overlay absent.
  March 22, 1996 - add DbaseWrite.
*)
FROM SYSTEM IMPORT ADDRESS;

TYPE
  Dbase3Pointer = ADDRESS;             (* define the opaque type here. *)

CONST
  AssertCount = 0 DIV ORD(NProcVars = 4);

BEGIN  (* module *)
  DbaseOpen  := DbaseOpenProcType(NIL);
  DbaseRead  := DbaseReadProcType(NIL);
  DbaseClose := DbaseCloseProcType(NIL);
  DbaseWrite := DbaseWriteProcType(NIL);
END SmooDb0. (* implementation module *)
(* CRC = 48254; 96 03 25 05 04 00 *)
