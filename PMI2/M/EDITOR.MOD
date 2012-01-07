IMPLEMENTATION MODULE Editor;
(*
 * May 6, 1992 JDM. Make delete buffer function as a sticky clipboard.
      Alt-C to append (copy) line to clipboard
      Alt-E to erase clipboard.
   And change Alt-D to always append to clipboard.
   Add beeps when clipboard protocol is violated.
   Ensure that leaning on Alt-D at EOF won't erase the whole file.

   December 14, 1992 jdm - plug leak: add term proc to dispose DeleteBuffer.
     Don't force optimization off; I think that Logitech's longints are fixed.
  December 6-7, 1994 - support Ctrl-Backspace, delete word left.
    Erase proc Reformat, and the F7 keystrokes that invoke it.
    Erase F8 keystroke (toggle unused Testing switch).
    Erase F4 keystroke for NextWord.
    Remove unnecessary code (e.g. L0, L1, L2, AddrAdd, etc)
    Also eliminated everything relating to DoCounting (gave char position
    statistics on screen, WriteFooter, etc.). Therefore was able to
    remove most params to AddCLCount, which reduces it, for most calls,
    to just moving the cursor; we move this function to new proc MoveCursor,
    and eliminate some unneeded calls to it. (There are still probably some
    unnecessary calls remaining.)
  December 10-13, 1994 - Delete guts of ScrnEdit. Comment out Get/SetGlobals,
    and GlobalEdRec (used in ScrnEdit only). Simplify cursor placement:
    just draw it once per keystroke instead of moving it during an op.
    Don't exit editor when user attempts to scroll out of edit record.
    User UserOps.InsertMode instead of Rec.overwriting.
    Remove all references to FrameRec.
    Modify InsertDeleteBuffer to use scrolling instead of always redrawing.
    Rewrite ScrollRegion to be simpler and not buggy.
    Strip code from MoveVerticallyTo which just kept track of cursor
    byte location within file, and simplify the proc to use smarter
    ScrollRegion. Simplify MoveAcrossTo and DeleteAChar and DeleteALine.
    Remove all Box-related code.
    Add a pointer in the left margin if there is room.
    Eliminate proc ScrnEdit.
    Frame and window identifiers are no longer in EditorControlRec.
    VWindows.CurrentWindow no longer exists.
  December 14, 1994 - remove all references to text attributes.
  December 14, 1994 - ClearColumnCursors on entrance.
  December 15, 1994 - support Rec.DisplayAndReturn.
  December 18, 1994 - support Rec.Entry/ExitPointerColor.
    Change name "ColumnCursor" to "RowPointer".
  January 27, 1995 - add TextCol1 (had bug, i.e. that columns scrolled
    was not kept track of between calls, with related problems).
  February 25, 1995 - set VEditor.TheEditor to DefaultEditor, so clients
    don't have to do it.
  May 12, 1996 - Have Tab operate normally (insert spaces).
    For ^X ^C ^V, pop up box explaining clipboard.
    Remove F5, F6, Testing modes.

 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)

IMPORT RTSMain;

IMPORT ByteFiddler;
IMPORT GenLists;
IMPORT KbdInput;
IMPORT Key;
IMPORT ListUtils;
IMPORT LowLevel;
IMPORT MsColors;
IMPORT Numbers;
IMPORT PosUtils;
IMPORT ScrnTypes;
IMPORT Speaker;
IMPORT SYSTEM;
IMPORT UserOps;
IMPORT VEditor;
IMPORT VWindows;

