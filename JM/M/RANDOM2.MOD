IMPLEMENTATION MODULE Random2;
(*
System:     General library
Last Edit:  October 30, 1987 2:05 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Additional random number generators
Revision History:
  October 30, 1987 - first draft
*)
FROM MathLib0 IMPORT sqrt, ln;
FROM Random   IMPORT RandomReal;
  
VAR
  NormalAvailable : BOOLEAN;
  AvailableNormal : REAL;    (* only defined if NormalAvailable *)

PROCEDURE RandomNormal() : REAL;
  (* Returns a normally distributed deviate with zero mean and variance 1. *)
  (* See "Numerical Recipes", Press et al, 1986, Chapter 7.3. *)
  VAR
    fac, r, v1, v2 : REAL;
BEGIN (* procedure RandomNormal *)
  IF NormalAvailable THEN
    NormalAvailable := FALSE;
    RETURN AvailableNormal;
  ELSE
    (* pick a random point inside a unit circle *)
    REPEAT
      v1 := 2.0 * RandomReal() - 1.0; (* between -1 and + 1 *)
      v2 := 2.0 * RandomReal() - 1.0;
      r  := v1*v1 + v2*v2;
    UNTIL  r < 1.0 ;
    (* Box-Muller transformation yields 2 normal deviates. *)
    fac := sqrt( -2.0 * ln(r)/r);
    NormalAvailable :=  TRUE;
    AvailableNormal :=  v1 * fac; (* for next time *)
    RETURN              v2 * fac;
  END ; (* if NormalAvailable *)
END RandomNormal; (* procedure  *)

BEGIN (* module *) 
  NormalAvailable := FALSE;
END  Random2. (* implementation module *)

