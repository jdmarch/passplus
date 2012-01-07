IMPLEMENTATION MODULE FFTComplex;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  April 7, 1995 10:24 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  FFT. Algorithm from Numerical Recipes four1, but with indices starting
  at 0, not 1, and with hand-coded FPP code.

  Timing on 20-Mhz 3886 w/287. 2048 complex points, 5 iterations.

  FFT1: straight M2:                   21.86 sec
  FFT3: M2 compiled code w/o WAIT      20.82
  FFT4: hand-coded innner loop         17.19
  FFT5: also middle loop               15.55

  Note: 
    the outer loop is executed log2(nn) times
    the middle loop is executed nn-1 times, total
    the inner loop is executed nn(log2(nn)) times, total.

  For M2 memory allocation (limit less than 64Kb, so 32Kb, corresponding
  to a limit of 4K real data points or 2K complex data points.

Revision History:
  March 10, 1995 - new, straight from Numerical Recipes, for comparison.
  March 10, 1995 - FFT3 replaces some M2 with assembler equivalent to
    remove WAIT commands.
  March 11-12, 1995 - FFT4: use FP stack in the inner loop.
  March 12, 1995 - FFT5; use FP stack on middle loop; & keep wi & wr there.
  March 12, 1995 - rename module to FFTComplex.
  April 7, 1995 - add Numerical Recipes Copyright notice before shipping.
*)
FROM SYSTEM IMPORT CODE;
IMPORT MathLib0;
CONST
  PI2 = 3.1415926535897932 * 2.0;

PROCEDURE CopyrightText;
  VAR
    a : ARRAY [0..80] OF CHAR;
BEGIN
  a :=
" FFT Copyright (C) 1987, 1988 Numerical Recipes Software; 1995 Delta Software ";
END CopyrightText;

PROCEDURE FFT
          ( VAR data         : ARRAY OF REAL;    (* in/out; complex pairs *)
                nn           : CARDINAL;         (* number complex points *)
                inversion    : BOOLEAN           (* TRUE -> IFFT * nn *)
          );
  (* Complex FFT. nn MUST be a power of 2. 
    Complex points are in pairs: real0, imag0, real1, imag1, ...
    The nn frequency bands of output are centered at f=
      0                      (= fsamp = -fsamp)
      fsamp/nn
      fsamp/nn * 2
      fsamp/nn * 3
      ...
      famp/nn  * (nn/2-2)
      famp/nn  * (nn/2-1)
      fsamp/2
      -fsamp/nn  * (nn/2-1)   (or nn/2+1)
      -fsamp/nn  * (nn/2-2)   (or nn/2+2)
      ...
      -fsamp/nn * 3           (or nn-3)
      -fsamp/nn * 2           (or nn-2)
      -fsamp/nn               (or nn-1)
  *)
  VAR
    (** ** ** DO NOT change these vars, it will screw up the in-line code!!! *)
    n, mmax, m, j, istep, i : CARDINAL;
    wtemp, wr, wpr, wpi, wi, theta, tempr, tempi : REAL;

