MODULE Hail1;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     Hailstone problem
Last Edit:  February 22, 1994 12:44 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Investigating hailstone problem.
  Assuming that there is some smallest N > 1 whose successors never fall
  to 1 (thus never fall below N), determine its bits, from LSB up.

Revision History:
  February 22, 1994 - new
*)
IMPORT DebugPMD;
IMPORT Terminal, LongIO;

CONST
  BigNum = MAX(LONGINT);
  HalfBig = BigNum DIV 2L;

PROCEDURE Spaces( n : CARDINAL);
  VAR
    i : CARDINAL;
BEGIN
  FOR i := 1 TO n DO
    Terminal.Write(" ");
  END; 
END Spaces;


PROCEDURE WritePair( n1, n2 : LONGINT);
BEGIN
  LongIO.WriteLongInt( n1, 1);
  Terminal.Write(",");
  LongIO.WriteLongInt( n2, 1);
END WritePair;



PROCEDURE NextBit( Level : CARDINAL; Nmul, Nadd, Smul, Sadd : LONGINT);
BEGIN
  IF Terminal.KeyPressed() THEN
    RETURN;
  END;
  OneWay( Level, 0, Nmul*2L, Nadd,        Smul*2L, Sadd);
  OneWay( Level, 1, Nmul*2L, Nmul + Nadd, Smul*2L, Smul + Sadd);
END NextBit;


PROCEDURE OneWay( Level, bit : CARDINAL; Nmul, Nadd, Smul, Sadd : LONGINT);
BEGIN
  Spaces( Level);
  Terminal.Write( CHR(ORD("0") + bit));
  Terminal.Write( "(");
  WritePair(Nmul, Nadd);
  Terminal.WriteString( ") ");
  LOOP
    WritePair(Smul, Sadd);
    Terminal.WriteString( "; ");
    IF Smul <= Nmul THEN
      Terminal.WriteString("*** ");
      IF Sadd <= Nadd THEN
        Terminal.WriteString("END ***");
        Terminal.WriteLn;
        RETURN;
      END; (* if Sadd *)
    END;
    (* if the multiplier is odd, we can't tell whether the result is odd
       or even no matter what the adder is, so we need to probe deeper.
    *)
    IF ODD(Smul) THEN
      IF (Nmul >= HalfBig) OR (Smul >= HalfBig) THEN
        Terminal.WriteString(" TOO BIG"); Terminal.WriteLn;
        RETURN;
      END;
      Terminal.WriteLn;
      NextBit( Level+1, Nmul, Nadd, Smul, Sadd);
      RETURN;
    END;
    (* The multiplier is even. So the result will have the parity of the
      adder: if even, then we divide by two. If odd, then we multiply by
      three, add one, which will result in an even number, so we'll then
      divide by two and test again.
    *)
    IF ODD(Sadd) THEN
      Smul := Smul DIV 2L * 3L;        (* = Smul * 3 / 2 *)
      Sadd := Sadd DIV 2L * 3L + 2L;   (* = ((Sadd * 3) + 1) / 2  *)
    ELSE
      Smul := Smul DIV 2L;
      Sadd := Sadd DIV 2L;
    END;
  END; (* loop  *)
END OneWay;


BEGIN (* module Hail1 *) 
  NextBit( 2, 2L, 1L, 3L, 2L)
END Hail1. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

