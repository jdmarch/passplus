(*$A+*)
IMPLEMENTATION MODULE WindowPrims;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844


   28 Sep 87:  Added Lloyd Miller's fix for corruption of a.h in
               ScreenRestore; something in Logitech's v3.0 was
               wiping it out near a call to VideoInterrupt
               despite lack of reference to it in the code.
   11 Oct 87:  In MsgBox, added test to prevent range errors when
               the string contains one or more words longer than
               the width of the window.
   11 Jan 88:  Replaced all calls to Storage with calls to
               VStorage to eliminate direct dependency on Storage
               module.

    January 22, 1991 - mbc.  Eliminate calls to ANSI or ROM video methods
    April 12, 1991 - jdm - eliminate heap requests in MsgBox so will be
      more robust under error conditions. Use localScrn to save screen
      in MsgBox, instead. (Consequent changes to ScreenSave, ScreenRestore.)
      Also disable unused SaveROMScreen proc.
      Note: ScreenRestore really should have first parm be VAR.
    November 18, 1991 - bug fix in ScreenRestore. Cannot assume that
      successive locks on screen handle will have same address; therefore
      must recompute MemMax before using it on final loop.
    December 25, 1991 - jdm - incorporate PMI's bugfix (their log 1.2) in
      MsgBox, to handle break spot in long string better.
      (No other bugfixes logged by PMI 7/90-3/91.)

    November 21, 1992 - remove all Mirror references (Mirror has now
      been removed from SmartScreen.) Also remove all references to
      NominalCol/Row (not used anywhere). Remove unused local procs
      ReadWithoutEcho et al.
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  December 12, 1992 - fix bug in my 11/21/92 changes to ScreenSave;
    was saving twice the number of chars allocated, so corrupting EMS.
  December 26, 1992 - Change MsgBox so that if empty key set is specified,
    it does not save the screen and does not wait for a key to be pressed.
  December 13, 1994 - eliminate VWindows.AWindowHandle.
  December 13, 1994 - change ScreenSave and ScreenRestore so they do
    not have a handle (just have local storage; precludes nesting or
    re-entrance, but this module is totally old style anyway), and so
    that they automatically use local storage for small saves (e.g. for
    MsgBox). Remove Compass param from MsgBox. Extract MsgBox to
    new module VMsgBox.
  January 3, 1995 - add global var saveLevel, to prevent mem leaks when
    a ScreenSave is attempted before a previous one is restored.
    (Specifically, when a msgbox is displayed during Help.)
  February 2, 1995 - (Note, also 1/3/95 changes allowed 2 levels of save.)
    Fix bug from 1/3; when both saves were small, restore contents were
    confounded. So add smallSave to SavedScreenType, remove it as local var.
  July 31, 2008 - enforce alignment $A+ to fix occasional crash in ScreenSave
    and/or ScreenRestore. Presumably MoveDMA operates badly on odd byte
    boundaries.

 *)

IMPORT ErrorManager, ErrorNames;
IMPORT LowLevel;
IMPORT Numbers;
IMPORT SmartScreen;
IMPORT StrEdit;
IMPORT SYSTEM;
IMPORT VStorage;
IMPORT VWindows;
IMPORT PassError;

CONST
  MaxSmallSaveSize = 1024; (* somewhat arbitrary: = 512 chars *)

TYPE
  SavedScreenType =
    RECORD
      handle : VStorage.MemHandle;
      col1, row1, width, size : CARDINAL;
      smallSave : BOOLEAN;
    END;

VAR
  StartingCursorHt : CARDINAL;
  smallSaveBuf : ARRAY [0..MaxSmallSaveSize-1] OF CHAR;   (* jdm *)
  SavedScreen1, SavedScreen2 : SavedScreenType;
  saveLevel : CARDINAL;



PROCEDURE CheckDosMem( VAR adr : SYSTEM.ADDRESS; siz : CARDINAL);
  (* aborts if dos mem not available. *)
  (* jdm November 21, 1992 - note assumes stable mem-free ErrorNames. *)
