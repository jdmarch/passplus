IMPLEMENTATION MODULE Frames3;
(*
Copyright (c) Delta Software, 1991-1993. All rights reserved.
System:     Repertoire extension
Last Edit:  December 13, 1994 11:19 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Repertoire display screen utility procs.
  Used to save and restore screens when nesting other frames over them.

  The use of these procs is not consistent with the wannabe Windows
  philosophy that Repertoire has been tending to, where each window
  is supposed to know how to redraw itself, but that can get very
  slow with a complex display frame; this is a lot quicker.

Revision History:
  March 30, 1991 - new
  April 7, 1991 - get address & size of video buffer from SmartScreen.
  November 21, 1992 - remove Mirror reference.
  December 13, 1994 - VWindows.CurrentWindow no longer exists.
*)
FROM SYSTEM IMPORT ADDRESS;
IMPORT ScrnTypes, VWindows, ScrnUtl2, DspFiles, InputManager, VStorage,
  SmartScreen, LowLevel;
IMPORT PassError;

CONST
  BytesPerScreenChar = 2;

VAR
  BytesInScreenImage : CARDINAL;
  VideoBuffer : ADDRESS;

PROCEDURE InitKeepScreen( VAR keepScreen : KeepScreenType) : BOOLEAN;
  (* Must be called once for this screen var before Save or Restore. *)
  (* Allocates a buffer in which the screen will be saved. *)
  (* If no storage available, returns false. Then keepScreen can't be used. *)
BEGIN (* procedure InitKeepScreen *)
  RETURN VStorage.AllocMem( keepScreen, BytesInScreenImage);
END InitKeepScreen; (* procedure *)


PROCEDURE DisposeKeepScreen( VAR keepScreen : KeepScreenType);
   (* Free the storage associated with this screen var. *)
BEGIN (* procedure DisposeKeepScreen *)
  IF ADDRESS(keepScreen) # NIL THEN
    VStorage.DeallocMem( keepScreen, BytesInScreenImage);
  END; (* if ADDRESS *)
END DisposeKeepScreen; (* procedure *)


PROCEDURE SaveKeepScreen( keepScreen : KeepScreenType);
  (* save the image of the screen. *)
BEGIN (* procedure SaveKeepScreen *)
  LowLevel.Move( VideoBuffer, VStorage.LockMem( keepScreen),
                 BytesInScreenImage);
  VStorage.UnLockMem( keepScreen);
END SaveKeepScreen; (* procedure *)


PROCEDURE RestoreKeepScreen( keepScreen : KeepScreenType);
  (* restore the last saved image. Undefined if no SaveKeepScreen happened. *)
BEGIN (* procedure RestoreKeepScreen *)
  LowLevel.Move( VStorage.LockMem( keepScreen), VideoBuffer,
                 BytesInScreenImage);
  VStorage.UnLockMem( keepScreen);
END RestoreKeepScreen; (* procedure *)


PROCEDURE InitFrameAndSaveScreen
          ( VAR tempFrame    : ScrnTypes.DisplayFrame;     (* out *)
            VAR saveScreen   : KeepScreenType              (* out *)
          );
  (* Use when you want to overlay (and possibly control) a new frame *)
  (* temporarily on top of the current one, saving the prior image for *)
  (* later restoration. Must be followed, ere long, by call to *)
  (* CloseFrameAndRestoreScreen. *)
BEGIN (* procedure InitFrameAndSaveScreen *)
  IF NOT InitKeepScreen( saveScreen) THEN
    PassError.MemoryShortage( "save screen before nesting frame", TRUE);
  END; (* if NOT *)
  SaveKeepScreen( saveScreen);
  ScrnTypes.InitDisplayFrame( tempFrame);
END InitFrameAndSaveScreen; (* procedure *)

PROCEDURE CloseFrameAndRestoreScreen
          ( VAR tempFrame    : ScrnTypes.DisplayFrame;     (* in/out *)
            VAR saveScreen   : KeepScreenType              (* in/out *)
          );
  (* For use with a simple menu that has no submenus, e.g. yes/no etc. *)
  (* sourceFrame is used only to determine the display file; the *)
  (* frame is read into a temporary frame and displayed, the frame *)
  (* closed, and the starting screen image restored. *)
  (* Cleanup after InitFrameAndSaveScreen. *)
BEGIN (* procedure CloseFrameAndRestoreScreen *)
  ScrnUtl2.CloseDisplayFrame( tempFrame);
  RestoreKeepScreen( saveScreen);
  DisposeKeepScreen( saveScreen);
END CloseFrameAndRestoreScreen; (* procedure *)


PROCEDURE SimpleMenu
          (     sourceFile   : ScrnTypes.DisplayFile; (* in - frame from here *)
                frameName    : ScrnTypes.AFrameName;  (* in *)
            VAR result       : ScrnTypes.AFrameName   (* out *)
           );
  VAR
    saveScreen : KeepScreenType;
    tempFrame  : ScrnTypes.DisplayFrame;
BEGIN (* procedure SimpleMenu *)
  InitFrameAndSaveScreen( tempFrame, saveScreen);
  (**** ReadFrameFast would be a little quicker, but risky. *)
  DspFiles.ReadFrame( sourceFile, tempFrame, frameName );
  InputManager.ControlFrame( tempFrame, 0, '', TRUE, result );
  CloseFrameAndRestoreScreen( tempFrame, saveScreen);
END SimpleMenu; (* procedure *)

BEGIN (* module *)
  BytesInScreenImage := SmartScreen.MaxCol * SmartScreen.MaxRow *
                        BytesPerScreenChar;
  VideoBuffer := SmartScreen.VidPtr.a;
END Frames3. (* implementation module *)
(* CRC = 27610; 94 12 13 11 19 28 *)
