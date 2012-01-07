IMPLEMENTATION MODULE SmoMenu1;
(*
Copyright (c) Delta Software, 1987-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  August 3, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Smooth menu for editor and buffer control.

Revision History:
  December 16, 1994 - new, extracted from SmoMain.MOD.
  December 17-18, 1994 - convert to new (PDD-style) menus.
    For now, NOT using an actual concurrent key process; this would take
    some more juggling, see notes.
    Colors now from PassColor.DEF not from VGAGraphics.
    Invert back to editor at top level, menu below it, like a word processor.
    Convert to typical file menu: Save/SaveAs/New/Open etc.
  December 20, 1994 - correct help screen names.
  January 17-18, 1995 - add Remainder to Execute menu. Add View/Redisplay
    to main menu. Don't call OkToClearData when Quit.
  January 27-28, 1995 - add Find speed keys, and Find options in Edit menu.
    Move Redisplay from ViewMenu (eliminate this) to eXecuteMenu.
    Add speed key for Editor (F9); make F8 be redisplay key.
  April 6, 1995 - correct wording on menu lines.
  December 14, 1995 - correct wording in SaveBuffer message.
    Revise internal proc SaveBuffer to handle SaveAs, also, so that Save
    will become SaveAs if buffer isn't yet named; also lets SaveAs default
    to previous filename if any. And don't make new buffer in "Open", if
    existing one has not been used.
  April 16, 1996 - use new SmooEditor.FindHandleForFile to go to existing
    file if open.
  April 18, 1996 - add Print to File menu.
  April 19, 1996 - use new PickList.ReadFilename, and default to previous
    filename or path when requesting a new one.
    Drop to editor after New, Open, Merge.
  April 22, 1996 - adapt to new "default" param in PickList.ReadFilename.
    Even in auto mode, check for unsaved buffers before quitting.
  April 27, 1996 - fix bug: F9 is leaving the editor, shouldn't.
  May 12, 1996 - Add ToolMenu with ShowValue and MemoryUse, also Redisplay
    (moved from Exec menu). Shortcut F5 for ShowValue.
  May 14, 1996 - for "Show", use new oneShot param to ExecuteCommand.
  May 27, 1996 - add procs NotifyScreenIsNotDirty, QueryIsScreenDirty.
  September 5, 1996 - support Up/Down keys to move in editor, from menus.
  3/18/97 - default editor help should be main smooth index.
  September 19, 1997 - Ctrl-W (Windows) for temporary switch to text mode.
  July 15, 1999 - Ctrl-O (Open file). Ctrl-F4 (close file).
    Shift-F6 (prev-next file)
  August 3, 2008 - fix small bug - if OpenBuffer fails (e.g. file does not
    exist), should end up at the same buffer as before the command.

  **** Note: the way RestoreMenuColors is used here has a lot of confusion
  ***  and redundancy. This is a vestige of its role in PDDMenus and PDIMenus,
  ***  which use key processes. Either we need to switch over to a key process
  ***  here, or trim this way down (also, e.g. remove proc CheckMenus).
  ***  If we do switch to a key process, then color setting method here
  ***  and in PDD/PDI needs to be re-designed more cleanly.
*)
IMPORT ControlUtils, DspFiles, Key, PosUtils, ScrnTypes, StrEdit;
IMPORT M2Strings, KbdInput, Numbers;
IMPORT OsInterface, KeyProcess, KbdInp2, VGAGraphics, DTMonText, Colors,
  Break2, StrEdit2, PassError, PickList, Environ2, MemUtils;
IMPORT SmooCommand, SmooEditor, SmooDraw, SmoExecute, PassTypes,
  PassColor, XYGraphs;

CONST
  (**** Note: if we set KeyProcessMode TRUE, then we either have to give
   ***  the key process a large (10K??) stack, or we have to recode this
   ***  module so that stack-intensive operations such as the execution
   ***  commands and ReadBuffer won't occur from the key process.
  *)
  KeyProcessMode = FALSE;              (***)
  KeyProcessStackSize = 10000;         (*** ???? *)


CONST
  CancelValue    = 1;
  HelpValue      = 2;
  FirstFreeValue = 3;

