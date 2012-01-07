IMPLEMENTATION MODULE XYGraphs;
(*
Copyright (c) Delta Software, 1987-2004. All rights reserved.
System:     Pass Plus
Last Edit:  March 5, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Interface with low-level display routines. All details of
  screen layout, such as positions of windows, conversion between
  user units and pixels, etc, are confined to this module.

Revision History:
  July 6, 1990 - mbc.  New Module cloned from SmooDraw, Smooth dependencies
    (largely) removed.  Added lines are commented MBC in general.
  July 9, 1990 - mbc.  Change import of array pointer types, remove local
    modules.
  July 10, 1990 - mbc.  Clean up.
  July 12, 1990 - mbc.  Change definitions of XYNextXCoordinate,
    XYYCoordinate.
  July 16, 1990 - mbc.  Shift x-axis labels over a bit.
  July 29, 1990 - mbc.  Add XYClearVCursor, XYDrawVCursor, UserXtoPixels;
  November 4, 1990 - remove unnecessary AssignStr call.
  January 17, 1991 - in XYSetDrawXRange, increase xInterval if necessary.
  February 26, 1991 - mbc.  Expression too long for compiler in fp emulation.
  April 9, 1991 - use PassError for FatalError. Don't look for font file
    on dos path, just rely on Hercules.LoadFont to Find it.
  April 10, 1991 - fix new bug; reversed sense of LoadFont error check.
  April 17, 1991 - fix ancient bug in XYInitXCoord: rounding error leads
    to too large pixelwidth when few points span entire screen.
    Force more x-num labels when screen is expanded. Fix bug where last digit
    of x-num labels can be dropped (in XYDrawXLegend, wrong x pixel coord.)
  November 21, 1991 - ensure that DrawMark is case-insensitive.
  May 8, 1992 - in XYDrawYNumericLabels, put Y labels at cleaner coordinates,
    allow negative y labels. Use LNx constants for efficiency.
    Qualify some imports.
  November 21, 1992 - use SmartScreen.MaxCol, MaxRow, not 80 & 25!
  April 2-3, 1993 - revise to use VGAGraphics instead of Hercules.
    Remove DumpScreen, InitFont (not used).
    Add XYSwitchToText, XYBackToGraphics, XYVertLine.
    Add clumsy ModeDelay. Use Horiz/VertLine for ticks and axes.
  April 5-7, 1993 - pull all global variables (originally in local modules)
    back to start of module.
    Switching from text row to pixel row coordinates for window heights.
    Still keeping text column numbers for x numeric label.
    Add XYSetColor, XYClearYLabels.
    Make X numeric labels be evenly spaced when there are too many to fit.
    Have both long and short X tick marks (short when no numeric label).
  April 7-8, 1993 - Add XYSetTitleLine, and nTitle param to XYSetNumberWindows.
    This implements optional title lines below X numeric labels.

  July 30, 1993 - fix bug in DrawMark. Proc FillBlock had not been correctly
    adapted to VGAGraphics.HorizLine changes.
    Also improve x tick mark spacing when x axis has been magnified
    or reduced. (This section was unfinished and had been forgotten!)
    In proc XYInitXCoord, stop overflow of LastPoint when extreme x-axis
    scaling.
  August 31, 1993 - don't call ScrnUtl1.SetNormalColors( DspFiles.MainFrame)
    when switch to text mode (simpler, removes dependency on high-level
    Repertoire procs.
  September 4, 1993 - use REAL, not Real8.
    Update comments to procs. Simplify spec for XYYCoordinate.
    Add proc XYDescribeGrid, and changes to support grid lines.
    Don't exclude top of y-axis from regular tick/label/grid placement.
    Add enumeration VeryMany to NoneToMany, and slightly increase the
    number of increments for Some and Many. But don't let the numeric labels
    be squished too close together (thus we get tick marks only in places.)
  September 8, 1993 - improve logic for placement of y numeric labels;
    still somewhat resolution-dependent, however (though not explicitly so).
  March 15, 1994 - in XYDrawMark, change marks so that they are centered on
    the x-coordinate rather than extending to the right of that coordinate.
    Add enumeration RequestExact, and param exactRequest to proc
    XYSetYNumericFormat, and new proc XYDrawYTextLabels.
  March 20-21, 1994 - add param verticalConnect to XYDrawTrace.
    Add type FirstDotLocation, and param dotAligment to proc XYSetDrawXRange.
    This resolves an old problem, which is that the horizontal labels
    and ticks were not exactly synchronized with the data points or marks.
    The label/tick scale starts wherever the client says, but the data
    points started with a point at the beginning of the x-axis, whether
    appropriate or not. Fix this, and also make explicit, and user-specifiable,
    the assumption about what time interval is represented by a data point.
    This becomes relevant only with marks or histogram-type graphs, such
    as verticalConnect makes possible. Hitherto, the assumption had been
    that the first point represented time 0 (interval (-.5,+.5)). Now, the
    user can also assume that it represents the interval (0,1), an assumption
    more in keeping with the epoch/stage notion.
  March 21-22, 1994 - remove param matchValue from proc DrawMark (now uses
    boolean array), and change data array from Char to Card pointer.
    Add param missingPtr to proc XYDrawTrace.
  March 23, 1994 - lengthen long x-axis tick marks.
    Don't force an x-tick and label at very left of graph.
    When decreasing tick mark interval, don't just divide it by 10: revert
    to 1,2, and 5 times power of 10. (We've been getting to many sparse
    tick marks the old way).
  March 24-26, 1994 - add nelemsMiss param to XYDrawTrace, and reorder params.
    No tick mark when text label is empty. (Leave it in when blank).
    Don't draw y num label if it will conflict with previous one.
    Don't draw highest y num label if will bump into window pointer and
    there are a fair number of labels in the window already.
    Get much smarter about spacing of y labels: draw them from top to bottom.
    In BeginGraphicsMode, don't actually do anything if already in gr.mode,
    and don't save text screen. Call PassError.RegisterGraphicsOff during
    module init so EndGraphicsMode will be called when needed.
    Change LinesBelowWindow from 4 to 6, and add a few more pixels above
    each windows (divide up ExtraSpacingLines = 12 among the windows)
    Replace buggy StrConv.RealToStr with Numbers2.RealToStr.
  December 1, 1994 - do correct handling of CursorHandle. Qualify most
    imports.
  December 5, 1994 - in DrawPoint, make scatterpoints 3x3 not 1x1.
  December 6-7, 1994 - can't call RegisterGraphicsOff during module init;
    fails for standalone Smooth2 (module initialization order error).
    Simplify and improve y numeric labels (changes to AdjustIncrement125)
    and consequent simplifactions in y label proc: eliminate rounding
    errors now??
    Simplify (at slight performance cost) pixel computation of signed data.
  December 14, 1994 - call GraphText procs when changing graphic/text mode.
    Add proc XYReportGraphicMode.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  December 22, 1994 - ClearScreen now from VWindows.
  January 17-19, 1995 - add thickness param to XYDrawTrace, and thence
    support thick points and lines. Add proc ReportMaxThickness.
    (Max thickness is based on screen borders, not on drawing algorithm).
  January 21-27, 1995 - in vertical-style graphs, pen thickness should only
    be vertical (i.e. on horizontal lines).
    In proc AdjustInterval, make more y-labels if there are too few and
    there is room.
  February 4, 1995 - add interruptible param to XYDrawTrace
  February 6, 1995 - in AdjustInterval, correct 1/27 work; was not adjusting
    ticksPerInterval often enough.
  February 15, 1995 - eliminate obsolete procs XYSwitchToText,
    XYBackToGraphics;
  April 12, 1996 - make title line and label be VAR, to save stack space.
    Allow y text labels to be squeezed more tightly, now that TextHoriz
    doesn't clear unused pixel rows. But now we also must explicitly clear
    pointer and panel labels.
    Retain trailing blanks in text labels to give user more control (by
    replacing them with InvisibleChar 377C.)
  May 10, 1996 - change params to XYDrawTrace; rename "missing" to "bool"
    and add new omitBool & omitMiss params.
  May 20-21, 1996 - add proc XYAdjustWindowSize.
    In XYDrawTrace, for scattered vertical graph, switch to standard
    scattergram when points are distant enough to separate.
  September 1-6, 1997 - adapt to arrays with different startTimes;
    changes in procs XYInitXCoord, XYDrawMark, and XYDrawTrace.
    Fix awkwardnesses: (1) for normal connected, when the scale is such that
    at times only one point could be visible on screen, then display trace
    it as a vertical (now, drops it completely when one point);
    (2) don't display a horizontal fillin line (as for missing data) to the
    left of the first point.
    Fix bug in XYSetDrawXRange: when interval is much smaller than starting
    time, could get integer overflow & garbage on screen. Now, just stop
    filling in x labels when this happens.
  September 19, 1997 - support positive origin for graphed data in XYDrawTrace,
    XYInitYCoord, YLabelSub (for XYDrawYNumericLabels).
    Also tweak y-label positioning (needed because can't count on 0 label
    at origin now).
  June 24, 2002 - add fillMissing param to XYDrawTrace. **** Needs more thought.
  June 24, 2002 - change fillMissing from boolean to CARDINAL = 0,1, or 2.
  June 30, 2002 - in XYDrawTrace, fill in the first point of a thick line,
    so it doesn't have a fish-tail (convex) shape.
    Also fix old bug: first segment of any thin (thickness 1) line was missing.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
	March 5, 2004 - call GraphText.RestoreTextText after, not before, calling
    VGAGraphics.TextMode, so that it can be smart about new text mode if any.
*)

(* Logitech modules *)
IMPORT SYSTEM, MathLib0;

(* Repertoire modules *)
IMPORT LowLevel, M2Strings, StrEdit, Numbers, Speaker, PosUtils;

(* JDM modules *)
IMPORT Numbers2, StrEdit2, PassError, Colors, VGAGraphics, GraphText,
  KeyProcess;
FROM VGAGraphics IMPORT Xmax, Ymax, Xcoord, Ycoord, CharHeight, CharWidth,
                MaxCharRow, ScreenWidthChars;
IMPORT PassColor;

FROM ArrayPtrs  IMPORT CardArrayPtr;

CONST
  LN10 = 2.302585093;
  LOG2 = 0.301029995;
  LOG5 = 0.698970004;
  BlankChar = " ";
  InvisibleChar = 377C;
  MaxCardFloat = 65535.0;

(* The bottom (X) numeric label is not considered a part of any window. *)
(* Neither are the title lines, if any. *)
TYPE
  HorizTextLine = ARRAY [0..ScreenWidthChars] OF CHAR;  (* room for terminator. *)

  WindowSpec =
    RECORD WSP : RECORD
      firstPix   : CARDINAL;   (* first Y-pixel in window *)
      lastPix    : CARDINAL;   (* last Y-pixel in window *)
      labelPos   : CARDINAL;   (* Y-Pixel pos of window label *)
      YLow       : CARDINAL;   (* Y-pixel location of lowest data *)
      YHigh      : CARDINAL;   (* Y-pixel location of highest data *)
      horizGrid  : INTEGER;   (* color of horiz grid lines, neg if none *)
      vertGrid   : INTEGER;   (* color of vert grid lines, neg if none *)
      size       : CARDINAL;  (* relative window size * MaxCard; 0 if auto *)
      dataMultiplier : REAL;   (* to scale data to normal window. *)
    END; END;

  TitleSpec =
    RECORD
      X, Y : CARDINAL;
      Text : HorizTextLine;
    END;

CONST
  (* constants relating to horizontal units. *)
  XHigh      = Xmax-4;
  LongestYNumeric = 15;      (* longest numeric string allowed in Y label *)
  LabelOffsetCols = 1 ;     (* to right of Y axis *)
  ColumnsInPointer = 2;     (* to left of Y axis *)
  YTickLength      = 7;
  YShortTickLength = 3;

  MaxNumXTicks  = ScreenWidthChars DIV 2;
  MaxNumXLabels = 15;
  MinNumXTicks  = 15;

  (* constants relating to vertical units. *)
  XTickLength  = 7;
  XShortTickLength = 3;
  LabelHeight = CharHeight;
  LabelPosInWin = CharHeight-1;
  LinesBelowWindow = 6;   (* to separate windows. *)
  ExtraSpacingLines = 12;  (* divided between all windows; goes above *)
  MaxTitleLines = 3;
  PixelsBetweenComfortableYLabels = (CharHeight+1) * 3 DIV 2;
  (**** The tightness of labels is font-dependent. Here, we allow descenders
   ***  to intrude into the text label below it (i.e. user is responsible):
  : *)
  UnusedPixTop = 2;
  DescenderPix = 2;
  UnusedPixBot = 1;
  PixBelowBaseline = UnusedPixBot + DescenderPix;
  CharHeightNumeral = CharHeight - PixBelowBaseline - UnusedPixTop;
  SpaceBetweenYNumLabels = 1;
  SpaceBetweenYTextLabels = 0;
  MinSize = MAX(CARDINAL) DIV MaxNumWindows;

  TightestYNumLabels  = CharHeightNumeral + SpaceBetweenYNumLabels;
  (* If text labels have descenders, user is responsible to juggle them;
     This allows more flexibility in positioning.
  *)
  TightestYTextLabels = CharHeightNumeral + SpaceBetweenYTextLabels;

  (* The following is the default full-scale raw data range for each graph. *)
  DefaultDataRange = 32768.0;       (**** Non-Portable *)

  MaxThicknessLine  = 5;
  MaxThicknessPoint = 7;     (* ok, XHigh + 7 DIV 2 < Xmax *)

VAR
  TimeRepresentedByPoint0 : REAL;
  (* Used to synchronize points exactly, relative to x-axis ticks and labels.
    0.5 indicates that the first data point represents a summation or average
        of the interval (0,1) (e.g. an epoch or page).
    0.0 indicates that the first data point represented a sampling at
        time 0.0 (which would therefore represent the interval (-.5, +.5).
    1.0 indicates that the first point represented a sampling at time 1.0.
  *)
  (* first and last X coordinates, in user units. *)
  XRangeLow, XRangeHigh   : REAL;
  NumberWindows  : CARDINAL;
  TitleLines : ARRAY [0..MaxTitleLines] OF TitleSpec;
  NumTitleLines : CARDINAL;  (* not counting #0, which is X numeric label. *)

  WindowSpecs    : ARRAY [0..MaxNumWindows] OF WindowSpec;
  XLowCol   : CARDINAL;      (* Column number that contains Y-axis, 0-based *)
  XLow      : CARDINAL;      (* Pixel coordinate of Y-axis *)
  ScreenPixelWidth : CARDINAL; (* Number X-pixels available for graphing. *)
  YTickSpacing : NoneToMany; (* how closely spaced should Y numbering be? *)
  NumDigitsInYNumerics : CARDINAL;     (* ... how many digits do they get? *)
  NumberXTicks : CARDINAL;   (* # of tick marks on x axis *)
  XTickList : ARRAY [1..MaxNumXTicks] OF CARDINAL; (* pixel locations *)
  XTickLong : ARRAY [1..MaxNumXTicks] OF BOOLEAN;  (* is this tick long? *)
  NumYTicksWanted : CARDINAL;  (* rough goal; depends on # windows. *)

  NextX : CARDINAL;
  IncGap, DecGap : CARDINAL;
  TestGap        : INTEGER;
  MinimumIncrement, LargerIncrement : CARDINAL;

  topNum, botNum : CARDINAL;  (* topNum/botNum is final data scaler. *)
  Low, High, YOrigin, Range : CARDINAL;   (* used for unsigned data *)
  IntBase, IntRange : CARDINAL;  (* used for signed data *)

  graphicsMode : BOOLEAN;
  cursorHandle : CARDINAL;
  registerDone : BOOLEAN;


PROCEDURE ModeDelay;
  (* delay while screen mode settles. *)
BEGIN
  Speaker.Delay(100);
END ModeDelay;


PROCEDURE ResetWindows;
  VAR
    lastFreePix : CARDINAL;
    pixForWindows : CARDINAL;  (*  *)
    wn, tn : CARDINAL;
    autoWindows : CARDINAL;

    (* The following are all proportions of MaxCard: *)
    autoSize    : CARDINAL;
    sizeRequests : CARDINAL;
    sizeNow, sizeCumul : CARDINAL;
    sizeRequestsLong : LONGINT;

BEGIN
  lastFreePix := Ymax;
  FOR tn := NumTitleLines TO 0 BY -1 DO
    TitleLines[tn].Y := lastFreePix;
    DEC(lastFreePix, CharHeight);
  END;
  pixForWindows := lastFreePix + 1;

  VGAGraphics.SetBackground( PassColor.GraphBg);

  autoWindows := 0;
  sizeRequestsLong := 0L;
  FOR wn := 1 TO NumberWindows  DO
    WITH WindowSpecs[wn] DO
      IF WSP.size = 0 THEN
        INC(autoWindows);
      ELSE
        INC(sizeRequestsLong, WSP.size);
      END;
    END;
  END;
  IF sizeRequestsLong  >
      VAL(LONGINT, MAX(CARDINAL) - (MinSize * autoWindows ))
  THEN
    autoWindows := NumberWindows;
    sizeRequests := 0;
  ELSE
    sizeRequests := VAL(CARDINAL, sizeRequestsLong);
  END;
  IF autoWindows = 0 THEN
    (* no auto windows; rescale the sized ones to fill the screen. *)
    pixForWindows := Numbers2.MulDiv(pixForWindows, MAX(CARDINAL),
                     sizeRequests);
  ELSE
    autoSize := (MAX(CARDINAL) - sizeRequests) DIV autoWindows;
  END;

  sizeCumul := 0;
  FOR wn := 0 TO NumberWindows  DO
    WITH WindowSpecs[wn] DO
      IF wn = 0 THEN
        WSP.firstPix   := ExtraSpacingLines;
        WSP.lastPix    := lastFreePix;
      ELSE
        IF WSP.size = 0 THEN
          sizeNow := autoSize;
        ELSE
          sizeNow := WSP.size;
        END;
        (* compute firstPix and the lastPix increment (window height)
          separately so that rounding will affect the space between windows,
          not the size or starting location of windows.
        *)
        WSP.firstPix   :=
              Numbers2.MulDiv( pixForWindows, sizeCumul, MAX(CARDINAL));
        WSP.lastPix    := WSP.firstPix +
              Numbers2.MulDiv( pixForWindows, sizeNow, MAX(CARDINAL)) - 1;
        INC( WSP.firstPix, ExtraSpacingLines DIV NumberWindows);
        INC(sizeCumul, sizeNow);
      END;
      WSP.labelPos   := WSP.firstPix + LabelPosInWin;
      WSP.YHigh      := WSP.firstPix + LabelHeight;
      WSP.YLow       := WSP.lastPix - XTickLength - LinesBelowWindow + 1;
      WSP.dataMultiplier := FLOAT(WSP.YLow - WSP.YHigh) / DefaultDataRange;
      WSP.horizGrid := -1;       (* default no grid lines. *)
      WSP.vertGrid  := -1;
    END ; (* with WindowSpecs *)
  END ; (* for wn *)
END ResetWindows;


PROCEDURE XYSetNumberWindows( nWin, nTitle : CARDINAL);
  (* say how many windows the screen will be divided into, *)
  (* and how many title lines the screen will have. *)
  (* Sets up WindowSpecs.  *)
  VAR
    wn : CARDINAL;
BEGIN
  IF ( nWin < 1 )  OR  ( nWin > MaxNumWindows ) THEN HALT END;
  NumberWindows := nWin;
  IF nTitle > MaxTitleLines THEN
    nTitle := MaxTitleLines;
  END;
  NumTitleLines := nTitle;
  FOR wn := 1 TO nWin  DO
    WITH WindowSpecs[wn] DO
      WSP.size := 0;
    END;
  END;
  ResetWindows;
END XYSetNumberWindows;


PROCEDURE XYAdjustWindowSize( wn : CARDINAL; size : CARDINAL);
  (* For the specified window, set its size, if possible, to
    size/MaxCard.
  *)
BEGIN
  IF size >= MinSize THEN
    WindowSpecs[wn].WSP.size := size;
    ResetWindows;
  END;
END XYAdjustWindowSize;



PROCEDURE XYSetTitleLine( n : CARDINAL; VAR str : ARRAY OF CHAR);
  (* set the contents of title line n (starts with 1). *)
  (* Ignored if n is out of range. *)
BEGIN
  IF n <= MaxTitleLines THEN
    WITH TitleLines[n] DO
      M2Strings.Assign( str, Text);
      X := ((ScreenWidthChars+1)- M2Strings.Length(Text)) DIV 2 * CharWidth;
    END;
  END;
END XYSetTitleLine;



PROCEDURE XYSetColor( color : CARDINAL);
  (* sets the color for upcoming draw operations, until changed. *)
BEGIN
  VGAGraphics.SetForeground( VAL( Colors.AColor, color));
END XYSetColor;


PROCEDURE XYClearWindow( wn : CARDINAL);                 (* in *)
  (* clear this window. If wn=0, clear the whole screen. *)
BEGIN
  IF wn=0 THEN
    VGAGraphics.ClearScreen;
  ELSE
    WITH WindowSpecs[wn] DO
      VGAGraphics.ClearPixelRows( WSP.firstPix, WSP.lastPix );
    END;
  END;
END XYClearWindow;


PROCEDURE XYClearYLabels( wn : CARDINAL);
  (* Clear the tick marks and labels to the left of this window's Y axis. *)
  (* Note: depends on the Y axis beginning at the left pixel of a column. *)
BEGIN
  WITH WindowSpecs[wn] DO
    VGAGraphics.ClearRectangle( 0, XLowCol-1, WSP.firstPix, WSP.lastPix);
  END;
END XYClearYLabels;


PROCEDURE XYDescribeGrid( wn : CARDINAL; horizY, vertX : INTEGER);
  (* If horizY is negative, this window will have no horizontal grid lines.
    Otherwise, it represents the color of those lines.
    Likewise for vertX. Grid lines are drawn at tick marks.
    Default is no grid lines.
  *)
BEGIN
  WITH WindowSpecs[wn] DO
    WSP.horizGrid := horizY;
    WSP.vertGrid  := vertX;
  END;
END XYDescribeGrid;


PROCEDURE XYDrawAxes( wn : CARDINAL);                    (* in *)
  (* Draw a set of axes for this window. *)
  (* Includes X-axis tick marks, that were computed in XYSetDrawXRange. *)
  (* Includes vertical grid lines if specified in XYDescribeGrid. *)
  VAR
    tickNum, xpixel : CARDINAL;
    tickShort, tickLong, tickTip : CARDINAL;
    saveColor : Colors.AColor;
BEGIN
  saveColor := VGAGraphics.GetForeground();
  WITH WindowSpecs[wn] DO
    VGAGraphics.VertLine( XLow, WSP.firstPix, WSP.YLow);
    VGAGraphics.HorizLine( XLow, XHigh, WSP.YLow);
    tickShort := WSP.YLow + XShortTickLength;
    tickLong  := WSP.YLow + XTickLength;
    FOR tickNum := 1 TO NumberXTicks DO
      xpixel := XTickList[tickNum];
      IF XTickLong[tickNum] THEN
        tickTip := tickLong;
      ELSE
        tickTip := tickShort;
      END;
      VGAGraphics.VertLine(xpixel, WSP.YLow, tickTip);
      IF (WSP.vertGrid >=0) AND (xpixel # XLow) THEN
        VGAGraphics.SetForeground( VAL(Colors.AColor, WSP.vertGrid));
        VGAGraphics.VertLine( xpixel, WSP.YLow-1, WSP.YHigh);        (* grid line *)
        VGAGraphics.SetForeground( saveColor);
      END;
    END; (* for tickNum *)
  END ; (* with WindowSpecs *)
END XYDrawAxes;


PROCEDURE XYDrawXLegend();
  (* Draw the X legend, including low and high values, for the screen. *)
  (* Also the titles underneath it, if any. *)
  VAR
    i : CARDINAL;
BEGIN
  FOR i := 0 TO NumTitleLines DO
    WITH TitleLines[i] DO
      VGAGraphics.TextHoriz( X, Y, Text);
    END;
  END;
END XYDrawXLegend;


PROCEDURE XYSetYNumericFormat
          ( nDigits          : CARDINAL;
            spacing          : NoneToMany;
            exactRequest     : CARDINAL   (* if spacing = RequestExact *)
          );
  (* Specify the width of the left margin of displays, into which Y-axis *)
  (* numeric labels must be fit; also specify roughly how tightly spaced *)
  (* these labels should be. *)
  (* The Y-axis will occupy the left-most pixel of the first graphable byte. *)
BEGIN
  NumDigitsInYNumerics := Numbers.Between(2, nDigits, LongestYNumeric);
  XLowCol := 1 + NumDigitsInYNumerics;
  XLow    := XLowCol * CharWidth;
  ScreenPixelWidth := XHigh - XLow;
  YTickSpacing := spacing;
  CASE spacing OF
      None, Few : NumYTicksWanted := 5;
    | Some:       NumYTicksWanted := 10;
    | Many:       NumYTicksWanted := 20;
    | VeryMany:   NumYTicksWanted := 40;
    | RequestExact:
        NumYTicksWanted := Numbers.Min( exactRequest, MaxCharRow);
  END;
END XYSetYNumericFormat;


PROCEDURE AdjustIncrement125
          ( VAR incTick    : REAL;         (* in/out *)
            VAR ticksPerLab: CARDINAL;     (* out *)
            VAR nDecimals  : CARDINAL      (* out *)
          );
  (* For reasonable-sized values of incTick, adjusts it down to the next
    lowest 1,2, or 5 * power of 10 (suggested tick mark interval).
    Also sets ticksPerLab to the suggested number of tick marks per label
  *)
  VAR
    loginc : REAL;
    characteristic : INTEGER;
    mantissa : REAL;
BEGIN
  loginc := MathLib0.ln(incTick)/LN10;
  characteristic := MathLib0.entier(loginc);
  mantissa := loginc - MathLib0.real(characteristic);
  (* first determine the decimal magnitude of the increment: *)
  incTick := Numbers2.PowerOfTen(characteristic);
  IF characteristic >= 0 THEN
    nDecimals := 0;
  ELSE
    nDecimals := -characteristic;
  END;
  (* now see which multiple of that power (1,2, or 5) is closest below incTick. *)
  IF mantissa > LOG5 THEN
    incTick := 5.0 * incTick;
    ticksPerLab := 2;
  ELSIF mantissa > LOG2 THEN
    incTick := 2.0 * incTick;
    ticksPerLab := 5;
  ELSE
    ticksPerLab := 2;
  END;
END AdjustIncrement125;



PROCEDURE YLabelSub
          ( wn               : CARDINAL;         (* which window? *)
            lowRange,
            highRange        : REAL;
            textLabels       : BOOLEAN;
            labDelim         : CHAR;             (* delimiter in labStr *)
            VAR labStr       : ARRAY OF CHAR     (* in - label values. *)
          );
  (* Draw numeric or text labels and tick marks on the Y axis for this window.
    Includes horizontal grid lines if specified in XYDescribeGrid.
  *)
  VAR
    pixelsInWindow : CARDINAL;
    scaleToPixel : REAL;     (* pixels per user unit *)
    range, epsilon : REAL;
    prevYLabel : CARDINAL;   (* to prevent y labels bumping into each other. *)
    highestYLabelPix : CARDINAL;        (* not to bump label line. *)
    topLabelRequired : BOOLEAN;
    saveColor : Colors.AColor;

    (* the following are used at the top level, not in OneYTick: *)
    topTickIndex, ticksPerLabel, nDecimals, minTicksPerLabel : CARDINAL;
    yincTick : REAL;
    tickCounter : CARDINAL;
    y : REAL;


  PROCEDURE OneYTick( y : REAL; labelToo : BOOLEAN);
    VAR
      tickStart : CARDINAL;
      ypixel : CARDINAL;     (* pixel number of tick mark *)
      yLabel : CARDINAL;     (* pixel number of numeric label *)
      iStr   : CARDINAL;
      string : ARRAY [0..LongestYNumeric+1] OF CHAR;
  BEGIN
    (* no tick mark when text label is empty. (Leave it in when blank) *)
    IF textLabels AND
       ( NOT StrEdit2.ExtractToDelimiter( labStr, labDelim, string)
         OR (string[0] = 0C)
       )
    THEN
      RETURN;
    END;
    WITH WindowSpecs[wn] DO
      ypixel := WSP.YLow - TRUNC((y - lowRange ) * scaleToPixel + 0.5);
      IF labelToo THEN
        tickStart := XLow - YTickLength;
      ELSE
        tickStart := XLow - YShortTickLength;
      END;
      VGAGraphics.HorizLine( tickStart, XLow, ypixel);

      IF (WSP.horizGrid >=0) AND (ypixel # WSP.YLow) THEN
        VGAGraphics.SetForeground( VAL(Colors.AColor, WSP.horizGrid));
        VGAGraphics.HorizLine( XLow+1, XHigh, ypixel);        (* Grid line. *)
        VGAGraphics.SetForeground( saveColor);
      END;

      IF NOT labelToo THEN
        RETURN;
      END;

      yLabel := ypixel + (CharHeight DIV 2);     (* Center on tick *)
      IF yLabel < highestYLabelPix THEN
        (* this would bump into the current window pointer *)
        IF NOT topLabelRequired THEN
          RETURN;
        END;
        yLabel := highestYLabelPix;
      END;

      IF textLabels THEN
        IF PosUtils.IsBlank( string) OR
           (yLabel + TightestYTextLabels > prevYLabel)
        THEN
          RETURN;              (* don't bump into label just below. *)
        END;
        (* preserve spaces (notably trailing spaces) in text label,
          to give user more control:
        *)
        FOR iStr := 0 TO HIGH(string) DO
          IF string[iStr] = BlankChar THEN
            string[iStr] := InvisibleChar;
          END;
        END;
      ELSE
        IF yLabel < prevYLabel + TightestYNumLabels THEN
          RETURN;              (* don't bump into label just above. *)
        END;
        IF ABS(y) < yincTick * 0.5 THEN
          string := "0";
        ELSE
          Numbers2.RealToStr( y, nDecimals, NumDigitsInYNumerics, TRUE, string);
          StrEdit.CrunchBlanks(string);
          StrEdit.CutLeadingChars("0", string);
          StrEdit.CutTrailingChars( ".", string);
        END;
      END; (* if textLabels *)
      StrEdit.RightJustify(string, NumDigitsInYNumerics);
      VGAGraphics.TextHoriz( 0, yLabel, string);
      prevYLabel := yLabel;
    END; (* with WindowSpecs *)
  END OneYTick;


  PROCEDURE AdjustInterval;
    (* Given a request for a particular tick mark spacing, adjust it
      so the interval is not too big or small.
      Sets yincTick, ticksPerLabel, topLabelRequired, topTickIndex.
    *)
    VAR
      nIntervals, nHalfPlanes, maxNIntervals : INTEGER;
      ticksPerHalfPlaneRange : CARDINAL;
  BEGIN
    (* How many tick marks are requested? *)
    IF wn=0 THEN               (* zoomed window: full screen. *)
      nIntervals := INTEGER(NumYTicksWanted) - 1;
    ELSE
      (* This next line is equal to Round( numLab / numWin) when numWin is
        even, with .5 rounding up to 1. When it is odd, it is almost the same,
        but even slightly more biased toward rounding up.
      *)
      nIntervals := (INTEGER(NumYTicksWanted) - INTEGER(NumberWindows) DIV 2
                    ) DIV INTEGER(NumberWindows) + 1;
    END;

    (* Ensure that there is at least one tick interval in each half-plane,
      and, if possible, that tick marks are not jammed too close together.
    *)
    IF lowRange < 0.0 THEN (**** Then we assume that lowRange = -highRange *)
      nHalfPlanes := 2;
    ELSE
      nHalfPlanes := 1;
    END;
    maxNIntervals := pixelsInWindow DIV CharHeight;

    IF nIntervals <= nHalfPlanes THEN
      nIntervals := nHalfPlanes
    ELSIF nIntervals > maxNIntervals THEN
      nIntervals := maxNIntervals;
    END;

    yincTick := range / FLOAT(nIntervals);

    (* Now  round the interval to a nice number, and calculate label spacing:
      ticksPerLabel will become 2 or 5, then may be decreased as low as 1.
    *)
    LOOP
      AdjustIncrement125( yincTick, ticksPerLabel, nDecimals);
      topTickIndex := TRUNC(highRange/yincTick);
        (* when loRange = 0 or -hiRange, then this = ticksPerHalfPlaneRange *)
      (* when origin is positive, we need extra work to ensure 2 tick marks: *)
      IF (lowRange <= 0.0) OR
         (topTickIndex > TRUNC((lowRange + epsilon)/yincTick ) + 1)
      THEN
        EXIT;
      END;
      yincTick := yincTick * 0.6;
    END;
    nDecimals := Numbers.Min(nDecimals, NumDigitsInYNumerics-2);
    ticksPerHalfPlaneRange := TRUNC( range/FLOAT(nHalfPlanes)/yincTick );
    IF ticksPerHalfPlaneRange = 0 THEN HALT END; (* b/c yincTick < halfplane *)

    IF yincTick > FLOAT( PixelsBetweenComfortableYLabels) / scaleToPixel THEN
      ticksPerLabel := 1;  (* we can label every tick mark w/comfort. *)
    ELSE
      (**** Adjusting ticksPerLabel still needs more work (1/95):
        The following could be collapsed into the only place where
        minTicksPerLabel is used, but I'm leaving it here for clarity.
      *)
      IF INTEGER(ticksPerHalfPlaneRange) * nHalfPlanes <= maxNIntervals THEN
        minTicksPerLabel := 1;
      ELSE
        minTicksPerLabel := 2;
      END;
      (**** The following is the most severe instance of a general problem
       ***  of not getting as many labels as requested. We should really
       ***  handle the general problem here, not just the specific instance.
      *)
      IF ticksPerLabel * 2 > ticksPerHalfPlaneRange THEN
        (* we have at most one labelled interval. Did we want more? *)
        IF TRUNC(range/yincTick) > CARDINAL(nHalfPlanes) THEN
          (* Yes, we had requested more than just a top label, if possible. *)
          IF (ticksPerLabel = 5) AND (ticksPerHalfPlaneRange >= 4) THEN
            ticksPerLabel := 2;
          ELSE
            (* it's already 2; only makes a difference if minTicks is 1: *)
            ticksPerLabel := minTicksPerLabel;
          END;
        ELSE
          (* Ensure that the first label is not already out of range: *)
          ticksPerLabel := ticksPerHalfPlaneRange;
        END;
      END;
    END;
    topLabelRequired := ticksPerHalfPlaneRange DIV ticksPerLabel < 6;
  END AdjustInterval;


BEGIN
  range := highRange - lowRange;
  epsilon := range * 1.0E-8;
  IF (YTickSpacing=None) OR (range <= highRange * 0.01) THEN
    (* when range is very small compared to highRange, we can get overflows *)
    RETURN;
  END;
  WITH WindowSpecs[wn] DO
    pixelsInWindow := WSP.YLow - WSP.YHigh;
    scaleToPixel := FLOAT(pixelsInWindow) / range;
    highestYLabelPix := WSP.labelPos + TightestYTextLabels;
  END;

  saveColor := VGAGraphics.GetForeground();
  IF textLabels THEN
    IF (lowRange # 0.0) OR (highRange > 1000.0) THEN
      RETURN;
    END;
    (* we'll place these from bottom to top. *)
    topLabelRequired := TRUE;          (* if defined by user *)
    y := 0.0;
    prevYLabel := MAX(CARDINAL);
    REPEAT
      OneYTick( y, TRUE);
      y := y + 1.0;
    UNTIL y > highRange;
  ELSE
    topLabelRequired := FALSE;         (* may then be set true *)
    AdjustInterval;
    y := FLOAT(topTickIndex) * yincTick + epsilon; (* to round *)
    tickCounter := topTickIndex MOD ticksPerLabel;
    prevYLabel := 0;
    REPEAT
      OneYTick( y, tickCounter = 0);
      tickCounter := (tickCounter + ticksPerLabel - 1) MOD ticksPerLabel;
      y := y - yincTick;
    UNTIL y < lowRange;
  END;
END YLabelSub;


PROCEDURE XYDrawYNumericLabels
          ( wn               : CARDINAL;
            lowRange,
            highRange        : REAL);
  (* Draw the numeric labels and tick marks on the Y axis for this window. *)
  (* Includes horizontal grid lines if specified in XYDescribeGrid. *)
  VAR
    NullChar : CHAR;
BEGIN
  NullChar := 0C;
  YLabelSub( wn, lowRange, highRange, FALSE, 0C, NullChar);
END XYDrawYNumericLabels;


PROCEDURE XYDrawYTextLabels
          ( wn               : CARDINAL;         (* which window? *)
            lowRange,
            highRange        : REAL;
            delim            : CHAR;             (* delimiter in labStr *)
            VAR labStr       : ARRAY OF CHAR     (* in - label values. *)
          );
  (* Instead of numeric labels in this window, draw text labels at integer
    y-coordinates (0, 1, 2...). The labels for each coordinate are
    delimited in labStr by the character delim. A label will be truncated
    if it is longer than the width specified in proc XYSetYNumericFormat.
  *)
BEGIN
  YLabelSub( wn, lowRange, highRange, TRUE, delim, labStr);
END XYDrawYTextLabels;



PROCEDURE XYDrawLabel( wn : CARDINAL;                  (* in *)
                     VAR label : ARRAY OF CHAR;          (* in *)
                     pointerLabel : ARRAY OF CHAR);    (* in - curr/coord *)
  (* Display the label in this window, and indicate if the window *)
  (* is selected (current), and/or if the windows are coordinated *)
BEGIN
  WITH WindowSpecs[wn] DO
    (* params of ClearRectangle are:
          startCol, stopCol (in 0-based text column numbers)
          startY, stopY     (in 0-based pixel numbers)
    *)
    VGAGraphics.ClearRectangle( XLowCol - ColumnsInPointer, XLowCol - 1,
                                WSP.labelPos - (CharHeight-1-UnusedPixTop),
                                WSP.labelPos - PixBelowBaseline);
    VGAGraphics.ClearRectangle( XLowCol + 1, ScreenWidthChars - 1,
                                WSP.labelPos - (CharHeight-1-UnusedPixTop),
                                WSP.labelPos - UnusedPixBot);
    (* x & y params of TextHoriz are in 0-based pixel numbers: *)
    VGAGraphics.TextHoriz( XLow - CharWidth * ColumnsInPointer, WSP.labelPos,
                           pointerLabel);
    VGAGraphics.TextHoriz( XLow + CharWidth * LabelOffsetCols,   WSP.labelPos,
                           label );
  END; (* with WindowSpecs *)
END XYDrawLabel;


PROCEDURE FillBlock( x1, x2 : Xcoord; y1, y2 : Ycoord);
  VAR
    y : Ycoord;
BEGIN
  FOR y := y1 TO y2  DO
    VGAGraphics.HorizLine(x1, x2, y);
  END ; (* for x *)
END FillBlock;


PROCEDURE XYNextXCoordinate() : CARDINAL;
  (* Call repeatedly after XYInitXCoord. Returns the x pixel coordinate
    of each point in order (from FirstPoint to LastPoint).
    Note: Given that X coordinates can be arbitrarily spaced, need to
    approximate the next X-coordinate as best possible on the
    pixels available, which may mean skipping or repeating.
    If XYInitXCoord was called with centerCoords TRUE, then this proc
    returns x-coord of the center of each interval. If it was called with
    centerCoords FALSE, then it returns the right end of each interval.
    In this case, the implicit first coordinate (to be set by the user
    before this call) is XLow; also, the first and last intervals will,
    in general, be truncated at the left and right end respectively.
  *)
  VAR
    thisX : CARDINAL;
BEGIN
  thisX := NextX;
  IF TestGap < 0 THEN
    INC(TestGap, IncGap);
    INC(NextX, MinimumIncrement);
  ELSE
    DEC(TestGap, DecGap);
    INC(NextX, LargerIncrement);
  END;
  (* Check whether the final interval is truncated on the right: *)
  IF thisX >= XHigh THEN
    RETURN XHigh;
  ELSE
    RETURN thisX;
  END;
END XYNextXCoordinate;


PROCEDURE XYInitXCoord
          (     interval : REAL;                  (* in *)
                startTime: REAL;                  (* in - added 9/97 *)
                nelems : CARDINAL;                (* in *)
                dataPoint1 : CARDINAL;             (* in - added 9/27 *)
                centerCoords : BOOLEAN;           (* in  *)
            VAR FirstPoint, LastPoint: CARDINAL;  (* out *)
            VAR prevX : CARDINAL                  (* out *)
          )                          : BOOLEAN;   (* success/failure *)
  (* Initialize X coordinate estimation (mostly for internal use).
    Given the interval between points (in user units) and the number
    of points in an array, prepare to display whichever points are
    visible. Param centerCoords is true if coordinates are desired
    in the center of the data intervals (e.g. scattered, or connected
    diagonally), are is false if coordinates are desired at the end
    of the data intervals (e.g. for marks, or points connected vertically,
    i.e. histograms.
    Param dataPoint1 is the index of first data point which is not missing.

    Returns FirstPoint and LastPoint, which are the indices (1+)
    of the first and last visible points in the data array, and also
    sets internal values to prepare for XYNextXCoordinate.

    Also returns prevX, the value of the start of the interval of the
    first point.
  *)
  (* Implementation notes: There are two factors that affect the precise
    horizontal alighment, and the point count. One is centerCoords (abbrev CC);
    the other is TimeRepresentedByPoint0 * interval (abbrev T0).
    1. CC = TRUE: The first x-coordinate is at T0, and the last x-coord
      on a screen must convert to <= XHigh.
    2. CC = FALSE: The first x-coord is at 0.5*interval + T0, and the
      last one on a screen, minus interval/2 must convert to <= XHigh.
      We refer to this case as "histograms".

    Low/HighRange are on a scale which begins at 0; data array subscripts
    begin at 1.

    When T0 = 0.5 (PASS PLUS normal; each point represents an epoch):
    In center mode, the first point is considered to fall at time 0.5 intervals,
    i.e. at the center of the epoch.
    In histogram mode, it is considered to fall at time 1.0 intervals, i.e.
    at the end of the epoch, when the value changes.

    When To = 0.0 (each point represents a sample):
    In center mode, the first point is considered to fall at time 0.0 intervals,
    i.e. at the first sample moment.
    In histogram mode, it is considered to fall at time 0.5 intervals, i.e.
    halfway between the first two samples, when the value changes.
  *)
  VAR
    intervalsFromPoint0ToGraph : REAL;
    lastPointReal : REAL;
    pixelWidth     : CARDINAL; (* virtual width to be displayed *)
    pointWidth     : CARDINAL; (* # point intervals to be displayed *)
    extraPixels    : CARDINAL; (* pixels in width that don't fit evenly *)
    pointsPerScreenReal, pixelsPerPointReal : REAL;

  PROCEDURE ConvertTimeToPoint( time : REAL; roundup : BOOLEAN ) : REAL;
    (* Called with time = either XRangeLow or XRangeHigh.
       roundup should =centerCoords for Low, and
      should = NOT centerCoords for High.

     When time = XRangeLow, then this funtion calculates the distance from
     point N=0 (which doesn't exist, and is always to the left of the graph
     when startTime = 0), to the left of the graph. Does the histogram case
     first, then adjusts if Center.
     For example, when TimeRep = 0.5 (PASS standard), and interval = 1.0:
      If not centered (histogram), then = XRangeLow.
      If centered (regular graph), then = XRangeLow + 0.4999
  *)
    VAR
      x : REAL;
  BEGIN
    IF roundup THEN
      x := 0.999;
    ELSE
      x := 0.5;
    END;
    RETURN x - TimeRepresentedByPoint0 + (time-startTime) / interval;
  END ConvertTimeToPoint;
BEGIN (* procedure XYInitXCoord *)
  (* Calculate the first subscript that fits on the screen. In histogram
    mode (not center), the point is considered to lie half an interval to
    the right of its "actual" location: i.e. at the right end of the
    interval (epoch) which it represents.

    Intervals from start of graph to point N
    Center:     = TimeRepresentedByPoint0        - XRangeLow/interval + N-1
    Histogram:  = TimeRepresentedByPoint0 + 0.5  - XRangeLow/interval + N-1
    (to verify, set XRangeLow=0, N=1).
  *)
  intervalsFromPoint0ToGraph := ConvertTimeToPoint(XRangeLow, centerCoords);
  (* When we find the ceiling of this, we'll get the index of the first
     visible point. We do this by truncating and adding one, except note
     that center and histogram modes act differently at the points of
     discontinuity. (Because a centered point on the y-axis will be
     displayed, but a histogram point on the y-axis has nothing to show
     because it's the end of the interval.
  *)
  IF intervalsFromPoint0ToGraph >= FLOAT(nelems) THEN
    RETURN FALSE;             (* no data in specified range *)
  END;
  IF intervalsFromPoint0ToGraph >= 0.0 THEN
    FirstPoint := TRUNC( intervalsFromPoint0ToGraph) + 1;
  ELSE (* because startTime is large, the first point is displayed in midgraph *)
    FirstPoint := 1;    (* new 9/97 *)
  END;
  IF FirstPoint < dataPoint1 THEN
    FirstPoint := dataPoint1;
  END;
  (* Note that in histogram mode, we include a point which is offscreen to
    the right as long as some of its interval is on-screen.
    Calculate the last subscript that fits on the screen. *)
  lastPointReal := ConvertTimeToPoint(XRangeHigh, NOT centerCoords) + 0.5;
  (* For example, when TimeRep = 0.5 (PASS standard), and interval = 1.0:
      If centered (regular graph), then   = 0.5   + XRangeHigh.
      If not centered (histogram), then   = 0.999 + XRangeHigh.  *)
  IF lastPointReal <= 0.0 THEN
    LastPoint := 0;   (* startTime is to the right of XRangeHigh. *)
  ELSIF lastPointReal < FLOAT(nelems) THEN
    LastPoint := TRUNC(lastPointReal);
  ELSE
    LastPoint := nelems;
  END;

  pointsPerScreenReal := (XRangeHigh - XRangeLow) / interval;
  IF (FirstPoint > LastPoint) OR (pointsPerScreenReal <= 0.0) THEN
    RETURN FALSE;        (* nothing, or too little to scale easily. *)
  END;
  pixelsPerPointReal := FLOAT( ScreenPixelWidth) / pointsPerScreenReal;

  (* Note that (in histogram mode), the last point may not actually be on
    the screen. Therefore pointWidth and pixelWidth are used to compute
    the increments per point, etc, but do not necessarily reflect the
    exact display that will occur. PixelWidth will, however, be less
    than 2 * ScreenPixelWidth.
  *)
  pointWidth := LastPoint - FirstPoint;
  pixelWidth := TRUNC(  pixelsPerPointReal * FLOAT(pointWidth) + 0.5);
  NextX := TRUNC( (FLOAT(FirstPoint) - intervalsFromPoint0ToGraph)
                   * pixelsPerPointReal + 0.5
                ) + XLow;
  prevX := XLow;
  IF pointWidth = 0 THEN
    MinimumIncrement := ScreenPixelWidth;
  ELSE
    MinimumIncrement := pixelWidth DIV pointWidth;
    LargerIncrement  := MinimumIncrement + 1;
    extraPixels      := pixelWidth MOD pointWidth;
    IncGap := 2 * extraPixels;
    DecGap := 2 * (pointWidth - extraPixels);
    TestGap:= (INTEGER(IncGap) - INTEGER(DecGap)) DIV 2;
    IF NOT centerCoords AND (XLow + MinimumIncrement < NextX) THEN
      (* used for vertical or mark *)
      prevX := NextX - MinimumIncrement;
    END;
  END; (* if *)
  RETURN TRUE;
END XYInitXCoord;


PROCEDURE XYDrawMark
          (     wn           : CARDINAL;          (* in *)
                dataPtr      : CardArrayPtr;      (* in *)
                interval     : REAL;              (* in *)
                startTime    : REAL;              (* in - added 9/97 *)
                nelems       : CARDINAL;          (* in *)
                low, high    : CARDINAL           (* in *)
          );
  (* draw a mark on the graph for every x-value where the data in *)
  (* matchData is TRUE. The mark goes from low to high. *)
  (* Note **** this will be superceded by the definition of a Mark type. *)
  VAR
    firstPoint, lastPoint : CARDINAL; (* index of first, last visible pnts *)
    point : CARDINAL;                   (* index of current point *)
    topMark, botMark : CARDINAL; (* y-coords of top & bot of mark. *)
    marked : BOOLEAN;        (* whether we are in the middle of a mark. *)
    startMark : CARDINAL;    (* x-coord of start of mark. *)
    prevX, thisX : CARDINAL; (* limits of the current x-interval. *)
BEGIN
  IF NOT XYInitXCoord( interval, startTime, nelems, 1, FALSE,
                       firstPoint, lastPoint, prevX)
  THEN
    RETURN;
  END;
  (**** Currently, a mark will not clear a previous mark - LIMITATION *)
  WITH WindowSpecs[wn] DO
    topMark := WSP.YLow + low;  (* mark will be below axis *)
    botMark := WSP.YLow + high;
  END ; (* with WindowSpecs *)
  marked := FALSE;
  (* Don't actually draw mark until a contiguous marked interval is done. *)
  FOR point := firstPoint TO lastPoint DO
    thisX := XYNextXCoordinate();
    IF dataPtr^[point] # 0 THEN
      IF NOT marked THEN
        startMark := prevX;  (* begin new marked interval. *)
        marked    := TRUE;
      END;
    ELSIF marked THEN
      (* Draw the mark up through the previous interval *)
      FillBlock( startMark, prevX, topMark, botMark);
      marked := FALSE;
    END ; (* if dataPtr *)
    prevX := thisX;
  END; (* for *)
  IF marked THEN
    FillBlock( startMark, thisX, topMark, botMark);        (* final mark *)
  END
END XYDrawMark;


PROCEDURE XYSetDrawXRange
          ( xLow, xHigh, xInterval : REAL;
            dotAlignment : FirstDotLocation
          );
  (* define range of graph to display, in user's arbitrary units.
    xInterval is the interval between x tick marks.
    This is also the interval between x numeric labels, unless there
    are too many to fit evenly, in which case only some get included.
    Param dotAligment determines where, in the interval 0 to 1 (interval
    length), the first data point should be considered to fall.
  *)
  (* Computes the label string for the x-axis numeric labels.
    Also save an array of x-pixel locations for x-axis tick marks.
  *)

  CONST
    LongestXNumLab=9;
  VAR
    prevPos : CARDINAL;
    tickMult, tickBase : REAL;  (* used to convert X tick coord to pixels *)
    nDecimals : CARDINAL;
    x, xWidth : REAL;
    intervalIndex, numSkip : CARDINAL;
    numHere : BOOLEAN;

  PROCEDURE PlaceTickAndNum( x : REAL; placeNum, longTick : BOOLEAN);
    (* represent x as string, to be placed centered near xPixel.
       This is done by placing in location in in TitleLines[0].Text,
       if this does not conflict with the existing string.
       Places a tick mark at this location, long if indicated.
    *)
    CONST
      SpacesBetweenLabels = 2;
    VAR
      xPixel : CARDINAL;
      string : ARRAY [0..LongestXNumLab-1] OF CHAR;
      length : CARDINAL;
      startPos, lastPos : CARDINAL;
      i  : CARDINAL;
  BEGIN
    (* xPixel is computed exactly here; then adjusted below for labels. *)
    xPixel := TRUNC( (x + tickBase) * tickMult );
    IF NumberXTicks < MaxNumXTicks THEN
      INC(NumberXTicks);
      XTickList[NumberXTicks] := xPixel;
      XTickLong[NumberXTicks] := longTick;
    END; (* if NumberXTicks *)
    IF placeNum THEN
      Numbers2.RealToStr( x, nDecimals, LongestXNumLab, TRUE, string);
      StrEdit.CrunchBlanks(string);
      StrEdit.CutLeadingChars("0", string);
      StrEdit.CutTrailingChars("0", string);
      StrEdit.CutTrailingChars(".", string);
      length := M2Strings.Length(string);
      IF length = 0 THEN
        string := "0";
        INC(length);
      END;
      IF NOT ODD(length) THEN
        (* adjust xPixel to (desired) center of char *)
        DEC(xPixel, CharWidth DIV 2);
      END; (* if NOT *)
      lastPos := xPixel DIV CharWidth + length DIV 2;
      IF lastPos > ScreenWidthChars-1 THEN
        lastPos := ScreenWidthChars-1;   (* fit onto end of line. *)
      END ; (* if lastPos *)
      startPos := lastPos + 1 - length;
      IF startPos > prevPos + SpacesBetweenLabels THEN
        FOR i := 0 TO length-1  DO
          TitleLines[0].Text[ startPos + i] := string[i];
        END ; (* for i *)
        prevPos := lastPos;
      END ; (* if startPos *)
    END; (* if placeNum *)
  END PlaceTickAndNum;


BEGIN (* procedure XYSetDrawXRange *)
  (* Compute values used to place x-axis tick marks: *)
  tickMult := FLOAT(ScreenPixelWidth) / (xHigh - xLow);
  tickBase := (0.5 + FLOAT(XLow)) / tickMult - xLow;
  NumberXTicks := 0;
  XRangeLow := xLow;
  XRangeHigh:= xHigh;
  xWidth := xHigh - xLow;
  (* TitleLines[0] will hold the x numeric labels: *)
  LowLevel.Fill( SYSTEM.ADR(TitleLines[0].Text), ScreenWidthChars, BlankChar);
  prevPos := 0;
  IF (xInterval > xWidth  / FLOAT(MinNumXTicks)) OR
      (xInterval < xWidth / FLOAT(MaxNumXTicks) )
  THEN
    (* Ignore user specification, just use a nice interval. *)
    xInterval := xWidth  / FLOAT(MaxNumXLabels);
    (* the following will decrease xInterval: *)
    AdjustIncrement125( xInterval, numSkip, nDecimals);
    nDecimals := Numbers.Min( nDecimals, LongestXNumLab-2);
  ELSE
    (* Not enough to avoid jamming labels together; they should also be *)
    (* evenly spaced. Here's where we determine the spacing, relative to *)
    (* the tick marks. *)
    numSkip := TRUNC( xWidth / xInterval / FLOAT(MaxNumXLabels) + 0.9);
    IF numSkip = 0 THEN
      numSkip := 1;
    END;
    nDecimals := 4;
  END;

  x := xLow / xInterval;
  IF x < MaxCardFloat/2.0 THEN
    intervalIndex := TRUNC(x);
    x := FLOAT( intervalIndex) * xInterval;
    (* Note: if we want to force a tick mark & label at the left, then
      we make intervalIndex one greater than here, don't do the x < xLow
      block, and include the following line:
        PlaceTickAndNum( xLow, TRUE, FALSE);
    *)
    IF x < xLow THEN
      INC( intervalIndex);
      x := x + xInterval;
    END;
    WHILE x < xHigh DO
      numHere := intervalIndex MOD numSkip = 0;
      PlaceTickAndNum( x, numHere, numHere);
      INC( intervalIndex);
      x := x + xInterval;
    END ; (* while x *)
  END;
  (*  PlaceTickAndNum( xHigh, TRUE, FALSE); (* place tick mark at right *)*)
  TitleLines[0].Text[ prevPos+1] := 0C;     (* terminate string. *)
  TitleLines[0].X := 0; (* num labels always start at beginning of line. *)
  CASE dotAlignment OF
      TimeZero : TimeRepresentedByPoint0 := 0.0;
    | TimeHalf : TimeRepresentedByPoint0 := 0.5;
  END;
END XYSetDrawXRange;


(*$R-*)
PROCEDURE XYInitYCoord( wn, origin : CARDINAL;
                        relativeScale : REAL );
  (* Initialize Y coordinate estimation.Call before XYYCoordinate.
    See XYDrawTrace for description of origin and relativeScale.
    As of 9/97, not used externally at all, but exported to match
    XYYCoordinate, which is used externally. *)
BEGIN
  WITH WindowSpecs[wn] DO
    Low     := WSP.YLow;
    High    := WSP.YHigh;
  END;
  Range   := Low - High;
  (*  base is the pixel location of center of window *)
  IntBase  := (Low + High) DIV 2;
  IntRange := Range DIV 2;
  YOrigin  := origin;
  (* compute topNum, botNum such that topNum/botNum = multiplier *)
  Numbers2.ApproximateRatio( relativeScale * WindowSpecs[wn].WSP.dataMultiplier,
                             topNum, botNum);
END XYInitYCoord;
(*$R=*)

(*$R-*)
PROCEDURE XYYCoordinate( dataValue  : CARDINAL;(* in - point from array *)
                         signedData : BOOLEAN  (* in - interpret dataValue signed? *)
                       ) : CARDINAL;
  (* Compute vertical pixel coordinate for this point.
     Scales the value to the window size, and clip it if necessary.
     XYInitYCoord must have been called beforehand.
  *)
  VAR
    scaledValue : CARDINAL;
    intData : INTEGER;
    negative : BOOLEAN;
BEGIN
  IF signedData THEN
    IF dataValue = 0 THEN
      RETURN IntBase;        (* even if botNum = 0, we still want to plot 0. *)
    END;
    (*$R-*)
    intData := INTEGER(dataValue);     (**** COERCION, not portable. *)
    (*$R=*)
    negative := intData < 0;
    scaledValue := Numbers2.MulDiv( ABS(intData), topNum,botNum);
    IF scaledValue > IntRange THEN
      scaledValue := IntRange;
    END;
    IF negative THEN
      RETURN IntBase + scaledValue;
    ELSE
      RETURN IntBase - scaledValue;
    END;
  ELSE
    IF dataValue <= YOrigin THEN
      RETURN Low;            (* even if botNum = 0, we still want to plot 0. *)
    END;
    scaledValue := Numbers2.MulDiv( dataValue - YOrigin, topNum, botNum);
    (* clip if needed and place in window. *)
    IF scaledValue < Range THEN
      RETURN Low - scaledValue;
    ELSE
      RETURN High;
    END ; (* if scaledValue *)
  END ; (* if signedData *)
END XYYCoordinate;
(*$R=*)


PROCEDURE XYDrawTrace( wn : CARDINAL;              (* in - window to use *)
                       interval : REAL;            (* in - units per point. *)
                       startTime: REAL;            (* in - added 9/97 *)
                       dataPtr : CardArrayPtr;     (* in - to data array. *)
                       nelems : CARDINAL;          (* in - size of array. *)
                       boolPtr    : CardArrayPtr;  (* in - array of "bool" *)
                       omitBool   : BOOLEAN;       (* in - omit or use bool? *)
                       dataPoint1 : CARDINAL; (* in - first usable index *)
                       boolPoint1 : CARDINAL; (* in - first DATA index with bool *)
                       boolPointN : CARDINAL; (* in - last DATA index with bool *)
                       lagBool    : INTEGER;  (* in - DATA index at bool^[0] *)
                       signedData : BOOLEAN;       (* in - TRUE if data Int *)
                       scattered  : BOOLEAN;       (* in - or connected. *)
                       verticalConnect : BOOLEAN;  (* in - if connected *)
                       fillMissing : CARDINAL;     (* in - how fill near missing *)
                       thickness       : CARDINAL; (* in - pixel thickness *)
                       origin        : CARDINAL;   (* in - data value @ y-origin *)
                       relativeScale : REAL;       (* in *)
                       interruptible : BOOLEAN     (* in - stop if key? *)
                    )                : BOOLEAN;    (* out - completed? *)
  (* Draw the specified data in the specified window at the specified
    y scales.  Assumes x-scale as implied by XYSetDrawXRange. Points
    not in the current x-range will not be drawn.
    If the array boolPtr is non-null, then it is used to determine
    which data points are to be omitted or included, depending on the
    sense of "omitBool".

    The data and bool arrays may have different starting and ending times; the
    difference is given in param "lagBool". Not all data points need be shown:
    the first and last candidate's indices are dataPoint1" and "nelems". The
    indices of the first and last data points with matching bool elements are
    "boolPoint1" and "boolPointN". If boolPoint1 > dataPoint1 or boolPointN <
    nelems, then the data points with no corresponding bool element are
    considered non-missing (it is up to the caller to preadjust dataPoint1 and
    nelems if that is not the desired behavior).

     Points can be scattered or connected. If they are connected, then they may
     be connected diagonally or vertically. If they are scattered and
     verticalConnect, they will be drawn as horizontal bars without the
     vertical lines.

     If fillMissing > 0 and connected and not verticalConnect, then the line
     before the first or after the last non-missing point will extend beyond
     the non-missing point. The x-coordinate of the extension will be halfway
     to the missing point. The y-coordinate of the extension will be equal to
     the non-missing point (a horizontal segment) if fillMissing = 1, or will
     be halfway to the missing point's value if fillMissing =2. (useful if even
     missing points were used in the smoothed line.)

     origin is the raw data value which will be mapped to the bottom of
     the Y-axis for this window.

     If relativeScale is 1.0, then the raw data value 32768 (internal
     constant DefaultDataRange) will be mapped to the top of the Y-axis for
     this window. If relativeScale is smaller/larger, then the same data will
     be displayed smaller/larger, with the proportions relative to origin
     (not necessarily to 0).

     If interruptible and key is struck, stops drawing and returns false.

     **** thickness is implemented fairly crudely, though simply. Points are
     ***  always square, jaggies are not removed, efficiency is so-so.
  *)
  VAR
    point : CARDINAL;
    firstPoint, lastPoint : CARDINAL;
    prevX, thisX, prevY, thisY, saveX, saveY : CARDINAL;
    noMoreMissing, prevMissing, thickness1 : BOOLEAN;
    missingFillin, thickMinus, thickPlus : CARDINAL;


  PROCEDURE HorizLine( x1, x2, yy : CARDINAL);
    VAR
      y1 : CARDINAL;
  BEGIN
    FOR y1 := yy-thickMinus TO yy+thickPlus DO
      VGAGraphics.HorizLine( x1, x2, y1 );
    END;
  END HorizLine;


  PROCEDURE WideHorizLine( x1, x2, yy : CARDINAL);
  BEGIN
    HorizLine( x1 - thickMinus, x2 + thickPlus, yy);
  END WideHorizLine;


  PROCEDURE DrawPoint;
    VAR
      x1, x2, y1, y2, dif : CARDINAL;

    PROCEDURE InitXY( relX, relY : INTEGER);
    BEGIN
      x1 := CARDINAL( INTEGER(prevX) + relX);
      x2 := CARDINAL( INTEGER(thisX) + relX);
      y1 := CARDINAL( INTEGER(prevY) + relY);
      y2 := CARDINAL( INTEGER(thisY) + relY);
    END InitXY;

  BEGIN
    IF verticalConnect THEN
      IF NOT (scattered OR prevMissing) AND (prevY # thisY) THEN
        VGAGraphics.VertLine( prevX, prevY, thisY);
      END;
      IF prevX # thisX THEN
        IF scattered THEN
          INC( prevX);       (* give the points a chance to separate. *)
        END;
        HorizLine( prevX, thisX, thisY);
      END;

    ELSIF scattered OR (point = firstPoint) THEN
      IF thickness1 THEN
        VGAGraphics.SetPoint( thisX, thisY);
      ELSE
        WideHorizLine( thisX, thisX, thisY);
      END;

    ELSE (* connected non-vertical points *)
      IF prevMissing THEN
        IF missingFillin = 0 THEN
          prevX := thisX;
          prevY := thisY;
        ELSE
          prevX := (prevX + thisX) DIV 2;
          IF missingFillin = 1 THEN
            prevY := thisY;
          ELSE
            prevY := (prevY + thisY) DIV 2;
          END;
        END;
        IF thickness1 THEN
          VGAGraphics.SetPoint( prevX, prevY);
        END;
      END; (* if prevMissing *)
      IF thickness1 THEN
        VGAGraphics.DrawLineTo( thisX, thisY);
      ELSE (* thick line - easiest to visualize if you draw two squares
          on a grid: one around prev point and one around thisPoint.
        *)
          (* Normally the prev point will already have been filled in,
          so it's ok that all the pixels in it are not redrawn now.
          When not so, fill it in now
          *)
        IF prevMissing THEN (* fill in point which starts line. *)
          WideHorizLine( prevX, prevX, prevY);
        END; (* if *)

          (**** Algorithm problem: we're saving lines of code but filling in
           *** many of the same pixels twice. *)
        IF thisY # prevY THEN
          (* connect corresponding points along the top or bot of squares. *)
          IF prevY > thisY THEN
            (* Line slants upward; Begin at top left of squares: *)
            InitXY( -INTEGER(thickMinus), -INTEGER(thickMinus));
          ELSE
            (* Line slants downward; Begin at bottom left of squares: *)
            InitXY( -INTEGER(thickMinus), thickPlus);
          END;
          FOR dif := 0 TO thickness-2 DO
            (* Moving across the top or bottom of the squares. *)
            (* doesn't do the last point, b/c it's done in next set. *)
            VGAGraphics.DrawLine( x1 + dif, y1, x2 + dif, y2 );
          END;
        END;
        (* connect corresponding points along the right edge of the square *)
        (* Begin at top right of squares: *)
        InitXY( thickPlus, -INTEGER(thickMinus));
        FOR dif := 0 TO thickness-1 DO
          (* Moving down the right of the squares. *)
          VGAGraphics.DrawLine( x1, y1 + dif,  x2, y2 + dif);
        END; (* if thickness *)
      END;
    END; (* if verticalConnect *)
    prevMissing := FALSE;
  END DrawPoint;


  PROCEDURE InitSub() : BOOLEAN;
  BEGIN
    RETURN XYInitXCoord( interval, startTime, nelems, dataPoint1,
                         NOT verticalConnect, firstPoint, lastPoint, prevX)
  END InitSub;


BEGIN (* procedure XYDrawTrace *)
  IF NOT InitSub() THEN
    RETURN TRUE;              (* no displayable data *)
  END;
  IF (verticalConnect AND scattered AND (LargerIncrement > thickness)) OR
     ( NOT verticalConnect AND NOT scattered AND
       ( (firstPoint = lastPoint) OR
         (MinimumIncrement >= ScreenPixelWidth DIV 2)
     ) )
  THEN
    (**** Experimental: When "vertical" scattered points become separable,
    ***  change to standard scattergram (so the separate points can be seen.
    ***  Also (9/97): When non-vertical non-scattered, and there is could be
    *** one point on the screen, switch to vertical so it doesn't disappear. *)
    verticalConnect := NOT verticalConnect;
    IF NOT InitSub() THEN
      RETURN TRUE;
    END;
  END; (* if *)
  (* under what conditions do we need to draw extra line around miss point? *)
  IF verticalConnect OR scattered OR (MinimumIncrement < 2) (* (approx) *)
  THEN
    missingFillin := 0;
  ELSE
    missingFillin := fillMissing;
  END;
  IF thickness = 0 THEN HALT END;
  IF thickness > MaxThicknessPoint THEN HALT END;
  thickness1 := thickness = 1;
  thickMinus := (thickness-1) DIV 2;
  thickPlus  := thickness DIV 2; (* so: thickMinus+thickPlus+1 = thickness *)
  XYInitYCoord( wn, origin, relativeScale );
  VGAGraphics.StartNewCurve;
  prevMissing := TRUE;
  noMoreMissing := boolPtr = NIL;
  FOR point := firstPoint TO lastPoint DO
    IF interruptible AND ((point-firstPoint) MOD 50 = 0) AND
       KeyProcess.KeyStruck()     (* takes 0.5 msec on 20 Mhz 386. *)
    THEN
      RETURN FALSE;
    END;
    thisY := XYYCoordinate( dataPtr^[point], signedData);
    thisX := XYNextXCoordinate();
    IF noMoreMissing THEN
      DrawPoint;
    ELSIF point > boolPointN THEN
      noMoreMissing := TRUE;
      DrawPoint;             (* we've exhausted the missing array *)
    ELSIF (point < boolPoint1) OR
      ( (boolPtr^[VAL(CARDINAL,VAL(INTEGER,point)-lagBool)] = 0) = omitBool)
    THEN
      DrawPoint;
    ELSE (* missing data point *)
      IF (missingFillin > 0) AND NOT prevMissing THEN
        saveX := thisX;
        saveY := thisY;
        thisX := (prevX + thisX) DIV 2;
        IF missingFillin > 1 THEN
          thisY := (prevY + thisY) DIV 2;
        ELSE
          thisY := prevY;
        END;
        DrawPoint;
        thisX := saveX;
        thisY := saveY;
      END;
      VGAGraphics.StartNewCurve;
      prevMissing := TRUE;
    END;
    prevX := thisX;
    prevY := thisY;
  END ; (* for *)
  RETURN TRUE;
END XYDrawTrace;



PROCEDURE XYBeginGraphicsMode();
  (* save screen and set it for graphics *)
BEGIN
  IF NOT graphicsMode THEN
    IF NOT registerDone THEN
      PassError.RegisterGraphicsOff( XYEndGraphicsMode);
      registerDone := TRUE;
    END;
    IF NOT VGAGraphics.NewCursorHandle( cursorHandle) THEN HALT END;
    VGAGraphics.GraphicsMode( TRUE);
    VGAGraphics.ClearScreen;
    GraphText.SetGraphicText;
    ModeDelay;
    VGAGraphics.DisplayOn(TRUE);
    graphicsMode := TRUE;
  END;
END XYBeginGraphicsMode;


PROCEDURE XYEndGraphicsMode();
  (* reset normal (text) mode and restore entry screen. *)
BEGIN
  IF graphicsMode THEN
    VGAGraphics.ReleaseCursorHandle( cursorHandle);
    VGAGraphics.TextMode;
    GraphText.RestoreTextText;
    ModeDelay;
    VGAGraphics.DisplayOn(TRUE);
    graphicsMode := FALSE;
  END ; (* if graphicsMode *)
END XYEndGraphicsMode;


PROCEDURE XYReportGraphicMode() : BOOLEAN;
  (* Are we in graphics mode now? *)
BEGIN
  RETURN graphicsMode;
END XYReportGraphicMode;


PROCEDURE XYGetYLow( wn : CARDINAL ) : CARDINAL;
  (* returns the y-coordinate of the x-axis for the given window. *)
BEGIN
  RETURN( WindowSpecs[ wn ].WSP.YLow );
END XYGetYLow;


PROCEDURE XYDrawVCursor( xCursorLoc : REAL );
  (* Draw a vertical cursor at x value given in data (not screen) units. *)
  CONST
    InvertColors = 7C;       (* seems to give better contrast than 17C. *)
  VAR
    x : Xcoord;
BEGIN
  x := UserXtoPixels( xCursorLoc );
  VGAGraphics.DrawCursor( cursorHandle, x,x, 0,Ymax,InvertColors);
END XYDrawVCursor;


PROCEDURE XYClearVCursor;
  (* Remove the vertical cursor from the screen *)
BEGIN
  VGAGraphics.ClearCursor( cursorHandle);
END XYClearVCursor;


PROCEDURE UserXtoPixels( userXcoord : REAL ) : Xcoord;
  (* converts the x-coordinate in user units into pixels. *)
  VAR
    xIntermed : REAL;       (* compiler chokes on full expression *)
BEGIN
  IF (userXcoord >= XRangeLow) AND (userXcoord <= XRangeHigh) THEN
    xIntermed := userXcoord / (XRangeHigh - XRangeLow) *
      FLOAT(XHigh - XLow) + 0.5;
    RETURN( XLow + TRUNC( xIntermed ));
  ELSE
    HALT;            (* Error condition - out-of-range *)
  END; (* if userXcoord *)
END UserXtoPixels;



PROCEDURE XYVertLine( x, y1, y2 : CARDINAL);
  (* These are pixel coordinates; this is a bit clumsy. *)
BEGIN
  VGAGraphics.VertLine(x, y1, y2);
END XYVertLine;


PROCEDURE ReportMaxThickness( VAR points, lines : CARDINAL);
  (* Tell the client what the max allowed values are for pen width. *)
BEGIN
  points := MaxThicknessPoint;
  lines  := MaxThicknessLine;
END ReportMaxThickness;


BEGIN (* module	*)
  graphicsMode := FALSE;
  registerDone := FALSE;
  XRangeLow := 0.0;            (* initial values will make nothing display. *)
  XRangeHigh:= 0.0;
END  XYGraphs. (* implementation module *)
(* CRC = 60138;104 03 05 07 50 20 *)