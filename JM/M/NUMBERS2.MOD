IMPLEMENTATION MODULE Numbers2;  (*$S-*) (*$R-*)
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     General library.
Last Edit:  September 1, 1997 10:02 PM 
Author:     Jonathan March
Language:		Logitech Modula-2

Description:
  Numeric processing routines

Revision History:
   March 7, 1987 - MulDiv
   April 3, 1987 - ApproximateRatio, Cycle
   June 3, 1987 - CardPlusInt.
   August 5, 1987 - change so no global values in GET/SETREG in MulDiv.
   August 31, 1987 - LongDivCard.
   March 16, 1988 - FloatLongInt, WriteSLE, WriteReal.
   May 6, 1988 - remove WriteSLE, WriteReal to new WriteTerm.
   June 17, 1988 - add GCD, LCM.
   Sept. 18, 1989 - mbc.  Added PowerOfTen.
   October 5, 1989 - var TenPowers not exported. Use Real8, not REAL.
   January 12-13, 1993 - change FloatLongInt to CODE 8087 inline.
     Add new fast RealToStr, using new inline code RealToBCD.
     Speed/simplify PowerOfTen() to use recursion better; add HighestPower,
     and increase it from 9 to 10. Back to REAL, not Real8.
    January 14, 1993 - fix bug in FloatLongInt (was using RET near instead
      of far). Also use FINIT in RealToStr instead of just change ctrl word.
    January 15, 1993 - WAIT in RealToBCD before FINIT. (for 286/7; see
      Morse, p 139.)
    September 1, 1997 - add MaxReal, MaxLong, LongToCard, IsNumeric.
*)
FROM SYSTEM IMPORT
  AX, CX, DX, SETREG, GETREG, CODE, BYTE, ADR;

IMPORT LowLevel, M2Strings;

CONST HighestPower = 10;
VAR TenPowers : ARRAY [0..HighestPower] OF REAL;

PROCEDURE Cycle( VAR counter : CARDINAL;
                 increment : INTEGER;
                 size : CARDINAL);
 (* counter (range 1 to size) is incremented cyclicly by +/- increment *)
 (* Note: ABS(increment) must be <= size. *)
BEGIN (* procedure Cycle *)
  counter := CARDINAL(INTEGER(counter-1 + size) + increment) MOD size + 1;
END Cycle; (* procedure  *)


PROCEDURE CardPlusInt( card : CARDINAL; int : INTEGER) : CARDINAL;
  (* return cardinal plus integer. If overflow, return 0 or MAXCARD. *)
  (* *** This should be recoded in in-line code. *)
  VAR
    sum : CARDINAL;
