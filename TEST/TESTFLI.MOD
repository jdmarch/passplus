MODULE Test;
(*
System:     
Last Edit:  January 14, 1993 1:06 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT DebugPMD;
FROM Numbers2 IMPORT FloatLongInt;
VAR
  x,y : REAL;
CONST
  A = 12L;
  a = 12.0;

  B = 12345L;
  b = 12345.0;

  C = 98765L;
  c = 98765.0;

  D = 386507L;
  d = 386507.0;
  
  E = 13787654L;
  e = 13787654.0;

  F = 993787654L;
  f = 993787654.0;

 PROCEDURE bb;

  PROCEDURE aa;
  BEGIN (* procedure aa *)
    x := a;
    y := FloatLongInt(A);
    IF x # y THEN
      HALT;
    END; (* if x *)

    x := b;
    y := FloatLongInt(B);
    IF x # y THEN
      HALT;
    END; (* if x *)

    x := c;
    y := FloatLongInt(C);
    IF x # y THEN
      HALT;
    END; (* if x *)

    x := d;
    y := FloatLongInt(D);
    IF x # y THEN
      HALT;
    END; (* if x *)

    x := e;
    y := FloatLongInt(E);
    IF x # y THEN
      HALT;
    END; (* if x *)

    x := f;
    y := FloatLongInt(F);
    IF x # y THEN
      HALT;
    END; (* if x *)

    x := e+d/(c+a*(b+f));
    y := FloatLongInt(E)+FloatLongInt(D)/( FloatLongInt(C)+
        FloatLongInt(A)*(FloatLongInt(B)+FloatLongInt(F) ));
    IF x # y THEN
      HALT;
    END;
  END aa; (* procedure *)

 BEGIN (* procedure bb *)
  aa;
 END bb; (* procedure *)

 PROCEDURE cc( q,w,e,r,t : REAL) : LONGINT;
 BEGIN (* procedure cc *)
  bb;
  RETURN 0L;
 END cc; (* procedure *)

  VAR
    ll : LONGINT;

BEGIN (* module Test *) 
  ll := cc(0.0, 0.0, 0.0, 0.0, 0.0);
END Test. (* module *)

(* CRC = 23211; 93 01 14 13 06 32 *)
