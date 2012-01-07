IMPLEMENTATION MODULE DTimeQuery;
(*
System:     PASS
Last Edit:  October 11, 1993 10:25 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Establishes a relationship between time code and digitization time.
  Used to find data given a time code, or to find the time code given
  data. Runs during digitization or re-analysis.

  The time code at any moment is considered to be the last one which
  has already been completed; thus the time code is considered to change
  when its final pulse is done.

  If time codes are being generated, there is an exact relationship
  between time and time codes, so a simple computation returns the
  desired info.

  If, however, time codes are being decoded from an input signal,
  then some fluctuation is possible and a table must be maintained
  describing that relationship. At present the table is quite crude;
  it requires that the TCs be sequential; it stores the time for EACH
  code. (Better would be to store only the differences from the predicted
  time-to-TC relationship.)

  **** This really should be implemented as a generic lookup list.

  **** NOTE TimeSecAtCode not yet fully implemented.

Revision History:
  March 10-12, 1991 - new
  March 13, 1991 - replace PDITermProc with OvlTermProc.
  December 15, 1991 - fix EMS lock error for long nights, by using array
    of arrays of cardinal instead of one array of longints.
  December 25, 1991 - fix bug; didn't limit number of arrays.
  October 11, 1993 - implement proc TimeSecAtCode for use in PDDMain
    (Generating case only; Decoding case not yet implemented.)
*)
FROM SYSTEM IMPORT SIZE;
IMPORT LowLevel, Numbers, VStorage;

FROM DTimeCode IMPORT TCI;
FROM DTConfig IMPORT COI;
IMPORT OvlTermProc, DTConfig;

TYPE
  LongTime  = LONGINT;
  ShortTime = CARDINAL;
  TimeCode  = CARDINAL;
CONST
  DummyShort = MAX(ShortTime);         (* value that terminates each array *)
  SizeShort  = SIZE(ShortTime);

  (* We must be sure that no EMS allocation exceeds 16K, because if it did,
     it might occupy 3 EMS mapping pages, which is not allowed because
     it must be accessible when there is already an EMS lock active. Allocation
     must include one position for a dummy entry terminating each array.
  *)
  MaxAllocation = 16 * 1024;
  MaxSlotsInArray = MaxAllocation DIV SizeShort;
  MaxCodesInArray = MaxSlotsInArray - 1;   (* leave room at end for dummy *)
  MaxSecsInArray = MAX(ShortTime) - 1;  (* reserve max for DummyShort. *)
  MaxSecsInArrayLong = VAL(LONGINT, MaxSecsInArray);

  (*  How many arrays might we need? There are two constraints:
      (a) All times in one array must fall within MaxSecsInArray = 18.2 hrs.
      (b) There can be at most 8K time codes (16K bytes) listed in each array.
      If the time codes are 8 sec apart, these constraints are equivalent.

      If they are further apart, as they usually will be, then (a) dominates:
        To permit up to 1 week, we need 168/18.2 = 10 arrays.
      If the TCs are closer together, then (b) dominates:
        8 arrays would permit 64K time codes, which is all we can have anyway.
        if they are 1 second apart, this is 18.2 hours;
        if they are 5 sec apart, this is 91 hours.
  *)
  MaxNumArrays = 10;

TYPE
  PArraySecs = POINTER TO ARRAY [0..MaxSlotsInArray-1] OF ShortTime;
  SecArrayHeader = 
    RECORD
      firstTime : LongTime;   (* other times in array are relative to this *)
      arrayHandle : VStorage.MemHandle;   (* maps to a PArraySecs *)
      firstTC   : TimeCode;  (* at index 0 *)
    END; (* record  *)

VAR
  (* overall table info: *)
  headerArray : ARRAY [0..MaxNumArrays-1] OF SecArrayHeader;
  codesPerArray : CARDINAL;
  numArraysAllocd : CARDINAL;          (* headerArray *)

  (* used by HereIsACode: *)
  lastPlacementArray  : CARDINAL;
  lastPlacementIndex  : CARDINAL;
  lastSecPlaced : LongTime;             
  lastCodePlaced : TimeCode;

  (* Used by TimeCodeAtSec: *)
  lastSecQueried : LongTime;   (* actual user request *)
  lastCodeAnswer : TimeCode; (* time code that was returned in response *)


