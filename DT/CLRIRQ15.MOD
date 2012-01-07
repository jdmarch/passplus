MODULE ClrIRQ15;
(*
System:     
Last Edit:  August 28, 1989 4:37 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Clear an IRQ 15 mask bit

Revision History:
  August 28, 1989 - first draft
*)
FROM SYSTEM IMPORT INBYTE, OUTBYTE;

VAR
  irq2 : BITSET;

BEGIN (* module ClrIRQ15 *) 
  INBYTE( 0a1h, irq2);
  EXCL( irq2, 15-8);
  OUTBYTE( 0a1h, irq2);
END ClrIRQ15. (* module *)

