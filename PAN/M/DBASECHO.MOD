IMPLEMENTATION MODULE DbaseChoices;
(*
Copyright (c) Delta Software, 1988-2008. All rights reserved.
System:     PASS
Last Edit:  August 2, 2008
Author:     Jonathan March/Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description:
  Procedures to provide a generic interface for applying keystroke actions
  to selected Dbase records.  Closely related to DbaseZoom; can provide the
  final action at the end of a user zoom chain through the dBase files.
  Dependent on the DbaseDictionary.

Revision History:
  November, 1989 - mbc.  Created module with code from DbaseZoom.ChoiceFromDBFile.
  November, 1989 - mbc.  Initial implementation - addition of procs
    ChoiceKeyHandler, DeleteChoice, BuildChoiceFrame, DeleteToEndOfFrame.
  December 8, 1989 - mbc.  Changed choice key testing mechanism to use
    ScrnUtil1.WhichChoiceKey.
  January 8, 1990 - mbc.  Better control over bottom prompt line.
  January 18, 1990 - mbc.  Restructuring of ChoiceFromDBFile.
  February 10, 1990 - mbc.  Bug in finding otherKeySeq for multi-key zooms.
    (ChoiceFromDBFile).
  March 18, 1990 - move some globals to DEF file so handler can be used
    more generically.
  March 31, 1990 - mbc.  Add landingField parameter to ChoiceFromDBFile.
  June 1, 1990 - fix bug in GetChoiceFromFrame; must exit if all items
    in choice list have been deleted, else can crash. Tidy up.
  February 5, 1991 - mbc.  Add parameter to ChoiceFromDBFile; proc which
    determines whether a record is to be listed or not.
  March 30, 1991 - remove Pop/PushFrame; use Frames3 instead.
  April 7, 1991 - use new shorthand FIL. (Note, did not add any clarity!)
  November 15, 1992 - remove MaxNumRecs, which limited # of choices to 200
    arbitrarily. Has no impact on memory use.
  December 1, 1992 - use new PosUtils.EqualVal when needed.
  December 3, 1992 - remove unreferenced imports.
  November 13-14, 1993 - enhance ChoiceFromDBFile to only fill frame one screen
    at a time- first step is to reorganize the proc to be a little clearer.
  November 14, 1993 - add more enums to ChoiceResultType to support new
    feature (for speed and memory) of only filling choice display frame
    one screen at a time. Process some keystrokes (PgUp etc) directly in
    ChoiceKeyHandler, and then handle all this in GetChoiceFromFrame.
    Remove global vars, and pass additional params to main proc, and
    save them in HandlerParamsType. I think this now makes this module
    recursive and re-entrant.
    Testing to see if reading file backwards is quicker (especially
    for reading group file).
  May 9, 1994 - use new dictionary field FLD.choiceWid to adjust width
    of fields selectively during a choices display.
  November 17, 1994 - in BuildChoiceFrame, force choice "menu" string
    length to be exact, to prevent AddMenuItem from left-justifying it.
    Also permit choice display width to be greater than field width.
    And make new dynamically constructed header in choice screen
    (uses new dictionary field FLD.choiceHead).
  April 2, 1995 - lower the burden of Choices on the stack by defining
    new const MaxChoiceField and using it to limit arrays on stack.
  November 16-20, 2007 - Previously, created a picklist (GenList)
    of choice strings  <= 77 chars.
    For a list of thousands of group records, this had several problems:
    1. Exhausts DOS memory because each element requires an 18 byte link record.
    2. Even with EMS, but especially with XMS, sort is unacceptably slow
       (e.g. with 2000 records, 6 minutes on a 2 GHz CPU)
    Now only save the keys and record numbers, 22 bytes, 744 per 16 KB
    buffer in XEMS. So DOS usage is negligible, each buffer can be quickly
    sorted in cache, and multiple buffers can be merged.
    Also made sorting case-insensitive.
    The choice strings are now created on the fly from the record numbers
    when displaying each choice screen (perhaps not feasible 20 years ago).
    Deleted records are still shown (key only) on screen during the call
    when they were deleted.
  August 2, 2008 - DiagLog2 is now part of DiagLog.

  **** To do: evaluate whether to write proc Compare in assembler.
  ***    Does not seem necessary at present (11/2007); perhaps with 64K records.
*)
IMPORT SYSTEM;
(* PMI *)
IMPORT BigSets, ScrnTypes, M2Strings, ControlUtils, FramePainter;
FROM GenLists IMPORT
  GenList, NewList, ListInsert, GetElmt, ListDelete,
  DisposeList, ListLength;
IMPORT InputManager;
FROM KbdInput      IMPORT KeyNumSet;
IMPORT Key;
FROM ModBase3  IMPORT GetField, ReadDBRec, Deleted, DeleteRecord, MaxField;
FROM Numbers   IMPORT Max, Min;
FROM PosUtils  IMPORT Equal, EqualVal;
FROM ScrnTypes IMPORT
  DisplayFrame, AFrameName, InputFieldPtr, ContinueInput, CancelInput;
FROM ScrnUtl1  IMPORT GetFieldPtr;
FROM StrConv   IMPORT CardinalToStr, StrToCardinal;
IMPORT StrEdit;
FROM StrEdit   IMPORT Append, CAPstr;
IMPORT UserOps;
IMPORT VStorage, EMS, MemCache;

(* JDM *)
IMPORT DbaseDictionary;
FROM DbaseDictionary IMPORT DataDictionary, FileSeqNum, FileHeader,
  KeyNumRange;
FROM DbaseZoom IMPORT ViewRecordInFrame;
FROM DBMisc    IMPORT PDBF;
FROM DBOps1    IMPORT SortActionType;
FROM Frames2   IMPORT AddFrameToScreen;
FROM GenList2  IMPORT Alphabetize, ReverseAlphabetize;
FROM RecKeySets IMPORT GetFromRecKeySet, RecKeySet, RecKeyInitialized;
IMPORT Frames3;
IMPORT PassError;
IMPORT DiagLog;

