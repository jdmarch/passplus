IMPLEMENTATION MODULE GraphText;
(*
Copyright (c) Delta Software, 1993-2004. All rights reserved.
System:     Repertoire extension
Last Edit:  March 5, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Permit some Repertoire screen operations when in graphics mode.

Revision History:
  August 8-11, 1993 - new
  November 4, 1993 - replace many VWindows (not scrolling) procvars.
    To do this more cleanly, write new proc SwitchProcs. Requires
    some fudging with colors.
  November 9-10, 1993 - don't call SetGraphicText and RestoreTextText
    internally: client must call them. Save, clear, and restore DoPrompting.
    Protect GotoXY and DrawStr against long strings: not sure why, but
    Repertoire does not seem to be doing the job. Fix color bug in YesNo.
  December 1, 1994 - call NewCursorHandle from SetGraphicText, not from
    module init. Also call ReleaseCursorHandle, from RestoreTextText.
  December 7-8, 1994 - Implement GetCursorCoords and ScrollVertically,
    to complete Repertoire compatibility.
  December 9, 1994 - need to clear cursor before scrolling.
  December 11-14, 1994 - export ClearCursor. Make EndRow more exact.
    VWindows.WindowHandle no longer exists.
    Add replacement procs for VWindows.HorizontalLine, VerticalLine,
    ScreenSave, ScreenRestore.
    Add SetRestoreRequestProc;
  December 17, 1994 - add GetCursorColor, GetEmphasisColor. Use new Colors.DEF.
  December 18, 1994 - need to clear cursor in any proc that writes:
    ClearPart, HorizLine, VertLine, ScreenSave, ScreenRestore;
  December 22, 1994 - add replacement proc for new VWindows.ClearScreen.
  February 13, 1995 - ScreenRestore clears the rectangle even though it
    can't yet restore it.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
	January 28, 2004 - fix resource leak when SetRestoreRequestProc is called
		repeatedly by the same overlay.
	March 5, 2004 - reset UserOps.PromptRow in RestoreTextText (in case
		screen size changed when mode changed).
*)
IMPORT SYSTEM;
FROM SYSTEM IMPORT ADDRESS, ADR;
FROM ScrnTypes IMPORT DecimalPlaceType;
IMPORT UserOps, BigSets, LowLevel, NumInput, VWindows, KbdInput, StrInput,
  M2Strings, Key, SmartScreen, Numbers;
IMPORT Colors, VGAGraphics, StrEdit2, PassError, OvlTermProc;

TYPE
  LongMessage = ARRAY [0..100] OF CHAR;
  PAD = POINTER TO SYSTEM.ADDRESS;

CONST
  MaxSavedProcs = 16;        (**** Bigger if implement more of VWindows. *)
  DefaultCursorColor = Colors.LightRed;
  DefaultEmphasisColor = Colors.LightBlue;

