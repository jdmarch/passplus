IMPLEMENTATION MODULE DTChannels;
(*
Copyright (c) Delta Software, 1990-2006. All rights reserved.
System:     PASS Digitization
Last Edit:  February 15, 2006
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  A/D Channel implementations, descriptions, and operations.
  This module is common to both overlays PassDigSetup and PassDigitization;
  as such, it serves as a conduit for information between them. The data
  are filled during setup, and used during digitization.

  Since the info is routed via the Mailbox file, digitization can be
  done in a different PASS run than setup.

  Note; about 2-6 KB of EMS could be saved (at the expense of about 1KB
  of code space) by using DTStrings to avoid reserving long strings for
  filenames when not needed. (Not a good idea)

Revision History:
  August 30, 1990 - old DTChannel.MOD procs are now in PDSChannels.MOD.
    These new procs are designed to interface with MailBox data storage.
  September 17, 1990 - use simpler params for MailBox2.
  December 3, 1990 - save and restore PChanTemp^.
  November 12, 1992 - using VirtArrays: add Get/PutChanTemp, and modify
    Save/Restore.
  May 8, 1994 - fix leak in Restore (incorrect use of VirtArrays.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  3/11/97 - in proc Restore, get one ChanTemp so that if it has changed in
    size the Restore won't succeed (better now than crash later).
  February 15, 2006 - **** Beware possible side effects. If PutChanTemp has
  	been called, then save the tempChan array before quitting. This is
  	intended to permit foreign file modules to modify CTI.calibrateScale
  	so that (e.g.) SMD file creation will use the correct value. However
  	it might lead to chan temp being saved after a partially validated
  	channel group. Maybe not a problem, but be alert for problems.

*)
IMPORT RTSMain;
IMPORT MailBox2, VirtArrays;
IMPORT PassTypes;

CONST
  ChannelInfoMailName="DTChannels";
  ChannelTempMailName="DTChannelsTemp";

VAR
  tempChanVA   : VirtArrays.VirtualArray;
  tempChansWereAltered : BOOLEAN;


PROCEDURE PutChanTemp(     chan : PassTypes.ChannelRange; (* in; which? *)
                       VAR info : ChannelTempInfoType);    (* in *)
  (* save or replace the temporary information for this channel *)
BEGIN
  VirtArrays.Put( tempChanVA, chan, info);
  tempChansWereAltered := TRUE;
END PutChanTemp;


PROCEDURE GetChanTemp(     chan : PassTypes.ChannelRange; (* in; which? *)
                       VAR info : ChannelTempInfoType);    (* out *)
  (* get the temporary information for this channel *)
BEGIN
  IF NOT VirtArrays.Get( tempChanVA, chan, info) THEN
    HALT;                    (* logic error or mailbox corrupt. *)
  END;
END GetChanTemp;


PROCEDURE Save;
  (* Save the channel information in the Mailbox *)
BEGIN
  MailBox2.PutFixed( ChannelInfoMailName, CHI);
  VirtArrays.MailBoxSave( ChannelTempMailName, tempChanVA);
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* Restore the channel information from the Mailbox, if possible. *)
  (* Note that because MailBoxRestore includes implicit call to New,
    we must dispose of any existing virtarray before replacing it.
  *)
  VAR
    va   : VirtArrays.VirtualArray;
    tempInfo : ChannelTempInfoType;
BEGIN
  IF MailBox2.GetFixed( ChannelInfoMailName, CHI) AND
     VirtArrays.MailBoxRestore( ChannelTempMailName, va)
  THEN
    DisposeChanTemp;         (* dispose of previous virtual array. *)
    tempChanVA := va;        (* and use new one. *)
    (* Ensure that the size of the saved chanTemps is still correct: *)
    IF VirtArrays.Get( tempChanVA, CHI.ChanNums[0], tempInfo) THEN
      RETURN TRUE;
    END;
    (* no, it wasn't, so pretend it's not there at all. *)
  END;
  RETURN FALSE;
END Restore;


PROCEDURE DisposeChanTemp;
  (* Dispose of PChanTemp's memory. *)
BEGIN
	IF tempChansWereAltered AND (tempChanVA # VirtArrays.VirtualArray(NIL)) THEN
		tempChansWereAltered := FALSE;
		VirtArrays.MailBoxSave(ChannelTempMailName, tempChanVA);
	END;
  VirtArrays.Dispose( tempChanVA);
END DisposeChanTemp;


BEGIN (* module *)
	tempChansWereAltered := FALSE;
  VirtArrays.New( tempChanVA, PassTypes.MaxChanNum);
  RTSMain.InstallTermProc( DisposeChanTemp);
END DTChannels. (* implementation module *)
(* CRC = 26502;106 02 15 20 51 56 *)
