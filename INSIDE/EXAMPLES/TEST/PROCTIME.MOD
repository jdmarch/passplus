MODULE ProcTime;
(*
System:     
Last Edit:  October 20, 1990 6:25 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Try to see where proc overhead gets allocated.

Revision History:

*)
PROCEDURE A( aa, bb : CARDINAL);
BEGIN (* procedure A *)
END A; (* procedure *)

PROCEDURE B( aa, bb : CARDINAL);
BEGIN (* procedure B *)
  A( aa, bb);
END B; (* procedure *)

PROCEDURE C( aa, bb : CARDINAL);
BEGIN (* procedure C *)
END C; (* procedure *)

PROCEDURE D( aa, bb : CARDINAL);
BEGIN (* procedure D *)
  C( aa, bb);
  C( aa, bb);
  C( aa, bb);
  C( aa, bb);
END D; (* procedure *)

  VAR
    i : CARDINAL;

BEGIN (* module ProcTime *) 
  FOR i := 1 TO 10000 DO
    B( 1, 2);
    D( 1, 2);
  END; (* for i *)
END ProcTime. (* module *)

