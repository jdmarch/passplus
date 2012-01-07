IMPLEMENTATION MODULE VEditor;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844

  December 13, 1994 - JDM; remove init of elements no longer in Rec.
    Add init of RedrawOnEntry. Change colors to black on white.
    Eliminate VWindows.AWindowHandle.
  December 14, 1994 - eliminate text attributes.
  December 15, 1994 - add Rec.DisplayAndReturn.
  December 18, 1994 - add Entry/ExitPointerColor.
  January 27, 1995 - add TextCol1
 *
 *)

IMPORT MsColors;
IMPORT VWindows;

  PROCEDURE InitEdRec( VAR Rec: AnEdControlRec );
    BEGIN
      Rec.Col1 := 1;
      Rec.Row1 := 1;
      Rec.Col2 := VWindows.EndCol( );
      Rec.Row2 := VWindows.EndRow( );
      Rec.TextRow1 := 1;
      Rec.TextCol1 := 1;
      Rec.CursorCol := 1;
      Rec.CursorRow := 1;
      Rec.ReadOnly := FALSE;
      Rec.ChangeMade := FALSE;
      Rec.RedrawOnEntry := TRUE;
      Rec.DisplayAndReturn := FALSE;
      Rec.MaxLines := 0;
      Rec.EdLastKey := 0;
      Rec.EntryForeColor := MsColors.black;
      Rec.EntryBackColor := MsColors.brightwhite;
      Rec.EntryPointerColor := MsColors.lightred;
      Rec.ExitForeColor := MsColors.black;
      Rec.ExitBackColor := MsColors.brightwhite;
      Rec.ExitPointerColor := MsColors.lightgrey;
    END InitEdRec;


END VEditor.
(* CRC = 35923; 95 01 27 10 48 16 *)
