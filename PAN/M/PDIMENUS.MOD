IMPLEMENTATION MODULE PDIMenus;
(*
Copyright (c) Delta Software, 1994-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  April 6, 2000 5:40PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Menu structure for Digitization (PassDigi).

  Implemented using module KeyProcess.

Revision History:
  November 23-28, 1994 - new. adapted from PDDMenus.
    Add ScrollMenu with Digi-specific commands, from old DTDialog.MOD>
    Make Oldest command more friendly.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  December 20, 1994 - use PDI not PDD help screen names.
  December 23, 1994 - in CallHelp, TurnNoiseOff.
  December 29-30, 1994 - replace proc ScrollMenu with RunScroll, and add
    (ctrl) left & right arrows to standard keys.
  January 5, 1995 - include "Begin_recording" in main menu. Support Home
    and End standard keys.
  January 5, 1995 - add WaitToBeginHelpFrame, and fix typo.
  January 13-14, 1995 - new Options submenus: AlarmMenu (was OptionsMenu),
    OnOffMenu (new: turn actual data on/off).
  February 18, 1995 - add FileMenu with StatusReport.
  May 25, 1996 - need to set BG color before status report; not consistent.
  March 19, 1997 - change option menu names to match new reality.
  August 6-7, 1997 - Permit toggling of Truncate and Filter settings even
    if no current channel is selected (then change entire montage, with
    on/off chosen in submenu)
    **** (Does not yet support Ctrl-F when no channel is active: beep.)
    Beep if up/down/zero/gain is attempted when no channel is active.
  September 20, 1997 - support Ctrl-W (Windows) to switch to text mode.
  April 6, 2000 -  ***** temporarily remove filter toggle. (Next is to
    put in full filter controls, as in PDDMenus).
*)
(* PMI: *)
IMPORT DspFiles, Key, ControlUtils, M2Strings, ScrnTypes, StrEdit,
  KbdInput, VWindows;
(* JM: *)
IMPORT KeyProcess, KbdInp2, Colors, VGAGraphics, StrEdit2, PassError;
(* PASS: *)
IMPORT PassTypes, DTMonAction, DTMonText, ScopMontage, DigScope, PassColor,
  DTStatus, DTDMABuffers, DTChannels, DTConfig, DTFileStatus;

CONST
  HelpIndexFrame       = "PDIHelpIndex";
  FileMenuHelpFrame    = "PDIFileMenuHelp";
  LayoutMenuHelpFrame  = "PDILayoutMenuHelp";
  LinesMenuHelpFrame   = "PDILinesMenuHelp";
  ResetMenuHelpFrame   = "PDIResetMenuHelp";
  ScrollMenuHelpFrame  = "PDIScrollMenuHelp";
  WaitToBeginHelpFrame = "PDIWaitToBeginHelp";
  OptionsMenuHelpFrame = "PDIOptionMenuHelp";
  AlarmMenuHelpFrame   = "PDIOptionMenuHelp";
  OnOffMenuHelpFrame   = "PDIOptionMenuHelp2";

TYPE
  PromptType = ARRAY [0..110] OF CHAR; (* includes space for ~ chars. *)
  (* enumerate the standard keys, accessible from any menu: *)
  StandardKeysEnum = (
    XCancel, XTopMenu, XHelp, XWindows,
    XNextMont, XPrevMont, XNextChan, XPrevChan,
    XWidthUp, XWidthDown, XGainUp, XGainDown,
    XFilterToggle, XGridToggle, XQuietToggle, XSleepAlarm,
    XScrollHere, XScrollLeft, XScrollRight, XScrollLeft2, XScrollRight2,
    XScrollFirst, XScrollLast
    );
  OnOffEnum = (IsOn, IsOff, IsNeither);