PROCEDURE InitCodeStorage;
  (* If codes are being decoded, this must be called at the beginning *)
  (* of the run. If codes are being generated, then this won't be called. *)
  CONST
    LargerSecsPerMin = 66;   (* # secs/min * 1.1, to give room for more TCs.*)
  VAR
    maxNumCodes : TimeCode;
    pSecs : PArraySecs;
    arrayNum : CARDINAL;
    elementsPerArray : CARDINAL;
    handleNow : VStorage.MemHandle;
BEGIN (* procedure InitCodeStorage *)
  FOR arrayNum := 0 TO MaxNumArrays-1 DO
    WITH headerArray[arrayNum] DO
      firstTime   := MAX(LongTime);
      arrayHandle := VStorage.MemHandle(NIL);
      firstTC     := MAX(TimeCode);
    END; (* with headerArray *)
  END; (* for arrayNum *)

  maxNumCodes := (COI.DigDuration DIV TCI.Interval + 1) * LargerSecsPerMin;
  codesPerArray := Numbers.Min( MaxCodesInArray,
                                MaxSecsInArray DIV TCI.Interval );
  numArraysAllocd := maxNumCodes DIV codesPerArray + 1;(* not exact, but ok *)
  IF numArraysAllocd > MaxNumArrays THEN
    (* not enough room for all arrays; don't shorten the arrays at all. *)
    numArraysAllocd := MaxNumArrays;
  ELSE
    (* may be able to shorten the arrays a little. *)
    codesPerArray := maxNumCodes DIV numArraysAllocd + 1;
  END; (* if numArraysAllocd *)
  elementsPerArray := codesPerArray + 1;         (* include dummy entry *)
  FOR arrayNum := 0 TO numArraysAllocd-1 DO
    OvlTermProc.AllocateAutoHandle( handleNow, elementsPerArray * SizeShort,
                                    "time code table");
    headerArray[arrayNum].arrayHandle := handleNow;
    pSecs := VStorage.LockMem( handleNow);
    (* fill with big card so big times will be assigned to the last code. *)
    LowLevel.FillWord( pSecs, elementsPerArray, DummyShort );
    pSecs^[0] := 0;       (* relative first time is always 0 in every array. *)
    VStorage.UnLockMem( handleNow);
  END; (* for arrayNum *)

  headerArray[0].firstTime := 0L;
  headerArray[0].firstTC   := TCI.StartTC;
  lastPlacementArray := 0;
  lastPlacementIndex := 0;
  lastSecPlaced  := 0L;
  lastCodePlaced := TCI.StartTC;
  lastSecQueried := 0L;
  lastCodeAnswer := TCI.StartTC;
END InitCodeStorage; (* procedure *)


PROCEDURE HereIsACode( tSec : LONGINT; tCode : CARDINAL);
  (* Called by the time code decoder to indicate that the specified *)
  (* time code was detected at the specified time. This can then be used *)
  (* by the retrieval procedures which follow.  Must be preceded by a *)
  (* single call to InitCodeStorage. *)
  (* Does nothing if the array of time codes is already full. *)
  VAR
    pSecs : PArraySecs;
    handleNow : VStorage.MemHandle;
    relativeTimeLong : LongTime;
    relativeTime : ShortTime;
BEGIN (* procedure HereIsACode *)
  IF lastPlacementArray < numArraysAllocd THEN
    INC(lastCodePlaced);
    IF (tCode # lastCodePlaced) OR (tSec <= lastSecPlaced) THEN
      HALT;      (* program error: non-sequential time code or time. *)
    END; (* if tCode *)
    lastSecPlaced := tSec;

    INC( lastPlacementIndex);
    relativeTimeLong := tSec - headerArray[lastPlacementArray].firstTime;
    IF ( lastPlacementIndex >= codesPerArray ) OR
       ( relativeTimeLong > MaxSecsInArrayLong )
    THEN
      (* We must move to a new array if it is full, or if tSec is too large *)
      (* to be held relative to the first time in this array. *)
      INC( lastPlacementArray);
      IF lastPlacementArray < numArraysAllocd THEN
        WITH headerArray[lastPlacementArray] DO
          firstTime := tSec;
          firstTC   := tCode;
        END; (* with headerArray *)
        (* There's actually nothing to change in the array itself. *)
        lastPlacementIndex := 0;
      (* else this proc will do nothing on all future calls. *)
      END; (* if lastPlacementArray *)
    ELSE
      relativeTime := VAL(ShortTime, relativeTimeLong);
      handleNow := headerArray[ lastPlacementArray].arrayHandle;
      pSecs := VStorage.LockMem( handleNow);
      pSecs^[lastPlacementIndex] := relativeTime;
      VStorage.UnLockMem( handleNow);
    END; (* if lastPlacementIndex *)
  END; (* if lastPlacementArray *)
END HereIsACode; (* procedure *)



PROCEDURE SearchArray( pSecs : PArraySecs; relativeTime : ShortTime) : CARDINAL;
  (* Local proc: given array pointer and the relative time in that array to
    find, return the index of the best matching entry in the array.
    This algorithm is only efficient if the time codes are, in general,
    stored in roughly linearly increasing order, as it depends upon
    extrapolation with only limited adaptive ability.
    The algorithm worries more about unusually long intervals between TCs,
    which are possible, than unusually short ones, which are not.
  *)
  VAR
    searchIndex : CARDINAL;
    tooLowIndex, tooHighIndex : CARDINAL;
    haveJumpedBack : BOOLEAN;
    deltaIndex : CARDINAL;
    timeAtIndex : ShortTime;
BEGIN (* procedure SearchArray *)
  (* Find the biggest index whose entry in this array is <= relativeTime. *)
  searchIndex := 0;
  tooLowIndex := 0;
  haveJumpedBack := FALSE;
  tooHighIndex := codesPerArray;
  LOOP
    timeAtIndex := pSecs^[searchIndex];
    IF relativeTime = timeAtIndex THEN
      EXIT;
    ELSIF relativeTime < timeAtIndex THEN
      tooHighIndex := searchIndex;
      deltaIndex := (timeAtIndex - relativeTime - 1) DIV TCI.Interval + 1;
      IF searchIndex > deltaIndex + tooLowIndex THEN
        DEC(searchIndex, deltaIndex);
      ELSE
        searchIndex := tooLowIndex + 1;
      END; (* if searchIndex *)
      haveJumpedBack := TRUE;
    ELSIF relativeTime > timeAtIndex THEN
      (* We need to peek at the next entry, so then we'll use it to *)
      (* figure the increment more accurately. *)
      timeAtIndex := pSecs^[searchIndex+1];
      IF relativeTime < timeAtIndex THEN
        EXIT;
      END; (* if relativeTime *)
      tooLowIndex := searchIndex;
      deltaIndex := (relativeTime - timeAtIndex) DIV TCI.Interval + 1;
      IF haveJumpedBack AND (deltaIndex > 1) THEN
        (* the linear interpolation is not working great; try a midpoint. *)
        deltaIndex := deltaIndex DIV 2;
      END; (* if haveJumpedBack *)
      INC(searchIndex, deltaIndex);
      IF searchIndex >= tooHighIndex THEN
        searchIndex := tooHighIndex - 1;
      END; (* if searchIndex *)
    END; (* if relativeTime *)
  END; (* loop  *)
  RETURN searchIndex;
END SearchArray; (* procedure *)


PROCEDURE SearchForTime( tSec : LongTime) : TimeCode;
  (* Local proc; returns time code corresponding to tSec, from table. *)
  VAR
    arrayNum  : CARDINAL;
    indexFound : CARDINAL;
    handleNow : VStorage.MemHandle;
    baseTC : TimeCode;
    relativeTimeLong : LongTime;
BEGIN (* procedure SearchForTime *)
  arrayNum := 0;
  REPEAT
    INC(arrayNum);
  UNTIL (arrayNum >= numArraysAllocd) OR
        (headerArray[arrayNum].firstTime >tSec);
  DEC(arrayNum);
  WITH headerArray[arrayNum] DO
    handleNow := arrayHandle;
    baseTC    := firstTC;
    relativeTimeLong := tSec - firstTime;
  END; (* with headerArray *)
  IF relativeTimeLong > MaxSecsInArrayLong THEN
    relativeTimeLong := MaxSecsInArrayLong;
  END; (* if relativeTimeLong *)
  indexFound := SearchArray( VStorage.LockMem( handleNow),
                             VAL(ShortTime, relativeTimeLong) );
  VStorage.UnLockMem( handleNow);
  RETURN indexFound + baseTC;
END SearchForTime; (* procedure *)


PROCEDURE TimeCodeAtSec( tSec : LONGINT) : CARDINAL;
  (* At the specified time (since the start of digitization), what was *)
  (* the last time code completed? *)
BEGIN (* procedure TimeCodeAtSec *)
  IF tSec # lastSecQueried THEN
    IF tSec < 0L THEN
      HALT;                  (* program error *)
    END; (* if tSec *)
    IF TCI.Generating THEN
      (* save processing time if the division can be done card not long: *)
      IF tSec <= VAL(LongTime, MAX(CARDINAL)) THEN
        lastCodeAnswer := VAL(CARDINAL, tSec) DIV TCI.Interval + TCI.StartTC;
      ELSE
        lastCodeAnswer := VAL(CARDINAL, tSec DIV VAL(LongTime, TCI.Interval)) +
                           TCI.StartTC;
      END; (* if tSec *)
    ELSIF TCI.Decoding THEN
      lastCodeAnswer := SearchForTime(tSec);
    ELSE
      lastCodeAnswer := TCI.StartTC;
    END; (* if TCI.Generating *)
    lastSecQueried := tSec;
    IF COI.AnalysisMode = DTConfig.Analysis THEN
      TCI.CurrentTC := lastCodeAnswer;
    END; (* if DTConfig.COI.AnalysisMode *)
  END; (* if tSec *)
  RETURN lastCodeAnswer;
END TimeCodeAtSec; (* procedure *)


PROCEDURE TimeSecAtCode( tCode : CARDINAL) : LONGINT;
  (* At the moment that the specified time code completed, how many *)
  (* seconds into digitization were we? *)
BEGIN (* procedure TimeSecAtCode *)
  IF TCI.Decoding THEN HALT; (**** This case not implemented *)
  ELSIF TCI.Generating THEN
    RETURN VAL(LONGINT, (Numbers.Max(tCode, TCI.StartTC) - TCI.StartTC)) *
           VAL(LONGINT, TCI.Interval);
  ELSE
    RETURN 0L;
  END;
END TimeSecAtCode; (* procedure *)

BEGIN
  lastSecQueried  := -1L;
END DTimeQuery. (* implementation module *)
(* CRC = 33520; 93 10 11 10 25 10 *)
