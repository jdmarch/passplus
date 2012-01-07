MODULE TestMed2;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  September 4, 1993 9:08 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test new module MedianReal.

Revision History:
  September 2, 1993 - new
*)
IMPORT DebugPMD;
IMPORT Random, TimerIO, Terminal, MathLib0, Delay;
IMPORT RealInOut, CardinalIO;
IMPORT MedianReal;

TYPE
  SortProc = PROCEDURE( VAR ARRAY OF REAL, CARDINAL);

CONST
  TOL = 1.0E-6;            (* zero tolerance, as proportion of sdev. *)
VAR
  tol : REAL;              (* TOL * sdev. *)


PROCEDURE ISort( VAR AA : ARRAY OF REAL; last : CARDINAL);
  (* Insertion sort. *)
  VAR
    num : REAL;
    j,k : CARDINAL;
BEGIN (* procedure ISort *)
  FOR j:= 1 TO last DO
    num := AA[j];
    k := j;
    WHILE (k > 0) AND (num < AA[k-1]) DO
      AA[k] := AA[k-1];
      DEC(k);
    END;
    AA[k] := num;
  END; (* for *)
END ISort; (* procedure *)



PROCEDURE ShellSort( VAR AA : ARRAY OF REAL; last : CARDINAL);
  (* from Sedgewick, with indices adjusted for 0-based array. *)
  VAR
    num : REAL;
    ii, jj, nextj, hh : CARDINAL;
BEGIN (* procedure ShellSort *)
  hh := 1;
  REPEAT
    hh := 3*hh + 1;
  UNTIL hh > last + 1;
  REPEAT
    hh := hh DIV 3;
    FOR ii := hh TO last DO
      num := AA[ii];
      jj := ii;
      LOOP
        nextj := jj-hh;
        IF AA [nextj] <= num  THEN
          EXIT;
        END; (* if AA *)
        AA[jj] := AA[nextj];
        jj := nextj;
        IF jj < hh THEN
          EXIT
        END; (* if jj *)
      END; (* loop  *)
      AA[jj] := num;
    END; (* for ii *)
  UNTIL hh = 1;
END ShellSort; (* procedure *)


PROCEDURE SimpleMedian( how : SortProc; 
                        VAR arr : ARRAY OF REAL; nelem : CARDINAL) : REAL;
  VAR
    half : CARDINAL;
BEGIN (* procedure SimpleMedian *)
  how( arr, nelem-1);
  half := nelem DIV 2;
  otherMedian := arr[nelem-1-half];
  RETURN arr[half];
END SimpleMedian; (* procedure *)

PROCEDURE Heading( st : ARRAY OF CHAR);
BEGIN (* procedure Heading *)
  Terminal.WriteString( st);
  Terminal.WriteLn;
END Heading; (* procedure *)


PROCEDURE ClearTimes;
BEGIN (* procedure ClearTimes *)
  ti := 0.0;
  ts := 0.0;
  tf := 0.0;
  tx := 0.0;
  tti := 0.0;
  tts := 0.0;
  ttf := 0.0;
  ttx := 0.0;
END ClearTimes; (* procedure *)

PROCEDURE Start;
BEGIN (* procedure Start *)
  CopyArray;
  TimerIO.ResetTimer;
END Start; (* procedure *)


PROCEDURE Stop( VAR t, tt : REAL);
  VAR
    x : REAL;
BEGIN (* procedure Stop *)
  x := TimerIO.GetTimer();
  t := t + x;
  tt := tt + x;
END Stop; (* procedure *)



PROCEDURE TimeShell;
BEGIN (* procedure TimeShell *)
  Start;
  xs := SimpleMedian( ShellSort, ass, n);
  Stop( ts, tts);
END TimeShell; (* procedure *)


PROCEDURE TimeInsert;
BEGIN (* procedure TimeInsert *)
  Start;
  xi := SimpleMedian( ISort, ass, n);
  Stop( ti, tti);
