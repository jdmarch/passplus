MODULE ReadMail;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     Stand alone aid.
Last Edit:  April 2, 1995 6:12 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Simple program to permit reading the MailBox file via PMD.

Revision History:
  October 18, 1990 - new
  March 25-27, 1991 - mbc.  Add support for PassVars.
  March 5, 1993 - add ScopMontage.Restore and DTChannels.GetChanTemp.
  April 6, 1994 - add 4 lines of common initialization.
  September 8, 1994 - add calls to PDDParms.Restore, PCTParms.Restore.
  March 3, 1995 - add calls to DTPanSpecs.Get.
  April 2, 1995 - PassVars.Restore no longer takes a parameter.
*)
IMPORT DebugPMD, InitLogitech;
IMPORT MailBox, DTChannels, DTConfig, DTPanSpecs,DTimeCode, PassVars,
  ScopMontage, PassTypes, PassBegEnd, PassRegister, PassOptions,
  PDDParms, PCTParms;
  VAR
    ch : PassTypes.ChannelRange;
    chan, config, pan, time, vars, mont, pdd, pct : BOOLEAN;
    chanTemp : ARRAY PassTypes.ChannelRange OF DTChannels.ChannelTempInfoType;
    panSpecs : ARRAY PassTypes.ChannelRange OF DTPanSpecs.PanSpecType;
    dumbool : BOOLEAN;
BEGIN (* module ReadMail *) 
  PassBegEnd.CheckSwitches;
  PassBegEnd.CommonInit;
  PassRegister.Init;
  PassOptions.OptionsFromMailBox;

  chan   :=  DTChannels.Restore();
  config :=  DTConfig.Restore();
  pan    :=  DTPanSpecs.Restore();
  FOR ch := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    IF DTChannels.CHI.ChannelInfo[ch].OCH.inUse THEN
      DTChannels.GetChanTemp( ch, chanTemp[ch]);
      dumbool := DTPanSpecs.Get( ch, panSpecs[ch]);
    END;
  END;
  time   :=  DTimeCode.Restore();
  mont   :=  ScopMontage.Restore();

  PassVars.InitPassVarStorage;
  vars :=  PassVars.Restore();
  pdd  := PDDParms.Restore();
  pct  := PCTParms.Restore();
  HALT;
END ReadMail. (* module *)
(* CRC = 20290; 95 04 02 18 12 10 *)
