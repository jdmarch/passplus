IMPLEMENTATION MODULE NumTypes;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)


  PROCEDURE REALToReal8( TheReal: REAL ): Real8;
    BEGIN
      RETURN Real8(TheReal);
    END REALToReal8;

  PROCEDURE Real8ToREAL( TheReal8: Real8 ): REAL;
    BEGIN
      RETURN REAL( TheReal8 );
    END Real8ToREAL;


BEGIN
  L0 := VAL( LONGINT, 0 );
  L1 := VAL( LONGINT, 1 );
  L2 := VAL( LONGINT, 2 );
  L65535 := VAL( LONGINT, 65535 );
  R8TenPowers[0] := 10.0;
  R8TenPowers[1] := 100.0;
  R8TenPowers[2] := 10000.0;
  R8TenPowers[3] := 1.0E8;
  R8TenPowers[4] := 1.0E16;
  R8TenPowers[5] := 1.0E32;
  R8TenPowers[6] := 1.0E64;
  R8TenPowers[7] := 1.0E128;
  R8TenPowers[8] := 1.0E256;
END NumTypes.
