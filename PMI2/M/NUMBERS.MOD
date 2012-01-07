(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE Numbers;
(*
 * JDM February 6, 1990 - fix bug in LToR8, R8ToL.
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
 *)

IMPORT NumTypes;

TYPE
  LongConverter =
    RECORD
      CASE : BOOLEAN OF
        TRUE: long: LONGINT;
      | FALSE: locard, hicard: CARDINAL;
      END;
    END;


  PROCEDURE Between(min, x, max : CARDINAL) : CARDINAL;
    BEGIN
      IF min > max THEN
        max := min;
      END;
      IF x > max THEN
        RETURN max;
      ELSIF x < min THEN
        RETURN min;
      ELSE
        RETURN x;
      END;
    END Between;


  PROCEDURE C( num: LONGINT ): CARDINAL;
    BEGIN
      RETURN VAL( CARDINAL, num );
    END C;

(***
  PROCEDURE I( num: LONGINT ): INTEGER;
    BEGIN
      RETURN VAL( INTEGER, num );
    END I;
***)

  PROCEDURE CardIsBetween(min, x, max: CARDINAL): BOOLEAN;
    BEGIN
      RETURN (x >= min) AND (x <= max);
    END CardIsBetween;

  PROCEDURE CardSqrt( n: CARDINAL ): CARDINAL;
    VAR a2,b2,ab,t: CARDINAL;
    BEGIN
      a2 := 0;
      ab :=0;
      b2 := 1;
      WHILE b2 <= n DO
        b2 := 4*b2
      END;
      WHILE b2 # 1 DO
        ab := ab DIV 2;
        b2 := b2 DIV 4;
        t := a2 + 2*ab + b2;
        IF t <= n THEN
          a2 := t;
          ab := ab+b2;
        END
      END;
      RETURN ab;
    END CardSqrt;


  PROCEDURE IntIsBetween(min, x, max: INTEGER): BOOLEAN;
    BEGIN
      RETURN (x >= min) AND (x <= max);
    END IntIsBetween;


(***
  PROCEDURE IntMin(first, second : INTEGER) : INTEGER;
    BEGIN
      IF first<second THEN
        RETURN (first);
      ELSE
        RETURN (second);
      END;
    END IntMin;
***)

  PROCEDURE IntMax(first, second : INTEGER) : INTEGER;
    BEGIN
      IF first>second THEN
        RETURN (first);
      ELSE
        RETURN (second);
      END;
    END IntMax;


  PROCEDURE Lc( num: CARDINAL ): LONGINT;
    BEGIN
      RETURN VAL( LONGINT, num );
    END Lc;

  PROCEDURE Li( num: INTEGER ): LONGINT;
    BEGIN
      RETURN VAL( LONGINT, num );
    END Li;

(***
  PROCEDURE LowestCommonDenom(n1, n2 : INTEGER) : INTEGER;
    BEGIN
      n1 := ABS(n1);
      n2 := ABS(n2);
      WHILE n1#n2 DO
        IF n1 > n2 THEN
          n1 := n1-n2;
        ELSE
          n2 := n2-n1;
        END;
      END;
      RETURN n1;
    END LowestCommonDenom;
***)


  PROCEDURE Min(first, second : CARDINAL) : CARDINAL;
    BEGIN
      IF first<second THEN
        RETURN (first);
      ELSE
        RETURN (second);
      END;
    END Min;

  PROCEDURE Max(first, second : CARDINAL) : CARDINAL;
    BEGIN
      IF first>second THEN
        RETURN (first);
      ELSE
        RETURN (second);
      END;
    END Max;

(***
  PROCEDURE Power(x, n : CARDINAL) : CARDINAL;
      (*Returns x raised to the nth power.*)
    VAR
      w, z, i : CARDINAL;
    BEGIN
      w := x;
      i := n;
      z := 1;
      WHILE i<>0 DO
        IF ODD(i) THEN
          z := z*w;
        END;
        i := i DIV 2;
        IF i<>0 THEN
          w := w*w;
        END;
      END;
      RETURN (z);
    END Power;
***)



(*These two procedures look stupid, but the compilers are
  inconsistent about whether you can use VAL, TRUNC, and FLOAT to
  convert between reals, integers and longints.  This conversion method
  works with all M2 compilers.*)
(**** NOTE: Both procedures ASSUME argument IS NON-NEGATIVE. *)
(***   They need sign-testing logic to work with negative numbers. *)

(* Note: These are Logitech versions; would need fluffing up for JPI or *)
(* other compiler where REAL is a short type. In that case, you must *)
(* be sure to use long reals in R8ToL (when computing locard),  *)
(* and in LToR8 (when adding low and high components), *)
(* to avoid loss of precision. *)


  PROCEDURE R8ToL( x: NumTypes.Real8 ): LONGINT;
    (* Note: truncates fractional part; does not round. *)
    VAR
      c : LongConverter;
      y : NumTypes.Real8;
    BEGIN
      IF x < 65536.0 THEN
        RETURN VAL( LONGINT, TRUNC(x) );
      ELSE
        c.hicard := TRUNC(x / 65536.0);
        c.locard := TRUNC(x - FLOAT(c.hicard) * 65536.0);
        RETURN c.long;
      END
    END R8ToL;

  PROCEDURE LToR8( TheLong: LONGINT ): NumTypes.Real8;
    VAR
      tmpreal: NumTypes.Real8;
      c : LongConverter;
    BEGIN
      c.long := TheLong;
      tmpreal := FLOAT(c.locard);
      IF c.hicard # 0 THEN
        tmpreal := tmpreal + FLOAT(c.hicard) * 65536.0;
      END; (* if c.hicard *)
      RETURN tmpreal;
    END LToR8;

(***
  PROCEDURE R8ToInt( x: NumTypes.Real8 ): INTEGER;
    BEGIN
      (*Let the RTS worry about errors here.*)
      RETURN TRUNC(x);
    END R8ToInt;
***)

  PROCEDURE IntToR8( TheInt: INTEGER ): NumTypes.Real8;
    VAR
      tmpreal: REAL;
      tmpr8: NumTypes.Real8;
    BEGIN
      tmpreal := FLOAT( TheInt );
      tmpr8 := NumTypes.REALToReal8(tmpreal);
      RETURN tmpr8;
    END IntToR8;


  END Numbers.
(* CRC = 06543; 92 12 03 12 11 02 *)
