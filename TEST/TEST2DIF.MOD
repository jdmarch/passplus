MODULE Temp;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  November 19, 1994 5:40 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT DebugPMD;
FROM SYSTEM IMPORT ADDRESS,ADR, SETREG, GETREG, CODE, AX, DX, CX, DS, SI;
IMPORT Random, WriteOut;

CONST
  Count = 10000;
  CountL = VAL(LONGINT, Count);
  Range = 4095;


VAR
  i, samp, prev  : CARDINAL;
  dif, prevDif : INTEGER;
  tot1 : LONGINT;
  ratio : REAL;

BEGIN (* module temp *) 
  tot1 := 0L;
  FOR i := 0 TO Count DO
    samp := Random.RandomCard( Range);
    IF i # 0 THEN
      dif := INTEGER(prev) - INTEGER(samp);
      IF i > 1 THEN
        INC(tot1, ABS(dif - prevDif))
      END;
      prevDif := dif;
    END;
    prev := samp;
  END;
  ratio := FLOAT( VAL(CARDINAL, (tot1 + (CountL DIV 2L) ) DIV (CountL-1L)) ) /
           FLOAT(Range);
  WriteOut.WriteReal( ratio, 10, 5);
END Temp.
(* CRC = 99999; 99 99 99 99 99 99 *)