CONST
  ChoiceHeaderFieldName = "ColumnHeader";
  MaxChoiceField = 20;       (* highest field we expect to be visible in choices. *)

TYPE
  HandlerParamsType =
    RECORD
      dict    : DataDictionary;   (* for fileSeq lookup *)
      fileSeq : FileSeqNum;       (* instance of db in dict *)
      db      : PDBF;             (* database file displayed *)
      prevKeyHandler   : UserOps.AKeyHandler; (* last used *)
      choiceResult     : ChoiceResultType; (* enum *)
      choiceFrameName  : AFrameName;       (* double check *)
      choiceKeySet     : KeyNumSet;
      choiceActionProc : KeyActionProcType;
    END; (* RECORD *)

VAR
  handlerParams : HandlerParamsType;   (* global parameters for key handler *)

PROCEDURE ChoiceKeyHandler
          (     frame        : DisplayFrame;     (* in *)
            VAR LastKey      : CARDINAL;         (* in/out *)
            VAR NextFrame    : AFrameName        (* out - next frame *)
          );
  (* This (or a similar) key handler is called for every keystroke hit from
    within ControlFrame, which is called in ChoiceFromDBFile. Its parameters
    of operation are stored in handlerParams, which was set by the current
    recursion level of ChoiceFromDBFile.
    Some interesting keystrokes are processed directly.
    If the keystroke is in choiceKeySet, then it calls choiceActionProc.
    If no interesting keystrokes are found, or if the display frame is
    not the one expected (e.g. a help screen), then it passes the keystroke
    to prevKeyHandler.
    The field that the pointer bar is currently on is determined (based
    on the dictionary and the fileSeq, and that dBase record is read.
    The result is reported back via choiceResult, which defaults to noAction.
  *)

  VAR
    fieldPtr  : InputFieldPtr;         (* Get access to record number *)
    recno     : CARDINAL;              (* dBase record number to read *)

  PROCEDURE ReturnResult( result : ChoiceResultType);
  BEGIN
    handlerParams.choiceResult := result;
    NextFrame := CancelInput;
    LastKey := 0;
  END ReturnResult;

  PROCEDURE ChangeCurrent( n : CARDINAL);
  BEGIN
    (* Wipe out old pointer bar and replace with new one. *)
    FramePainter.RedrawField( frame, frame^.CurrentField, FALSE );
    frame^.CurrentField := n;
    FramePainter.RedrawField( frame, n, TRUE );
    NextFrame := "MovePointerBar";
    LastKey := 0;
  END ChangeCurrent;

BEGIN (* procedure ChoiceKeyHandler *)
  IF Equal( frame^.ThisFrame, handlerParams.choiceFrameName ) THEN
    (* some keys can be processed directly now: *)
    CASE LastKey  OF
        Key.CtrlPgUp : ReturnResult( firstPage); RETURN;
      | Key.CtrlPgDn : ReturnResult( lastPage);  RETURN;
      | Key.PgUp     : ReturnResult( prevPage);  RETURN;
      | Key.PgDn     : ReturnResult( nextPage);  RETURN;
      | Key.Home     : ChangeCurrent(1); RETURN;
      | Key.End      : ChangeCurrent(ListLength(frame^.FieldList)); RETURN;
      ELSE
    END;
    IF BigSets.InSet( handlerParams.choiceKeySet , LastKey ) THEN
      GetFieldPtr( frame, frame^.CurrentField, fieldPtr );
      IF NOT StrToCardinal( fieldPtr^.ReturnVal, 0, recno ) THEN
        NextFrame := ContinueInput;
        RETURN;                (* ignore recno unless good value *)
      END; (* if NOT *)
      (* position for action *)
      ReadDBRec( handlerParams.db^, VAL( LONGINT, recno ));
      handlerParams.choiceActionProc
                    ( frame, LastKey, handlerParams.db, VAL(LONGINT, recno),
                      handlerParams.choiceResult );
      IF handlerParams.choiceResult = delete THEN
        NextFrame := CancelInput;
      ELSE
        NextFrame := ContinueInput;
      END;
      LastKey := 0;
      RETURN;
    END; (* if BigSets.InSet *)
  END; (* if Equal *)
  (* The key hit is not processed here.  Execute prev. key handler. *)
  handlerParams.prevKeyHandler( frame, LastKey, NextFrame );
END ChoiceKeyHandler; (* procedure *)


PROCEDURE ChoiceActionDelete
          (   frame          : DisplayFrame;     (* in - read record into *)
              LastKey        : CARDINAL;         (* in - key hit in COntrolFrame *)
              db             : PDBF;             (* in - pointer to dBase file *)
              recno          : LONGINT;          (* in - record pointed to *)
          VAR result         : ChoiceResultType  (* out - what action to take *)
          );
  (* This is one example of a ChoiceAction type procedure, which *)
  (* is called by ChoiceKeyHandler when a key in the global choiceKeySet *)
  (* is hit while the list of dBase records to choose from is being  *)
  (* displayed.  Before this routine can be called, ChoiceActionProc *)
  (* must be set to DeleteChoice and choiceKeySet must be loaded. *)
  (* This procedure deletes the record pointed to from the database db *)
  (* Note that recno is not used; some other ChoiceActionProc may use it. *)
  CONST
    DeleteFrameName = "DeleteThisRecord";
  VAR
    nextFrame : AFrameName;            (* result from ControlFrame *)
    saveScreen    : Frames3.KeepScreenType;
    tempFrame     : ScrnTypes.DisplayFrame;
    dispFile      : ScrnTypes.DisplayFile;

BEGIN (* procedure ChoiceActionDelete *)
  (* process only the one key, Delete *)
  IF (LastKey = Key.Del) THEN
    (**** The following 6 or so lines are inefficient; unnecessary saves. *)
    Frames3.InitFrameAndSaveScreen( tempFrame, saveScreen);
    dispFile := frame^.FromFile;
    tempFrame^.FromFile := dispFile;
    ViewRecordInFrame( handlerParams.dict, handlerParams.fileSeq, recno,
                      tempFrame, DeleteFrameName );
    AddFrameToScreen( dispFile, "DeleteVerifyBottom" );
    Frames3.SimpleMenu( dispFile, "ChoiceDeleteVerify", nextFrame);
    Frames3.CloseFrameAndRestoreScreen( tempFrame, saveScreen);

    IF EqualVal( nextFrame, "YES") THEN
      DeleteRecord( db^ );      (* Delete current record *)
      result := delete;         (* Signal delete key to ChoiceFromDBFile *)
    ELSE
      result := noAction;              (* Didn't do anything *)
    END; (* if Equal *)
  ELSE
    result := noAction;                (* Actually an error! *)
  END; (* if LastKey *)
END ChoiceActionDelete; (* procedure *)


PROCEDURE ChoiceActionNoDelete
          (   fromFrame      : ScrnTypes.DisplayFrame; (* in-read record into *)
              LastKey        : CARDINAL;      (* in - key hit in COntrolFrame *)
              db             : PDBF;            (* in - pointer to dBase file *)
              recno          : LONGINT;          (* in - record pointed to *)
          VAR result         : ChoiceResultType  (* out - what action to take *)
          );
  (* Called when DEL key hit during choices, but user does not have *)
  (* high enough authorization to to this. *)
BEGIN (* procedure ChoiceActionNoDelete *)
  IF (LastKey = Key.Del) THEN
    PassError.MessageBox2(
      "You are not running with a high enough authorization ",
      "level to delete any records from this file. ");
  END;
  result := noAction;
END ChoiceActionNoDelete; (* procedure *)


PROCEDURE ChoiceFromDBFile
          (     dict         : DataDictionary;   (* in - where to find file *)
                fileHead     : FileHeader;       (* in - file to choose from *)
                sortAction   : SortActionType;   (* in - Order for records *)
                frame        : DisplayFrame;     (* in - Where to display *)
                keyValues    : RecKeySet;        (* in - to choose records *)
                selectedFieldKeySeq : KeyNumRange; (* in - key used *)
                keyPos       : KeyPosType;       (* in - position in file *)
                listThisRec  : ListThisRecProcType; (* in - list if TRUE *)
                keySet       : KeyNumSet;        (* in - what keys to grab *)
                keyHandler   : UserOps.AKeyHandler;(* in- what handler to use *)
                actionProc   : KeyActionProcType;(* in - what worker proc. *)
          VAR   landingField : CARDINAL          (* in/out - pointer bar pos *)
          )                  : LONGINT;
  (* Reads a dbase file into a frame and allows the user to choose a
    record to perform some action on.  Returns the record number in db
    returns 0 if no record selected.
  *)

  CONST
    LeftMargin = 2;       (* width of left margin, including any box. *)
    MaxChooseString = 77;
    AdjustableFieldWidth = 99; (* this display width means to squeeze it in. *)
  TYPE
    TChoiceString = ARRAY [0..MaxChooseString] OF CHAR;

  CONST
    KeyLength = 20; (* for simplicity; actually group key length is only 5 at present *)
  TYPE
    TKeyRec =
      RECORD
        keyString : ARRAY [0..KeyLength-1] OF CHAR;
        recnum : CARDINAL; (* in dbase file *)
      END; (* record  *)

  VAR
    oldHandlerParams : HandlerParamsType;        (* for future recursion *)
    savePrompting : BOOLEAN;
(*    pickList : GenList;*)
    pickListCount : CARDINAL;
    returnFrame : AFrameName;         (* value returned by ControlFrame. *)
    rowsPerPage : CARDINAL;
    columnHeads : TChoiceString;

  CONST
    MaxBufSize = 16*1024;  (* 1/4 of XEMS cache area *)
    MaxRecNum = MAX(CARDINAL); (**** current limitation will need to be increased *)
    KeyRecSize = SYSTEM.SIZE(TKeyRec);  (* 22 *)
    KeyRecsPerBuf = MaxBufSize DIV KeyRecSize; (* 788 *)
    MaxNumKeyRecBufs = 1 + (MaxRecNum-1) DIV KeyRecsPerBuf; (* 90 *)
  TYPE
    TKeyRecBufNumRange = [0..MaxNumKeyRecBufs]; (* deliberately one more than actual *)
    TKeyRecBuf = ARRAY [0..KeyRecsPerBuf-1] OF TKeyRec;
    PKeyRecBuf = POINTER TO TKeyRecBuf;
  CONST
    KeyRecBufSize = SYSTEM.SIZE(TKeyRecBuf);
  VAR
    keyRecBufHandles : ARRAY [0..MaxNumKeyRecBufs-1] OF VStorage.MemHandle;
    lockedBufHandle : VStorage.MemHandle;

    (* these values are set in ReadAllFieldSpecs and used in ComposeChoiceString: *)
    maxPossibleChoiceField : CARDINAL;
    fieldPoss     : ARRAY [1..MaxChoiceField] OF CARDINAL;
    displayWidths : ARRAY [1..MaxChoiceField] OF CARDINAL;


  PROCEDURE ComposeChoiceString( VAR choiceString : ARRAY OF CHAR; allFields : BOOLEAN);
    VAR
      concatLength : CARDINAL;
      fieldSeqNum  : CARDINAL;
      dispWidth : CARDINAL;
      oneField  : TChoiceString;
      dumbool : BOOLEAN;
  BEGIN
    (* use this record.  Build up and put in record pickList *)
    choiceString[0] := 0c;
    concatLength := 0;
    fieldSeqNum := 1;
    WHILE (fieldSeqNum <= maxPossibleChoiceField) AND
          (concatLength < HIGH(choiceString)-1)
    DO
      dispWidth := displayWidths[fieldSeqNum];
      IF dispWidth # 0 THEN
        GetField( fileHead.FIL.subFile^, fieldPoss[fieldSeqNum],
                   oneField, dumbool);
        IF NOT allFields THEN
          (* key only, for sorting *)
          StrEdit.CAPstr(oneField);
        END;
        IF dispWidth = AdjustableFieldWidth THEN
          StrEdit.CrunchBlanks( oneField);
        ELSE
          (* Append blanks because SetLength doesn't; i.e. permit
            display width to be bigger than field width *)
          StrEdit.Append( oneField, "     ");
          StrEdit.SetLength( oneField, dispWidth);
        END;
        Append( oneField, " ");
        Append(choiceString, oneField);
        INC( concatLength, M2Strings.Length(oneField));
      END;
      INC( fieldSeqNum);
      IF NOT allFields THEN
        RETURN;
      END;
    END; (* while *)
  END ComposeChoiceString;

  PROCEDURE NothingLocked;
  BEGIN
    lockedBufHandle := VStorage.MemHandle(NIL);
  END NothingLocked;

  PROCEDURE Lock( handle : VStorage.MemHandle ) : PKeyRecBuf;
  BEGIN
    Unlock;
    lockedBufHandle := handle;
    RETURN VStorage.LockMem(handle);
  END Lock;

  PROCEDURE Unlock;
  BEGIN
    IF lockedBufHandle <> VStorage.MemHandle(NIL) THEN
      VStorage.UnLockMem( lockedBufHandle);
      lockedBufHandle := VStorage.MemHandle(NIL);
    END;
  END Unlock;

  PROCEDURE SetKeyBufNumAndPos( keyIndex : CARDINAL; VAR keyBufNum, keyBufPos : CARDINAL );
  BEGIN
    keyBufNum := keyIndex DIV KeyRecsPerBuf;
    keyBufPos := keyIndex MOD KeyRecsPerBuf;
  END SetKeyBufNumAndPos;

  PROCEDURE SelectRecsForChoice();
    (* Make a pickList with one element for each selected record.
      Selects records from the database file that will later be presented
      for the user to choose from.
      May make two passes through the file, if there is a second key field.
      Then the first pass tries to match the first key (as well as any user
      criteria). If none are found, then a second pass (relaxed), just uses
      the user criteria.
    *)
    VAR
      oneField  : TChoiceString;
      keyRec : TKeyRec;
      recno     : CARDINAL;
      dumbool   : BOOLEAN;
      relaxed   : BOOLEAN;             (* TRUE if record-matching off *)
      (* vars for matching records on non-zoomed key field values *)
      otherKeySeq  : CARDINAL;           (* may need to be an array *)
      otherKeyVal  : ARRAY [0..80] OF CHAR;        (* string to match *)
      keyBufPos, keyBufNum : CARDINAL;
      pKeyBuf : PKeyRecBuf;

    PROCEDURE ReadAllFieldSpecs;
      (* and constructs the field header line. *)
      VAR
        fieldSeqNum : CARDINAL;
        fieldHead   : DbaseDictionary.FieldHeader;
        aColHead    : DbaseDictionary.AnyFieldType;
        headerDone  : BOOLEAN;
        len         : CARDINAL;
        headerLength: CARDINAL;
    BEGIN
      columnHeads  := "";
      headerDone   := FALSE;
      headerLength := 0;
      maxPossibleChoiceField := Min(fileHead.FIL.nFieldsInFile, MaxChoiceField);
      FOR fieldSeqNum := 1 TO maxPossibleChoiceField DO
        DbaseDictionary.GetFieldHeadBySeq( fileHead, fieldSeqNum, fieldHead);
        fieldPoss[ fieldSeqNum] := fieldHead.FLD.fieldPos;
        displayWidths[ fieldSeqNum] := fieldHead.FLD.choiceWid;
        IF NOT headerDone AND (fieldHead.FLD.choiceWid # 0) THEN
          M2Strings.Assign( fieldHead.FLD.choiceHead, aColHead);
          IF fieldHead.FLD.choiceWid = AdjustableFieldWidth THEN
            (* can't have any more fixed header after an adjustable field. *)
            headerDone := TRUE;
          ELSE
            (* adjust the length of aColHead to match the display width. *)
            len := M2Strings.Length( aColHead);
            IF len > fieldHead.FLD.choiceWid THEN
              len := fieldHead.FLD.choiceWid;
              StrEdit.SetLength( aColHead, len);
            ELSE
              WHILE len < fieldHead.FLD.choiceWid DO
                aColHead[len] := " ";
                INC(len);
                aColHead[len] := 0C;
              END; (* while *)
            END; (* if len *)
          END; (* if fieldHead.FLD.choiceWid *)
          StrEdit.Append( columnHeads, aColHead);
          StrEdit.Append( columnHeads, " ");
          INC( headerLength, len+1);
          IF headerLength >= MaxChooseString THEN
            headerDone := TRUE;
          END;
        END; (* if NOT *)
      END; (* for fieldSeqNum *)
      (* Now put the constructed header into the display frame: *)
      ControlUtils.ChangeField( frame, columnHeads, ChoiceHeaderFieldName,
                                FALSE(* no need preserve length *));
    END ReadAllFieldSpecs;


    PROCEDURE FindOtherKeyNum;
      (* find seq of a key other than the one used *)
      (* here, seq is just an index into the array of keys *)
      VAR
        keyIndex : CARDINAL;
    BEGIN
      (**** this fails if there is more than 1 other key.  No problem now, *)
      (**** but later?? *)
      otherKeySeq := 0;
      IF RecKeyInitialized( keyValues ) THEN
        FOR keyIndex := 1 TO fileHead.FIL.nKeys DO
          IF keyIndex # selectedFieldKeySeq THEN
            otherKeySeq := keyIndex;
          END; (* if keyPos *)
        END; (* for keyIndex *)
        IF otherKeySeq # 0 THEN
          GetFromRecKeySet( keyValues, otherKeySeq, otherKeyVal );
          CAPstr( otherKeyVal );             (* for comparison *)
        END; (* if otherKeySeq *)
      END; (* if keyPos[1] *)
    END FindOtherKeyNum;

  BEGIN (* procedure SelectRecsForChoice *)
    FindOtherKeyNum;
    IF otherKeySeq = 0  THEN
      relaxed := TRUE;                 (* read all records if no match poss. *)
    ELSE
      relaxed := FALSE;                (* first, try to match *)
    END;
    ReadAllFieldSpecs;
    pickListCount := 0;
    NothingLocked;
    LOOP
      FOR recno := VAL(CARDINAL, fileHead.FIL.subFile^.numofrecords) TO 1 BY -1 DO
        ReadDBRec( fileHead.FIL.subFile^, VAL(LONGINT,recno));
        IF NOT Deleted( fileHead.FIL.subFile^) THEN
          IF (NOT relaxed) THEN
            (* attempt to compare with other key's value *)
            GetField( fileHead.FIL.subFile^, keyPos[ otherKeySeq ],
                      oneField, dumbool );
            CAPstr( oneField );
          END;
          (* listThisRec will override other criteria if FALSE *)
          IF (relaxed OR Equal( oneField, otherKeyVal )) AND
              listThisRec()
          THEN
            keyRec.recnum := recno;
            ComposeChoiceString(keyRec.keyString, FALSE);
            SetKeyBufNumAndPos(pickListCount, keyBufNum, keyBufPos);
            IF keyBufPos = 0 THEN
              IF VStorage.IsAvailable( KeyRecBufSize) THEN
                IF NOT VStorage.AllocMem( keyRecBufHandles[keyBufNum], KeyRecBufSize) THEN
                  HALT;
                END;
                pKeyBuf := Lock( keyRecBufHandles[keyBufNum]);
              ELSE
                EXIT; (* out of memory, no point in looking for more records *)
              END;
            END; (* create new buffer *)
            pKeyBuf^[keyBufPos] := keyRec;
            INC(pickListCount);
          END;
        END; (* if NOT *)
      END; (* for recno *)
      IF relaxed OR (pickListCount # 0) THEN
        EXIT;
      END;
      relaxed := TRUE;                 (* look for any records there *)
    END; (* loop *)

    Unlock;
  END SelectRecsForChoice; (* procedure *)

  PROCEDURE SortRecs;
    TYPE
      TSortBufNumRange = [0..3];
    CONST (* 2 sorted bufs (input into merge) and 2 merged bufs (output from merge) *)
      SB0 = 0;
      SB1 = 1;
      MB2 = 2;
      MB3 = 3;

    VAR
      sortBufHandles : ARRAY TSortBufNumRange OF VStorage.MemHandle;
      sortBufPtrs : ARRAY TSortBufNumRange OF PKeyRecBuf;
      mainBufNum0, mainBufNum1 : TKeyRecBufNumRange;
      lastBufNum, numBufs : TKeyRecBufNumRange;
      numKeysInLastBuf : CARDINAL;
      tempPtr : PKeyRecBuf;

    PROCEDURE Alloc( n : TSortBufNumRange ) : BOOLEAN;
      (* only used to alloc merge bufs (sort bufs 2 & 3) - 0 & 1 already exist. *)
    BEGIN
      IF VStorage.AllocMem( sortBufHandles[n], KeyRecBufSize) THEN
        RETURN TRUE;
      END;
      PassError.MessageBox1("XMS memory shortage - cannot sort records");
      RETURN FALSE;
    END Alloc;

    PROCEDURE Dealloc( n : TSortBufNumRange);
    BEGIN
      VStorage.DeallocMem( sortBufHandles[n], KeyRecBufSize)
    END Dealloc;

    (****
    PROCEDURE LogBuf( msg : ARRAY OF CHAR; n : CARDINAL);
    BEGIN
      DiagLog.Card(n);
      DiagLog.MsgAddrEOL(msg, SYSTEM.ADDRESS(sortBufHandles[n]));
    END LogBuf;

    PROCEDURE LogAllBufs(msg : ARRAY OF CHAR);
      VAR
        i : CARDINAL;
    BEGIN
      DiagLog.EOL;
      FOR i := 0 TO 3 DO
        LogBuf(msg, i);
      END;
      DiagLog.EOL;
    END LogAllBufs;
    ***)

    PROCEDURE Lock( n : TSortBufNumRange );
    BEGIN
      sortBufPtrs[n] := VStorage.LockMem( sortBufHandles[n]);
(*      LogBuf(" LCK ", n);*)
(*      LogAllBufs(" postlock ");*)
    END Lock;

    PROCEDURE Unlock( n : TSortBufNumRange );
    BEGIN
      VStorage.UnLockMem( sortBufHandles[n]);
(*      LogBuf(" ULK ", n);*)
(*      LogAllBufs(" postunlock ");*)
    END Unlock;

    PROCEDURE NKeysInBuf( n : TKeyRecBufNumRange ) : CARDINAL;
    BEGIN
      IF n <> lastBufNum THEN
        RETURN KeyRecsPerBuf;
      ELSE
        RETURN numKeysInLastBuf;
      END;
    END NKeysInBuf;

    PROCEDURE SetLockSortBuf( n : TSortBufNumRange; mainBufNum : TKeyRecBufNumRange );
    BEGIN
      sortBufHandles[n] := keyRecBufHandles[mainBufNum];
      Lock(n);
      IF mainBufNum0 = 0 THEN
        Sort(n, NKeysInBuf(mainBufNum)); (* only do within-buf sorts on first pass *)
      END;
    END SetLockSortBuf;

    PROCEDURE Compare( VAR k1, k2 : TKeyRec ) : BOOLEAN;
      (* return: are elements in order (as specified by sortAction)? *)
      VAR
        i : CARDINAL;
        c1, c2 : CHAR;
    BEGIN
      (**** TESTING
      IF k1.recnum = 0AAAAH THEN
        HALT;
      END;
      IF k2.recnum = 0AAAAH THEN
        HALT;
      END;
       ***)

      (**** good place for a little assembler *)
      FOR i := 0 TO KeyLength-1 DO
        c1 := k1.keyString[i];
        c2 := k2.keyString[i];
        IF c1 < c2 THEN
          RETURN sortAction = sortAscending;
        END;
        IF c2 < c1 THEN
          RETURN sortAction = sortDescending;
        END;
        IF c1 = 0C THEN
          RETURN TRUE;
        END;
      END; (* for *)
      RETURN TRUE;
    END Compare;

(**** Testing
    PROCEDURE LogBuf( str : ARRAY OF CHAR; p : PKeyRecBuf; n : CARDINAL);
      VAR
        i : CARDINAL;
    BEGIN
      DiagLog.MoreLog;
      DiagLog.EOL;
      DiagLog.Msg("====== log buf contents for ");
      DiagLog.MsgEOL(str);
      FOR i := 0 TO n-1 DO
        WITH p^[i] DO
          DiagLog.Msg(keyString);
          DiagLog.MsgCardEOL(" ", recnum);
        END;
      END;
      DiagLog.EOL;
      DiagLog.LessLog;
    END LogBuf;
***)

    PROCEDURE Sort( n : TSortBufNumRange; nelem : CARDINAL );
      (* shell sort from sedgewick, except sedgewick array is 1-based. *)
      VAR
        i, j, h : CARDINAL;
        v : TKeyRec;
        bufPtr : PKeyRecBuf;
    BEGIN
      bufPtr := sortBufPtrs[n];
(*      LogBuf("Pre-sort", bufPtr, nelem);*)
      h := 1;
      REPEAT
        h := 3*h+1
      UNTIL h > nelem;
      DEC(nelem);
      REPEAT
        h := h DIV 3;
        FOR i := h TO nelem DO
          v := bufPtr^[i];
          j := i;
          WHILE (j>=h) AND NOT Compare(bufPtr^[j-h], v) DO
            bufPtr^[j] := bufPtr^[j-h];
            DEC(j,h);
          END;
          bufPtr^[j] := v;
        END; (* for *)
      UNTIL h=1;
(*      LogBuf("Post-sort", bufPtr, nelem+1);*)
    END Sort;

    PROCEDURE Merge() : BOOLEAN;
      (* return TRUE: merge buffers SB0:SB1 into MB2:MB3
         return FALSE: no merge was needed, result is still in SB0:SB1
       *)
      CONST
        N0 = KeyRecsPerBuf;
      VAR
        n1, in0, in1, out : CARDINAL;
        pIn0, pIn1, pOut : PKeyRecBuf;
        done : BOOLEAN;

      PROCEDURE Take( VAR k : TKeyRec );
      BEGIN
        pOut^[out] := k;
        INC(out);
        IF out=N0 THEN
          pOut := sortBufPtrs[MB3];
          out := 0;
        END;
      END Take;

      PROCEDURE Use(
            pUse, pOther : PKeyRecBuf;
        VAR iUse : CARDINAL;  iOther : CARDINAL;
           nUse, nOther : CARDINAL );
        (* pUse, iUse, and nUse correspond to the input buffer
           whose element is to be copied to the output buffer.
           pOther, iOther, and nOther correspond to the other input buffer.
        *)
        VAR
          i : CARDINAL;
      BEGIN
        Take(pUse^[iUse]);
        INC(iUse);
        IF iUse=nUse THEN
          FOR i := iOther TO nOther-1 DO
            Take(pOther^[i]);
          END;
          done := TRUE;
        END;
      END Use;

    BEGIN (* proc Merge *)
      n1 := NKeysInBuf(SB1);
      pIn0 := sortBufPtrs[SB0];
      pIn1 := sortBufPtrs[SB1];
      IF Compare(pIn0^[N0-1],pIn1^[0]) THEN
        RETURN FALSE; (* already in order *)
      END;
      pOut := sortBufPtrs[MB2];
      in0 := 0;
      in1 := 0;
      out := 0;
      done := FALSE;
      REPEAT
        IF NOT Compare(pIn0^[in0], pIn1^[in1]) THEN
          Use( pIn1, pIn0,   in1, in0,   n1, N0);
        ELSE
          Use( pIn0, pIn1,   in0, in1,   N0, n1);
        END;
      UNTIL done;
      RETURN TRUE; (* merged results are in MB2:MB3 *)
    END Merge;


    PROCEDURE SwapAfterMerge( mainBufNum : TKeyRecBufNumRange; sortBufNum : TSortBufNumRange );
      (* suppose we have just merged main buffers 5 and 9 (temporarily residing
        in sort buffers SB0 and SB1 respectively), into sort buffers MB2 and MB3.
        Now we need to exchange:
          (main buffer 5 == sort buffer SB0) <==> sort buffer MB2, and
          (main buffer 9 == sort buffer SB1) <==> sort buffer MB3.
        So we call this proc twice:
          with params 5 and SB0, and then
          with params 9 and SB1.
        We swap all the MemHandles, and we set the new merge pointers MB2 & MB3
          from the old sort pointers SB0 & SB1.
        We do not need to recover the new pointer SB1 because it is about to be
        unlocked.
        We do need to recover the new pointer SB0 but we do that outside of this proc.
      *)
      VAR
        mergedBufNum : TSortBufNumRange;
    BEGIN
      mergedBufNum := sortBufNum + 2;

      keyRecBufHandles[mainBufNum] := sortBufHandles[mergedBufNum];
      sortBufHandles[mergedBufNum] := sortBufHandles[sortBufNum];
      (* we set the following handle for 2 reasons: If it is SB0, then it is usually
         needed for the next iteration of the inner loop. If it is SB1, then it will
         not be used for the next iteration, but it will be unlocked (this could be
         done otherwise, but this is convenient). *)
      sortBufHandles[sortBufNum] := keyRecBufHandles[mainBufNum];

      sortBufPtrs[mergedBufNum] := sortBufPtrs[sortBufNum];
    END SwapAfterMerge;

  BEGIN  (* proc SortRecs  *)
    IF pickListCount = 0 THEN
      RETURN;
    END;
    IF NOT Alloc(MB2) THEN RETURN;
    ELSIF NOT Alloc(MB3) THEN Dealloc(MB2); RETURN;
    END;
    SetKeyBufNumAndPos( pickListCount-1, lastBufNum, numKeysInLastBuf);
    INC(numKeysInLastBuf);
    numBufs := 1 + lastBufNum;
    IF numBufs > 1 THEN
      IF NOT MemCache.Reset() THEN (* ensure that we can align all 4 key buffers in cache at once *)
        HALT;
      END;
    END;
    Lock(MB2); Lock(MB3);
    FOR mainBufNum0 := 0 TO lastBufNum DO
(*      LogAllBufs(" pre0 ");*)
      SetLockSortBuf(SB0, mainBufNum0);
      FOR mainBufNum1 := mainBufNum0+1 TO lastBufNum  DO
(*        LogAllBufs(" pre1 ");*)
        SetLockSortBuf(SB1, mainBufNum1);
        IF Merge() THEN
          (* replace bufs SB0:SB1 with the merged output, bufs MB2:MB3,
             and replace bufs MB2:MB3 with the now moot bufs SB0:SB1 *)
          tempPtr := sortBufPtrs[MB2];  (* will be new pointer SB0 *)
          SwapAfterMerge(mainBufNum0, SB0); (* swap handles SB0 & MB2, get new pointer MB2 *)
          (* recover new pointer SB0: *)
          sortBufPtrs[SB0] := tempPtr;
          SwapAfterMerge(mainBufNum1, SB1); (* swap handles SB1 & MB3, get new pointer MB3 *)
(*          LogAllBufs(" postmerge ");*)
        END; (* if Merge *)
        Unlock(SB1); (* was handle MB3 before the swap; so no need to recover new pointer SB1 *)
      END; (* for mainBufNum1 *)
      Unlock(SB0);
    END; (* for mainBufNum0 *)
    Unlock(MB2); Unlock(MB3);
    Dealloc(MB2); Dealloc(MB3);
  END SortRecs;


  PROCEDURE BuildChoiceFrame( startListPos, startFrameRelRow : CARDINAL
                            ) : CARDINAL;
    (* Copy fields to display, from pickList (starting at startListPos)
      to the display frame (starting at startFrameRelRow).
      startListPos = 1 refers to the first element in pickList.
      startFrameRelRow = 1 refers to the first field on the present display.
      Both of these parameters start with 1.
      This is used both to build an entire frame or to rebuild the last
      part of it after a deletion.
      The process is ended either by end of room in window frame,
      or by end of input list.

      Returns the number of fields that were copied to the frame,
      which equals the number of picklist records processed, because
      even deleted records get a field (string field, not menu item.)
    *)
    VAR
      headRow, maxWidth : CARDINAL;
      numStr    : AFrameName;
      listPos, frameRelRow : CARDINAL;
      len       : CARDINAL;
      choiceString : TChoiceString;
      keyBufNum, keyBufPos, prevKeyBufNum : CARDINAL;
      pKeyBuf : POINTER TO TKeyRecBuf;
      recno : CARDINAL;

  BEGIN (* proc BuildChoiceFrame *)
    WITH frame^ DO
      headRow := Max( headline,1);        (* row number before first field. *)
      maxWidth := endcol-startcol-LeftMargin;
      rowsPerPage := endrow - startrow - headRow;
      IF EntryBox[0] = 0C THEN
        INC(maxWidth);
        INC(rowsPerPage);
      END;
    END;
    listPos     := startListPos-1;  (* switch from 1-based param to 0-based storage - historic reasons. *)
    frameRelRow := startFrameRelRow;
    prevKeyBufNum := MAX(CARDINAL);
    NothingLocked;
    WHILE (listPos < pickListCount) AND (frameRelRow <= rowsPerPage) DO
      (* For each record, place its contents in the menu, and its original
        record number as the return value.
      *)
      SetKeyBufNumAndPos(listPos, keyBufNum, keyBufPos);
      IF keyBufNum # prevKeyBufNum THEN
        pKeyBuf := Lock( keyRecBufHandles[keyBufNum]);
        prevKeyBufNum := keyBufNum;
      END;
      DiagLog.MsgCardEOL("listpos = ", listPos);
      WITH pKeyBuf^[keyBufPos] DO
        recno := recnum;
        M2Strings.Assign( keyString, choiceString); (* only used for deleted record *)
        DiagLog.Msg(keyString);
        DiagLog.MsgCardEOL(" = key, recnum = ", recnum);
      END;
      IF recno > 0 THEN
        ReadDBRec( fileHead.FIL.subFile^, VAL(LONGINT, recno));
        ComposeChoiceString(choiceString, TRUE);
        CardinalToStr( recno,5, numStr);
        (* Turns out that the field width must be specifed exactly, or
          AddMenuItem will left-justify the string.
        *)
        len := M2Strings.Length(choiceString);
        IF len > maxWidth THEN
          len := maxWidth;
          StrEdit.SetLength( choiceString, len);
        END; (* if len *)
        DiagLog.Msg("menu item = ");
        DiagLog.MsgEOL(choiceString);
        ControlUtils.AddMenuItem( frame, 1+LeftMargin, frameRelRow + headRow,
                                  choiceString, len, 0, numStr);
      ELSE
        (* show only the key and a msg where a record was deleted *)
        StrEdit.Append( choiceString, "  >>> DELETED <<<  ");
        ControlUtils.AddStrField( frame, 1+LeftMargin, frameRelRow + headRow,
                                   choiceString, M2Strings.Length(choiceString));
        DiagLog.Msg("non-menu item = ");
        DiagLog.MsgEOL(choiceString);
      END; (* if recno > 0 *)
      INC( listPos);
      INC( frameRelRow);
    END; (* while more records to list in this frame *)
    Unlock;
    RETURN listPos + 1 - startListPos;
  END BuildChoiceFrame;


  PROCEDURE DeleteToEndOfFrame(startFieldNum, stopFieldNum : CARDINAL);
    (* Deletes all fields from startFieldNum to stopFieldNum (both are 1+)
      There's no 1-to-1 relationship between field list and image list.
      Field deletions must go from back-to-front, as they get renumbered
    *)
  VAR
    listIndex : CARDINAL;
    fieldPtr  : InputFieldPtr;
  BEGIN
    WITH frame^  DO
      FOR listIndex := stopFieldNum TO startFieldNum BY -1 DO
        GetFieldPtr( frame, listIndex, fieldPtr );
        (* must delete image elem. first unless data is copied *)
        ListDelete( ImageList, fieldPtr^.ImageNum, 1 );
        ListDelete( FieldList, listIndex, 1 );
        DEC( VirtualHeight);
      END;
    END;
  END DeleteToEndOfFrame;


  PROCEDURE GetChoiceFromFrame();
    (* present pickList for selection.
      Process the user's input. If delete, processes it too and returns
      for another loop of the presentation and choice.
      If ctrl/pageup/down, also return for another loop (different data).
    *)
    CONST
      NumHeaderFields = 1;
    VAR
      firstPosInPage, lastPosInPage : CARDINAL; (* pos in pickList, 0-based  *)
      firstCopyRow : CARDINAL; (* normally = 1, except after deletion (in earlier version)
                                  or if frame not changed. *)
      nChoiceFieldsInFrame : CARDINAL; (* actually number of records listed in frame,
                                          whether choice or deleted (display only) *)
      keyBufNum, keyBufPos : CARDINAL;
      pKeyBuf : POINTER TO TKeyRecBuf;
  BEGIN (* GetChoiceFromFrame *)
    firstPosInPage := 0;
    firstCopyRow   := 1;
    LOOP
      (* When we begin each iteration, we need firstPosInPage and firstCopyRow
        to be set. We also need for the frame already to be empty from
        firstCopyRow onward.
        If firstCopyRow is already past the end of the page, then the frame
        is full and just needs to be re-controlled.
      *)
      INC(firstCopyRow,
          BuildChoiceFrame( firstPosInPage + firstCopyRow, firstCopyRow));
      nChoiceFieldsInFrame := firstCopyRow - 1;
      lastPosInPage := firstPosInPage + nChoiceFieldsInFrame - 1;

      handlerParams.choiceResult := noAction;      (* for default handler *)
      FramePainter.ShowDisplayFrame( frame, 0,0,0,0);
      InputManager.ControlFrame( frame, landingField, '', FALSE, returnFrame);

      CASE handlerParams.choiceResult  OF
          delete :
            firstCopyRow := frame^.CurrentField;
            SetKeyBufNumAndPos( firstPosInPage + (firstCopyRow-1) - NumHeaderFields, keyBufNum, keyBufPos);
            NothingLocked;
            pKeyBuf := Lock( keyRecBufHandles[keyBufNum]);
            pKeyBuf^[keyBufPos].recnum := 0; (* mark this entry as deleted *)
            Unlock;
            firstCopyRow := 1; (*************** TRYING ***********)
        | prevPage:
            IF firstPosInPage > 0 THEN
              DEC( firstPosInPage, rowsPerPage - 1);
              firstCopyRow := 1;
            END;
        | firstPage:
            IF firstPosInPage > 0 THEN
              firstPosInPage := 0;
              firstCopyRow := 1;
            END;
        | nextPage:
            IF lastPosInPage < pickListCount-1 THEN
              firstPosInPage := lastPosInPage;   (* overlap by 1 record. *)
              firstCopyRow := 1;
            END;
        | lastPage:
            WHILE lastPosInPage < pickListCount-1 DO
              firstPosInPage := lastPosInPage;
                (* ok if lastPosInPage gets too big here; it won't be used anywhere: **** unless it overflows *)
              INC( lastPosInPage, rowsPerPage - 1);
              firstCopyRow := 1;
            END;
        | noAction: EXIT;
      END; (* case *)
      (* The following will often have no effect: *)
      DeleteToEndOfFrame( firstCopyRow + NumHeaderFields,
                          nChoiceFieldsInFrame + NumHeaderFields);
    END; (* loop  *)
    SetKeyBufNumAndPos( pickListCount-1, keyBufNum, keyBufPos);
    LOOP
      VStorage.DeallocMem(keyRecBufHandles[keyBufNum], KeyRecBufSize);
      IF keyBufNum=0 THEN EXIT; END;
      DEC(keyBufNum);
    END;
  END GetChoiceFromFrame; (* procedure *)


BEGIN (* procedure ChoiceFromDBFile *)
  SelectRecsForChoice;
  IF pickListCount = 0 THEN
    RETURN 0L;
  END;
  SortRecs;

  (* Save params from any higher recursion of this proc *)
  oldHandlerParams      := handlerParams;        (* garbage at top recursion *)

  (* Now set the params which ChoiceKeyHandler will need at this level.
    The purpose of choiceFrameName is to limit the key handler to acting
    only if the current frame is active.
  *)
  handlerParams.dict             := dict;
  handlerParams.fileSeq          := fileHead.FIL.mySeqNum;
  handlerParams.db               := fileHead.FIL.subFile;
  handlerParams.prevKeyHandler   := UserOps.TheKeyHandler;
  handlerParams.choiceFrameName  := frame^.ThisFrame;
  handlerParams.choiceKeySet     := keySet;
  handlerParams.choiceActionProc := actionProc;

  (* make the specified key handler be current *)
  UserOps.TheKeyHandler          := keyHandler;
  savePrompting := UserOps.DoPrompting;
  UserOps.DoPrompting := FALSE;

  GetChoiceFromFrame;

  UserOps.TheKeyHandler := handlerParams.prevKeyHandler;
  UserOps.DoPrompting := savePrompting;
  handlerParams := oldHandlerParams;   (* back off stack for recursion *)

  IF NOT StrToCardinal( returnFrame, 0, landingField) THEN
    RETURN 0L;
  END;
  RETURN VAL( LONGINT, landingField);
END ChoiceFromDBFile;


BEGIN (* module DbaseChoices *)
  BigSets.InitSet( emptyKeyNumSet);
  BigSets.InitSet( delOnlyKeyNumSet);
  BigSets.AppendSet( delOnlyKeyNumSet, "{339}" );         (* Del *)
END DbaseChoices. (* module *)
(* CRC = 42418;108 08 02 17 28 32 *)
