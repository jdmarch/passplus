MODULE SVGA07;
(*
System:     
Last Edit:  September 4, 1996 5:13 PM 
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

IMPORT VGAPrint;
FROM Printers IMPORT hp100, hp150, hp300, epsonFX;
FROM Colors IMPORT AColor, 
  Black,Blue,Green,Cyan,Red,Magenta,Brown,LightGrey,DarkGrey,
  LightBlack,LightBlue,LightGreen,LightCyan,LightRed,LightMagenta,
  Yellow,BrightWhite;
CONST
  CC = 17C;                  (* Vertical cursor inversion color. *)
  MaxCurs = 16;

VAR
  handles : ARRAY [1..MaxCurs] OF CARDINAL;

PROCEDURE Beep;
BEGIN (* procedure Beep *)
  Sounds.Sound(1000);
  Delay.Delay(300);
  Sounds.NoSound;
END Beep; (* procedure *)

PROCEDURE Wait;
  VAR
    ch : CHAR;
BEGIN (* procedure Wait *)
  REPEAT
  UNTIL Keyboard.KeyPressed();
  Keyboard.Read(ch);
END Wait; (* procedure *)


PROCEDURE TestSetPoint;
  VAR
    x,y, lastx : CARDINAL;
BEGIN (* procedure TestSetPoint *)
  FOR y := 0 TO 599 DO
    SetForeground(  CHR((y DIV 37+1) MOD 16));
    FOR x := 0 TO 799 DO
      SetPoint(x, y);
    END; (* for y *)
    SetForeground( 1C);
    SetPoint(y,y);
  END; (* for y *)

END TestSetPoint; (* procedure *)


PROCEDURE TestVert;
  VAR
    x,y, lastx : CARDINAL;
BEGIN (* procedure TestVert *)
  FOR x := 0 TO 799 DO
    SetForeground(  CHR((x DIV 50+1) MOD 16));
    VertLine(x,0,599);
  END; (* for x *)
  SetForeground( Magenta);
  FOR x := 0 TO 299 DO
    VertLine(x,x,2*x);
  END; (* for y *)
END TestVert; (* procedure *)


PROCEDURE TestHoriz;
  VAR
    x,y, lastx : CARDINAL;
BEGIN (* procedure TestHoriz *)
  FOR x := 1 TO 2 DO
    FOR y := 0 TO 599 DO
      SetForeground(  CHR((y DIV 37+x) MOD 16));
      HorizLine(0,799,y);
    END; (* for y *)
  END; (* for x *)
END TestHoriz; (* procedure *)


PROCEDURE TestShortHoriz;
  VAR
    x,y, x2, i : CARDINAL;
BEGIN (* procedure TestShortHoriz *)
  SetBackground( BrightWhite);
  ClearScreen;
  Wait;
  FOR i := 1 TO 5 DO
    x := 0;
    x2 := 0;
    REPEAT
      SetForeground(  CHR((x2 + i) MOD 15));
      FOR y := 0 TO 599 DO
        HorizLine(x,x2, y);
      END; (* for y *)
      x := x2 + 1;
      x2 := x + x MOD 23;
    UNTIL x2 > 799;
  END; (* for i *)
END TestShortHoriz; (* procedure *)


PROCEDURE TestHorizSkew;
  VAR
    x,y, x2 : CARDINAL;
BEGIN (* procedure TestHorizSkew *)
  SetForeground(  1C);
  FOR x := 0 TO 399 DO
    HorizLine(x,2*x,x);
  END; (* for x *)
END TestHorizSkew; (* procedure *)



PROCEDURE TestLine;
  (* This test has 1.44 (2 + DELT/R) million pixels. times (1+1/R) *)
  (* when DELT divides R divides 300 *)
  CONST 
    R  = 300;
    DELT = 5;
    MULT = 1 + ((R DIV 300) * 2); (* is 1, except when R hits 300, is 3 *)
    XC = 400;
    YC = 300;
    YMAX = YC + R - (R DIV 300);          (* -1 only when R = 300 *)
    REPS=3;                (* normally 1 *)
  VAR
    i,j,x,y : CARDINAL;
    Lcolor  : AColor;
BEGIN (* procedure TestLine *)
  (* First the overhead pass: *)
  Beep;
  FOR i := 1 TO 3 DIV MULT * REPS DO
  FOR j := 1 TO 30000 DIV R * MULT * DELT DIV R DO
    (* one pass of 4 color test has 32 R^2/DELT + 16R pixels *)
    (* times (1+1/R) *)
    (* when DELT divides R *)
    FOR Lcolor := 2C TO 5C DO
      SetForeground(  Lcolor);
      FOR x := XC-R TO XC+R BY DELT DO
      END; (* for x *)
      FOR y := YC-R TO YMAX BY DELT DO
      END; (* for y *)
      FOR x := XC+R TO XC-R BY -DELT DO
      END; (* for x *)
      FOR y := YC+R TO YMAX BY -DELT DO
      END; (* for y *)
    END; (* for color *)
  END; (* for j *)
  END; (* for i *)
  Beep; Beep;Beep;
  Delay.Delay(3000);

  Beep;
  FOR i := 1 TO 3 DIV MULT * REPS DO
  FOR j := 1 TO 30000 DIV R * MULT * DELT DIV R DO
    (* one pass of 4 color test has 32 R^2/DELT + 16R pixels *)
    (* times (1+1/R) *)
    (* when DELT divides R *)
    FOR Lcolor := 2C TO 5C DO
      SetForeground(  Lcolor);
      (* Draw test lines in every orientation: *)
      FOR x := XC-R TO XC+R BY DELT DO
        DrawLine( x,YC-R, XC,YC);
      END; (* for x *)
      FOR y := YC-R TO YMAX BY DELT DO
        DrawLine(  XC+R, y, XC, YC);
      END; (* for y *)
      FOR x := XC+R TO XC-R BY -DELT DO
        DrawLine( x,YMAX, XC,YC);
      END; (* for x *)
      FOR y := YMAX TO YC-R BY -DELT DO
        DrawLine(  XC-R, y, XC, YC);
      END; (* for y *)
    END; (* for color *)
  END; (* for j *)
  END; (* for i *)
  Beep; Beep;Beep;
END TestLine; (* procedure *)


PROCEDURE TestLinesDif1;
  (* Test that cases dyabs =1, dxabs=1 work ok. *)
  VAR
    x,y : CARDINAL;
BEGIN (* procedure *)
  FOR x := 0 TO 598 DO
    SetForeground(  CHR(x MOD 16));
    DrawLine(300,x, x, x+1);
  END;
  Wait;

  FOR x := 1 TO 599 DO
    SetForeground(  CHR(x MOD 16));
    DrawLine(300,x, x, x-1);
  END;
  Wait;

  FOR y := 0 TO 598 DO
    SetForeground(  CHR(y MOD 16));
    DrawLine(y, 300, y+1, y);
  END;
  Wait;

  FOR y := 1 TO 599 DO
    SetForeground(  CHR(y MOD 16));
    DrawLine(y,300, y-1, y);
  END;
  Wait;
END TestLinesDif1; (* procedure *)


PROCEDURE TestCurs;
  VAR
    x : CARDINAL;
BEGIN (* procedure TestCurs *)
  FOR x := 0 TO 700 DO
    DrawCursor(handles[1], 0,x, 0, Ymax, CC);
    DrawCursor(handles[2], Xmax,Xmax-x, 0, Ymax, CC);
    Delay.Delay(5);
  END; (* for x *)
  Wait;
  FOR x := 0 TO 599 DO
    DrawCursor(handles[1], 0,0, x, Ymax, CC);
    Delay.Delay(5);
  END; (* for x *)
  Wait;
END TestCurs; (* procedure *)

PROCEDURE TestClearBox;
  VAR
    x, y : CARDINAL;
BEGIN (* procedure  *)
  FOR x := 0 TO 90 BY 5 DO
    SetBackground(CHR(x MOD 16));
    ClearRectangle(x, x+9, 6 * x, 6 * (x + 9));
    Delay.Delay(100);
  END; (* for x *)
END TestClearBox; (* procedure *)

PROCEDURE TestBasics;
  (* tests SetPoint, Horiz & Vert  *)
BEGIN (* procedure TestBasics *)
  TestSetPoint;
  TestVert;
  TestHoriz;
  TestShortHoriz;
  TestHorizSkew;
END TestBasics; (* procedure *)


PROCEDURE FancyTest;
BEGIN (* procedure FancyTest *)
  TestClearBox;
  TestCurs;
  SetBackground(DarkGrey);
  ClearScreen;
  TestLine;
  TestCurs;
  TestClearBox;
  SetBackground(Magenta);
  ClearScreen;
END FancyTest; (* procedure *)

PROCEDURE TestClearRows;
  VAR
    y : CARDINAL;
BEGIN (* procedure TestClearRows *)
  SetBackground( BrightWhite);
  ClearScreen;
  FOR y := 0 TO 500 BY 119 DO
    SetBackground(CHR( y MOD 15));
    ClearPixelRows( y, y + 118);
  END; (* for y *)
END TestClearRows; (* procedure *)


PROCEDURE TestHorizCombo;
BEGIN (* procedure TestHorizCombo *)
  TestHoriz;
  TestShortHoriz;
  TestHorizSkew;
  Wait;
  ClearScreen;
  TestHorizSkew;
  Wait;
END TestHorizCombo; (* procedure *)


PROCEDURE TestCursorColors;
  VAR
    color : AColor;
    y : CARDINAL;
BEGIN (* procedure TestCursorColors *)
  FOR y := 0 TO 599 DO
    SetForeground(  CHR((y DIV 37) MOD 16));
    HorizLine(0,799,y);
  END; (* for y *)
  FOR color := 1C TO 17C DO
    DrawCursor( handles[ORD(color)], 
                ORD(color)*50, ORD(color)*50,0,Ymax, color);
  END; (* for color *)
END TestCursorColors; (* procedure *)

PROCEDURE TestText;
  VAR
    ch : ARRAY [1C..177C] OF CHAR;
    i : CHAR;
    y : CARDINAL;
BEGIN (* procedure TestText *)
  FOR i := 1C TO 177C DO
    ch[i] := CHR(ORD(i)+32);
  END; (* for i *)
  SetForeground( Blue);
  FOR y := 13 TO 599 BY 14 DO
    TextHoriz( y,y, ch);
  END; (* for y *)
END TestText; (* procedure *)

PROCEDURE FillText( c : CHAR);
BEGIN (* procedure FillText *)
  SETREG(ES, 0B800H);
  SETREG(DI, 0);
  SETREG(CX, 8000);
  SETREG(AX,c);
  CODE( 0FCH);            (* cld *)
  CODE( 0F3H,0AAH);       (* rep stosb *)
END FillText; (* procedure *)

PROCEDURE TestTextGraphicsOverlap;
  PROCEDURE TextThenGraph( c : CHAR);
  BEGIN (* procedure TextThenGraph *)
    TextMode;
    FillText(c);
    Delay.Delay(1000);
    DisplayOn( TRUE);
    Wait;

    GraphicsMode(FALSE);
    Delay.Delay(1000);
    DisplayOn( TRUE);
    Wait;
  END TextThenGraph; (* procedure *)

  PROCEDURE TestColor( c : AColor);
  BEGIN (* procedure TestColor *)
    SetBackground(c);
    ClearScreen;
    TextThenGraph(0C);
    TextThenGraph(377C);
  END TestColor; (* procedure *)

BEGIN (* procedure TestTextGraphicsOverlap *)
  TestColor( Black);
  TestColor( BrightWhite);
END TestTextGraphicsOverlap; (* procedure *)


PROCEDURE MarkY;
  (* horiz lines to calibrate Y pixels. *)
  VAR
    y : CARDINAL;
BEGIN (* procedure MarkY *)
  SetForeground(Black);  
  FOR y := 0 TO 599 BY 5 DO
    HorizLine(0,799,y);
  END; (* for y *)
  SetForeground(LightRed);  
  FOR y := 0 TO 599 BY 25 DO
    HorizLine(0,799,y);
  END; (* for y *)
END MarkY; (* procedure *)


PROCEDURE TestContrast;
  (* determine that the only good contrast (one bit vs black) is green. *)
  VAR
    str : ARRAY [0..40] OF CHAR;

BEGIN (* procedure TestContrast *)
  str := "This is a test, this is only a test.";
  SetBackground(Black);
  SetForeground(Green);
  TextHoriz(0,20,str);
  SetForeground(Blue);
  TextHoriz(0,40,str);
  SetForeground(Red);
  TextHoriz(0,60,str);
END TestContrast; (* procedure *)


PROCEDURE TestGetPixRow( color : AColor);
VAR
  x, y : CARDINAL;
BEGIN (* procedure TestGetPixRow *)
  SetBackground(color);
  ClearScreen;
  Delay.Delay(1000);
  FOR y := 10 TO 470 BY 30 DO
    SetBackground( CHR(y DIV 30));
    ClearPixelRows(y,y+29);
  END; (* for y *)
  SetBackground(color);
  DisplayOn(TRUE);
  VGAPrint.PrintScreen(ORD(hp100));
END TestGetPixRow; (* procedure *)


PROCEDURE Borders;
  VAR
    y : CARDINAL;
BEGIN (* procedure Borders *)
  SetBackground(BrightWhite);
  ClearScreen;
  SetForeground(LightGrey);
  DrawLine(Xmax, 0,        Xmax,     Ymax);
  SetForeground(Green);
  DrawLine(0,0,            Xmax,     Ymax);
  SetForeground(Black);
  DrawLineTo(              0,        Ymax);
  SetForeground(Red);
  DrawLineTo(              0,        0);
  SetForeground(Yellow);
  DrawLineTo(              Xmax,     0);
  SetForeground(DarkGrey);
  DrawLineTo(              0,        Ymax);
END Borders; (* procedure *)


PROCEDURE TestPrint;
  VAR
    str : ARRAY [0..60] OF CHAR;
BEGIN (* procedure TestPrint *)
  Borders;
  ClearRectangle( 10,20,1,20);
  str := "PASS PLUS Test screen. The truth will make us free.";
  TextHoriz(100,20, str);
  DisplayOn(TRUE);
  VGAPrint.PrintScreen(ORD(hp150));
END TestPrint; (* procedure *)

PROCEDURE TestDots;
  VAR
    x : CARDINAL;
BEGIN (* procedure TestDots *)
  SetForeground(Black);
  HorizLine(0,Xmax, 100);
  SetForeground(Brown);
  FOR x := 0 TO Xmax BY 2 DO
    SetPoint(x,200);
    SetPoint(x,300);
  END; (* for x *)
  SetForeground(DarkGrey);
  FOR x := 0 TO Xmax BY 2 DO
    SetPoint(x,400);
    SetPoint(x,500);
  END; (* for x *)
(*  VGAPrint.PrintScreen(ORD(hp100));*)
END TestDots; (* procedure *)


PROCEDURE TestSaveRows;
  VAR
    str : ARRAY [0..60] OF CHAR;
BEGIN (* procedure TestSaveRows *)
  SetBackground( LightRed);
  ClearScreen;
  TestText;
  TestClearBox;
  Wait;
  SavePixelRows(20, 100);
  SetBackground( Red);
  ClearPixelRows(20, 100);
  str := "This is a test this is only a test. If this were...";
  TextHoriz( 20, 60, str);
  Wait;
  RestorePixelRows;
  Wait;
END TestSaveRows; (* procedure *)

PROCEDURE TestZigZag;
  (* compare the time that it takes to make a dense zig-zag pattern *)
  (* like a fast sine wave, with simple connect the points vs with *)
  (* waiting till a pixel fills up. *)
  (* 59 lines of "beta"; +/- 4 pixels amplitude, 4000 samps/screen,
     8 samps/cycle, takes 11.9 sec (1.2 sec OH + 10.7 in VGAGraph), the
     first crude way, and 5.1 sec (3.1 sec OH  + 2.0 in VGAGraph), the
     smart way.
  *)
  CONST
    BIG = 3;
    INT = 2;
  VAR
    x, yc, dy,ddy, lastx, lasty, thisx, thisy, midy, smally, bigy : INTEGER;
BEGIN (* procedure TestZigZag *)
  Delay.Delay(1000);
  ClearScreen;
  Beep;
  FOR yc := 10 TO 599 BY 10 DO
    StartNewCurve;
    dy := 0;
    ddy := INT;
    FOR x := 0 TO 4000 DO
      DrawLineTo(x DIV 6, yc + dy);
      dy := dy + ddy;
      IF dy > BIG THEN
        ddy := -INT;
      ELSIF dy < -BIG THEN
        ddy := INT;
      END; (* if dy *)
    END; (* for x *)
  END; (* for y *)
  Beep;Beep;Beep;
  Wait;
  ClearScreen;
  Beep;
  FOR yc := 10 TO 599 BY 10 DO
    StartNewCurve;
    lastx := -1;
    dy := 0;
    ddy := INT;
    FOR x := 0 TO 4000 DO
      thisx := x DIV 6;
      thisy := yc + dy;

      IF lastx = thisx THEN
        IF thisy > bigy THEN
          bigy := thisy;
        ELSIF thisy < smally THEN
          smally := thisy;
        END; (* if yc *)
      ELSE
        (* new x coord *)
        IF lastx >= 0 THEN
          midy := (lasty + thisy) DIV 2;
          IF midy > bigy THEN
            bigy := midy;
          ELSIF midy < smally THEN
            smally := midy;
          END; (* if midy *)
          VertLine(lastx, smally, bigy);
        ELSE
          midy := thisy;
        END; (* if lastx *)
        smally := midy;
        bigy   := midy;
      END; (* if lastx *)
      lastx := thisx;
      lasty := thisy;

      dy := dy + ddy;
      IF dy > BIG THEN
        ddy := -INT;
      ELSIF dy < -BIG THEN
        ddy := INT;
      END; (* if dy *)
    END; (* for x *)
  END; (* for y *)
  Beep;Beep;Beep;
  Wait;
END TestZigZag; (* procedure *)




VAR
  dumbool : BOOLEAN;
  x, y : CARDINAL;
  staticMem : ARRAY [0..10000] OF CHAR;
  i : CARDINAL;

BEGIN (* module *) 
  OvlTermProc.Init( staticMem, 10, 10, 10);
  VGAGraphics.Init;
  IF NOT SetModeNumber(CHR(06AH)) THEN
    HALT;
  END;
  FOR i := 1 TO MaxCurs DO
    IF NOT VGAGraphics.NewCursorHandle( handles[i]) THEN
      HALT;
    END;
  END;
  GraphicsMode(TRUE);
  DisplayOn(TRUE);
  ClearScreen;

  (* The bug may be that a vertical line which begins on a non-white pixel
    may not be black except at that starting pixel.
  *)
  SetForeground( Yellow);
  DrawLine(0,0, 500,500);
  HorizLine(0, 500, 400);
  SetForeground(Blue);
  FOR i := 100 TO 200 DO
    VertLine(i, i, 300);
    VertLine(i, 400, 599);
  END;
  Wait;



  (***
  TestBasics;
  TestLinesDif1;
  TestLine;
  TestHoriz;
  TestCurs;
  TestSetPoint;
  TestClearRows;
  TestClearBox;
  TestVert;
  TestHorizCombo;
  TestCursorColors;
  TestTextGraphicsOverlap;
  MarkY;

  TestGetPixRow(Green);
  TestGetPixRow(Red);
  TestGetPixRow(Blue);
  TestGetPixRow(BrightWhite);
  VGAPrint.PrintScreen(ORD(hp100));
  VGAPrint.PrintScreen(ORD(hp150));
  VGAPrint.PrintScreen(ORD(hp300));
  VGAPrint.PrintScreen(ORD(epsonFX));
  TestDots;
  TestSaveRows;
  ClearScreen;
  Borders;
  VGAPrint.PrintScreen(ORD(hp150));
  ***)

(*  TestZigZag;*)
END SVGA07. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)

