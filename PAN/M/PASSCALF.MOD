IMPLEMENTATION MODULE PassCalFiles;
(*
Copyright (c) Delta Software, 1995-1998. All rights reserved.
System:     PASS PLUS
Last Edit:  October 1, 1998 10:04AM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Manage the Calibration report files, which were created
  by PASSDBU CAL.

Revision History:
  February 25, 1995 - new
  February 27, 1995 - new page after control break.
  September 30-October 1, 1998 - different help frames for AC and DC calib files
    (partly motivated by the fact that browser can only show 1 screen of help).
*)
IMPORT StrEdit, VWindows;
IMPORT Browser, Environ2, PrintIO, PassError, Break2;
IMPORT PassTypes, DTConfig, DTChannels, DTPanSpecs;

CONST
  CalFileExtension = ".CAL";
  BrowseHelpFrameNameAC = "CalibReadHelpAC";
  BrowseHelpFrameNameDC = "CalibReadHelpDC";


PROCEDURE ReadOrPrint( print : BOOLEAN);
  VAR
    chan : PassTypes.ChannelRange;
    CHT  : DTChannels.ChannelTempInfoType;
    dumbool : BOOLEAN;
    pPanSpec : DTPanSpecs.PanSpecPtrType;
BEGIN
  IF NOT DTConfig.Restore() OR NOT DTChannels.Restore() THEN
    RETURN;
  END;
  IF print THEN
    PrintIO.Reset;
  END;
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH *)
      IF OCH.inUse AND OCH.doAnalysis THEN
        DTChannels.GetChanTemp( chan, CHT);
        Environ2.RemoveExtension( CHT.analFileName);
        StrEdit.Append( CHT.analFileName, CalFileExtension);
        IF print THEN
          LOOP
            PassError.PleaseWait2( "Printing calibration report file ",
                                       CHT.analFileName);
            PrintIO.File( CHT.analFileName);
            PrintIO.NewPage;
            IF NOT PrintIO.Failed() THEN
              EXIT;
            END;
            IF PassError.AskYesNo( "Try again to print?", "") THEN
              PrintIO.Reset;
              PrintIO.NewPage;
            ELSE
              IF Break2.BreakHasHappened THEN
                PrintIO.Reset;
                PrintIO.NewPage;
              END;
              DTChannels.DisposeChanTemp;
              RETURN;
            END;
          END; (* loop  *)
        ELSIF DTPanSpecs.Restore() AND
              DTPanSpecs.GetSpecPtr( chan, pPanSpec)
        THEN
          IF pPanSpec^.PSP.DCsignal THEN
            dumbool := Browser.Browse( CHT.analFileName,
                                       BrowseHelpFrameNameDC,
                                       Browser.NeedStart);
          ELSE
            dumbool := Browser.Browse( CHT.analFileName,
                                       BrowseHelpFrameNameAC,
                                       Browser.NeedStart);
          END; (* if *)
          VWindows.ClearScreen;
        END;
      END;
    END;
  END; (* for *)
  DTChannels.DisposeChanTemp;
END ReadOrPrint;


PROCEDURE Read;
  (* Assumes that a group has been used. Lets user read its files. *)
BEGIN
  ReadOrPrint( FALSE);
END Read;


PROCEDURE Print;
  (* Assumes that a group has been used. Lets user print its files. *)
BEGIN
  ReadOrPrint( TRUE);
END Print;


END PassCalFiles.
(* CRC = 04606; 98 10 01 10 05 14 *)