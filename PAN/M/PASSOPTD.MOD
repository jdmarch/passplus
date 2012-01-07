IMPLEMENTATION MODULE PassOptDialog;
(*
Copyright (c) Delta Software, 1990-2005. All rights reserved.
System:     Pass Plus  (Passover overlay)
Last Edit:  October 25, 2005
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Controls the option sub-menu selection screen.  From here, the user can
  choose whether to set Authorization Level or Printer Settings.
  This module is only part of the PASSOVER overlay, so changes in it
  do not lead to massive relinking of the PASS system.

Revision History:
  December 11, 1990 - mbc.  Created.
  December 13, 1990 - mbc.  Add Printer choice support.
  December 14-16, 1990 - mbc.  Printer and Authorization level menus return to
    OptionsMenu; land on current printer setting.
  December 17, 1990 - mbc.  Convert to use Goto's instead of choices in
    printer selection menu.
  December 18, 1990 - mbc.  Bugs in printer selection.
  December 19, 1990 - mbc.  Support QUIT option for Option menu.
  March 17, 1991 - remove MainFrame parameter. Leave options as soon
    as one is set (don't stay in Options submenu.)
  April 5, 1991 - add record level .OPT in PassOptions.
  December 21, 1992 - remove unused imports; add ForeignFile processing.
    Streamline code.
  December 29, 1992 - Use blank, not empty string, for NONE foreign type.
    Cancel any pending setups if change foreign type.
  January 5, 1993 - Use constant NotForeign for default.
  April 5, 1993 - add Display option processing, including TestVideo.
    Add CheckOptions.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  April 12, 1996 - adapt to small param change in TextHoriz.
  May 27, 1996 - use GraphText, so message box will display correctly
    (e.g. if control-break during printing).
  August 13, 1997 - before quitting, backup mailbox file if options changed.
  July 7-8, 1999 - extract proc SetUserAuthorizeLevel to new module
    PassAuthorization for additional use in PDSMain.
	January 26-27, 2004 - support saving test graphics screen to BMP.
		Remove support for multiple displays (only support XGA now).
		Don't call obsolete module Displays; instead just
		VGAGraphics.Init. Change print screen from Alt+P to Ctrl+P.
	October 25, 2005 - Stopgap: hard code access to 2 foreign file types
		based on user registration (in procedure SetForeign).
		**** Should be based on specific access codes in registration file, less
		*** maintenance overhead.
		*** Also should be based on actual foreign file codes, not menu letters.
*)
(* PMI *)
IMPORT ControlUtils, DspFiles, InputManager, PosUtils, ScrnTypes, ListUtils,
  M2Strings, Speaker, KbdInput, StrEdit;
(* JM *)
IMPORT Printers, StrEdit2, Colors, VGAGraphics, VGAPrint, GraphText, PassError,
	Frames2;
(* Pass *)
IMPORT PassTypes, PassOptions, DTConfig, PassColor, PassBegEnd, PassAuthorization;
FROM PassOptions IMPORT OPT;

VAR
  interrupted : BOOLEAN;

PROCEDURE NotifyScreenDirty;
BEGIN
  interrupted := TRUE;
END NotifyScreenDirty;


PROCEDURE ChooseSubOptions;
  (* Display a screen that allows user to select categories of options. *)
  (* Does not in itself set any options, except perhaps to default values. *)
  VAR
    nextFrame, returnFrame : ScrnTypes.AFrameName;
    changeMade : BOOLEAN;

  PROCEDURE ReadMenu( frameName : ARRAY OF CHAR);
  BEGIN (* procedure ReadMenu *)
    DspFiles.ReadFrame( DspFiles.MainFrame^.FromFile, DspFiles.MainFrame,
                        frameName);
  END ReadMenu; (* procedure *)

  PROCEDURE ControlMenu( startAt : CARDINAL);
  BEGIN (* procedure ControlMenu *)
    InputManager.ControlFrame( DspFiles.MainFrame, startAt, "",TRUE, nextFrame);
    returnFrame := nextFrame;
  END ControlMenu; (* procedure *)

  PROCEDURE CompareFrameName( name : ARRAY OF CHAR) : BOOLEAN;
  BEGIN (* procedure CompareFrameName *)
    RETURN PosUtils.Equal( returnFrame, name);
  END CompareFrameName; (* procedure *)

  PROCEDURE SaveOptions;
  BEGIN
    PassOptions.OptionsToMailBox;
    changeMade := TRUE;
  END SaveOptions;

  PROCEDURE SetPrinter;
    (* Drives the "Printer Choices" screen, which lets user set printer *)
  BEGIN (* procedure SetPrinter *)
    ReadMenu( "PrinterChoices" );
    (* set the field that gets landed on *)
    ControlMenu( OPT.printer);
    (* process name that came back - ESC should give CANCEL *)
    IF (NOT CompareFrameName( "CANCEL" ))   THEN
      IF Printers.CheckPrinterName( returnFrame, OPT.printer )  THEN
        SaveOptions;
      ELSE
        HALT;       (* names in .EDT don't match those in Printers *)
      END; (* if Printers.CheckPrinterName *)
    END; (* if NOT *)
  END SetPrinter; (* procedure *)


  PROCEDURE SetForeign;
    (* drives the Options Settings screen to return desired foreign type. *)
    VAR
      codeSeq : CARDINAL;       (* sequence among foreign types. *)
      foreignCodes : ARRAY [0..100] OF CHAR;
      aCode : PassOptions.ForeignFileType;
			exclusions : ARRAY [0..20] OF CHAR;
		PROCEDURE ExcludeIfNot( protectedCode, permittedUser : ARRAY OF CHAR);
		BEGIN
			IF NOT PosUtils.Present( permittedUser, PassBegEnd.register1) AND
			   NOT PosUtils.Present( "han Mar", PassBegEnd.register1) (* Jonathan March *)
			THEN
				StrEdit.Append(exclusions, protectedCode);
			END; (* if *)
		END ExcludeIfNot;
  BEGIN (* procedure SetForeign *)
    ReadMenu( "ForeignFileChoice");
    (* To start the menu with cursor positioned on existing setting, *)
    (* we need to look up the existing setting in the in-frame data string. *)
    ListUtils.GetStr( DspFiles.MainFrame^.DataList, 1, foreignCodes);
    codeSeq := 1;            (* blank means none, which is first. *)
    IF NOT PosUtils.IsBlank(OPT.foreignFile) THEN
      (* look for the present code in the list of foreign filetype codes. *)
      LOOP
        IF NOT StrEdit2.ExtractToDelimiter( foreignCodes, ",", aCode) THEN
          codeSeq := 1;
          OPT.foreignFile := PassOptions.NotForeign;
          SaveOptions;
          EXIT;
        END;
        IF PosUtils.Equal(aCode, OPT.foreignFile) THEN
          EXIT;
        END;
        INC(codeSeq);
      END; (* loop  *)
    END; (* if NOT *)
		exclusions := "";
		ExcludeIfNot("F","win Fei"); (* Grass-Telefactor TWIN  - Feinberg *)
		ExcludeIfNot("D",".C. Gi"); (* Grass Gamma - Gillin *)
		Frames2.ExcludeMenuKeys( DspFiles.MainFrame, exclusions);

    ControlMenu(codeSeq);
    IF NOT CompareFrameName( "CANCEL") THEN
      IF CompareFrameName( "NONE") THEN
        returnFrame := PassOptions.NotForeign;
      END; (* if CompareFrameName *)
      IF NOT CompareFrameName( OPT.foreignFile) THEN
        (* changing foreign file type, so need to unset any pending *)
        (* setup. *)
        DTConfig.TurnSwitch( FALSE);
        M2Strings.Assign( returnFrame, OPT.foreignFile);
        SaveOptions;
      END; (* if NOT *)
    END; (* if NOT *)
  END SetForeign; (* procedure *)


  PROCEDURE TestVideo;
    (* Display test pattern. *)
    VAR
      fore, back : Colors.AColor;
      msg : ARRAY [0..80] OF CHAR;
			key : CARDINAL;
			filename : PassTypes.LongFileName;
		CONST
			CtrlP = ORD("P")-ORD("A") + 1;
			CtrlS = ORD("S")-ORD("A") + 1;

    PROCEDURE DrawBox( x1, x2, y1, y2 : CARDINAL);
    BEGIN (* procedure DrawBox *)
      VGAGraphics.HorizLine(x1,x2,y1);
      VGAGraphics.HorizLine(x1,x2,y2);
      VGAGraphics.VertLine(x1,y1,y2);
      VGAGraphics.VertLine(x2,y1,y2);
    END DrawBox;


  BEGIN (* procedure TestVideo *)
		VGAGraphics.Init;
    VGAGraphics.GraphicsMode(TRUE);
    GraphText.SetGraphicText;
    GraphText.SetRestoreRequestProc( NotifyScreenDirty);
    fore := VGAGraphics.GetForeground();
    back := VGAGraphics.GetBackground();
    VGAGraphics.SetBackground( PassColor.TestBg);
    VGAGraphics.ClearScreen;
    VGAGraphics.SetForeground( PassColor.TestBox);
    DrawBox(0, VGAGraphics.Xmax, 0, VGAGraphics.Ymax);

    VGAGraphics.SetForeground( PassColor.TestDiags);
    VGAGraphics.DrawLine(0,0, VGAGraphics.Xmax, VGAGraphics.Ymax);
    VGAGraphics.DrawLine(VGAGraphics.Xmax, 0, 0, VGAGraphics.Ymax);
    VGAGraphics.SetForeground( PassColor.TestText );
    msg := "Press Ctrl+P to print screen, Ctrl+S to save screen, or any other key to continue";
    VGAGraphics.TextHoriz(
			((VGAGraphics.ScreenWidthChars - M2Strings.Length(msg)) DIV 2) * VGAGraphics.CharWidth,
			VGAGraphics.Ymax DIV 2,
			msg);
    Speaker.Delay(50);
    VGAGraphics.DisplayOn( TRUE);
    interrupted := FALSE;
		LOOP
    	key := KbdInput.KeyHit( KbdInput.AnyKeyNum);
			IF key = CtrlP THEN
      	VGAPrint.PrintScreen( OPT.printer)
			ELSIF key = CtrlS THEN
				filename := "PASSTEST";
				IF NOT VGAGraphics.SaveToBMP(filename) THEN
					PassError.Beep;
					EXIT;
				END;
			ELSE
				EXIT;
			END;
			IF interrupted THEN
				EXIT;
			END;
		END;
    VGAGraphics.SetForeground( fore);
    VGAGraphics.SetBackground( back);
    VGAGraphics.TextMode;
    GraphText.RestoreTextText;
    Speaker.Delay(50);
    VGAGraphics.DisplayOn( TRUE);
  END TestVideo;


BEGIN (* procedure ChooseSubOptions *)
  nextFrame := "OptionsMenu";
  changeMade := FALSE;

  LOOP
    ControlUtils.FrameSeqReturn( DspFiles.MainFrame, nextFrame );
    returnFrame := nextFrame;
    nextFrame := "OptionsMenu";
    (* process what comes back *)
    IF CompareFrameName("OptionsSetAuthLevel") THEN
      PassAuthorization.SetUserAuthorizeLevel( DspFiles.MainFrame);
      changeMade := TRUE;
    ELSIF CompareFrameName("OptionsSetPrinter") THEN
      SetPrinter;
    ELSIF CompareFrameName("OptionsTestGraphics") THEN
      TestVideo;
    ELSIF CompareFrameName("OptionsSetForeign") THEN
      SetForeign;
    ELSIF CompareFrameName("QuitOptions") THEN
      IF changeMade THEN
         PassBegEnd.BackupMailbox;
      END; (* if *)
      RETURN;
    END; (* if CompareFrameName *)
  END; (* loop  *)
END ChooseSubOptions; (* procedure *)


PROCEDURE CheckOptions;
  (* Validates the existing options, and sets defaults when invalid. *)
  (* This is here, not in PassOptions, to avoid extra imports into *)
  (* PassOptions. *)
  VAR
    dumBool : BOOLEAN;
BEGIN (* procedure CheckOptions *)
  (* Validate printer setting (defaults if not valid): *)
  dumBool := Printers.SetPrinter( PassOptions.OPT.printer,
                             PassOptions.OPT.printer );
END CheckOptions; (* procedure *)


END PassOptDialog. (* implementation module *)
(* CRC = 62519;105 10 25 22 33 32 *)