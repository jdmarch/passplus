IMPLEMENTATION MODULE FrameManager;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  December 13, 1994 - eliminate VWindows.WindowHandle; this means
    changes in ActiveFrameList, AddWindow, etc.
  December 14, 1994 - remove reference to text attribute in EraseFrame.
 *)


IMPORT ErrorManager;
IMPORT FramePainter;
IMPORT GenLists;
IMPORT Hash;
IMPORT ListUtils;
IMPORT Rectangles;
IMPORT ScrnTypes;
IMPORT SYSTEM;
IMPORT VWindows;


  (* The idea here is that we have a list of windows, each of
     which has a list of active DisplayFrames (pointers to
     DisplayFrameRecs) in the position immediately following it.
     A DisplayFrame's position in the window list indicates how
     it is stacked --position 1 means it is in the foreground,
     and each position after that means it is farther into the
     background *)

CONST
  FrameCode = 65529;
  WindowCode = 65528;
    (* arbitrary *)

VAR
  ActiveFrameList : GenLists.GenList;
  FrameListInitialized : BOOLEAN;

  PROCEDURE CleanUp();
    BEGIN
      GenLists.DisposeList( ActiveFrameList );
    END CleanUp;


  PROCEDURE AddWindow();
    BEGIN
      IF NOT FrameListInitialized THEN
        GenLists.NewList( ActiveFrameList );
        FrameListInitialized := TRUE;
        ErrorManager.AddTermProc( CleanUp );
      END;
    END AddWindow;



  PROCEDURE FrameIsInForeGround( TheFrame: ScrnTypes.DisplayFrame );
    VAR
      spot: CARDINAL;
    BEGIN
      spot := ListUtils.ObjectSpot( TheFrame, ActiveFrameList, 1, 65535 );
      IF spot = 0 THEN
        ErrorManager.WARN( 'Frame not active' );
      END;
        (* Now move TheFrame to the front of ActiveFrameList. *)
      IF spot # 1 THEN
        GenLists.ListDelete( ActiveFrameList, spot, 1 );
        GenLists.ListInsert( TheFrame, FrameCode, ActiveFrameList, 1 );
      END;
    END FrameIsInForeGround;


  PROCEDURE GetFrameFromList( list: GenLists.GenList; spot:
      CARDINAL; VAR frame: ScrnTypes.DisplayFrame );
    VAR
      TypeCode: CARDINAL;
    BEGIN
      GenLists.GetElmt( list, spot, frame, TypeCode );
      IF TypeCode # FrameCode THEN
        ErrorManager.WARN( 'Error in frame list' );
      END;
    END GetFrameFromList;


  PROCEDURE FrameActivated( TheFrame: ScrnTypes.DisplayFrame );
    VAR
      spot : CARDINAL;
    BEGIN
      spot := ListUtils.ObjectSpot( TheFrame, ActiveFrameList, 1, 65535 );
      IF spot > 0 THEN
        (* TheFrame is already in the list. *)
        RETURN;
      END;
      GenLists.ListInsert( TheFrame, FrameCode, ActiveFrameList, 1 );
    END FrameActivated;

  PROCEDURE FrameDeactivated( TheFrame: ScrnTypes.DisplayFrame );
    VAR
      spot : CARDINAL;
    BEGIN
      spot := ListUtils.ObjectSpot( TheFrame, ActiveFrameList, 1, 65535 );
      IF spot = 0 THEN
        (* TheFrame is not in the list. *)
        RETURN;
      END;
      GenLists.ListDelete( ActiveFrameList, spot, 1 );
    END FrameDeactivated;


  PROCEDURE GetFrameCoords( TheFrame: ScrnTypes.DisplayFrame; VAR
      rect: Rectangles.ARectangle );
    BEGIN
      Rectangles.DefineRectangle( rect, TheFrame^.startcol +
          1, TheFrame^.startrow + 1, TheFrame^.endcol + 1,
          TheFrame^.endrow + 1 )
    END GetFrameCoords;


  PROCEDURE IsFrameObscured( TheFrame: ScrnTypes.DisplayFrame ):
      BOOLEAN;
    VAR
      FrameRect, tmprect, intersection : Rectangles.ARectangle;
      ListEnd, cnt, spot : CARDINAL;
      TmpFrame : ScrnTypes.DisplayFrame;
    BEGIN
      spot := ListUtils.ObjectSpot( TheFrame, ActiveFrameList, 1, 65535 );
      IF spot = 0 THEN
        (* The frame itself has got to be in the list. *)
        ErrorManager.WARN( 'Error in frame list' );
        RETURN FALSE;
      ELSIF spot = 1 THEN
        (* We return if it's 1 because, if the system is working,
           a frame that's at the top of the list will never be
           obscured *)
        RETURN FALSE;
      END;
      GetFrameCoords( TheFrame, FrameRect );
      ListEnd := GenLists.ListLength( ActiveFrameList );
      FOR cnt := 1 TO (spot - 1) DO
        GetFrameFromList( ActiveFrameList, cnt, TmpFrame );
        GetFrameCoords( TmpFrame, tmprect );
        IF Rectangles.RectsIntersect( FrameRect, tmprect,
            intersection ) THEN
          RETURN TRUE;
        END;
      END;
      RETURN FALSE;
    END IsFrameObscured;


  PROCEDURE EraseFrame( TheFrame: ScrnTypes.DisplayFrame );
    VAR
      FrameRect, tmprect, intersection : Rectangles.ARectangle;
      ListEnd, cnt, spot : CARDINAL;
      TmpFrame : ScrnTypes.DisplayFrame;
    BEGIN
      FrameIsInForeGround( TheFrame );
      FrameDeactivated( TheFrame );
      GetFrameCoords( TheFrame, FrameRect );
      ListEnd := GenLists.ListLength( ActiveFrameList );
        (* If FrameRect is wholly within an unobscured frame,
           redraw that frame. *)
      FOR cnt := 1 TO ListEnd DO
        GetFrameFromList( ActiveFrameList, cnt, TmpFrame );
        GetFrameCoords( TmpFrame, tmprect );
        IF (NOT IsFrameObscured( TmpFrame )) AND
            (Rectangles.RectIsInside( FrameRect, tmprect ) ) THEN
          FramePainter.RedrawArea( TmpFrame, FrameRect.col1,
              FrameRect.row1, FrameRect.col2, FrameRect.row2 );
          RETURN
        END;
      END;

        (* otherwise clearpart(rec), then start from bottom and call
           redrawarea for each frame that extends into rec *)
      VWindows.SetBackColor( VWindows.BackColor() );
      VWindows.ClearPart( FrameRect.col1, FrameRect.row1,
                          FrameRect.col2, FrameRect.row2 );
      cnt := ListEnd;
      WHILE cnt >= 1 DO
        GetFrameFromList( ActiveFrameList, cnt, TmpFrame );
        GetFrameCoords( TmpFrame, tmprect );
        IF Rectangles.RectsIntersect( FrameRect, tmprect, intersection ) THEN
          FramePainter.RedrawArea( TmpFrame, intersection.col1,
              intersection.row1, intersection.col2, intersection.row2 );
        END;
        DEC( cnt );
      END;
    END EraseFrame;

BEGIN
  FrameListInitialized := FALSE;
END FrameManager.
(* CRC = 18276; 94 12 14 13 06 44 *)
