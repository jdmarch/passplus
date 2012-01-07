IMPLEMENTATION MODULE SmooDisplay;
(*
Copyright (c) Delta Software, 1987-2004. All rights reserved.
System:	    All-night sleep data smoothing.
Last Edit:  January 26, 2004
Author:	    Jonathan March
Language:	  Logitech Modula-2

Description:
   Displays a labelled graph on the CRT screen, with user keystroke control.

Revision History:
  March 3-30, 1987 - first draft.
    DOS (so GetKey) does not recognize control-up or down. Change keys.
    Control-S is trapped by DOS - change to Alt H, R, and S.
  May 29, 1987 - yet another keyboard mapping. All scale on cursor keys.
    cntrl-left/right change XLow.
  May 31, 1987 - restore ability to redisplay without redefining.
    initialize Coordinated when NOT CanCoordinate.
    Move Beep to SmooErrors.
  June 5, 1987 - Dump screen to disk - new command.
  June 9, 1987 - SetMark, ClearMark, and in MakeLabel call DrawMark.
  June 10, 1987 - OriginalXInterval - for multiple x-axis label numbers.
  June 12, 1987 - Coordination should not alter toggles any more.
  August 21, 1987 - change declaration order of DisplayedGraphs[],
    because of compiler bug in version 2.99e.
  September 24, 1987 - cleanup per m2check.
  October 4, 1987 - replace GetKey with new KbdInput and BigSet.
  May 12, 1988 - replace XKey.keyname references with Key.keyname.
    PMI's BigSet renamed to BigSets.
  November 13, 1988 - typo correction only; more later.
  December 21, 1988 - JPI conversion. *** JPI/LT Break handlers incompatible.
    The order of procedures in modules ScreenDrawing is now jumbled, in
    order to avoid forward procedure declarations. Perhaps this moving around
    was unwise.
  March 24-26, 1989 - new: NoneToMany, and SetYNumericLabels, and consequent
    calls to SmooDraw.SetYNumericFormat and DrawYNumericLabels
    Also add CheckKeystroke, to prevent useless redrawing of screen.
    Also add initial scaling parameter for AddGraphToDisplay, and change
    ChangeScale to operate with a varying multiplier.
  February 16, 1990 - mbc.  Convert to Logitech.  FORWARD references
    commented out; EnableBreakCheck changed to EnableBreak, etc.
  March 11, 1990 - use KeyProcess.KeyStruck, not Keyboard.KeyPressed, which
    made larger .EXE, and thinks a command line is a pressed key.
    Use M2Strings and VStorage.
  March 20, 1990 - change default label format to CleanLabel, not FullLabel.
  March 22, 1990 - bug fix: call to Reallocate from DisplayDisplay uses wrong
    graph number; results in corruption. Also rename to ReallocateTraceInfo.
    Also: include term proc to deallocate trace arrays; don't allocate 20
    per window at start; rather, allocate as needed.
  July 9, 1990 - NoneToMany from XYGraphs.
  August 1, 1990 - mbc.  Change put in temporarily and removed.
  November 4, 1990 - remove unnecessary AssignStr call.
  December 11, 1990 - mbc.  Dump now prints screen; key is ALT-P.
  May 3, 1991 - replace Messages w/PassError.
  June 4, 1991 - make gain of traces individually adjustable, by moving
    relativeScale from Graph info to Trace info.

  February 10, 1992 - when doing vertical scaling, scale together all traces
    in a graph which are for same variable and same file. (Partial retreat
    from change of 6/4/91.)
  May 9, 1992 - correct proc MakeLabel for residuals; need negative y labels.
  May 10, 1992 - make some keystrokes more like signal monitoring: use +/-
    instead of horiz arrows, and horiz arrows instead of control-arrows.
    Rename key aliases SlideLeft and SlideRight to XLowUp and XLowDown, rsp.
    Use Break2 instead of Break. Don't import SmooError; temporarily bring
    Beep in here (later, to PassError). Poll keyboard for Break-check loop;
    crude, but better than non-functioning break handler!
  December 3, 1992 - use PosUtils.EqualVal, not CompareStr;
  December 12, 1992 - Use new PassError.DisplayCount/Msg, Beep.
  December 29, 1992 - use simpler new Break2 interface (one var, no procs).
  April 6-8, 1993 - call new ClearYLabels to fix bug when no coord, & hold.
    Avoid unnecessary redrawing from CycleTrace, and for TitleToggle.
    Eliminate mini-procs AddTrace and RedrawAllTraces for greater clarity.
    NOTE: Removing Coordination code (was already commented out) whose
    goal was to make different windows stay in synch.
    Simple color support; just linked to trace number.
    Add AddColor and SetTitle. Replace Real8 with REAL.
    In SetYNumericLabels, pass string, not imported type NoneToMany.
    Add K and L keystrokes to cycle colors for current trace.
    Put shorthand qualifiers in TraceDisplayInfo and GraphDisplayed types.
  October 13, 1993 - add /BLUE command line switch to change normal foreground
    color because of mysterious shimmering on TDS systems with black curves.
  March 14-15, 1994 - in proc MakeLabel, make Y-numeric labels, and Marks,
    the same color as the trace. (formerly were black). Also requires change
    to call of MakeLabel in proc RecolorOneTrace.
  March 16-19, 1994
    Add Grid toggle and grid color keystrokes.
    Allow explicit specification of Y-num-label density, also keyword VERYMANY.
    Make ChangeScale and ChangeWidth more robust by range-checking the
    multipliers.
    Qualify imports.
    Major surgery: completely new method for deciding what needs to be
    redrawn. Easier to change and improve. In the past, each proc that was
    invoked by a keystroke had to figure out what kind of redrawing to call,
    and there were numerous, difficult to distinguish, procs to do these
    different kinds.
    Now, each invoked procs just says what it has gotten dirty, and then there
    is a single redrawing proc which goes through redrawing what it needs to.
    Use these new techniques to make significant improvements in redrawing,
    so that windows and traces which don't need clearing/redrawing will
    more often leave well enough alone.
  March 19, 1994 - support LABEL Y(variable): changes in TraceDispInfoType,
    and procs ResetDisplay and DrawYAxisAndTicks. (To permit text labels
    on y-axis instead of numbers, for specified variables).
    Change DefaultCoordination to false.
  March 21, 1994 - add missing error message to proc SetYNumericLabels.
    Remove charValue param from proc SetMark: takes boolean variable now.
  March 22, 1994 - remove proc ClearMark, change proc SetMark to SetMarkLines.
    Change vicinity of call to proc DrawMark, using new TraceInfo format.
    (Was in proc DrawYAxisAndTicks, now in new proc DrawMark.)
    Fix old bug (old mark not cleared when should be): new enum DirtyMark,
    set in procs CycleTrace and CycleColor.
  March 23, 1994 - use LABEL variable(Y) instead of Y(variable).
  March 24-25, 1994 - default grid on. Don't end graphics mode when finished
    displaying: that should be up to the caller. So also include new
    (should be extracted) graphics mode proc WaitMsg instead of PassError
    wait messages while checking graphs.
    Change width scaler from sqrt(2) to 1.2 for more sensitivity.
  March 26, 1994 - support module KeyStuff, and add WaitAMoment (comma)
    command to wait for screen to draw, then delay half a second.
  December 5, 1994 - instead of constant divisor 2.0 in text, define new
    constant multiplier XYGraphsRangeScaler = 0.5.
    Also define new constant DefaultDisplayRange = 1.0, because we want
    to display full range, not half range, by default.
    Fix bug: if a meaningless key is hit during redraw, the redraw freezes
    until a meaningful key is hit. Solution: use AnyKeyNum instead of
    special GraphKeySet.
    Because we now have big scatterpoints, we must now always redraw window
    when toggling scatter on or off.
  December 14-15, 1994 - now can use PassError.PleaseWait in proc WaitMsg,
    because PassError now supports graphic mode. Call Help directly now,
    don't have to go through SmooDraw.
  December 16, 1994 - also check BreakHasHappened in proc KeyStruck.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  December 20, 1994 - change help display frame name.
  January 17-19, 1995 - add proc SetThickness, and include interactive
    control over point and line thickness (W, Q, AltW, AltQ keystrokes).
    New internal proc CycleTraceInfo, a generalization of old ToggleTraceInfo,
    can now also handle color, gridColor, pointThick, lineThick.
    Change in proc CycleTrace so we don't dirty the grid if it is the
    same size and color as the previous one.
    Change in grid dirty procedures so grid doesn't always get redrawn
    when x or y axis does.
  January 21-26, 1995 - KeyStuff.Get result must be capitalized before using.
    Add KeyStuff.Save and Restore so that BeginAgain will look the same as
    when we started. Add BeginAgainNoKey which does not include Restore.
  February 4, 1995 - support new mandatory param of DrawTrace, so slow
    traces can be interrupted before completing. Support Control-Left/Right.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo.
  February 6, 1995 - in GetDisplayKey, Ctrl-Break should have priority over
    KeyStuff'd keystrokes.
  February 27, 1995 - if BreakHasHappened during Dump (Print screen),
    redraw graph but don't end display.
  December 13-14, 1995 - fix bug in dirtying logic. When CycleTrace, then if
    the current trace is dirty, we need to dirty all traces. (Symptom was that
    if PgDn while drawing a held trace, then trace was interrupted, rightly,
    but never completed drawing.) This solution is a little too conservative.
  April 10, 1996 - add keystuff param to proc AddGraphToDisplay, then
    implement by prepending these keys to the explicit key stuffing.
    Add point thickness params for vertical traces to proc SetThickness,
    and default these to 7 and 5.
    Implement keystrokes 1-0 to go to trace 1-10,
    and Alt-1 to Alt-0 to go to window 1-10.
    Fix old bug in GetDisplayKey: would loop on stuffed "b" because only
    checked for "B".
  May 3-4, 1996 - Alt-C: cloud mode, finally!
    Move TitleLine into EMS (at some cost; small net gain).
  May 11, 1996 - increase MaxKeyStuff from 20 to 40.
  May 18, 1996 - cloud mode should not affect "vertical" graphs.
    Support multi-digit trace numbers.
  May 20-21, 1996 - add size param to proc AddGraphToDisplay, and use it
    in proc ResetDisplay. Also process keystuff (and size) in combine window.
    Uncoordinate "U" keystroke: makes window not be affected by coordination.
  May 27-30, 1996 - after print ("Dump"), check if screen is dirty (e.g.
    if printer was offline, message will have blotted screen).
  June 8, 1996 - after window-specific keystrokes, return to window 1.
  September 6, 1997 - ChangeWidth should restrict possible width more (it's
    getting out of workable range).
  September 19-20, 1997 - support nonzero Y origin for graphs. Main change is
    to add TD.origin field, and to replace TD.highValue field with TD.range.
    Don't switch to residuals for traces which don't have any.
    Ctrl-W (Windows) for temporary switch to text mode.
  July 16, 1999 - decrease MinMultiplier from 0.10 to 0.01 for greater
    sensitivity. When adjusting gain, adjust the same variable in all traces
    even if it's not from the same file (experimental).
    Add variID to record type TraceDispInfoType.
    In ResetDisplay, when a trace for the same var has almost the same range
      for 2 traces in the same window, adjust the relativeScale so the displays
      will match.
  June 24, 2002 - Support "F" and "Alt-F" interactive keystrokes, by adding
    TD.fillMissing, and fillMissing param to DrawTrace call.
	January 26, 2004 - support SaveScreen (Ctrl+S), rename DumpScreen to PrintScreen,
		Dump to print.
	January 27, 2004 - add Ctrl+P keystroke for PrintScreen (for now, keep old
		deprecated Alt+P.)
*)
IMPORT SYSTEM, RTSMain;
IMPORT KbdInput, StrConv, Key, M2Strings, PosUtils, VStorage, Speaker,
  DspFiles, ControlUtils, ScrnTypes, Numbers;
