IMPLEMENTATION MODULE DTStatus;
(*
Copyright (c) Delta Software, 1988-2004. All rights reserved.
System:     PASS PLUS
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Reports status of digitization and on-line analysis.

  **** WARNING: non-portable use of BIOS absolute address, for speed.
  (* Clock info from Dettman, DOS Pgmrs Ref, 2nd Ed. *)
  (* See: Int 1Ah (p 504), and Appendix B (p 793)*)

Revision History:
  May 9, 1988 - first draft (extracted from DTF.MOD)
  May 12, 1988 - Buffer counts are LONGINTs not CARDINALs now.
    Include running time in status display.
  May 19, 1988 - include % analyzed in display.
  May 25, 1988 - remove params from ShowStatus, include numAllAnal,
    and Fast and Slow interval checking.
  May 29, 1988 - use ReadFrame instead of ReadDisplayFrame: disconnects lists
    from NdxFile buffers.
  August 24, 1989 - Termination proc to dispose of StatusFrame (was leaking).
  August 25, 1989 - extract StatusBegin from StatusInit.
  August 26, 1989 - update elapsed time more frequently.
  December 2, 1989 - use TotChanBufsAnalyed in ShowStatus. (Not fully flexible)
  February 27, 1990 - (temp) force time code into # digitized blocks spot!
  March 18, 1990 - Time Code now has its own proper field name.
  August 30, 1990 - change DTimeCode references to include qualifier .TCI.
  November 2, 1990 - use PDITermProc instead of RTSMain.
  February 13, 1991 - change param of StatusInit, so can be used in PassAnal.
    Display at fixed intervals, not on data count as previously; use BIOS time.
  February 14, 1991 - add anStatProc param to StatusInit.
  March 9, 1991 - use TCI.CurrentTC, not TCI.StartTC.
  March 12, 1991 - fix occasional overflow when incrementing triggerTime.low.
  March 13, 1991 - replace PDITermProc with OvlTermProc.
  January 15, 1993 - fill in new GroupName and Warning (of Test mode) fields
    in init. Also use string constants for all field names.
  November 23, 1994 - Converting PassDigi to all graphics screens.
    Add proc NumberOfDisplayRows.
    Remove proc StatusBegin, & frame param from StatusInit.
    Don't need to include group number or time code (already on screen).
  November 29-30, 1994 - add proc NotifyErrorCounts, and include these
    error counts in the status display.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  January 3-4, 1995 - display registration when no errors.
    Add proc NotifyLiftoff.
  January 5, 1995 - time displayed should be based on NBuffersRecorded,
    not on system clock (but still use system clock to control display
    rate).
  January 14, 1995 - add proc NotifyOnOffChanged, and show when any are OFF.
  February 16, 1995 - add parms nDigFileErr, nAnalFileErr to NotifyErrorCounts,
    and report these on error line.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
*)

IMPORT StrEdit, StrConv, Colors, VGAGraphics;
IMPORT PassTypes, DTConfig, DTMonText, PassColor, PassReg2, DigScop0,
  DTDMABuffers;

TYPE
  TimeType =
    RECORD
      low, high : CARDINAL;
    END; (* record  *)
  PTimeType = POINTER TO TimeType;
  LabelLine = ARRAY [0..100] OF CHAR;

CONST
  StatusRow1    = -3;
  StatusRow2    = -2;
  NStatusRows   =  2;
  BIOSTimePtr = PTimeType(0:046CH);
  StatusInterval = 18;       (* 1 sec interval * 18.2065 ticks/sec *)


VAR
  BufsPerSecLong : LONGINT;
  AnalStatusProc : AnalStatusProcType;
  triggerTime  : TimeType;
  PBIOSTime    : PTimeType;
  detailToggle : BOOLEAN;    (* whether to update detail in status. *)
  numAllAnal, percentAnal : CARDINAL;
  ADErrorCount, BacklogCount : PassTypes.ChunkNumber;
  DigFileErrorCount, AnalFileErrorCount : CARDINAL;
  error : BOOLEAN;
  errorOrRegLine : LabelLine;
  FullOperation  : BOOLEAN;
  AllChannelsOn  : BOOLEAN;


PROCEDURE SetForeground( color : Colors.AColor);
BEGIN
  VGAGraphics.SetForeground( color);
END SetForeground;


PROCEDURE NumberOfDisplayRows() : CARDINAL;
  (* tells how many text rows this module uses for display. *)
BEGIN
  RETURN NStatusRows;
END NumberOfDisplayRows;


PROCEDURE StatusInit( anStatProc : AnalStatusProcType );
  (* Also fills in constant fields: GroupName and Warning. *)
  CONST
    Indent = 1;  (**** Assumes DrawExtraLine leaves one column blank. *)
BEGIN (* procedure StatusInit *)
  BufsPerSecLong := VAL(LONGINT, DTConfig.COI.NDMABufsPerSec);
  AnalStatusProc := anStatProc;
  PBIOSTime := BIOSTimePtr;
  triggerTime := PBIOSTime^;
  detailToggle := TRUE;
  NotifyErrorCounts( 0L, 0L, 0, 0);
  PassReg2.GetRegString( errorOrRegLine, DigScop0.ScreenWidthChars-Indent);
  FullOperation := FALSE;
  AllChannelsOn := TRUE;
END StatusInit; (* procedure *)


