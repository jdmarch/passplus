IMPLEMENTATION MODULE SmooDraw;
(*
Copyright (c) Delta Software, 1987-2004. All rights reserved.
System:     Smooth - Time series smoother
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Interface with lower-level display routines.
  Draw vertical lines from each peak or trough in the smoothed curve.

Revision History:
   March 11, 1987 - extracted from smoodisplay.mod
   April 2-3, 1987 - first full draft
   May 26, 1987 - allow EndGraphicsMode without StartGraphicsMode
     SetNumberOfWindows computes dataMultiplier wrong (sign reversal).
   May 27, 1987 - InitYCoord needs unavailable variable info. Temporary
     solution, is assume data is Cardinal.
     Sign reversal in YCoordinate computation.
     DrawTrace didn't check for scattered.
     SetNumberWindows didn't initialize WindowSpecs[0].
     Try making LegendRow smaller, so it will be visible.
     Improve spacing between windows; locate x legend #s correctly.
   June 3, 1987 - implement display of residuals by rewriting YCoordinates.
   June 5, 1987 - DumpScreen.
   June 8, 1987 - LoadFont in module initialization.
   June 9, 1987 - DrawMark - includes making module XCoordinates global.
   June 10, 1987 - xInterval in SetDrawXRange. No "c-" on unselected label.
     move YLow up a half char, so next title doesn't run into it.
   June 13, 1987 - move label to right, and make Y-axis extend up past it.
     with arrow marker still to left of axis.
   July 15-7, 1987 - use GetArrayPointer, ReleaseArrayData for EMS.
   August 21, 1987 - change declaration position of WindowSpecs, to avoid
     bug in compiler v 2.99e.
   October 4, 1987 - FrameKey exported from ScrnTypes now.
   April 9, 1988 - Display Help summoned with frame name, not number, now.
   November 13-14, 1988 - when drawing trace, mark peaks/troughs if desired.
   December 1, 1988 - GetIndexOfNextPeak doesn't use type PeakOrTrough now.
   December 21, 1988 - JPI conversion. RamFont not yet converted.
   December 24-25, 1988 - run time check $R --> $O. Note; had to expand the
     span of these checks, or JPI compiler bug misses them.
   March 25-26, 1989 - new: SetYNumericFormat, DrawYNumericLabels.
    Also put tick marks on X-axis numeric labels.
   February 16, 1990 - mbc.  Convert back for Logitech.  VAL( Real8, ...
     replaced by FLOAT( ).
  March 11, 1990 - use M2Strings. Use file RAMFONT.FNT, not SMOOTH.FNT.
  March 19, 1990 - dump screen directly to printer now, via new
    module SmooDra2. Remove call to RamFontDump.
  March 20, 1990 - convert $O (JPI) back to $R (Logi) NOTE **** incompatible
  June 28, 1990 - mbc.  Eliminate imports from RamFont; change to use Hercules
    instead.
  June 29, 1990 - mbc.  Replace PixelsPerRow with CharHeight.
  July 2, 1990 - mbc.  Change SetYNumericFormat to compute XLow differently.
  July 3, 1990 - mbc.  Move Label row over a few pixels.  Save screen during
    help.
  July 9, 1990 - mbc.  Radical surgery to use transplanted routines from
    XYGraphs.
  July 10, 1990 - mbc.  Remove code duplicated in XYGraphs.  Clean up.
  July 12, 1990 - mbc.  Eliminate WindowSpecs; put in call to XYGetYlow.
  July 29, 1990 - mbc.  Use of XYDrawVCursor, XYClearVCursor.
  November 29, 1990 - SmooDra2 renamed SmooPr0.
  May 3, 1991 - Set normal colors before ClearScreen.
  April 2-3, 1993 - convert Hercules references to XYGraphs references,
    (which is now VGA-oriented) for slightly greater compartmentalization.
  April 5, 1993 - Initialize display type.
  April 6, 1993 - add SetColor, ClearYLabels.
  April 7, 1993 - use REAL instead of Real8.
  April 7, 1993 - add SetTitleLine, and nTitle param to SetNumberWindows.
    Don't use imported NoneToMany as param of SetYNumericFormat.
    Remove unused imports.
  April 11, 1993 - because we must not refer to PassOptions during module
    init, we call Displays.Init from GraphicsMode now.
  September 4, 1993 - adapt to minor change in XYYCoordinate params.
  March 16, 1994 - add param exactRequest to proc SetYNumericFormat,
    and new procs DrawYTextLabels and DescribeGrid.
  March 20, 1994 - improving aligment of data points with x-axis ticks, labels:
    Add traceInfo.connectVertically parameter to call to XYGraphs.XYDrawTrace.
    Add TimeHalf parameter to call to XYGraphs.XYSetDrawXRange.
    Add centerCoords param to call to XYGraphs.XYInitXCoord.
  March 21-23, 1994 - remove param matchValue from proc DrawMark (now uses
    boolean variable). Also in DrawMark, process missing data array.
    Qualify imports except from XYGraphs.
  March 24, 1994 - In DrawTrace, before using missing data array, check that
    its interval is about the same as the interval of the array being drawn.
    Adapt to new parameters of XYDrawTrace.
  October 11, 1994 - fix bug from 3/20/94. When drawing vertical lines to
    peaks and troughs, in proc MarkPeaksAndTroughs, calling proc
    SmooPeaks.PrepareToRetrievePeaks, need param TRUE (centered) instead
    of FALSE (not centered).
  December 14, 1994 - Add proc ReportGraphicMode.
    Eliminate proc ShowHelp; can do in graphic mode now.
  January 17-18, 1995 - add thickness param to DrawTrace.
    Support missing data detection when there are an integer number of
    missing detection points per data (display) point. This is notably
    true after reduction. Otherwise, no message, just don't detect missing.
  January 22, 1995 - for missing data detection, revert to requiring exact
    match between missing and data arrays (so user has more control over
    how disagreements between page scores are adjudicated.)
  February 2, 1995 - adapt to new GetArrayPointer params and use
    new Get2ArrayPointers.
  February 4, 1995 - add interruptible param to DrawTrace. Add ClearScreen.
  April 12, 1996 - make title line and label be VAR, to save stack space.
  May 10-11, 1996 - adapt to new more complex boolData in SmooGraphs.
  May 20-21, 1996 - add proc AdjustWindowSize. DrawLabel now specifies
    text of pointerLabel instead of logical conditions.
  September 1-2, 1997 - adapt to new startTime attribute of data arrays,
    using new params to XYGraphs procs and SmooGraphs.InterpretBool.
  September 19. 1997 - add origin param to DrawTrace.
  June 24, 2002 - add fillMissing param to DrawTrace. **** Needs more thought.
	January 26, 2004 - add SaveScreen, rename DumpScreen to PrintScreen.
	January 26, 2004 - don't call obsolete module Displays; instead just
		VGAGraphics.Init.
*)
IMPORT SYSTEM;
IMPORT LowLevel, Numbers;

(* JDM modules *)
IMPORT Numbers2, XYGraphs, VGAGraphics;
FROM XYGraphs IMPORT
  XYSetNumberWindows, XYBeginGraphicsMode, XYEndGraphicsMode, XYClearWindow,
  XYDrawAxes, XYDrawXLegend, XYDrawYNumericLabels, XYDrawLabel, XYVertLine,
  XYSetDrawXRange, XYSetYNumericFormat, XYDrawTrace, XYDrawMark,
  XYNextXCoordinate, XYInitXCoord, XYYCoordinate, XYGetYLow, XYDrawVCursor,
  XYClearVCursor, NoneToMany,
  XYClearYLabels, XYSetColor, XYSetTitleLine, XYDrawYTextLabels,
  XYDescribeGrid, XYReportGraphicMode, XYAdjustWindowSize;

IMPORT PassOptions;
IMPORT SmooArrays, SmooVariables, SmooPr0, SmooGraphs, SmooPeaks;

CONST
  IntervalTolerance = 1.0E-5;


PROCEDURE SetNumberWindows( nWin, nTitle : CARDINAL);
  (* say how many windows the screen will be divided into, *)
  (* and how many title lines the screen will have. *)
BEGIN (* procedure SetNumberWindows *)
  XYSetNumberWindows( nWin, nTitle );
END SetNumberWindows; (* procedure *)


PROCEDURE AdjustWindowSize( wn : CARDINAL; size : CARDINAL);
  (* For the specified window, set its size, if possible, to
    size/MaxCard.
  *)
BEGIN
  XYAdjustWindowSize( wn, size);
END AdjustWindowSize;


PROCEDURE SetTitleLine( n : CARDINAL; VAR str : ARRAY OF CHAR);
  (* set the contents of title line n (starts with 1). *)
  (* Ignored if n is out of range. *)
BEGIN (* procedure SetTitleLine *)
  XYSetTitleLine( n, str);
END SetTitleLine; (* procedure *)


PROCEDURE SetColor( color : CARDINAL);
  (* sets the color for upcoming draw operations, until changed. *)
BEGIN (* procedure SetColor *)
  XYSetColor(color);
END SetColor; (* procedure *)



PROCEDURE ClearWindow( wn : CARDINAL);                 (* in *)
  (* clear this window. If wn=0, clear the whole screen. *)
BEGIN (* procedure ClearWindow *)
  XYClearWindow( wn );
END ClearWindow; (* procedure  *)


PROCEDURE ClearYLabels( wn : CARDINAL);
  (* Clear the tick marks and labels to the left of this window's Y axis. *)
BEGIN (* procedure ClearYLabels *)
  XYClearYLabels( wn);
END ClearYLabels; (* procedure *)


PROCEDURE DescribeGrid( wn : CARDINAL; horizY, vertX : INTEGER);
  (* If horizY is negative, this window will have no horizontal grid lines.
    Otherwise, it represents the color of those lines.
    Likewise for vertX. Grid lines are drawn at tick marks.
    Default is no grid lines.
  *)
BEGIN
  XYDescribeGrid( wn, horizY, vertX);
END DescribeGrid;



PROCEDURE DrawAxes( wn : CARDINAL);                    (* in *)
  (* Draw a set of axes for this window. *)
  (* Includes X-axis tick marks, that were computed in SetDrawXRange. *)
BEGIN (* procedure DrawAxes *)
  XYDrawAxes( wn );
END DrawAxes; (* procedure  *)


PROCEDURE DrawXLegend();
  (* Draw the X legend, including low and high values, for the screen. *)
BEGIN (* procedure DrawXLegend *)
  XYDrawXLegend();
END DrawXLegend; (* procedure  *)


PROCEDURE SetYNumericFormat
          ( nDigits          : CARDINAL;
            spacing          : CARDINAL;
            exactRequest     : CARDINAL    (* if spacing = 0 *)
          );
  (* Specify the width of the left margin of displays, into which Y-axis
    numeric labels must be fit; also specify roughly how tightly spaced
    these labels should be, on a scale of 1 to 5.
    Alternatively, specify spacing = 0 and give an exact request for
    the number of y-axis labels overall (may still not be honored exactly).
  *)
BEGIN (* procedure SetYNumericFormat *)
  XYSetYNumericFormat( nDigits, VAL(NoneToMany, spacing ), exactRequest);
END SetYNumericFormat; (* procedure *)


PROCEDURE DrawYNumericLabels
          ( wn               : CARDINAL;
            lowRange,
            highRange        : REAL);
  (* Draw the numeric labels and tick marks on the Y axis for this window. *)
BEGIN (* procedure DrawYNumericLabels *)
  XYDrawYNumericLabels( wn, lowRange, highRange );
END DrawYNumericLabels; (* procedure *)


PROCEDURE DrawYTextLabels
          ( wn               : CARDINAL;         (* which window? *)
            lowRange,
            highRange        : REAL;
            delim            : CHAR;             (* delimiter in labStr *)
            VAR labStr       : ARRAY OF CHAR     (* in - label values. *)
          );
  (* Instead of numeric labels in this window, draw text labels at integer
    y-coordinates (0, 1, 2...). The labels for each coordinate are
    delimited in labStr by the character delim. A label will be truncated
    if it is longer than the width specified in proc SetYNumericFormat.
  *)
BEGIN
  XYDrawYTextLabels(wn, lowRange, highRange, delim, labStr);
END DrawYTextLabels;



PROCEDURE DrawLabel( wn : CARDINAL;                    (* in *)
                     VAR label : ARRAY OF CHAR;        (* in *)
                     VAR pointerLabel : ARRAY OF CHAR  (* in *)
                   );
  (* Display text label over graph, and pointer label in margin. *)
BEGIN
  XYDrawLabel( wn, label, pointerLabel );
END DrawLabel; (* procedure  *)


PROCEDURE DrawMark
          (     wn           : CARDINAL;                   (* in *)
                matchData    : SmooArrays.DataArray;       (* in *)
                low, high    : CARDINAL                    (* in *)
          );
  (* draw a mark on the graph for every x-value where the data in *)
  (* matchData is TRUE. The mark goes from low to high. *)
  (* Note **** this will be superceded by the definition of a Mark type. *)
  VAR
    arrayInfo : SmooArrays.ArrayInfo;
    arrayPointer : SmooArrays.ArrayDataPointer;
BEGIN (* procedure DrawMark *)
  SmooArrays.GetArrayInfo( matchData, arrayInfo);
  SmooArrays.GetArrayPointer( matchData, arrayPointer, SmooArrays.Lock);
  XYDrawMark( wn, arrayPointer.pcards, arrayInfo.interval, arrayInfo.startTime,
              arrayInfo.nelems, low, high );
  SmooArrays.ReleaseArrayData( matchData, FALSE);
END DrawMark; (* procedure  *)


PROCEDURE SetDrawXRange( xLow, xHigh, xInterval : REAL);
  (* define range of graph to display, in user's arbitrary units. *)
  (* xInterval is the interval between numeric x labels. *)
  (* compute the label string for the x-axis numeric labels. *)
  (* Also save an array of x-pixel locations for x-axis tick marks. *)
BEGIN (* procedure SetDrawXRange *)
  (* Compute values used to place x-axis tick marks: *)
  XYSetDrawXRange( xLow, xHigh, xInterval, XYGraphs.TimeHalf );
END SetDrawXRange; (* procedure  *)


PROCEDURE DrawTrace( wn : CARDINAL;                    (* in *)
                     traceInfo : SmooGraphs.TraceInfo; (* in *)
                     residuals : BOOLEAN;              (* in *)
                     scattered : BOOLEAN;              (* in *)
                     fillMissing : CARDINAL;            (* in - flat-fill around missing *)
                     thickness : CARDINAL;             (* in *)
                     origin    : CARDINAL;             (* in *)
                     relativeScale : REAL;             (* in *)
                     interruptible : BOOLEAN           (* in *)
                    )              : BOOLEAN;
  (* draw the specified data in the specified window at the specified *)
  (* y scales.  Assumes x-scale as implied by SetDrawXRange.  *)
  (* Points can be scattered or connected. *)
  VAR
    arrayInfoForTrace : SmooArrays.ArrayInfo;
    boolInfo          : SmooArrays.ArrayInfo;
    data              : SmooArrays.DataArray;
    dataPtr           : SmooArrays.CardArrayPointer;
    arrayPointer      : SmooArrays.ArrayDataPointer;
    boolPtr           : SmooArrays.ArrayDataPointer;
    ok                : BOOLEAN;
    omitBool          : BOOLEAN;
    dataPoint1        : CARDINAL;   (* first usable index *)
    boolPoint1        : CARDINAL;   (* first DATA index with bool *)
    boolPointN        : CARDINAL;   (* last DATA index with bool *)
    lagBool           : INTEGER;    (* DATA index at bool^[0] *)

  PROCEDURE MarkPeaksAndTroughs();
    (* If defined for this variable, draw vertical lines from each *)
    (* peak or trough of the smoothed curve, to the x-axis. *)
    (* **** For now, will not show peaks for scattergram or residuals. *)
    (* **** Inefficient; should compute only needed X-Coords, not all. *)
    TYPE
      Xcoord = CARDINAL;
      Ycoord = CARDINAL;
    VAR
      point, firstPoint, lastPoint, nextPoint : CARDINAL;  (* array indices *)
      X : Xcoord;
      xAxis : Ycoord;
      dumPrevX : CARDINAL;

    PROCEDURE GetNextPeakOrTrough() : BOOLEAN;
      (* Get the location of the next peak or trough. Return FALSE if *)
      (* there are no more within the range of this graph. *)
      VAR
        truePeak : BOOLEAN;
    BEGIN (* procedure GetNextPeakOrTrough *)
      RETURN SmooPeaks.GetIndexOfNextPeak( nextPoint, truePeak) AND
             (nextPoint <= lastPoint);
    END GetNextPeakOrTrough; (* procedure *)

  BEGIN (* procedure MarkPeaksAndTroughs *)
    IF NOT (residuals OR scattered) AND
       SmooPeaks.PrepareToRetrievePeaks( data) AND
       XYInitXCoord( arrayInfoForTrace.interval,
                     arrayInfoForTrace.startTime,
                     arrayInfoForTrace.nelems,
                     1, TRUE,
                     firstPoint, lastPoint, dumPrevX)
    THEN
      xAxis := XYGetYLow( wn );   (* Y-Coordinate of x-axis. *)

      (* find the first peak or trough in the range of the current screen. *)
      REPEAT
        IF NOT GetNextPeakOrTrough() THEN
          RETURN;
        END; (* if NOT *)
      UNTIL nextPoint >= firstPoint;
      FOR point := firstPoint TO lastPoint DO
        X := XYNextXCoordinate();
        IF point = nextPoint THEN
          XYVertLine( X, XYYCoordinate( dataPtr^[point], residuals), xAxis);
          IF NOT GetNextPeakOrTrough() THEN
            RETURN;
          END; (* if NOT *)
        END; (* if point *)
      END; (* for point *)
    END; (* if NOT *)
  END MarkPeaksAndTroughs; (* procedure *)


BEGIN (* procedure DrawTrace *)
  IF residuals THEN
    data := traceInfo.residuals;
  ELSE
    data := traceInfo.result;
  END ;
  IF SmooArrays.ArraysEqual( data, SmooArrays.NoDataArray) THEN
    RETURN TRUE;
  END ;
  SmooArrays.GetArrayInfo( data, arrayInfoForTrace);
  SmooGraphs.InterpretBool(traceInfo, arrayInfoForTrace, boolInfo, omitBool,
                           dataPoint1, boolPoint1, boolPointN, lagBool);
  SmooArrays.Get2ArrayPointers( data, traceInfo.boolReduced,
                                arrayPointer, boolPtr);
  dataPtr := arrayPointer.pcards;

  ok := XYDrawTrace( wn, arrayInfoForTrace.interval,
               arrayInfoForTrace.startTime,
               dataPtr,        arrayInfoForTrace.nelems,
               boolPtr.pcards, omitBool,
               dataPoint1, boolPoint1, boolPointN, lagBool,
               residuals, scattered, traceInfo.connectVertically,
               fillMissing,
               thickness, origin, relativeScale, interruptible );
  SmooArrays.ReleaseArrayData( traceInfo.boolReduced, FALSE);
  IF ok THEN
    MarkPeaksAndTroughs;
  END;
  SmooArrays.ReleaseArrayData( data, FALSE);
  RETURN ok;
END DrawTrace;


PROCEDURE BeginGraphicsMode();
  (* save screen and set it for graphics *)
  VAR
    dumbool : BOOLEAN;
BEGIN
	VGAGraphics.Init;
  XYBeginGraphicsMode();
END BeginGraphicsMode;


PROCEDURE EndGraphicsMode();
  (* reset normal (text) mode and restore entry screen. *)
BEGIN (* procedure EndGraphicsMode *)
  XYEndGraphicsMode();
END EndGraphicsMode; (* procedure  *)


PROCEDURE ReportGraphicMode() : BOOLEAN;
  (* Are we in graphics mode now? *)
BEGIN
  RETURN XYReportGraphicMode();
END ReportGraphicMode;


PROCEDURE ClearScreen;
  (* Enter graphics mode if necessary, and clear screen. *)
BEGIN
  IF NOT ReportGraphicMode() THEN
    BeginGraphicsMode;
  ELSE
    ClearWindow(0);
  END;
END ClearScreen;


PROCEDURE DrawVCursor( xCursorLoc : REAL );
  (* Position the vertical cursor at the x location (user coordinates) *)
BEGIN (* procedure DrawVCursor *)
  XYDrawVCursor( xCursorLoc );
END DrawVCursor; (* procedure *)


PROCEDURE ClearVCursor;
  (* Remove the vertical cursor, restoring the underlying screen. *)
BEGIN (* procedure ClearVCursor *)
  XYClearVCursor;
END ClearVCursor; (* procedure *)


PROCEDURE PrintScreen() : BOOLEAN;
BEGIN
  SmooPr0.PrintScreen;
  RETURN TRUE;
END PrintScreen;

PROCEDURE SaveScreen() : BOOLEAN;
BEGIN
  SmooPr0.SaveScreen;
  RETURN TRUE;
END SaveScreen;

END  SmooDraw. (* implementation module *)
(* CRC = 42082;104 01 26 23 22 06 *)