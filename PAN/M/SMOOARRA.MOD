IMPLEMENTATION MODULE SmooArrays;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  September 2, 1997 1:47 PM 
Author:     Jonathan March
Language:   Logitech Modula-2
Description:
  Set up, maintain, and access the arrays of time series data.
  Uses GenLists to keep list of arrays, but this is slow.****
  Note - GetOrCreateArray may display error via CalcFormula, inappropriately.
  Where should rough be stored when computed during a transform???

Comments:
  (these comments really belong in the DEF modules):
  Arrays are indexed on fileID and varID. All data has a fileID, indicating
  the origins of its data. There are the following kinds of data stored:
  Raw or formula-computed variable (no corresponding residual):
    has an associated variable, i.e. a non-NIL varID.
  Temporary variable for use during formula or transform computation:
    This will not exist once the computation is over, so all that is
    needed is a way for the computation to distinguish between a temporary
    and a permanent array when deciding whether to deallocate it at the end.
    The method I am using now is of a NIL varID.
  Transformed data for trace (private to the trace).
    These have a NIL varID; when an array is erased, it tells Graph to
    erase any traces containing it; the private traces are erased then.

  In sum: the only arrays with a non-NIL varID are named variables.
    These are the ones erased by variable name.
    How would the other types of erases be erased?
     - (later version **** ) named residual :it would be as a sub-operation
       of deleting a named transformed variable.
     - temporary variable: directly, when no longer in use, by allocator.
     - private data in a trace: when the graph or the parent var is erased.

  **** Note GetArrayPointer and ReleaseArrayData should not be called
  ***  for scalar "arrays" (0-element).

