IMPLEMENTATION MODULE GraphEGA;

(*************************************************************************)
(*  Copyright 1987, Dr. Joseph Patlak                                    *)
(*                  Department of Physiology and Biophysics              *)
(*                  University of Vermont                                *)
(*                  Burlington, VT 05405                                 *)
(*                  (802) 656-2552                                       *)
(*                                                                       *)
(*    Permission is granted for the use of this material, in whole or in *)
(*  part, for any educational or non-profit purpose.  Those wishing to   *)
(*  use these programs for commercial purposes should contact the author *)
(*  for permission.                                                      *)
(*                                                                       *)
(*    This work was supported, in part, by grants from the American      *)
(*  Heart Association, and from the National Institutes of Health.       *)
(*  Dr. Patlak is an Established Investigator of the AHA.                *)
(*************************************************************************)

FROM MathLib0 IMPORT real,entier,ln;
FROM RealConversions IMPORT RealToString;
FROM EGADRAW IMPORT Px, Py, line, area, Write, WriteString, clear, dot,
                    AnyLine, circle, PaintColor, color, backgroundColor;
FROM Strings IMPORT Length;
(*FROM PrintArea IMPORT AreaPrint;*)


VAR MinX,MaxX,MinY,MaxY,XPixel,YPixel,XScale,YScale: REAL;
    Cross,XTwoFive,YTwoFive: BOOLEAN;



(*------------------------------------------------------------------------*)
PROCEDURE PWR(I: INTEGER): REAL;
VAR F: REAL;
    J: INTEGER;

BEGIN
  F:=1.0;
  IF I=0 THEN RETURN F
   ELSIF I>0 THEN
      FOR J:=1 TO I DO F:=10.0*F END;
      RETURN F
   ELSE
      FOR J:=1 TO ABS(I) DO F:=10.0*F END;
      RETURN 1.0/F
  END;
END PWR;



(*------------------------------------------------------------------------*)
PROCEDURE TickMarks(Min,Max: REAL; Xaxis: BOOLEAN);
VAR Delta,DeltaTick,FirstTick,LowCyc,Tmp: REAL;
    Order,I: INTEGER;

BEGIN
  Delta:=Max-Min;
  Order:=entier(ln(Delta)/2.302585093);
  DeltaTick:= PWR(Order);
  FirstTick:=real(1+entier(Min/DeltaTick))*DeltaTick;
  IF Min >0.0 THEN LowCyc:=PWR(entier(ln(Min)/2.302585093)) END;
  WHILE Delta/DeltaTick < 4.0 DO
    DeltaTick:=DeltaTick/2.0;
  END;
  Delta:=Delta*Delta;
  Delta:=Max-Min;
  WHILE FirstTick-DeltaTick>Min DO
    FirstTick:=FirstTick-DeltaTick;
  END;
  IF Xaxis THEN
    XTick(Min);
    IF LogX THEN
       IF XTwoFive THEN
         FOR I:=2 TO 9 DO
           Tmp:=real(I)*LowCyc;
           IF Tmp>Min THEN SmallXTick(Tmp) END;
         END;
       END;
       LowCyc:=LowCyc*10.0;
       WHILE LowCyc<=Max DO
         XTick(LowCyc);
         IF XTwoFive THEN
           FOR I:=2 TO 9 DO
             Tmp:=real(I)*LowCyc;
             IF Tmp<=Max THEN SmallXTick(Tmp) END;
           END;
         END;
         LowCyc:=LowCyc*10.0;
       END;
    ELSE
      WHILE FirstTick<=Max DO
        XTick(FirstTick);
        FirstTick:=FirstTick+DeltaTick;
      END;
    END;
    LabelXAxis;
  ELSE
    YTick(Min);
    IF LogY THEN
       IF YTwoFive THEN
         FOR I:=2 TO 9 DO
           Tmp:=real(I)*LowCyc;
           IF Tmp>Min THEN SmallYTick(Tmp) END;
         END;
       END;
       LowCyc:=LowCyc*10.0;
       WHILE LowCyc<=Max DO
         YTick(LowCyc);
         IF YTwoFive THEN
           FOR I:=2 TO 9 DO
             Tmp:=real(I)*LowCyc;
             IF Tmp<=Max THEN SmallYTick(Tmp) END;
           END;
         END;
         LowCyc:=LowCyc*10.0;
       END;
    ELSE
      WHILE FirstTick<=Max DO
        YTick(FirstTick);
        FirstTick:=FirstTick+DeltaTick;
      END;
    END;
    LabelYAxis;
  END;
