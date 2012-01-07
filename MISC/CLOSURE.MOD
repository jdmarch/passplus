MODULE Closure;
(*
System:     
Last Edit:  September 26, 1990 8:21 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Consider the sets S, S-, S-~, S-~-,.... S~, S~-,...
  Then there at most 14 distinct sets among them.
  There are 12 topologically distinct types of points which must
  be tracked to establish this. How many of them is it necessary
  to have to get 14 distinct sets?

Revision History:
  September 26, 1990 -new
*)
IMPORT DebugPMD;
IMPORT InitLogitech, DiagLog;

VAR
  c, cm : ARRAY [1..14] OF CARDINAL;
  counts : ARRAY [0..63] OF CARDINAL;
  maskCount, mask : CARDINAL;

PROCEDURE InitBitCounts;
  (* How many bits in each number? *)
  VAR
    n, i : CARDINAL;
BEGIN (* procedure InitBitCounts *)
  counts[0] := 0;
  n := 1;
  WHILE n < HIGH(counts) DO
    FOR i := n TO n+n-1 DO
      counts[i] := 1 + counts[i-n];
    END; (* for i *)
    INC(n, n);
  END; (* while n *)
END InitBitCounts; (* procedure *)


PROCEDURE Check(n1, n2 : CARDINAL);
  VAR
    i : CARDINAL;
BEGIN (* procedure Check *)
  (* check complements. *)
  FOR i := n1+1 TO n2 BY 2 DO
    IF BITSET(c[i])/BITSET(c[i-1]) # BITSET(0fffH) THEN
      HALT
    END; (* if BITSET *)
  END; (* for i *)
  (* check closures *)
  FOR i := n1 TO n2 BY 2 DO
    IF NOT (BITSET(c[i-1]) <= BITSET(c[i])) THEN
      HALT
    END; (* if BITSET *)
  END; (* for i *)
END Check; (* procedure *)



PROCEDURE CheckMask;
  VAR
    i, j : CARDINAL;
    msg  : ARRAY [0..14] OF CHAR;
BEGIN (* procedure CheckMask *)
  FOR i := 1 TO 14 DO
    cm[i] := CARDINAL( BITSET(c[i]) - BITSET(mask));
  END; (* for i *)
  FOR i := 1 TO 13 DO
    FOR j := i+1 TO 14 DO
      IF cm[i]=cm[j] THEN
        RETURN;
      END; (* if cm *)
    END; (* for j *)
  END; (* for i *)
  (* we have found a pattern that successfully differentiates. *)
  DiagLog.Card(maskCount);
  j := mask;
  msg := "              ";
  FOR i := 11 TO 0 BY -1 DO
    IF NOT ODD(j) THEN
      msg[i+2] := CHR(ORD(i)+ORD("A"));
    END; (* if ODD *)
    j := j DIV 2;
  END; (* for i *)
  DiagLog.MsgEOL(msg);
END CheckMask; (* procedure *)


BEGIN (* module Closure *) 

  c[1 ]:= 0AAAH;
  c[2 ]:= 0BFFH;
  c[3 ]:= 0400H;
  c[4 ]:= 06D8H;
  c[5 ]:= 0927H;
  c[6 ]:= 09E7H;
  c[7 ]:= 0618H;

  c[8 ]:= 0555H;
  c[9 ]:= 07FFH;
  c[10]:= 0800H;
  c[11]:= 09E4H;
  c[12]:= 061BH;
  c[13]:= 06DBH;
  c[14]:= 0924H;
  

  (* Check complements and that closure is sticky. *)
  (* Not part of the problem, just being sure that data are reasonable. *)
  Check( 2, 7);
  Check( 9, 14);

  InitBitCounts;
  DiagLog.Init("Closure.txt");

  FOR mask := 0 TO 4095 DO
    (* count the bits in the mask *)
    maskCount := counts[mask MOD 64] + counts[mask DIV 64];
    (* There are 12 parts; we want to mask out as many as possible. *)
    (* But we know we can't mask out more than 7, and we know we don't *)
    (* have to mask out fewer than 6. *)
    IF (maskCount >=6) AND (maskCount <= 7) THEN
      CheckMask;
    END; (* if maskCount *)
  END; (* for mask *)
END Closure. (* module *)

