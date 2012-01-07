IMPLEMENTATION MODULE KeyStuff;
(*
Copyright (c) Delta Software, 1994-1996. All rights reserved.
System:     PASS PLUS
Last Edit:  April 11, 1996 7:52 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Stuff keyboard buffer

  **** This implementation is fine for its present limited use in Smooth,
  ***  but is not clearly (correctly?) designed for more general use.

Revision History:
  March 25, 1994 - new
  January 26, 1995 - add procs Save, Restore. To do this, change implementation
    to ring buffer (was linear buffer with shifting chars) (which is actually
    more efficient).
  April 11, 1996 - add proc RotateIndexToEnd, remove PrependKey. Change
    Append to respect Saved characters (to support RotateIndexToEnd).
    Eliminate wraparound for simplicity, though not efficiency.
    Support empty argument to AppendDecoded.
*)
IMPORT SYSTEM;
IMPORT M2Strings, PosUtils, Key, StrEdit, LowLevel;

CONST
  MaxChars = 200;
TYPE
  KeyValue = CARDINAL;
  KeyBuf = ARRAY [0..MaxChars-1] OF KeyValue;
CONST
  BufElemSize = SYSTEM.SIZE(KeyValue);

VAR
  unconsumedCount : CARDINAL;
  iGet : CARDINAL;           (* index to next char to Get. *)
  iPut : CARDINAL;           (* index to next location to Put. *)
  saveCount : CARDINAL;      (* n chars saved, if any, else 0. *)
  buffer : KeyBuf;


PROCEDURE Clear;
  (* Clear any unconsumed keystrokes. *)
BEGIN
  iGet := 0;
  iPut := 0;
  unconsumedCount := 0;
  saveCount := 0;
END Clear;


PROCEDURE PutKey( n : KeyValue) : BOOLEAN;
  (* Always puts it at the end. If no room at the end, and there are 
    consumed, unsaved keys at the beginning of the buffer, shift
    the unconsumed keys down to make room at the end.
    Returns false if really no room.
  *)
