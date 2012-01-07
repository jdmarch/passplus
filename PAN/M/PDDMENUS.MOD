IMPLEMENTATION MODULE PDDMenus;
(*
Copyright (c) Delta Software, 1993-2004. All rights reserved.
System:     PASS PLUS
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Menu structure for Visual Scoring (PassDisp).

  Implemented using module KeyProcess.

Revision History:
  October 9, 1993 - extracted from PDDMain. Then converted to using
    registered message handlers: cleaner.
  October 10, 1993 - new WhereIs menu. Goto menu is now just Min,Hr, TC, Page.
  October 12, 1993 - use new var waitForScreenToClear to centralize calls
    to WaitForKeyCheck when we can't redraw menu immediately (because command
    is about to clear the screen.)
  October 12, 1993 - Clean up proc SpecifyWidth using changes in DTMonAction,
    also corresponding changes in width halve/double.
    Clean up proc ResetMenu to distinguish between reset chan & reset montage.
    Adapt to changes in module PDDScEdit, affecting EditMenu and (newly
    implemented) WhereIsMenu.
    New type (in DEF) MsgHandler, which takes integer param and returns bool
    status; makes handler calls a bit more complex internally but more
    flexible, and simpler externally.
  October 15, 1993 implement LastEdit.
  October 19-20, 1993 - in EditMenu, new SpaceBar option invokes MMConfirmScore
    to permit default carryover of stage score from previous page.
  October 23-25, 1993 - use IMAllowEdit instead of IMAutoIsOn, in main menu.
    Extract new proc WaitIfNecessary to give this time to be tested (so
    Edit menu will be disabled when appropriate.)
    Add MMSaveReminder call in DoMenu1: not ideal, but tolerable.
  October 30-November 2, 1993 - new proc WhereWhereMenu for detail on searching.
    Use new messages MMFindWhat and MMFindWhere, an ugly hack.
    Require explicit quit, not escape from main menu.
    Remove some prompts that have not been implemented (page advance,
    where is NREM/REM).
    Add MMFindChange. Change MMJumpMark to MMFindMark, to implement
    full WhereIs mark and change. Add MMToggleProtect, IMProtected.
    New internal prompt MakePrompt to routinize the creation of alternate
    prompts.
  November 4, 1993 - Testing a simple graphics help screen; works great!
  November 5-13, 1993 - multi-file interface in File menu. If not AllowEdit,
    don't disable mark toggle. Add Save and MarkToggle speed keys.
    Disable options in FileMenu and WhereIsMenu if not IMIsFileOpen.
    Actual help index frame name used. Still not context-sensitive.
    Don't call SetGraphicText and RestoreTextText for help screens:
    this will now be done in DigScope.
    New proc CallHelp. Revise DoMenu1 and all MenuEnum types in menu procs
    so that help is now more context sensitive.
    Always default width to original value.
    Remove gain from layout menu. Text calls to DigScope are now in DTMonText.
    Print screen must change color (or its background assessment is
    incorrect) and remove menu line (for cleanliness.)
  November 15, 1993 - switch GainUp and GainDown - they got switched somewhere
    along the line.
  December 4-11, 1993 - change speedkeys from Alt-x to Ctrl-x (except Mark
    must be Ctrl-K not Ctrl-M because stupid keyboard routine).
    New lines option Time-ticks, calls new message MMTimeTicks.
    Change DoMenu2 to DoMenu, and export it. New proc EditStage in proc
    EditMenu, to make Stage submenu sticky.
    Add OptionsMenu, with EM-0-5:turn-on/off
    Add Ctrl-B in standard keys to run proc MeasuringBox, and new proc
    RedrawScreen to wait until main process actually finishes refresh.
    Move Page-Marks toggle from LayoutLines to Options menu.
  February 7-9, 1994 - add MMCalcCycles. Add CalcCycles item to menu.
    Increase PromptType from 101 to 111 chars to leave room for ~ chars.
  July 22, 1994 - in proc EditMenu, don't leave edit menu with escape;
    require Quit keystroke to do that. Implement TopMenu key (F10) that
    will jump to the top menu from any menu.
  September 8, 1994 - remove Boxsize and EM05 options from OptionsMenu
    (now handled in PDDParms).
  October 11-12, 1994 - adapt to new param in proc PDDBox.RunBox, so that
    user can change current channel without leaving box run. Also, if
    user requests box when no channel is current, make the top channel
    current. (All in proc MeasuringBox.)
    In ScoreFileMenu, command ChangeSubject, set waitForScreenToClear true,
    because channels may change between black and grey (i.e. screen redraw).
  November 19-21, 1994 - prepend record name SCM to panelWidthSecs.
    Add Options/Alarm, Options/Quiet, Ctrl-Q.
  November 25, 1994 - Make Options/Alarm menu text be sensitive to
    whether a channel is selected. Also after channel selection changed,
    need to wait for the main process.
  December 1, 1994 - in MeasuringBox: screen is not fully cleared after
    CallHelp; fix this.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  February 11, 1995 - when print screen, put identifier info on bottom
    line: group number, digi date/time, comments.
  February 21, 1995 - rename COI.DigiDateTime to COI.SleepDateTime.
  February 26, 1995 - Print graphic screen (PassPGraph) from PDDMain
    (in main process), not from this module (in key process) to avoid stack
    overflow in key process.
  March 7, 1995 - enhance export: add binary export, and export page count.
  May 21, 1996 - add call to PDDStatus.ShowReport;
  May 25-26, 1996 - need to set BG color before status report; not consistent.
    Option to clear screen after measuring box (for use with "Mark"ed box).
  August 6, 1997 - add Ctrl-T to switch temporarily to Text mode (so Win95 user
    can switch to other window.) New exported proc TempTextMode.
  August 6-10, 1997 - Permit toggling of Truncate and Filter settings even
    if no current channel is selected (then change entire montage, with
    on/off chosen in submenu).
    **** (Does not yet support Ctrl-F when no channel is active: beep.)
    Beep if up/down/zero/gain is attempted when no channel is active.
    Add GreyLines toggle to Options menu.
    Add Named-binary-export command. Move export commands into export submenu.
  September 10, 1997 - increase key process memory from 2500 to 3500 to
    deal with large (over 500K) stack requirements processing critical error
    (especially constructing the error msg).
  September 20, 1997 - Ctrl-W, not Ctrl-T.
  September 26, 1998 - F3 / Sh-F3 for Find Next / Previous.
  March 19-April 3, 2000 - adjustable filter control. Change truncate from
    toggle to explicit on/off.
	January 26, 2004 - support SaveScreen.
	March 10, 2005 - if "analysis only", don't permit score file menu
