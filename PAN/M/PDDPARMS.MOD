IMPLEMENTATION MODULE PDDParms;
(*
Copyright (c) Delta Software, 1993-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  February 25, 1995 7:24 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Parameters for Visual Scoring, cycle computation, etc.

Revision History:
  January 21-31, 1994 - new. Just set Feinberg standard values.
  March 2-3, 1994 - initialize new CYP.sleepOnsetCode to "SO".
    Allow command line overriding of stage definitions.
  May 2, 1994 - replace proc Init by procs Save, Restore, and Validate.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
*)
IMPORT MailBox2;

CONST
  MailName = "PDDParms";


PROCEDURE Save();
  (* saves current params to mailbox. *)
BEGIN
  MailBox2.PutFixed( MailName, CYP);
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* restores current params from mailbox, but doesn't validate. *)
BEGIN
  IF NOT MailBox2.GetFixed( MailName, CYP) THEN
    CYP.validParms := FALSE;
  END;
  RETURN CYP.validParms;
END Restore;


PROCEDURE Validate() : BOOLEAN;
  (* validates current params (after Restore). *)
  (**** Need more validation of parameters. Some done in module PSUVisual. *)
BEGIN
  RETURN CYP.validParms;
END Validate;


BEGIN
  CYP.validParms := FALSE;
END PDDParms. (* implementation module *)
(* CRC = 52677; 95 02 25 07 24 42 *)


