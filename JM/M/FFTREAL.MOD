IMPLEMENTATION MODULE FFTReal;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  March 13, 1995 9:56 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  FFT

Revision History:
  March 12, 1995 - new. Based on Numerical Recipes realft.
  March 13, 1995 - fold c2 into wi and wr. 
    Change FOR into LOOP, in preparation for in-line code.
  March 13, 1995 - switch FFT loop to in-line code from FFT6A.ASM
    Also for loop in PSD.
*)
FROM SYSTEM IMPORT CODE;
IMPORT MathLib0;
IMPORT FFTComplex;
CONST
  PI = 3.1415926535897932;

PROCEDURE FFT
          ( VAR data         : ARRAY OF REAL;    (* reals in, cmplx pairs out *)
                nn           : CARDINAL;         (* number real points *)
                inversion    : BOOLEAN           (* TRUE -> IFFT * nn/2 *)
          );
  (* Real FFT. nn MUST be a power of 2. 
    Complex output is in pairs: real0, imag0, real1, imag1, ...
    The 1 + nn/2 frequency bands of output are centered at f=
      0                       (DC component)
      fsamp/nn
      fsamp/nn * 2
      fsamp/nn * 3
      ...
      fsamp/nn  * (nn/2-2)
      fsamp/nn  * (nn/2-1)
      fsamp/nn  * (nn/2)      (Nyquist freq component)

    The first and last freq components are real; in order to squeeze them
    both into the original array, the final (Nyquist freq) value is put into
    the imaginary part (which is zero) of the first (0 freq) value.

    Likewise, when doing an inverse, this procedure assumes that the input
    values have been squeezed in this way.
  *)
  VAR  
    ii,jj: CARDINAL;
    c2, h1r, h1i, h2r, h2i : REAL;
    wr, wi, wpr, wpi, wtemp, theta, tempr, tempi : REAL;