CONST
  HelpIndexFrame       = "SMOHelpIndex";
  EditorMenuHelpFrame  = HelpIndexFrame;
  FileMenuHelpFrame    = "SMOFileMenuHelp";
  ExecMenuHelpFrame    = "SMOExecMenuHelp";
  ToolMenuHelpFrame    = "SMOToolMenuHelp";
  EditMenuHelpFrame    = "SMOEditMenuHelp";

  WildcardSMC = "*.SMC";


TYPE
  PromptType = ARRAY [0..110] OF CHAR; (* includes space for ~ chars. *)
  (* enumerate the standard keys, accessible from any menu: *)
  StandardKeysEnum = (
    XCancel, XTopMenu, XHelp, XExecLine, XExecBlock, XRedisplay, XEditor,
    XOpen, XNextBuf, XPrevBuf, XClose,
    XSave, XFindText, XFindNext, XShowValue, XLineDown, XLineUp, XWindows
    );
CONST
  FirstStandard = MIN(StandardKeysEnum);
  LastStandard  = MAX(StandardKeysEnum);
  LongestFindText = 40;
  LongestShowText = 60;

VAR
  (* hold the keynums which invoke the standard keys from every menu: *)
  standardKeys :
    ARRAY [FirstStandard..LastStandard] OF CARDINAL;
  menuColorsSaved : BOOLEAN;
  waitForScreenToClear : BOOLEAN;      (* normally false *)
  saveMainFore, saveMainBack, saveMenuBack : Colors.AColor;

  topMenuInvoked : BOOLEAN;
  editInvoked    : BOOLEAN;
  inHelp : BOOLEAN;
  StopRequested : BOOLEAN;
  screenIsDirty : BOOLEAN;   (* must be redrawn *)
  screenIsDusty : BOOLEAN;   (* just needs refreshing (line pointer moved) *)
  bufferList : SmooEditor.BuffersOpaque;

  findTextExists : BOOLEAN;
  textToFind : ARRAY [0..LongestFindText] OF CHAR;
  textToShow : ARRAY [0..LongestShowText] OF CHAR;

  LastFilename  : PassTypes.LongFileName;

PROCEDURE NotifyScreenIsDirty;
  (* Note: this may be invoked before RunMenus (via autoexecute). *)
BEGIN
  screenIsDirty := TRUE;
END NotifyScreenIsDirty;


PROCEDURE NotifyScreenIsNotDirty;
BEGIN
  screenIsDirty := FALSE;
END NotifyScreenIsNotDirty;


PROCEDURE QueryIsScreenDirty() : BOOLEAN;
BEGIN
  RETURN screenIsDirty;
END QueryIsScreenDirty;


PROCEDURE Dirty;
  (* local proc *)
BEGIN
  NotifyScreenIsDirty;
END Dirty;


PROCEDURE Dusty;
  (* local proc *)
BEGIN
  screenIsDusty := TRUE;
END Dusty;


PROCEDURE CleanScreen;
BEGIN
  SmooDraw.BeginGraphicsMode;      (* no effect if already graphics. *)
  VGAGraphics.SetBackground( PassColor.EditBg);
  VGAGraphics.ClearScreen;
  screenIsDusty := FALSE;
END CleanScreen;



PROCEDURE EdKeyHandler( FrameRec : ScrnTypes.DisplayFrame; (* not used *)
                    VAR LastKey  : CARDINAL;         (* in/out *)
                    VAR NextFrame: ScrnTypes.AFrameName );     (* out *)
  (* This procedure is temporarily substituted for UserOps.TheKeyHandler
    to process non-editor keys while editing. If such a key is found,
    it is replaced by its position in standard keys, plus 1, and the
    editor is signalled to return to its caller.
  *)
  VAR
    keyEnum : StandardKeysEnum;
BEGIN
  FOR keyEnum := FirstStandard TO LastStandard DO
    IF standardKeys[keyEnum] = LastKey THEN
      LastKey := ORD(keyEnum);
      StrEdit.AssignStr( "X", NextFrame); (* Tell Editor to return to caller *)
      RETURN;
    END;
  END;
  StrEdit.AssignStr( "", NextFrame);      (* Tell Editor to keep editing. *)
END EdKeyHandler;


PROCEDURE RefreshEditScreen;
  VAR
    dumCard : CARDINAL;