END TickMarks;
(*------------------------------------------------------------------------*)
PROCEDURE XTick(Position: REAL);
VAR Lable: ARRAY[0..20] OF CHAR;
    OK: BOOLEAN;

BEGIN
  Py:=OriginY;
  IF LogX THEN
    Px:=OriginX+entier(XScale*ln(Position/MinX)/2.302585093 + 0.5);
    IF Position>MinX THEN area(1,Px,Py,1,YLength); END;
  ELSE
    Px:=OriginX+entier((Position-MinX)/XPixel+0.5);
  END;
  line(10,6);
  IF (Position=0.0) AND Cross THEN
      area(255,OriginX+entier((Position-MinX)/XPixel+0.5),OriginY,1,YLength)
  END;
  IF (ABS(Position) >= 1.0) AND (ABS(Position)<10000.0) OR (Position=0.0) THEN
      RealToString(Position,2,8,Lable,OK);
    ELSIF (ABS(Position)<1.0) AND (ABS(Position)>0.01) THEN
      RealToString(Position,4,7,Lable,OK);
    ELSE
      RealToString(Position,-2,10,Lable,OK);
  END;
  Py:=OriginY-25; Px:=Px-40; WriteString(Lable);
END XTick;

(*------------------------------------------------------------------------*)
PROCEDURE YTick(Position: REAL);
VAR Lable: ARRAY[0..20] OF CHAR;
    OK: BOOLEAN;

BEGIN
  Px:=OriginX;
  IF LogY THEN
    Py:=OriginY+entier(YScale*ln(Position/MinY)/2.302585093 + 0.5);
    IF Position>MinY THEN area(1,Px,Py,XLength,1) END;
  ELSE
    Py:=OriginY+entier((Position-MinY)/YPixel+0.5);
  END;
  line(10,4);
  IF (Position=0.0) AND Cross THEN
      area(255,OriginX,OriginY+entier((Position-MinY)/YPixel+0.5),XLength,1);
  END;
  IF (ABS(Position) >= 1.0) AND (ABS(Position)<10000.0) OR (Position=0.0) THEN
      RealToString(Position,2,8,Lable,OK);
    ELSIF (ABS(Position)<1.0) AND (ABS(Position)>0.01) THEN
      RealToString(Position,4,7,Lable,OK);
    ELSE
      RealToString(Position,-2,10,Lable,OK);
  END;
  Px:=OriginX-90; Py:=Py-7; WriteString(Lable);
END YTick;

(*------------------------------------------------------------------------*)
PROCEDURE SmallXTick(Position: REAL);
BEGIN
  Py:=OriginY;
  IF LogX THEN
    Px:=OriginX+entier(XScale*ln(Position/MinX)/2.302585093 + 0.5);
  ELSE
    Px:=OriginX+entier((Position-MinX)/XPixel+0.5);
  END;
  line(5,6);
END SmallXTick;

(*------------------------------------------------------------------------*)
PROCEDURE SmallYTick(Position: REAL);
BEGIN
  Px:=OriginX;
  IF LogY THEN
    Py:=OriginY+entier(YScale*ln(Position/MinY)/2.302585093 + 0.5);
  ELSE
    Py:=OriginY+entier((Position-MinY)/YPixel+0.5);
  END;
  line(5,4);
END SmallYTick;
(*------------------------------------------------------------------------*)
PROCEDURE LabelXAxis;
BEGIN
   Py:=OriginY-42; Px:=OriginX+XLength-8*INTEGER(Length(LabelX));
   WriteString(LabelX);
END LabelXAxis;
(*------------------------------------------------------------------------*)
PROCEDURE LabelYAxis;
VAR i: INTEGER;

BEGIN
   Px:=OriginX-112; Py:=OriginY+YLength;
   FOR i:=0 TO Length(LabelY) DO
    Write(LabelY[i]);
    Px:=Px-8;
    Py:=Py-14;
   END;
