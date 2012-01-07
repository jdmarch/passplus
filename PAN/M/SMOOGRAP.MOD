IMPLEMENTATION MODULE SmooGraphs;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  September 5, 1997 10:00 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:
  Maintain named graph specifications, as part of the Smooth
  identifier list. A graph consists of a number of traces, to be
  displayed on one set of axes. Several graphs might be displayed
  at one time, on non-overlapping axes (see module SmooDisplay).

Revision History:
  May 14-15, 1987 - first draft in progress.
  May 17-18, 1987 - add FetchGraph.
  May 27, 1987 - FetchGraph RETURNS prematurely.
  May 30, 1987 - fix RemoveArrayFromGraphs/DisposeTraceArrays/EraseArray loop.
    EraseGraph didn't SmoothIdentErase. AddTrace didn't initialz residuals.
  May 31, 1987 - new FindGraph; change FetchGraph parameters.
    use ErrorBox2 in GetOrCreateGraph, also change error flow there.
  June 1, 1987 - EraseGraph should delete all traces, not dispose list.
   add RemoveTransformFromGraphs.
  June 9, 1987 - add TraceInfo.mark, FetchGraph.markVar
     *** Later, have other mark info?
  July 21, 1987 - modify FetchGraph, RemoveTransform, & RemoveArray to use
    GetElmt & ListReplace instead of GetElmtAdr, so EMS storage use
    for GenLists does not fail.
  September 24, 1987 - cleaning up per m2check.
  December 3, 1988 - in FetchGraph, call LocatePeaks for transformed data.
  December 21, 1988 - For JPI, define Graph= ADDRESS; was = GenList.
  February 16, 1990 - mbc.  And now, back to GenList for Logitech.  Note
    Logitech does not allow type coercion for dereferenced pointers.
  March 20, 1990 - in EraseGraph: can't DeleteList when empty, PMI restriction
  November 19, 1991 - enhance RemoveTransformFromGraphs to delete all smooths.
    Remove JPI commented-out code.
  December 14-15, 1992 - plug leaks: in EraseGraph, DisposeList instead of just
    deleting elements; also new GraphTermProc.
  April 7, 1993 - replace SmooErrors with PassError and HALT;
  March 15,19, 1994 - Change implementation to more standard way: instead of
    (in effect) Graph = GenList, we now have Graph = POINTER TO RECORD
    which includes GenList (and, at present, nothing else). This simplifies
    some procs, and also fixes a bug: when graph ident is "Erased" and then
    redefined, the previous value of (hidden type) Graph became worthless,
    but it might still be in use in a display list.
    Qualify imports, consolidate some code.
   March 22, 1994 - new type ExactVariable. In type TraceInfo, replace mark
    with markData, and add new element missData. Remove mark param from
    proc FetchGraph. Change call to CalcTransform (requires missData
    param now).
  March 23, 1994 - improve error messages in FetchGraph. Check that
    missing data array is compatible with actual data array.
  March 24, 1994 - when comparing intervals between data and missing arrays,
    allow some tolerance. Also permit missing array to be smaller than data
    array (already was ok if larger).
  January 19-24, 1995 - CalcTransform no longer takes missing data param.
    (this is used only in actual graphing now; interpolation is done in
    formulas now). In error msg, switch to "variable.file" format.
    Simplify FetchGraph, and make its interval consistency checking
    more consistent (before, wasn't always checked).
    Only LocatePeaks for smoothed (not raw) data.
    Pass missing data array to LocatePeaks also.
    When calling GetOrCreateArray, use new param ArrayOnly to prevent
    attempts to graph a constant.
  February 12, 1996 - use NumArrayOnly instead of ArrayOnly.
  March 16, 1996 - export GraphTermProc for better control over order.
  April 14, 1996 - adapt to change in NewSmoothIdent params.
  April 20, 1996 - replace GraphTermProc with ForgetAllGraphs.
  May 2-3, 1996 - new proc GetGraphName. Modify nomenclature of
    ExactVariable --> ExactVariableData, incorporating new
    SmooQualify.ExactVariable.
  May 10-11, 1996 - change missData to boolData, and useMiss to useBool,
    with type BoolTraceEnum. Permit bool variable whose interval matches
    the raw data; in this case, reduce it to match the transformed data
    if necessary.
  May 18, 1996 - bool not working when more reduced data than bool data,
    because proc InterpetBool was passing back info for non-reduced trace
    rather than reduced trace.
  September 2-5, 1997 - Add parameters to proc InterpretBool to support
    bool and data arrays having different starting times. We no longer
    need the omitMiss parameter.
    Adapt to new params for CalculateReduction.
*)

