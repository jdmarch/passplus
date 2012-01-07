MODULE testpsp;
(*
Copyright (c) Delta Software, 1995-1996. All rights reserved.
System:     PASS PLUS
Last Edit:  May 9, 1996 9:42 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Localize the bug in OS/2's file system support for dos calls (fixpak 5?)
  which causes DOS function 4E (find first) to corrupt the PSP.
  The bug does not occur from a real-dos box without FSFilter, nor
  from a real-dos box operating on (phony) drive A:

Revision History:
  May 9, 1996 - new
*)
IMPORT SYSTEM, DebugPMD;

  PROCEDURE TestPSP;
    VAR
      StrAdr : SYSTEM.ADDRESS;
      StrPtr : POINTER TO ARRAY [0..127] OF CHAR;
      leng : CARDINAL;
    BEGIN
      SYSTEM.SETREG( SYSTEM.AX, 6200H);
      SYSTEM.CODE( 55H);
      SYSTEM.SWI(21H);
      SYSTEM.CODE(5DH);
      SYSTEM.GETREG( SYSTEM.BX, StrAdr.SEGMENT);
      (* we now have the PSP segment. [0] is the length, [1] is a blank,
      and the first param starts in [2]. The bug sticks 2C in [8], which
      is the 7th character in the command line param.
      *)
      StrAdr.OFFSET := 80H;
      StrPtr := StrAdr;
      IF StrPtr^[8] = 2C THEN
        HALT;
      END;
    END TestPSP;


    PROCEDURE Test2;
      VAR
        TmpSet : BITSET;
        TmpStr : ARRAY [0..80] OF CHAR;
        err : CARDINAL;
    BEGIN
      TmpStr := "XXX";
      TmpSet := {0,1,2,4};
      TestPSP;
      SYSTEM.DOSCALL( 4EH, SYSTEM.ADR(TmpStr), TmpSet, err);
      TestPSP;
    END Test2;


BEGIN (* module test *) 
  Test2;
END testpsp.
(* CRC = 99999; 99 99 99 99 99 99 *)