*)
(* PMI: *)
IMPORT DspFiles, Key, ControlUtils, M2Strings, ScrnTypes, StrEdit,
  KbdInput, VWindows, PosUtils;
(* JM: *)
IMPORT KeyProcess, KbdInp2, Colors, VGAGraphics, StrEdit2;
(* PASS: *)
IMPORT PassError, DTMonAction, DTMonText, PDDTypes, PDDScFind,
  ScopMontage, DigScope, DigScop0, PDDBox, PassColor, DTConfig,
  PDDStatus, PDDExport, PassBegEnd;

CONST
  HelpIndexFrame       = "PDDHelpIndex";
  FileMenuHelpFrame    = "PDDFileMenuHelp";
  DigFileMenuHelpFrame = "PDDDigFileMenuHelp";
  EditMenuHelpFrame    = "PDDEditMenuHelp";
  ScrollMenuHelpFrame  = "PDDScrollMenuHelp";
  GotoMenuHelpFrame    = "PDDGotoMenuHelp";
  WhereIsMenuHelpFrame = "PDDWhereIsMenuHelp";
  LayoutMenuHelpFrame  = "PDDLayoutMenuHelp";
  LinesMenuHelpFrame   = "PDDLinesMenuHelp";
  FilterMenuHelpFrame  = "PDDFilterMenuHelp";
  TruncateMenuHelpFrame  = "PDDTruncMenuHelp";
  ResetMenuHelpFrame   = "PDDResetMenuHelp";
  OptionsMenuHelpFrame = "PDDOptionsMenuHelp";
  (*  StageMenuHelpFrame is defined in PDDScEdit. *)
  (*  BoxHelpFrame is defined in PDDBox. *)

TYPE
  PromptType = ARRAY [0..110] OF CHAR; (* includes space for ~ chars. *)
  (* enumerate the standard keys, accessible from any menu: *)
  StandardKeysEnum = (
    XCancel, XTopMenu, XHelp, XForward, XBackward, XBigForward, XBigBackward,
    XNextMont, XPrevMont, XNextChan, XPrevChan,
    XWidthUp, XWidthDown, XGainUp, XGainDown,
    XSave, XMarkToggle, XFilter, XGridToggle, XBox, XQuietToggle,
    XTextMode, XFindNext, XFindPrev
    );

VAR
  (* hold the keynums which invoke the standard keys from every menu: *)
  standardKeys :
    ARRAY [MIN(StandardKeysEnum)..MAX(StandardKeysEnum)] OF CARDINAL;
  menuColorsSaved : BOOLEAN;
  waitForScreenToClear : BOOLEAN;      (* normally false *)
  saveMainFore, saveMainBack, saveMenuFore, saveMenuBack : Colors.AColor;

  handlers : ARRAY MenuMessage OF MsgHandler;

  topMenuInvoked : BOOLEAN;
  nameRoot : PDDExport.NameRootType; (* We want this to persist between exports *)

  (* Used in WhereWhereMenu only. *)
  lastFindMsg  : MenuMessage;

CONST
  BoxNumber = 1;


PROCEDURE BeginMenus;
  (* Initialize menu display and processing *)
BEGIN
  KeyProcess.ReserveKeyProcessMem( 3500);   (**** trial; 2000 bad, 2500 ok
                                        *** for normal, plus 1000 for errors. *)
  KeyProcess.BeginKeyProcess( MainMenu);
END BeginMenus;


PROCEDURE MissingHandler( i : INTEGER) : BOOLEAN;
BEGIN
  HALT;
END MissingHandler;


PROCEDURE NilHandlers;
  VAR
    mm : MenuMessage;
BEGIN
  FOR mm := MIN(MenuMessage) TO MAX(MenuMessage) DO
    handlers[mm] := MissingHandler;
  END;
END NilHandlers;


PROCEDURE RegisterHandler( mm : MenuMessage; handler : MsgHandler);
  (* For the specified message, register a proc which will be called
     when the user sends that message.
   *)
BEGIN
  handlers[mm] := handler;
END RegisterHandler;


PROCEDURE FullMessage( mm : MenuMessage; nn : INTEGER) : BOOLEAN;
BEGIN
  RETURN handlers[mm](nn);
END FullMessage;


PROCEDURE MsgWithStatus( mm : MenuMessage) : BOOLEAN;
BEGIN
  RETURN FullMessage( mm, 0);
END MsgWithStatus;


PROCEDURE CallHandParm( mm : MenuMessage; nn : INTEGER);
  (* call message handler with specified argument; ignore return value. *)
  VAR
    dumbool : BOOLEAN;