VAR
  (* hold the keynums which invoke the standard keys from every menu: *)
  standardKeys :
    ARRAY [MIN(StandardKeysEnum)..MAX(StandardKeysEnum)] OF CARDINAL;
  menuColorsSaved : BOOLEAN;
  waitForScreenToClear : BOOLEAN;      (* normally false *)
  saveMainFore, saveMainBack, saveMenuBack : Colors.AColor;

  topMenuInvoked : BOOLEAN;
  inHelp : BOOLEAN;
  inScroll : BOOLEAN;


PROCEDURE HitAnyKey() : CARDINAL;
BEGIN
  RETURN KbdInput.KeyHit( KbdInput.AnyKeyNum);  (** TRANSFER to Main **)
END HitAnyKey;


PROCEDURE BeginMenus;
  (* Initialize menu display and processing *)
BEGIN
  KeyProcess.ReserveKeyProcessMem( 2500);        (**** Bigger than needed? *)
  KeyProcess.BeginKeyProcess( MainMenu);
  inHelp := FALSE;
  inScroll := FALSE;
END BeginMenus;


PROCEDURE ClearMenuLine;
BEGIN
  DTMonText.WritePromptWithEmphasis("");
END ClearMenuLine;


PROCEDURE CheckForQuit;
BEGIN
  IF DTMonText.YesOrNo( "Are you sure you want to stop digitizing") THEN
    ClearMenuLine;
    StopRequested := TRUE;
    KeyProcess.KeyProcessEndsItself;(** TRANSFER to main process forever *)
  END;
END CheckForQuit;


PROCEDURE RestoreMenuColors;
BEGIN
  VGAGraphics.SetForeground( PassColor.MenuFg);
  VGAGraphics.SetBackground( saveMenuBack);
END RestoreMenuColors;


PROCEDURE CheckMenus;
  (* Assumes that user has pressed a key, and handles it.
     Client must first verify that KeyProcess.ReadyForKeyCheck is true.
     This is the only place where the main process transfers control
     to the key process.

     Implementation note: This proc is called from the main process.
     If a key has been struck, or the key process wants to be returned to,
     it transfers to key process.
     The main work here is saving and restoring colors: the actual menu
     traversal is done in the keyprocess.
   *)
BEGIN
  (* Restore colors for menu process **** should migrate to DTMonText? *)
  saveMainFore := VGAGraphics.GetForeground();
  saveMainBack := VGAGraphics.GetBackground();
  RestoreMenuColors;

  KeyProcess.KeyCheck;           (** TRANSFER TO MENU PROCESS **)

  (* Save colors from menu process and restore normal colors. *)
  IF NOT inHelp THEN
    saveMenuBack := VGAGraphics.GetBackground();
  END;
  VGAGraphics.SetForeground( saveMainFore);
  VGAGraphics.SetBackground( saveMainBack);
END CheckMenus;


(** ** All following procedures are internal, part of key process ** **)

PROCEDURE MakePrompt( VAR dest : PromptType;
                      part1 : ARRAY OF CHAR;
                      selector : BOOLEAN; ifTrue, ifFalse : ARRAY OF CHAR;
                      part2 : ARRAY OF CHAR
                    );
  (* construct a 3-part prompt whose middle fragment depends on "selector" *)
BEGIN
  M2Strings.Assign( part1, dest);
  IF selector THEN
    StrEdit.Append( dest, ifTrue);
  ELSE
    StrEdit.Append( dest, ifFalse);
  END;
  StrEdit.Append( dest, part2);
END MakePrompt; (* procedure *)


PROCEDURE StatusN( status : DTMonAction.MonitorStatusType; n : INTEGER);
BEGIN
  (* be sure that an old status has been processed before doing the next one. *)
  LOOP
    MonitorActive := TRUE; (* because scroll may have turned it off. *)
    CASE DTMonAction.Status OF
      DTMonAction.Display,
      DTMonAction.ChannelTweaked,
      DTMonAction.Off:
        EXIT;
      ELSE
        KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
    END; (* case *)
  END; (* loop  *)
  DTMonAction.Status := status;
  DTMonAction.Substatus := n;
END StatusN;


