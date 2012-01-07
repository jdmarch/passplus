MODULE TestRan2;
(*
System:     Testing module Random2
Last Edit:  October 30, 1987 3:42 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Revision History:
*)
FROM Random2 IMPORT RandomNormal;
FROM RealConversions IMPORT RealToString;
FROM Terminal IMPORT WriteString, WriteLn, Read, KeyPressed;
FROM MathLib0 IMPORT sqrt, entier;
FROM RamFont IMPORT
	Xmax, Ymax, GraphicsMode, SetPoint;
FROM Parameter IMPORT YesNo;
  
CONST
  lastBin = Xmax DIV 2;
  firstBin = -lastBin;
  zLimit   = 3.0;            (* graph confined to 3 sdevs from mean. *)
VAR
  x, n, sum, sum2, sum3, sum4 : REAL;
  mean, sdev, var, skew, kurt, hold, hold2 : REAL;
  binCount : ARRAY [firstBin..lastBin] OF CARDINAL;
  bin : INTEGER;
  count : CARDINAL;
  ch : CHAR;
  again : BOOLEAN;

PROCEDURE Results( s : ARRAY OF CHAR; num : REAL);
  VAR
    temp : ARRAY [0..20] OF CHAR;
    ok   : BOOLEAN;
BEGIN (* procedure Results *)
  WriteLn;
  WriteString(s);
  RealToString( num, 10, 15, temp, ok);
  WriteString(temp);
END Results; (* procedure  *)

BEGIN (* module *) 
  REPEAT
    GraphicsMode( TRUE, TRUE);
    FOR bin := firstBin TO lastBin  DO
      binCount[bin] := 0;
    END ; (* for bin *)
    n := 0.0; sum := 0.0; sum2 := 0.0; sum3 := 0.0; sum4 := 0.0;
    REPEAT
      x := RandomNormal();
      n   := n + 1.0;
      sum := sum + x;
      hold := x*x;
      sum2 := sum2 + hold;
      hold := hold * x;
      sum3 := sum3 + hold;
      hold := hold * x;
      sum4 := sum4 + hold;
      bin := entier( x * FLOAT(lastBin) / zLimit);
      IF bin > lastBin THEN
        bin := lastBin;
      ELSIF bin < firstBin THEN
        bin := firstBin;
      END ; (* if bin *)
      INC (binCount[bin]);
      count := binCount[bin];
      IF count <= Ymax THEN
        SetPoint( bin - firstBin, Ymax - count);
      END ; (* if count *)
    UNTIL KeyPressed() ;
    Read(ch);
    Read(ch);
    GraphicsMode( FALSE, TRUE);
    (* the following calculations should not be subject to great rounding *)
    (* errors, given that the mean should be zero. *)
    mean := sum /n;
    hold := sum * mean;
    var  := (sum2 - hold)/ (n-1.0);
    sdev := sqrt(var);
    hold := hold * mean;
    hold2 := 3.0 * sum2 * mean;
    skew := (sum3 - hold2 + 2.0 * hold) / (n * sdev * var);
    hold := hold * mean;
    hold2 := 2.0 * hold2 * mean;
    kurt := (sum4 - 4.0 * mean * sum3 + hold2 - 3.0 * hold) / (n*var*var) -
            3.0;
    Results( "Mean: ", mean);
    Results( "Sdev: ", sdev); 
    Results( "Skew: ", skew);
    Results( "Kurt: ", kurt);
    WriteLn;
    YesNo( "Try again?", again);
  UNTIL NOT again;

END  TestRan2. (* module *)

