IMPLEMENTATION MODULE VMsgBox;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     Repertoire extension
Last Edit:  December 14, 1994 12:28 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Virtual Message box routine

Revision History:
  December 13-14, 1994 - new; extracted from WindowPrims.
    Change order of save/restore colors so will work better.
    Remove attribute-related code.
*)
IMPORT SYSTEM;
IMPORT KbdInput, MsColors, VWindows, M2Strings, PosUtils;

CONST
  MsgBoxCol = 44;
  MsgBoxRow = 3;

  MsgBoxWidth = 30;
  MsgBoxLastRow = 17;


PROCEDURE MsgBox(TheStr : ARRAY OF CHAR; LegalKeys: KbdInput.KeyNumSet;
                 VAR KeyPressed : CARDINAL);
  (* Normally calls VWindows.Save, displays box, waits for a key, then
    Restores. However, if LegalKeys is empty, then don't save screen, 
    wait for a key to be struck, or restore the screen.
  *)
VAR
  leng, breakspot, lastbreak : INTEGER;
  indx, maxleng, newleng, i, col2, row2, rowspot, colspot : CARDINAL;
  msgary : ARRAY [0..MsgBoxLastRow] OF ARRAY [0..MsgBoxWidth] OF CHAR;
  saveCol, saveRow, saveHeight : CARDINAL;     (* jdm *)
  saveForec, saveBackc: MsColors.AColor;    (* jdm *)
  keysSpecified : BOOLEAN; (* false if no save, wait, or restore. *)
BEGIN
  keysSpecified := FALSE;
  FOR i := 0 TO HIGH(LegalKeys) DO
    IF LegalKeys[i]  # {} THEN
      keysSpecified := TRUE;
    END;
  END;
  IF keysSpecified THEN
    saveForec := VWindows.ForeColor();
    saveBackc := VWindows.BackColor();
    VWindows.GetCursorCoords( saveCol, saveRow);
    saveHeight := VWindows.GetCursorHeight();
  END;

  (* now break the text into rows and put it into msgary *)
  leng := M2Strings.Length(TheStr);
  lastbreak := -1;
  maxleng := 23;
  indx := 0;
  REPEAT
    IF MsgBoxWidth<(leng-lastbreak) THEN
      breakspot := PosUtils.BreakPoint( TheStr, lastbreak + MsgBoxWidth,
                             " -;,\/)]}" );
      IF breakspot <= lastbreak THEN
        (*We didn't find any better place to break than we did last
          time through, so we have to cut the string in the middle
          of something.*)
        breakspot := (lastbreak + MsgBoxWidth) - 1;
      END;
    ELSE
      breakspot := leng;
    END;
    newleng := breakspot - lastbreak;
    M2Strings.Copy(TheStr, lastbreak+1, newleng, msgary[indx]);
    IF newleng>maxleng THEN
      maxleng := newleng;
    END;
    INC(indx);
    lastbreak := breakspot;
  UNTIL (lastbreak = leng) OR (indx > MsgBoxLastRow);
  col2 := MsgBoxCol + maxleng + 3;
  row2 := MsgBoxRow + indx    + 3;
  IF keysSpecified THEN
    VWindows.ScreenSave(       MsgBoxCol, MsgBoxRow, col2, row2);
  END;
  VWindows.SetCursorHeight(0);
  VWindows.SetForeColor( MsgForeColor);
  VWindows.SetBackColor( MsgBackColor);
  VWindows.ClearPart(          MsgBoxCol, MsgBoxRow, col2, row2);
  VWindows.DrawBox( VWindows.SingleBox, MsgBoxCol, MsgBoxRow, col2, row2);
  colspot := MsgBoxCol+2;
  rowspot := MsgBoxRow+1;
  FOR i := 1 TO indx DO
    (* write text in window *)
    VWindows.DrawStr(colspot, rowspot+i, SYSTEM.ADR(msgary[i-1]),
                     M2Strings.Length(msgary[i-1]) );
  END;
  IF keysSpecified THEN
    KeyPressed := KbdInput.KeyHit( LegalKeys );
    VWindows.SetCursorHeight( saveHeight);
    VWindows.SetForeColor( saveForec);
    VWindows.SetBackColor( saveBackc);
    VWindows.ScreenRestore;
    VWindows.GotoXY( saveCol, saveRow);
  END;
END MsgBox;


BEGIN  (* module VMsgBox *)
  MsgForeColor := MsColors.lightcyan;
  MsgBackColor := MsColors.black;
END VMsgBox.
(* CRC = 01109; 94 12 14 12 28 16 *)