PROCEDURE StatusIfActive( status : DTMonAction.MonitorStatusType; n : INTEGER);
BEGIN
  IF ChanIsActive() THEN
    StatusN( status, n);
  ELSE
    PassError.Beep;
  END;
END StatusIfActive;


PROCEDURE Status0( status : DTMonAction.MonitorStatusType);
BEGIN
  StatusN(status, 0);
END Status0;


PROCEDURE CallHelp( helpFrameName : ARRAY OF CHAR);
  (* Can be called from any proc that is called within the key process. *)
  VAR
    thisFrame : ScrnTypes.AFrameName;
BEGIN
  MonitorActive := FALSE;    (* makes Status not even be checked... *)
  inHelp := TRUE;
  DigScope.TurnNoiseOff;
  ClearMenuLine;
  M2Strings.Assign( helpFrameName, thisFrame);
  ControlUtils.FrameSeqReturn( DspFiles.MainFrame, thisFrame);
  RestoreMenuColors;
  waitForScreenToClear := TRUE;
  inHelp := FALSE;
  Status0( DTMonAction.StartDisplay); (* must redraw screen. *)
END CallHelp;

PROCEDURE TempTextMode;
  (* Temporarily leave graphics mode so that Win95 user can visit another
     window. *)
  VAR
    str : ARRAY [0..200] OF CHAR;
    keyhit : CARDINAL;