Revision History:
  May 6-7, 1987 - first draft
  May 14-15, 1987 - do RemoveArrayFromGraphs in EraseArray unless NoVariable.
  May 17, 1987 - EraseArray must reset StartIndex.
  May 25, 1987 - EraseArray has no effect if gets nil parameter.
  May 26, 1987 - GetOrCreateArray needs to handle Field variables too!
    **** so far, just have an error message. Later, make it read from file.
  May 29, 1987 - replace ChangeArray with MarkArraySaved.
    new: EnlistArray and EraseArraysForVariable.
    remove 5/26 inappropriate error msg in GetOrCreate..
  May 30, 1987 - add: EraseArraysForFile, ArrayExists, GetUnsavedArray,
    Remove FindNextArray from export; change elemsize to arrayBytes.
    remove "fromStart" parameter of FindNextArray.
    EnlistArray and NewArray were jumbled up!
  June 1, 1987 - EnlistArray used ListInsertAdr wrong, returned wrong "data".
    Change FindNextArray so it never returns an array without a var name.
  June 3, 1987 - change GetOrCreateArray so Formula and Transform arrays
    are marked "saved".
  July 20-21, 1987 - modifying for EMS and/or disk spooling:
    New: ArrayDataPointer, GetArrayPointer, ReleaseArrayData,
    AllocateArray, DeallocateArray. Remove NewArray. Change EnlistArray.
  August 27, 1987 - DEBUGGING - prevent data locking in EMS, line 370...
  August 28, 1987 - return to pre-yesterday condition.
  September 24, 1987 - cleanup per M2Check. Note line 233 flagged - WHY??
  April 8, 1988 - in EraseArray, move ListDelete to after memory check;
    (after ListDelete, pointers are not well defined).
  November 12, 1988 - in EraseArray, include SmooPeaks.ErasePeakList.
    In GetOrCreateArray, call SmooPeaks.LocatePeaks before successful return.
  December 3, 1988 - in GetOrCreateArray, remove LocatePeaks - wrong place??
  December 20-21, 1988 - move FindNextArray to avoid JPI FORWARD.
  March 21, 1990 - replace Storage by VStorage.
  July 25, 1990 - mbc.  Try to clean up ListOfArrays on exit. (RunDownArrays)
  May 10, 1991 - new EnlistArrayGivenHandle, isolating some functions of
    EnlistArray to avoid having many tentative arrays in dos mem at once.
  May 17, 1991 - change call to CalcFormula to reflect additional param.
  August 9-10, 1991 new EraseAllVarsWhichHaveArrays. Also replace global
    StartIndex by local firstIndex vars, cleaner and clearer design.
    Qualify imports.
  August 22, 1991 - make EnlistArrayGivenHandle put new array at end of list,
    so when arrays are retrieved (e.g. in SmooConvert) they are in same order
    that they were inserted.
  December 14, 1992 - make FindNextArray check that ListOfArrays is
    initialized, so that if someone is trying to run down all arrays
    after they've been disposed of, we won't crash.
  April 7, 1993 - replace SmooErrro.FatalError calls by HALT.
  March 22, 1994 - comment out NumberTransform case: not currently used.
    Would need to modify it to use it, because CalcTransform has changed.
  December 9, 1994 - don't import InitMem (obsolete).
  January 17, 1995 - maintain new NInstances when enlisting or deleting array.
    or when relating it to a variable (after CalcFormula).
  January 19-24, 1995 - remove old commented-out code re NumberTransform.
    Support dummy arrays: when nelems = 0, and no memory is allocated,
    then scalarValue represents a constant value for this file/var combo:
    Add scalarValue to ArrayInfo. Add ArrayOrScalarEnum.
    Add scalarOK param to GetOrCreateArray.
    In proc EraseArraysForFile, also erase arrays which depend on this
    file via formulas.
  February 2-3, 1995 - change "locked" param to GetArrayPointer to new
    lockMode of new type LockModeEnum. Also make Get/Release more flexible
    about permitting multiple (effective) locks of the same array:
    Add modified to DataArrayRecord. Add shorthand DAR to DataArrayRecord.
    New procs ArrayCanLockSmall, Get2ArrayPointers, Get3ArrayPointers.
  February 4-5, 1995 - change comments to reflect change in range from
    VariableInfo to ArrayInfo. Add proc SetArrayRange to modify this range.
    Include additional param to CalcFormula.
  December 15, 1995 - use new FormulaKinds instead of just NumberFormula.
  February 4, 1996 - add "which" param to MarkArraySaved.
    Qualify several structure references for clarity.
  February 10-15, 1996 - Replace proc SetArrayRange with proc ChangeArrayInfo.
    In GetOrCreateArray, after evaluating formula, three fields are now
    updated in SmooForm2, not here (info.varID, NInstances, and saved).
    Add proc EraseArraysDependentOn. Note this implementation is overkill,
    see its comments: it also erases all lower level dependencies for all
    files, not just this file.
    Adapt to new ArrayInfo field dataKind; don't use zero arrayBytes to
    indicate scalar now.
    Adapt to new KindOfVariable FormulaVar (instead of 2 kinds).
    New proc NameArray.
    Change ArrayOrScalarEnum to DataRestriction, with AnyData, NumArrayOnly.
  February 24-29, 1996 - in RunDownArrays, log msg when array has leaked.
    Add proc ReleaseAndErase. Correct comment to GetArrayPointer.
  March 5-11, 1996 - in NameArray, remove requirement that array be NoFileDef.
    Check activeCount, not "modified" in ReleaseAndErase.
    Change (almost revert) proc ChangeArrayInfo to ReuseTempArray.
    Change proc ReleaseAndErase to EraseInactiveTemp.
  March 16, 1996 - Supports data with no file association (=NoFileDef).
    Only change is: Don't include file id in CheckRestriction error msg.
    For better control over termprocs, export RunDownArrays (to SmoMain).
  March 22-23, 1996 - Change info.saved to info.saveStatus.
    Rename (and change) GetUnsavedArray to GetArrayByStatus.
    Rename (and change) MarkArraySaved to SetSaveStatus.
    Add firstIndex param to proc GetArrayByStatus.
  April 14-16, 1996 - new LongCharScalar; must dispose of it when erase.
    New proc GetLongCharString to read it.
    **** Changes to support special processing of strict constant formulas:
    *** (These changes are a little tricky and didn't yield much payoff)
    In GetOrCreateArray, resave variable info after CalcFormula, in
    case formula was changed (in particular, if it was zapped).
    And also check for whether it was previously zapped (implies strict).
  April 20-22, 1996 - in RunDownArrays, force output of leaks to log
    (not only when /LOG specified).
  April 30, 1996 - varinfo.formula is now named .vformula.
  May 2-5, 1996 - use new SmooVariables.EraseVariableID.
    GetLongString support short strings also.
    If we don't find ValueByFile var.fil, accept default value of var.
    Don't use NoVariable and NoFileDef as wildcard indicators; have
    explicit flags instead.
    Eliminate onlyOne parameter to proc EraseMatchingArrays.
    In EraseArraysDependentOn, if NoFileDef, erase arrays for all
    files (this variable), as a design decision, so that var := y will
    override a previous var.fil := x.
  May 9-10, 1996 - use PassEMS instead of EMS to toggle EMS off/(on).
    Fix serious bug : if a formula was file-independent, it would be
    recomputed every time its variable was invoked with a file qualifier
    (i.e. "v.f" would not find the existing data for "v.NONE".)
    This was a problem if the formula was dependent on a variable that
    had been erased, and also led to duplicate arrays for "v.none".
  August 25-31, 1997 -  Generalize proc ReuseTempArray interface to include
    all array info, not just range, so that we can support startTime now, and
    other new attributes in the future.
  September 1-2, 1997 - add proc LagCount.
*)
IMPORT SYSTEM, RTSMain;
IMPORT GenLists, VStorage, EMS, Numbers, M2Strings;
IMPORT PassError, DiagLog, StrEdit2, PassEMS;
IMPORT SmooGraphs, SmooFileDefs, SmooFormulas, SmooPeaks, SmooVariables;

TYPE
  DataArray = POINTER TO DataArrayRecord;
  DataArrayRecord =
    RECORD DAR : RECORD      (* shorthand *)
      userInfo : ArrayInfo;
      handle : VStorage.MemHandle;    (* points to storage memory allocation *)
      activeCount : CARDINAL; (* number of retrievals active & not released *)
      (* The following are only defined if activeCount is nonzero *)
      activePtr : ArrayDataPointer; (* points to active memory allocation. *)
      dataLocked : BOOLEAN;      (* EMS lock is in effect. *)
      modified   : BOOLEAN;      (* only used in Get/Release Pointer. *)
    END; END;
CONST
  NoDataArrayConst = NIL;
  MaxLongFloat = 2147483647.0;  (**** Non-portable = FLOAT(MAX(LONGINT)) *)
VAR
  ListOfArrays : GenLists.GenList;

PROCEDURE AllocateArray( nBytes : CARDINAL; VAR ptr : ArrayDataPointer);
  (* make space for a data array, and return a pointer to it. *)
  (* Must be matched by either DeallocateArray or EnlistArray. *)
BEGIN
  VStorage.DosAlloc( ptr.pcards, nBytes);
END AllocateArray;

PROCEDURE DeallocateArray( nBytes : CARDINAL; VAR ptr : ArrayDataPointer);
  (* used when the array allocated is not going to be put in permanent list *)