BEGIN
    dumCard :=
      SmooEditor.EditBuffer( bufferList, EdKeyHandler, screenIsDirty, FALSE);
END RefreshEditScreen;


PROCEDURE RunEditor;
  CONST EditPromptLine =
"~Smooth editor: ~E~s~c/~F~1~0 Menu  ~F~1 Help  ~F~2 Exec line  ~F~3 Exec block  ~F~8 Redisplay";
  VAR
    editResult : CARDINAL;
BEGIN
  LOOP
    IF screenIsDirty THEN
      CleanScreen;
    END;
    RestoreMenuColors;
    DTMonText.WritePromptWithEmphasis( EditPromptLine);
    editResult :=
      SmooEditor.EditBuffer( bufferList, EdKeyHandler, screenIsDirty, TRUE);
    screenIsDirty := FALSE;
    screenIsDusty := FALSE;
    editInvoked := FALSE;
    CASE ProcessStandardKey( editResult) OF
      CancelValue :
        IF NOT editInvoked THEN
          MainMenu;
          IF StopRequested THEN EXIT END;
        END;

    | HelpValue   : CallHelp( EditorMenuHelpFrame);

    ELSE ;
    END;
  END;
END RunEditor;




(* ----------------------------------------------------------------*)


PROCEDURE ClearMenuLine;
BEGIN
  DTMonText.WritePromptWithEmphasis("");
END ClearMenuLine;


PROCEDURE CheckForQuit;
BEGIN
  IF DTMonText.YesOrNo( "Are you sure you want to quit the smooth program")
     AND
    SmooEditor.OkToClearBuffers(bufferList)
  THEN
    ClearMenuLine;
    StopRequested := TRUE;
    (* The following line has no impact if not KeyProcessMode : *)
    KeyProcess.KeyProcessEndsItself;(** TRANSFER to main process forever *)
  END;
END CheckForQuit;


PROCEDURE SaveBuffer( renameFirst : BOOLEAN);
  VAR
    filename : PassTypes.LongFileName;
BEGIN
  IF SmooEditor.GetBufferName( bufferList, filename) THEN
    LastFilename := filename;
  ELSE
    Environ2.RemoveFilenameFromPath( LastFilename);
    StrEdit.Append(LastFilename, WildcardSMC);
    renameFirst := TRUE;
  END;
  IF renameFirst AND
    NOT ( ReadFileName( "New name for file : ") AND
          SmooEditor.RenameBuffer(bufferList, LastFilename)
        )
  THEN
    RETURN;
  END;

  DTMonText.PromptMessage(" Smooth editor is saving this file. Please wait...");
  IF SmooEditor.SaveBuffer(bufferList) THEN
    Dirty;               (* so "file changed" indicator will disappear *)
  END;
END SaveBuffer;


PROCEDURE ChangeBuffer( n : INTEGER );
BEGIN
  SmooEditor.NextBuffer(bufferList, n);   Dirty;
END ChangeBuffer;


PROCEDURE OpenBuffer;
  VAR
    handle : CARDINAL;
BEGIN
  IF ReadFileName( "Open what file? : ") THEN
    IF NOT SmooEditor.GotoBufferName( bufferList, LastFilename) THEN
      handle := SmooEditor.GetBufferHandle(bufferList);
      IF SmooEditor.BufferWasUsed( bufferList) THEN
        SmooEditor.OpenNewBuffer( bufferList);
      END;
      IF SmooEditor.ReadBuffer( bufferList, LastFilename) THEN
        editInvoked := TRUE;
      ELSE
        SmooEditor.GotoHandle(bufferList, handle); (* back where we started *)
      END;
    END;
    Dirty;
  END;
END OpenBuffer;


PROCEDURE CloseBuffer;
BEGIN
  SmooEditor.KillBuffer(bufferList); Dirty;
END CloseBuffer;


PROCEDURE ShowValue;
  CONST
    TextPrompt = "Show value of what expression? : ";
    ShowComm = "SHOW ";
    ShowCommLen = 5;
  VAR
    ok : BOOLEAN;
    command : ARRAY [0..LongestShowText + ShowCommLen] OF CHAR;
    dumType : SmooCommand.ResultType;
