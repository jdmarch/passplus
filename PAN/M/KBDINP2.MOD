IMPLEMENTATION MODULE KbdInp2;
(*
Copyright (c) Delta Software, 1993-1999. All rights reserved.
System:     Repertoire extension
Last Edit:  July 16, 1999 9:22AM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Keyboard input routines.

Revision History:
  August 19, 1993 - new. Proc WaitForKeys.
  July 16, 1999 comment out key logging. /LOG has turned on unexpectedly, and key
    logging can fill up the log file with useless info.
*)
IMPORT KbdInput, Key;
(* IMPORT DiagLog;              (* Testing. *)*)

PROCEDURE WaitForKeys
          ( keyChars: ARRAY OF CHAR;     (* in - keystrokes awaited. *)
            keyNums : ARRAY OF CARDINAL; (* in - other keys awaited. *)
            VAR indx: CARDINAL           (* out - indx of key hit, in array *)
          )         : BOOLEAN;           (* out - indx is in keychars? *)
  (* Waits for key to be pressed. (Transfers to main process while waiting). *)
  (* If key is in keyChars, returns TRUE with index in keyChars.  *)
  (* Otherwise, if key is in keyNums, returns FALSE with indx in keyNums. *)
  (* Otherwise keeps waiting for another keystroke. *)
  (* Not case sensitive. *)
  (* The last valid entry in each input array must be followed by a zero *)
  (* or must be the last entry in the array. *)

  VAR
    keynum : CARDINAL;
    tstNum : CARDINAL;
    charIn : CHAR;
    tstChar: CHAR;
    (*keyStr : ARRAY [0..12] OF CHAR;    (* used with DiagLog only. *)*)
BEGIN (* procedure WaitForKeys *)
  LOOP
    keynum := KbdInput.CAPkey( KbdInput.KeyHit( KbdInput.AnyKeyNum) );
    (*DiagLog.Msg("Key pressed:");
    DiagLog.Card( keynum);*)
    IF keynum < Key.Extended THEN
      charIn := CHR(keynum);   (* redundant below, but for clarity. *)
      (*DiagLog.Msg( ", char:");
      DiagLog.Msg( charIn);
    ELSE
      DiagLog.Card( keynum - Key.Extended);*)
    END; (* if keynum *)
    (*CASE keynum OF
        Key.Escape:          keyStr := " Escape";
      | Key.Right:           keyStr := " Right";
      | Key.Left:            keyStr := " Left";
      | Key.Up:              keyStr := " Up";
      | Key.Down:            keyStr := " Down";
      | Key.CtrlRight:       keyStr := " CtrlRight";
      | Key.CtrlLeft:        keyStr := " CtrlLeft";
      | Key.PgUp:            keyStr := " PgUp";
      | Key.PgDn:            keyStr := " PgDn";
      | Key.CtrlPgUp:        keyStr := " CtrlPgUp";
      | Key.CtrlPgDn:        keyStr := " CtrlPgDn";
      | Key.F1:              keyStr := " F1";
      ELSE keyStr := " ";
    END; (* case keynum *)*)
    (*DiagLog.MsgEOL( keyStr);
    DiagLog.Save;*)

    IF keynum < Key.Extended THEN
      charIn := CHR(keynum);
      indx := 0;
      LOOP
        IF indx > HIGH(keyChars) THEN
          EXIT;
        END; (* if indx *)
        tstChar := CAP(keyChars[indx]);
        IF tstChar = 0C THEN
          EXIT
        END;
        IF tstChar = charIn THEN
          RETURN TRUE;
        END;
        INC(indx);
      END; (* loop  *)
    END; (* if keynum *)
    indx := 0;
    LOOP
      IF indx > HIGH(keyNums) THEN
        EXIT;
      END; (* if indx *)
      tstNum := KbdInput.CAPkey(keyNums[indx]);
      IF tstNum = 0 THEN
        EXIT
      END;
      IF tstNum = keynum THEN
        RETURN FALSE;
      END;
      INC(indx);
    END; (* loop  *)
  END; (* loop  *)
END WaitForKeys; (* procedure *)


END KbdInp2. (* implementation module *)
(* CRC = 53583; 99 07 16 09 24 26 *)

