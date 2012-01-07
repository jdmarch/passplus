MODULE XGA01;
(*
System:
Last Edit:  January 21, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Experimenting with XGA 1024 x 768 x 256 color

Revision History:
 November 8, 2003 - just clear pixel rows.


*)
FROM SYSTEM IMPORT SETREG, GETREG, CODE, ES,DS,DI,CX,DX,AX,BX,SI, SWI;
IMPORT RTSMain;

IMPORT XGABegEnd; (* This is here to prevent a mysterious failure during shutdown. *)
IMPORT OvlTermProc;
IMPORT Keyboard;
IMPORT M2Strings, StrEdit2, StrConv;
IMPORT DiagLog;

IMPORT VGAGraphics;
FROM VGAGraphics IMPORT DrawLine, SetPoint, HorizLine, VertLine,
  SetForeground, SetBackground, ClearScreen, DisplayOn,
  TextHoriz, TextMode, GraphicsMode, DrawCursor, DrawLineTo,
  ClearPixelRows, ClearRows, InvertPixelRows, CountNonBlankPixels,
  SavePixelRows, RestorePixelRows, StartNewCurve,
  ClearRectangle, SetModeNumber, Ymax, Xmax;

FROM Colors IMPORT AColor,
  Black,Blue,Green,Cyan,Red,Magenta,Brown,LightGrey,DarkGrey,
  LightBlack,LightBlue,LightGreen,LightCyan,LightRed,LightMagenta,
  Yellow,BrightWhite;
CONST
  CC = 17C;                  (* Vertical cursor inversion color. *)
  MaxCurs = 16;
	xq = 256;
	xm = 511;
	xt = 768;
	xh = 1023;
	yq = 192;
	ym = 383;
	yh = 767;

VAR
  handles : ARRAY [1..MaxCurs] OF CARDINAL;

VAR
  staticMem : ARRAY [0..10000] OF CHAR;
	saveSeq : CARDINAL;
	filename : ARRAY [0..10] OF CHAR;

PROCEDURE Wait;
  VAR
    ch : CHAR;
		dumbool : BOOLEAN;
BEGIN (* procedure Wait *)
	LOOP
  	REPEAT
  	UNTIL Keyboard.KeyPressed();
  	Keyboard.Read(ch);
		IF CAP(ch)="Q" THEN
			RTSMain.Terminate(RTSMain.Normal);
		END;
		IF CAP(ch)="S" THEN
			INC(saveSeq);
			StrEdit2.CardinalToZeroStr(saveSeq,5, filename);
			dumbool := VGAGraphics.SaveToBMP(filename)
		ELSE
			EXIT;
		END;
	END;

END Wait; (* procedure *)


PROCEDURE TestMode();
  VAR
    msg : ARRAY [0..80] OF CHAR;
    y : CARDINAL;
BEGIN (* procedure TestMode *)
  IF NOT SetModeNumber() THEN
    HALT;
  END;
  GraphicsMode(TRUE);
(*  Wait;*)
  ClearScreen;
  DisplayOn(TRUE);
  Wait;

  SetBackground( Red);
	ClearScreen;
	Wait;

	(*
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
	*)

		(* DEBUGGING ONLY *************************************************************************
		IF (count = 0) OR (count > 0FFF0H) THEN
			count := 0FFF0H
	  ELSE
			DEC(count)
		END; (* if *)
		FOR ii := offset TO offset + count DO
			IF ii MOD 1024 MOD 14 < 2 THEN
				VideoArray[ii] := 0C;
			ELSIF bank < 3 THEN
				VideoArray[ii] := CHR( (ii MOD 1024 DIV 14) MOD 32);
			ELSE
				VideoArray[ii] := CHR( (ii MOD 1024 DIV 14) MOD 64 + (bank DIV 3)*72 - 40);
			END; (* if *)
		END; (* for *)
		*******************************************************************************************)




(*  Wait;*)
END TestMode;

PROCEDURE NextColor( VAR color1 : AColor );
BEGIN
	color1 := VAL(AColor, (ORD(color1)+1) MOD (ORD(MAX(AColor))+1));
END NextColor;

PROCEDURE Diagonal;
BEGIN
	SetForeground(LightGreen);
	FOR j := 0 TO ym DO
		SetPoint(j,ym-j);
		SetPoint(j,ym+j);
	END; (* for *)
END Diagonal;

PROCEDURE WaitClear(  );
BEGIN (* procedure WaitClear *)
	Wait;
	ClearScreen;
END WaitClear;


PROCEDURE CheckNonBlank( y, expected : CARDINAL );
	VAR
		counted : CARDINAL;
		countedStr : ARRAY [0..5] OF CHAR;
		expectedStr : ARRAY [0..5] OF CHAR;