BEGIN
  MonitorActive := FALSE;    (* makes Status not even be checked... *)
  DigScope.TurnNoiseOff;
  DigScope.OscTextMode;
  (* can't use PassError.MessageBox3 because it turns KeyProcess off. *)
  StrEdit2.Concat4( "Display of group ", DTConfig.COI.GroupName,
    " is temporarily paused in text mode, but digitizing continues. ",
    "Press any key to continue.", str);
  VWindows.MsgBox( str, KbdInput.AnyKeyNum, keyhit);
  waitForScreenToClear := TRUE;
  Status0( DTMonAction.StartDisplay); (* must redraw screen. *)
END TempTextMode;



PROCEDURE SpecifyWidth;
  VAR
    width : CARDINAL;
BEGIN
  width := ScopMontage.SCM.panelWidthSecs;
  IF DTMonText.ReadCardinal("New screen width (seconds): ", width, 3) THEN
    StatusN( DTMonAction.ChangeWidth, width);
  END;
END SpecifyWidth;



PROCEDURE InitStandardKeys;
  CONST
    CtrlBase = ORD("A") - 1;
    CtrlF = ORD("F")-CtrlBase;
    CtrlG = ORD("G")-CtrlBase;
    CtrlQ = ORD("Q")-CtrlBase;
    CtrlW = ORD("W")-CtrlBase;
BEGIN
  standardKeys[ XCancel      ] := Key.Escape;
  standardKeys[ XTopMenu     ] := Key.F10;
  standardKeys[ XHelp        ] := Key.F1;
  standardKeys[ XWindows     ] := CtrlW;
  standardKeys[ XNextMont    ] := Key.PgDn;
  standardKeys[ XPrevMont    ] := Key.PgUp;
  standardKeys[ XNextChan    ] := Key.CtrlPgDn;
  standardKeys[ XPrevChan    ] := Key.CtrlPgUp;
  standardKeys[ XWidthUp     ] := ORD("-");
  standardKeys[ XWidthDown   ] := ORD("+");
  standardKeys[ XGainUp      ] := Key.Down;
  standardKeys[ XGainDown    ] := Key.Up;
  standardKeys[ XFilterToggle] := CtrlF;
  standardKeys[ XGridToggle  ] := CtrlG;
  standardKeys[ XQuietToggle ] := CtrlQ;
  standardKeys[ XSleepAlarm  ] := Key.BackSpace;
  standardKeys[ XScrollHere  ] := ORD(" ");
  standardKeys[ XScrollLeft  ] := Key.Left;
  standardKeys[ XScrollRight ] := Key.Right;
  standardKeys[ XScrollLeft2 ] := Key.CtrlLeft;
  standardKeys[ XScrollRight2] := Key.CtrlRight;
  standardKeys[ XScrollFirst ] := Key.Home;
  standardKeys[ XScrollLast  ] := Key.End;
END InitStandardKeys;


PROCEDURE ChangeMontage( n : INTEGER);
  (* Called from Key process. *)
  (* cycles to next (1) or prev (-1) montage, then transfers back to *)
  (* main process before continuing. *)
BEGIN
  StatusN( DTMonAction.ChangeMontage, n);
  waitForScreenToClear := TRUE;
END ChangeMontage;


PROCEDURE WaitIfNecessary;
  (* If waitForScreenToClear, then the next menu cannot be displayed
    until the main process has had its turn, so transfer to it before
    continuing.
  *)
BEGIN
  IF waitForScreenToClear THEN
    (* Wait for the main process to clear the screen after it detects
        and implements the most recent command. *)
    KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
    waitForScreenToClear := FALSE;
  END;
END WaitIfNecessary; (* procedure *)



PROCEDURE DoMenu1
          ( prompt  : ARRAY OF CHAR;   (* in - prompt with emphases *)
            chars   : ARRAY OF CHAR;   (* in - menu keystrokes *)
            color   : Colors.AColor (* in- background color *)
          )         : CARDINAL;        (* out - index of keystroke, + 3 *)
  (* Returns 1 if escape key pressed, 2 if Help key pressed,
    3 if first char pressed, etc.
    If "standard" key (e.g. arrows) is pressed, processes the key and
    returns 0.
  *)
  CONST
    CancelValue = 1;
    HelpValue   = 2;
    FirstFreeValue = 3;
  VAR
    keyIndx : CARDINAL;
BEGIN (* procedure DoMenu1 *)
  LOOP
    WaitIfNecessary;

    VGAGraphics.SetBackground( color);
    DTMonText.WritePromptWithEmphasis( prompt);
    IF topMenuInvoked THEN
      RETURN CancelValue;
    END;
    (* transfers to main process while waiting for keystroke *)
    IF KbdInp2.WaitForKeys( chars, standardKeys, keyIndx) THEN  (* TRANSFER *)
      RETURN keyIndx + FirstFreeValue;
    END;

    (* not found among "chars", so it was a standard keystroke: *)
    CASE VAL(StandardKeysEnum, keyIndx) OF
        XCancel:      RETURN CancelValue;
      | XTopMenu:     topMenuInvoked := TRUE; RETURN CancelValue;
      | XHelp:        RETURN HelpValue;
      | XWindows:     TempTextMode;
      | XNextMont:    ChangeMontage( 1);
      | XPrevMont:    ChangeMontage( -1);
      | XNextChan:    StatusN( DTMonAction.ChangeChannel, 1);
                      waitForScreenToClear := TRUE;
      | XPrevChan:    StatusN( DTMonAction.ChangeChannel, -1);
                      waitForScreenToClear := TRUE;
      | XWidthUp:     StatusN( DTMonAction.ChangeWidth, -1);
                      waitForScreenToClear := TRUE;
      | XWidthDown:   StatusN( DTMonAction.ChangeWidth, -2);
                      waitForScreenToClear := TRUE;
      | XGainUp:      StatusIfActive( DTMonAction.VerticalGain, 1);
      | XGainDown:    StatusIfActive( DTMonAction.VerticalGain, -1);
      | XFilterToggle: PassError.Beep;
      | XGridToggle:  Status0( DTMonAction.GridToggle);
                      waitForScreenToClear := TRUE;
      | XQuietToggle: Status0( DTMonAction.NoiseToggle);
      | XSleepAlarm:  Status0( DTMonAction.AlarmSleep);
      | XScrollHere:  IF NOT inScroll THEN RunScroll(0); END;
      | XScrollLeft:  RunScroll( -1);
      | XScrollRight: RunScroll(  1);
      | XScrollLeft2: RunScroll( -10);
      | XScrollRight2:RunScroll(  10);
      | XScrollFirst: RunScroll( MIN(INTEGER));
      | XScrollLast:  RunScroll( MAX(INTEGER));
    END; (* case VAL *)
    RETURN 0;
  END; (* loop  *)
END DoMenu1;


PROCEDURE DoMenu
          ( prompt  : ARRAY OF CHAR;   (* in - prompt with emphases *)
            chars   : ARRAY OF CHAR    (* in - menu keystrokes *)
          )         : CARDINAL;        (* out - index of keystroke, + 3 *)
  (* Can be called from any proc that is called within the key process.
    Prompt should be of form for WritePromptWithEmphasis.
    Returns 0 if a standard keystroke was pressed and has been processed,
    1 if Escape, 2 if Help, 3 if first char, etc.
  *)
  (* Just like DoMenu1, except assumes specific menu background color. *)
BEGIN
  RETURN DoMenu1( prompt, chars, PassColor.LowerMenuBg);
END DoMenu;


(*-------------------------------------------------------------------------*)


PROCEDURE MainMenu;
  (* Never returns (top level of a concurrent key process). *)

  CONST
    Prompt1 = "~Main menu: ";
    Prompt2 = " ~File ~Scroll ~Layout ~Options ~Help ~Quit";
    MenuChars  = "BFSOHLQ";
  TYPE
    MenuEnum =
    (Standard, Cancel, HelpKey, BeginRec, File, Scroll, Options, Help, Layout,
     Quit);
  VAR
    prompt : PromptType;
    waitingToBegin : BOOLEAN;
BEGIN
  InitStandardKeys;
  StopRequested := FALSE;
  waitingToBegin := TRUE;
  waitForScreenToClear := TRUE;
  saveMenuBack := PassColor.MainMenuBg;
  LOOP
    topMenuInvoked := FALSE;
    MakePrompt( prompt, Prompt1, waitingToBegin, "~Begin-recording", "",
                Prompt2);
    CASE VAL(MenuEnum, DoMenu1( prompt, MenuChars, PassColor.MainMenuBg)) OF
        Standard:   WaitIfNecessary;
      | Cancel:     (* requires explicit quit *)
      | Help,
        HelpKey:
          IF waitingToBegin THEN
            CallHelp( WaitToBeginHelpFrame);
          ELSE
            CallHelp( HelpIndexFrame);
          END;
      | BeginRec:
          IF waitingToBegin THEN
            waitingToBegin := FALSE;
            DTDMABuffers.StartRecording;
            DTStatus.NotifyLiftoff;
            waitForScreenToClear := TRUE;
            Status0( DTMonAction.StartDisplay);
          END;
      | File  :     FileMenu;
      | Scroll:     RunScroll(0);
      | Layout:     LayoutMenu;
      | Options:    OptionsMenu;
      | Quit:       CheckForQuit;
    END; (* case response *)
  END; (* loop  *)
END MainMenu;


PROCEDURE RunScroll( scrollDelta : INTEGER);
  CONST
    Prompt =
"~Scroll back: press Left/Right, Ctrl-Left/Right, or Home/End. Press Escape to return to normal";
    MenuChars  = "";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey);
