MODULE Test2;
(*
System:     
Last Edit:  October 20, 1990 11:44 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT Test1;

PROCEDURE L0;
BEGIN (* procedure L0 *)
END L0; (* procedure *)

  
PROCEDURE L1( aa : CARDINAL);
BEGIN (* procedure L1 *)
END L1; (* procedure *)

  
PROCEDURE L2( aa, bb : CARDINAL);
BEGIN (* procedure L2 *)
END L2; (* procedure *)


PROCEDURE L3( aa, bb, cc : CARDINAL);
BEGIN (* procedure L3 *)
END L3; (* procedure *)


(* Tests: *)

PROCEDURE TLL0;
  PROCEDURE LL0;
  BEGIN (* procedure LL0 *)
  END LL0; (* procedure *)
BEGIN (* procedure TLL0 *)
  LL0;
END TLL0; (* procedure *)

  
PROCEDURE TLL1( aa : CARDINAL);
  PROCEDURE LL1( aa : CARDINAL);
  BEGIN (* procedure LL1 *)
  END LL1; (* procedure *)
BEGIN (* procedure TLL1 *)
  LL1( aa);
END TLL1; (* procedure *)

  
PROCEDURE TLL2( aa, bb : CARDINAL);
  PROCEDURE LL2( aa, bb : CARDINAL);
  BEGIN (* procedure LL2 *)
  END LL2; (* procedure *)
BEGIN (* procedure TLL2 *)
  LL2( aa, bb);
END TLL2; (* procedure *)


PROCEDURE TLL3( aa, bb, cc : CARDINAL);
  PROCEDURE LL3( aa, bb, cc : CARDINAL);
  BEGIN (* procedure LL3 *)
  END LL3; (* procedure *)
BEGIN (* procedure TLL3 *)
  LL3( aa, bb, cc);
END TLL3; (* procedure *)


PROCEDURE TL0;
BEGIN (* procedure TL0 *)
  L0;
END TL0; (* procedure *)

  
PROCEDURE TL1( aa : CARDINAL);
BEGIN (* procedure TL1 *)
  L1( aa);
END TL1; (* procedure *)

  
PROCEDURE TL2( aa, bb : CARDINAL);
BEGIN (* procedure TL2 *)
  L2( aa, bb);
END TL2; (* procedure *)


PROCEDURE TL3( aa, bb, cc : CARDINAL);
BEGIN (* procedure TL3 *)
  L3( aa, bb, cc);
END TL3; (* procedure *)


PROCEDURE TP0;
BEGIN (* procedure TP0 *)
  Test1.P0;
END TP0; (* procedure *)

  
PROCEDURE TP1( aa : CARDINAL);
BEGIN (* procedure TP1 *)
  Test1.P1( aa);
END TP1; (* procedure *)

  
PROCEDURE TP2( aa, bb : CARDINAL);
BEGIN (* procedure TP2 *)
  Test1.P2( aa, bb);
END TP2; (* procedure *)


PROCEDURE TP3( aa, bb, cc : CARDINAL);
BEGIN (* procedure TP3 *)
  Test1.P3( aa, bb, cc);
END TP3; (* procedure *)

VAR
  i : CARDINAL;
BEGIN (* module Test2 *) 
  FOR i := 1 TO 1000 DO
    TLL0;
    TLL1( 900);
    TLL2( 900, 1000);
    TLL3( 900, 1000, 1100);
    TL0;
    TL1( 900);
    TL2( 900, 1000);
    TL3( 900, 1000, 1100);
    TP0;
    TP1( 900);
    TP2( 900, 1000);
    TP3( 900, 1000, 1100);
  END; (* for i *)
END Test2. (* module *)