END TimeInsert; (* procedure *)


PROCEDURE TimeFancy;
BEGIN (* procedure TimeFancy *)
(*  Start;*)
(*  xf := Median2R.Median( ass, n);*)
(*  Stop( tf, ttf);*)
END TimeFancy; (* procedure *)


PROCEDURE TimeStat;
BEGIN (* procedure TimeStat *)
  Start;
  xx := MedianReal.Median( ass, n, tol);
  Stop( tx, ttx);
END TimeStat; (* procedure *)



PROCEDURE WriteTimes( VAR t1, t2 : REAL);
BEGIN (* procedure WriteTimes *)
  Terminal.WriteString("   ");TimerIO.WriteTimer(t1);
  Terminal.WriteString("-> ");TimerIO.WriteTimer(t2);
  t1 := 0.0;
  t2 := 0.0;
END WriteTimes; (* procedure *)



PROCEDURE CheckTime( VAR t1, t2 : REAL; interval : CARDINAL);
BEGIN (* procedure CheckTime *)
  IF n MOD interval = 0 THEN
    WriteTimes(t1, t2);
  END;
END CheckTime; (* procedure *)


PROCEDURE CheckResults( x1, x2 : REAL);
  VAR
    look : REAL;
BEGIN (* procedure CheckResults *)
  IF x1 # x2 THEN
    IF ODD(n) THEN
      IF tol < ABS(x1-x2) THEN
        HALT;
      END; (* if x1 *)
    ELSIF (x2 > x1+tol) OR (x2 < otherMedian-tol) THEN
      look := otherMedian;
      HALT;
    END; (* if ODD *)
    RETURN;
    Terminal.WriteString("                  ");
    CardinalIO.WriteCardinal( n,4);
    RealInOut.WriteReal( x1, 15);
    RealInOut.WriteReal( x2, 15);
    Terminal.WriteLn;
  END;
END CheckResults; (* procedure *)


PROCEDURE FillArrays( kmul, kadd, slope : REAL);
  VAR 
    j : CARDINAL;
    x : REAL;
BEGIN (* procedure FillArrays *)
  FOR j := 1 TO n DO
    x := Random.RandomReal()*kmul + kadd + FLOAT(j) * slope;
    arr[j] := x;
  END;
END FillArrays; (* procedure *)


PROCEDURE DupeArray(max : CARDINAL);
  (* after FillArrays from 1 to n, dupe the array up to max *)
  VAR 
    i,j : CARDINAL;
BEGIN (* procedure DupeArray *)
  i := 1;
  j := n+1;
  WHILE j <= max DO
    arr[j] := arr[i];
    INC(i);
    IF i > n THEN
      i := 1;
    END; (* if i *)
    INC(j);
  END; (* while j *)
END DupeArray; (* procedure *)



PROCEDURE CopyArray;
  VAR 
    j : CARDINAL;
BEGIN (* procedure CopyArray *)
  FOR j := 1 TO n DO
    ass[j] := arr[j];
  END;
END CopyArray; (* procedure *)


PROCEDURE ShellFancy500;
BEGIN (* procedure ShellFancy500 *)
  Heading( "Shell vs Fancy, 1 to 500 by 20s");
  ClearTimes;
  FOR n := 1 TO 500 DO
    FillArrays( 1.0, 0.0, 0.0);
    TimeShell;
    TimeFancy;
    CheckTime( ts, tf, 20);
    CheckResults(xs, xf);
  END; (* for i *)
  Terminal.WriteLn;
  WriteTimes( tts, ttf);
END ShellFancy500; (* procedure *)


PROCEDURE ShellVsInsert;
  VAR
    rep : CARDINAL;
BEGIN (* procedure ShellVsInsert *)
  Heading( "Insertion vs Shell, 1000 groups of 5, 10, 20");
  ClearTimes;
  n := 5;
  WHILE n <=20 DO
    FOR rep := 1 TO 1000 DO
      FillArrays( 1.0, 0.0, 0.0);
      TimeInsert;
      TimeShell;
      CheckResults( xi, xs);
    END; (* for rep *)
    WriteTimes( ti, ts);
    n := 2 * n;
  END; (* while n *)
  WriteTimes( tti, tts);
