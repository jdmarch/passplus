IMPLEMENTATION MODULE PanDialog;
(*
Copyright (c) Delta Software, 1991-1994. All rights reserved.
System:     PASS PLUS
Last Edit:  December 22, 1994 7:21 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Dialog Manager during off-line analysis. This is a concurrent process,
  that permits user to modify the analysis etc while it proceeds.

Revision History:
  February 13-14, 1991 - new. Loosely modelled on DTDialog.
  May 3, 1991 - Set normal colors before ClearScreen.
  December 13, 1994 - VWindows.WindowHandle no longer exists.
  December 22, 1994 - ClearScreen now from VWindows.

  **** Eventually, we should probably extract common elements of this
  ***  and DTDialog into a general BGDialog (background) module.
*)
(* PMI: *)
IMPORT DspFiles, M2Strings, ScrnTypes, ControlUtils, VWindows, ScrnUtl1;

(* JDM: *)
IMPORT KeyProcess;


PROCEDURE DialogManager;
  (* Begin the display and user interaction of the dialog manager. *)
  (* Never returns (part of a concurrent process). *)

  VAR
    NextFrame : ScrnTypes.AFrameName;

  PROCEDURE CheckFrameName( name : ARRAY OF CHAR) : BOOLEAN;
  BEGIN (* procedure CheckFrameName *)
    IF name[0] # NextFrame[0] THEN
      RETURN FALSE;
    ELSE
      RETURN M2Strings.CompareStr(NextFrame, name) = 0;
    END; (* if name *)
  END CheckFrameName; (* procedure *)

BEGIN (* procedure DialogManager *)
  StopRequested := FALSE;
  MonitorActive := FALSE;

  ScrnUtl1.SetNormalColors( DspFiles.MainFrame);
  VWindows.ClearScreen;
  VWindows.SetCursorHeight( 0);
  NextFrame := "AnalDialogMenu";

  LOOP
    IF CheckFrameName( "PanMonitor") THEN
      (**** Later, we will do some fanciness here. *)
    ELSIF CheckFrameName("StopProcessing") THEN
      StopRequested := TRUE;
      KeyProcess.KeyProcessEndsItself;  (*** TRANSFER and never return. ***)
    ELSIF ControlUtils.FrameExists( DspFiles.MainFrame^.FromFile, NextFrame)
    THEN
      ControlUtils.Input( DspFiles.MainFrame, NextFrame); (*** TRANSFER? ***)
    ELSE HALT;                  (* should not get here. *)
    END; (* if CheckFrameName *)
    KeyProcess.WaitForKeyCheck;                           (*** TRANSFER ***)
  END; (* loop  *)
END DialogManager; (* procedure *)


PROCEDURE EndDialogManager;
  (* Unhooks the dialog process from the keyboard, clears the screen. *)
BEGIN (* procedure EndDialogManager *)
  KeyProcess.EndKeyProcess;
  ScrnUtl1.SetNormalColors( DspFiles.MainFrame);
  VWindows.ClearScreen;
END EndDialogManager; (* procedure *)


END PanDialog. (* implementation module *)
(* CRC = 13790; 94 12 22 19 21 20 *)