BEGIN
  IF unconsumedCount = MaxChars THEN
    RETURN FALSE;
  ELSE
    IF iPut = MaxChars THEN
      IF saveCount # 0 THEN
        (* beginning of buffer is saved, can't be discarded. *)
        RETURN FALSE;
      END;
      (* Discard the part of buffer that was already consumed. *)
      (**** This is Q&D, would be faster to do an intelligent wraparound.
        But since this wraparound is infrequent, we do it thus for now:
      *)
      LowLevel.ShiftArrayLeft( SYSTEM.ADR(buffer), SYSTEM.SIZE(buffer),
                             iGet * BufElemSize);
      iGet := 0;
      iPut := unconsumedCount;
    END; (* if iPut *)
    buffer[iPut] := n;
    INC(iPut);
    INC(unconsumedCount);
  END;
  RETURN TRUE;
END PutKey;


PROCEDURE Available() : BOOLEAN;
  (* any keys available? *)
BEGIN
  RETURN unconsumedCount # 0;
END Available;


PROCEDURE Get( VAR key : CARDINAL) : BOOLEAN;
  (* Get the extended key value of the next key, if any. *)
  VAR
    i : CARDINAL;
BEGIN
  IF unconsumedCount # 0 THEN
    IF iGet = iPut THEN
      (* We've consumed all the prepended chars; revert to normal *)
      iGet := 0;
      iPut := unconsumedCount;
    END;
    key := buffer[iGet];
    INC(iGet);
    DEC(unconsumedCount);
    RETURN TRUE;
  END;
  RETURN FALSE;
END Get;


PROCEDURE BeginPrepend;
  (* Makes subsequent appends precede what was already in the buffer,
    until a Save, Restore, or Clear, or until these subsequent appends
    are all consumed and the preceding contents begins to be consumed.
    Has no effect if buffer is empty; otherwise, is only allowed if
    the buffer was just saved or restored. 
    **** could be enhanced to be allowed at other times, but this is
    ***  trickier when Put wraps around.
  *)
BEGIN
  IF  (iGet # 0) OR (saveCount # iPut) THEN HALT END;
  iGet := iPut;
END BeginPrepend;


PROCEDURE Save;
  (* Save the current keyboard stuff buffer condition. This Save
    only lasts as long as no Clear occurs. Prevents future AppendCodeds
    from overwriting characters that are currently stuffed.
    Implementation: repacks buffer so saved area starts at beginning.
  *)
  VAR
    tempBuf : KeyBuf;
    i : CARDINAL;
BEGIN
  saveCount := unconsumedCount;
  IF iGet # 0 THEN
    i := 0;
    WHILE Get(tempBuf[i]) DO
      INC(i);
    END;
    buffer := tempBuf;
    iGet  := 0;
  END;
  unconsumedCount := saveCount;
  iPut      := saveCount;
END Save;


PROCEDURE Restore;
  (* Restore the keyboard buffer condition as of the last Save.
    If any Clear has occurred since the Save, then Restore re-clears
    even if no other Save occurred.
  *)
BEGIN
  unconsumedCount := saveCount;
  iPut := saveCount;
  iGet := 0;
END Restore;


PROCEDURE AppendCoded( VAR str : ARRAY OF CHAR ) : BOOLEAN;
  (* Append (FIFO) the coded characters to the keyboard stuff buffer. 
     Characters that have already been consumed can be overwritten by 
     future AppendCodeds, unless they were in the buffer when a Save was
     done. Returns false if coding error or no room in buffer; in this case,
     str will be truncated after the char where error was detected.
   *)
  (* Coding for this first version:
      @X = Alt-X
      ^X = Ctrl-X
      \U  \D  \L  \R  \PU  \PD  are arrows and page up/down.
      ^\L is Ctrl-left, etc
      \E is escape
      other characters are unchanged.
  *)
  CONST
    MaxChars = 200;
    Blank    = " ";
    PreAlt   = "@";
    PreCtl   = "^";
    PreEsc   = "\";

  VAR
    ok, done : BOOLEAN;
    ch : CHAR;
    stringLength : CARDINAL;
    nxtIndex   : CARDINAL;


  PROCEDURE NextChar() : CHAR;
  BEGIN
    IF nxtIndex >= stringLength THEN
      ok   := FALSE;
      RETURN Blank;
    ELSE
      INC(nxtIndex);
      RETURN str[nxtIndex-1];
    END;
  END NextChar;


  PROCEDURE GetCtlChar;
    VAR
      ch2 : CHAR;
  BEGIN
    ch2 := CAP(NextChar());
    IF PosUtils.IsAlphaChar( ch2) THEN
      ok := PutKey( ORD(ch2) - ORD("A"));
    ELSIF ch2 = "\" THEN
      GetCtlArrowChar;
    ELSE
      ok := FALSE;
    END;
  END GetCtlChar;


  PROCEDURE GetAltChar;
    VAR
      result : KeyValue;
  BEGIN
    result := 0;
    CASE CAP(NextChar()) OF
      "A" : result := Key.AltA; |
      "B" : result := Key.AltB; |
      "C" : result := Key.AltC; |
      "D" : result := Key.AltD; |
      "E" : result := Key.AltE; |
      "F" : result := Key.AltF; |
      "G" : result := Key.AltG; |
      "H" : result := Key.AltH; |
      "I" : result := Key.AltI; |
      "J" : result := Key.AltJ; |
      "K" : result := Key.AltK; |
      "L" : result := Key.AltL; |
      "M" : result := Key.AltM; |
      "N" : result := Key.AltN; |
      "O" : result := Key.AltO; |
      "P" : result := Key.AltP; |
      "Q" : result := Key.AltQ; |
      "R" : result := Key.AltR; |
      "S" : result := Key.AltS; |
      "T" : result := Key.AltT; |
      "U" : result := Key.AltU; |
      "V" : result := Key.AltV; |
      "W" : result := Key.AltW; |
      "X" : result := Key.AltX; |
      "Y" : result := Key.AltY; |
      "Z" : result := Key.AltZ; |
      "1" : result := Key.Alt1; |
      "2" : result := Key.Alt2; |
      "3" : result := Key.Alt3; |
      "4" : result := Key.Alt4; |
      "5" : result := Key.Alt5; |
      "6" : result := Key.Alt6; |
      "7" : result := Key.Alt7; |
      "8" : result := Key.Alt8; |
      "9" : result := Key.Alt9; |
      "0" : result := Key.Alt0;
      ELSE ok := FALSE;
    END; (* case *)
    ok := PutKey( result);
  END GetAltChar;


  PROCEDURE GetArrowChar;
    VAR
      result : KeyValue;
  BEGIN
    result := 0;
    CASE CAP(NextChar()) OF
      "E" : result := Key.Escape; |
      "U" : result := Key.Up;   |
      "D" : result := Key.Down; |
      "R" : result := Key.Right;|
      "L" : result := Key.Left; |
      "P" : 
        CASE CAP(NextChar()) OF
          "U" : result := Key.PgUp; |
          "D" : result := Key.PgDn;
          ELSE ok := FALSE;
        END;
      ELSE  ok := FALSE;
    END;
    ok := PutKey(result);
  END GetArrowChar;



  PROCEDURE GetCtlArrowChar;
    VAR
      result : KeyValue;
  BEGIN
    result := 0;
    CASE CAP(NextChar()) OF
      "U" : result := Key.CtrlUp;   |
      "D" : result := Key.CtrlDown; |
      "R" : result := Key.CtrlRight;|
      "L" : result := Key.CtrlLeft; |
      "P" : 
        CASE CAP(NextChar()) OF
          "U" : result := Key.CtrlPgUp; |
          "D" : result := Key.CtrlPgDn;
          ELSE ok := FALSE;
        END;
      ELSE  ok := FALSE;
    END;
    ok := PutKey(result);
  END GetCtlArrowChar;

BEGIN
  done := FALSE;
  ok   := TRUE;
  stringLength := M2Strings.Length( str);
  nxtIndex := 0;
  WHILE nxtIndex < stringLength DO
    ch := NextChar();
    CASE ch OF
      Blank  : ;             |
      PreAlt : GetAltChar;   |
      PreCtl : GetCtlChar;   |
      PreEsc : GetArrowChar;
      ELSE     ok := PutKey(ORD(ch));
    END;
    IF NOT ok THEN
      StrEdit.SetLength( str, nxtIndex);
      RETURN FALSE;
    END;
  END;
  RETURN TRUE;
END AppendCoded;


BEGIN  (* module KeyStuff *)
  Clear;
END KeyStuff.
(* CRC = 31962; 96 04 11 19 52 44 *)