END ShellVsInsert; (* procedure *)





PROCEDURE ShellStatVars( nn : CARDINAL; kmul, kadd, slope : REAL);
BEGIN (* procedure ShellStatVars *)
  Terminal.WriteString( "Shell vs Stat, kmul, kadd, slope: ");
  RealInOut.WriteReal(kmul, 15);
  RealInOut.WriteReal(kadd, 15);
  RealInOut.WriteReal(slope, 15);
  Terminal.WriteLn;

  ClearTimes;
  FOR n := 1 TO nn DO
    FillArrays( kmul, kadd, slope);
    TimeShell;
    TimeStat;
    CheckTime( ts, tx, 20);
    CheckResults(xs, xx);
  END; (* for i *)
  Terminal.WriteLn;
  WriteTimes( tts, ttx);
END ShellStatVars; (* procedure *)



PROCEDURE ShellStatBimodal( width : REAL; n1, n2 : CARDINAL);
  VAR
    count : CARDINAL;
BEGIN (* procedure ShellStatBimodal *)
  Terminal.WriteString( "Bimodal, 10,000 points: ");
  RealInOut.WriteReal( width, 10);
  CardinalIO.WriteCardinal( n1, 4);
  CardinalIO.WriteCardinal( n2, 4);
  Terminal.WriteLn;

  ClearTimes;
  (* wasteful but easy: *)
  n := n1+n2;  
  FillArrays( width, 1.23456789, 0.0);
  n := n1;
  FillArrays( width, 0.987654321, 0.0);

  n := n1+n2;  
  FOR count := 1 TO 10000 DIV n DO
    TimeShell;
    TimeStat;
    IF count = 1 THEN
      CheckResults(xs, xx);
    END; (* if count *)
  END; (* for count *)

  Terminal.WriteLn;
  WriteTimes( tts, ttx);
END ShellStatBimodal; (* procedure *)


PROCEDURE TestBimodals( width : REAL);
BEGIN (* procedure TestBimodals *)
  ShellStatBimodal( width, 1,1);
  ShellStatBimodal( width, 1,2);
  ShellStatBimodal( width, 1,50);
  ShellStatBimodal( width, 1,500);
  ShellStatBimodal( width, 10,10);
  ShellStatBimodal( width, 200,200);
  ShellStatBimodal( width, 100,300);
END TestBimodals; (* procedure *)

PROCEDURE Alert;
  
BEGIN (* procedure Alert *)
  Terminal.Write( 7C);
  Delay.Delay( 10000);
  Terminal.Write( 7C);
END Alert; (* procedure *)



(**
  ShellStatVars( 500, 1.0, 0.0,        0.0);
  ShellStatVars( 100, 0.0, 12.345678,  0.0);
  ShellStatVars( 100, 1.0, 12.345678,  0.5);
  ShellStatVars( 100, 1.0, 12.345678,  -0.5);
  TestBimodals(0.0);
  TestBimodals(0.1);
  TestBimodals(1.0);
**)



  VAR
    otherMedian : REAL;
    arr, ass : ARRAY [1..4000] OF REAL;
    n : CARDINAL;
    xx,  xi,  xs,  xf : REAL;
    tx,  ti,  ts,  tf : REAL;
    ttx, tti, tts, ttf : REAL;



BEGIN (* module TestMed2 *) 
  Random.RandomInit( 1234);
  tol := 1.0E-6;
  n := 821;
  FillArrays( 1.0, 0.0, 0.0);
  DupeArray( 4000);
  n := 1000;
  ClearTimes;
  TimeShell;
  WriteTimes( ts, tts);
  n := 4000;
  ClearTimes;
  TimeShell;
  WriteTimes( ts, tts);

END TestMed2. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

