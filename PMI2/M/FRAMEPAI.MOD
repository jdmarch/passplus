IMPLEMENTATION MODULE FramePainter;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  December 2, 1992 - jdm - two changes in proc RedrawArea (marked):
    - fix display bug; at times ImagePtr was used to write screen at times
      when it is no longer valid. Resulted in occasional garbage on screen.
    - simplify some code at end of proc.

    December 13, 1994 - eliminate VWindows.AWindowHandle, and Editor fields.
    December 14, 1994 - remove text attribute reference in RedrawArea.
    January 16, 1995 - fix old PMI bug in RedrawFields: missing parentheses
      meant that for certain video modes, menu choice chars would not be
      shown. Also eliminate proc VideoMode; no longer needed (we assume color).
 *)


IMPORT FrameManager;
IMPORT GenLists;
IMPORT Key;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT MsColors;
IMPORT Numbers;
IMPORT PosUtils;
IMPORT Rectangles;
IMPORT ScrnTypes;
IMPORT ScrnUtl1;
IMPORT StrEdit;
IMPORT SYSTEM;
IMPORT VWindows;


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
        VWindows.DrawStr( col1, row1, SYSTEM.ADR(linestr), col2 - col1 + 1 );
      ELSE
        (*We're drawing a vertical line.*)
        FOR row := row1 TO row2 DO
          VWindows.DrawStr( col1, row, SYSTEM.ADR(TheChar), 1 );
        END;
      END;
    END DrawLine;


  PROCEDURE GetFrameCoords( TheFrame: ScrnTypes.DisplayFrame; VAR
      rect: Rectangles.ARectangle );
    BEGIN
      Rectangles.DefineRectangle( rect, TheFrame^.startcol +
          1, TheFrame^.startrow + 1, TheFrame^.endcol + 1,
          TheFrame^.endrow + 1 )
    END GetFrameCoords;



  PROCEDURE RedrawArea( TheFrame: ScrnTypes.DisplayFrame; col1,
      row1, col2, row2: CARDINAL );
    VAR
      inside: BOOLEAN;
      FrameRect, TheArea, intersection: Rectangles.ARectangle;
      TmpFieldRec: ScrnTypes.InputFieldRecord;
      tmpImage : ScrnTypes.ImageElement;
      textAddr : SYSTEM.ADDRESS;
      LeadChop, ImageCount,
          FieldListEnd, ImageListEnd, TmpLength: CARDINAL;
      AbsoluteRow, AbsoluteCol: INTEGER;
      TheBox : VWindows.BoxStr;
    BEGIN
      (* First, we find each field that's in the area we have to
         redraw, taking TheFrame^.RowsScrolled and
         TheFrame^.ColsScrolled into account.*)
      GetFrameCoords( TheFrame, FrameRect );
      Rectangles.DefineRectangle( TheArea, col1, row1, col2, row2 );
        (* We could check here to make sure TheArea is inside
           FrameRect, but we'll let the caller be responsible for
           that. *)
      IF TheFrame^.ClearFirst THEN
        (* clear underlying window if this screen is "ClearFirst" *)
        ScrnUtl1.SetNormalColors( TheFrame );
        VWindows.ClearPart( col1, row1, col2, row2 );
      END;
      IF TheFrame^.EntryBox[0] # 0C THEN
        (* Oh no.  We may have to restore some or all of the box. *)
        Rectangles.ShrinkRect( FrameRect );
        IF Rectangles.RectIsInside( TheArea, FrameRect ) THEN
          (* Breathe sigh of relief.  TheArea does not extend
             into the box. *)
          Rectangles.ExpandRect( FrameRect );
        ELSE
          Rectangles.ExpandRect( FrameRect );
          IF Rectangles.RectsIntersect( FrameRect, TheArea, intersection ) THEN
            (* Actually, we already know they intersect; this just computes
               the intersection for us. *)
          END;
            (* The code below is temporarily determining whether
               the frame is active from capitalization of the
               .action char.  If it's uppercase, we know the
               frame is inactive, so we redraw the ExitBox. *)
          IF TheFrame^.action <= 'Z' THEN
            TheBox := TheFrame^.ExitBox;
          ELSE
            TheBox := TheFrame^.EntryBox;
          END;
          ScrnUtl1.SetBorderColors( TheFrame );
          IF TheArea.col2 >= FrameRect.col2 THEN
            DEC( col2 );
              (* We're doing something tricky here.  We know
                 there's a box, and we know the area to be
                 redrawn extends into it on the right side, so
                 that means we also know that col2 is wrong--the
                 area to be redrawn is actually one column less
                 wide than we had supposed. *)
            DrawLine( intersection.col2, intersection.row1,
                intersection.col2, intersection.row2, TheBox[4] );
            IF intersection.row1 = FrameRect.row1 THEN
              VWindows.DrawStr( intersection.col2, intersection.row1,
                                SYSTEM.ADR(TheBox[2]), 1 );
            END;
            IF intersection.row2 = FrameRect.row2 THEN
              VWindows.DrawStr( intersection.col2,intersection.row2,
                                SYSTEM.ADR(TheBox[7]), 1 );
            END;
          END;
          IF TheArea.col1 <= FrameRect.col1 THEN
            INC( col1 );
            DrawLine( intersection.col1, intersection.row1,
                intersection.col1, intersection.row2, TheBox[3] );
            IF intersection.row1 = FrameRect.row1 THEN
              VWindows.DrawStr( intersection.col1, intersection.row1,
                                SYSTEM.ADR(TheBox[0]), 1 );
            END;
            IF intersection.row2 = FrameRect.row2 THEN
              VWindows.DrawStr( intersection.col1, intersection.row2,
                                SYSTEM.ADR(TheBox[5]), 1 );
            END;
          END;
          IF TheArea.row2 >= FrameRect.row2 THEN
            DEC( row2 );
            DrawLine( intersection.col1, intersection.row2,
                intersection.col2, intersection.row2, TheBox[6] );
            IF intersection.col1 = FrameRect.col1 THEN
              VWindows.DrawStr( intersection.col1, intersection.row2,
                                SYSTEM.ADR(TheBox[5]), 1 );
            END;
            IF intersection.col2 = FrameRect.col2 THEN
              VWindows.DrawStr( intersection.col2, intersection.row2,
                                SYSTEM.ADR(TheBox[7]), 1 );
            END;
          END;
          IF TheArea.row1 <= FrameRect.row1 THEN
            INC( row1 );
            DrawLine( intersection.col1, intersection.row1,
                intersection.col2, intersection.row1, TheBox[1] );
            IF intersection.col1 = FrameRect.col1 THEN
              VWindows.DrawStr( intersection.col1, intersection.row1,
                                SYSTEM.ADR(TheBox[0]), 1 );
            END;
            IF intersection.col2 = FrameRect.col2 THEN
              VWindows.DrawStr( intersection.col2,
                  intersection.row1, SYSTEM.ADR(TheBox[2]), 1 );
            END;
          END;
          ScrnUtl1.SetNormalColors( TheFrame );
        END;
      END;
      IF NOT GenLists.Initialized( TheFrame^.ImageList ) THEN
        RETURN;
      END;
      ImageCount := 1;
      ImageListEnd := ScrnUtl1.NumberOfImages( TheFrame );
      WHILE ImageCount <= ImageListEnd DO
        (* jdm 11/92: fix bug and simplify at once. Just getting ImagePtr 
           is not correct, because EMS is not stable throughout loop.
        *)
        ScrnUtl1.GetImageRec( TheFrame, ImageCount, tmpImage );
        TmpLength := M2Strings.Length(tmpImage.text);
        
        IF tmpImage.row <= TheFrame^.headline THEN
          (* These lines to correctly handle headlines contributed by
             Steve Turley, 6 Dec 88. *)
          AbsoluteRow := INTEGER(TheFrame^.startrow + tmpImage.row);
        ELSE
          AbsoluteRow := INTEGER(TheFrame^.startrow + tmpImage.row)
              - INTEGER( TheFrame^.RowsScrolled );
          IF AbsoluteRow <= INTEGER(TheFrame^.startrow + TheFrame^.headline) THEN
            AbsoluteRow := AbsoluteRow - INTEGER( TheFrame^.headline );
          END;
        END;
          (*A negative value for AbsoluteRow here indicates
            that the field would have been scrolled off the top
            of the screen.*)
        AbsoluteCol := INTEGER(TheFrame^.startcol + tmpImage.col)
            - INTEGER( TheFrame^.ColsScrolled );

        LeadChop := 0;
        IF NOT Numbers.IntIsBetween(row1, AbsoluteRow, row2) THEN
          inside := FALSE;
        ELSIF (AbsoluteCol > INTEGER(col2)) THEN
          inside := FALSE;
        ELSIF (AbsoluteCol < INTEGER(col1)) THEN
          IF (AbsoluteCol + INTEGER(TmpLength)) < INTEGER(col1) THEN
            inside := FALSE;
          ELSE
            LeadChop := CARDINAL(INTEGER(col1) - AbsoluteCol);
            inside := TRUE;
          END;
        ELSE
          inside := TRUE;
        END;

        IF inside THEN
          IF (tmpImage.field # 0) THEN
            (* Uh oh.  It's not a normal piece of text. *)
            ScrnUtl1.GetFieldRec( TheFrame, tmpImage.field, TmpFieldRec );
            IF (TmpFieldRec.typ = ScrnTypes.GroupMember) AND
                TmpFieldRec.selected THEN
              (* It's a choice field (member of a group) and it's
                 selected, so we use selection colors *)
              ScrnUtl1.SetSelectionColors( TheFrame );
            ELSE
              (* use normal colors for this field*)
              ScrnUtl1.SetFieldColors( TheFrame, tmpImage.field );
            END;
          ELSE
            (* use normal colors for this field*)
            VWindows.SetForeColor( tmpImage.foreg );
            VWindows.SetBackColor( tmpImage.backg );
          END;
          (* jdm 11/92 simplify the following, no functional change: *)
          IF (AbsoluteCol + INTEGER(TmpLength)) >= (INTEGER(col2) + 1) THEN
            (*If the string would extend past the right boundary.*)
            TmpLength := CARDINAL(INTEGER(col2) - AbsoluteCol + 1 );
          END;
          DEC(TmpLength, LeadChop);

          textAddr := SYSTEM.ADR(tmpImage.text);
          INC(textAddr, LeadChop);
          VWindows.DrawStr( CARDINAL( AbsoluteCol + INTEGER(LeadChop) ),
              CARDINAL( AbsoluteRow), textAddr, TmpLength);
        END;
        INC( ImageCount );
      END;
    END RedrawArea;



  PROCEDURE RedrawField( TheFrame: ScrnTypes.DisplayFrame; TheField:
      CARDINAL; Selected: BOOLEAN );
    (* Selected tells us whether the pointer bar is on this
       field, not whether it's a selected member of a choice
       group; we'll figure out the latter from the field
       itself.*)
    VAR
      FieldRec: ScrnTypes.InputFieldRecord;
      ImageRec: ScrnTypes.ImageElement;
      spot : CARDINAL;
      CurrentChoice, save : BOOLEAN;
      SelChar: ARRAY [0..0] OF CHAR;
      FrameArea : Rectangles.ARectangle;
    BEGIN
      CurrentChoice := FALSE;
      ScrnUtl1.GetFieldRec( TheFrame, TheField, FieldRec );
      ScrnUtl1.GetFieldImageRec( TheFrame, TheField, ImageRec );
      IF Selected THEN
        ScrnUtl1.SetPointerBarColors( TheFrame );
      ELSIF (FieldRec.typ = ScrnTypes.GroupMember) AND
          (FieldRec.selected) THEN
        CurrentChoice := TRUE;
          (* We do this to prevent selection character from being
             highlighted if the choice is already selected. *)
        ScrnUtl1.SetSelectionColors( TheFrame );
      ELSE
        ScrnUtl1.SetFieldColors( TheFrame, TheField );
      END;
      ScrnUtl1.GetFieldImageRec( TheFrame, TheField, ImageRec );
      VWindows.DrawStr( 
          ImageRec.col + TheFrame^.startcol - TheFrame^.ColsScrolled,
          ImageRec.row + TheFrame^.startrow - TheFrame^.RowsScrolled,
          SYSTEM.ADR(ImageRec.text), M2Strings.Length(ImageRec.text) );

        (*Now hilite the selection character, if there is one.*)
      IF CurrentChoice THEN
        (*Don't bother if it's a choice field in selection colors *)
        RETURN;
      END;
      IF (FieldRec.typ = ScrnTypes.GroupMember) AND
          (FieldRec.ChoiceKey <= Key.Extended) THEN
        SelChar[0] := CHR(FieldRec.ChoiceKey);
      ELSIF (FieldRec.typ = ScrnTypes.GotoCode) AND
          (FieldRec.MenuKey <= Key.Extended) THEN
        SelChar[0] := CHR(FieldRec.MenuKey);
      ELSE
        RETURN;
      END;
      save := PosUtils.CaseSensitive;
      PosUtils.CaseSensitive := TRUE;
      IF NOT PosUtils.PresentPos( SelChar, ImageRec.text, spot ) THEN
        PosUtils.CaseSensitive := save;
        RETURN;
      END;
      PosUtils.CaseSensitive := save;
      ScrnUtl1.SetSelCharColors( TheFrame, TheField );
      IF Selected THEN
        VWindows.SetBackColor( TheFrame^.pbbak );
      END;
      VWindows.DrawStr( ImageRec.col + TheFrame^.startcol -
          TheFrame^.ColsScrolled + spot, ImageRec.row +
          TheFrame^.startrow - TheFrame^.RowsScrolled,
          SYSTEM.ADR(ImageRec.text[spot]), 1 );
    END RedrawField;


  PROCEDURE ShowDisplayFrame(VAR FrameRec : ScrnTypes.DisplayFrame;
      Col1, Row1, ColX, RowX : CARDINAL);
    (* Displays the screen in FrameRec on the screen
       in the window defined by Col1, Row1, ColX, RowX.
       Col1, Row1 = upper left hand corner of window;
       ColX, RowX = lower right corner coordinates.
       Note: if Col1=0, then this proc uses the default values for
       the window coordinates.*)

    BEGIN (* ShowDisplayFrame *)
      IF Col1 > 0 THEN
        (*Correct the origin: starting col and row are
          decremented by one to represent "zero".*)
        FrameRec^.startcol := Col1-1;
        FrameRec^.endcol := ColX-1;
        FrameRec^.startrow := Row1-1;
        FrameRec^.endrow := RowX - 1;
      ELSE
        Col1 := FrameRec^.startcol + 1;
        Row1 := FrameRec^.startrow + 1;
        ColX := FrameRec^.endcol + 1;
        RowX := FrameRec^.endrow + 1;
      END;
      FrameManager.FrameActivated( FrameRec );
      FrameManager.FrameIsInForeGround( FrameRec );
        (* We have to call both because FrameActivated won't
           bring the frame to the foreground if it is already
           active.  Note that we don't do this in RedrawArea,
           because RedrawArea is what FrameManager uses to
           restore areas of the screen -- if each call to
           RedrawArea changed the ordering of frames in
           FrameManager's FrameList, it would get stuck. *)
      IF NOT ScrnUtl1.BoxInFrame(FrameRec) THEN
        RedrawArea( FrameRec, Col1, Row1, ColX, RowX );
      ELSE
        (* draw the proper box for this screen *)
        ScrnUtl1.SetBorderColors( FrameRec );
        VWindows.DrawBox( FrameRec^.ExitBox, Col1, Row1, ColX, RowX );
          (*We draw the ExitBox because the frame is not active
            at this point.*)
        ScrnUtl1.WriteBetween( FrameRec^.Caption,
            Col1 + 1, Row1 + 1, ColX - 1, RowX - 1 );
        RedrawArea( FrameRec, Col1 + 1, Row1 + 1, ColX - 1, RowX - 1 );
      END;
    END ShowDisplayFrame;


END FramePainter.
(* CRC = 29526; 95 01 16 14 53 50 *)
