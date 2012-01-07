MODULE RunSmoc;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass/Smooth
Last Edit:  July 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Convert a dbase file to a SMD/SHD file.
  Standalone version.

Revision History:
  May 20, 1991 - new
  December 27, 1992 - remove imports which are now in PassBegEnd.
  November 11, 1993 - add call to PassRegister.Init;
  July 9, 2008 - consolidate multiple startup calls into call to CommonInit.
*)
IMPORT PassBegEnd, PSCMain;

BEGIN
  PassBegEnd.CommonInit;
  PSCMain.Convert( FALSE);
  PassBegEnd.ShutDownAtEnd;
END RunSmoc.
(* CRC = 37001;108 07 09 21 25 18 *)