BEGIN
  (* Bit reversal *)
  n := nn * 2;
  j := 0;
  FOR i := 0 TO n-2 BY 2 DO
    IF j > i THEN
      tempr   := data[i];
      data[i] := data[j];
      data[j] := tempr;
      tempr     := data[i+1];
      data[i+1] := data[j+1];
      data[j+1] := tempr;
    END;
    m := nn;        (*** Note simplifed from NR. WHY did they shift??? *)
    WHILE (m >= 2) AND (j >= m) DO
      DEC( j, m);
      m := m DIV 2;
    END;
    INC( j, m);
  END;

  (* main algorithm *)
  mmax := 2;
  WHILE n > mmax DO
    istep := mmax * 2;
    theta := PI2 / FLOAT(mmax);
    IF inversion THEN
      theta := - theta;
    END;
    wtemp := MathLib0.sin(theta * 0.5);
    wpr   := wtemp * wtemp * (-2.0);
    wpi   := MathLib0.sin(theta);
    (** wpr and wpi are held on the stack for the rest of the iteration:
      wr and wi exist only in FP stack:
      wr := 1.0;
      wi := 0.0;
    **)
    CODE( 0DDH,046H,0D6H);  (* FLD   QWORD PTR [BP-002A]            *)
    CODE( 0DDH,046H,0CEH);  (* FLD   QWORD PTR [BP-0032]            *)
    CODE( 0D9H,0EEH     );  (* FLDZ         *)
    CODE( 0D9H,0E8H     );  (* FLD1         *)

    FOR m := 1 TO mmax-1 BY 2 DO
      i := m;
      WHILE i <= n DO
        j := i + mmax;
        (***
        tempr := wr * data[j-1] - wi * data[j  ];
        tempi := wr * data[j  ] + wi * data[j-1];
        data[j-1] := data[i-1] - tempr;
        data[j  ] := data[i  ] - tempi;
        data[i-1] := data[i-1] + tempr;
        data[i  ] := data[i  ] + tempi;
        ***)
        (* See FFT5A.ASM for register details: *)

        CODE( 0C5H,076H,00AH);  (* LDS   SI,[BP+000A]           *)
        CODE( 08BH,0FEH     );  (* MOV   DI,SI          *)
        CODE( 0C1H,0E1H,003H);  (* SHL   CX,03          *)
        CODE( 003H,0F1H     );  (* ADD   SI,CX          *)
        CODE( 08BH,04EH,0BCH);  (* MOV   CX,[BP-0044]           *)
        CODE( 0C1H,0E1H,003H);  (* SHL   CX,03          *)
        CODE( 003H,0F9H     );  (* ADD   DI,CX          *)
				 
        CODE( 0D9H,0C0H     );  (* FLD   ST             *)
        CODE( 0D9H,0C0H     );  (* FLD   ST             *)
        CODE( 0DDH,004H     );  (* FLD   QWORD PTR [SI]         *)
        CODE( 0DCH,0C9H     );  (* FMUL  ST(1),ST               *)
        CODE( 0D8H,0CCH     );  (* FMUL  ST,ST(4)               *)
        CODE( 083H,0EEH,008H);  (* SUB   SI, 8          *)
        CODE( 0DDH,004H     );  (* FLD   QWORD PTR [SI]         *)
        CODE( 0DCH,0CBH     );  (* FMUL  ST(3), ST              *)
        CODE( 0D8H,0CDH     );  (* FMUL  ST,ST(5)               *)
        CODE( 0DEH,0C2H     );  (* FADDP ST(2), ST              *)
        CODE( 0DEH,0EAH     );  (* FSUBP ST(2),ST               *)
        CODE( 0DDH,005H     );  (* FLD   QWORD PTR [DI]         *)
        CODE( 0D9H,0C0H     );  (* FLD   ST             *)
        CODE( 0D8H,0C2H     );  (* FADD  ST,ST(2)               *)
        CODE( 0DDH,01DH     );  (* FSTP  QWORD PTR [DI]         *)
        CODE( 0DEH,0E1H     );  (* FSUBRP ST(1),ST              *)
        CODE( 083H,0EFH,008H);  (* SUB   DI, 8          *)
        CODE( 0DDH,005H     );  (* FLD   QWORD PTR [DI]         *)
        CODE( 0D9H,0C0H     );  (* FLD   ST             *)
        CODE( 0D8H,0C3H     );  (* FADD  ST,ST(3)               *)
        CODE( 0DDH,01DH     );  (* FSTP  QWORD PTR [DI]         *)
        CODE( 0D8H,0E2H     );  (* FSUB  ST,ST(2)               *)
        CODE( 0DDH,01CH     );  (* FSTP  QWORD PTR [SI]         *)
        CODE( 083H,0C6H,008H);  (* ADD   SI, 8          *)
        CODE( 0DDH,01CH     );  (* FSTP  QWORD PTR [SI]         *)
        CODE( 0DDH,0D8H     );  (* FSTP  ST             *)
        
        INC(i, istep);
      END;

      (****
      wtemp := wr;
      wr := wr*wpr - wi*wpi + wr;
      wi := wi*wpr + wtemp*wpi + wi;
      ***)
      CODE( 0D9H,0C1H     );  (* FLD  ST(1)           *)
      CODE( 0D9H,0C1H     );  (* FLD  ST(1)           *)
      CODE( 0D8H,0CDH     );  (* FMUL ST,ST(5)                *)
      CODE( 0DEH,0C3H     );  (* FADDP ST(3),ST               *)
      CODE( 0D9H,0C0H     );  (* FLD ST               *)
      CODE( 0D8H,0CCH     );  (* FMUL ST,ST(4)                *)
      CODE( 0DEH,0C3H     );  (* FADDP ST(3),ST               *)
      CODE( 0D9H,0C1H     );  (* FLD ST(1)            *)
      CODE( 0D8H,0CCH     );  (* FMUL ST,ST(4)                *)
      CODE( 0DEH,0C2H     );  (* FADDP ST(2),ST               *)
      CODE( 0D8H,0CCH     );  (* FMUL  ST,ST(4)               *)
      CODE( 0DEH,0E9H     );  (* FSUBP ST(1),ST               *)

    END;
    (* clear the register variables from the FP stack: *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST             *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST             *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST             *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST             *)

    mmax := istep;
  END; (* while n *)
END FFT;

BEGIN;
  CopyrightText;
END FFTComplex.
(* CRC = 38466; 95 04 07 10 24 34 *)
