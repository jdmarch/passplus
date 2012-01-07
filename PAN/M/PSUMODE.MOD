IMPLEMENTATION MODULE PSUMode;
(*
Copyright (c) Delta Software, 1994-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 30, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Saves, holds (in mailbox), and retrives the Summary Mode.

Revision History:
  April 24, 1994 - hold
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  July 30, 2008 - for robustness: if restore not successful, save default to mailbox
*)

IMPORT MailBox, MailBox2;

CONST
  MessageName = "PSUModeSetting";

PROCEDURE Save;
BEGIN
  MailBox2.PutFixed( MessageName, mode);
END Save;

PROCEDURE Restore;
BEGIN
  IF NOT MailBox2.GetFixed( MessageName, mode) THEN
    mode := None;
    Save;
  END;
END Restore;

BEGIN  (* module PSUMode *)
  (* whenver this module is reloaded, need to reget the data. *)
  IF MailBox.IsOpen() THEN
    Restore;
  END;
END PSUMode.
(* CRC = 26922;108 07 30 12 59 16 *)