BEGIN
  dumbool := handlers[mm](nn);
END CallHandParm;


PROCEDURE CallHand( mm : MenuMessage);
  (* call handler with argument zero. *)
BEGIN
  CallHandParm(mm, 0);
END CallHand;


PROCEDURE CallHandScField( mm : MenuMessage; which : PDDTypes.ScoreFieldType
                         ) : BOOLEAN;
BEGIN
  RETURN FullMessage( mm, ORD(which));
END CallHandScField;


PROCEDURE CheckForQuit;
BEGIN
  IF MsgWithStatus( MMQuit) THEN
    KeyProcess.KeyProcessEndsItself;(** TRANSFER to main process forever *)
  END; (* if MsgWithStatus *)
END CheckForQuit;


PROCEDURE RestoreGraphicColors;
BEGIN
  VGAGraphics.SetForeground( saveMenuFore);
  VGAGraphics.SetBackground( saveMenuBack);
END RestoreGraphicColors;



PROCEDURE CheckMenus() : BOOLEAN;
  (* Checks whether user has pressed a key. If not, returns FALSE.
     Otherwise, handle the command, calling registered handler for
     any messages which are sent by the user.
     Note: client can check KeyProcess.ReadyForKeyCheck to see whether
     it is necessary to call CheckMenus.

     Implementation note: This proc is called from the main process.
     If a key has been struck, or the key process wants to be returned to,
     it transfers to key process.
     The main work here is saving and restoring colors: the actual menu
     traversal is done in the keyprocess.
   *)
BEGIN (* procedure CheckMenus *)
  IF KeyProcess.ReadyForKeyCheck THEN
    (* Restore colors for menu process **** should migrate to DTMonText? *)
    saveMainFore := VGAGraphics.GetForeground();
    saveMainBack := VGAGraphics.GetBackground();
    IF menuColorsSaved THEN
      RestoreGraphicColors;
    END;

    (**** Inefficient way to prevent display when Status is Off: better to
      ***  do disk work instead of looping. But this, at least is safe.
      Note that this is the only connection in the main process to the key
      (menu) process, so all messages sent by the key process should be
      guaranteed to be received here.
    *)
    REPEAT
      KeyProcess.KeyCheck;           (** TRANSFER TO MENU PROCESS **)
    UNTIL NOT KeyProcess.KeyStruck() AND (DTMonAction.Status # DTMonAction.Off);
    (* Save colors from menu process and restore normal colors. *)
    saveMenuFore := VGAGraphics.GetForeground();
    saveMenuBack := VGAGraphics.GetBackground();
    menuColorsSaved := TRUE;
    VGAGraphics.SetForeground( saveMainFore);
    VGAGraphics.SetBackground( saveMainBack);
    RETURN TRUE;
  END; (* if KeyProcess.ReadyForKeyCheck *)
  RETURN FALSE;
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


PROCEDURE CallHelp( helpFrameName : ARRAY OF CHAR);
  (* Can be called from any proc that is called within the key process. *)
  VAR
    thisFrame : ScrnTypes.AFrameName;
BEGIN
  DTMonAction.Status := DTMonAction.Off; (* prevent drawing on top of help *)
  DTMonText.WritePromptWithEmphasis( " ");
(*"~                                         Press the ~E~s~c~a~p~e key to leave help.");*)
  M2Strings.Assign( helpFrameName, thisFrame);
  ControlUtils.FrameSeqReturn( DspFiles.MainFrame, thisFrame);
  RestoreGraphicColors;
  DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
  waitForScreenToClear := TRUE;
END CallHelp;


PROCEDURE TempTextMode;
  (* Temporarily leave graphics mode so that Win95 user can visit another
     window. *)
BEGIN (* procedure TempTextMode; *)
  DTMonAction.Status := DTMonAction.Off; (* prevent drawing while in text mode *)
  DigScope.OscTextMode;
  PassError.MessageBox3("Display of group ", DTConfig.COI.GroupName,
    " is temporarily paused in text mode");
  DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
  waitForScreenToClear := TRUE;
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


PROCEDURE ChanIsActive() : BOOLEAN;
  (* Is some channel active? *)
BEGIN
  RETURN DigScope.ReportCurrentChannel() # DigScope.NoChannel;
END ChanIsActive;


PROCEDURE MeasuringBox( whichBox : INTEGER);
  VAR
    activeChan : ScopMontage.MontChanCount;
    boxIsDone  : BOOLEAN;
    channelDelta : INTEGER;

  PROCEDURE GetActiveChan() : BOOLEAN;
  BEGIN
    activeChan := DigScope.ReportCurrentChannel();
    RETURN activeChan # DigScope.NoChannel;
  END GetActiveChan;

  PROCEDURE ChangeChannel;
  BEGIN
    StatusN( DTMonAction.ChangeChannel, channelDelta);
    KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
  END ChangeChannel;

BEGIN
  channelDelta := 1;
  LOOP
    (* First get the current channel number and if there is none,
       move current channel forward (or backward) so there will be one.
    *)
    IF NOT GetActiveChan() THEN
      ChangeChannel;
      IF NOT GetActiveChan() THEN HALT END;  (* logic error *)
    END;
    (* prevent drawing on XOR cursor *)
    DTMonAction.Status := DTMonAction.Off;
    boxIsDone := PDDBox.RunBox( whichBox, activeChan, channelDelta);
    IF boxIsDone THEN
      IF channelDelta = 0 THEN
        RedrawScreen;
      END;
      DTMonAction.Status := DTMonAction.Display;
      RETURN;
    END;
    IF channelDelta = 0 THEN
      RedrawScreen;
    ELSE
      ChangeChannel;
    END;
  END; (* loop  *)
