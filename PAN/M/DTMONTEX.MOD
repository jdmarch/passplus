IMPLEMENTATION MODULE DTMonText;
(*
Copyright (c) Delta Software, 1993-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  February 27, 1995 11:21 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Manages text I/O on oscilloscope (monitor) graphic screen.

Revision History:
  November 12, 1993 - new - extracted from DigScope.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  February 27, 1995 - Add Save/RestorePromptLine. Add global yPixelOffset,
    and eliminate global promptExtraLine (use promptRow uniformly now).
*)
IMPORT M2Strings, StrConv;
IMPORT Colors, VGAGraphics, GraphText, PassColor;

VAR
  normalForeground, normalBackground : Colors.AColor;
  yPixelOffset : CARDINAL; (* used when compute ypix from positive rownum *)
  promptRow    : CARDINAL; (* actual text row for ReadString etc (1+). *)


PROCEDURE PixelsPerTextRows( nRows : CARDINAL) : CARDINAL;
  (* How many vertical pixels in nRows rows of text? *)
BEGIN
  RETURN nRows * VGAGraphics.CharHeight;
END PixelsPerTextRows;

  
PROCEDURE RecordNormalColors;
  (* Call after normal screen colors have been established: remembers them
    and re-establishes them after each call below.
  *)
BEGIN
  normalBackground := VGAGraphics.GetBackground();
  normalForeground := VGAGraphics.GetForeground();
END RecordNormalColors;


PROCEDURE ComputePixRowsForTextLine( textLine : INTEGER; 
                                     VAR top, bottom : CARDINAL);
  (* local proc *)
BEGIN
  IF textLine = 0 THEN HALT END;
  IF textLine > 0 THEN
    bottom := CARDINAL(textLine) * VGAGraphics.CharHeight + yPixelOffset - 1;
  ELSE
    bottom :=  VGAGraphics.Ymax + (textLine + 1) * VGAGraphics.CharHeight;
  END;
  top := bottom + 1 - VGAGraphics.CharHeight ;
END ComputePixRowsForTextLine;


PROCEDURE DrawExtraLine( row : INTEGER; string : ARRAY OF CHAR);
  (* If row is positive, writes string at that row of screen.
    Row MAY NOT BE ZERO.
    If row is negative, writes string at that row relative to bottom of
    screen. E.G. -1 writes on bottom row of screen. Space must have been
    reserved via an initial parameter in SpecifyPanelBorders.
    Does not change any colors.
  *)
  VAR
    top, bottom : CARDINAL;
BEGIN
  ComputePixRowsForTextLine( row, top, bottom);
  VGAGraphics.ClearPixelRows( top, bottom);
  VGAGraphics.TextHoriz( VGAGraphics.CharWidth, bottom, string);
END DrawExtraLine;


PROCEDURE SetPromptLineNum( whichLine : INTEGER);
  (* Specify which line of the screen should be used for prompts in
    all remaining procedures.
    Row MAY NOT BE ZERO.
    If row is positive, writes string at that row of screen.
    If row is negative, writes string at that row relative to bottom of
    screen. E.G. -1 writes on bottom row of screen. Space must have been
    reserved via an initial parameter in SpecifyPanelBorders.
  *)
  VAR
    topPix, botPix : CARDINAL;
