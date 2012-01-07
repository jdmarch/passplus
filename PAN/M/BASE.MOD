MODULE Base;
(*
System:     General
Last Edit:  May 6, 1988 4:12 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Base module to prevent re-linking need.

Revision History:
  April 27-28, 1988 - first draft, for use with DTP.
  April 29, 1988 - taking out DTP-specific modules.
  May 6, 1988 - add a few.
*)
IMPORT
InitLogitech, DebugPMD, RTSMain, Overlay, SYSTEM,
InOut, LongIO, Delay, ErrorCode, Devices, NumberConversion, Storage, 
MathLib0, FileSystem,

(* PMI: *)
ScrnTypes, DspFiles, ControlUtils, SmartScreen, VWindows, 
KbdInput, Key, FramePainter, InputManager, StrEdit, LowLevel, Numbers,
ScrnUtl1, M2Strings,

(* JDM: *)
Parameter, TimerIO, Numbers2, Break2, KeyProcess, Frames2, WriteOut;
VAR
  oname : ARRAY [0..80] OF CHAR;
  done : Overlay.ErrorCode;
  status:RTSMain.Status;

BEGIN (* module Base *) 
  Parameter.String("Main overlay name : ", oname);
  M2Strings.Concat( oname, ".ovl", oname);
  Overlay.CallOverlay( oname, done, status);
END Base. (* module *)

