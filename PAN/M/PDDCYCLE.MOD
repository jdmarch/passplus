IMPLEMENTATION MODULE PDDCycles;
(*
Copyright (c) Delta Software, 1993-2002. All rights reserved.
System:     PASS PLUS
Last Edit:  February 9, 2002 11:44PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Compute REM and NREM cycle number for each page in the scored record.
  Also find sleep onset.

  The parameters of these computations are held in module PDDParms.

  **** Note: perhaps we should include an option not to accumulate REM and/or
  ***  NREM sleep before sleep onset. This will not generally be a problem,
  ***  especially for NREM, but it could add to confusion re early REM onset.

Revision History:
  January 21-February 9, 1994 - new
  February 16, 1994 - fix: was not recognizing REM period at end of night.
    Now we call CheckForPrecedingREMPeriod at end of FindCycles.
  January 11, 1995 - remove validations of CYP to PSUVisual.MOD.
  February 8-9, 2002 - fix bug: Final cycle should not include terminal
    pages of non-sleep. (Add subproc TrimWakingFromEnd;

*)
IMPORT PDDParms;
FROM PDDParms IMPORT CYP, SetOfStages;
IMPORT DiagLog;

PROCEDURE ComputeCycles
          ( VAR burstArray   : ARRAY OF BurstInfo; (* in/out *)
                nelems       : CARDINAL;         (* in - elems in burstArray *)
            VAR onsetFound   : BOOLEAN;          (* out - sleep onset found? *)
            VAR onsetIndex   : CARDINAL;         (* out - index in burstArray *)
            VAR onsetPage    : CARDINAL          (* out - relative to index 0 *)
          );
  (* Given the stage scoring and duration of each burst (i.e. a set of
    contiguous pages which are scored identically), compute and return
    the cycle numbers for each burst.
    Also returns whether sleep onset was found, and, if so, where it was.
  *)

  TYPE
    IndexType   = CARDINAL;
    PageNumType = CARDINAL;
    PageCountType = PDDParms.PageCount;

  VAR
    (* The following hold the (translated) contents of  burstArray[] *)
    durationNow : CARDINAL;
    stageNow    : StageChar;

  PROCEDURE GetBurstInfo( index : IndexType);
    (* Gets duration and stage, not cycle. *)
  BEGIN
    WITH burstArray[index] DO          (* shorthand BSI *)
      durationNow := ORD(BSI.duration);
      stageNow    := BSI.stage;
    END; (* with burstArray *)
  END GetBurstInfo;


  PROCEDURE StageNowIsIn( VAR setOfStages : SetOfStages) : BOOLEAN;
  BEGIN
    RETURN stageNow IN setOfStages;
  END StageNowIsIn;


  PROCEDURE TrimWakingFromEnd;
    (* effectively eliminate, starting at the end of the burst array,
      all consecutive bursts which are neither NREM nor REM.  *)
  BEGIN
    WHILE nelems > 0 DO
      GetBurstInfo(nelems-1);
      IF StageNowIsIn( CYP.stagesInREM) OR
         StageNowIsIn( CYP.stagesInNREM)
      THEN
        RETURN; (* sleep found, so trimming is over *)
      END;
      DEC(nelems); (* trim this burst from the array. *)
      burstArray[nelems].BSI.cycle := 0c;
    END; (*while *)
  END TrimWakingFromEnd;


  PROCEDURE LookForNormalOnset;
    (* Normal onset occurs with a page of onsetStartStages, followed by
       a threshold amount (onsetDuration pages, including the initial page)
       of onsetContinueStages, interrupted by no more than a specified
       amount (onsetInterruptLimit pages) of onsetInterruptStages.

       Sets onsetFound, onsetIndex, onsetPage.

       We locate onset by accumulating the respective stages, until either
       the sleep stages reach threshold, in which case we're done, or the
       interruption stages reach threshold, in which case we restart the
       search at the first possible sleep start page following the first
       interruption page.

       Note: at present, we don't use onset page for anything: all four
       variables which keep track of page number could be eliminated,
       but they may come in handy later.
    *)
    VAR
      (* keep track of current time in burstArray, assuming that the index0
        entry starts at page 0.
      *)
      indexNow : IndexType;
      pageNow  : PageNumType;          (* relative to first page (0+). *)

      (* keep track of progress in locating sleep onset. "poss" = "possible": *)
      (* possOnsetIndex/Page are undefined when accumOnsetPages = 0. *)
      possOnsetIndex  : IndexType;      (* location of a candidate for onset *)
      possOnsetPage   : PageNumType;
      altOnsetIndex   : IndexType;      (* loc of alternate onset candidate *)
      altOnsetPage    : PageNumType;    (* undefined when altOnsetIndex = 0 *)
      accumOnsetPages : PageCountType ; (* pgs of stages eligible for onset *)
      accumInterruptPages: PageCountType; (* and those counting vs onset *)

    PROCEDURE ProcessInterruptStage;
      (* We have an interruption of sleep onset. Is the accumulated interruption
        enough to torpedo the current onset candidate? If so, restart the
        onset search at the alternate starting time, if any.
      *)
    BEGIN
      INC( accumInterruptPages, durationNow);
      IF accumInterruptPages > CYP.onsetInterruptLimit THEN
        (* Interruptions are over the threshold. Restart the search *)
        accumOnsetPages     := 0;
        accumInterruptPages := 0;
        IF altOnsetIndex # 0 THEN
          (* we restart the search at the alternate location (adjusting for
            the fact that these will be incremented at the bottom of loop):
          *)
          indexNow := altOnsetIndex - 1;
          GetBurstInfo( indexNow);
          pageNow  := altOnsetPage - durationNow;
          altOnsetIndex  := 0;
        (* ELSE We can simply start looking again right where we are. *)
        END;
      END; (* if accumInterruptPages *)
    END ProcessInterruptStage;

  BEGIN
    indexNow := 0;
    pageNow  := 0;
    accumOnsetPages     := 0;
    accumInterruptPages := 0;
    altOnsetIndex       := 0;
    LOOP
      GetBurstInfo( indexNow);
      IF accumOnsetPages = 0 THEN
        (* Only looking for a sleep onset candidate page. Nothing can happen
          in the loop (except termination) until after such a page is found.
        *)
        IF StageNowIsIn( CYP.onsetStartStages) THEN
          possOnsetIndex := indexNow;
          possOnsetPage  := pageNow;
          accumOnsetPages := durationNow;
          accumInterruptPages := 0;
        END;
      ELSIF StageNowIsIn( CYP.onsetInterruptStages) THEN
        ProcessInterruptStage;    (* Note: may reset indexNow, pageNow *)
      ELSE
        (* Not start of onset, nor an interruption. Check for sleep
          continuation and for an alternate onset candidate (or both).
        *)
        IF StageNowIsIn( CYP.onsetContinueStages) THEN
          INC( accumOnsetPages, durationNow);
        END;
        (* Check for alternate onset candidate: this is the first
          onset page which follows an interruption following possible onset.
        *)
        IF (accumInterruptPages # 0) AND (altOnsetIndex = 0) AND
          StageNowIsIn( CYP.onsetStartStages)
        THEN
          altOnsetIndex := indexNow;
          altOnsetPage  := pageNow;
        END;
      END; (* if accumOnsetPages *)
      IF accumOnsetPages >= CYP.onsetDuration THEN
        onsetPage := possOnsetPage;
        onsetIndex:= possOnsetIndex;
        onsetFound:= TRUE;
        RETURN;
      END; (* if accumOnsetPages *)

      INC( pageNow, durationNow);
      INC( indexNow);
      IF indexNow >= nelems THEN
        onsetFound := FALSE;
        RETURN;
      END; (* if indexNow *)
    END; (* loop  *)
  END LookForNormalOnset;


  PROCEDURE FindCycles;
    (*
      The basic cycle definition is:
        A minimum NREM period consists of NREM of at least minimumNREMP length,
        which has not been interrupted by any stages in CYP.stagesStopNREM.

        A minimum REM period consists of REM of at least minimumREMP length
        (though this length may vary at sleep onset and/or for REMP1),
        which has not been interrupted by a minimum NREM period.

      We go forward looking for a minimum NREM period
      While doing that, we accumulate REM sleep
      (noting the start of the first REM that we encounter).

      When we discover a minimum NREM period:
      If we have accumulated enough REM
        (which is different at the beginning of the night),
      then
        we start a new REM period at the noted first REM page, and
        we start a new NREM period
          (at the start of the minimum NREM period that we just reached)
      Else (we have not accumulated enough REM),
        we reset the REM variables and continue.

      Whenever we encounter REM (or any other stages which are supposed
      to stop a NREM burst), we reset the NREM variables.

    *)
    VAR
      (* keep track of current time in burstArray: *)
      indexNow : IndexType;
      pageNow  : PageNumType;

      (* keep track of progress in locating next REM and NREM periods: *)
      possREMIndex    : IndexType;
      possREMPage     : PageNumType;
      accumREMPages   : PageCountType;

      possNREMIndex   : IndexType;
      possNREMPage    : PageNumType;
      accumNREMPages  : PageCountType;

      REMPnow, NREMPnow : CARDINAL;
      thisCycleNum      : CARDINAL;

    PROCEDURE TRACE( str : ARRAY OF CHAR; index : CARDINAL);
    BEGIN
      DiagLog.Msg( str); DiagLog.Card( index);
      WITH burstArray[index] DO
        DiagLog.Msg( " stage "); DiagLog.Msg( CHAR(BSI.stage) );
        DiagLog.Msg( " dur   "); DiagLog.Card( ORD(BSI.duration) );
        DiagLog.Msg( " cycle "); DiagLog.Card( ORD(BSI.cycle) );
        DiagLog.EOL;
      END; (* with burstArray *)
    END TRACE;



    PROCEDURE ForceOnsetAtREM;
      (**** Question: if we are going to force onset at REM, and the REM
       *** is immediately preceded by some NREM, shouldn't that NREM be
       *** considered part of the sleep onset? Now, it is not.
      *)
    BEGIN
      onsetFound := TRUE;
      onsetIndex := possREMIndex;
      onsetPage  := possREMPage;
    END ForceOnsetAtREM;


    PROCEDURE StartNewREMP;
      (* We have now accumulated a minimum-length NREM period, which
        followed at least a threshold accumulation of REM. That REM is
        considered to begin a new REM period, and this NREM is considered
        to begin the following (REM period number plus 1) NREM period.

        The first time that this proc is called, we are registering the
        start of REMP 1 and NREMP 2. In the case of sleep-onset REM, there
        may not be any NREMP 1.

        This proc asserts that possREMIndex < possNREMIndex, because:
        - this proc can only be called when accumNREMPages is nonzero.
        - whenever accumNREMPages goes nonzero, possNREMIndex is set.
        - whenever there is any REM, accumNREMPages is reset to 0.
        - therefore there cannot have been any REM since possNREMIndex was set.

        - Also, this proc can only be called when accumREMPages is nonzero.
        - Therefore there must have been some REM, so possREMIndex was set.
          But it was set before possNREMIndex was.

        In addition, we know that possREMIndex is not old, because
        accumREMPages is reset to zero each time after this proc is called,
        indeed after any minimum-length NREM period accumulates, whether
        or not this proc is called.
      *)

      VAR
        index : IndexType;
        REMsection : BOOLEAN;
    BEGIN (* procedure StartNewREMP *)
      IF NREMPnow = ORD(MAX(CycleNumber)) THEN
        RETURN;     (* avoid out-of-range cycle numbers in burstArray. *)
      END;
      INC( REMPnow);
      IF possREMIndex >= possNREMIndex THEN HALT END;
      (* increment the cycle number in all the REM pages, and those pages
        which follow them but are neither REM nor NREM (and which are
        therefore considered to be part of the rem section.
      *)
      REMsection := FALSE;
      FOR index := possREMIndex TO possNREMIndex-1 DO
        WITH burstArray[index] DO
          IF    BSI.stage IN CYP.stagesInNREM THEN
            REMsection := FALSE;
          ELSIF BSI.stage IN CYP.stagesInREM THEN
            REMsection := TRUE;
          (* else no change in REMsection *)
          END;
          IF REMsection THEN
            INC( BSI.cycle);
            IF ORD(BSI.cycle) # REMPnow THEN HALT END;
          ELSE
            IF ORD(BSI.cycle) # NREMPnow THEN HALT END;
          END;
        END; (* with burstArray *)
      END; (* for index *)

      (* increment the cycle number in the minimum-length NREM period
        which has just accumulated. (But not in the current page, which
        will be set correctly anyway.
      *)
      INC( NREMPnow);
      FOR index := possNREMIndex TO indexNow-1 DO
        WITH burstArray[index] DO
          INC(BSI.cycle);
          IF ORD(BSI.cycle) # NREMPnow THEN HALT END;
(*          TRACE("NewREMP  NREM", index);*)
        END; (* with burstArray *)
      END; (* for index *)
    END StartNewREMP;


    PROCEDURE CheckForPrecedingREMPeriod;
      (* We have accumulated the minimum number of fairly-consecutive
        pages of NREM (i.e. not interrupted by stagesStopNREM), which
        are required to establish a NREM period.
        This stops the accumulation of REM.
        (Or, we may be at the end of the night).
        Has enough REM accumulated to establish a prior new REMP?
        That depends on where we are in the night: there are different
        criteria depending on whether we are now at pre-onset, NREMP1,
        or later.

        Note that except in the case of sleep-onset REM (which has its
        own definition), we do not recognize a REM period which began
        before sleep onset. **** This could be a problem if sleep onset
        *** was in the middle of the accumulated REM (though that is
        unlikely).
      *)
    BEGIN (* procedure CheckForPrecedingREMPeriod *)
      IF NOT onsetFound OR ( possREMIndex < onsetIndex) THEN
        (* This REM precedes sleep onset: is it long enough that
          its presence will force onset?
        *)
        IF accumREMPages >= CYP.minimumOnsetREMP THEN
          ForceOnsetAtREM;
          StartNewREMP;
        END;
      ELSIF accumREMPages >= CYP.minimumREMP THEN
        (* This was a new REMP by anybody's measure *)
        StartNewREMP;
      ELSIF (accumREMPages >= CYP.minimumREMP1) AND ( REMPnow = 0) THEN
        (* At least this was good enough to be REM period 1. *)
        StartNewREMP;
      END; (* if NOT *)
      accumREMPages := 0;        (* stop REM accumulation *)
    END CheckForPrecedingREMPeriod;


  BEGIN (* procedure FindCycles *)
    pageNow  := 0;
    accumREMPages   := 0;
    accumNREMPages  := 0;
    REMPnow  := 0;
    NREMPnow := 1;
    thisCycleNum := 0;
    indexNow := 0;
    WHILE indexNow < nelems DO
      GetBurstInfo( indexNow);
      IF StageNowIsIn( CYP.stagesInNREM) THEN
        IF accumNREMPages = 0 THEN
          (* This is the start of uninterrupted NREM: note the start time. *)
          possNREMIndex := indexNow;
          possNREMPage  := pageNow;
        END;
        INC( accumNREMPages, durationNow);
        IF accumNREMPages >= CYP.minimumNREMP THEN
          CheckForPrecedingREMPeriod;
        END;
        thisCycleNum := NREMPnow;      (* which may just have been INC'd *)
      ELSE (* not NREM *)
        IF StageNowIsIn( CYP.stagesStopNREM) THEN
          accumNREMPages := 0;
        END;
        IF StageNowIsIn( CYP.stagesInREM) THEN
          thisCycleNum := REMPnow;
          IF accumREMPages = 0 THEN
            (* This is the start of uninterrupted REM: note the start time. *)
            possREMIndex := indexNow;
            possREMPage  := pageNow;
          END; (* if accumREMPages *)
          INC( accumREMPages, durationNow);
        END;
      END;
      (* when neither NREM nor REM, gets same cycle num as prev page. *)
      burstArray[indexNow].BSI.cycle := CHR(thisCycleNum);
(*      TRACE("FindCycles ", indexNow);*)
      INC( pageNow, durationNow);
      INC( indexNow);
    END; (* while indexNow *)
    (* Now detect any final REM period, which has not been processed
      because of the lack of a following NREM period to trigger processing.
    *)
    possNREMIndex := indexNow; (* so StartNewREMP will work right if called. *)
    CheckForPrecedingREMPeriod;
  END FindCycles; (* procedure *)



BEGIN (* procedure ComputeCycles *)
  IF nelems > HIGH( burstArray) + 1 THEN HALT END;
  TrimWakingFromEnd;
  onsetFound := FALSE;
  IF nelems = 0 THEN RETURN END;
  LookForNormalOnset;
  FindCycles;
END ComputeCycles;

END PDDCycles. (* implementation module *)
(* CRC = 07622;102 02 09 23 44 30 *)
