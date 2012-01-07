IMPLEMENTATION MODULE PDDScore;
(*
Copyright (c) Delta Software, 1993-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  August 3, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Creates, modifies, saves, and retrieves epoch-by-epoch stage scoring
  database.

  A "ScoredNight" is a single subject-night's "sleep record", and is
  composed of many pages (database records/rows) of uniform duration.

  In this implementation, each field is stored in its own sparse array.
  This is economical of memory and permits searching on a particular field,
  but is slow for loading and saving.

  The reason why changes are not saved immediately to the database file is
  to permit the user to make tentative changes without saving them, or
  to save them to another file (save As).

  There is a flag field (also a sparse array) which marks the pages which
  have been changed from the file.

  Memory use: In general, a SparseArray only uses one EMS lock at a time: this
  permits large (over 16K) allocations. Two simultaneous locks will occur
  when a SparseArray must be resized, and also in ComputeCycles.

  Thoughts about temp/transaction file (not implemented):

  --Provides a temp file for interim storage to disk in case power fails.
  -The reason for not just keeping the changes in memory is to avoid the
  anguish of lost work when the system fails. Hence the temp file.
  --Implementation of the temp file:
  -When creating a new scored night, we create an empty DBF. The scoring is
  saved into the temp file, transaction by transaction. When the file is
  saved, the transaction file is emptied.
  -So the unused tail end of the main DBF is not written to disk.
  --Recovery proceeds as follows.
  -When the user selects a scoring file, the program always checks for the
  presence of the temp file. If it exists then the user can command to apply
  these changes before normal functioning continues.


Revision History:
  July 26 - August 6, 1993 - new
  August 6, 1993 - ensure safety off, but update file after each save.
  August 28-29, 1993 - change field lengths to match PDDPageContents, and
    include compile-time check that they match.
    Use new PDDPageContents.changedFromFile & changedFromRecord.
    If page number is out of range, GetPage now returns empty page, and
    PutPage now increases number of pages
  October 6-7, 1993 - add SetPageNIL and SetNightNIL; make DisposePage
    return error-free if param is NIL. Interpret blank EM field as zero,
    and flag non-numeric EM field as 99, changed.
  October 14-15, 1993 - add procs Revert, Undo, and PageOfLastChange.
    rename internal procs Put/GetPageContents to PageContentsTo/FromList.
    Eliminate PC.changedFromRecord: too finicky; better to have clients
    keep track of changes. Use new PC.badData for bad EMcount.
  October 18-25, 1993 - Big changes, change in method of implementation.
    Not using a list of sections of multiple pages any more. Now using
    separate SparseArray of each page field. Saves much memory and (later)
    will speed searching. Add PC.tentativeStage to support stage scores
    carrying to next page by default. New proc ConfirmPageScore sets
    tentativeStage false. Unset BadData in PutPage, if EM has been changed.
    Eliminate first/lastChange: easy to find with sparsearrays (new proc
    FirstAndLastChanges). Rename proc PageOfLastChange to PageOfRecentChange.
    Remove nPages param from NewNight. Remove proc SetNumPages. Edit comments.
    Remove SNI.fname (it's in the db header already). Misc cleanup.
    add nChangedPages to ScoredNightInfo; new proc NumberChangedPages
    replaces AllSaved. New procs MinutesUnsaved, NextChange. Rename
    FirstAndLastChanges to FirstAndLastFlags. Streamline Save to only
    read changed pages; fix Save bug which made filler records completely
    blank (need epoch number).
    Streamline PageInfoToList and Open, and create new AppendStage, so
    that there is less redundant effort when reading list for first time.
    New proc ResetUnsavedTime.
  October 26-29, 1993 - don't look up dbase field names for each record; just
    do it once for each field, in new proc SetFieldNumbers. This results
    in simplifying procs ReadPageFromFile and WritePageToFile. Overall,
    should speed up file opens and saves by about a factor of 2.
    Add commentFile param to NewNight and Open: Comments now to be in
    a separate database file, keyed to epoch number.
    Do do this, need new type PageInfo which includes PageContents but
    also more flag info. Use it everywhere internally where PageContents
    had been used. Small changes everywhere to implement this!
  October 31-November 2, 1993 - add type SearchMode, procs Search, MaxPageNum.
    Move recNum to after text in CommentStorage, so string search will work.
    New exported proc SearchForChange, internal proc PrevChange (like proc
    NextChange).
  November 3, 1993 - Search for Any or Empty comments does not always work
    because a blank comment can still be stored in the array. Store comment
    recnum in separate sparse array.
    Extract ScoreFieldString, CommFieldString to PDDPageContents.
  November 4, 1993 - New internal proc BlankFill, to ensure that
    data read from file are correct length, to avoid display and comparison
    anomalies.

  November 6-9, 1993 - add proc GetDescription. Uses page 1 comment for now.
    Add proc SaveAs. Remove (empty) proc CopyNight.
    Add DBCycle to ScoreFieldEnum, but do nothing with it.
    Change filename params to VAR to save stack space.
    In NewNight, update db files immediately so they'll have valid db format.
  November 13, 1993 - change params of Open to handle errors better.
    Update db immediately whenever create new db.
  November 15, 1993 - disable undo when Save, to fix logic bug. There are
    more generous ways to fix this, but this is easiest.
  February 4-9, 1994 - add storage of cycle; similar to stage storage, in that
    only transitions are noted. Convert Stage transition procs to Value
    transition procs to store either stage or cycle (cycle stored in CHAR).
    New exported proc ComputeCycles.
  March 2-4, 1994 - mark sleep onset in event field when ComputeCycles called.
    (First have to unset it). New internal proc PutFieldInList to consolidate
    about 6 places where either SetElement or RemoveElement may be called.
    In particular, this causes complete rewrite of proc SetValue.
    Fix bug from Feb: MarkChanged must call ResetUnsavedTime.
  April 5, 1994 - Less work needed to call DBCreat2.CreateFile; it does more.
  May 2, 1994 - remove call to PDDParms.Init (now PDDMain calls
    PDDParms.Restore).
  July 22, 1994 - implement tentative artifact, just like tentative Stage.
    Fix leak in proc CloseNight (PS.comRecNum not disposed of).
  January 28, 1995 - EnvironUtils.GetTime now has fewer params.
  February 11, 1995 - Fix 2 bugs in use of local proc BlankFill: first need
    to nullify the string, because BlankFill only fills AFTER string.
    (This was causing tentative artifact processsing bug).
    Only offer tentative artifact if the previous page was the last one
    changed.
  May 26-29, 1996 - fix bug in MarkScoringChanged: if page was already marked
    CommentChanged but not ScoringChanged, was incrementing nChangedPages,
    incorrectly.
    At end of proc SaveCycleNumbers, add code to work around (and log) the
    bug reported by Arlene (page 1 stuck at cycle 99).
    Circumvent bug in MakeStageBurstArray: for a final burst of NoStage,
    it was leaving the stage value uninitialized (same as prev stage?) so
    cycle number in final burst was not zero. Remove code to make a final
    burst of NoStage, and instead, change SaveCycleNumbers to zeroize
    the cycle number in any trailing pages.
    Give more specific erms for unscored page in mid-record.
    Zap cycle numbers if "revert" changes the cycle number on current page.
  August 11-12, 1997 - before saving, if cycle numbers have been invalidated,
    (shown by having cycle = 99 on first page), first change all cycle numbers
    to zero. (To avoid potential user confusion when database cycle numbers
    seem almost ok.)
  September 26, 1998 - add output param "staged" to ConfirmPageScore.
    In GetPage, permit user to require explicit (not tentative) specification
    of some stages.
  August 15, 2002 - fix bug in proc CycleAlgorithm: call to MarkSleepOnsetPage
    includes call to PutFieldInList, which may require 2 EMS locks (very rarely,
    when an array resizing is required). So must unlockBursts first.
  October 29, 2002 - support /ARTNOCOPY switch (request by Ian Campbell).
    After cycle total, show confirmation message, and warn if there are unscored
    pages at end of record (request by Ian.)
 October 19, 2007 - change Comment granularity from 10 to 12 to workaround
    inability of EMS.ResizeHandle to resize small (DOS) to larger (EMS).
 August 3, 2008 - fix rounding bug in computation of unscoredEndCount
    (was 1 too small except when dig data filled last page exactly, so could
    be -1, interpreted as 65535.)

    **** Cycle search not yet implemented: would require change to PDDTypes.
*)
IMPORT SYSTEM;
IMPORT VStorage, M2Strings, PosUtils, EnvironUtils, LowLevel, StrConv, StrEdit;
IMPORT ModBase3, DBFields, StringIO, FileIO, Drectory;
IMPORT DBMisc, DBCreat2, FileModes, SparsArrays, StrEdit2, PassError, OsInterface;
IMPORT DTConfig, PDDPageContents, PDDTypes, PDDCycles, DTMonText, PDDParms, PDDBuffers;
TYPE
  PromptType = ARRAY [0..100] OF CHAR;

  (* The following define the fields required in the dbase files: *)
  (** the order of fields must correspond to PDDPageContents.ScoreFieldString *)
  ScoreFieldEnum    = (DBEpoch, DBCycle, DBStage, DBArtifact, DBEM, DBEvent);
  CommentFieldEnum  = (DBComEpoch, DBComComment);
  CycleStorageType = CHAR;

CONST
  BadEyeValue = 99;
  BadCycleValue = 255;
  CyclesNotComputed  = 99;        (* used on first page only. *)

  NoStage = PDDPageContents.NoStage;
  NoCycle = 0C;
  BeforeFirstPage = FirstPageNum - 1; (* this "page" is implicitly NoStage
                                         and NoCycle. *)
  DBaseFileMode = FileModes.RWAccess + FileModes.ShareRead;

TYPE
  (**** Warning: PDDPageContents also coerces ScoredPage to the following: *)
  ScoredPage = POINTER TO PDDPageContents.PageContents;

  FlagEnum   =
    (* tentativeStage and tentativeArtif are not stored. *)
    ( ScoringChanged, CommentChanged, BadData);
  FlagSet    = SET OF FlagEnum;

  PageStorage =
    RECORD PS : RECORD
      stage,
      cycle,
      flag,
      artifact,
      eyeCount,
      event,
      comment,
      comRecNum : SparsArrays.SparseArray;
    END; END;

  RecNumType = CARDINAL;

  PageInfo =
    RECORD
      EPC : PDDPageContents.PageContents;
      scoringChanged : BOOLEAN;
      commentChanged : BOOLEAN;
    END; (* record  *)

  ScoredNightInfo =
    RECORD SNI : RECORD      (* shorthand *)
      nPages : PageNumber;  (* highest page# Put. 0 if none. No function. *)
      nComments   : PageNumber;
      dbScore     : DBMisc.PDBF;
      dbComment   : DBMisc.PDBF;
      nChangedPages : CARDINAL;
      timeOfChange: CARDINAL;   (* first post-save change time, in minutes. *)
      cyclesComputed : BOOLEAN; (* see proc ComputeCycles. *)
      originalCycles : BOOLEAN; (* see proc ComputeCycles. *)
      undoExists  : BOOLEAN;
      undoPage    : PageNumber;           (* defined when undoExists. *)
      undoPGI     : PageInfo;
      pageStorage : PageStorage;
      lastPageChanged : PageNumber;
      scoreFieldNums : ARRAY ScoreFieldEnum OF CARDINAL;
      commFieldNums  : ARRAY CommentFieldEnum OF CARDINAL;
    END; END; (* record  *)
  ScoredNight = POINTER TO ScoredNightInfo;

CONST
  NoFlags = FlagSet{};
  ChangeFlags = FlagSet{ScoringChanged, CommentChanged};

  (* The following are used to determine the granularity of memory allocation
    for the data storage buffers for the different page data fields.
    These should be based on expected numbers of occurences per record.
    should be resized. How many records will contain each of the following?
  *)
  StageGranular    = 100;    (* based on stage transitions. *)
  CycleGranular    =  50;    (* based on cycle transitions: 010112121... *)
  FlagGranular     = 100;    (* especially changedFromFile *)
  ArtifactGranular =  50;
  EyeCountGranular = 100;
  EventGranular    =  20;
  CommentGranular  =  12;    (**** 10/19/2007 - >10 to work around limitation in EMS.ResizeHandle *)
  ComRecNumGranular=  50; (* very small entries, so ok. *)

  StageStorageSize    = SYSTEM.SIZE(PDDPageContents.Stage);
  FlagStorageSize     = SYSTEM.SIZE(FlagSet);
  ArtifactStorageSize = SYSTEM.SIZE(PDDPageContents.Artifact);
  EventStorageSize    = SYSTEM.SIZE(PDDPageContents.UserEvent);
  CommentStorageSize  = SYSTEM.SIZE(PDDPageContents.UserComment);
  ComRecNumStorageSize= SYSTEM.SIZE(RecNumType);
  (**** Eye Mvt storage is 1 byte only. We use (non-portable) that the
   ***  low byte of a cardinal has the same address as the cardinal.
   ***  If we switched to 2-byte storage, we would have to implement
   ***  two-byte element searches in module SparsArrays.
   ***  Similarly for cycle storage.
  *)
  EyeStorageSize      = 1;                                 (***)
  CycleStorageSize    = SYSTEM.SIZE(CycleStorageType);     (***)

VAR
  checkedSwitches : BOOLEAN; (* whether have checked for local command line switches. *)
  artifactsAreCarried : BOOLEAN; (* default is true; changed by /ARTNOCOPY switch *)

PROCEDURE CheckSwitches;
BEGIN
  IF NOT checkedSwitches THEN  (* one-time only *)
    checkedSwitches := TRUE;
    artifactsAreCarried := NOT OsInterface.CheckCommandLine("/ARTNOCOPY");
  END; (* if *)
END CheckSwitches;


PROCEDURE MaxPageNum() : PageNumber;
  (* return the highest legal page number (does not change). *)
BEGIN
  RETURN SparsArrays.HighIndex - 2;    (* allow for several levels of diddle *)
END MaxPageNum;


PROCEDURE SetFieldNumbers
          (     db           : DBMisc.PDBF;                (* in *)
                fieldStr     : ARRAY OF CHAR;              (* in *)
            VAR fldNums      : ARRAY OF CARDINAL           (* out *)
          )                  : BOOLEAN;                    (* out - ok? *)
  (* set the field numbers based on the field definition string. *)
  VAR
    whichField : CARDINAL;
    fieldName  : ARRAY [0..20] OF CHAR;

  PROCEDURE Extract;
  BEGIN
    IF NOT StrEdit2.ExtractToDelimiter( fieldStr, " ", fieldName) THEN HALT END;
  END Extract;

BEGIN
  FOR whichField := 0 TO HIGH(fldNums) DO
    Extract;                 (* extract field name *)
    IF NOT DBMisc.DBFieldNumber( db, fieldName, fldNums[whichField]) THEN
      RETURN FALSE;
    END;
    (**** Here we should validate field type and size also, not just name. *)
    Extract;                 (* get rid of size and type info. *)
  END;
  RETURN TRUE;
END SetFieldNumbers;


PROCEDURE MakePageInfoEmpty( VAR pgi : PageInfo);
BEGIN
  PDDPageContents.MakeEmpty( pgi.EPC);
  pgi.scoringChanged := FALSE;
  pgi.commentChanged := FALSE;
END MakePageInfoEmpty; (* procedure *)


PROCEDURE NewNightRecord
          ( VAR sNight       : ScoredNight;
                dbScore      : DBMisc.PDBF;
                dbComm       : DBMisc.PDBF
          ) : BOOLEAN;
  (* internal proc. Creates data structures for ScoredNight.
    Dbase files (dbScore, dbComm) must already have been opened.
    Returns false if dbase field structure is incorrect.
  *)
  PROCEDURE NewArr( VAR spar : SparsArrays.SparseArray; storeSize : CARDINAL;
               granularity : CARDINAL; name : SparsArrays.ArrayName);
  BEGIN
    SparsArrays.New( spar, storeSize, granularity, granularity, name);
  END NewArr;

BEGIN
  VStorage.DosAlloc( sNight, SYSTEM.SIZE(sNight^));
  WITH sNight^ DO            (* shorthand SNI *)
    SNI.dbScore    := dbScore;
    SNI.dbComment  := dbComm;
    SNI.nPages := VAL(PageNumber, dbScore^.numofrecords);
    SNI.nComments := VAL(PageNumber, dbComm^.numofrecords);
    IF   NOT SetFieldNumbers( dbScore, PDDPageContents.ScoreFieldString,
                              SNI.scoreFieldNums)
      OR NOT SetFieldNumbers( dbComm,  PDDPageContents.CommFieldString,
                              SNI.commFieldNums)
    THEN
      RETURN FALSE;
    END;
    SNI.nChangedPages := 0;
    SNI.cyclesComputed := FALSE;
    SNI.originalCycles := TRUE;
    SNI.timeOfChange  := 0;
    SNI.undoExists := FALSE;
    SNI.undoPage   := 0;
    SNI.lastPageChanged := MAX(PageNumber);
    MakePageInfoEmpty( SNI.undoPGI);
    WITH SNI.pageStorage DO
      NewArr(PS.stage,   StageStorageSize,   StageGranular, "stage scores");
      NewArr(PS.cycle,   CycleStorageSize,   CycleGranular, "cycle numbers");
      NewArr(PS.flag,    FlagStorageSize,    FlagGranular,  "page flags");
      NewArr(PS.artifact,ArtifactStorageSize,ArtifactGranular,"page artifacts");
      NewArr(PS.eyeCount,EyeStorageSize,     EyeCountGranular,"eye counts");
      NewArr(PS.event,   EventStorageSize,   EventGranular, "page events");
      NewArr(PS.comment, CommentStorageSize, CommentGranular,"page comments");
      NewArr(PS.comRecNum,ComRecNumStorageSize,ComRecNumGranular,"comment nums");
    END;
  END; (* with *)
  RETURN TRUE;
END NewNightRecord;


PROCEDURE CreateDB
          (     fieldString  : ARRAY OF CHAR;    (* in *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR db           : DBMisc.PDBF       (* out *)
          );
  VAR
    flist : DBCreat2.FieldList;
BEGIN (* procedure CreateDB *)
  IF NOT DBCreat2.InitFieldList( flist, PDDPageContents.NumberOfFields) THEN
    HALT;
  END;
  IF NOT DBCreat2.AddFields( flist, fieldString)   OR
     NOT DBCreat2.CreateFile( filename, flist, db)
  THEN
    HALT;
  END;
  DBCreat2.RemoveFieldList( flist);
  ModBase3.UpdateDBFile( db^);
END CreateDB; (* procedure *)


PROCEDURE NewNight
          ( VAR sNight       : ScoredNight;      (* out *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR commentFile  : ARRAY OF CHAR     (* in *)
          )                  : BOOLEAN;          (* out - success? *)
  (* Create new scored night (internal object).
   Also creates new (external) score file and comment file to hold the night.
  *)
  VAR
    dbScore, dbComm : DBMisc.PDBF;
BEGIN
  CheckSwitches;
  CreateDB( PDDPageContents.ScoreFieldString, filename,    dbScore);
  CreateDB( PDDPageContents.CommFieldString,  commentFile, dbComm );

  IF NOT NewNightRecord( sNight, dbScore, dbComm) THEN
    HALT;                    (* brand new dbase file, structure must be ok. *)
  END;
  RETURN TRUE;
END NewNight;


PROCEDURE OpenDB
          ( VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR db           : DBMisc.PDBF       (* out *)
          )                  : BOOLEAN;          (* out *)
BEGIN
  IF DBMisc.NewDBFile( db, filename, "", DBaseFileMode) THEN
    db^.Safety := FALSE;
    RETURN TRUE;
  END;
  RETURN FALSE;
END OpenDB;


PROCEDURE OpenOrCreateDB
          (     fieldString  : ARRAY OF CHAR;    (* in *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
                createIfBad  : BOOLEAN;          (* in *)
            VAR db           : DBMisc.PDBF       (* out *)
          )                  : BOOLEAN;          (* out - ok? *)
BEGIN
  IF NOT OpenDB( filename, db) THEN
    IF NOT createIfBad THEN
      RETURN FALSE;
    END;
    CreateDB( fieldString, filename, db);
  END;
  RETURN TRUE;
END OpenOrCreateDB;


PROCEDURE Open
          ( VAR sNight       : ScoredNight;      (* out *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR commentFile  : ARRAY OF CHAR;    (* in *)
                createIfBad  : BOOLEAN           (* in *)
          )                  : OpenResult;       (* out *)
  (* Tries to open existing scoring and comment dbf files which define
    a scored night. If not successful, creates files only if createIfBad.
    Returns false if dbase file does not have proper fields.
    Creates and initializes a "ScoredNight" object, and reads the database
    records into it.
  *)
  VAR
    pgi: PageInfo;
    dbScore, dbComm : DBMisc.PDBF;
    pageNum : PageNumber;
    recNum  : RecNumType;
    stageSpar : SparsArrays.SparseArray;
    cycleSpar : SparsArrays.SparseArray;
    prevStage : PDDPageContents.Stage;
    prevCycle : CycleStorageType;
    badCycles : BOOLEAN;
    atTheEnd  : BOOLEAN;
    cycleTemp, biggestCyclePlus1 : CARDINAL;

BEGIN
  CheckSwitches;
  IF NOT OpenOrCreateDB( PDDPageContents.ScoreFieldString, filename,
                         createIfBad, dbScore)
  THEN
    RETURN NoScoreFile;
  END;
  IF NOT OpenOrCreateDB( PDDPageContents.CommFieldString,  commentFile,
                         createIfBad, dbComm)
  THEN
    DBMisc.DisposeDBFile( dbScore);
    RETURN NoCommentFile;
  END;

  IF NOT NewNightRecord( sNight, dbScore, dbComm) THEN
    DBMisc.DisposeDBFile( dbScore);
    DBMisc.DisposeDBFile( dbComm);
    RETURN WrongFileStructure;
  END;

  WITH sNight^ DO            (* shorthand SNI *)
    stageSpar := SNI.pageStorage.PS.stage;
    cycleSpar := SNI.pageStorage.PS.cycle;
    prevStage := NoStage;
    prevCycle := NoCycle;
    badCycles := FALSE;
    atTheEnd  := FALSE;
    biggestCyclePlus1 := 1;
    FOR pageNum := 1 TO SNI.nPages DO
      ReadPageFromScoreFile( sNight, pageNum, pgi);
      PageScoreInfoToList( sNight, pageNum, pgi, APPEND, NOPREVCHANGE);
      AppendValue( stageSpar, pageNum,     pgi.EPC.PC.stage,  prevStage);
      AppendValue( cycleSpar, pageNum, CHR(pgi.EPC.PC.cycle), prevCycle);
      cycleTemp := pgi.EPC.PC.cycle;
      IF cycleTemp = 0 THEN
        IF NOT atTheEnd AND (biggestCyclePlus1 >= 3) THEN
          (* Once we are up to cycle 2, we shouldn't have any cycle 0 until
            the end. Once we are at the end, only cycle 0 is acceptable.
          *)
          atTheEnd := TRUE;
          biggestCyclePlus1 := 0;
        END;
      ELSIF cycleTemp = biggestCyclePlus1 THEN
        INC(biggestCyclePlus1);        (* got a new biggest cycle number. *)
        SNI.cyclesComputed := TRUE;
      ELSIF atTheEnd OR (cycleTemp > biggestCyclePlus1) OR
            (cycleTemp + 2 < biggestCyclePlus1)
      THEN
        (* only ok between biggest-1 and biggest+1: *)
        badCycles := TRUE;
      END;
      prevStage :=     pgi.EPC.PC.stage;
      prevCycle := CHR(pgi.EPC.PC.cycle);
    END;

    IF badCycles THEN
      SNI.cyclesComputed := FALSE;
    END; (* if badCycles *)
    AppendValue( stageSpar, SNI.nPages+1, NoStage, prevStage);
    AppendValue( cycleSpar, SNI.nPages+1, NoCycle, prevCycle);
    FOR recNum := 1 TO SNI.nComments DO
      IF ReadCommentFromFile( sNight, recNum, pageNum, pgi) THEN
        CommentToList( sNight, pageNum, APPEND, pgi);
        CommentRecNumToList( sNight, pageNum, recNum);
        IF pageNum > SNI.nPages THEN
          SNI.nPages := pageNum;
        END;
      END;
    END; (* for *)
  END; (* with *)
  RETURN OpenOK;
END Open;


PROCEDURE BlankFill( VAR str : ARRAY OF CHAR);
  (* Preserve the current contents of the string, but fill with blanks,
    leaving room only for a terminating 0C
    Array must be at least 2 chars long. *)
  CONST
    Blank = " ";
  VAR
    i : CARDINAL;
BEGIN
  FOR i := M2Strings.Length( str) TO HIGH(str)-1 DO
    str[i] := Blank;
  END;
  str[HIGH(str)] := 0C;
END BlankFill;



PROCEDURE ReadPageFromScoreFile
          ( VAR sNight       : ScoredNight;      (* in^out *)
                recno        : CARDINAL;         (* in - must be in range. *)
            VAR pgi          : PageInfo          (* out *)
          );
  (* Internal.
   Marks as bad and changed if error in EM field or cycle field (numerics)
   Otherwise marks the page as not changed.
   Also resets all comment-related fields (blank, unchanged, not in file).
  *)
  VAR
    epoch  : CARDINAL;
    db     : DBMisc.PDBF;

  PROCEDURE GetField( fldEnum : ScoreFieldEnum; VAR contents : ARRAY OF CHAR);
  BEGIN
    DBMisc.GetRequiredField( db, sNight^.SNI.scoreFieldNums[fldEnum], contents);
  END GetField;

  PROCEDURE GetNumField( fldEnum : ScoreFieldEnum; VAR contents : CARDINAL
                       ) : BOOLEAN;
    (* returns 0 and false if bad number, 0 and true if blank. *)
  BEGIN
    RETURN DBMisc.GetDBCardinal( db, sNight^.SNI.scoreFieldNums[fldEnum],
                                 contents);
  END GetNumField;

BEGIN
  db := sNight^.SNI.dbScore;
  ModBase3.ReadDBRec( db^, VAL(LONGINT, recno));
  pgi.EPC.PC.badData  := NOT GetNumField( DBEpoch, epoch) OR (epoch # recno);
  GetField( DBStage   , pgi.EPC.PC.stage);
  GetField( DBArtifact, pgi.EPC.PC.artifact);
  BlankFill( pgi.EPC.PC.artifact);
  GetField( DBEvent   , pgi.EPC.PC.event);
  BlankFill( pgi.EPC.PC.event);

  IF NOT GetNumField( DBEM, pgi.EPC.PC.eye) OR ( pgi.EPC.PC.eye > BadEyeValue)
  THEN
    pgi.EPC.PC.eye := BadEyeValue;     (* so user will notice problem *)
  END;

  IF NOT GetNumField( DBCycle, pgi.EPC.PC.cycle) OR
     (pgi.EPC.PC.cycle >= BadCycleValue)
  THEN
    MarkCyclesNotComputed( sNight);
  END;

  IF pgi.EPC.PC.eye = BadEyeValue THEN
    pgi.EPC.PC.badData := TRUE;   (* could have been retained from prior run. *)
  END;
  pgi.EPC.PC.comment           := "";  (* ok that not full length, because not
                passed to user; just tested for blank before saving to list. *)
  pgi.commentChanged           := FALSE;
  pgi.scoringChanged           := pgi.EPC.PC.badData;
  pgi.EPC.PC.changedFromFile   := pgi.scoringChanged;
  pgi.EPC.PC.tentativeStage    := FALSE;
  pgi.EPC.PC.tentativeArtif    := FALSE;
END ReadPageFromScoreFile;


CONST
  EMPTY = TRUE;
  NOTEMPTY = FALSE;

PROCEDURE WritePageToScoreFile
          ( VAR sNight       : ScoredNight;      (* in^out *)
                recno        : CARDINAL;         (* in - must have been read. *)
            VAR pgi          : PageInfo;         (* in *)
                empty        : BOOLEAN           (* in - just write ep num *)
          );
  (* internal. Assumes that file is already positioned at record.
    empty must only be used for a new record; it doesn't make fields blank.
  *)

  VAR
    db     : DBMisc.PDBF;

  PROCEDURE PutString( fldEnum : ScoreFieldEnum; VAR contents : ARRAY OF CHAR);
  BEGIN
    DBFields.Replace( db^, sNight^.SNI.scoreFieldNums[fldEnum], contents);
  END PutString;

  PROCEDURE PutNum( fldEnum : ScoreFieldEnum; contents : CARDINAL);
  BEGIN
    DBMisc.PutDBCardinal( db, sNight^.SNI.scoreFieldNums[fldEnum], contents);
  END PutNum;

BEGIN (* procedure WritePageToScoreFile *)
  db := sNight^.SNI.dbScore;
  PutNum(     DBEpoch,    recno);
  IF NOT empty THEN
    PutString( DBStage,    pgi.EPC.PC.stage);
    PutNum(    DBCycle,    pgi.EPC.PC.cycle);
    PutString( DBArtifact, pgi.EPC.PC.artifact);
    PutNum(    DBEM,       pgi.EPC.PC.eye);
    PutString( DBEvent,    pgi.EPC.PC.event);
  END;
  ModBase3.WriteDBRec( db^);
END WritePageToScoreFile;


PROCEDURE NumberChangedPages( sNight : ScoredNight) : CARDINAL;
  (* How many pages have been changed but not yet written to the file? *)
BEGIN
  RETURN sNight^.SNI.nChangedPages;
END NumberChangedPages;


PROCEDURE PrepareAppend( db : DBMisc.PDBF);
  (* Set a db file to prepare for appending a record to end of file.
    This code was copied from ModBase3.AppendBlank, but without the
    call to WriteDBRec, because we don't actually  want to write it,
    just prepare it for writing.
    **** Even this is inefficient, because I think it only permits
    ***  one record at a time in the modbase buffer, where we should be
    ***  able to fit many tens of records. But with caching, that may
    ***  not be the end of the world..
  *)
BEGIN (* procedure PrepareAppend *)
  WITH db^ DO
    NumRecords:=1;
    BufferOffset := 0;
    INC( numofrecords );
    currentrecnum := numofrecords;
    start := numofrecords;
    LowLevel.Fill(  currentrec, length, " " );
  END; (* with db *)
END PrepareAppend; (* procedure *)


PROCEDURE Save( sNight : ScoredNight);
  (**** Save changes to scoring database.  Note that even if only the
    *** comment is changed, we also save the scoring record. Easier, if
    *** not as efficient.
  *)
  VAR
    pageNum : PageNumber;
    pgi     : PageInfo;
    lastScoreRec, firstFlag, lastFlag : PageNumber;
    oldFlags : FlagSet;

BEGIN
  IF NumberChangedPages( sNight) = 0 THEN
    RETURN;
  END;
  WITH sNight^ DO            (* shorthand SNI *)
    (* If cycle computation has been cancelled (by setting the first cycle
       to CyclesNotComputed), then zeroize all cycle numbers before saving.
    *)
    WITH SNI.pageStorage DO            (* shorthand PS *)
      IF GetValue( PS.cycle, NoCycle, FirstPageNum) = CHR(CyclesNotComputed)
      THEN
        FOR pageNum := SNI.nPages TO FirstPageNum BY -1 DO
          (* This is not efficient (SparseArray should export a "block change"
             procedure, but it will do. *)
          IF GetValue( PS.cycle, NoCycle, pageNum) # NoCycle THEN
            SetValue(  PS.cycle, NoCycle, pageNum, NoCycle);
            MarkScoringChanged( sNight, pageNum);
          END;
        END;
      END;
    END;
    lastScoreRec := VAL(PageNumber, SNI.dbScore^.numofrecords);
    FirstAndLastFlags( sNight, firstFlag, lastFlag);
    pageNum := firstFlag-1;
    WHILE NextChange( sNight, pageNum) DO
      (* either ScoringChanged or CommentChanged (or both) *)
      IF lastScoreRec >= pageNum THEN
        (* record already exists. Read it into buffer for modification. *)
        ModBase3.ReadDBRec( SNI.dbScore^, VAL(LONGINT, pageNum));
      ELSE
        (* record does not yet exist. Create it and preceding empty recs. *)
        LOOP
          PrepareAppend( SNI.dbScore);
          INC( lastScoreRec);
          IF lastScoreRec = pageNum THEN
            EXIT;            (* don't write it now; will do in a moment. *)
          END;
          WritePageToScoreFile( sNight, lastScoreRec, pgi, EMPTY);
        END; (* loop  *)
      END;
      PageInfoFromList( sNight, pageNum, pgi);
      WritePageToScoreFile( sNight, pageNum, pgi, NOTEMPTY);
      IF pgi.commentChanged THEN
        (* The following may update recNum array: *)
        WriteCommentToFile( sNight, pageNum, pgi);
      END;
      oldFlags := FlagsFromPGI( pgi);
      MarkNotChanged( sNight, pageNum, oldFlags); (* marks both comm & score *)
      DEC( SNI.nChangedPages);         (* in lieu of PageScoreInfoToList *)
    END; (* while NextChange *)
    (* UpdateDBFile only touches file if it has been written: *)
    ModBase3.UpdateDBFile( SNI.dbScore^);
    ModBase3.UpdateDBFile( SNI.dbComment^);
    SNI.undoExists := FALSE; (**** Not the most generous way to solve this. *)
    IF SNI.nChangedPages # 0 THEN HALT END; (**** 5/96 assert bug is fixed *)
    IF pageNum # lastFlag THEN HALT END;
  END; (* with sNight^ *)
END Save;


PROCEDURE CopyFromDBToFileName
          ( VAR pdb          : DBMisc.PDBF;      (* in - open dbf *)
            VAR name         : ARRAY OF CHAR;    (* in - new filename *)
            VAR newHandle    : CARDINAL          (* out - new file handle. *)
          )                  : BOOLEAN;          (* out - success? *)
  (* Copy db file to new name, then open new file and return handle. *)
BEGIN
  FileIO.SetFilePtr( pdb^.fileID, FileIO.FromStart, 0L);
  RETURN
    (Drectory.CopyFile( pdb^.fileID, name) = StringIO.NoError) AND
    (FileModes.OpenWithMode( newHandle, name, DBaseFileMode) =StringIO.NoError);
END CopyFromDBToFileName;


PROCEDURE CloseHandleAndReplaceWith( VAR old : CARDINAL; new : CARDINAL);
  VAR
    dumbool : BOOLEAN;
BEGIN
  dumbool := FileIO.CloseHandle( old) = StringIO.NoError;
  old := new;
END CloseHandleAndReplaceWith;


PROCEDURE SaveAs
          ( VAR sNight       : ScoredNight;          (* in/out *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR commentFile  : ARRAY OF CHAR     (* in *)
          )                  : BOOLEAN;          (* out - success? *)
  (* Closes the scoring files of sNight, copies them to the new specified
    files, then saves any outstanding changes to the new files.
    After return, sNight henceforth refers to the new files, not the old ones.
    **** A nice improvement in SaveAs would be to clean up the comment file
    ***  (sort and remove blank records). But not essential.
  *)
  VAR
    newScore, newComment : CARDINAL;
    dumbool : BOOLEAN;
BEGIN
  WITH sNight^ DO            (* shorthand SNI *)
    IF NOT CopyFromDBToFileName( SNI.dbScore, filename, newScore) THEN
      RETURN FALSE;
    END;
    IF NOT CopyFromDBToFileName( SNI.dbComment, commentFile, newComment) THEN
      dumbool := FileIO.CloseHandle( newScore) = StringIO.NoError;
      RETURN FALSE;
    END;
    CloseHandleAndReplaceWith( SNI.dbScore^.fileID,   newScore);
    CloseHandleAndReplaceWith( SNI.dbComment^.fileID, newComment);
  END; (* with sNight^ *)
  Save( sNight);
  RETURN TRUE;
END SaveAs;


PROCEDURE GetTime( VAR minutes : CARDINAL);
  (* compute minutes since midnight. *)
  VAR
    hh, mm, ss, dum : CARDINAL;
BEGIN
  EnvironUtils.GetTime( hh, mm, ss, dum);
  minutes := hh * 60 + mm;
END GetTime;



PROCEDURE MinutesUnsaved( VAR sNight : ScoredNight) : CARDINAL;
  (* How many minutes since the first change following a save? *)
  CONST
    MinutesPerDay = 60 * 24;
  VAR
    timeNow : CARDINAL;
BEGIN
  IF NumberChangedPages( sNight) = 0 THEN
    RETURN 0;
  END;
  GetTime( timeNow);
  WITH sNight^ DO            (* shorthand SNI *)
    IF timeNow < SNI.timeOfChange THEN
      INC( timeNow, MinutesPerDay);
    END;
    RETURN timeNow - SNI.timeOfChange;
  END;
END MinutesUnsaved;


PROCEDURE ResetUnsavedTime( VAR sNight : ScoredNight);
  (* Reset the time of first change for this night to be right now,
    so that calls to MinutesUnsaved will return lower values.
  *)
BEGIN
  GetTime( sNight^.SNI.timeOfChange);
END ResetUnsavedTime;


PROCEDURE CloseNight( VAR sNight : ScoredNight);
  (* Dispose of scored night and its associated memory unless NIL.
     Does not save changes if any.
  *)
BEGIN
  IF sNight # NIL THEN
    WITH sNight^ DO            (* shorthand SNI *)
      DBMisc.DisposeDBFile( SNI.dbScore);
      DBMisc.DisposeDBFile( SNI.dbComment);
      WITH SNI.pageStorage DO
        SparsArrays.Dispose( PS.stage);
        SparsArrays.Dispose( PS.cycle);
        SparsArrays.Dispose( PS.flag);
        SparsArrays.Dispose( PS.artifact);
        SparsArrays.Dispose( PS.eyeCount);
        SparsArrays.Dispose( PS.event);
        SparsArrays.Dispose( PS.comment);
        SparsArrays.Dispose( PS.comRecNum);
      END;
      SNI.nPages := 0;
    END;
    VStorage.DosDealloc( sNight, SYSTEM.SIZE(sNight^));
  END; (* if sNight *)
END CloseNight;


PROCEDURE NewPage( VAR page : ScoredPage);
  (* Create new page, whose format is defined elsewhere. *)
  VAR
    pc : PDDPageContents.PageContents;
BEGIN
  PDDPageContents.MakeEmpty( pc);
  VStorage.DosAlloc( page, SYSTEM.SIZE(page^));
  PDDPageContents.Put( pc, page);
END NewPage;


PROCEDURE DisposePage( VAR page : ScoredPage);
  (* Dispose of page unless NIL. *)
BEGIN
  IF page # NIL THEN
    VStorage.DosDealloc( page, SYSTEM.SIZE(page^));
  END;
END DisposePage;


PROCEDURE ConfirmPageScore
          ( VAR page   : ScoredPage;
            VAR staged : BOOLEAN        (* out - is page now staged? *)
          )            : BOOLEAN;       (* out - was page changed? *)
  (* If scoring and/or artifact are only tentative, indicate that they are
    no longer tentative.

    Note: tentativeStage will only be true if actual stage is NoStage,
    and preceding stage is not NoStage, in which case the suggested value
    of stage is the same as the preceding stage. See proc GetPage.

    Likewise, tentativeArtif will only be true if the actual artifact
    is blank, and preceding artifact is not blank,
    in which case the suggested value is this nonblank value.
    ***** Should we also require that the previous page be unsaved,
    ***** or recent in some sense?

    The only place where tentativeStage or tentativeArtif are changed
    outside this module are in PDDScEdit.EditStage and EditArtifact.

  *)
  (**** Should this proc ConfirmPageScore really be in PDDScEdit? *)
  VAR
    pc: PDDPageContents.PageContents;
    changed : BOOLEAN;
BEGIN
  changed := FALSE;
  PDDPageContents.Get( page, pc);
  IF pc.PC.tentativeStage THEN
    pc.PC.tentativeStage  := FALSE;
    changed := TRUE;
  END;
  IF pc.PC.tentativeArtif THEN
    pc.PC.tentativeArtif  := FALSE;
    changed := TRUE;
  END;
  IF changed THEN
    PDDPageContents.Put( pc, page);
  END;
  staged := pc.PC.stage # NoStage;
  RETURN changed;
END ConfirmPageScore;


PROCEDURE GetFieldFromList
          ( VAR spars      : SparsArrays.SparseArray;    (* in *)
                pageNum    : CARDINAL;                   (* in *)
            VAR field      : ARRAY OF SYSTEM.BYTE        (* out *)
          )                : BOOLEAN;                    (* out - found? *)
BEGIN
  IF SparsArrays.ElementExists( spars, pageNum) THEN
    SparsArrays.GetElement( spars, pageNum, SYSTEM.ADR(field));
    RETURN TRUE;
  END;
  RETURN FALSE;
END GetFieldFromList;


PROCEDURE PutFieldInList
          ( VAR spars      : SparsArrays.SparseArray;    (* in^out *)
                pageNum    : CARDINAL;                   (* in *)
            VAR field      : ARRAY OF SYSTEM.BYTE;       (* in *)
                removable  : BOOLEAN;                    (* in *)
                enableRemove : BOOLEAN                   (* in *)
          );
  (* If removable AND NOT enableRemove, does nothing. *)
BEGIN
  IF NOT removable THEN
    SparsArrays.SetElement( spars, pageNum, SYSTEM.ADR(field));
  ELSIF enableRemove THEN
    SparsArrays.RemoveElement( spars, pageNum);
  END;
END PutFieldInList;




(* ----------- procs to handle sparse transition array of char ------------ *)
(* originally just for stage transition array; now also for cycle transition *)
TYPE
  Value = CHAR;

PROCEDURE FindAndGetValueTransition
          (     valueSpar    : SparsArrays.SparseArray;    (* in *)
                noValue      : Value;                      (* in (0C or " ") *)
                pageNum      : PageNumber;                 (* in *)
            VAR transPage    : PageNumber;                 (* out - where *)
            VAR value        : Value                       (* out - what *)
          );
  (* internal. where and what is the value transition that determines the
    value of this page? (If none, including if pageNum = BeforeFirstPage,
    returns value = noValue and transPage = BeforeFirstPage.)
   *)
BEGIN
  IF SparsArrays.IndexBefore( valueSpar, pageNum + 1, transPage) THEN
    SparsArrays.GetElement(valueSpar, transPage, SYSTEM.ADR(value));
  ELSE
    value     := noValue;
    transPage := BeforeFirstPage;
  END;
END FindAndGetValueTransition;


PROCEDURE GetValue
          (     valueSpar    : SparsArrays.SparseArray;    (* in *)
                noValue      : Value;                      (* in (0C or " ") *)
                pageNum      : PageNumber                  (* in *)
          )                  : Value;                      (* out *)
  (* Internal. Returns noValue if page precedes any staging. *)
  VAR
    dumPage     : PageNumber;
    value       : Value;
BEGIN
  FindAndGetValueTransition( valueSpar, noValue, pageNum, dumPage, value);
  RETURN value;
END GetValue;


PROCEDURE SetValue
          (     valueSpar    : SparsArrays.SparseArray;    (* in *)
                noValue      : Value;                      (* in (0C or " ") *)
                thisPage     : PageNumber;                 (* in *)
                newValue     : Value       (* in *)
          );
  (* Value storage is implemented as a sparse array of value transitions.
    We must have transitions to noValue wherever known staging stops,
    including, in particular, after the last specified page.
    Page 0 (which doesn't actually exist, neither as a page nor in
    the sparse array) implicitly has value = noValue.

    Method:

    Get oldValue, the current value for this page.
    If newValue = oldValue, there is nothing to do.
    Else, this page's value is to be changed, as follows:

    if this page is a transition, and the preceding value = newValue then
      delete this page, because we don't need a transition here any more.
    else
      set this page to a transition to this newValue.
    end

    If the next page is a transition, then
      if it is a transition to the new value, delete it: no longer needed.
    else (it is not a transition, so it was the same value as this page was)
      insert (at next page) a transition to oldValue.
    end

    Note: this algorithm works, in particular, for inserting the first
    nonempty value into an empty (i.e. all noValue) value array: it causes
    this page to be set to newValue, and the following page to noValue.
   *)
  VAR
    oldValue  : Value;
    transPage, nextPage : PageNumber;
    removable, enableRemove : BOOLEAN;

  PROCEDURE ValueEquals( pn : PageNumber; testValue : Value) : BOOLEAN;
    (* tests the value at the specified page for equality with testValue. *)
  BEGIN
    RETURN GetValue(valueSpar, noValue, pn) = testValue;
  END ValueEquals;

BEGIN (* procedure SetValue *)
  (* Find the transition which has defined this page's value. *)
  FindAndGetValueTransition( valueSpar, noValue, thisPage, transPage, oldValue);
  IF oldValue = newValue THEN
    RETURN;                  (* no change *)
  END;

  (* See if specified page transition should be set or removed. *)
  removable := (transPage = thisPage) AND ValueEquals( thisPage-1, newValue);
  PutFieldInList( valueSpar, thisPage, newValue, removable, TRUE);

  (* See if following page transition should be set, removed, or kept. *)
  nextPage := thisPage + 1;
  removable := SparsArrays.IndexAfter( valueSpar, thisPage, transPage) AND
               (transPage = nextPage);
  enableRemove := removable AND ValueEquals( nextPage, newValue);
  PutFieldInList( valueSpar, nextPage, oldValue, removable, enableRemove);
END SetValue;


PROCEDURE AppendValue
          ( valueSpar    : SparsArrays.SparseArray;    (* in *)
            thisPage     : PageNumber;                 (* in *)
            newValue     : Value;      (* in *)
            prevValue    : Value       (* in *)
          );
  (* For efficiency, this does the work of SetValue when we are first
    setting up the value array, so we know that neither this nor later
    pages yet exist. It leaves the value array in an unterminated
    state, i.e. no concluding noValue entry, which should be done explicitly
    by a call to this proc with newValue = noValue.
  *)
BEGIN
  IF newValue # prevValue THEN
    SparsArrays.SetElement( valueSpar, thisPage, SYSTEM.ADR(newValue));
  END; (* if newValue *)
END AppendValue;

(* ------------ end of procs to handle value transition array ----------- *)

(* ------------ procs to handle flags array ----------- *)

PROCEDURE FlagsFromPGI( VAR pgi: PageInfo) : FlagSet;
  (* Return the storable booleans in the page, as a flagset.
    Note: checks (not necessary, but just for consistency) that
    changedFromFile is consistent with its constituent bools.
    Ignores PC.tentativeStage, PC.tentativeArtif.
  *)
  VAR
    flags : FlagSet;
BEGIN
  flags := NoFlags;
  IF pgi.EPC.PC.changedFromFile # (pgi.scoringChanged OR pgi.commentChanged)
  THEN
    HALT;
  END;
  IF pgi.EPC.PC.badData THEN INCL( flags, BadData); END;
  IF pgi.scoringChanged THEN INCL( flags, ScoringChanged); END;
  IF pgi.commentChanged THEN INCL( flags, CommentChanged); END;
  RETURN flags;
END FlagsFromPGI;


PROCEDURE FlagsToPGI( flags : FlagSet; VAR pgi: PageInfo);
  (* Put the flagset's storable booleans into the page.
     Note: PC.changedFromFile is set from two other flags.
   *)
BEGIN
  pgi.EPC.PC.badData := BadData         IN flags;
  pgi.scoringChanged := ScoringChanged IN flags;
  pgi.commentChanged := CommentChanged IN flags;
  pgi.EPC.PC.changedFromFile := pgi.scoringChanged OR pgi.commentChanged;
END FlagsToPGI;


PROCEDURE FirstAndLastFlags
          (     sNight       : ScoredNight;      (* in *)
           VAR  firstChange  : PageNumber;       (* out *)
           VAR  lastChange   : PageNumber        (* out *)
          );
  (* Internal. Return first and last pages with flags set. *)
  VAR
    flagSpar : SparsArrays.SparseArray;
BEGIN
  flagSpar := sNight^.SNI.pageStorage.PS.flag;(**** opaque ptr. *)
  IF NOT SparsArrays.FirstIndex( flagSpar, firstChange) THEN HALT END;
  IF NOT SparsArrays.LastIndex(  flagSpar, lastChange)  THEN HALT END;
END FirstAndLastFlags;


TYPE (* only used internally in NextChange and PrevChange. *)
  NextIndexProc = PROCEDURE( VAR SparsArrays.SparseArray,
                                 SparsArrays.IndexType,
                             VAR SparsArrays.IndexType
                           ) : BOOLEAN;


PROCEDURE NextOrPrevChange
          (     sNight       : ScoredNight;      (* in *)
            VAR pageNum      : PageNumber;       (* in/out *)
                lookProc     : NextIndexProc     (* in *)
          )                  : BOOLEAN;          (* out - any more? *)
  (* used in NextChange, PrevChange.
    Find the next/prev page changed, after/before starting value of pageNum.
    If there is another page changed, leaves pageNum set to it. Otherwise,
    leaves it set to last/first page which has a flag (if any), returns false.
  *)
  VAR
    flagSpar : SparsArrays.SparseArray;
    flags    : FlagSet;
BEGIN
  flagSpar := sNight^.SNI.pageStorage.PS.flag;(**** opaque ptr. *)
  REPEAT
    IF NOT lookProc( flagSpar, pageNum, pageNum) THEN
      RETURN FALSE
    END;
    SparsArrays.GetElement( flagSpar, pageNum, SYSTEM.ADR(flags));
  UNTIL (flags * ChangeFlags) # NoFlags;
  RETURN TRUE;
END NextOrPrevChange;


PROCEDURE NextChange
          (     sNight       : ScoredNight;      (* in *)
            VAR pageNum      : PageNumber        (* in/out *)
          )                  : BOOLEAN;          (* out - any more? *)
BEGIN
  RETURN NextOrPrevChange( sNight, pageNum, SparsArrays.IndexAfter);
END NextChange;


PROCEDURE PrevChange
          (     sNight       : ScoredNight;      (* in *)
            VAR pageNum      : PageNumber        (* in/out *)
          )                  : BOOLEAN;          (* out - any more? *)
BEGIN
  RETURN NextOrPrevChange( sNight, pageNum, SparsArrays.IndexBefore);
END PrevChange;


PROCEDURE MarkNotChanged
          (     sNight       : ScoredNight;      (* in^out *)
                pageNum      : PageNumber;       (* in *)
                oldFlags     : FlagSet           (* in - prev flag contents *)
          );
  (* Assumes that this page is presently marked as changed, so flag exists.
    Caller must adjust SNI.nChangedPages.
  *)
  VAR
    flags    : FlagSet;
BEGIN
  flags := oldFlags;
  IF (flags * ChangeFlags) = NoFlags THEN HALT END;
  flags := flags - ChangeFlags;
  PutFieldInList( sNight^.SNI.pageStorage.PS.flag,
                  pageNum, flags, flags = NoFlags, TRUE);
END MarkNotChanged;


PROCEDURE MarkScoringChanged
          (     sNight       : ScoredNight;      (* in^out *)
                pageNum      : PageNumber                  (* in*)
          );
  (* Checks whether page is already marked as changed. If it is not,
    marks it and adjusts SNI.nChangedPages.
  *)
  VAR
    flagSpar : SparsArrays.SparseArray;
    flags : FlagSet;
    dumbool :  BOOLEAN;
BEGIN
  WITH sNight^ DO            (* SNI *)
    flagSpar := SNI.pageStorage.PS.flag;(**** opaque ptr. *)
    flags := NoFlags;
    dumbool := GetFieldFromList( flagSpar, pageNum, flags);
    IF NOT(ScoringChanged IN flags) THEN
      IF (flags * ChangeFlags) = NoFlags THEN (* 'if' added 5/96 to fix bug *)
        IF SNI.nChangedPages = 0 THEN
          (* this is the first change since save (or other all-saved state) *)
          ResetUnsavedTime( sNight);
        END;
        INC( SNI.nChangedPages);
      END;
      INCL( flags, ScoringChanged);
      SparsArrays.SetElement( flagSpar, pageNum, SYSTEM.ADR(flags));
    END;
  END; (* with sNight^ *)
END MarkScoringChanged;


(* ------------ end of procs to handle flags array ----------- *)

(* ------------  procs to handle comments array ----------- *)

(* Comment text is stored in its array only if it is non-blank.
   Comment recNum is stored in its array only if record exists in dbfile.
   Once a record exists in dbfile, it may be blanked but it will not
   be removed.
   Thus, there can be comments with no recNums (not yet in file), and
   recnums with no comments (blank record in file, or record in file
   has been blanked in memory).
   However the typical comment has both a recnum and comment text.
*)

PROCEDURE CommentRecNumFromList
          (     sNight       : ScoredNight;      (* in^out*)
                pageNum      : PageNumber;       (* in *)
            VAR recNum       : RecNumType        (* out - 0 if none. *)
          )                  : BOOLEAN;          (* out - found? *)
BEGIN
  IF GetFieldFromList( sNight^.SNI.pageStorage.PS.comRecNum, pageNum, recNum)
  THEN
    IF recNum = 0 THEN HALT END;
    IF recNum > sNight^.SNI.nComments THEN HALT END;
    RETURN TRUE;
  ELSE
    recNum := 0;
    RETURN FALSE;
  END;
END CommentRecNumFromList;


PROCEDURE CommentRecNumToList
          (     sNight       : ScoredNight;      (* in^out*)
                pageNum      : PageNumber;       (* in *)
                recNum       : RecNumType        (* in - do nothing if 0. *)
          );
  (* Must only be called with a valid (nonzero) record number in comment file.
    A record number for a given page is never changed in the course of a
    run, because even if the comment is blanked, the record remains.
  *)
BEGIN
  SparsArrays.SetElement( sNight^.SNI.pageStorage.PS.comRecNum, pageNum,
                          SYSTEM.ADR(recNum));
END CommentRecNumToList;


PROCEDURE CommentToList
          (     sNight       : ScoredNight;      (* in^out*)
                pageNum      : PageNumber;       (* in *)
                append       : BOOLEAN;          (* in - during initial read *)
            VAR pgi          : PageInfo          (* in *)
          );
  (* If blank, removes from list (unless append, in which case it won't be
    in the list so there is no need to check).
    If not blank, put into the list.
    Does not touch the flags.
  *)
BEGIN
  PutFieldInList( sNight^.SNI.pageStorage.PS.comment, pageNum,
                  pgi.EPC.PC.comment,
                  PosUtils.IsBlank( pgi.EPC.PC.comment), NOT append);
END CommentToList; (* procedure *)


PROCEDURE ReadCommentFromFile
          ( VAR sNight       : ScoredNight;      (* in *)
                recNum       : CARDINAL;         (* in - which dbf record? *)
            VAR pageNum      : PageNumber;       (* out - epoch# from record. *)
            VAR pgi          : PageInfo          (* (in)/out *)
          )                  : BOOLEAN;          (* out - read ok? *)
  (* recNum is assumed to be valid: if not, Modbase read will fail.
    Sets only comment (possibly blank) in pgi; leaves rest of pgi unchanged.
    Sets output param pageNum.
  *)
  VAR
    db       : DBMisc.PDBF;

  PROCEDURE GetField( fldEnum : CommentFieldEnum; VAR contents : ARRAY OF CHAR);
  BEGIN
    DBMisc.GetRequiredField( db, sNight^.SNI.commFieldNums[fldEnum], contents);
  END GetField;

  PROCEDURE GetNumField( fldEnum : CommentFieldEnum; VAR contents : CARDINAL
                       ) : BOOLEAN;
    (* returns 0 and false if bad number, 0 and true if blank. *)
  BEGIN
    RETURN DBMisc.GetDBCardinal( db, sNight^.SNI.commFieldNums[fldEnum],
                                 contents);
  END GetNumField;

BEGIN (* procedure ReadCommentFromFile *)
  WITH sNight^  DO                     (* shorthand SNI *)
    db := SNI.dbComment;
    ModBase3.ReadDBRec( db^, VAL(LONGINT, recNum));

    IF NOT GetNumField( DBComEpoch, pageNum) OR (pageNum = 0) THEN
      RETURN FALSE;
    END;
    GetField( DBComComment, pgi.EPC.PC.comment);
    BlankFill( pgi.EPC.PC.comment);
    RETURN TRUE;
  END; (* with sNight^ *)
END ReadCommentFromFile;


PROCEDURE WriteCommentToFile
          ( VAR sNight       : ScoredNight;      (* in^out *)
                pageNum      : PageNumber;       (* in *)
            VAR pgi          : PageInfo          (* in - comment & its recnum *)
          );
  (* Called when comment is marked as different than in file. Either:
      - no comment in file, and comment is blank: no action.
      - no comment in file, comment is not blank. Add to end of file and
        update recNum sparse array.
      - existing file comment needs revision, so revise it.
    Doesn't change pgi.
  *)
  VAR
    db       : DBMisc.PDBF;
    recNum   : RecNumType;

  PROCEDURE PutString(    fldEnum : CommentFieldEnum;
                     VAR contents : ARRAY OF CHAR);
  BEGIN
    DBFields.Replace( db^, sNight^.SNI.commFieldNums[fldEnum], contents);
  END PutString;

  PROCEDURE PutNum( fldEnum : CommentFieldEnum; contents : CARDINAL);
  BEGIN
    DBMisc.PutDBCardinal( db, sNight^.SNI.commFieldNums[fldEnum], contents);
  END PutNum;

BEGIN (* procedure WriteCommentToFile *)
  WITH sNight^  DO                     (* shorthand SNI *)
    db := SNI.dbComment;
    IF CommentRecNumFromList( sNight, pageNum, recNum) THEN
      (* Position db file and read record into modbase's buffer *)
      ModBase3.ReadDBRec( db^, VAL(LONGINT, recNum));
    ELSE
      (* There is no record for this page in the comment database *)
      IF PosUtils.IsBlank( pgi.EPC.PC.comment) THEN
        (* We would be here if a comment was written and then erased before
          being saved to file.
        *)
        RETURN;
      END;
      PrepareAppend( SNI.dbComment);
      INC( SNI.nComments);
      recNum := SNI.nComments;
      CommentRecNumToList( sNight, pageNum, recNum);
    END;
    PutNum(    DBComEpoch,   pageNum);
    PutString( DBComComment, pgi.EPC.PC.comment);
    ModBase3.WriteDBRec( db^);
  END; (* with sNight^ *)
END WriteCommentToFile;


(* ------------ end of procs to handle comments array ----------- *)

CONST
  APPEND = TRUE;
  NOAPPEND = FALSE;
  PREVCHANGE = TRUE;
  NOPREVCHANGE = FALSE;

PROCEDURE PageScoreInfoToList
          ( VAR sNight       : ScoredNight;      (* in *)
                pageNum      : PageNumber;       (* in *)
            VAR pgi          : PageInfo;         (* in *)
                appending    : BOOLEAN;          (* in *)
                prevChanged  : BOOLEAN           (* in *)
          );
  (* Internal. Puts contents of specified page.
    appending is true if this is being used to construct a list of pages
    for the first time, so we know that this page and its successors
    do not yet exist in the list. If this is the case, then stage & cycle
    are not set at all; they must be done separately.

    prevChanged indicates whether the previous contents of this page
    (before this operation) were already changedFromFile.
    Uses this, and pgi.EPC.changedFromFile, to adjust SNI.nChangedPages.
  *)
  VAR
    flags : FlagSet;

  PROCEDURE Set( VAR spars : SparsArrays.SparseArray; (* in *)
                 VAR field : ARRAY OF SYSTEM.BYTE;    (* in: NB must be VAR *)
                     isEmpty : BOOLEAN);              (* in *)
  BEGIN
    PutFieldInList( spars, pageNum, field, isEmpty, NOT appending);
  END Set;

  PROCEDURE SetStr( VAR spars : SparsArrays.SparseArray;   (* in *)
                    VAR field : ARRAY OF CHAR);            (* in *)
  BEGIN
    Set( spars, field, PosUtils.IsBlank( field));
  END SetStr;

BEGIN
  WITH sNight^  DO                     (* shorthand SNI *)
    WITH SNI.pageStorage DO            (* shorthand PS *)
      IF NOT appending THEN
        (* Note: If appending, this must be done by separate call to AppendValue *)
        SetValue( PS.stage, NoStage, pageNum,     pgi.EPC.PC.stage);
        SetValue( PS.cycle, NoCycle, pageNum, CHR(pgi.EPC.PC.cycle));
      END;
      flags := FlagsFromPGI( pgi);
      Set(    PS.flag,     flags,      flags = NoFlags);
      Set(    PS.eyeCount, pgi.EPC.PC.eye,  pgi.EPC.PC.eye = 0);
      SetStr( PS.artifact, pgi.EPC.PC.artifact);
      SetStr( PS.event,    pgi.EPC.PC.event);
    END; (* with SNI.pageStorage *)

    (* Maintain nChangedPages and timeOfChange: *)
    IF prevChanged # pgi.EPC.PC.changedFromFile THEN
      IF prevChanged THEN
        DEC( SNI.nChangedPages);  (* because page isn't now changed from file *)
      ELSE
        (* this page is now changed, but wasn't until now. *)
        IF SNI.nChangedPages = 0 THEN
          (* this is the first change since save (or other all-saved state) *)
          ResetUnsavedTime( sNight);
        END;
        INC( SNI.nChangedPages);
      END;
    END;
  END;
END PageScoreInfoToList;


PROCEDURE PutPage
          ( VAR sNight       : ScoredNight;      (* in^out *)
                pageNum      : PageNumber;       (* in *)
                page         : ScoredPage        (* in *)
          );
  (* Save contents of specified page to the scored night structures.
    If the contents are no different than existing contents, does nothing.
    Otherwise, sets changedFromFile true. Does does not affect file contents.
    Does not change or dispose of the input page record.

    Note: Even if changedFromFile was set true in PDDScEdit, this is only
    used by PDDScInfo for immediate display of the page. What counts is
    whether the fields have been changed: this then affects whether anything
    is actually stored in the internal arrays now.
  *)
  VAR
    oldPGI, newPGI : PageInfo;
    scoresEqual, commentsEqual : BOOLEAN;
BEGIN
  PageInfoFromList( sNight, pageNum, oldPGI);
  newPGI := oldPGI;          (* for flags. *)
  PDDPageContents.Get( page, newPGI.EPC);
  PDDPageContents.Equal( newPGI.EPC, oldPGI.EPC, scoresEqual, commentsEqual);
  IF scoresEqual AND commentsEqual THEN
    RETURN;
  END;
  IF NOT scoresEqual THEN
    newPGI.scoringChanged := TRUE;
  END;
  IF NOT commentsEqual THEN
    newPGI.commentChanged := TRUE;
  END;
  newPGI.EPC.PC.changedFromFile := TRUE;
  WITH sNight^ DO
    SNI.lastPageChanged := pageNum;
    IF pageNum > SNI.nPages THEN
      SNI.nPages := pageNum;
    END;
  END;
  IF newPGI.EPC.PC.tentativeStage THEN
    (* don't save a stage that's only tentative. *)
    newPGI.EPC.PC.stage := NoStage;
  END;
  IF newPGI.EPC.PC.tentativeArtif THEN
    (* don't save an artifact that's only tentative. *)
    newPGI.EPC.PC.artifact[0] := 0C;
    BlankFill( newPGI.EPC.PC.artifact);
  END;
  IF newPGI.EPC.PC.badData AND (newPGI.EPC.PC.eye # BadEyeValue) THEN
    newPGI.EPC.PC.badData := FALSE;         (* it's been fixed, so turn off *)
  END;
  PageScoreInfoToList( sNight, pageNum, newPGI, NOAPPEND,
                       oldPGI.EPC.PC.changedFromFile);

  (* cyle numbers are invalidated whenever staging is changed. *)
  IF newPGI.EPC.PC.stage # oldPGI.EPC.PC.stage THEN
    MarkCyclesNotComputed( sNight);
  END; (* if newPGI.EPC.stage *)

  IF NOT commentsEqual THEN
    CommentToList( sNight, pageNum, NOAPPEND, newPGI);
  END;
  SaveForUndo( sNight, pageNum, oldPGI);
END PutPage;


PROCEDURE PageInfoFromList
          ( VAR sNight       : ScoredNight;      (* in *)
                pageNum      : PageNumber;       (* in *)
            VAR pgi          : PageInfo          (* out *)
          );
  (* Internal. Gets contents of specified page.
     Any fields not stored for this page default to empty.
  *)
  VAR
    flags : FlagSet;

  PROCEDURE Get( VAR spars : SparsArrays.SparseArray;      (* in *)
                 VAR field : ARRAY OF SYSTEM.BYTE);        (* out *)
    (* leaves target field untouched if entry does not exist in array. *)
    VAR
      dumbool :  BOOLEAN;
  BEGIN
    dumbool := GetFieldFromList( spars, pageNum, field);
  END Get;

BEGIN
  MakePageInfoEmpty( pgi);      (* blanks all: default *)
  IF pageNum <= sNight^.SNI.nPages THEN
    flags := NoFlags;                            (* default *)
    WITH sNight^.SNI.pageStorage DO            (* shorthand PS *)
      WITH pgi.EPC DO        (* shorthand PC *)
        PC.stage :=     GetValue( PS.stage, NoStage, pageNum);
        PC.cycle := ORD(GetValue( PS.cycle, NoCycle, pageNum));
        Get( PS.flag,     flags);
        Get( PS.artifact, PC.artifact);
        Get( PS.eyeCount, PC.eye);
        Get( PS.event,    PC.event);
        Get( PS.comment,  PC.comment);
      END; (* with pgi.EPC *)
    END; (* with sNight^ *)
    FlagsToPGI( flags, pgi);
  END;
END PageInfoFromList;




PROCEDURE GetPage
          ( VAR sNight       : ScoredNight;      (* in *)
                pageNum      : PageNumber;       (* in *)
            VAR page         : ScoredPage        (* in^out *)
          );
  (* Read the contents of the specified page into "page", which must have
    previously been created by proc NewPage.
    Returns empty page if this page was never Put.
    If stage not set yet, sets it tentatatively to the stage of the previous
    page, if any. Note that a tentative stage won't be saved later; it must
    be confirmed (made non-tentative) first. (Likewise tentative artifact).
  *)
  VAR
    pgi: PageInfo;
    prevStage : PDDPageContents.Stage;
    prevArtif : PDDPageContents.Artifact;
BEGIN
  PageInfoFromList( sNight, pageNum, pgi);
  WITH sNight^ DO            (* shorthand SNI *)

    IF pgi.EPC.PC.stage = NoStage THEN
      prevStage := GetValue( SNI.pageStorage.PS.stage, NoStage, pageNum - 1);
      IF (prevStage # NoStage) AND
         NOT (prevStage IN PDDParms.CYP.explicitStages)
      THEN
        pgi.EPC.PC.stage := prevStage;
        pgi.EPC.PC.tentativeStage := TRUE;
      END;
    END;

    IF artifactsAreCarried AND
      (pageNum - 1 = SNI.lastPageChanged) AND
       PosUtils.IsBlank( pgi.EPC.PC.artifact) AND
       GetFieldFromList( SNI.pageStorage.PS.artifact, SNI.lastPageChanged,
                         prevArtif)
       AND
       NOT PosUtils.IsBlank( prevArtif)
    THEN
      pgi.EPC.PC.artifact := prevArtif;
      pgi.EPC.PC.tentativeArtif := TRUE;
    END;

    IF NOT SNI.cyclesComputed THEN
      (* there may have been a cycle value here from when cycles were
        previously computed. It is no longer valid; don't return it to client.
      *)
      pgi.EPC.PC.cycle := ORD(NoCycle);
    END; (* if NOT *)
  END; (* with sNight^ *)
  PDDPageContents.Put( pgi.EPC, page);
END GetPage;


PROCEDURE GetFileName( sNight : ScoredNight; VAR fname : ARRAY OF CHAR);
  (* what is the filename for this night? *)
BEGIN
  M2Strings.Assign( sNight^.SNI.dbScore^.name, fname);
END GetFileName;


PROCEDURE GetNumPages( sNight : ScoredNight) : PageNumber;
  (* Returns number of highest page which has been Put. *)
BEGIN
  RETURN sNight^.SNI.nPages;
END GetNumPages;


PROCEDURE SetPageNIL( VAR page : ScoredPage);
  (* set this page NIL so it can be handled by DisposePage w/o error. *)
BEGIN
  page := NIL;
END SetPageNIL;


PROCEDURE SetNightNIL( VAR sNight : ScoredNight);
  (* set this page NIL so it can be handled by DisposePage w/o error. *)
BEGIN
  sNight := NIL;
END SetNightNIL;


PROCEDURE Revert
          ( VAR sNight       : ScoredNight;      (* in *)
                pageNum      : PageNumber        (* in *)
          )                  : BOOLEAN;          (* true if changed. *)
  (* Returns FALSE if this page has not been changed. Otherwise,
    resets the contents of the specified page back to file contents
    for that page, or to empty if this page is not in the file.
  *)
  VAR
    oldPGI, newPGI : PageInfo; (* before, after reversion *)
    inPage : PageNumber;
    recNum : RecNumType;
BEGIN
  PageInfoFromList( sNight, pageNum, oldPGI);
  IF NOT oldPGI.EPC.PC.changedFromFile THEN
    RETURN FALSE;
  ELSE
    (* For simplicity, we revert both scoring and comment if either
      has changed. Hyper-efficiency would require more discrimination.
    *)
    IF pageNum <= VAL(PageNumber, sNight^.SNI.dbScore^.numofrecords) THEN
      ReadPageFromScoreFile( sNight, pageNum, newPGI);
    ELSE
      MakePageInfoEmpty( newPGI);
    END;
    IF CommentRecNumFromList( sNight, pageNum, recNum) THEN
      (* There's a comment on file: go get it: *)
      IF NOT ReadCommentFromFile( sNight, recNum, inPage, newPGI)
         OR (inPage # pageNum)
      THEN
        (**** file corruption? Handle more slickly? *)
        PassError.Beep;
        RETURN FALSE;
      END;
    END;
    (* oldPGI.changedFromFile is true here;
      newPGI.changedFromFile is usually false here (unless badData)
    *)
    PageScoreInfoToList( sNight, pageNum, newPGI, NOAPPEND, PREVCHANGE);

    (* cyle numbers are invalidated whenever staging is changed;
      also if Revert changes the cycle number.
    *)
    IF (newPGI.EPC.PC.stage # oldPGI.EPC.PC.stage) OR
       (newPGI.EPC.PC.cycle # oldPGI.EPC.PC.cycle)
    THEN
      MarkCyclesNotComputed( sNight);
    END;

    CommentToList( sNight, pageNum, NOAPPEND, newPGI);
    SaveForUndo( sNight, pageNum, oldPGI)
  END; (* if not oldPGI *)
  RETURN TRUE;
END Revert;



PROCEDURE SaveForUndo
          ( VAR sNight       : ScoredNight;      (* in *)
                pageNum      : PageNumber;       (* in *)
            VAR pgi          : PageInfo    (* in *)
          );
  (* internal; when changing a page, save prev value for future Undo. *)
BEGIN
  WITH sNight^ DO            (* shorthand SNI *)
    SNI.undoPage   := pageNum;
    SNI.undoPGI    := pgi;
    SNI.undoExists := TRUE;
  END;
END SaveForUndo;


PROCEDURE PageOfRecentChange
          (     sNight       : ScoredNight;      (* in *)
            VAR lastPage     : PageNumber        (* out - page number if any. *)
          )                  : BOOLEAN;          (* out - page found? *)
  (* Return the page number which would be affected by an Undo operation,
    if any.
  *)
BEGIN
  WITH sNight^ DO            (* shorthand SNI *)
    IF SNI.undoExists THEN
      lastPage := SNI.undoPage;
      RETURN TRUE;
    ELSE
      RETURN FALSE;
    END;
  END; (* with sNight^ *)
END PageOfRecentChange;


PROCEDURE Undo
          ( VAR sNight       : ScoredNight;      (* in *)
                pageNum      : PageNumber        (* in *)
          )                  : BOOLEAN;
  (* If the specified page was the last one to be changed (whether by
    Edit, Revert, or a previous Undo, then change it back to its state
    before that change.
  *)
  VAR
    oldPGI : PageInfo;
BEGIN
  WITH sNight^ DO            (* shorthand SNI *)
    IF SNI.undoExists AND (SNI.undoPage = pageNum) THEN
      PageInfoFromList( sNight, pageNum, oldPGI);
      PageScoreInfoToList( sNight, pageNum, SNI.undoPGI, NOAPPEND,
                          oldPGI.EPC.PC.changedFromFile);

      (* cyle numbers are invalidated whenever staging is changed. *)
      IF SNI.undoPGI.EPC.PC.stage # oldPGI.EPC.PC.stage THEN
        MarkCyclesNotComputed( sNight);
      END;

      CommentToList( sNight, pageNum, NOAPPEND, SNI.undoPGI);
      SaveForUndo( sNight, pageNum, oldPGI);
      RETURN TRUE;
    END; (* if SNI.undoExists *)
  END; (* with sNight^ *)
  RETURN FALSE;
END Undo;


PROCEDURE Search
          ( VAR sNight       : ScoredNight;      (* in *)
                firstPage    : PageNumber;       (* in *)
                lastPage     : PageNumber;       (* in *)
                whichField   : PDDTypes.ScoreFieldType;   (* in *)
                searchMode   : SearchMode;       (* in *)
            VAR searchString : ARRAY OF CHAR;    (* in *)
            VAR pageFound    : PageNumber        (* out - where found. *)
          )                  : BOOLEAN;          (* out - whether found. *)
  (* Search the specified range of pages for the first page for which
    the specified scoring field meets the criteria specified in searchMode
    and searchString. If found, sets pageFound and returns TRUE. Else returns
    false. Note: if searchMode = SearchEmpty, and search direction is
    forward, it will always succeed, if only on the page number following
    the last scored page, so the client must determine if this is a valid
    page number.
  *)
  VAR
    emCount : CARDINAL;
    spar    : SparsArrays.SparseArray;

  PROCEDURE ConvertEyeCount() : BOOLEAN;
  BEGIN (* procedure ConvertEyeCount *)
    IF searchMode = SearchMatch THEN
      IF NOT StrConv.StrToCardinal( searchString, 0, emCount)
        OR (emCount > BadEyeValue)
      THEN
        RETURN FALSE;
      END;
      IF emCount = 0 THEN
        searchMode := SearchEmpty;
      END;
    END;
    RETURN TRUE;
  END ConvertEyeCount;


  PROCEDURE SearchForEmpty() : BOOLEAN;
  BEGIN
    IF firstPage <= lastPage THEN
      SparsArrays.MissingIndexAfter( spar, firstPage - 1, pageFound);
      RETURN  pageFound <= lastPage;
    ELSE
      RETURN SparsArrays.MissingIndexBefore( spar, firstPage + 1, pageFound) AND
             (pageFound >= lastPage);
    END; (* if firstPage *)
  END SearchForEmpty;


  PROCEDURE SearchForAny() : BOOLEAN;
  BEGIN
    IF firstPage < lastPage THEN
      RETURN SparsArrays.IndexAfter( spar, firstPage - 1, pageFound) AND
             (pageFound <= lastPage);
    ELSE
      RETURN SparsArrays.IndexBefore( spar, firstPage + 1, pageFound) AND
             (pageFound >= lastPage);
    END;
  END SearchForAny;


  PROCEDURE SearchForStringMatch( VAR lookFor : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    RETURN SparsArrays.SearchString( spar, firstPage, lastPage,
                                     lookFor, pageFound);
  END SearchForStringMatch;


  PROCEDURE SearchStageTransition() : BOOLEAN;
    (* A stage transition stored at page N can be considered to be a divider
      between page N-1 and page N. When we search forward for a transition,
      this numbering is appropriate, but when we search backward, the page
      numbers for each transition are larger by 1 than they should be. To
      compensate for this, we increase the search page range by 1, search,
      then decrease the result page by 1.
    *)
  BEGIN
    IF firstPage < lastPage THEN
      (* next array entry is next transition. *)
      RETURN SearchForAny();
    ELSE
      INC(firstPage);
      INC(lastPage);
      IF NOT SearchForAny() THEN
        RETURN FALSE;
      END;
      DEC( pageFound);
      RETURN TRUE;
    END;
  END SearchStageTransition;


  PROCEDURE SearchStageMatch() : BOOLEAN;
    VAR
      stageNow : PDDPageContents.Stage;
      iChar  : CARDINAL;
      aPage  : PageNumber;
      found  : BOOLEAN;
      dumbool : BOOLEAN;

    PROCEDURE SearchForChar() : BOOLEAN;
      (* sets aPage and returns true if specified char is found in spar *)
    BEGIN
      RETURN SparsArrays.SearchElement(
        spar, firstPage, lastPage, SYSTEM.ADR(searchString[iChar]), aPage);
    END SearchForChar;

  BEGIN
    IF searchMode = SearchEmpty  THEN
      StrEdit.AssignStr( NoStage, searchString);
    END;
    stageNow := GetValue( sNight^.SNI.pageStorage.PS.stage, NoStage, firstPage);
    IF PosUtils.Present( stageNow, searchString) THEN
      pageFound := firstPage;
      RETURN TRUE;
    END;
    (* For each character in the search string, find its first occurence.
      The closest one (of all requested characters) wins.
    *)
    found := FALSE;
    IF firstPage < lastPage THEN
      INC(firstPage);
      FOR iChar := 0 TO M2Strings.Length( searchString) - 1 DO
        IF SearchForChar() AND (NOT found OR (aPage < pageFound)) THEN
          pageFound := aPage;
          found := TRUE;
        END;
      END; (* for iChar *)
    ELSIF firstPage = lastPage THEN
      RETURN FALSE;
    ELSE
      (* searching backwards: *)
      DEC(firstPage);
      FOR iChar := 0 TO M2Strings.Length( searchString) - 1 DO
        IF SearchForChar() AND (NOT found OR (aPage > pageFound)) THEN
          pageFound := aPage;
          found := TRUE;
        END;
      END; (* for iChar *)
      IF found THEN
        (* Since the original firstPage is not any desired stage,
          and since pageFound is a forward transition to a desired stage,
          then pageFound must be eventually followed by the transition
          which defines the original firstPage.
          Therefore the next transition after pageFound exists
          and is the immediate successor of the desired page.
        *)
        dumbool := SparsArrays.IndexAfter( spar, pageFound, pageFound);
        IF NOT dumbool THEN HALT END;
        DEC(pageFound);
      (* if appropriate (nothing found yet, and NoStage is among the
        desired stages, and the first page is not staged),
        find the implicit NoStage which begins the record.
      *)
      ELSIF PosUtils.Present( NoStage, searchString) AND
        SparsArrays.FirstIndex( spar, pageFound) AND
        (pageFound > FirstPageNum)
      THEN
        DEC(pageFound);
        found := TRUE;
      END; (* if found *)
    END;
    RETURN found;
  END SearchStageMatch;


BEGIN (* procedure Search *)
  WITH sNight^.SNI.pageStorage DO      (* shorthand PS *)
    CASE whichField OF
        PDDTypes.Stage :    spar := PS.stage;
          (* Stage must be processed differently because it stores transitions
            rather than occurences.
            Also, in mode SearchMatch, we can search for one of several stages,
            not just one; in mode SearchAny, we search for a transition;
            and in mode SearchEmpty we search for an explicitly blank record
            rather than (as in other fields) a missing array record.
          *)
          IF searchMode = SearchAny THEN
            RETURN SearchStageTransition();
          ELSE
            RETURN SearchStageMatch();
          END;
      | PDDTypes.EMCount :  spar := PS.eyeCount;
                            IF NOT ConvertEyeCount() THEN RETURN FALSE; END;
      | PDDTypes.Artifact : spar := PS.artifact;
      | PDDTypes.Event :    spar := PS.event;
      | PDDTypes.Comment :  spar := PS.comment;
    END; (* case *)
  END; (* with sNight^ *)

  (* whichField is NOT Stage here. *)
  CASE searchMode OF
      SearchEmpty : RETURN SearchForEmpty();
    | SearchAny   : RETURN SearchForAny();
    | SearchMatch :
        IF whichField = PDDTypes.EMCount THEN
          RETURN SparsArrays.SearchElement( spar, firstPage, lastPage,
                                            SYSTEM.ADR(emCount), pageFound);
        ELSE
          RETURN SearchForStringMatch( searchString);
        END;
  END; (* case searchMode *)
END Search; (* procedure *)


PROCEDURE SearchForChange
          ( VAR sNight       : ScoredNight;      (* in *)
                firstPage    : PageNumber;       (* in *)
                lastPage     : PageNumber;       (* in *)
            VAR pageFound    : PageNumber        (* out - where found. *)
          )                  : BOOLEAN;          (* whether found. *)
  (* Search the specified range of pages (not counting firstPage)
    for the first page which has been changed and not saved to file.
    If found, sets pageFound and returns TRUE. Else returns false.
  *)
BEGIN
  pageFound := firstPage;
  IF firstPage < lastPage THEN
    RETURN NextChange( sNight, pageFound) AND (pageFound <= lastPage);
  ELSIF firstPage = lastPage THEN
    RETURN FALSE;
  ELSE
    RETURN PrevChange( sNight, pageFound) AND (pageFound >= lastPage);
  END;
END SearchForChange;



PROCEDURE GetDescription
          ( VAR sNight       : ScoredNight;      (* in *)
            VAR str          : ARRAY OF CHAR     (* out *)
          );
  (* returns a score file description string. *)
  VAR
    comment : PDDPageContents.UserComment;
BEGIN
  IF GetFieldFromList( sNight^.SNI.pageStorage.PS.comment, FirstPageNum,comment)
  THEN
    M2Strings.Assign( comment, str);
  ELSE
    str[0] := 0C;
    BlankFill( str);
  END;
END GetDescription;


PROCEDURE MarkCyclesNotComputed( VAR sNight : ScoredNight);
  (* If we had imagined that cycles had been computed, banish the thought. *)
BEGIN
  WITH sNight^ DO            (* shortcut SNI *)
    IF SNI.cyclesComputed THEN
      SNI.cyclesComputed := FALSE;
      (* Set page 1 cycle to CyclesNotComputed & mark the page as changed. *)
      SetValue( SNI.pageStorage.PS.cycle, NoCycle, FirstPageNum,
                CHR(CyclesNotComputed));
      MarkScoringChanged( sNight, FirstPageNum);
    END;
  END; (* with sNight^ *)
END MarkCyclesNotComputed;


PROCEDURE ErrorMessage( str : ARRAY OF CHAR);
  VAR
    msg     : PromptType;
    dumbool : BOOLEAN;
    dumStr  : CHAR;
BEGIN
  M2Strings.Concat( str, ". Press the Escape key. ", msg);
  PassError.Beep;
  dumStr  := " ";
  dumbool := DTMonText.ReadString( msg, dumStr, 1);
END ErrorMessage;


PROCEDURE ComputeCycles( VAR sNight : ScoredNight) : BOOLEAN;
  (* Compute cycle numbers for each scored page of the night.
    Cannot be undone. Cycle numbers cannot be reverted.
    Initially, all pages are given cycle number 0, and SNI.cyclesComputed
    is FALSE.  Whenever this is false, GetPage will always return cycle
    number equal 0.
    When ComputeCycles is called successfully, cyclesComputed is set TRUE,
    so that GetPage will return the cycle value stored in each page.

    Subsequently, if stage is changed on any page, then cyclesComputed is set
    back to FALSE, and page 1's cycle num is changed to 99. This is done via
    MarkCyclesNotComputed, called right after PageScoreInfoToList is called,
    in PutPage, Undo, and Revert.

    When an existing scoring file is read, cyclesComputed is set TRUE only
    if the cycle numbers increase in orderly fashion across the night.
    So if the first page has cycle 99, or if there is only cycle zero,
    then cyclesComputed will be false.
  *)
  CONST
    ElemSize =
      ((SYSTEM.SIZE(PDDCycles.BurstInfo)+1) DIV 2) * 2; (**** non-portable *)
    MaxElems = MAX(CARDINAL) DIV 2 DIV ElemSize;
    MaxBurst = ORD(MAX(PDDCycles.PagesPerBurst));
  VAR
    arrSize, nelems, nallocs, extraBursts : CARDINAL;
    memHandle : VStorage.MemHandle;
    pBursts : POINTER TO ARRAY [0..MaxElems] OF PDDCycles.BurstInfo;
    ok : BOOLEAN;
    unscoredEndCount : CARDINAL;

  PROCEDURE LockBursts;
  BEGIN
    IF pBursts = NIL THEN
      pBursts := VStorage.LockMem( memHandle);
    END;
  END LockBursts;

  PROCEDURE UnlockBursts;
  BEGIN
    IF pBursts # NIL THEN
      VStorage.UnLockMem( memHandle);
      pBursts := NIL;
    END;
  END UnlockBursts;


  PROCEDURE ErrorMsgWithNum
            ( s1  : ARRAY OF CHAR;
              num : CARDINAL;
              s2, s3 : ARRAY OF CHAR);
    CONST
      PageStringSize = 5;
    VAR
      numStr : ARRAY [0..PageStringSize] OF CHAR;
      erms    : PromptType;
  BEGIN
    StrConv.CardinalToStr( num, 1, numStr);
    StrEdit2.Concat4(s1, numStr, s2, s3, erms);
    ErrorMessage( erms);
  END ErrorMsgWithNum;


  PROCEDURE MakeStageBurstArray() : BOOLEAN;
    (* Assumes and requires that pBursts is valid (from call to LockBursts). *)
    (* Returns false if staging is not suitable for cycle computation. *)
    VAR
      prevPageNum, pageNum   : PageNumber;
      burstNum  : CARDINAL;
      stageForBurst : PDDPageContents.Stage;
      duration  : CARDINAL;
      burstLength : CARDINAL;
  BEGIN
    WITH sNight^ DO            (* shortcut SNI *)
      WITH SNI.pageStorage DO            (* shorthand PS *)
        stageForBurst := GetValue( PS.stage, NoStage, FirstPageNum);
        IF stageForBurst # NoStage THEN
          (* In this case, the first sparse array index (preceding page 1) does
            not end a burst, since page 1 itself is scored.
          *)
          DEC(nelems);         (* this is still at least 1 *)
        END;

        prevPageNum := FirstPageNum;
        burstNum := 0;
        WHILE SparsArrays.IndexAfter( PS.stage, prevPageNum, pageNum) DO
          IF (stageForBurst = NoStage) AND (burstNum > 0) THEN
            ErrorMsgWithNum( "Page ", prevPageNum,
                             " is unscored but is between scored pages","");
            RETURN FALSE;
          END;
          duration := pageNum - prevPageNum;
          REPEAT   (* normally just one repetition here, unless long burst *)
            burstLength := duration;
            IF duration > MaxBurst THEN
              (* process long bursts, too long to hold duration in one byte: *)
              burstLength := MaxBurst;
              INC( nelems);
              IF nelems > nallocs THEN
                HALT;  (**** too many long bursts: should give ermsg!! *)
              END; (* if nelems *)
            END; (* if duration *)
            WITH pBursts^[burstNum] DO   (* shorthand BSI *)
              BSI.duration := CHR(burstLength);
              BSI.stage := stageForBurst;
            END;
            INC( burstNum);
            DEC( duration, burstLength);
          UNTIL duration=0;
          prevPageNum := pageNum;
          IF pageNum <= SNI.nPages THEN
            SparsArrays.GetElement( PS.stage, pageNum,
                                    SYSTEM.ADR(stageForBurst));
          END;
        END; (* while *)
        IF burstNum # nelems THEN HALT END;
      END; (* with SNI.pageStorage *)
    END; (* with sNight^ *)
    RETURN TRUE;
  END MakeStageBurstArray;


  PROCEDURE ClearPriorSleepOnsetEvents;
    (* If event Sleep Onset has already been marked, clear it.
      **** Note: does not do sophisticated search: e.g. if code is "SO"
      ***  and event is "ESOP", will change it to "EP".
    *)
    VAR
      whichPage : CARDINAL;
      event : PDDPageContents.UserEvent;
      dumbool : BOOLEAN;
      spars   : SparsArrays.SparseArray;
  BEGIN
    IF PosUtils.IsBlank( PDDParms.CYP.sleepOnsetCode) THEN
      RETURN;                (* no onset code defined, so don't bother. *)
    END;
    spars := sNight^.SNI.pageStorage.PS.event;
    whichPage := FirstPageNum;
    WHILE Search( sNight, whichPage, sNight^.SNI.nPages, PDDTypes.Event,
                  SearchMatch, PDDParms.CYP.sleepOnsetCode, whichPage)
    DO
      (* Get the event field for this page, and chop out the onset code. *)
      dumbool := GetFieldFromList( spars, whichPage, event);
      IF NOT dumbool THEN HALT END;
      StrEdit.ReplaceStr( PDDParms.CYP.sleepOnsetCode, "", event);
      StrEdit.CrunchBlanks( event);
      PutFieldInList( spars, whichPage, event, PosUtils.IsBlank( event), TRUE);
      MarkScoringChanged( sNight, whichPage);
    END;
  END ClearPriorSleepOnsetEvents;



  PROCEDURE MarkSleepOnsetPage( onsetPage : CARDINAL);
    (* Mark the page on which sleep onset was detected.
      If the code won't fit in the event field, don't mark it, and warn
      the user, but otherwise proceed normally.
    *)
    CONST
      Separator = " ";       (* hence we can use CrunchBlanks below. *)
      SeparatorSize = 1;
    VAR
      event : PDDPageContents.UserEvent;
      spars   : SparsArrays.SparseArray;
  BEGIN
    IF PosUtils.IsBlank( PDDParms.CYP.sleepOnsetCode) THEN
      RETURN;                (* no onset code defined, so don't bother. *)
    END;
    spars := sNight^.SNI.pageStorage.PS.event;
    IF GetFieldFromList( spars, onsetPage, event) THEN
      StrEdit.CrunchBlanks( event);
      IF M2Strings.Length(event) + SeparatorSize +
        M2Strings.Length(PDDParms.CYP.sleepOnsetCode)  > SYSTEM.SIZE(event)
      THEN
        ErrorMsgWithNum( "Event field in page ", onsetPage,
          " has no room for sleep onset code ", PDDParms.CYP.sleepOnsetCode);
        RETURN;
      END;
      StrEdit.Append( event, Separator);
    ELSE
      event := "";
    END; (* if GetFieldFromList *)
    StrEdit.Append( event, PDDParms.CYP.sleepOnsetCode);
    PutFieldInList( spars, onsetPage, event, FALSE, FALSE);
    MarkScoringChanged( sNight, onsetPage);
  END MarkSleepOnsetPage;


  PROCEDURE CycleAlgorithm();
    (* Assumes, and requires, that pBursts be valid (from prior call to LockBursts).
      Invalidates pBursts after using it.
     *)
    VAR
      onsetFound : BOOLEAN;
      onsetIndex : CARDINAL; (* not used now. *)
      onsetPage  : CARDINAL; (* relative to first page *)
  BEGIN
    PDDCycles.ComputeCycles( pBursts^, nelems,
                             onsetFound, onsetIndex, onsetPage);
    UnlockBursts; (* 8/15/2002 - fix bug. *)
    IF onsetFound THEN
      MarkSleepOnsetPage( FirstPageNum + onsetPage);
    END;
  END CycleAlgorithm;


  PROCEDURE SaveCycleNumbers;
    (**** For initial implementation, most of this is being done directly,
     ***  if inefficiently. The most efficient way to do it would be
     ***  to re-implement flags using the SetValue procs, so that only a few
     ***  sparse array entries would be needed to indicate that they all
     ***  need saving. Then we would do a multiple-array merge/purge,
     ***  dealing only with transitional pages, instead of every page.
     *)
    VAR
      firstPage, nextPage : PageNumber;
      burstNum  : CARDINAL;
      chunksPerPage : LONGINT;

    PROCEDURE SaveBurst( lastPage : PageNumber;
                         newCycle : PDDCycles.CycleNumber);
      (**** This is the very inefficient loop; see note a few lines up. *)
      VAR
        pageNum : PageNumber;
    BEGIN
      WITH sNight^.SNI.pageStorage DO            (* shorthand PS *)
        FOR pageNum := firstPage TO lastPage DO
          IF GetValue( PS.cycle, NoCycle, pageNum) # newCycle THEN
            UnlockBursts;
            SetValue(  PS.cycle, NoCycle, pageNum, newCycle);
            MarkScoringChanged( sNight, pageNum);
          END;
        END;
      END;
    END SaveBurst;

  BEGIN
    WITH sNight^ DO            (* shortcut SNI *)
      WITH SNI.pageStorage DO            (* shorthand PS *)
        firstPage := FirstPageNum;
        FOR burstNum := 0 TO nelems-1 DO
          LockBursts;
          WITH pBursts^[burstNum] DO   (* shorthand BSI *)
            nextPage := firstPage + ORD(BSI.duration);
            SaveBurst( nextPage-1, BSI.cycle);
          END;
          firstPage := nextPage;
        END; (* for burstNum *)
        SaveBurst( SNI.nPages, NoCycle);
      END; (* with SNI.pageStorage *)
    END; (* with sNight^ *)
    chunksPerPage := VAL(LONGINT, DTConfig.COI.NFIFOBufsPerSec * PDDParms.CYP.secsPerPage);
    (* chunks / (chunks/sec * secs/page) = nPages *)
    unscoredEndCount :=
      VAL( CARDINAL, (PDDBuffers.GetNumChunksAvail() + chunksPerPage-1L) DIV chunksPerPage)
      -(nextPage-FirstPageNum);
  END SaveCycleNumbers;


BEGIN (* procedure ComputeCycles *)
  WITH sNight^ DO            (* shortcut SNI *)
    (* Once only, we permit a re-calc even though nothing seems to have
      changed, because the user may have modified the scoring rules.
      But since scoring rules can't change in midstream, we don't let it
      happen twice.
    *)
    IF SNI.cyclesComputed AND NOT SNI.originalCycles THEN
      RETURN TRUE;           (* nothing to compute; nothing has changed. *)
    END;

    (* Normally, each stage transition ends a burst. *)
    nelems := SparsArrays.NIndexes( SNI.pageStorage.PS.stage);
    IF nelems < 2 THEN
      ErrorMessage("No scored pages");
      RETURN FALSE;
    END;
    ClearPriorSleepOnsetEvents;
    (* Long bursts will be subdivided into smaller bursts, each of at
      most MaxBurst pages. What's the greatest possible number of such
      extra bursts?
      We also allow for one burst of NoStage at the end to take us up to
      nPages if necessary.
    *)
    extraBursts := (SNI.nPages - nelems) DIV MaxBurst + 2;
    nallocs := nelems + extraBursts;   (* allows for long bursts. *)
    arrSize := ElemSize * nallocs;
    IF NOT VStorage.AllocMem( memHandle, arrSize) THEN
      ErrorMessage( "Insufficient memory to compute cycles");
      RETURN FALSE;
    END;
    pBursts := NIL;
    LockBursts;

    ok := MakeStageBurstArray();
    unscoredEndCount := 0;
    IF ok THEN
      CycleAlgorithm();
      SaveCycleNumbers;
    END;
    UnlockBursts;
    VStorage.DeallocMem( memHandle, arrSize);
    IF unscoredEndCount = 0 THEN
      ErrorMessage("Cycle numbers computed");
    ELSE
      ErrorMsgWithNum("Cycle numbers computed. NOTE: ", unscoredEndCount,
      " unscored pages at end of record","");
    END;
    SNI.cyclesComputed := ok;
    SNI.originalCycles := FALSE;
  END; (* with sNight^ *)
  RETURN ok;
END ComputeCycles; (* procedure *)

BEGIN
  checkedSwitches := FALSE;
  artifactsAreCarried := TRUE; (* default *)
END PDDScore. (* implementation module *)
(* CRC = 37563;108 08 03 21 51 10 *)