BEGIN
  StatusN( DTMonAction.Scroll, scrollDelta);
  IF inScroll THEN
    RETURN;  (* e.g. left arrow detected from within this proc already. *)
  END;
  inScroll := TRUE;
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:   ;
      | Cancel:     EXIT;
      | HelpKey:    CallHelp( ScrollMenuHelpFrame);
    END; (* case VAL *)
  END; (* loop  *)
  Status0( DTMonAction.ScrollOff);
  inScroll := FALSE;
END RunScroll;


(*-------------------------------------------------------------------------*)
PROCEDURE FileMenu;
  CONST
    Prompt = "~File menu: ~Status-report";
    MenuChars  = "S";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, StatusReport);
  VAR
    dumCard : CARDINAL;
BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( FileMenuHelpFrame);
      | StatusReport :
          MonitorActive := FALSE;    (* makes Status not even be checked... *)
          DigScope.TurnNoiseOff;
          VWindows.SetForeColor( PassColor.DigStatus );
          VWindows.SetBackColor( Colors.LightGrey ); (**** s.b PassColors.  *)
          DTFileStatus.ShowReport;
          DTMonText.PromptMessage("Press any key to resume display");
          dumCard := HitAnyKey();
          RestoreMenuColors;
          waitForScreenToClear := TRUE;
          Status0( DTMonAction.StartDisplay); (* must redraw screen. *)
    END; (* case VAL *)
  END; (* loop  *)
END FileMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE LayoutMenu;
  CONST
    Prompt =
"~Layout menu: ~Lines ~Truncate ~Up ~Down ~Zero-offset ~Width ~Reset";
    MenuChars  = "LFTUDZWR";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Lines, Filter, Truncate,
                Up, Down, Zero, Width, Reset);

  PROCEDURE AdjustBase( subParam : INTEGER );
  BEGIN
    StatusIfActive( DTMonAction.AdjustBase, subParam);
  END AdjustBase;

BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( LayoutMenuHelpFrame);
      | Lines:    LinesMenu;
      | Filter:   PassError.Beep;
      | Truncate: LayoutToggleMenu( DTMonAction.TruncateToggle, "truncation");
      | Up:       AdjustBase(1);
      | Down:     AdjustBase(-1);
      | Zero:     AdjustBase(0);
      | Width:    SpecifyWidth;
      | Reset:    ResetMenu;
    END; (* case VAL *)
  END; (* loop  *)
END LayoutMenu;


(*-------------------------------------------------------------------------*)
PROCEDURE LinesMenu;
  CONST
    Prompt =
"~Layout Lines menu: ~Grid-spacing ~Color";
    MenuChars  = "GC";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Spacing, Color);
BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:     RETURN;
      | HelpKey:    CallHelp( LinesMenuHelpFrame);
      | Spacing:
          Status0( DTMonAction.GridToggle);
          waitForScreenToClear := TRUE;
      | Color:
          StatusN( DTMonAction.GridToggle, 1);
          waitForScreenToClear := TRUE;
    END; (* case VAL *)
  END; (* loop  *)
END LinesMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE ResetMenu;
  CONST
    Prompt1 = "~Layout Reset menu: ";
    Prompt2 = " ~Montage ~All-montages";
    MenuChars  = "CMA";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Channel, Montage, All);
  VAR
    prompt : PromptType;
    chanSelected : BOOLEAN;
BEGIN
  LOOP
    chanSelected := DigScope.ReportCurrentChannel() # DigScope.NoChannel;
    MakePrompt( prompt, Prompt1, chanSelected, "~Channel", "       ", Prompt2);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( ResetMenuHelpFrame);
      | Channel:
          IF chanSelected THEN
            StatusN( DTMonAction.ResetMontage, 1);
            EXIT;
          END; (* if chanSelected *)
      | Montage:
          Status0( DTMonAction.ResetMontage);
          waitForScreenToClear := TRUE;
          EXIT;
      | All:
          Status0( DTMonAction.ResetAllMonts);
          waitForScreenToClear := TRUE;
          EXIT;
    END; (* case VAL *)
  END; (* loop  *)
END ResetMenu;

PROCEDURE ChanIsActive() : BOOLEAN;
  (* Is some channel active? *)
BEGIN
  RETURN DigScope.ReportCurrentChannel() # DigScope.NoChannel;
END ChanIsActive;


PROCEDURE LayoutToggleMenu
          ( status : DTMonAction.MonitorStatusType;
            name   : ARRAY OF CHAR
          );
  VAR
    onOffVal : OnOffEnum;
