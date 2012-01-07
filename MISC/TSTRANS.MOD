MODULE TstRans;
(*
System:     test
Last Edit:  November 1, 1987 5:58 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  empirically determine the stdev of the distrib of the sum of
  two numbers from the normal distribution.

Revision History:

*)
FROM RealInOut IMPORT WriteReal;
FROM Random2 IMPORT RandomNormal;
FROM MathLib0 IMPORT sqrt;
CONST
  N = 60000;
VAR
  sum2, x : REAL;
  i : CARDINAL;
BEGIN (* module *) 
  LOOP
    sum2 := 0.0;
    FOR i := 1 TO N DO
      x := RandomNormal()+RandomNormal();
      sum2 := sum2 + x*x;
    END ; (* for i *)
    WriteReal( sqrt(sum2/FLOAT(N-1)), 15);
  END ; (* loop  *)
END  TstRans. (* implementation module *)

