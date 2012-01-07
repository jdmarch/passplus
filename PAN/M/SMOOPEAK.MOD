IMPLEMENTATION MODULE SmooPeaks;
(*
Copyright (c) Delta Software, 1988-1997. All rights reserved.
System:     Smooth
Last Edit:  September 2, 1997 3:33 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Defines, locates, measures, and reports peaks and troughs in
  a (smoothed) wave.
  In this implementation (which also affects the module design), the peak
  object type is essentially higher level than data array; a peak record
  knows what data array it is associated with, not the other way around.
  **** I think that this is a lazy and somewhat illogical way to do this:
  ***  there is a sense in which a peak record is an attribute of a data
  ***  array, which would, therefore, be the one to know of their link.

  *** Other problems: peak list should be allocated more dynamically,
  *** so not to hog memory (now is about 4K)

Revision History:
  October 26, 1988 - begin first draft
  November 12-15, 1988 - continuing.
  December 1, 1988 - reshuffle to include internal module PeakCheck.
  December 2-3, 1988 - simplify GetPeakInfoFor... procs. (don't return info).
    debugging. Improve clarity of Summarize: integers and ID info.
    Save the final unconfirmed Peak/trough.
  December 4, 1988 - change so that first, NOT last, point in each interval
    is included in the area. **** In future, make half of each???
  December 20, 1988 - export GetPeakInfoForVariable.
  December 21, 1988 - for JPI, use VAL(Real8 instead of FLOAT( **** Incompatbl.
  December 27, 1988 - import InitMem.
  January 11, 1989 - in peak detection, truncate all points whose value
    is outside of integer range.
  March 22-23, 1989 - add timeCodeVar parameter to Summarize.
  February 16, 1990 - mbc.  Back to Logitech; VAL(Real8 -->FLOAT, etc.
  March 11, 1990 - use VStorage, M2Strings.
  July 19, 1990 - mbc.  Dispose of temp. storage in BuildPeakList; dispose
    of Hash table storage on ovelay exit.
  January 18, 1991 - increase MaxNumPeaks to 200; note, now hogs memory.
    Fix 7/90 bug; was disposing of peak list while in use.
    Use EMS for storage of peak lists. Trim peak list to size before saving.
  April 9, 1991 - open Peak output file in RW mode, share read.
  November 16, 1991 - use PassError, not SmooErrors; extract new mod TextFile.
    Break SummarizePeaks up into smaller procedures for clarity.
    Clarify errmessage when peak trough cutoff value seems too high.
  January 19-27, 1995 - make dChange LONGINT so that we will detect peaks and
    troughs up to full range of smoothed variables. (Before, data points were
    artificially truncated at half-range). Also: use REAL, not Real8.
    Use proper EMS locks, not old PMI-style of locking, unlocking and hoping.
    Output time (user units), not just index, of peak/trough.
    In proc SetPeakSize, permit any threshold value; thus variable's range
    does not yet have to be computed at this time.
    SmooVariables.NumberTransform no longer exists.
    Fix original leak: ErasePeakInfo deleted the hash table entry but not
    the corresponding peak list.
    Don't force an abort if out of memory; give user chance to continue.
    Qualify imports; eliminate type Real8.
    Change LocatePeaks to have just traceInfo param, and process missing data
    when appropriate, so output has two more columns now, for missing duration
    and missing area.
    Use new SmooVariables.NumericDataKinds.
    When calling GetOrCreateArray, use new param ArrayOnly to prevent
    attempts to use a constant for a time code.
    For consistency, don't, after all, include the final point in the
    final peak totals.
    Put identifying info at start of report.
    Add PassReport headers to start of summary.
  January 28, 1995 - use trapezoidal rule to calculate area (i.e. include
    half of each endpoint.) Correspondingly, change the durations of the
    first and last section by half an interval.
    All this is ONLY done on output, in proc SummarizePeaks.WritePeakList.
    CrunchBlanks on header label made by SmooLabel.
  February 2-3, 1995 - use new proc Get2ArrayPointers, and new params
    for proc GetArrayPointer.
    Note: only finds peaks of transformed data (reduced and/or smoothed).
    Ignores untransformed data in graphs.
  February 4, 1995 - don't need PleaseWait message now b/c SmoExecute
    keeps status line updated w/current command.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo,
    but range of field is still kept in VarInfo.
    Control-break keystroke can interrupt output.
  February 11-12, 1996 - There is now longer a KindOfVariable NumericDataKinds.
    Instead, array will be tested only when it is accessed. (For main
    data, this is done in SmooGraphs. For time code data, this is done here
    by using NumArrayOnly instead of ArrayOnly.)
  March 15, 1996 - get the time code interval from the array info not from
    the file info.
  May 10-11, 1996 - adapt to new more complex boolData in SmooGraphs.
  April 16-17, 1997 - fix EMS lock bug in proc LocatePeaks.
  September 2, 1997 - adapt to new startTime attribute of data arrays,
    using new params to SmooGraphs.InterpretBool.
*)

IMPORT SYSTEM, RTSMain;
IMPORT Hash, M2Strings, StrEdit, VStorage, Numbers;
IMPORT Numbers2, PassError, TextOut, Break2;
IMPORT SmooLabel, SmooArrays, SmooFileDefs, SmooGraphs, SmooVariables,
  PassReport;

CONST
  MaxNumPeaks = 100;  (* Maximum number of peak/troughs allowed *)
  MaxDataRange = MAX(CARDINAL);        (**** from SmooArrays *)

TYPE
  UnscaledDataPoint = CARDINAL;
  OnePeak =                  (* describes one peak or trough in the data. *)
    RECORD
      (* the following do no include points with missing data: *)
      duration : REAL;         (* in user units (see ArrayInfo.interval). *)
      height   : REAL;         (* in user units (see ArrayInfo.xxRange). *)
      area     : REAL;         (* in user units (duration * height). Note
                                  does NOT include the point of "height",
                                  although this IS counted in output report.
                               *)
      (* missing data is accounted for here: *)
      missDur  : REAL;         (* duration of missing data *)
      missArea : REAL;         (* area of missing data; could be useful if
                                  it had been filled in by @interpolate. *)
      index    : CARDINAL;     (* of the peak/trough in the data array. *)
    END;
  PeakInfoHeader =
    RECORD
      dataID   : SmooArrays.DataArray;  (* for consistency check. *)
      fileID   : SmooFileDefs.FileDef; (* what file did the data come from? *)
      peakSize : REAL;       (* minimum peak-trough height difference. *)
      nPeaks   : CARDINAL;   (* = number of peaks + number troughs. *)
      bytesUsed: CARDINAL;   (* bytes used in this PeakInfo^ instance *)
      startsWithPeak : BOOLEAN; (* Refers to list[1]: implicit peak/trough *)
      checkMissing : BOOLEAN; (* whether missing data is processed. *)
    END;
  PeakInfo = POINTER TO
    RECORD
      head : PeakInfoHeader;
      (* subscript 1 is the starting position, before real peaks/troughs. *)
      list : ARRAY [1..MaxNumPeaks] OF OnePeak;  (**** INEFFICIENT MEM USE *)
    END;

VAR
  peakTable, varTable : Hash.HashTable;

(***** NOTE: SmooIdent could be modified to permit changing the data for *)
(***     an identifier. Then peak info for VAR and for ARRAY could be kept *)
(***     where it belongs (?), with VarInfo and ArrayInfo. *)

PROCEDURE SetPeakSizeForVariable
          (     vari         : SmooVariables.Variable;         (* in *)
                peakSz       : REAL              (* in *)
          )                  : BOOLEAN;          (* out - success. *)
  (* Internal procedure, to set requested peak size for this variable. *)
BEGIN
  IF Hash.KeyFind( varTable, vari) THEN
    Hash.ChangeData( varTable, peakSz);
  ELSE
    Hash.Insert( varTable, vari, peakSz);
  END;
  RETURN TRUE;
END SetPeakSizeForVariable;

PROCEDURE GetPeakInfoForVariable
          (     vari         : SmooVariables.Variable;         (* in *)
            VAR peakSz       : REAL              (* out - if peak is defined *)
          )                  : BOOLEAN;          (* out - peak is defined. *)
  (* Lookup requested peak size for this variable. *)
BEGIN
  IF Hash.KeyFind( varTable, vari) THEN
    Hash.GetData( varTable, peakSz);
    RETURN peakSz >= 0.0;
  END;
  RETURN FALSE;
END GetPeakInfoForVariable;


PROCEDURE GetPeakInfoForDataAndLock
          (     data         : SmooArrays.DataArray;    (* in *)
            VAR handle       : VStorage.MemHandle; (* out - holds peak info *)
            VAR info         : PeakInfo          (* out - peak info *)
          )                  : BOOLEAN;          (* out - peak info exists *)
  (* Internal procedure, to locate peak info for this data array, if any.
    On TRUE return, handle is locked. Caller is responsible to unlock when done.
  *)
BEGIN
  IF Hash.KeyFind( peakTable, data) THEN
    Hash.GetData( peakTable, handle);
    info := VStorage.LockMem( handle);
    IF info^.head.dataID # data THEN HALT END; (* corrupted structures *)
    RETURN TRUE;
  END;
  RETURN FALSE;
END GetPeakInfoForDataAndLock;


PROCEDURE ErasePeakInfo;
  (* Internal procedure. Erase the peak info that was just looked up. *)
  VAR
    peakHandle : VStorage.MemHandle;
    info : PeakInfo;
    byteSize : CARDINAL;
BEGIN
  Hash.GetData( peakTable, peakHandle);
  info := VStorage.LockMem( peakHandle);
  byteSize := info^.head.bytesUsed;
  VStorage.UnLockMem( peakHandle);
  VStorage.DeallocMem( peakHandle, byteSize);
  Hash.Delete( peakTable);
END ErasePeakInfo;



(* --- EXPORTED PROCEDURES ---- *)

PROCEDURE SetPeakSize
          ( VAR varname      : ARRAY OF CHAR;    (* in *)
                minimumPeak  : REAL              (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* This identifies the specified variable as one in which gross *)
  (* peak detection will be performed before display of smoothed graph. *)
  (* All peaks and troughs will be detected whose vertical distance from *)
  (* preceding trough or peak is at least nnn user units. *)
  VAR
    vari : SmooVariables.Variable;
BEGIN
  IF NOT SmooVariables.FindVariable( varname, vari) THEN
    PassError.MessageBox2( varname, " is not a variable name");
    RETURN FALSE;
  END;
  IF minimumPeak < 0.0 THEN
    PassError.MessageBox1(
        "Negative peak/trough detection value is not allowed");
    RETURN FALSE;
  END;
  RETURN SetPeakSizeForVariable( vari, minimumPeak);
END SetPeakSize;


PROCEDURE CancelPeakDetection
          ( VAR varname      : ARRAY OF CHAR     (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Undoes the effect of SetPeakSize for this variable. *)
  (* If no peak size is in effect, has no effect. *)
  VAR
    vari : SmooVariables.Variable;
    dumbool : BOOLEAN;
    pkSiz   : REAL;
BEGIN
  dumbool := SmooVariables.FindVariable( varname, vari) AND
             GetPeakInfoForVariable( vari, pkSiz) AND
             (pkSiz >= 0.0) AND        (* only reset peaksize if >= 0 *)
             SetPeakSizeForVariable( vari, -1.0);
  RETURN TRUE;
END CancelPeakDetection;


PROCEDURE LocatePeaks( VAR traceInfo : SmooGraphs.TraceInfo);
  (* Finds the peaks in the "result" array of the input trace, and summarize
    their locations and sizes in a peak list, which is retained internally.
    Param traceInfo is read only.

    Only finds peaks of transformed data (reduced and/or smoothed).
    Ignores untransformed data in graphs.

    Note: the tolerance level for peak detection will previously have
    been defined, and will be determinable via the variable name.
    **** Assumes (correctly??) that arrays only change by being erased.

  *)
  VAR
    arrayInfo : SmooArrays.ArrayInfo;
    oldPeakSz, peakSz    : REAL;
    peakInfo  : PeakInfo;
    peakIsDefined  : BOOLEAN;
    peakListHandle : VStorage.MemHandle;


  PROCEDURE BuildPeakList( VAR newPeakInfo : PeakInfo) : BOOLEAN;
    (* Analyze the data array, and build a new peak list describing it. *)

    VAR
      smoothedDataPointer : SmooArrays.ArrayDataPointer;
      boolArrayInfo       : SmooArrays.ArrayInfo;
      boolDataPointer     : SmooArrays.ArrayDataPointer;
      omitBool   : BOOLEAN;
      dataPoint1 : CARDINAL;   (* first usable index *)
      boolPoint1 : CARDINAL;   (* first DATA index with bool *)
      boolPointN : CARDINAL;   (* last DATA index with bool *)
      lagBool    : INTEGER;    (* DATA index at bool^[0] *)
      yy         : UnscaledDataPoint;
      indexIn    : CARDINAL;

    MODULE PeakCheck;
      (* This module carries the procedure ProcessPoint, and the static
        variables which it must maintain between invocations. *)
      IMPORT
        Numbers, Numbers2, SmooVariables, (* modules *)
        UnscaledDataPoint,      (* global type *)
        MaxDataRange,           (* global constant *)
        MaxNumPeaks,            (* global constant *)
        traceInfo,              (* in - param of LocatePeaks *)
        arrayInfo,              (* in - local var in LocatePeaks *)
        peakSz,                 (* in - local var in LocatePeaks *)
        newPeakInfo;            (* in^out - param of BuildPeakList. *)

      EXPORT FinalFakePeak, ProcessPoint, ProcessMissing;

      TYPE
        PeakDetectionResult = (noPeak, peakFound, noMoreRoom);

      VAR
        (* The following are initialized in local module init & not changed. *)
        heightMultiplier: REAL;        (* data LSBs per user unit. *)
        areaMultiplier  : REAL;
        dTol            : LONGINT;

        (* The following are initialized in local module init, but change. *)
        consecMissArea      : LONGINT;      (* area of consecutive miss pts *)
        missAreaSinceTrough : LONGINT;      (* not incl recent consec *)
        consecMissPoints      : CARDINAL;   (* # of consecutive miss pts *)
        missPointsSinceTrough : CARDINAL;   (* not incl recent consec *)
        prevPeakIndex         : CARDINAL;

        areaSinceTrough : LONGINT;
        overTheTop : BOOLEAN; (* TRUE = have already dropped below likely peak *)
        startingSection, firstPoint : BOOLEAN;

        (* The following variables record the measurements of a potential
          peak, and are referred to if the peak is proven definite.
          They don't need initialization.
        *)
        peakIndex  : CARDINAL;
        peakValue  : UnscaledDataPoint;
        areaToPeak : LONGINT;
        missAreaToPeak   : LONGINT;
        missPointsToPeak : CARDINAL;

        (* The following are init'd on the first call to ProcessPoint: *)
        yMax   : UnscaledDataPoint;    (* height of possible peak/trough. *)

        (* The following are set at the end of each call to ProcessPoint: *)
        yPrev  : UnscaledDataPoint;    (* value of prev non-missing point *)
        prevIndex : CARDINAL;          (* index of prev non-missing point *)


      PROCEDURE SaveThePastPeak;
        (* Used when each peak is confirmed, and after end of all data. *)
      BEGIN
        WITH newPeakInfo^ DO
          INC(head.nPeaks);
          WITH list[head.nPeaks] DO
            index   := peakIndex;
            missDur := FLOAT(missPointsToPeak) * arrayInfo.interval;
            duration:= FLOAT(peakIndex - prevPeakIndex) * arrayInfo.interval -
                       missDur;
            height  := FLOAT(peakValue) * heightMultiplier + arrayInfo.LoRange;
            missArea:= Numbers2.FloatLongInt( missAreaToPeak) * areaMultiplier +
                       missDur * arrayInfo.LoRange;
            area    := Numbers2.FloatLongInt( areaToPeak) * areaMultiplier +
                       duration * arrayInfo.LoRange;
          END;
        END; (* with newPeakInfo^ *)
        prevPeakIndex := peakIndex;
      END SaveThePastPeak;


      PROCEDURE PrevPointIsPeak;
      BEGIN
        peakIndex := prevIndex;
        peakValue := yPrev;
        areaToPeak       := areaSinceTrough - VAL(LONGINT, peakValue);
        missAreaToPeak   := missAreaSinceTrough;
        missPointsToPeak := missPointsSinceTrough;
      END PrevPointIsPeak;


      PROCEDURE FinalFakePeak();
        (* The last point of the curve is counted as a peak, so that the
          entire duration of the curve, and the entire area, are all
          included in the grand totals. Note: as with a normal peak
          trough, the final point is not included in duration and area.
          Neither are missing points which follow the final non-missing point
          included in any totals.

          However (1/28/95) note that proc SummarizePeaks actually does
          an adjustment for trapezoidal area, effectively using half of
          the beginning and ending peak height for each section.
        *)
      BEGIN
        PrevPointIsPeak;
        SaveThePastPeak;
      END FinalFakePeak;


      PROCEDURE ProcessPossiblePeak( dChange : LONGINT) : PeakDetectionResult;
        (* Called when a data point is encountered which is below the peak *)
        (* (after normalization of sense of peak/trough). Tests whether it *)
        (* is far enough below the peak to make it definite. If so, adds *)
        (* that peak to to the peak list, and re-normalizes for the search *)
        (* for the next peak. *)
      BEGIN
        (* not as high as the potential peak; did we just dip down? *)
        (**** Note that a flat peak is made to locate on its last point. *)
        IF NOT overTheTop THEN
          (* yes, just starting to fall from potential peak *)
          PrevPointIsPeak;
        END;
        IF dChange >= dTol THEN
          RETURN noPeak;     (* not a big enough drop yet to define peak. *)
        END;
        (* The fall is big enough to make the last peak/trough definite. *)
        (* We will save it, and make the current value into the new *)
        (* maximum one, in the opposite direction. *)

        (* Save the peak that is past. *)
        SaveThePastPeak;
        IF newPeakInfo^.head.nPeaks >= MaxNumPeaks THEN
          (* no more peaks permitted; array is full. *)
          RETURN noMoreRoom;
        END;
        areaSinceTrough       := areaSinceTrough       - areaToPeak;
        missAreaSinceTrough   := missAreaSinceTrough   - missAreaToPeak;
        missPointsSinceTrough := missPointsSinceTrough - missPointsToPeak;
        RETURN peakFound;
      END ProcessPossiblePeak;


      PROCEDURE ProcessPoint( indexIn  : CARDINAL;
                              yNow     : UnscaledDataPoint
                            )          : BOOLEAN;
        VAR
          peakNotTrough : BOOLEAN;
          dChange : LONGINT;
      BEGIN
        (* dChange is always positive in the direction of increasing the
          current (unfinished) peak, and negative in the direction of
          dropping below it (if it drops below it far enough, the peak will
          be confirmed, and we will switch to looking for the trough.)
        *)
        IF startingSection THEN
          (* Initially, yMax is the starting point of the curve, and
            dChange will always be negative, i.e. looking for a change
            large enough to form a peak/trough in either direction.

            **** The algorithm is a little limited, in that the initial
            ***   point is considered to be a peak or trough always. Thus
            ***   if it starts at 100, drops to 90, and then rises to peak
            ***   at 500, the 100 will be considered the trough. For now,
            ***   this is not a problem, but it is not ideal.
          *)
          IF firstPoint THEN
            firstPoint := FALSE;
            yMax := yNow;
          END;
          peakNotTrough := yNow < yMax;
          newPeakInfo^.head.startsWithPeak := peakNotTrough;
        END;
        dChange := VAL(LONGINT,yMax) - VAL(LONGINT, yNow);    (* assumes trough *)
        IF peakNotTrough THEN
          dChange := -dChange;
        ELSE
        END;
  
        IF dChange >= 0L THEN
          (* higher than the peak, so we are still climbing. *)
          overTheTop := FALSE;
          yMax := yNow;           (* new potential peak. *)
        ELSE
          CASE ProcessPossiblePeak( dChange) OF
              peakFound :
                (* We have recorded the past peak. Now the point that we *)
                (* are on becomes the next potential peak, of opposite sign. *)
                startingSection := FALSE;
                peakNotTrough := NOT peakNotTrough;
                overTheTop := FALSE;  (* need to start all over again! *)
                yMax := yNow;
            | noMoreRoom :
                (* no more peaks permitted; output array is full. *)
                RETURN FALSE;
            | noPeak :
                overTheTop := TRUE;
          END;
        END; (* if dChange *)
        INC( areaSinceTrough , yNow);
        yPrev := yNow;
        prevIndex := indexIn;
        missAreaSinceTrough := missAreaSinceTrough + consecMissArea;
        INC( missPointsSinceTrough, consecMissPoints);
        consecMissArea   := 0L;
        consecMissPoints := 0;
        RETURN TRUE;
      END ProcessPoint;


      PROCEDURE ProcessMissing( yNow : UnscaledDataPoint);
      BEGIN
        INC( consecMissArea, yNow);
        INC( consecMissPoints);
      END ProcessMissing;


    BEGIN (* module PeakCheck *)
      heightMultiplier := ( arrayInfo.HiRange-arrayInfo.LoRange) /
                          FLOAT(MaxDataRange);
      areaMultiplier   := heightMultiplier * arrayInfo.interval;
      dTol := -Numbers.R8ToL(peakSz / heightMultiplier + 0.5);

      prevPeakIndex  := 1; (* So that duration of first trough = 0. *)

      areaSinceTrough     := 0L;
      missAreaSinceTrough := 0L;
      consecMissArea      := 0L;

      missPointsSinceTrough  := 0;
      consecMissPoints       := 0;

      overTheTop      := FALSE;
      startingSection := TRUE;
      firstPoint      := TRUE;
    END PeakCheck; (* module *)


    PROCEDURE Release;
    BEGIN
      SmooArrays.ReleaseArrayData( traceInfo.result, FALSE (* not modified *));
      SmooArrays.ReleaseArrayData( traceInfo.boolReduced, FALSE );
    END Release;


    PROCEDURE Omission() : BOOLEAN;
    BEGIN
      RETURN (indexIn >= boolPoint1) AND (indexIn <= boolPointN ) AND
      ((boolDataPointer.pcards^[VAL(CARDINAL,VAL(INTEGER,indexIn)-lagBool)] # 0)
        = omitBool);
    END Omission;


  BEGIN (* procedure BuildPeakList *)
    IF NOT VStorage.DosAvail( SYSTEM.SIZE(newPeakInfo^)) THEN
      PassError.MemoryShortage("peak list", FALSE);
      newPeakInfo := NIL;
      RETURN FALSE;
    END;
    VStorage.DosAlloc( newPeakInfo, SYSTEM.SIZE(newPeakInfo^));
    WITH newPeakInfo^ DO
      head.nPeaks := 0;
      head.peakSize := peakSz;
      head.dataID := traceInfo.result;
      head.fileID := arrayInfo.fileID;
      head.checkMissing := traceInfo.useBool # SmooGraphs.IgnoreBool;
    END;

    SmooGraphs.InterpretBool( traceInfo, arrayInfo, boolArrayInfo, omitBool,
                              dataPoint1, boolPoint1, boolPointN, lagBool);
    SmooArrays.Get2ArrayPointers(
        traceInfo.result,      traceInfo.boolReduced,
        smoothedDataPointer,   boolDataPointer);

    (**** 9/97 Note that we don't total points at the beginning of the
      *** data array if they are missing because the bool array has a later
      *** start time. This is consistent with past and present practice of not
      *** totalling missing points at the end of the data array, but inconsistent
      *** with past and present practice of totalling missing points in midstream.
    *)
    FOR indexIn := dataPoint1 TO arrayInfo.nelems DO
      yy := smoothedDataPointer.pcards^[indexIn];
      IF Omission() THEN
        ProcessMissing( yy);
      ELSIF NOT ProcessPoint( indexIn, yy) THEN
        (* out of room in peak list. *)
        Release;
        RETURN TRUE;
      END;
    END;
    FinalFakePeak(); (* treat last point as peak/trough *)
    Release;
    RETURN TRUE;
  END BuildPeakList;


  PROCEDURE SavePeakList( VAR peakInfo : PeakInfo);
    (* copy as much of the peak list as is actually used, to EMS if avail *)
    (* and save the memory handle in the hash table. *)
    CONST
      ElemSizeInArray = (SYSTEM.SIZE( OnePeak)+1)  DIV 2 * 2;
      HeaderSize = (SYSTEM.SIZE(PeakInfoHeader)+1) DIV 2 * 2;
    VAR
      peakHandle : VStorage.MemHandle;
      bytesUsed  : CARDINAL;
  BEGIN
    WITH peakInfo^ DO
      bytesUsed := ElemSizeInArray * head.nPeaks + HeaderSize;
      head.bytesUsed := bytesUsed;
    END;
    IF VStorage.AllocMem( peakHandle, bytesUsed) THEN
      VStorage.WriteMem( peakHandle, 0, peakInfo, bytesUsed);
      Hash.Insert( peakTable, traceInfo.result, peakHandle);
    ELSE
      PassError.MemoryShortage("peak list", FALSE);
    END;
    VStorage.DosDealloc( peakInfo, SYSTEM.SIZE(peakInfo^));
  END SavePeakList;


  PROCEDURE Unlock;
  BEGIN
    VStorage.UnLockMem( peakListHandle);
  END Unlock;


BEGIN (* procedure LocatePeaks *)
  IF traceInfo.result = traceInfo.source THEN
    (* don't locate peaks for un-transformed data. *)
    RETURN;
  END;

  SmooArrays.GetArrayInfo( traceInfo.result, arrayInfo);
  peakIsDefined := GetPeakInfoForVariable( traceInfo.variID, peakSz);
  IF GetPeakInfoForDataAndLock( traceInfo.result, peakListHandle, peakInfo) THEN
    oldPeakSz := peakInfo^.head.peakSize;
    Unlock;
    (* Peak location has already been done; see whether peak size
      specification has changed.
    *)
    IF NOT peakIsDefined THEN
      (* this variable no longer has peaks measured, so delete peak info  *)
      ErasePeakInfo;
      RETURN;
    END;
    IF peakSz = oldPeakSz THEN
      (* No change needed, because if the data array had changed, it would
        have been erased, and if it were erased, the peak list associated
        with it would have been also (ErasePeakList called in SmooArrays.)
      *)
      RETURN;
    END;
    (* size of peaks desired has changed, so peak list must be refigured. *)
    ErasePeakInfo;
  ELSIF NOT peakIsDefined THEN
    RETURN;
  END;
  (* The peak list must be built (it does not now exist.) *)
  IF BuildPeakList(peakInfo) THEN
    SavePeakList( peakInfo);
  END;
END LocatePeaks;




PROCEDURE SummarizePeaks
          ( VAR graphname    : ARRAY OF CHAR;    (* in *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR timeCodeVar  : ARRAY OF CHAR;    (* in *)
                width, dec   : CARDINAL;         (* in - digits per number *)
                withLabels   : BOOLEAN           (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
    (* Measures all peaks and troughs for all variables in the *)
    (* specified graph for which peak detection has been defined. *)
    (* The results are appended to the file, with descriptive *)
    (* labels/headers if requested. (Note **** Labels actually always done) *)
    (* timeCodeVar is either empty, or is the name of a variable whose *)
    (* value will identify each peak and trough in addition to its location *)
    (* in the data array. *)


  VAR
    graph : SmooGraphs.Graph;
    nTraces, traceNum : CARDINAL;
    trace   : SmooGraphs.TraceInfo;
    peakInfo : PeakInfo;
    peakHandle : VStorage.MemHandle;
    peakFileDef : SmooFileDefs.FileDef;
    arrayInfo : SmooArrays.ArrayInfo;

    (* The following are used in identifying a peak or trough by *)
    (* the value of another variable, called the time code. *)
    timeCodeRequested : BOOLEAN;
    timeCodeVarID    : SmooVariables.Variable;
    timeCodeVarInfo  : SmooVariables.VariableInfo;
    timeCodeData     : SmooArrays.DataArray;
    timeCodeDataInfo : SmooArrays.ArrayInfo;
    timeCodeDataPtr  : SmooArrays.ArrayDataPointer;
    timeCodeMult     : REAL;    (* for reconverting time code for output *)


  PROCEDURE CheckTimeCodeRequest() : BOOLEAN;
    (* Sets global timeCodeRequested et al. *)
  BEGIN
    timeCodeRequested := M2Strings.Length(timeCodeVar) # 0;
    IF timeCodeRequested THEN
      IF NOT SmooVariables.FindVariable( timeCodeVar, timeCodeVarID) THEN
        PassError.MessageBox3( "Variable ", timeCodeVar, " does not exist");
        RETURN FALSE;
      END;
      SmooVariables.GetVariableInfo( timeCodeVarID, timeCodeVarInfo);
    END;
    RETURN TRUE;
  END CheckTimeCodeRequest;


  PROCEDURE GetTimeCodeData;
  BEGIN
    IF timeCodeRequested THEN
      IF SmooArrays.GetOrCreateArray( peakFileDef, timeCodeVarID,
                                      SmooArrays.NumArrayOnly, timeCodeData)
      THEN
        SmooArrays.GetArrayInfo(timeCodeData, timeCodeDataInfo);
        SmooArrays.GetArrayPointer( timeCodeData, timeCodeDataPtr,
                                    SmooArrays.NoLock);
        timeCodeMult := (timeCodeDataInfo.HiRange-timeCodeDataInfo.LoRange) /
                             FLOAT(MaxDataRange);
      ELSE
          PassError.MessageBox1(
            "Could not find time code data for SUMMARIZE command");
        timeCodeRequested := FALSE;
      END;
    END;
  END GetTimeCodeData;


  PROCEDURE WriteTextHeading1;
    (**** This can be combined with WriteTextHeading after EMS is improved *)
    (***  to permit read/write during lock. (composelabel uses getelmt.) *)
    VAR
      idString : ARRAY [0..100] OF CHAR;
  BEGIN
    SmooLabel.ComposeLabel( idString, SmooLabel.CleanLabel, graph, traceNum,
                            FALSE,FALSE,FALSE);
    StrEdit.CrunchBlanks( idString);
    TextOut.StringOut( idString); TextOut.NewLine;
  END WriteTextHeading1;


  PROCEDURE WriteTextHeading;
    VAR
      heading : ARRAY [0..200] OF CHAR;
      len     : CARDINAL;

    PROCEDURE FloatHeading( str : ARRAY OF CHAR);
      (* Try to right-justify the column header in the output column. *)
      VAR
        colHead : ARRAY [0..40] OF CHAR;
    BEGIN
      M2Strings.Assign( str, colHead);
      StrEdit.RightJustify( colHead, width);
      StrEdit.Append( heading, colHead);
    END FloatHeading;

  BEGIN
    WITH peakInfo^ DO
      TextOut.StringOut("Specified peak limit: ");
      TextOut.FloatOut( head.peakSize);TextOut.NewLine;
      TextOut.StringOut(" N of peaks+troughs found: ");
      TextOut.CardOut( head.nPeaks); TextOut.NewLine;
      TextOut.StringOut(" Starting with first data point, treated as a ");
      IF head.startsWithPeak THEN
        TextOut.StringOut( "peak.");
      ELSE
        TextOut.StringOut( "trough.");
      END;
      TextOut.NewLine;
      heading   := " Count Point";
      FloatHeading(" Time");
      FloatHeading(" Duration");
      FloatHeading(" Height");
      FloatHeading(" Area");
      IF head.checkMissing THEN
        FloatHeading(" MissDur");
        FloatHeading(" MissArea");
      END;

      IF timeCodeRequested THEN
        FloatHeading( timeCodeVarInfo.name);
      END;
      TextOut.StringOut( heading);
      TextOut.NewLine;
    END; (* with peakInfo^ *)
  END WriteTextHeading;


  PROCEDURE WritePeakList;
    VAR
      timeOfEvent      : REAL;     (* cumulative sum of peak durations. *)
      timeCodeIndex    : CARDINAL; (* proportional to timeOfEvent. *)
      peakNum          : CARDINAL;

      (* The following are used to adjust from the measurements of
        LocatePeaks, which counts the first point but not the last point
        of each section (so usually counts the duration and area of the
        first section as zero). Instead, we want to split both the area
        and the duration of each peak or trough point between the preceding
        and the following sections (a trapezoidal area computation).
      *)
      adjustArea       : REAL;
      adjustDuration   : REAL;
      prevHeight       : REAL;
  BEGIN
    WITH peakInfo^ DO
      prevHeight := 0.0;
      FOR peakNum := 1 TO head.nPeaks DO
        IF Break2.BreakHasHappened THEN
          TextOut.StringOut( "**** Output interrupted by user ****");
          TextOut.NewLine;
          RETURN;
        END;
        WITH list[peakNum] DO
          (* Just as in graphing, we assume the first point is at time .5 *)
          timeOfEvent := (FLOAT(index)-0.5) * arrayInfo.interval;
          IF peakNum = 1 THEN
            adjustDuration := + arrayInfo.interval * 0.5;
          ELSIF peakNum = head.nPeaks THEN
            adjustDuration := - arrayInfo.interval * 0.5;
          ELSE
            adjustDuration := 0.0;
          END;
          adjustArea := (height-prevHeight) * arrayInfo.interval * 0.5;
          prevHeight := height;

          TextOut.CardOut( peakNum); TextOut.CardOut( index);
          TextOut.FloatOut( timeOfEvent );
          TextOut.FloatOut( duration + adjustDuration);
          TextOut.FloatOut( height);
          TextOut.FloatOut( area + adjustArea);
          IF head.checkMissing THEN
            TextOut.FloatOut( missDur);
            TextOut.FloatOut( missArea);
          END;
          IF timeCodeRequested THEN
            timeCodeIndex := 1+
                VAL(CARDINAL, TRUNC(timeOfEvent / timeCodeDataInfo.interval));
            TextOut.FloatOut( FLOAT(timeCodeDataPtr.pcards^[timeCodeIndex]) *
                    timeCodeMult + timeCodeDataInfo.LoRange
                    );
          END;
          TextOut.NewLine;
        END;
      END; (* for peakNum *)
      TextOut.NewLine;
    END; (* with peakInfo^ *)
  END WritePeakList;


BEGIN (* procedure SummarizePeaks *)
  (* Look up the graph *)
  IF NOT SmooGraphs.FindGraph( graphname, graph) THEN
    PassError.MessageBox2( graphname, " is not the name of a graph");
    RETURN FALSE;
  END;

  nTraces := SmooGraphs.NumberTracesInGraph( graph);
  IF nTraces = 0 THEN
    PassError.MessageBox2( graphname, " has no traces");
    RETURN FALSE;
  END;
  IF NOT SmooGraphs.FetchGraph( graph) THEN
    PassError.MessageBox2( graphname,
                           " is not complete, so can't be summarized");
    RETURN FALSE;
  END;

  (* Look up time code variable if any, and look up and open the file *)
  IF NOT CheckTimeCodeRequest() OR
     NOT TextOut.SetFixedFormat( width, dec) OR
     NOT TextOut.OpenFile( filename)
  THEN
    RETURN FALSE;
  END;
  PassReport.FullHeading( 0, "   Smooth summary of peaks and troughs");
  (* look up each trace in turn, seeing if peak is defined for it. *)
  FOR traceNum := 1 TO nTraces DO
    IF NOT Break2.BreakHasHappened THEN
      SmooGraphs.GetTraceInfo( graph, traceNum, trace);
      IF GetPeakInfoForDataAndLock( trace.result, peakHandle, peakInfo) THEN
        SmooArrays.GetArrayInfo( peakInfo^.head.dataID, arrayInfo);
        peakFileDef := peakInfo^.head.fileID;
        VStorage.UnLockMem( peakHandle);

        (* Peaks are defined; locate time code data if needed & available. *)
        (* Use the time code data for the same input file. *)
        GetTimeCodeData;   (* Can't have lock before this call *)

        WriteTextHeading1; (* 1/95: still can't have lock when this is called *)
        peakInfo := VStorage.LockMem( peakHandle);
        WriteTextHeading;
        WritePeakList;
        VStorage.UnLockMem( peakHandle);

        IF timeCodeRequested THEN
          SmooArrays.ReleaseArrayData( timeCodeData, FALSE (*unchanged*) );
        END;
      END;
    END; (* if NOT *)
  END; (* for traceNum *)
  TextOut.CloseFile;
  RETURN TRUE;
END SummarizePeaks;



VAR     (* initialized below in Prepare.., used in Get..  *)
  retrievePeakHandle : VStorage.MemHandle;
  nextPeakToRetrieve : CARDINAL;
  peakIsNext      : BOOLEAN;

PROCEDURE PrepareToRetrievePeaks
          (     data         : SmooArrays.DataArray         (* in *)
          )                  : BOOLEAN;          (* success/failure. *)
  (* indicates which data array will be referred to by GetIndexOfNextPeak. *)
  VAR
    info : PeakInfo;
BEGIN
  IF GetPeakInfoForDataAndLock( data, retrievePeakHandle, info) THEN
    nextPeakToRetrieve := 1;
    peakIsNext := info^.head.startsWithPeak;
    VStorage.UnLockMem( retrievePeakHandle);
    RETURN TRUE;
  END;
  RETURN FALSE;
END PrepareToRetrievePeaks;


PROCEDURE GetIndexOfNextPeak
          ( VAR index        : CARDINAL;         (* out *)
            VAR isTruePeak   : BOOLEAN           (* out *)
          )                  : BOOLEAN;          (* success/failure. *)
  (* Retrieve the location, in the data array, of the next peak or trough. *)
  (* The data array is the one referred to by Prepare to RetrievePeaks. *)
  (* "isTruePeak" says whether this peak is a Peak, or actually a Trough. *)
  VAR
    info : PeakInfo;
    ok : BOOLEAN;
BEGIN
  info := VStorage.LockMem( retrievePeakHandle);
  WITH info^ DO
    ok := head.nPeaks >= nextPeakToRetrieve;
    IF ok THEN;
      index := list[nextPeakToRetrieve].index;
      isTruePeak := peakIsNext;
      peakIsNext := NOT peakIsNext;
      INC(nextPeakToRetrieve);
    END;
  END;
  VStorage.UnLockMem( retrievePeakHandle);
  RETURN ok;
END GetIndexOfNextPeak;


PROCEDURE ErasePeakList( data : SmooArrays.DataArray);      (* in *)
  (* Any peak list associated with this data array will be disposed of. *)
  (* Note; this is called when the data array is erased, which happens *)
  (* when the variable or the file is erased. *)
BEGIN
  IF Hash.KeyFind( peakTable, data) THEN
    ErasePeakInfo;
  END;
END ErasePeakList;


PROCEDURE DisposeHashTables;
  (* dispose of memory taken up by the hash tables; run on overlay exit. *)
BEGIN
  Hash.Dispose( peakTable );
  Hash.Dispose( varTable );
END DisposeHashTables;


BEGIN  (* module SmooPeaks *)
  Hash.Define( peakTable, 15, SYSTEM.SIZE(PeakInfo));
  Hash.Define( varTable, 5, SYSTEM.SIZE(REAL));
  (* Get rid of the hash tables above when the overlay exits. *)
  RTSMain.InstallTermProc( DisposeHashTables );
END SmooPeaks. (* implementation module *)
(* CRC = 59496; 97 09 02 15 33 10 *)
