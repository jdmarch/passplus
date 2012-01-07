IMPLEMENTATION MODULE DbaseZoom;
(*
Copyright (c) Delta Software, 1988-1999. All rights reserved.
System:     Database
Last Edit:  August 6, 1999 8:15PM
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Builds on DbaseDictionary and PMI's screen frames.
  Operations with zoom fields between files in dictionary.
  Procedures are in this module which use type ZoomKey, or which
  use display frames.
  Allows a pop-up screen of data from a data base which is linked to from
  a field in the current database.

Revision History:
  June 8, 1988 - first draft
  June 18, 1988 - ZoomToRecord now uses frame, not file parameter.
    fixed no return value in WriteKeyedRecord, GetOrCreateZoomedRecord.
    Add toFileSeq result from MakeZoomKeyFromFrame.
    When constructing a zoom key, reject blank fields.
    ReconstructFrame after a zoom.
  June 19, 1988 - SetNormalColors before making text of frame.
  June 21, 1988 - in AddFieldToFrame, set RetValue to normlnext for zoom key.
    In ZoomKeyHandler, treat Return as Tab. Confirm before escaping zoom.
    fix buggy in CompareListToFrameFields. Type in MakeZoomKeyFromFrame.
    use GetImagePtrForField in place of GetFieldText.
    Make zoom keys case insensitive.
    FindRecordWithKey needs to read the records to test key..
    Don't zoom to deleted record.
  June 21, 1988 - remove CreateRecordWithKey, WriteKeyedRecord.
    Add CreateFieldListWithKey.
    Remove CreateRecordWithKey, WriteKeyedRecord.
    Don't write blank records when zooming to new key.
  June 22, 1988 - correct recursion bug in ZoomKeyHandler; prevKeyHandler
    should not be stacked per each iteration.
    In ZoomToRecord have visual nesting of nested zooms.
  June 23, 1988 - twiddle visual nesting (endcol).
    implement "guarded" fields in AddFieldToFrame. ValidateRecInFrame.
  June 26, 1988 - GetKeyedDataField, ReadRecordWithKey.
  June 29, 1988 - correct stmt seq bug in ValidateRecInFrame.
    add param to MakeKeyForZoom. New ChoicesForFrameField.
    adjust left margin in zoom frame. Change prompts to include choices.
  July 1, 1988 - don't have extra blank line betwen headline and zoom head.
  July 6, 1988 - DisposeZoomKey.
  July 7, 1988 - in FindRecordWithKey, test for empty file (DbIndex bug).

  July 1, 1989 - new name: DBIndxes; PDBX now opaque, can't dereference.
    Use CurrentRec to find recno now. Compass now from VWindows.
  August 6, 1989 - insert, then remove FramePainter.RedrawField at end of
    ChoicesForFrameField. (this was not the bug!)
  Sept. 8, 1989 - mbc.  Put in dynamic range checking for REAL type.
    Fix bug in zoomed frame initial pointer location.
  October 6, 1989 - Change real range to include negative numbers.
    Note: this precludes the automatic detection of underflow.
  October 31, 1989 - mbc. AddFieldToFrame modified to handle different prompts
    for different zoom levels.
  November 14, 1989 - mbc. Remove changes for zoomed-to records.
  November 22, 1989 - mbc. Add ViewRecordInFrame and modified
    AddDataListToFrame to make it more general and exportable.
  January 8, 1990 - mbc.  Call to AddFrameToScreen to get correct prompt
    for Choices screen.
  January 14, 1990 - mbc.  Modify AddFieldToFrame to handle fields already
    added that need additional data filled in.
  January 24, 1990 - mbc.  Remove parameter in AddFieldToFrame.
  February 12, 1990 - mbc.  Change MakeZoomKeyFromFrame so that the
    zoomValues are all filled in even if the proc returns false.  To fix
    problem with F2 giving too wide a range of choices on multi-key files.
  February 17, 1990 - modify 2/12 changes, so that MakeZoomKeyFromFrame
    will always clean itself up when it fails; this requires adding new
    param acceptBlank. Add bool return to GetZoomFieldInfo; crashes on
    guarded fields.
  March 6, 1990 - mbc.  Changes to support authorization levels; "guarded"
    replaced by code using auth. levels.
  March 8, 1990 - mbc.  Fill in field record decimalPlaces from dictionary
    in AddFieldToFrame.
  March 15, 1990 - mbc.  Use dictionary-supplied numeric range values in
    AddFieldToFrame.
  March 18, 1990 - Prevent Zoom from creating new record if user (dictionary)
    authorization level < file auth level. Prevent Choices from deleting
    a record if user auth <= file auth. Fix: GetZoomFieldInfo needs to
    check whether TreatAsNew.
  March 28, 1990 - mbc.  Add capability of template selection for zoomed-to
    records which don't exist yet.
  March 29, 1990 - mbc.  GetZoomFieldInfo pulled out of ChoicesForFrameField
    so that GetChoiceForTemplate could use it.
  March 31, 1990 - mbc.  Save bottom line and restore for Choices.
  May 10, 1990 - mbc.  Remove redundant call to DisposeRecKeySet.
  September 10, 1990 - change some imports from DbaseDict to DictData.
  February 5, 1991 - mbc.  Add dummy ListThisRecProc for ChoicesFromDBFile.
  March 29-30, 1991 - Rather than doing PushFrame when zoom or choice key hit,
    make a new frame and use it; quicker. So use new Frames3. Qualify imports.
    Make ViewRecordInFrame not do PushFrame, so changes its spec.
    Change ZoomToRecord param from DisplayFrame to DisplayFile.
  April 2, 1991 - explicitly init fieldsInRecord before calling DBFDataToList.
  April 7, 1991 - use new shorthands .FLD and .FIL.
  April 8, 1991 - adjust AskYesNo call - fewer params.
  December 1, 1992 - fixing ancient EMS bug: if imagePtr^.text is passed as
    a value param, it is copied in whole, but this may not all be in legal
    memory space. This changed procs MakeZoomKeyFromFrame, UpdateRecFromFrame.
    Also replace old Frames2.GetImagePtrForField with ScrnUtl1.GetFieldImagePtr
    (identical).
  November 12, 1993 - PDBX now from DBMisc2 not DBMisc.
  November 14, 1993 - adapt to new params in module DbaseChoices. Remove
    ChoiceActionNoDelete to DbaseChoices.
  December 13, 1994 - VWindows no longer uses WindowHandle.
  February 11, 1995 - display bottom line before showing a zoom screen
    (was already there from table display in PassDigs, but is missing
    in PassSump.)
  September 25, 1998 - in AddFieldToFrame, consider negative FLD.fieldDec
    (user controlled decimals).
  April 20, 1999 - fix leak in ViewRecordInFrame (only used in DbaseChoices).
    Never disposed of the data list.
  August 6, 1999 - in AddFieldToFrame, when defining a non-editable field as
    a goto field, set its menu key to maxchar so that F10 will still work
    as submit key on these fields.

    **** NOTE: the partitioning between this and DbaseDictionary is poor.
    **** Note: if a database somehow has a non-numeric value in a numeric
      zoom-from field, then FindRecordWithKey will fail in FindPositionN.
*)

(* PMI: *)
IMPORT ControlUtils, DBFields, DBIndxes, DspFiles, FramePainter, GenLists,
  InputManager, Key, ListUtils, ModBase3, Numbers, PosUtils, ScrnTypes,
  ScrnUtl1, ScrnUtl2, StrEdit, UserOps, VWindows, M2Strings;