BEGIN (* procedure CheckDosMem *)
  IF NOT VStorage.DosAvail( siz) THEN
    ErrorNames.WarningName('Mem');
    HALT;
  END; (* if NOT *)
  VStorage.DosAlloc( adr, siz);
END CheckDosMem; (* procedure *)


  PROCEDURE GetCursorCoords(VAR column, row : CARDINAL);
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      rgstr.a.h := 3C;
      (*get cursor position*)
      rgstr.b.h := 0C;
      (*specifies display page*)
      LowLevel.VideoInterrupt( rgstr);
      column := ORD(rgstr.d.l)+1;
      row := ORD(rgstr.d.h)+1;
    END GetCursorCoords;

  (*See Chapter 13 of the PC-DOS v2.0 manual FOR
    explanations OF how the following routines work.*)

(***
  PROCEDURE left();
  (*Moves the cursor one space left.*)
    VAR
      col, row : CARDINAL;
    BEGIN
      GetCursorCoords(col, row);
      col := col-1;
      SmartScreen.GotoXY(col, row);
    END left;
***)

(***
  PROCEDURE right();
  (*Moves the cursor one space right.*)
    VAR
      col, row : CARDINAL;
    BEGIN
      GetCursorCoords(col, row);
      col := col+1;
      SmartScreen.GotoXY(col, row);
    END right;
***)

(***
  PROCEDURE up();
  (*Moves the cursor one row up.*)
    VAR
      col, row : CARDINAL;
    BEGIN
      GetCursorCoords(col, row);
      row := row-1;
      SmartScreen.GotoXY(col, row);
    END up;
***)

(***
  PROCEDURE down();
  (*Moves the cursor one row down.*)
    VAR
      col, row : CARDINAL;
    BEGIN
      GetCursorCoords(col, row);
      row := row+1;
      SmartScreen.GotoXY(col, row);
    END down;
***)

(***

  TYPE
    CoordStackPtr = POINTER TO CoordStackElem;
    CoordStackElem =
      RECORD
        col, row: CARDINAL;
        prv: CoordStackPtr;
      END;
  VAR
    CoordStackTop: CoordStackPtr;
***)


(***
  PROCEDURE PushCursorCoords();
    (*For temporary storage of a cursor position.*)
    VAR
      tmp: CoordStackPtr;
    BEGIN
      CheckDosMem( tmp, SYSTEM.TSIZE(CoordStackElem) );
      tmp^.prv := CoordStackTop;
      WITH tmp^ DO
        GetCursorCoords( col, row );
      END;
      CoordStackTop := tmp;
    END PushCursorCoords;
***)

