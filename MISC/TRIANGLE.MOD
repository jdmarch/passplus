MODULE Triangle;
(*
System:     
Last Edit:  March 19, 1989 8:23 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Make a pretty triangle

Revision History:
  March 19, 1989 - created
*)
FROM RamFont IMPORT
  GraphicsMode, ClearScreen, SetPoint, Xmax, Ymax;
FROM Random IMPORT
  Randomize, RandomCard;
FROM Keyboard IMPORT KeyPressed, Read;
FROM Delay IMPORT Delay;
IMPORT Parameter, InOut;

TYPE
  Point =
    RECORD
      x,y : CARDINAL;
    END; (* record  *)
VAR
  corner : ARRAY [0..2] OF Point;
  dot : Point;
  delay, bot, top, top2, i : CARDINAL;
  ch : CHAR;

BEGIN (* module Triangle *) 
  Randomize;
  Parameter.CardBetween("Delay (0 to 1000): ", delay, 0, 1000);
  Parameter.CardBetween("RatioTop (1 to 80)     : ", top,     1, 80);
  Parameter.CardBetween("RatioBot (Top+1 to 81) : ", bot, top+1, 81);
  top2 := bot - top;
  GraphicsMode(TRUE, TRUE);

  (* define corners of triangle. *)
  corner[0].x := 0;
  corner[0].y := 0;
  corner[1].x := Xmax;
  corner[1].y := 0;
  corner[2].x := Xmax DIV 2;
  corner[2].y := Ymax;

  dot.y := RandomCard(Ymax);
  dot.x := Xmax DIV 2;

  LOOP
    REPEAT
      SetPoint(dot.x, dot.y);
      WITH corner[ RandomCard(3)] DO
        dot.x := (top2*dot.x + top*x) DIV bot;
        dot.y := (top2*dot.y + top*y) DIV bot;
      END; (* with corner *)
      Delay( INTEGER(delay));
    UNTIL KeyPressed();
    Read(ch);
    Read(ch);
    IF ch=33C THEN
      EXIT;
    END; (* if ch=33C *)
  END; (* loop  *)

  GraphicsMode(FALSE, FALSE);
  FOR i:= 1 TO 25 DO
    InOut.WriteLn;
  END; (* for i:= *)

END Triangle. (* module *)