BEGIN
  ok := FALSE;
  WHILE NOT ok AND
        DTMonText.ReadString( TextPrompt, textToShow, LongestShowText)
  DO
    M2Strings.Concat( ShowComm, textToShow, command);
    ok := SmooCommand.ExecuteCommand( command, TRUE, dumType, screenIsDirty);
  END;
END ShowValue;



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

     When not running as key process, this proc is never called.
   *)
BEGIN
  IF NOT KeyProcessMode THEN HALT END;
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


PROCEDURE CallHelp( helpFrameName : ARRAY OF CHAR);
  (* Can be called from any proc that is called within the key process. *)
  VAR
    thisFrame : ScrnTypes.AFrameName;
BEGIN
  Dirty;
  inHelp := TRUE;
  ClearMenuLine;
  M2Strings.Assign( helpFrameName, thisFrame);
  ControlUtils.FrameSeqReturn( DspFiles.MainFrame, thisFrame);
  RestoreMenuColors;
  waitForScreenToClear := TRUE;
  inHelp := FALSE;
END CallHelp;


PROCEDURE HitAnyKey() : CARDINAL;
BEGIN
  RETURN KbdInput.KeyHit( KbdInput.AnyKeyNum);  (** TRANSFER to Main **)
END HitAnyKey;



PROCEDURE InitStandardKeys;
  CONST
    CtrlBase = ORD("A") - 1;
    CtrlF = ORD("F")-CtrlBase;
    CtrlN = ORD("N")-CtrlBase;
    CtrlO = ORD("O")-CtrlBase;
    CtrlS = ORD("S")-CtrlBase;
    CtrlW = ORD("W")-CtrlBase;
BEGIN
  standardKeys[ XCancel      ] := Key.Escape;
  standardKeys[ XTopMenu     ] := Key.F10;
  standardKeys[ XHelp        ] := Key.F1;
  standardKeys[ XExecLine    ] := Key.F2;
  standardKeys[ XExecBlock   ] := Key.F3;
  standardKeys[ XShowValue   ] := Key.F5;
  standardKeys[ XRedisplay   ] := Key.F8;
  standardKeys[ XEditor      ] := Key.F9;

  standardKeys[ XOpen        ] := CtrlO;
  standardKeys[ XClose       ] := Key.FCtrl + Key.F4;
  standardKeys[ XNextBuf     ] := Key.F6;
  standardKeys[ XPrevBuf     ] := Key.FShift + Key.F6;
  standardKeys[ XSave        ] := CtrlS;

  standardKeys[ XFindText    ] := CtrlF;
  standardKeys[ XFindNext    ] := CtrlN;
  standardKeys[ XWindows     ] := CtrlW;
  standardKeys[ XLineUp      ] := Key.Up;
  standardKeys[ XLineDown    ] := Key.Down;
END InitStandardKeys;


PROCEDURE ProcessStandardKey( keyIndx : CARDINAL) : CARDINAL;
  (* not found among "chars", so it was a standard keystroke: *)

  PROCEDURE ChangeLine( delta : INTEGER);
  BEGIN
    SmooEditor.CenterLine( bufferList, Numbers.IntMax(1,
                VAL(INTEGER, SmooEditor.CurrentLine( bufferList)) + delta));
    Dusty;
  END ChangeLine;

BEGIN
  CASE VAL(StandardKeysEnum, keyIndx) OF
      XCancel:      RETURN CancelValue;
    | XTopMenu:     topMenuInvoked := TRUE; RETURN CancelValue;
    | XEditor:      editInvoked := TRUE; RETURN CancelValue;
    | XHelp:        RETURN HelpValue;
    | XExecLine:    SmoExecute.ExecuteCurrentLine; Dusty;
    | XExecBlock:   SmoExecute.ExecuteBlock; Dusty;
    | XWindows:
          XYGraphs.XYEndGraphicsMode;
          PassError.MessageBox1(
            "Smooth editor is temporarily paused in text mode");
          XYGraphs.XYBeginGraphicsMode;
          Dirty;
    | XRedisplay:   Break2.BreakHasHappened := FALSE;
                    SmooCommand.ViewGraphicDisplay; Dirty;
    | XOpen:        OpenBuffer;
    | XClose:       CloseBuffer;
    | XNextBuf:     ChangeBuffer(1);
    | XPrevBuf:     ChangeBuffer(-1);
    | XSave:        SaveBuffer( FALSE);
    | XFindText:    DoFind( FALSE);
    | XFindNext:    DoFind( TRUE);
    | XShowValue:   ShowValue;
    | XLineUp:      ChangeLine( -1);
    | XLineDown:    ChangeLine( 1);
  END; (* case VAL *)
  RETURN 0;