END LabelYAxis;
(*------------------------------------------------------------------------*)
PROCEDURE DrawAxes(XMin,XMax,YMin,YMax: REAL);
VAR XCyc,YCyc: REAL;
BEGIN
  MaxX:=XMax; MaxY:=YMax; MinX:=XMin; MinY:=YMin;
  IF (MaxX*MinX<0.0) OR (MaxY*MinY<0.0) THEN
    Cross:=TRUE
  ELSE
    Cross:=FALSE
  END;
  clear;
  area(255,OriginX,OriginY,2,YLength);
  area(255,OriginX,OriginY,XLength,2);
  XPixel:=(MaxX-MinX)/real(XLength);
  YPixel:=(MaxY-MinY)/real(YLength);
  IF LogX THEN
    XCyc:=ln(MaxX/MinX)/2.302585093;
    XScale:=real(XLength)/XCyc;
    IF XCyc<6.0 THEN XTwoFive:=TRUE ELSE XTwoFive:=FALSE END;
  END;
  IF LogY THEN
    YCyc:=ln(MaxY/MinY)/2.302585093;
    YScale:=real(YLength)/YCyc;
    IF YCyc<6.0 THEN YTwoFive:=TRUE ELSE YTwoFive:=FALSE END;
  END;
  TickMarks(MinX,MaxX,TRUE);
  TickMarks(MinY,MaxY,FALSE);
END DrawAxes;


(*------------------------------------------------------------------------*)
PROCEDURE PointAt(X,Y,DevBot,DevTop: INTEGER; Sym: Symbol);
VAR tmp: INTEGER;
    oldcolor: PaintColor;
BEGIN
  CASE Sym OF
    point: dot(X,Y) |
    square:  area(255,X-SymSize,Y-SymSize,2*SymSize,2*SymSize);
             IF NOT Fill THEN
               oldcolor:=color;
               color:=backgroundColor;
               area(255,X-SymSize+1,Y-SymSize+1,2*SymSize-2,2*SymSize-2);
               color:=oldcolor;
             END |
    circular: circle(X,Y,SymSize);
              IF Fill THEN
                tmp:=SymSize;
                WHILE tmp>0 DO
                   circle(X,Y,tmp);
                   DEC(tmp);
                END;
              END   |
    triangle: Px:=X-SymSize; Py:=Y-SymSize DIV 2;
              line(SymSize,1); line(SymSize,7); line(2*SymSize,4);
              IF Fill THEN
                Px:=Px+1; Py:=Py+1;
                tmp:=2*SymSize-3;
                WHILE tmp>0 DO
                  line(tmp,0);
                  tmp:=tmp-2;
                  Px:=Px-tmp-1;
                  Py:=Py+1;
                END;
              END;|
    star: Px:=X-SymSize-1; Py:=Y; line(2*SymSize+1,0);
          Px:=X; Py:=Y-SymSize-1; line(2*SymSize+1,2);
          Px:=X-SymSize-1; Py:=Y-SymSize-1;
               line(2*SymSize+1,1);
          Px:=X-SymSize-1; Py:=Y+SymSize+1;
               line(2*SymSize+1,7) |
      ex: Px:=X-SymSize-1; Py:=Y-SymSize-1; line(2*SymSize+1,1);
          Px:=X-SymSize-1; Py:=Y+SymSize+1; line(2*SymSize+1,7) |
    plus: Px:=X; Py:=Y-SymSize-1; line(2*SymSize+1,2);
          Px:=X-SymSize-1; Py:=Y; line(2*SymSize+1,0)
   END;
   Px:=X; Py:=Y-DevBot; line(DevBot+DevTop,2);
END PointAt;

(*------------------------------------------------------------------------*)
(*------------------------------------------------------------------------*)
(*------------------------------------------------------------------------*)

PROCEDURE Plot(X,Y,Dev: ARRAY OF REAL; NumToPlot: INTEGER; PlotSymbol: Symbol);
VAR i,PlotX,PlotY,PlotDevBot,PlotDevTop,OldX,OldY: INTEGER;
BEGIN
   FOR i:=0 TO NumToPlot-1 DO
     IF LogX THEN
       IF X[i]>=MinX THEN
         PlotX:=OriginX+entier(XScale*ln(X[i]/MinX)/2.302585093 + 0.5);
       ELSE
         PlotX:=OriginX DIV 8
       END;
     ELSE
       PlotX:=OriginX+entier((X[i]-MinX)/XPixel+0.5);
     END;
     IF LogY THEN
       IF Y[i]>=MinY THEN
          PlotY:=entier(YScale*ln(Y[i]/MinY)/2.302585093 + 0.5);
          IF Y[i]-Dev[i]<MinY THEN
             PlotDevBot:=PlotY;
          ELSE
             PlotDevBot:=PlotY-entier(YScale*ln((Y[i]-Dev[i])/MinY)
                                              /2.302585093 + 0.5);
          END;
          PlotDevTop:=entier(YScale*ln((Y[i]+Dev[i])/MinY)
                                     /2.302585093 + 0.5)-PlotY;
          PlotY:=PlotY+OriginY;
       ELSE
          PlotY:=OriginY-2;  PlotDevBot:=0; PlotDevTop:=0;
       END;
     ELSE
       PlotY:=OriginY+entier((Y[i]-MinY)/YPixel+0.5);
       PlotDevBot:=entier(Dev[i]/YPixel+0.5);
       PlotDevTop:=PlotDevBot;
     END;
     PointAt(PlotX,PlotY,PlotDevBot,PlotDevTop,PlotSymbol);
     IF (i>0) AND ConnectPoints THEN AnyLine(OldX,OldY,PlotX,PlotY) END;
     OldX:=PlotX; OldY:=PlotY;
   END;
