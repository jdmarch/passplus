IMPLEMENTATION MODULE DTMonAction;
(*
Copyright (c) Delta Software, 1990-2000. All rights reserved.
System:     Pass Plus
Last Edit:  March 22, 2000 7:53PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Perform montage (monitor) actions that have been specified in DTMonKey.

Revision History:
  May 30, 1991 - extracted from DTMonitor for use in PDDMonitor.
  June 1, 1991 - use actualWidth, not widthSecs.
  June 8, 1991 - make CheckMonitor leave Status untouched if not processed.
  June 13, 1991 - hasty handling of baselines; piggyback on vert scaling.
  April 9, 1993 - adapt to slightly changed DigScope calls (eliminating
    dummy bool return values)
  April 12-13, 1993 - use new DTMonSpecs.ChannelTweaked when baseline or
    channel gain is changed. Modify calls to DrawBaseline and OscVerticalScale
    to not include channel number. Call DigScope.TurnOffActiveChan explicitly
    instead of implicitly when resetting montage.
  April 15, 1993 - handle TruncateToggle, HiFilterToggle, AdjustUp/Down/Reset,
    and use GridToggle instead of Baseline. Also GainUp/Down/Reset,
    ResetChannel, ResetMontage.
  April 16-18, 1993 - bring in all the action from DTMonkey: cycling panels and
    montages, checking/changing widths, etc.
    MonitorStatusType, and Status, are now here (in .DEF); DTMonitorSpecs
    has been retired. Initialize default width during InitMonitor.
  April 18, 1993 - adapt to new form of DigScope.ReportCurrentChannel.
    Handle new DigScope.CycleGridColor
  April 21, 1993 - add status ResumeDisplay.
  July 23, 1993 - add top, bottom params to proc InitMonitor.
  October 11, 1993 - GridToggle now defined even if no channel active.
  October 12, 1993 - change AdjustWidth params; now can set explicit width.
    Status ResetMontage now has substatus 0 for montage, 1 for channel.
  November 19, 1994 - prepend record name SCM to panelWidthSecs.
    add processing of signals: AlarmToggle, NoiseToggle, AlarmSleep.
  November 21, 1994 - if status is freeze, turn noise off.
  November 23-26, 1994 - remove proc EndMonitor (adapting to PDIMenus).
    Remove status ResumeDisplay. When status is Freeze or Off, also set
    PDIMenus.MonitorActive to false.
  December 23, 1994 - when status is Off, also turn noise off.
  December 30, 1994 - Freeze status no longer exists.
  January 12, 1995 - BUG 11/94: importing PDIMenus, forbidden.
    Anyway, its use (turning MonitorActive off) was superfluous.
  3/9/97 - add promptLine param to proc InitMonitor
  August 6-7, 1997 - Don't require that a current channel be selected
    when toggling truncate or filter, but still must set ChannelTweaked
    after these commands, so PDD can redisplay those channels when desired.
  March 19-22, 2000 - support variable filters. Add Substatus2, RealParm1/2,
    FilterLimits. Change HiFilterToggle to FilterToggle.
*)
(* Note this module must not import anything PDD or PDI-specific! *)
IMPORT Numbers, Numbers2;
IMPORT ScopMontage, DigScope;

VAR
  MaxLegalWidth   : CARDINAL;     (* maximum screen width, seconds. *)
  NumMontages     : CARDINAL;

PROCEDURE InitMonitor( top, bottom : CARDINAL; promptLine : INTEGER);
  (* One-time initialization of on-screen signal monitoring.  *)
  (* Does not actually do any display; just sets up for future displays. *)
  (* Specify the size, in pixels, of top and bottom border, in which labels, *)
  (* menus, buttons, etc, can be placed (and the data panels cannot). *)
  (* promptLine is 1 for top line, -1 for bottom, etc. *)
  VAR
    montIndx : ScopMontage.MontageRange;
