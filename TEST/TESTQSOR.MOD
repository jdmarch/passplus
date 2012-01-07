MODULE Test;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  September 4, 1993 12:13 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT CardinalIO, TimerIO;

PROCEDURE ShellSort( VAR AA : ARRAY OF INTEGER; NN : CARDINAL);
  (* from Sedgewick, with indices adjusted for 0-based array. *)
  (* On 20 MHz 386 w/287, sorting time (for various N) is about:
    
      20: .007 s
      30: .01 s
     100: .05 s
     200: .10 s
     500: .35 s
    1000: .83 s
    4000:4.30 s

    i.e. about 1.6E-4 * N^1.2 sec.

    Out of every minute dwell, we expect at most 450 points, so allow
    a second to find the median. Even a ten-minute dwell at that rate
    would be ok if we had (conservatively) 10 seconds to compute median.
     *)
  VAR
    num : INTEGER;
    ii, jj, nextj, hh : CARDINAL;
BEGIN (* procedure ShellSort *)
  hh := 1;
  REPEAT
    hh := 3*hh + 1;
  UNTIL hh > NN ;
  REPEAT
    hh := hh DIV 3;
    FOR ii := hh TO NN-1 DO
      num := AA[ii];
      jj := ii;
      LOOP
        nextj := jj-hh;
        IF AA [nextj] <= num  THEN
          EXIT;
        END; (* if AA *)
        AA[jj] := AA[nextj];
        jj := nextj;
        IF jj < hh THEN
          EXIT
        END; (* if jj *)
      END; (* loop  *)
      AA[jj] := num;
    END; (* for ii *)
  UNTIL hh = 1;
END ShellSort; (* procedure *)

CONST
  NNN = 10000;

VAR
  AA : ARRAY [0..NNN] OF INTEGER;
  i, j, n, count : INTEGER;

BEGIN (* module Test *) 
  n := 23749;
  FOR j := 1000 TO NNN BY 1000 DO
    FOR i := 0 TO j DO
      (*$R-*)
        n := n * (-113) + 523;
      (*$R=*)
      AA[i] := n;
    END; (* for i *)
    TimerIO.ResetTimer;
    ShellSort( AA, j );
    CardinalIO.WriteCardinal( j, 5);
    TimerIO.WriteTimer( TimerIO.GetTimer() );
  END; (* for j *)

END Test. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