VAR
	termProcInstalled : BOOLEAN;
  savedPAD  : ARRAY [0..MaxSavedProcs] OF PAD;
  savedProc : ARRAY [0..MaxSavedProcs] OF SYSTEM.ADDRESS;
  nSavedProcs   : CARDINAL;
  savePrompting : BOOLEAN;

  cursHandle : CARDINAL;        (* VGA cursor handle *)
  ReturnOrEsc : KbdInput.KeyNumSet;  (* keyset for terminating data entry. *)
  cursorColor : Colors.AColor;
  emphasisColor : Colors.AColor;

  (* The following specify the starting coordinates (x in chars, y in pix)
    of the virtual Repertoire window which the text procs can access.
  *)
  xCharOffset : CARDINAL;
  yPixelOffset : VGAGraphics.Ycoord;

  (* The following specifies where the colors used in DrawStr are to come
     from: either from Repertoire's VWindows or use the Colors colors.
     After calling a Repertoire screen system function, the calling program
     must reset its colors.
  *)
  useRepertoireColors : BOOLEAN;
  xCursor, yCursor : CARDINAL;

  (* Called from ScreenRestore when screen can't actually be restored. *)
  restoreRequestProc : PROC;

  (* colors to be restored in ScreenRestore, saved from ScreenSave. *)
  saveFore, saveBack : Colors.AColor;
  saveCol1, saveCol2, saveRow1, saveRow2 : CARDINAL;



(* -----------------  char/pixel conversion ------------ *)

PROCEDURE ColToPixel( col : CARDINAL; VAR x : CARDINAL);
  (* returns first pixel column of char box. *)
BEGIN
  x  := (col + xCharOffset - 1) * VGAGraphics.CharWidth;
END ColToPixel;


PROCEDURE ColToPixelCentered( col : CARDINAL; VAR x : CARDINAL);
BEGIN
  ColToPixel( col, x);
  INC( x, VGAGraphics.CharWidth DIV 2);
END ColToPixelCentered;


PROCEDURE RowToPixel( row : CARDINAL; VAR y : CARDINAL);
  (* returns first pixel row in char box. *)
BEGIN
  y  := (row - 1) * VGAGraphics.CharHeight + yPixelOffset;
END RowToPixel;


PROCEDURE RowToPixelCentered( row : CARDINAL; VAR y : CARDINAL);
BEGIN
  RowToPixel( row, y);
  INC( y, VGAGraphics.CharHeight DIV 2);
END RowToPixelCentered;


PROCEDURE IncToLastPixelRow( VAR y : CARDINAL);
BEGIN
  INC( y, VGAGraphics.CharHeight - 1);
END IncToLastPixelRow;


PROCEDURE XYCharToPixel( col, row : CARDINAL; VAR x, y1, y2 : CARDINAL);
  (* converts to first pixel column, and first and last pixel rows *)
BEGIN
  ColToPixel( col, x);
  RowToPixel( row, y1);
  y2 := y1;
  IncToLastPixelRow( y2);
END XYCharToPixel;


PROCEDURE XYCharToCenterPixel( col, row : CARDINAL; VAR x, y : CARDINAL);
  (* converts to pixel column and row of center of character box *)
BEGIN
  ColToPixelCentered( col, x);
  RowToPixelCentered( row, y);
END XYCharToCenterPixel;

(* -----------------  end char/pixel conversion ------------ *)



(* ----------------- replacement procs for VWindows procvars ------------ *)

PROCEDURE GotoXY( x, y : CARDINAL);
  (* draws a colored cursor at specified location. *)
  (* Orientation of cursor depends on UserOps.InsertMode. *)
  VAR
    xpix1, xpix2 : CARDINAL;
    ypix1, ypix2 : CARDINAL;
    reverseColor : Colors.AColor;
BEGIN
  xCursor := x;
  yCursor := y;
  XYCharToPixel( x, y, xpix1, ypix1, ypix2);
  IF UserOps.InsertMode THEN
    (* vertical line just left of character: *)
    DEC(xpix1);
    xpix2 := xpix1;
  ELSE
    (* horizontal line below main baseline of character: *)
    xpix2 := xpix1 + VGAGraphics.CharWidth - 1;
    DEC(ypix2, 2);
    ypix1 := ypix2;
  END;
  IF xpix2 > VGAGraphics.Xmax THEN
    RETURN
  END;
  reverseColor := VAL(Colors.AColor,
                      CARDINAL( BITSET(ORD( VGAGraphics.GetBackground() )) /
                                BITSET(ORD(cursorColor))
                              )
                     );
  VGAGraphics.DrawCursor( cursHandle, xpix1,xpix2, ypix1,ypix2, reverseColor);
END GotoXY;


PROCEDURE DrawStr( x,y : CARDINAL;
                    addr : SYSTEM.ADDRESS; len : CARDINAL );
  (* checks for x out of range or too long, not y *)
  VAR
    xpix1 : CARDINAL;
    ypix1, ypix2 : CARDINAL;
    str  : LongMessage;
    xAdj : CARDINAL;         (* actual x, after offset adjustment *)
    len2 : CARDINAL;
BEGIN
  xAdj := x + xCharOffset;
  IF xAdj > VGAGraphics.ScreenWidthChars THEN
    RETURN;
  END;
  IF len = 0 THEN
    len := LowLevel.ScanEQ( 32767, 0C, addr );
  END;
  len2 := VGAGraphics.ScreenWidthChars + 1 - xAdj;
  IF len2 < len THEN
    len := len2;
  END;
  LowLevel.Move( addr, SYSTEM.ADR(str), len);
  XYCharToPixel( x, y, xpix1, ypix1, ypix2);
  str[len] := 0C;

  ClearCursor;
  (* DrawStr numbers text columns from 1, but ClearRectangle numbers from 0: *)
  INC(x, xCharOffset);
  IF useRepertoireColors THEN
    VGAGraphics.SetBackground( CHR(ORD(SmartScreen.BackGround )));
    VGAGraphics.SetForeground( CHR(ORD(SmartScreen.ForeGround )));
  END;
  VGAGraphics.ClearRectangle( x - 1, x + len - 2, ypix1, ypix2);
  VGAGraphics.TextHoriz( xpix1, ypix2, str);
END DrawStr;


PROCEDURE DrawBox( BoxChars: VWindows.BoxStr;
                   col1, row1, col2, row2 : CARDINAL);
  (**** For now, just draws one kind of box. *)
  VAR
    x1, x2, y1, y2 : CARDINAL;

  PROCEDURE DrawBox1Pix;
  BEGIN
    VGAGraphics.HorizLine(  x1, x2, y1);
    VGAGraphics.HorizLine(  x1, x2, y2);
    VGAGraphics.VertLine( x1, y1, y2);
    VGAGraphics.VertLine( x2, y1, y2);
  END DrawBox1Pix;

BEGIN
  (* Not very efficient: lots of duplicate code to clear under border thus: *)
  ClearPart( col1, row1, col1, row2);
  ClearPart( col2, row1, col2, row2);
  ClearPart( col1, row1, col2, row1);
  ClearPart( col1, row2, col2, row2);
  XYCharToCenterPixel( col1, row1, x1, y1);
  XYCharToCenterPixel( col2, row2, x2, y2);
  VGAGraphics.SetForeground( CHR(ORD(SmartScreen.ForeGround )));
  DrawBox1Pix;
  INC(x1); DEC(x2);
  INC(y1); DEC(y2);
  DrawBox1Pix;
END DrawBox;


PROCEDURE ClearPart( col1, row1, col2, row2: CARDINAL );
  VAR
    y1, y2 : CARDINAL;
BEGIN
  ClearCursor;
  RowToPixel( row1, y1);
  RowToPixel( row2, y2);
  IncToLastPixelRow( y2);
  INC( col1, xCharOffset);
  INC( col2, xCharOffset);
  VGAGraphics.SetBackground( CHR(ORD(SmartScreen.BackGround )));
  VGAGraphics.ClearRectangle( col1 - 1, col2 - 1, y1, y2);
END ClearPart;


(* We can ignore cursor height altogether, since we only draw it during
   data input, when we set its size explicitly in GotoXY. If we wanted
   a graphic mode editor, it might need more work:
*)
PROCEDURE GetCursorHeight() : CARDINAL;
BEGIN
  RETURN 0;
END GetCursorHeight;

PROCEDURE SetCursorHeight( LinesInCursor: CARDINAL);
BEGIN
END SetCursorHeight;


PROCEDURE EndCol( ) : CARDINAL;
BEGIN
  RETURN VGAGraphics.ScreenWidthChars - xCharOffset;
END EndCol;


PROCEDURE EndRow( ) : CARDINAL;
BEGIN
  RETURN (VGAGraphics.Ymax + 1 - yPixelOffset) DIV VGAGraphics.CharHeight;
END EndRow;


PROCEDURE GetCursorCoords( VAR x, y: CARDINAL);
BEGIN
  x := xCursor;
  y := yCursor;
END GetCursorCoords;


PROCEDURE ScrollVertically
          ( col1, row1, col2, row2     : CARDINAL;
            lines                      : INTEGER
          )                            : BOOLEAN;
  VAR
    vertdist : INTEGER;
    maxRow, maxCol : CARDINAL;
    scrollUp : BOOLEAN;
    y1, y2 : CARDINAL;
    yNPix  : INTEGER;
BEGIN
  ClearCursor;
  maxRow := EndRow();
  maxCol := EndCol();
  col1 := Numbers.Min( col1, maxCol );
  col2 := Numbers.Min( col2, maxCol );
  row1 := Numbers.Min( row1, maxRow );
  row2 := Numbers.Min( row2, maxRow );
  vertdist := (row2 - row1) + 1;
  scrollUp := lines > 0;
  lines := Numbers.Min( vertdist, ABS(lines));
  IF (lines = 0) OR (lines >= vertdist) THEN
    (* clear the entire window *)
    ClearPart( col1, row1, col2, row2);
  ELSE
    RowToPixel( row1, y1);
    RowToPixel( row2, y2);
    IncToLastPixelRow( y2);
    INC( col1, xCharOffset);
    INC( col2, xCharOffset);
    yNPix := lines * VGAGraphics.CharHeight;
    IF NOT scrollUp THEN
      yNPix := -yNPix;
    END;
    VGAGraphics.SetBackground( CHR(ORD(SmartScreen.BackGround )));
    VGAGraphics.VertScrollCols( col1 - 1, col2 - 1, y1, y2, yNPix);
  END;
  RETURN TRUE;
END ScrollVertically;


PROCEDURE HorizontalLine( col1, col2, row : CARDINAL; lineChar : CHAR);
  (**** For now, just draws one kind of line. *)
  (* Draws it vertically centered, horizontally full width *)
  VAR
    x1, x2, yy: CARDINAL;
BEGIN
  ClearCursor;
  ColToPixel( col1, x1);
  ColToPixel( col2+1, x2);
  DEC(x2);
  RowToPixelCentered( row, yy);
  VGAGraphics.SetForeground( CHR(ORD(SmartScreen.ForeGround )));
  VGAGraphics.HorizLine( x1, x2, yy);
END HorizontalLine;


PROCEDURE VerticalLine( col, row1, row2 : CARDINAL; lineChar : CHAR);
  (**** For now, just draws one kind of line. *)
  (* Draws it horizontally centered, vertically full height. *)
  VAR
    xx, y1, y2 : CARDINAL;
BEGIN
  ClearCursor;
  ColToPixelCentered( col, xx);
  RowToPixel( row1, y1);
  RowToPixel( row2+1, y2);
  DEC(y2);
  VGAGraphics.SetForeground( CHR(ORD(SmartScreen.ForeGround )));
  VGAGraphics.VertLine( xx, y1, y2);
END VerticalLine;


PROCEDURE ScreenSave(col1, row1, col2, row2 : CARDINAL);
  (* For now, doesn't even try to save graphic screen. *)
BEGIN
  saveBack := VGAGraphics.GetBackground();
  saveFore := VGAGraphics.GetForeground();
  saveCol1 := col1;
  saveCol2 := col2;
  saveRow1 := row1;
  saveRow2 := row2;
  ClearCursor;
END ScreenSave;


PROCEDURE ScreenRestore;
BEGIN
  ClearCursor;
  ClearPart( saveCol1, saveRow1, saveCol2, saveRow2);
  VGAGraphics.SetBackground( saveBack);
  VGAGraphics.SetForeground( saveFore);
  restoreRequestProc;
END ScreenRestore;


PROCEDURE ClearScreen;
BEGIN
  ClearCursor;
  VGAGraphics.ClearScreen;
END ClearScreen;



(* ----------- end of replacement procs for VWindows procvars ---------- *)


PROCEDURE SetCursorColor( cursColor : Colors.AColor);
  (* Set the color of the cursor during input routines. *)
  (* The cursor will be drawn as the xor of this color and the background. *)
  (* Setting is retained until changed. *)
BEGIN
  cursorColor := cursColor;
END SetCursorColor;


PROCEDURE GetCursorColor() : Colors.AColor;
  (* Return the color of the input cursor. *)
BEGIN
  RETURN cursorColor;
END GetCursorColor;



PROCEDURE ClearCursor;
  (* If the screen area containing the cursor is going to be changed
    by some other part of the program, you must clear the cursor first.
  *)
BEGIN
  VGAGraphics.ClearCursor( cursHandle);
END ClearCursor;



PROCEDURE SetPixelOffset( x, y : CARDINAL);
  (* Permits graphics text to be displayed not only on full character *)
  (* boundaries. For example, to display text dropped one pixel, call *)
  (* with y = 1.  Setting is retained until changed. *)
  (* Implementation restriction: x increments should be in CharWidths. *)
BEGIN
  yPixelOffset := y;
  xCharOffset  := x DIV VGAGraphics.CharWidth;
END SetPixelOffset;


PROCEDURE SwitchProc
          ( procVarAddr : SYSTEM.ADDRESS;  (* address of procvar *)
            procAddr    : SYSTEM.ADDRESS   (* address of new proc *)
          );
  VAR
    pad : PAD;
BEGIN
  pad := PAD(procVarAddr);
  savedPAD [ nSavedProcs] := pad;      (* save address of procvar  *)
  savedProc[ nSavedProcs] := pad^;     (* save contents of procvar *)
  pad^ := procAddr;                    (* set procvar to new proc. *)
  INC( nSavedProcs);
END SwitchProc;


PROCEDURE RestoreTextText;
  (* Restore Repertoire's default text writing and/or windows procs. *)
  VAR
    pad : PAD;
BEGIN
  IF nSavedProcs # 0 THEN
    VGAGraphics.ReleaseCursorHandle( cursHandle);
    UserOps.DoPrompting := savePrompting;
    WHILE nSavedProcs > 0 DO
      DEC( nSavedProcs);
      pad  := savedPAD [ nSavedProcs];       (* get address of procvar *)
      pad^ := savedProc[ nSavedProcs];       (* restore previous proc. *)
    END;
  END; (* if nSavedProcs *)
	UserOps.PromptRow := VWindows.EndRow() - 1;
END RestoreTextText;



PROCEDURE SetGraphicText;
  (* Set Repertoire to write text to graphics screen until RestoreTextText.
    Note that only GotoXY and DrawStr are needed for NumInput and
    StrInput, but we do them all together for simplicity.

    **** Does not yet implement scrolling windows.
    But note that the following procs are not used at all in my
    customized Repertoire, even for vertically scrolling windows:
      SetScrollPos, SetScrollRange, ScrollHorizontally, MessageBox

    And the following procs just return or change variable values in
    SmartScreen, so don't need changing (assuming that the routines
    here actually pay attention to SmartScreen's colors):
      BackColor, ForeColor, ReverseColors, SetBackColor, SetForeColor
  *)
BEGIN
  IF nSavedProcs = 0 THEN
    IF NOT VGAGraphics.NewCursorHandle( cursHandle) THEN
      HALT;
    END;
    savePrompting := UserOps.DoPrompting;
    UserOps.DoPrompting := FALSE;
    SwitchProc(ADR( VWindows.GotoXY)           , ADDRESS( GotoXY             ));
    SwitchProc(ADR( VWindows.DrawStr)          , ADDRESS( DrawStr            ));
    SwitchProc(ADR( VWindows.ClearPart)        , ADDRESS( ClearPart          ));
    SwitchProc(ADR( VWindows.DrawBox)          , ADDRESS( DrawBox            ));
    SwitchProc(ADR( VWindows.EndCol)           , ADDRESS( EndCol             ));
    SwitchProc(ADR( VWindows.EndRow)           , ADDRESS( EndRow             ));
    SwitchProc(ADR( VWindows.GetCursorHeight)  , ADDRESS( GetCursorHeight    ));
    SwitchProc(ADR( VWindows.SetCursorHeight)  , ADDRESS( SetCursorHeight    ));
    SwitchProc(ADR( VWindows.GetCursorCoords)  , ADDRESS( GetCursorCoords    ));
    SwitchProc(ADR( VWindows.ScrollVertically) , ADDRESS( ScrollVertically   ));

    SwitchProc(ADR( VWindows.HorizontalLine)   , ADDRESS( HorizontalLine     ));
    SwitchProc(ADR( VWindows.VerticalLine)     , ADDRESS( VerticalLine       ));
    SwitchProc(ADR( VWindows.ScreenSave)       , ADDRESS( ScreenSave         ));
    SwitchProc(ADR( VWindows.ScreenRestore)    , ADDRESS( ScreenRestore      ));
    SwitchProc(ADR( VWindows.ClearScreen)      , ADDRESS( ClearScreen        ));

(* The following is not necessary, because it is already virtualized: *)
(*    SwitchProc(ADR( VWindows.MsgBox)           , ADDRESS( MsgBox             ));*)

  END; (* if nSavedProcs *)
END SetGraphicText;


PROCEDURE ReadNumeric
          ( VAR TheStr       : ARRAY OF CHAR;   (* in/out - field contents *)
                col1         : CARDINAL;        (* in - text column, 1+ *)
                row1         : CARDINAL;        (* in - text row, 1+ *)
                FieldWidth   : CARDINAL;        (* in - # chars. in field *)
                DecimalPlaces: DecimalPlaceType (* in - # digits after . *)
          )                  : BOOLEAN;          (* out - normal entry *)
  (* Display a numeric string, and allow it to be edited. *)
  (* Requires that SetGraphicText already have been called. *)
  (* Returns false if escape pressed (so no change in TheStr). *)
  (* Col1 and row1 will be adjusted by the number of pixels specified *)
  (* in last call to SetPixelOffset. *)
  VAR
    lastkey : CARDINAL;

BEGIN
  useRepertoireColors := FALSE;
  NumInput.ReadNumericField( TheStr, col1, row1, FieldWidth, DecimalPlaces,
                             FALSE, lastkey,
    ReturnOrEsc);
  ClearCursor;
  useRepertoireColors := TRUE;
  RETURN lastkey = Key.Return;
END ReadNumeric;


PROCEDURE ReadString
          ( VAR TheStr       : ARRAY OF CHAR;   (* in/out - field contents *)
                col1         : CARDINAL;        (* in - text column, 1+ *)
                row1         : CARDINAL;        (* in - text row, 1+ *)
                FieldWidth   : CARDINAL         (* in - # chars. in field *)
          )                  : BOOLEAN;          (* out - normal entry *)
  (* Display a string, and allow it to be edited. *)
  (* Requires that SetGraphicText already have been called. *)
  (* Returns false if escape pressed (so no change in TheStr). *)
  (* Col1 and row1 will be adjusted by the number of pixels specified *)
  (* in last call to SetPixelOffset. *)
  VAR
    cursorPos : CARDINAL;
    lastkey : CARDINAL;
BEGIN
  useRepertoireColors := FALSE;
  cursorPos := 0;

  StrInput.ReadWithEdits( TheStr, col1, row1, FieldWidth, cursorPos,
                          UserOps.InsertMode,
    FALSE, lastkey, KbdInput.AnyKeyNum, ReturnOrEsc);

  ClearCursor;
  useRepertoireColors := TRUE;
  RETURN lastkey = Key.Return;
END ReadString;



PROCEDURE SetEmphasisColor( color : Colors.AColor);
  (* say what color should be used for emphasized chars when calling
     WriteStringWithEmphasis. *)
BEGIN
  emphasisColor := color;
END SetEmphasisColor;


PROCEDURE GetEmphasisColor() : Colors.AColor;
  (* Return the value of the emphasis color *)
BEGIN
  RETURN emphasisColor;
END GetEmphasisColor;


PROCEDURE WriteStringWithEmphasis
          ( TheStr           : ARRAY OF CHAR;   (* in - string to write *)
            col1             : CARDINAL;        (* in - text column, 1+ *)
            row1             : CARDINAL         (* in - text row, 1+ *)
          );
  (* The first character in the string is noted and then removed from string.
    Every subsequent time this char occurs in the string, it is removed and
    the following character is written in the color specified by last call
    to SetEmphasisColor.
  *)
  VAR
    empC : CHAR;
    savedColor : CHAR;
    chunk : LongMessage;
    nextCol : CARDINAL;

  PROCEDURE Display( VAR str : ARRAY OF CHAR);
    VAR
      len : CARDINAL;
  BEGIN (* procedure Display *)
    len := M2Strings.Length(str);
    IF len#0 THEN
      DrawStr( nextCol, row1, SYSTEM.ADR( str), len);
      INC(nextCol, len);
    END;
  END Display;

BEGIN
  useRepertoireColors := FALSE;
  savedColor := VGAGraphics.GetForeground();
  empC := TheStr[0];
  nextCol := col1;
  LOOP
    M2Strings.Delete( TheStr, 0, 1);
    IF NOT StrEdit2.ExtractToDelimiter( TheStr, empC, chunk) THEN
      EXIT;
    END;
    Display( chunk);
    VGAGraphics.SetForeground( CHAR(emphasisColor));
    Display(TheStr[0]);
    VGAGraphics.SetForeground( savedColor);
  END;
  useRepertoireColors := TRUE;
END WriteStringWithEmphasis;


PROCEDURE YesOrNo( prompt : ARRAY OF CHAR; col1, row1 : CARDINAL) : BOOLEAN;
  (* Ask prompt, followed by "? (Respond Y or N)". Return answer. *)
  VAR
    str : LongMessage;
    keyPressed : CARDINAL;
BEGIN
  useRepertoireColors := FALSE;
  M2Strings.Concat( prompt, "? (Respond Y or N)", str);
  DrawStr( col1, row1, SYSTEM.ADR( str), 0);
  keyPressed := KbdInput.KeyHit( PassError.YorNorESC);
  useRepertoireColors := TRUE;
  RETURN (keyPressed = ORD("y")) OR (keyPressed = ORD("Y"));
END YesOrNo;


PROCEDURE ResetToDefaultRestoreProc;
BEGIN
  restoreRequestProc := ClearScreen;
END ResetToDefaultRestoreProc;


PROCEDURE SetRestoreRequestProc( restoreProc : PROC);
  (* Allows user to specify a proc that will be called when Repertoire
    wants to do restore screen but can't for some reason.
    This proc should take action so screen is redrawn when appropriate.
  *)
BEGIN
	IF NOT termProcInstalled THEN
  	OvlTermProc.Install( ResetToDefaultRestoreProc);
		termProcInstalled := TRUE;
	END;
  restoreRequestProc := restoreProc;
END SetRestoreRequestProc;


BEGIN  (* module GraphText *)
	termProcInstalled := FALSE;
  nSavedProcs := 0;
  useRepertoireColors := TRUE;
  SetCursorColor( DefaultCursorColor);
  SetEmphasisColor( DefaultEmphasisColor);
  SetPixelOffset( 0, 0);
  BigSets.InitSet( ReturnOrEsc);
  BigSets.AppendSet( ReturnOrEsc, "{27,13}" );
  ResetToDefaultRestoreProc;
END GraphText.
(* CRC = 51031;104 03 05 07 48 24 *)