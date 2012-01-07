IMPLEMENTATION MODULE DTFileStatus;
(*
Copyright (c) Delta Software, 1995-1996. All rights reserved.
System:     PASS PLUS digitization
Last Edit:  May 25, 1996 7:59 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Display a status report of the output files during digitization.

Revision History:
  February 18, 1995 - new
  May 25, 1996 - add group name and comments to header.
*)
IMPORT SYSTEM;
IMPORT VWindows, M2Strings, StrConv, StrEdit, VStorage;
IMPORT OvlTermProc, Colors;
IMPORT PassTypes, DTConfig, DTChannels, DTAnalysis, PassColor;

CONST
  HeaderLines = 5; (* First 3 header lines are groupnum + comments  + blank *)
  ReportHeader1 = "                         DigFile        AnalFile";
  ReportHeader2 = "Chan  Subject  Signal  Drive  Status  Drive  Status";
                 (*1234  1234567  123456  D:     FAILED  D:     FAILED 
                                                 NONE
                                          D:     OK
                *)
  NoFileWanted =                         "       NONE  ";
  StillOK      =                          ":     OK    ";
  NotOK        =                          ":     FAILED";
  GroupString = "Group ";
  GroupStrLen = 6;
  Filler = "  ";
  FillerLen = 2;
  LeftOfComment = GroupStrLen + DTConfig.GroupNameLen + 1 + FillerLen;
  ChanStrLen = 4;
  SubjectLabelLen = 7;
  SignalLabelLen  = 6;
  ReportCol1 = 25;
  ReportCol2 = 80;
  ReportRow1 = 1;
TYPE
  LabelsForChannel = 
    RECORD
      subjectLabel : ARRAY [0..7] OF CHAR;
      signalLabel  : ARRAY [0..6] OF CHAR;
    END;
  LabelsArray = ARRAY PassTypes.NativeChanRange OF LabelsForChannel;
  PLabelsArray = POINTER TO LabelsArray;

CONST
  LabelArrayElementSize = (SYSTEM.SIZE(LabelsForChannel) + 1) DIV 2 * 2; (****)
    
VAR
  labelHandle : VStorage.MemHandle;

PROCEDURE Init;
  (* Call while DTChannels.ChannelTempInfo is still available. *)
  VAR
    pLabelsArray : PLabelsArray;
    chan, chanSeq : CARDINAL;
    byteSize : CARDINAL;
    CTI : DTChannels.ChannelTempInfoType;
    labels : LabelsForChannel;
BEGIN
  byteSize := DTConfig.COI.NumChannels * LabelArrayElementSize;
  OvlTermProc.AllocateAutoHandle( labelHandle, byteSize, "file status screen");
  pLabelsArray := VStorage.LockMem( labelHandle);
  FOR chanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
    chan := DTChannels.CHI.ChanNums[chanSeq];
    DTChannels.GetChanTemp( chan, CTI);
    M2Strings.Assign( CTI.subjectLabel, labels.subjectLabel);
    StrEdit.LeftJustify( labels.subjectLabel, SubjectLabelLen);
    M2Strings.Assign( CTI.signalLabel,  labels.signalLabel);
    StrEdit.LeftJustify( labels.signalLabel, SignalLabelLen);
    pLabelsArray^[chanSeq] := labels;
  END;
  VStorage.UnLockMem( labelHandle);
END Init;


PROCEDURE ShowReport;
  (* Display a report on screen and return without keystroke or clearing. *)
  VAR
    chan, chanSeq : CARDINAL;
    pLabelsArray : PLabelsArray;
    OCH : DTChannels.ChannelInfoType;
    lineStr : ARRAY [0..100] OF CHAR;
    labels : LabelsForChannel;
    ReportRow2, nextRow : CARDINAL;
    saveColor : Colors.AColor;
    failure : BOOLEAN;

  PROCEDURE Append1( str : ARRAY OF CHAR);
  BEGIN
    StrEdit.Append( lineStr, str);
  END Append1;

  PROCEDURE Append2( str : ARRAY OF CHAR);
  BEGIN
    Append1("  ");
    Append1( str);
  END Append2;


  PROCEDURE DriveStatus( driveLetter : CHAR; wasOK, stillOK : BOOLEAN);
  BEGIN
    IF wasOK THEN
      Append2( driveLetter);
      IF stillOK THEN
        Append1( StillOK);
      ELSE
        Append1( NotOK);
        failure := TRUE;
      END;
    ELSE
      Append2(NoFileWanted);
    END;
  END DriveStatus;


  PROCEDURE WriteLine( str : ARRAY OF CHAR; margin : CARDINAL);
  BEGIN
    INC( nextRow);
    VWindows.DrawStr( ReportCol1 + 2 + margin, nextRow, SYSTEM.ADR(str),
                      M2Strings.Length(str));
  END WriteLine;


BEGIN
  ReportRow2 := ReportRow1 + 1 + HeaderLines + DTConfig.COI.NumChannels;
  VWindows.ClearPart( ReportCol1, ReportRow1,
                      ReportCol2, ReportRow2);
  VWindows.DrawBox( VWindows.SingleBox, ReportCol1, ReportRow1,
                                        ReportCol2, ReportRow2);
  nextRow := ReportRow1;

  lineStr := GroupString;
  Append1( DTConfig.COI.GroupName);
  Append1( ":");
  Append2( DTConfig.COI.Comment1);
  WriteLine( lineStr, 0);
  WriteLine( DTConfig.COI.Comment2, LeftOfComment);
  INC(nextRow);              (* blank line. *)
  WriteLine( ReportHeader1, 0);
  WriteLine( ReportHeader2, 0);

  pLabelsArray := VStorage.LockMem( labelHandle);
  FOR chanSeq := 0 TO DTConfig.COI.NumChannels-1 DO
    labels := pLabelsArray^[chanSeq];
    chan := DTChannels.CHI.ChanNums[chanSeq];
    OCH  := DTChannels.CHI.ChannelInfo[chan].OCH;
    StrConv.CardinalToStr( chan, ChanStrLen, lineStr);
    Append2( labels.subjectLabel);
    Append2( labels.signalLabel);

    failure := FALSE;
    DriveStatus( OCH.driveLetters.dig, OCH.driveLetters.dig # " ",
                 OCH.saveDigData);
    DriveStatus( OCH.driveLetters.anal, OCH.doAnalysis,
                 DTAnalysis.ReportIfChanAnalActive( chan)
               );
    IF failure THEN
      saveColor := VWindows.ForeColor();
      VWindows.SetForeColor( PassColor.DigStatusError);
      WriteLine( lineStr, 0);
      VWindows.SetForeColor( saveColor);
    ELSE
      WriteLine( lineStr, 0);
    END;
  END;
  VStorage.UnLockMem( labelHandle);
END ShowReport;

  
BEGIN  (* module DTFileStatus *)
END DTFileStatus.
(* CRC = 13888; 96 05 25 19 59 04 *)
