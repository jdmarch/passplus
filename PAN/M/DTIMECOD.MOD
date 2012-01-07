IMPLEMENTATION MODULE DTimeCode;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     PASS
Last Edit:  February 25, 1995 7:24 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Holds specs for Time code decoding; in Passover.

Revision History:
  February 26, 1990 - first draft, in haste. .MOD is empty deliberately.
  August 30, 1990 - add Save, Restore.
  September 17, 1990 - use simpler params for MailBox2.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
*)
IMPORT MailBox2;

CONST
  TimeCodeInfoMailName="DTimeCode";


PROCEDURE Save;
  (* Save the time code information in the Mailbox. *)
BEGIN
  MailBox2.PutFixed( TimeCodeInfoMailName, TCI);
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* Restore the time code information from the Mailbox, if possible. *)
BEGIN 
  RETURN MailBox2.GetFixed( TimeCodeInfoMailName, TCI);
END Restore;


END DTimeCode. (* implementation module *)
(* CRC = 22495; 95 02 25 07 24 50 *)