BEGIN (* procedure LayoutToggleMenu *)
  LOOP
    onOffVal := IsNeither;
    IF ChanIsActive() THEN
      Status0( status);
      EXIT;  (* User toggled a single channel*)
    ELSIF NOT OnOffSubmenu( "For every channel in this montage, turn ", name,
                            LayoutMenuHelpFrame, onOffVal, onOffVal)
    THEN
      EXIT; (* User escaped from on/off menu. *)
    ELSIF onOffVal # IsNeither THEN
      StatusN( status, ORD(onOffVal=IsOn));
      KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
      DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
      waitForScreenToClear := TRUE;
      (* User set or reset all channels in montage *)
    ELSIF ChanIsActive() THEN
      EXIT; (* User caused a chan to be active, so can't set all chans now. *)
    END;
  END;
END LayoutToggleMenu;


PROCEDURE OptionsMenu;
  CONST
    Prompt = "~Digitization Options menu: ~Alarm ~Digitization-on/off";
    MenuChars  = "AD";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Alarm, OnOff);
BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:     RETURN;
      | HelpKey:    CallHelp( OptionsMenuHelpFrame);
      | Alarm:      AlarmMenu;
      | OnOff:      OnOffMenu;
    END;
  END;
END OptionsMenu;


PROCEDURE AlarmMenu;
  CONST
    Prompt1 = "~Digitization Alarm menu: ~Alarm-toggle";
    Prompt2 = " ~Quiet-toggle ~Sleep-alarm";
    MenuChars  = "AQS";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Alarm, Quiet, Sleep);
  VAR
    prompt : PromptType;
    chanSelected : BOOLEAN;
BEGIN
  LOOP
    chanSelected := DigScope.ReportCurrentChannel() # DigScope.NoChannel;
    MakePrompt( prompt, Prompt1, chanSelected, "-channel", "-montage", Prompt2);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( AlarmMenuHelpFrame);
      | Alarm: Status0( DTMonAction.AlarmToggle);
      | Quiet: Status0( DTMonAction.NoiseToggle);
      | Sleep: Status0( DTMonAction.AlarmSleep);
    END; (* case VAL *)
  END; (* loop  *)
END AlarmMenu;



(* This procvar type, and the two procs instances of it which follow, are
  used in OnOffMenu.
*)
TYPE
  ChanNumProcType = PROCEDURE( CARDINAL) : PassTypes.ChannelRange;

PROCEDURE DigChanFromChanSeq( chanSeq : CARDINAL) : PassTypes.ChannelRange;
BEGIN
  RETURN DTChannels.CHI.ChanNums[chanSeq];
END DigChanFromChanSeq;

PROCEDURE DigChanFromMontChan( montChan : CARDINAL) : PassTypes.ChannelRange;
BEGIN
  RETURN DigScope.DigChanNum( montChan);
END DigChanFromMontChan;


