MODULE DTAwake;
(*
System:     Data Translation DT2821 board.
Last Edit:  April 30, 1988 12:20 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Unfreeze interrupts by sending non-specific EOI to both interrupt
  controllers. Note, this could screw up another interrupt in progress,
  so use with care.

  Assumes 240 base address.

Revision History:

*)
FROM SYSTEM IMPORT DISABLE, ENABLE, OUTBYTE, OUTWORD;
BEGIN (* module DTAwake *) 
  DISABLE;
  OUTBYTE(20h,20h);
  OUTBYTE(0a0h, 20h);
  OUTWORD(240h, 0);
  OUTWORD(24ch, 0);
  ENABLE;
END DTAwake. (* module *)