END MeasuringBox;


(* pulled from DTMonKey: *)

PROCEDURE StatusN( status : DTMonAction.MonitorStatusType; n : INTEGER);
BEGIN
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


PROCEDURE InitStandardKeys;
  CONST
    CtrlBase = ORD("A") - 1;
    CtrlB = ORD("B")-CtrlBase;
    CtrlF = ORD("F")-CtrlBase;
    CtrlG = ORD("G")-CtrlBase;
    CtrlK = ORD("K")-CtrlBase;
    CtrlQ = ORD("Q")-CtrlBase;
    CtrlS = ORD("S")-CtrlBase;
    CtrlW = ORD("W")-CtrlBase;
BEGIN
  standardKeys[ XCancel      ] := Key.Escape;
  standardKeys[ XTopMenu     ] := Key.F10;
  standardKeys[ XHelp        ] := Key.F1;
  standardKeys[ XForward     ] := Key.Right;
  standardKeys[ XBackward    ] := Key.Left;
  standardKeys[ XBigForward  ] := Key.CtrlRight;
  standardKeys[ XBigBackward ] := Key.CtrlLeft;
  standardKeys[ XNextMont    ] := Key.PgDn;
  standardKeys[ XPrevMont    ] := Key.PgUp;
  standardKeys[ XNextChan    ] := Key.CtrlPgDn;
  standardKeys[ XPrevChan    ] := Key.CtrlPgUp;
  standardKeys[ XWidthUp     ] := ORD("-");
  standardKeys[ XWidthDown   ] := ORD("+");
  standardKeys[ XGainUp      ] := Key.Down;
  standardKeys[ XGainDown    ] := Key.Up;
  standardKeys[ XSave        ] := CtrlS;
  standardKeys[ XMarkToggle  ] := CtrlK;
  standardKeys[ XFilter      ] := CtrlF;
  standardKeys[ XGridToggle  ] := CtrlG;
  standardKeys[ XBox         ] := CtrlB;
  standardKeys[ XQuietToggle ] := CtrlQ;
  standardKeys[ XTextMode    ] := CtrlW;
  standardKeys[ XFindNext    ] := Key.F3;
  standardKeys[ XFindPrev    ] := Key.FShift + Key.F3;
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


PROCEDURE RedrawScreen;
BEGIN
  DTMonAction.Status := DTMonAction.StartDisplay;
  CallHand( MMClearScreenPlease); (* forces a full redraw of all chans *)
  KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
END RedrawScreen;


PROCEDURE ActionThenDelay( status : DTMonAction.MonitorStatusType);
  CONST
    DelayDur = 10;              (* centiseconds. *)
BEGIN
  Status0( status);
  CallHandParm( MMDelayBeforeNextKeystroke, DelayDur);
  KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
END ActionThenDelay;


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
    FastPage = 10;
    CancelValue = 1;
    HelpValue   = 2;
    FirstFreeValue = 3;
  VAR
    keyIndx : CARDINAL;
BEGIN (* procedure DoMenu1 *)
  LOOP
    WaitIfNecessary;
    CallHand( MMSaveReminder);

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
      | XForward:     CallHandParm( MMMovePage,  1);
      | XBackward:    CallHandParm( MMMovePage, -1);
      | XBigForward:  CallHandParm( MMMovePage,  FastPage);
      | XBigBackward: CallHandParm( MMMovePage, -FastPage);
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
      | XSave:        CallHand( MMSave);
      | XMarkToggle:  CallHand( MMTogMark);
      | XFilter:      FilterMenu;
      | XGridToggle:  Status0( DTMonAction.GridToggle);
                      waitForScreenToClear := TRUE;
      | XBox:         MeasuringBox( BoxNumber);
      | XQuietToggle: ActionThenDelay( DTMonAction.NoiseToggle);
      | XTextMode:    TempTextMode;
      | XFindNext:    CallFindWhere( PDDScFind.SearchNext);
      | XFindPrev:    CallFindWhere( PDDScFind.SearchPrev);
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
    Prompt =
"~Main menu: score~Files ~Dig-files ~Edit ~Scroll ~Go-to ~Where-is ~Layout ~Options ~Help ~Quit";
    MenuChars  = "DFESGWOHLQ";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, DigFile, ScoreFile, Edit, Scroll,
                Goto, WhereIs, Options, Help, Layout, Quit);
BEGIN (* procedure MainMenu *)
  InitStandardKeys;
  waitForScreenToClear := TRUE;
  LOOP
    topMenuInvoked := FALSE;
    CASE VAL(MenuEnum, DoMenu1( Prompt, MenuChars, PassColor.MainMenuBg)) OF
        Standard:   WaitIfNecessary;
      | Cancel:     (* requires explicit quit *)
      | Help,
        HelpKey:    CallHelp( HelpIndexFrame);
      | DigFile:    DigFileMenu;
      | ScoreFile:  ScoreFileMenu;
      | Edit:       EditMenu;
      | Scroll:     ScrollMenu;
      | Goto:       GotoMenu;
      | WhereIs:    WhereIsMenu;
      | Layout:     LayoutMenu;
      | Options:    OptionsMenu;
      | Quit:       CheckForQuit;
    END; (* case response *)
  END; (* loop  *)
END MainMenu;


