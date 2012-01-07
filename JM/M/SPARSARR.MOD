IMPLEMENTATION MODULE SparsArrays;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 9, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Generic sparse array

Revision History:
  October 17-19, 1993 - new (for use in PDDScore).
  October 21-22, 1993 - in FindIndex, use more powerful system for tracking
    previous reference: keep track of loAtPosit, hiAtPosit.
  October 23-25, 1993 - add FirstIndex, LastIndex, NIndexes.
    Lots of assertion code for testing. NB proc CHECK and enclosing layer
    around proc FindIndex, and DiagLog calls.
  October 31, 1993 - remove type SearchMode, proc Search; instead, have
    separate procs SearchElement, SearchString.
    New procs MissingIndexBefore, MissingIndexAfter.
  November 1, 1993 - export LowIndex, HighIndex. Assert that all indices
    passed from outside are in range (LowIndex, HighIndex).
  February 9, 1994 - comment out DiagLog and CHECK calls.
  August 23-September 9, 2007 - ResizeHandle from EMS rather than from VStorag2 (which is therefore obsolete)
    use EMS.DoNotCopyDataUnLocked when potentially helpful.
*)
IMPORT SYSTEM;
IMPORT M2Strings, LowLevel, VStorage, StrEdit, PosUtils, EMS;
IMPORT PassError;
(*IMPORT DiagLog;*)

CONST
  IndexElemSize = SYSTEM.SIZE( IndexType);
  IDValue = 29003;           (* arbitrary. *)
  SmallestActualIndex = LowIndex+1;  (* note we can decrement this. *)

