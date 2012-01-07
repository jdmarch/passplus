IMPLEMENTATION MODULE PDSMode;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass
Last Edit:  July 30, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Holds, saves, and restores digsMode, the variable which specifies what
  mode PassDigs is to be run in.

Revision History:
  April 4, 1991 - new, pulled from PassOptions; rename digsEntry to digsMode.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  July 30, 2008 - for robustness: if restore not successful, save default to mailbox
*)
IMPORT MailBox, MailBox2;
CONST
  DigsModeMessageName = "DigsModeSetting";

PROCEDURE SaveDigsMode;
  (* Save the value of digsMode to the mailbox. *)
BEGIN
  MailBox2.PutFixed( DigsModeMessageName, digsMode);
END SaveDigsMode;


PROCEDURE RestoreDigsMode;
  (* Restore the value of digsMode from the mailbox. *)
BEGIN
  IF NOT MailBox2.GetFixed( DigsModeMessageName, digsMode) THEN
    digsMode := SetupDigi;
    SaveDigsMode;
  END;
END RestoreDigsMode;

BEGIN  (* module PDSMode *)
  (* whenver this module is reloaded, need to reget the data. *)
  IF MailBox.IsOpen() THEN
    RestoreDigsMode;
  END;
END PDSMode. (* implementation module *)
(* CRC = 44847;108 07 30 12 58 10 *)
