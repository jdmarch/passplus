IMPLEMENTATION MODULE PDDMain;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 29, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Permits either overlaid or non-overlaid version of Pass Dig Display
  When overlays are used, called with a TRUE argument
  which causes it to load suboverlays.  When linked to a stand-alone
  main program, it is called with FALSE, and the main program must
  already have linked in all the overlaid code.

  The signal is considered to be broken into "pages". Each page is displayed
  on the screen at one time. The page width may vary; this is specified
  in DTMonSpecs. The user advances, either manually or automatically,
  through the data one page at a time.

  A page is divided into "chunks" (at present, identical to
  "FIFObuffers" during digitization.)

  The user can also advance (regress) manually through the data one
  "step" at a time. A "step" is presently defined as about 1/4 of a page,
  but this can be changed easily. Whenever the signal is not page-aligned,
  it is said to be stepping. Whenever the width is reset or changed,
  stepping is turned off. Also whenever a page boundary is crossed,
  the data is aligned on that boundary, i.e. stepping is turned off.
  Also when auto mode is entered, stepping is turned off and disabled.

Revision History:
  May 27-June 1, 1991 - new
  June 7-8, 1991 - need keyprocess (though now is dummy) in order to activate
    the KeyProcess interrupt keyboard hooks. So don't use int hooks for now.
    Fix maxChunk init value. Put in calls to new DigScope routines.
  June 10-11, 1991 - get exact maxChunk from PDDBuffers.Init: simpler.
    Permit keyboard response in mid-display. Fix bug when past EOF.
    Add AutoShutoff.
  December 30, 1991 - import & use DTForeign (DTDigIO supports foreign files.)
  November 15, 1992 - have to move DisposeChanTemp after InitMonitor.
  November 21, 1992 - use SmartScreen.MaxCol, MaxRow, not 80 & 25!
  December 14, 1992 - removing spaces before please wait msg (auto center now).
  December 16, 1992 - optional DiagLog file (now will log OvlTermProc usage.)
  December 20, 1992 - add GraphicScreenBufferSize.
  December 27, 1992 - use simplified PassError.PleaseWait1,2.
    Remove obsolete ref to Break2.

  March 21-22, 1993 - crude export function writes contents of screen, point
    by point, to text files (one per displayed channel). (New internal proc
    ExportDigData).
  April 9, 1993 - fix bug: when screen is very wide, wings caused it to
    become too wide, making screwy display.
  April 12-13, 1993 - Eliminate redundant redisplays:
    don't redisplay on every keystroke: e.g. when page cursor moves.
    Just redisplay current channel when baseline or vert scale changes.
    If there's an active chan, just export that channel, not all.
    Don't reset display after help key.
  April 16-18, 1993 - Removing wings options: too tricky to implement cleanly,
    and of dubious utility. Instead, have option to advance in small steps.
    Have control label indicate STEP and END.
  April 18, 1993 - when data display is interrupted in mid-screen, permit
    resumption instead of restarting, when possible.
    Make AutoShutoff smarter about speed direction resetting.
  April 19, 1993 - Support page marker toggle, default on.
  April 21, 1993 - add marking and jumping. Don't redraw screen after
    Help or menu.
  July 23, 1993 - DTMonAction.InitMonitor now has parameters.
    Test additional label lines below normal one.
  August 7-11, 1993 - New 1-line menus and prompts, both replaces old command
    structure and adds manual scoring. Interim version, no coprocessing so
    display etc freezes during menu traversal. Also most menu items are
    dummies. But works.
  August 12, 1993 - adding key process so that work can continue during
    menu traversal.
  August 15-16, 1993 - simplifying menu structure: too many layers. Also
    adding speedkeys and help to all layers of menu, not just top.
    Still no actual scoring, staging, etc, but basic framework seems good.
  August 19, 1993 - Beginning to include actual scoring data.
    Make staticMem smaller (15K, was 30K). Move location of initial
    SetNormalColors earlier, so that it MainFrame will be disposed later.
    Backtrack a little: speed up by preventing repeated redrawing of scoring
    line by being anticipating when it will be erased. Also speed up by
    reverting to mostly one KeyCheck, not 2, per keystroke.
  August 25, 1993 - update staging display in EditMenu.
  August 28-30, 1993 - use PDDScore to keep score info for night, in test file.
    (In progress). Coded: new/open file, save internally, save file, optional
    save before quit.
    Implement "jump to page number".
    PDDBuffers will now return buffer space to VStorage. So no need to reserve
    memory in advance.
    New file, internal storage coded. Save file not coded.
    DoMenu1 must return even after a "standard keystroke" because such
    a keystroke could change the conditions which determine the menu appearance.
  October 6-8, 1993 - resuming 8/30 changes. First clean up recent mem leaks.
    Extract new module PDDMarks. Make internal module PDDMenus preparatory
    to to extracting it to external module.
  October 9-10, 1993 - narrow PDDMenus interface by using new MenuMessage type.
    Extract PDDMenus to separate module.
    Convert to using registered message handler procs.
    Move some module global vars into local procs, and other small tidying,
    especially in proc InteractiveDisplay.
    Add jump to hour, minute, timecode.
  October 12, 1993 - change to using new PDDMenus MsgHandler type which takes
    integer param and returns bool status. Put in dummy handlers for most
    menu messages.
  October 15, 1993 - implement Undo and Revert, using new module var
    currentPageWasEdited, which is now responsibility of this module to
    maintain. Implement JumpLastEdit.
  October 19-20, 1993 - new proc MHConfirmScore. Keep 30K from PDDBuffers
    to speed up help display (else long slow re-allocation).
  October 23, 1993 - add var onePageOnScreen, and proc MHAllowEdit; these
    disable editing (and scoring display) when screen shows parts of several
    scored pages at once. Remind user to save periodically.
  October 25, 1993 - change MHSaveReminder to use PDDScore.ResetUnsavedTime.
  October 27, 1993 - Open() a comment file too, not just a scoring file.
    Don't need to call NewNight() now.
  October 29, 1993 - call ResetUnsavedTime in ConfirmSave, not MHSaveReminder,
    so it will be reset also if user gets asked during (rejected) exit cmd.
  October 30, 1993 - increase ControlLabelType from 11 to 13 chars, to
    fit more of arrows+MARK if needed, but still not overwrite DigScope space.
  October 31-November 2, 1993 - MM/MHFindPage splits into FindWhat and
    FindWhere, something of a hack. New variable lastPageOfRecord.
    New MHFindChange. Change MHJumpMark to MHFindMark (full implementation
    of where is mark, not just "Next Mark").
    New variable protected to protect against accidental editing.
  November 3, 1993 - change SaveReminderTime to 10 minutes (from test=2).
    New proc CheckForAutoProtect called in init: protected is on if "FINAL"
    appears in comment on first page.
  November 5-12, 1993 - use new module PDDMulti to implement scoring for
    multiple subjects and multiple scorers per subject. Requires new global
    variables scoreFileOpen et al, and many new message handlers.
    Simplify proc CheckForAutoProtect. Reduce staticMem from 15K to 5K.
    Pass scoring ID info to PDDScInfo.Display. Let PDDScInfo say how many
    text lines it needs (now need another line for comment).
    Loosen protection a little: if a page is changed, don't auto-protect.
    Some DigScope calls are now to DTMonText instead.
    Use new overlay PDDMonOverlay instead of linking in DigScop1.
  December 4, 1993 - process new messages MMClearScreenPlease, MMTimeTicks,
    and also uses proc MHTimeTicks to initialize gross tick interval.
  December 6-9, 1993 - process new return val Confirm in EditPage.
    Revise purpose of MHClearScreenPlease so that it sets up to wait until
    screen has been completely redrawn.
  February 7-9, 1994 - add MHCalcCycles.
  April 2, 1994 - import ShortFileName and ScoreCode from PassTypes.
  May 2-7, 1994 - call PDDParms.Restore and Validate during initialization
    (formerly in PDDScore). Force ScopMontage.panelWidthSecs to be value of
    PDDParms.secsPerPage, thus finessing many questions about what to do if
    they are different.
  July 20, 1994 - modify proc ExportDigData to use new error return from
    proc ExportChunk.
  July 22, 1994 - in ExportDigData, show wait msg while exporting.
    PutScoredPage at beginning of MHEdRevert so that Revert will know
    that it has something to revert from.
  September 8, 1994 - Set default size of measuring box, and default
    relationship between EM and REM, from PDDParms.
  September 10, 1994 - don't require that COI.AnalysisMode = ReadData; this
    is too restrictive, prevents looking at test digi data right after
    digitizing, at foreign data before analyzing, etc.
  September 12, 1994 - temporarily set AnalysisMode to ReadMode (but not
    saved back to mailbox), so that DTDigiIO won't re-init the digi file
    when it begins, and who knows what other chaos ensue.
  October 11, 1994 - keep track of current (scoring) subject sequence
    number, so that DigScope can use this for coloring channels.
  November 15, 1994 - disable FileIO's new critical error handling capacity
    after initializing module.
  November 16, 1994 - call Critical.ChangeQueryUntilTerm instead of
    FileIO.FailAllCriticalErrors.
  November 19-21, 1994 - prepend record name SCM to panelWidthSecs. Call
    DigScope.TurnNoiseOff in proc InteractiveDisplay, to turn off alarm
    if it is on. New MMDelayBeforeNextKeystroke processing.
  December 1, 1994 - now must call PDDBox.Init.
    In MHClearScreenPlease, don't need to set restartScreen.
  December 22, 1994 - ClearScreen now from VWindows.
  December 31, 1994 - DigScope.OscDisplayChunk now specifies range of channels
    to display (was either all, or current only).
  February 12-13, 1995 - remove call to Critical.ChangeQueryUntilTerm, because
    critical error handler is no longer incompatible with KeyProcess.
    Add call to SetRestoreRequestProc, so screen will be repainted after
    critical error dirties it.
  February 16, 1995 - DiagLog now init'd in PassBegEnd, not here.
  February 26, 1995 - Print graphic screen (PassPGraph) from this module
    (in main process), not from PDDMenus (key process) to avoid stack
    overflow in key process.
  March 7, 1995 - enhance export to include both binary export and page count.
  April 7, 1995 - increase static mem by 9K to fill overlay.
  May 21, 1996 - add call to PDDStatus.Init;
  May 30, 1996 - increase static mem by 6 KB to 20 KB, to fill overlay
  March 7, 1997 - fix export bug: when channel is duplicated in montage,
    only export it once!
  March 10, 1997 - support /TOPSCORE switch to put menu & score lines at top.
  August 9-10, 1997 - simpler call to PDDExport (PDDMenu now specifies export
    format type). Fix bug in DoExport; need to call NextChunkNumber before
    displaying data so that time labels will be correct.
    Reduce staticMem from 20 to 18 KB to keep ovl < 115 KB.
  September 26, 1998 - in MHConfirmScore, beep and don't advance if
    page has not been staged.
  May 2-6, 1999 - fix bug - we do not recognize that screen needs redrawing
    if one channel's display is entirely within another channel's panel.
    Uses new "outOfBounds" return value from DigScope.OscDisplayChunk,
    in ProcessStatus.
  April 3, 2000 - in proc ProcessStatus, when testing pageLineOn, also test
    stepCount (which makes pageLineOn temporarily moot). Also, beep if user
    attempts to toggle pageLineOn when it is not relevant (before, just ignored
    the command).
	January 26, 2004 - support SaveScreen.
  July 29, 2008 - remove overlay references.
