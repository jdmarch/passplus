IMPLEMENTATION MODULE PassColor;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  December 18, 1994 11:11 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Defines colors used in PASS PLUS.
  (excluding smooth color cycle).

Revision History:
  December 17, 1994 - new
  December 18, 1994 - fix typo.
*)
IMPORT Colors;
FROM Colors IMPORT 
  Black, Blue, Green, Cyan, Red, Magenta, Brown, LightGrey,
  DarkGrey, LightBlack, LightBlue, LightGreen, LightCyan,
  LightRed, LightMagenta, Yellow, BrightWhite;

IMPORT OsInterface;


PROCEDURE NormalGraphFg() : Colors.AColor;
  (* Return the default foreground color of graphs *)
BEGIN
  IF OsInterface.CheckCommandLine( "/BLUE") THEN
    RETURN Blue;
  ELSE
    RETURN Black;
  END;
END NormalGraphFg;


PROCEDURE GridContrast( firstColor : Colors.AColor) : Colors.AColor;
  (* given the color of a gridline, return a contrasting grid color.
    Color choice is empirical; at present, is only used when firstColor
    is between MinGrid and MaxGrid.
  *)
BEGIN
  CASE firstColor OF
    LightCyan, Cyan, LightBlue, Blue, Yellow :
    RETURN LightGreen;
  ELSE
    RETURN LightBlue;
  END;
END GridContrast;


END PassColor.
(* CRC = 15315; 94 12 18 23 11 16 *)