(* JDM: *)
IMPORT DbaseChoices;
FROM DbaseDictionary IMPORT
  DataDictionary, FileSeqNum, FieldSeqNum, LongNameLength, AnyFieldType,
  FileHeader, FieldHeader, NumberOfFields, GetFileHeadBySeq, GetFieldHeadBySeq,
  KeyNumRange, MaxKeyNum, AuthorizeLevel, GetAuthorizationLevel;
FROM DictData IMPORT GetFieldPosBySeq, DBFDataToList, GetDBFP;
FROM DBMisc IMPORT GetRequiredField, PDBF;
FROM DBMisc2 IMPORT PDBX;
FROM DBOps1 IMPORT sortAscending;
FROM Frames2 IMPORT AddPromptToField, ChangeFieldNum, AddFrameToScreen;
FROM PassError IMPORT AskYesNo, MessageBox2, MessageBox3;
FROM RecKeySets IMPORT
  RecKeySet, NewRecKeySet, DisposeRecKeySet, AddToRecKeySet, GetFromRecKeySet;
FROM StrEdit2     IMPORT EqualCAP;
IMPORT Frames3;

TYPE
  ZoomKey = RecKeySet;
CONST
  (* frame names (or parts thereof: *)
  ZoomFrameNameBase    = "ZoomFile";
  ChoiceFrameNameBase  = "ChoiceFile";
  FrameNameDefault     = "Default";
  TemplateFileBase = "TemplateFile";
  TemplateBottomName = "TemplateBottom";
  ChoicesBottom      = "ChoicesBottom";
  ZoomBottom         = "EditBottom";
  TemplateChoiceName = "TemplateChoice";
  NewZoomBlank    = "NewZoomBlankRecord";
  NewZoomTemplate = "NewZoomTemplate";

  GuardedFieldPrompt = "You cannot edit ";
  EntryPrompt        = "Enter or edit ";
  ZoomPrompt         = ". F2 Choices; F3 Zoom";
  GuardedZoomPrompt  = ". F3 Zoom this value";

(* Note: global variables for zooming are declared on page 8. *)


PROCEDURE MakeZoomKeyFromFrame
          (     fromFrame    : ScrnTypes.DisplayFrame;  (* in - data here. *)
                dict         : DataDictionary;   (* in - files defined here *)
                fromFileSeq  : FileSeqNum;       (* in - zoom-from file *)
                fromFieldSeq : FieldSeqNum;      (* in - zoom-from field *)
                acceptBlanks : BOOLEAN;          (* in - blank key ok? *)
            VAR toFileSeq    : FileSeqNum;       (* out - # of zoom-to file *)
            VAR zoomValue    : ZoomKey           (* out - constructed key. *)
          )                  : BOOLEAN;          (* out - key made ok? *)
  (* Make a zoom key from the current field in the specified frame. *)
  (* Returns false if field is not a zoom field, *)
  (* or if a zoom-from field is blank and acceptBlanks is FALSE. *)
  (* If returns TRUE, then zoomValue has been created and must later *)
  (* be disposed of. *)
  (* NOTE --- ASSUMPTIONS: *)
  (*  Current field came from the specified from-file. *)
  (*  CurrentField in frame is the same field specified by fromFileSeq. *)
  (*  All cataloged fields in this file, are held as fields in the frame, *)
  (*    in dictionary order, for the record being zoomed from. *)
  VAR
    fileHead  : FileHeader;
    fieldHead : FieldHeader;
    keySeq    : KeyNumRange;
    fieldContents : AnyFieldType;
BEGIN (* procedure MakeZoomKeyFromFrame *)
  GetFileHeadBySeq( dict, fromFileSeq, fileHead);
  GetFieldHeadBySeq( fileHead, fromFieldSeq, fieldHead);
  WITH fieldHead DO
    WITH fromFrame^ DO
      IF (FLD.zoomFileSeq = 0) OR (CurrentField < fromFieldSeq) THEN
        RETURN FALSE;          (* not a zoom field, or inconsistent frame. *)
      END; (* if zoomFileSeq *)
      toFileSeq := FLD.zoomFileSeq;
      NewRecKeySet( zoomValue, FLD.nFieldsToZoom );
      FOR keySeq := 1 TO FLD.nFieldsToZoom DO
        ScrnUtl1.GetFieldText( fromFrame,
                      CurrentField - fromFieldSeq + FLD.fieldsToZoom[keySeq],
                      fieldContents);
        IF NOT acceptBlanks AND PosUtils.IsBlank( fieldContents) THEN
          DisposeRecKeySet(zoomValue);
          RETURN FALSE;
        END; (* if PosUtils.IsBlank *)
        AddToRecKeySet( zoomValue, keySeq, fieldContents);
      END; (* for keySeq *)
    END; (* with fromFrame^ *)
  END; (* with fieldHead *)
  RETURN TRUE;
END MakeZoomKeyFromFrame; (* procedure *)


PROCEDURE DisposeZoomKey( VAR key : ZoomKey);
  (* dispose of zoom key's storage *)
BEGIN (* procedure DisposeZoomKey *)
  DisposeRecKeySet( key);
END DisposeZoomKey; (* procedure *)



PROCEDURE MakeKeyForZoom
          (     dict         : DataDictionary;   (* in *)
                fromFileSeq  : FileSeqNum;       (* in - zoom-from file *)
                fromFieldSeq : FieldSeqNum;      (* in - zoom-from field *)
            VAR toFileSeq    : FileSeqNum;       (* out - # of zoom-to file *)
            VAR key          : ZoomKey           (* out - constructed key. *)
          )                  : BOOLEAN;          (* out - key made ok *)
  (* Takes the field values from the current record in the from file. *)
  (* Returns a key which can be used to zoom on the specified field. *)
  (* Returns false if no current record or if field is not a zoom field, *)
  (* or if a zoom-from field is blank. *)
  VAR
    fileHead  : FileHeader;
    fieldHead : FieldHeader;
    keySeq    : KeyNumRange;
    string    : AnyFieldType;
    pos       : CARDINAL;
BEGIN (* procedure MakeKeyForZoom *)
  GetFileHeadBySeq( dict, fromFileSeq, fileHead);
  IF fileHead.FIL.subFile^.currentrecnum = 0L THEN
    RETURN FALSE;            (* no current record *)
  END; (* if fileHead.subFile^.currentrecnum *)
  GetFieldHeadBySeq( fileHead, fromFieldSeq, fieldHead);
  WITH fieldHead DO
    IF FLD.zoomFileSeq = 0 THEN
      RETURN FALSE;          (* not a zoom field. *)
    END; (* if zoomFileSeq *)
    NewRecKeySet( key, FLD.nFieldsToZoom );
    FOR keySeq := 1 TO FLD.nFieldsToZoom DO
      GetFieldPosBySeq( fileHead, FLD.fieldsToZoom[keySeq], pos);
      GetRequiredField( fileHead.FIL.subFile, pos, string);
      IF PosUtils.IsBlank(string) THEN
        DisposeRecKeySet( key);
        RETURN FALSE;
      END; (* if PosUtils.IsBlank *)
      AddToRecKeySet( key, keySeq, string);
    END; (* for keySeq *)
    toFileSeq := FLD.zoomFileSeq;
  END; (* with fieldHead *)
  RETURN TRUE;
END MakeKeyForZoom; (* procedure *)


PROCEDURE CreateFieldListWithKey
          ( VAR fileHead     : FileHeader;       (* in - for which file? *)
                key          : ZoomKey;          (* in - with what keyval? *)
            VAR list         : GenLists.GenList  (* out - list of fields. *)
          );
  (* Makes all fields in out list empty, except key fields as specified. *)
  VAR
    frameFieldNum  : FieldSeqNum;
    keySeq    : KeyNumRange;
    string    : AnyFieldType;
BEGIN (* procedure CreateFieldListWithKey *)
  GenLists.NewList( list);
  WITH fileHead DO
    FOR frameFieldNum := 1 TO NumberOfFields(fileHead) DO
      GenLists.ListInsert("", GenLists.StrCode, list, frameFieldNum);
    END; (* for frameFieldNum *)
    FOR keySeq := 1 TO FIL.nKeys DO
      GetFromRecKeySet( key, keySeq, string);
      GenLists.ListReplace( string, GenLists.StrCode, list, FIL.keys[keySeq]);
    END; (* for keySeq *)
  END; (* with fileHead *)
END CreateFieldListWithKey; (* procedure *)


PROCEDURE AddFieldToFrame
          (     dict            : DataDictionary; (* in - dictionary in use *)
            VAR string          : ARRAY OF CHAR;  (* in - field contents *)
            VAR fieldHead       : FieldHeader;    (* in - field descriptor *)
                changeFrame     : ScrnTypes.DisplayFrame; (* in^out - dest. *)
                col, row        : CARDINAL;       (* in - startloc in frame. *)
                frameFieldNum   : CARDINAL;       (* in - location of field *)
                newRecord       : BOOLEAN         (* in - TRUE if record new *)
          );
  (* add an input field to the specified display frame, using the *)
  (* field specifications from the dictionary.  If the field is already *)
  (* in the frame, modify the data for the field only.  *)
  (* If frameFieldNum = MAX(CARDINAL), the field will be added to the frame. *)
  (* newRecord helps control data protection: if record is new, it can be *)
  (*   changed if field authorization level is one below user's auth level *)

  VAR
    frameFieldPtr : ScrnTypes.InputFieldPtr;
    prompt        : ARRAY [0..79] OF CHAR;
    numFieldsInFrame : CARDINAL;
    currentAuthLevel : AuthorizeLevel;

BEGIN (* procedure AddFieldToFrame *)
  numFieldsInFrame := ScrnUtl1.FieldListTotal( changeFrame );
  WITH fieldHead DO
    IF frameFieldNum > numFieldsInFrame THEN
      ControlUtils.AddStrField( changeFrame, col, row, string, FLD.width);
      ScrnUtl1.GetFieldPtr( changeFrame, numFieldsInFrame+1, frameFieldPtr);
    ELSE
      ScrnUtl1.GetFieldPtr( changeFrame, frameFieldNum, frameFieldPtr );
    END; (* if NOT *)
    WITH frameFieldPtr^ DO
      req := FLD.required;
      GetAuthorizationLevel( dict, currentAuthLevel );
      IF (currentAuthLevel < FLD.authorizeLevel) OR
         ((NOT newRecord) AND (currentAuthLevel = FLD.authorizeLevel)) THEN
        req := FALSE;  (* make sure field not required, since can't change. *)
        (* field cannot be changed by user: *)
        M2Strings.Concat( GuardedFieldPrompt, FLD.fieldDesc, prompt);
        StrEdit.CutTrailingChars( " ", prompt);
        IF FLD.zoomFileSeq # 0 THEN
          StrEdit.Append( prompt, GuardedZoomPrompt);
        END; (* if zoomFileSeq *)
        IF FLD.zoomFileSeq=0 THEN
          typ := ScrnTypes.DispCode;      (* display-only *)
        ELSE
          typ := ScrnTypes.GotoCode;
          MenuKey := ORD(MAX(CHAR)); (* JDM 8/6/99, see Userops.DefaultKeyHandler *)
          ReturnVal := changeFrame^.normlnext;
        END; (* if zoomFileSeq=0 *)
      ELSE
        M2Strings.Concat( EntryPrompt, FLD.fieldDesc, prompt);
        StrEdit.CutTrailingChars( " ", prompt);
        IF FLD.zoomFileSeq # 0 THEN
          StrEdit.Append( prompt, ZoomPrompt);
        END; (* if zoomFileSeq *)
        IF FLD.fieldType="N" THEN
          (* numeric non-guarded value. *)
          IF FLD.fieldDec # 0 THEN         (* have a Real number *)
            typ := ScrnTypes.RealCode;
            (* use the values supplied by the user. *)
            rMin := FLD.lowLimit.realLimit;
            rMax := FLD.highLimit.realLimit;
            decimalPlace := VAL( ScrnTypes.DecimalPlaceType, FLD.fieldDec );
          ELSE
            typ := ScrnTypes.IntCode;
            iMin := FLD.lowLimit.intLimit;
            iMax := FLD.highLimit.intLimit;
          END; (* if fieldDec *)
        END; (* if fieldType="N" *)
      END; (* if guarded *)
      IF frameFieldNum > numFieldsInFrame THEN
        AddPromptToField( changeFrame, ScrnUtl1.FieldListTotal( changeFrame ),
                          prompt);
      ELSE
        AddPromptToField( changeFrame, frameFieldNum, prompt );
      END; (* if NOT *)
    END; (* with frameFieldPtr^ *)
  END; (* with fieldHead *)
END AddFieldToFrame; (* procedure *)

PROCEDURE AddDataListToFrame
          (    dict           : DataDictionary; (* in - dictionary to use *)
               fileHead       : FileHeader;    (* in - file with data *)
               changFrame     : ScrnTypes.DisplayFrame;  (* in-frame to load *)
               fieldsInRecord : GenLists.GenList;(* in - fields to add *)
               allowWidthOver : BOOLEAN;       (* in - true if overflow ok *)
               newRecord      : BOOLEAN        (* in - TRUE if record "new" *)
          )                   : BOOLEAN;
  (*  takes data from fieldsInRecord, & makes a zoom frame. *)
  VAR
    fieldHead : FieldHeader;
    fieldSeq  : FieldSeqNum;
    frameWidth, nextVirtRow : CARDINAL;
    string    : AnyFieldType;
  CONST
    LeftMargin = 3;
BEGIN (* procedure AddDataListToFrame *)
  WITH changFrame^ DO
    (* assume box *)
    frameWidth := endcol-startcol-LeftMargin+1-LongNameLength;
    nextVirtRow := headline + 1;
    parent    := ScrnTypes.CancelInput;
    normlnext := ScrnTypes.SubmitInput;
  END; (* with changFrame^ *)
  FOR fieldSeq := 1 TO NumberOfFields( fileHead) DO
    GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
    WITH fieldHead DO
      IF (FLD.width > frameWidth) AND (NOT allowWidthOver) THEN
        MessageBox3( "Your zoom request has been cancelled because ",
                    "the zoom frame is too narrow to hold field ",
                    FLD.fieldName);
        RETURN FALSE;
      END; (* if width *)
      ScrnUtl2.WriteToFrame( changFrame, LeftMargin, nextVirtRow,
                             FLD.fieldDesc);
      ListUtils.GetStr( fieldsInRecord, fieldSeq, string);
      AddFieldToFrame( dict, string, fieldHead, changFrame,
                       LeftMargin + 1 + LongNameLength, nextVirtRow,
                       MAX(CARDINAL), (newRecord OR fileHead.FIL.treatAsNew));
      INC( nextVirtRow);
    END; (* with fieldHead *)
  END; (* for fieldSeq *)
  RETURN TRUE;
END AddDataListToFrame; (* procedure *)

PROCEDURE ViewRecordInFrame
          (    dict          : DataDictionary;   (* in - to get fileHead *)
               fileSeq       : FileSeqNum;       (* in - identifies file *)
               recnum        : LONGINT;          (* in - record number to get *)
               viewFrame     : ScrnTypes.DisplayFrame; (* in- frame to load *)
               frameName     : ScrnTypes.AFrameName (* in - frame to display *)
          );
  (* Load a frame from the frame file that contains viewFrame; read a data *)
  (* record from the fileSeq file and store it in a list.  Copy the list *)
  (* fields into the given frame (frameName) and display in in viewFrame. *)
  (* Then, run ControlFrame and return the nextFrame result *)
  (* The caller must interpret any changes made to the frames passed *)
  (* The caller MUST also provide the KeyHandler. *)
  (**** Note: list of fields will be displayed at a fixed visual nesting *)
  (*** level - 2 levels from the top.  Change this by either: setting up *)
  (*** a global level variable; passing as a parameter; or modifying the *)
  (*** start col and row based on values in the previously displayed frame *)
  CONST
    currentLevel = 1;                  (**** temporary - make param. later *)
  VAR
    fileHead : FileHeader;             (* used to copy data to list *)
    db : PDBF;                         (* database pointer for read *)
    dbx : PDBX;                        (* unused parameter to GetDBFP *)
    list : GenLists.GenList;                    (* holds data record fields *)
BEGIN (* procedure ViewRecordInFrame *)
  DspFiles.ReadDisplayFrame( viewFrame^.FromFile, viewFrame, frameName );
  GetFileHeadBySeq( dict, fileSeq, fileHead );
  GetDBFP( dict, fileSeq, db, dbx );
  (* now, read the record.  May actually be there, but why take a chance? *)
  ModBase3.ReadDBRec( db^, recnum );
  DBFDataToList( fileHead, list );
  (* Put the list data into the frame to be displayed *)
  IF AddDataListToFrame( dict, fileHead, viewFrame, list, TRUE, FALSE ) THEN
    AdjustBordersForLevel( viewFrame, currentLevel );      (* nest to right *)
    FramePainter.ShowDisplayFrame( viewFrame, 0, 0, 0, 0 );
  END; (* if AddDataListToFrame *)
  GenLists.DisposeList(list);
END ViewRecordInFrame; (* procedure *)


PROCEDURE UpdateRecFromFrame
          ( VAR fileHead     : FileHeader;       (* in ^ out *)
                inFrame      : ScrnTypes.DisplayFrame;     (* in *)
                fieldOffset  : CARDINAL (*in: # fields in frame before data *)
          );
  (* Copy the contents of input fields from a display frame to the current *)
  (* record for this file, starting with the field following "fieldOffset". *)
  VAR
    fieldSeq : FieldSeqNum;
    fieldHead: FieldHeader;
    imageP   : ScrnTypes.ImageElmtPtr;
    fieldContents : AnyFieldType;
BEGIN (* procedure UpdateRecFromFrame *)
  FOR fieldSeq := 1 TO NumberOfFields( fileHead) DO
    GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
    ScrnUtl1.GetFieldImagePtr( inFrame, fieldOffset + fieldSeq, imageP);
    (* The Assign is to prevent a value reference to imageP^.text,
       which could result in a memory protection error: *)
    M2Strings.Assign( imageP^.text, fieldContents);
    DBFields.Replace( fileHead.FIL.subFile^, fieldHead.FLD.fieldPos,
                      fieldContents);
  END; (* for fieldSeq *)
END UpdateRecFromFrame; (* procedure *)


PROCEDURE CompareListToFrameFields
          (     inList       : GenLists.GenList;   (* in - list of strings *)
                inFrame      : ScrnTypes.DisplayFrame;     (* in *)
                fieldOffset  : CARDINAL (*in: # fields in frame before data *)
          )                  : BOOLEAN;          (* out - all fields match? *)
  (* see if all the fields in the list match the fields in the frame. *)
  VAR
    fieldSeq  : FieldSeqNum;
    string    : AnyFieldType;
    imageP    : ScrnTypes.ImageElmtPtr;
BEGIN (* procedure CompareListToFrameFields *)
  FOR fieldSeq := 1 TO GenLists.ListLength( inList) DO
    ListUtils.GetStr( inList, fieldSeq, string);
    ScrnUtl1.GetFieldImagePtr( inFrame, fieldOffset + fieldSeq, imageP);
    (**** PosUtils now has 2 VAR params, else the following could crash: *)
    IF NOT PosUtils.Equal( string, imageP^.text) THEN
      RETURN FALSE;
    END; (* if NOT *)
  END; (* for fieldSeq *)
  RETURN TRUE;
END CompareListToFrameFields; (* procedure *)


(* The context record is used so that the ZoomKeyHandler can tell, when *)
(* it is called (from UserOps from ... from ControlFrame), where it is, so *)
(* that it can perform a zoom if needed.  This must be able to be done *)
(* recursively. For this to happen, ZoomToRecord, on entry, saves the *)
(* existing context in a local variable, and sets the new context for  *)
(* the key handler. *)
(****** NOTE **** THIS WORKS FOR RECURSION, BUT NOT FOR CONCURRENCY! ******)
TYPE ZoomContext =
  RECORD
    zoomFileSeq     : FileSeqNum;
    zoomFrameName   : ScrnTypes.AFrameName;
    fieldOffset     : CARDINAL;
    zoomLevel       : CARDINAL; (* integrity check. *)
  END; (* record  *)
VAR
  contextNow     : ZoomContext;
  prevKeyHandler : UserOps.AKeyHandler;
  zoomDict       : DataDictionary;
  zoomFrame      : ScrnTypes.DisplayFrame;       (* integrity check *)


PROCEDURE ZoomKeyHandler
          (     fromFrame    : ScrnTypes.DisplayFrame;
            VAR LastKey      : CARDINAL;
            VAR NextFrame    : ScrnTypes.AFrameName
          );
  (* called with an interesting (e.g. Function) key, from UserOps.  *)
  (* The key will only be processed here if the fromFrame is zoomFrameName, *)
  (* & the CurrentField is greater than fieldOffset. If there is a zoom, *)
  (* we determine which database field is affected by using fieldsPerRec *)
  (* in case there are more than 1 record per frame. *)
  (* Return is treated as a Tab key because a zoomable key field is held *)
  (* as a Goto Field, but we don't want to Submit the frame when Return hit *)
BEGIN (* procedure ZoomKeyHandler *)
  WITH contextNow DO
    IF zoomLevel = 0 THEN
      HALT;                  (* programming logic error.   *)
    END; (* if zoomLevel *)
    IF PosUtils.Equal(fromFrame^.ThisFrame, zoomFrameName) AND
       (fromFrame^.CurrentField > fieldOffset)
    THEN
      (* if the current field is zoomable, then zoom. *)
      NextFrame := ScrnTypes.ContinueInput;
      IF LastKey = Key.Return THEN
        LastKey := Key.Tab;   (* to move out of a zoomable, not editable  *)
        RETURN
      ELSIF LastKey = ZoomKeystroke THEN
        LastKey := 0;
        ZoomOnFrameField( fromFrame, zoomDict, zoomFileSeq,
                          fromFrame^.CurrentField - fieldOffset);
        RETURN
      ELSIF LastKey = ChoicesKeystroke THEN
        LastKey   := 0;
        ChoicesForFrameField( fromFrame, zoomDict, zoomFileSeq,
                              fromFrame^.CurrentField - fieldOffset);
        RETURN
      END; (* if LastKey *)
    END; (* if fromFrame *)
    prevKeyHandler( fromFrame, LastKey, NextFrame);
  END; (* with contextNow *)
END ZoomKeyHandler; (* procedure *)


PROCEDURE ValidateRecInFrame
          (     dict         : DataDictionary;   (* in *)
            VAR fileHead     : FileHeader;       (* in *)
                valFrame     : ScrnTypes.DisplayFrame;     (* in *)
                fieldOffset  : CARDINAL;(*in: # fields in frame before data *)
            VAR badFieldSeq  : FieldSeqNum       (* out - bad field num *)
          )                  : BOOLEAN;          (* out - zoom found? *)
  (* Check that all zoomable fields in record zoom to real data. *)
    VAR
      fieldSeq  : FieldSeqNum;
      toFileSeq : FileSeqNum;
      zoomValue : ZoomKey;
      ok        : BOOLEAN;
      dumRecNum : LONGINT;
BEGIN (* procedure ValidateRecInFrame *)
  FOR fieldSeq := 1 TO NumberOfFields( fileHead) DO
    valFrame^.CurrentField := fieldOffset + fieldSeq;
    IF MakeZoomKeyFromFrame( valFrame, dict, fileHead.FIL.mySeqNum,
                             fieldSeq, FALSE, toFileSeq, zoomValue)
    THEN
      ok := FindRecordWithKey( dict, toFileSeq, zoomValue, dumRecNum);
      DisposeRecKeySet( zoomValue);
      IF NOT ok THEN
        badFieldSeq := fieldSeq;
        RETURN FALSE;
      END; (* if NOT *)
    END; (* if MakeZoomKeyFromFrame *)
  END; (* for fieldSeq *)
  RETURN TRUE;
END ValidateRecInFrame; (* procedure *)


PROCEDURE OverlayFrameForFile
        (     nameBase     : ARRAY OF CHAR;    (* in *)
              fileHead     : FileHeader;       (* in - for which database? *)
              sourceFile   : ScrnTypes.DisplayFile;   (* in - frames here *)
          VAR madeFrame    : ScrnTypes.DisplayFrame;  (* out - just created. *)
          VAR fieldCount   : CARDINAL;         (* out - # fields in frame *)
          VAR saveScreen   : Frames3.KeepScreenType (* out-image on entry *)
        );
  (* Read the requested display frame from the display file, into madeFrame, *)
  (* a temporary display frame variable which will be created. *)
  (* Frame name is "nameBase"+filename, if found, else "nameBase"+"Default" *)
  (* Saves screen image on entry. When the calling proc is done, it must *)
  (* CloseFrameAndRestoreScreen. *)
  (* Note: formerly, we pushed an existing frame, but that can be slower. *)
  VAR
    frameName : ScrnTypes.AFrameName;  (* constructed name *)
BEGIN (* procedure OverlayFrameForFile *)
  Frames3.InitFrameAndSaveScreen( madeFrame, saveScreen);
  M2Strings.Concat( nameBase, fileHead.FIL.fileName, frameName);
  IF NOT ControlUtils.FrameExists( sourceFile, frameName) THEN
    M2Strings.Concat( nameBase, FrameNameDefault, frameName);
  END; (* if NOT *)
      (* will fail if neither frame exists: *)
  DspFiles.ReadDisplayFrame( sourceFile, madeFrame, frameName);
  fieldCount := ScrnUtl1.FieldListTotal(madeFrame);
  ScrnUtl1.SetNormalColors( madeFrame);
END OverlayFrameForFile; (* procedure *)


PROCEDURE AdjustBordersForLevel
        (     adjFrame   : ScrnTypes.DisplayFrame;
              level      : CARDINAL
        );
  (* Adjust the borders so that zoomed/choiced at multiple levels,  *)
  (* are nested visually on the screen. Does not change bottom border. *)
BEGIN (* procedure AdjustBordersForLevel *)
  WITH adjFrame^ DO
    INC( startcol, level);
    INC( endcol, level);
    endcol := Numbers.Min( endcol, VWindows.EndCol());
    INC( startrow, level*2);
  END; (* with adjFrame^ *)
END AdjustBordersForLevel; (* procedure *)


PROCEDURE DummySelectProc() : BOOLEAN;
  (* can be used to further select database records for screen list *)
BEGIN (* procedure DummySelectProc *)
  RETURN TRUE;
END DummySelectProc; (* procedure *)


PROCEDURE ZoomToRecord
          (     dict         : DataDictionary;   (* in *)
                fileSeq      : FileSeqNum;  (* in - look in this datafile *)
                keyValue     : ZoomKey;          (* in - look for this key *)
                dispFile     : ScrnTypes.DisplayFile; (* in - frames here *)
                fromFileSeq  : FileSeqNum;       (* in *)
                fromFieldSeq : FieldSeqNum       (* in *)
          )                  : BOOLEAN;          (* out - zoom found? *)
  (* If the specified file is keyed, find the record matching ZoomKeyValue, *)
  (* and display it in the specified display frame. *)
  (* The name of the display frame that it will display in *)
  (* is "ZoomFileXXXXXXXX", where XXXXXXXX is the name of the file being *)
  (* zoomed to, upper case. If this frame is not found, it will display *)
  (* in frame "ZoomFileDefault", if found. May call itself recursively to *)
  (* zoom on fields in the zoomed-to record. *)

  VAR
    fileHead: FileHeader;    (* used for fileName, subFile *)
    recNum  : LONGINT;       (* dbase file record number *)
    fieldNum0 : CARDINAL;    (* last non-data field number in frame. *)
    fieldsInRecord : GenLists.GenList; (* all data in record zoomed to*)
    newRecord : BOOLEAN;     (* TRUE if GetListOfZoomedFields makes record *)
    nextFrame : ScrnTypes.AFrameName;
    nestedFrame : ScrnTypes.DisplayFrame;


  PROCEDURE NextFrameEquals( name : ARRAY OF CHAR) : BOOLEAN;
  BEGIN (* procedure NextFrameEquals *)
    RETURN  PosUtils.Equal( nextFrame, name);
  END NextFrameEquals; (* procedure *)


  PROCEDURE GetChoiceForTemplate() : BOOLEAN;
    (* Display all records in the zoomed-to file and get the user to pick *)
    (* one to use as a model.  Returns FALSE if no record chosen. *)
    VAR
      fileHead : FileHeader;           (* header for zoomed-to file *)
      keySeq   : KeyNumRange;
      keyPos   : DbaseChoices.KeyPosType;
      pos      : CARDINAL;
      string   : AnyFieldType;
      landingZone   : CARDINAL;          (* where to put pointer bar *)
      nestedTemplateChoiceFrame : ScrnTypes.DisplayFrame;
      screenBeforeTemplate      : Frames3.KeepScreenType;
  BEGIN (* procedure GetChoiceForTemplate *)
    IF GetZoomFieldInfo( dict, fromFileSeq, fromFieldSeq, fileHead,
                         keySeq, keyPos, pos )
    THEN
      landingZone := 0;
      (* Next call must be matched with CloseFrameAndRestoreScreen: *)
      OverlayFrameForFile( TemplateFileBase, fileHead, dispFile,
                 nestedTemplateChoiceFrame, fieldNum0, screenBeforeTemplate);
      AdjustBordersForLevel( nestedTemplateChoiceFrame, contextNow.zoomLevel+1);
      (* show the key options on the bottom line - no delete. *)
      AddFrameToScreen( dispFile, TemplateBottomName);
      (* Go choose one of the records in the zoomed-to file as a template. *)
      recNum  :=
        DbaseChoices.ChoiceFromDBFile( dict, fileHead, sortAscending,
                     nestedTemplateChoiceFrame, keyValue, keySeq, keyPos,
                     DummySelectProc, DbaseChoices.emptyKeyNumSet,
                     DbaseChoices.ChoiceKeyHandler,
                     DbaseChoices.ChoiceActionNoDelete,
                     landingZone );
      Frames3.CloseFrameAndRestoreScreen( nestedTemplateChoiceFrame,
                                          screenBeforeTemplate);
      IF recNum=0L THEN
        (* There was no template record chosen - go to zoomed-from frame *)
        RETURN( FALSE );
      END; (* if recNum=0L *)
      (* read in the template record, save the data, and clobber the key *)
      (* field(s) with the key value(s) in the zoomed-from frame. *)
      ModBase3.ReadDBRec( fileHead.FIL.subFile^, recNum);
      GenLists.NewList( fieldsInRecord);
      DBFDataToList( fileHead, fieldsInRecord );
      WITH fileHead DO
        FOR keySeq := 1 TO FIL.nKeys DO
          GetFromRecKeySet( keyValue, keySeq, string);
          GenLists.ListReplace( string, GenLists.StrCode, fieldsInRecord,
                                FIL.keys[keySeq]);
        END; (* for keySeq *)
      END; (* with fileHead *)
      (* now, allow editing of the new composite record. *)
      RETURN( TRUE );
    ELSE
      RETURN( FALSE );
    END; (* if getzoomfieldinfo *)
  END GetChoiceForTemplate; (* procedure *)


  PROCEDURE GetListOfZoomedFields() : BOOLEAN;
    VAR
      dictAuthLevel : AuthorizeLevel;
  BEGIN (* procedure GetListOfZoomedFields *)
    newRecord := FALSE;
    IF FindRecordWithKey( dict, fileSeq, keyValue, recNum) THEN
      ModBase3.ReadDBRec( fileHead.FIL.subFile^, recNum);
      GenLists.NewList( fieldsInRecord);
      DBFDataToList( fileHead, fieldsInRecord);
    ELSE
      recNum := 0L;
      GetAuthorizationLevel( dict, dictAuthLevel);
      IF dictAuthLevel < fileHead.FIL.fileAuthLevel THEN
        MessageBox3( "The record that you are trying to zoom to does not ",
          "exist, and you are not running with a high enough authorization ",
          "level to create it");
        RETURN FALSE;
      END; (* if dictAuthLevel *)

      (* Put up the menu box for action to take if record does not exist *)
      Frames3.SimpleMenu( dispFile, TemplateChoiceName, nextFrame);

      IF NextFrameEquals( NewZoomBlank ) THEN
        CreateFieldListWithKey( fileHead, keyValue, fieldsInRecord);
        newRecord := TRUE;
      ELSIF NextFrameEquals( NewZoomTemplate ) AND GetChoiceForTemplate()
      THEN
        newRecord := TRUE;
      ELSE
        RETURN( FALSE );               (* any other nextFrame value *)
      END; (* if NextFrameEquals *)
    END; (* if FindRecordWithKey *)
    RETURN TRUE;
  END GetListOfZoomedFields; (* procedure *)


  PROCEDURE ZoomFieldsChanged() : BOOLEAN;
  BEGIN (* procedure ZoomFieldsChanged *)
    RETURN
         NOT CompareListToFrameFields( fieldsInRecord, nestedFrame, fieldNum0);
  END ZoomFieldsChanged; (* procedure *)


  PROCEDURE SaveIfChanges() : BOOLEAN;
    (* If the record was changed by the user, save it back to the file. *)
    (* Returns FALSE if there was a saving error. *)
    VAR
      newRec : BOOLEAN;
  BEGIN (* procedure SaveIfChanges *)
    IF ZoomFieldsChanged() OR newRecord THEN
      (* create or re-read record if necessary. *)
      newRec := (recNum = 0L) OR newRecord;
      WITH fileHead DO
        IF newRec THEN
          ModBase3.AppendBlank( FIL.subFile^);
        ELSIF FIL.subFile^.currentrecnum # recNum THEN
          ModBase3.ReadDBRec( FIL.subFile^, recNum);
        END; (* if newRec *)
        UpdateRecFromFrame( fileHead, nestedFrame, fieldNum0);
        ModBase3.WriteDBRec(FIL.subFile^);
        IF newRec THEN
          DBIndxes.AddRecord( FIL.subFile^, FIL.index);
        END; (* if newRec *)
      END; (* with fileHead *)
    END; (* if ZoomFieldsChanged *)
    RETURN TRUE;
  END SaveIfChanges; (* procedure *)


(* These 2 vars are used to pass field-specific warning to user: *)
  VAR
    firstFieldNum : CARDINAL;
    warningMessage: ARRAY [0..80] OF CHAR;
    badSeq        : FieldSeqNum;
    ok            : BOOLEAN;
    saveContext   : ZoomContext;
    screenBeforeZoom    : Frames3.KeepScreenType;

BEGIN (* procedure ZoomToRecord *)
  GetFileHeadBySeq( dict, fileSeq, fileHead);
  IF NOT GetListOfZoomedFields() THEN
    RETURN FALSE;
  END; (* if NOT *)
  (* Next call must be matched with CloseFrameAndRestoreScreen: *)
  OverlayFrameForFile( ZoomFrameNameBase, fileHead, dispFile,
                           nestedFrame, fieldNum0, screenBeforeZoom);
  AddFrameToScreen( dispFile, ZoomBottom);
  saveContext   := contextNow;

  WITH contextNow DO
    IF zoomLevel = 0 THEN
      prevKeyHandler:= UserOps.TheKeyHandler;
      UserOps.TheKeyHandler := ZoomKeyHandler;
      zoomDict      := dict;
      zoomFrame     := nestedFrame;
    ELSIF (UserOps.TheKeyHandler # ZoomKeyHandler) OR
          (zoomDict # dict)  (**** OR (zoomFrame # nestedFrame) *)
          (*** Note that this check is no longer possible now that we use *)
          (*** a local frame for zooming. Could check that file is same, but *)
          (*** this has never been a problem. *)
    THEN
      HALT;                (* logic error, re-entrancy not allowed. *)
    END; (* if zoomLevel *)
    zoomFileSeq   := fileHead.FIL.mySeqNum;
    zoomFrameName := nestedFrame^.ThisFrame;
    fieldOffset   := fieldNum0;
    INC(zoomLevel);
    AdjustBordersForLevel( nestedFrame, zoomLevel);
  END; (* with contextNow *)

  (* uses startcol *)
  ok := AddDataListToFrame( dict, fileHead, nestedFrame, fieldsInRecord,
                            FALSE, newRecord );
  IF ok THEN
    firstFieldNum := 0;
    warningMessage := "";
    LOOP
      InputManager.ControlFrame( nestedFrame, firstFieldNum, warningMessage,
                                 TRUE, nextFrame);
      IF NextFrameEquals( ScrnTypes.SubmitInput) THEN
        IF ValidateRecInFrame( dict, fileHead, nestedFrame, fieldNum0, badSeq)
        THEN
          ok := SaveIfChanges();
          EXIT;
        ELSE
          firstFieldNum := fieldNum0 + badSeq;
          M2Strings.Concat( "This value is not defined. Press <Enter>, ",
                  "then edit the field or Zoom on it.", warningMessage);
        END; (* if ValidateRecInFrame *)
      ELSE
        IF NextFrameEquals( ScrnTypes.CancelInput) THEN
          IF NOT ZoomFieldsChanged() OR
            AskYesNo("Are you sure that you want to leave this record ",
             "without saving the changes that you made to it?")
          THEN
            EXIT;
          END; (* if NOT *)
        ELSIF NOT NextFrameEquals( ScrnTypes.ContinueInput) THEN
          HALT;
        END; (* if NextFrameEquals *)
        firstFieldNum := 0;
        warningMessage := "";
      END; (* if NextFrameEquals *)
    END; (* loop  *)
  END; (* if ok *)

  IF saveContext.zoomLevel + 1 # contextNow.zoomLevel THEN
    HALT;         (* logic error during nested zoom. *)
  END; (* if saveContext.zoomLevel *)
  contextNow := saveContext;
  IF contextNow.zoomLevel = 0 THEN
    UserOps.TheKeyHandler := prevKeyHandler;
    zoomFrame:= NIL;
  END; (* if contextNow.zoomLevel *)

  Frames3.CloseFrameAndRestoreScreen( nestedFrame, screenBeforeZoom);
  GenLists.DisposeList( fieldsInRecord );
  RETURN ok;
END ZoomToRecord; (* procedure *)


PROCEDURE ZoomOnFrameField
          (     fromFrame    : ScrnTypes.DisplayFrame; (* in - data is here. *)
                dict         : DataDictionary;   (* in - files defined here *)
                fromFileSeq  : FileSeqNum;       (* in - zoom-from file *)
                fromFieldSeq : FieldSeqNum       (* in - zoom-from field *)
          );
  (* Zoom on the current field in the specified fromFrame. Assumptions are *)
  (* the same as in MakeZoomKeyFromFrame. Also, the fromFrame must *)
  (* come from the same display file that holds the zoom frame. A key is *)
  (* constructed from the fields in the fromFrame, and it is zoomed to. *)
  VAR
    zoomValue : ZoomKey;
    toFileSeq : FileSeqNum;
    ok        : BOOLEAN;
BEGIN (* procedure ZoomOnFrameField *)
  IF MakeZoomKeyFromFrame( fromFrame, dict, fromFileSeq, fromFieldSeq,
                           FALSE, toFileSeq, zoomValue)
  THEN
    ok := ZoomToRecord( dict, toFileSeq, zoomValue, fromFrame^.FromFile,
                        fromFileSeq, fromFieldSeq );
    DisposeRecKeySet( zoomValue);
  END; (* if MakeZoomKeyFromFrame *)
END ZoomOnFrameField; (* procedure *)


PROCEDURE FindRecordWithKey
          (     dict         : DataDictionary;   (* in *)
                fileSeq      : FileSeqNum;       (* in - file to look in *)
                key          : ZoomKey;          (* in - key to find *)
            VAR recNum       : LONGINT           (* out - # of rec w/ key. *)
          )                  : BOOLEAN;          (* out - whether found. *)
  (* Locate the record in the specified file which has the specified key. *)
  (* Does not necessarily read that record, although it may. *)
  (**** NOTE - because Modbase's indexing is done differently for alpha *)
  (*** and numeric fields, this procedure must process them differently. *)
  VAR
    fileHead  : FileHeader;
    fieldHead : FieldHeader;
    keySeq    : KeyNumRange;
    keyPos    : DbaseChoices.KeyPosType;
    found     : BOOLEAN;
    string1, string2 : AnyFieldType;

  PROCEDURE SecondaryKeysMatch() : BOOLEAN;
    (* see if the secondary keys of the current record match the goal. *)
    VAR
      keySeq : KeyNumRange;
      str1, str2 : AnyFieldType;
  BEGIN (* procedure SecondaryKeysMatch *)
    WITH fileHead DO
      IF ModBase3.Deleted(FIL.subFile^) THEN
        RETURN FALSE;
      END; (* if ModBase3.Deleted *)
      FOR keySeq := 2 TO FIL.nKeys DO
        GetRequiredField( FIL.subFile, keyPos[keySeq], str1);
        GetFromRecKeySet( key, keySeq, str2);
        IF NOT EqualCAP( str1, str2) THEN
          RETURN FALSE;        (* secondary field mismatch. *)
        END; (* if NOT *)
      END; (* for keySeq *)
    END; (* with fileHead *)
    RETURN TRUE;
  END SecondaryKeysMatch; (* procedure *)

BEGIN (* procedure FindRecordWithKey *)
  GetFileHeadBySeq( dict, fileSeq, fileHead);
  WITH fileHead DO
    IF FIL.subFile^.numofrecords = 0L THEN
      (**** Only needed because DBIndex bug *)
      RETURN FALSE;
    END; (* if subFile^.numofrecords *)
    (* look up the positions in dbase record of each key field  *)
    FOR keySeq := FIL.nKeys TO 1 BY -1 DO
      GetFieldHeadBySeq( fileHead, FIL.keys[keySeq], fieldHead);
      keyPos[keySeq] := fieldHead.FLD.fieldPos;
    END; (* for keySeq *)
    (* fieldHead now contains info about the primary key field, which the *)
    (* file is indexed on. Get the primary key value needed. *)
    GetFromRecKeySet( key, 1, string1);
    IF fieldHead.FLD.fieldType = "N" THEN
      DBIndxes.FindPositionN( FIL.index, string1, found);
    ELSE
      DBIndxes.FindPositionCh( FIL.index, string1, found);
    END; (* if fieldHead.fieldType *)
    IF NOT found THEN
      RETURN FALSE;
    END; (* if NOT *)
    recNum := DBIndxes.CurrentRec(FIL.index);
    (* Since file is only indexed on the top-level key, need to check *)
    (* secondary keys, until a record is found that matches or until *)
    (* the primary key no longer matches. *)
    ModBase3.ReadDBRec( FIL.subFile^, recNum);
    WHILE NOT SecondaryKeysMatch() DO
      IF NOT DBIndxes.NextRecord( FIL.index, recNum) THEN
        RETURN FALSE;        (* no more records indexed. *)
      END; (* if NOT *)
      ModBase3.ReadDBRec( FIL.subFile^, recNum);
      GetRequiredField( FIL.subFile, keyPos[1], string2);
      IF NOT EqualCAP( string1, string2) THEN
        RETURN FALSE;        (* primary field mismatch. *)
      END; (* if NOT *)
    END; (* while NOT *)
  END; (* with fileHead *)
  RETURN TRUE;
END FindRecordWithKey; (* procedure *)


PROCEDURE ReadRecordWithKey
          (     dict         : DataDictionary;   (* in *)
                fileSeq      : FileSeqNum;       (* in - file to look in *)
                key          : ZoomKey           (* in - key to find *)
          )                  : BOOLEAN;          (* out - whether read. *)
  (* Read the record in the specified file which has the specified key. *)
  VAR
    recno : LONGINT;
    db    : PDBF;
    dbx   : PDBX;
BEGIN (* procedure ReadRecordWithKey *)
  IF FindRecordWithKey( dict, fileSeq, key, recno) THEN
    GetDBFP( dict, fileSeq, db, dbx);
    ModBase3.ReadDBRec( db^, recno);
    RETURN TRUE;
  END; (* if FindRecordWithKey *)
  RETURN FALSE;
END ReadRecordWithKey; (* procedure *)



PROCEDURE GetZoomFieldInfo
          (    dict          : DataDictionary;   (* in - DataDictionary *)
               fromFileSeq   : FileSeqNum;       (* in - zoom-from file *)
               fromFieldSeq  : FieldSeqNum;      (* in - key field *)
           VAR fileHead      : FileHeader;       (* out - zoomed-to file *)
           VAR keySeq        : KeyNumRange;      (* out *)
           VAR keyPos        : DbaseChoices.KeyPosType;(* out - for zoomed-to file *)
           VAR pos           : CARDINAL          (* out *)
          )                  : BOOLEAN;
  (* loads record key information using zoomed-from field *)
  (* Returns FALSE if choices not allowed (unauthorized or not zoomable.) *)
  (* Authorization will be denied if the user does not now have *)
  (* the authorization to edit the zoom-from file. *)
  VAR
    fieldHead: FieldHeader;   (* field header for zoom-from field *)
    dictAuthLevel : AuthorizeLevel;    (* for protection of fields *)
    keyIndex : [0..MaxKeyNum];
BEGIN (* procedure GetZoomFieldInfo *)
  GetAuthorizationLevel( dict, dictAuthLevel );
  GetFileHeadBySeq( dict, fromFileSeq, fileHead);
  GetFieldHeadBySeq( fileHead, fromFieldSeq, fieldHead);
  WITH fieldHead DO
    IF     (dictAuthLevel < FLD.authorizeLevel)
        OR ((dictAuthLevel= FLD.authorizeLevel) AND NOT fileHead.FIL.treatAsNew)
        OR (FLD.zoomFileSeq = 0)
    THEN
      RETURN FALSE;          (* choices only defined from a zoom field. *)
    END; (* if zoomFileSeq *)
    GetFileHeadBySeq( dict, FLD.zoomFileSeq, fileHead);
    (* save the positions of the zoomed-to key fields *)
    FOR keyIndex := fileHead.FIL.nKeys TO 1 BY -1 DO
      GetFieldPosBySeq( fileHead, fileHead.FIL.keys[keyIndex],
                        keyPos[keyIndex] );
    END; (* for keyIndex *)
    keyIndex := 0;
    REPEAT
      IF keyIndex = FLD.nFieldsToZoom THEN
        HALT;                (* inconsistent dictionary. *)
      END; (* if keyIndex *)
      INC(keyIndex);
    UNTIL FLD.fieldsToZoom[keyIndex] = FLD.mySeqNum;
    GetFieldPosBySeq( fileHead, fileHead.FIL.keys[keyIndex], pos);
    keySeq := keyIndex;
  END; (* with fieldHead *)
  RETURN TRUE;
END GetZoomFieldInfo; (* procedure *)

PROCEDURE ChoicesForFrameField
          (     fromFrame    : ScrnTypes.DisplayFrame;(* in^out-data to here *)
                dict         : DataDictionary;   (* in - files defined here *)
                fromFileSeq  : FileSeqNum;       (* in - zoom-from file *)
                fromFieldSeq : FieldSeqNum       (* in - zoom-from field *)
          );
  (* Allow the user to select a record from the file which the current *)
  (* field zooms to, then fill in the current field from that record. *)
  (* If the specified file is keyed, display its records in an *)
  (* overlaid display frame. *)
  (* The name of the display frame that it will display in *)
  (* is "ChoiceFileXXXXXXXX", where XXXXXXXX is the name of the file being *)
  (* zoomed to, upper case. If this frame is not found, it will display *)
  (* in frame "ChoiceFileDefault", if found.  *)
  (* Note: the choices screen also permits the user to delete a record *)
  (* from the zoomed-to file, if her authorization is high enough. *)
  VAR
    fileHead   : FileHeader;    (* first for zoom-from file, then zoom-to *)
    keySeq     : KeyNumRange;
    pos        : CARDINAL;      (* position (in zoomed dbf) of choice field. *)
    keyPos     : DbaseChoices.KeyPosType; (* for zoomed-to file *)
    fieldNum0  : CARDINAL;
    recNum     : LONGINT;
    string     : AnyFieldType;
    toFileSeq  : FileSeqNum;            (* same as zoomFileSeq, one hopes *)
    zoomValue  : ZoomKey;               (* holds key sequences and values *)
    dictAuthLevel : AuthorizeLevel;    (* for protection of fields *)
    landingZone   : CARDINAL;          (* where to put pointer bar *)
    nestedFrame   : ScrnTypes.DisplayFrame;
    screenBeforeChoice    : Frames3.KeepScreenType;
    actionProc : DbaseChoices.KeyActionProcType;

BEGIN (* procedure ChoicesForFrameField *)
  GetAuthorizationLevel( dict, dictAuthLevel );
  (* Initialize, then extract the zoom keys from the zoom-from file. *)
  IF NOT (GetZoomFieldInfo( dict, fromFileSeq, fromFieldSeq, fileHead,
                            keySeq, keyPos, pos) AND
          MakeZoomKeyFromFrame( fromFrame, dict, fromFileSeq, fromFieldSeq,
                                TRUE, toFileSeq, zoomValue ))
  THEN
    RETURN;
  END; (* if NOT *)
  landingZone := 0;
  (* Next call must be matched with CloseFrameAndRestoreScreen: *)
  OverlayFrameForFile( ChoiceFrameNameBase, fileHead, fromFrame^.FromFile,
                       nestedFrame, fieldNum0, screenBeforeChoice);
  (* Display the prompt that goes along with this screen *)
  AddFrameToScreen( fromFrame^.FromFile, ChoicesBottom );
  AdjustBordersForLevel( nestedFrame, contextNow.zoomLevel+1);
  WITH fileHead DO
    IF dictAuthLevel <= FIL.fileAuthLevel THEN
      (* user is not authorized to delete record from zoom-to file *)
      actionProc := DbaseChoices.ChoiceActionNoDelete;
    ELSE
      actionProc := DbaseChoices.ChoiceActionDelete;
    END; (* if dictAuthLevel *)

    recNum  :=
      DbaseChoices.ChoiceFromDBFile( dict, fileHead, sortAscending,
            nestedFrame, zoomValue, keySeq, keyPos, DummySelectProc,
            DbaseChoices.delOnlyKeyNumSet, DbaseChoices.ChoiceKeyHandler,
            actionProc, landingZone );

    DisposeRecKeySet( zoomValue);
    Frames3.CloseFrameAndRestoreScreen( nestedFrame, screenBeforeChoice);
    IF recNum=0L THEN
      RETURN;
    END; (* if recNum=0L *)
    ModBase3.ReadDBRec( FIL.subFile^, recNum);
    GetRequiredField( FIL.subFile, pos, string);
  END; (* with fileHead *)
  ChangeFieldNum( fromFrame, fromFrame^.CurrentField, string, TRUE);
END ChoicesForFrameField; (* procedure *)

BEGIN  (* module DbaseZoom *)
  ZoomKeystroke    := Key.F3;
  ChoicesKeystroke := Key.F2;
  contextNow.zoomLevel := 0;
  zoomFrame:= NIL;
END DbaseZoom. (* implementation module *)
(* CRC = 40975; 99 08 06 20 25 04 *)