MODULE TestMed;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  September 4, 1993 12:59 AM 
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

TYPE
  SortProc = PROCEDURE( VAR ARRAY OF REAL, CARDINAL);

CONST
  TOL = 1.0E-6;            (* zero tolerance, as proportion of sdev. *)
VAR
  tol : REAL;              (* TOL * sdev. *)


PROCEDURE StatMedian( VAR AA : ARRAY OF REAL; nelem : CARDINAL) : REAL;
  (* Assumes a reasonable distribution of values. *)
  (* Uses fact that median must lie within mean +/- std deviation. *)
  (* Starts with partitioning at mean and mean +/- standard deviation, *)
  (* then does binary paritions from there. *)


  PROCEDURE Partition( first, last : CARDINAL; knife : REAL) : INTEGER;
    (* Partitions AA[first..last] into elements smaller than or greater  *)
    (* than knife, and return the largest index of smaller values. *)
    (* Elements equal to knife may end up anywhere in either half. *)
    (* if knife value is out of range of elements, returns first-1 or last *)
    VAR
      i, j : INTEGER;
      temp : REAL;
  BEGIN (* procedure Partition *)
    i := first;
    j := last;
    LOOP
      (* inequalities are strict to ensure loops will end. *)
      WHILE (j >= INTEGER(first)) AND (AA[j] > knife) DO DEC(j); END;
      WHILE (i <= INTEGER(last )) AND (AA[i] < knife) DO INC(i); END;
      IF i < j THEN 
        temp := AA[j];
        AA[j] := AA[i];
        AA[i] := temp;
        DEC(j);
        INC(i);
      ELSE 
        RETURN j;
      END; (* if i *)
    END; (* loop  *)
  END Partition; (* procedure *)

  (**** tried this, but to my surprise seemed a bit slower:

  PROCEDURE Partition( first, last : CARDINAL; cut : REAL) : INTEGER;
    (* Partitions AA[first..last] into elements smaller than or greater
       than cut, and return the largest index of smaller values.
       Elements equal to cut may end up anywhere in either half.
       if cut value is out of range of elements, returns first-1 or last.
    *)
    VAR
      i, j : INTEGER;
      iChanging, jChanging : BOOLEAN;
      temp : REAL;
  BEGIN (* procedure Partition *)
    i := first;
    j := last;
    LOOP
      iChanging := TRUE;
      jChanging := TRUE;
      WHILE iChanging OR jChanging DO
        (* One can partition more quickly with two while loops,
           but this way has the advantage of partioning in the
           middle for constant arrays, which speeds convergence.
        *)
        IF jChanging THEN
          IF (j >= INTEGER(first)) AND (AA[j] >= cut) THEN 
            DEC(j);
            IF i > j THEN
              EXIT;
            END; (* if i *)
          ELSE
            jChanging := FALSE;
          END;
        END; (* if jChanging *)
        IF iChanging THEN
          IF (i <= INTEGER(last) ) AND (AA[i] <= cut) THEN
            INC(i);
            IF i > j THEN
              EXIT;
            END; (* if i *)
          ELSE
            iChanging := FALSE;
          END;
        END; (* if iChanging *)
      END; (* while iChanging *)
      temp := AA[j];
      AA[j] := AA[i];
      AA[i] := temp;
      DEC(j);
      INC(i);
      IF i > j THEN
        EXIT;
      END; (* if i *)
    END; (* loop  *)
    RETURN j;
  END Partition; (* procedure *)

  ****)

  (**** original, recursive version:

    This also assumes that which is relative to first. If we were to
    use this proc again, we should change that assumption, and make
    which be absolute, as we did in the non-recursive version.

  PROCEDURE StatSelect( first, last, which : CARDINAL; xLow, xHigh : REAL
                      ) : REAL;
    (* uses Avg(xLow, xHigh) to partition AA[first..last] *)
    (* The assumption is that the data are somewhat evenly distributed. *)
    VAR
      xMid : REAL;
      iCut, iMid, iMidRel : INTEGER;
  BEGIN (* procedure StatSelect *)
    IF first > last THEN
      HALT;
    END; (* if first *)
    IF first = last THEN
      RETURN AA[first];
    END; (* if first *)
    xMid := (xLow + xHigh) / 2.0;
    IF ABS(xLow -xHigh) < tol THEN
      RETURN xMid;
    END; (* if ABS *)
    iMid := Partition( first, last, xMid);
    iMidRel := iMid - INTEGER(first);
    IF INTEGER(which) <= iMidRel THEN
      RETURN StatSelect( first, iMid, which, xLow, xMid);
    ELSE
      RETURN StatSelect( iMid+1, last, INTEGER(which)-iMidRel-1, xMid, xHigh);
    END; (* if iMidRel *)
  END StatSelect; (* procedure *)

  ****)

  PROCEDURE StatSelect( first, last, which : CARDINAL; xLow, xHigh : REAL
                      ) : REAL;
    (* Non-recursive version: *)
    (* uses Avg(xLow, xHigh) to partition AA[first..last] *)
    (* The assumption is that the data are somewhat evenly distributed. *)
    VAR
      xMid : REAL;
      iMid : INTEGER;
  BEGIN (* procedure StatSelect *)
    LOOP
      IF first > last THEN
        HALT;
      END; (* if first *)
      IF first = last THEN
        RETURN AA[first];
      END; (* if first *)
      xMid := (xLow + xHigh) / 2.0;
      IF ABS(xLow -xHigh) < tol THEN
        RETURN xMid;
      END; (* if ABS *)
      iMid := Partition( first, last, xMid);
      IF INTEGER(which) <= iMid THEN
        last  := iMid;
        xHigh := xMid;
      ELSE
        first := iMid+1;
        xLow  := xMid;
      END;
    END; (* loop  *)
  END StatSelect; (* procedure *)



  PROCEDURE CompStats( VAR mean, sdev : REAL);
    VAR
      i : CARDINAL;
      x, n, t, t2, dif : REAL;
  BEGIN (* procedure CompStats *)
    t := 0.0;
    t2:= 0.0;
    FOR i := 0 TO nelem-1 DO
      x  := AA[i];
      t  := t  + x;
      t2 := t2 + x*x;
    END; (* for i *)
    n    := FLOAT(nelem);
    mean := t / n;
    dif  := t2/n - mean*mean;
    IF dif <= 0.0 THEN
      sdev := 0.0;
    ELSE
      sdev := MathLib0.sqrt( dif);
    END; (* if dif *)
    tol := sdev * TOL;
    IF tol < TOL THEN
      tol := TOL;
    END; (* if tol *)
  END CompStats; (* procedure *)


  PROCEDURE TopSelect() : REAL;  
    (*
      This procedure partitions the data at the mean and at mean +/- sdev.
      (depending on shape). The median is guaranteed to lie in this range.
      If the data are at all reasonable, then recursive partitioning on
      decreasing intervals will locate the mean in roughly 2N comparisons.(?)
      Here's how we deal with the shape. iWanted is the index (0+) of the
      median. iMean is the index of the top of the partition below the
      mean (if there are any exact mean values, their position is
      undefined). There are several cases,  
      (M= mean, I=Imean, L = low median), W= median wanted (even only).)

      ODD N: 
        left skew:   0,        7,8.      Mean 5. iMean < lowMedian
                     I      M  L

        right skew:    1,2,        9.    Mean 4. iMean >= low median
                         L  M 
                         I

      EVEN N:
        left skew:   0,     6,7,8.        Mean 5.25. iMean < low median.
                     I    M L W           so iWanted := low median + 1.


        right skew:  0,1, 2,        9.    Mean 3. iMean > low median.
                       LW I  M            so iWanted := low median
        
        balanced:    0,1         6,    9  Mean 4. iMean = low median.
                       IL  M              So we use a value between medians.

      So after finding the mean, the next search is to the side of the
      mean which does not have the tail.
    *)
    VAR
      mean, sdev : REAL;
      high, iWanted : CARDINAL;
      iMean, iSdev  : CARDINAL;
      meansdev : REAL;
  BEGIN (* procedure TopSelect *)
    CompStats( mean, sdev);
    (* avoid complications from almost constant datasets: *)
    IF sdev < mean * TOL THEN
      RETURN mean
    END; (* if sdev *)
    high := nelem-1;
    iMean := Partition( 0, high, mean);
    iWanted := high DIV 2;              (* this is actually "low median" *)
    IF iMean >= iWanted THEN            (* skewed to right; use left. *)
      IF NOT ODD(nelem) AND (iMean = iWanted) THEN
        RETURN mean;                    (* should average 2 medians here. *)
      END; (* if NOT *)
      meansdev := mean - sdev;
      iSdev := Partition( 0, iMean, meansdev) + 1;
      RETURN StatSelect(  iSdev, iMean, iWanted, meansdev, mean);
    ELSE                               (* skewed to left; use right. *)
      IF NOT ODD(nelem) THEN
        INC(iWanted);
      END;
      meansdev := mean + sdev;
      INC(iMean);
      iSdev := Partition( iMean, high, meansdev);
      RETURN StatSelect(  iMean, iSdev, iWanted, mean, meansdev);
    END;
  END TopSelect; (* procedure *)


BEGIN (* procedure StatMedian *)
  RETURN TopSelect();
END StatMedian; (* procedure *)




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


  VAR
    otherMedian : REAL;
    arr, ass : ARRAY [1..1000] OF REAL;
    n : CARDINAL;
    xx,  xi,  xs,  xf : REAL;
    tx,  ti,  ts,  tf : REAL;
    ttx, tti, tts, ttf : REAL;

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
  xx := StatMedian( ass, n);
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


BEGIN (* module TestMed *) 
  Random.RandomInit( 1234);
  ShellStatVars( 100, 0.0, 12.345678,  0.0);
  Alert;
  ShellStatVars( 100, 1.0, 12.345678,  0.5);
  Alert;
  ShellStatVars( 100, 1.0, 12.345678,  -0.5);

END TestMed. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

