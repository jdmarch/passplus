IMPLEMENTATION MODULE DTMonitor;
(*
Copyright (c) Delta Software, 1988-1999. All rights reserved.
System:     PASS PLUS
Last Edit:  May 6, 1999 7:14AM
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  On-screen monitoring of digitized data.

Revision History:
  May 9-10, 1988 - from DTF.MOD
  May 11, 1988 - allow to display the previous buffer of data, as long
    as we are only one behind: as a way of avoiding gaps in the display.
  May 12, 1988 - put channel number in label at top of monitor screen.
  May 15, 1988 - change/add constants in CheckMonitor; allow for dynamic
    vertical & horiz scaling.
  June 30, 1988 - convert monitor width (secs) to # samples, as it should be.
    take label from ChannelInfo.
  July 9, 1988 - import/use OffsetRawSample, not constant.
  July 11, 1988 - increase CatchupAllowed.
  November 14, 1989 - change call to DrawTime.Init to include PATH env var.
  November 15-16, 1989 - change DisplayIfChange to repeat until caught up
    or out of time.  Also increase CatchupAllowed to 20. These are
    intended to make screen monitor more timely and less broken up.
    Use new SeqOfLastSplit instead of FIFOBuffers.SequenceOfLastFilled.
  November 23, 1989 - CheckMonitor no longer returns BOOL;
  November 30, 1989 - EndMonitor now called directly from DTDialog,
    rather than waiting for CheckMonitor. No more Status MonitorNew/End.
  August 30, 1990 - change DTChannels references to include qualifier .CHI.
  October 21, 1990 - change DTChannels references to include qualifier .OCH
  October 25, 1990 - begin converting to multi-channel monitor display.
  October 31-November 2, 1990 - add InitMonitor.
    Modify CheckMonitor for multi-channel.
  November 4, 1990 - use newer (more specific) monitor spec enumerator.
  November 6, 1990 - when screen changes, redisplay what is already displayed.
  November 12, 1990 - mbc.  New calling sequence for Osc init and alloc.
    Add calls to OscVertScaleReset, OscSetCurMont.
  November 13, 1990 - tidy up; call ResetVertAllMontages.
  November 21, 1990 - mbc.  Remove direct call to OscAllocInitMont - use proc.
    variable instead.  To support DigScope initialization as an overlay.
  November 25, 1990 - mbc.  Undo above - no references to DigScop0.
  November 29, 1990 - init FirstSeqOnScreen to 1, not 0.
  April 21, 1991 - change DTDMABuf.DMAHasFreeTime to DTDigIO.TimeAvailable.
  May 3, 1991 - Set normal colors before ClearScreen.
  May 30, 1991 - Simplify structure; extract much to DTMonAction.
  June 8, 1991 - include call to DigScope.NextChunkNumber for time display.
    Also correct functioning of "Clear" command, to prevent redisplay of old.
    Add support for synchronization command.
  June 10, 1991 - improve synch, add "oldest" option.
  April 12-13, 1993 - include new param for calling DigScope.OscDisplayChunk,
    and call new ClearChunksAhead just before it.
  April 20, 1993 - DTMonSpecs has been retired; replace with references
    to DTMonAction and DigScope.
  April 20, 1993 - fix old sort-of-bug: when screen is resynchronized, it
    did it to chunk, not to whole second. This meant that the time label could
    be off by half a second, and now means that the secondary (5-second)
    time ticks and grid lines may not display at all. Fixed by adding
    new proc SynchToSecond, which is usually called when FirstSeqOnScreen
    is changed.
  July 23, 1993 - DTMonAction.InitMonitor now has parameters.
  November 12, 1993 - use DTMonText now for proc PixelsPerTextRows.
  November 23, 1994 - converting to new PDIMenus.MOD.
  November 26-27, 1994 - make "Oldest" smarter; first step toward eventually,
    I hope, scrolling within old data: new global var OldestSeqVisible.
    Replace LastSeqMonitored+1 with NextSeqToMonitor everywhere.
    Don't skip chunks just because they would whiz by; display them anyway
    if available.
    Change Synch to try to synch on previous start of page, whether or
    not it is now on screen.
  December 29-30, 1994 - eliminating Synch, Oldest, Freeze in favor of Scroll.
  December 30-31, 1994 - when ChannelTweaked, redraw it (like in PDDMain).
  January 5, 1995 - adapt to change from not recording to recording: in
    body of CheckMonitor, detect when seq numbers get smaller.
    Don't beep if all the way back/fwd is requested.
   3/9/97 - pass MenuLine param to DTMonAction.InitMonitor (new param).
  May 6, 1999 - adapt to addl outOfBounds param (unused here) in OscDisplayChunk.
*)
FROM SYSTEM IMPORT ADDRESS;
IMPORT FIFOBuffers, DigScope, DTDMABuffers, DTConfig, DTDigIO, PassTypes,
  DTMonAction, DTMonText, DTStatus, KeyProcess, PassError, ScopMontage;
