MODULE ColorTst;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  September 1, 1993 3:57 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test color contrast between 2 colors on VGA
  One command line parameter = VGA mode.

Revision History:
  September 1, 1993 - new
*)
IMPORT InitLogitech, DebugPMD;
IMPORT Terminal, MathLib0;
IMPORT VGAGraphics, Key, KbdInput, Parameter;
IMPORT StrConv, StrEdit2;
CONST 
  Spacing = 8;
  NPoints = VGAGraphics.Xmax DIV Spacing;
  Plus = ORD("+");
  Minus= ORD("-");
  Space= ORD(" ");

TYPE
  Points =  ARRAY [0..NPoints] OF CARDINAL;

VAR
  vgaMode : CARDINAL;
  array1, array2 : Points; 
  i, keynum : CARDINAL;
  ch : CHAR;
  color0, color2, color3, color1 : CARDINAL;
  str2, str3, str1, names : ARRAY [0..80] OF CHAR;

PROCEDURE Func( i : INTEGER) : CARDINAL;
  VAR
    x : REAL;
    int : INTEGER;
BEGIN (* procedure Func *)
  x := 200.0 * MathLib0.sin( MathLib0.real(i) * (3.14 * 2.0 / 800.0));
  int := MathLib0.entier( x) + 300;
  RETURN CARDINAL(int);
END Func; (* procedure *)

PROCEDURE Graph( arr : Points; color : CARDINAL);
  VAR
    i : CARDINAL;
BEGIN (* procedure Graph *)
  VGAGraphics.SetForeground( CHR(color));
  VGAGraphics.StartNewCurve;
  FOR i := 0 TO NPoints DO
    VGAGraphics.DrawLineTo( i * Spacing, arr[i]);
  END; (* for i *)
END Graph; (* procedure *)



BEGIN (* module ColorTst *) 
  Terminal.WriteLn; 
  REPEAT
    Terminal.WriteLn; Terminal.WriteString( 
    "Enter decimal mode number for your Super-VGA graphics, 800x600, 16 color.");
    Terminal.WriteLn; Parameter.CardBetween( 
      "If unknown, try 106 and 41, then 22, 83, 84, 88, 91, 98, 112, 121 : ",
      vgaMode, 22, 127);
  UNTIL VGAGraphics.SetModeNumber( CHR(vgaMode));
  WHILE Terminal.KeyPressed() DO Terminal.Read( ch); END;
  Terminal.WriteLn; Terminal.WriteLn; Terminal.WriteString(
  "Press any key to begin. If image does not appear, press Escape key.");
  Terminal.WriteLn; Terminal.Read( ch);

  FOR i := 0 TO NPoints DO
    array1[i] := Func( i * Spacing * 4);
    array2[i] := Func( -INTEGER(i * Spacing * 5));
  END; (* for i *)

  color0 := ORD(VGAGraphics.Black);
  color1 := 1;
  color2 := 1;
  color3 := 1;
  VGAGraphics.GraphicsMode( TRUE);
  VGAGraphics.DisplayOn( TRUE);
  LOOP
    VGAGraphics.SetBackground( CHR(color0));
    VGAGraphics.ClearScreen;

    VGAGraphics.SetForeground( CHR(15-color0));
    VGAGraphics.TextHoriz(0,0, 
"Escape = Quit.  Colors: Space = background. +/- = grid.  Up/Down = curve1. Left/Right = curve2.");

    StrConv.CardinalToStr( color1, 4, str1);
    StrConv.CardinalToStr( color2, 4, str2);
    StrConv.CardinalToStr( color3, 4, str3);
    StrEdit2.Concat4( "Current color values are: ", str1, str2, str3, names);
    VGAGraphics.TextHoriz(0,40, names);
    VGAGraphics.SetForeground( CHR(color1));
    FOR i := 0 TO VGAGraphics.Ymax BY 50 DO
      VGAGraphics.HorizLine( 0, VGAGraphics.Xmax, i);
    END; (* for i *)
    Graph( array1, color2);
    Graph( array2, color3);
    keynum := KbdInput.KeyHit(KbdInput.AnyKeyNum);
    CASE keynum OF
        Key.Up :  
          color2 := (color2 + 1) MOD 16
      | Key.Down :
          color2 := (color2 + 15) MOD 16
      | Key.Right:
          color3 := (color3 + 1) MOD 16
      | Key.Left :
          color3 := (color3 + 15) MOD 16
      | Plus :
          color1 := (color1 + 1) MOD 16
      | Minus:
          color1 := (color1 + 15) MOD 16
      | Space:
          color0 := 15 - color0;

      | Key.Escape:
          VGAGraphics.TextMode;
          VGAGraphics.DisplayOn(TRUE);
          EXIT;
    END; (* case keynum *)
  END; (* loop  *)
    
END ColorTst. (* module *)
(* CRC = 27518; 93 09 01 15 57 04 *)

