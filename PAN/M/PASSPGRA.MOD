IMPLEMENTATION MODULE PassPGraph;
(*
Copyright (c) Delta Software, 1991-1997. All rights reserved.
System:     Pass Plus.
Last Edit:  March 20, 1997 7:44 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Print Pass graphic screen.

Revision History:
  June 1, 1991 - extracted from smoopr1.
  December 27, 1992 - use simplified PassError.PleaseWait1,2.
  April 2, 1993 - convert from Hercules to VGAGraphics modules.
  November 12, 1993 - change confirmation prompt to last line of screen.
    Print software registration info at top of page.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  January 28, 1995 - use new EnvironUtils.GetDateTimeStr.
  February 25, 1995 - use new module PrintIO instead of StringIO.
  February 27, 1995 - Changes to YesNo Message-- PauseKeyProcess before
    asking YesNo, so that PrintScreen can be called from non-key process
    if desired. Also use DTMonitor to ask the YesNo question, instead of
    doing it directly here. Rename PrintDateTime to PrintHeader.
    Check for Break after PrintHeader.
  March 20, 1997 - increase left margin from 5 to 7 chars
*)

IMPORT SYSTEM;
IMPORT StrEdit, EnvironUtils, M2Strings, ScrnUtl1, DspFiles, KbdInput;
IMPORT Colors, VGAPrint, VGAGraphics, Printers, PrintIO, KeyProcess, Break2;
IMPORT PassError, PassOptions, PassBegEnd, PassColor, DTMonText;


PROCEDURE PrintEol;
BEGIN 
  PrintIO.StringEOL( "");
END PrintEol; 


PROCEDURE PrintString( str : ARRAY OF CHAR);
BEGIN 
  PrintIO.String( str);
END PrintString;


PROCEDURE PrintHeader;
  CONST
    LeftMargin = "       ";
  VAR
    dateTimeStr : ARRAY [0..30] OF CHAR;
BEGIN 
  PrintEol; PrintEol;
  PrintString( LeftMargin ); PrintString( PassBegEnd.register1); PrintEol;
  PrintString( LeftMargin ); PrintString( PassBegEnd.register2); PrintEol;

  EnvironUtils.GetDateTimeStr( TRUE, dateTimeStr);
  PrintString( LeftMargin ); PrintString( dateTimeStr);
  PrintEol; PrintEol;
  PrintEol; PrintEol;
END PrintHeader; 


PROCEDURE ConfirmPrint() : BOOLEAN;
  (**** Better, ConfirmPrint should be exported and called from key process. *)
  VAR
    msg1 : ARRAY [0..60] OF CHAR;      (* for printer name (dynamic) *)
    printerName : ARRAY [0..Printers.PNameMax] OF CHAR;
    saveBack, saveFore : Colors.AColor;
    confirm : BOOLEAN;
BEGIN
  saveBack := VGAGraphics.GetBackground();
  saveFore := VGAGraphics.GetForeground();
  DTMonText.SavePromptLine;
  Printers.GetPrinterName( PassOptions.OPT.printer, printerName );
  M2Strings.Concat( "         Print graphics screen to printer ", printerName,
                    msg1);
  KeyProcess.PauseKeyProcess;
  confirm := DTMonText.YesOrNo( msg1);
  KeyProcess.ResumeKeyProcess;
  VGAGraphics.SetBackground(saveBack);
  VGAGraphics.SetForeground(saveFore);
  DTMonText.RestorePromptLine;
  RETURN confirm;
END ConfirmPrint;



PROCEDURE PrintScreen;
  (* prints current screen under the current date and time *)
BEGIN 
  IF ConfirmPrint() THEN
    PrintIO.Reset;
    PrintHeader;
    IF Break2.BreakHasHappened THEN
      PrintIO.Reset;
      PrintIO.NewPage;
      Break2.BreakHasHappened := TRUE;   (* leave on for user to detect. *)
    ELSIF NOT PrintIO.Failed() THEN
      VGAPrint.PrintScreen( PassOptions.OPT.printer );
    END;
  END;
END PrintScreen; 

END PassPGraph. (* implementation module *)
(* CRC = 41918; 97 03 20 19 44 36 *)
