IMPLEMENTATION MODULE PANStatus;
(*
Copyright (c) Delta Software, 1988-1994. All rights reserved.
System:     PASS PLUS
Last Edit:  December 13, 1994 11:15 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Reports status of digitization and on-line analysis.

  **** WARNING: non-portable use of BIOS absolute address, for speed.
  (* Clock info from Dettman, DOS Pgmrs Ref, 2nd Ed. *)
  (* See: Int 1Ah (p 504), and Appendix B (p 793)*)

Revision History:
  November 28, 1994 - new, copied from DTStatus.MOD (which is being graphicized).
  December 13, 1994 - VWindows.CurrentWindow no longer exists.
*)

(* PMI: *)
IMPORT DspFiles, FramePainter, ScrnTypes, ScrnUtl2, Timing, ControlUtils;
IMPORT Frames2;                        (* JM *)
IMPORT DTimeCode, OvlTermProc, DTConfig;         (* PASS *)

TYPE
  TimeType =
    RECORD
      low, high : CARDINAL;
    END; (* record  *)
  PTimeType = POINTER TO TimeType;

CONST
  BIOSTimePtr = PTimeType(0:046CH);
  StatusInterval = 36;       (* 2 secs interval * 18.2065 ticks/sec *)
  (* Field names in status display record: *)
  GroupNameField= "GroupName";
  WarningField  = "Warning";
  TimeCodeField = "TimeCode";
  PctAnalField  = "PctAnal";
  NumAllAnalField="NumAllAnal";
  MinutesField  = "Minutes";
  SecondsField  = "Seconds";


VAR
  StatusFrame  : ScrnTypes.DisplayFrame;
  AnalStatusProc : AnalStatusProcType;
  triggerTime  : TimeType;
  PBIOSTime    : PTimeType;
  detailToggle : BOOLEAN;    (* whether to update detail in status. *)


PROCEDURE StatusTermProc;
BEGIN (* procedure StatusTermProc *)
  ScrnUtl2.CloseDisplayFrame( StatusFrame);
END StatusTermProc; (* procedure *)


PROCEDURE StatusInit
          ( frameName        : ARRAY OF CHAR;              (* in *)
            anStatProc       : AnalStatusProcType          (* in *)
          );
  (* Reads status frame from screen file, blanks it but doesn't display it. *)
  (* Also fills in constant fields: GroupName and Warning. *)
BEGIN (* procedure StatusInit *)
  AnalStatusProc := anStatProc;
  PBIOSTime := BIOSTimePtr;
  triggerTime := PBIOSTime^;
  detailToggle := TRUE;
  ScrnTypes.InitDisplayFrame( StatusFrame);
  OvlTermProc.Install( StatusTermProc);
  DspFiles.ReadFrame( DspFiles.MainFrame^.FromFile, StatusFrame,
                      frameName);
  ControlUtils.ChangeField( StatusFrame, DTConfig.COI.GroupName,
                            GroupNameField, TRUE);
  IF DTConfig.COI.Testing THEN
    ControlUtils.ChangeField( StatusFrame, "** TESTING **",
                             WarningField, TRUE);
  END; (* if DTConfig.COI.Testing *)
END StatusInit; (* procedure *)


PROCEDURE StatusBegin;
  (* Actually show the starting blank status frame on the screen. *)
  (* Must be preceded by call to StatusInit. *)
BEGIN (* procedure StatusBegin *)
  FramePainter.ShowDisplayFrame( StatusFrame, 0, 0, 0, 0 );
END StatusBegin; (* procedure *)


PROCEDURE ShowStatus;
  (* Redisplay status frame, with specified numbers filled in, *)
  (* if the numbers have changed. *)
  (* Must have been preceded by a one-time call to StatusBegin. *)
  VAR
    hour, minute, second, hun : CARDINAL;
    numAllAnal, percentAnal : CARDINAL;
    timeNow : TimeType;
BEGIN (* procedure ShowStatus *)
  timeNow := PBIOSTime^;
  IF (triggerTime.low <= timeNow.low) OR (triggerTime.high # timeNow.high)
  THEN
    triggerTime := timeNow;
    IF triggerTime.low >= MAX(CARDINAL) - StatusInterval THEN
      triggerTime.low := MAX(CARDINAL);
    ELSE
      INC(triggerTime.low, StatusInterval);
    END; (* if triggerTime.low *)
    Frames2.SetLongIntField(  StatusFrame, TimeCodeField,
                      VAL(LONGINT,DTimeCode.TCI.CurrentTC));

    Timing.ReadTimer( hour, minute, second, hun);
    INC(minute, hour*60);
    Frames2.SetCardinalField( StatusFrame, MinutesField, minute);
    Frames2.SetCardinalField( StatusFrame, SecondsField, second);

    IF detailToggle THEN
      AnalStatusProc( numAllAnal, percentAnal);
      Frames2.SetCardinalField( StatusFrame, NumAllAnalField, numAllAnal);
      Frames2.SetCardinalField( StatusFrame, PctAnalField, percentAnal);
    END; (* if detailToggle *)
    detailToggle := NOT detailToggle;

    FramePainter.ShowDisplayFrame( StatusFrame, 0, 0, 0, 0 );
  END; (* if triggerTime.low *)
END ShowStatus; (* procedure *)

END PANStatus. (* implementation module *)
(* CRC = 15874; 94 12 13 11 15 58 *)