BEGIN (* procedure FFT *)
  theta := PI/FLOAT(nn DIV 2);
  IF inversion THEN
    c2 := 0.5;
    theta := -theta;
  ELSE
    c2 := -0.5;
    FFTComplex.FFT( data, nn DIV 2, FALSE);
  END;
  wtemp := MathLib0.sin(0.5*theta);
  wpr := -2.0*wtemp*wtemp;
  wpi := MathLib0.sin(theta);
  wr := c2 + wpr*c2;
  wi := wpi * c2;
  c2 := 0.5;                 (* used as source for constant 0.5 *)
  (**
  ii := 0;
  jj := nn;
  **)
  CODE( 0B8H,010H,000H);  (* MOV   AX,Index2      *)
  CODE( 0C5H,076H,00AH);  (* LDS   SI,DataAdr     *)
  CODE( 08BH,0FEH     );  (* MOV   DI,SI          *)
  CODE( 08BH,04EH,008H);  (* MOV   CX,NN          *)
  CODE( 0C1H,0E1H,003H);  (* SHL   CX,LgNumSz     *)
  CODE( 003H,0F1H     );  (* ADD   SI,CX          *)
  CODE( 0DDH,046H,0C6H);  (* FLD   WI             *)
  CODE( 0DDH,046H,0BEH);  (* FLD   WR             *)

  LOOP
    (**
    INC(ii,2);
    DEC(jj,2);
    IF ii=jj THEN
      EXIT;
    END;
    **)

    CODE( 003H,0F8H     );  (* ADD  DI,AX               *)
    CODE( 02BH,0F0H     );  (* SUB  SI,AX               *)
    CODE( 03BH,0FEH     );  (* CMP  DI,SI               *)
    CODE( 072H,006H     );  (* JB   SHORT continue      *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST                 *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST                 *)
    CODE( 0EBH,065H     );  (* JMP   SHORT postloop     *)
                            (* continue:                *)

    (**
    h1r := c2 * (data[ii  ] + data[jj  ]);
    h1i := c2 * (data[ii+1] - data[jj+1]);
    h2r := data[ii+1] + data[jj+1];
    h2i := data[ii  ] - data[jj  ];
    **)
    CODE( 0DDH,004H     );  (* FLD   DataJ              *)
    CODE( 0D9H,0C0H     );  (* FLD   ST                 *)
    CODE( 0DDH,005H     );  (* FLD   DataI              *)
    CODE( 0DCH,0E1H     );  (* FSUBR ST(1),ST           *)
    CODE( 0DEH,0C2H     );  (* FADDP ST(2),ST           *)
    CODE( 0DDH,044H,008H);  (* FLD   DataJ1             *)
    CODE( 0D9H,0C0H     );  (* FLD   ST                 *)
    CODE( 0DDH,045H,008H);  (* FLD   DataI1             *)
    CODE( 0DCH,0E1H     );  (* FSUBR ST(1),ST           *)
    CODE( 0DEH,0C2H     );  (* FADDP ST(2),ST           *)
    CODE( 0DDH,046H,096H);  (* FLD   C2                 *)
    CODE( 0DCH,0C9H     );  (* FMUL  ST(1),ST           *)
    CODE( 0DEH,0CCH     );  (* FMULP ST(4),ST           *)
		
    (**
    tempr := wr*h2r + wi*h2i;
    tempi := wr*h2i - wi*h2r;
    **)
	  CODE( 0D9H,0C4H     );  (* FLD   ST(4)              *)
    CODE( 0D8H,0CAH     );  (* FMUL  ST,ST(2)           *)
    CODE( 0D9H,0C6H     );  (* FLD   ST(6)              *)
    CODE( 0DCH,0CBH     );  (* FMUL  ST(3),ST           *)
    CODE( 0D8H,0CCH     );  (* FMUL  ST,ST(4)           *)
    CODE( 0DEH,0C1H     );  (* FADDP ST(1),ST           *)
    CODE( 0D9H,0C5H     );  (* FLD   ST(5)              *)
    CODE( 0D8H,0CCH     );  (* FMUL  ST,ST(4)           *)
    CODE( 0DEH,0E3H     );  (* FSUBRP ST(3),ST          *)

    (**
    data[ii  ] :=  h1r - tempr;
    data[jj  ] :=  h1r + tempr;
    data[ii+1] :=  h1i + tempi;
    data[jj+1] := -h1i + tempi;
    **)
			
    CODE( 0DDH,0D3H     );  (* FST   ST(3)              *)
    CODE( 0D8H,0C4H     );  (* FADD  ST,ST(4)           *)
    CODE( 0DDH,01CH     );  (* FSTP  DataJ              *)
    CODE( 0D9H,0C2H     );  (* FLD   ST(2)              *)
    CODE( 0D8H,0ECH     );  (* FSUBR ST,ST(4)           *)
    CODE( 0DDH,01DH     );  (* FSTP  DataI              *)
    CODE( 0DDH,0D3H     );  (* FST   ST(3)              *)
    CODE( 0D8H,0C1H     );  (* FADD  ST,ST(1)           *)
    CODE( 0DDH,05DH,008H);  (* FSTP  DataI1             *)
    CODE( 0DEH,0E2H     );  (* FSUBRP ST(2),ST          *)
    CODE( 0DDH,0D8H     );  (* FSTP  ST                 *)
    CODE( 0DDH,05CH,008H);  (* FSTP  DataJ1             *)

    (**
    wtemp := wr;
    wr := wr * wpr - wi*wpi + wr;
    wi := wi * wpr + wtemp*wpi + wi;
    **)
    CODE( 0D9H,0C1H     );  (* FLD   ST(1)              *)
    CODE( 0D9H,0C1H     );  (* FLD   ST(1)              *)
    CODE( 0DDH,046H,0D6H);  (* FLD   WPI                *)
    CODE( 0DCH,0CAH     );  (* FMUL  ST(2),ST           *)
    CODE( 0D8H,0C9H     );  (* FMUL  ST,ST(1)           *)
    CODE( 0DDH,046H,0CEH);  (* FLD   WPR                *)
    CODE( 0DCH,0CAH     );  (* FMUL  ST(2),ST           *)
    CODE( 0D8H,0CDH     );  (* FMUL  ST,ST(5)           *)
    CODE( 0DEH,0C5H     );  (* FADDP ST(5),ST           *)
    CODE( 0DEH,0C4H     );  (* FADDP ST(4),ST           *)
    CODE( 0DEH,0C2H     );  (* FADDP ST(2),ST           *)
    CODE( 0DEH,0E9H     );  (* FSUBP ST(1),ST           *)
                            (* postloop:                *)
  END;

  tempr := data[0];
  data[0] := tempr + data[1];
  data[1] := tempr - data[1];
  IF inversion THEN
    data[0] := 0.5 * data[0];
    data[1] := 0.5 * data[1];
    FFTComplex.FFT( data, nn DIV 2, TRUE);
  END;
