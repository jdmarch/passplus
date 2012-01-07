MODULE Dif28;
(*
System:     
Last Edit:  March 4, 1991 8:46 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Look for a cube and a 4th power which differ by 28

Revision History:

*)
IMPORT DebugPMD;
FROM MathLib0 IMPORT sqrt;

VAR
  i, i3 : CARDINAL;
  a, b : REAL;
BEGIN (* module Dif28 *) 
  FOR i := 5 TO 39 BY 2 DO
    i3 := i*i*i;
    a := sqrt(sqrt(FLOAT(i3 + 28)));
    b := sqrt(sqrt(FLOAT(i3 - 28)));
    IF FLOAT(TRUNC(a))=a THEN
      HALT;
    END; (* if FLOAT *)
    IF FLOAT(TRUNC(b))=b THEN
      HALT;
    END; (* if FLOAT *)
  END; (* for i *)
END Dif28. (* module *)