IMPORT KeyStuff;
IMPORT Numbers2, KeyProcess, XYGraphs, Break2, PassError, Colors, VGAGraphics,
  OvlTermProc;
IMPORT SmooArrays, SmooGraphs, SmooLabel, SmooFileDefs, SmooDraw, SmooVariables,
  SmooIdent, PassColor, SmoMenu1;

TYPE
  InfoArrayPosition = (HeldPos, ScatPos, ResidPos, GridPos, FillMissPos,
                       ColorPos, GridColorPos,
                       PointThickPos, LineThickPos);
  TinyCard = CHAR;
  TraceDispInfoType =
    RECORD  TD : RECORD
      lowValue  : REAL;  (* minimum value (= origin, in user units.) *)
      range     : REAL;  (* maximum value (relative to lowValue) displayable
                           when relativeScale = 1  (formerly called highValue) *)
      relativeScale : REAL; (* adjustment of data size before display,
                               init'd from GraphDisplayed.startingScale
                               and from origin. *)
      variID       : SmooVariables.Variable;
      origin      : CARDINAL; (* init'd from graph info. *)
      textYLabels : BOOLEAN; (* normally false; true for category variables. *)
      hasAMark    : BOOLEAN;
      CASE : BOOLEAN  OF
        TRUE:
          held      : BOOLEAN;         (* is trace held on screen? *)
          scattered : BOOLEAN;         (* are points of trace connected? *)
          residuals : BOOLEAN;         (* show residuals or smoothed data? *)
          gridOn    : BOOLEAN;         (* whether grid is showing. *)
          fillMiss  : TinyCard;         (* fill in around missing points? *)
          color     : TinyCard;        (* initially = trace num minus 1 *)
          gridColor : TinyCard;        (* index in GridColors. *)
          pointThick: TinyCard;        (* = point thickness minus 1 *)
          lineThick : TinyCard;        (* = line thickness minus 1 *)
        | FALSE:
          infoArray : ARRAY InfoArrayPosition OF TinyCard;
      END;
    END; END;
  TraceInfoArrayPtr = POINTER TO ARRAY [1..1000] OF TraceDispInfoType;

(* Array elements of size > 1 byte use whole words - system dependent *)
CONST
  TraceArrayElementSize = (SYSTEM.SIZE( TraceDispInfoType) +1) DIV 2 * 2;
  MaxNumColors = 15;
  MaxNumGridColors = 4;
  MaxNumWindows = XYGraphs.MaxNumWindows;
  FullScreenWindow = 0;       (* part of design of module XYGraphs. *)
  DefaultCoordination = FALSE;
  XYGraphsRangeScaler = 0.5; (* in XYGraphs half-range display is normal. *)
  DefaultDisplayRange = 1.0; (* but we want full-range to be normal *)
  MinThickness = 1;
  MaxKeyStuff = 40;  (* longest string of keystrokes per graph *)
  TitleLineLength = 100;
  MaxCardFloat = 65535.0;
  NumFillMissStates = 3; (* As implemented in XYGraphs. *)

CONST  (* constants relating to vertical rescaling. See proc ChangeScale *)
  StartingScaleMultiplier = 0.05;
  ScaleMultiplierChangeRatio = 1.5;
  MaxMultiplier = 10.0;  (* i.e. up to a factor of 1+ 10 = 11 *)
  MinMultiplier = 0.01; (* i.e. down to factor of 1.01; was 0.10 until 7/99 *)
  MaxRelativeScale = 1.0E20;
  MinRelativeScale = 1.0/MaxRelativeScale;

TYPE
  GraphDisplayed =
    RECORD GD : RECORD       (* shorthand *)
      thisGraph : SmooGraphs.Graph;
      nTraces : CARDINAL;          (* for convenience *)
      currentTraceNum : CARDINAL;  (* of current trace *)
      tracesAllocated : CARDINAL;  (* current size of traceDispInfo array *)
      traceDispInfo : TraceInfoArrayPtr;
      startingScale : REAL; (* starting value of relativeScale - all traces *)
      size : CARDINAL;       (* proportion of screen * MaxCard *)
      keystuff : ARRAY [0..MaxKeyStuff-1] OF CHAR;
      cloudMode : BOOLEAN;
      unCoordinated : BOOLEAN;
    END; END;
  TitleLineType = ARRAY [0..TitleLineLength] OF CHAR;

VAR
  NumGraphs : CARDINAL;       (* *** moved to first because compiler bug. *)
  DisplayedGraphs : ARRAY [1..MaxNumWindows] OF GraphDisplayed;
  TitleLineHandle : VStorage.MemHandle;
  titleInit : BOOLEAN;
  normalForeground : CARDINAL;
  ColorArray : ARRAY [0..MaxNumColors-1] OF CARDINAL; (* entry 0 always exists. *)
  GridColors : ARRAY [0..MaxNumGridColors-1] OF CARDINAL;
  NumColors : CARDINAL;      (* n entries used in Colors array. see AddColor *)
  NumGridColors : CARDINAL;  (* see AddGridColor. *)
  UserColors : BOOLEAN;      (* user colors are in Colors array. *)
  UserGridColors : BOOLEAN;
  MaxPointThickness, MaxLineThickness : CARDINAL;          (* 1+ *)
  DefaultPointThickness, DefaultLineThickness : TinyCard ; (* 0C+ *)
  DefaultVertPointThickness, DefaultVertLineThickness : TinyCard ; (* 0C+ *)

  OriginalXLow, OriginalXHigh : REAL;    (* extrema of x-values of display *)
  OriginalXInterval : REAL;  (* x-interval between numeric labels. *)
  YNumericWidth     : CARDINAL;   (* # digits permitted in Y numeric labels *)
  YNumericFrequency : XYGraphs.NoneToMany; (* frequency of  Y numeric labels *)
  YNumericExact     : CARDINAL; (* only relevant if YNumericFrequency = exact *)
  Combine       : BOOLEAN;    (* whether a Combine window is specified. *)
  (* the following form of Mark definition is a temporary measure, which
    permits only one form of marking at any one time. Marking is set to
    no marking, in module initialization. Marking is set up with procedure
    SetMark; the data for matching for marking is located when FetchGraph
    is called in DisplayDisplay initialization, and the actual marks are
    drawn in MakeLabel (with call to SmooDraw.DrawMark).
  *)
  MarkInfo :     (* info about *)
    RECORD
      lowLine   : CARDINAL;  (* actual line number to be marked. *)
      highLine  : CARDINAL;  (* actual line number to be marked. *)
    END;
  tempScaler : REAL;           (* for use by MultiplyScaleProc *)

PROCEDURE Beep();
  (* Make a warning beep *)
BEGIN
  PassError.Beep;
END Beep;


PROCEDURE AddColor( n : INTEGER) : BOOLEAN;
  (* Add color n to the list of standard colors. If n<0, clear the list, *)
  (* i.e. set to default color list, prepared to accept new colors. *)
  (* If there is a user error, the color list will be left unchanged. *)
  (* Assuming that it is first initialized with n<0, this proc will *)
  (* always leave NumColors > 0, and the corresponding elements in *)
  (* array Colors filled in. *)
BEGIN
  IF n < 0 THEN
    ColorArray[0] := normalForeground;    (* axes *)
    ColorArray[1] := normalForeground;    (* first trace *)
    ColorArray[2] := ORD( Colors.LightBlue);
    ColorArray[3] := ORD( Colors.LightRed);
    ColorArray[4] := ORD( Colors.Green);
    ColorArray[5] := ORD( Colors.LightMagenta);
    ColorArray[6] := ORD( Colors.Red);
    ColorArray[7] := ORD( Colors.Cyan);
    ColorArray[8] := ORD( Colors.Magenta);
    ColorArray[9] := ORD( Colors.LightGrey);
    NumColors := 10;
    UserColors := FALSE;
  ELSIF (n > 14) OR (NumColors >= MaxNumColors) THEN
    RETURN FALSE;
  ELSE
    IF NOT UserColors THEN
      NumColors  := 0;
      UserColors := TRUE;
    END;
    ColorArray[NumColors] := n;
    INC(NumColors);
  END;
  RETURN TRUE;
END AddColor;


PROCEDURE AddGridColor( n : INTEGER) : BOOLEAN;
  (* Add color n to the list of standard grid colors. If n<0, clear the list, *)
  (* i.e. set to default grid color list, prepared to accept new colors. *)
  (* If there is a user error, the grid color list will be left unchanged. *)
  (* Assuming that it is first initialized with n<0, this proc will *)
  (* always leave NumGridColors > 0, and the corresponding elements in *)
  (* array GridColors filled in. *)
BEGIN
  IF n < 0 THEN
    GridColors[0] :=  10;    (* l green  *)
    GridColors[1] :=  11;    (* l cyan *)
    GridColors[2] :=  14;    (* yellow *)
    NumGridColors := 3;
    UserGridColors := FALSE;
  ELSIF (n > 14) OR (NumGridColors >= MaxNumGridColors) THEN
    RETURN FALSE;
  ELSE
    IF NOT UserGridColors THEN
      NumGridColors  := 0;
      UserGridColors := TRUE;
    END;
    GridColors[NumGridColors] := n;
    INC(NumGridColors);
  END;
  RETURN TRUE;
END AddGridColor;


PROCEDURE CheckInitTitle;
BEGIN
  IF NOT titleInit THEN
    OvlTermProc.AllocateAutoHandle(
        TitleLineHandle, SYSTEM.SIZE(TitleLineType), "graph title");
    titleInit := TRUE;
    SetTitle("");
  END;
END CheckInitTitle;


PROCEDURE SetTitle( str : ARRAY OF CHAR);
  (* use the given text as the title of subsequent displays. *)
  VAR
    tempTitle : TitleLineType;
BEGIN
  CheckInitTitle;
  M2Strings.Assign( str, tempTitle);
  VStorage.WriteMem( TitleLineHandle, 0,
                     SYSTEM.ADR(tempTitle), SYSTEM.SIZE(tempTitle));
END SetTitle;


PROCEDURE NewDisplay();
  (* EXTERNAL PROCEDURE *)
  (* Re-initialize the display to contain no graphs. *)
BEGIN
  NumGraphs := 0;
  Combine   := FALSE;
END NewDisplay;


PROCEDURE AddGraphToDisplay
          ( VAR name     : ARRAY OF CHAR;  (* in - graph name, or "COMBINE" *)
            VAR keystuff : ARRAY OF CHAR;  (* in - keys to stuff in window *)
                scale    : REAL;           (* in - starting scale, for graph *)
                size     : REAL            (* in - size (out of 1), or 0 if auto *)
          )              : BOOLEAN;
  (* add a new window with a new graph (set of traces), to the display
    Or, "name" can be "COMBINE", meaning make a combined window.
    "scale" can be used to adjust the starting vertical scale for this
    graph. Bigger numbers result in bigger displays. (ignored for combine).
    Size, if nonzero (and must be < 1) is the % of the screen used by graph.
  *)
  (* EXTERNAL PROCEDURE *)
  VAR
    graf : SmooGraphs.Graph;

   PROCEDURE Err( str : ARRAY OF CHAR);
   BEGIN
      PassError.MessageBox3( str, ": error at ", name);
   END Err;

BEGIN
  IF NumGraphs = MaxNumWindows   THEN
    Err( "Too many windows specified");
  ELSIF Combine THEN
    Err( "'combine' may only be the last word");
  ELSIF PosUtils.EqualVal(name, "COMBINE") THEN
    Combine := TRUE;
    RETURN TRUE;
  ELSIF scale <= 0.0 THEN
    Err("Scale, if any, must be greater than zero");
  ELSIF (size < 0.0) OR (size >= 1.0) THEN
    Err("Size, if any, must be strictly between 0 and 1");
  ELSIF M2Strings.Length(keystuff) > MaxKeyStuff THEN
    Err("String of keystrokes is too long");
  ELSIF SmooGraphs.FindGraph( name, graf) THEN
    INC( NumGraphs);
    WITH DisplayedGraphs[ NumGraphs] DO
      GD.thisGraph := graf;
      GD.startingScale := scale;
      M2Strings.Assign( keystuff, GD.keystuff);
      GD.size := TRUNC(MaxCardFloat * size);
    END;
    RETURN TRUE;
  ELSE
    Err( "Only graph names and 'combine' allowed");
  END;
  (* if there was an error, clear graph so DisplayDisplay won't function. *)
  NumGraphs := 0;
  RETURN FALSE;
END AddGraphToDisplay;


PROCEDURE SetXRange( xLow, xHigh, xInterval : REAL) : BOOLEAN;
  (* EXTERNAL PROCEDURE *)
  (* specify the horizontal range of the graph in user's arbitrary units. *)
  (* xInterval is the desired spacing between x-axis labels. *)
BEGIN
  IF (xLow < 0.0) OR (xLow >= xHigh) THEN
    PassError.MessageBox1( "Time Range specified is negative or backwards");
    RETURN FALSE;
  END;
  IF xInterval < 0.0  THEN
    PassError.MessageBox1(
        "Time interval cannot be negative. Use zero for none");
  END;
  OriginalXHigh := xHigh;
  OriginalXLow  := xLow;
  OriginalXInterval := xInterval;
  RETURN TRUE;
END SetXRange;


PROCEDURE SetYNumericLabels
          ( nDigits          : CARDINAL;
            spacing          : ARRAY OF CHAR) : BOOLEAN;
  (* Specify the width of the left margin of displays, into which Y-axis *)
  (* numeric labels must be fit; also specify roughly how tightly spaced *)
  (* these labels should be. *)
  (* Returns FALSE if spacing is invalid. *)
  (* If nDigits is 0, there will be no change in width. *)
  (* If spacing is empty string, there will be no change in spacing. *)

  PROCEDURE SpacingIs( str : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    RETURN PosUtils.Equal( spacing, str);
  END SpacingIs;
BEGIN
  YNumericExact := 0;
  IF SpacingIs("NONE") THEN
    YNumericFrequency := XYGraphs.None;
  ELSIF SpacingIs("FEW") THEN
    YNumericFrequency := XYGraphs.Few;
  ELSIF SpacingIs("SOME") THEN
    YNumericFrequency := XYGraphs.Some;
  ELSIF SpacingIs("MANY") THEN
    YNumericFrequency := XYGraphs.Many;
  ELSIF SpacingIs("VERYMANY") THEN
    YNumericFrequency := XYGraphs.VeryMany;
  ELSIF NOT SpacingIs("") THEN
    IF StrConv.StrToCardinal( spacing, 0, YNumericExact) THEN
      YNumericFrequency := XYGraphs.RequestExact;
    ELSE
      PassError.MessageBox2( spacing,
      " is not a valid keyword in VERTICAL NUMBERING command");
      RETURN FALSE;
    END;
  END;
  IF nDigits # 0 THEN
    YNumericWidth := nDigits;
  END;
  RETURN TRUE;
END SetYNumericLabels;



PROCEDURE SetMarkLines( low, high : CARDINAL) : BOOLEAN;
  (* Defines which mark (lines high-low) will be drawn on graphs. *)
BEGIN
  IF (low> high)  THEN
    PassError.MessageBox1(
        "First mark line can't be greater than last mark line");
    RETURN FALSE;
  END;
  WITH MarkInfo DO
    lowLine := low;
    highLine:= high;
  END;
  RETURN TRUE;
END SetMarkLines;


PROCEDURE SetThickness( points, lines, vertPoints, vertLines : CARDINAL
                      ) : BOOLEAN;
  (* Define how thick scattergram points and lines, respectively, should be,
    for ordinary traces and for "vertical" traces, respectively.
  *)

  PROCEDURE ThickErr( which : ARRAY OF CHAR; nn : CARDINAL) : BOOLEAN;
    VAR
      numStr : ARRAY [0..2] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( nn, 1, numStr);
    PassError.MessageBox4( "Pen thickness for ", which,
                           " must be between 1 and ", numStr);
    RETURN FALSE;
  END ThickErr;

  PROCEDURE CheckPair
            (     points, lines        : CARDINAL;
              VAR pointOut, lineOut    : TinyCard
            )                          : BOOLEAN;
  BEGIN
    IF NOT Numbers.CardIsBetween( MinThickness, points, MaxPointThickness)
    THEN
      RETURN ThickErr( "points", MaxPointThickness);
    END;
    IF NOT Numbers.CardIsBetween( MinThickness, lines,  MaxLineThickness)
    THEN
      RETURN ThickErr( "lines", MaxLineThickness);
    END;
    pointOut := CHR(points-MinThickness);
    lineOut  := CHR(lines-MinThickness);
    RETURN TRUE;
  END CheckPair;

BEGIN
  RETURN CheckPair( points, lines,
                    DefaultPointThickness, DefaultLineThickness)
     AND CheckPair( vertPoints, vertLines,
                    DefaultVertPointThickness, DefaultVertLineThickness);
END SetThickness;




PROCEDURE ReallocateTraceInfo( graphnum, nAllocate : CARDINAL);
  (* For the specified window (graphnum), deallocate the existing array *)
  (* (if any) of trace info, and reallocate a (usually larger) *)
  (* array with nAllocate elements (unless =0) *)
  (* Note: there is no need to worry about saving the old info, because *)
  (* this is only done during setup of a display, before the trace info is *)
  (* initialized. Between display commands, these arrays exist but their *)
  (* contents are undefined. *)
BEGIN
  WITH DisplayedGraphs[ graphnum] DO
    IF GD.tracesAllocated > 0 THEN
      VStorage.DosDealloc( GD.traceDispInfo,
                           GD.tracesAllocated * TraceArrayElementSize);
    END;

    GD.tracesAllocated := nAllocate;

    IF nAllocate=0 THEN
      GD.traceDispInfo := NIL;
    ELSE
      VStorage.DosAlloc( GD.traceDispInfo, nAllocate * TraceArrayElementSize);
    END;
  END;
END ReallocateTraceInfo;


PROCEDURE DeallocateTraceArrays;
  (* Dispose of all the trace array memory. *)
  VAR
    g : CARDINAL;
BEGIN
  FOR g := 1 TO MaxNumWindows  DO
    ReallocateTraceInfo( g, 0);
  END;
END DeallocateTraceArrays;


PROCEDURE InitTraceArrays;
  (* No trace arrays allocated; they'll be allocated as needed. *)
  VAR
    g : CARDINAL;
BEGIN
  FOR g := 1 TO MaxNumWindows  DO
    WITH DisplayedGraphs[ g] DO
      GD.tracesAllocated := 0;
      GD.traceDispInfo   := NIL;
    END;
  END;
  RTSMain.InstallTermProc( DeallocateTraceArrays);
END InitTraceArrays;


PROCEDURE MultiplyScaleProc
          ( VAR currentTraceInfo       : SmooGraphs.TraceInfo; (* in *)
            VAR traceInfo              : SmooGraphs.TraceInfo; (* in *)
            VAR traceDispInfo          : TraceDispInfoType;    (* in/out *)
                matchVar, matchFile    : BOOLEAN               (* in *)
          );
  (* Used in ChangeScale, to be passed as a procvar to MatchEachTrace,
     which will call this for each trace in a graph, with "match" saying
     whether this trace is from the same variable and file as the current trace.
  *)
  VAR
    newScale : REAL;
BEGIN
  IF matchVar THEN
    WITH traceDispInfo DO
      newScale := TD.relativeScale * tempScaler;
      IF (newScale < MaxRelativeScale) AND (newScale > MinRelativeScale) THEN
        TD.relativeScale := newScale;
      END;
    END;
  END;
END MultiplyScaleProc;


PROCEDURE CloudProc
          ( VAR currentTraceInfo       : SmooGraphs.TraceInfo; (* in *)
            VAR traceInfo              : SmooGraphs.TraceInfo; (* in *)
            VAR traceDispInfo          : TraceDispInfoType;    (* in/out *)
                matchVar, matchFile    : BOOLEAN               (* in *)
          );
  (* Used in ChangeTrace, to be passed as a procvar to MatchEachTrace,
     which will call this for each trace in a graph, with "match" saying
     whether this trace is from the same variable.file as the current trace.
     Only affects raw non-vertical data: holds raw trace, IFF both match,
     and sets all raw traces to scattered.
  *)
BEGIN
  IF (traceInfo.source = traceInfo.result) AND NOT traceInfo.connectVertically
  THEN
    traceDispInfo.TD.held :=
      (matchVar AND matchFile) AND NOT currentTraceInfo.connectVertically;
    traceDispInfo.TD.scattered := TRUE;
  END;
END CloudProc;


TYPE
  MatchTraceProcVar =
      PROCEDURE( VAR SmooGraphs.TraceInfo, VAR SmooGraphs.TraceInfo,
                 VAR TraceDispInfoType, BOOLEAN, BOOLEAN);

PROCEDURE MatchEachTrace
          ( gn           : CARDINAL;
            matchproc    : MatchTraceProcVar
          );
  (* Call matchproc for each trace in the graph, saying whether it
    is for the same variable.file as is the current trace.
  *)
    VAR
      traceNum : CARDINAL;
      traceInfo1: SmooGraphs.TraceInfo;
      traceInfo2: SmooGraphs.TraceInfo;
      matchVar, matchFile    : BOOLEAN;
BEGIN
  WITH DisplayedGraphs[gn] DO
    SmooGraphs.GetTraceInfo( GD.thisGraph, GD.currentTraceNum, traceInfo1);
    FOR traceNum := 1 TO GD.nTraces DO
      IF traceNum = GD.currentTraceNum THEN
        traceInfo2 := traceInfo1;
        matchVar := TRUE;
        matchFile:= TRUE;
      ELSE
        SmooGraphs.GetTraceInfo( GD.thisGraph, traceNum, traceInfo2);
        matchVar  := (traceInfo1.variID = traceInfo2.variID);
        matchFile := (traceInfo1.fileID = traceInfo2.fileID);
      END;
      matchproc( traceInfo1, traceInfo2, GD.traceDispInfo^[traceNum],
                 matchVar, matchFile);
    END;
  END;
END MatchEachTrace;



PROCEDURE DisplayDisplay() : BOOLEAN;
  (* EXTERNAL PROCEDURE - MAIN WORKHORSE. *)
  (* actually does the display of all the graphs. *)
  (* Preparation required: NewDisplay must have been called, and then *)
  (* AddGraphToDisplay for each graph in display, and then for "combine" *)
  (* if desired. SetXRange must also have been called. *)
  VAR
    (* the following variables are initialized at start of DisplayDisplay: *)
    NumWindows    : [0..MaxNumWindows]; (* =NumGraphs, +1 if combined graph *)
    CombineWindow : CARDINAL; (* =NumWindows if Combine, else very high *)

    (* the following variables are initialized in ResetDisplay: *)
    CurrentWindow : [1..MaxNumWindows];
    XLow, XHigh   : REAL;        (* extrema of x-values of display *)
    XInterval     : REAL;        (* interval between x numeric labels. *)
    Zoomed        : BOOLEAN;     (* when one window fills the screen *)
    Coordinated   : BOOLEAN;     (* when all windows change together. *)
    LabelFormat   : SmooLabel.LabelFormatType; (* what type labels display? *)


 (* ------------------------------------------------------------------ *)
  MODULE ScreenDrawing;
    IMPORT M2Strings,
      SmooDraw, SmooLabel, SmooGraphs, SmooVariables;
    IMPORT
      LookupTextYLabel, KeyReady, TinyCard, MinThickness,
      (* variables: *)
      Coordinated, Zoomed, CurrentWindow, Combine, CombineWindow,
      NumWindows, NumGraphs, DisplayedGraphs, MarkInfo, LabelFormat,
      ColorArray, NumColors, MaxNumWindows, GridColors, FullScreenWindow;
    EXPORT
      DirtyParts, DirtSet, DirtSetOneTrace,
      NotifyDirty, NotifyDirtyTitle, NotifyDirtyGrid,
      WeMustClearWindow, WeMustClearScreen,
      NotifyDirtyCombineOneTrace, WeMustClearCombineWindow,
      SmartRedraw, OneDirtyTraceMakesAllDirty;

    (* SmartRedraw is the central procedure. It is called after every
      keystroke, and its job is to try to redraw only what is dirty.
      To accomplish this, we have procedures NotifyDirty etc: either for
      the current window, or for all windows, we can specify the
      graph components that have become dirty.
    *)
    TYPE
      DirtyParts =
        (* see proc SmartWindow for the effect of each of these: *)
        (DirtyXAxis, DirtyMark,
         DirtyYLabelArea, DirtyYAxisTicks, DirtyYAxisLabels, DirtyGrid,
         DirtyTitle, DirtyOneTrace, DirtyAllTraces, DirtyMustClear);
      DirtSet = SET OF DirtyParts;

    CONST
      DirtSetRedrawAll =
        DirtSet{  DirtyXAxis, DirtyMark,
                  DirtyYAxisTicks, DirtyYAxisLabels, DirtyGrid, DirtyTitle,
                  DirtyOneTrace, DirtyAllTraces};
      DirtSetClearAndRedraw = DirtSetRedrawAll + DirtSet{ DirtyMustClear};
      DirtSetEmpty = DirtSet{};
      DirtSetOneTrace = DirtSet{ DirtyOneTrace};


    VAR
      (* these keep track of what's been dirtied. Index is same as graph
        number, even when zoomed.
      *)
      windowDirty : ARRAY [1..MaxNumWindows] OF DirtSet;
      everythingDirty : BOOLEAN;

    (* ------------------------------------------------------------------ *)
    (* The following exported procs are to "dirtify" parts of the screen. *)

    PROCEDURE NotifyDirty( wn : CARDINAL; dirties : DirtSet);
      (* wn ranges from 1 to NumWindows (can be CombineWindow), not 0. *)
    BEGIN
      windowDirty[wn] := windowDirty[wn] + dirties;
    END NotifyDirty;


    PROCEDURE NotifyDirtyTitle( wn : CARDINAL);
    BEGIN
      NotifyDirty( wn, DirtSet{DirtyTitle});
    END NotifyDirtyTitle;


    PROCEDURE NotifyDirtyGrid( wn : CARDINAL);
      (* Note: "DirtyGrid" is only used to set the color; the grid itself
        is drawn when the X axis and YAxisTicks are drawn, which is why
        they are also dirtied here. DirtyOneTrace is set here so that the
        current trace will always be drawn on top of the grid.
      *)
    BEGIN
      NotifyDirty( wn,
            DirtSet{ DirtyXAxis, DirtyYAxisTicks, DirtyGrid, DirtyOneTrace});
    END NotifyDirtyGrid;


    PROCEDURE NotifyDirtyCombineOneTrace;
    BEGIN
      IF Combine THEN
        NotifyDirty( CombineWindow, DirtSetOneTrace);
      END;
    END NotifyDirtyCombineOneTrace; (* procedure *)


    PROCEDURE WeMustClearScreen;
    BEGIN
      everythingDirty := TRUE;
    END WeMustClearScreen;


    PROCEDURE WeMustClearWindow( wn : CARDINAL);
    BEGIN
      windowDirty[wn] := DirtSetClearAndRedraw;
      IF Zoomed AND (wn=CurrentWindow) THEN
        WeMustClearScreen;
      END;
    END WeMustClearWindow;


    PROCEDURE WeMustClearCombineWindow;
      (* if any *)
    BEGIN
      IF Combine THEN
        WeMustClearWindow(CombineWindow);
      END;
    END WeMustClearCombineWindow;


    PROCEDURE OneDirtyTraceMakesAllDirty( wn : CARDINAL);
      (* This is used when the current trace has changed, but the old
        current trace was dirty; the only way we can dirty it at present
        is to dirty all traces.
      *)
    BEGIN
      IF DirtyOneTrace IN windowDirty[wn] THEN
        NotifyDirty( wn, DirtSet{ DirtyAllTraces});
      END;
    END OneDirtyTraceMakesAllDirty;



    (* ------------------------------------------------------------------ *)
    (* The following procs specify colors, but do not draw anything. *)

    PROCEDURE SetColorForAxis;
    BEGIN
      SmooDraw.SetColor( ColorArray[0]);
    END SetColorForAxis;


    PROCEDURE SetColorForTrace( n : TinyCard);
      (* n is a color number, 0C or bigger. *)
      (* maps small n to n, ... largest value is NumColors-1*)
      VAR
        index :CARDINAL;
    BEGIN
      IF NumColors < 2 THEN
        index := 0;
      ELSE
        index := ORD(n) MOD (NumColors-1) + 1;
      END;
      SmooDraw.SetColor( ColorArray[index] );
    END SetColorForTrace;


    PROCEDURE SetGridColor( grafNum, winNum : CARDINAL; drawGrid : BOOLEAN);
      VAR
        gridColor : INTEGER;
    BEGIN
      gridColor := -1;
      IF drawGrid AND (grafNum # CombineWindow) THEN
        WITH DisplayedGraphs[ grafNum] DO
          WITH GD.traceDispInfo^[ GD.currentTraceNum] DO
            IF TD.gridOn THEN
              gridColor := GridColors[ORD(TD.gridColor)];
            END;
          END; (* with GD *)
        END; (* with *)
      END; (* if *)
      SmooDraw.DescribeGrid( winNum, gridColor, gridColor);
    END SetGridColor;


    (* ------------------------------------------------------------------ *)
    (* The following are internal to the module, and do the actual drawing. *)

    PROCEDURE DrawWindowTitle( grafNum, windNum : CARDINAL);
      VAR
        label : ARRAY [0..100] OF CHAR;
        color   : TinyCard;
        pointerLabel : ARRAY [0..1] OF CHAR;
    BEGIN
      WITH DisplayedGraphs[ grafNum] DO
        IF grafNum=CombineWindow THEN
          SetColorForAxis;
          label := "Combination of one trace from each graph";
        ELSE
          WITH GD.traceDispInfo^[ GD.currentTraceNum] DO
            color := TD.color;
            SetColorForTrace( color);
            SmooLabel.ComposeLabel( label, LabelFormat, GD.thisGraph,
                  GD.currentTraceNum, TD.held, TD.scattered, TD.residuals);
          END;
        END;
        IF grafNum=CurrentWindow THEN
          IF GD.unCoordinated THEN
            pointerLabel := "u"
          ELSIF Coordinated THEN
            pointerLabel := "c"
          ELSE
            pointerLabel := "-";
          END;
        ELSIF GD.unCoordinated THEN
          pointerLabel := " u";
        ELSE
          pointerLabel := "  ";
        END;
        SmooDraw.DrawLabel( windNum, label, pointerLabel);
      END;
    END DrawWindowTitle;


    PROCEDURE DrawMark( grafNum, windNum : CARDINAL);
      (* Draws marks on x-axis if needed. *)
      VAR
        traceInfo: SmooGraphs.TraceInfo;
    BEGIN
      IF grafNum # CombineWindow THEN
        WITH DisplayedGraphs[ grafNum] DO        (* shortcut GD *)
          WITH GD.traceDispInfo^[ GD.currentTraceNum] DO (* shortcut TD *)
            IF TD.hasAMark THEN
              SetColorForTrace( TD.color);
              SmooGraphs.GetTraceInfo( GD.thisGraph, GD.currentTraceNum,
                                       traceInfo);
              SmooDraw.DrawMark( windNum, traceInfo.markData.dataArr,
                                 MarkInfo.lowLine, MarkInfo.highLine);
            END;
          END; (* with GD.traceDispInfo^ *)
        END; (* with DisplayedGraphs *)
      END; (* if grafNum *)
    END DrawMark;


    PROCEDURE DrawYAxisAndTicks( grafNum, windNum : CARDINAL);
      (* Also makes Y labels & marks for this window, w/this color's trace. *)
      VAR
        traceInfo: SmooGraphs.TraceInfo;
        varInfo  : SmooVariables.VariableInfo;
        highNow : REAL;
        labelString : ARRAY [0..200] OF CHAR;
        delim : CHAR;
    BEGIN
      IF grafNum # CombineWindow THEN
        WITH DisplayedGraphs[ grafNum] DO        (* shortcut GD *)
          SmooGraphs.GetTraceInfo( GD.thisGraph, GD.currentTraceNum, traceInfo);
          WITH GD.traceDispInfo^[ GD.currentTraceNum] DO (* shortcut TD *)
            SetColorForTrace( TD.color);
            highNow := TD.lowValue + TD.range / TD.relativeScale;
            IF TD.residuals THEN
              highNow := (highNow - TD.lowValue) * 0.5;
              SmooDraw.DrawYNumericLabels( windNum, -highNow, highNow);
            ELSIF TD.textYLabels THEN
              (* draw text Y-labels instead of numeric labels: *)
              SmooVariables.GetVariableInfo( traceInfo.variID, varInfo);
              IF NOT LookupTextYLabel( varInfo.name, labelString) THEN
                HALT;
              END;
              (* extract delimiter from first char pos. *)
              delim := labelString[0];
              M2Strings.Delete( labelString, 0, 1);
              SmooDraw.DrawYTextLabels( windNum, TD.lowValue, highNow,
                                        delim, labelString);
            ELSE
              (* regular numeric labels. *)
              SmooDraw.DrawYNumericLabels( windNum, TD.lowValue, highNow);
            END;
          END; (* with GD.traceDispInfo^ *)
        END; (* with DisplayedGraphs *)
      END; (* if grafNum *)
    END DrawYAxisAndTicks;




    PROCEDURE SmartWindow
              ( dispWindow         : CARDINAL; (* window location *)
                graphNum           : CARDINAL; (* which data *)
                mandatory          : BOOLEAN   (* draw even if key struck? *)
              );
      VAR
        trace, g : CARDINAL;
        saveDirtSet : DirtSet;  (* may be used in DrawOneTrace *)

      PROCEDURE CheckFor( which : DirtSet) : BOOLEAN;
        (* Check for dirty bits for this window. *)
      BEGIN
        RETURN (mandatory OR NOT KeyReady() )  AND
               (which * windowDirty[graphNum] # DirtSetEmpty);
      END CheckFor;


      PROCEDURE CheckForAndClearBits( which : DirtSet) : BOOLEAN;
        (* Check for dirty bits; if present for this window, clear them
          and return true. Else return false. *)
      BEGIN
        IF CheckFor( which) THEN
          saveDirtSet := windowDirty[graphNum];
          windowDirty[graphNum] := windowDirty[graphNum] - which;
          RETURN TRUE;
        END;
        RETURN FALSE;
      END CheckForAndClearBits;


      PROCEDURE DrawOneTrace( grafnum, tracenum, windnum : CARDINAL);
        VAR
          traceInfo : SmooGraphs.TraceInfo;
          thickness : TinyCard;
      BEGIN
        WITH DisplayedGraphs[ grafnum] DO
          SmooGraphs.GetTraceInfo( GD.thisGraph, tracenum, traceInfo);
          WITH GD.traceDispInfo^[tracenum] DO
            SetColorForTrace( TD.color);
            IF TD.scattered THEN
              thickness := TD.pointThick;
            ELSE
              thickness := TD.lineThick;
            END;
            IF NOT SmooDraw.DrawTrace(
                             windnum, traceInfo, TD.residuals, TD.scattered,
                             ORD(TD.fillMiss),
                             ORD(thickness)+MinThickness, TD.origin,
                             TD.relativeScale,
                             NOT mandatory )
            THEN
              (* If trace was interrupted by keystroke, re-dirty the traces *)
              windowDirty[graphNum] := saveDirtSet;
            END;
          END;
        END;
      END DrawOneTrace;


    BEGIN
      IF graphNum = CombineWindow THEN
        EXCL(windowDirty[graphNum], DirtyAllTraces);
      END;
      IF windowDirty[graphNum] = DirtSetEmpty THEN
        RETURN;
      END;

      IF CheckForAndClearBits( DirtSet{DirtyMustClear}) THEN
        SmooDraw.ClearWindow( dispWindow);
      END;

      IF CheckFor( DirtSet{ DirtyXAxis, DirtyYAxisTicks, DirtyGrid}) THEN
        (* ok to clear DirtyGrid now; it is only used for color setting. *)
        SetGridColor( graphNum, dispWindow,
                      CheckForAndClearBits(DirtSet{DirtyGrid}) );
      END;

      IF CheckForAndClearBits( DirtSet{DirtyXAxis} ) THEN
        SetColorForAxis;
        SmooDraw.DrawAxes(dispWindow); (* includes vert grid *)
      END;

      IF CheckForAndClearBits( DirtSet{DirtyMark} ) THEN
        DrawMark( graphNum, dispWindow);
      END;

      IF CheckForAndClearBits( DirtSet{DirtyYLabelArea})  THEN
        SmooDraw.ClearYLabels( dispWindow);
      END;

      IF CheckForAndClearBits( DirtSet{DirtyYAxisTicks, DirtyYAxisLabels} ) THEN
        DrawYAxisAndTicks( graphNum, dispWindow);  (* includes horiz grid *)
      END;

      IF CheckForAndClearBits( DirtSet{ DirtyTitle} ) THEN
        DrawWindowTitle( graphNum, dispWindow);
      END;

      IF graphNum # CombineWindow THEN
        WITH DisplayedGraphs[ graphNum] DO
          IF CheckForAndClearBits( DirtSet{ DirtyAllTraces} ) THEN
            FOR trace := 1 TO GD.nTraces  DO
              IF GD.traceDispInfo^[ trace].TD.held AND
                  (trace # GD.currentTraceNum)
              THEN
                DrawOneTrace( graphNum, trace, dispWindow);
              END;
            END;
          END;
          IF CheckForAndClearBits( DirtSetOneTrace) THEN
            (* draw current trace last, so its colors will be on top. *)
            DrawOneTrace( graphNum, GD.currentTraceNum, dispWindow);
          END;
        END;
      ELSIF CheckForAndClearBits( DirtSetOneTrace) THEN
        (* draw the traces in the combine window: *)
        FOR g:= 1 TO NumGraphs  DO     (* NB doesn't include combine window *)
          DrawOneTrace( g, DisplayedGraphs[g].GD.currentTraceNum, dispWindow);
        END;
      END; (* if graphNum *)
    END SmartWindow;

    (* ------------------------------------------------------------------ *)
    (* The following exported proc controls the actual screen drawing. *)

    PROCEDURE SmartRedraw( mandatory: BOOLEAN);
      VAR
        wn: CARDINAL;
    BEGIN
      IF NOT mandatory AND KeyReady() THEN
        RETURN;
      END;
      IF everythingDirty THEN
        everythingDirty := FALSE;
        FOR wn:= 1 TO NumWindows  DO  (* includes combine *)
          windowDirty[wn] := DirtSetRedrawAll;
        END;
        SmooDraw.ClearWindow( FullScreenWindow);
        SetColorForAxis;
        SmooDraw.DrawXLegend;
      END;
      IF Zoomed THEN
        SmartWindow( FullScreenWindow, CurrentWindow, mandatory);
      ELSE
        FOR wn:= 1 TO NumWindows  DO   (* includes combine window if any *)
          SmartWindow( wn, wn, mandatory);
        END;
      END;
    END SmartRedraw;

  END ScreenDrawing; (* local module *)
 (* ------------------------------------------------------------------ *)


  PROCEDURE ResetDisplay( withKeys : BOOLEAN);
    (* sets/resets initial conditions for the display. If NOT withKeys,
      does not reset the stuffed keyboard buffer.
    *)
    CONST
      (**** If implementation changes to permit >10 windows, we'll have to
       ***  use trickier or less robust methods of directing the keys
       ***  to each window.
      *)
      assert = 1 DIV ORD(MaxNumWindows <= 10);
    VAR
      trace, priorTrace, g : CARDINAL;
      traceInfo: SmooGraphs.TraceInfo;
      varInfo  : SmooVariables.VariableInfo;
      arrayInfo: SmooArrays.ArrayInfo;
      priorTDinfo : TraceDispInfoType;
      tempStr  : ARRAY [0..1] OF CHAR;
      tempkeys : ARRAY [0..1] OF CHAR;
      tempTitle: TitleLineType;
      originRatio : REAL;
      rangeRatio : REAL;
  BEGIN
    CheckInitTitle;
    VStorage.ReadMem( TitleLineHandle, 0,
                      SYSTEM.ADR(tempTitle), SYSTEM.SIZE(tempTitle));
    (* We do this here because SetNumberWindows also clears all grid settings *)
    IF PosUtils.IsBlank( tempTitle) THEN
      SmooDraw.SetNumberWindows( NumWindows, 0);
    ELSE
      SmooDraw.SetNumberWindows( NumWindows, 1);
      SmooDraw.SetTitleLine( 1, tempTitle);
    END;
    Zoomed := FALSE;
    CurrentWindow := 1;
    XLow   := OriginalXLow;
    XHigh  := OriginalXHigh;
    XInterval:= OriginalXInterval;
    LabelFormat := SmooLabel.CleanLabel;
    InitializeChangeScale;
    InitializeTraceNumber;
    IF withKeys THEN
      KeyStuff.BeginPrepend;
    END;
    FOR g := 1 TO NumWindows  DO
      WITH DisplayedGraphs[g] DO
        IF g # CombineWindow THEN
          GD.currentTraceNum   := 1;
          GD.cloudMode := FALSE;
          GD.unCoordinated := FALSE;
          FOR trace := 1 TO GD.nTraces  DO
            SmooGraphs.GetTraceInfo( GD.thisGraph, trace, traceInfo);
            SmooVariables.GetVariableInfo( traceInfo.variID, varInfo);
            SmooArrays.GetArrayInfo( traceInfo.result, arrayInfo);
            WITH GD.traceDispInfo^[trace] DO
              TD.variID := traceInfo.variID;
              IF (traceInfo.origin >= arrayInfo.HiRange) OR
                 (traceInfo.origin <  arrayInfo.LoRange)
              THEN
                traceInfo.origin := arrayInfo.LoRange;
              END;
              originRatio := (traceInfo.origin-arrayInfo.LoRange) /
                              (arrayInfo.HiRange-arrayInfo.LoRange);
              TD.origin := TRUNC( originRatio * MaxCardFloat + 0.5);
              (* relative scale is the full range over the displayed range,
                times a constant. *)
              TD.relativeScale := GD.startingScale / (1.0 - originRatio) *
                                  (XYGraphsRangeScaler / DefaultDisplayRange);
              TD.hasAMark  := NOT SmooArrays.ArraysEqual(
                          traceInfo.markData.dataArr, SmooArrays.NoDataArray);
              TD.held      := FALSE;
              TD.scattered := FALSE;
              TD.residuals := FALSE;
              TD.gridOn    := TRUE;
              TD.fillMiss  := 1C; (**** 0 or 2 might be better, but this is backward-compatible. *)
              TD.color     := CHR(trace-1); (* default color same as trace. *)
              TD.gridColor := 0C;         (* index in GridColors *)
              IF traceInfo.connectVertically THEN
                TD.pointThick:= DefaultVertPointThickness;
                TD.lineThick := DefaultVertLineThickness;
              ELSE
                TD.pointThick:= DefaultPointThickness;
                TD.lineThick := DefaultLineThickness;
              END;
              TD.lowValue  := traceInfo.origin;
              TD.range :=
                (arrayInfo.HiRange-arrayInfo.LoRange) * XYGraphsRangeScaler;
              TD.textYLabels := LookupTextYLabel( varInfo.name, tempStr);
              (* adjust scaling so similar ranges for same var will display identically *)
              priorTrace := 1;
              WHILE priorTrace < trace DO
                priorTDinfo := GD.traceDispInfo^[priorTrace];
                IF (TD.variID = priorTDinfo.TD.variID) AND
                   (TD.origin = priorTDinfo.TD.origin) AND
                   (TD.range  # priorTDinfo.TD.range)
                THEN
                  rangeRatio := TD.range / priorTDinfo.TD.range;
                  IF (rangeRatio < 1.3) AND (rangeRatio > 0.7) THEN
                    (* adjust using the prior relative scale, not this one, in
                       case the prior one has already been adjusted to match
                       a still earlier one: *)
                    TD.relativeScale := priorTDinfo.TD.relativeScale * rangeRatio;
                    priorTrace := trace; (* to break from inner loop *)
                  END; (* if *)
                END; (* if *)
                INC(priorTrace);
              END; (*while *)
            END; (* with GD.traceDispInfo^ *)
          END; (* for trace *)
        END; (* if g *)
        IF GD.size # 0 THEN
          SmooDraw.AdjustWindowSize( g, GD.size);
        END;
        IF withKeys AND (GD.keystuff[0] # 0C) THEN
          (**** Single-key "goto window", which is more robust than
            ***  Ctrl-PgDn, is only supported from 1 to 10: @1 to @0 *)
          tempkeys := "@0";
          INC( tempkeys[1], g MOD 10);
          IF NOT (KeyStuff.AppendCoded( tempkeys) AND
                  KeyStuff.AppendCoded( GD.keystuff) )
          THEN
            KeyStuff.Clear;
            withKeys := FALSE;
          END;
        END;
      END; (* with DisplayedGraphs *)
    END; (* for g *)
    (* return to first window. *)
    tempkeys := "@1";
    IF withKeys AND NOT KeyStuff.AppendCoded(tempkeys) THEN
      KeyStuff.Clear;
      withKeys := FALSE;
    END;
    SmooDraw.SetYNumericFormat( YNumericWidth, ORD(YNumericFrequency),
                                YNumericExact);
    SmooDraw.SetDrawXRange( XLow, XHigh, XInterval);

    Coordinated := DefaultCoordination;
    WeMustClearScreen;
  END ResetDisplay;


  PROCEDURE LookupTextYLabel
            ( VAR varName              : ARRAY OF CHAR;    (* in *)
              VAR labelContents        : ARRAY OF CHAR     (* out *)
            ) : BOOLEAN;
    (* Lookup the string "varName(Y)" as a label *)
    VAR
      name2 : ARRAY [0..30] OF CHAR;
  BEGIN
    M2Strings.Concat( varName, "(Y)", name2);
    RETURN SmooIdent.GetLabel( name2, labelContents);
  END LookupTextYLabel;


  PROCEDURE NextGraphNum( VAR graphNum : CARDINAL) : BOOLEAN;
    (* Client should initialize graphNum to 0, then call repeatedly.
      If Coordinated (and current window isn't uncoordinated), then will
      return true w/a new graph num until all graphs except uncoords
      have been presented.
      Else if Combine, returns false immediately.
      Else returns current graph number (not combine)
      Note: When returns false, graphNum is undefined.
    *)
  BEGIN
    IF Coordinated AND NOT DisplayedGraphs[CurrentWindow].GD.unCoordinated
    THEN
      REPEAT
        INC(graphNum);
        IF graphNum > NumGraphs THEN  (* doesn't include Combine if any *)
          RETURN FALSE;
        END;
      UNTIL NOT DisplayedGraphs[graphNum].GD.unCoordinated;
    ELSE
      IF graphNum # 0 THEN
        RETURN FALSE;        (* only return true once if not Coordinated *)
      END;
      IF CurrentWindow = CombineWindow THEN
        Beep;
        RETURN FALSE;
      END;
      graphNum := CurrentWindow;
    END;
    RETURN TRUE;
  END NextGraphNum;



  PROCEDURE ChangeTrace( graph, traceNum : CARDINAL);
    CONST
      AlwaysDirtyWhenNewTrace =
        DirtSet{  DirtyMark, DirtyYLabelArea, DirtyYAxisTicks, DirtyYAxisLabels,
                  DirtyTitle, DirtyOneTrace};
    VAR
      prevTD : TraceDispInfoType;
  BEGIN
    WITH DisplayedGraphs[ graph] DO
      IF (traceNum = GD.currentTraceNum) OR (traceNum = 0) OR
         (traceNum > GD.nTraces)
      THEN
        RETURN;
      END;
      (* If the previous trace was dirty (still held as "current trace"),
        then all traces must now be marked dirty. Reason: If it was held,
        then it must be redrawn, but since it's no longer current, we
        have no way of redrawing it individually, so we'll have to redraw
        all traces. If it wasn't held, then this is superfluous, because
        the window will be cleared anyway (see immediately below).
      *)
      OneDirtyTraceMakesAllDirty( graph);
      NotifyDirty( graph, AlwaysDirtyWhenNewTrace);
      WeMustClearCombineWindow;
      prevTD := GD.traceDispInfo^[ GD.currentTraceNum];

      GD.currentTraceNum := traceNum;
      IF GD.cloudMode THEN
        MatchEachTrace( graph, CloudProc);
        WeMustClearWindow( graph); (* not the most economical approach. *)
      ELSIF NOT prevTD.TD.held THEN
        WeMustClearWindow( graph); (* to wipe out old trace *)
      ELSE
        (* Old trace is held; so do we need to clear an old grid? *)
        WITH GD.traceDispInfo^[ GD.currentTraceNum] DO   (* shortcut TD *)
          IF prevTD.TD.gridOn AND
            (NOT TD.gridOn OR
              (prevTD.TD.lowValue      # TD.lowValue) OR
              (prevTD.TD.range         # TD.range) OR
              (prevTD.TD.relativeScale # TD.relativeScale)
            )
          THEN
            (* the old grid must be erased (not just overwritten) *)
            WeMustClearWindow( graph);
          END;
          IF TD.gridOn AND
            (NOT prevTD.TD.gridOn OR (prevTD.TD.gridColor # TD.gridColor))
          THEN
            NotifyDirtyGrid( graph);
          END;
        END; (* with GD.traceDispInfo^ *)
        IF prevTD.TD.hasAMark THEN
          NotifyDirty( graph, DirtSet{DirtyXAxis}); (* clear prev mark. *)
        END;
      END; (* if NOT *)
    END; (* with *)
  END ChangeTrace;


  PROCEDURE SetTraceDigit( traceDigit : CARDINAL);
    (* for multi-digit trace numbers.. each affected graph is processed
      independently. If the larger trace number exists, uses it. Otherwise,
      just uses the last digit.
      **** Arbitrarily assumes that trace numbers won't exceed 59; this
      ***  may make sequences like "910" easier to interpret (as 9,10 rather
      ***  than 91, 0)
    *)
    VAR
      graph : CARDINAL;
  BEGIN
    IF (KeystrokesBetweenTraceNumbers >= 2) OR (CumulativeTraceNumber > 5)
    THEN
      InitializeTraceNumber;
    END;
    CumulativeTraceNumber := CumulativeTraceNumber*10 + traceDigit;
    graph := 0;
    WHILE NextGraphNum( graph) DO
      WITH DisplayedGraphs[ graph] DO
        IF CumulativeTraceNumber <= GD.nTraces THEN
          ChangeTrace( graph, CumulativeTraceNumber);
        ELSE
          ChangeTrace( graph, traceDigit);
        END;
      END;
    END;
    KeystrokesBetweenTraceNumbers := 0;
  END SetTraceDigit;


  PROCEDURE CycleTrace( n : INTEGER);
    (* cycle forward or back to another trace. *)
    VAR
      graph : CARDINAL;
      traceNum : CARDINAL;
  BEGIN
    graph := 0;
    WHILE NextGraphNum( graph) DO
      WITH DisplayedGraphs[ graph] DO
        traceNum := GD.currentTraceNum;
        Numbers2.Cycle( traceNum, n, GD.nTraces);
        ChangeTrace( graph, traceNum);
      END;
    END;
  END CycleTrace;


  PROCEDURE SetWindowNumber( window : CARDINAL);
  BEGIN
    IF window # CurrentWindow THEN
      IF (window = 0) OR (window > NumWindows) THEN
        Beep;
      ELSE
        NotifyDirtyTitle( CurrentWindow);
        CurrentWindow := window;
        IF Zoomed THEN
          WeMustClearScreen;
        ELSE
          NotifyDirtyTitle( CurrentWindow);
        END;
      END;
    END;
  END SetWindowNumber;


  PROCEDURE CycleWindow( n : INTEGER);
    VAR
      window : CARDINAL;
  BEGIN
    window := CurrentWindow;
    Numbers2.Cycle( window, n, NumWindows);
    SetWindowNumber( window);
  END CycleWindow;


  PROCEDURE CycleTraceInfo( allTraces : BOOLEAN;
                             whichInfo : InfoArrayPosition;
                             delta     : INTEGER;
                             modValue  : INTEGER
                           );
    (* implements the user commands to toggle the trace info
      -- held, scattered, residuals, fillmiss, or graph -- for current trace
      or for all traces.
      modValue permits cycling toggles with more than 2 values.
      It is 2 for boolean toggles.
    *)
    VAR
      oldValue, newValue : TinyCard;
      newBool  : BOOLEAN;
      trace    : CARDINAL;
      graph : CARDINAL;
      ignore : BOOLEAN;

    PROCEDURE TraceHasResids( graf : SmooGraphs.Graph; tracenum : CARDINAL
                              ) : BOOLEAN;
      VAR
        traceInfo : SmooGraphs.TraceInfo;
    BEGIN
      SmooGraphs.GetTraceInfo( graf, tracenum, traceInfo);
      RETURN NOT
        SmooArrays.ArraysEqual( traceInfo.residuals, SmooArrays.NoDataArray);
    END TraceHasResids;

  BEGIN
    graph := 0;
    WHILE NextGraphNum( graph) DO
      WITH DisplayedGraphs[ graph] DO                      (* shorthand GD *)
        ignore := FALSE;
        WITH GD.traceDispInfo^[ GD.currentTraceNum] DO     (* shorthand TD *)
          IF whichInfo = ResidPos THEN
            ignore := NOT TraceHasResids( GD.thisGraph, GD.currentTraceNum);
          ELSIF TD.scattered AND (whichInfo = LineThickPos) THEN
            whichInfo := PointThickPos;
            modValue  := MaxPointThickness;
          END;
          IF NOT ignore THEN
            oldValue := TD.infoArray[whichInfo];
            newValue := CHR(
                      (INTEGER(ORD(oldValue)) + delta + modValue) MOD modValue);
            newBool  := newValue # 0C;   (* only used in bool cases. *)
            TD.infoArray[whichInfo] := newValue;
            (* Do the Dirty notifications: *)
            CASE whichInfo OF
                ResidPos :
                  (* when residuals are switched on/off, switch scatterplotting
                    on/off in the same way, because normally smooths would be
                    plotted connected, and residuals would be plotted scattered.
                  *)
                  TD.scattered := TD.residuals;
                  WeMustClearWindow( graph);
                  WeMustClearCombineWindow;
              | GridPos :
  (*                SetGridColor( graph, graph);*)
                  IF allTraces OR NOT newBool THEN
                    (* old grid must be cleared. *)
                    WeMustClearWindow( graph);
                  ELSIF newBool THEN
                    NotifyDirtyGrid( graph);
                  END;
              | ScatPos :
                  (* old non-scatter must be cleared, or scatter if too thick. *)
                  IF allTraces OR newBool OR (TD.pointThick > TD.lineThick) THEN
                    WeMustClearWindow( graph);
                    WeMustClearCombineWindow;
                  ELSE
                    NotifyDirty( graph, DirtSet{DirtyTitle, DirtyOneTrace});
                    NotifyDirtyCombineOneTrace;
                  END;
              | HeldPos :
                  IF allTraces THEN
                    WeMustClearWindow( graph);
                  ELSE
                    NotifyDirtyTitle( graph);
                  END;

              | ColorPos:
                  NotifyDirty( graph, DirtSet{ DirtyMark, DirtyYAxisLabels,
                                              DirtyTitle, DirtyOneTrace});
                  NotifyDirtyCombineOneTrace;

              | GridColorPos:
                  IF TD.gridOn THEN
  (*                  SetGridColor( graph, graph);*)
                    NotifyDirtyGrid( graph);
                  ELSE
                    (* oops, undo it! *)
                    TD.infoArray[GridColorPos] := oldValue;
                  END;
              | LineThickPos, PointThickPos:
                  IF allTraces OR (newValue < oldValue) THEN
                    WeMustClearWindow( graph);
                    WeMustClearCombineWindow;
                  ELSE
                    NotifyDirty( graph, DirtSetOneTrace);
                    NotifyDirtyCombineOneTrace;
                  END;
              | FillMissPos:
                  IF allTraces OR (oldValue > 0C) THEN
                    WeMustClearWindow( graph);
                    WeMustClearCombineWindow;
                  ELSE
                    NotifyDirty( graph, DirtSetOneTrace);
                    NotifyDirtyCombineOneTrace;
                  END;
            END; (* case whichInfo *)
          END; (* if *)
        END; (* with *)
        IF allTraces AND NOT ignore THEN
          FOR trace := 1 TO GD.nTraces  DO
            WITH GD.traceDispInfo^[trace] DO
              IF whichInfo = ResidPos THEN
                IF TraceHasResids( GD.thisGraph, trace) THEN
                  TD.residuals := newBool;
                  TD.scattered := newBool;
                END;
              ELSE
                TD.infoArray[whichInfo] := newValue;
              END;
            END; (* with *)
          END; (* for *)
        END; (* if *)
      END; (* with *)
    END; (* for *)
  END CycleTraceInfo;


  PROCEDURE ToggleOneTrace( whichInfo : InfoArrayPosition);
  BEGIN
    CycleTraceInfo( FALSE, whichInfo, 1, 2);
  END ToggleOneTrace;


  PROCEDURE ToggleAllTraces( whichInfo : InfoArrayPosition);
  BEGIN
    CycleTraceInfo( TRUE, whichInfo, 1, 2);
  END ToggleAllTraces;


  PROCEDURE CycleColor( n : INTEGER);
    (* cycles color of current trace in one/all (if coordination) windows. *)
  BEGIN
    CycleTraceInfo( FALSE, ColorPos, n, NumColors-1);
  END CycleColor;


  PROCEDURE CycleGridColor( n : INTEGER);
    (* cycles color of current grid in one/all (if coordination) windows. *)
  BEGIN
    CycleTraceInfo( FALSE, GridColorPos, n, NumGridColors);
  END CycleGridColor;


  PROCEDURE CycleThickness( all : BOOLEAN; n : INTEGER);
  BEGIN
    (* Note: within CycleTraceInfo, LineThickPos and MaxLineThickness may be
      changed to PointThickPos and MaxPointThickness, respectively, if
      appropriate:
    *)
    CycleTraceInfo( all, LineThickPos, n, MaxLineThickness);
  END CycleThickness;


  PROCEDURE CycleFillMissState( all : BOOLEAN);
  BEGIN
    CycleTraceInfo( all, FillMissPos, 1, NumFillMissStates);
  END CycleFillMissState;


  PROCEDURE ToggleCloudMode;
    VAR
      graph, traceNum : CARDINAL;
  BEGIN
    graph := 0;
    WHILE NextGraphNum( graph) DO
      WITH DisplayedGraphs[ graph] DO            (* shorthand GD *)
        GD.cloudMode := NOT GD.cloudMode;
        IF GD.cloudMode THEN
          MatchEachTrace( graph, CloudProc);
        ELSE
          FOR traceNum := 1 TO GD.nTraces DO
            GD.traceDispInfo^[traceNum].TD.held := FALSE;
          END;
        END;
        WeMustClearWindow( graph);
      END;
    END;
  END ToggleCloudMode;


  VAR
    ScaleMultiplier : REAL;
    LastDirection : INTEGER;
    SameScaleMultiplierNextTime : BOOLEAN;
    KeystrokesBetweenScaleChanges : CARDINAL;

    CumulativeTraceNumber : CARDINAL;
    KeystrokesBetweenTraceNumbers : CARDINAL;


  PROCEDURE InitializeChangeScale;
  BEGIN
    ScaleMultiplier := StartingScaleMultiplier;
    LastDirection := +1;
    SameScaleMultiplierNextTime := TRUE;
    KeystrokesBetweenScaleChanges := 0;
  END InitializeChangeScale;


  PROCEDURE InitializeTraceNumber;
  BEGIN
    CumulativeTraceNumber := 0;
    KeystrokesBetweenTraceNumbers := 0;
  END InitializeTraceNumber;



  PROCEDURE ChangeScale( direction : INTEGER);
    (* direction is +1 or -1. Changes the vertical scale by a small *)
    (* amount initially, then by increasing amounts until the direction *)
    (* changes, when the change amount decreases. *)
    (**** Changed 6/4/91 to affect individual trace, not whole graph. *)
    VAR
      graph : CARDINAL;
  BEGIN
    graph := 0;
    IF NOT NextGraphNum( graph) THEN
      RETURN;
    END;
    (* If there have been other commands since the last ChangeScale,
      (i.e. more than just the one keystroke which brought us here),
      then we re-initialize. Otherwise, we continue with smart rescaling.
    *)
    IF KeystrokesBetweenScaleChanges >= 2 THEN
      InitializeChangeScale;
    ELSIF direction = LastDirection THEN
      IF NOT SameScaleMultiplierNextTime AND
         (ScaleMultiplier < MaxMultiplier)
      THEN
        ScaleMultiplier := ScaleMultiplier * ScaleMultiplierChangeRatio;
      END;
      SameScaleMultiplierNextTime := NOT SameScaleMultiplierNextTime;
    ELSE
      IF ScaleMultiplier > MinMultiplier THEN
        ScaleMultiplier := ScaleMultiplier / ScaleMultiplierChangeRatio;
      END;
      SameScaleMultiplierNextTime := TRUE;
    END;
    KeystrokesBetweenScaleChanges := 0;
    LastDirection := direction;
    IF direction > 0 THEN
      tempScaler := 1.0 + ScaleMultiplier;
    ELSE
      tempScaler := 1.0 / (1.0 + ScaleMultiplier);
    END;
    graph := 0;
    WHILE NextGraphNum( graph) DO
      MatchEachTrace( graph, MultiplyScaleProc);
      WeMustClearWindow(graph);
    END;
    WeMustClearCombineWindow;
  END ChangeScale;


  PROCEDURE ChangeWidth( mul : REAL);
    CONST
      MaxRelativeHigh = 1.0E4; (* =1.2^50, so permits 50  "+" key presses. *)
    VAR
      tempReal : REAL;
      maxHigh : REAL;
  BEGIN
    tempReal := XLow + (XHigh - XLow) * mul;
    maxHigh := OriginalXHigh * MaxRelativeHigh;
    IF (tempReal > 1.0/maxHigh) AND (tempReal < maxHigh) THEN
      XHigh := tempReal;
      SmooDraw.SetDrawXRange( XLow, XHigh, XInterval);
      WeMustClearScreen;
    ELSE
      Beep;
    END;
  END ChangeWidth;


  PROCEDURE SlideXLow( fraction : REAL);
    (* Changes XLow to the left (neg) or right by the specified fraction *)
    (* of the screen width. Horizontal scale does not change. *)
    VAR
      width : REAL;
  BEGIN
    width := XHigh - XLow;
    XLow := XLow + fraction * width;
    IF XLow < 0.0 THEN
      XLow := 0.0;
    END;
    XHigh := XLow + width;
    SmooDraw.SetDrawXRange( XLow, XHigh, XInterval);
    WeMustClearScreen;
  END SlideXLow;


  PROCEDURE ToggleTitleFormat;
    VAR
      wn : CARDINAL;
  BEGIN
    IF LabelFormat = SmooLabel.FullLabel THEN
      LabelFormat := SmooLabel.CleanLabel
    ELSE
      LabelFormat := SmooLabel.FullLabel;
    END;
    FOR wn := 1 TO NumWindows DO
      NotifyDirtyTitle( wn);
    END;
  END ToggleTitleFormat;


  MODULE DisplayKey; (* controls user keystrokes during graphic display. *)
  IMPORT KbdInput;
  FROM Key IMPORT
    Escape, F1, F2, F3, F4, F5, F6, F7, F8, F9, F10,
    AltC, AltF, AltH, AltP, AltR, AltS, AltT, AltG, AltW, AltQ,
    Alt1, Alt0,
    Up, PgUp, Left, Right, Down, PgDn,
    CtrlLeft, CtrlRight, CtrlPgDn, CtrlPgUp, CtrlDel;
  IMPORT Break2, KeyProcess, KeyStuff;
  EXPORT
    KeyReady, GetDisplayKey,
    CoordinateToggle, UnCoordinateTog,
    ZoomToggle, BeginAgain, BeginAgainNoKey, WindowTextMode,
    NextGraph, PrevGraph, NextTrace, PrevTrace, NextColor, PrevColor,
    HoldToggleOne, HoldToggleAll,
    ScatterToggleOne, ScatterToggleAll,
    GridToggleOne, GridToggleAll, NextGridColor,
    ResidsToggleOne, ResidsToggleAll,
    ThickNextOne, ThickNextAll, ThickPrevOne, ThickPrevAll,
    CloudToggle,
    FillMissCycleOne, FillMissCycleAll,
    ScaleUp, ScaleDown, WidthUp, WidthDown,
    XLowDown, XLowUp, XLowDownBig, XLowUpBig,
    Help1, Quit1, BreakOut, WaitAMoment, Print1, Print2, Save, TitleToggle,
    Trace0, Trace1, Trace9, Window1, Window10;
  CONST
    Control         = ORD("A") - 1;
    CoordinateToggle= ORD("C");
    UnCoordinateTog = ORD("U");
    ZoomToggle      = ORD("Z");
    BeginAgain      = ORD("B");
    BeginAgainNoKey = ORD("B") - Control;
    WindowTextMode  = ORD("W") - Control;

    NextGraph       = CtrlPgDn;
    PrevGraph       = CtrlPgUp;
    NextTrace       = PgDn;
    PrevTrace       = PgUp;

    NextColor       = ORD("L");
    PrevColor       = ORD("K");
    NextGridColor   = ORD("G") - Control;

    HoldToggleOne   = ORD("H");
    HoldToggleAll   = AltH;
    ScatterToggleOne= ORD("S");
    ScatterToggleAll= AltS;
    ResidsToggleOne = ORD("R");
    ResidsToggleAll = AltR;
    GridToggleOne   = ORD("G");
    GridToggleAll   = AltG;
    ThickNextOne    = ORD("W");
    ThickNextAll    = AltW;
    ThickPrevOne    = ORD("Q");
    ThickPrevAll    = AltQ;
    CloudToggle     = AltC;

    FillMissCycleOne = ORD("F");
    FillMissCycleAll = AltF;


    ScaleUp         = Up;
    ScaleDown       = Down;
    WidthUp         = ORD("-");
    WidthDown       = ORD("+");
    XLowDown        = Left;
    XLowUp          = Right;
    XLowDownBig     = CtrlLeft;
    XLowUpBig       = CtrlRight;

    Help1           = F1;
    Quit1           = Escape;
    BreakOut        = 255;              (* forced value. *)
    Save            = ORD("S") - Control;
    Print1          = ORD("P") - Control;
		Print2					= AltP;
    WaitAMoment     = ORD(",");
    TitleToggle     = AltT;

    Trace0          = ORD("0");
    Trace1          = ORD("1");
    Trace9          = ORD("9");

    Window1         = Alt1;
    Window10        = Alt0;
   (* Assert that Alt1 through Alt0 are 10 consecutive integers: *)
    AssertAltNums = 1 DIV ORD( Alt0 - Alt1 = 9); (**** Assertion *)


  PROCEDURE KeyReady() : BOOLEAN;
  BEGIN
    RETURN KeyStuff.Available() OR KeyProcess.KeyStruck() OR
           Break2.BreakHasHappened;
  END KeyReady;


  PROCEDURE GetDisplayKey() : CARDINAL;
    VAR
      xkey  : CARDINAL;
  BEGIN
    xkey := 0;
    REPEAT
      IF Break2.BreakHasHappened THEN
        xkey := BreakOut;
        KeyStuff.Restore;
      ELSIF KeyStuff.Get(xkey) THEN
        xkey := KbdInput.CAPkey( xkey);
        IF xkey = BeginAgain THEN
          (* prevent an endless loop of constantly replaying the same keys. *)
          xkey := BeginAgainNoKey;
        END;
      ELSIF KeyProcess.KeyStruck() THEN
        xkey := KbdInput.CAPkey( KbdInput.KeyHit( KbdInput.AnyKeyNum));
      END;
    UNTIL xkey # 0;
    RETURN xkey;
  END GetDisplayKey;

  BEGIN (* module DisplayKey *)
    (* define keys that will produce action during graph display *)
  END DisplayKey;


  PROCEDURE WaitMsg( n : CARDINAL);
    VAR
      numStr : ARRAY [0..5] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( n, 1, numStr);
    PassError.PleaseWait2(
      "Please wait while I compute new variables. Checking graph number ",
      numStr);
  END WaitMsg;


  PROCEDURE DisplayHelp;
    VAR
      frame : ScrnTypes.AFrameName;
      saveColor : Colors.AColor;
  BEGIN
    saveColor := VGAGraphics.GetBackground();
    frame := "SMODisplayHelp";
    ControlUtils.FrameSeqReturn( DspFiles.MainFrame, frame);
    WeMustClearScreen;
    VGAGraphics.SetBackground( saveColor);
  END DisplayHelp;



VAR
  gNum : CARDINAL;
  xKey : CARDINAL;

BEGIN (* procedure DisplayDisplay *)
  IF NumGraphs = 0 THEN
    PassError.MessageBox1( "No valid display has been defined");
    RETURN FALSE;
  END;
  IF OriginalXLow < 0.0 THEN
    PassError.MessageBox1( 'No time range set for display. Use "time" command.');
    RETURN FALSE;
  END;
  (* Be sure all the data for the graph is found and/or computed: *)
  SmooDraw.BeginGraphicsMode;
  FOR gNum := 1 TO NumGraphs  DO
    WaitMsg( gNum);
    WITH DisplayedGraphs[ gNum] DO
      IF NOT SmooGraphs.FetchGraph( GD.thisGraph) THEN
        RETURN FALSE;
      END;
      GD.nTraces  := SmooGraphs.NumberTracesInGraph( GD.thisGraph);
      (* be sure there is enough room for info about this number of traces. *)
      IF GD.tracesAllocated < GD.nTraces THEN
        ReallocateTraceInfo( gNum, GD.nTraces);
      END;
      (* GD.currentTraceNum, GD.traceDispInfo, and relativeScale are initialized *)
      (*      in ResetDisplay. *)
    END;
  END;
  NumWindows := NumGraphs;
  Combine := Combine AND (NumGraphs >1); (* ignore combine if 1 graph. *)
  IF Combine THEN
    INC( NumWindows);
    CombineWindow := NumWindows;
    (* The following will only be used or meaningful when Coordinated, *)
    (* which can occur when all graphs have same number of traces. *)
    DisplayedGraphs[ CombineWindow].GD.nTraces := DisplayedGraphs[1].GD.nTraces;
  ELSE
    CombineWindow := 9999;   (* high value, so never matches *)
  END;
  KeyStuff.Save;
  ResetDisplay( TRUE);


  LOOP
    IF KeystrokesBetweenScaleChanges < 2 THEN
      INC(KeystrokesBetweenScaleChanges);        (* goes to 1 or 2 *)
    END;
    IF KeystrokesBetweenTraceNumbers < 2 THEN
      INC(KeystrokesBetweenTraceNumbers);        (* goes to 1 or 2 *)
    END;
    SmartRedraw( FALSE);
    xKey := GetDisplayKey();
    CASE xKey OF
        NextTrace : CycleTrace(1);
      | PrevTrace : CycleTrace(-1);
      | Trace0..Trace9: SetTraceDigit( xKey - Trace0);
      | CoordinateToggle :
          Coordinated := NOT Coordinated;
          NotifyDirtyTitle( CurrentWindow);
      | UnCoordinateTog :
          WITH DisplayedGraphs[ CurrentWindow] DO
            GD.unCoordinated := NOT GD.unCoordinated;
          END;
          NotifyDirtyTitle( CurrentWindow);
      | ZoomToggle :
          IF NumGraphs > 1 THEN
            Zoomed := NOT Zoomed;
            WeMustClearScreen;
          ELSE Beep;
          END;
      | TitleToggle      : ToggleTitleFormat;
      | BeginAgain       : KeyStuff.Restore;
                           ResetDisplay( TRUE);
      | BeginAgainNoKey  : ResetDisplay( FALSE);
      | WindowTextMode   :
          XYGraphs.XYEndGraphicsMode;
          PassError.MessageBox1(
            "Display of smoothed graphs is temporarily paused in text mode");
          XYGraphs.XYBeginGraphicsMode;
          WeMustClearScreen;

      | NextGraph        : CycleWindow(  1);
      | PrevGraph        : CycleWindow( -1);
      | Window1..Window10 : SetWindowNumber( xKey - (Window1 - 1));
      | NextColor        : CycleColor(1);
      | PrevColor        : CycleColor(-1);
      | NextGridColor    : CycleGridColor(1);

      | HoldToggleOne    : ToggleOneTrace(  HeldPos);
      | HoldToggleAll    : ToggleAllTraces( HeldPos);
      | ScatterToggleOne : ToggleOneTrace(  ScatPos);
      | ScatterToggleAll : ToggleAllTraces( ScatPos);
      | ResidsToggleOne  : ToggleOneTrace(  ResidPos);
      | ResidsToggleAll  : ToggleAllTraces( ResidPos);
      | GridToggleOne    : ToggleOneTrace(  GridPos);
      | GridToggleAll    : ToggleAllTraces( GridPos);
      | FillMissCycleOne : CycleFillMissState( FALSE);
      | FillMissCycleAll : CycleFillMissState( TRUE);

      | ThickNextOne     : CycleThickness( FALSE,  1);
      | ThickNextAll     : CycleThickness( TRUE,   1);
      | ThickPrevOne     : CycleThickness( FALSE, -1);
      | ThickPrevAll     : CycleThickness( TRUE,  -1);

      | CloudToggle      : ToggleCloudMode;

      | ScaleUp          : ChangeScale( +1 );
      | ScaleDown        : ChangeScale( -1 );
      | WidthUp          : ChangeWidth( 1.2);
      | WidthDown        : ChangeWidth( 1.0/1.2);

      | XLowDown         : SlideXLow( -0.25);
      | XLowUp           : SlideXLow(  0.25);
      | XLowDownBig      : SlideXLow( -1.00);
      | XLowUpBig        : SlideXLow(  1.00);
      | Help1            : DisplayHelp;
      | WaitAMoment      : SmartRedraw( TRUE); Speaker.Delay(50);
      | Print1, Print2 :
          SmartRedraw( TRUE);
          IF NOT SmooDraw.PrintScreen() THEN Beep; END;
          IF SmoMenu1.QueryIsScreenDirty() THEN
            (* may be dirty b/c of printer error notification or Ctrl-Break *)
            SmoMenu1.NotifyScreenIsNotDirty;
            WeMustClearScreen;
            Break2.BreakHasHappened := FALSE; (* user already notified. *)
          END;
      | Save :
          SmartRedraw( TRUE);
          IF NOT SmooDraw.SaveScreen() THEN Beep; END;
      | Quit1 :
          RETURN TRUE;

      | BreakOut :
          RETURN FALSE;
      ELSE ; (* ignore *)
    END;
  END;
END DisplayDisplay;


PROCEDURE InitModule;
  VAR
    dumbool : BOOLEAN;
BEGIN
  InitTraceArrays;
  OriginalXLow := -1.0; (* error value; will be reset in SetXRange*)
  dumbool := SetYNumericLabels( 4, "SOME"); (* set default Y label format. *)
  IF NOT SetMarkLines(5,7) THEN HALT END;
  normalForeground := ORD( PassColor.NormalGraphFg());
  dumbool := AddColor(-1) AND AddGridColor(-1);
  titleInit := FALSE;
  NewDisplay;
  XYGraphs.ReportMaxThickness( MaxPointThickness, MaxLineThickness);
  IF NOT SetThickness( 3, 2, 7, 5) THEN HALT END;
END InitModule;


BEGIN (* module *)
  InitModule;
END  SmooDisplay.
(* CRC = 08777;104 01 27 19 21 34 *)