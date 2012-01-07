IMPLEMENTATION MODULE SmooPass;
(*
Copyright (c) Delta Software, 1990-2008. All rights reserved.
System:     Smooth and PASS
Last Edit:  July 23, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Links PASS with smooth, by saving the name of the smooth command file
  produced by pass's auto-smooth-setup.
  (produced in PassSmooth, used in PassOver to send to Smooth via command line)

Revision History:
  March 12, 1990 - simple draft.
  March 13, 1990 - add SmooDataPath.
  August 27-28, 1990 - complete redo, with path now in param list. Use MailBox.
  August 29, 1990 - Remove CalledFromPass. ParamListExists renamed SmoothAuto.
  September 18, 1990 - add CopyList to Retrieve and Save, to adjust for
    changed specs in MailBox.Get and Put.
  October 31, 1990 - init ParamList to NIL on module init.
  July 23, 2008 - not overlaid, so can't rely on mailbox being open during init.
    Simplify to save only a SMC filename.
    And no longer linked into Smooth2.

*)
IMPORT SYSTEM, M2Strings, StrEdit, MailBox, MailBox2, PassTypes;

CONST
  MailMessageName = "SmooPass";


PROCEDURE SetAutoCommandFilename( filename : ARRAY OF CHAR);
  (* Set the name of the auto smooth command file - empty if none. *)
  VAR
    tempStr : PassTypes.LongFileName;
BEGIN
    M2Strings.Assign(filename, tempStr);
    MailBox2.PutBlock( MailMessageName, SYSTEM.ADR(tempStr), SYSTEM.SIZE(tempStr));
END SetAutoCommandFilename;


PROCEDURE GetAutoCommandFilename( VAR filename : ARRAY OF CHAR) : BOOLEAN;
  (* Get the name of the auto smooth command file -  empty and return false if none. *)
  VAR
    tempStr : PassTypes.LongFileName;
BEGIN
  StrEdit.AssignStr("", filename);
  IF MailBox.IsOpen() AND
     MailBox2.GetBlock( MailMessageName, SYSTEM.ADR(tempStr), SYSTEM.SIZE(tempStr))
  THEN
    M2Strings.Assign(tempStr, filename);
  END;
  RETURN M2Strings.Length(filename) >0;
END GetAutoCommandFilename;


END SmooPass. (* implementation module *)
(* CRC = 35017;108 07 23 21 06 38 *)

