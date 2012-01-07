MODULE test;
(*
Copyright (c) Delta Software, 1995-1996. All rights reserved.
System:     PASS PLUS
Last Edit:  May 8, 1996 9:09 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT DebugPMD;

PROCEDURE RealIsNotInteger( x : REAL) : BOOLEAN;
BEGIN
  RETURN FLOAT(TRUNC(x)) # x;
END RealIsNotInteger;

PROCEDURE Test1( y : REAL);
  VAR
    x : REAL;
    z : REAL;
BEGIN
  x := 1.0/y;
  IF RealIsNotInteger(x) THEN
    HALT;
  END;
  z := y * FLOAT(10000);
  IF RealIsNotInteger(z) THEN
    HALT;
  END;
END Test1;

BEGIN
  Test1( 0.0625);
  Test1( 0.0125);
  Test1( 0.0025);
  Test1( 0.0005);
  Test1( 0.0001);

  Test1( 0.125);
  Test1( 0.025);
  Test1( 0.005);
  Test1( 0.001);
  Test1( 0.0002);

  Test1( 0.25);
  Test1( 0.05);
  Test1( 0.01);
  Test1( 0.002);
  Test1( 0.0004);

  Test1( 0.5);
  Test1( 0.1);
  Test1( 0.02);
  Test1( 0.004);
  Test1( 0.0008);

  Test1( 1.0);
  Test1( 0.2);
  Test1( 0.04);
  Test1( 0.008);
  Test1( 0.0016);
END test.
(* CRC = 99999; 99 99 99 99 99 99 *)