PROCEDURE OnOffMenu;
  CONST
    Prompt1 = "~Digitization On-off menu: ";
    Prompt2 = "Channel  ~Montage  ~All-channels";
    MenuChars  = "CMA";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Channel, Montage, AllChans);
  VAR
    prompt : PromptType;
    offSwitches : DTDMABuffers.SetOfChannels;


  PROCEDURE CheckChannel( VAR montChan : ScopMontage.MontChanCount) : BOOLEAN;
    (* returns true if channel is selected, and sets montChan. *)
  BEGIN
    montChan := DigScope.ReportCurrentChannel();
    RETURN montChan # DigScope.NoChannel;
  END CheckChannel;


  PROCEDURE ChannelIsOn() : BOOLEAN;
    VAR
      dumChan : ScopMontage.MontChanCount;
  BEGIN
    RETURN CheckChannel( dumChan);
  END ChannelIsOn;


  PROCEDURE ProcessChannels( firstChan, lastChan : CARDINAL;
                             chanNumProc : ChanNumProcType;
                             name : ARRAY OF CHAR
                           ) : BOOLEAN;
    (* chanNumProc converts any number in [firstChan..lastChan] to a
      digitization channel number.
      First checks if all the channels in the range are the same.
      If they are, then the only option will be to toggle them to
      the opposite state. If they vary, then they may be turned either
      on or off.
    *)
    VAR
      chan : CARDINAL;
      digChan : PassTypes.ChannelRange;
      onOffVal,onOffVal2 : OnOffEnum;
  BEGIN
    FOR chan := firstChan TO lastChan DO
      digChan := chanNumProc( chan);
      IF digChan IN offSwitches THEN
        onOffVal2 := IsOff;
      ELSE
        onOffVal2 := IsOn;
      END;
      IF chan = firstChan THEN
        onOffVal := onOffVal2;
      ELSIF onOffVal # onOffVal2 THEN
        onOffVal := IsNeither;
      END;
    END;

    IF NOT OnOffSubmenu( "Turn digitization for ", name, OnOffMenuHelpFrame,
                         onOffVal, onOffVal)
    THEN
      RETURN FALSE;
    END;
    IF onOffVal # IsNeither THEN
      FOR chan := firstChan TO lastChan DO
        digChan := chanNumProc( chan);
        IF onOffVal = IsOn THEN
          EXCL( offSwitches, digChan);
        ELSE
          INCL( offSwitches, digChan);
        END;
      END;
      DTDMABuffers.NotifyWhichChansAreOff( offSwitches);
      DTStatus.NotifyOnOffChanged;
    END;
    RETURN TRUE;
  END ProcessChannels;


  PROCEDURE ProcessChannel;
    VAR
      montChan : ScopMontage.MontChanCount;
  BEGIN
    WHILE CheckChannel(montChan) AND
          ProcessChannels( montChan, montChan, DigChanFromMontChan,
                           "current channel")
    DO
    END;
  END ProcessChannel;


  PROCEDURE ProcessMontage;
  BEGIN
    (* note: user may switch montage within an iteration, so last chan changable: *)
    WHILE ProcessChannels( ScopMontage.MinMontChan, DigScope.ReportLastChan(),
                           DigChanFromMontChan,
                           "all channels in this montage")
    DO
    END;
  END ProcessMontage;


  PROCEDURE ProcessAllChans;
  BEGIN
    WHILE ProcessChannels( 0, DTConfig.COI.NumChannels-1,
                           DigChanFromChanSeq,
                           "all channels")
    DO
    END;
  END ProcessAllChans;


BEGIN
  DTDMABuffers.ReportWhichChansAreOff( offSwitches);
  LOOP
    MakePrompt( prompt, Prompt1, ChannelIsOn(), "~", "", Prompt2);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( OnOffMenuHelpFrame);
      | Channel:  ProcessChannel;
      | Montage:  ProcessMontage;
      | AllChans: ProcessAllChans;
    END; (* case VAL *)
  END; (* loop  *)
END OnOffMenu;


PROCEDURE OnOffSubmenu( str1, str2, helpName : ARRAY OF CHAR;
                        initialValue : OnOffEnum;
                        VAR result   : OnOffEnum
                      )              : BOOLEAN;  (* false if cancel *)
  (* Returns when on or off or cancel is chosen. *)
  CONST
    PromptOn      = ":  on o~Ff";
    PromptOff     = ":  o~N off";
    PromptNeither = ":  o~N o~Ff";
    MenuChars  = "NF";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, TurnOn, TurnOff);
  VAR
    prompt : PromptType;
BEGIN
  CASE initialValue OF
      IsOn      : prompt := PromptOn;
    | IsOff     : prompt := PromptOff;
    | IsNeither : prompt := PromptNeither;
  END;
  StrEdit2.Concat4( "~", str1, str2, prompt, prompt);
  result := IsNeither;
  LOOP
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;
                  RETURN TRUE;
      | Cancel:   RETURN FALSE;
      | HelpKey:  CallHelp( helpName);
      | TurnOn:   IF initialValue # IsOn THEN
                    result := IsOn;
                    RETURN TRUE;
                  END;
      | TurnOff:  IF initialValue # IsOff THEN
                    result := IsOff;
                    RETURN TRUE;
                  END;
    END; (* case VAL *)
  END; (* loop  *)
END OnOffSubmenu;



BEGIN  (* module PDIMenus *)
  menuColorsSaved := FALSE;
END PDIMenus.
(* CRC = 41219;100 04 06 17 43 14 *)