IMPORT SYSTEM, RTSMain;

(* Repertoire modules: *)
IMPORT GenLists, M2Strings;
IMPORT StrEdit2, PassError;

(* Smooth modules: *)
IMPORT SmooTransforms, SmooArrays, SmooCalTransform, SmooIdent, SmooPeaks,
  SmooVariables, SmooFileDefs;

CONST
  IntervalTolerance = 1.0E-5;
  ElementSize = SYSTEM.SIZE( CARDINAL);          (**** should be imported *)
  MaxCardFloat = 65535.0;   (**** for range conversion of array data *)

TYPE
  GraphRecord =
    RECORD
      name : SmooIdent.IdentType;
      list : GenLists.GenList;
    END;
  Graph = POINTER TO GraphRecord;
CONST
  GraphIDSize = SYSTEM.SIZE( GraphRecord);

PROCEDURE NulEraseProc( name : ARRAY OF CHAR);
  (* internal to GetOrCreateGraph, but must be at global level. *)
BEGIN
  HALT; (* Contradiction. graph exists and does not! *)
END NulEraseProc;


PROCEDURE ZapData( VAR data : SmooArrays.DataArray);
BEGIN
  data := SmooArrays.NoDataArray;
END ZapData;


PROCEDURE DataZapped( data : SmooArrays.DataArray) : BOOLEAN;
BEGIN
  RETURN data = SmooArrays.NoDataArray;
END DataZapped;


