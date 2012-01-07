MODULE FFTTest3;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  March 13, 1995 10:25 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  testing Real FFT

Revision History:
  March 9-12, 1995 - new; FFTTest, tests FFTComplex.
  March 12, 1995 - FFTTest2, to test FFTReal vs FFTComplex.
  March 13, 1995 - FFTTest3, to time FFTReal

*)
IMPORT DebugPMD;
FROM Storage IMPORT ALLOCATE;
IMPORT Random, MathLib0;
IMPORT DiagLog, TestBeep, TimerIO;
IMPORT FFTReal;
CONST
  NN   = 4096;                 (* max # real points *)


VAR
  realData1, realData2 : POINTER TO ARRAY [0..NN-1] OF REAL;
  ii : CARDINAL;
  xx,yy : REAL;
  pow1, pow2, pow3, pow4, pow5 : REAL;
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
  NEW( realData1);
  NEW( realData2);
  DiagLog.Init("FFT.LOG");
  pow1 := 0.0;
  pow2 := 0.0;
  pow3 := 0.0;
  pow4 := 0.0;
  pow5 := 0.0;

  (* set realData1 to hold the original real array *)
  FOR ii := 0 TO NN-1 DO
    xx := MathLib0.sin( 3.1415926535 * FLOAT(ii) / 16.0) + 1.0 +
          Random.RandomReal();
    realData1^[ii] := xx;
    pow1 := pow1 + xx*xx;
  END;

  (* set realData2 to hold the transformed array (& time 5 reps) *)
  Start;
  FOR jj := 1 TO 50 DO
    realData2^ := realData1^;
  END;
  Stop;
  Start;
  FOR jj := 1 TO 5 DO
    realData2^ := realData1^;
    FFTReal.PSD( realData2^, NN);
  END;
  Stop;

  FOR ii := 0 TO NN DIV 2 DO
    yy := realData2^[ii];
    pow2 := pow2 + yy*yy;
  END;

  DiagLog.MsgCardEOL("n real pts   = ", NN);
  DiagLog.MsgRealEOL("input power  = ", pow1, 5);
  DiagLog.MsgRealEOL("RealPSD power= ", pow2*2.0/FLOAT(NN), 5);

END FFTTest3.
(* CRC = 99999; 99 99 99 99 99 99 *)
