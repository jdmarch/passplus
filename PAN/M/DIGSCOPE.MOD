IMPLEMENTATION MODULE DigScope;
(*
Copyright (c) Delta Software, 1990-2004. All rights reserved.
System:     PASS PLUS
Last Edit:  March 5, 2004
Author:     Jonathan March/Mike Carter
Language:   Logitech Modula-2

Description:
  DigScope allows plotting of multi-channel raw digitized signals.  The
  display consists of a series of horizontal, labeled channel graphs.  The
  subsets of possible graphs that appear together on the screen at one time
  are called montages.  In general, calling procedures must supply the
  montage descriptions and the raw channel data.  These procedures are
  meant to be used with either real-time or stored data.

  Responds to two command line switches:
    /INVERT - invert polarity for display.
    /BLUE   - use dark blue instead of black for normal foreground color.

  Some Definitions:
    Montage: See above.
    Panel: The area within a montage which is occupied by one channel.
    Chunk: The amount of data (measured in time) which is displayed on
           the screen in one procedure call (from one input buffer).
    Blank Section: The blank area which separates "old" data from new on
                   the screen.  Does not appear until after screen is full.

  Profiling:
    April 11, 1993 - With all sparse, took 15.6 sec to fill 12 channels,
      160 seconds, just 2 time codes (mostly zero).
      With M2 dense, took 4.2 sec.
      With assem dense, took 1.6 sec.

    April 12, 1993 - on a 40 second screen, 16 channels, mixed 200 & 100 Hz,
     displaying a full-panel 5 Hz signal (with some 10 Hz at the end).
     Before/after DisplayDense assembler coding.
     Percentage of run time:
       after before
       11.51 26.30 DIGSCOPE:DisplayDense
        8.61  9.88 DIGSCOPE:DrawVertical
        1.79  1.99 DIGSCOPE:OscDisplayChunk

       23.81 15.50 PDDMAIN:DrawNChunks
       12.40  7.02 PDDMAIN:PDDControl
        1.89  1.30 PDDMAIN:RunFrameSeq

        1.64  1.65 VGAGRAPHICS:ClearPixelRows
        8.72  7.89 VGAGRAPHICS:ClearRectangle
        3.36  2.72 VGAGRAPHICS:SetMode
       24.67 21.47 VGAGRAPHICS:VertLine

    April 15, 1993 - New smarter dense display is about 10% slower for 40 sec.


Revision History:
  August 8, 1990 - mbc.  Created.
  November 12, 1993 - remove comments through 1990.
  March 18, 1991 - add var inGraphicsMode, and avoid clearing screen twice.
  April 9, 1991 - disable error checking on innermost loop.
  May 3, 1991 - Set normal colors before ClearScreen.
  June 8-9, 1991 - add procs NextChunkNumber, DrawVerticalBar,
    DrawOptionalLabel. Add tick marks at top of screen, every second.
    Invert signal polarity on screen, like polygraph.
  June 13, 1991 - add proc DrawBaseline, and reset baselines off when
    vertical gains are reset.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  March 15, 1993 - temporarily support "/INVERT" command line switch to
    invert signal polarity on display (positive up, not normal negative.)
    **** This polarity should be included in montage specification database.
    Also include page number on screen (based on starting page width only).
  April 8-9, 1993 - Converting from Hercules to VGAGraphics.
    Introduce new globals curMontInfoPtr,lastChanInCurMont,curMontChansPtr,
    to replace repeated complicated qualified references.
    Remove proc VertScale from .DEF.
    Eliminate unused bool return vals from OscSetCurMont, OscVerticalScale,
    PutCursor.
    Use more, and clearer constants, for positions of labels, lines, etc.
  April 10-11, 1993 - process dense data more efficiently to avoid plotting
    multiple points on the same pixel, redundantly.
    While doing this, simplify coordinate calculation and storage in
    OscDisplayChunk.
    Fix new bug: must init display mode in DigScop1, not here, because
    PassOptions is not valid during module init.
    Move LongCoordType here from DigScop0, redefine it for clarity,
    and rename to MixedFixed.
    Fix old bug in xPixel increment (only noticeable for very slow sample
    rates). Actually the last sample should not reach right edge of screen.
    Move labelInfo & its (de)allocation into DigScop1 where it belongs.
    Use new ScopMontage.MontChanRange and related types, to distinguish
    from PassTypes.ChannelRange.
  April 12-13, 1993 - Assembler coding for DisplayDense; this is the execution
    bottleneck for screen displays of normal width (e.g. 4000-6000 samples
    per screen per channel.)
    Fix bug, activated by VGA: now can't clear a column by writing " " to it.
    Also don't redraw all vert ticks and bars when only need one, and don't
    repeatedly clear and redraw them when resetting vertical gains.
    Add OscClearCurrentChan, and add param allChans to OscDisplayChunk.
    Make OscVerticalScale and DrawBaseline apply to current channel only.
    Pull ClearAhead out of OscDisplayMontage, rename to ClearChunksAhead,
    and export it (it's not needed from PDD).
    Export proc TurnOffActiveChan, instead of calling it internally.
    New procs LastChanInMontage, DigChanNum, ChanIsClearable.
    Rename TicksAndBars to DrawCompleteYAxes, and make it draw cursor too.
    Make OscClearCurrentChan clear the space between adjacent channels.
  April 14-15, 1993 - Q&D version of DisplayDense makes line that appears too
    thick because adjacent pixel columns are always connected: in a non-
    monotonic signal, this can make a significant blob, and even in
    a montotonic signal it makes it thicker. So we make this adjacency
    happen only at the boundary between chunks. Appearance is much better
    for a sine wave, no noticeable difference for actual data. 10% slower
    than dumb dense, but still about 3x faster than sparse.
  April 15-18, 1993 - add ToggleTruncation, ToggleHiFilter and related.
    Add AdjustBaseline and related (in VertScale).
    Change DrawBaseline to ToggleGrid;
    Change CH.uVPerDispOrig to uVPerDisp. (orig should be in .MC).
    Change maxScaleFactor to maxPercentGain.
    New proc ResetMontage, ChangeGain, replacing OscVertScaleReset.
    Don't export VertScale. Use hex, not decimal percent for gain scaling.
    Add ResetChannel, ResetMontage. Put in filter label and remainder in
    page number label. Shuffle order of procs a bit.
    Add ReportCurrentMontage, ReportCurrentChannel, ReportMaxScreenWidth,
    ReportCurrentWidth, ReportLastChan.
    Do not reset width when resetting one montage, only when resetting all.
  April 18-19, 1993 - add const NoChannel. Change ReportCurrentChannel to use it.
    Add dynamically variable tick intervals and labels. New proc
    SetTickIntervalAndLabel. Add grid, new proc CycleGridColors.
    Include 2 levels of grids. Color and enlarge every 5-sec tick mark,
    and vertical grids.
  April 20, 1993 - rename DrawBaseline.. to DrawGrid..
    Fix bugs that appeared during digitization:
    - When toggle filter on, previous point is incorrect, draws bad line,
    when switch between Dense and Filter display modes. Fixed with global
    array filterChanged and local var discontinuity, so that first point
    after filter change does not try to connect.
    - In ClearChunksAhead, only draw grid for next chunk, not for space
    being cleared, because if scaling changes, grid must change with it.
  April 21, 1993 - make cursor be red.
    Bring the tick marks and grid lines firmly back into the panel range;
    letting them be one pixel out causes confusion; e.g. it makes proc
    ChanIsClearable fail. To do this, we also forced (in DigScop1) the
    panel to be of even height so baseline is exactly centered.
    Add proc ResumeGraphics; to make it work, call SaveGraphicsScreen
    in proc TextMode.
  July 23, 1993 - new proc SpecifyPanelBorders, const TimeTickHeight.
    and make VerticalBarYMin, VerticalBarYMax, TimeTickMin, TimeTickMax,
    HorizLabelY, MaxBaseAdjust be variables instead of constants.
    New proc PixelsPerTextRows.
  July 24, 1993 - new proc DrawExtraLine.
  August 8-11, 1993 - new procs SetPromptLineNum, ReadCardinal, ReadReal,
    ReadString, WritePromptWithEmphasis, YesOrNo--using new module GraphText.
  August 21, 1993 - call Init in SpecifyPanelBorders, not in module init
    (this was actually not necessary to do, but seems harmless.)
    In Init, use OvlTermProc instead of RTSMain.
    In OscTextMode, only SetNormalColors if MainFrame is non-NIL.
  August 27, 1993 - in VerticalScale, fix occasional rounding error in
    computation of CH.uVPerDisp.
  August 31, 1993 - don't call ScrnUtl1.SetNormalColors( DspFiles.MainFrame)
    when switch to text mode (simpler, removes dependency on high-level
    Repertoire procs.
  October 11, 1993 - modify DrawStartingTimeLabel to show time codes if
    they are generated (easy case), else show page numbers as before.
    New proc PromptMessage. Fix bug in ReadReal caused by bug in NumInput;
    if string passed in is too long, it loses its zero-termination and can
    run on, causing garbage on screen.
    Make procs ToggleGrid & CycleGridColors change all channels when none
    selected.
  October 13, 1993 - add /BLUE command line switch to change normal foreground
    color because of mysterious shimmering on TDS systems with black waves.
  October 30, 1993 - make TimeLabel include both TC and page if not digitizing
    (and if generating TC). To fit all this, also make MinColsBeforeUser
    smaller. Add comments to indicate how much space is left for user label.
  November 2, 1993 - make seconds" part of time label be constant in length
    so tc and pg don't jump around as much.
  November 10, 1993 - call GraphText.SetGraphicText or RestoreTextText
    whenever switching between text and graphic modes.
    Put group number on label line before montage name.
  November 10-12, 1993 - change ChangeGain to change by a factor not of 2,
    but of cube root of 2, for finer adjustment.
    Extract graphic text routines to new module DTMonText.
  November 12, 1993 - Extract numerous procs (especially signal drawing) to
    new module DigScopDraw.
  December 4, 1993 - new proc SpecifyGrossGrid.
  October 12, 1994 - new proc NotifyNewSubjSeq. Use this to determine
    color of chanel labels : Black if active channel, else light grey.
    Also add local proc SetForeground to consolidate calls to VGAGraphics.
  November 18-20, 1994 - in proc VertScale, set CH.alarmLim. In proc ResetChan,
    set CH.alarmOn. In proc ResetCurrMont, set MI.noiseThresholdPercent.
    New procs ToggleAlarm, ToggleNoise, NotifyAlarmSleep.
    Also in Init, set alarmNoisy.
  November 21-26, 1994 - new proc TurnNoiseOff. Comment out obsolete proc
    ResumeGraphics. In proc OscTextMode, change comments and don't save
    graphics screen. (Because we don't switch between modes any more.)
    New proc ReportNumChunksInBlankTime.
  November 30, 1994 - eliminate OscRundown (using OvlTermProc.AllocAuto).
    Now don't need to import VStorage.
  December 1, 1994 - in Init, call VGAGraphics.Init (it is called from
    Displays, but that is not soon enough, it would undo our color setup.)
    Default alarm on, only if digitization.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  December 31, 1994 - OscDisplayChunk now specifies range of channels
    to display (was either all, or current only).
  January 1, 1995 - remove both params of DigScopDraw.InitBeforeFirstDataChunk.
    Instead, new proc DigScopDraw.ClearAllPanelData.
  February 21, 1995 - move conditional DisplayOn call, from OscDisplayChunk
    to OscDrawAndLabelAxes. (Because if there is a disk error between these
    two procs, there may be a message displayed, and the display should
    not be off then.)
  May 8, 1996 - PutOutOneLabelLine now must explicitly clear the area being
    written; TextHoriz no longer does.
  3/9/97 - add promptLine param to exported proc SpecifyPanelBorders and
    internal proc Init;
  August 6-7, 1997 - add truncateOn param to proc ToggleTruncation,
    filterOn param to proc ToggleHiFilter.
	September 20-21, 1998 - set new CH.yBaseAdjust0, and constrain yBaseAdjust
		so their sum won't exceed limit. Mostly for use with DC signals.
		Calculation includes signal polarity.
  May 2, 1999 - modify OscDisplayChunk to say whether the first point on
   each page is within the panel limits (for detection of display overlaps,
   see PDDMain bug fix).
  March 17-April 3, 2000 -  Remove proc ToggleHiFilter. Add procs
    TurnsFiltersOnOrOff, SetFilterLimitHi/Lo, and ReportFilterLimits,
    using new filter params.
    Change ToggleTruncation to always use parameter.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA,
		except in proc RowIsClear, where now use new VGAGraphics.CountNonBlankPixels.
	March 1-2, 2004 - add switch /MINGRID to control the minimum spacing between
 		grid lines, and change its default value from 3 to 4.
		Fix bug (or maybe design flaw?) in DrawGridOneChan, which caused major
 		horizontal grid lines to be colored differently when minor grid lines
		exist than when they do not, which gives an inconsistent look.
	March 5, 2004 - call GraphText.RestoreTextText after, not before, calling
    VGAGraphics.TextMode, so that it can be smart about new text mode if any.

*)

(* LOGI *)
IMPORT SYSTEM;
FROM SYSTEM IMPORT GETREG, SETREG, CODE, AX,BX,CX,DX;

(* PMI *)
IMPORT M2Strings, Numbers, StrConv, StrEdit, LowLevel;
(* JM *)
IMPORT Colors, VGAGraphics, Numbers2, OsInterface, GraphText, OvlTermProc;

(* PASS *)
IMPORT DigScop0, DTChannels, DTConfig, ScopMontage, PassTypes,
  DTMonText, DigScopDraw, PassColor;

CONST
  CharHeight = DigScop0.CharHeight;
  CharWidth = DigScop0.CharWidth;
  ScreenWidthChars = DigScop0.ScreenWidthChars;

  (* sizes and x-coordinates of components of the overall label line. *)
  (* Components are: TIME MONTNAME USER WIDTH *)
  (* The following are all in units of character columns: *)
  FirstLabelCol = 1;                   (* leave one blank at start *)
  LastLabelCol  = ScreenWidthChars-2;        (* leave one blank at end *)
  TimeLabelSize  = DigScopDraw.TimeLabelSize;
  GroupLabelSize = 4;
  ColsBeforeGroup = 1;
  ColsBeforeMont = 1;
  ColsBeforeUser = 1;
  WidthLabelSize = 7;
  MontLabelSize = ScopMontage.MaxMontNameLength; (* 35 *)

  TimeLabelStart = FirstLabelCol;
  GroupLabelStart= TimeLabelStart + TimeLabelSize + ColsBeforeGroup;(* 35 *)
  MontLabelStart = GroupLabelStart+ GroupLabelSize+ ColsBeforeMont; (* 40 *)
  UserLabelStart = MontLabelStart + MontLabelSize + ColsBeforeUser; (* 76 *)
  WidthLabelStart = LastLabelCol + 1 - WidthLabelSize;                 (* 92 *)
  (* so space available for user label is from 76 to 90 = 15 chars *)

  AxisAndTickWidthCols = 2;
  LastTickRelativeCol = AxisAndTickWidthCols - 1;

  TimeTickHeight = 4;

  TickWid = CharWidth DIV 2;
  GridDivisor = 5;  (* # fine divisions per coarse division. *)
  DefaultMinFineGridInt = 4;  (* default minimum y-spacing between fine grid lines. *)
  TICKMULT = 8;   (* safe as long as TICKMULT * GridDivisor * Ymax < MAXCARD,
                    so this value is ok for approx Ymax < 1600. On the other
                    hand, the larger this is, the less rounding error when
                    there are many ticks. The error will be within one pixel
                    as long as there are fewer than 3*TICKMULT ticks in the
                    half-axis.
                    *)
TYPE
  Xcoord = DigScop0.Xcoord;
  Ycoord = DigScop0.Ycoord;
  GridSpacingEnum = (NoGrid, CoarseGrid, FineGrid);

  MixedFixed =   (* represents cardinal + fraction. Can compute w/longint. *)
    RECORD
      CASE BOOLEAN OF
        TRUE  : long      : LONGINT;
      | FALSE : fraction, whole : CARDINAL;
      END;
    END;

CONST
  Gain100Percent = 0100H;    (* used for gain scaling only. *)


VAR
  (**** Need to organize and document global variables better: *)
  initCalled : BOOLEAN;                (* to ensure Init called once only. *)

	(* at present, these are only settable during init, via command-line switch.
	 Could be integrated into montage parameters: *)
	minFineGridIntMULT : CARDINAL;
	minDivisibleTickMULT : CARDINAL;
  maxPixelsPerTick : CARDINAL;

	curPanelWidthSecs   : CARDINAL;       (* used for horiz. scaling *)

  (* the following variables are reset when the montage changes. *)
  curMontage      : ScopMontage.MontageRange;  (* active montage for display *)
  curMontInfoPtr  : DigScop0.MontageInfoPtr; (* = [curMontage]^ *)
  lastChanInCurMont : CARDINAL;        (* = curMont^..nChans-1 *)
  curMontChansPtr : DigScopDraw.MontChanArrPtr;(* = PTR to curMont^..chanData *)

  chunksPerPanel  : CARDINAL;          (* # data buffers per panel *)
  groupLabel      : ARRAY [0..GroupLabelSize-1] OF CHAR;   (* short to truncate *)
  montHorizLabel  : ARRAY [0..MontLabelSize] OF CHAR;
  panelWidthLabel : ARRAY [0..WidthLabelSize] OF CHAR;

  displayMode : (textMode, blankGraphics, graphicsMode);
  cursorIsSet : BOOLEAN;           (* whether active channel is defined. *)
  activeChan  : ScopMontage.MontChanCount; (* = NoChannel if not cursorIsSet *)
  activeChanPtr : DigScop0.ChanRecPtr; (* defined if cursorIsSet. *)

  (* The following are set after the vertical limits of the data graph *)
  (* have been determined, in proc SpecifyPanelBorders. *)
  HorizLabelY     : Ycoord;
  MaxBaseAdjust   : INTEGER;

  normalForeground : CHAR;
  foregroundNow    : CHAR;
  subjectSeqNum    : CARDINAL;          (* 0 if no current active subject *)

  alarmNoiseOn : BOOLEAN;



PROCEDURE SetForeground( color : Colors.AColor);
BEGIN
  IF color # foregroundNow THEN
    VGAGraphics.SetForeground( color);
    foregroundNow := color;
  END;
END SetForeground;


PROCEDURE SetForeground0;
  (* internal proc *)
BEGIN
  SetForeground( normalForeground);
END SetForeground0;


PROCEDURE Init(promptLine : INTEGER);
  (* internal. *)
  VAR
    montage : ScopMontage.MontageRange;      (* index over all montages *)
		minFineGridInt : CARDINAL;
  	minPixelsPerTick : CARDINAL;
BEGIN
  IF initCalled THEN
    RETURN;
  END;
  initCalled := TRUE;

	IF NOT OsInterface.CheckCommandLineNum("/MINGRID", minFineGridInt) OR
		(minFineGridInt < 3) OR (minFineGridInt > 6)
	THEN
		minFineGridInt := 4;
	END;

  minPixelsPerTick := GridDivisor * (minFineGridInt+1); (* +1 is for rounding *)
  maxPixelsPerTick := minPixelsPerTick * 2;
	minFineGridIntMULT   := minFineGridInt * TICKMULT;
	minDivisibleTickMULT := minFineGridIntMULT * GridDivisor;

  (* initialize the montage structures *)
  FOR montage := ScopMontage.MinMontNum TO ScopMontage.MaxMontNum DO
    DigScop0.allMont[ montage ] := NIL
  END;
  OvlTermProc.Install( OscTextMode);
  displayMode := textMode;
  (* and init label arrays *)
  M2Strings.Assign( DTConfig.COI.GroupName, groupLabel); (** Truncates letter *)
  montHorizLabel := " ";
  panelWidthLabel := " ";
  curPanelWidthSecs := 0;    (* will set correctly on entry to DrawLabelAxes *)
  DigScop0.maxPanelSeconds := MAX(CARDINAL);
  DTMonText.SetPromptLineNum(promptLine);

  VGAGraphics.Init;
  VGAGraphics.SetBackground( PassColor.GraphBg );
  normalForeground := PassColor.NormalGraphFg();
  foregroundNow := 0C;
  SetForeground0;
  DTMonText.RecordNormalColors;

  alarmNoiseOn := TRUE;      (* this is true by default in DigScopDraw. *)
END Init;


PROCEDURE SpecifyPanelBorders( top, bottom : CARDINAL; promptLine : INTEGER);
  (* Specify the size, in pixels, of top and bottom border, in which labels,
    menus, buttons, etc, can be placed (and the data panels cannot).
    promptLine is 1 for top line, -1 for bottom line, etc.
    Also specify initial horizontal grid spacing.
    Must be called first, before OscAllocInitMont.
  *)
  VAR
    timeTickMin     : Ycoord;
    timeTickMax     : Ycoord;
BEGIN
  Init(promptLine);
  timeTickMin := MIN(Ycoord) + top;
  timeTickMax := timeTickMin + TimeTickHeight - 1;

  DigScop0.YPanelsMin  := timeTickMax + 1;
  DigScop0.YPanelsMax  := DigScop0.Ymax - bottom;
  DigScop0.YPanelsSize := DigScop0.YPanelsMax - DigScop0.YPanelsMin+1;

  MaxBaseAdjust  := (PassTypes.MaxSignedSample -1) * DigScop0.YMULT -
                    DigScop0.YPanelsMax;    (* see proc ConvertSample *)

  HorizLabelY := DigScop0.YPanelsMax + CharHeight;         (* or + 2... *)
  DigScopDraw.Init( TimeLabelStart, HorizLabelY, normalForeground,
                    timeTickMin, timeTickMax);
  SpecifyGrossGrid( 5);      (* default setting; user can call and change. *)
END SpecifyPanelBorders;


PROCEDURE SpecifyGrossGrid( grossGridSec : CARDINAL);
  (* Specify number of seconds between gross (>1 sec) vertical gridlines.
     Must be called during initialization; can be recalled at will, but
     screen should be redrawn after this call.
  *)
BEGIN
  DigScopDraw.NotifyNewGrossGrid( grossGridSec);
END SpecifyGrossGrid;


PROCEDURE OscAllocInitMont( whichMont : ScopMontage.MontageRange ) : BOOLEAN;
  (* Allocate the storage required by the montage specified *)
  (* Returns FALSE if insufficient memory to allocate the montage. *)
  (* MUST be called second (after SpecifyPanelBorders). *)
BEGIN
  RETURN( DigScop0.DigScopeInitProcVar( whichMont ) );
END OscAllocInitMont;



PROCEDURE OscTextMode;
  (* Change to text mode and clear the screen (if in graphics mode).
    Only done at end of run, since DigScope is now used only in all-
    graphic programs.
    We do not do this if already in text mode, to avoid losing
    an error message during an abnormal termination.
  *)
BEGIN
  IF displayMode # textMode THEN
    DigScopDraw.TurnNoiseOff;
    VGAGraphics.TextMode;
    GraphText.RestoreTextText;
    VGAGraphics.DisplayOn( TRUE);
    displayMode := textMode;
  END;
END OscTextMode;


PROCEDURE YPutTicks
          ( montChan   : ScopMontage.MontChanRange;
            xMin, xMax : Xcoord;  (* x-ends of each tick *)
            subdivide  : BOOLEAN  (* Draw fine grid lines within main ones? *)
          );
  (* Plot evenly spaced lines along the vertical line for this channel *)
  (* Can be used to draw tick marks or horizontal grid lines. *)
  (* If subdivision # 1, plots subdivisions between tick marks. *)
  VAR
    yCenter     : Ycoord;      (* y-center of vert. line *)
    tickIntMULT : CARDINAL;    (* interval between ticks * TICKMULT *)
    halfHeight  : Ycoord;      (* 1/2 of vert line height *)
    relPos      : Ycoord;      (* position of tick relative to center. *)
    relPosMULT  : CARDINAL;    (* relative pos of tick, * TICKMULT *)
    drawThisTick: BOOLEAN;     (* used when subdividing to skip coarse lines. *)
    subCount    : CARDINAL;    (* used when subdividing to skip coarse lines. *)

  PROCEDURE DrawTick( yLoc : Ycoord );
    (* draw a tick mark at the height indicated *)
  BEGIN
    VGAGraphics.HorizLine( xMin, xMax, yLoc );
  END DrawTick;

BEGIN
  (* move up and down the vertical line simultaneously, marking ticks *)
  (* starting with the center. *)
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    WITH MI.chanSpecs[montChan]^ DO               (* starts with CH. *)
      yCenter := CH.yBaseLine;
      tickIntMULT := CH.yPixPerTickMULT;
      halfHeight := CH.yBaseLine-CH.yPanelStart;
    END;
  END;
  IF subdivide THEN
    subCount := GridDivisor;
  ELSE
    DrawTick( yCenter);
    drawThisTick := TRUE;
  END;

  IF tickIntMULT >= minFineGridIntMULT THEN
    relPosMULT := TICKMULT DIV 2;    (* for rounding. *)
    LOOP
      INC( relPosMULT, tickIntMULT);
      IF subdivide THEN
        relPos := relPosMULT DIV (TICKMULT * GridDivisor);
        DEC(subCount);
        IF subCount = 0 THEN
          drawThisTick := FALSE;
          subCount := GridDivisor;
        ELSE
          drawThisTick := TRUE;
        END;
      ELSE
        relPos := relPosMULT DIV TICKMULT;
      END;
      IF relPos > halfHeight THEN
        EXIT
      END;
      IF drawThisTick THEN
        DrawTick( yCenter+relPos );
        DrawTick( yCenter-relPos );
      END;
    END; (* loop  *)
  END; (* if tickInt *)
END YPutTicks;


PROCEDURE OneChanTicksAndBar( montChan : ScopMontage.MontChanRange);
  (* local proc. Draws vertical bars (Y axis) and tick marks. *)
BEGIN
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    WITH MI.chanSpecs[montChan]^ DO               (* starts with CH. *)
      IF DigScop0.mcfAlarmEnabled IN CH.montChanFlags THEN
        SetForeground( PassColor.AlarmChan);
      END;
      (* Vertical bars first *)
      VGAGraphics.VertLine( MI.xLineStart, CH.yPanelStart, CH.yPanelBottom );
      YPutTicks( montChan, MI.xLineStart - TickWid, MI.xLineStart + TickWid,
                 FALSE);
      SetForeground0;
    END;
  END;
END OneChanTicksAndBar;


PROCEDURE RedrawActiveYAxis;
  (* Local proc. clear and redraw Y axis for current channel. *)
  (* Does NOT include drawing cursor. *)
BEGIN
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    WITH activeChanPtr^ DO                    (* shorthand CH *)
      (* we clear one extra y-pixel because of tick mark rounding errors. *)
      VGAGraphics.ClearRectangle( MI.firstTickCol,
                                  MI.firstTickCol + LastTickRelativeCol,
                                  CH.yPanelStart-1, CH.yPanelBottom+1);
    END;
  END;
  OneChanTicksAndBar( activeChan);
END RedrawActiveYAxis;



PROCEDURE DrawCompleteYAxes;
  (* local proc. *)
  (* draw the vertical bars and tick marks, and cursor if required.   *)
  VAR
    chanIndx : ScopMontage.MontChanRange;
BEGIN
  FOR chanIndx:= ScopMontage.MinMontChan TO lastChanInCurMont DO
    OneChanTicksAndBar(chanIndx);
  END;
  IF cursorIsSet THEN
    DrawActiveCursor;
  END;
END DrawCompleteYAxes;


PROCEDURE PutOutOneLabelLine
          (    label : ARRAY OF CHAR;        (* label to plot *)
                xLoc  : Xcoord;
                yLoc  : Ycoord
          );
  (* Local proc. Plot one label line for a panel *)
  (**** 5/96: ClearRectangle may be redundant for some calls to this proc,
   ***  and undesireable in others (where it prevents squeezing channels
   ***  labels tightly together; c.f. XYGraphs).
  *)
  VAR
    col : CARDINAL;
BEGIN
  IF yLoc # DigScop0.NoLabel THEN
    col := xLoc DIV CharWidth;
    (**** Call to M2Strings is unnecessarily time-consuming here. *)
    VGAGraphics.ClearRectangle( col, col + M2Strings.Length(label)-1,
                                yLoc - (CharHeight-1), yLoc);
    VGAGraphics.TextHoriz( xLoc, yLoc, label );
  END;
END PutOutOneLabelLine;


PROCEDURE SetMontHorizLabel( label : ARRAY OF CHAR );
  (* sets the horizontal label for the montage to the passed label *)
BEGIN
  M2Strings.Assign( label, montHorizLabel );
END SetMontHorizLabel;


PROCEDURE DrawHorizLabels;
  (* Local proc. Displays panelWidthLabel and horizontal montage label *)
BEGIN
  (* put in the horizontal labels *)
  PutOutOneLabelLine( panelWidthLabel,WidthLabelStart*CharWidth, HorizLabelY );
  PutOutOneLabelLine( montHorizLabel, MontLabelStart*CharWidth, HorizLabelY );
  PutOutOneLabelLine( groupLabel,    GroupLabelStart*CharWidth, HorizLabelY );
END DrawHorizLabels;


PROCEDURE DrawOptionalLabel( string : ARRAY OF CHAR);
  (* In addition to the automatic labels, user can cause this to fit in. *)
  (* Will not be redrawn with other labels; user must maintain this. *)
BEGIN
  PutOutOneLabelLine( string, UserLabelStart*CharWidth, HorizLabelY);
END DrawOptionalLabel;


PROCEDURE DrawGridOneChan( montChan : ScopMontage.MontChanRange;
                               x1, x2 : Xcoord);
  (* Local proc: Draw (partial) baseline on specified channel if required. *)
BEGIN
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    WITH MI.chanSpecs[montChan]^ DO            (* shorthand CH *)
      IF CH.gridSpacing # ORD(NoGrid) THEN
        IF (CH.gridSpacing = ORD(FineGrid)) AND
           (CH.yPixPerTickMULT >= minDivisibleTickMULT)
			  THEN
        	SetForeground( CHR(CH.gridColor));
          YPutTicks( montChan, x1, x2, TRUE);
        END;
        SetForeground( PassColor.GridContrast( CHR(CH.gridColor)));
        YPutTicks( montChan, x1, x2, FALSE);
        SetForeground0;
      END;
    END;
  END;
END DrawGridOneChan;



PROCEDURE DrawGrids;
  (* Local proc. Draw optional zero voltage baselines. *)
  VAR
    chanIndx : ScopMontage.MontChanRange;
BEGIN
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    FOR chanIndx := ScopMontage.MinMontChan TO lastChanInCurMont DO
      DrawGridOneChan( chanIndx,
                           MI.xGraphStart, MI.xGraphStart + MI.xGraphSize);
    END;
  END;
END DrawGrids;


PROCEDURE SetTickIntervalAndLabel( montChan : ScopMontage.MontChanRange);
  (* Local proc. For specified channel in current montage, given (in .CH)
     the size of a panel in uV and in pixels, compute the tick interval
     in uV (as a label) and in pixels (multiplied by TICKMULT for accuracy.)
  *)
  VAR
    pixPerDisp : CARDINAL;
    pixPerTick : CARDINAL;
    uVPerTick  : CARDINAL;
    found      : BOOLEAN;
    label      : DigScop0.TickLabel;

  PROCEDURE Try( tenPower : CARDINAL; suffix : ARRAY OF CHAR);
    (* Looking for the greatest power of ten <= uVPerTick. *)
    (* If sucessful, mantissa will be 1, 2, (4), or 5, *)
    (* uVPerTick will be returned equal to mantissa * tenPower, *)
    (* and the label will have been constructed accordingly. *)
    VAR
      mantissa : CARDINAL;
      digChar  : CHAR;
  BEGIN
    IF NOT found AND (uVPerTick >= tenPower) THEN
      found := TRUE;
      mantissa := uVPerTick DIV tenPower;        (* range is 1 to 9 *)
      IF mantissa >= 5 THEN
        mantissa := 5;
      ELSIF mantissa = 3  THEN  (* experiment: was "mantissa >2". *)
        mantissa := 2;
      END;
      digChar := CHR( ORD("0") + mantissa);
      M2Strings.Concat( digChar, suffix, label);
      uVPerTick := mantissa * tenPower;
    END;
  END Try;

BEGIN (* procedure SetTickIntervalAndLabel *)
  WITH curMontInfoPtr^.MI.chanSpecs[ montChan]^ DO    (* shorthand CH *)
    pixPerDisp := CH.yPanelBottom - CH.yPanelStart;
    (* we compute first estimate of pixels per tick, to be revised later. *)
    pixPerTick := Numbers.Min( pixPerDisp DIV 2, maxPixelsPerTick);
    uVPerTick := Numbers2.MulDiv( CH.uVPerDisp, pixPerTick, pixPerDisp);

    uVPerTick := Numbers.Min( CH.uVPerDisp DIV 2,
          Numbers2.MulDiv( CH.uVPerDisp, maxPixelsPerTick, pixPerDisp));

    IF uVPerTick = 0 THEN
      uVPerTick := 1;
    END;
    found := FALSE;
    Try(10000,"0K");
    Try( 1000,"K");
    Try(  100,"00");
    Try(   10,"0");
    Try(    1,"");
    (* We now have uVPerTick and the label string computed. *)
    CH.tickLabel := label;
    CH.yPixPerTickMULT :=
        Numbers2.MulDiv( uVPerTick, pixPerDisp * TICKMULT, CH.uVPerDisp);
  END;
END SetTickIntervalAndLabel;




PROCEDURE PlotChannelLabels( thisChan : ScopMontage.MontChanRange);
  (* Local proc. *)
  (* put out the label (or what's left of it) for the given channel. *)
  (* All label positions and occurences have previously been determined *)
  (* and stored, so there's not much to do here. *)
  VAR
    flagLabel : ARRAY [0..DigScop0.FlagsWidth] OF CHAR;

  PROCEDURE MakeFlagLabel(flags : DigScop0.MontChanFlagSet) : BOOLEAN;
  BEGIN
    IF DigScop0.mcfLoFilter IN flags THEN
      IF DigScop0.mcfHiFilter IN flags THEN
        flagLabel := "fB";
      ELSE
        flagLabel := "fL";
      END;
    ELSE
      IF DigScop0.mcfHiFilter IN flags THEN
        flagLabel := "fH";
      ELSE
        RETURN FALSE;
      END;
    END; (* if *)
    RETURN TRUE;
  END MakeFlagLabel;

BEGIN
  WITH curMontInfoPtr^ DO                      (* shorthand MI *)
    WITH MI.chanSpecs[thisChan]^ DO            (* shorthand CH *)
      IF (subjectSeqNum = 0) OR (subjectSeqNum = CH.subjSeqNum) THEN
        SetForeground0;
      ELSE
        SetForeground( PassColor.InactiveChan);
      END;
      WITH curMontChansPtr^[thisChan] DO  (* shorthand MC *)
        PutOutOneLabelLine( MC.subjectLabel, CH.xSubjLabel, CH.ySubjLabel);
        PutOutOneLabelLine( MC.signalLabel,CH.xSignalLabel,CH.ySignalLabel);
        PutOutOneLabelLine( CH.tickLabel,  CH.xCalibLabel,CH.yCalibLabel);
      END;
      IF MakeFlagLabel(CH.montChanFlags) THEN
        PutOutOneLabelLine(flagLabel, CH.xFlagsLabel, CH.yFlagsLabel);
      END;
    END;
  END;
  SetForeground0;
END PlotChannelLabels;


PROCEDURE RedrawActiveChanLabels;
BEGIN
  ClearActiveChanLabels;
  PlotChannelLabels( activeChan);
END RedrawActiveChanLabels;


PROCEDURE OscDrawAndLabelAxes;
  (* Switch to graphics mode if necessary. *)
  (* Erase screen, draw labels and axes for channels in current montage *)
  (* call AFTER OscMontageInit, OscSetCurMont and BEFORE OscDisplayChunk. *)
  (* NOTE: the vertical bars, labels, and zerocrossing lines are not REALLY *)
  (* axes, just reference points. *)
  (* WARNING: display will be turned off on return. Call DisplayOn soon, *)
  (* e.g. by calling OscDisplayChunk. *)

  VAR
    chanIndx : ScopMontage.MontChanRange;

BEGIN
  IF displayMode = textMode THEN
    VGAGraphics.GraphicsMode( TRUE);
    GraphText.SetGraphicText;
    displayMode := blankGraphics;    (* until DisplayOn is called. *)
  END;
  VGAGraphics.ClearScreen;

  (* Initialize panel width if this has not yet been done. *)
  IF curPanelWidthSecs = 0 THEN
    OscSetHorizWidth( 0);
  END;

  DrawCompleteYAxes;
  DrawHorizLabels;
  DrawGrids;
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    (* (re)scale the montage horizontally if necessary *)
    IF MI.needsHorizRescale THEN
      HorizScale;
    END;
    FOR chanIndx:= ScopMontage.MinMontChan  TO lastChanInCurMont DO
      PlotChannelLabels( chanIndx);
    END;
  END;
  DigScopDraw.InitBeforeFirstDataChunk;
  IF displayMode=blankGraphics THEN
    VGAGraphics.DisplayOn( TRUE);
    displayMode := graphicsMode;
  END;
END OscDrawAndLabelAxes;


PROCEDURE OscSetCurMont( whichMontage : ScopMontage.MontageRange );
  (* set the current montage.  All subsequent calls affect this montage. *)
  (* MUST be called right after OscAllocInitMont *)
  (* NOTE: Because this also is called internally to temporarily switch *)
  (* montages without actually changing the display, this should not *)
  (* make any irreversible changes. I.e. it should just set shorthand *)
  (* pointers etc. *)
BEGIN
  WITH DigScop0.allMont[ whichMontage ]^ DO              (* starts with MI. *)
    (* validate the montage number *)
    IF (MI.montagePtr = NIL) OR
       (MI.montagePtr^.OM.nChans = 0)
    THEN
      HALT;
    END;
    curMontage := whichMontage;
    curMontInfoPtr := DigScop0.allMont[ whichMontage];
    WITH MI.montagePtr^ DO
      lastChanInCurMont := OM.nChans-1;
      curMontChansPtr :=
          DigScopDraw.MontChanArrPtr(SYSTEM.ADR(chanData));(**** COERCION *)
    END;
    activeChan := MI.activeChan;
    cursorIsSet := activeChan # NoChannel;
    IF cursorIsSet THEN
      activeChanPtr := MI.chanSpecs[activeChan];
    ELSE
      activeChanPtr := NIL;
    END;
  END;
END OscSetCurMont;


PROCEDURE FirstClearableRowForActivePanel() : Ycoord;
  (* Local proc. *)
BEGIN
  IF activeChan=0 THEN
    RETURN DigScop0.YPanelsMin;
  ELSE
    RETURN curMontInfoPtr^.MI.chanSpecs[activeChan-1]^.CH.yPanelBottom+1;
  END;
END FirstClearableRowForActivePanel;


PROCEDURE LastClearableRowForActivePanel() : Ycoord;
  (* Local proc. *)
BEGIN
  IF activeChan = lastChanInCurMont THEN
    RETURN DigScop0.YPanelsMax;
  ELSE
    RETURN curMontInfoPtr^.MI.chanSpecs[activeChan+1]^.CH.yPanelStart-1;
  END;
END LastClearableRowForActivePanel;


PROCEDURE ClearRectangleActivePanel( startCol, stopCol : CARDINAL);
  (* Local proc; For active column, clear panel area *)
BEGIN
  VGAGraphics.ClearRectangle( startCol, stopCol,
                              FirstClearableRowForActivePanel(),
                              LastClearableRowForActivePanel());
END ClearRectangleActivePanel;


PROCEDURE ClearActiveChanLabels;
BEGIN
  ClearRectangleActivePanel(0, curMontInfoPtr^.MI.firstTickCol-1);
END ClearActiveChanLabels;


PROCEDURE ClearAllChanLabels;
BEGIN
  VGAGraphics.ClearRectangle( 0, curMontInfoPtr^.MI.firstTickCol-1,
                              DigScop0.YPanelsMin, DigScop0.YPanelsMax);
END ClearAllChanLabels;


PROCEDURE OscClearScreen;
  (* Clears the current montage screen of all displayed data. *)
  (* Does not affect screen variables, labeling, or scaling. *)
BEGIN
  DigScopDraw.ClearAllPanelData( curMontInfoPtr);
  DrawGrids;
  DigScopDraw.InitBeforeFirstDataChunk;
END OscClearScreen;


PROCEDURE OscClearCurrentChan;
  (* Clear the panel containing the cursor, in the current montage. *)
  (* Only for use when the entire screen has already been drawn, and one *)
  (* channel is now about to be redrawn by OscDisplayChunk. *)
BEGIN
  IF cursorIsSet THEN
    WITH curMontInfoPtr^ DO                     (* shorthand MI *)
      ClearRectangleActivePanel( MI.xGraphStart DIV CharWidth, ScreenWidthChars-1);
      DrawGridOneChan( activeChan,
                             MI.xGraphStart, MI.xGraphStart + MI.xGraphSize);
      DigScopDraw.InitBeforeFirstDataChunk;
    END;
  END;
END OscClearCurrentChan;


PROCEDURE ChanIsClearable(tolerance : CARDINAL) : BOOLEAN;
  (* Returns FALSE when there appears to be overlap between this and an *)
  (* adjacent channel's data, so that it is likely that OscClearCurrent *)
  (* channel would not be completely successful. This is done by scanning *)
  (* a horizontal line of pixels between adjacent channels, looking for *)
  (* non-blank pixels. *)
  (* tolerance is the largest number of non-blank pixels whose presence on *)
  (* pixel row should be ignored. *)
  VAR
    firstCol : INTEGER;      (* first (char) column to be checked. *)

  PROCEDURE RowIsClear( yPix : Ycoord) : BOOLEAN;
  BEGIN
		RETURN VGAGraphics.CountNonBlankPixels(yPix, firstCol,ScreenWidthChars-1)
			     <= tolerance;
  END RowIsClear;

BEGIN (* procedure ChanIsClearable *)
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    IF cursorIsSet THEN
      firstCol := MI.firstTickCol + LastTickRelativeCol + 1;
      IF activeChan # 0 THEN
        (* check panel above: *)
        IF NOT RowIsClear( FirstClearableRowForActivePanel()) THEN
          RETURN FALSE;
        END;
      END;
      IF activeChan # lastChanInCurMont THEN
        (* check panel below: *)
        IF NOT RowIsClear( LastClearableRowForActivePanel()) THEN
          RETURN FALSE;
        END;
      END;
    END; (* if cursorIsSet *)
  END; (* with curMontInfoPtr^ *)
  RETURN TRUE;
END ChanIsClearable;


PROCEDURE NextChunkNumber( nextChunkNum : PassTypes.ChunkNumber);
  (* Usually called before starting or restarting a screenful of info. *)
  (* Identifies the starting point of that screen, for use in labelling. *)
  (* If the screen was strictly in sequence, should not be necessary. *)
BEGIN
  DigScopDraw.NextChunkNumber( nextChunkNum);
END NextChunkNumber;


PROCEDURE ClearChunksAhead;
  (* Clears out a section of the screen ahead of new data in order to *)
  (* separate the old from the new. *)
  (* Is designed to be called just before OscDisplayChunk(..,TRUE). *)
  VAR
    montChan   : ScopMontage.MontChanRange;
    xPixBaseStart, xPixBaseStop : CARDINAL;
BEGIN
  DigScopDraw.ClearChunksAhead( curMontInfoPtr, xPixBaseStart, xPixBaseStop);
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    FOR montChan := ScopMontage.MinMontChan  TO lastChanInCurMont DO
      DrawGridOneChan( montChan, xPixBaseStart, xPixBaseStop);
    END;
  END;
END ClearChunksAhead;


PROCEDURE OscDisplayChunk
          ( bufPtr           : SYSTEM.ADDRESS;
            firstChan,
            lastChan         : ScopMontage.MontChanRange; (* disp which chans? *)
            VAR outOfBounds  : BOOLEAN
          );
  (* Displays a section of data in the current montage.
    Any channels not in the montage are ignored.
    Call repeatedly AFTER OscDrawAndLabelAxes.
    If only redrawing some channels, first call OscClearCurrentChan.
    Sets outOfBounds if first point on page displays in another chan's panel.
  *)
BEGIN
  DigScopDraw.OscDisplayChunk( bufPtr, curMontInfoPtr, curMontChansPtr,
                               firstChan, lastChan, outOfBounds);
END OscDisplayChunk;


PROCEDURE DrawVerticalBar;
  (* draw a vertical line between the prvevious and the next chunk of data. *)
  (* Limitation: if you try to draw a bar before the first chunk of a *)
  (* screen, the coordinate will be undefined. *)
BEGIN
  DigScopDraw.DrawVerticalBar;
END DrawVerticalBar;



PROCEDURE OscSetHorizWidth( newPanelWidthSecs : CARDINAL );
  (* Change the panel width specification before drawing a new screen. *)
  (* Does not itself cause any change to screen; DrawAndLabelAxes must *)
  (* be called afterwards, before any more data is displayed. *)
  (* (Internal note: this is because DrawAndLabelAxes will call HorizScale *)
  (*  and DrawHorizLabels, which must follow this call. Alternatively, *)
  (*  they can be called directly after this proc, as in OscHorizScale.) *)
  VAR
    montIndx : ScopMontage.MontageRange;
BEGIN
  (* flag all montages - they must be rescaled before being drawn. *)
  FOR montIndx := ScopMontage.MinMontNum TO ScopMontage.nMontages DO
    DigScop0.allMont[ montIndx ]^.MI.needsHorizRescale := TRUE;
  END;
  IF newPanelWidthSecs = 0 THEN
    curPanelWidthSecs := ScopMontage.SCM.panelWidthSecs;
  ELSE
    curPanelWidthSecs := newPanelWidthSecs;
  END;
  chunksPerPanel := curPanelWidthSecs * DTConfig.COI.NFIFOBufsPerSec;
  (* Generate the parts of the panelWidthLabel *)
  StrConv.CardinalToStr( curPanelWidthSecs, 3, panelWidthLabel );
  StrEdit.Append( panelWidthLabel, " Sec" );
  DigScopDraw.NotifyNewWidth( curPanelWidthSecs, chunksPerPanel);
END OscSetHorizWidth;


PROCEDURE HorizScale;
  (* Internal proc. *)
  (* Scales all of the time (x) dimension variables for current montage. *)
  VAR
    chanIndx : ScopMontage.MontChanRange;
    totPix : MixedFixed;
    pixPerChunk : MixedFixed;
BEGIN (* procedure HorizScale *)
  (* horizontal scaling affects current montage, all channels *)
  (* Width has been set - recompute variables for cur montages *)
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    totPix.whole:= MI.xGraphSize;
    totPix.fraction := 0;
    pixPerChunk.long := totPix.long DIV VAL(LONGINT,chunksPerPanel);
    MI.pixPerChunkMULT := pixPerChunk.long;
    (* used for blanking area of screen; # to actual data chunk size *)
    MI.chunkWidthInBytes := Numbers.Max( 1, pixPerChunk.whole DIV CharWidth);

    FOR chanIndx:= ScopMontage.MinMontChan  TO lastChanInCurMont DO
      MI.chanSpecs[chanIndx]^.CH.xPixelsPerPointMULT :=
          pixPerChunk.long DIV
          VAL(LONGINT, DTChannels.CHI.ChannelInfo[ DigChanNum(chanIndx) ]
                                 .OCH.nSamplesPerBuf
             );
    END; (* for chanIndx*)
    (* mark montage as having been scaled *)
    MI.needsHorizRescale := FALSE;
  END; (* with curMontInfoPtr^ *)
END HorizScale;


PROCEDURE OscHorizScale( newPanelWidthSecs : CARDINAL );
  (* Adjust the time axis to the indicated width.  The size of the blank *)
  (* vertical section, if any, will also change.  Applies to all channels in *)
  (* the current montage and all future montages. *)
  (* Zero value for newPanelWidthSecs means return to original value. *)
  (* Should only be called when there are no data points on the screen yet: *)
  (* after DrawAndLabelAxes or ClearScreen. *)
  (* Causes horizontal labels to be redrawn, no other direct screen effect. *)
BEGIN
  OscSetHorizWidth( newPanelWidthSecs );
  HorizScale;
  DrawHorizLabels;
END OscHorizScale;


PROCEDURE ConstrainYBaseAdjust( VAR yBaseAdjust : INTEGER;
																	  yBaseAdjust0 : INTEGER );
  (* ensure that ABS(yBaseAdjust0 + yBaseAdjust) <= MaxBaseAdjust,
 	   being careful to avoid overflow during testing. *)
BEGIN
	IF yBaseAdjust0 > MaxBaseAdjust - yBaseAdjust THEN
		yBaseAdjust := MaxBaseAdjust - yBaseAdjust0;
	ELSIF yBaseAdjust0 < -MaxBaseAdjust - yBaseAdjust THEN
		yBaseAdjust := -MaxBaseAdjust - yBaseAdjust0;
  END;
END ConstrainYBaseAdjust;


PROCEDURE VertScale
          ( hexPercent      : CARDINAL;
            whichChan    : ScopMontage.MontChanRange
          );
  (* Local proc. *)
  (* Scales the vertical (y) signal axis *)
  (* hexPercent is a hexPercent relative to the original scale. *)
  VAR
    tempAdjust : CARDINAL;
    oldScale   : INTEGER;
BEGIN (* procedure VertScale *)
  WITH curMontInfoPtr^.MI.chanSpecs[whichChan]^ DO   (* shorthand CH *)
    WITH curMontChansPtr^[ whichChan ] DO     (* shorthand MC *)
      oldScale := CH.yScaleFactor;
      CH.hexPercentScale := hexPercent;
      IF hexPercent = Gain100Percent THEN
        (* this is also done during initialization *)
        (* restore to the original condition *)
        CH.uVPerDisp    := MC.uVPerDisp;            (* restore *)
        CH.yScaleFactor := CH.yScaleFactorOrig;
      ELSE
        IF hexPercent < CH.maxPercentGain THEN
          (* yScaleFactor is kept (by maxPercentGain) <= MAX(INTEGER): *)
          CH.yScaleFactor := Numbers2.MulDiv( CH.yScaleFactorOrig,
                               hexPercent, Gain100Percent);
          (* yScaleFactor is used as a divisor, so must be checked. *)
          CH.yScaleFactor := Numbers.IntMax( 1, CH.yScaleFactor );
        ELSE
          CH.hexPercentScale := CH.maxPercentGain;
          (* can't shrink graph enough, so do the best possible *)
          CH.yScaleFactor := MAX(INTEGER);
        END;
        CH.uVPerDisp := Numbers.Max( 1,
           Numbers2.MulDiv( MC.uVPerDisp, CH.yScaleFactor,CH.yScaleFactorOrig)
          );
      END; (* if hexPercent *)

      (* set CH.alarmLim. This is the number of sample units summed over
        the chunk (buffer), in white noise which is distributed uniformly
        over the new display range, scaled down by AlarmMult (a constant
        used for convenience of computation),
        and also scaled down by noiseThresholdPercent.

        White noise rectified differences would average range/3.
      *)
      (* First we compute full display scale range in sample units.
        Note: samples = pixels * yScaleFactor / YMULT.
        By applying YMULT at this point, we are increasing the threshold's
        possible range, and decreasing its possible sensitivity.
        (In case user wants to set gain low to avoid noise detection).
      *)
      tempAdjust := Numbers2.MulDiv( CH.yPanelBottom - CH.yPanelStart,
                                     CH.yScaleFactor, DigScop0.YMULT);
      (* Then we scale it to the threshold level per sample difference: *)
      tempAdjust := Numbers2.MulDiv( tempAdjust,
                                     curMontInfoPtr^.MI.noiseThresholdPercent,
                                     3 * 100);
      (* Finally we factor in the buffer size and the AlarmShift scale: *)
      CH.alarmLim := Numbers2.MulDiv( tempAdjust,
          DTChannels.CHI.ChannelInfo[MC.channelNumber].OCH.nSamplesPerBuf - 1,
          DigScop0.AlarmMult);

      SetTickIntervalAndLabel( whichChan);

      IF CH.yBaseAdjust # 0 THEN
        (**** Note the following is not strictly invertible, because of
         ***  rounding errors. If we want to preserve baseline offset
         ***  through multiple adjustments, we would need to maintain
         ***  an offset scale that is not rounded during vertical scaling.
        *)
				tempAdjust := Numbers.Min( MaxBaseAdjust,
            Numbers2.MulDiv( ABS(CH.yBaseAdjust), oldScale, CH.yScaleFactor));
        IF CH.yBaseAdjust > 0 THEN
          CH.yBaseAdjust := tempAdjust;
        ELSE
          CH.yBaseAdjust := -INTEGER(tempAdjust);
        END;
      END; (* if CH.yBaseAdjust *)
      CH.yBaseAdjust0  := MC.centerDispSampleMULT DIV CH.yScaleFactor;
      IF NOT (ScopMontage.mcsInvertPolarity IN MC.montChanSpecFlags) THEN
				CH.yBaseAdjust0  := -CH.yBaseAdjust0;
			END; (* if *)
			ConstrainYBaseAdjust( CH.yBaseAdjust, CH.yBaseAdjust0);
    END; (* with *)
  END; (* with *)
END VertScale;


PROCEDURE ChangeGain( how : INTEGER);
  (* For current panel only, increase (if > 0) or decrease (if < 0) or
    reset to original (if = 0) the gain.
    Call before and/or between calls to OscDisplayChunk
    Causes tickmarks to be redrawn.
    At present, 3 keystrokes either halves or doubles the gain.
  *)

  CONST
    (* ratio of these two is approx cube root of 2 *)
    Root2Top = 13107;
    Root2Bot = 10403;
  VAR
    hexPercent : CARDINAL;
BEGIN (* procedure ChangeGain *)
  IF cursorIsSet THEN
    hexPercent := activeChanPtr^.CH.hexPercentScale;
    IF how = 0 THEN
      hexPercent := Gain100Percent;
    ELSIF how > 0 THEN
      hexPercent := Numbers2.MulDiv( hexPercent, Root2Top, Root2Bot)
    ELSE
      hexPercent := Numbers2.MulDiv( hexPercent, Root2Bot, Root2Top)
    END;
    IF hexPercent < 2 THEN
      hexPercent := 2;       (* because 1 * root(2) = 1, so would be stuck *)
    ELSIF (hexPercent >= 225) AND (hexPercent <= 290) THEN
      (* re-normalize to 100%, to avoid drift. *)
      hexPercent := Gain100Percent;
    END;
    VertScale( hexPercent, activeChan);
    RedrawActiveYAxis;
    RedrawActiveChanLabels;
    DrawActiveCursor;
  END;
END ChangeGain;



PROCEDURE TurnOffActiveChanVars;
BEGIN
  curMontInfoPtr^.MI.activeChan := NoChannel;
  activeChan    := NoChannel;
  cursorIsSet   := FALSE;
  activeChanPtr := NIL;
END TurnOffActiveChanVars;


PROCEDURE TurnOffActiveChan;
  (* turn off any active cursor in current montage. *)
BEGIN
  IF cursorIsSet THEN
    RedrawActiveYAxis;
  END;
  TurnOffActiveChanVars;
END TurnOffActiveChan;


PROCEDURE PutCursor( montChan : ScopMontage.MontChanRange );
  (* turn on the active panel cursor on the given panel. *)
  CONST
    HalfCharHeight = CharHeight DIV 2;
    CursorChar = "Ý";

BEGIN
  IF montChan > lastChanInCurMont THEN
    HALT;
  END;
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    IF cursorIsSet AND (activeChan # montChan) THEN
      (* there was a different active cursor; remove it and redraw tick mark. *)
      RedrawActiveYAxis;
    END;
    (* and place the cursor where it should be, setting activeChan *)
    SetForeground( PassColor.ActiveChanCursor);
    PutOutOneLabelLine( CursorChar, MI.xLineStart + 1,
                MI.chanSpecs[montChan]^.CH.yBaseLine + HalfCharHeight );
    SetForeground0;
    MI.activeChan := montChan;
    activeChan    := montChan;
    activeChanPtr := MI.chanSpecs[activeChan];
    cursorIsSet := TRUE;
  END;
END PutCursor;

PROCEDURE DrawActiveCursor;
  (* local proc. Just draw cursor on active channnel. *)
BEGIN
  PutCursor( activeChan);
END DrawActiveCursor;


PROCEDURE SetFirstAndLastChan( VAR first, last : ScopMontage.MontChanRange);
  (* Internal. Set up for operating either on current or on all chans. *)
BEGIN
  IF cursorIsSet THEN
    first := activeChan;
    last  := activeChan;
  ELSE
    first := ScopMontage.MinMontChan;
    last  := lastChanInCurMont;
  END;
END SetFirstAndLastChan;


PROCEDURE ToggleGrid;
  (* For current panel (or all chans) in current montage, toggle/rotate *)
  (* grid request. (Does not draw anything.) *)
  (* Now cycles grid colors, omitting black and white. *)
  CONST
    NumGridTypes = 1 + ORD(MAX(GridSpacingEnum));
  VAR
    chanIndx, first, last : ScopMontage.MontChanRange;
BEGIN
  SetFirstAndLastChan( first, last);
  FOR chanIndx := first TO last DO
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO    (* shorthand CH *)
      CH.gridSpacing := (CH.gridSpacing + 1) MOD NumGridTypes;
    END;
  END;
END ToggleGrid;


PROCEDURE CycleGridColors( inc : INTEGER);
  (* For current panel (or all chans) in current montage, *)
  (* advance (forward or backward) through the cycle of possible grid colors. *)
  VAR
    chanIndx, first, last : ScopMontage.MontChanRange;
BEGIN
  SetFirstAndLastChan( first, last);
  FOR chanIndx := first TO last DO
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO    (* shorthand CH *)
      INC( CH.gridColor);
      IF CH.gridColor > ORD(PassColor.MaxGrid) THEN
        CH.gridColor := ORD(PassColor.MinGrid);
      END;
    END;
  END;
END CycleGridColors;


PROCEDURE ToggleTruncation( truncateOn : BOOLEAN);
  (* for active channel if any, else for montage *)
  (* It's up to DTMonAct to call for clear/redraw as needed. *)
  VAR
    chanIndx, first, last : ScopMontage.MontChanRange;
BEGIN
  SetFirstAndLastChan( first, last);
  FOR chanIndx := first TO last DO
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO    (* shorthand CH *)
      DigScop0.SetFlagTo(CH.montChanFlags, DigScop0.mcfTruncation, truncateOn);
    END;
  END;
END ToggleTruncation;


PROCEDURE TurnsFiltersOnOrOff( loFilterOn, hiFilterOn : BOOLEAN);
  (* for active channel if any, else for montage. *)
  VAR
    chanIndx, first, last : ScopMontage.MontChanRange;
BEGIN
  IF cursorIsSet THEN
    ClearActiveChanLabels;
  ELSE
    ClearAllChanLabels;
  END;
  SetFirstAndLastChan( first, last);
  FOR chanIndx := first TO last DO
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO    (* shorthand CH *)
      DigScop0.SetFlagTo(CH.montChanFlags, DigScop0.mcfLoFilter, loFilterOn);
      DigScop0.SetFlagTo(CH.montChanFlags, DigScop0.mcfHiFilter, hiFilterOn);
      INCL(CH.montChanFlags, DigScop0.mcfFilterChanged);
    END;
    PlotChannelLabels( chanIndx);
  END;
END TurnsFiltersOnOrOff;


PROCEDURE FilterSetSub( cut : REAL; hiFlag : BOOLEAN) : BOOLEAN;
  VAR
    chanIndx, first, last : ScopMontage.MontChanRange;
    digChan : CARDINAL;
BEGIN
  SetFirstAndLastChan( first, last);
  FOR chanIndx := first TO last DO
    digChan := DigChanNum(chanIndx);
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO        (* shorthand CH *)
      IF hiFlag THEN
        IF NOT ScopMontage.ValidateHiFilterLimit( cut, digChan, CH.hiFilter10)
        THEN
          RETURN FALSE;
        END;
      ELSE
        IF NOT ScopMontage.ValidateLoFilterLimit( cut, digChan, CH.loFilter1000)
        THEN
          RETURN FALSE;
        END;
      END; (* if *)
      INCL(CH.montChanFlags, DigScop0.mcfFilterChanged);
    END; (* with *)
  END; (* for *)
  RETURN TRUE;
END FilterSetSub;

PROCEDURE SetFilterLimitLo( cut : REAL ) : BOOLEAN;
  (* changes the low filter cutoff value for the active channel or all channels. *)
BEGIN
  RETURN FilterSetSub(cut, FALSE);
END SetFilterLimitLo;


PROCEDURE SetFilterLimitHi( cut : REAL ) : BOOLEAN;
  (* changes the high filter cutoff value for the active channel or all channels. *)
BEGIN
  RETURN FilterSetSub(cut, TRUE);
END SetFilterLimitHi;


PROCEDURE AdjustBaseline( where : INTEGER);
  (* For active channel. If where < 0, moves signal down. If > 0, moves *)
  (* signal up. If =0, resets baseline to default. *)
  CONST
    AdjustRatio = 16;(* adjustment moves panel range by 1/16 of its height. *)
  VAR
    increment : INTEGER;
BEGIN
  IF cursorIsSet THEN
    WITH activeChanPtr^ DO
      increment := INTEGER(
                   (CH.yPanelBottom - CH.yPanelStart) DIV AdjustRatio + 1);
      IF where = 0 THEN
        CH.yBaseAdjust := 0;
      ELSIF where < 0 THEN
        (* move signal down, i.e. increase y pixels. *)
				INC(CH.yBaseAdjust, increment);
      ELSE
				DEC(CH.yBaseAdjust, increment);
      END;
			ConstrainYBaseAdjust( CH.yBaseAdjust, CH.yBaseAdjust0);
    END; (* with activeChanPtr^ *)
  END; (* if cursorIsSet *)
END AdjustBaseline;


PROCEDURE ResetChan( montChan : ScopMontage.MontChanRange);
  (* local proc. Applies to current montage. Doesn't draw anything. *)
BEGIN
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    WITH MI.chanSpecs[montChan]^ DO               (* starts with CH. *)
      WITH curMontChansPtr^[montChan] DO  (* shorthand MC *)
        CH.gridSpacing   := ORD(FineGrid);
        (* Revert filter settings to initial values: *)
        CH.loFilter1000 := MC.loFilter1000;
        CH.hiFilter10   := MC.hiFilter10;
        DigScop0.SetFlagTo( CH.montChanFlags, DigScop0.mcfLoFilter,
                            ScopMontage.mcsLoFilter IN MC.montChanSpecFlags);
        DigScop0.SetFlagTo( CH.montChanFlags, DigScop0.mcfHiFilter,
                            ScopMontage.mcsHiFilter IN MC.montChanSpecFlags);
      END;
      INCL(CH.montChanFlags, DigScop0.mcfFilterChanged);
      CH.gridColor     := ORD(PassColor.DefaultGrid);

      INCL(CH.montChanFlags, DigScop0.mcfTruncation);
      CH.yBaseAdjust   := 0;
      DigScop0.SetFlagTo( CH.montChanFlags, DigScop0.mcfAlarmEnabled,
                          DTConfig.COI.AnalysisMode = DTConfig.Digitization);
    END; (* with MI.chanSpecs *)
  END; (* with curMontInfoPtr^ *)
  VertScale( Gain100Percent, montChan); (* uses yBaseAdjust, sets yBaseAdjust0. *)
END ResetChan;


PROCEDURE ResetCurrentChan;
  (* Reset current panel, but not width. Redraws panel labels and axes. *)
  (* Leaves the channel active. *)
  (**** Question: do I want ResetCurrentChan to make the chan inactive? *)
BEGIN
  IF cursorIsSet THEN
    ResetChan(activeChan);
    RedrawActiveYAxis;
    DrawActiveCursor;
    RedrawActiveChanLabels;
  END;
END ResetCurrentChan;


PROCEDURE ResetMontage( allMontages : BOOLEAN);
  (* Reset current/all montages to original settings. Doesn't redraw anything*)
  (* If allMontages, also resets width. *)
  VAR
    montIndx, saveCurMont : ScopMontage.MontageRange;
    chanIndx : ScopMontage.MontChanRange;

  PROCEDURE ResetCurrMont;
  BEGIN
    TurnOffActiveChanVars;
    WITH curMontInfoPtr^ DO                     (* shorthand MI *)
      MI.noiseThresholdPercent := ScopMontage.montageSpecs.
                        montPtrArray[ curMontage]^.OM.noisePercentThreshold;
      FOR chanIndx := ScopMontage.MinMontChan TO lastChanInCurMont DO
        ResetChan(chanIndx);
      END;

    END;
  END ResetCurrMont;

BEGIN (* procedure ResetMontage *)
  IF allMontages THEN
    OscSetHorizWidth( 0);
    saveCurMont := curMontage;
    FOR montIndx := ScopMontage.MinMontNum TO ScopMontage.nMontages DO
      OscSetCurMont( montIndx);
      ResetCurrMont;
    END;
    OscSetCurMont( saveCurMont);
  ELSE
    ResetCurrMont;
  END;
END ResetMontage;


(* The following procs report info about the current state of Digscope. *)

PROCEDURE ReportCurrentMontage() : ScopMontage.MontageRange;
BEGIN
  RETURN curMontage;
END ReportCurrentMontage;


PROCEDURE ReportCurrentChannel() : ScopMontage.MontChanCount;
  (* returns NoChannel if no active channel set. *)
BEGIN
  RETURN activeChan;
END ReportCurrentChannel;


PROCEDURE ReportMaxScreenWidth() : CARDINAL;
  (* Returns the maximum screen width allowed in seconds. *)
  (* Call after all montages have been initialized. *)
BEGIN
  RETURN DigScop0.maxPanelSeconds;
END ReportMaxScreenWidth;


PROCEDURE ReportCurrentWidth() : CARDINAL;
  (* return current width of screens/panels in seconds. *)
BEGIN
  RETURN curPanelWidthSecs;
END ReportCurrentWidth;


PROCEDURE ReportNumChunksInBlankTime() : CARDINAL;
  (* return number of chunks (rounded up) in the pre-display blank interval. *)
BEGIN
  WITH curMontInfoPtr^ DO    (* shorthand MI *)
    RETURN (MI.blankWidthInBytes + MI.chunkWidthInBytes - 1) DIV
           MI.chunkWidthInBytes;
  END;
END ReportNumChunksInBlankTime;


PROCEDURE ReportLastChan() : ScopMontage.MontChanCount;
  (* return number of last panel/channel in current montage *)
BEGIN
  RETURN lastChanInCurMont;
END ReportLastChan;


PROCEDURE ReportFilterLimits( VAR loFilterCut, hiFilterCut : REAL );
  (* return the filter cutoff values for the active channel.
    If no channel is active and cutoffs are different for different channels,
    returns -1.
   *)
  VAR
    first, last, chanIndx : ScopMontage.MontChanRange;
    loTemp, hiTemp : REAL;
BEGIN
  SetFirstAndLastChan( first, last);
  FOR chanIndx := first TO last DO
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO        (* shorthand CH *)
      loTemp := FLOAT(CH.loFilter1000) / 1000.0;
      hiTemp := FLOAT(CH.hiFilter10) / 10.0;
      IF chanIndx = first THEN
        loFilterCut := loTemp;
        hiFilterCut := hiTemp;
      ELSE
        IF loFilterCut # loTemp THEN
          loFilterCut := -1.0;
        END;
        IF hiFilterCut # hiTemp THEN
          hiFilterCut := -1.0;
        END;
      END;
    END;
  END; (* for *)
END ReportFilterLimits;



PROCEDURE DigChanNum( montChan : ScopMontage.MontChanRange
                    ) : PassTypes.ChannelRange;
  (* Return the dig chan number of specified channel in current montage. *)
BEGIN
  RETURN curMontChansPtr^[montChan].MC.channelNumber;
END DigChanNum;


PROCEDURE NotifyNewSubjSeq( subjSeqNum : CARDINAL);
  (* Client should call this when the current (active) subject sequence
     number changes. If subjSeqNum is 0, then there is no active ssn.
  *)
BEGIN
  subjectSeqNum := subjSeqNum;
  DigScopDraw.NotifyNewSubjSeq( subjSeqNum);
END NotifyNewSubjSeq;


PROCEDURE ToggleAlarm;
  (* Toggle alarm on/off for current channel if any. If no current channel,
    turn all channels on if any are off, else turn all channels off.
  *)
  VAR
    chanIndx, first, last : ScopMontage.MontChanRange;
    prev, newToggleValue : BOOLEAN;
BEGIN
  SetFirstAndLastChan( first, last);
  newToggleValue := FALSE;
  FOR chanIndx := first TO last DO
    IF NOT (DigScop0.mcfAlarmEnabled IN
            curMontInfoPtr^.MI.chanSpecs[chanIndx]^.CH.montChanFlags)
    THEN
      newToggleValue := TRUE;
    END;
  END;
  FOR chanIndx := first TO last DO
    WITH curMontInfoPtr^.MI.chanSpecs[chanIndx]^ DO        (* shorthand CH *)
      IF (DigScop0.mcfAlarmEnabled IN CH.montChanFlags) # newToggleValue THEN
        DigScop0.SetFlagTo( CH.montChanFlags, DigScop0.mcfAlarmEnabled,
                            newToggleValue);
        OneChanTicksAndBar( chanIndx);
        IF chanIndx = activeChan THEN
          DrawActiveCursor;
        END;
      END;
    END; (* with curMontInfoPtr^.MI.chanSpecs *)
  END;
  IF alarmNoiseOn THEN
    IF newToggleValue THEN
      DigScopDraw.BeginBriefNoise;
    ELSE
      (* Stop the current noise *)
      DigScopDraw.TurnNoiseOff;
    END;
  END; (* if alarmNoiseOn *)
END ToggleAlarm;


PROCEDURE ToggleNoise;
  (* Toggle alarm noise on/off, for current channel if any, else overall. *)
BEGIN
  alarmNoiseOn := NOT alarmNoiseOn;
  IF alarmNoiseOn THEN
    DigScopDraw.BeginBriefNoise;
  END;
  DigScopDraw.NotifyAlarmNoisy( alarmNoiseOn);
END ToggleNoise;


PROCEDURE NotifyAlarmSleep;
  (* Client calls this when alarm noise is put on sleep (silent pause). *)
BEGIN
  DigScopDraw.NotifyAlarmSleep;
END NotifyAlarmSleep;

PROCEDURE TurnNoiseOff;
  (* Turn noise physically off, though it may be restarted right away. *)
BEGIN
  DigScopDraw.TurnNoiseOff;
END TurnNoiseOff;


BEGIN  (* module DigScope *)
  initCalled := FALSE;
  subjectSeqNum := 0;
END DigScope. (* implementation module *)
(* CRC = 11686;104 03 05 07 51 40 *)