PROCEDURE FindGraph
          (     name         : ARRAY OF CHAR;     (* in *)
            VAR graf         : Graph              (* out *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Locate graph of given name. Does not ensure all traces are defined. *)
BEGIN RETURN SmooIdent.SmoothFind( name, SmooIdent.GraphIDCode,
                                   GraphIDSize, graf);
END FindGraph;


PROCEDURE GetGraphName
          (     graf         : Graph;             (* in*)
            VAR name         : ARRAY OF CHAR      (* out *)
          );
  (* Return the name of the specified graph. *)
BEGIN
  M2Strings.Assign( graf^.name, name);
END GetGraphName;


PROCEDURE GetOrCreateGraph( name : ARRAY OF CHAR;           (* in *)
                            VAR graf : Graph)               (* out *)
                          : BOOLEAN;              (* out - success/failure *)
  (* Locate and return the graph of given name. Create if nonexistent. *)
  (* Note: in this implementation, the IdentList holds a Graph, which *)
  (* is actually just a pointer. *)
  VAR
    info : GraphRecord;
BEGIN
  IF NOT FindGraph( name, graf)  THEN
    M2Strings.Assign( name, info.name);
    GenLists.NewList(info.list);
    (* graph identifier is not now actively defined. Can it be defined? *)
    IF NOT (SmooIdent.NewSmoothIdent( name, SmooIdent.GraphIDCode, "graph",
                                      info, NulEraseProc)
            AND  FindGraph( name, graf)
           )
    THEN
      GenLists.DisposeList( info.list);
      RETURN FALSE;
    END;
  END;
  RETURN TRUE;
END GetOrCreateGraph;


PROCEDURE AddTraceToGraph
          (     graf         : Graph;          (* in *)
                info         : TraceInfo       (* in *)
          )                  : BOOLEAN;        (* out - success/failure *)
  (* Add one trace to graph definition. *)
BEGIN
  ZapData( info.source);      (* indicate data not yet located. *)
  ZapData( info.result);      (* indicate transform not yet done. *)
  ZapData( info.residuals);
  ZapData( info.boolData.dataArr);
  ZapData( info.boolReduced);
  (* note - no error handler yet. ****)
  GenLists.ListInsert( info, 0, graf^.list, 9999);
  RETURN TRUE;
END AddTraceToGraph;



PROCEDURE GetTraceInfo( graf : Graph;               (* in *)
                        tracenum : CARDINAL;        (* in *)
                        VAR info : TraceInfo);      (* out *)
  (* return the specifications of this graph. *)
  VAR
    typeCode : CARDINAL;     (* dummy *)
BEGIN
  GenLists.GetElmt(graf^.list, tracenum, info, typeCode);
END GetTraceInfo;


PROCEDURE ReplaceTraceInfo
          (     graf         : Graph;            (* in *)
                tracenum     : CARDINAL;         (* in *)
            VAR info         : TraceInfo         (* in *)
          );
  (* Internal: replace the specifications of this graph. *)
BEGIN
  GenLists.ListReplace( info, 0, graf^.list, tracenum);
END ReplaceTraceInfo;


PROCEDURE InterpretBool
          ( VAR traceInfo : TraceInfo;           (* in/out *)
            VAR arrayInfoForTrace  : SmooArrays.ArrayInfo; (* in/out-NB nelems *)
            VAR boolInfo  : SmooArrays.ArrayInfo;   (* out *)
            VAR omitBool  : BOOLEAN;     (* out - omit true points? (vs only) *)
            VAR dataPoint1 : CARDINAL;   (* out - first usable index *)
            VAR boolPoint1 : CARDINAL;   (* out - first DATA index with bool *)
            VAR boolPointN : CARDINAL;   (* out - last DATA index with bool *)
            VAR lagBool : INTEGER        (* out - DATA index at bool^[0] *)
          );
  (* interpret the field traceInfo.useBool, and set boolInfo accordingly.
    (will force traceInfo.boolData.dataArr to NoDataArray if appropriate.)
    Also sets dataPoint1 and boolPoint1 (normally each is 1, but will
    be adjusted if the data and bool arrays don't have the same starting
    time (nLagBool will be nonzero), and may also adjust
    arrayInfoForTrace.nelems and boolInfo.nelems if appropriate.

    Oddities:
     - dataPoint1 will be the index of the first useful data point.
     - boolPoint1 will be the index IN DATA ARRAY which corresponds to the
       first useful bool point.
     - boolPointN will be the index IN DATA ARRAY which corresponds to the
       last useful bool point.
     - arrayInfoForTrace.nelems may be decreased if data tail is missing.
     - boolInfo.nelems will not be useful; not as precise as boolPointN.
  *)
  VAR
    lagBoolLong : LONGINT;
    omitMiss : BOOLEAN;
BEGIN
  (* set default values of output params *)
  omitBool := FALSE;
  omitMiss := FALSE;
  dataPoint1 := 1;
  boolPoint1 := 1;
  boolPointN := 0;
  lagBool := 0;
  IF traceInfo.boolReduced = SmooArrays.NoDataArray THEN
    RETURN;
  END;
  CASE traceInfo.useBool OF
      IgnoreBool:   RETURN;
    | OmitBool:     omitBool := TRUE;
    | OmitBoolPlus: omitBool := TRUE;
                    omitMiss := TRUE;
    | OnlyBool:     omitMiss := TRUE;
    | OnlyBoolPlus:
  END; (* case  *)
  SmooArrays.GetArrayInfo( traceInfo.boolReduced, boolInfo);
  (* difference of 2 non-negatives, so can't overflow: *)
  lagBoolLong := SmooArrays.LagCount( boolInfo) -
                 SmooArrays.LagCount( arrayInfoForTrace);
  IF lagBoolLong # 0L THEN
    IF (lagBoolLong >= VAL(LONGINT, arrayInfoForTrace.nelems) ) OR
       (lagBoolLong <= - VAL(LONGINT, boolInfo.nelems))
    THEN
      (* no overlap between the data and bool arrays *)
      boolInfo.nelems := 0;
      traceInfo.boolReduced := SmooArrays.NoDataArray;
    ELSE
      lagBool := VAL(INTEGER, lagBoolLong);
    END;
    (* adjust starting indices (both relative to data array), to bypass
      irrelevant points at beginning of either array *)
    IF lagBool > 0 THEN
      boolPoint1 := lagBool + 1;
      IF omitMiss THEN
        dataPoint1 := boolPoint1;
      END;
    END;
  END; (* if lagBoolLong *)
  (* adjust to bypass irrelevant points at end of either array. *)
  boolPointN := VAL(CARDINAL, VAL(INTEGER, boolInfo.nelems) + lagBool);
  IF boolPointN > arrayInfoForTrace.nelems THEN
    boolPointN := arrayInfoForTrace.nelems;
  ELSIF omitMiss AND (boolPointN < arrayInfoForTrace.nelems) THEN
    arrayInfoForTrace.nelems := boolPointN;
  END;
END InterpretBool;


PROCEDURE FetchData( VAR exactVar : ExactVariableData) : BOOLEAN;
  (* For a particular exact variable (variable & file), be sure that
     the data arrays exist. If not, return false.
  *)
BEGIN
  ZapData( exactVar.dataArr);
  IF exactVar.var.variID = SmooVariables.NoVariable THEN
    RETURN TRUE;             (* ok as is. *)
  END;
  RETURN SmooArrays.GetOrCreateArray( exactVar.var.fileID, exactVar.var.variID,
                                      SmooArrays.NumArrayOnly,
                                      exactVar.dataArr);
END FetchData;



PROCEDURE FetchGraph( graf : Graph) : BOOLEAN;
  (* Be sure that all data arrays exist for this graph. *)
  VAR
    trInfo    : TraceInfo;
    i       : CARDINAL;
    nTraces : CARDINAL;

  PROCEDURE GetDataArray() : BOOLEAN;
    (* If false, then trInfo.source and trInfo.result will equal NoDataArray. *)
  BEGIN
    IF NOT DataZapped( trInfo.result) THEN
      (* We know source exists too.
        (If source data were changed, it would first have been erased,
        and so the result data would have been erased too;
        this ensures consistency. See RemoveArrayFromGraphs.)
      *)
      RETURN TRUE;
    END;
    IF  SmooArrays.GetOrCreateArray( trInfo.fileID, trInfo.variID,
                                     SmooArrays.NumArrayOnly, trInfo.source)
    AND SmooCalTransform.CalcTransform( trInfo.source, trInfo.trans,
                                        trInfo.result, trInfo.residuals)
    THEN
      RETURN TRUE;
    END;
    ZapData( trInfo.source);
    ZapData( trInfo.result);
    RETURN FALSE;
  END GetDataArray;


  PROCEDURE GetBoolArray() : BOOLEAN;
    (* similar to the top of GetDataArray; see comments there. *)
  BEGIN
    IF NOT DataZapped( trInfo.boolReduced) THEN
      RETURN TRUE;
    END;
    RETURN FetchData( trInfo.boolData);
  END GetBoolArray;


  PROCEDURE BoolIntervalMatches() : BOOLEAN;
    VAR
      boolInfo, newBoolInfo, sourceInfo, resultInfo : SmooArrays.ArrayInfo;
      ptrIn, ptrOut : SmooArrays.ArrayDataPointer;
      ratio : REAL;
      firstWidth, reduceWidth, cutoff, ii : CARDINAL;

    PROCEDURE Equal( x, y : REAL) : BOOLEAN;
    BEGIN
      RETURN ABS( x/y - 1.0) < IntervalTolerance;
    END Equal;

    PROCEDURE MatchesBoolInterval( VAR info : SmooArrays.ArrayInfo) : BOOLEAN;
    BEGIN
      RETURN Equal( info.interval, boolInfo.interval);
    END MatchesBoolInterval;

  BEGIN
    IF DataZapped( trInfo.boolData.dataArr) THEN
      RETURN FALSE;
    END;
    IF NOT DataZapped( trInfo.boolReduced) THEN
      RETURN TRUE;
    END;
    SmooArrays.GetArrayInfo( trInfo.boolData.dataArr, boolInfo);
    SmooArrays.GetArrayInfo( trInfo.result, resultInfo);
    IF MatchesBoolInterval( resultInfo) THEN
      trInfo.boolReduced := trInfo.boolData.dataArr;
      RETURN TRUE;
    END;
    SmooArrays.GetArrayInfo( trInfo.source, sourceInfo);
    IF NOT MatchesBoolInterval( sourceInfo) THEN
      RETURN FALSE;
    END;
    (* source, but not result, matches bool interval; adjust bool *)
    ratio := resultInfo.interval / sourceInfo.interval;
    reduceWidth := TRUNC( ratio + 0.5);
    IF NOT Equal( FLOAT(reduceWidth), ratio) THEN
      RETURN FALSE; (**** This should never occur. Use HALT after testing *)
    END;
    (**** How to reduce the bool variable is somewhat arbitrary. Most
      ***  often, it will hold a "missing data" variable, and the raw data
      ***  will have been interpolated for those points. If more than half
      ***  the points were missing (or REM, or whatever), then we consider
      ***  the reduced point to be also thus. If half or fewer were
      ***  missing (REM), we leave the reduced point unmarked. *)
    newBoolInfo := boolInfo;
    newBoolInfo.varID := SmooVariables.NoVariable;
    newBoolInfo.saveStatus := SmooArrays.SSVar;
    SmooCalTransform.PresizeReduction( reduceWidth, 1,
                                       boolInfo, newBoolInfo, firstWidth);
    IF NOT Equal(newBoolInfo.interval, resultInfo.interval)  THEN
      RETURN FALSE; (**** This should never occur. Use HALT after testing *)
    END;
    SmooArrays.GetArrayPointer( trInfo.boolData.dataArr, ptrIn,
                                SmooArrays.Lock);
    SmooCalTransform.CalculateReduction( ptrIn.pcards, reduceWidth, 1,
                                         boolInfo, newBoolInfo, firstWidth,
                                         TRUE, ptrOut.pcards);
    SmooArrays.ReleaseArrayData( trInfo.boolData.dataArr, FALSE);
    cutoff := TRUNC( MaxCardFloat * 0.5 / newBoolInfo.HiRange + 1.5);
    FOR ii := 1 TO newBoolInfo.nelems DO
      IF ptrOut.pcards^[ii] <= cutoff THEN
        ptrOut.pcards^[ii] := 0;
      END;
    END;
    SmooArrays.EnlistArray( ptrOut, newBoolInfo, trInfo.boolReduced);
    RETURN TRUE;
  END BoolIntervalMatches;


  PROCEDURE DataError;
    (* assumes that trInfo.variID and trInfo.fileID are set correctly. *)
    VAR
      varInfo : SmooVariables.VariableInfo;
      fileInfo: SmooFileDefs.FileDefInfo;
      erms : ARRAY [0..200] OF CHAR;
  BEGIN
    SmooVariables.GetVariableInfo( trInfo.variID, varInfo);
    SmooFileDefs.GetFileDefInfo(   trInfo.fileID, fileInfo);
    StrEdit2.Concat4( "Can't create graph ",  graf^.name,   ", with variable ",
             varInfo.name, erms);
    PassError.MessageBox3( erms, ".", fileInfo.name);
  END DataError; (* procedure *)


BEGIN (* procedure FetchGraph *)
  (**** FetchGraph revision 5/96 done in haste with considerable flailing
   ***  and likely redundancy. Need to re-work to be cleaner. *)
  nTraces :=  NumberTracesInGraph( graf);
  IF nTraces = 0 THEN
    PassError.MessageBox1( "You can't display or use an erased graph");
    RETURN FALSE;
  END;
  FOR i := 1 TO nTraces DO
    GetTraceInfo( graf, i, trInfo);
    (* Ensure that mark, missing, source, and transformed data exist. *)
    IF FetchData( trInfo.markData) AND
       GetBoolArray() AND
       GetDataArray()
    THEN
      IF NOT BoolIntervalMatches() THEN
        trInfo.useBool := IgnoreBool;
        ZapData( trInfo.boolData.dataArr);
        ZapData( trInfo.boolReduced);
      END;
      ReplaceTraceInfo( graf, i, trInfo);
      SmooPeaks.LocatePeaks( trInfo);
    ELSE
      DataError;
      DisposeTraceArrays( trInfo);
      ReplaceTraceInfo( graf, i, trInfo);
      RETURN FALSE;
    END;
  END; (* for i *)
  RETURN TRUE;
END FetchGraph;



PROCEDURE FindNextGraph( VAR FromStart : BOOLEAN;     (* in/out *)
                         VAR graf : Graph)            (* out *)
                       : BOOLEAN;          (* out - success/failure *)
  (* If FromStart, starts search for next graph at start *)
  (* of list; else resumes search after last one found. Always sets *)
  (* FromStart to FALSE. Returns TRUE, and sets graf, if found. *)
BEGIN
  RETURN SmooIdent.SmoothFindNext( FromStart, SmooIdent.GraphIDCode,
                                   GraphIDSize, graf);
END FindNextGraph;


PROCEDURE NumberTracesInGraph( graf : Graph) : CARDINAL;
  (* returns number of traces in this graph. *)
  VAR
    list : GenLists.GenList;
BEGIN
  list := graf^.list;
  IF GenLists.Initialized( list) THEN
    RETURN GenLists.ListLength( list);
  ELSE
    RETURN 0;
  END;
END NumberTracesInGraph;


PROCEDURE DisposeTraceArrays( VAR info : TraceInfo); (* in/out *)
  (* internal procedure; dispose of the private arrays of this trace. *)
  (* Resets all 3 pointers in the trace info array to NoDataArray *)
BEGIN
  WITH info DO
    (* if result = source, then no transform exists, so no private arrays. *)
    IF source = result THEN
      ZapData( result);
      ZapData( residuals);             (* redundant *)
    ELSE
      (* Note - EraseArray will be able to identify them as private *)
      (* because varID = NoVariable. *)
      SmooArrays.EraseArray( result);
      SmooArrays.EraseArray( residuals);
    END;
    ZapData( source);
    IF boolReduced = boolData.dataArr THEN
      ZapData( boolReduced);
    ELSE
      SmooArrays.EraseArray( boolReduced);
    END;
    ZapData( boolData.dataArr);        (*********  ???????????????? *)
  END; (* with info *)
END DisposeTraceArrays;


PROCEDURE DisposeAssocData( graf : Graph);
  (* local proc. Must not change identlist's location. *)
  VAR
    i,n    : CARDINAL;
    info : TraceInfo;
BEGIN
  n := NumberTracesInGraph( graf);
  FOR i := 1 TO n DO
    GetTraceInfo( graf, i, info);
    DisposeTraceArrays( info);
  END;
  GenLists.DisposeList( graf^.list);
END DisposeAssocData;


PROCEDURE EraseGraph( name : ARRAY OF CHAR);        (* in *)
  (* dispose of the graph by name. *)
  VAR
    graf : Graph;
BEGIN
  IF FindGraph( name, graf) THEN
    SmooIdent.SmoothIdentErase;
    DisposeAssocData( graf);
  END;
END EraseGraph;


PROCEDURE ForgetAllGraphs;
  (* fully dispose of all graphs. *)
BEGIN
  SmooIdent.SmoothIdentForgetType(
      SmooIdent.GraphIDCode, GraphIDSize,
      SmooIdent.AddrProc(DisposeAssocData));  (**** COERCE procvar *)
END ForgetAllGraphs;



PROCEDURE RemoveArrayFromGraphs( data : SmooArrays.DataArray);
  (* remove this data from all traces which use it, in all graphs. *)
  (* Note: the trace is not removed, so that if the variable is redefined, *)
  (* the graph can be accessed without redefinition. *)
  VAR
    fromStart : BOOLEAN;
    graf      : Graph;
    trace     : CARDINAL;
    info      : TraceInfo;
BEGIN
  (* **** Note this is inefficiently, but cleanly, coded. *)
  fromStart := TRUE;
  WHILE FindNextGraph( fromStart, graf) DO
    FOR trace := 1 TO NumberTracesInGraph( graf)  DO
      GetTraceInfo( graf, trace, info);
      IF (info.source = data) OR (info.boolData.dataArr = data) THEN
        DisposeTraceArrays( info); (* makes ptrs NIL. *)
        ReplaceTraceInfo( graf, trace, info);
      END;
    END;
  END; (* while FindNextGraph *)
END RemoveArrayFromGraphs;


PROCEDURE RemoveTransformFromGraphs( tranID : SmooTransforms.Transform);
  (* remove all private traces made with this transform, from all graphs. *)
  (* If tranID = NoTransform, delete all transforms from all graphs. *)
  VAR
    fromStart : BOOLEAN;
    graf      : Graph;
    trace     : CARDINAL;
    info      : TraceInfo;
BEGIN
  fromStart := TRUE;
  WHILE FindNextGraph( fromStart, graf) DO
    FOR trace := 1 TO NumberTracesInGraph( graf)  DO
      GetTraceInfo( graf, trace, info);
      (* If tranID equals one but not both of: info.trans or NoTransform: *)
      IF (info.trans = tranID) # (tranID = SmooTransforms.NoTransform) THEN
        DisposeTraceArrays( info); (* makes ptrs NIL. *)
        ReplaceTraceInfo( graf, trace, info);
      END;
    END;
  END; (* while FindNextGraph *)
END RemoveTransformFromGraphs;

END  SmooGraphs.
(* CRC = 58351; 97 09 05 10 00 44 *)