END Plot;
(*------------------------------------------------------------------------*)


PROCEDURE Curve(DeltaX: REAL; Yval: Yfunc);
VAR i,tmp: REAL;
    PlotX,PlotY,PlotDevBot,PlotDevTop,OldX,OldY: INTEGER;

BEGIN
   i:=MinX;
   WHILE i<=MaxX DO
     IF LogX THEN
       PlotX:=OriginX+entier(XScale*ln(i/MinX)/2.302585093 + 0.5);
     ELSE
       PlotX:=OriginX+entier((i-MinX)/XPixel+0.5);
     END;
     IF LogY THEN
       tmp:=Yval(i);
       IF tmp>=MinY THEN
         PlotY:=OriginY+entier(YScale*ln(tmp/MinY)/2.302585093 + 0.5);
       ELSE PlotY:=OriginY;
       END;
     ELSE
       PlotY:=OriginY+entier((Yval(i)-MinY)/YPixel+0.5);
     END;
     PlotDevTop:=0; PlotDevBot:=0;
     PointAt(PlotX,PlotY,PlotDevBot,PlotDevTop,point);
     IF (i>MinX) AND ConnectPoints THEN AnyLine(OldX,OldY,PlotX,PlotY) END;
     OldX:=PlotX; OldY:=PlotY;
     i:=i+DeltaX;
   END;
END Curve;
(*------------------------------------------------------------------------*)


PROCEDURE Histogram(Y: ARRAY OF REAL; NumToPlot: INTEGER; DeltaX: REAL;
                             BarFill: INTEGER);
VAR i,BarWidth,PlotX,PlotY: INTEGER;
    Xpoint,tmp: REAL;
BEGIN
  Xpoint:=MinX;  BarWidth:=entier(DeltaX/XPixel +0.5)-1;
  IF BarWidth<1 THEN RETURN END;
  FOR i:=0 TO NumToPlot-1 DO
     PlotX:=OriginX+1+entier((Xpoint-MinX)/XPixel+0.5);
     IF LogY THEN
       tmp:=Y[i];
       IF tmp>=MinY THEN
         PlotY:=entier(YScale*ln(tmp/MinY)/2.302585093 + 0.5);
       ELSE PlotY:=0;
       END;
     ELSE
       PlotY:=entier((Y[i]-MinY)/YPixel+0.5);
     END;
     IF PlotY#0 THEN
      IF i=0 THEN
       area(255,PlotX,OriginY+1,BarWidth DIV 2,PlotY);
       IF BarWidth>=4 THEN
         area(BarFill,PlotX+1,OriginY+2,(BarWidth DIV 2)-2,PlotY-2)
       END;
      ELSE
       area(255,PlotX-(BarWidth DIV 2),OriginY+1,BarWidth,PlotY);
       IF (BarWidth>2) AND (PlotY>2) THEN
          area(BarFill,PlotX+1-(BarWidth DIV 2),OriginY+2,BarWidth-2,PlotY-2);
       END;
      END;
     END;
     Xpoint:=Xpoint+DeltaX;
  END;
END Histogram;


(*------------------------------------------------------------------------*)


PROCEDURE PrintPlot;
BEGIN
   (*AreaPrint(OriginX-112,OriginY-42,XLength+112,YLength+60);*)
END PrintPlot;

(*------------------------------------------------------------------------*)
(*------------------------------------------------------------------------*)
BEGIN
  SymSize:=10;
  ConnectPoints:=FALSE;
  LogX:=FALSE;
  LogY:=FALSE;
  Fill:=FALSE;
  OriginX:=120;
  OriginY:=50;
  XLength:=420;
  YLength:=250;
  LabelX:="";
  LabelY:="";
END GraphEGA.

