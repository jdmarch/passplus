IMPLEMENTATION MODULE StrInput;
(*
    12/15/90 - JDM remove body of ReadNumeric proc;
    superceded by MBC NumInput.MOD.

    December 26, 1992 - JDM - add Clipboard, with Cut, Copy, and Paste keys.
      Have ESC key undo edits if any, and THEN exit.
    January 14, 1993 - Ctrl-Y delete line.
    January 20, 1993 - remove Alt-C, Alt-I, and make Alt-D be delete only.
    November 10, 1993 - increase ClipSize from 80 to 160 (for hi-res graphics)
    November 11, 1993 - string size increase was not thorough. Now new type
      InputString is used wherever a long input string is needed.
    December 13, 1994 - eliminate VWindows.AWindowHandle, and vestigial
      tag of proc ReadNumeric.

 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)



IMPORT BigSets;
IMPORT ErrorManager;
IMPORT KbdInput;
IMPORT Key;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT Numbers;
IMPORT PosUtils;
IMPORT Speaker;
IMPORT StrEdit;
IMPORT SYSTEM;
IMPORT VWindows;

CONST
  blank = ' ';
  Copy = 3;  (* ^C *)
  Cut  = 24; (* ^X *)
  Paste= 22; (* ^V *)
  DelField1=25; (* ^Y *)
  DelField2=Key.AltD;
  MaxStringSize = 160;
TYPE
  InputString = ARRAY [0..MaxStringSize] OF CHAR;
  