END ProcessStandardKey;


PROCEDURE WaitIfNecessary;
  (* If waitForScreenToClear, then the next menu cannot be displayed
    until the main process has had its turn, so transfer to it before
    continuing.
    This proc has no effect if not KeyProcessMode;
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
  VAR
    keyIndx : CARDINAL;
BEGIN (* procedure DoMenu1 *)
  LOOP
    WaitIfNecessary;
    IF screenIsDirty THEN
      CleanScreen;
      RefreshEditScreen;
      screenIsDirty := FALSE;
    ELSIF screenIsDusty THEN
      RefreshEditScreen;
      screenIsDusty := FALSE;
    END;

    RestoreMenuColors;       (**** This could be wrong for KeyProcessMode *)
    VGAGraphics.SetBackground( color);
    DTMonText.WritePromptWithEmphasis( prompt);
    IF topMenuInvoked OR editInvoked THEN
      RETURN CancelValue;
    END;
    (* transfers to main process while waiting for keystroke *)
    IF KbdInp2.WaitForKeys( chars, standardKeys, keyIndx) THEN  (* TRANSFER *)
      RETURN keyIndx + FirstFreeValue;
    END;
    (* not found among "chars", so it was a standard keystroke: *)
    RETURN ProcessStandardKey( keyIndx);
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
  (* Returns for Edit/Cancel, or Quit. *)

  CONST
    Prompt =
    "~Smooth editor menu: ~File ~Edit e~Xecute ~Tools ~Dos-shell ~Help ~Quit";
    MenuChars  = "FEXTDHQ";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey,
                File, Edit, Execute, Tools, Dos, Help, Quit);
BEGIN
  editInvoked := FALSE;      (* redundant, now that edit is at top level. *)
  LOOP
    topMenuInvoked := FALSE;
    IF editInvoked THEN
      EXIT;
    END;
    CASE VAL(MenuEnum, DoMenu1( Prompt, MenuChars, PassColor.LowerMenuBg)) OF
        Standard:   WaitIfNecessary;
      | Cancel:     IF NOT topMenuInvoked THEN EXIT END;
      | Help,
        HelpKey:    CallHelp( HelpIndexFrame);
      | Edit:       EditMenu;
      | File:       FileMenu;
      | Execute:    ExecMenu;
      | Tools:      ToolMenu
      | Dos:        SmooDraw.EndGraphicsMode;
                    OsInterface.CallDosShell;
                    SmooDraw.BeginGraphicsMode;
                    Dirty;
      | Quit:       CheckForQuit;
                    IF StopRequested THEN EXIT END;
    END; (* case response *)
  END; (* loop  *)
END MainMenu;


(*-------------------------------------------------------------------------*)
PROCEDURE ReadFileName( prompt : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  Dirty;
  RETURN PickList.ReadFilename( prompt, WildcardSMC, LastFilename);
END ReadFileName;


PROCEDURE FileMenu;
  CONST
    Prompt =
"~File menu: ~New ~Open ~Save save-~As ~Merge ~Close ne~Xt-file p~Rev-file ~Print";
    MenuChars  = "NOSAMCXRP";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey,
                New, Open, Save, SaveAs, Merge, Close, Next, Previous, Print);
  VAR
    newHandle : SmooEditor.BufferHandle;
    dumBool   : BOOLEAN;

BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( FileMenuHelpFrame);
      | New:      SmooEditor.OpenNewBuffer( bufferList);
                  editInvoked := TRUE;
                  Dirty;
      | Open:     OpenBuffer;
      | Save:     SaveBuffer( FALSE);
      | SaveAs:   SaveBuffer( TRUE);
      | Merge:
          IF ReadFileName( "Read what file? : ") THEN
            IF SmooEditor.ReadBuffer( bufferList, LastFilename) THEN
              editInvoked := TRUE;
            END;
            Dirty;
          END;
      | Close:    CloseBuffer;
      | Next:     ChangeBuffer(1);
      | Previous: ChangeBuffer(-1);
      | Print: dumBool := SmooEditor.Print(bufferList); Dirty;
    END; (* case VAL *)
  END; (* loop  *)