BEGIN (* procedure CheckNonBlank *)
	counted := CountNonBlankPixels(y,0,95);
	IF counted # expected THEN
		StrConv.CardinalToStr(expected,5,expectedStr);
		StrConv.CardinalToStr(counted,5,countedStr);
		HorizLine(1*8,96*8-1,y);
		TextHoriz(800, 400, expectedStr);
		TextHoriz(900, 400, countedStr);
		Wait;
	END;
END CheckNonBlank;

VAR
	color, color1 : AColor;
	i,j,k,x,y : CARDINAL;
	ii,jj,kk : INTEGER;
	msg : ARRAY [0..150] OF CHAR;
	cursor1 : CARDINAL;
	pixrow : VGAGraphics.PixelRow;
	bits : BITSET;

BEGIN (* module *)
	saveSeq := 0;
  OvlTermProc.Init( staticMem, 10, 10, 10);
	OvlTermProc.Install( XGABegEnd.ShutDownAtEnd);
	DiagLog.Init("XGA01.LOG");

	SetBackground(BrightWhite);

  VGAGraphics.Init;
  IF NOT SetModeNumber() THEN
    HALT;
  END;

	GraphicsMode(TRUE);
  ClearScreen;
	msg := " At each pause, press S to save to BMP file, Q to quit, or any other key to continue.";
	TextHoriz(160,300,msg);
	DisplayOn(TRUE);
	Wait;
  ClearScreen;

	FOR y := 1 TO 764 BY 7 DO
		VertLine(y,  1,y)
	END;
	CheckNonBlank(0,0);
	FOR y := 764 TO 1 BY -7  DO
		CheckNonBlank(y, (764-y) DIV 7 + 1);
	END; (* for *)

	M2Strings.Concat(
"abcdefghijklmnopqrstuvwxyz ABCDEFGHIJKLMNOPQRSTUVWXYZ 01234567890 !@#$%^&*()_-+=`~;':,./<>?\|",
" abcdefghijklmnopqrstuvwxyz ABCDEFGHIJKL", msg);
  FOR i := 0 TO 15 DO
		FOR color := MIN(AColor) TO AColor(ORD(MAX(AColor))) DO
			SetBackground(VAL(AColor, (ORD(color) + i) MOD 16));
			ClearRectangle( ORD(color)*8,ORD(color)*8 + 7, i*48, i*48 + 47);
		END;
	END;
(*	Wait;*)
	InvertPixelRows(0,316,BrightWhite);
	InvertPixelRows(0,308,BrightWhite);
	Wait;
	IF NOT VGAGraphics.NewCursorHandle(cursor1) THEN
		HALT;
	END;
	FOR i := 0 TO yh  DO
		DrawCursor(cursor1, i DIV 2,xh - i DIV 2, i,i, BrightWhite);
	END; (* for *)
	FOR i := 0 TO xh  DO
		DrawCursor(cursor1, i,i, i DIV 4, yh - i DIV 4, BrightWhite);
	END; (* for *)
	ClearScreen;

	SetBackground(Green);
  SetForeground(Red);
	FOR j := 0 TO yh DO
		DrawLine(0,ym,xh,j);
	END; (* for *)
(*  Wait;*)
	ClearScreen;

	FOR j := 0 TO xh DO
		DrawLine(xm,0,j,yh);
	END; (* for *)
(*  Wait;*)
	ClearScreen;

	FOR j := 0 TO xh BY 10 DO
		DrawLine(xm,0,j,yh);
	END; (* for *)
(*  Wait;*)
	ClearScreen;

	FOR j := 0 TO xh BY 10 DO
		DrawLine(xm,yh,j,0);
	END; (* for *)
(*  Wait;*)

	(* Test borderlines slightly skewed. *)
	FOR j := 0  TO 4 DO
		ClearScreen;
		DrawLine(j,0,xh,j);
		DrawLineTo(xh-j,yh);
		DrawLineTo(0,yh-j);
		DrawLineTo(j,0);
	  (* Wait; *)
	END; (* for *)

	FOR j := 1 TO 1 DO
  	ClearScreen;
		FOR k := 1 TO 54 DO
			TextHoriz(k*2 + j,k*14,msg);
		END;
		DisplayOn(TRUE);
	END; (* for *)
  Wait;

	SetForeground(Yellow);
	FOR j := 0 TO 100 DO
		VGAGraphics.GetPixelRow(j, pixrow);
		ClearPixelRows(j,j);
		x := 0;
		FOR i := 0 TO VGAGraphics.ScreenWidthChars-1 DO
			bits := BITSET(ORD(pixrow[i]));
			FOR k := 7 TO 0 BY -1 DO
				IF k IN bits THEN
					SetPoint(x,j);
				END;
				INC(x);
			END; (* for *)
		END; (* for *)
	END; (* for *)
	Wait;

	FOR k := 0 TO 767 DO
		SetForeground(Red);
		SetPoint(k,k);
		SetForeground(Yellow);
		SetPoint(k+(1024-768),k);
	END;
  Wait;

	SetForeground(BrightWhite);
	DrawLine(80,30, 167,30);
	DrawLineTo(167,600);
	DrawLineTo(80,600);
	DrawLineTo(80,30);
	color1 := Red;
	FOR jj := -5 TO 5 DO
		NextColor(color1);
		SetBackground(color1);
		ClearRectangle(50,70,100,200);
		VGAGraphics.VertScrollCols(10,20,30,600,jj*10);
