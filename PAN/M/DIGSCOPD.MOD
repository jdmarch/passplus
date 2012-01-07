  IMPLEMENTATION MODULE DigScopDraw;
(*
Copyright (c) Delta Software, 1990-2004. All rights reserved.
System:     PASS PLUS
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Actually draw the data on the screen. Submodule of DigScope.

Revision History:
  November 12, 1993 - new, extracted from DigScope. Something of a hodgepodge.
  December 4-7, 1993 - New proc NotifyNewGrossGrid. Draw ticks and grids
    at start of screen, not just middle and end.
    Simplify a WITH statement.
  October 12, 1994 - new proc NotifyNewSubjSeq. Use this to determine
    color of trace being drawn: Black if active channel, else light grey.
    Also add local proc SetForeground to consolidate calls to VGAGraphics.
  November 18-20, 1994 - Include simple alarms: when signal is truncated, or
    when sum of rectifed inter-sample differences per chunk is large, turns
    on an alarm for a specified number of chunks. Also marks the relevant
    chunks in red.
    Interface: New procs NotifyAlarmSet, NotifyAlarmNoisy, NotifyAlarmSleep,
    BeginBriefNoise, TurnNoiseOff.
    Set alarm invariants in Init, from ScopMontage.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  December 30, 1994 - when bufPtr param to OscDisplayChunk is NIL, skip
    the chunk and just set up for the next one.
  December 31, 1994 - OscDisplayChunk now specifies range of channels
    to display (was either all, or current only).
    Stop using MI.leftmostData. Fix bug: InitBeforeFirstDataChunk clears
    column info, even when it is being used to just init one channel, which
    messes up the info about what has been cleared for the main display.
  January 1, 1995 - remove both params of InitBeforeFirstDataChunk.
    Instead, new proc ClearAllPanelData, and put initialization of ClearChunksAhead
    into the proc (when chunkNum=0). Finally clean up (simplify) proc
    ClearChunksAhead (remove unnecessary complexity from mbc).
  May 8, 1996 - Explicitly clear line in DrawStartingTimeLabel (TextHoriz
    no longer clears blanks.)
  August 7, 1997 - check DigScop0.GrayData.
  September 23, 1997 - adjust for AnalStartTime when displaying time code.
	September 20-21, 1998 - add yBaseAdjust0  to yBaseAdjust (for DC).
 		Use MC.invertPolarity instead of reading command line switch directly.
  April 25, 1999 - fix bug when some channels are very slow: assumption
   in proc TotDifs was not met. Now checked in OscDisplayChunk.
  May 2-6, 1999 - modify OscDisplayChunk to say whether the first point on
   each page is within the panel limits (for detection of display overlaps,
   see PDDMain bug fix).
  March 12-April 6, 2000 - new bandpass filter, property of a montage channel.
  August 21, 2002 - display clock time if no time code.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
*)

(* LOGI *)
IMPORT SYSTEM, MathLib0;
FROM SYSTEM IMPORT GETREG, SETREG, CODE, AX,BX,CX,DX, SI,DI,DS,ES;

(* PMI *)
IMPORT StrConv, StrEdit, Speaker;
(* JM *)
IMPORT Colors, VGAGraphics, Numbers2, StrEdit2, OsInterface;

(* PASS *)
IMPORT DigScop0, DTChannels, DTConfig, ScopMontage, PassTypes, PassColor,
  DTimeCode, DTimeQuery;


CONST
  CharHeight = DigScop0.CharHeight;
  CharWidth  = DigScop0.CharWidth;
  ScreenWidthChars = DigScop0.ScreenWidthChars;
  OneHalfMixed = VAL(LONGINT,8000H);
  NoGrid = 0;                (* see DigScope.MOD.GridSpacingEnum *)
  TotShift                = 7;  (* for scaling white noise detector. *)
  InvalidChunkNumber = MAX(PassTypes.ChunkNumber);
  LoFiltBaseline = PassTypes.OffsetRawSample * DigScop0.YMULT;
  HiFiltResetValue = MIN(INTEGER);
TYPE
  Xcoord = DigScop0.Xcoord;
  Ycoord = DigScop0.Ycoord;

  MixedFixed =   (* represents cardinal + fraction. Can compute w/longint. *)
    RECORD
      CASE BOOLEAN OF
        TRUE  : long      : LONGINT;
      | FALSE : fraction, whole : CARDINAL;
      END;
    END;