BEGIN (* procedure CardPlusInt *)
  sum := card + CARDINAL(int);
  (* We have overflow (out of CARDINAL range) when:
        card is small, and int < 0, and sum is not small (return 0), or
        card is large, and int >=0, and sum is not large (return MAXCARD);
     Note that when card or sum are large, their sign bits are set.
     So we have overflow when
        (sign(card) # sign(sum)) AND (sign(card) # sign(int))
     So we use BITSETs to test the sign bits of these numbers:
  *)
  IF INTEGER( (BITSET(card) / BITSET(sum)) * (BITSET(card) / BITSET(int)) )
      >= 0 THEN
    RETURN sum;
  ELSIF int < 0 THEN
    RETURN 0;
  ELSE
    RETURN 0ffffh;
  END ; (* if INTEGER *)

END CardPlusInt; (* procedure  *)


PROCEDURE MulDiv( m1, m2, d : CARDINAL) : CARDINAL;
  (* returns m1*m2/d, rounded. Returns 65535 if overflow, including *)
  (* zero divisor. *)
  VAR
    retval : CARDINAL;
    L1, L2, LD : CARDINAL;
BEGIN (* procedure MulDiv *)
  L1 := m1;
  L2 := m2;
  LD := d;
  SETREG( AX, L1);
  SETREG( CX, LD);
  (* ; Register contents assumptions:
  ; AX contains M1
  ; CX contains D

  ; Registers on exit:
  ; AX contains M1*M2/D, rounded.
  ; DX contains remainder
  ; CX affected
  *)
  (*         MUL     WORD PTR [BP+8]  ; m2 *)
  CODE(0F7h, 066h, 008h);
  (*         CMP     DX, CX *)
  CODE(03Bh, 0D1h);
  (*         JAE     retov  ; return overflow *)
  CODE(073h, 00Fh);
  (*         DIV     CX *)
  CODE(0F7h, 0F1h);
  (*         SHR     CX,1   ; divisor/2 *)
  CODE(0D1h, 0E9h);
  (* ; we will set carry if remainder (DX) *)
  (* ; is  > divisor/2 (CX). *)
  (* ; ie: CX BELOW DX *)
  (*         CMP     CX,DX *)
  CODE(03Bh, 0CAh);
  (* ; round up, but not if AX = FFFFh *)
  (*         ADC     AX,0 *)
  CODE(015h, 000h,000h);
  (*         SBB     AX,0 *)
  CODE(01Dh, 000h,000h);
  (*         jmp     ret *)
  CODE(0EBh, 004h, 090h);
  (* retov:  MOV     AX, 0FFFFh *)
  CODE(0B8h, 0FFh,0FFh);
  (* ret:  *)

  (* even if I pass the return value directly to BX, compiler generates *)
  (* a run-time abort on exit. *)
  GETREG( AX, retval);
  RETURN retval;
END MulDiv; (* procedure  *)


PROCEDURE ApproximateRatio( x : REAL; VAR top, bot : CARDINAL);
  (* compute top, bot, such that top/bot = ABS(x), approximately. *)
  (* Note - if x > MAXCARD, bot will be zero. *)
  (* This is useful for computing m2 and d for use in MulDiv. *)
  VAR
    RealTop : REAL;
  CONST
    MAXCARD = 65535;
    MAXCARDFLOAT = 65535.0;
BEGIN (* procedure ApproximateRatio *)
  x := ABS(x);
  RealTop := x * MAXCARDFLOAT;
  IF RealTop < MAXCARDFLOAT + 1.0 THEN
    top := TRUNC(RealTop);
    (* first approx would be top/MAXCARD. But bot can be fine-tuned. *)
    IF top = 0 THEN
      bot := MAXCARD;
    ELSE
      bot := TRUNC( 0.5 + FLOAT(top)/x);
      (* can't overflow, because bot =   *)
      (*  ROUND( TRUNC(x*MaxCard)/x ) <= ROUND( x*MaxCard/x) = Maxcard  *)
    END ; (* if top *)
  ELSE
    bot := TRUNC(MAXCARDFLOAT/x);
    (* can't oflo, because  x = RealTop/MaxCard >= (MaxCard+1)/MaxCard > 1 *)
    (* first approx would be MAXCARD/bot. But top can be fine-tuned. *)
    top := TRUNC( 0.5 + x*FLOAT(bot));
    (* can't overflow, because top =     *)
    (* ROUND( x * TRUNC(Maxcard/x)) <= ROUND(x * MaxCard/x) = Maxcard *)
  END ; (* if RealTop *)
END ApproximateRatio; (* procedure  *)

PROCEDURE LongDivCard( long : LONGINT; card : CARDINAL) : CARDINAL;
  (* returns long integer (assumed positive) divided by cardinal. *)
  VAR
    divisor, result   : CARDINAL;
    splitLong :
      RECORD
        CASE BOOLEAN  OF
            TRUE : long : LONGINT;
          | FALSE: low  : CARDINAL;
                   high : CARDINAL;
        END ; (* case BOOLEAN *)
      END ; (* record  *)
BEGIN (* procedure LongDivCard *)
  splitLong.long := long;
  divisor := card;
  SETREG( AX, splitLong.low);
  SETREG( DX, splitLong.high);
  SETREG( CX, divisor);
  (*         DIV     CX *)
  CODE(0F7h, 0F1h);
  GETREG( AX, result);
  RETURN result;
END LongDivCard; (* procedure  *)


PROCEDURE FloatLongInt( n : LONGINT) : REAL;
  (* The straight M2 version takes 116 usec on my 20 Mhz 386, using:
     x := FLOAT(n2.high)* 65536.0 + FLOAT(n2.low). (plus sign adjustment).
     This assembler version takes 47 usec. Note that the first cut of this,
     which was 11 instructions, patterned after Logitech-generated code,
     took 48 usec, so paring it down only saved 1 usec.
     (In particular, eliminating the WAIT at the end saves 0.5 usec.
     The WAIT can be eliminated because Logitech inserts it so
     promiscuously, so it will be invoked before the result is loaded.
  *)
BEGIN (* procedure FloatLongInt *)
  (* Note that when this proc was local, the locations of n and result were
     [BP+4] and [BP+8] respectively. Now (exported), these are 2 greater.
     Also note that the local version uses a RET (0C2H) instead of RETF.
     But the confusing thing is that all the diisassemblers call them both
     "RET".
  *)
  CODE(0DBH,046H,006H);      (* FILD  DWORD PTR [BP+6] *)  (* get n *)
  CODE(0DDH,05EH,00AH);      (* FSTP  QWORD PTR [BP+0A] *) (* return value *)
  CODE(0C9H);                (* LEAVE  *)
  CODE(0CAH,004H,000H);      (* RETF   0004  *)
END FloatLongInt; (* procedure *)


PROCEDURE GCDivisor(m,n : CARDINAL) : CARDINAL;
  (* Greatest Common Divisor. Returns 0 if both are 0. *)
  VAR
    t : CARDINAL;
BEGIN (* procedure GCDivisor *)
  WHILE n # 0 DO
    t := m MOD n;
    m := n;
    n := t;
  END; (* while n *)
  RETURN m;
END GCDivisor; (* procedure *)

PROCEDURE LCMultiple( m, n : CARDINAL) : LONGINT;
  (* Least Common Multiple. Returns 0 if either input is 0. *)
BEGIN (* procedure LCMultiple *)
 IF (m=0) OR (n=0)   THEN
   RETURN VAL( LONGINT,0);
 END; (* if m=0 *)
 RETURN VAL(LONGINT, m DIV GCDivisor(m,n)) * VAL(LONGINT,n);
END LCMultiple; (* procedure *)

PROCEDURE LCMultipleCard( m, n : CARDINAL) : CARDINAL;
  (* Least Common Multiple. Returns 0 if either is 0, or if LCM is too big. *)
  VAR
    lcm : LONGINT;
BEGIN (* procedure LCMultipleCard *)
  lcm := LCMultiple(m,n);
  IF lcm > VAL(LONGINT, MAX(CARDINAL)) THEN
    RETURN 0;
  END; (* if lcm *)
  RETURN VAL(CARDINAL, lcm);
END LCMultipleCard; (* procedure *)


PROCEDURE PowerOfTen
          (     x            : INTEGER           (* in - 10 ** x *)
          )                  : REAL;
(* Computes 10 to the 'x' using recursion and PMI tables *)
  VAR
    temp : REAL;
BEGIN (* procedure PowerOfTen *)
  IF x < 0 THEN
    RETURN 1.0 / PowerOfTen(-x);
  ELSIF x <= HighestPower THEN
    RETURN TenPowers[x];
  ELSE
    temp := PowerOfTen( x DIV 2);
    temp := temp * temp;
    IF ODD(x) THEN
      temp := temp * 10.0;
    END; (* if ODD *)
    RETURN temp;
  END; (* if x *)
END PowerOfTen; (* procedure *)


CONST
  BCDDigits = 18;               (* 2 digits per byte, LS digits first. *)
  BCDSign   = BCDDigits DIV 2;  (* followed by sign in last byte *)
  BCDSignBit= 7;
TYPE
  BCDType = ARRAY [0..BCDSign] OF BYTE;


PROCEDURE RealToBCD( y : REAL; VAR bcd : BCDType);
  (* Converts the (rounded) integer part of y to signed 18-digit BCD. *)
  (* Timing: on a 20 MHz 386, takes about 85 usec. *)
BEGIN (* procedure RealToBCD *)
(*  Register contents assumptions on entry:
      [BP-4] and [BP-6] are available for temp storage (made
      available by declaring two word-length local vars).
      [BP+8] to [BP+15] contains the real.
      [BP+4] to [BP+7] contains pointer to result storage.
    Registers on exit: DS and BX are dirty.
    **** Note: During this operation, all errors are masked for interception
    ***  by the chip. I assume that this means that this routine won't
    ***  cause errors that will be trapped, confusingly, sometime later,
    ***  (This happened in '91 with DBIndxes, but only when run on a 387.)
    ***  However, just to be sure, I do FINIT after. This could be bad if
    ***  this were called from an interrupt handler, for example.
    ***  As long as I'm doing the FINIT after, I do one before to set
    ***  rounding mode (originally I saved and loaded the control register).
*)
  CODE(0DBH,0E3H);               (* FINIT *)
  CODE(0DDH,046H,008H);          (* FLD   QWORD PTR [BP+8]                *)
  CODE(0C5H,05EH,004H);          (* LDS   BX,[BP+4]       addr of bcd.    *)
  CODE(0DFH,037H);               (* FBSTP [BX]                            *)
  CODE(09BH);                    (* WAIT  needed here on 286 only  *)
  CODE(0DBH,0E3H);               (* FINIT *)
END RealToBCD; (* procedure *)


PROCEDURE RealToStr( x : REAL; dec, wid : CARDINAL; regular : BOOLEAN;
                    VAR strout : ARRAY OF CHAR);
  (* Convert real number to string. Does NOT check params or string size:
     If the wid > 20 or dec+2 > wid, or strout does not have wid elements,
     then the program will abort. Will drop decimal digits if needed to fit
     within requested width (but does not round last digit). If integer
     value does not fit, fills field with asterisks.
     (If negative, minus sign immediately precedes most significant digit.)

     Normally, regular is TRUE. However, user can save a little time by
     prescaling x (multiplying it by 10^dec), and setting regular FALSE.
     This can be useful if user is doing other scaling anyway.

     Note: an anomaly of the 287 causes fractional parts up to .55 (although
     mostly just up to .52) to be rounded down to 0. Thus there is a slight
     bias downward on the last signficant digit. A fair compensation might
     be to append the fractional digits 02 to all numbers (e.g. 123.45 becomes
     123.4502). I doubt if this anomaly is present on the 387.

     Timing: on my 20 MHz 386, takes about 350 usec when regular TRUE,
     and about 320 usec when regular FALSE.
  *)
  (* Method:
     Scales real to an integer (unless user has already done so); converts
     to an 18-digit BCD. Then converts BCD to a positive right-justified
     blank-filled string with a period in the appropriate position.
     Normally, then copies from this to output string.
     However if number is too large, will start copying earlier, thus losing
     some decimal digits (and not rounding correctly). However if first
     non-blank digit occurs too early,  then will just fill field with "*",
     because it can't fit. (NB we do NOT switch to exponential notation.)
  *)
  CONST
    StringSize = BCDDigits+3;  (* one per digit, plus sign, period, and 0c *)
    StringHigh = StringSize-1;
    StringLastDig = StringHigh-1;      (* after 0c is considered. *)
  VAR
    bcd : BCDType;
    str : ARRAY [0..StringHigh] OF CHAR; (* one extra for period *)
    b   : CARDINAL;
    ibcd,ist : CARDINAL;     (* indices in BCD and in str *)
    firstNonBlank : CARDINAL; (* position of first non-zero digit in str. *)
    firstCopyPos  : CARDINAL; (* position of first digit to copy from str. *)
    periodPosM1 : CARDINAL;    (* position of "." in str, minus 1. *)
    inBlanks : BOOLEAN;

 PROCEDURE put( n : CARDINAL);
 BEGIN (* procedure put *)
  IF ist=periodPosM1 THEN
    inBlanks := FALSE;
    str[ist] := CHR(n+ORD('0'));
    INC(ist);
    str[ist] := '.';
  ELSIF NOT inBlanks THEN
    str[ist] := CHR(n+ORD('0'));
  ELSIF n=0 THEN
    str[ist] := ' ';
  ELSE
    inBlanks := FALSE;
    str[ist] := CHR(n+ORD('0'));
    (* this is the first non-zero digit. *)
    firstNonBlank := ist;
  END;
  INC(ist);
 END put; (* procedure *)

BEGIN (* procedure RealToStr *)
  IF (wid > StringHigh) OR (wid > HIGH(strout)+1) OR (wid < dec+2) THEN
    HALT;
  END;
  IF regular THEN    (* else caller already did this: *)
    IF dec <= HighestPower THEN
      x := x * TenPowers[dec];
    ELSE
      x := x * PowerOfTen(dec);
    END; (* if dec *)
  END; (* if regular *)
  RealToBCD( x, bcd);
  str[0] := " ";             (* char may change for sign. *)
  str[StringHigh] := 0c;
  ist := 1;
  periodPosM1 := StringLastDig - 1 -dec;
  firstNonBlank := periodPosM1;
  inBlanks := TRUE;
  FOR ibcd := BCDSign-1 TO 0 BY -1 DO
    b := ORD(bcd[ibcd]);
    put( b DIV 16);
    put( b MOD 16);
  END; (* for ibcd *)
  IF BCDSignBit IN BITSET(ORD(bcd[BCDSign])) THEN
    DEC(firstNonBlank);
    str[firstNonBlank] := "-";
  END; (* if BCDSignBit *)
  firstCopyPos := StringLastDig+1 - wid;
  IF firstNonBlank < firstCopyPos THEN
    firstCopyPos := firstNonBlank;
    IF firstCopyPos+wid <= periodPosM1 THEN
      LowLevel.Fill( ADR(str), StringSize, "*");
    END; (* if firstCopyPos+wid *)
  END; (* if firstNonBlank *)
  LowLevel.Move( ADR(str[firstCopyPos]), ADR(strout), wid);
  IF wid <= HIGH(strout) THEN
    strout[wid] := 0c;
  END; (* if wid *)
END RealToStr; (* procedure *)


PROCEDURE MaxReal( x1, x2 : REAL) : REAL;
BEGIN
  IF x1 <= x2 THEN
    RETURN x2;
  END;
  RETURN x1;
END MaxReal;


PROCEDURE MaxLong( L1, L2 : LONGINT ) : LONGINT;
BEGIN
  IF L1 >= L2 THEN
    RETURN L1;
  END;
  RETURN L2;
END MaxLong;


PROCEDURE LongToCard( L : LONGINT ) : CARDINAL;
  (* if out of range, return 0 or Max Cardinal. *)
  TYPE (* from Numbers.MOD *)
    LongConverter =
      RECORD
        CASE : BOOLEAN OF
          TRUE: long: LONGINT;
        | FALSE: locard, hicard: CARDINAL;
        END;
      END;
  VAR
    LC : LongConverter;
BEGIN
  LC.long := L;
  IF LC.hicard = 0 THEN
    RETURN LC.locard;
  ELSIF LC.hicard < 0 THEN
    RETURN 0;
  ELSE
    RETURN MAX(CARDINAL);
  END;
END LongToCard;


PROCEDURE IsNumeric( VAR str : ARRAY OF CHAR) : BOOLEAN;
  (***  this + StrToReal is not foolproof; for example 1.0E1E1 passes *)
  CONST
    NumStringChars = "0123456789+-Ee.";
    NumStringCount = 15;   (* =sizeof(NumStringChars) *)
  VAR
    numStr : ARRAY [0..NumStringCount-1] OF CHAR;
    i      : CARDINAL;
BEGIN
  numStr := NumStringChars;
  FOR i := 0 TO M2Strings.Length(str)-1 DO
    IF LowLevel.ScanEQ( NumStringCount, str[i], ADR(numStr)) =
       NumStringCount
    THEN
      RETURN FALSE;
    END;
  END;
  RETURN TRUE;
END IsNumeric;




BEGIN (* inititalization *)
  TenPowers[0] := 1.;
  TenPowers[1] := 10.;
  TenPowers[2] := 100.;
  TenPowers[3] := 1000.;
  TenPowers[4] := 1.E+04;
  TenPowers[5] := 1.E+05;
  TenPowers[6] := 1.E+06;
  TenPowers[7] := 1.E+07;
  TenPowers[8] := 1.E+08;
  TenPowers[9] := 1.E+09;
  TenPowers[10] := 1.E+10;
END  Numbers2. (* implementation module *)
(* CRC = 64685; 97 09 01 22 02 06 *)
