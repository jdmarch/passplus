MODULE Test;
(*
System:     
Last Edit:  January 13, 1993 8:45 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Compare Logitech and PMI real conversion.

Revision History:
  January 11, 1993 - new
*)
FROM SYSTEM IMPORT CODE, BYTE, ADR;
(* For unknown reason, WindowPrims must now be imported before VWindows, *)
(* which is imported indirectly in TimerIO. *)
IMPORT InitLogitech, WindowPrims;
IMPORT RealConversions, StrConv, TimerIO;
IMPORT PosUtils, StringIO, M2Strings, LowLevel, Numbers2;


(* Here are the first 2 iterations of conversion longint to real: *)
(* (now in Numbers2. *)

(****************
PROCEDURE look( a : LONGINT) : REAL;
BEGIN (* procedure look *)
  CODE(0FFH,076H,006H);      (* PUSH  [BP+6]  ; most signif word  *)
  CODE(0FFH,076H,004H);      (* PUSH  [BP+4]  ; least signif word  *)
  CODE(08BH,0DCH);           (* MOV   BX,SP  *)
  CODE(036H,0DBH,007H);      (* FILD  DWORD PTR SS:[BX+0000]  *)
  CODE(058H);                (* POP   AX  *)
  CODE(058H);                (* POP   AX  *)
  CODE(08DH,05EH,008H);      (* LEA   BX,[BP+0008]  *)
  CODE(036H,0DDH,01FH);      (* FSTP  QWORD PTR SS:[BX+0000]  *)
  CODE(09BH);                (* WAIT    *)
  CODE(0C9H);                (* LEAVE  *)
  CODE(0C2H,004H,000H);      (* RET   0004  *)
END look; (* procedure *)


PROCEDURE look2( a : LONGINT) : REAL;
BEGIN (* procedure look2 *)
  CODE(0DBH,046H,004H);      (* FILD  DWORD PTR [BP+4] *)
  CODE(08DH,05EH,008H);      (* LEA   BX,[BP+0008]  *)
  CODE(036H,0DDH,01FH);      (* FSTP  QWORD PTR SS:[BX+0000]  *)
  CODE(09BH);                (* WAIT    *)
  CODE(0C9H);                (* LEAVE  *)
  CODE(0C2H,004H,000H);      (* RET   0004  *)
END look2; (* procedure *)

****************)


  CONST
    WIDTH = 14;
    DECI = 4;
    TENPOW = 1.0E4;          (* 10^DECI *)

    START = 0.0000123;
    FACTOR = -1.01234567;
    STOP = 1.0E12;
  VAR
    x : REAL;
    str1, str2,str3 : ARRAY [0..24] OF CHAR;
    str1a, str2a : ARRAY [0..WIDTH-1] OF CHAR;
    ok  : BOOLEAN;
    stop2 : REAL;
    i : CARDINAL;

BEGIN (* module Test *) 
  TimerIO.ResetTimer;
  x := START;
  REPEAT
    x := x * FACTOR;
    Numbers2.RealToStr( x, DECI, WIDTH, TRUE, str2);
    M2Strings.Assign( str2, str2a);

    RealConversions.RealToString( x, DECI, WIDTH, str1, ok);
    M2Strings.Assign( str1, str1a);

    IF NOT PosUtils.Equal( str1a, str2a) THEN
      RealConversions.RealToString( x, DECI+4, WIDTH+4, str3, ok);
      StringIO.WriteStr( StringIO.outp, str1);
      StringIO.WriteStr( StringIO.outp, "==");
      StringIO.WriteStr( StringIO.outp, str2);
      StringIO.WriteStr( StringIO.outp, "==");
      StringIO.WriteEol( StringIO.outp, str3);
    END; (* if NOT *)
  UNTIL x > STOP;
  TimerIO.WriteTimer( TimerIO.GetTimer());

  TimerIO.ResetTimer;
  x := START;
  REPEAT
    x := x * FACTOR;
    Numbers2.RealToStr( x, DECI, WIDTH, TRUE, str2);
  UNTIL x > STOP;
  TimerIO.WriteTimer( TimerIO.GetTimer());

  TimerIO.ResetTimer;
  x := START * TENPOW;
  stop2 := STOP * TENPOW;
  REPEAT
    x := x * FACTOR;
    Numbers2.RealToStr( x, DECI, WIDTH, FALSE, str2);
  UNTIL x > stop2 ;
  TimerIO.WriteTimer( TimerIO.GetTimer());

  x := 123456.78901234;
  TimerIO.ResetTimer;
  FOR i := 1 TO 4000 DO
    Numbers2.RealToStr( x, DECI, WIDTH, TRUE, str2);
  END; (* for i *)
  TimerIO.WriteTimer( TimerIO.GetTimer());

  x := 123456.78901234 * TENPOW;
  TimerIO.ResetTimer;
  FOR i := 1 TO 4000 DO
    Numbers2.RealToStr( x, DECI, WIDTH, FALSE, str2);
  END; (* for i *)
  TimerIO.WriteTimer( TimerIO.GetTimer());

END Test. (* module *)
(* CRC = 44439; 93 01 13 20 45 16 *)