END FFT;


PROCEDURE PSD
          ( VAR data         : ARRAY OF REAL;    (* reals in, power out *)
                nn           : CARDINAL          (* number real points *)
          );
  (* Input: nn real numbers. nn must be a power of 2.
     Output: power in each of nn/2+1 freq bands (see proc FFT).
      (the final nn/2-1 numbers in the output array are undefined.)
     These power values must be normalized appropriately:
       Multiply each by 2/nn for their sum to equal total input power.
       Multiply by 2/(nn*fsamp) for their sum to equal time-integral power.
  *)
  VAR
    nyquistPower : REAL;
    count, ii, jj : CARDINAL;
BEGIN
  FFT( data, nn, FALSE);
  (* Unpack the first and last freq bands, which are packed together into
    the first band (see comments for proc FFT).
    We divide these by 2 because each other band represents 2 bands (itself
    and its negative) but the first and last band represent themselves only.
  *)
  data[0] := data[0] * data[0] /2.0;
  nyquistPower := data[1] * data[1] /2.0;
  (**
  jj := 0;
  ii := 0;
  FOR count := 1 TO nn DIV 2 - 1 DO
    INC(jj);
    INC(ii,2);
    data[jj] := data[ii] * data[ii]  +  data[ii+1] * data[ii+1];
  END;
  **)

  CODE( 0B8H,008H,000H);  (* MOV   AX,Index1      *)
  CODE( 0BBH,010H,000H);  (* MOV   BX,Index2      *)
  CODE( 0C5H,076H,008H);  (* LDS   SI,DataAdr     *)
  CODE( 08BH,0FEH     );  (* MOV   DI,SI          *)
  CODE( 08BH,04EH,006H);  (* MOV   CX,NN          *)
  CODE( 0D1H,0E9H     );  (* SHR   CX,1           *)
  CODE( 049H          );  (* DEC   CX             *)

		                      (* looptop:             *)
  CODE( 003H,0FBH     );  (* ADD  DI,BX           *)
  CODE( 003H,0F0H     );  (* ADD  SI,AX           *)
  CODE( 0DDH,005H     );  (* FLD  DataI           *)
  CODE( 0D8H,0C8H     );  (* FMUL ST,ST           *)
  CODE( 0DDH,045H,008H);  (* FLD  DataI1          *)
  CODE( 0D8H,0C8H     );  (* FMUL ST,ST           *)
  CODE( 0DEH,0C1H     );  (* FADDP ST(1),ST       *)
  CODE( 0DDH,01CH     );  (* FSTP DataJ           *)
  CODE( 0E2H,0EDH     );  (* LOOP looptop         *)

  data[nn DIV 2] := nyquistPower;
END PSD;

END FFTReal.
(* CRC = 64119; 95 03 13 21 56 56 *)