(*		Wait;*)
	END; (* for *)
	Wait;

	FOR j := 1 TO 1 DO
		SavePixelRows(0,13);
		ClearRows(0,1); (* clear top text row. *)
		Wait;
		RestorePixelRows;
	END; (* for *)
	Wait;
	ClearRows(20,1);
	Wait;

	ClearRectangle(0,127, yh-5, yh);
	FOR j := 1 TO 5 DO
		VGAGraphics.VertScrollCols(0,127, 0, yh, 1)
	END; (* for *)
  ClearScreen;
	Wait;

	SetBackground(Green);
  ClearScreen;

	SetForeground(BrightWhite);
	VertLine(0,0,767);
	VertLine(1023,0,767);
	SetForeground(Magenta);
	HorizLine(0,2,500);
	FOR j := 1 TO 1 DO
		FOR k := 0 TO 767 BY 1 DO
			HorizLine(1, 1022, k);
		END; (* for *)
	END;
  Wait;
  ClearScreen;

	FOR j := 1 TO 0 DO
		FOR k := 0 TO 1023 DO
			VertLine(k, 0,767);
		END; (* for *)
	END;
  Wait;
 	SetBackground(BrightWhite);
  ClearScreen;

	SetForeground(Green);
	DrawLine(xm,ym,xh,0);
	SetForeground(Blue);
	DrawLine(xm,ym,xq,yh);
	SetForeground(Magenta);
	DrawLine(xm,ym,xq,0);
	SetForeground(BrightWhite);
	HorizLine(xm-1,xm+1,ym-1);
	HorizLine(xm-1,xm+1,ym);
	HorizLine(xm-1,xm+1,ym+1);
	SetForeground(Red);
	FOR j := ym TO yh BY 10 DO
		DrawLine(xm,ym,xh,j);
	END; (* for *)
  Wait;
	ClearScreen;

	FOR j := 1 TO 1 DO
		DrawLine(0,yh, xh,0)
	END;
  Wait;
	ClearScreen;
	FOR j := 1 TO 1 DO
		DrawLine(0,0, xh,yh)
	END;
  Wait;
	ClearScreen;

	color1 := Red;
	FOR k := 1 TO 1 DO
		NextColor(color1);
		SetForeground(color1);
		FOR j := 0  TO 1023 DO
			DrawLine(j,0, xh, (xh-j) DIV 2);
			DrawLine(xh-j,yh, 0, yh-(xh-j) DIV 2);
		END;
		NextColor(color1);
		NextColor(color1);
		SetForeground(color1);
		FOR j := 0  TO 256 DO
			DrawLine(0,j, xh, yh-j);
		END;
	END; (* for *)
  Wait;
	ClearScreen;

	color1 := Red;
	FOR k := 1 TO 1 DO
		NextColor(color1);
		SetForeground(color1);
		FOR j := 0  TO 1023 DO
			DrawLine(xh-j,0, 0, (xh-j) DIV 2);
			DrawLine(j,yh, xh, yh-(xh-j) DIV 2);
		END;
		NextColor(color1);
		NextColor(color1);
		SetForeground(color1);
		FOR j := 0  TO 256 DO
			DrawLine(xh,j, 0, yh-j);
		END;
	END; (* for *)
	Wait;
	ClearScreen;

	color1 := Red;
	(* 22 seconds for approx 1024*(1024+768)*105 pixels = c 114 nsec / pixel. *)
	FOR k := 1 TO 20 DO
		NextColor(color1);
		SetForeground(color1);
		FOR j := 0  TO xh DO
			DrawLine(xm,ym,j,0);
		END;
		FOR j := 0  TO yh DO
			DrawLine(xm,ym,xh,j);
		END;
		FOR j := 0  TO xh DO
			DrawLine(xm,ym,xh-j,yh);
		END;
		FOR j := 0  TO yh DO
			DrawLine(xm,ym, 0,yh-j);
		END;
		NextColor(color1);
		NextColor(color1);
	END; (* for *)
	Wait;
	ClearScreen;

	SetForeground(Blue);
	FOR j := ym-2  TO ym+2 DO
		DrawLine(0,ym,j,0);
		DrawLine(0,ym,j,ym+ym);
	END;
	WaitClear;

	Diagonal;
	Wait;
	SetForeground(Red);
	DrawLine(0,ym,ym,0);
	DrawLine(0,ym,ym,ym+ym);
	Wait;
	Diagonal;
	WaitClear;
END XGA01. (* module *)
(* CRC = 99999; 99 99 99 99 99 99 *)