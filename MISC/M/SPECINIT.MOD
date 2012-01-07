IMPLEMENTATION MODULE SpecInit;
(*
Copyright (c) Delta Software, 1993
System:     Kohl spectrophotometer system
Last Edit:  August 31, 1993 7:43 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Tiny replacement of InitLogitech for Kohl Spec program.

Revision History:
  August 31, 1993 - new.
*)
IMPORT Break, Storage, RTSMain;
IMPORT VStorage, ErrorManager;

PROCEDURE InitRepertoire;
  (* initialize memory allocation system *)
  VAR a : ARRAY [0..80] OF CHAR;
BEGIN (* procedure InitRepertoire *)
  a := "  (c) Copyright Delta Software 1993. All rights reserved.  ";
  VStorage.DosAvail   := Storage.Available;
  VStorage.DosAlloc   := Storage.ALLOCATE;
  VStorage.DosDealloc := Storage.DEALLOCATE;
  RTSMain.InstallTermProc( ErrorManager.DoTermProcs );
END InitRepertoire; (* procedure *)

BEGIN  (* module SpecInit *)
  InitRepertoire;
END SpecInit. (* implementation module *)
(* CRC = 24702; 93 08 31 19 43 28 *)


