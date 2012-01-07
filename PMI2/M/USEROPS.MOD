IMPLEMENTATION MODULE UserOps;
(*
 * May 2,11, 1988 JDM disable exit, time keys.
 * May 12, 1988 - Commented out DoFunctions, DoFieldInput,
 * December 1, 1988 - also comment out initialization of TheFieldProc
     and TheFunctProc
 * August 4, 1989 - keep Time key, which now shows memory use.
     ***** for PASS only remove Editor references, to make link small.
 * August 6, 1989 redo the following 2, which PMI should have fixed:
 * June 26, 1988 - fixing bugs so values of fields get to TheKeyHandler.
 * June 29, 1988 - also in CallKeyHandler, update imagerec after KeyHandler.
 * August 17, 1989 - temporary save & restore screen in DefaultKeyHandler,
      to fix PMI design error; hopefully they will fix it better next time.
   August 25, 1989 for PASS only, change location of pop-up help window
   to South from NW, to avoid real-time conflict with Status display.
   March 13, 1990 - mbc.  Change parameters to ReadNumeric.
   March 14, 1990 - mbc.  Use proc ReadNumericField in place of ReadNumeric.
   March 16, 1990 - mbc.  Eliminate numberType parameter to ReadNumericField.
   March 24, 1990 - mbc.  Move minusOK.
   January 22, 1991 - mbc.  Reposition cursor to start of field after F2.
   March 5, 1991 - mbc.  F3 no longer shows amount of memory (TimeKey).
   March 16, 1991 - F5 = "TimeKey" (show avail memory, using MemUtils.)
   April 2, 1991 - JDM - use WindowPrims.MsgBox (PassError) instead of MsgBox2;
      quicker & simpler; note if use MsgBox2, must "Activate" and "Deactivate"
      each display frame when used, so that the restoration of underlying
      frames that is done after msg is displayed, is accurate.
      Also remove ExitKey references; not used. (NB FieldExitKeySet is used.)
      Remove unused import of modules Timing, ByteFiddler, ListUtils,
      ScrnUtl2, VStorage;
   June 7, 1991 - JDM - temporary workaround for PMI bug which, during
    a help screen (full screen, boxed) with a horizontal menu on the
    bottom line, when user hits pgdn, screen goes wierd, advances 2 lines,
    duplicates menu, etc. Similar thing happens with down arrow, but
    this is less common so not dealt with for now.

  November 21, 1992 - use SmartScreen.MaxCol, MaxRow, not 80 & 25!
  December 26, 1992 - include Cut, Copy, Paste keys in key set.
  January 7, 1993 - fix bug that causes makes FieldRec.ChangeMade := TRUE
    when it shouldn't be (Hash.Compute uses full ImageRec.text, which
    is mostly garbage, so will seem to change. Also must be slow! Change
    Hash use to simple string comparison.
  January 15, 1993 - include ^Y (Del field) in key set.
  January 17, 1993 - remove 6/91 workaround for PMI bug, now fixed.
  January 20, 1993 - remove Alt-C, Alt-I keys from keyset.
  November 14, 1993 - add Home and End to ScreenKeySet.
  December 4, 1993 - fix bug in previous change: ScreenKeySet is copied to
    FieldExitKeySet, but we don't want Home and End to be there, so add
    them to ScreenKeySet after copying it to FieldExitKeySet.
  December 13, 1994 - eliminate VWindows.AWindowHandle, and Editor fields.
  December 13, 1994 - eliminate SmartScreen and WindowPrims (use VWindows),
    in RunHelp.
  January 24, 1999 - eliminate date fields (not used); don't import DateFunctions.
  August 6, 1999 - in DefaultKeyHandler, ignore SubmitKey in menus (GotoCode)
    except when (non-editable field in zoom frame) menukey is maxchar.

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
IMPORT ControlUtils;
(*IMPORT DateFunctions;*)
(*JDM    IMPORT Editor;*)
IMPORT ErrorManager;
IMPORT FieldTypes;
IMPORT FramePainter;
IMPORT InputManager;
IMPORT KbdInput;
IMPORT Key;
IMPORT M2Strings;
IMPORT NumInput;             (* JDM/MBC new module *)
IMPORT NumTypes;
IMPORT PosUtils;
IMPORT ScrnTypes;
IMPORT ScrnUtl1;
IMPORT StrConv;
IMPORT StrEdit;
IMPORT StrInput;
IMPORT VWindows;
IMPORT MemUtils;             (* jdm *)
IMPORT PassError;            (* jdm, convenience. *)


  PROCEDURE BetweenLongs( TheTxt: ARRAY OF CHAR; LoLong, HiLong: LONGINT) :
      BOOLEAN;
    VAR
      lvalue: LONGINT;
    BEGIN
      IF NOT StrConv.StrToLongInteger( TheTxt, 0, lvalue) THEN
        (*StrToLongInteger skips over leading non-numeric
          characters.*)
        RETURN FALSE;
      END;
      RETURN (lvalue >= LoLong) AND (lvalue <= HiLong);
    END BetweenLongs;


  PROCEDURE BetweenReals( TheTxt: ARRAY OF CHAR; LoReal, HiReal:
      NumTypes.Real8) : BOOLEAN;
    VAR
      rvalue: NumTypes.Real8;
    BEGIN
      IF NOT StrConv.StrToReal( TheTxt, 0, rvalue) THEN
        (*StrToReal skips over leading non-numeric
          characters.*)
        RETURN FALSE;
      END;
      RETURN (rvalue >= LoReal) AND (rvalue <= HiReal)
    END BetweenReals;



  PROCEDURE DefaultKeyHandler( FrameRec : ScrnTypes.DisplayFrame;
      VAR LastKey: CARDINAL; VAR NextFrame: ScrnTypes.AFrameName
      );
    VAR
      SavedKeyValue: CARDINAL;
      FieldRec: ScrnTypes.InputFieldRecord;
      BlankFrame, dumbool : BOOLEAN;


    PROCEDURE RunHelp( HelpFrame : ScrnTypes.AFrameName) : BOOLEAN;
    BEGIN
      IF M2Strings.Length(HelpFrame) = 0 THEN
        RETURN FALSE
      END;
      VWindows.ScreenSave(1,1, VWindows.EndCol(), VWindows.EndRow());
      ControlUtils.FrameSeq2( FrameRec^.FromFile, FrameRec^.ThisFrame,
                              HelpFrame );
      VWindows.ScreenRestore;
      InputManager.LookAlive( FrameRec );
        (* Restores pointer bar, correct prompt, highlighting,
            etc., in case the input focus went somewhere else
            during the help sequence. *)
      LastKey := 0;
        (*We don't want ControlFrame to do anything else with
          this keystroke.  We just want it to keep going.*)
      RETURN TRUE;
    END RunHelp;


    BEGIN
      StrEdit.AssignStr( ScrnTypes.ContinueInput, NextFrame );
      BlankFrame := ScrnUtl1.FieldListTotal( FrameRec ) = 0;
      IF NOT BlankFrame THEN
        ScrnUtl1.GetFieldRec( FrameRec, FrameRec^.CurrentField, FieldRec );
      END;
      IF LastKey = HelpKey THEN
        IF NOT BlankFrame THEN
          dumbool := RunHelp( FieldRec.HelpFrame) OR
                     RunHelp( FrameRec^.HelpFrame)
        END;
      ELSIF LastKey = TimeKey THEN
        SavedKeyValue := LastKey;
        TimeKey := 65535;
          (*Disable MemoryKey while in the MemAvail box itself.*)
        MemUtils.ShowMemAvailable;     (* jdm *)
        TimeKey := SavedKeyValue;
        LastKey := 0;
      ELSIF LastKey = BackupKey THEN
        M2Strings.Assign( FrameRec^.parent, NextFrame );
      ELSIF LastKey = SubmitKey THEN
        IF NOT BlankFrame THEN
          IF FieldRec.typ = ScrnTypes.GotoCode THEN
            (* This is a kludge; see corresponding change in DBaseZoom.AddFieldToFrame
               which treats non-editable fields as goto fields with menu keys maxchar *)
            IF FieldRec.MenuKey = ORD(MAX(CHAR)) THEN (* JDM 8/6/99 *)
              M2Strings.Assign( FieldRec.ReturnVal, NextFrame );
            ELSE
              LastKey := 0;
            END;
          ELSE
            M2Strings.Assign( FrameRec^.normlnext, NextFrame );
          END;
        ELSE
          M2Strings.Assign( FrameRec^.normlnext, NextFrame );
        END;
        (* JDM - EXIT KEY CODE REMOVED FROM HERE *)
      END;
    END DefaultKeyHandler;


  PROCEDURE (*  *)DefaultFieldHandler( FrameRec :
      ScrnTypes.DisplayFrame; col1, row1: CARDINAL; VAR LastKey :
      CARDINAL; VAR NextFrame: ScrnTypes.AFrameName );
    CONST
      LongestTextAllowed = 80;
    VAR
      CursorPos, width : CARDINAL;
      ok, done, InDecimals: BOOLEAN;
      LocalNextFrame: ScrnTypes.AFrameName;
      TmpLegalKeys, InterestingKeys: KbdInput.KeyNumSet;
      FieldRec : ScrnTypes.InputFieldRecord;
      ImageRec : ScrnTypes.ImageElement;
      saveText : ARRAY [0..LongestTextAllowed] OF CHAR;
      (*date : DateFunctions.Date;*)
      minusOK : BOOLEAN;          (* JDM/MBC - negative numbers OK in field *)

    PROCEDURE CallKeyHandler;
      (***** JDM; 8/6/89. Re-fix old bug, i.e. that results of *)
      (* TheKeyHandler will not be known to DefaultFieldHandler, *)
      (* unless the image is re-fetched. *)
      (* This could presumeably be made more efficient by using *)
      (* the new flag InputFieldRecord.ChangeMade to avoid unnecessary *)
      (* Get/PutFieldImageRec calls. *)
    BEGIN (* procedure CallKeyHandler *)
      ScrnUtl1.PutFieldImageRec( ImageRec, FrameRec, FrameRec^.CurrentField);
      IF LastKey = Key.F2 THEN     (**** mbc - this may cause side-effects *)
        CursorPos := 0;            (* mbc *)
      END; (* if LastKey *)        (* mbc *)
      TheKeyHandler( FrameRec, LastKey, LocalNextFrame );
      ScrnUtl1.GetFieldImageRec( FrameRec, FrameRec^.CurrentField, ImageRec );
    END CallKeyHandler; (* procedure *)


    BEGIN
      ScrnUtl1.GetFieldRec( FrameRec, FrameRec^.CurrentField, FieldRec );
      ScrnUtl1.GetFieldImageRec( FrameRec, FrameRec^.CurrentField, ImageRec );
      width := M2Strings.Length(ImageRec.text);
      IF width > LongestTextAllowed THEN
        HALT;
      END; (* if width *)
      M2Strings.Assign( ImageRec.text, saveText);
      InDecimals := FALSE;
      CursorPos := 0;
      BigSets.SetUnion( FieldExitKeySet, FunctKeySet, InterestingKeys );
      ScrnUtl1.SetPointerBarColors( FrameRec );

      IF FieldRec.typ = FieldTypes.TypeCode( FrameRec^.FromFile,
          'STRING' ) THEN
        TmpLegalKeys := StringKeySet;
          (* If you want to change which keys are legal in
             particular kinds of string fields, insert code here
             that looks for the field type or the name of the field you're
             interested in changing, and modify TmpLegalKeys with
             routines from BigSets if you find it. *)
        REPEAT
          ScrnUtl1.SetPointerBarColors( FrameRec );
          StrInput.ReadWithEdits(
              ImageRec.text, col1, row1, width, CursorPos,
              InsertMode, TRUE, LastKey, TmpLegalKeys,
              InterestingKeys );

            (* This is where you insert field validation code.
               It's also where you put code to update a frame
               dynamically as the user completes certain fields--
               use ChangeField, RedrawField, or RedrawArea to do
               the latter.*)

            CallKeyHandler;
        UNTIL BigSets.InSet(FieldExitKeySet, LastKey);

      ELSIF FieldRec.typ = FieldTypes.TypeCode( FrameRec^.FromFile, 'INTEGER' ) THEN
        done := FALSE;
        REPEAT
          ScrnUtl1.SetPointerBarColors( FrameRec );
          (* Distinguish bewteen integers and cardinals based on iMin *)
          IF FieldRec.iMin < 0L THEN         (* JDM/MBC *)
            minusOK := TRUE;                 (* JDM/MBC *)
          ELSE                               (* JDM/MBC *)
            minusOK := FALSE;                (* JDM/MBC *)
          END; (* if FieldRec.iMin *)        (* JDM/MBC *)
          NumInput.ReadNumericField(
              ImageRec.text, col1, row1, width, 0, minusOK,
              LastKey, InterestingKeys );  (* JDM/MBC  *)
            (* The user can't tell that we're exiting and re-
               entering ReadNumeric every time she presses one of
               the InterestingKeys. *)
            CallKeyHandler;
          IF BigSets.InSet(FieldExitKeySet, LastKey) THEN
            IF (LastKey = BackupKey) THEN
              done := TRUE;
            ELSE
              done := PosUtils.IsBlank(ImageRec.text) OR
                 BetweenLongs( ImageRec.text, FieldRec.iMin,
                 FieldRec.iMax );
              IF NOT done THEN
                PassError.MessageBox1("Entry out of range");
              END;
            END;
          END;
        UNTIL done;

      ELSIF FieldRec.typ = FieldTypes.TypeCode( FrameRec^.FromFile,
          'REAL' ) THEN
        done := FALSE;
        REPEAT
          ScrnUtl1.SetPointerBarColors( FrameRec );
          (* As with integers, range determines whether minus allowed *)
          IF FieldRec.rMin < 0.  THEN           (* JDM/MBC *)
            minusOK := TRUE;                    (* JDM/MBC *)
          ELSE                                  (* JDM/MBC *)
            minusOK := FALSE;                   (* JDM/MBC *)
          END; (* if FieldRec.rMin *)           (* JDM/MBC *)
          NumInput.ReadNumericField(
              ImageRec.text, col1, row1, width, FieldRec.decimalPlace,
              minusOK, LastKey, InterestingKeys );    (* JDM/MBC *)
              CallKeyHandler;
          IF BigSets.InSet(FieldExitKeySet, LastKey) THEN
            IF (LastKey = BackupKey) THEN
              done := TRUE;
            ELSE
              done := PosUtils.IsBlank(ImageRec.text) OR
                 BetweenReals( ImageRec.text, FieldRec.rMin,
                 FieldRec.rMax );
              IF NOT done THEN
                PassError.MessageBox1("Entry out of range");
              END;
            END;
          END;
        UNTIL done;
      (****** JDM January 24, 1999
      ELSIF FieldRec.typ = FieldTypes.TypeCode( FrameRec^.FromFile,
          'DATE' ) THEN
        TmpLegalKeys := StringKeySet;
        LOOP
          StrInput.ReadWithEdits(
              ImageRec.text, col1, row1, width, CursorPos,
              InsertMode, TRUE, LastKey, TmpLegalKeys,
              InterestingKeys );

          CallKeyHandler;
          IF BigSets.InSet(FieldExitKeySet, LastKey) THEN
            IF PosUtils.IsBlank(ImageRec.text) THEN
              EXIT;
            END;
            DateFunctions.StrToDate(ImageRec.text, date, ok);
            IF ok OR (LastKey = BackupKey) THEN
              EXIT;
            END;
            PassError.MessageBox1("Invalid date");
          END;
        END (*loop *);
      ****)

      ELSIF FieldRec.typ = FieldTypes.TypeCode( FrameRec^.FromFile,
          'BOOLEAN' ) THEN
        LOOP
          LastKey := KbdInput.KeyHit( KbdInput.AnyKeyNum );
          IF (LastKey = Key.Space) OR (LastKey = Key.Return) THEN
            FieldRec.selected:= NOT FieldRec.selected;
            IF width # 0 THEN
              IF FieldRec.selected THEN
                ImageRec.text[0]:=CHR(251);(* û *)
              ELSE
                ImageRec.text[0]:=' '
              END;
            END;
            ScrnUtl1.PutFieldRec( FieldRec, FrameRec,
               FrameRec^.CurrentField );
            ScrnUtl1.PutFieldImageRec( ImageRec, FrameRec,
                FrameRec^.CurrentField );
            FramePainter.RedrawField(FrameRec,FrameRec^.CurrentField,TRUE);
          END;
          CallKeyHandler;
          IF BigSets.InSet(FieldExitKeySet, LastKey) THEN
            EXIT;
          END;
        END (*loop *);

      ELSE
        ErrorManager.WARN( 'Unexpected field type entered' );
      END;

      IF NOT PosUtils.Equal( ImageRec.text, saveText) THEN
        FieldRec.ChangeMade := TRUE;
      END; (* if NOT *)
      ScrnUtl1.PutFieldRec( FieldRec, FrameRec,
          FrameRec^.CurrentField );

      M2Strings.Assign( LocalNextFrame, NextFrame );
    END DefaultFieldHandler;


  BEGIN
    Exiting := FALSE;
    InsertMode := FALSE;

    DoPrompting := TRUE;
      (* whether or not to use prompts *)
    PromptRow := VWindows.EndRow() - 1;
    PromptCol := 2;
      (* the screen row and column to show prompts if they are used *)
    PromptLength := VWindows.EndCol() - 2;
      (* the maximum length of prompts used.  *)

    TheKeyHandler := DefaultKeyHandler;
    TheFieldHandler := DefaultFieldHandler;
      (* The routine that processes function keys in
         ControlFrame; see OldKeyHandler and OldFieldHandler,
         above, if you are having problems with upgrading 1.4
         code. *)

    (* Now, define valid keys for function, screen actions,
       and string fields *)

    BigSets.InitSet( FunctKeySet );
    BigSets.AppendSet( FunctKeySet, "{27, 315, 316, 317, 319, 324}" );
      (* extra keys we define as valid: ESC, F1, F2, F3, F5, F10 *)

    BigSets.InitSet( ScreenKeySet );
      (* These are the keys that are legal when the pointer is
         not in an input field -- i.e., when it's in a choice
         field or goto field.  ScreenInput.ControlFrame adds to
         it the FunctKeySet and the selection characters for each
         frame. *)
    BigSets.AppendSet( ScreenKeySet,
 "{13, 9, 271, 328, 336, 329, 331, 333, 337, 339, 374, 388}" );
 (* CR, TAB, BTB, UARW, DARW, PGUP, RARW, LARW, PGDN, Del, CtrlPgDn,
         CtrlPgUp *)
    FieldExitKeySet := ScreenKeySet;
    BigSets.AppendSet( FieldExitKeySet, "{27, 317, 324}" ); (* esc,f3,f10 *)
    BigSets.AppendSet( ScreenKeySet, "{327, 335}");        (* home, end *)

    BigSets.InitSet( StringKeySet );
    BigSets.AppendSet( StringKeySet, "{8, ' '..'~', 128..175, 224..253}" );
    BigSets.AppendSet( StringKeySet, "{274, 338, 327, 335, 371, 372}" );
      (* regular ASCII characters, foreign language characters,
         math characters, backspace, AltE, Ins,
         Home, End, CTL arrows *)
    BigSets.AppendSet( StringKeySet, "{288, 3, 22, 24, 25}" );
        (*  Clipboard chars: AltD, CtrlC, CtrlV, CtrlX, CtrlY. *)

    HelpKey := Key.F1;
    ExitKey := 0FFFFH;       (* this means it will never be found. *)
    TimeKey := Key.F5;       (* shows avail memory *)
    SubmitKey := Key.F10;
    BackupKey := Key.Escape;
  END UserOps.
(* CRC = 64647; 99 08 06 20 25 48 *)