BEGIN 
  IF whichLine > 0 THEN
    promptRow := whichLine;
  ELSE
    promptRow := VGAGraphics.MaxCharRow + 1 + whichLine;
  END;
  yPixelOffset := 0;         (* because it's used in next line: *)
  ComputePixRowsForTextLine( whichLine, topPix, botPix);
  yPixelOffset := topPix MOD VGAGraphics.CharHeight;
  GraphText.SetPixelOffset( VGAGraphics.CharWidth, yPixelOffset);
  GraphText.SetCursorColor( PassColor.InputLineCursor );
  GraphText.SetEmphasisColor( PassColor.MenuEmphasis );
END SetPromptLineNum; 


PROCEDURE InputPrompt( VAR prompt : ARRAY OF CHAR; VAR nextCol : CARDINAL);
BEGIN 
  VGAGraphics.SetBackground( PassColor.InputLineBg);
  VGAGraphics.SetForeground( PassColor.InputLineFg);
  DrawExtraLine( promptRow, prompt);
  nextCol := M2Strings.Length( prompt) + 1;
END InputPrompt; 



PROCEDURE NormalColors;
BEGIN
  VGAGraphics.SetBackground( normalBackground);
  VGAGraphics.SetForeground( normalForeground);
END NormalColors;


PROCEDURE ReadCardinal
          (     prompt       : ARRAY OF CHAR;    (* in *)
            VAR num          : CARDINAL;         (* in/out *)
                width        : CARDINAL          (* in *)
          )                  : BOOLEAN;          (* out - user entered *)
  (* Display the prompt and the current value of the number. *)
  (* If num = MAX(CARDINAL) then no initial value is displayed. *)
  (* Allows user to edit the number, returns new value. *)
  (* Returns TRUE if user entered a number, FALSE if user did not. *)
  VAR
    numstr : ARRAY [0..10] OF CHAR;
    col : CARDINAL;
    ok  : BOOLEAN;
BEGIN 
  InputPrompt( prompt, col);
  IF num = MAX(CARDINAL) THEN
    numstr := "           ";
  ELSE
    StrConv.CardinalToStr( num,  width, numstr);
  END; (* if num *)
  ok := GraphText.ReadNumeric( numstr, col, promptRow, width, 0) AND
        StrConv.StrToCardinal( numstr, 0, num);
  NormalColors;
  RETURN ok;
END ReadCardinal; 


PROCEDURE ReadReal
          (     prompt       : ARRAY OF CHAR;    (* in *)
            VAR num          : REAL;             (* in/out *)
                width        : CARDINAL;         (* in *)
                decimals     : CARDINAL          (* in *)
          )                  : BOOLEAN;          (* out - user entered *)
  (* Display the prompt and the current value of the number. *)
  (* If num < 0 then no initial value is displayed. *)
  (* Allows user to edit the number, returns new value. *)
  (* Returns TRUE if user entered a number, FALSE if user did not. *)
  VAR
    numstr : ARRAY [0..19] OF CHAR; (* can't be bigger: bug in NumInput. *)
    col : CARDINAL;
    ok  : BOOLEAN;
BEGIN 
  InputPrompt( prompt, col);
  IF num < 0.0 THEN
    numstr := "                   ";
  ELSE
    StrConv.RealToStr( num,  decimals, width, numstr);
  END; (* if num *)
  ok := GraphText.ReadNumeric( numstr, col, promptRow, width, decimals) AND
        StrConv.StrToReal( numstr, 0, num);
  NormalColors;
  RETURN ok;
END ReadReal; 

  
PROCEDURE ReadString
          (     prompt       : ARRAY OF CHAR;    (* in *)
            VAR str          : ARRAY OF CHAR;    (* in/out *)
                width        : CARDINAL          (* in *)
          )                  : BOOLEAN;          (* out - user entered *)
  (* Display the prompt and the current value of the string. *)
  (* Allows user to edit the string, returns new value. *)
  (* Field width displayed is the maximum length of str. *)
  (* Returns TRUE if user entered a string, FALSE if user did not. *)
  VAR
    col : CARDINAL;
    ok  : BOOLEAN;
BEGIN 
  InputPrompt( prompt, col);
  ok := GraphText.ReadString( str, col, promptRow, width);
  NormalColors;
  RETURN ok;
END ReadString; 


PROCEDURE WritePromptWithEmphasis( prompt : ARRAY OF CHAR); (* in *)
  (* First character in prompt is skipped. Whenever it occurs after that, *)
  (* it is skipped and the following character is emphasized. *)
BEGIN 
  DrawExtraLine( promptRow, " "); (* clears line *)
  GraphText.WriteStringWithEmphasis( prompt, 2, promptRow);
END WritePromptWithEmphasis; 


PROCEDURE YesOrNo( prompt : ARRAY OF CHAR) : BOOLEAN;
  (* Ask prompt, followed by "? (Respond Y or N)". Return answer. *)
  VAR
    nextCol : CARDINAL;
    response : BOOLEAN;
    ch : CHAR;
BEGIN 
  ch := " ";
  InputPrompt( ch, nextCol);
  response := GraphText.YesOrNo( prompt, nextCol, promptRow);
  NormalColors;
  RETURN response;
END YesOrNo; 
  

PROCEDURE PromptMessage( prompt : ARRAY OF CHAR);
  (* displays message on prompt line but does not wait for an answer. *)
  VAR
    dumCol : CARDINAL;
BEGIN 
  InputPrompt( prompt, dumCol);
  NormalColors;
END PromptMessage; 


PROCEDURE SavePromptLine;
  (* Must be matched with RestorePromptLine. Cannot be nested. *)
  VAR
    topPix, botPix : CARDINAL;
BEGIN
  ComputePixRowsForTextLine( promptRow, topPix, botPix);
  VGAGraphics.SavePixelRows(  topPix, botPix);
END SavePromptLine;


PROCEDURE RestorePromptLine;
  (* Must be matched with SavePromptLine. *)
BEGIN
  VGAGraphics.RestorePixelRows;
END RestorePromptLine;


BEGIN
  yPixelOffset := 0;
END DTMonText. (* implementation module *)
(* CRC = 05328; 95 02 27 11 21 16 *)