(*-------------------------------------------------------------------------*)
PROCEDURE DigFileMenu;
  CONST
    Prompt1 = "~Digitization file menu: ~Print-screen ~Save-screen ";
    Prompt2 = "Export ~Report-status";
    MenuChars  = "PSER";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, PrintScreen, SaveScreen, Export, StatusReport);
  VAR
    idInfo : ARRAY [0..100] OF CHAR;
    dumKey : CARDINAL;
    autoOn : BOOLEAN;
    prompt : PromptType;

	PROCEDURE PrintOrSave( status : DTMonAction.MonitorStatusType) ;
	BEGIN
    (* Before print or save screen, must remove menu, have normal background *)
    VGAGraphics.SetBackground( saveMainBack);
    StrEdit2.Concat4("ÛGroup: ", DTConfig.COI.GroupName,
      ", Sleep date: ", DTConfig.COI.SleepDateTime, idInfo);
    StrEdit.CrunchBlanks( idInfo);
    StrEdit2.Concat4( idInfo, ", ", DTConfig.COI.Comment1,
          DTConfig.COI.Comment2, idInfo);
    DTMonText.WritePromptWithEmphasis( idInfo);
    Status0( status);
    KeyProcess.WaitForKeyCheck;(** TRANSFER to main process **)
	END PrintOrSave;

BEGIN
  autoOn := MsgWithStatus(IMAutoIsOn);
  MakePrompt( prompt, Prompt1, autoOn, "", "~", Prompt2);
  LOOP
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard:
      | Cancel:   EXIT;
      | HelpKey:  CallHelp( DigFileMenuHelpFrame);
      | PrintScreen:
					PrintOrSave(DTMonAction.PrintScreen);
      | SaveScreen:
					PrintOrSave(DTMonAction.SaveScreen);
      | Export: IF NOT autoOn THEN ExportSubmenu; END;
      | StatusReport :
          DTMonAction.Status := DTMonAction.Off; (* prevent drawing on report *)
          DTMonText.PromptMessage("Press any key to resume display");
          VWindows.SetForeColor( PassColor.DigStatus );
          VWindows.SetBackColor( Colors.LightGrey ); (**** s.b PassColors.  *)
          PDDStatus.ShowReport;
          dumKey := KbdInput.KeyHit( KbdInput.AnyKeyNum);
          RestoreGraphicColors;
          DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw. *)
          waitForScreenToClear := TRUE;
    END; (* case VAL *)
  END; (* loop  *)
END DigFileMenu;

(*-------------------------------------------------------------------------*)
PROCEDURE ExportSubmenu;
  CONST
    Prompt = "~Export to what file format: ~Text ~Binary ~Named-binary";
    MenuChars  = "TBN";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, ExportText, ExportBinary,
                ExportNamed);

  PROCEDURE Export( str : ARRAY OF CHAR; format : PDDExport.FormatEnum);
    (* permits page counts from 1-9999. *)
    VAR
      countCard, inx : CARDINAL;
      prompt : ARRAY [0..80] OF CHAR;
  BEGIN
    IF format = PDDExport.NamedBinaryFormat THEN
      LOOP
        IF NOT DTMonText.ReadString(
"Enter 5 alphanumeric characters to start export filenames (??.EXB will be appended): ",
                nameRoot, PDDExport.NameRootLength)
        THEN
          RETURN;
        END;
        StrEdit.CrunchBlanks( nameRoot);
        inx := 0;
        WHILE StrEdit2.IsAlphaNumeric(nameRoot[inx]) DO
          INC(inx);
          IF inx = PDDExport.NameRootLength THEN
            EXIT; (* validation successful. *)
          END; (* if *)
        END;
        (* didn't pass validation; loop again *)
        PassError.Beep;
      END;
    END; (* if *)
    M2Strings.Concat( str, " export how many pages (of current width)? ",
                      prompt);
    countCard := 1;
    IF DTMonText.ReadCardinal( prompt, countCard, 4) AND (countCard # 0) THEN
      PDDExport.SpecifyFormat( format, nameRoot);
      CallHandParm( MMExport, countCard);
      KeyProcess.WaitForKeyCheck;(** TRANSFER to main process **)
    END;
  END Export;

BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   EXIT;
      | HelpKey:  CallHelp( DigFileMenuHelpFrame);
      | ExportText   : Export( "Text", PDDExport.TextFormat);
      | ExportBinary : Export( "Binary", PDDExport.BinaryFormat);
      | ExportNamed  : Export( "Named binary", PDDExport.NamedBinaryFormat);
    END; (* case VAL *)
  END; (* loop  *)
END ExportSubmenu;


(*-------------------------------------------------------------------------*)
PROCEDURE ScoreFileMenu;
  CONST
    Prompt1Y =
"~Scoring File menu: sub~Ject ~Save save-~As ~New ~Open ~Close c~Hange ~List-all ";
    Prompt1N =
"~Scoring File menu: sub~Ject Save save-As ~New ~Open Close c~Hange ~List-all ";
    Prompt2 = "~Protect";
    MenuChars  = "JSANOCHLP";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, ChangeSubj, Save, SaveAs, NewFile,
                OpenFile, CloseFile, ChangeFile, ListAll, Protect);
  VAR
    prompt : PromptType;

  PROCEDURE MakeFilePrompt( p1 : ARRAY OF CHAR);
  BEGIN
    MakePrompt(prompt, p1, MsgWithStatus(IMProtected), "un", "", Prompt2);
  END MakeFilePrompt;

  PROCEDURE CallDirtyHand( mm : MenuMessage);
    (* call a handler which may cause the screen to be messed up. There
      for it is necessary to disable Osc Monitor drawing before the handler,
      and to restore it and the screen after the handler.
    *)
  BEGIN
    DTMonAction.Status := DTMonAction.Off; (* prevent signal drawing *)
    CallHand( mm);
    RestoreGraphicColors;
    DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
    waitForScreenToClear := TRUE;
  END CallDirtyHand;


BEGIN (* procedure ScoreFileMenu *)
	IF PosUtils.Present("analysis only", PassBegEnd.register1) THEN
		RETURN;
	END;
  LOOP
    IF MsgWithStatus( IMIsFileOpen) THEN
      MakeFilePrompt( Prompt1Y);
    ELSE
      MakeFilePrompt( Prompt1N);
    END;
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard:
      | Cancel:     RETURN;
      | HelpKey:    CallHelp( FileMenuHelpFrame);
      | ChangeSubj: CallHand(      MMChangeSubj);
                    waitForScreenToClear := TRUE;
      | Save:       CallHand(      MMSave);
      | SaveAs:     CallHand(      MMSaveAs);
      | NewFile:    CallHand(      MMNewFile);
      | OpenFile:   CallDirtyHand( MMOpenFile);
      | CloseFile:  CallHand(      MMCloseFile);
      | ChangeFile: CallHand(      MMChangeFile);
      | ListAll:    CallDirtyHand( MMPickFile);
      | Protect:    CallHand(      MMToggleProtect);
    END; (* case VAL *)
  END; (* loop  *)
END ScoreFileMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE EditMenu;
  CONST
    PromptE1 = "~Edit menu: ~Stage ~Artifact ~Eye-movement e~Vent ~Comment ";
    PromptE2 = "~Mark ~Undo ~Revert c~Ycle-calc ~Quit  Space=OK";
    PromptN1 = "~Edit menu: Stage Artifact Eye-movement eVent Comment ";
    PromptN2 = "~Mark Undo cYcle-calc Revert ~Quit";
    MenuChars  = "SAEVCMURYQ ";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Stage, Artifact, EM, Event, Comment,
                Mark, Undo, Revert, CycleCalc, QuitMenu, Confirm);
  VAR
    prompt : PromptType;
    editOK : BOOLEAN;

  PROCEDURE MakeEditPrompt( p1, p2 : ARRAY OF CHAR);
  BEGIN
    MakePrompt( prompt, p1, MsgWithStatus(IMChunkIsMarked), "un", "", p2);
  END MakeEditPrompt;

  PROCEDURE EditPage( which : PDDTypes.ScoreFieldType);
    VAR
      dumbool : BOOLEAN;
  BEGIN
    IF editOK THEN
      dumbool := CallHandScField( MMEditPage, which);
    END;
  END EditPage;


  PROCEDURE EditStage;
  BEGIN
    (* repeat stage edit until edit not ok, or until user cancels. *)
    WHILE MsgWithStatus( IMAllowEdit) AND
          CallHandScField( MMEditPage, PDDTypes.Stage)
    DO
      WaitIfNecessary;
    END;
  END EditStage;


  PROCEDURE CallHandIfEditOK( mm : MenuMessage);
  BEGIN
    IF editOK THEN
      CallHand( mm);
    END;
  END CallHandIfEditOK;

