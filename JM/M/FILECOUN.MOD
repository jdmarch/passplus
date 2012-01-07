IMPLEMENTATION MODULE FileCount;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  April 22, 1995 6:43 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Calculate system file table information.

Revision History:
  April 22, 1995 - new.
*)
IMPORT SYSTEM, LowLevel;

PROCEDURE FilesEquals() : CARDINAL;
  (* Return the value of the system parameter FILES=xxx *)
  (* See Undocumented DOS, 1st edition, chapter 4, p 193 *)
  TYPE
    PAC = POINTER TO ARRAY [0..2] OF CARDINAL;
  VAR
    regs : LowLevel.regpack;
    addr : SYSTEM.ADDRESS;
    pac : PAC;
    nn : CARDINAL;

  PROCEDURE FollowPointer;
    (* returns with pac equalling original addr, and addr set to next link. *)
  BEGIN
    pac := PAC(addr);
    addr.SEGMENT := pac^[1];
    addr.OFFSET  := pac^[0];
  END FollowPointer;

BEGIN
  nn := 0;
  regs.a.x := 5200H;        (* undoc funct 52H; get list of lists *)
  LowLevel.msdos(regs);
  addr.SEGMENT := regs.es;
  addr.OFFSET  := regs.b.x + 4;
  FollowPointer;
  WHILE addr.OFFSET # 0FFFFH DO
    FollowPointer;
    INC(nn, pac^[2]);
  END;
  RETURN nn;
END FilesEquals;

BEGIN  (* module FileCount *)
END FileCount.
(* CRC = 52270; 95 04 22 06 43 32 *)