PROCEDURE NotifyLiftoff;
  (* Notify this module that the initial waiting period is done, and
    saving and analysis have begun. (ShowStatus may be called before
    this, but only a partial display will be done then).
  *)
BEGIN
  FullOperation := TRUE;
END NotifyLiftoff;


PROCEDURE NotifyOnOffChanged;
  (* Notify this module that which channels are on and off may have changed. *)
  VAR
    channelsOff : DTDMABuffers.SetOfChannels;
    nowOn : BOOLEAN;
BEGIN
  DTDMABuffers.ReportWhichChansAreOff( channelsOff);
  nowOn := channelsOff = DTDMABuffers.SetOfChannels{};
  IF nowOn # AllChannelsOn THEN
    AllChannelsOn := nowOn;
    triggerTime := PBIOSTime^; (* to force redisplay of status line *)
    ShowStatus;
  END;
END NotifyOnOffChanged;


PROCEDURE NotifyErrorCounts( nADErr, nBacklog : PassTypes.ChunkNumber;
                             nDigFileErr, nAnalFileErr : CARDINAL
                           );
  (* Notify this module how many errors have occurred, of each type. *)
BEGIN
  ADErrorCount := nADErr;
  BacklogCount := nBacklog;
  DigFileErrorCount := nDigFileErr;
  AnalFileErrorCount := nAnalFileErr;
  error := (nADErr # 0L) OR (nBacklog # 0L) OR
           (nDigFileErr # 0) OR (nAnalFileErr # 0);
END NotifyErrorCounts;


PROCEDURE ShowStatus;
  (* Redisplay status frame, with specified numbers filled in, *)
  (* if the numbers have changed. *)
  (* Must have been preceded by a one-time call to StatusBegin. *)
  VAR
    secondsLong : LONGINT;
    minutes, seconds : CARDINAL;
    timeNow : TimeType;
    labelLine : LabelLine;
    saveForeground : Colors.AColor;

  PROCEDURE Append( str : ARRAY OF CHAR);
    (* Append characters to the developing label line. *)
  BEGIN
    StrEdit.Append( labelLine, str);
  END Append;

  PROCEDURE AppendCardStr( card : CARDINAL; str : ARRAY OF CHAR);
    VAR
      numStr : ARRAY [0..6] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( card, 1, numStr);
    Append( numStr);
    Append( str);
  END AppendCardStr;

  PROCEDURE AppendLongStr( long : LONGINT; str : ARRAY OF CHAR);
    VAR
      numStr : ARRAY [0..10] OF CHAR;
  BEGIN
    StrConv.LongIntegerToStr( long, 1, numStr);
    Append( numStr);
    Append( str);
  END AppendLongStr;


BEGIN
  timeNow := PBIOSTime^;
  IF (triggerTime.low <= timeNow.low) OR (triggerTime.high # timeNow.high) THEN
    triggerTime := timeNow;
    IF triggerTime.low >= MAX(CARDINAL) - StatusInterval THEN
      triggerTime.low := MAX(CARDINAL);
    ELSE
      INC(triggerTime.low, StatusInterval);
    END;

    IF detailToggle THEN
      AnalStatusProc( numAllAnal, percentAnal);
      IF error THEN
        labelLine := "Error counts: ";
        IF ADErrorCount # 0L THEN
          AppendLongStr( ADErrorCount, " AD Errors   ");
        END;
        IF BacklogCount # 0L THEN
          AppendLongStr( BacklogCount, " Backlog Errors   ");
        END;
        IF DigFileErrorCount # 0 THEN
          AppendCardStr( DigFileErrorCount, " Dig file failures   ");
        END;
        IF AnalFileErrorCount # 0   THEN
          AppendCardStr( AnalFileErrorCount, " Anal file failures");
        END;
        errorOrRegLine := labelLine;
      END;
    END;
    detailToggle := NOT detailToggle;

    secondsLong := DTDMABuffers.NBuffersRecorded DIV BufsPerSecLong;
    minutes := VAL(CARDINAL, secondsLong DIV 60L);
    seconds := VAL(CARDINAL, secondsLong MOD 60L);
    labelLine := "  ";
    AppendCardStr( minutes, "'");
    AppendCardStr( seconds, '"   ');

    saveForeground := VGAGraphics.GetForeground();
    SetForeground( PassColor.DigStatus);
    IF FullOperation THEN
      AppendCardStr( percentAnal, "% Analyzed   ");
      AppendCardStr( numAllAnal,  " Chans current");
      IF DTConfig.COI.Testing THEN
        Append("   ** TESTING **");
      END;
    ELSE
      IF NOT detailToggle THEN
        Append("                лл  Not recording; waiting to begin лл");
        SetForeground( PassColor.DigStatusError);
      END;
    END;
    IF NOT AllChannelsOn THEN
      Append("  A channel is off");
    END;
    DTMonText.DrawExtraLine( StatusRow1, labelLine);
    IF error THEN
      SetForeground( PassColor.DigStatusError);
    ELSIF NOT FullOperation THEN
      SetForeground( PassColor.DigStatus);
    END;
    DTMonText.DrawExtraLine( StatusRow2, errorOrRegLine);
    SetForeground( saveForeground);
  END; (* if triggerTime.low *)
END ShowStatus; (* procedure *)

END DTStatus. (* implementation module *)
(* CRC = 62044;104 01 26 19 14 14 *)