BEGIN (* procedure EditMenu *)
  LOOP
    editOK := MsgWithStatus( IMAllowEdit);
    IF editOK THEN
      MakeEditPrompt( PromptE1, PromptE2);
    ELSE
      MakeEditPrompt( PromptN1, PromptN2);
    END;
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because status may change. *)
      | Cancel:
          IF topMenuInvoked THEN
            RETURN;
          ELSE
            PassError.Beep;
          END;
      | HelpKey:  CallHelp( EditMenuHelpFrame);
      | Stage:    EditStage;
      | Artifact: EditPage( PDDTypes.Artifact);
      | EM:       EditPage( PDDTypes.EMCount);
      | Event:    EditPage( PDDTypes.Event);
      | Comment:  EditPage( PDDTypes.Comment);
      | Mark:     CallHand( MMTogMark);
      | Undo:     CallHandIfEditOK( MMEdUndo);
      | Revert:   CallHandIfEditOK( MMEdRevert);
      | CycleCalc:
          DTMonText.PromptMessage( "  Calculating NREM & REM cycles. Please wait...");
          CallHand( MMCalcCycles);
      | QuitMenu: RETURN;
      | Confirm:  CallHandIfEditOK( MMConfirmScore);
    END; (* case VAL *)
  END; (* loop  *)
END EditMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE ScrollMenu;
  CONST
  Prompt1 = "~Scroll menu: ~Auto";
  Prompt2 =
  " small-~Forward small-~Backward (also Left/Right arrows, CTRL Left/Right)";
    MenuChars  = "AFB";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, AutoToggle, FwdSmall, BackSmall);
  VAR
    prompt : PromptType;
BEGIN (* procedure ScrollMenu *)
  LOOP
    MakePrompt( prompt, Prompt1, MsgWithStatus(IMAutoIsOn), "Off", "On",
                Prompt2);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard:
      | Cancel:     RETURN;
      | HelpKey:    CallHelp( ScrollMenuHelpFrame);
      | AutoToggle: CallHand( MMTogAuto);
      | FwdSmall:   CallHandParm( MMMoveSmall,  1);
      | BackSmall:  CallHandParm( MMMoveSmall, -1);
    END; (* case VAL *)
  END; (* loop  *)
END ScrollMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE GotoMenu;
  CONST
    Prompt =
"~Go-to menu: ~Minute ~Hour ~Timecode ~Page  (Left/Right advances 1 screen; 10 screens with CTRL)";
    MenuChars  = "MHTP";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Minute, Hour, Timecode, Page);