FROM PassTypes IMPORT ChunkNumber;

CONST
  NumberOscTextRows = 1;
  NumberMenuRows = 1;
  MenuLine = -1;   (* last line of screen *)

VAR
  LastChanNum          : ScopMontage.MontChanRange;
  NumSeqsPerScreen     : CARDINAL;     (* = # display chunks per screen *)
  FirstSeqOnScreen     : ChunkNumber;  (* Seq at left of screen. *)
  NextSeqToMonitor     : ChunkNumber;
  SeqsRemainingOnScreen: CARDINAL;     (* = NumSeqs - (NextSeq - FirstSeq) *)
  ScrollingBack        : BOOLEAN;

  ChannelIsRedrawing   : BOOLEAN;      (* if chan was tweaked, redrawing now. *)
  RedrawChanNum        : CARDINAL;     (* only defined if ChannelIsRedrawing *)
  NextSeqToRedraw      : ChunkNumber;  (* only defined if ChannelIsRedrawing *)


PROCEDURE SetScreenDimensions;
BEGIN
  LastChanNum := DigScope.ReportLastChan();
  NumSeqsPerScreen :=
            DigScope.ReportCurrentWidth() * DTConfig.COI.NFIFOBufsPerSec;
END SetScreenDimensions;


PROCEDURE InitMonitor;
  (* One-time initialization of on-screen signal monitoring.  *)
  (* Does not actually do any display; just sets up for future displays. *)
  VAR
    numTextRows : CARDINAL;
BEGIN
  numTextRows := DTStatus.NumberOfDisplayRows() +
                 NumberOscTextRows + NumberMenuRows;
  (* This calls (indirectly) module DigScop1, which may be overlaid: *)
  DTMonAction.InitMonitor(1, DTMonText.PixelsPerTextRows(numTextRows) + 2,
                          MenuLine);

  DTMonAction.Status := DTMonAction.StartDisplay;
  DTMonText.SetPromptLineNum( -1);      (* prompts on last line of screen. *)

  NextSeqToMonitor := 1L;
  FirstSeqOnScreen := 1L;
  ScrollingBack    := FALSE;
  SetScreenDimensions;
  SeqsRemainingOnScreen := NumSeqsPerScreen;
  ChannelIsRedrawing    := FALSE;
END InitMonitor;


PROCEDURE EndMonitor;
  (* Ensure that monitor is not in progress. *)
  (* Monitor may still be resumed after this by calling CheckMonitor. *)
BEGIN
  DTMonAction.Status := DTMonAction.Off;
  DigScope.OscTextMode;      (**** Is this also done elsewhere?? *)
END EndMonitor;


PROCEDURE FirstSeqOfPage(seqInPage   : ChunkNumber) : ChunkNumber;
  (* Given any sequence number, and assuming the current page width,
    then the sequence number falls into exactly one page.
    Return the first sequence number in that page.
  *)
BEGIN
  RETURN seqInPage - (seqInPage - 1L) MOD VAL(LONGINT, NumSeqsPerScreen);
END FirstSeqOfPage;


PROCEDURE CheckMonitor;
  (* Do on-screen monitoring if requested.
    Display the requested montage until we are caught up or out of time.
    (Out of time results from TimeAvailable going false asynchronously.)

    Scrollback implementation:

    PDIMenus sets Status to Scroll when scrollback is initiated, or
    when the scrollback page is changed. Substatus value indicates
    the direction of change requested (+/- number of pages).

    Page boundaries are always maintained (display begins on a multiple
    of the current page width).

    If the page requested is current data, as much as is available
    is filled, and the status is left at Display so that the filling
    in will continue on subsequent calls.

    If the requested page is in the future, we beep and treat it the
    same as a current page request.

    If the page is in the past and only some of it is available, the
    earlier part is left blank (maintaining page boundaries).

    When a scrollback display has filled the screen, Status is turned Off.

    During scrollback, PDIMenus (sometimes via DTMonAction) may set Status
    to Display (which will be set back to Off if screen is full), or
    to StartDisplay (when screen needs redrawing after help), or to
    other values which are processed by DTMonAction which handles them
    and sets to Display.

    PDIMenus sets Status to ScrollOff when it's time to end scrollback mode.

  *)
  VAR
    screenIsClear : BOOLEAN;
    seqAvail, newestSeq : ChunkNumber;


  PROCEDURE NewPage( seqNo : ChunkNumber);
    (* seqNo is any seq on a page. (If no chunks in that page are available,
      uses the first available page). If this is not the page now on the
      screen, or if the screen was cleared, then sets FirstSeqOnScreen
      and NextSeqToMonitor to this new page. If the page is the current
      one, has no effect.
    *)
    VAR
      newFirstSeq, availFirstSeq : ChunkNumber;
      seqsRemainingOnScreen : CARDINAL;
  BEGIN
    newFirstSeq   := FirstSeqOfPage( seqNo);
    availFirstSeq := FirstSeqOfPage( seqAvail);

    IF newFirstSeq < availFirstSeq THEN
      (* i.e. nothing on the requested page is visible *)
      newFirstSeq := availFirstSeq;
      PassError.Beep;
    END;

    IF NOT screenIsClear THEN
      IF newFirstSeq = FirstSeqOnScreen THEN
        RETURN;                        (* same page as before. *)
      END;
      DigScope.OscClearScreen;         (* because different page now. *)
    END;
    FirstSeqOnScreen := newFirstSeq;
    NextSeqToMonitor := newFirstSeq;
    SeqsRemainingOnScreen := NumSeqsPerScreen;
    DigScope.NextChunkNumber( newFirstSeq);
    ChannelIsRedrawing := FALSE;
  END NewPage;


  PROCEDURE ProcessScroll;
    VAR
      tempSeq : ChunkNumber;
  BEGIN
    ScrollingBack := TRUE;
    IF DTMonAction.Substatus # 0 THEN
      IF DTMonAction.Substatus = MIN(INTEGER) THEN
        tempSeq := FirstSeqOfPage( seqAvail);
      ELSIF DTMonAction.Substatus = MAX(INTEGER) THEN
        tempSeq := FirstSeqOfPage( newestSeq);
      ELSE
        tempSeq := FirstSeqOnScreen +
                  VAL(ChunkNumber, NumSeqsPerScreen)  *
                  VAL(ChunkNumber, DTMonAction.Substatus);
        IF tempSeq > newestSeq THEN
          tempSeq := FirstSeqOfPage( newestSeq);
          PassError.Beep;
        END;
      END;
      DTMonAction.Substatus := 0;
      NewPage( tempSeq);
    END;
  END ProcessScroll;


  PROCEDURE ProcessTweak;
    VAR
      newChanTweaked : CARDINAL;
  BEGIN
    newChanTweaked := DigScope.ReportCurrentChannel();
    IF ChannelIsRedrawing AND (newChanTweaked # RedrawChanNum) THEN
      (* User is tweaking another channel before the last one has
        finished redrawing. Give up and just redraw the whole screen.
      *)
      DigScope.OscClearScreen;
      screenIsClear := TRUE;
      NewPage(FirstSeqOnScreen);       (* sets ChannelIsRedrawing false *)
    ELSE
      RedrawChanNum := newChanTweaked;
      ChannelIsRedrawing := TRUE;
      DigScope.OscClearCurrentChan;
      NextSeqToRedraw := FirstSeqOnScreen;
      DigScope.NextChunkNumber( FirstSeqOnScreen);
    END;
  END ProcessTweak;


  PROCEDURE DisplayNextChunk( VAR seqNo : ChunkNumber;
                              firstChan, lastChan : CARDINAL);
    VAR
      buf : ADDRESS;
      outOfBounds : BOOLEAN; (* not used in digitization at present *)
  BEGIN
    IF seqNo < seqAvail THEN
      buf := NIL;
    ELSIF NOT FIFOBuffers.GetBufferBySequence( DTDMABuffers.SplitBufs,
                                               seqNo, buf)
    THEN
      HALT;  (* we were just told that it was available! *)
    END;
    DigScope.OscDisplayChunk( buf, firstChan, lastChan, outOfBounds);
    IF buf # NIL THEN
      FIFOBuffers.ReleaseBuffer( DTDMABuffers.SplitBufs);
    END;
    INC( seqNo);
  END DisplayNextChunk;


  PROCEDURE DisplayAllChans;
  BEGIN
    WHILE DTDigIO.TimeAvailable AND NOT KeyProcess.ReadyForKeyCheck AND
          (NextSeqToMonitor <= newestSeq)
    DO
      IF SeqsRemainingOnScreen = 0 THEN
        IF ScrollingBack THEN
          DTMonAction.Status := DTMonAction.Off;
          RETURN;
        END;
        FirstSeqOnScreen := NextSeqToMonitor;
        SeqsRemainingOnScreen := NumSeqsPerScreen;
      END;
      DigScope.ClearChunksAhead;
      DisplayNextChunk( NextSeqToMonitor, ScopMontage.MinMontChan, LastChanNum);
      DEC( SeqsRemainingOnScreen);
    END;
  END DisplayAllChans;


  PROCEDURE DisplayOneChan() : BOOLEAN;
    (* Returns TRUE if all caught up. *)
  BEGIN
    LOOP
      IF NOT DTDigIO.TimeAvailable OR KeyProcess.ReadyForKeyCheck THEN
        RETURN FALSE;
      END;
      IF NextSeqToRedraw >= NextSeqToMonitor THEN
        ChannelIsRedrawing := FALSE;
        RETURN TRUE;
      END;
      DisplayNextChunk( NextSeqToRedraw, RedrawChanNum, RedrawChanNum);
    END;
  END DisplayOneChan;


BEGIN (* procedure CheckMonitor *)
  IF DTMonAction.CheckMonitor( screenIsClear) THEN
    newestSeq:= DTDMABuffers.SeqOfLastSplit;
    seqAvail := FIFOBuffers.SequenceOfFirstRemaining( DTDMABuffers.SplitBufs);

    CASE DTMonAction.Status OF
        DTMonAction.Display :
          (* this is the most common case, after MonAction has done work. *)
          IF screenIsClear THEN
            SetScreenDimensions;  (* in case width or # chans were changed. *)
            IF newestSeq < FirstSeqOnScreen THEN
              NewPage( 1L);  (* i.e. we've just started Recording. *)
            ELSE
              NewPage( FirstSeqOnScreen);
            END;
          END;

      | DTMonAction.Scroll :
          DTMonAction.Status := DTMonAction.Display;
          ProcessScroll;

      | DTMonAction.ScrollOff :
          DTMonAction.Status := DTMonAction.Display;
          ScrollingBack := FALSE;
          NewPage( newestSeq);

      | DTMonAction.ChannelTweaked :
          DTMonAction.Status := DTMonAction.Display;
          ProcessTweak;

      ELSE HALT;
    END; (* case *)

    IF NOT ChannelIsRedrawing OR DisplayOneChan() THEN
      DisplayAllChans;
    END;
  END;
END CheckMonitor;

END DTMonitor. (* implementation module *)
(* CRC = 63443; 99 05 06 07 15 06 *)