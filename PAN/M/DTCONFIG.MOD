IMPLEMENTATION MODULE DTConfig;
(*
Copyright (c) Delta Software, 1990-2000. All rights reserved.
System:     PASS Digitization
Last Edit:  March 10, 2000 11:23AM
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Holds configuration information, obtained during digitization setup,
  and used by digitization.

Revision History:
  August 30, 1990 - old .MOD moved into PDSConfig.
    This version reworked so data can be saved with MailBox.
  September 17, 1990 - use simpler params for MailBox2.
  June 2, 1991 - replace SetupOkSwitch by proc TurnSwitch. Add mode ReadData.
  November 10-11, 1993 - switch is only good if version number in mailbox
    matches version number in PassBegEnd (which is, at present, from DSP file).
  February 21, 1995 - in Save, log the group name, comments, date/time.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  March 10, 2000 - also save & restore new CmdLinSup.cmdLine2

*)
IMPORT PosUtils, StrEdit;
IMPORT MailBox2, MailBox, StrEdit2, DiagLog, CmdLinSup;
IMPORT PassBegEnd;


CONST
  SetupOkSwitch = "ConfigOK";
  ConfigInfoMailName="DTConfig";
  VersionMailName = "PassVersion";
  CmdLineSupName = "CmdLineSup";


PROCEDURE CheckVersion() : BOOLEAN;
  (* If the version string (from the dsp file) has not been changed since
    the last run (saved in the mailbox), returns true.
    Otherwise, saves the new version string in the mailbox, turns the
    DTConfig switch off, and returns false.
  *)
  VAR
    mailboxVersion : PassBegEnd.VersionString;
BEGIN
  IF MailBox2.GetFixed( VersionMailName, mailboxVersion) AND
     PosUtils.Equal( PassBegEnd.Version, mailboxVersion)
  THEN
    RETURN TRUE;
  END;
  TurnSwitch( FALSE);
  MailBox2.PutFixed( VersionMailName, PassBegEnd.Version);
  RETURN FALSE;
END CheckVersion;



PROCEDURE TurnSwitch( ok : BOOLEAN);
  (* Indicate whether config info, if any, can be used. *)
BEGIN
  MailBox.TurnSwitch( SetupOkSwitch, ok);
END TurnSwitch;


PROCEDURE Save;
  (* Save the config information in the Mailbox. *)
  CONST
    MsgLen = GroupNameLen + DateTimeLen + DateTimeLen + CommentLen + 20;
  VAR
    dumbool : BOOLEAN;
    msg : ARRAY [0..MsgLen] OF CHAR;
BEGIN
  StrEdit2.Concat4("Group ", COI.GroupName, ", ", COI.SleepDateTime, msg);
  StrEdit2.Concat4(msg, ", used ", COI.AnalDateTime, " ", msg);
  StrEdit.Append( msg, COI.Comment1);
  DiagLog.MoreLog;
  DiagLog.MsgEOL(msg);
  DiagLog.LessLog;
  dumbool := CheckVersion();
  MailBox2.PutFixed( ConfigInfoMailName, COI);
  MailBox2.PutFixed( CmdLineSupName, CmdLinSup.cmdLine2);
  TurnSwitch( TRUE);
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* Restore the config information from the Mailbox, if possible. *)
  (* Returns false if version number has changed or switch is off. *)
BEGIN
  RETURN CheckVersion() AND
    MailBox.SwitchIsOn( SetupOkSwitch) AND
    MailBox2.GetFixed( ConfigInfoMailName, COI) AND
    MailBox2.GetFixed( CmdLineSupName, CmdLinSup.cmdLine2);
END Restore;

END DTConfig. (* implementation module *)
(* CRC = 04733;100 03 10 12 30 26 *)