IMPORT PassError;

  CONST
    CtrlBackspace = 127;     (* JDM 12/6/94. *)
    MaxCard = MAX(CARDINAL);
    CtrlC = 3;
    CtrlV = 22;
    CtrlX = 24;

  TYPE
    CharPtr = POINTER TO CHAR;

  VAR
    DumType: CARDINAL;
    blank : ARRAY [0..0] OF CHAR;
    DeleteBuffer : GenLists.GenList;

  PROCEDURE Beep;            (* JDM *)
  BEGIN (* procedure Beep *)
    Speaker.Noise( Speaker.Warble, Speaker.Normal, Speaker.Short);
  END Beep; (* procedure *)


  PROCEDURE IntBetween( min, ii, max : INTEGER) : INTEGER;
  BEGIN
    IF ii <= min THEN
      RETURN min;
    ELSIF ii >= max THEN
      RETURN max;
    ELSE
      RETURN ii;
    END;
  END IntBetween;




  PROCEDURE PointsToBlank( addr : SYSTEM.ADDRESS) : BOOLEAN;
  BEGIN
    RETURN ByteFiddler.PeekChar(addr) = blank[0];
  END PointsToBlank;



  PROCEDURE DisposeDeleteBuffer;
    (* local termproc only. *)
  BEGIN (* procedure DisposeDeleteBuffer *)
    IF GenLists.Initialized( DeleteBuffer ) THEN
      GenLists.DisposeList( DeleteBuffer );
    END;
  END DisposeDeleteBuffer; (* procedure *)


  PROCEDURE EraseDeleteBuffer;       (* JDM, new from DeleteALine. *)
  BEGIN
    DisposeDeleteBuffer;
    GenLists.NewList( DeleteBuffer );
  END EraseDeleteBuffer;






  PROCEDURE DefaultEditor( VAR TheList : GenLists.GenList; 
                           VAR Rec     : VEditor.AnEdControlRec);
    VAR
      WindowHeight, ColsScrolled, MaxLength, TheRow, TLine, TheNdx : CARDINAL;
       (* TheRow = the actual row on the screen where the cursor is
          Row1 = first row on screen that is in the editor
          TheNdx = the column in the text, not on the screen,
           where we are.  Value starts at 0.  TheNdx + Col1 + ColsScrolled -1
           is the actual screen column
       *)
      dumint: INTEGER;


  PROCEDURE SetCursorHeight;
  BEGIN
    IF UserOps.InsertMode THEN
      VWindows.SetCursorHeight( 4 );
    ELSE
      VWindows.SetCursorHeight( 2 );
    END;
  END SetCursorHeight;



    PROCEDURE SetAttribOrColor( ForeColor, BackColor: MsColors.AColor);
      BEGIN
        VWindows.SetForeColor( ForeColor );
        VWindows.SetBackColor( BackColor );
      END SetAttribOrColor;


    PROCEDURE CheckMax(): BOOLEAN;
      BEGIN
        IF (Rec.MaxLines = 0) OR
           (GenLists.ListLength( TheList ) < Rec.MaxLines)
        THEN
          RETURN TRUE;
        ELSE
          Beep;
          RETURN FALSE;
        END;
      END CheckMax;


    PROCEDURE WriteStrings(TextLine, baserow, endrow : CARDINAL);
      VAR
        clrlngth, tmpsize, leng, tmprow : CARDINAL;
        tmpadr: SYSTEM.ADDRESS;
      BEGIN
        leng := GenLists.ListLength( TheList);
        tmprow := baserow - 1;
        WHILE (TextLine <= leng) AND (tmprow < endrow) DO
          INC( tmprow);
          GenLists.GetElmtAdr( TheList, TextLine, tmpadr, tmpsize, DumType);
          tmpsize := LowLevel.ScanEQ( tmpsize, 0C, tmpadr );
          IF tmpsize < ColsScrolled THEN
            clrlngth := MaxLength;
            tmpsize := 0;
              (*set tmpsize to 0 because none of the string will
                show.*)
          ELSE
            IF (tmpsize - ColsScrolled) > MaxLength THEN
              tmpsize := MaxLength;
              clrlngth := 0;
            ELSE
              tmpsize := Numbers.Min( tmpsize - ColsScrolled, MaxLength );
              clrlngth := MaxLength - tmpsize;
            END;
            IF tmpsize > 0 THEN
              VWindows.DrawStr( Rec.Col1, tmprow,
                                tmpadr + ColsScrolled, tmpsize );
            END;
          END;
          IF clrlngth > 0 THEN
            VWindows.ClearPart( Rec.Col1 + tmpsize, tmprow,
                                Rec.Col1 + tmpsize + clrlngth -1, tmprow);
          END;
          INC( TextLine);
        END; (* while *)
        IF (tmprow < endrow) AND (endrow = Rec.Row2) THEN
          VWindows.ClearPart( Rec.Col1, tmprow + 1, Rec.Col2, Rec.Row2);
        END;
      END WriteStrings;


      PROCEDURE WriteCurrentLine;
      BEGIN
        WriteStrings( TLine, TheRow, TheRow);
      END WriteCurrentLine;


      PROCEDURE WriteAllLines;
      BEGIN
        WriteStrings( TLine - (TheRow - Rec.Row1), Rec.Row1, Rec.Row2);
      END WriteAllLines;



    PROCEDURE TheLength(): CARDINAL;
      (* Returns length of current line *)
      BEGIN
        RETURN ListUtils.ElmtSize( TheList, TLine);
      END TheLength;


    PROCEDURE MoveAcrossTo(NewNdx : INTEGER);
      VAR
        newColsScrolled : CARDINAL;
    BEGIN
      IF NewNdx = INTEGER(TheNdx) THEN
        RETURN;
      END;
      TheNdx := NewNdx;
      newColsScrolled := IntBetween( INTEGER(TheNdx) - INTEGER(MaxLength ) + 1,
                                     ColsScrolled, TheNdx);
      IF newColsScrolled = ColsScrolled THEN
        RETURN;              (* no redrawing is needed. *)
      END;
      ColsScrolled := newColsScrolled;
      WriteAllLines;
    END MoveAcrossTo;


    PROCEDURE MoveToFarLeft;
    BEGIN
      MoveAcrossTo(0);
    END MoveToFarLeft;


    PROCEDURE MoveToFarRight;
    BEGIN
      MoveAcrossTo( TheLength());
    END MoveToFarRight;


    PROCEDURE MoveVerticallyTo( NewTLine: CARDINAL );
      VAR
        LstLngth : CARDINAL;
        dist   : INTEGER;
        NewRow : INTEGER;
      BEGIN
        LstLngth := GenLists.ListLength( TheList );
        IF NewTLine > LstLngth THEN
          NewTLine := LstLngth;
          (*We'll add a line if the line we're on is the last line
            and it isn't blank and there's room and not readonly.*)
          IF (TLine = LstLngth) AND
            (ListUtils.ElmtSize(TheList, TLine) > 0) AND
            CheckMax() AND NOT Rec.ReadOnly
          THEN
            Rec.ChangeMade := TRUE;
            GenLists.ListInsert( '', DumType, TheList, TLine + 1);
            INC( LstLngth );
            INC(NewTLine);
          END;
        ELSIF NewTLine < 1 THEN
          NewTLine := 1;
        END;
        IF TLine = NewTLine THEN
          RETURN;
        END;

        dist := INTEGER(NewTLine) - INTEGER(TLine);
        TLine := NewTLine;

        NewRow := INTEGER(TheRow) + dist;        (* may be off screen *)
        TheRow := IntBetween( Rec.Row1, NewRow, Rec.Row2);
        IF INTEGER(TheRow) # NewRow THEN
          ScrollRegion(  Rec.Row1, Rec.Row2, dist );
        END;
      END MoveVerticallyTo;


      PROCEDURE MoveVerticallyBy( diff : INTEGER);
      BEGIN
        MoveVerticallyTo( INTEGER(TLine) + diff);
      END MoveVerticallyBy;


      PROCEDURE MoveDownOneLine;
      BEGIN
        MoveVerticallyBy( 1);
      END MoveDownOneLine;


      PROCEDURE MoveUpOneLine;
      BEGIN
        MoveVerticallyBy( -1);
      END MoveUpOneLine;



    PROCEDURE PageUp();
      BEGIN
        IF (TheRow > Rec.Row1) OR (TLine = 1) THEN
          MoveVerticallyBy( - INTEGER(TheRow - Rec.Row1) );
        ELSIF WindowHeight >= TLine THEN
          MoveVerticallyTo( 1 );
        ELSE
          MoveVerticallyBy( - INTEGER(WindowHeight) );
        END;
      END PageUp;

    PROCEDURE PageDown();
      BEGIN
        IF (TheRow < Rec.Row2) OR (TLine = GenLists.ListLength(TheList)) THEN
          MoveVerticallyBy( Rec.Row2 - TheRow);
        ELSE
          MoveVerticallyBy( WindowHeight );
        END;
      END PageDown;


    PROCEDURE DeleteAChar( spacesback : CARDINAL);
      VAR
        tmpadr: SYSTEM.ADDRESS;
        null: CHAR;
        tmpsize, NewNdx: CARDINAL;
      BEGIN
        null := 0C;
        IF TheNdx > TheLength() THEN
          MoveToFarRight;
        END;
        NewNdx := TheNdx - spacesback;
        MoveAcrossTo( NewNdx );
          (*This changes the value of TheNdx.  We have to do it
            before the ShiftArrayLeft because MoveAcrossTo won't
            update our character position if it thinks we're
            moving around in the void beyond the end of the line.*)
        GenLists.GetElmtAdr( TheList, TLine, tmpadr, tmpsize, DumType);
        LowLevel.ShiftArrayLeft( tmpadr + NewNdx, tmpsize - NewNdx, 1 );
          (*Now we have to make sure we've truncated the line, because
            the ShiftArrayLeft will only do so if it moves a trailing
            null with the rest of the string.*)
        IF tmpsize > 0 THEN
          ListUtils.OverwriteElmt( TheList, TLine, SYSTEM.ADR(null), 1,
              tmpsize - 1 );
        END;
        WriteCurrentLine;
      END DeleteAChar;


    PROCEDURE DeleteWordLeft;
      (* Modelled after DeleteAChar. We always delete the char to the
        left of the cursor. Then we keep deleting to left until we get
        to a character whose class (alphanumeric or non-alphanumeric)
        is different than the class of the first deleted char. We stop,
        and do not delete that char.
      *)
      VAR
        tmpadr: SYSTEM.ADDRESS;
        tmpsize, NewNdx: CARDINAL;
        alphaNum : BOOLEAN;
        delCount : CARDINAL;

      PROCEDURE AlphaNumericAtNextNdx() : BOOLEAN;
        VAR
          c : CHAR;
      BEGIN
        c := ByteFiddler.PeekChar(tmpadr + NewNdx-1);
        RETURN PosUtils.IsAlphaChar(c) OR PosUtils.IsNumericChar(c);
      END AlphaNumericAtNextNdx;

    BEGIN
      tmpsize := TheLength();
      IF TheNdx > tmpsize THEN
        MoveAcrossTo( tmpsize);
      END;
      IF TheNdx = 0 THEN
        RETURN;
      END;
      Rec.ChangeMade := TRUE;
      GenLists.GetElmtAdr( TheList, TLine, tmpadr, tmpsize, DumType);
      NewNdx := TheNdx;
      alphaNum := AlphaNumericAtNextNdx();
      REPEAT
        DEC(NewNdx); (* points to the first char to be deleted (so far). *)
      UNTIL (NewNdx = 0) OR (AlphaNumericAtNextNdx() # alphaNum);
      delCount := TheNdx - NewNdx;

      MoveAcrossTo( NewNdx );
        (*This changes the value of TheNdx.  We have to do it
          before the ShiftArrayLeft because MoveAcrossTo won't
          update our character position if it thinks we're
          moving around in the void beyond the end of the line.*)
      LowLevel.ShiftArrayLeft( tmpadr +NewNdx, tmpsize-NewNdx, delCount);
        (*Now we have to make sure we've truncated the line, because
          the ShiftArrayLeft will only do so if it moves a trailing
          null with the rest of the string. The following places a null
          after end of the string (i.e. normally after the existing null,
          but after the last char if there was no existing null).
        *)
      ByteFiddler.PokeChar( 0C, tmpadr + tmpsize-delCount);
      WriteCurrentLine;
    END DeleteWordLeft;


    PROCEDURE ReplaceWith(TheChr : CHAR);
      VAR
        BeyondEnd : BOOLEAN;
      BEGIN
        (* First we'll put the character into the list.  Then we'll worry
           about whether we have to wrap or scroll to display it. *)
        BeyondEnd := (TheNdx >= ListUtils.ElmtSize(TheList, TLine));
        IF BeyondEnd THEN
          WHILE (TheNdx > ListUtils.ElmtSize(TheList, TLine)) DO
            ListUtils.InsertIntoElmt( TheList, TLine, SYSTEM.ADR(blank),
                                       1, MaxCard );
              (*pad with blanks out to TheNdx, if necessary*)
          END;
          ListUtils.InsertIntoElmt( TheList, TLine, SYSTEM.ADR(TheChr), 1,
                                    MaxCard );
            (*append TheChr to the string at position TLine*)
        ELSE
          IF UserOps.InsertMode THEN
            ListUtils.InsertIntoElmt( TheList, TLine, SYSTEM.ADR(TheChr), 1,
                                     TheNdx );
          ELSE
            
            ListUtils.OverwriteElmt( TheList, TLine, SYSTEM.ADR(TheChr), 1,
                                     TheNdx );
          END;
        END;

        MoveAcrossTo( TheNdx + 1 );
        WriteCurrentLine;
      END ReplaceWith;


    PROCEDURE ScrollRegion( row1, row2 : CARDINAL; dist: INTEGER );
      (* Also uses TLine and TheRow 
        Rewritten JDM 12/94 to simplify and fix bugs.
      *)
      VAR
        clearSize, firstClearRow, lastClearRow, firstClearLine : CARDINAL;
      BEGIN
        IF (dist = 0) OR (row1 > row2) THEN
          RETURN;
        END;
        clearSize := Numbers.Min( row2 - row1 + 1, ABS(dist));
        IF dist > 0 THEN
          (* scrolling up *)
          lastClearRow  := row2;
          firstClearRow := lastClearRow + 1 - clearSize;
        ELSE
          firstClearRow := row1;
          lastClearRow  := firstClearRow + clearSize - 1;
        END;
        firstClearLine := TLine + firstClearRow - TheRow;

        IF NOT VWindows.ScrollVertically( Rec.Col1, row1, Rec.Col2, row2, dist)
        THEN
          HALT;
        END;
        WriteStrings( firstClearLine, firstClearRow, lastClearRow);
      END ScrollRegion;


    PROCEDURE InsertDeleteBuffer;
      VAR
        BufLngth : CARDINAL;
        tmpl     : LONGINT;
        TheOldRow, TheNewRow : CARDINAL;
        distanceDown, distanceUp : INTEGER;
      BEGIN
        BufLngth := GenLists.ListLength( DeleteBuffer );
        IF BufLngth = 0 THEN
          RETURN;
        END;
        ListUtils.InsertElmtsOf( DeleteBuffer, 1, BufLngth, TheList, TLine );
        tmpl := ListUtils.CharCount( DeleteBuffer, 1, MaxCard );
        INC(TLine, BufLngth);

        (* JDM 12/94: use scrolling instead of redrawing entire screen.
          We figure where the current row would end up if the screen were
          vary long (TheNewRow). If this would actually take us off screen,
          then we adjust TheRow to bring us back on screen. The difference
          is distanceUp, which tells us how far the top of the screen would
          have to be scrolled to keep the current line on screen.
          We also calculate distanceDown, which tells us how far the current
          line has to be scrolled to bring it to its new position.
        *)
        TheOldRow := TheRow;
        TheNewRow := TheRow + BufLngth;
        TheRow := Numbers.Min( Rec.Row2, TheNewRow);
        distanceDown := TheRow - TheOldRow;
        distanceUp   := TheNewRow - TheRow;
        IF distanceUp > 0 THEN
          ScrollRegion( Rec.Row1, TheOldRow-1, distanceUp);
        END;
        ScrollRegion( TheOldRow, Rec.Row2, -distanceDown);
      END InsertDeleteBuffer;


    PROCEDURE DeleteALine( isDelete : BOOLEAN);
      (* JDM this proc changed:
            1) to allow copy line (when isDelete false),
            2) not to clear del buffer
      *)
        VAR
          numLines : CARDINAL;
      BEGIN
        MoveToFarLeft;
        numLines := GenLists.ListLength( TheList);
        (* Take no action on an empty last line *)
        IF (TLine = numLines) AND (TheLength()=0) THEN
          RETURN
        END;

        ListUtils.InsertElmtsOf( TheList, TLine, 1, DeleteBuffer, MaxCard );
        IF isDelete THEN
          IF TLine = numLines THEN
            GenLists.ListReplace( '', GenLists.StrCode, TheList, TLine);
          ELSE
            GenLists.ListDelete( TheList, TLine, 1);
          END;
          ScrollRegion( TheRow, Rec.Row2, 1)
        END; (* if isDelete *)
      END DeleteALine;

    PROCEDURE JoinLines();
      (* joins this line to the previous one
         (caused by a BSP in the first column or a del at the end) *)
      VAR
        firstleng : INTEGER;
        tmpsize: CARDINAL;
        tmpadr: SYSTEM.ADDRESS;
        OnBlankLine : BOOLEAN;
      BEGIN
        IF TLine = 1 THEN
          (* if this isn't the first line *)
          RETURN;
        END;
        OnBlankLine := TheLength() = 0;
        MoveToFarLeft;
        GenLists.GetElmtAdr( TheList, TLine - 1, tmpadr, tmpsize, DumType);
        firstleng := ListUtils.ElmtSize( TheList, TLine - 1 );
        IF (firstleng # 0) AND NOT PointsToBlank(tmpadr+CARDINAL(firstleng)-1)
        THEN
            (* if need a space at end of prior line to separate *)
          ListUtils.InsertIntoElmt( TheList, TLine - 1, SYSTEM.ADR(blank), 1,
                                    MaxCard );
            (*append a blank to end of previous line*)
        END;
        MoveUpOneLine;       (*This changes TLine and TheRow.*)
        MoveToFarRight;
        IF NOT OnBlankLine THEN
          GenLists.GetElmtAdr( TheList, TLine + 1, tmpadr, tmpsize, DumType );
          ListUtils.InsertIntoElmt( TheList, TLine, tmpadr, tmpsize, MaxCard );
        END;
        GenLists.ListDelete( TheList, TLine + 1, 1);
        WriteCurrentLine;
        ScrollRegion( TheRow + 1, Rec.Row2, 1 );
      END JoinLines;


    PROCEDURE NewLine();
      VAR
        prvadr: SYSTEM.ADDRESS;
        OldNdx, prvsize : CARDINAL;
        pc : CharPtr;
      BEGIN
        IF NOT CheckMax() THEN
          RETURN;
        END;
        OldNdx := TheNdx;
        MoveToFarLeft;
        GenLists.GetElmtAdr( TheList, TLine, prvadr, prvsize, DumType);
        prvsize := ListUtils.ElmtSize( TheList, TLine );
          (*Reduces prvsize to number of bytes before the 0C.*)
        GenLists.ListInsert( '', GenLists.StrCode, TheList, TLine+1 );
        IF OldNdx < prvsize THEN
          ListUtils.InsertIntoElmt( TheList, TLine+1, prvadr + OldNdx,
                                    prvsize - OldNdx, 0 );
          pc := CharPtr( prvadr + OldNdx );      (**** COERCION *)
          pc^ := 0C;
        END;
        WriteCurrentLine;
        MoveDownOneLine;     (* changes TLine and TheRow *)
        ScrollRegion( TheRow, Rec.Row2, -1 );
      END NewLine;


    PROCEDURE NextWord();
      VAR
        tmpcol, leng : INTEGER;
        tmpsize: CARDINAL;
        txtadr, tmpadr: SYSTEM.ADDRESS;
      BEGIN
        leng := ListUtils.ElmtSize( TheList, TLine );
        IF TheNdx + 1 >= CARDINAL(leng) THEN
          MoveDownOneLine;     (* changes TLine and TheRow *)
          GenLists.GetElmtAdr( TheList, TLine, txtadr, tmpsize, DumType);
          MoveToFarLeft;
          IF NOT PointsToBlank( txtadr) THEN
            RETURN;
          END;
        END;
        GenLists.GetElmtAdr( TheList, TLine, txtadr, tmpsize, DumType);
        tmpcol := TheNdx;
        LOOP
          tmpadr := txtadr + CARDINAL(tmpcol);
          IF tmpcol + 1 < leng THEN
            IF PointsToBlank( tmpadr) THEN
              INC(tmpadr);
              dumint := LowLevel.ScanNE(leng - tmpcol - 1, blank, tmpadr);
              MoveAcrossTo(tmpcol + 1 + dumint);
              RETURN;
            ELSE
              INC(tmpcol);
            END;
          ELSE
            MoveAcrossTo(leng);
            RETURN;
          END;
        END;
      END NextWord;

    PROCEDURE LastWord();
      VAR
        tmpcol : INTEGER;
        tmpsize: CARDINAL;
        txtadr, tmpadr: SYSTEM.ADDRESS;
      BEGIN
        tmpcol := TheNdx;
        GenLists.GetElmtAdr( TheList, TLine, txtadr, tmpsize, DumType);
        LOOP
          IF tmpcol > 0 THEN
            tmpadr := txtadr + CARDINAL(tmpcol - 1);
            IF NOT PointsToBlank( tmpadr) THEN
              dumint := LowLevel.ScanEQ(-tmpcol, blank, tmpadr);
                (* last is + since scan returns neg.*)
              MoveAcrossTo( tmpcol + dumint);
              EXIT;
            ELSE
              DEC( tmpcol);
            END;
          ELSE
            IF TLine > 1 THEN
              MoveUpOneLine;     (* changes TLine and TheRow *)
              MoveToFarRight;
            END;
            EXIT;
          END;
        END;
      END LastWord;


    PROCEDURE ClearRowPointers;
    BEGIN
      IF Rec.Col1 > 1 THEN
        VWindows.ClearPart( Rec.Col1-1, Rec.Row1, Rec.Col1-1, Rec.Row2);
      END;
    END ClearRowPointers;


    PROCEDURE DrawRowPointer( color : MsColors.AColor);
      VAR
        ch : CHAR;
    BEGIN
      ch := "";
      IF Rec.Col1 > 1 THEN
        VWindows.SetForeColor( color);
        VWindows.DrawStr( Rec.Col1-1, TheRow, SYSTEM.ADR(ch), 1);
        VWindows.SetForeColor( Rec.EntryForeColor );
      END;
    END DrawRowPointer;


    PROCEDURE KeyResponse();
      VAR
        frameRec : ScrnTypes.DisplayFrame;
        nextFrame: ScrnTypes.AFrameName;

      BEGIN
        frameRec := NIL;
        LOOP
          DrawRowPointer( Rec.EntryPointerColor);
          VWindows.GotoXY( Rec.Col1 + TheNdx - ColsScrolled, TheRow);
          Rec.EdLastKey := KbdInput.KeyHit( KbdInput.AnyKeyNum );
          UserOps.TheKeyHandler( frameRec, Rec.EdLastKey, nextFrame );
          IF NOT PosUtils.IsBlank( nextFrame) THEN
            EXIT;
          END;
          ClearRowPointers;
          CASE Rec.EdLastKey OF
            Key.Up   : MoveUpOneLine;
          | Key.Down : MoveDownOneLine;
          | Key.CtrlRight    : NextWord;
          | Key.CtrlLeft : LastWord;
          | Key.PgUp : PageUp;
          | Key.PgDn : PageDown;
          | Key.Home : MoveToFarLeft;
          | Key.End  : MoveToFarRight;

          | Key.Left: 
              IF TheNdx>0 THEN
                MoveAcrossTo(TheNdx - 1);
              ELSIF TLine > 1 THEN
                MoveUpOneLine;
                MoveToFarRight;
              END;
          | Key.Right: 
              IF TheNdx < TheLength() THEN
                MoveAcrossTo( TheNdx + 1);
              ELSIF (TLine # GenLists.ListLength( TheList)) THEN
                MoveDownOneLine;
                MoveToFarLeft;
              END;

          | Key.CtrlPgUp:
              (* go to top of file *)
              MoveVerticallyTo( 1 );
              MoveToFarLeft;
          | Key.CtrlPgDn: 
              (* go to end of file *)
              MoveVerticallyTo( GenLists.ListLength(TheList) );
              MoveToFarRight;

          | Key.Ins :
              IF NOT Rec.ReadOnly THEN
                UserOps.InsertMode := NOT UserOps.InsertMode;
                SetCursorHeight;
              END;

          | Key.Del :
              IF NOT Rec.ReadOnly THEN
                Rec.ChangeMade := TRUE;
                IF TheNdx < TheLength() THEN
                  DeleteAChar(0);
                ELSE
                  MoveDownOneLine;
                  MoveToFarLeft;
                  JoinLines();
                END;
              END;

          | Key.BackSpace :
              IF NOT Rec.ReadOnly THEN
                Rec.ChangeMade := TRUE;
                IF TheNdx>0 THEN
                  DeleteAChar(1);
                ELSE
                  JoinLines();
                END;
              END;

          | CtrlBackspace :
              IF NOT Rec.ReadOnly THEN
                DeleteWordLeft;
              END;

          | Key.AltC :  (* JDM - copy a line *)
              DeleteALine(FALSE);
              MoveDownOneLine;

          | Key.AltE :  (* JDM *)
              EraseDeleteBuffer;

          | Key.AltD :
              IF Rec.ReadOnly THEN
                Beep;          (* JDM *)
              ELSE
                Rec.ChangeMade := TRUE;
                DeleteALine(TRUE);
              END;

          | Key.AltI, Key.AltU :
              IF Rec.ReadOnly THEN
                Beep;          (* JDM *)
              ELSE
                Rec.ChangeMade := TRUE;
                InsertDeleteBuffer();
              END;
          | CtrlC, CtrlV, CtrlX :
              PassError.MessageBox2(
"Editor has special clipboard. Alt-C/Alt-D Copies/Deletes line to end of clipboard ",
"(cumulative). Alt-I Inserts clipboard into text. Alt-E Erases clipboard");
              SetAttribOrColor( Rec.EntryForeColor, Rec.EntryBackColor);
              WriteAllLines;
          | Key.Tab : 
            IF NOT Rec.ReadOnly THEN
              Rec.ChangeMade := TRUE;
              REPEAT
                ReplaceWith(" ");
              UNTIL TheNdx MOD 4 = 0
            END;
          | Key.Return :
            IF NOT Rec.ReadOnly THEN
              Rec.ChangeMade := TRUE;
              NewLine();
            END;
          ELSE
            IF (NOT Rec.ReadOnly) AND (Rec.EdLastKey # 0)
                AND (Rec.EdLastKey < KbdInput.Extended) 
            THEN
              Rec.ChangeMade := TRUE;
              ReplaceWith( CHR(Rec.EdLastKey) );
            END;
          END;
        END;
      END KeyResponse;


    BEGIN  (*DefaultEditor*)
      Rec.ChangeMade := FALSE;
      ColsScrolled := Rec.TextCol1 - 1;
      WindowHeight := Rec.Row2 - Rec.Row1 + 1;
      Rec.TextRow1 := Numbers.Between(1, Rec.TextRow1,
                                      GenLists.ListLength(TheList));
      Rec.CursorCol := Numbers.Between(1, Rec.CursorCol,
                                       (Rec.Col2 - Rec.Col1) + 1 );
      Rec.CursorRow := Numbers.Between(1, Rec.CursorRow,
                                       WindowHeight );
      Rec.CursorRow := Numbers.Between(1, Rec.CursorRow,
          GenLists.ListLength(TheList) + 1 - Rec.TextRow1 );
      (*We correct Rec.CursorRow again to prevent it from falling
        below the bottom of TheList.  Added 16 Nov 86.*)
      SetAttribOrColor( Rec.EntryForeColor, Rec.EntryBackColor);
      MaxLength := (Rec.Col2 - Rec.Col1) + 1;
      TheRow := Rec.CursorRow + Rec.Row1 - 1;
      TheNdx := ColsScrolled + Rec.CursorCol - 1;
      IF GenLists.ListLength( TheList) # 0 THEN
        TLine := Rec.TextRow1 + Rec.CursorRow - 1;
        ClearRowPointers;
        IF Rec.RedrawOnEntry THEN
          WriteAllLines;
        END;
      ELSE
        (* set counter to line one and clear window *)
        GenLists.ListInsert( '', GenLists.StrCode, TheList, 1);
        TLine := 1;
        VWindows.ClearPart( Rec.Col1, Rec.Row1, Rec.Col2, Rec.Row2);
      END;
      SetCursorHeight;
      IF NOT Rec.DisplayAndReturn THEN
        KeyResponse();
      END;
      DrawRowPointer( Rec.ExitPointerColor);
      Rec.CursorRow := (TheRow + 1) - Rec.Row1;
      Rec.CursorCol := 1 + TheNdx - ColsScrolled;
      Rec.TextRow1 := TLine + 1 - Rec.CursorRow;
      Rec.TextCol1 := ColsScrolled + 1;
      SetAttribOrColor( Rec.ExitForeColor, Rec.ExitBackColor);
      IF (Rec.EntryForeColor # Rec.ExitForeColor) OR
         (Rec.EntryBackColor # Rec.ExitBackColor)
      THEN
        WriteAllLines;
        (* Rewrite the current screen *)
      END;
    END DefaultEditor;


BEGIN
  VEditor.TheEditor := DefaultEditor;
  blank[0] := ' ';
  GenLists.NilList( DeleteBuffer );
  EraseDeleteBuffer;
  RTSMain.InstallTermProc( DisposeDeleteBuffer);
END Editor.
(* CRC = 53210; 96 05 12 22 58 00 *)