VAR
  clipBoard : InputString;

  PROCEDURE ReadWithEdits( 
      VAR TheStr : ARRAY OF CHAR; col1, row1, FieldWidth:
      CARDINAL; VAR CursorPos: CARDINAL; VAR InsertMode: BOOLEAN;
      scrolling: BOOLEAN; VAR LastKey : CARDINAL; VAR LegalKeys,
      ExitKeys : KbdInput.KeyNumSet );

    VAR
      bufch : CHAR;
      done, RedrawNeeded : BOOLEAN;
      SavedHeight, StrNdx, CharsScrolled, TheStrLen : CARDINAL;
      AllOkKeys: KbdInput.KeyNumSet;
      originalStr : InputString;
      originalPos : CARDINAL;
      wasEditing, nowEditing : BOOLEAN; (* helps decide whether ESC exits. *)

      (* CursorPos = current offset of cursor from start of field *)

      PROCEDURE redraw( BeginningAt: CARDINAL );
        VAR
          TmpStr: InputString;
        BEGIN
          IF (BeginningAt < CharsScrolled) THEN
            HALT();
          END;
          M2Strings.Copy( TheStr, BeginningAt,
              M2Strings.Length(TheStr) - BeginningAt, TmpStr );
          BeginningAt := BeginningAt - CharsScrolled;
          StrEdit.SetLength( TmpStr, FieldWidth - BeginningAt );
          IF (BeginningAt < FieldWidth) THEN
            VWindows.DrawStr( col1 + BeginningAt,
                row1, SYSTEM.ADR(TmpStr), FieldWidth - BeginningAt );
            RedrawNeeded := FALSE;
          END;
        END redraw;

      PROCEDURE MoveToPos( StrOffset: CARDINAL );
        BEGIN
          WHILE (CursorPos + CharsScrolled) > StrOffset DO
            (* we are moving backwards *)
            IF CursorPos > 0 THEN
              DEC( CursorPos );
            ELSE
              RedrawNeeded := TRUE;
              DEC( CharsScrolled );
            END;
            DEC( StrNdx );
          END;
          WHILE (CursorPos + CharsScrolled) < StrOffset DO
            (* we are moving forewards *)
            IF CursorPos < FieldWidth THEN
              INC( CursorPos );
            ELSE
              RedrawNeeded := TRUE;
              INC( CharsScrolled );
            END;
            INC( StrNdx );
          END;
        END MoveToPos;

      PROCEDURE LeftToChar( TheChar: CHAR );
        BEGIN
          WHILE (StrNdx > 0) AND (TheStr[ StrNdx ] # TheChar) DO
            MoveToPos( StrNdx - 1 );
          END;
        END LeftToChar;

      PROCEDURE RightToChar( TheChar: CHAR );
        BEGIN
          WHILE (StrNdx < TheStrLen) AND (TheStr[ StrNdx ] # TheChar) DO
            MoveToPos( StrNdx + 1 );
          END;
        END RightToChar;

      PROCEDURE SkipLeftOver( TheChar: CHAR );
        BEGIN
          WHILE (StrNdx > 0) AND (TheStr[ StrNdx ] = TheChar) DO
            MoveToPos( StrNdx - 1 );
          END;
        END SkipLeftOver;

      PROCEDURE SkipRightOver( TheChar: CHAR );
        BEGIN
          WHILE (StrNdx < TheStrLen) AND (TheStr[ StrNdx ] = TheChar) DO
            MoveToPos( StrNdx + 1 );
          END;
        END SkipRightOver;

        PROCEDURE SetCursorShape;
        BEGIN (* procedure SetCursorShape *)
          IF InsertMode THEN
            VWindows.SetCursorHeight( 6 )
          ELSE
            VWindows.SetCursorHeight( 2);
          END;
        END SetCursorShape; (* procedure *)


    BEGIN
      (* ReadWithEdits *)
      SavedHeight := VWindows.GetCursorHeight();
      TheStrLen := M2Strings.Length( TheStr );
      BigSets.SetUnion( LegalKeys, ExitKeys, AllOkKeys);
      FieldWidth := Numbers.Min( HIGH(TheStr) + 1, FieldWidth );
      IF FieldWidth = 0 THEN
        (* This means you can pass 0 to FieldWidth if your only
           width concern is preventing overflow of TheStr. *)
        FieldWidth := HIGH( TheStr ) + 1;
        IF FieldWidth > (VWindows.EndCol() - col1) THEN
          FieldWidth := VWindows.EndCol() - col1;
        END;
      END;
      WHILE TheStrLen < FieldWidth DO
        StrEdit.Append( TheStr, blank );
        INC( TheStrLen );
      END;
      IF (NOT scrolling) AND (TheStrLen > FieldWidth) THEN
        StrEdit.SetLength( TheStr, FieldWidth );
        TheStrLen := FieldWidth;
      END;
      M2Strings.Assign( TheStr, originalStr);  (* in case user ESCs *)
      originalPos := CursorPos;
      CharsScrolled := 0;
      StrNdx := CursorPos;
      VWindows.GotoXY( col1 + CursorPos, row1);
      SetCursorShape; (*turns on cursor*)
      wasEditing := FALSE;
      done := FALSE;
      RedrawNeeded := TRUE;
      REPEAT
        IF RedrawNeeded THEN
          redraw( CharsScrolled );
        END;
        VWindows.GotoXY( col1 + CursorPos, row1);
        LastKey := KbdInput.KeyHit( AllOkKeys);

        nowEditing := TRUE;
        CASE LastKey OF

          Key.Left : (* move to prior character position *)
          IF StrNdx > 0 THEN
            MoveToPos( StrNdx - 1 );
          ELSE
            IF BigSets.InSet( ExitKeys, LastKey ) THEN
              (* left arrow at start moves to prior field if
                 Key.Left in ExitKeys *)
              done := TRUE;
            END;
          END;

        | Key.Right : (* move to next character position *)
          IF StrNdx + 1 < TheStrLen THEN
            MoveToPos( StrNdx + 1 );
          ELSE
            IF BigSets.InSet( ExitKeys, LastKey ) THEN
              (* left arrow at end moves to next field if
                 Key.Right in ExitKeys *)
              done := TRUE;
            END;
          END;

        | Key.Del : (* Delete char under cursor *)
          M2Strings.Delete( TheStr, StrNdx, 1 );
          StrEdit.Append( TheStr, blank );
          redraw( StrNdx );

        | Key.Home : (* Go to beginning of field *)
          IF BigSets.InSet( ExitKeys, LastKey ) THEN
            done := TRUE;
          ELSE
            MoveToPos( 0 );
          END;

        | Key.End :  (* Go past last character written *)
          IF BigSets.InSet( ExitKeys, LastKey ) THEN
            done := TRUE;
          ELSE
            MoveToPos( TheStrLen - 1 );
            SkipLeftOver( blank );
            RightToChar( blank );
          END;

        | Key.CtrlRight, Key.Tab : (* Go to next word *)
          IF ((StrNdx = TheStrLen) OR (LastKey = Key.Tab)) AND
              BigSets.InSet( ExitKeys, LastKey ) THEN
                  (* Tab or no next word found, so exit *)
            done := TRUE;
          ELSE
            IF TheStr[ StrNdx ] = blank THEN
              SkipRightOver( blank );
            ELSE
              RightToChar( blank );
              SkipRightOver( blank );
            END;
          END;

        | Key.CtrlLeft, Key.BackTab : (* Go to previous word *)
          IF ((StrNdx = 0) OR (LastKey = Key.BackTab)) AND BigSets.InSet(
              ExitKeys, LastKey ) THEN
                  (* BackTab or no previous word, so exit *)
            done := TRUE;
          ELSE
            IF TheStr[ StrNdx ] # blank THEN
              LeftToChar( blank );
            END;
            SkipLeftOver( blank );
            LeftToChar( blank );
            SkipRightOver( blank );
          END;

        | DelField1, DelField2 :
            LowLevel.Fill( SYSTEM.ADR( TheStr ), TheStrLen, blank );
            MoveToPos( 0 );
            RedrawNeeded := TRUE;

        | Cut :    (* Erase the entire entry to the clipboard. *)
            M2Strings.Assign( TheStr, clipBoard);
            LowLevel.Fill( SYSTEM.ADR( TheStr ), TheStrLen, blank );
            MoveToPos( 0 );
            RedrawNeeded := TRUE;

        | Copy :   (* Copy the entire entry to the clipboard. *)
            M2Strings.Assign( TheStr, clipBoard);
            nowEditing   := wasEditing;

        | Paste :   (* Paste the entire entry from the clipboard. *)
            M2Strings.Assign( clipBoard, TheStr);
            StrEdit.LeftJustify( TheStr, FieldWidth);
            (**** I'm not sure if this would work if scrolling true: *)
            MoveToPos( TheStrLen - 1 );
            SkipLeftOver( blank );
            RightToChar( blank );
            RedrawNeeded := TRUE;
            
        | Key.AltE :     (* Erase to the end of the field *)
            LowLevel.Fill( LowLevel.AddAddr( SYSTEM.ADR(TheStr),
                StrNdx), TheStrLen - StrNdx, blank );
            redraw( StrNdx );

        | Key.Ins :   (* Toggle insert mode on and off *)
            InsertMode := NOT InsertMode;
            SetCursorShape;
            nowEditing   := wasEditing;

        | Key.BackSpace :
          IF (StrNdx > 0) THEN
            MoveToPos( StrNdx - 1 );
            IF InsertMode THEN
              M2Strings.Delete( TheStr, StrNdx, 1 );
              StrEdit.Append( TheStr, blank );
            ELSE
              TheStr[ StrNdx ] := blank;
            END;
            redraw( StrNdx );
          ELSIF BigSets.InSet( ExitKeys, LastKey ) THEN
            done := TRUE;
          END;

        | Key.Escape :
          (* First undo, then exit if the user presses ESC. *)
          IF wasEditing THEN
            (* undo edits, restore original field. *)
            M2Strings.Assign( originalStr, TheStr);
            CursorPos := originalPos;
            CharsScrolled := 0;
            StrNdx := CursorPos;
            VWindows.GotoXY(  col1 + CursorPos, row1);
            RedrawNeeded := TRUE;
            nowEditing := FALSE;
          ELSE
            done := TRUE;
          END; (* if editing *)

        ELSE
          IF BigSets.InSet( ExitKeys, LastKey ) THEN
            done := TRUE;
          ELSIF (StrNdx < TheStrLen) AND (LastKey <
              KbdInput.Extended) THEN
            (* normal key pressed and cursor is not past end *)
            IF InsertMode THEN
              IF NOT scrolling THEN
                M2Strings.Delete( TheStr, TheStrLen - 1, 1 );
              END;
              bufch := CHR( LastKey );
              M2Strings.Insert( bufch, TheStr, StrNdx );
            ELSE
              TheStr[ StrNdx ] := CHR( LastKey );
            END;
            redraw( StrNdx );
            MoveToPos( StrNdx + 1 );
          ELSE
            Speaker.Noise( Speaker.Warble, Speaker.Normal,
                Speaker.Short);
            nowEditing := wasEditing;
          END;
        END;
        wasEditing := nowEditing;
      UNTIL done;
      StrEdit.SetLength( TheStr, FieldWidth );
        (*We do this because TheStr may have gotten longer if
          we've been scrolling.*)
      VWindows.SetCursorHeight(  SavedHeight );
    END ReadWithEdits;


  BEGIN; (* module *)
    clipBoard := "";
  END StrInput.
(* CRC = 64974; 94 12 13 08 38 34 *)
