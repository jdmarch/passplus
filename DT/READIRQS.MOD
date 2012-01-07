MODULE ReadIRQs;
(*
System:     
Last Edit:  April 28, 1988 1:26 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Report on the status of the IRQs

Revision History:
  April 27, 1988 - first draft
  April 28, 1988 - check if interrupts are enabled.
*)
FROM SYSTEM IMPORT INBYTE;
IMPORT SYSTEM;
FROM InOut IMPORT WriteCard, WriteString, WriteLn;

VAR
  irq1, irq2, flags : BITSET;
  i : CARDINAL;

PROCEDURE GetFlags() : BITSET;
  VAR
    temp : BITSET;
BEGIN (* procedure GetFlags *)
  SYSTEM.CODE(9ch, 58h);            (* PUSHF  POP AX *)
  SYSTEM.GETREG(SYSTEM.AX, temp);
  RETURN temp;
END GetFlags; (* procedure *)


BEGIN (* module ReadIRQs *) 
  INBYTE( 21h, irq1);
  INBYTE( 0a1h, irq2);
  flags := GetFlags();
  IF 9 IN flags THEN
    WriteString("Ints ON. ");
  ELSE
    WriteString("Ints OFF. ");
  END; (* if 9 *)

  WriteString("Masked: ");

  FOR i := 0 TO 7 DO
    IF i IN irq1 THEN
      WriteCard(i,2);
    END; (* if i *)
  END; (* for i *)

  FOR i := 0 TO 7 DO
    IF i IN irq2 THEN
      WriteCard( i+8, 3);
    END; (* if i *)
  END; (* for i *)

  WriteLn;
END ReadIRQs. (* module *)

