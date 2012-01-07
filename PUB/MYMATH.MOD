IMPLEMENTATION MODULE MyMath;
  (***************************************************************
   *      Daniel Leduc                     November, 1986        *
   *      301 W. Union Ave., #9                                  *
   *      Monticello, AR  71655                                  *
   *      Converted to Logitech:  January 17, 1987               *
   * Copyright 1987   by Daniel J. Leduc                         *
   * This module is released to whomever can make good use of    *
   * it, though I reserve the right to alter and use it in my    *
   * commercial and noncommercial projects as I desire.  If      *
   * you use it please mention in your program and documentation *
   * from whom you got it, and I'd appreciate a postcard letting *
   * me know who is using it.                                    *
   ***************************************************************)
  FROM MathLib0 IMPORT sqrt, arctan;
  PROCEDURE ProbT(T : REAL; df : CARDINAL) : REAL;
    (* This function procedure returns the area from -infinity
      to T under a Student's T distribution with df degrees
      of freedom.  It is essentially a translation of 
      Algorithm AS 3 from the Applied Statistical Algorithms
      of the Royal Statistical Society.                  
                                                             *)
    (*Reference-
      Griffiths, P., and I.D. Hill, eds.  1985.  Applied Statistics
      Algorithms.  Ellis Horwood Ltd., Chichester. 307 p.
      ISBN 0-470-20184-3   
                                                              *)
    (*  Translated by Daniel Leduc            December, 1986 
        Monticello, Arkansas                                 *)
    CONST
      Zero = 0.0;
      One = 1.0;
      Two = 2.0;
      Half = 0.5;
      G1 = 0.3183098862;
    (* G1 is the reciprocal of PI *)
    VAR
      A, B, C, F, S, FK, P : REAL;
      k, ks, idf, im2, ioe : INTEGER;
    BEGIN
      P := Zero;
      (* If degrees of freedom are less than one return a 
        negative probability.*)
      IF (df < 1) THEN
        RETURN -1.0;
      END;
      F := FLOAT(df);
      A := T/sqrt(F);
      B := F/(F + (T * T));
      idf := df;
      im2 := idf - 2;
      ioe := df MOD 2;
      S := One;
      C := One;
      F := One;
      ks := 2 + ioe;
      FK := FLOAT(ks);
      IF (im2 >= 2) THEN
        k := ks;
        LOOP
          C := C * B * (FK - One)/FK;
          S := S + C;
          IF (S = F) THEN
            EXIT;
          END;
          F := S;
          FK := FK + Two;
          k := k + 2;
          IF (k > im2) THEN
            EXIT;
          END;
        END;
      END;
      IF (ioe <> 1) THEN
        P := Half + Half * A * sqrt(B) * S;
        RETURN P;
      END;
      IF (df = 1) THEN
        S := Zero;
      END;
      P := Half + (A * B * S + arctan(A)) * G1;
      RETURN P;
    END ProbT;
  PROCEDURE Round(x : REAL; decimals : CARDINAL) : REAL;
    (* This function procedure returns x rounded to decimals 
      decimal places.                                        *)
    CONST
      ten = 10.0;
    VAR
      i : CARDINAL;
      y : REAL;
      sign : BOOLEAN;
    BEGIN
      sign := FALSE;
      IF x<0.0 THEN
        sign := TRUE;
        y := -x;
      ELSE
        y := x;
      END;
      FOR i := 1 TO decimals DO
        y := y*ten;
      END;
      y := FLOAT(TRUNC(y+0.5));
      FOR i := 1 TO decimals DO
        y := y/ten;
      END;
      IF sign THEN
        y := -y;
      END;
      RETURN y;
    END Round;
  PROCEDURE Stats(VAR Nprime, X, Y, SumX, SumY, VarX, VarY, Cov : REAL);
  (* This procedure calculates a running covariance, and sums and
     variances for both X and Y  by a stable one-pass algorithm.     *)
    VAR
      MuX, MuY, N : REAL;
    BEGIN
      N := Nprime;
      IF (N = 0.0) THEN
        SumX := 0.0;
        SumY := 0.0;
      END;
      Nprime := Nprime+1.0;
      SumX := SumX+X;
      SumY := SumY+Y;
      MuX := SumX/Nprime;
      MuY := SumY/Nprime;
      IF (N = 0.0) THEN
        Cov := 0.0;
        VarX := 0.0;
        VarY := 0.0;
      ELSE
        Cov := (N/Nprime)*Cov+((MuX-X)*(MuY-Y))/N;
        VarX := (N/Nprime)*VarX+((MuX-X)*(MuX-X))/N;
        VarY := (N/Nprime)*VarY+((MuY-Y)*(MuY-Y))/N;
      END;
    END Stats;
  PROCEDURE Swap(VAR Var1, Var2 : REAL);
    (* This procedure swaps two real numbers.
                                               *)
    VAR
      Var3 : REAL;
    BEGIN
      Var3 := Var1;
      Var1 := Var2;
      Var2 := Var3;
    END Swap;
  PROCEDURE TProb(P : REAL; df : CARDINAL) : REAL;
    (* This function returns the value of T from a 
      Student's T distribution which corresponds to the
      probability level P and degrees of freedom df.
      From a little reading it appears that this must be done
      with some form of search procedure.  I chose the simplex
      method of Nelder and Mead for this purpose.  I got the
      simplex algorithm from Byte, May, 1984.    
                                                             
   Daniel Leduc                          December, 1986    
   Monticello, AR
                                                           *)
    CONST
      maxit = 100;
      maxerr = 1.0E-10;
      alfa = 1.0;
      beta = 0.5;
      gamma = 2.0;
    (* alfa, beta, and gamma are respectively the coefficients
      of reflection, contraction, and expansion. *)
    VAR
      T, Tbest, Tworst, NextT, DeltaBest, DeltaWorst, DeltaNext : REAL;
      iteration : CARDINAL;
    BEGIN
      iteration := 0;
      Tbest := 0.158;
      Tworst := 3.291;
      DeltaBest := ABS(ProbT(Tbest,df)-P);
      DeltaWorst := ABS(ProbT(Tworst,df)-P);
      REPEAT
        INC(iteration);
        IF DeltaBest>DeltaWorst THEN
          Swap(Tbest, Tworst);
          Swap(DeltaBest, DeltaWorst);
        END;
        (* First attempt to reflect. *)
        NextT := (1.0 +  alfa) * Tbest - alfa * Tworst;
        DeltaNext := ABS(ProbT(NextT,df)-P);
        IF DeltaNext<DeltaBest THEN
          (* NextT is better than Tbest *)
          (* accept it *)
          Tbest := NextT;
          DeltaBest := DeltaNext;
          (* and try to expand it *)
          NextT := gamma*Tworst+(1.0-gamma)*Tbest;
          DeltaNext := ABS(ProbT(NextT,df)-P);
          IF DeltaNext<DeltaBest THEN
            (* If it's better yet accept it. *)
            Tbest := NextT;
            DeltaBest := DeltaNext;
          END;
        ELSE
          IF DeltaNext< DeltaWorst THEN
            (* NextT is better than the Tworst*)
            (* accept it. *)
            Tworst := NextT;
            DeltaWorst := DeltaNext;
          ELSE
            (* NextT is worse than worst *)
            (* contract *)
            NextT := beta * Tworst  + (1.0 -beta) * Tbest;
            DeltaNext := ABS(ProbT(NextT,df)-P);
            IF DeltaNext<DeltaWorst THEN
              (* Contraction is better so accept it. *)
              Tworst := NextT;
              DeltaWorst := DeltaNext;
            ELSE
              (* Contraction is worse so shrink worst. *)
              Tworst := (Tworst + Tbest)* beta;
              DeltaWorst := ABS(ProbT(Tworst,df)-P);
            END;
          END;
        END;
      UNTIL (DeltaWorst<=maxerr) OR (iteration >= maxit);
      T := (Tbest + Tworst)/2.0;
      (* This procedure returns a positive T if convergence is
        achieved and -999.0 if it isn't.*)
      IF (iteration >= maxit) THEN
        RETURN -999.0;
      ELSE
        RETURN T;
      END;
    END TProb;
  BEGIN
  END MyMath.

