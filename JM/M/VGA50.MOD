MODULE VGA50;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  December 9, 1994 11:31 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Initial test program to try switching to VGA 50-line screen.
  Works fine. Info from Ferraro, page 577. Note I omitted the code that
  fetched, saved, and restored the current display page number.

  Also note that in practice we would probably want to save the previous
  mode number.
  

Revision History:
  December 9, 1994 - new

*)
FROM SYSTEM IMPORT CODE,AX,BX,DX,CX,DS,ES,SI,DI, SWI,
  OUTWORD, GETREG, SETREG, ADDRESS, ADR, WORD;

PROCEDURE Set50Row( block : CARDINAL);
  CONST
    MiscInfoAdr = 0000:0487H;
    MiscInfoBit = BITSET{1};
  VAR
    miscInfoAdr : ADDRESS;
BEGIN 
  miscInfoAdr := MiscInfoAdr;
  SETREG( AX, 0500H);        (* set active page to 0 *)
  CODE(55H); SWI(10H); CODE(5DH);

  SETREG( AX, 1202H);        (* select 400 scan lines *)
  SETREG( BX, 30H);
  CODE(55H); SWI(10H); CODE(5DH);

  (* Set mode without changing mode. *)
  SETREG( AX, 0F00H);          (* read mode *)
  CODE(55H); SWI(10H); CODE(5DH);
  CODE(0B4H, 00H);           (* move ah,0: set mode *)
  CODE(55H); SWI(10H); CODE(5DH);

  SETREG( AX, 1112H);        (* set 8x8 rom char set into specified block *)
  SETREG( BX, block);
  CODE(55H); SWI(10H); CODE(5DH);

  (* Enable cursor emulation *)
  miscInfoAdr^ := WORD(BITSET(miscInfoAdr^) + MiscInfoBit);

  (* Set cursor position to a block *)
  SETREG( CX, 0600H);
  SETREG( AX, 0100H);
  CODE(55H); SWI(10H); CODE(5DH);

  (* Disable cursor emulation *)
  miscInfoAdr^ := WORD(BITSET(miscInfoAdr^) - MiscInfoBit);

  (* Adjust the underline location to line 7 *)
  OUTWORD( 03D4H, 0714H);
END Set50Row;


BEGIN (* module VGA50 *) 
  Set50Row( 0);
END VGA50.
(* CRC = 50812; 94 12 09 11 31 46 *)

