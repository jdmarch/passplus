IMPLEMENTATION MODULE PassAuthorization;
(*
Copyright (c) Delta Software, 1990-1999. All rights reserved.
System:     PASS PLUS
Last Edit:  July 8, 1999  9:12PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Set authorization levels

Revision History:
  July 7-8, 1999 - new module, extracted from PassOptDialog, and make frame be
    a variable rather than constant MainFrame.

*)
IMPORT PassOptions, DspFiles, InputManager, PosUtils, ScrnTypes;
FROM PassOptions IMPORT OPT;

PROCEDURE SetUserAuthorizeLevel( FrameRec : ScrnTypes.DisplayFrame);
  (* drives the Options Settings screen to return the authorization level *)

  (**** The following are copied from PassOptDialog, and as such are duplicated
   ***  code. Not important now because PassOver is so tiny, but eventually
   ***  should extract to common module.
   *)

  VAR
    nextFrame, returnFrame : ScrnTypes.AFrameName;

  PROCEDURE ReadMenu( frameName : ARRAY OF CHAR);
  BEGIN (* procedure ReadMenu *)
    DspFiles.ReadFrame( FrameRec^.FromFile, FrameRec, frameName);
  END ReadMenu; (* procedure *)

  PROCEDURE ControlMenu( startAt : CARDINAL);
  BEGIN (* procedure ControlMenu *)
    InputManager.ControlFrame( FrameRec, startAt, "",TRUE, nextFrame);
    returnFrame := nextFrame;
  END ControlMenu; (* procedure *)

  PROCEDURE CompareFrameName( name : ARRAY OF CHAR) : BOOLEAN;
  BEGIN (* procedure CompareFrameName *)
    RETURN PosUtils.Equal( returnFrame, name);
  END CompareFrameName; (* procedure *)

  PROCEDURE SaveOptions;
  BEGIN
    PassOptions.OptionsToMailBox;
  END SaveOptions;

  PROCEDURE Set( level : PassOptions.AuthorizeLevelType);
  BEGIN (* procedure Set *)
    OPT.userAuthorizeLevel := level;
    SaveOptions;
  END Set; (* procedure *)

  VAR
    item : CARDINAL;       (* field number among options. *)

BEGIN (* procedure SetUserAuthorizeLevel *)
  (**** WARNING: this code depends on the order of the options *)
  (***  in PassOver.EDT *)
  CASE OPT.userAuthorizeLevel OF
    PassOptions.Browse     : item := 1; |
    PassOptions.Normal     : item := 2; |
    PassOptions.Maintenance: item := 3; |
    PassOptions.Danger     : item := 4;
  ELSE
    item := 2;
    Set(PassOptions.Normal);
  END; (* case  *)
  ReadMenu( "AuthorizLevelMenu");
  ControlMenu( item);
  IF    CompareFrameName( "AuthorizBrowse") THEN
    Set(PassOptions.Browse);
  ELSIF CompareFrameName( "AuthorizNormal") THEN
    Set(PassOptions.Normal);
  ELSIF CompareFrameName( "AuthorizMaint")  THEN
    Set(PassOptions.Maintenance);
  ELSIF CompareFrameName( "AuthorizDanger") THEN
    Set(PassOptions.Danger);
  END; (* if CompareFrameName *)
END SetUserAuthorizeLevel; (* procedure *)


END PassAuthorization.
(* CRC = 35910; 99 07 08 14 11 52 *)