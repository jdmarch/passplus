IMPLEMENTATION MODULE MedianReal;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 4, 1993 2:04 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Find the median of an array of REAL numbers.
  Uses a modification of Randomized Select algorithm, O(n) run time.
  Instead of randomizing, uses statistical properties of the numbers
  to define the initial partitions.
  See Cormen et al "Introduction to Algorithms", 1990, p 187 for
  original algorithm.

  Rate on 20 Mhz 386 w/287 coprocessor is about 4-5000 points per second
  for even distribution. Worst case (?) of extreme bimodal is about
  2000 points per second. (Not counting per call overhead, of course,
  which is about 5 ms.)

  In contrast, Shell sort, O(n^1.25?), is about 2000 pts per second
  (for 500 points) for even distribution, and about the same for bimodal.
  For 5000 points, I expect it would be down to about 1000 pts per second.
  For 20 points, it is a little quicker, about 3000 pts per second.

  Note: I originally tried Cormen's worst case O(n) algorithm, which is
  also faster than Shell but slower than this one, typically. It uses
  the median of medians of groups of five as the partition value at
  each level of recursion. It would be the best for pathological
  datasets. It is in file Median2R.MOD, and seems quite robust.

Revision History:
  September 3-4, 1993 - new. This module has been pretty well tested
    empirically using TestMed2.MOD, but it is tricky enough that
    I wouldn't want it in the field without further testing. In
    contrast, Median2R.MOD (worst case linear) seems pretty solid.

*)
IMPORT MathLib0;

PROCEDURE Median( VAR AA : ARRAY OF REAL; nelem : CARDINAL; TOL : REAL
                ) : REAL;
  (* tolerance is used for convergence in some cases. *)
  (* Assumes a reasonable distribution of values. *)
  (* Uses fact that median must lie within mean +/- std deviation. *)
  (* Starts with partitioning at mean and mean +/- standard deviation, *)
  (* then does binary paritions from there. *)



  PROCEDURE Partition( first, last : CARDINAL; cut : REAL) : INTEGER;
    (* Partitions AA[first..last] into elements smaller than or greater  *)
    (* than cut, and return the largest index of smaller values. *)
    (* Elements equal to cut may end up anywhere in either half. *)
    (* if cut value is out of range of elements, returns first-1 or last *)
    VAR
      i, j : INTEGER;
      temp : REAL;
  BEGIN (* procedure Partition *)
    i := first;
    j := last;
    LOOP
      (* inequalities are strict to ensure loops will end. *)
      WHILE (j >= INTEGER(first)) AND (AA[j] > cut) DO DEC(j); END;
      WHILE (i <= INTEGER(last )) AND (AA[i] < cut) DO INC(i); END;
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



  PROCEDURE FindMinimum( first, last : CARDINAL) : REAL;
    VAR
      i : CARDINAL;
      x, min : REAL;
  BEGIN (* procedure FindMinimum *)
    min := AA[first];
    FOR i := first+1 TO last DO
      x := AA[i];
      IF x < min THEN
        min := x;
      END; (* if x *)
    END; (* for i *)
    RETURN min;
  END FindMinimum; (* procedure *)


  PROCEDURE FindMaximum( first, last : CARDINAL) : REAL;
    VAR
      i : CARDINAL;
      x, max : REAL;
  BEGIN (* procedure FindMaximum *)
    max := AA[first];
    FOR i := first+1 TO last DO
      x := AA[i];
      IF x > max THEN
        max := x;
      END; (* if x *)
    END; (* for i *)
    RETURN max;
  END FindMaximum; (* procedure *)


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
      IF first = last THEN
        RETURN AA[first];
      END; (* if first *)
      xMid := (xLow + xHigh) / 2.0;
      IF ABS(xLow -xHigh) < TOL THEN
        RETURN xMid;
      END; (* if ABS *)
      iMid := Partition( first, last, xMid);
      IF iMid < INTEGER(first) THEN
        (* ensure that we don't spin our wheels for long: *)
        xLow := FindMinimum( first, last);
      ELSIF iMid = INTEGER(last) THEN
        xHigh := FindMaximum( first, last);
      ELSIF iMid >= INTEGER(which) THEN
        last  := iMid;
        xHigh := xMid;
      ELSE
        first := iMid+1;
        xLow  := xMid;
      END; (* if iMid *)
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
  END CompStats; (* procedure *)


  PROCEDURE TopSelect() : REAL;  
    (*
      This procedure partitions the data at the mean and at mean +/- sdev.
      (depending on shape). The median is guaranteed to lie in this range.
      If the data are reasonable, then partitioning on decreasing intervals 
      will locate the mean in less than 2N comparisons. Worst case
      might take O(N^2) comparisons, but in tests, did much better than
      Shell sort for large N even on skew bimodals.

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
                       IL  M              So we average the 2 medians.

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
    IF sdev < TOL THEN
      RETURN mean
    END;
    high := nelem-1;
    iMean := Partition( 0, high, mean);
    iWanted := high DIV 2;              (* this is actually "low median" *)
    IF iMean >= iWanted THEN            (* skewed to right; use left. *)
      IF NOT ODD(nelem) AND (iMean = iWanted) THEN          (* balanced. *)
        RETURN (FindMaximum( 0, iMean) + FindMinimum( iMean+1, high)) /2.0;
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


BEGIN (* procedure Median *)
  RETURN TopSelect();
END Median; (* procedure *)


END MedianReal. (* implementation module *)
(* CRC = 00940; 93 09 04 02 04 46 *)
