IMPLEMENTATION MODULE PassOptions;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     PASS
Last Edit:  February 25, 1995 7:24 AM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description:
  Define, save, and restore (from mailbox) program options:
  Authorization level, printer type, foreign file use.
  This module is used in almost every part of PASS, so changes in it
  require complete rebuilding of PASS.

Revision History:
  February 23, 1990 - mbc.  Created.
  March 6, 1990 - mbc.  Change name of authorizeLevel to userAuthorizeLevel
    due to conflict with field header.
  March 20, 1990 - mbc.  Don't use numbers in CASE for characters.
  March 30, 1990 - mbc.  Supervisor mode -> Maintenance.
  May 29, 1990 - mbc.  Import from DBConstants.
  May 31, 1990 - mbc.  Add SetAuthLevelNormal.
  June 1, 1990 - Keep authorization constants here, not in DBConstant.
  August 29, 1990 - use MailBox to keep Options settings, since with
    new Passover design, this module may not always be in memory.
  September 3, 1990 - use MailBox2; simpler.
  September 17, 1990 - use simpler params for MailBox2.
  December 13, 1990 - mbc.  Add printer type via OptionPacket.
  December 15, 1990 - mbc.  Export OptionsToMailbox, OptionsFromMailbox.
    Remove SetDefaultPrinter.
  January 29, 1991 - mbc.  Add digsEntry.
  February 8, 1991 - DigEntryType names changed.
  March 18, 1991 - SetAuthLevelNormal now checks command line switches.
  April 5, 1991 - simplify mailbox operations using new record OPT.
  December 21, 1992 - add ForeignFileType.
  January 5-7, 1993 - Use constant NotForeign for default.
    Warn user if options settings are missing.
  April 5, 1993 - add display options type.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
*)
IMPORT MailBox, MailBox2, OsInterface, PassError;

CONST
  MailBoxMessageName = "PassOptions";

PROCEDURE OptionsToMailBox;
  (* Saves all options now in memory, to the mailbox. *)
BEGIN 
  MailBox2.PutFixed( MailBoxMessageName, OPT);
END OptionsToMailBox; 


PROCEDURE OptionsFromMailBox;
  (* Reads all options from the mailbox into memory. *)
BEGIN 
  IF NOT MailBox2.GetFixed( MailBoxMessageName, OPT) THEN
    (**** Should validate options here, or else generic validation in MailBox.*)
    OPT.userAuthorizeLevel := Normal;
    OPT.printer := 0;                           (* default value *)
    OPT.display := 0;                           (* default value *)
    OPT.foreignFile := NotForeign;
    OptionsToMailBox;
    PassError.MessageBox3(
    "WARNING! Your options settings are missing or invalid ",
    "(printer and display type, and foreign/native file type). ",
    "Please reset these by using the Options menu");
  END;
END OptionsFromMailBox; 


PROCEDURE SetAuthLevelNormal;
  (* (Re)sets the userAuthorizeLevel to startup condition; usually *)
  (* this is Normal, but command line switches take precedence, with *)
  (* the most restrictive authorization level dominating. *)
BEGIN 
  IF OsInterface.CheckCommandLine("/BROWSE") THEN
    OPT.userAuthorizeLevel := Browse;
  ELSIF OsInterface.CheckCommandLine("/NORMAL") THEN
    OPT.userAuthorizeLevel := Normal;
  ELSIF OsInterface.CheckCommandLine("/MAINT") THEN
    OPT.userAuthorizeLevel := Maintenance;
  ELSIF OsInterface.CheckCommandLine("/DANGER") THEN
    OPT.userAuthorizeLevel := Danger;
  ELSE
    OPT.userAuthorizeLevel := Normal;
  END;
  OptionsToMailBox;
END SetAuthLevelNormal; 


BEGIN (* module PassOptions *)
  (* whenver this module is reloaded, need to reget the data. *)
  IF MailBox.IsOpen() THEN
    OptionsFromMailBox;
  END;
END PassOptions. (* module *)
(* CRC = 02036; 95 02 25 07 24 38 *)