END FileMenu;


(*-------------------------------------------------------------------------*)
PROCEDURE EditMenu;
  CONST
    Prompt = "~Edit menu: ~Edit (F9) ~Find-text find-~Next";
    MenuChars  = "EFN";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Edit, FindText, FindNext);
BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( EditMenuHelpFrame);
      | Edit:     editInvoked := TRUE;
      | FindText: DoFind( FALSE);
      | FindNext: DoFind( TRUE);
    END; (* case VAL *)
  END; (* loop  *)
END EditMenu;


PROCEDURE DoFind( useOldString : BOOLEAN);
  CONST
    TextPrompt = "Find what text? : ";
  VAR
    message : ARRAY [0..80] OF CHAR;

BEGIN
  IF NOT (useOldString AND findTextExists) THEN
    IF DTMonText.ReadString( TextPrompt, textToFind, LongestFindText) THEN
      StrEdit.CutTrailingChars( " ", textToFind);
      findTextExists := NOT PosUtils.IsBlank( textToFind);
    ELSE
      RETURN;
    END;
  END;
  IF findTextExists THEN
    StrEdit2.Concat4("Searching for '",textToFind, "'. Please wait...","",
                     message);
    DTMonText.PromptMessage( message);
    IF SmooEditor.FindString( bufferList, textToFind) THEN
      editInvoked := TRUE;
    ELSE
      PassError.Beep;
    END;
  END;
END DoFind;



(*-------------------------------------------------------------------------*)
PROCEDURE ExecMenu;
  CONST
    Prompt = "~Execute menu: ~Line (F2) ~Block (F3) ~Remainder ~All";
    MenuChars  = "LBRA";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Line, Block, Remainder, All);
  VAR
    dumBool : BOOLEAN;
BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( ExecMenuHelpFrame);
      | Line:     SmoExecute.ExecuteCurrentLine; Dusty;
      | Block:    SmoExecute.ExecuteBlock; Dusty;
      | Remainder:SmoExecute.ExecuteRemainder; Dusty;
      | All:      dumBool := SmoExecute.ExecuteAll(); Dusty;
    END; (* case VAL *)
  END; (* loop  *)
END ExecMenu;


PROCEDURE ToolMenu;
  CONST
    Prompt = "~Tool menu: ~ShowValue (F5) ~Redisplay (F8) ~MemoryUse";
    MenuChars  = "SRM";
  TYPE
    MenuEnum = (Standard, Cancel, HelpKey, Show, Display, Memory);
  VAR
    dumBool : BOOLEAN;
BEGIN
  LOOP
    CASE VAL(MenuEnum, DoMenu( Prompt, MenuChars)) OF
        Standard:
      | Cancel:   RETURN;
      | HelpKey:  CallHelp( ToolMenuHelpFrame);
      | Show:     ShowValue;
      | Memory:   MemUtils.ShowMemAvailable; Dirty;
      | Display:  Break2.BreakHasHappened := FALSE;
                  SmooCommand.ViewGraphicDisplay; Dirty;
    END; (* case VAL *)
  END; (* loop  *)
END ToolMenu;


(*-------------------------------------------------------------------------*)


PROCEDURE RunMenus( Buffers : SmooEditor.BuffersOpaque);
BEGIN
  inHelp        := FALSE;
  StopRequested := FALSE;
  waitForScreenToClear := TRUE;
  bufferList := Buffers;
  textToFind := "";
  textToShow := "";
  findTextExists := FALSE;
  LastFilename := WildcardSMC;
  Dirty;

  InitStandardKeys;
  saveMenuBack := PassColor.MainMenuBg;
  RestoreMenuColors;         (* to set foreground *)
  DTMonText.RecordNormalColors;

  IF KeyProcessMode THEN
    KeyProcess.ReserveKeyProcessMem( KeyProcessStackSize);
    KeyProcess.BeginKeyProcess( RunEditor);
    WHILE NOT StopRequested DO
      CheckMenus;
    END;
  ELSE
    RunEditor;
  END;

END RunMenus;


END SmoMenu1.
(* CRC = 60407;108 08 03 17 08 40 *)
