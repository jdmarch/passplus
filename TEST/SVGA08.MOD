MODULE SVGA08;
(*
System:
Last Edit:  October 21, 1997 3:34 PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Experimenting with VGA 800 x 600 x 16 color.
  This is for testing VGAPrint.

Revision History:
  March 23, 1993 - new SVGA01.
  March 24, 1993 - SVGA02 optimizing VertLine, SetPoint, HorizLine.
  March 24, 1993 - beginning line algorithm; copied from Ferraro, p 520.
  March 25, 1993 - SVGA03. Rewrite Ferraro assembly code.
  March 25, 1993 = SVGA04. Pulling guts out to VGAGraphics.MOD.
  March 30, 1993 - SVGA05 for testing VGAPrint.
  September 4, 1996 - SVGA06 to adapt to changes in VGAGraphics. It runs,
    but some displays seem a little strange; not explored why.
  September 4, 1996 - SVGA07 for testing possible vertical line color bug.
    Most of SVGA06 is not used here.
    No bug found.
  October 21, 1997 - SVGA08 for testing VESA mode 102, based on SVGA07;
    whittling down, no mode change yet.
  11/12/97 - trying mode 102, in progress.

*)
FROM SYSTEM IMPORT SETREG, GETREG, CODE, ES,DS,DI,CX,DX,AX,BX,SI, SWI;
IMPORT DebugPMD;
IMPORT InitLogitech;
IMPORT OvlTermProc;

IMPORT Delay, Keyboard, Sounds;

IMPORT VGAGraphics;
FROM VGAGraphics IMPORT DrawLine, SetPoint, HorizLine, VertLine,
  SetForeground, SetBackground, ClearScreen, DisplayOn,
  TextHoriz, TextMode, GraphicsMode, DrawCursor, DrawLineTo,
  ClearPixelRows,
  SavePixelRows, RestorePixelRows, StartNewCurve,
  ClearRectangle, SetModeNumber, Ymax, Xmax;

FROM Colors IMPORT AColor,
  Black,Blue,Green,Cyan,Red,Magenta,Brown,LightGrey,DarkGrey,
  LightBlack,LightBlue,LightGreen,LightCyan,LightRed,LightMagenta,
  Yellow,BrightWhite;
CONST
  CC = 17C;                  (* Vertical cursor inversion color. *)
  MaxCurs = 16;

VAR
  handles : ARRAY [1..MaxCurs] OF CARDINAL;

PROCEDURE Wait;
  VAR
    ch : CHAR;
BEGIN (* procedure Wait *)
  REPEAT
  UNTIL Keyboard.KeyPressed();
  Keyboard.Read(ch);
END Wait; (* procedure *)

VAR
  staticMem : ARRAY [0..10000] OF CHAR;

PROCEDURE TestMode( mode : CHAR );
  VAR
    msg : ARRAY [0..80] OF CHAR;
    y : CARDINAL;
BEGIN (* procedure TestMode *)
  IF NOT SetModeNumber(mode) THEN
    HALT;
  END;
  GraphicsMode(TRUE);
(*  Wait;*)
  ClearScreen;
  DisplayOn(TRUE);
(*  Wait;*)

  SetForeground( Red);
  DrawLine(0,0, 799,599);
  DrawLine(0,599, 799,0);
  VGAGraphics.SetForeground( Black );
  msg := "Can you read this or is it more nonsense the way we don't like it??";
  VGAGraphics.TextHoriz( VGAGraphics.Xmax DIV 4, VGAGraphics.Ymax DIV 2,
                          msg);
  FOR y := 0 TO 300 BY 20 DO
    DrawLine(0,y, 50,y);
  END; (* for *)
  Wait;
  TextMode;
  ClearScreen;
  DisplayOn(TRUE);
(*  Wait;*)
END TestMode;

BEGIN (* module *)
  OvlTermProc.Init( staticMem, 10, 10, 10);
  VGAGraphics.Init;
  TestMode(177C);
(*  TestMode(177C);*)
(*  TextMode;*)
(*  ClearScreen;*)
(*  DisplayOn(TRUE);*)
(*  Wait;*)
(*  TestMode(CHR(06AH));*)

END SVGA08. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)