TYPE
  IndexArrayPtr =
     POINTER TO ARRAY [0..MAX(CARDINAL) DIV IndexElemSize - 1] OF IndexType;
  SparseArray = POINTER TO SparseArrayHeader;
  SparseArrayHeader =
    RECORD SAH : RECORD     (* shorthand qualifier *)
      identifier  : CARDINAL;           (* for integrity check. *)
      indxHandle  : VStorage.MemHandle; (* holds index elements. *)
      dataHandle  : VStorage.MemHandle; (* holds data elements. *)
      elemSize    : CARDINAL;   (* bytes per data element. *)
      elemsAllocd : CARDINAL;   (* # elems currently allocated in arrays. *)
      elemsUsed   : CARDINAL;   (* # elems actually used in arrays, now. *)
      incElem     : CARDINAL;   (* memory expansion granularity (# elems) *)
      savedPosit  : CARDINAL;   (* most recent position in index array. *)
      loAtPosit   : IndexType;  (* lowest index that would go at savedPosit. *)
      hiAtPosit   : IndexType;  (* highest, = current index in savedPosit. *)
      name        : ArrayName;  (* used in error messages. *)
    END; END;


PROCEDURE MemoryFail( VAR name : ArrayName);
  (* Internal. Terminates program due to memory failure. *)
  CONST
    Fatal = TRUE;
  VAR
    str : ARRAY [0..HIGH(name)+20] OF CHAR;
BEGIN (* procedure MemoryFail *)
  M2Strings.Concat( name, " (sparse array)", str);
  PassError.MemoryShortage( str, Fatal );
END MemoryFail; (* procedure *)


PROCEDURE NilArray( VAR spar : SparseArray);
  (* pre-initialize a sparse array variable. *)
BEGIN (* procedure NilArray *)
  spar := NIL;
END NilArray; (* procedure *)


PROCEDURE New
          ( VAR spar         : SparseArray;      (* out *)
                elemSize     : CARDINAL;         (* in - bytes per elem. *)
                nElems       : CARDINAL;         (* in - initial max # elems. *)
                incElem      : CARDINAL;         (* in - inc # elems by this. *)
                name         : ArrayName         (* in - for err msgs. *)
          );
  (* Initially, has no elements, but can accept up to elemSize elems with
     no additional memory allocation. If additional elements are defined
     beyond this, space will be allocated for them in increments of incElem
     elements.
  *)
  VAR
    dataSize, indexSize : CARDINAL;

  PROCEDURE Fail;
  BEGIN (* procedure Fail *)
    VStorage.DosDealloc( spar, SYSTEM.SIZE( spar^));
    MemoryFail( name);
  END Fail; (* procedure *)

  PROCEDURE Alloc( VAR handle : VStorage.MemHandle; size : CARDINAL) : BOOLEAN;
    (* allocate and fill, for testing. *)
  BEGIN (* procedure Alloc *)
    IF NOT VStorage.AllocMem( handle, size) THEN
      RETURN FALSE;
    END;
    LowLevel.Fill( VStorage.LockMem( handle), size, 377C);
    VStorage.UnLockMem( handle);
    RETURN TRUE;
  END Alloc; (* procedure *)


BEGIN (* procedure New *)
  VStorage.DosAlloc( spar, SYSTEM.SIZE( spar^));
  WITH spar^ DO
    SAH.identifier  := IDValue;
    SAH.elemSize    := elemSize;
    SAH.elemsAllocd := nElems;
    SAH.elemsUsed   := 0;
    SAH.incElem     := incElem;
    SAH.savedPosit  := 0;
    SAH.loAtPosit   := LowIndex;
    SAH.hiAtPosit   := HighIndex;
    SAH.name        := name;
    dataSize := elemSize * nElems;
    indexSize:= IndexElemSize * nElems;
    IF NOT Alloc( SAH.dataHandle, dataSize) THEN
      Fail;
    END;
    IF NOT Alloc( SAH.indxHandle, indexSize) THEN
      VStorage.DeallocMem( SAH.dataHandle, dataSize);
      Fail;
    END;
  END; (* with spar *)
END New; (* procedure *)


PROCEDURE Dispose( VAR spar  : SparseArray);     (* in/out *)
BEGIN
  IF spar # NIL THEN
    WITH spar^ DO
      IF SAH.identifier # IDValue THEN HALT; END;
      VStorage.DeallocMem( SAH.dataHandle, SAH.elemSize  * SAH.elemsAllocd);
      VStorage.DeallocMem( SAH.indxHandle, IndexElemSize * SAH.elemsAllocd);
      SAH.identifier := 0;
    END;
    VStorage.DosDealloc( spar, SYSTEM.SIZE( spar^));
  END;
END Dispose;


PROCEDURE FindIndex
          ( VAR spar         : SparseArray;      (* in *)
                index        : IndexType;        (* in *)
            VAR position     : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* out - found? *)
  (* ********** TEMPORARY ENCLOSING COPY FOR TESTING. *)


PROCEDURE FindIndex
          ( VAR spar         : SparseArray;      (* in *)
                index        : IndexType;        (* in *)
            VAR position     : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* out - found? *)
  (* Internal. If index found, returns position in index array (0 based).
    If not found, returns position where it would be inserted in index array.
    Optimized for repeated accesses to same index, and for
    access to consecutive indices.
    If it needs to search, it sets SAH.savedPosit = (final) position.
    If it doesn't need to search, then
      If found, then position is either savedPosit, or savedPosit-1.
      If not found, it can also be savedPosit+1.
    SAH.loAtPosit and hiAtPosit are always set to match savedPosit.

    If if the index is such that position ends up at the starting value
    of savedPosit, then savedPosit will not have been changed. In particular,
    if the list is empty, savedPosit will not be changed.

    Special case: to force a search, set SAH.loAtPosit very large, and
    set SAH.savedPosit := SAH.elemsUsed + 1. (Done in RemoveElement).
    (Do NOT do this if elemsUsed = 0 !!!)
  *)

  PROCEDURE Search( firstPos, lastPos : INTEGER) : BOOLEAN;
    (* Binary search of array for "index" from position firstPos to lastPos.
      Sets SAH.savedPosit = position, and also loAtPosit, hiAtPosit.
      Returns whether index is already in array.
    *)
    VAR
      locIndex : IndexType;
      pIndx    : IndexArrayPtr;
      midPos   : INTEGER;
      midIndex : IndexType;

    PROCEDURE EndSearch( finalPos : CARDINAL);
    BEGIN
      WITH spar^ DO
        position       := finalPos;
        SAH.savedPosit := finalPos;
        IF finalPos = SAH.elemsUsed THEN
          SAH.hiAtPosit  := HighIndex;
        ELSE
          SAH.hiAtPosit  := pIndx^[finalPos];
        END;
        IF finalPos = 0 THEN
          SAH.loAtPosit := LowIndex;
        ELSE
          SAH.loAtPosit := pIndx^[finalPos-1] + 1;
        END;
        EMS.DoNotCopyDataUnLocked;
        VStorage.UnLockMem( SAH.indxHandle);
      END;
    END EndSearch;

  BEGIN (* procedure Search *)
    (*
    DiagLog.Msg( " Search: ");
    DiagLog.Card( firstPos);
    DiagLog.Card( lastPos);
    *)

    locIndex := index;
    WITH spar^ DO
      pIndx := VStorage.LockMem( SAH.indxHandle);
      REPEAT
        midPos := (firstPos + lastPos) DIV 2;
        midIndex := pIndx^[midPos];
        IF locIndex < midIndex THEN
          lastPos := midPos - 1;
        ELSIF locIndex > midIndex THEN
          firstPos := midPos + 1;
        ELSE
          EndSearch( midPos);
          RETURN TRUE;
        END;
      UNTIL firstPos > lastPos;
      EndSearch( firstPos);
      RETURN FALSE;
    END; (* with  *)
  END Search; (* procedure *)

BEGIN (* procedure FindIndex *)
  (**** FindIndex is coded somewhat inefficiently to improve clarity. *)
  WITH spar^ DO
    IF index < SAH.loAtPosit THEN
      (* index goes somewhere below savedPosit (so savedPosit > 0) *)

      IF index = SAH.loAtPosit - 1 THEN
        position := SAH.savedPosit - 1;
        (* Do not adjust savedPosit range, since it would need a lookup. *)
        RETURN TRUE;
      END;

      (* index goes somewhere below the entry at savedPosit-1. *)

      IF SAH.savedPosit = 1 THEN
        (* index goes below position 0, i.e. gets inserted at position 0.
          No reason to adjust savedPosit: would just lose info.
        *)
        position := 0;       (* = savedPosit - 1 *)
        RETURN FALSE;
      END;

      DEC(SAH.savedPosit, 2);
      IF index = SAH.loAtPosit - 2 THEN
        (* index is either at or immediately following this position: *)
        RETURN Search( SAH.savedPosit, SAH.savedPosit);
      END;

      (* We've dealt with the most common cases, now just search what's left *)
      RETURN Search( 0, SAH.savedPosit);

    ELSIF index > SAH.hiAtPosit THEN
      (* index goes somewhere above savedPosit. *)
      IF SAH.savedPosit = SAH.elemsUsed - 1 THEN
        (* There's nothing up there, so index goes at the end of the array *)
        position := SAH.elemsUsed;     (* = savedPosit + 1 *)
        RETURN FALSE;
      END;
      (* We'll search the remaining elements, starting just after savedPosit. *)
      INC(SAH.savedPosit);
      IF index = SAH.hiAtPosit+1 THEN
        RETURN Search( SAH.savedPosit, SAH.savedPosit);
      END;
      RETURN Search( SAH.savedPosit, SAH.elemsUsed - 1);
    ELSE
      (* index is between loAtPosit and hiAtPosit. *)
      position := SAH.savedPosit;
      RETURN index = SAH.hiAtPosit;
    END; (* if index *)
  END; (* with spar^ *)
END FindIndex; (* procedure *)

VAR
  result : BOOLEAN;


BEGIN (* TEMP enclosing ****** procedure FindIndex *)
  (*
  DiagLog.Msg( spar^.SAH.name);
  DiagLog.Msg( " Find index ");
  DiagLog.Card( index);
  *)
  result := FindIndex( spar, index, position);
  (*
  IF result THEN
    DiagLog.MsgCardEOL(" found at ", position);
  ELSE
    DiagLog.MsgCardEOL(" NOT AT   ", position);
  END; (* if result *)
  CHECK( spar, position, index, result);
  *)
  RETURN result;
END FindIndex; (* procedure *)

(*
PROCEDURE CHECK( spar : SparseArray; posi : CARDINAL;
                 index : IndexType; exact : BOOLEAN);
  (* checks that index fits at position pos+inc, that the index array
    in that vicinity is ok, and that savedPosit etc are ok.
  *)
  CONST
    IndexTooBig = 30000;     (**** Enlarge in real life. (done) *)
  VAR
    result : BOOLEAN;
    pIndx    : IndexArrayPtr;
    dd,dd2   : IndexType;

  PROCEDURE Verify( pos : CARDINAL; value : IndexType);
    VAR
      data : IndexType;
  BEGIN
    WITH spar^ DO
      IF pos = SAH.elemsUsed THEN RETURN END;
      IF pos > SAH.elemsUsed THEN HALT END;
      data := pIndx^[pos];
      IF data # value THEN HALT END;
    END;
  END Verify; (* procedure *)

  PROCEDURE Compare( pos1, pos2 : CARDINAL);
    VAR
      data1, data2 : IndexType;
  BEGIN (* procedure Compare *)
    data1 := pIndx^[pos1];
    data2 := pIndx^[pos2];
    IF data2 <= data1 THEN HALT END;
    IF data2 > IndexTooBig THEN HALT END;
  END Compare; (* procedure *)

  VAR
    i : CARDINAL;

BEGIN (* procedure CHECK *)
  WITH spar^ DO
    pIndx := VStorage.LockMem( SAH.indxHandle);

    (***
    DiagLog.Msg( SAH.name);
    FOR i := 1 TO SAH.elemsUsed DO
      DiagLog.Card( pIndx^[i-1]);
    END;
    DiagLog.EOL;
    DiagLog.Card( SAH.savedPosit);
    DiagLog.Card( SAH.loAtPosit);
    DiagLog.Card( SAH.hiAtPosit);
    DiagLog.EOL;
    ***)
  (*    DiagLog.Save;*)

    IF ABS(INTEGER(posi)-INTEGER(SAH.savedPosit)) > 1 THEN HALT; END;
    Verify( SAH.savedPosit, SAH.hiAtPosit);
    IF SAH.savedPosit > 0 THEN
      Verify( SAH.savedPosit - 1, SAH.loAtPosit - 1);
    END;
    IF SAH.loAtPosit > IndexTooBig THEN HALT END;
    IF (SAH.hiAtPosit > IndexTooBig) AND
       ((SAH.hiAtPosit # HighIndex) OR (SAH.savedPosit # SAH.elemsUsed))
    THEN HALT END;

    IF posi > SAH.elemsUsed THEN HALT END;
    IF (posi >= 0) AND (posi < SAH.elemsUsed) THEN
      IF posi > 0 THEN
        Compare(posi-1, posi);
      END;
      IF posi + 2 < SAH.elemsUsed  THEN
        Compare(posi, posi+1);
      END;
      dd := pIndx^[posi];
      IF exact  THEN
        IF index # dd THEN HALT END;
      ELSE
        IF index = dd THEN HALT END;
      END; (* if exact *)
      IF index > dd THEN HALT END;
    END;
    IF posi > 0 THEN
      dd2 := pIndx^[posi-1];
      IF index <= dd2 THEN HALT END;
    END;
    EMS.DoNotCopyDataUnLocked;
    VStorage.UnLockMem( SAH.indxHandle);
  END; (* with spar^ *)
END CHECK; (* procedure *)
*)




PROCEDURE ElementExists
          ( VAR spar         : SparseArray;      (* in *)
                index        : IndexType         (* in *)
          )                  : BOOLEAN;          (* out *)
  (* Returns whether element exists. *)
  VAR
    dumPos : CARDINAL;
BEGIN
  IF (index < LowIndex) OR (index > HighIndex) THEN HALT END;
  IF spar^.SAH.identifier # IDValue THEN HALT; END;
  RETURN FindIndex( spar, index, dumPos);
END ElementExists;


PROCEDURE SetElement
          ( VAR spar         : SparseArray;      (* in^out *)
                index        : IndexType;        (* in *)
                dataAdr      : SYSTEM.ADDRESS    (* in - NB size is fixed. *)
          );
  (*  Leaves prevIndex etc pointing at spot where "index" is.*)
  VAR
    posToPlace : CARDINAL;
    nElemsAffected : CARDINAL;

  PROCEDURE ExpandStorage;
    VAR
      newNAlloc : CARDINAL;
      oldSizeD, newSizeD : CARDINAL;
      oldSizeI, newSizeI : CARDINAL;
  BEGIN (* procedure ExpandStorage *)
    WITH spar^ DO
      newNAlloc := SAH.elemsAllocd + SAH.incElem;
      (* enlarge data and index areas. *)
      oldSizeD := SAH.elemSize * SAH.elemsAllocd;
      newSizeD := SAH.elemSize * newNAlloc;
      oldSizeI := IndexElemSize * SAH.elemsAllocd;
      newSizeI := IndexElemSize * newNAlloc;
      IF EMS.ResizeHandle( SAH.dataHandle, oldSizeD, newSizeD) THEN
        IF EMS.ResizeHandle( SAH.indxHandle, oldSizeI, newSizeI) THEN
          SAH.elemsAllocd := newNAlloc;
          RETURN;
        END;
        (* Couldn't resize index. Shrink back data area so dispose will work *)
        IF NOT EMS.ResizeHandle( SAH.dataHandle, newSizeD, oldSizeD) THEN
          HALT;
        END;
      END;
      MemoryFail( SAH.name);
    END; (* with spar^ *)
  END ExpandStorage; (* procedure *)

  PROCEDURE PlaceInArray
            ( whichHandle    : VStorage.MemHandle;
              elemSize       : CARDINAL;
              newStuffAdr    : SYSTEM.ADDRESS   (* points to new contents. *)
            );
    (* - whichHandle points either to an array of indices or of data elements.
       - elemSize is the size of the elements of this array.
       - newStuffAdr points to either an index or data to go into this array.

      NOTE: Also uses the following variables declared one level up:
       - posToPlace is the index (in this array) where newStuffAdr^ is to go.
       - insertQ indicates whether existing elements must be moved over
         to make room for newStuffAdr^.
       - nElemsAffected is how many existing elements must be moved, +1.
    *)
    VAR
      addr : SYSTEM.ADDRESS;
  BEGIN
    addr := VStorage.LockMem( whichHandle) + posToPlace * elemSize;
    IF nElemsAffected > 1 THEN
      LowLevel.ShiftArrayRight( addr, nElemsAffected * elemSize, elemSize);
    END;
    LowLevel.Move( newStuffAdr, addr, elemSize);
    VStorage.UnLockMem( whichHandle);
  END PlaceInArray;

BEGIN (* procedure SetElement *)
  IF (index < LowIndex) OR (index > HighIndex) THEN HALT END;
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    nElemsAffected := 1;
    IF NOT FindIndex( spar, index, posToPlace) THEN
(*      DiagLog.MsgCardEOL("Inserting at ", posToPlace);*)
      IF SAH.elemsUsed >= SAH.elemsAllocd THEN
        IF SAH.elemsUsed > SAH.elemsAllocd THEN HALT; END;
        ExpandStorage;
      END;
      INC( SAH.elemsUsed);
      nElemsAffected := SAH.elemsUsed - posToPlace;

      (* savedPosit and posToPlace will be within 1 of each other.
        Adjust savedPosit etc depending on the exact relative positions:
      *)
      IF SAH.savedPosit = posToPlace THEN
        (* We could go either way. This way, we leave savedPosit pointing
          just above the new entry (may be pointing past the last element).
          An alternative would leave it pointing directly at the new entry:
            SAH.hiAtPosit := index;
          which would be a little quicker for repeated access to same spot,
          and slower for access to next spot when not end of list.
        *)
        INC( SAH.savedPosit);
        SAH.loAtPosit := index + 1;
      ELSIF SAH.savedPosit < posToPlace THEN
        INC( SAH.savedPosit);
        SAH.loAtPosit := SAH.hiAtPosit + 1;
        SAH.hiAtPosit := index;
      ELSE
        SAH.hiAtPosit := SAH.loAtPosit - 1;
        SAH.loAtPosit := index + 1;
      END;
    END; (* if NOT *)
    PlaceInArray( SAH.indxHandle, IndexElemSize, SYSTEM.ADR(index));
    PlaceInArray( SAH.dataHandle, SAH.elemSize, dataAdr);
  END; (* with spar *)
(*  CHECK( spar, posToPlace, index, TRUE);*)
END SetElement; (* procedure *)


PROCEDURE RemoveElement
          ( VAR spar         : SparseArray;      (* in^out *)
                index        : IndexType         (* in *)
          );
  (* Does nothing if element does not exist. *)
  VAR
    posToZap : CARDINAL;
    nElemsAffected : CARDINAL;

  PROCEDURE CloseUpArray
            ( whichHandle    : VStorage.MemHandle;
              elemSize       : CARDINAL
            );
    (* - whichHandle points either to an array of indices or of data elements.
       - elemSize is the size of the elements of this array.

      NOTE: Also uses the following variables declared one level up:
       - posToZap is the index (in this array) to be deleted.
       - nElemsAffected is how many elements must be moved to fill in, +1.
    *)
    VAR
      addr : SYSTEM.ADDRESS;
  BEGIN
    addr := VStorage.LockMem( whichHandle) + posToZap * elemSize;
    LowLevel.ShiftArrayLeft( addr, nElemsAffected * elemSize, elemSize);
    VStorage.UnLockMem( whichHandle);
  END CloseUpArray; (* procedure *)

BEGIN (* procedure RemoveElement *)
  IF (index < LowIndex) OR (index > HighIndex) THEN HALT END;
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    IF FindIndex( spar, index, posToZap) THEN
(*      DiagLog.MsgCardEOL("Removing from ", posToZap);*)
      nElemsAffected := SAH.elemsUsed - posToZap;
      IF nElemsAffected > 1 THEN
        CloseUpArray( SAH.indxHandle, IndexElemSize);
        CloseUpArray( SAH.dataHandle, SAH.elemSize);
      END;
      DEC( SAH.elemsUsed);

      (* Adjust SAH.savedPosit, loAtPosit, hiAtPosit.
      pos    -1  saved  +1
      holds lo-1  hi
      results:                 action:
            found              keep same high, lookup new low if possible.
                 found         look up new high if possible.
                       found   impossible
      *)
      IF posToZap < SAH.savedPosit THEN
        DEC( SAH.savedPosit);
        IF posToZap = 0 THEN
          SAH.loAtPosit := LowIndex;
        ELSE
          SAH.loAtPosit := LookupIndex( spar, posToZap-1) + 1;
        END;
      ELSE
        IF posToZap # SAH.savedPosit THEN HALT END;
        IF posToZap = SAH.elemsUsed THEN
          SAH.hiAtPosit := HighIndex;  (* there's nothing above here. *)
        ELSE
          SAH.hiAtPosit := LookupIndex( spar, posToZap);
        END;
      END;
(*      CHECK( spar, posToZap, index, FALSE);*)
    END;
  END; (* with spar *)
END RemoveElement; (* procedure *)


PROCEDURE GetElement
          ( VAR spar         : SparseArray;      (* in *)
                index        : IndexType;        (* in *)
                dataAdr      : SYSTEM.ADDRESS    (* in^out - size is fixed. *)
          );
  (* Fails if element does not exist. *)
  VAR
    posFound : CARDINAL;
    addr     : SYSTEM.ADDRESS;
BEGIN (* procedure GetElement *)
  IF (index < LowIndex) OR (index > HighIndex) THEN HALT END;
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    IF NOT FindIndex( spar, index, posFound) THEN
      HALT;
    END;
    addr := VStorage.LockMem( SAH.dataHandle) + posFound * SAH.elemSize;
    LowLevel.Move( addr, dataAdr, SAH.elemSize);
    EMS.DoNotCopyDataUnLocked;
    VStorage.UnLockMem( SAH.dataHandle);
  END; (* with spar *)
END GetElement; (* procedure *)


PROCEDURE LookupIndex( spar  : SparseArray; pos : CARDINAL) : IndexType;
  (* internal proc. pos must be less than elemsUsed. *)
  VAR
    ptr : IndexArrayPtr;
    index : IndexType;
BEGIN (* procedure LookupIndex *)
  WITH spar^ DO
    ptr   := VStorage.LockMem( SAH.indxHandle);
    index := ptr^[pos];
    EMS.DoNotCopyDataUnLocked;
    VStorage.UnLockMem( SAH.indxHandle);
    RETURN index;
  END;
END LookupIndex; (* procedure *)


PROCEDURE IndexAtPos( spar  : SparseArray; pos : CARDINAL) : IndexType;
  (* internal proc. Uses savedPosit etc if possible.
    pos must be less than elemsUsed. *)
BEGIN
  WITH spar^ DO
    IF pos >= SAH.elemsUsed THEN HALT END;
    IF pos = SAH.savedPosit THEN
      RETURN SAH.hiAtPosit;
    ELSIF pos + 1 = SAH.savedPosit THEN
      RETURN SAH.loAtPosit - 1;
    ELSE
      RETURN LookupIndex( spar, pos);
    END;
  END; (* with spar^ *)
END IndexAtPos;


PROCEDURE IndexAfter
          ( VAR spar         : SparseArray;      (* in *)
                indexIn      : IndexType;        (* in *)
            VAR indexOut     : IndexType         (* out *)
          )                  : BOOLEAN;          (* out - any after? *)
  (* Returns the index following the (possibly non-existent) indexIn. *)
  VAR
    posFound : CARDINAL;
BEGIN
  IF (indexIn < LowIndex) OR (indexIn > HighIndex) THEN HALT END;
  IF spar^.SAH.identifier # IDValue THEN HALT END;
  IF FindIndex( spar, indexIn, posFound) THEN
    INC(posFound);
  END;
  IF posFound = spar^.SAH.elemsUsed THEN
    RETURN FALSE;
  END;
  indexOut := IndexAtPos( spar, posFound);
  IF indexOut <= indexIn THEN HALT END;
  RETURN TRUE;
END IndexAfter;


PROCEDURE IndexBefore
          ( VAR spar         : SparseArray;      (* in *)
                indexIn      : IndexType;        (* in *)
            VAR indexOut     : IndexType         (* out *)
          )                  : BOOLEAN;          (* out - any before? *)
  (* Returns the index preceding the (possibly non-existent) indexIn. *)
  VAR
    posFound : CARDINAL;
    dumbool : BOOLEAN;
BEGIN
  IF (indexIn < LowIndex) OR (indexIn > HighIndex) THEN HALT END;
  IF spar^.SAH.identifier # IDValue THEN HALT END;
  dumbool := FindIndex( spar, indexIn, posFound);
  IF posFound = 0 THEN
    RETURN FALSE;
  END;
  DEC(posFound);
  indexOut := IndexAtPos( spar, posFound);
  IF indexOut >= indexIn THEN HALT END;
  RETURN TRUE;
END IndexBefore;


PROCEDURE FirstIndex
          ( VAR spar         : SparseArray;      (* in *)
            VAR indexOut     : IndexType         (* out *)
          )                  : BOOLEAN;          (* out - any? *)
BEGIN
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    IF SAH.elemsUsed = 0  THEN
      RETURN FALSE;
    END;
    indexOut := IndexAtPos(spar, 0);
    RETURN TRUE;
  END;
END FirstIndex;


PROCEDURE LastIndex
          ( VAR spar         : SparseArray;      (* in *)
            VAR indexOut     : IndexType         (* out *)
          )                  : BOOLEAN;          (* out - any? *)
BEGIN
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    IF SAH.elemsUsed = 0  THEN
      RETURN FALSE;
    END;
    indexOut := IndexAtPos(spar, SAH.elemsUsed - 1);
    RETURN TRUE;
  END;
END LastIndex;




PROCEDURE MissingIndexAfter
          ( VAR spar         : SparseArray;      (* in *)
                indexIn      : IndexType;        (* in *)
            VAR indexOut     : IndexType         (* out *)
          );
  (* Returns the first missing index following indexIn.
    Always succeeds, by going past end of array if necessary.
  *)
  VAR
    pos : CARDINAL;
    ptr : IndexArrayPtr;
BEGIN
  IF (indexIn < LowIndex) OR (indexIn > HighIndex) THEN HALT END;
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT END;
    IF FindIndex( spar, indexIn, pos) THEN
      INC(pos);
    END;
    ptr   := VStorage.LockMem( SAH.indxHandle);
    indexOut := indexIn;
    LOOP
      INC(indexOut); (* next candidate for missing index, in position pos. *)
      IF (pos = SAH.elemsUsed) OR  (indexOut # ptr^[pos]) THEN
        EXIT;                (* sure nuff, it's missing. *)
      END;
      INC(pos);
    END; (* loop  *)
    EMS.DoNotCopyDataUnLocked;
    VStorage.UnLockMem( SAH.indxHandle);
  END; (* with spar^ *)
END MissingIndexAfter;


PROCEDURE MissingIndexBefore
          ( VAR spar         : SparseArray;      (* in *)
                indexIn      : IndexType;        (* in *)
            VAR indexOut     : IndexType         (* out *)
          )                  : BOOLEAN;          (* out - any before? *)
  (* Returns the first missing index preceding indexIn. *)
  (**** Assumes (incorrectly??) that LowIndex+1 is lowest possible index. *)
  VAR
    dumbool : BOOLEAN;
    pos : CARDINAL;
    ptr : IndexArrayPtr;
    ok  : BOOLEAN;
BEGIN
  IF (indexIn < LowIndex) OR (indexIn > HighIndex) THEN HALT END;
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT END;
    dumbool := FindIndex( spar, indexIn, pos);
    ptr   := VStorage.LockMem( SAH.indxHandle);
    indexOut := indexIn;
    ok := TRUE;
    LOOP
      IF indexOut <= SmallestActualIndex THEN
        ok := FALSE;         (* there's nothing smaller, so search failed. *)
        EXIT;
      END;
      DEC(indexOut);         (* next candidate for missing index. *)
      IF pos = 0 THEN
        EXIT;                (* yes, it's missing, because there are no more. *)
      END;
      DEC(pos);
      IF (indexOut # ptr^[pos]) THEN
        IF indexOut < ptr^[pos] THEN HALT END;
        EXIT;                (* yes, missing, because next value is smaller. *)
      END;
    END; (* loop  *)
    EMS.DoNotCopyDataUnLocked;
    VStorage.UnLockMem( SAH.indxHandle);
    RETURN ok;
  END; (* with spar^ *)
END MissingIndexBefore;


PROCEDURE NIndexes( VAR spar : SparseArray) : CARDINAL;
BEGIN
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    RETURN SAH.elemsUsed;
  END;
END NIndexes;


PROCEDURE InitSearch
          ( VAR spar         : SparseArray;      (* in *)
                firstIndex   : IndexType;        (* in - first to search *)
                lastIndex    : IndexType;        (* in - last to search *)
            VAR firstPos     : CARDINAL;         (* out - pos of 1st elem *)
            VAR firstAddr    : SYSTEM.ADDRESS;   (* out - ptr to 1st elem *)
            VAR incAddr      : INTEGER;          (* out - increment of addr *)
            VAR searchCount  : CARDINAL          (* out - # elements to check *)
          )                  : BOOLEAN;          (* out - any to check? *)
  (* If returns false, then other outputs are undefined. If true, then
    data handle for this array is locked, and other outputs are set.
  *)
  VAR
    forward : BOOLEAN;
    lastPos : CARDINAL;
BEGIN (* procedure InitSearch *)
  IF (firstIndex < LowIndex) OR (firstIndex > HighIndex) THEN HALT END;
  IF (lastIndex < LowIndex) OR (lastIndex > HighIndex) THEN HALT END;
  WITH spar^ DO
    IF SAH.identifier # IDValue THEN HALT; END;
    forward := firstIndex <= lastIndex;
    searchCount := 0;
    IF NOT FindIndex( spar, firstIndex, firstPos) AND NOT forward THEN
      IF firstPos = 0 THEN
        RETURN FALSE;
      END;
      DEC( firstPos);
    END;
    IF NOT FindIndex( spar, lastIndex, lastPos) AND forward THEN
      IF lastPos = 0 THEN
        RETURN FALSE;
      END;
      DEC( lastPos);
    END;
    IF forward THEN
      IF firstPos > lastPos THEN
        RETURN FALSE;
      END;
      searchCount := lastPos - firstPos + 1;
      incAddr := SAH.elemSize;
    ELSE
      IF firstPos < lastPos THEN
        RETURN FALSE;
      END;
      searchCount := firstPos - lastPos + 1;
      incAddr := -VAL(INTEGER, SAH.elemSize);
    END;
    firstAddr := VStorage.LockMem( SAH.dataHandle) + firstPos * SAH.elemSize;
  END; (* with spar^ *)
  RETURN TRUE;
END InitSearch; (* procedure *)


PROCEDURE EndSearch( VAR spar : SparseArray);
BEGIN
  EMS.DoNotCopyDataUnLocked;
  VStorage.UnLockMem( spar^.SAH.dataHandle);
END EndSearch; (* procedure *)



PROCEDURE SearchElement
          ( VAR spar         : SparseArray;      (* in *)
                firstIndex   : IndexType;        (* in - first to search *)
                lastIndex    : IndexType;        (* in - last to search *)
                dataAdr      : SYSTEM.ADDRESS;   (* in - for what to search *)
            VAR foundElem    : IndexType         (* out - where data found *)
          )                  : BOOLEAN;          (* out - whether data found *)
  (* Search for an entire data element, pointed to by dataAdr.
    Direction of search is determined by firstElem, lastElem.
    **** proc SearchElement now only implemented for 1-byte elements.
  *)
  TYPE
    PB = POINTER TO SYSTEM.BYTE;
  VAR
    firstPos : CARDINAL;
    elemAddr : SYSTEM.ADDRESS;
    incAddr  : INTEGER;
    elemCount: CARDINAL;
    signedCount : INTEGER;
    foundCount : INTEGER;
    pb : PB;
BEGIN (* procedure SearchElement *)
  IF NOT InitSearch( spar, firstIndex, lastIndex,
                     firstPos, elemAddr, incAddr, elemCount)
  THEN
    RETURN FALSE;
  END;
  IF ABS(incAddr) # 1 THEN HALT END; (**** Not implemented yet. *)
  pb := PB(dataAdr);
  signedCount := VAL(INTEGER, elemCount) * incAddr;
  foundCount := LowLevel.ScanEQ( signedCount, pb^, elemAddr);
  EndSearch( spar);
  IF foundCount = signedCount THEN
    RETURN FALSE;
  END;
  foundElem := IndexAtPos( spar, VAL(INTEGER, firstPos) + foundCount);
  RETURN TRUE;
END SearchElement;


PROCEDURE SearchString
          ( VAR spar         : SparseArray;      (* in *)
                firstIndex   : IndexType;        (* in - first to search *)
                lastIndex    : IndexType;        (* in - last to search *)
            VAR string       : ARRAY OF CHAR;    (* in - search for what? *)
            VAR foundElem    : IndexType         (* out - where data found *)
          )                  : BOOLEAN;          (* out - whether data found *)
  (* Search for a string contained within some data element.
    Direction of search is determined by firstElem, lastElem.
    Search string should be upper case: target string will be CAPitalized
    before search. Target string (in sparse array) MUST be zero-terminated.
    **** Not a very efficient implementation of proc SearchString.
  *)
  CONST
    LongestString = 500;     (* arbitrary; strings should always be 0-term *)
  TYPE
    LongString = ARRAY [0..LongestString] OF CHAR;
    PLS = POINTER TO LongString;
  VAR
    targetCopy : LongString;
    firstPos : CARDINAL;
    elemAddr : SYSTEM.ADDRESS;
    incAddr  : INTEGER;
    elemCount, countElems : CARDINAL;
    signedCount : INTEGER;
    foundCount : INTEGER;
    pls : PLS;
    len : CARDINAL;
    relPosFound : INTEGER;
BEGIN (* procedure SearchString *)
  IF NOT InitSearch( spar, firstIndex, lastIndex,
                     firstPos, elemAddr, incAddr, elemCount)
  THEN
    RETURN FALSE;
  END;
  countElems := 0;
  LOOP
    pls := PLS(elemAddr);
    (**** If search target is not zero-terminated, this could
      ***  cause memory protection error.
    *)
    len := M2Strings.Length( pls^);
    LowLevel.Move( pls, SYSTEM.ADR(targetCopy), len+1 );
    StrEdit.CAPstr( targetCopy);
    IF PosUtils.Pos( string, targetCopy) <= HIGH(targetCopy) THEN
      EndSearch( spar);
      IF incAddr > 0 THEN
        relPosFound := countElems;
      ELSE
        relPosFound := - VAL(INTEGER, countElems);
      END;
      foundElem := IndexAtPos( spar, VAL(INTEGER, firstPos) + relPosFound);
      RETURN TRUE;
    END;
    INC(countElems);
    IF countElems = elemCount THEN
      EndSearch( spar);
      RETURN FALSE;
    END;
    (*$R-*)
      elemAddr.OFFSET := elemAddr.OFFSET + CARDINAL(incAddr);(****NOT PORTABLE*)
    (*$R=*)
  END; (* loop  *)
END SearchString;


END SparsArrays. (* implementation module *)
(* CRC = 29544;107 09 09 21 04 40 *)
