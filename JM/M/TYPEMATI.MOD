IMPLEMENTATION MODULE Typematic;
(*
Copyright (c) Delta Software, 2008. All rights reserved.
System:     General
Last Edit:  July 29, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:  Set BIOS Keyboard typematic rate

Revisions:
 July 29, 2008 - new

*)

IMPORT LowLevel, SYSTEM;

PROCEDURE Set( delay : Delay; interval : Interval);
  (* Set the initial delay (before repeat starts), and the repeat rate *)
  VAR
    regs : LowLevel.regpack;
BEGIN
  WITH regs DO
    a.x := 305H;
    b.h := CHR(delay);
    b.l := CHR(interval);
  END;
  LowLevel.Interrupt( 16H, regs);
END Set;


PROCEDURE Reset;
 (* Set back to default *)
  VAR
    regs : LowLevel.regpack;
BEGIN
  WITH regs DO
    a.x := 300H;
  END;
  LowLevel.Interrupt( 16H, regs);
END Reset;

END Typematic.
(* CRC = 22083;108 07 29 13 37 16 *)
