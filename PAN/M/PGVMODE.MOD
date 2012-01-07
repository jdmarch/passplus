IMPLEMENTATION MODULE PGVMode;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass
Last Edit:  July 30, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Holds, saves, and restores genvMode, the variable which specifies what
  mode PassGenv is to be run in.  This controls whether PassSmoSetup,
  PassGenv, or Smooth is run from Passover; these all share overlay space.

Revision History:
  April 9, 1991 - mbc.  New, from PDSMode.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  July 30, 2008 - for robustness: if restore not successful, save default to mailbox
*)
IMPORT MailBox, MailBox2;
CONST
  GenVModeMessageName = "GenVModeSetting";

PROCEDURE SaveGenVMode;
  (* Save the value of genVMode to the mailbox. *)
BEGIN
  MailBox2.PutFixed( GenVModeMessageName, genVMode);
END SaveGenVMode;


PROCEDURE RestoreGenVMode;
  (* Restore the value of genVMode from the mailbox. *)
BEGIN
  IF NOT MailBox2.GetFixed( GenVModeMessageName, genVMode) THEN
    genVMode := NoAction;
    SaveGenVMode;
  END;
END RestoreGenVMode;

BEGIN  (* module PGVMode *)
  (* whenver this module is reloaded, need to reget the data. *)
  IF MailBox.IsOpen() THEN
    RestoreGenVMode;
  END;
END PGVMode. (* implementation module *)
(* CRC = 27328;108 07 30 12 58 52 *)