BEGIN (* procedure GotoMenu *)
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( GotoMenuHelpFrame);
      | Minute:   CallHand( MMJumpMinute);
      | Hour:     CallHand( MMJumpHour);
      | Timecode: CallHand( MMJumpTimecode);
      | Page:     CallHand( MMJumpPage);
    END; (* case VAL *)
  END; (* loop  *)
END GotoMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE WhereIsMenu;
  CONST
    PromptY =
"~Where-is menu: ~Stage ~Artifact ~Eye-mvt e~Vent ~Comment ~Mark c~Hange";
    PromptN =
"~Where-is menu: Stage Artifact Eye-mvt eVent Comment ~Mark cHange";
    MenuChars  = "SAEVCMRNH";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Stage, Artifact, EM, Event,
                Comment, Mark, REMP, NREMP, Change);
  VAR
    prompt : PromptType;
    fileOpen : BOOLEAN;

  PROCEDURE FindPage( which : PDDTypes.ScoreFieldType; name : ARRAY OF CHAR);
  BEGIN
    IF fileOpen THEN
      WHILE NOT topMenuInvoked AND CallHandScField( MMFindWhat, which) DO
        WhereWhereMenu( name, MMFindWhere);
      END;
    END;
  END FindPage;

BEGIN (* procedure WhereIsMenu *)
  LOOP
    fileOpen := MsgWithStatus( IMIsFileOpen);
    IF fileOpen THEN
      prompt := PromptY;
    ELSE
      prompt := PromptN;
    END;
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( WhereIsMenuHelpFrame);
      | Stage:    FindPage( PDDTypes.Stage    , "stage");
      | Artifact: FindPage( PDDTypes.Artifact , "artifact");
      | EM:       FindPage( PDDTypes.EMCount  , "eye movement");
      | Event:    FindPage( PDDTypes.Event    , "event");
      | Comment:  FindPage( PDDTypes.Comment  , "comment");
      | Mark:     WhereWhereMenu( "mark", MMFindMark);
      | REMP:     ; (**** Not implemented, not shown in menu.  *)
      | NREMP:    ; (**** Not implemented, not shown in menu.  *)
      | Change:   IF fileOpen THEN
                      WhereWhereMenu( "change", MMFindChange);
                  END;
    END; (* case VAL *)
  END; (* loop  *)
END WhereIsMenu;


(*-------------------------------------------------------------------------*)
PROCEDURE CallFindWhere( where : PDDScFind.SearchWhere);
  VAR
    dumbool : BOOLEAN;
BEGIN
  dumbool := FullMessage( lastFindMsg, ORD(where));
END CallFindWhere;


PROCEDURE WhereWhereMenu
          ( name             : ARRAY OF CHAR; (* goes in prompt *)
            message          : MenuMessage   (* send this message to find. *)
          );
  CONST
    Prompt1 = "~Search where for ";
    Prompt2 =                    "?: ~First ~Previous ~Next ~Last";
    PromptRecent = " most~Recent";
    MenuChars  = "NPFLR";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Next, Previous, First, Last, Recent);
  VAR
    prompt : PromptType;
    done   : BOOLEAN; (* could be set on successful search, but awkward. *)
BEGIN (* procedure WhereWhereMenu *)
  lastFindMsg := message;
  StrEdit2.Concat4( Prompt1, name, Prompt2, "", prompt);
  IF lastFindMsg = MMFindChange THEN
    StrEdit.Append( prompt, PromptRecent);
  END; (* if includeRecent *)
  done := FALSE;
  REPEAT
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard:
      | Cancel:   done := TRUE;
      | HelpKey:  CallHelp( HelpIndexFrame); (**** Needs own help? *)
      | Next:     CallFindWhere( PDDScFind.SearchNext);
      | Previous: CallFindWhere( PDDScFind.SearchPrev);
      | First:    CallFindWhere( PDDScFind.SearchFirst);
      | Last:     CallFindWhere( PDDScFind.SearchLast);
      | Recent:   IF lastFindMsg = MMFindChange THEN
                    CallHand( MMFindLastEdit);
                  END;
    END;
  UNTIL done;
END WhereWhereMenu;



(*-------------------------------------------------------------------------*)
PROCEDURE LayoutMenu;
  CONST
    Prompt =
"~Layout menu: ~Lines ~Filter ~Truncate ~Up ~Down ~Zero-offset ~Width ~Reset";
    MenuChars  = "LFTUDZWR";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Lines, Filter, Truncate,
                Up, Down, Zero, Width, Reset);

  PROCEDURE AdjustBase( subParam : INTEGER );
  BEGIN
    StatusIfActive( DTMonAction.AdjustBase, subParam);
  END AdjustBase;

BEGIN (* procedure LayoutMenu *)
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( LayoutMenuHelpFrame);
      | Lines:    LinesMenu;
      | Filter:   FilterMenu;
      | Truncate: TruncateMenu;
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
"~Layout Lines menu: ~Grid-spacing ~Color ~Time-ticks";
    MenuChars  = "GCT";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Spacing, Color, TimeTicks);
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
      | TimeTicks :
          CallHand( MMTimeTicks);
          waitForScreenToClear := TRUE;
    END; (* case VAL *)
  END; (* loop  *)
END LinesMenu;

CONST
  Prompt2OneChan = "one channel";
  Prompt2AllChans = "all channels";



