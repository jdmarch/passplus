MODULE BensBase;
(*
System:     
Last Edit:  April 15, 1991 11:41 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Testing base module for BensMerge.mod

Revision History:
  April 15, 1991 -new
*)
IMPORT InitLogitech, DebugPMD, SYSTEM;
(* Logitech *)
IMPORT ErrorCode, RTSMain;
(* PMI *)
IMPORT DBIndxes, Drectory, EnvironUtils, FileIO, M2Strings, ModBase3,
  PosUtils, StrConv, StrEdit, StringIO, VStorage;
(* JM *)
IMPORT DBMisc, Environ2, FileModes, OsInterface;


BEGIN (* module BensBase *) 
  OsInterface.OverlayCall("BENSMERG.OVL");
END BensBase. (* module *)