*)

IMPORT SYSTEM;
(* PMI: *)
IMPORT VWindows, DspFiles, ScrnUtl1, StrEdit, Numbers, VStorage, StrConv,
  PosUtils, M2Strings, Speaker, LowLevel;
(* JM: *)
IMPORT KeyProcess, OsInterface, SavePMD, OvlTermProc, Numbers2, StrEdit2;
(* PASS: *)
IMPORT DTChannels, DTConfig, DTimeCode, DTDigIO, DTPanSpecs, PassError,
  PassTypes, DTimeDecode, ScopMontage, DTMonAction, DigScope,
  DTimeQuery, DTMonText, GraphText;
IMPORT PDDBuffers, PDDTypes, PDDScore, PDDScInfo, PDDExport, PDDMarks,
  PDDMenus, PDDScFind, PDDScEdit, PDDMulti, PDDBox, PDDParms, PassPGraph,
	PassSGraph,
  PDDStatus;

TYPE
  ControlLabelType = ARRAY [0..12] OF CHAR;
  ShortFileName = ARRAY [0..12] OF CHAR;

CONST
  AutoProtectString = "FINAL"; (* appears in first comment to auto-protect. *)
  SaveReminderMinutes = 10;  (**** Should be user-specifiable. *)
  MaxAutoSpeed = 8;
  StepsPerPage = 4;          (* must be at least 2. *)
  FirstChunk = 1L;           (* number of first chunk of dig data. *)
  FirstPage = 1;
  FirstPageLong = VAL(LONGINT, FirstPage);
  FastPage = 10;            (* # pages to skip for fast jump  *)
  NumberOscTextRows = 1;
  NumberMenuRows = 1;

VAR
  (** The following will be used by OvlTermProc. *)
  (** It should be large enough to fill most of the overlay layer. *)
  staticMem : ARRAY [1..18*1024] OF CHAR;

  (* The following do not change once they are initialized: *)
  maxChunk          : PassTypes.ChunkNumber;
  autoDelays    : ARRAY [1..MaxAutoSpeed] OF CARDINAL;   (* tick counts *)
  chunksPerScorePage : PassTypes.ChunkNumber;
  lastPageOfRecord : PDDScore.PageNumber;

  (* The following change whenever the screen width changes: *)
  widthSecs     : CARDINAL;
  chunksPerPage     : CARDINAL;
  chunksPerPageLong : PassTypes.ChunkNumber;
  chunksPerStep : CARDINAL;  (* for current width: is integer num of secs. *)
  maxFirst      : PassTypes.ChunkNumber; (* start of last aligned page *)

  (* The following change whenever the screen moves: *)
  firstDispChunk : PassTypes.ChunkNumber;        (* first chunk on screen. *)
  pageNumberNow : PDDScore.PageNumber; (* paged on original screen width. 1+ *)
  oneScoredPageOnScreen : BOOLEAN; (* false if 2+ pages are visible at once. *)

  (* The following change, depending on user commands, movement, etc: *)
  lookAhead     : PDDBuffers.LookAheadInfo;
  signedSpeed   : INTEGER;   (* speed -MaxAuto..MaxAuto of auto scrolling. *)
  restartScreen : BOOLEAN;   (* Need to redisplay all chunks of data. *)
  waitForFullRefresh : BOOLEAN; (* don't return to keyprocess until redrawn. *)
  restartCurrentChan : BOOLEAN; (* want to redisplay active channel only. *)
  outOfBounds   : BOOLEAN; (* some displayed chan may be entirely out of panel *)
  rewriteScoring: BOOLEAN;   (* was the current page just edited? *)
  whichChan     : CARDINAL;  (* which channel is now current? *)
  stepCount     : CARDINAL;  (* how many chunks into page does display start?
                                Normally = 0 (not stepped). *)
  pageLineOn    : BOOLEAN;    (* vertical line to show limit of scoring page. *)
  currentPage   : PDDScore.ScoredPage; (* holds contents of current page. *)
  currentPageWasEdited : BOOLEAN; (* tracks immediate editing only. *)
  quitConfirmed : BOOLEAN;   (* changes only at end of run. *)
  saveReminderTime : CARDINAL; (* current threshold to remind user to save. *)
  protected     : BOOLEAN;   (* when true, edit is not permitted. *)
  askSaveWhenSwitch : BOOLEAN; (* when switching away and changes, ask save? *)
  delayPending  : CARDINAL;  (* # centi-seconds of delay requested. *)
  exportCount   : INTEGER;   (* non-zero when export command is pending. *)

  (* multi-file scoring info; undefined when not scoreFileOpen: *)
  scoreFileOpen : BOOLEAN;
  subjSeqNum    : CARDINAL;
  scoredRec     : PDDScore.ScoredNight; (* holds scored pages for all night. *)
  subjectLabel  : DTChannels.SubjectLabelType;
  scoreCode     : PassTypes.ScoreCode;
  scoreFileName : PassTypes.ShortFileName;


PROCEDURE AlignChunkOnPage( VAR chunkNum : PassTypes.ChunkNumber);
  (* Round chunkNum down, if necessary, to ensure that it is aligned *)
  (* on a page boundary. *)
  (* No side effects. *)
  VAR
    excess  : PassTypes.ChunkNumber;
BEGIN
  excess   := (chunkNum - FirstChunk) MOD chunksPerPageLong;
  chunkNum := chunkNum - excess;
END AlignChunkOnPage; (* procedure *)


PROCEDURE AlignDisplayAtPage;
BEGIN
  AlignChunkOnPage( firstDispChunk);
  stepCount := 0;
  CheckForNewScorePage;
END AlignDisplayAtPage; (* procedure *)


PROCEDURE PutScoredPage;
BEGIN
  IF currentPageWasEdited THEN
    IF NOT scoreFileOpen THEN HALT END;
    PDDScore.PutPage( scoredRec, pageNumberNow, currentPage);
    currentPageWasEdited := FALSE;
  END;
END PutScoredPage;


PROCEDURE GetScoredPage;
BEGIN
  IF scoreFileOpen THEN
    PDDScore.GetPage( scoredRec, pageNumberNow, currentPage);
  END;
  currentPageWasEdited := FALSE;
  rewriteScoring := TRUE;
END GetScoredPage;



PROCEDURE CheckForNewScorePage;
  (* Scoring page is only defined if all chunks on the screen are part of
    the same scoring page.
    If the (scoring) page number has changed, save the previous page
    score and read the new page score.
  *)
  VAR
    firstChunkRelative, lastChunkRelative : PassTypes.ChunkNumber;
    pageStartRelative , pageEndRelative   : PassTypes.ChunkNumber;
    newPageNum      : PDDScore.PageNumber;
    onePagePrev     : BOOLEAN;
BEGIN
  firstChunkRelative := firstDispChunk - FirstChunk;
  lastChunkRelative  := firstChunkRelative + chunksPerPageLong - 1L;
  pageStartRelative := firstChunkRelative DIV chunksPerScorePage;
  pageEndRelative   :=  lastChunkRelative DIV chunksPerScorePage;

  onePagePrev           := oneScoredPageOnScreen;
  oneScoredPageOnScreen := pageStartRelative = pageEndRelative;
  IF onePagePrev # oneScoredPageOnScreen THEN
    rewriteScoring := TRUE;
  END;

  IF oneScoredPageOnScreen THEN
    newPageNum := FirstPage + VAL( PDDScore.PageNumber, pageStartRelative);
    IF newPageNum # pageNumberNow THEN
      IF pageNumberNow # 0 THEN
        PutScoredPage;
      END;
      pageNumberNow := newPageNum;
      GetScoredPage;
    END; (* if newPageNum *)
  END;
END CheckForNewScorePage; (* procedure *)


PROCEDURE ConvPageToChunk
          ( pageNum : PDDScore.PageNumber
          )         : PassTypes.ChunkNumber;
BEGIN
  RETURN FirstChunk +
  ( VAL(PassTypes.ChunkNumber, pageNum) - FirstPageLong ) * chunksPerScorePage;
END ConvPageToChunk;


PROCEDURE LongTrunc( x : REAL) : LONGINT;
  VAR
    lo, hi : CARDINAL;
BEGIN
  hi := TRUNC(x / 65536.0);
  lo := TRUNC(x - FLOAT(hi) * 65536.0);
  RETURN VAL(LONGINT, hi) * 65536L + VAL(LONGINT, lo);
END LongTrunc; (* procedure *)


PROCEDURE ConvSecToChunk( sec : REAL) : PassTypes.ChunkNumber;
BEGIN
  RETURN FirstChunk + LongTrunc( FLOAT(DTConfig.COI.NFIFOBufsPerSec) * sec);
END ConvSecToChunk;


PROCEDURE ConvMinToChunk( minute : CARDINAL) : PassTypes.ChunkNumber;
BEGIN
  RETURN ConvSecToChunk( FLOAT(minute) * 60.0);
END ConvMinToChunk;


PROCEDURE SetWidthVariables( newWidth : CARDINAL);
  (* Sets width-related variables. Called when screen width is set/changed.
    Note that lookAhead.widthChunks is used by PDDBuffer to determine
    how many chunks are needed right now for the current display (which
    is kept available even after display). Then lookAhead.chunksPerPage,
    which is, at present, always the same, is used by it to determine
    the location of the probable next page of data. This is significant
    because it often looks both ahead and behind, but, e.g., if going
    forward, it won't look behind until after it has gotten the next
    page ahead, based on the inter-page interval chunksPerPage.
  *)
  VAR
    chunksPerSec : CARDINAL;
BEGIN
  widthSecs     := newWidth;
  chunksPerSec  := DTConfig.COI.NFIFOBufsPerSec;
  chunksPerPage := widthSecs * chunksPerSec;
  chunksPerPageLong := VAL(PassTypes.ChunkNumber, chunksPerPage);
  maxFirst := maxChunk;
  AlignChunkOnPage( maxFirst);
  lookAhead.chunksPerPage := chunksPerPage;
  lookAhead.widthChunks := chunksPerPage;
  chunksPerStep :=
    chunksPerSec * Numbers.Max( 1, (widthSecs +1) DIV StepsPerPage );
END SetWidthVariables; (* procedure *)


PROCEDURE MakeControlLabel( VAR controlLabel : ControlLabelType);
  (* Makes the screen label text which contains STEP, MARK, END,
     and/or the autoscrolling speed/direction indicator ("arrows")
  *)

  PROCEDURE BuildArrow( c : CHAR);
    VAR
      i : CARDINAL;
  BEGIN
    FOR i := 1 TO ABS(signedSpeed) DO
      StrEdit.Append(controlLabel, c);
    END;
  END BuildArrow; (* procedure *)

BEGIN (* procedure MakeControlLabel *)
  IF stepCount # 0 THEN
    controlLabel := "STEP"
  ELSE
    controlLabel := "";
    CASE lookAhead.strategy OF
        PDDBuffers.MoveManual :
          IF firstDispChunk = maxFirst THEN
            controlLabel := "END";
          END;
      | PDDBuffers.MoveAutoForward :
          BuildArrow(">");
      | PDDBuffers.MoveAutoReverse :
          BuildArrow("<");
    END; (* case lookAhead.strategy *)
  END; (* if stepCount *)
  IF PDDMarks.ThisChunkIsMarked( firstDispChunk) THEN
    StrEdit.Append( controlLabel, " MARK" );
  END;
  StrEdit.Append( controlLabel, "               ");
END MakeControlLabel; (* procedure *)


PROCEDURE InitScoring() : BOOLEAN;
BEGIN (* procedure InitScoring *)
  saveReminderTime := SaveReminderMinutes;
  IF NOT PDDMulti.Init() THEN
    RETURN FALSE;
  END;
  subjSeqNum := 0;
  GetScoreFileInfo;
  RETURN TRUE;
END InitScoring; (* procedure *)


PROCEDURE RestoreRequestProc;
  (* used only as a procvar in SetRestoreRequestProc. *)
BEGIN
  restartScreen := TRUE;
  PDDBuffers.AsynchronousTrigger;
END RestoreRequestProc;



PROCEDURE InitMonitor;
  (* One-time initialization of on-screen signal monitoring.  *)
  VAR
    i, k : CARDINAL;
    dumbool : BOOLEAN;
  PROCEDURE InitTextRows
            ( menuLine, scoringLine : INTEGER;
              rowsAbove, rowsBelow : CARDINAL );
  BEGIN (* procedure InitTextRows *)
    PDDScInfo.SetScoringLineNum( scoringLine);
    (* DTMonAction.InitMonitor calls (indirectly) module DigScop1, which was formerly overlaid *)
    DTMonAction.InitMonitor(  DTMonText.PixelsPerTextRows(rowsAbove) + 1,
                              DTMonText.PixelsPerTextRows(rowsBelow) + 2,
                              menuLine);
    DTMonAction.Status := DTMonAction.StartDisplay;
    DTMonText.SetPromptLineNum( menuLine);
  END InitTextRows;
BEGIN (* procedure InitMonitor *)
  IF OsInterface.CheckCommandLine("/TOPSCORE") THEN
    InitTextRows( 1, 2, PDDScInfo.NumberOfDisplayRows() + NumberMenuRows,
                  NumberOscTextRows);
  ELSE
    InitTextRows(-1, -3, 0,
        PDDScInfo.NumberOfDisplayRows() + NumberMenuRows + NumberOscTextRows);
  END; (* if *)
  k := 2;
  FOR i := MaxAutoSpeed TO 1 BY -1 DO
    autoDelays[ i] := k;
    INC(k, k);
  END;
  signedSpeed := MaxAutoSpeed - 3;     (* i.e. about 1 second *)

  lookAhead.strategy  := PDDBuffers.MoveManual;
  lookAhead.delayTicks := autoDelays[ABS(signedSpeed)];
  firstDispChunk := FirstChunk;
  oneScoredPageOnScreen := TRUE;

  (* The reason we use ScopMontage.panelWidthSecs is that at this point in
     initialization, DigScope.ReportCurrentWidth is not yet ready. *)
  SetWidthVariables( ScopMontage.SCM.panelWidthSecs);
  (* chunksPerScorePage will not change, though chunksPerPage may: *)
  chunksPerScorePage := chunksPerPageLong;
  lastPageOfRecord   := FirstPage +
    VAL( PDDScore.PageNumber, (maxChunk - FirstChunk) DIV chunksPerScorePage);
  PDDScore.NewPage( currentPage);
  pageNumberNow := 0;
  AlignDisplayAtPage; (* includes CheckForNewScorePage, which gets first
                         page (contents), and needs chunksPerScorePage. *)
  whichChan := DigScope.NoChannel;
  pageLineOn := TRUE;
  dumbool := MHTimeTicks(1); (* set default interval between gross ticks. *)
  GraphText.SetRestoreRequestProc( RestoreRequestProc);
END InitMonitor; (* procedure *)



TYPE DisplayMode = (DisplayAllChans, DisplayOneChan);

PROCEDURE DisplayPage
          (     mode           : DisplayMode;
                firstRelChunk  : CARDINAL; (* relative chunk (1+) to start at *)
                lastRelChunk   : CARDINAL  (* relative chunk (1+) to end at *)
          )                    : CARDINAL; (* last relative chunk drawn. *)
  (* Display the requested chunks of one or all channels. Stops prematurely
    if interrupted by a keystroke before completion. Returns relative
    number (on this screen) of last chunk actually drawn.
  *)
  VAR
    chunkNum : PassTypes.ChunkNumber;
    relChunk : CARDINAL;
    addr : SYSTEM.ADDRESS;
    dumBool : BOOLEAN;
    activeMarker : BOOLEAN;
    markChunk : CARDINAL;
    firstChan, lastChan : CARDINAL;
BEGIN (* procedure DisplayPage *)
  chunkNum := firstDispChunk + VAL(PassTypes.ChunkNumber, firstRelChunk - 1);
  DigScope.NextChunkNumber( chunkNum);
  activeMarker := pageLineOn AND (stepCount # 0);
  IF activeMarker THEN
    markChunk := chunksPerPage - stepCount;
  END;
  IF mode = DisplayAllChans THEN
    firstChan := ScopMontage.MinMontChan;
    lastChan  := DigScope.ReportLastChan();
  ELSE
    firstChan := whichChan;
    lastChan  := firstChan;
  END; (* if mode *)
  FOR relChunk := firstRelChunk TO lastRelChunk DO
    IF NOT waitForFullRefresh AND KeyProcess.ReadyForKeyCheck THEN
      RETURN relChunk-1;
    END;
    dumBool := PDDBuffers.LockChunk(chunkNum, addr);
    DigScope.OscDisplayChunk( addr, firstChan, lastChan, outOfBounds);
    PDDBuffers.UnlockChunk;
    IF activeMarker AND (relChunk = markChunk) THEN
      DigScope.DrawVerticalBar;
    END;
    INC(chunkNum);
  END; (* for *)
  RETURN lastRelChunk;
END DisplayPage; (* procedure *)


PROCEDURE Page( howMany : INTEGER; step : BOOLEAN);
  (* Changes firstDispChunk, sets restartScreen TRUE. *)
  (* Normally (NOT step) the new page will be aligned at a multiple of *)
  (* the pagewidth. If step, will advance by the indicated number of *)
  (* seconds, and turn/leave stepping on, but if that causes a page *)
  (* boundary to be reached or crossed, it will align on that boundary *)
  (* and turn stepping OFF. *)
  (* Note: does not intelligently support step=TRUE & ABS(howMany) > 1, *)
  (* which is ok because we don't use that combination at present. *)
  VAR
    units : INTEGER;
    chunksInteger : INTEGER;
    chunkInc : PassTypes.ChunkNumber;

  PROCEDURE CheckStepping() : BOOLEAN;
    (* Returns TRUE if we will be stepping after this command is processed. *)
    VAR
      stepNew, stepDif  : INTEGER;
  BEGIN
    IF stepCount # 0  THEN
      (* We already were unaligned. Now, if we crossed a page boundary,
        we will stop there.
        Note: the only time that chunksInteger might not be not defined is
        when stepCount=0 and step=FALSE; in this case, we don't need it.
      *)
      stepNew := INTEGER(stepCount) + chunksInteger;
      IF stepNew < 0 THEN
        (* We jumped back over the start of a page; go there. *)
        INC( firstDispChunk, CARDINAL(-stepNew));
      ELSE
        (* calculate tentative new position relative to start of next page. *)
        stepDif := stepNew - INTEGER(chunksPerPage);
        IF stepDif > 0 THEN
          (* We jumped forward over the start of a page; go there, steps off. *)
          DEC( firstDispChunk, CARDINAL(stepDif));
        ELSIF stepDif < 0 THEN
          (* the tentative new position is fine; we'll still be stepping. *)
          stepCount := stepNew;
          CheckForNewScorePage;
          RETURN TRUE;
        END;
        (* we went right to the new page, so steps will be off. *)
      END; (* if stepNew *)
    ELSIF step THEN
      stepCount := CARDINAL(chunksInteger + INTEGER(chunksPerPage)) MOD
                  chunksPerPage;
      CheckForNewScorePage;
      RETURN TRUE;
    END;
    RETURN FALSE;
  END CheckStepping; (* procedure *)

BEGIN (* procedure Page *)
  restartScreen := TRUE;
  IF step THEN
    units := chunksPerStep;
  ELSE
    units := chunksPerPage;
  END;
  IF ABS(howMany) > 1 THEN
    IF step THEN
      HALT;          (* this proc is not written to handle this case. *)
    END;
    chunkInc :=  VAL(LONGINT, howMany) * VAL(LONGINT, units); (* avoid o/flo *)
    DEC(firstDispChunk, stepCount);(* align at page boundary before big jump *)
    stepCount := 0;          (* must set this now for test below. *)
  ELSE
    chunksInteger := howMany * units;  (* just a possible change of sign *)
    chunkInc :=  VAL(LONGINT, chunksInteger);
  END; (* if bigJump *)
  firstDispChunk := firstDispChunk + chunkInc;
  IF firstDispChunk <= FirstChunk THEN
    firstDispChunk := FirstChunk;
    AutoShutoff;
  ELSIF firstDispChunk >= maxFirst THEN
    firstDispChunk := maxFirst;
    AutoShutoff;
  ELSIF CheckStepping() THEN
    RETURN;
  END;
  stepCount := 0;
  CheckForNewScorePage;
END Page; (* procedure *)



PROCEDURE AutoNextPage;
  (* Called when auto wait times out; then move to next auto page. *)
BEGIN
  IF lookAhead.strategy = PDDBuffers.MoveAutoForward THEN
    Page(1, FALSE);
  ELSIF lookAhead.strategy = PDDBuffers.MoveAutoReverse THEN
    Page(-1, FALSE);
  ELSE HALT;             (**** TAKE THIS OUT; JUST FOR EXPLORING **** *)
  END;
END AutoNextPage; (* procedure *)


PROCEDURE AdjustAutoSpeed( nn : INTEGER);
  (* adjust signed speed by nn (+ or -) *)
BEGIN
  INC( signedSpeed, nn);
  IF signedSpeed = 0 THEN
    IF nn > 0 THEN
      signedSpeed := 1;
    ELSE
      signedSpeed := -1;
    END;
  END;
  IF signedSpeed > 0 THEN
    IF signedSpeed > MaxAutoSpeed THEN
      signedSpeed := MaxAutoSpeed;
    END;
    lookAhead.strategy := PDDBuffers.MoveAutoForward;
  ELSE
    IF signedSpeed < -MaxAutoSpeed THEN
      signedSpeed := -MaxAutoSpeed;
    END;
    lookAhead.strategy := PDDBuffers.MoveAutoReverse;
  END; (* if signedSpeed *)
  lookAhead.delayTicks := autoDelays[ ABS(signedSpeed)];
END AdjustAutoSpeed; (* procedure *)


PROCEDURE ToggleAuto;
BEGIN
  IF lookAhead.strategy # PDDBuffers.MoveManual THEN
    lookAhead.strategy := PDDBuffers.MoveManual;
  ELSIF signedSpeed > 0 THEN
    lookAhead.strategy := PDDBuffers.MoveAutoForward;
  ELSE
    lookAhead.strategy := PDDBuffers.MoveAutoReverse;
  END;
  AlignDisplayAtPage;
END ToggleAuto; (* procedure *)


PROCEDURE AutoShutoff;
  (* called when reach beginning or end of data. *)
BEGIN
  IF lookAhead.strategy = PDDBuffers.MoveManual THEN
    signedSpeed := ABS(signedSpeed);
    IF firstDispChunk = FirstChunk THEN
      RETURN;
    END;
  ELSE
    ToggleAuto;              (* set back to manual. *)
  END;
  signedSpeed := -signedSpeed;       (* reverse auto direction for future. *)
END AutoShutoff; (* procedure *)


PROCEDURE MoveLeftRight( nPages : INTEGER; step : BOOLEAN);
  (* In manual mode, moves to new page, by the number of pages (steps) *)
  (* specified. *)
  (* In auto mode, changes speed if step is false, does nothing if true. *)
BEGIN
  IF lookAhead.strategy = PDDBuffers.MoveManual THEN
    Page( nPages, step);
  ELSIF NOT step THEN
    AdjustAutoSpeed( nPages);
  END;
END MoveLeftRight; (* procedure *)


PROCEDURE PageLeftRight( nPages : INTEGER) : BOOLEAN;
BEGIN
  MoveLeftRight( nPages, FALSE);
  RETURN TRUE;
END PageLeftRight; (* procedure *)


PROCEDURE StepLeftRight( nn : INTEGER) : BOOLEAN;
BEGIN
  MoveLeftRight( nn, TRUE);
  RETURN TRUE;
END StepLeftRight; (* procedure *)


PROCEDURE TogglePageLine( dum : INTEGER) : BOOLEAN;
BEGIN
  IF stepCount # 0 THEN
    pageLineOn := NOT pageLineOn;
    restartScreen := TRUE;
  ELSE
    PassError.Beep;
  END;
  RETURN TRUE;
END TogglePageLine; (* procedure *)


PROCEDURE ToggleMark( dum : INTEGER) : BOOLEAN;
BEGIN
  IF MHChunkIsMarked(dum) THEN
    PDDMarks.UnmarkThisChunk( firstDispChunk)
  ELSE
    PDDMarks.MarkThisChunk( firstDispChunk)
  END;
 RETURN TRUE;
END ToggleMark;



PROCEDURE JumpToChunk( newChunk : PassTypes.ChunkNumber);
BEGIN
  stepCount := 0;
  IF newChunk < FirstChunk THEN
    firstDispChunk := FirstChunk;
  ELSIF newChunk < maxFirst THEN
    firstDispChunk := newChunk;
    stepCount :=
      VAL(CARDINAL, (firstDispChunk-FirstChunk) MOD chunksPerPageLong);
  ELSE
    firstDispChunk := maxFirst;
  END;
  CheckForNewScorePage;
  restartScreen := TRUE;
END JumpToChunk; (* procedure *)


PROCEDURE DoExport;
  (* Export exportCount pages *)
  (**** If we are only exporting one channel, but many pages, this
   ***  will be very inefficient. But we'd need to improve PDDBuffers
   ***  to prevent unnecessary data reading on the other channels.
  *)

  VAR
    exportOK, keyStruck : BOOLEAN;
    chunkNum : PassTypes.ChunkNumber;
    count : CARDINAL;
    addr : SYSTEM.ADDRESS;
    dumBool : BOOLEAN;
    firstChan, lastChan, montChan, digChan : CARDINAL;
    numStr1, numStr2 : ARRAY [0..5] OF CHAR;
    prompt : ARRAY [0..100] OF CHAR;
    pageCount, pageIndex : INTEGER;
    alreadyUsed : ARRAY PassTypes.ChannelRange OF BOOLEAN;

BEGIN
  pageCount := exportCount;
  exportCount := 0;
  IF whichChan = DigScope.NoChannel THEN
    DigScope.OscClearScreen;   (* doesn't remove axes, labels, etc. *)
    firstChan := ScopMontage.MinMontChan;
    lastChan  := DigScope.ReportLastChan();
  ELSE
    DigScope.OscClearCurrentChan;
    firstChan := whichChan;
    lastChan  := firstChan;
  END;
  exportOK  := TRUE;
  keyStruck := FALSE;
  chunkNum := firstDispChunk;
  FOR pageIndex := 1 TO pageCount DO
    IF NOT exportOK OR (chunkNum > maxChunk) THEN
      RETURN;
    END;
    StrConv.CardinalToStr( CARDINAL(pageIndex), 1, numStr1);

    FOR count := 1 TO chunksPerPage DO
      LowLevel.Fill( SYSTEM.ADR(alreadyUsed), SYSTEM.SIZE(alreadyUsed), 0c);
      StrConv.CardinalToStr( count, 1, numStr2);
      StrEdit2.Concat4(
  "Exporting digitized data. Press any key to interrupt. Page/chunk count: ",
        numStr1, "/ ", numStr2, prompt);
      DTMonText.PromptMessage( prompt);
      dumBool := PDDBuffers.LockChunk(chunkNum, addr);
      FOR montChan := firstChan TO lastChan DO
        IF KeyProcess.KeyStruck() THEN
          PassError.Beep;
          exportOK := FALSE;
        END;
        digChan := DigScope.DigChanNum(montChan);
        IF NOT alreadyUsed[digChan] THEN
          alreadyUsed[digChan] := TRUE; (* don't export same chan twice *)
          (* after the first error, no more exporting: *)
          exportOK :=
            exportOK AND PDDExport.ExportChunk( digChan, chunkNum, addr);
        END; (* if NOT *)
      END;
      IF pageIndex = 1 THEN
        DigScope.NextChunkNumber( firstDispChunk); (* added 8/10/97 *)
        DigScope.OscDisplayChunk( addr, firstChan, lastChan, outOfBounds);
      END;
      PDDBuffers.UnlockChunk;
      INC(chunkNum);
    END; (* for count *)
  END; (* for pageIndex *)
END DoExport; (* procedure *)


(* The following internal message handlers (i.e. not invoked directly
  by user in menu) are called in PDDMenus
  when information is needed (especially to vary
  menu presentation) about the status of the scoring etc data here.
*)

PROCEDURE MHChunkIsMarked( dum : INTEGER) : BOOLEAN;
BEGIN
  RETURN PDDMarks.ThisChunkIsMarked( firstDispChunk);
END MHChunkIsMarked;


PROCEDURE MHAutoIsOn( dum : INTEGER) : BOOLEAN;
BEGIN
  RETURN lookAhead.strategy # PDDBuffers.MoveManual;
END MHAutoIsOn;


PROCEDURE MHProtected( dum : INTEGER) : BOOLEAN;
BEGIN
  RETURN protected;
END MHProtected;


PROCEDURE MHAllowEdit( dum : INTEGER) : BOOLEAN;
BEGIN
  RETURN scoreFileOpen AND NOT protected AND
    oneScoredPageOnScreen AND (lookAhead.strategy = PDDBuffers.MoveManual);
END MHAllowEdit;


PROCEDURE MHIsFileOpen( dum : INTEGER) : BOOLEAN;
BEGIN
  RETURN scoreFileOpen;
END MHIsFileOpen;


(* The following procs, prefixed MH, are MenuMessage Handlers. They
  are called from within the key process, which is transferred to periodically
  within proc PDDMenus.CheckMenus, called from InteractiveDisplay.
  Only in these MH procs is it legal to request keyboard entry from the user,
  which is done through calling the keyboard entry procs in DigScope (which
  ultimately get their keyboard input from module KeyProcess.)
*)

PROCEDURE MHToggleProtect( dum : INTEGER) : BOOLEAN;
BEGIN
  protected := NOT protected;
  RETURN protected;
END MHToggleProtect;


PROCEDURE MHSave(dum : INTEGER) : BOOLEAN;
BEGIN
  IF scoreFileOpen THEN
    PutScoredPage;             (* in case this page has been edited. *)
    PDDMulti.Save;
    askSaveWhenSwitch := TRUE;
    GetScoredPage;             (* because it will now be marked not changed. *)
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHSave;


PROCEDURE ConfirmSave() : BOOLEAN;
  (* If save is possible, ask the user whether to save. If yes, do it
    and return true. Else return false.
  *)
BEGIN
  IF scoreFileOpen THEN
    IF PDDMulti.IsSaveDesired() THEN
      RETURN MHSave(0);
    END;
    PDDScore.ResetUnsavedTime( scoredRec);
  END;
  RETURN FALSE;
END ConfirmSave;


PROCEDURE MHSaveReminder( dum : INTEGER) : BOOLEAN;
  (* Ask user to confirm save if long time since last change/save/query.  *)
BEGIN
  RETURN (NOT scoreFileOpen) OR
    ( (PDDScore.MinutesUnsaved( scoredRec) > saveReminderTime) AND
      ConfirmSave()
    );
END MHSaveReminder;


PROCEDURE MHConfirmQuit( dum : INTEGER) : BOOLEAN;
  (* Give user a chance to save unsaved scoring. *)
  (* Sets quitConfirmed and return TRUE if user is really ready to quit. *)
  VAR
    dumbool : BOOLEAN;
BEGIN
  PutScoredPage;             (* in case this page has been edited. *)
  dumbool := ConfirmSave();
  PDDMulti.ConfirmSaveAllFiles;
  quitConfirmed :=
    DTMonText.YesOrNo( "Are you sure you want to quit visual scoring");
  RETURN quitConfirmed;
END MHConfirmQuit; (* procedure *)


PROCEDURE MHGetNewTimecode( dum : INTEGER) : BOOLEAN;
  VAR
    timeCode : CARDINAL;
BEGIN
  IF NOT DTimeCode.TCI.Generating THEN
    (**** Jump to decoded TC is not implemented yet. Would need to prescan. *)
    PassError.Beep;
    RETURN FALSE;
  END;

  timeCode := MAX(CARDINAL);
  IF DTMonText.ReadCardinal(
  "Jump to data beginning at the end of which time code? ", timeCode, 4) THEN
    JumpToChunk( ConvSecToChunk(
        Numbers2.FloatLongInt(DTimeQuery.TimeSecAtCode(timeCode))) );
  END;
  RETURN TRUE;
END MHGetNewTimecode;


PROCEDURE MHGetNewMinute( dum : INTEGER) : BOOLEAN;
  VAR
    minute : CARDINAL;
BEGIN
  minute := MAX(CARDINAL);
  IF DTMonText.ReadCardinal("Jump to which minute of record? ", minute, 4) THEN
    JumpToChunk( ConvMinToChunk( minute) );
  END;
  RETURN TRUE;
END MHGetNewMinute;


PROCEDURE MHGetNewHour( dum : INTEGER) : BOOLEAN;
  VAR
    hour : REAL;
BEGIN
  hour := -1.0;
  IF DTMonText.ReadReal("Jump to which hour of record (decimal nnn.nn)? ",
                       hour, 6,2)
  THEN
    JumpToChunk( ConvSecToChunk( hour * 3600.0 + FLOAT(widthSecs DIV 2)) );
    AlignDisplayAtPage;
  END;
  RETURN TRUE;
END MHGetNewHour;


PROCEDURE JumpToPage( pageNum : PDDScore.PageNumber);
BEGIN (* procedure JumpToPage *)
  JumpToChunk( ConvPageToChunk( pageNum) );
END JumpToPage; (* procedure *)


PROCEDURE MHGetNewPage( dum : INTEGER) : BOOLEAN;
  VAR
    pageNum : PDDScore.PageNumber;
BEGIN
  pageNum := MAX(PDDScore.PageNumber);
  IF DTMonText.ReadCardinal("Jump to which page of record? ", pageNum, 5) THEN
    JumpToPage( pageNum);
  END;
  RETURN TRUE;
END MHGetNewPage;


PROCEDURE MHEditPage( whichField : INTEGER) : BOOLEAN;
  (* Returns false if edit was cancelled, true otherwise. *)
BEGIN
  CASE
    PDDScEdit.EditField( currentPage, VAL(PDDTypes.ScoreFieldType,whichField))
  OF
      PDDScEdit.Cancel:
        RETURN FALSE;
    | PDDScEdit.NoChange :
        RETURN TRUE;
    | PDDScEdit.Change   :
        currentPageWasEdited := TRUE;
        rewriteScoring := TRUE;
        RETURN TRUE;
    | PDDScEdit.Confirm :
        IF VAL(PDDTypes.ScoreFieldType,whichField) # PDDTypes.Stage THEN
          HALT;              (* Confirm only defined for edit stage now. *)
        END;
        RETURN MHConfirmScore( 0) OR TRUE;
  END; (* case *)
END MHEditPage;


PROCEDURE MHConfirmScore( dum : INTEGER) : BOOLEAN;
  (* Indicates that page's scoring is not tentative; move on to next page. *)
  VAR
    staged : BOOLEAN;
BEGIN
  IF PDDScore.ConfirmPageScore( currentPage, staged) THEN
    currentPageWasEdited := TRUE;
  END;
  IF staged THEN
    RETURN PageLeftRight( 1);
  ELSE
    PassError.Beep;
    RETURN FALSE;
  END;
END MHConfirmScore;


PROCEDURE MHCalcCycles( dum : INTEGER) : BOOLEAN;
BEGIN
  PutScoredPage;
  IF NOT PDDScore.ComputeCycles( scoredRec) THEN
    PassError.Beep;
    RETURN FALSE;
  END;
  GetScoredPage;
  RETURN TRUE;
END MHCalcCycles;


PROCEDURE MHFindWhat( whichField : INTEGER) : BOOLEAN;
  (* Step 1 of Find. Gets search string from user. *)
BEGIN
  IF NOT scoreFileOpen THEN
    RETURN FALSE;
  END;
  RETURN PDDScFind.FindWhat( VAL( PDDTypes.ScoreFieldType, whichField));
END MHFindWhat;


PROCEDURE MHFindWhere( findWhere : INTEGER) : BOOLEAN;
  (* Step 2 of Find. Actually searches and jumps to page, using
    field and string entered in MHFindWhat, and findWhere,
    whose value is the ORD of a SearchWhere enum value.
  *)
  VAR
    foundPage : PDDScore.PageNumber;
BEGIN
  PutScoredPage;             (* in case this page has been edited. *)
  IF scoreFileOpen AND
     PDDScFind.FindWhere( scoredRec, VAL( PDDScFind.SearchWhere, findWhere),
                          pageNumberNow, lastPageOfRecord, foundPage)
     AND (foundPage <= lastPageOfRecord)
  THEN
    JumpToPage( foundPage);
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHFindWhere;


PROCEDURE MHFindMark( findWhere : INTEGER) : BOOLEAN;
  (* Value of findWhere should be the ORD of a SearchWhere enum value. *)
  VAR
    firstChunk, nextChunk : PassTypes.ChunkNumber;
    direction : PDDMarks.ForwardOrBackward;
BEGIN
  CASE VAL( PDDScFind.SearchWhere, findWhere) OF
      PDDScFind.SearchNext  :
                firstChunk := firstDispChunk; direction:= PDDMarks.Forward;
    | PDDScFind.SearchPrev  :
                firstChunk := firstDispChunk; direction:= PDDMarks.Backward;
    | PDDScFind.SearchFirst :
                firstChunk := FirstChunk-1L;  direction:= PDDMarks.Forward;
    | PDDScFind.SearchLast  :
                firstChunk := maxChunk+1L;    direction:= PDDMarks.Backward;
  END;
  (* FindMark does not look in firstChunk itself. *)
  IF PDDMarks.FindMark( firstChunk, direction, nextChunk) THEN
    JumpToChunk( nextChunk);
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHFindMark;


PROCEDURE MHFindChange( findWhere : INTEGER) : BOOLEAN;
  (* Value of findWhere should be the ORD of a SearchWhere enum value. *)
  VAR
    firstPage, lastPage, foundPage : PDDScore.PageNumber;
BEGIN
  PutScoredPage;             (* in case this page has been edited. *)
  CASE VAL( PDDScFind.SearchWhere, findWhere) OF
      PDDScFind.SearchNext  :
        firstPage := pageNumberNow;           lastPage := lastPageOfRecord;
    | PDDScFind.SearchPrev  :
        firstPage := pageNumberNow;           lastPage := PDDScore.FirstPageNum;
    | PDDScFind.SearchFirst :
        firstPage := PDDScore.FirstPageNum-1; lastPage := lastPageOfRecord;
    | PDDScFind.SearchLast  :
        firstPage := lastPageOfRecord+1;      lastPage := PDDScore.FirstPageNum;
  END;
  (* SearchForChange does not look in firstPage itself. *)
  IF scoreFileOpen AND
    PDDScore.SearchForChange( scoredRec, firstPage, lastPage, foundPage)
  THEN
    JumpToPage( foundPage);
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHFindChange;


PROCEDURE MHFindLastEdit( dum : INTEGER) : BOOLEAN;
  (* jumps to page of last edit (retains any changes pending on current page).*)
  VAR
    pageNum : PDDScore.PageNumber;
BEGIN
  IF scoreFileOpen AND PDDScore.PageOfRecentChange( scoredRec, pageNum) THEN
    JumpToPage(pageNum);
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHFindLastEdit;


PROCEDURE MHToggleAuto( dum : INTEGER) : BOOLEAN;
BEGIN
  ToggleAuto;
  RETURN TRUE;
END MHToggleAuto; (* procedure *)


PROCEDURE MHEdUndo( dum : INTEGER) : BOOLEAN;
BEGIN
  PutScoredPage;
  IF scoreFileOpen AND PDDScore.Undo( scoredRec, pageNumberNow ) THEN
    GetScoredPage;
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHEdUndo;


PROCEDURE MHEdRevert( dum : INTEGER) : BOOLEAN;
BEGIN
  PutScoredPage;
  IF scoreFileOpen AND PDDScore.Revert( scoredRec, pageNumberNow ) THEN
    GetScoredPage;
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHEdRevert;


PROCEDURE GetScoreFileInfo;
  (* A few toggles: (protected and askSaveWhenSwitch) are re-established
    whenever a different score file becomes current (open or switch).

    1. In general, a record is not automatically protected against editing,
    but it will be automatically protected if the first page comment includes
    the chars "FINAL", and there are no unsaved changes in the record.

    2. In general, when you switch away from a record, you will be asked
    if you want to save. However if it already had unsaved changes when
    you switched to it, and it hasn't been saved in the meantime, you
    will not be asked.

  *)
  VAR
    description : ARRAY [0..200] OF CHAR;
    prevSubjSeqNum : CARDINAL;
BEGIN
  prevSubjSeqNum := subjSeqNum;
  scoreFileOpen := PDDMulti.GetScoreFileInfo( scoredRec, subjectLabel,
                                subjSeqNum, scoreCode, scoreFileName);
  protected         := FALSE;
  askSaveWhenSwitch := TRUE;

  IF scoreFileOpen  THEN
    IF PDDScore.NumberChangedPages( scoredRec) = 0 THEN
      PDDScore.GetDescription( scoredRec, description);
      protected := PosUtils.Present( AutoProtectString, description);
    ELSE
      askSaveWhenSwitch := FALSE;
    END;
  END;
  GetScoredPage;             (* checks scoreFileOpen. *)
  IF subjSeqNum # prevSubjSeqNum THEN
    (* need to redisplay the entire screen; different active subject. *)
    DigScope.NotifyNewSubjSeq( subjSeqNum);
    DTMonAction.Status := DTMonAction.StartDisplay; (* must redraw screen. *)
(*    restartScreen := TRUE;*)
  END;
END GetScoreFileInfo;


PROCEDURE MHSaveAs( dum : INTEGER) : BOOLEAN;
  (* For the current subject, save the current record in a new file. *)
BEGIN
  IF scoreFileOpen THEN
    PutScoredPage;             (* in case this page has been edited. *)
    IF PDDMulti.SaveAs() THEN
      GetScoreFileInfo;
    END;
    GetScoredPage;             (* because it will now be marked not changed. *)
    RETURN TRUE;
  END;
  PassError.Beep;
  RETURN FALSE;
END MHSaveAs;


(* The following procvar type  is used only in PossibleScoreFileSwitch,
   which eliminates redundancy in many similar calls to PDDMulti procs.
*)
TYPE                         (* used only in PossibleScoreFileSwitch: *)
  BoolProc = PROCEDURE() : BOOLEAN;

PROCEDURE PossibleScoreFileSwitch( bp : BoolProc) : BOOLEAN;
  (* Note about use of askSaveWhenSwitch: The first time we leave a record,
    or consider leaving it, and there are unsaved changes, we will be asked.
    After that, we will not be asked. Howevever if we save and then make
    more changes, we will again be asked the next time we try to leave.
  *)
  VAR
    dumbool : BOOLEAN;
BEGIN
  PutScoredPage;             (* in case this page has been edited. *)
  IF askSaveWhenSwitch  THEN
    askSaveWhenSwitch := FALSE;
    dumbool := ConfirmSave();  (* if save, will set askSaveWhenSwitch true. *)
  END;
  IF bp() THEN
    GetScoreFileInfo;          (* will set askSaveWhenSwitch, depending... *)
    RETURN TRUE;
  END;
  RETURN FALSE;
END PossibleScoreFileSwitch;


PROCEDURE MHChangeSubj( dum : INTEGER) : BOOLEAN;
  (* Change the current subject. If scoring record is open and selected
    for this subject, use it. Otherwise, let user open or create new record.
  *)
BEGIN
  RETURN PossibleScoreFileSwitch( PDDMulti.ChangeSubject);
END MHChangeSubj;


PROCEDURE MHChangeFile( dum : INTEGER) : BOOLEAN;
  (* Change the current subject. If scoring record is open and selected
    for this subject, use it. Otherwise, let user open or create new record.
  *)
BEGIN
  RETURN PossibleScoreFileSwitch( PDDMulti.ChangeScoreFile);
END MHChangeFile;


PROCEDURE MHOpenFile( dum : INTEGER) : BOOLEAN;
  (* For the current subject, open an existing scoring record or file. *)
BEGIN
  RETURN PossibleScoreFileSwitch( PDDMulti.OpenScoreFile);
END MHOpenFile;


PROCEDURE MHNewFile( dum : INTEGER) : BOOLEAN;
  (* For the current subject, create a new unnamed (???) scoring record *)
BEGIN
  RETURN PossibleScoreFileSwitch( PDDMulti.NewScoreFile);
END MHNewFile;


PROCEDURE MHPickFile( dum : INTEGER) : BOOLEAN;
  (* Show the user a list of opened files, from which one can be picked. *)
BEGIN
  RETURN PossibleScoreFileSwitch( PDDMulti.PickFromOpenScoreFiles);
END MHPickFile;


PROCEDURE MHCloseFile( dum : INTEGER) : BOOLEAN;
  (* Close current file, and switch to a new file if any. *)
BEGIN
  RETURN PossibleScoreFileSwitch( PDDMulti.CloseScoreFile);
END MHCloseFile;


PROCEDURE MHExport( count : INTEGER) : BOOLEAN;
BEGIN
  exportCount := count;
  RETURN TRUE;
END MHExport;


PROCEDURE MHClearScreenPlease( dum : INTEGER) : BOOLEAN;
  (**** Note name is misleading. Called from key process.
   *** Causes screen to be fully redrawn, when keyprocess
   *** switches back to main process.
  *)
BEGIN
  waitForFullRefresh := TRUE;
  RETURN TRUE;
END MHClearScreenPlease;


PROCEDURE MHTimeTicks( setToDefault : INTEGER) : BOOLEAN;
  (* If setToDefault # 0, then set interval between gross ticks
    to default value of 20% of scoring page width (if >=2)
    Otherwise, let user set value.
  *)
  CONST
    MinSpacing = 2;
  VAR
    userEntry : BOOLEAN;
    verticalSpacing : CARDINAL;
BEGIN
  verticalSpacing :=
    Numbers.Max( MinSpacing, ScopMontage.SCM.panelWidthSecs DIV 5);
  userEntry := setToDefault = 0;
  LOOP
    IF userEntry AND NOT DTMonText.ReadCardinal(
     "Enter new spacing (2 seconds or more) between gross vertical gridlines: ",
     verticalSpacing, 2)
    THEN
      EXIT;
    END;
    IF userEntry AND (verticalSpacing < MinSpacing) THEN
      PassError.Beep;        (* and loop again. *)
    ELSE
      DigScope.SpecifyGrossGrid( verticalSpacing);
      restartScreen := TRUE;
      EXIT;
    END;
  END; (* loop  *)
  RETURN TRUE;
END MHTimeTicks;


PROCEDURE MHDelayBeforeNextKeystroke( delay : INTEGER) : BOOLEAN;
BEGIN
  delayPending := delay;
  RETURN TRUE;
END MHDelayBeforeNextKeystroke;



PROCEDURE RegisterMenuHandlers;
  (* Notify module PDDMenus of all the Menu Message Handlers, one proc
     for each possible menu events that may require client (i.e. PDDMain)
     intervention.
  *)
  PROCEDURE RH( mm : PDDMenus.MenuMessage; hand : PDDMenus.MsgHandler);
  BEGIN
    PDDMenus.RegisterHandler( mm, hand);
  END RH; (* procedure *)
BEGIN (* procedure RegisterMenuHandlers *)
  RH( PDDMenus.MMMovePage,     PageLeftRight);
  RH( PDDMenus.MMMoveSmall,    StepLeftRight);

  RH( PDDMenus.MMEditPage,     MHEditPage);
  RH( PDDMenus.MMEdUndo,       MHEdUndo);
  RH( PDDMenus.MMEdRevert,     MHEdRevert);
  RH( PDDMenus.MMConfirmScore, MHConfirmScore);
  RH( PDDMenus.MMCalcCycles,   MHCalcCycles);

  RH( PDDMenus.MMFindWhat,     MHFindWhat);
  RH( PDDMenus.MMFindWhere,    MHFindWhere);
  RH( PDDMenus.MMFindLastEdit, MHFindLastEdit);
  RH( PDDMenus.MMFindMark,     MHFindMark);
  RH( PDDMenus.MMFindChange,   MHFindChange);

  RH( PDDMenus.MMTogMark,      ToggleMark);
  RH( PDDMenus.MMTogAuto,      MHToggleAuto);
  RH( PDDMenus.MMTogPgLine,    TogglePageLine);
  RH( PDDMenus.MMToggleProtect,MHToggleProtect);
  RH( PDDMenus.MMTimeTicks,    MHTimeTicks);

  RH( PDDMenus.MMJumpPage,     MHGetNewPage);
  RH( PDDMenus.MMJumpTimecode, MHGetNewTimecode);
  RH( PDDMenus.MMJumpHour,     MHGetNewHour);
  RH( PDDMenus.MMJumpMinute,   MHGetNewMinute);

  RH( PDDMenus.MMSave,         MHSave);
  RH( PDDMenus.MMSaveAs,       MHSaveAs);
  RH( PDDMenus.MMOpenFile,     MHOpenFile);
  RH( PDDMenus.MMNewFile,      MHNewFile);
  RH( PDDMenus.MMPickFile,     MHPickFile);
  RH( PDDMenus.MMCloseFile,    MHCloseFile);
  RH( PDDMenus.MMChangeFile,   MHChangeFile);
  RH( PDDMenus.MMChangeSubj,   MHChangeSubj);

  RH( PDDMenus.MMQuit,         MHConfirmQuit);
  RH( PDDMenus.MMExport,       MHExport);
  RH( PDDMenus.MMSaveReminder, MHSaveReminder);
  RH( PDDMenus.MMClearScreenPlease, MHClearScreenPlease);
  RH( PDDMenus.MMDelayBeforeNextKeystroke, MHDelayBeforeNextKeystroke);

  RH( PDDMenus.IMAllowEdit,    MHAllowEdit);
  RH( PDDMenus.IMAutoIsOn,     MHAutoIsOn);
  RH( PDDMenus.IMChunkIsMarked,MHChunkIsMarked);
  RH( PDDMenus.IMProtected,    MHProtected);
  RH( PDDMenus.IMIsFileOpen,   MHIsFileOpen);
END RegisterMenuHandlers; (* procedure *)



PROCEDURE ProcessStatus;
  (* Calls CheckMonitor to process the standard Status values from
    DTMonKey. This does such things as adjust widths, heights, etc.
    If appropriate, it will have cleared the screen and redrawn axes,
    signalling this by setting restartScreen TRUE, but it will not have
    displayed any data.

    If we already knew that we needed to redraw the screen, but
    CheckMonitor did not do it, then we clear the screen here.
    Status will usually be Display on return, but it may be ChannelTweaked,
    in which case the screen will not have been cleared.

    May affect the following module globals:
      - widthSecs and all related vars (including re-aligning page).
      - whichChan.
      - restartScreen and/or restartCurrentChan.
  *)
  VAR
    screenCleared : BOOLEAN;
    dumBool : BOOLEAN;
    tolerance : CARDINAL;
    newWidth : CARDINAL;
    chanNow  : CARDINAL;

BEGIN (* procedure ProcessStatus *)
  dumBool := DTMonAction.CheckMonitor( screenCleared);
  IF    (DTMonAction.Status = DTMonAction.PrintScreen)
     OR (DTMonAction.Status = DTMonAction.SaveScreen)
  THEN
    waitForFullRefresh := TRUE;
  END;
  (* Check for and process change in width *)
  newWidth := DigScope.ReportCurrentWidth();
  IF newWidth # widthSecs THEN
    SetWidthVariables( newWidth);
    AlignDisplayAtPage;
  END;

  (* Check for and process change in current channel *)
  chanNow := DigScope.ReportCurrentChannel();
  IF restartCurrentChan AND (chanNow # whichChan) THEN
    (* The channel that still needed redrawing is no longer current *)
    restartScreen := TRUE;
  END;
  whichChan := chanNow;

  IF DTMonAction.Status = DTMonAction.ChannelTweaked THEN
    restartCurrentChan := TRUE;     (* this will sometimes be irrelevant *)
    DTMonAction.Status  := DTMonAction.Display;
  END;

  tolerance := 0;    (* increase if there are vertical lines drawn. *)
  IF pageLineOn AND (stepCount # 0) THEN
    tolerance := 1;
  END;
  (* Note; the following test is deliberately separate from the similar *)
  (* one above, because restartCurrentChan may have changed in the interim. *)
  (* "outOfBounds" is to catch the rare situation when some signal is
     completely off limits so that the ChanIsClearable test line
     intersects no data. In that case, the whole screen gets cleared even if
     the current channel wasn't affected by it; not efficient, but rare.
   *)
  IF outOfBounds OR
    (restartCurrentChan AND NOT DigScope.ChanIsClearable( tolerance))
  THEN
    (* The channel that needs redrawing can't be cleared cleanly. *)
    restartScreen := TRUE;
  END;

  IF restartScreen AND NOT screenCleared THEN
    (* screen has not yet been cleared, but it needs to be. *)
    DigScope.OscClearScreen;
    screenCleared := TRUE;
  END;
  restartScreen := screenCleared;   (* may set restartScreen true *)
  IF screenCleared THEN
    outOfBounds := FALSE;
  END;
END ProcessStatus; (* procedure *)


PROCEDURE InteractiveDisplay;
  (* This proc is the top level runtime controller.
    On each loop, it will attempt to redraw the screen or appropriate portion
    of the screen (e.g. a channel which has been changed, or the remainder
    of the screen which was interrupted on a previous loop.)

    If this display is interrupted, we process the keystroke, and, in general,
    on the next loop continue displaying where we left off, providing the
    illusion of background display behind a live menu.

    If the display is not interrupted, then we call PDDBuffers.LookAhead
    to pre-fetch data for the next screens if possible.

    Is particularly sensitive to status of:
      - restartCurrentChan, which may be set true in proc ProcessStatus
          to request redraw of current channel only.
      - restartScreen, which is set true in many places to request total
          redraw, and of course overrides restartCurrentChan.
    Also uses:
     - rewriteScoring, which just pertains to the scoring label line.
  *)
  VAR
    dumCard : CARDINAL;
    interrupted : BOOLEAN;
    controlLabel  : ControlLabelType;
    lastRelChunkDone : CARDINAL; (* 0 if screen data is blank; otherwise gives
                                    # chunks drawn on all channels (though
                                    possibly erased on active channel). *)

BEGIN (* procedure InteractiveDisplay *)
  quitConfirmed  := FALSE;
  rewriteScoring := FALSE;
  REPEAT
    ProcessStatus;      (* on first loop, sets restartScreen TRUE. *)
    (* Display requested data, but stay receptive to keyboard interruptions. *)
    MakeControlLabel( controlLabel);
    DigScope.DrawOptionalLabel( controlLabel);

    IF rewriteScoring OR restartScreen THEN
      rewriteScoring := FALSE;
      IF scoreFileOpen AND oneScoredPageOnScreen THEN
        PDDScInfo.Display( currentPage, subjectLabel, scoreCode, scoreFileName);
      ELSE
        PDDScInfo.ClearDisplay( subjectLabel);
      END;
    END;
    IF restartScreen THEN
      restartCurrentChan := FALSE;     (* because all chans will be redrawn *)
      lastRelChunkDone := 0;
      restartScreen := FALSE;
      (* formerly, we only turned this off after at least one chunk was
         displayed without interruption, but I don't see any reason for this. *)
    END;

    interrupted := FALSE;
    IF restartCurrentChan THEN
      DigScope.OscClearCurrentChan;
      (* redraw the current channel, but only far enough to match the rest. *)
      interrupted :=
        DisplayPage(DisplayOneChan, 1, lastRelChunkDone) < lastRelChunkDone;
      restartCurrentChan := interrupted;
    END;

    IF NOT interrupted AND (lastRelChunkDone < chunksPerPage) THEN
      lastRelChunkDone :=
          DisplayPage(DisplayAllChans, lastRelChunkDone+1, chunksPerPage);
      interrupted := lastRelChunkDone < chunksPerPage;
    END;
    IF DTMonAction.Status = DTMonAction.PrintScreen THEN
      DigScope.TurnNoiseOff;
      PassPGraph.PrintScreen;
      DTMonAction.Status  := DTMonAction.Display;
    ELSIF DTMonAction.Status = DTMonAction.SaveScreen THEN
      PassSGraph.SaveScreen;
      DTMonAction.Status  := DTMonAction.Display;
    END;
    waitForFullRefresh := FALSE;       (* the wait is over. *)

    IF delayPending # 0 THEN
      Speaker.Delay( delayPending);
      delayPending := 0;
    END;
    DigScope.TurnNoiseOff;   (* in case alarm is turned on. *)
    IF NOT interrupted THEN
      lookAhead.startChunk := firstDispChunk;
      PDDBuffers.InitLookAhead( lookAhead);
      PDDBuffers.LookAhead;    (* until keystroke or auto-advance time out. *)
    END;
    IF NOT PDDMenus.CheckMenus() AND
       (lookAhead.strategy # PDDBuffers.MoveManual)
       (* 2/13/95: added check of strategy, because LookAhead may have
          been terminated asynchronously during critical error handling,
          and we don't want to assume that we are in auto mode just because
          there was no keystroke.
       *)
    THEN
      AutoNextPage;      (* no keyprocess activity, so auto timed out. *)
    END;
    IF exportCount # 0 THEN
      DoExport;
    END;
  UNTIL quitConfirmed;
END InteractiveDisplay; (* procedure *)



PROCEDURE Disposal;
  (* Clean up memory on exit. PDDMulti closes all scored files automatically. *)
BEGIN
  PDDScore.DisposePage( currentPage);
END Disposal; (* procedure *)


PROCEDURE BasicInit() : BOOLEAN;
  (* Everything here is general in the sense that it uses general modules
     that are used in Digi or Anal etc. Returns FALSE if can't init.
   *)
BEGIN
  (* We do this early because in standalone pgm, it may be the place
    where MainFrame is initialized, and we want that done early so that
    it will be disposed late (after final text mode switch).
    (May actually be irrelevant; this was changed experimentally.)
  *)
  ScrnUtl1.SetNormalColors( DspFiles.MainFrame);

  OvlTermProc.Init( staticMem, 15, 200, 20);
  OvlTermProc.Install(Disposal);

  (* Check that setup was completed; restore the setup specs. *)
  IF NOT (  DTConfig.Restore() AND DTChannels.Restore()
           (** AND (DTConfig.COI.AnalysisMode = DTConfig.ReadData) **)
           AND DTPanSpecs.Restore()  AND DTimeCode.Restore()
           AND ScopMontage.Restore()
           AND PDDParms.Restore() AND PDDParms.Validate()
         )
  THEN
    RETURN FALSE;
  END;
  (**** Set AnalysisMode just for the duration of the run; in particular, so
    *** That DTDigIO doesn't cream the dig files, thinking this to be a digi
    *** run when it isn't. If this was not already ReadData, then it means
    *** that either digi/anal has not yet been run, or it was only run in
    *** test mode. If it is just anal, then there's no problem scoring. If
    *** digi not yet run, or just run test, then we really shouldn't be
    *** scoring here, should we??
  *)
  DTConfig.COI.AnalysisMode := DTConfig.ReadData; (* just for PDD *)

  (* Set the default values for the logical connection between REM & EM *)
  PDDScEdit.REMNeedsEMCount( PDDParms.CYP.REMforcesEM);
  PDDScEdit.EMCountNeedsREM( PDDParms.CYP.onlyREMhasEM);

  (**** force the screen width to match the scoring page size. Is this wise? *)
  ScopMontage.SCM.panelWidthSecs := PDDParms.CYP.secsPerPage;

  VWindows.ClearScreen;
  PassError.PleaseWait1( "Initializing display");

  IF NOT DTDigIO.InitDigFiles() THEN
    RETURN FALSE;
  END;

  IF DTimeCode.TCI.Decoding THEN
    DTimeDecode.Init;
  END;
  RETURN TRUE;
END BasicInit; (* procedure *)



PROCEDURE PDDControl( (* vestigial *) overlaid : BOOLEAN );
  (* Off-line signal display top level procedure. *)
  VAR
    tempHandle : VStorage.MemHandle;
    dumbool : BOOLEAN;
  CONST
    KeepFromBuffers = 20000;

BEGIN
  PDDScore.SetPageNIL( currentPage);
  PDDScore.SetNightNIL( scoredRec);

  IF NOT BasicInit() THEN
    RETURN
  END;

  maxChunk := PDDBuffers.GetNumChunksAvail();
  IF NOT InitScoring() THEN
    RETURN;
  END;

  PDDMarks.RestoreMarkInfo;
  (* First do those initializations with inflexible memory requirements. *)

  (* To avoid KeyProcess freezeup and graphics screen: *)
  InitMonitor;

  (* Set the default size of measuring box number 1. Note this must
     follow InitMonitor, because of VGAGraphics cursor initialization. *)
  PDDBox.Init;
  dumbool:= PDDBox.SetBoxSize(1, PDDParms.CYP.boxWidth, PDDParms.CYP.boxHeight);

  PDDExport.Init;
  PDDStatus.Init;           (* note: needs ChanTemp. *)
  DTChannels.DisposeChanTemp;
    (* ChanTemp not needed after initing DTDigIO, Anal, and Monitor. *)
  IF NOT VStorage.AllocMem( tempHandle, KeepFromBuffers) THEN
    PassError.MemoryShortage( "PDD startup", TRUE);
  END;
  PDDBuffers.Init;
  VStorage.DeallocMem( tempHandle, KeepFromBuffers);

  delayPending := 0;
  exportCount  := 0;
  outOfBounds  := FALSE;
  RegisterMenuHandlers;
  PDDMenus.BeginMenus;
  SavePMD.Install;

  InteractiveDisplay;        (** ** This where it all happens, folks ** **)
  KeyProcess.EndKeyProcess;

  PassError.PleaseWait1( "Cleaning up after display");
  PDDMarks.SaveMarkInfo;
END PDDControl; (* procedure *)

END PDDMain. (* implementation module *)
(* CRC = 61586;108 07 29 15 42 48 *)
