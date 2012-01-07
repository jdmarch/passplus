IMPLEMENTATION MODULE VWindows;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
    April 2, 1991 - jdm
    PASS-specific version; designed to make module MsgBox1 unnecessary.
    Proc DefaultMsgBox will now fail, so VWindows.MessageBox should
    not be called.

  December 13, 1994 - eliminate VWindows.AWindowHandle.
  December 13-14, 1994 - add VerticalLine, HorizontalLine, MsgBox,
    ScreenSave, ScreenRestore.
    Remove procs SetScrollPos, SetScrollRange, MessageBox.
    Remove all attribute-related code.
  December 22, 1994 - add ClearScreen.

 *)

  IMPORT LowLevel;
  IMPORT MsColors;
  IMPORT SmartScreen;
  IMPORT SYSTEM;
  IMPORT WindowPrims;
  IMPORT VMsgBox;

  VAR
    NormalBackGround: MsColors.AColor;

  PROCEDURE NullScan( StrAddr: SYSTEM.ADDRESS ): CARDINAL;
    BEGIN
      RETURN LowLevel.ScanEQ( 32767, 0C, StrAddr );
    END NullScan;


  PROCEDURE DefaultDrawStr( x, y:
      CARDINAL; StrAddr: SYSTEM.ADDRESS; StrLength: CARDINAL );
    BEGIN
      IF StrLength = 0 THEN
        StrLength := NullScan( StrAddr );
      END;
      SmartScreen.AdrWriteAt( x, y, StrAddr, StrLength );
    END DefaultDrawStr;


  PROCEDURE DefaultClearPart(
      col1, row1, col2, row2: CARDINAL );
    BEGIN
      IF (col1 <= 1) AND (col2 >= SmartScreen.EndCol()) AND (row1 <= 1)
          AND (row2 >= SmartScreen.EndRow() ) THEN
        (*If they're clearing the whole window, we assume they're
          changing the NormalBackGround color.*)
        NormalBackGround := MsColors.AColor(SmartScreen.BackGround);
      END;
      SmartScreen.ClearPart( col1, row1, col2, row2 );
    END DefaultClearPart;


  PROCEDURE DefaultSetForeColor( NewForeColor : MsColors.AColor );
    BEGIN
      SmartScreen.SetAttribOrColor( SmartScreen.Colors( NewForeColor ),
                                    SmartScreen.BackGround );
    END DefaultSetForeColor;


  PROCEDURE DefaultSetBackColor( NewBackColor : MsColors.AColor );
    BEGIN
      SmartScreen.SetAttribOrColor( SmartScreen.ForeGround,
                                    SmartScreen.Colors( NewBackColor ));
    END DefaultSetBackColor;



  PROCEDURE DefaultForeColor(  ): MsColors.AColor;
    BEGIN
      RETURN MsColors.AColor( SmartScreen.ForeGround );
    END DefaultForeColor;


  PROCEDURE DefaultBackColor(  ): MsColors.AColor;
    BEGIN
      (* We need something that tells us what color to use in
         clearing the window, so we hijack this function for that
         purpose.  Neither it nor the ForeColor function were
         particularly useful in their old roles because you
         should always know the colors in which you want to
         write.  You don't need the window manager to tell you
         the colors in which you are writing. *)
      RETURN NormalBackGround;
    END DefaultBackColor;


  PROCEDURE DefaultScrollVertically(
      col1, row1, col2, row2: CARDINAL; lines: INTEGER ): BOOLEAN;
    BEGIN
      WindowPrims.ScrollWindow( col1, row1, col2, row2, lines );
      RETURN TRUE;
    END DefaultScrollVertically;


  PROCEDURE DefaultScrollHorizontally(
      col1, row1, col2, row2: CARDINAL; lines: INTEGER ): BOOLEAN;
    BEGIN
      (*We don't have a fast routine to scroll horizontally, so
        we leave it to the client module to repaint. *)
      RETURN FALSE;
    END DefaultScrollHorizontally;


  PROCEDURE DefaultHorizLine( col1, col2, row : CARDINAL; lineChar : CHAR);
  BEGIN
    WindowPrims.DrawLine( col1, row, col2, row, lineChar);
  END DefaultHorizLine;


  PROCEDURE DefaultVertLine( col, row1, row2 : CARDINAL; lineChar : CHAR);
  BEGIN
    WindowPrims.DrawLine( col, row1, col, row2, lineChar);
  END DefaultVertLine;

BEGIN
  SingleBox[0] := CHR(218);
  SingleBox[1] := CHR(196);
  SingleBox[2] := CHR(191);
  SingleBox[3] := CHR(179);
  SingleBox[4] := CHR(179);
  SingleBox[5] := CHR(192);
  SingleBox[6] := CHR(196);
  SingleBox[7] := CHR(217);
  SingleBox[8] := 0C;
  DoubleBox[0] := CHR(201);
  DoubleBox[1] := CHR(205);
  DoubleBox[2] := CHR(187);
  DoubleBox[3] := CHR(186);
  DoubleBox[4] := CHR(186);
  DoubleBox[5] := CHR(200);
  DoubleBox[6] := CHR(205);
  DoubleBox[7] := CHR(188);
  DoubleBox[8] := 0C;

  NormalBackGround  := MsColors.black;
  BackColor         := DefaultBackColor;
  ClearPart         := DefaultClearPart;
  DrawBox           := WindowPrims.DrawThisBox;
  DrawStr           := DefaultDrawStr;
  EndCol            := SmartScreen.EndCol;
  EndRow            := SmartScreen.EndRow;
  ForeColor         := DefaultForeColor;

  GetCursorHeight   := WindowPrims.GetCursorHeight;
  GetCursorCoords   := WindowPrims.GetCursorCoords;
  GotoXY            := SmartScreen.GotoXY;

  ReverseColors     := SmartScreen.ReverseColors;
  ScrollHorizontally:= DefaultScrollHorizontally;
  ScrollVertically  := DefaultScrollVertically;
  SetBackColor      := DefaultSetBackColor;
  SetCursorHeight   := SmartScreen.SetCursorHeight;
  SetForeColor      := DefaultSetForeColor;

  HorizontalLine    := DefaultHorizLine;
  VerticalLine      := DefaultVertLine;
  MsgBox            := VMsgBox.MsgBox;

  ScreenSave        := WindowPrims.ScreenSave; 
  ScreenRestore     := WindowPrims.ScreenRestore;

  ClearScreen       := SmartScreen.ClearScreen;

END VWindows.
(* CRC = 26551; 94 12 22 19 05 12 *)