VAR
  (* the following variables are reset when the montage changes. *)
  chunkNum        : CARDINAL; (* data chunk number relative to this page (0+) *)
  multiChunkSize  : CARDINAL; (* # chunks per multi-chunk. *)
  longMultiChunkSize: PassTypes.ChunkNumber;
  multiChunkOffset: CARDINAL; (* indicates when page is not aligned to width *)

  lastBlankCol    : CARDINAL;          (* Used only in ClearChunksAhead. *)

  chunksPerPanel  : CARDINAL; (* Passed in via proc NotifyNewWidths *)
  lastChunkWas    : PassTypes.ChunkNumber;   (* i.e. time now in record. *)
  chunksPerMin    : PassTypes.ChunkNumber;   (* to convert chunks->minutes *)
  chunksPerPageCard : CARDINAL;                (* to convert chunks->pages *)
  chunksPerPageLong : PassTypes.ChunkNumber;   (* to convert chunks->pages *)
  showAllTimeTicks : BOOLEAN;   (* unless horiz scale is wide. *)

  (* To store current montage coordinates between chunks: *)
  lastPoint  : ARRAY ScopMontage.MontChanRange OF
    RECORD
      CASE BOOLEAN OF (**** variant record since a given chan is sparse or dense. *)
      TRUE :
        Xpixel : Xcoord; (* for sparse display *)
        Ypixel : Ycoord;
      | FALSE :
        filteredSample : PassTypes.SAMPLE; (* for dense display *)
      END; (* case *)
    END;
  chunkXPixel      : MixedFixed;  (* for all channels: set at end of each chunk. *)
  prevChunkMissing : BOOLEAN;     (* when true, we have discontinuity. *)

  filterInfo : ARRAY ScopMontage.MontChanRange OF
    RECORD FI: RECORD
      (* chunk-by-chunk filter states: *)
      loFiltY : INTEGER;
      hiFiltY : INTEGER;
      (* page-by-page filter states, used when a page must be redrawn. *)
      loFiltY0 : INTEGER;
      hiFiltY0 : INTEGER;
      chanNum  : PassTypes.ChannelRange;
    END; END; (* record *)

  (* identify the page (chunk) of loFiltY, hiFilt: *)
  unsavedFilterChunk  : PassTypes.ChunkNumber;
  (* identify the montage and the page (chunk) of loFiltY0, hiFilt0: *)
  savedFilterChunk : PassTypes.ChunkNumber;
  savedFilterMontage : DigScop0.MontageInfoPtr;

  (* The following are all set after the vertical limits of the data graph *)
  (* have been determined, in proc SpecifyPanelBorders. *)
  timeTickMin     : Ycoord;
  timeTickMax     : Ycoord;
  VerticalBarYMin : Ycoord;
  VerticalBarYMax : Ycoord;
  horizLabelY    : CARDINAL;

  normalForeground : CHAR;    (* Passed via proc Init *)
  foregroundNow    : CHAR;

  timeLabelStart : CARDINAL;
  subjectSeqNum  : CARDINAL;
  alreadyNormalForeground : BOOLEAN;

  (*
    Decription of artifact alarm detection:
    ---------------------------------------
    An artifact is detected, and an alarm may be raised, whenever
    a signal reaches the upper or lower truncation thresholds of
    display, or when the sum of the rectified inter-sample differences
    in a chunk exceeds a threshold.

    The following vars describe the artifact alarm. It can be turned on
    and off overall or by individual channel. If on, it can be quiet or
    noisy (but not by channel). The alarm has a specified frequency,
    and lasts for a specified number of chunks (though this is restarted
    whenever new artifact is detected). The noise can also be put on
    "Sleep" (i.e. no noise for a specified duration).
    The other relevant parameters are:
          checkAlarmTC : a local var in proc OscDisplayChunk.
          CH.alarmOn   : per/channel equivalent of alarmSet.
          CH.alarmLim  : per/channel white-noise detection threshold.
  *)
  (* These don't change: *)
  alarmFreq  : CARDINAL;     (* frequency of audio alarm. *)
  noiseDuration : CARDINAL;  (* how many chunks of noise on, total? *)
  sleepDuration  : CARDINAL; (* how many chunks of noise off, total? *)

  (* These are toggled externally. *)
  alarmSet : BOOLEAN;        (* check alarm at all. *)
  alarmNoisy : BOOLEAN;      (* audio as well as visual alarm. *)

  (* These keep track of the current status of alarm noise and sleep.
    They cannot both be nonzero.
  *)
  noiseCountdown : CARDINAL; (* how many chunks of noise on, remaining?
                                Noise is on IFF this is nonzero. *)
  sleepCountdown : CARDINAL; (* how many chunks of noise off, remaining? *)


PROCEDURE Init
          ( timeLabStart : CARDINAL;
            horizLabY    : CARDINAL;
            normalFore   : CHAR;
            timTikMin    : CARDINAL;
            timTikMax    : CARDINAL
          );
BEGIN
  timeLabelStart := timeLabStart;
  horizLabelY    := horizLabY;
  normalForeground := normalFore;

  (* These are used to initialize the time location label: *)
  lastChunkWas := 0L;
  chunksPerMin := VAL(PassTypes.ChunkNumber, 60 * DTConfig.COI.NFIFOBufsPerSec);
  chunksPerPageCard :=ScopMontage.SCM.panelWidthSecs *
                      DTConfig.COI.NFIFOBufsPerSec;
  chunksPerPageLong :=VAL(PassTypes.ChunkNumber, chunksPerPageCard);

  VerticalBarYMin := DigScop0.YPanelsMin;
  VerticalBarYMax := DigScop0.YPanelsMax;

  timeTickMin := timTikMin;
  timeTickMax := timTikMax;

  alarmFreq     := ScopMontage.SCM.alarmNoiseFreq;
  noiseDuration := ScopMontage.SCM.alarmNoiseDuration;
  sleepDuration := ScopMontage.SCM.alarmSleepDuration;
  alarmSet := TRUE;
  alarmNoisy := TRUE;
  noiseCountdown := 0;
  sleepCountdown := 0;
  unsavedFilterChunk  := InvalidChunkNumber;
  savedFilterChunk    := InvalidChunkNumber;
END Init;


PROCEDURE TurnNoiseOff;
  (* Turn noise physically off, though it may be restarted right away. *)
BEGIN
  IF noiseCountdown # 0 THEN
    Speaker.StopNoise;
    noiseCountdown := 0;
  END;
END TurnNoiseOff;


PROCEDURE EnsureNoiseIsOn( howLong : CARDINAL);
BEGIN
  IF noiseCountdown = 0 THEN
    Speaker.StartNoise( alarmFreq);
  END;
  IF howLong = 0 THEN HALT END;
  IF noiseCountdown < howLong THEN
    noiseCountdown := howLong;
  END;
END EnsureNoiseIsOn;


PROCEDURE BeginBriefNoise;
  (* Typically used to signal acceptance of a toggle command. *)
BEGIN
  EnsureNoiseIsOn( 1);
  sleepCountdown := 0;
END BeginBriefNoise;


PROCEDURE NotifyAlarmSet( yn : BOOLEAN);
  (* DigScope calls this when alarm is turned on or off. *)
BEGIN
  IF NOT yn THEN
    TurnNoiseOff;
  END;
  sleepCountdown := 0;
  alarmSet := yn;
END NotifyAlarmSet;


PROCEDURE NotifyAlarmNoisy( yn : BOOLEAN);
  (* DigScope calls this when alarm noise is turned on or off. *)
BEGIN
  IF NOT yn THEN
    TurnNoiseOff;
  END;
  sleepCountdown := 0;
  alarmNoisy := yn;
END NotifyAlarmNoisy;


PROCEDURE NotifyAlarmSleep;
  (* DigScope calls this when alarm noise is put on sleep (silent pause).
    Note: when sleep is over, the noise does not necessarily resume; it
    just becomes available when an artifact is next found.
  *)
BEGIN
  TurnNoiseOff;
  sleepCountdown := sleepDuration;
END NotifyAlarmSleep;


PROCEDURE TurnAlarmOn;
  (* Will be called at most once per chunk per channel: at the moment when
    the alarm is first triggered in that chunk.
    Switches the display color over to Alarm Color.
    If not sleeping, resets the noise countdown, and ensures noise is on.
  *)
BEGIN
  IF alarmNoisy AND (sleepCountdown = 0) THEN
    EnsureNoiseIsOn( noiseDuration);
  END;
  SetForeground( PassColor.AlarmChan); (* turned off auto'ly after chunk. *)
END TurnAlarmOn;


PROCEDURE MaybeTurnAlarmOff;
  (* This should be called once per chunk (not per channel).
    The timing of turning the alarm off could be a little wierd when,
    in visual scoring display, a single channel is being redisplayed
    for certain chunks only. But no big deal, I think.
  *)
BEGIN
  IF sleepCountdown # 0 THEN
    DEC( sleepCountdown);
  ELSIF noiseCountdown # 0 THEN         (* i.e. if alarm is ringing. *)
    IF noiseCountdown = 1 THEN
      TurnNoiseOff;
    ELSE
      DEC( noiseCountdown);
    END;
  END;
END MaybeTurnAlarmOff;

PROCEDURE NotifyNewGrossGrid( grossGridSec : CARDINAL);
  (* DigScope calls this when gross gridline interval is set.
     Must be called during initialization.
     Screen should be redrawn after this call.
  *)
BEGIN
    (* number of chunks per large (multi) tick mark: *)
  multiChunkSize := DTConfig.COI.NFIFOBufsPerSec * grossGridSec;
  longMultiChunkSize := VAL(PassTypes.ChunkNumber, multiChunkSize);
END NotifyNewGrossGrid;


PROCEDURE NotifyNewWidth( panelWidth, nChunksPerPanel : CARDINAL);
  (* DigScope calls this when width is set. *)
BEGIN
  showAllTimeTicks := panelWidth <= 60;
  chunksPerPanel   := nChunksPerPanel;
END NotifyNewWidth;


PROCEDURE Alpha( fcut, samFreq : REAL) : REAL;
  (* used in filter initialization. Copied from DTPan1.MOD *)
CONST
  PI = 3.1415926535897932;
BEGIN
  RETURN MathLib0.exp( -2.0 * PI * fcut / samFreq);
END Alpha;




PROCEDURE NotifyNewSubjSeq( subjSeqNum : CARDINAL);
  (* DigScope should call this when the current (active) subject sequence
     number changes. If subjSeqNum is 0, then there is no active ssn.
  *)
BEGIN
  subjectSeqNum := subjSeqNum;
END NotifyNewSubjSeq;


PROCEDURE SetForeground( color : Colors.AColor);
BEGIN
  IF color # foregroundNow THEN
    VGAGraphics.SetForeground( color);
    foregroundNow := color;
  END;
END SetForeground;


PROCEDURE SetForeground0;
BEGIN
  SetForeground( normalForeground);
END SetForeground0;



PROCEDURE ClearRectangleAllPanels( startCol, stopCol : CARDINAL);
  (* Local proc. *)
  (* For specified columns, clear all channels data area but not label rows *)
BEGIN
  VGAGraphics.ClearRectangle( startCol, stopCol,
                              timeTickMin, DigScop0.YPanelsMax );
END ClearRectangleAllPanels;



PROCEDURE NextChunkNumber( nextChunkNum : PassTypes.ChunkNumber);
  (* Usually called before starting or restarting a screenful of info. *)
  (* Identifies the starting point of that screen, for use in labelling. *)
  (* If the screen was strictly in sequence, should not be necessary. *)
BEGIN
  lastChunkWas := nextChunkNum - 1L;
END NextChunkNumber;


PROCEDURE DrawStartingTimeLabel;
  (* Local proc. Label format is 220'20" or 1234'0" etc. *)
  (* followed by (pg1234.56), which is the page number, starting at 1, based *)
  (* on the initial screen (panel) width specified by user, *)
  (* or (tc1234.56) if time codes are defined. *)
  VAR
    seconds, minutes, wholeUnits, remainder : CARDINAL;
    bigSecs : LONGINT;
    minStr, secStr : ARRAY [0..5] OF CHAR;
    label : ARRAY [0..TimeLabelSize] OF CHAR;

  PROCEDURE Append( str : ARRAY OF CHAR);
  BEGIN
    StrEdit.Append( label, str);
  END Append;


  PROCEDURE AppendValueToLabel( str: ARRAY OF CHAR; denominator : CARDINAL);
    (* outputs str and wholeUnits and converts remainder to decimal. *)
    VAR
      huns   : CARDINAL;
      numStr : ARRAY [0..5] OF CHAR;
  BEGIN
    Append( str);
    (* compute remainder as a percent of time unit (TCInt or page size). *)
    huns := Numbers2.MulDiv( remainder, 100, denominator);
    StrConv.CardinalToStr( wholeUnits, 1, numStr); (* will expand if needed *)
    Append( numStr);
    IF huns # 0 THEN
      numStr[0] := ".";
      numStr[1] := CHR( ORD("0") + huns DIV 10);
      numStr[2] := CHR( ORD("0") + huns MOD 10);
      numStr[3] := 0C;
      Append( numStr);
    END;
  END AppendValueToLabel;


  PROCEDURE AppendIntegerToLabel( num : CARDINAL );
    VAR
      numStr : ARRAY [0..2] OF CHAR;
  BEGIN
    StrEdit2.CardinalToZeroStr( num, 2, numStr);
    Append(numStr);
  END AppendIntegerToLabel;


BEGIN (* procedure DrawStartingTimeLabel *)
  IF lastChunkWas < 0L THEN
    label := "";
  ELSE
    minutes := VAL(CARDINAL, lastChunkWas DIV chunksPerMin);
    seconds := VAL(CARDINAL, lastChunkWas MOD chunksPerMin) DIV
              DTConfig.COI.NFIFOBufsPerSec;
    StrConv.CardinalToStr( minutes, 3, minStr);  (* will expand if needed *)
    StrConv.CardinalToStr( seconds, 1, secStr);  (* will expand if needed *)
    StrEdit2.Concat4( minStr, "'", secStr, '" ', label);
    IF seconds >= 10 THEN
      Append( "(");
    ELSE
      (* leave an extra space if seconds only occupied one character. *)
      Append( " (");
    END;

    (* We always show time code if they are being generated (decoding is
      hard, not yet implemented. If they are not being generated, or if
      we are not digitizing, we (instead or also) show epoch number.
      So one or both of these will be displayed after the minutes & seconds.
    *)

    bigSecs    := VAL(LONGINT, minutes) * 60L + VAL(LONGINT, seconds);
    IF DTimeCode.TCI.Generating THEN (**** Decoding tricky; not implemented. *)
      (* Set wholeUnits to the time code number. *)
      IF DTConfig.COI.StartAnalSecs # 0L THEN
        (* 9/97: adjust for non-zero reanalysis start time.
         cf user manual, re DIGGROUP.DBF: "you should adjust field Time Code
         at Digitization Start (above) to tell PASS the time code corresponding
         to this analysis starting time. (Yes, PASS PLUS should be able to
         figure this out for you, but for now, it cannot.)"
        *)
        IF DTConfig.COI.StartAnalSecs < bigSecs THEN
          bigSecs := bigSecs - DTConfig.COI.StartAnalSecs;
        ELSE
          bigSecs := 0L;
        END;
      END;
      wholeUnits := DTimeQuery.TimeCodeAtSec( bigSecs);
      IF 60 MOD DTimeCode.TCI.Interval = 0 THEN
        (* This is the usual configuration, don't need any long divide: *)
        remainder := seconds MOD DTimeCode.TCI.Interval;
      ELSE
        (* just in case they picked an odd time code interval, slug it out: *)
        remainder  := VAL(CARDINAL, bigSecs MOD
                                    VAL(LONGINT, DTimeCode.TCI.Interval));
      END; (* if *)
      AppendValueToLabel( "tc", DTimeCode.TCI.Interval);
    ELSE (* NOT DTimeCode.TCI.Generating  *)
      (* display clock time instead of TC, format HH:MM:SS . *)
      bigSecs := bigSecs + DTConfig.COI.ClockTimeSecs;
      seconds := VAL(CARDINAL, bigSecs MOD 3600L);
      AppendIntegerToLabel(Numbers2.LongDivCard( bigSecs, 3600) MOD 24);
      Append(":");
      AppendIntegerToLabel(seconds DIV 60);
      Append(":");
      AppendIntegerToLabel(seconds MOD 60);
    END;
    IF NOT DTimeCode.TCI.Generating OR
      (DTConfig.COI.AnalysisMode # DTConfig.Digitization)
    THEN
      Append( ", ");
      (* Set wholeUnits to the page number (using original page size). *)
      (*$R-*) (**** avoid overflow for 1-second pages after 18.2 hrs, etc: *)
      wholeUnits := VAL(CARDINAL, lastChunkWas DIV chunksPerPageLong) + 1;
      remainder  := VAL(CARDINAL, lastChunkWas MOD chunksPerPageLong);
      (*$R=*)
      AppendValueToLabel( "pg", chunksPerPageCard);
    END;
    Append( ")");
  END; (* if lastChunkWas *)
  VGAGraphics.ClearRectangle(
                    timeLabelStart, timeLabelStart + (TimeLabelSize-1),
                    horizLabelY-(CharHeight-1), horizLabelY);
  VGAGraphics.TextHoriz( timeLabelStart * CharWidth, horizLabelY, label);
END DrawStartingTimeLabel;


PROCEDURE InitBeforeFirstDataChunk;
  (* Sets (or resets) screen variables when the graph starts (restarts) *)
  (* To be called before beginning to display data in one or all channels. *)
  (* This is called when the data for all or one channel is completely *)
  (* erased, not when the new data will be replacing the old. *)
BEGIN
  chunkNum := 0;
END InitBeforeFirstDataChunk;


PROCEDURE ClearAllPanelData( curMontInfoPtr : DigScop0.MontageInfoPtr);
  (* Clear the data in all panels but not any axes or labels. *)
  VAR
    firstCol : CARDINAL;
BEGIN
  firstCol := curMontInfoPtr^.MI.xGraphStart DIV CharWidth;
  ClearRectangleAllPanels( firstCol, ScreenWidthChars-1);
  (* Also clear the (possible) little corner of triangular tick
    mark which extends into the column containing the y-axes.
  *)
  DEC(firstCol);
  VGAGraphics.ClearRectangle( firstCol, firstCol, timeTickMin, timeTickMax);
END ClearAllPanelData;


PROCEDURE ClearChunksAhead
          (     curMontInfoPtr : DigScop0.MontageInfoPtr;  (* in *)
            VAR xPixBaseStart, xPixBaseStop : CARDINAL     (* out *)
          );
  (* Clears out a section of the screen ahead of new data in order to
    separate the old from the new.
    Is designed to be called just before OscDisplayChunk (for all chans).
    Proc uses global vars:
     - lastBlankCol, which tells what is blank.
     - chunkXPixel, to determine where to draw grid.
   *)
  VAR
    curCol        : CARDINAL;      (* current column for sliding section *)
    firstToClear  : CARDINAL;      (* first column to clear *)
    lastToClear   : CARDINAL;      (* last column to clear *)
    pixPerChunk   : MixedFixed;

BEGIN
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    IF chunkNum = 0 THEN
      chunkXPixel.whole := MI.xGraphStart; (* set in Display, but needed now *)
    END;
    curCol := chunkXPixel.whole DIV CharWidth;

    IF chunkNum = 0 THEN
      firstToClear := curCol;
    ELSE
      firstToClear := lastBlankCol + 1;
    END;

    IF firstToClear <= MI.lastCol THEN
      lastToClear := curCol + MI.chunkWidthInBytes + MI.blankWidthInBytes;
      IF lastToClear > MI.lastCol THEN
        lastToClear := MI.lastCol;
      END;
      ClearRectangleAllPanels( firstToClear, lastToClear);
      lastBlankCol := lastToClear;
    END;

    (* Compute x-limits of grid (to return to caller); these are only
      for the chunk that will be plotted next, because if the scale changes,
      the grid must change with it.
    *)
    xPixBaseStart := chunkXPixel.whole;
    pixPerChunk.long := MI.pixPerChunkMULT;
    xPixBaseStop := xPixBaseStart + pixPerChunk.whole;
  END; (* with curMontInfoPtr^ *)
END ClearChunksAhead;


PROCEDURE OscDisplayChunk
          ( bufPtr           : SYSTEM.ADDRESS;
            curMontInfoPtr   : DigScop0.MontageInfoPtr;
            curMontChansPtr  : MontChanArrPtr;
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
  TYPE
    (* for accessing and converting the raw data in bufPtr *)
    PAD = POINTER TO ARRAY [0..32000] OF PassTypes.SAMPLE;
  VAR
    montChan       : ScopMontage.MontChanRange;      (* index over all channels *)
    ptrDataLoc : PAD;         (* points to data passed in *)

    (* the following are temporary variables to speed point-plot loop *)
    lastSampIndex : CARDINAL;
    baselineYPix  : INTEGER;
    xPixelsPerPointTC : MixedFixed;  (* TC = This Channel *)
    startXPixel       : MixedFixed;
    timeForGridLine   : BOOLEAN;
    multiChunkTime       : BOOLEAN;
    yScaleFactorTC : INTEGER;
    yClipMinTC, yClipMaxTC, yFirstPoint : Ycoord;
    localFilterInfo :
      RECORD LFI : RECORD
        loFiltMul   : INTEGER;  (* filter constants *)
        hiFiltMul : CARDINAL;
        hiFiltMul2: CARDINAL; (* saves actual value when Mul is diff for 1st point. *)
        loFiltY   : INTEGER;
        hiFiltY   : INTEGER;
      END; END;
    samePolarity : BOOLEAN; (* if true, then pixels & samples have same
                               polarity, i.e. positive voltage is down. *)
    thisChunkMissing : BOOLEAN;

    (* the following store alarm status *)
    checkAlarmTC : BOOLEAN;  (* continue checking this chan*chunk? *)
    allChans     : BOOLEAN;


  PROCEDURE DrawTimeTick( multiChunkTime : BOOLEAN);
    (* draw a tick mark every second at the very top of the screen. *)
    (**** Actually these only need be redrawn after full screen clear: *)
    (* multi-chunk time refers to periodic stronger tick marks. *)
    VAR
      i : INTEGER;
      xPixNow : Xcoord;

    PROCEDURE LittleVert( xDif : INTEGER);
      (* draw little vertical line which gets shorter further from tick center *)
      (* i.e. part of a little centered triangle if multiChunkTime. *)
    BEGIN
      VGAGraphics.VertLine( INTEGER(xPixNow) + xDif,
                             timeTickMin, INTEGER(timeTickMax) - ABS(xDif));
    END LittleVert;

  BEGIN (* procedure DrawTimeTick *)
    xPixNow := chunkXPixel.whole;
    IF multiChunkTime THEN
      SetForeground( PassColor.MultiChunkTimeTick);
      FOR i := -2 TO 2 DO
        LittleVert( i);
      END;
    ELSIF showAllTimeTicks THEN
      (* we would have skipped primary ticks that were too close together. *)
      SetForeground0;
      LittleVert( 0);
    END; (* if multiChunkTime *)
  END DrawTimeTick;


  PROCEDURE PossibleTimeTick;
  BEGIN
    timeForGridLine := chunkNum MOD DTConfig.COI.NFIFOBufsPerSec = 0;
    IF timeForGridLine THEN
      multiChunkTime := chunkNum MOD multiChunkSize = multiChunkOffset;
      IF allChans THEN
        DrawTimeTick( multiChunkTime);
      END;
    END;
  END PossibleTimeTick;


  PROCEDURE PossibleGridLine( CHP : DigScop0.ChanRecPtr);
  BEGIN
    WITH CHP^ DO                                 (* shorthand CH *)
      IF timeForGridLine AND (CH.gridSpacing # NoGrid) AND
        (showAllTimeTicks OR multiChunkTime)
      THEN
        (* draw this channel's vertical grid line. What color? *)
        IF multiChunkTime AND showAllTimeTicks THEN
          SetForeground( PassColor.GridContrast( CHR(CH.gridColor)));
        ELSE
          (* when ticks are close together, use normal color. *)
          SetForeground( CHR(CH.gridColor));
        END;
        VGAGraphics.VertLine(chunkXPixel.whole, CH.yPanelStart,CH.yPanelBottom);
      END;
    END; (* with *)
  END PossibleGridLine;


  PROCEDURE ProcessFilterChanged;
    CONST
      ROOT3 = 1.7320508075689;
      SignedMultiplier = 32768.0; (* 2^15 *)
    VAR
      thisSamFreq : REAL;
  BEGIN
    thisSamFreq := FLOAT(
      DTChannels.CHI.ChannelInfo[ curMontChansPtr^[montChan].MC.channelNumber]
                    .OCH.sampleFreq);
    WITH curMontInfoPtr^.MI.chanSpecs[ montChan ]^ DO      (* starts with CH *)
    (*  See Filter-params.MCD mathcad worksheet.  *)
      IF CH.loFilter1000 = 0 THEN
        CH.loFiltMul := 0;
      ELSE
        (* Calculate multiplier for lo frequency calculation.
        This will be very close to 10 * samcut / samfreq, as long as
        samcut / samfreq  < 1/20.
        The likely range of samCut / samFreq is from 1/40 to 1/10K, so the
        likely range of this multiplier (times 32K * 4) is from 32K downto 142.
        (We are constraining the ratio to be less than 2.5%).
        *)
        CH.loFiltMul := TRUNC( 0.5 +
          (SignedMultiplier * ScopMontage.LoFilterAdditionalMult) *
          (1.0 - Alpha( FLOAT(CH.loFilter1000) * (ROOT3/1000.0) , thisSamFreq)));
      END;
      IF CH.hiFilter10 = 0 THEN
        CH.hiFiltMul := 0;
      ELSE
        (* Fractional multiplier could range from .15 (if cutoff = Nyquist)
          to .99 (if filter = Nyquist / 100).
        As it approaches 1, our positive signed multiplier approaches 32K.
        Even if it reaches 32K, the filter calculation won't overflow (just
         gives constant result).
          *)
        CH.hiFiltMul := TRUNC( 0.5 + SignedMultiplier *
          Alpha( FLOAT(CH.hiFilter10) / (ROOT3*10.0), thisSamFreq));
      END; (* if *)
    END; (* with *)
  END ProcessFilterChanged;


  PROCEDURE ProcessFilterStateForPage();
    (* save / restore filter state.
     Called for every channel of the first chunk of each page.
     There are 4 different return paths: continuous, redraw, new montage, & default.
    *)
      VAR
        thisChan : PassTypes.ChannelRange;
        tryMontChan : ScopMontage.MontChanRange;
  BEGIN (* procedure ProcessFilterStateForPage *)
    IF lastChunkWas = unsavedFilterChunk THEN
      (* Continuity: move to next page. Assume that montage is the same,
       because we cannot simultaneously change pages and montages. *)
      IF montChan = firstChan THEN (* no need to repeat for each channel *)
        savedFilterMontage := curMontInfoPtr;
        savedFilterChunk := lastChunkWas;
      END; (* if *)
      WITH filterInfo[montChan] DO
        FI.loFiltY0 := FI.loFiltY;
        FI.hiFiltY0 := FI.hiFiltY;
        FI.chanNum := curMontChansPtr^[montChan].MC.channelNumber;
      END;
      RETURN; (* saved current filter state and continued *)
    END;
    IF lastChunkWas = savedFilterChunk THEN
      (* repeat same time - either redraw page or switch montage.  *)
      IF savedFilterMontage = curMontInfoPtr THEN
        (* Redraw same page, using saved filter state. *)
        WITH filterInfo[montChan] DO
          FI.loFiltY := FI.loFiltY0;
          FI.hiFiltY := FI.hiFiltY0;
        END; (* with *)
        RETURN;
      ELSE
        (* we've switched montages; see if we can use the filter state from the
           same channel in the saved montage, even if the filter setting is different. *)
        thisChan := curMontChansPtr^[montChan].MC.channelNumber;
        FOR tryMontChan := ScopMontage.MinMontChan TO
                           savedFilterMontage^.MI.montagePtr^.OM.nChans
        DO
          WITH filterInfo[tryMontChan] DO
            IF FI.chanNum = thisChan THEN
              (* found a matching channel; use its filter state. *)
              filterInfo[montChan].FI.loFiltY := FI.loFiltY0;
              filterInfo[montChan].FI.hiFiltY := FI.hiFiltY0;
              RETURN;
            END;
          END; (* with *)
        END; (* for *)
      END; (* if savedFilterMontage else *)
    END; (* if lastChunkWas *)

    (* neither continuation, nor redraw, nor successful montage switch,
       so set default filter state. *)
    WITH filterInfo[montChan] DO
      FI.loFiltY := LoFiltBaseline;
      FI.hiFiltY := HiFiltResetValue;
    END; (* with *)
  END ProcessFilterStateForPage;


  (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)

  (* In reading the following 2 procs, recall that the product of two signed
    16-bit words has only 31 bits (with a double sign bit), so we can use one
    more bit of the low word of the product than we would otherwise.
    **** Note it might be marginally more efficient to use 32-bit register:
    Could do it all in EAX but might have to sign extend EAH and EBH first.)
   *)

  PROCEDURE IMULLoFilt( n1, n2 : INTEGER) : INTEGER;
    (*  The theoretical multiplier is less than 1/4. So the actual multiplier,
     which was scaled by 32K and  LoFiltAdditionalMult = 4, is less than
     1/4 * 32K * 4 = 32K, so is a positive signed integer.

     Here, multiply it times a sample delta value which is also a signed integer,
     then divide the product by 32K * 8 = 2^18, by shifting right by 17
     (actually quicker to shift 1 and move register),
     yielding (within rounding) the desired value.
    *)
  BEGIN
    CODE(8BH, 46H, 6);    (*  MOV   AX,[BP+0006] *)
    CODE(0f7H, 6eh, 4);   (*  IMUL  [BP+0004] *)
    CODE(8BH, 0C2H);      (*  MOV  AX, DX *)
    CODE(40H);            (*  INC AX - round before losing low bit*)
    CODE(0d1H, 0f8H);     (*  SAR AX, 1 - scale down *)
    CODE(0c9h);           (*  LEAVE ; 186/286*)
    CODE(0c2h,4,0);       (*  RET   0004*)
  END IMULLoFilt;

  PROCEDURE IMULHiFilt( n1, n2 : INTEGER) : INTEGER;
    (*  Same as above, except the theoretical range is up to 1, so
     there is no additional factor of 4, so we only shift right by 15.
    *)
  BEGIN
    CODE(8BH, 46H, 6);    (*  MOV   AX,[BP+0006] *)
    CODE(0f7H, 6eh, 4);   (*  IMUL  [BP+0004] *)
    CODE(5,0,40H);        (*  ADD AX, 4000H  - rounding*)
    CODE(83H,0d2H,0);     (*  ADC DX, 0 - carry from rounding *)
    CODE(0FH, 0ACH, 0D0H, 0FH); (* SHRD AX,DX,15 - result to AX - 80386 *)
    CODE(0c9h);           (*  LEAVE ; 186/286*)
    CODE(0c2h,4,0);       (*  RET   0004*)
  END IMULHiFilt;



  PROCEDURE GetSample( index : CARDINAL) : INTEGER;
    (* Gets next sample; filters if necessary. Copied with minor modifications
      (because less precision required) from DTPAN.Filter.
      Returns result that is YMULT * signed (maybe filtered) sample value.
      This value is normally +/-16K, but may go outside of this briefly if low
      filter is on and there's a huge transition.

     Timing: I estimate filtering will add 50 cycles / point on a Pentium.
     Will this screw up digitization on a slow machine (say 100 MHz, 3/2000)
     10^-8 sec/cycle * 50 cycles/samp * 200 samp/datasec
      * 20 datasec /page / group * 16 chan/group
     = 0.03 sec/page, should be ok.

     This was for 200 Hz * 20 datasec / 100 MHz
     For 500 Hz * 30 datasec / 400 MHz, about the same.

     **** Consider doing decimation / averaging before some filtering
     *)
    VAR
      x : INTEGER;
  BEGIN (* procedure GetSample *)
    x := ptrDataLoc^[ index] * DigScop0.YMULT;

    WITH localFilterInfo DO      (* starts with LFI *)
      IF LFI.loFiltMul # 0 THEN
        INC( LFI.loFiltY, IMULLoFilt(x - LFI.loFiltY, LFI.loFiltMul));
      END;
      DEC( x, LFI.loFiltY); (* even if no low filter, this will adjust baseline
                             to make the result signed. *)

      IF LFI.hiFiltMul = 0 THEN
        LFI.hiFiltY := x; (* no hi filter *)
      ELSE
        DEC(LFI.hiFiltY, x);
        LFI.hiFiltY := x + IMULHiFilt( LFI.hiFiltY, LFI.hiFiltMul);
      END;
      RETURN LFI.hiFiltY;
    END; (* with *)
  END GetSample;


  PROCEDURE ConvertSample( sample : PassTypes.SAMPLE) : Ycoord;
    (* Convert sample value into Y pixels; note that out of channel panel
      can optionally be allowed (within screen limits).

     Sample value has already been filtered, which leaves it
     zero-centered and multiplied by YMULT (i.e. normally fills half of
     int range, with possible transients outside that.)
     *)
    VAR
      yScaled : INTEGER;        (* y value scaled; pre-pixel conv. *)
  BEGIN
    yScaled := sample DIV yScaleFactorTC; (* positive up *)
    IF samePolarity THEN
      yScaled := -yScaled;     (* change polarity to positive down (default). *)
    END;

    (* Normal range of yScaled is +/- 16K, so range of baselineYPix must be within
     +/- 16K minus a hair.  See variable MaxBaseAdjust.

     3/2000: yScaled can now go outside 16K because of low filter.
     In theory (w/o hi filter) could go as far as 32K, though that's unlikely.
     **** In this rare case, the sample will be clipped at the wrong extreme.
     *** But in this case the gain is already so huge that it really doesn't matter,
     *** because we wouldn't see more than 2% of the signal range anyway.
     *)
    yScaled := baselineYPix - yScaled;
    (* range checking on y-coordinate *)
    IF yScaled < INTEGER(yClipMinTC) THEN
      IF checkAlarmTC THEN
        checkAlarmTC := FALSE;   (* so won't be checked again this chunk. *)
        TurnAlarmOn;
      END;
      RETURN yClipMinTC;
    ELSIF yScaled > INTEGER(yClipMaxTC) THEN
      IF checkAlarmTC THEN
        checkAlarmTC := FALSE;   (* so won't be checked again this chunk. *)
        TurnAlarmOn;
      END;
      RETURN yClipMaxTC;
    END; (* if yScaled *)
    RETURN yScaled;
  END ConvertSample;


  PROCEDURE DisplaySparse;
    (* When the points are spread out, i.e. not every x-pixel-coordinate *)
    (* is used, then we just connect the dots. *)
    VAR
      bufIndex : CARDINAL;
      yPix     : Ycoord;
      localXPix : MixedFixed;
  BEGIN
    localXPix := startXPixel;
    IF prevChunkMissing THEN
      VGAGraphics.StartNewCurve;
    ELSE
      (* First line will start with the last point plotted. *)
      WITH lastPoint[montChan] DO
        VGAGraphics.SetPoint( Xpixel, Ypixel );
      END;
    END;
    FOR bufIndex := 0 TO lastSampIndex DO
      yPix := ConvertSample( GetSample(bufIndex));
      IF bufIndex = 0 THEN
        yFirstPoint := yPix;
        (* normal filtering now, after possible avoidance on first point:*)
        localFilterInfo.LFI.hiFiltMul := localFilterInfo.LFI.hiFiltMul2;
      ELSE
        localXPix.long := localXPix.long + xPixelsPerPointTC.long;
      END;
      VGAGraphics.DrawLineTo( localXPix.whole, yPix);
    END; (* for bufIndex *)
    WITH lastPoint[montChan] DO
      Ypixel := yPix;          (* for connecting, next time. *)
      Xpixel := localXPix.whole;
    END;
  END DisplaySparse;


  PROCEDURE DisplayDense;
    (* Expects sampMin to be set to previous sample value.
       When the points are tightly packed, i.e. every x-pixel coordinate
       is used, then we can plot each x pixel as a vertical line
       We take this approach only when there are at least two samples
       per x coordinate, permitting us to be a little sloppy.

       Attempt 1:
       Theoretically, when x pixel coord changes, we should put half of
       the connecting pixels at localXPix, and half at the new one. But
       the difference in most cases is miniscule, so, at least for now, we
       will draw the entire connection at the second of the two x coords.

       Attempt 2:
       The above did not work very well: it tended to show blotches, because
       of having many y-values marked on several adjacent pixels.
       So we remove that problem, which improves the appearance of sine waves,
       but makes no difference for real EEG! (Also the same as sparse display
       of this data.) So it appears that the blotches are built into the
       resolution. Need to do some filtering: write DisplayFiltered.

       Attempt 3 (7 years later, March 13, 2000):
       Keeping same display algorithm, but input sample may be filtered.
       Also stripping out almost all assembler for clarity.
    *)
    VAR
      sample, oldSamp, sampMin, sampMax : PassTypes.SAMPLE;
      localXPix : MixedFixed;
      LSBPerPix : PassTypes.SAMPLE;(* approx samp increment to make +1 ypixel *)
      localXPixelsPerPointFraction : CARDINAL;
      bufIndex : CARDINAL;

    PROCEDURE DrawVertical;
      (* convert sampMin, sampMax to pixels and draw a vertical line
        between them at x pixel coordinate = localXPix.
        The current sample does not affect this line's coordinates.
        Also initializes sampMin and sampMax for next pixel column,
        such that the next vertical bar will touch this one.
       Assumes: sampMin, sampMax, sample, samePolarity, LSBPerPix, localXPix.
      *)
      VAR
        locSamp, locMin, locMax : PassTypes.SAMPLE;
        convSamp, convMin, convMax : Ycoord;
    BEGIN
      (* coordinates of this vertical line:*)
      locMin  := sampMin;
      convMin  := ConvertSample(locMin);
      locMax  := sampMax;
      convMax  := ConvertSample(locMax);
      (* initialize coordinates for next x-coordinate *)
      locSamp := sample;
      sampMin   := locSamp;
      sampMax   := locSamp;
      convSamp := ConvertSample(locSamp);
      IF samePolarity THEN
        (* No oflo here when +/- LSBPerPix because it only sums to a var
           which, by the comparison logic, is well within range.  *)
        IF convSamp > convMax THEN
          sampMin := locMax + LSBPerPix;
        ELSIF convSamp < convMin THEN
          sampMax := locMin - LSBPerPix;
        END;
        INC(localXPix.whole);
        VGAGraphics.VertLine( localXPix.whole, convMin, convMax);
      ELSE
        (* likewise, no oflo here (because the parity of the pixel vars is
           opposite that of the sample vars) *)
        IF convSamp < convMax THEN
          sampMin := locMax + LSBPerPix;
        ELSIF convSamp > convMin THEN
          sampMax := locMin - LSBPerPix;
        END;
        INC(localXPix.whole);
        VGAGraphics.VertLine( localXPix.whole, convMax, convMin);
      END; (* if samePolarity *)
    END DrawVertical;

    (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O-*)
    PROCEDURE IncrementCarry( VAR n1 : CARDINAL; ninc : CARDINAL ) : BOOLEAN;
      (* returns true iff INC(n1,ninc) overflows *)
    BEGIN
      INC(n1, ninc);
      CODE(72H,6); (* JC (skip next line) *)
      RETURN FALSE;
      RETURN TRUE;
    END IncrementCarry;
    (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)

  BEGIN (* procedure DisplayDense *)
    LSBPerPix := yScaleFactorTC;
    sample  := GetSample( 0);
    (* normal filtering now, after possible avoidance on first point:*)
    localFilterInfo.LFI.hiFiltMul := localFilterInfo.LFI.hiFiltMul2;
    yFirstPoint := ConvertSample(sample); (* any point on vert line will do. *)
    IF prevChunkMissing THEN
      sampMin := sample;
      sampMax := sample;
    ELSE
      (* ensure connection to last sample of previous chunk: *)
      oldSamp := lastPoint[montChan].filteredSample;
      IF oldSamp < sample THEN
        sampMin := oldSamp;
        sampMax := sample;
      ELSE
        sampMin := sample;
        sampMax := oldSamp;
      END;
    END; (* if *)

    localXPixelsPerPointFraction := xPixelsPerPointTC.fraction;
    localXPix := startXPixel;
    DEC(localXPix.whole);

    FOR bufIndex := 1 TO lastSampIndex DO
      sample  := GetSample( bufIndex);
      IF IncrementCarry( localXPix.fraction, localXPixelsPerPointFraction) THEN
        DrawVertical;  (* New x coord. Draw line at localXPix. *)
      ELSE
        IF sample < sampMin THEN
          sampMin := sample;
        ELSIF sample > sampMax THEN
          sampMax := sample;
        END;
      END;
    END; (* for *)
    DrawVertical;
    lastPoint[montChan].filteredSample := sample;
  END DisplayDense;

  (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)


BEGIN (* procedure OscDisplayChunk *)
  foregroundNow := normalForeground;
  (* Go through each channel.  No floating point here, for speed. *)
  WITH curMontInfoPtr^ DO                     (* shorthand MI *)
    allChans := lastChan - firstChan + 1 = MI.montagePtr^.OM.nChans;
    IF chunkNum = 0 THEN
      (* This is the first point for the panel *)
      chunkXPixel.whole := MI.xGraphStart;
      chunkXPixel.fraction := VAL(CARDINAL,OneHalfMixed); (* for rounding *)
      multiChunkOffset := VAL(CARDINAL, lastChunkWas MOD longMultiChunkSize);
      IF multiChunkOffset # 0 THEN
        multiChunkOffset := multiChunkSize - multiChunkOffset;
      END;
      IF allChans THEN
        DrawStartingTimeLabel;
      END;
      (* Time ticks and grid lines at left edge of display: *)
      PossibleTimeTick;
      FOR montChan := firstChan TO lastChan DO
        PossibleGridLine( MI.chanSpecs[montChan]);
      END;
      prevChunkMissing := TRUE;        (* so don't try for continuity. *)
    END; (* if *)

    (* The following helps to minimize rounding errors, and keep all
        channels tightly synchronized. It is used to start the next chunk,
        and elsewhere for tick marks, vertical bar, coordinates to clear.
        We save the start x pixel for this chunk, and advance chunkXPixel
        to point to the end, so we can draw the grid if needed.
     *)
    startXPixel := chunkXPixel;
    chunkXPixel.long := chunkXPixel.long + MI.pixPerChunkMULT;

    INC( chunkNum );
    PossibleTimeTick;  (* uses just-incremented chunkNum *)

    thisChunkMissing := bufPtr = NIL;
    FOR montChan := firstChan TO lastChan DO
      WITH MI.chanSpecs[ montChan ]^ DO      (* starts with CH *)
			WITH curMontChansPtr^[montChan] DO     (* shorthand MC *)
        samePolarity := NOT (ScopMontage.mcsInvertPolarity IN MC.montChanSpecFlags);
        PossibleGridLine( MI.chanSpecs[montChan]);
        IF DigScop0.mcfFilterChanged IN CH.montChanFlags THEN
          ProcessFilterChanged;
          EXCL( CH.montChanFlags, DigScop0.mcfFilterChanged);
        END;
        IF chunkNum = 1 THEN  (* chunkNum has already been incremented. *)
          ProcessFilterStateForPage;
        END;
        IF thisChunkMissing THEN
          localFilterInfo.LFI.loFiltY := LoFiltBaseline;
          localFilterInfo.LFI.hiFiltY := HiFiltResetValue;
        ELSE
          (* next assignments are for efficiency *)
          yScaleFactorTC    := CH.yScaleFactor;
          xPixelsPerPointTC.long := CH.xPixelsPerPointMULT;
          baselineYPix      := VAL(INTEGER,CH.yBaseLine) +
															 CH.yBaseAdjust0 +  CH.yBaseAdjust;

          (* set channel pixel bounds *)
          IF DigScop0.mcfTruncation IN CH.montChanFlags THEN
            yClipMinTC:= CH.yPanelStart;
            yClipMaxTC:= CH.yPanelBottom;
          ELSE
            yClipMinTC:= DigScop0.YPanelsMin;
            yClipMaxTC:= DigScop0.YPanelsMax;
          END;

          WITH DTChannels.CHI.ChannelInfo[ MC.channelNumber] DO                                             (* shorthand OCH. *)
            ptrDataLoc := PAD( bufPtr+OCH.splitBufOffset );
            lastSampIndex:= OCH.nSamplesPerBuf - 1;
          END;

          (* Display points, & save last point for connecting to next chunk.
            We consider the display dense if pixels/point < 1/2, and
            more than one sample per chunk.
          *)
          IF NOT DigScop0.GrayData OR
            (subjectSeqNum = 0) OR (subjectSeqNum = CH.subjSeqNum)
          THEN
            SetForeground0;
          ELSE
            SetForeground( PassColor.InactiveChan);
          END;

          checkAlarmTC := alarmSet AND (DigScop0.mcfAlarmEnabled IN CH.montChanFlags);
          IF checkAlarmTC AND (lastSampIndex > 1) THEN
            IF TotDifs( ptrDataLoc, lastSampIndex+1) > CH.alarmLim THEN
              checkAlarmTC := FALSE;(* so won't be checked again this chunk *)
              TurnAlarmOn;
            END;
          END;

          WITH localFilterInfo DO (* shortcut LFI *)
            WITH filterInfo[montChan] DO  (* shortcut FI *)
              (* restore filter state from prev chunk *)
              LFI.loFiltY := FI.loFiltY;
              LFI.hiFiltY := FI.hiFiltY;
            END;
            IF DigScop0.mcfLoFilter IN CH.montChanFlags THEN
              LFI.loFiltMul   := CH.loFiltMul;
            ELSE
              LFI.loFiltMul   := 0; (* signals that lo filt is off *)
              LFI.loFiltY := LoFiltBaseline;
            END;
            LFI.hiFiltMul  := 0; (* hi filt is off for first sample *)
            LFI.hiFiltMul2 := 0; (* hi filt continues off unless this is changed.  *)
            IF DigScop0.mcfHiFilter IN CH.montChanFlags THEN
              LFI.hiFiltMul2 := CH.hiFiltMul; (* filter on for samples 2+. *)
              IF LFI.hiFiltY # HiFiltResetValue THEN
                LFI.hiFiltMul := LFI.hiFiltMul2; (* filter on for sample 1 too *)
              END;
            END;
          END; (* with *)

          IF (xPixelsPerPointTC.long < OneHalfMixed) AND (lastSampIndex > 0)
          THEN
            DisplayDense;
          ELSE
            DisplaySparse;
          END; (* IF pixelsperpoint *)
          WITH filterInfo[montChan] DO (* save filter state for next chunk *)
            FI.loFiltY := localFilterInfo.LFI.loFiltY;
            FI.hiFiltY := localFilterInfo.LFI.hiFiltY;
          END;
          (* chunkNum has already been incremented, so this is correct: *)
          IF (chunkNum = 1) AND NOT (DigScop0.mcfTruncation IN CH.montChanFlags)
              AND ( (yFirstPoint < CH.yPanelStart) OR
                    (yFirstPoint > CH.yPanelBottom))
          THEN
            outOfBounds := TRUE;
          END;
        END; (* if not thischunkmissing *)
			END; (* with *)
      END; (* with MI.chanSpecs *)
    END; (* for montChan *)

    prevChunkMissing := thisChunkMissing;
    INC( lastChunkWas);
    IF chunkNum >= chunksPerPanel THEN
      chunkNum := 0; (* Graph is full.  Next chunk starts at left margin *)
      unsavedFilterChunk := lastChunkWas; (* filter start state for new page. *)
    ELSE
      (* because the filter state is now mid-page, if this is a redraw of all
        channels, invalidate the filter state as a possible new-page setting.

        If it's a one-channel (out of many) redraw, leave it alone, so that
        the other channels' existing save won't be disturbed. The only problem
        with this is that if this channel's redraw is interrupted, and then
        we go to the next page, then this channel's mid-stream filter state
        will be saved, incorrectly. But this is not critical.
       *)
      IF (chunkNum=1) AND allChans THEN
        unsavedFilterChunk := InvalidChunkNumber;
      END;
    END;
  END; (* with curMontInfoPtr^ *)
  MaybeTurnAlarmOff;
  SetForeground0;
END OscDisplayChunk;


PROCEDURE DrawVerticalBar;
  (* draw a vertical line between the prvevious and the next chunk of data. *)
  (* Limitation: if you try to draw a bar before the first chunk of a *)
  (* screen, the coordinate will be undefined. *)
BEGIN
  VGAGraphics.VertLine(chunkXPixel.whole,VerticalBarYMin,VerticalBarYMax);
END DrawVerticalBar;


PROCEDURE TotDifs( bufAddr : SYSTEM.ADDRESS; count : CARDINAL) : CARDINAL;
  (* Given a buffer of "count" cardinals, sum the absolute value of
    the differences of adjacent numbers (i.e. sum of count-1 differences)
    **** Assumes (and does not check) that count > 1.
    Returns the sum shifted right by a constant scaling factor.
    Note: uses 386 32-bit registers. See SumBuf.ASM for source.
  *)
BEGIN
  SETREG( DS, bufAddr.SEGMENT);    (* invariant *)
  SETREG( SI, bufAddr.OFFSET);
  SETREG( CX, count);

  CODE( 066H,033H,0DBH);             (* XOR EBX,EBX                       *)
  CODE( 066H,033H,0D2H);             (* XOR EDX,EDX                       *)
  CODE( 0ADH);                       (* LODSW; first sample to AX         *)
  CODE( 049H);                       (* DEC CX                            *)

  CODE( 08BH,0D8H);                  (* toploop: MOV BX, AX ; prev sample *)
  CODE( 0ADH);                       (* LODSW  ; next sample to AX        *)
  CODE( 02BH,0D8H);                  (* SUB BX, AX                        *)

  CODE( 079H,002H);                  (* JNS SHORT absval                  *)
  CODE( 0F7H,0DBH);                  (* NEG BX                            *)

  CODE( 066H,003H,0D3H);             (* absval: ADD EDX, EBX              *)
  CODE( 0E2H,0F2H);                  (* LOOP toploop                      *)
  CODE( 066H,0C1H,0EAH,
        DigScop0.AlarmShift);        (* SHR EDX,AlarmShift ; scale result *)
  CODE( 08BH,0C2H);                  (* MOV AX,DX    ; get return value   *)

  CODE( 0C9H);                       (* LEAVE                             *)
  CODE( 0C2H,006H,000H);             (* RET 6                             *)
  (*  RETURN 0; *)
END TotDifs;


BEGIN;
  subjectSeqNum := 0;
END DigScopDraw. (* implementation module *)
(* CRC = 55658;104 01 26 19 12 50 *)