(*-------------------------------------------------------------------------*)
PROCEDURE FilterMenu;
  CONST
    Prompt1 = "~Layout Filter menu (";
    Prompt3 = "): ~None ~Low(DC) ~High ~Band change-l~Ow change-h~Igh";
    MenuChars  = "NLHBOI";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, NoFilter, LoFilter, HiFilter,
                BandFilter, ChangeLo, ChangeHi);

  VAR
    prompt : PromptType;
    dumbool : BOOLEAN;

  PROCEDURE FilterOnOff( low, high : BOOLEAN );
  BEGIN
    DTMonAction.Status := DTMonAction.FilterToggle;
    DTMonAction.Substatus := ORD(low);
    DTMonAction.Substatus2 := ORD(high);
    IF NOT ChanIsActive() THEN
      KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
      DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
      waitForScreenToClear := TRUE;
    END;
  END FilterOnOff;

  PROCEDURE SetFilterLimit( whichFilterLow : BOOLEAN );
    VAR
      loLimit, hiLimit : REAL;
  BEGIN
    LOOP
      DigScope.ReportFilterLimits( loLimit, hiLimit);
      IF whichFilterLow THEN
        IF NOT DTMonText.ReadReal( "Low freq filter cutoff (Hz): ",
                                    loLimit, 5, 2)
        THEN
          RETURN;
        END;
        IF DigScope.SetFilterLimitLo( loLimit) THEN
          EXIT;
        END;
      ELSE
        IF NOT DTMonText.ReadReal( "High freq filter cutoff (Hz): ",
                                    hiLimit, 6, 1)
        THEN
          RETURN;
        END;
        IF DigScope.SetFilterLimitHi( hiLimit) THEN
          EXIT;
        END;
      END;
      PassError.Beep;
    END;
    IF ChanIsActive() THEN
      DTMonAction.Status := DTMonAction.FilterLimits;
    ELSE
      DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
      waitForScreenToClear := TRUE;
    END;
  END SetFilterLimit;

BEGIN
  LOOP
    MakePrompt( prompt, Prompt1, ChanIsActive(), Prompt2OneChan, Prompt2AllChans,
               Prompt3);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:     RETURN;
      | HelpKey:    CallHelp( FilterMenuHelpFrame);
      | NoFilter:
         FilterOnOff(FALSE, FALSE);
      | LoFilter:
         FilterOnOff(TRUE, FALSE);
      | HiFilter:
         FilterOnOff(FALSE, TRUE);
      | BandFilter:
         FilterOnOff(TRUE, TRUE);
      | ChangeLo:
          SetFilterLimit(TRUE);
      | ChangeHi:
          SetFilterLimit(FALSE);
    END; (* case VAL *)
  END; (* loop  *)
END FilterMenu;


(*-------------------------------------------------------------------------*)
PROCEDURE TruncateMenu;
  CONST
    Prompt1 = "~Layout Truncate menu (";
    Prompt3 = "): ~Truncate ~No-truncate";
    MenuChars  = "TN";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, TruncateOn, TruncateOff);

  VAR
    prompt : PromptType;
    dumbool : BOOLEAN;

  PROCEDURE TruncateOnOff( onOff : BOOLEAN );
  BEGIN
    DTMonAction.Status := DTMonAction.TruncateToggle;
    DTMonAction.Substatus := ORD(onOff);
    IF NOT ChanIsActive() THEN
      KeyProcess.WaitForKeyCheck;     (** TRANSFER to main process **)
      DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
      waitForScreenToClear := TRUE;
    END;
  END TruncateOnOff;

BEGIN
  LOOP
    MakePrompt( prompt, Prompt1, ChanIsActive(), Prompt2OneChan, Prompt2AllChans,
               Prompt3);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:     RETURN;
      | HelpKey:    CallHelp( TruncateMenuHelpFrame);
      | TruncateOn:  TruncateOnOff(TRUE);
      | TruncateOff: TruncateOnOff(FALSE);
    END; (* case VAL *)
  END; (* loop  *)
END TruncateMenu;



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
BEGIN (* procedure ResetMenu *)
  LOOP
    chanSelected := ChanIsActive();
    MakePrompt( prompt, Prompt1, chanSelected, "~Channel", "       ", Prompt2);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( ResetMenuHelpFrame);
      | Channel:
          IF chanSelected THEN
            StatusN( DTMonAction.ResetMontage, 1);
            EXIT;
          END;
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


PROCEDURE OptionsMenu;
  CONST
    Prompt1 = "~Visual scoring options toggles: ~Page-mark ~Alarm";
    Prompt2 = " ~Quiet ~Gray-data";
    MenuChars  = "PAQG";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, PageMarks, Alarm, Quiet, Gray);
  VAR
    prompt : PromptType;
    chanSelected : BOOLEAN;

BEGIN
  LOOP
    chanSelected := ChanIsActive();
    MakePrompt( prompt, Prompt1, chanSelected, "-channel", "-montage", Prompt2);
    CASE VAL(MenuEnum, DoMenu( prompt, MenuChars)) OF
        Standard: WaitIfNecessary;     (* because channel select may change. *)
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( OptionsMenuHelpFrame);
      | PageMarks:  CallHand( MMTogPgLine);
      | Alarm: ActionThenDelay( DTMonAction.AlarmToggle);
      | Quiet: ActionThenDelay( DTMonAction.NoiseToggle);
      | Gray: DigScop0.GrayData := NOT DigScop0.GrayData;
              RedrawScreen;
    END; (* case VAL *)
  END; (* loop  *)
END OptionsMenu;


BEGIN  (* module PDDMenus *)
  menuColorsSaved := FALSE;
  nameRoot := "";
  lastFindMsg := MMFindChange;
  NilHandlers;
END PDDMenus. (* implementation module *)
(* CRC = 50316;105 03 10 22 36 20 *)