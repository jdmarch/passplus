MODULE Hail2;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     Hailstone problem
Last Edit:  February 22, 1994 1:14 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Investigating hailstone problem.
  Assuming that there is some smallest N > 1 whose successors never fall
  to 1 (thus never fall below N), determine its bits, from LSB up.

  This version just shows the bit patterns that have not disqualified.

Revision History:
  February 22, 1994 - adapted from Hail1.MOD, with slimmer output and
    smaller range.
*)
IMPORT DebugPMD;
IMPORT Terminal;

CONST
  BigNum = 1024L * 1024L;
  HalfBig = BigNum DIV 2L;

VAR
  binstring : ARRAY [0..33] OF CHAR;


PROCEDURE NextBit( Level : CARDINAL; Nmul, Nadd, Smul, Sadd : LONGINT);
BEGIN
  IF Terminal.KeyPressed() THEN
    RETURN;
  END;
  OneWay( Level, "0", Nmul*2L, Nadd,        Smul*2L, Sadd);
  OneWay( Level, "1", Nmul*2L, Nmul + Nadd, Smul*2L, Smul + Sadd);
END NextBit;


PROCEDURE OneWay( Level : CARDINAL; ch : CHAR; Nmul, Nadd, Smul, Sadd : LONGINT);
  
BEGIN
  binstring[Level] := ch; binstring[Level+1] := 0C;
  LOOP
    IF Smul <= Nmul THEN
      IF Sadd <= Nadd THEN
        RETURN;
      END; (* if Sadd *)
    END;
    (* if the multiplier is odd, we can't tell whether the result is odd
       or even no matter what the adder is, so we need to probe deeper.
    *)
    IF ODD(Smul) THEN
      IF (Nmul >= HalfBig) OR (Smul >= HalfBig) THEN
        Terminal.WriteString(binstring);
        Terminal.WriteLn;
        RETURN;
      END;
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


BEGIN (* module Hail2 *) 
  binstring := "1";
  NextBit( 1, 2L, 1L, 3L, 2L)
END Hail2. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