BEGIN
  DigScope.SpecifyPanelBorders(top, bottom, promptLine);
  NumMontages := ScopMontage.nMontages;
  FOR montIndx := 1 TO NumMontages DO
    IF NOT DigScope.OscAllocInitMont( montIndx ) THEN
      HALT;
    END; (* if NOT *)
  END; (* for montIndx *)
  MaxLegalWidth := DigScope.ReportMaxScreenWidth();
  DigScope.OscSetCurMont( ScopMontage.MinMontNum);
  DigScope.OscSetHorizWidth( 0);      (* set default width. *)
  Status := Off;
END InitMonitor;


PROCEDURE CheckMonitor( VAR screenIsClear : BOOLEAN) : BOOLEAN;
  (* Do on-screen monitoring if requested. *)
  (* Returns false if no monitoring requested, or monitor is frozen. *)
  (* If returns true, caller must check Status; it may not have *)
  (* been set back to Display, in which case caller must process. *)

  TYPE
    MonitorStatusSet = SET OF MonitorStatusType;

  CONST
    (* the following operations are only defined if currChanSet. *)
    StatusesNeedChannel = MonitorStatusSet{
      ChannelTweaked,
      AdjustBase,
      VerticalGain};
    StatusesChangeChannel = StatusesNeedChannel +
      MonitorStatusSet{ TruncateToggle, FilterToggle, FilterLimits};

  VAR
    currChanSet : BOOLEAN;
    currChan    : CARDINAL;
    currMont    : CARDINAL;

  PROCEDURE DrawLabelsAndAxes;
  BEGIN
    DigScope.SetMontHorizLabel( ScopMontage.montageSpecs.
                montPtrArray[ currMont]^.OM.montageName);
    DigScope.OscDrawAndLabelAxes;    (* enters graphics mode if needed. *)
    screenIsClear := TRUE;
  END DrawLabelsAndAxes;


  PROCEDURE MontReset( allMont : BOOLEAN);
  BEGIN
    DigScope.ResetMontage( allMont);
    DrawLabelsAndAxes;
  END MontReset;


  PROCEDURE AdjustWidth( widthFlag : INTEGER);
    (* Adjusts the width, depending on the value of widthFlag:
       -2: half of present value.
       -1: double present value.
        0: no change.
       >0: specific number of seconds.

    Ensure that the rounding errors when lowering panel width, are
      reversed when increasing it again. E.g. if panel width had changed
      from 10 to 5 to 2 to 1 secs, it should increase by same route, not
      from 1 to 2 to 4 to 8 to 16 secs. *)
    VAR
      oldWidth, newWidth, origWidth, prevOrig : CARDINAL;
  BEGIN
    oldWidth := DigScope.ReportCurrentWidth();
    IF widthFlag >= 0 THEN
      newWidth := Numbers.Min(widthFlag, MaxLegalWidth);
    ELSIF widthFlag < -1 THEN
      (* Try to half the width *)
      newWidth := oldWidth DIV 2;
    ELSE
      (* Try to double the width *)
      newWidth := oldWidth * 2;
      IF newWidth <= MaxLegalWidth THEN
        (* be sure that small widths, doubled, return to original. *)
        origWidth := ScopMontage.SCM.panelWidthSecs;
        IF newWidth < origWidth THEN
          REPEAT
            prevOrig := origWidth;
            origWidth := origWidth DIV 2;
          UNTIL origWidth < newWidth;
          newWidth := prevOrig;
        END; (* if widthSecs *)
      ELSE
        newWidth := 0;        (* can't double it, so no change. *)
      END; (* if newWidth *)
    END; (* if widthFlag *)
    IF (newWidth # 0) AND (newWidth # oldWidth) THEN
      DigScope.OscHorizScale( newWidth);
      DigScope.OscClearScreen;
      screenIsClear   := TRUE;
    END; (* if newWidth *)
  END AdjustWidth;


  PROCEDURE CycleMontage( incr : INTEGER);
  BEGIN
    Numbers2.Cycle( currMont, incr, NumMontages);
    DigScope.OscSetCurMont( currMont);
    DrawLabelsAndAxes;
  END CycleMontage;


  PROCEDURE CyclePanel( incr : INTEGER);
    (* Cycle the panel cursor within the montage, up or down *)
    (* Panel off is treated as between first and last in cycle. *)
    VAR
      intChan : INTEGER;
      lastChan : INTEGER;
  BEGIN
    intChan := currChan;
    lastChan := DigScope.ReportLastChan();
    IF currChanSet THEN
      intChan := intChan + incr;
      IF (intChan < ScopMontage.MinMontChan) OR
         (intChan > lastChan)
      THEN
        DigScope.TurnOffActiveChan;
        RETURN;
      END; (* if intChan *)
    ELSIF incr > 0 THEN
      intChan := ScopMontage.MinMontChan;
    ELSE
      intChan := lastChan;
    END; (* if currChanSet *)
    currChan := intChan;
    DigScope.PutCursor( intChan);
  END CyclePanel;


BEGIN (* procedure CheckMonitor *)
  screenIsClear := FALSE;          (* is set TRUE in proc DrawLabelsAndAxes *)

  (* We check the following, which can persist for many calls, immediately, *)
  (* for speed, especially in real-time operation. *)
  IF Status = Display THEN
    RETURN TRUE;
  END;
  IF Status = Off THEN
    DigScope.TurnNoiseOff;
    RETURN FALSE;
  END;

  (* Now we check for transient events, that are cleared after processing. *)

  currMont := DigScope.ReportCurrentMontage();
  currChan := DigScope.ReportCurrentChannel();
  currChanSet := currChan # DigScope.NoChannel;
  IF NOT currChanSet AND (Status IN StatusesNeedChannel) THEN
    Status := Display;       (* ignore the message; not applicable. *)
    RETURN TRUE;
  END; (* if NOT *)

  CASE Status OF

      StartDisplay :
        (* this is set by the initiating process to request graphics mode. *)
        DrawLabelsAndAxes;

    | ChangeMontage :
        CycleMontage( Substatus);

    | ChangeChannel :
        CyclePanel( Substatus);

    | ResetAllMonts :
        DigScope.OscSetCurMont( ScopMontage.MinMontNum);
        MontReset( TRUE);

    | ResetMontage :
        IF Substatus = 0 THEN
          MontReset( FALSE);
        ELSIF currChanSet THEN
          DigScope.ResetCurrentChan;
          Status := ChannelTweaked;
        END;

    | ChangeWidth :
        AdjustWidth( Substatus);

    | VerticalGain :
        DigScope.ChangeGain( Substatus);

    | AdjustBase :
        DigScope.AdjustBaseline( Substatus);

    | GridToggle :
        IF Substatus = 0 THEN
          DigScope.ToggleGrid;
        ELSE
          DigScope.CycleGridColors(Substatus);
        END; (* if SubStatus *)

        IF currChanSet THEN
          Status := ChannelTweaked;
        ELSE
          DrawLabelsAndAxes;
        END;

    | TruncateToggle :
        DigScope.ToggleTruncation( VAL(BOOLEAN, Substatus));

    | FilterToggle : ;
        DigScope.TurnsFiltersOnOrOff(
          VAL(BOOLEAN, Substatus),
          VAL(BOOLEAN, Substatus2));

    | FilterLimits :;

    | AlarmToggle :
        DigScope.ToggleAlarm;

    | NoiseToggle :
        DigScope.ToggleNoise;

    | AlarmSleep :
        DigScope.NotifyAlarmSleep;
    ELSE
      RETURN TRUE;           (* Don't change: for user to process. *)
  END; (* case MonitorStatus *)

  IF Status IN StatusesChangeChannel THEN
    (* If this actually caused all channels to change (e.g. if Truncate or
       Filter were toggled for all channels), then it's up to the caller
       (PDDMenus) to clear the entire screen if desired. (If digitizing,
        we don't go back to change data already displayed.)
    *)
    Status := ChannelTweaked;
  ELSE
    Status := Display;
  END; (* if Status *)
  RETURN TRUE;
END CheckMonitor;

END DTMonAction. (* implementation module *)
(* CRC = 64171;100 03 22 23 21 16 *)
