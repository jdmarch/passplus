IMPLEMENTATION MODULE Handles;
(*
System:     General
Last Edit:  June 19, 1988 8:58 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Allow more handles in Logitech M2 program.

Revision History:
  June 19, 1988 - from pmi, who got it from john Mc.
*)
FROM EnvironUtils IMPORT GetPSP;
FROM SYSTEM       IMPORT ADR, SIZE, ADDRESS;
FROM LowLevel     IMPORT Fill, Move;

TYPE hand = ARRAY[ 0 .. 255 ] OF CHAR;
VAR Handles : hand;

  PROCEDURE MakeBigTable;
  VAR
    psp        : ADDRESS;
    pspNumber  : POINTER TO CARDINAL;
    pspHandles : POINTER TO ADDRESS;
  BEGIN
    Fill( ADR( Handles ), SIZE( Handles ), 255 );
    psp.OFFSET := 0;
    psp.SEGMENT := GetPSP( );
    pspNumber := psp + 50;
    pspHandles := psp + 52;
    Move( pspHandles^, ADR( Handles ), pspNumber^ );
    pspNumber^ := 255;
    pspHandles^ := ADR( Handles );
  END MakeBigTable;

BEGIN
  MakeBigTable;
END Handles. (* implementation module *)