BEGIN
  VStorage.DosDealloc( ptr.pcards, nBytes);
END DeallocateArray;


PROCEDURE ChangeNInstances( VAR varID : SmooVariables.Variable; dif : INTEGER);
  VAR
    varInfo    : SmooVariables.VariableInfo;
    newCount   : INTEGER;
BEGIN
  IF varID # SmooVariables.NoVariable THEN
    SmooVariables.GetVariableInfo( varID, varInfo);
    newCount := INTEGER( varInfo.NInstances) + dif;
    IF newCount < 0 THEN HALT END;
    varInfo.NInstances := newCount;
    SmooVariables.ChangeVariableInfo( varID, varInfo);
  END;
END ChangeNInstances;


PROCEDURE EnlistArrayGivenHandle
          (     arrayHandle  : VStorage.MemHandle;         (* in *)
                info         : ArrayInfo;                  (* in *)
            VAR data         : DataArray);                 (* out *)
  (* returns opaque reference to info for new data array. *)
  (* uses existing (handle) allocation of space, size specified in info. *)
  (* Put this array into the storage list. After return, the data *)
  (* are not accessible without calling GetArrayPointer. SmooArrays is *)
  (* henceforth responsible for the management of this memory handle.  *)
  VAR
    size, type : CARDINAL;   (* dummies *)
    dataRecord : DataArrayRecord;
    listPos    : CARDINAL;
BEGIN
  (* set up and save the array data record *)
  IF info.dataKind IN ArrayKinds THEN
    dataRecord.DAR.handle := arrayHandle;
  ELSE
    VStorage.NilHandle( dataRecord.DAR.handle);
  END;
  dataRecord.DAR.userInfo    := info;
  dataRecord.DAR.activeCount := 0;
  listPos := GenLists.ListLength( ListOfArrays) + 1;       (* where it goes *)
  (* Prevent dataRecord from being stored in EMS, so that "data" returned *)
  (* by GetElmtAdr will be well defined. *)
  PassEMS.EMSoff;
  GenLists.ListInsert( dataRecord, 0, ListOfArrays, listPos);
  PassEMS.RestoreEMS;
  GenLists.GetElmtAdr( ListOfArrays, listPos, data, size, type);
  ChangeNInstances(info.varID, 1);
END EnlistArrayGivenHandle;


PROCEDURE EnlistArray
          (     arrayPointer : ArrayDataPointer;           (* in *)
                info         : ArrayInfo;                  (* in *)
            VAR data         : DataArray);                 (* out *)
  (* returns opaque reference to info for new data array. *)
  (* uses existing allocation of space, specified in info. *)
  (* Given an array defined in "info" and pointed to by "arrayPointer", *)
  (* put this array into the storage list. After return, the data may have *)
  (* been moved and is not accessible without calling GetArrayPointer. *)
  (**** NOTE, we hope to phase out the use of pointers for unenlisted arrays. *)
  VAR
    memHandle  : VStorage.MemHandle;
BEGIN
  IF info.dataKind IN ArrayKinds THEN
    (* move the data into EMS memory, or equivalent: *)
    IF NOT VStorage.AllocMem( memHandle, info.arrayBytes) THEN
      PassError.MemoryShortage( "saving an array of data in Smooth", TRUE);
    END ; (* if NOT *)
    VStorage.WriteMem( memHandle, 0, arrayPointer.pcards, info.arrayBytes);
    DeallocateArray( info.arrayBytes, arrayPointer);
  END;
  EnlistArrayGivenHandle( memHandle, info, data);
END EnlistArray;