(***
  PROCEDURE PopCursorCoords();
    VAR
      tmp: CoordStackPtr;
    BEGIN
      tmp := CoordStackTop;
      IF tmp = NIL THEN
        ErrorNames.WarningName( "ScreenStack");
      END;
      WITH tmp^ DO
        SmartScreen.GotoXY( col, row );
      END;
      CoordStackTop := CoordStackTop^.prv;
      VStorage.DosDealloc( tmp, SYSTEM.TSIZE(CoordStackElem) );
    END PopCursorCoords;
***)

  PROCEDURE GetCursorHeight(): CARDINAL;
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        a.h := 3C;
        (*get cursor position*)
        b.h := 0C;
        (*specifies display page*)
        LowLevel.VideoInterrupt( rgstr);
        IF 13 IN BITSET(c.x) THEN
          (*Actually, we're asking if bit 5 of c.h is set.
          If it is, we know the cursor is off.*)
          RETURN( 0 );
        END;
        IF c.h <= c.l THEN
          (*c.h identifies the top line of the cursor box.  It
          should normally be less than c.l because the BIOS
          numbers the lines from top to bottom.  It can be
          greater than c.l, but that means we've got a two-part
          cursor, and we'd just as soon not deal with that.*)
          RETURN( ORD(c.l) - ORD(c.h) + 1 );
        ELSE
          (*If we're dealing with a two-part cursor, we give up
          and report it as a normal cursor two lines high.*)
          RETURN( 2 );
        END;
      END;
    END GetCursorHeight;


  TYPE
    HtStackPtr = POINTER TO HtStackElem;
    HtStackElem =
      RECORD
        ht: CARDINAL;
        prv: HtStackPtr;
      END;
  VAR
    HtStackTop: HtStackPtr;

  PROCEDURE PushCursorHeight();
    VAR
      tmp: HtStackPtr;
    BEGIN
      CheckDosMem( tmp, SYSTEM.TSIZE(HtStackElem) );
      tmp^.prv := HtStackTop;
      tmp^.ht := GetCursorHeight();
      HtStackTop := tmp;
    END PushCursorHeight;

  PROCEDURE PopCursorHeight();
    VAR
      tmp: HtStackPtr;
    BEGIN
      tmp := HtStackTop;
      IF tmp = NIL THEN
        ErrorNames.WarningName( "ScreenStack");
      END;
      SmartScreen.SetCursorHeight( tmp^.ht );
      HtStackTop := tmp^.prv;
      VStorage.DosDealloc( tmp, SYSTEM.TSIZE(HtStackElem) );
    END PopCursorHeight;


  TYPE
    (* Type used for Global Color Stack *)
    CStackP = POINTER TO CStack;
    CStack =
      RECORD
        forec, backc: SmartScreen.Colors;
        prv: CStackP;
      END;
  VAR
    ColorStack: CStackP;     (* Global Color Stack *)

  PROCEDURE PushColors();
  (* Pushes fore and back ground on color stack *)
  VAR
    TmpStack: CStackP;
  BEGIN
    CheckDosMem( TmpStack, SYSTEM.TSIZE(CStack) );
    TmpStack^.prv := ColorStack;
    ColorStack := TmpStack;
    ColorStack^.forec := SmartScreen.ForeGround;
    ColorStack^.backc := SmartScreen.BackGround;
  END PushColors;

  PROCEDURE PopColors();
  (* Pops fore and back ground from color stack *)
  VAR
    TmpStack: CStackP;
  BEGIN
    IF ColorStack = NIL THEN
      ErrorNames.WarningName( "ScreenStack");
    END;
    SmartScreen.TextColor( ColorStack^.forec, ColorStack^.backc);
    TmpStack := ColorStack;
    ColorStack := ColorStack^.prv;
    VStorage.DosDealloc( TmpStack, SYSTEM.TSIZE(CStack) );
  END PopColors;


  PROCEDURE ScrollWindow(col1, row1, col2, row2, lines : INTEGER);
    (* streamlined (no Mirror) jdm November 21, 1992  *)
    VAR
      rgstr : LowLevel.regpack;
      vertdist : INTEGER;
    BEGIN
      col1 := Numbers.Min( col1, SmartScreen.MaxCol );
      col2 := Numbers.Min( col2, SmartScreen.MaxCol );
      row1 := Numbers.Min( row1, SmartScreen.MaxRow );
      row2 := Numbers.Min( row2, SmartScreen.MaxRow );
      vertdist := (row2 - row1) + 1;
      IF lines > 0 THEN
        lines := Numbers.Min( vertdist, lines );
      ELSE
        lines := - INTEGER(Numbers.Min( vertdist, ABS(lines) ));
      END;
      IF (lines = 0) OR (ABS(lines) = vertdist) THEN
        (* clear the entire window *)
        SmartScreen.ClearPart( col1, row1, col2, row2);
      ELSE
        (* call BIOS scroll function *)
        WITH rgstr DO
          IF lines<0 THEN
            a.h := 7C;                 (*scroll active page down function*)
          ELSE
            a.h := 6C;                 (*scroll up*)
          END;
          a.l := CHR(ABS(lines));      (*no. of lines to scroll*)
          c.h := CHR(row1-1);
          c.l := CHR(col1-1);
          d.h := CHR(row2-1);
          d.l := CHR(col2-1);
          b.h := CHR( ORD(SmartScreen.BackGround) * 16 +
                      ORD(SmartScreen.ForeGround)
                    );
        END;
        LowLevel.VideoInterrupt( rgstr);
      END;
    END ScrollWindow;


  PROCEDURE ScreenSave(col1, row1, col2, row2 : CARDINAL);
      (* rewritten, jdm November 21, 1992, no Mirror. *)
    VAR
      MemMax, widmem, DblMaxCol : CARDINAL;
      ScrnPtr, MemPtr: LowLevel.Address8086;
      savedScreen : SavedScreenType;
    BEGIN
      INC(saveLevel);
      IF saveLevel > 2 THEN
        RETURN;
      END;
      savedScreen.width := Numbers.Between(1,col2-col1+1,SmartScreen.MaxCol);
      savedScreen.size := savedScreen.width * 2 *
                          Numbers.Between(1,row2-row1+1,SmartScreen.MaxRow);
        (*It's *2 to make room for attribute bytes.*)

      (* Can't use small save buffer in both of two nested saves!: *)
      savedScreen.smallSave := (savedScreen.size <= MaxSmallSaveSize) AND
                             ( (saveLevel=1) OR (NOT SavedScreen1.smallSave));
      IF savedScreen.smallSave THEN
        MemPtr.a := SYSTEM.ADR( smallSaveBuf);
      ELSIF VStorage.AllocMem( savedScreen.handle, savedScreen.size ) THEN
        MemPtr.a := VStorage.LockMem( savedScreen.handle );
      ELSE
        ErrorNames.WarningName('Mem');
        HALT;
      END;

      ScrnPtr.seg := SmartScreen.VidPtr.seg;
      ScrnPtr.off := 2 * (col1 - 1 + (row1 - 1) * SmartScreen.MaxCol);

      IF (col1=1) AND (savedScreen.width = SmartScreen.MaxCol) THEN
        SmartScreen.MoveDMA( ScrnPtr.a, MemPtr.a, savedScreen.size);
      ELSE
        DblMaxCol := 2 * SmartScreen.MaxCol;
        widmem := 2 * savedScreen.width;
        MemMax := MemPtr.off + savedScreen.size;
        LOOP
          SmartScreen.MoveDMA( ScrnPtr.a, MemPtr.a, widmem);
          IF MemPtr.off < MemMax  THEN
            INC( MemPtr.off, widmem);
            INC( ScrnPtr.off, DblMaxCol);
          ELSE
            EXIT;
          END;
        END; (* loop  *)
      END; (* if *)
      IF NOT savedScreen.smallSave THEN
        VStorage.UnLockMem( savedScreen.handle );
      END;
      savedScreen.col1 := col1;
      savedScreen.row1 := row1;
      IF saveLevel = 1 THEN
        SavedScreen1 := savedScreen;
      ELSE
        SavedScreen2 := savedScreen;
      END;
    END ScreenSave;


  PROCEDURE ScreenRestore();
      (* rewritten, jdm November 21, 1992, no Mirror. *)
    VAR
      MemMax, widmem, DblMaxCol : CARDINAL;
      ScrnPtr, MemPtr: LowLevel.Address8086;
      savedScreen : SavedScreenType;
    BEGIN
      DEC(saveLevel);
      CASE saveLevel OF
          0 : savedScreen := SavedScreen1;
        | 1 : savedScreen := SavedScreen2;
        ELSE  RETURN;
      END;

      IF savedScreen.smallSave THEN
        MemPtr.a := SYSTEM.ADR( smallSaveBuf);
      ELSE
        MemPtr.a := VStorage.LockMem( savedScreen.handle );
      END;
      ScrnPtr.seg := SmartScreen.VidPtr.seg;
      ScrnPtr.off := 2 *
        (savedScreen.col1 - 1 + (savedScreen.row1 - 1) * SmartScreen.MaxCol);
      IF (savedScreen.col1=1) AND (savedScreen.width = SmartScreen.MaxCol) THEN
        SmartScreen.MoveDMA( MemPtr.a, ScrnPtr.a, 2 * savedScreen.size);
      ELSE
        DblMaxCol := 2 * SmartScreen.MaxCol;
        widmem := 2 * savedScreen.width;
        MemMax := MemPtr.off + savedScreen.size;
        LOOP
          SmartScreen.MoveDMA( MemPtr.a, ScrnPtr.a, widmem);
          IF MemPtr.off < MemMax  THEN
            INC( MemPtr.off, widmem);
            INC( ScrnPtr.off, DblMaxCol);
          ELSE
            EXIT;
          END; (* if MemPtr.off *)
        END; (* loop  *)
      END;

      IF NOT savedScreen.smallSave THEN
        VStorage.UnLockMem( savedScreen.handle );
        VStorage.DeallocMem( savedScreen.handle, savedScreen.size );
      END;
    END ScreenRestore;


  PROCEDURE DrawLine( col1, row1, col2, row2: CARDINAL; TheChar:
      CHAR );
    VAR
      row : CARDINAL;
      linestr : ARRAY [0..80] OF CHAR;
    BEGIN
      IF col1 < col2 THEN
        (*We're drawing a horizontal line.*)
        LowLevel.Fill( SYSTEM.ADR(linestr), 1+HIGH(linestr), TheChar);
        StrEdit.SetLength( linestr, col2 - col1 +1);
        SmartScreen.WriteAt( col1, row1, linestr);
      ELSE
        (*We're drawing a vertical line.*)
        FOR row := row1 TO row2 DO
          SmartScreen.WriteAt( col1, row, TheChar );
        END;
      END;
    END DrawLine;


  PROCEDURE DrawThisBox( BoxChars: VWindows.BoxStr; col1,
      row1, col2, row2 : CARDINAL);
    VAR
      row, lngth : CARDINAL;
      UpperBound, LowerBound: CARDINAL;
      linestr : ARRAY [0..127] OF CHAR;
    BEGIN
      LowLevel.Fill(SYSTEM.ADR(linestr), 1+HIGH(linestr), BoxChars[1] );
      linestr[0] := BoxChars[0];
      lngth := col2-col1+1;
      IF (lngth = 0) OR (lngth > 128) THEN
        RETURN;
      END;
      StrEdit.SetLength( linestr, lngth );
      linestr[lngth-1] := BoxChars[2];
      SmartScreen.AdrWriteAt(col1, row1, SYSTEM.ADR(linestr), lngth);
      LowerBound := row1 + 1;
      UpperBound := row2 - 1;
      FOR row := LowerBound TO UpperBound DO
        SmartScreen.AdrWriteAt(col1, row, SYSTEM.ADR(BoxChars[3]), 1);
        SmartScreen.AdrWriteAt(col2, row, SYSTEM.ADR(BoxChars[4]), 1);
      END;
      LowLevel.Fill(SYSTEM.ADR(linestr), 1+HIGH(linestr), BoxChars[6] );
      linestr[0] := BoxChars[5];
      linestr[lngth-1] := BoxChars[7];
      SmartScreen.AdrWriteAt(col1, row2, SYSTEM.ADR(linestr), lngth);
    END DrawThisBox;


PROCEDURE ErrorBox( TheMessage: ARRAY OF CHAR ): BOOLEAN;
  BEGIN
    PassError.FatalError1( TheMessage);
    RETURN FALSE;
  END ErrorBox;

PROCEDURE RestoreCursor();
  (*We add this procedure to ErrorManager's TermProcList below.*)
  BEGIN
    SmartScreen.SetCursorHeight( StartingCursorHt );
  END RestoreCursor;

BEGIN (* WindowPrims *)
  ErrorManager.AbortConfirmed := ErrorBox;
    (*This makes ErrorManager display its messages in a window
      so as not to disturb the rest of the screen.*)
  StartingCursorHt := GetCursorHeight();
  ErrorManager.AddTermProc( RestoreCursor );
    (*This prevents us from losing the cursor if we terminate
      abnormally.*)
  ColorStack := NIL;
(*  CoordStackTop := NIL;*)
  HtStackTop := NIL;
  saveLevel := 0;
END WindowPrims.
(* CRC = 25999;108 07 31 22 05 38 *)
