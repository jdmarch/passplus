MODULE FFTTest;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  March 12, 1995 10:32 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  testing FFT

Revision History:
  March 9-12, 1995 - new

*)
IMPORT DebugPMD;
FROM Storage IMPORT ALLOCATE;
IMPORT Random, MathLib0;
IMPORT DiagLog, TestBeep, TimerIO;
IMPORT FFT1, FFT5;
CONST
  NN = 2048;
  IMAX = NN*2-1;

VAR
  data1, data1a, data2, data3 : POINTER TO ARRAY [0..IMAX] OF REAL;
  ii : CARDINAL;
  xx : REAL;
  pow1, pow2 : REAL;
  jj : CARDINAL;
  dif : REAL;

PROCEDURE Start;
BEGIN
  TimerIO.ResetTimer;
END Start;


PROCEDURE Stop;
BEGIN
  TimerIO.WriteTimer( TimerIO.GetTimer());
END Stop;


BEGIN
  NEW(data1);
  NEW(data1a);
  NEW(data2);
  NEW(data3);
  DiagLog.Init("FFT.LOG");
(*  FFT2.Init(NN);*)
  FOR ii := 0 TO IMAX DO
    xx := MathLib0.sin( 3.1415926535 * FLOAT(ii) / 16.0) + 1.0;
    (***
    IF ODD(ii) THEN
      xx := 0.0;
    ELSE
      xx := Random.RandomReal();
    END; (* if ODD *)
    xx := FLOAT( ii MOD 64 + ii MOD 16 + ii MOD 8 + ii MOD 2) +
          Random.RandomReal();
    ***)
    data1^[ii] := xx;
  END;
  Start;
  FOR jj := 1 TO 5 DO
    data1a^ := data1^;
    FFT5.FFT( data1a^, NN, FALSE);
  END;
  Stop;
  data2^ := data1a^;

  data1a^ := data1^;
  (* compare against validated version FFT1: *)
  FFT1.FFT( data1a^, NN, FALSE);
  DiagLog.MsgEOL("Compare FFT5 to FFT1");
  FOR ii := 0 TO IMAX DO
    dif := data2^[ii] - data1a^[ii];
    IF ABS(dif) > 1.0E-15 THEN
      DiagLog.Card( ii DIV 2);
      DiagLog.Real( data2^[ii], 10);
      DiagLog.Msg( " ");
      DiagLog.Real( data1a^[ii], 10);
      DiagLog.Msg( " ");
      DiagLog.Real( dif, 15);
      DiagLog.EOL;
    END; (* if ABS *)
  END;

  FFT5.FFT( data1a^, NN, TRUE);
  pow1 := 0.0;
  pow2 := 0.0; 
  DiagLog.MsgEOL("original, IF(F), IF");
  FOR ii := 0 TO IMAX DO
    data1a^[ii] := data1a^[ii] / FLOAT(NN);
    data3^[ii] := data1a^[ii] - data1^[ii];
    IF ABS(data3^[ii]) > 1.0E-15 THEN
      DiagLog.Card( ii DIV 2);
      DiagLog.Real( data1^[ii], 5);
      DiagLog.Msg( " ");
      DiagLog.Real( data3^[ii], 15);
      DiagLog.Msg( " ");
      DiagLog.Real( data2^[ii], 5);
      DiagLog.EOL;
    END;
    pow1 := pow1 + data1a^[ii] * data1a^[ii];
    pow2 := pow2 + data2^[ii] * data2^[ii];
  END;
  DiagLog.MsgCardEOL("n complex pts= ", NN);
  DiagLog.MsgRealEOL("input power  = ", pow1, 5);
  DiagLog.MsgRealEOL("output power = ", pow2/FLOAT(NN), 5);
END FFTTest.
(* CRC = 99999; 99 99 99 99 99 99 *)