PROCEDURE NameArray
          ( data             : DataArray;                    (* in^out *)
            fileDef          : SmooFileDefs.FileDef;         (* in *)
            vari             : SmooVariables.Variable        (* in^out *)
          );
  (* For existing temporary array, identify it with a variable.file.
    Must only be called if data currently has NoVariable.
    (Removed existing NoFileDef requirement b/c a transformed array
    retains its parent's file def; others might too in future.
  *)
BEGIN
  WITH data^ DO
    IF (DAR.userInfo.varID # SmooVariables.NoVariable) THEN HALT END;
    ChangeNInstances( vari, 1);
    DAR.userInfo.varID := vari;
    DAR.userInfo.fileID := fileDef;
  END;
END NameArray;


PROCEDURE GetArrayInfo( data   : DataArray;             (* in *)
                        VAR info : ArrayInfo);          (* out *)
  (* returns description of the array. *)
BEGIN
  info := data^.DAR.userInfo;
END GetArrayInfo;


PROCEDURE ReuseTempArray( data   : DataArray;             (* in^out *)
                          VAR info : ArrayInfo);           (* in *)
  (* For an array that was enlisted with no variable, give it new
    info (e.g. range & startTime), and for good measure zap its filedef too.

    **** Should we copy all the userInfo for maximum portability,
    *** or are there some fields that could be inappropriate in info?
    *** For now, we're just implementing it a field at a time, which
    *** may be foolish.
  *)
BEGIN
  WITH data^ DO
    IF (DAR.userInfo.varID # SmooVariables.NoVariable) THEN HALT END;
    DAR.userInfo.fileID := SmooFileDefs.NoFileDef;
    DAR.userInfo.HiRange   := info.HiRange;
    DAR.userInfo.startTime := info.startTime;
  END;
END ReuseTempArray;


PROCEDURE SetSaveStatus( data : DataArray; saveStatus : SaveStatusEnum);
  (* Set the save status for this array. *)
BEGIN
  data^.DAR.userInfo.saveStatus := saveStatus;
END SetSaveStatus;


PROCEDURE ArraysEqual( data1, data2 : DataArray) : BOOLEAN;
  (* tests if data = NoDataArray *)
BEGIN
  RETURN data1=data2;
END ArraysEqual;


PROCEDURE FindNextArray
          (     fdef          : SmooFileDefs.FileDef;          (* in *)
                vari          : SmooVariables.Variable;         (* in *)
                anyFile, anyVar : BOOLEAN;        (* in *)
            VAR firstIndex    : CARDINAL;         (* in/out *)
            VAR data          : DataArray         (* out *)
          )                   : BOOLEAN;          (* out - success? *)
  (* Local proc. Find the next data array for a named variable which matches
    both fdef and/or vari (depending on anyFile, anyVar).
    Returns TRUE, and data, and found index+1, if found.
  *)
  VAR
    index : CARDINAL;
    size, type : CARDINAL;
BEGIN
  IF GenLists.Initialized( ListOfArrays) THEN
    FOR index := firstIndex TO GenLists.ListLength( ListOfArrays)  DO
      GenLists.GetElmtAdr( ListOfArrays, index, data, size, type);
      WITH data^ DO
        IF ( anyFile OR (fdef = DAR.userInfo.fileID) ) AND
           ( anyVar  OR (vari = DAR.userInfo.varID)  )
        THEN
          firstIndex := index + 1; (* so next search will start at next pos. *)
          RETURN TRUE;
        END ; (* if FileIsNil *)
      END ; (* with data *)
    END ; (* for index *)
  END; (* if GenLists.Initialized *)
  data := NoDataArrayConst;
  RETURN FALSE;
END FindNextArray;


PROCEDURE GetArrayByStatus
          (     fdef         : SmooFileDefs.FileDef;       (* in *)
                saveStatus   : SaveStatusEnum;             (* in  *)
            VAR firstIndex   : CARDINAL;          (* in/out *)
            VAR data         : DataArray          (* out - unsaved array. *)
          )                  : BOOLEAN;           (* out - unsaved found. *)
  (* Get data array for this file, or any file if fdef=NoFileDef.
    Only return arrays with this or higher saveStatus.
    NOTE - THIS IS VERY INEFFICIENT. Later, should have unsaved arrays
    at the head of the list, move them to end when saved, or similar plan.
  *)
BEGIN
  WHILE FindNextArray( fdef, SmooVariables.Variable(NIL), FALSE, TRUE,
                       firstIndex, data)
  DO
    IF data^.DAR.userInfo.saveStatus >= saveStatus THEN
      RETURN TRUE;
    END;
  END; (* while *)
  RETURN FALSE;              (* no unsaved data exists. *)
END GetArrayByStatus;


PROCEDURE ArrayExists
          ( fdef : SmooFileDefs.FileDef;
            vari : SmooVariables.Variable
          )      : BOOLEAN;
  (* says whether there exists a data array for this file & variable. *)
  VAR
    data : DataArray;
    firstIndex : CARDINAL;
BEGIN
  firstIndex := 1;
  RETURN FindNextArray( fdef, vari, FALSE, FALSE, firstIndex, data);
END ArrayExists;

PROCEDURE DeallocData( data : DataArray) : CARDINAL;
  (* returns the number of bytes deallocated.
    **** We should probably consolidate string and array storage code.
  *)
  VAR
    nBytes : CARDINAL;
BEGIN
  WITH data^ DO
    IF DAR.userInfo.dataKind IN ArrayKinds THEN
      nBytes := DAR.userInfo.arrayBytes;
      VStorage.DeallocMem( DAR.handle, nBytes);
    ELSIF DAR.userInfo.dataKind = LongCharScalar THEN
      nBytes := DAR.userInfo.longStringSize+1;
      VStorage.DeallocMem( DAR.userInfo.longStringHandle, nBytes);
    ELSE
      nBytes := 0;
    END;
  END;
  RETURN nBytes;
END DeallocData;


PROCEDURE RemoveArrayFromArrayList( data : DataArray; index : CARDINAL);
  (* local proc called by EraseArray and EraseMatchingArrays. *)
  (* "index": position in data array list; "data": address of data info. *)
  (**** 4/14/96 stopped making local copy of info. OK? *)
  VAR
    dumcard : CARDINAL;
BEGIN
  SmooPeaks.ErasePeakList( data);
  WITH data^ DO
    IF DAR.userInfo.varID # SmooVariables.NoVariable THEN
      SmooGraphs.RemoveArrayFromGraphs( data);
    END ;
    (* found this DataArray - remove it from list, and dispose of array. *)
    IF DAR.activeCount # 0 THEN
      HALT; (*  Erasing an array which is active.*)
    END;
    dumcard := DeallocData( data);
    ChangeNInstances(DAR.userInfo.varID, -1);
  END ; (* with *)
  GenLists.ListDelete( ListOfArrays, index, 1);
END RemoveArrayFromArrayList;


PROCEDURE EraseArray( VAR data : DataArray);            (* in/out *)
  (* Disposes of the data array storage. *)
  (* Note - must remove it from any graphs which contain it, *)
  (* unless variable = NoVariable, indicating temporary data. *)
  VAR
    index : CARDINAL;
    data2 : DataArray;
    size, type : CARDINAL;
BEGIN
  IF data = NoDataArrayConst THEN
    RETURN;
  END ; (* if data *)
  (* Find the array's header in the list of arrays. *)
  FOR index := 1 TO GenLists.ListLength( ListOfArrays)  DO
    GenLists.GetElmtAdr( ListOfArrays, index, data2, size, type);
    IF data2 = data THEN
      RemoveArrayFromArrayList( data, index);
      data := NoDataArrayConst;
      RETURN;
    END ; (* if data2 *)
  END ; (* for index *)
  HALT; (* Internal attempt to erase nonexistent DataArray *)
END EraseArray;


PROCEDURE EraseMatchingArrays
          ( fdef : SmooFileDefs.FileDef;
            vari : SmooVariables.Variable;
            anyFile, anyVar : BOOLEAN
          );
  (* Local proc used in EraseArraysForVariable/File/DependentOn*)
  VAR
    data      : DataArray;
    firstIndex : CARDINAL;
BEGIN
  firstIndex := 1;
  WHILE FindNextArray( fdef, vari, anyFile, anyVar, firstIndex, data) DO
    DEC( firstIndex);   (* adjust index to point to the element found. *)
    RemoveArrayFromArrayList( data, firstIndex);
    IF NOT (anyFile OR anyVar) THEN
      RETURN;
    END;
  END ; (* while *)
END EraseMatchingArrays;


PROCEDURE EraseArraysForVariable( vari : SmooVariables.Variable) : BOOLEAN;
  (* Erase all data arrays for this variable. Returns TRUE *)
BEGIN
  EraseMatchingArrays( SmooFileDefs.FileDef(NIL), vari, TRUE, FALSE);
  RETURN TRUE;
END EraseArraysForVariable;


VAR
  (* Global var for use in EraseLowerLevelVar *)
  topLevelVari : SmooVariables.Variable;

PROCEDURE EraseLowerLevelVar( vari : SmooVariables.Variable) : BOOLEAN;
  (* Local, used as procvar in EraseArraysDependentOn.
    Erases all data for vari unless vari = topLevelVari. Returns TRUE.
  *)
BEGIN
  RETURN (vari = topLevelVari) OR EraseArraysForVariable( vari);
END EraseLowerLevelVar;


PROCEDURE EraseArraysDependentOn
          ( fdef : SmooFileDefs.FileDef;
            vari : SmooVariables.Variable
          );
  (* Erase the specified array (if any) and all its dependencies. *)
  (**** In this implementation, we overkill: we erase all arrays dependent
   ***  on the variable, for ANY file. Except that for "vari" itself,
   ***  we only erase the arrays for this file (because otherwise we could
   ***  lose field data which would not be replaceable).
   ***  (iF fdef is NoFileDef, then we deliberately erase this variable
   ***  for all files; this is a language interpretation decision, not
   ***  a logical necessity).
  *)
  VAR
    dumbool : BOOLEAN;
BEGIN
  EraseMatchingArrays( fdef, vari, fdef = SmooFileDefs.NoFileDef,FALSE);
  topLevelVari := vari;
  dumbool := SmooVariables.ForVariablesDependentOn( vari, EraseLowerLevelVar);
END EraseArraysDependentOn;


PROCEDURE EraseArraysForFile( fdef : SmooFileDefs.FileDef);
  (* Erase all data arrays for this file, and also all arrays which
    depend on this file via formulas.
  *)
  VAR
    data      : DataArray;
    fromStart : BOOLEAN;
    vari      : SmooVariables.Variable;
    varInfo   : SmooVariables.VariableInfo;
BEGIN
  EraseMatchingArrays( fdef, SmooVariables.NoVariable, FALSE, TRUE);
  (* Next, find all formulas which explicitly refer to this file,
      and all their dependent variables. Erase all arrays for
      all such variables.
  *)
  fromStart := TRUE;
  WHILE SmooVariables.FindNextVariable( fromStart, vari) DO
    SmooVariables.GetVariableInfo( vari, varInfo);
    IF (varInfo.kind = SmooVariables.FormulaVar) AND
      SmooFormulas.FormulaDependsOnFile( varInfo.vformula, fdef) AND
      NOT SmooVariables.ForVariablesDependentOn(  vari, EraseArraysForVariable)
    THEN
      HALT; (* impossible: EraseArraysForVariable always returns true. *)
    END;
  END; (* while *)
END EraseArraysForFile;


PROCEDURE EraseAllVarsWhichHaveArrays( fdef : SmooFileDefs.FileDef) : BOOLEAN;
  (* Erase all variables which have arrays for this file. *)
  (* Necessarily, also erases all arrays for these vars, for ANY file. *)
  (* Returns false if there were no such arrays. *)
  VAR
    data      : DataArray;
    firstIndex : CARDINAL;
    varInfo   : SmooVariables.VariableInfo;
    found     : BOOLEAN;
BEGIN
  found := FALSE;
  LOOP
    (* (5/96) we have to go back to the beginning of the array list,
      because an array which we've already passed may get deleted when
      we erase the variable.
    *)
    firstIndex := 1;
    IF NOT FindNextArray( fdef, SmooVariables.Variable(NIL), FALSE, TRUE,
                          firstIndex, data)
    THEN
      RETURN found;
    END;
    SmooVariables.EraseVariableID( data^.DAR.userInfo.varID );
    found := TRUE;
  END; (* loop  *)
END EraseAllVarsWhichHaveArrays;



PROCEDURE GetOrCreateArray
          (     fdef         : SmooFileDefs.FileDef;       (* in *)
                vari         : SmooVariables.Variable;     (* in *)
                restrict     : DataRestriction;            (* in *)
            VAR data         : DataArray                   (* out *)
          )                  : BOOLEAN;                    (* out - success? *)
  (* Find the data which matches both fdef and vari. If no data found, tries
    to create array or compute scalar. If it fails, returns FALSE but takes
    no error action. If restrict = NumArrayOnly and data is scalar and/or
    char, then displays an error message.
  *)
  VAR
    variInfo  : SmooVariables.VariableInfo;
    dataIn, rough    : DataArray;
    firstIndex : CARDINAL;
    formula : SmooVariables.Formula;

  PROCEDURE CheckRestriction() : BOOLEAN;
    (* 3/16/96: formerly, we included file ID in msg, but this is not
      necessary b/c a given variable has the same type for all files.
      **** 5/5/96: we need to check somewhere (not here) to ensure that
      ***  a ValueByFile variable has a consistent type... or need it?
    *)
  BEGIN
    IF (restrict = NumArrayOnly) AND
       (data^.DAR.userInfo.dataKind # NumericArray)
    THEN
      PassError.MessageBox2( variInfo.name,
                             " is not a numeric array variable, as required");
      data := NoDataArrayConst;
      RETURN FALSE;
    END;
    RETURN TRUE;
  END CheckRestriction;

  PROCEDURE Find(fdef2 : SmooFileDefs.FileDef) : BOOLEAN;
  BEGIN
    RETURN FindNextArray( fdef2, vari, FALSE, FALSE, firstIndex, data);
  END Find;


  PROCEDURE CheckFileID() : BOOLEAN;
  BEGIN
    IF fdef = SmooFileDefs.NoFileDef THEN
      PassError.MessageBox2(
       "Either directly or indirectly, you must specify a file for variable: ",
        variInfo.name);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END CheckFileID;

BEGIN (* procedure GetOrCreateArray *)
  firstIndex := 1;
  SmooVariables.GetVariableInfo( vari, variInfo);

  IF (variInfo.kind = SmooVariables.FormulaVar) AND
     (SYSTEM.ADDRESS(variInfo.vformula) = NIL)             (**** COERCE *)
  THEN
    (**** This is a bit too tricky for good maintenance; this tells us that
     *** this variable is a strict constant (a formula w/no var refs).
     *** Its value is stored in one array with no file identifier.
     *** (We're also guaranteed to find it b/c it will only be erased
     *** if the variable is).
    *)
    fdef := SmooFileDefs.NoFileDef;
  END;

  IF Find(fdef) THEN
    RETURN CheckRestriction();
  END;
  (* There's no array for var.file. What to do depends on the kind of var: *)
  CASE variInfo.kind OF
    SmooVariables.CharField,
    SmooVariables.NumberField :
      IF CheckFileID() THEN END;
      (* We could do an implicit read here, but I'm concerned about memory
        problems if we're already deeply nested. *)

  | SmooVariables.FormulaVar :
      (* maybe this formula is file-independent? let's check: *)
      IF (fdef # SmooFileDefs.NoFileDef) AND Find(SmooFileDefs.NoFileDef) THEN
        RETURN CheckRestriction();
      END;
      formula := variInfo.vformula;
      IF SmooFormulas.CalcFormula( fdef, formula, vari, data) THEN
        IF formula # variInfo.vformula THEN
          (**** tricky section (for processing strict constants):
            Formula pointer was zapped during calculation (strict
            constant), so resave it. (First, we have to re-get variable
            info, b/c it may have changed during the recursive calls to
            CalcFormula.)
          *)
          SmooVariables.GetVariableInfo( vari, variInfo);
          variInfo.vformula := formula;
          SmooVariables.ChangeVariableInfo( vari, variInfo);
        END; (* if formula *)
        RETURN CheckRestriction();
      END;
  | SmooVariables.ValueByFile :
      IF CheckFileID() THEN  (* gives erms if NoFileDef *)
        (**** If we did not find var.fil, we'll settle for (default) var. *)
        IF Find(SmooFileDefs.NoFileDef) THEN
          RETURN CheckRestriction()
        END;
        (**** There is no local ermsg here when a fully qualified
         ***  ValueByFile has no data found. But a hasty inspection seems
         ***  to indicate that all callers give adequate ermsgs. *)
      END;
  ELSE;
  END; (* case *)
  data := NoDataArrayConst;
  RETURN FALSE;            (* could be erased, or wrong type. *)
END GetOrCreateArray;


PROCEDURE ArrayCanLockSmall( data : DataArray) : BOOLEAN;
  (* Say whether this array can be locked while another lock is active. *)
BEGIN
  IF data = NoDataArrayConst THEN
    RETURN TRUE;
  END;
  WITH data^ DO
    RETURN (DAR.activeCount # 0) OR NOT EMS.IsGreedy( DAR.handle);
  END;
END ArrayCanLockSmall;



PROCEDURE GetArrayPointer
          (     data         : DataArray;         (* in *)
            VAR ptr          : ArrayDataPointer;  (* out *)
                lockMode     : LockModeEnum);     (* in *)
  (* Get pointer to the actual data array associated with "data".
    Will either lock pointer to the array, or copy it
    to new dos memory, depending on lockMode. If lockMode = LockSmall,
    then will lock if the data are small, so that another array of
    similar size can also be locked.
    When multiple calls to GetArrayPointer are used, the calls which
    will result in a lock must follow any which will result in a copy.
    In any case, user must call ReleaseArrayData when through with
    the array data.
    IF data is NoDataArray, returns ptr NoDataArrayConst.
  *)
  VAR
    lock : BOOLEAN;
BEGIN
  IF data = NoDataArrayConst THEN
    ptr.pcards := NoDataArrayConst;
    RETURN;
  END;
  WITH data^ DO
    IF DAR.activeCount = 0 THEN
      CASE lockMode OF
          NoLock: lock := FALSE;
        | Lock:   lock := TRUE;
        | LockSmall: lock := NOT EMS.IsGreedy( DAR.handle);
      END;
      IF lock THEN
        DAR.activePtr.pcards := VStorage.LockMem(DAR.handle);
      ELSE
        AllocateArray( DAR.userInfo.arrayBytes, DAR.activePtr);
        VStorage.ReadMem( DAR.handle, 0, DAR.activePtr.pcards,
                          DAR.userInfo.arrayBytes);
      END;
      DAR.dataLocked := lock;
      DAR.modified := FALSE;
    END;
    ptr := DAR.activePtr;
    INC( DAR.activeCount);
  END; (* with *)
END GetArrayPointer;


PROCEDURE Get2ArrayPointers
          ( data1, data2     : DataArray;         (* in *)
            VAR ptr1, ptr2   : ArrayDataPointer   (* out *)
          );
  (* Gets pointers to two arrays, using the most locking possible,
     for efficiency. Bias toward locking, not copying, the second.
  *)
  PROCEDURE Get1( mode : LockModeEnum);
  BEGIN
    GetArrayPointer( data1, ptr1, mode);
  END Get1;

  PROCEDURE Get2( mode : LockModeEnum);
  BEGIN
    GetArrayPointer( data2, ptr2, mode);
  END Get2;

  VAR
    small1, small2 : BOOLEAN;

BEGIN
  (* If both can be locked, do so.
      Otherwise, copy the smaller (or more lockable) and lock the larger.
      If they are the same size, copy the first and lock the second.
  *)
  small1 := ArrayCanLockSmall( data1);
  small2 := ArrayCanLockSmall( data2);
  IF (data1 = data2) OR (small1 AND small2) THEN
    Get1( Lock);
    Get2( Lock);
  ELSIF small1 OR
        (NOT small2 AND
         (data1^.DAR.userInfo.arrayBytes <= data2^.DAR.userInfo.arrayBytes)
        )
  (* the one that can lock small may already be accessed; even if not,
    let's save locking for the bigger one.
  *)
  THEN
    Get1( NoLock);
    Get2( Lock);
  ELSE
    Get2( NoLock);
    Get1( Lock);
  END;
END Get2ArrayPointers;


PROCEDURE Get3ArrayPointers
          ( data1, data2, data3    : DataArray;         (* in *)
            VAR ptr1, ptr2, ptr3  : ArrayDataPointer;   (* out *)
            forceNoLock           : CARDINAL            (* in *)
          );
  (* Gets pointers to three arrays, using the most locking possible,
     for efficiency. If forceNoLock is nonzero (1-3) the corresponding
     array will be NoLocked, then the other two accessed as best
     possible after that. There is a bias toward locking rather than
     copying data3.

     Implementation note: is not actually the MOST efficient, does not compare
     all three array sizes and see which combination would require the least
     DOS memory. But does do 2 locks if at all possible, so if the 3 arrays
     are of comparable size, it will be reasonably efficient.

     If forceNoLock is non-zero, we'll always get it first w/NoLock,
     then allocate the other two. Otherwise, if there's any redundancy,
     then the two non-redundant ones will be accessed, then the redundant.
     Otherwise, we'll first get the first one, if any, which can't lock small.
     Otherwise (all can lock small), we'll first copy the first one and
     the last two will be locked.
    *)
  VAR
    checkingRedundancy : BOOLEAN;

  PROCEDURE Check
          ( dataX1, dataX2, dataX3   : DataArray;         (* in *)
            VAR ptrX1, ptrX2, ptrX3  : ArrayDataPointer;  (* out *)
            whichNow                 : CARDINAL           (* in *)
          )                          : BOOLEAN;

    PROCEDURE Get2and3;
    BEGIN
      Get2ArrayPointers( dataX2, dataX3, ptrX2, ptrX3);
    END Get2and3;

    PROCEDURE Get1;
    BEGIN
      GetArrayPointer( dataX1, ptrX1, NoLock);
    END Get1;

  BEGIN
    IF checkingRedundancy THEN
      (* check the first param for redundancy relative to the second.
        If it is redundant, get all pointers and returns true.
        If it is not, return false.
      *)
      IF (dataX1 = dataX2) OR (dataX1 = NoDataArrayConst) THEN
        (* dataX1 is redundant, relative to dataX2 *)
        Get2and3;
        Get1;
        RETURN TRUE;
      END;
    ELSE
      (* go ahead and get pointers if either:
          - we are forcing a NoLock of dataX1, or
          - there is no forcing of any data requested, AND dataX1 is large.
      *)
      IF (whichNow = forceNoLock) OR
         ( (forceNoLock = 0) AND NOT ArrayCanLockSmall( dataX1) )
      THEN
        Get1;
        Get2and3;
        RETURN TRUE;
      END;
    END;
    RETURN FALSE;
  END Check;


BEGIN (* procedure Get3ArrayPointers *)
  (* if user wants to force a particular NoLock, don't check redundancy. *)
  checkingRedundancy := forceNoLock = 0;
  LOOP
    IF Check( data1, data2, data3, ptr1, ptr2, ptr3, 1) OR
       Check( data2, data3, data1, ptr2, ptr3, ptr1, 2) OR
       Check( data3, data1, data2, ptr3, ptr1, ptr2, 3)
    THEN
      RETURN;
    END;
    IF checkingRedundancy THEN
      checkingRedundancy := FALSE; (* no redundancy, now look for big guys *)
    ELSE
      forceNoLock := 1;            (* no big guys, force action on data1. *)
    END;
  END;
END Get3ArrayPointers;




PROCEDURE ReleaseArrayData( data : DataArray; modified : BOOLEAN);
  (* Undo the effect of Get ArrayPointer. The pointer produced therein is
    now undefined. If "modified", data will be changed at its source.
    May have the effect of moving the actual data out of accessible RAM.
    Note: any releases of arrays which were copied (not locked), and
    have been modified, may not occur when any locks are active.
    If data is NoDataArray, has no effect.
  *)
BEGIN
  IF data = NoDataArrayConst THEN
    RETURN;
  END;
  WITH data^ DO
    IF DAR.activeCount = 0 THEN HALT END;
    IF modified THEN
      DAR.modified := TRUE;
    END;
    DEC( DAR.activeCount);
    IF DAR.activeCount = 0 THEN
      IF DAR.dataLocked THEN
        VStorage.UnLockMem( DAR.handle);
      ELSE
        IF DAR.modified THEN
          VStorage.WriteMem( DAR.handle, 0, DAR.activePtr.pcards,
                             DAR.userInfo.arrayBytes);
        END;
        DeallocateArray( DAR.userInfo.arrayBytes, DAR.activePtr);
      END;
    END;
  END;
END ReleaseArrayData;


PROCEDURE EraseInactiveTemp
          ( data             : DataArray;  (* in^out *)
            okIfActive       : BOOLEAN     (* in- if false, active->halt *)
           )                 : BOOLEAN;
  (* If the array was temporary, and if no other activations of it are
    active, then erases it and returns true; else returns false.
    But aborts if still active and not supposed to be.
  *)
BEGIN (* procedure EraseInactiveTemp *)
  IF data # NoDataArrayConst THEN
    WITH data^ DO
      IF DAR.activeCount # 0  THEN
        IF NOT okIfActive THEN HALT END;
      ELSIF DAR.userInfo.varID = SmooVariables.NoVariable THEN
        EraseArray( data);
        RETURN TRUE;
      END;
    END;
  END;
  RETURN FALSE;
END EraseInactiveTemp;


PROCEDURE GetLongString
          ( data             : DataArray;        (* in *)
            VAR string       : ARRAY OF CHAR     (* out *)
          );
   (* Copy long or short char scalar data (including terminating 0C) to
    output string. Always includes 0C.

    Implementation restrictions about size and nature of string:
      - must be in DOS, not EMS memory (only b/c uses ReadMem).
      - Either:
        - must be its declared size (e.g. an array on the stack), so that
          HIGH is correct. In this case, the string will be truncated if
          necessary, to leave room for the terminating 0C (unlike M2Strings).
        - must actually be long enough for string and 0C.

    **** Would be better to completely hide implementation of char scalars.
    *)
  VAR
    len : CARDINAL;
BEGIN
  WITH data^ DO
    CASE DAR.userInfo.dataKind OF
      CharScalar:
        M2Strings.Assign( DAR.userInfo.scalarString, string);
    | LongCharScalar:
        len := Numbers.Min( HIGH(string), DAR.userInfo.longStringSize);
        VStorage.ReadMem( DAR.userInfo.longStringHandle, 0,
                          SYSTEM.ADR(string), len);
        string[len] := 0C;
    ELSE HALT;
    END;
  END;
END GetLongString;



PROCEDURE RunDownArrays;
  (* Remove any still-allocated arrays.
    This is a hack in the sense that unknown bad guys aren't disposing
    of their memory; this is just an attempt to deal with consequences.
    Actually this could probably be removed except for DisposeList, now
    that variables all are disposed of during termination.
    But test this theory later!
  *)
  VAR
    data : DataArray;
    index : CARDINAL;
    size, type : CARDINAL;
    erms : ARRAY [0..80] OF CHAR;
    bytes : CARDINAL;
    kind : DataKind;
    kindChar : CHAR;
BEGIN
  (* Find the array's header in the list of arrays. *)
  DiagLog.MoreLog;
  FOR index := 1 TO GenLists.ListLength( ListOfArrays) DO
    GenLists.GetElmtAdr( ListOfArrays, index, data, size, type );
    WITH data^ DO
      kind := DAR.userInfo.dataKind;
      bytes := DeallocData( data);
      kindChar := CHR( ORD("0") + ORD(kind));
      IF DAR.userInfo.varID = SmooVariables.NoVariable THEN
        erms := " temporary";
      ELSE
        erms := "";
      END;
    END;
    StrEdit2.Concat4("Undisposed type ", kindChar, erms,
                    " smooth data element. Bytes = ", erms);
    DiagLog.MsgCardEOL( erms, bytes);
  END;
  DiagLog.LessLog;
  GenLists.DisposeList( ListOfArrays );
END RunDownArrays;


PROCEDURE LagCount( VAR info : ArrayInfo ) : LONGINT;
  (* find the number of points corresponding to info.startTime. *)
  (**** should we require/check that start/lag time is an exact interval? *)
  VAR
    x : REAL;
BEGIN
  x := info.startTime/info.interval;
  IF x < 0.5 THEN
    RETURN 0L;
  END;
  IF x >= MaxLongFloat THEN
    RETURN MAX(LONGINT);
  END;
  RETURN Numbers.R8ToL(x + 0.5);
END LagCount;

BEGIN (* module *)
  NoDataArray := NoDataArrayConst;        (* pseudo-constant *)
  GenLists.NewList( ListOfArrays);
END  SmooArrays. (* implementation module *)
(* CRC = 36921; 97 09 02 13 47 32 *)
