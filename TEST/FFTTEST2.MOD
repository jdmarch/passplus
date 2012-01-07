MODULE FFTTest2;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  March 13, 1995 9:28 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  testing Real FFT

Revision History:
  March 9-12, 1995 - new; FFTTest, tests FFTComplex.
  March 12, 1995 - FFTTest2, to test FFTReal.

*)
IMPORT DebugPMD;
FROM Storage IMPORT ALLOCATE;
IMPORT Random, MathLib0;
IMPORT DiagLog, TestBeep, TimerIO;
IMPORT FFTReal, FFTComplex;
CONST
  NN   = 2048;                 (* max # complex points *)
  IMAX = NN*2-1;


VAR
  complexData : POINTER TO ARRAY [0..IMAX] OF REAL;
  realData1, realData2 : POINTER TO ARRAY [0..NN+1] OF REAL;
    (* because the transformed data actually has one more complex
      point than input real points (though FFTReal squeezes the
      final (real) point into the imag part of the first (real) point.
    *)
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
  NEW( complexData);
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
    complexData^[ii*2] := xx;
    complexData^[ii*2+1] := 0.0;
    pow1 := pow1 + xx*xx;
  END;

  (* set realData2 to hold the transformed array (& time 5 reps) *)
  Start;
  FOR jj := 1 TO 5 DO
    realData2^ := realData1^;
    FFTReal.FFT( realData2^, NN, FALSE);
  END;
  Stop;

  (* unpack the first and last points from the first point. *)
  realData2^[NN]   := realData2^[1];
  realData2^[NN+1] := 0.0;
  realData2^[1]    := 0.0;

  (* compare against FFTComplex of same data: *)
  FFTComplex.FFT( complexData^, NN, FALSE);
  DiagLog.MsgEOL("Compare FFTReal to FFTComplex");
  FOR ii := 0 TO NN+1 DO
    yy := realData2^[ii];
    pow2 := pow2 + yy*yy*2.0;
    IF (ii <= 1) OR (ii>=NN) THEN
      (* the first and last freq components only contribute once to power. *)
      pow2 := pow2 - yy*yy;  
    END;
    xx := complexData^[ii];
    pow4 := pow4 + xx*xx;
    dif := yy - xx;
    IF (ABS(dif) > 1.0E-14) THEN
      DiagLog.Card( ii DIV 2);
      DiagLog.Real( yy, 10);
      DiagLog.Msg( " ");
      DiagLog.Real( xx, 10);
      DiagLog.Msg( " ");
      DiagLog.Real( dif, 15);
      DiagLog.EOL;
    END;
  END;
  FOR ii := NN+2 TO IMAX DO
    xx := complexData^[ii];
    pow4 := pow4 + xx*xx;
  END;

  (* repack the first and last points into the first point. *)
  realData2^[1] := realData2^[NN];

  (* Now invert the FFTReal, and check we are back where we started. *)
  FFTReal.FFT( realData2^, NN, TRUE);
  DiagLog.MsgEOL("original,  IF(F()),  dif");
  FOR ii := 0 TO NN-1 DO
    yy := realData1^[ii];
    xx := realData2^[ii] / FLOAT(NN) * 2.0;
    pow3 := pow3 + xx*xx;
    dif := yy - xx;
    IF (ABS(dif) > 1.0E-14) THEN
      DiagLog.Card( ii DIV 2);
      DiagLog.Real( yy, 5);
      DiagLog.Msg( " ");
      DiagLog.Real( xx, 15);
      DiagLog.Msg( " ");
      DiagLog.Real( dif, 5);
      DiagLog.EOL;
    END;
  END;

  (* now check proc PSD. *)
  FFTReal.PSD( realData1^, NN);
  FOR ii := 0 TO NN DIV 2 DO
    pow5 := pow5 + realData1^[ii];
  END;

  DiagLog.MsgCardEOL("n complex pts= ", NN);
  DiagLog.MsgRealEOL("input power  = ", pow1, 5);
  DiagLog.MsgRealEOL("RealFFT power= ", pow2/FLOAT(NN), 5);
  DiagLog.MsgRealEOL("InvRFFT power= ", pow3, 5);
  DiagLog.MsgRealEOL("CmpxFFT power= ", pow4/FLOAT(NN), 5);
  DiagLog.MsgRealEOL("RealPSD power= ", pow5*2.0/FLOAT(NN), 5);

END FFTTest2.
(* CRC = 99999; 99 99 99 99 99 99 *)
