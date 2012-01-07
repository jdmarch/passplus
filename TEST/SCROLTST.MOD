MODULE test;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  December 8, 1994 3:32 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT DebugPMD, InitLogitech;
IMPORT VGAGraphics, OvlTermProc, KbdInput, PassError;
FROM VGAGraphics IMPORT Xmax, Ymax;

VAR
  static : ARRAY [0..2000] OF CHAR;

PROCEDURE Wait;
  VAR cc : CARDINAL;
BEGIN 
  cc := KbdInput.KeyHit( KbdInput.AnyKeyNum);
END Wait;

PROCEDURE Box( x1, x2, y1, y2 : CARDINAL);
BEGIN
  VGAGraphics.DrawLine( x1, y1, x2, y1);
  VGAGraphics.DrawLineTo( x2, y2);
  VGAGraphics.DrawLineTo( x1, y2);
  VGAGraphics.DrawLineTo( x1, y1);
END Box;

  (* 
    Black         = 00C;     LightBlack    = 10C;
    Blue          = 01C;     LightBlue     = 11C;
    Green         = 02C;     LightGreen    = 12C;
    Cyan          = 03C;     LightCyan     = 13C;
    Red           = 04C;     LightRed      = 14C;
    Magenta       = 05C;     LightMagenta  = 15C;
    Brown         = 06C;     Yellow        = 16C;
    LightGrey     = 07C;     BrightWhite   = 17C;
  *)
CONST
  left  =  30;
  right =  69;
  top   = 100;
  bot   = 400;
VAR
  i : CARDINAL;

BEGIN (* module test *) 
  OvlTermProc.Init( static, 10, 10, 10);
  VGAGraphics.Init;
  VGAGraphics.GraphicsMode( FALSE);
  VGAGraphics.SetBackground( VGAGraphics.BrightWhite);
  VGAGraphics.ClearScreen;
  VGAGraphics.SetBackground( VGAGraphics.Black);
  VGAGraphics.ClearRectangle( left, right, top, bot);
  VGAGraphics.DisplayOn( TRUE);

  VGAGraphics.SetForeground( VGAGraphics.LightMagenta);
  VGAGraphics.DrawLine( 0, 0,    Xmax, Ymax);
  VGAGraphics.DrawLine( 0, Ymax, Xmax, 0);
  Box(0,Xmax, 0,Ymax);

  VGAGraphics.SetForeground( VGAGraphics.LightBlue);
  Box(3, Xmax-3, 3,Ymax-3);
  Box(left*8-20, right*8-20, top+20, bot+20);
  Wait;
  VGAGraphics.VertScrollCols( left-20, right-10, 3, Ymax-3, 3);
  Wait;
  VGAGraphics.VertScrollCols( left-20, right-10, 3, Ymax-3, -3);
  Wait;
  VGAGraphics.VertScrollCols( left+3, right-3, top, bot, -50);
  Wait;
  VGAGraphics.VertScrollCols( left+3, right-3, top, bot, -50);
  Wait;
  VGAGraphics.VertScrollCols( left+3, right-3, top, bot, 100);
  Wait;
  PassError.Beep;
  FOR i := 1 TO 50 DO
    VGAGraphics.VertScrollCols( 0, Xmax, 0, Ymax, 10);
  END;
  PassError.Beep;
END test.
(* CRC = 99999; 99 99 99 99 99 99 *)

