IMPLEMENTATION MODULE DbaseTable;
(*
Copyright (c) Delta Software, 1988-2008. All rights reserved.
System:     General-purpose.
Last Edit:  June 12, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Builds on DbaseDictionary and PMI's screen frames to define a
  data table on screen, with zoom links to other files.

Revision History:
  June 7, 1988 - extracted from DbaseDict.
  June 16, 1988 - add ResetTable. *** not an efficient ResetTable, AddRow..
  June 18, 1988 - DisposeTable no longer does CloseDisplayFrame.
    Remove TableRowHasData. Use AddFieldToFrame in AddRowToTable.
    Center data field under table header.
  June 19, 1988 - SetNormalColors before writing table headers.
  June 21, 1988 - In TableKeyHandler, treat Return as Tab.
    use GetImagePtrForField in place of GetFieldText.
  June 22, 1988 - check frame name in table key handler.
  June 24, 1988 - change ControlTable to validate for valid zooms.
    ZoomOnTableField. CheckTableDefined.
  June 25, 1988 - include check required fields in ControlTable.
    tableSubmitted was set wrong when failed F10 followed by Esc.
  June 26, 1988 - remove FollowLinksToField. Add TableLink, MakeTableLink,
    DisposeTableLink, GetLinkedData.
  June 29, 1988 - permit multi-level links. *** Must still specify exact path
    Choices, finally. Permit attempt to refer to undefined link.
  July 1, 1988 - permit Make/GetLink to handle 1-level (no zoom) definitions.
  July 6, 1988 - DisposeZoomKey in GetLinkedData, stop memory leak.
  July 7, 1988 - DumpRowToFile.
  July 1, 1989 - Rep 1.5e changes: Compass is now from VWindows.
    In SetupTableFromDict, need to test new EntryBox[0] instead of box.
  October 27, 1989 - mbc.  Move ChanDataChanged from PassDigs; make it
    work on frame instead of comparing lists.
  October 31, 1989 - mbc.  Added parameter when calling
    DbaseZoom.AddFieldToFrame.
  November 6, 1989 - mbc.  Renamed ChanDataChanged to RowDataChanged.
  November 21, 1989 - mbc.  lastRowHeadAdded in table RECORD to allow
    ControlTable to land on a newly added row for an "edit" operation
    performed after an "add".  MarkRowInFrame added to compute it.
  December 7, 1989 - mbc.  Enhance UpdateFromTableRow to only update the
    data list if there were changes in the table.  Add parameter to
    ControlTable to pass back FrameChanged.  Add ResetFrameChanged to
    allow higher-level procs to reset this variable.
  January 8, 1990 - mbc.  Privacy Level implemented in Write
  January 10, 1990 - mbc.  Add ChangeTableColumn to put one value in an
    entire frame column from the table.  DelRowInFrame and AdjFrameFields
    to handle deletes.
  January 12, 1990 - mbc.  New proc AddRowToFrame to directly insert a row
    into the display frame.
  January 20, 1990 - mbc.  ChangeTableColumn crashing when table empty.
  January 24, 1990 - mbc.  Modified AddRowToFrame, removed FrameFieldReplace
    to Frames2, reduced parameters to AddRowToFrame, ChangeTableColumn,
    and DelRowInFrame.
  January 25, 1990 - mbc.  AddRowToTable wasn't incrementing VirtualHeight.

  February 12, 1990 - mbc.  DisposeZoomKey calls added after calls to
    MakeZoomKeyFromFrame.
  February 17, 1990 - modify 2/12 changes after adding acceptBlanks param
    to MakeZoomKeyFromFrame; i.e. remove new DisposeZoomKey calls.
  March 6, 1990 - mbc.  Add param for "newRecord" to AddFieldToFrame calls.
  March 7, 1990 - mbc.  Change AddRowToTable to handle fileHead.treatAsNew.
  March 18, 1990 - in ControlTable, default firstField should be 0, not 1.
  May 31, 1990 - mbc.  Check startRow parameter to DelRowInFrame.
  September 9-11, 1990 - add GetAndValidateLinkedData. Add fieldHead param
    to GetLinkedData. Add forcedTypeParam to MakeTableLink.
  September 18, 1990 - correct punctuation in error msg.
  March 18, 1991 - Add TLR and THD qualifiers to clarify code. Improve
    error handling in GetAndValidateLinkedData and GetLinkedData.
    Have MakeTableLink NILify link if parameter is blank.
  March 29, 1991 - Replace NEW and DISPOSE by calls to VStorage!
  April 5, 1991 - mbc.  OutputZoomField has better error handling.
  April 7, 1991 - use new shortcuts FLD, FIL.
  May 6, 1992 - modify DumpRowToFile to include long description so easier
    to read.
  May 8, 1992 - when TableError, dispose memory, and return, not PMD.
  November 20, 1992 - permit smart table scrolling when many rows, by
    setting headline := virtRow0.
  December 1, 1992 - in proc UpdateFromTableRow, don't use imageP^.text
    as a VAL param: could cause memory protection error.
  December 9, 1992 - fix bug introduced 3/92: big mem leak by calling
    DosAlloc instead of DosDealloc. (Twice).
  December 27, 1992 - change ControlTable so that user can say whether
    she wants to abandon table when ESCAPE from editing it.
  May 8, 1996 - when editing, return (firstField) to our last position in
    the table (CurrentField).
  September 25, 1998 - new proc AdjustNumWidth locally changes real field
    specs (width and decimal), notably during table setup, and before call
    to AddFieldToFrame.  This is to squeeze a wider range of values out of
    a narrow column in a table.
  June 12, 2008 - crude hack in ControlTable: If option /NEWANALGROUP, don't
    edit if validation error; just return false.


  **** I don't think that table key handler is actually recursive yet.
*)

FROM SYSTEM  IMPORT SIZE, BYTE, ADR;
(* PMI: *)
FROM FramePainter IMPORT ShowDisplayFrame;
FROM GenLists   IMPORT GenList, ListLength, StrCode, ListReplace, ListDelete;
FROM InputManager IMPORT ControlFrame, RequiredFilled;
IMPORT Key;
FROM ListUtils  IMPORT GetStr;
FROM M2Strings  IMPORT Length, Concat, Assign;
FROM Numbers    IMPORT Max;
FROM NumTypes   IMPORT Real8;
FROM PosUtils   IMPORT Equal, Present;
FROM ScrnTypes  IMPORT DisplayFrame, AFrameName, InputFieldPtr,
  ContinueInput, ImageElement;
FROM ScrnUtl1   IMPORT
  FieldListTotal, GetFieldText, GetFieldPtr, SetNormalColors, GetCardField,
  GetFieldImageRec, PutFieldImageRec;
FROM ScrnUtl2   IMPORT WriteToFrame;
FROM StringIO   IMPORT WriteStr, WriteEol;
FROM UserOps    IMPORT TheKeyHandler, AKeyHandler, SubmitKey;
IMPORT StrEdit, LowLevel, VStorage, OsInterface;
IMPORT DiagLog;

(* JDM: *)
FROM DbaseDictionary IMPORT DataDictionary, FileHeader, FieldHeader,
  HeadLineDelim, LongNameType, DictDefined, NumberOfFields, FieldSeqNum,
  FileSeqNum, GetFileHeader, GetFileHeadBySeq, GetFieldHeadBySeq, ErrorWarn,
  FieldNameType, GetFieldHeader, AnyFieldType,
  FieldNameLength, LimitType;
FROM Frames2 IMPORT AdjFrameFields, DirectionType,
  InsertNewField;
FROM DbaseZoom  IMPORT ZoomKey, ValidateRecInFrame, ReadRecordWithKey,
  ZoomKeystroke, ChoicesKeystroke, ZoomOnFrameField, AddFieldToFrame,
  MakeZoomKeyFromFrame, MakeKeyForZoom, ChoicesForFrameField, DisposeZoomKey;
IMPORT DictData, Numbers2, StrEdit2;
IMPORT PassError;

CONST
  InitValTable= 42264;       (* arbitrary value, tests if table initialzd *)
  InitValLink = 42339;       (* arbitrary value, tests if link initialzd *)

TYPE
  DictionaryTable= POINTER TO TableHeader;
  TableHeader =
    RECORD
      THD :  (* shorthand qualifier to make WITHs more readable. *)
        RECORD
          init       : CARDINAL;         (* to check if table initialized. *)
          tabDict    : DataDictionary;   (* dictionary listing table file *)
          tabFileSeq : CARDINAL;         (* pos in dictionary of table file *)
          tabFrame   : DisplayFrame;     (* frame that table will show in. *)
          tabFrameName : AFrameName;     (* name of this frame *)
          nFields, nRecs : CARDINAL;   (* current # cols & rows of data. *)
          nFieldsBefore  : CARDINAL;   (* # frame fields before table's data *)
          nImagesBefore  : CARDINAL;   (* # frame images before table body. *)
          fieldToStartAt : CARDINAL;   (* field number of last row added *)
          virtRow0   : CARDINAL;         (* last virt row used by header.
                                            (now is blank row before data) *)
          (* for each field (data column), starting virtual column in window: *)
          virtCol    : POINTER TO ARRAY [1..999] OF CARDINAL;
        END; (* record  *)
    END; (* record  *)

CONST
  MaxLinkDepth = 5;
TYPE
  TableLink = POINTER TO TableLinkRecord;
  (* TableLink is NOT GENERALIZED TO MULTI-LEVEL *)
  TableLinkRecord =
    RECORD
      TLR : (* shorthand qualifier to make WITHs more readable. *)
        RECORD
          init   : CARDINAL;          (* to check if link initialized. *)
          nLinks : CARDINAL;
          links  : ARRAY [1..MaxLinkDepth] OF FieldSeqNum;
        END; (* record  *)
    END; (* record  *)

PROCEDURE TableError( text, file, field : ARRAY OF CHAR);
  (* Error handler processing table.  *)
  (* Convention: This should be called at the lowest level possible. *)
BEGIN (* procedure TableError *)
  ErrorWarn( "Can't process table", "", text, file, field);
END TableError; (* procedure *)


PROCEDURE AdjustNumWidth( VAR fieldHead : FieldHeader );
  (* To fit a wider range of real values into a narrow column in a table,
   don't display the full field width. Instead, display the width of the
   integer part, but permit the user to enter decimals.
   **** Note: for this to work, the actual database field (and the
   *** corresponding dictionary entry) must have N digits to the left of
   *** the decimal point, and N-1 digits to the right of the decimal point,
  *)
BEGIN (* procedure AdjustNumWidth *)
  WITH fieldHead DO
    IF FLD.fieldDec > 0 THEN
      DEC(FLD.width, FLD.fieldDec+1);
      FLD.fieldDec := -1; (* user-controlled decimal place*)
    END; (* if *)
  END; (* with *)
END AdjustNumWidth;


PROCEDURE SetupTableFromDict
          ( VAR table        : DictionaryTable;  (* out *)
                frame        : DisplayFrame;     (* in - frame to hold it *)
                dict         : DataDictionary;   (* in - file listed here *)
                filename     : ARRAY OF CHAR     (* in - no path, extension *)
          )                  : BOOLEAN;          (* out - success. *)
  (* Set up a data display table from a file which is listed in the *)
  (* dictionary. This call defines the table, its fields and headings, *)
  (* and the frame where it will be displayed. *)
  (* Currently, table contains all fields, in the order they appear in dict.*)
  (* Program should previously have confirmed that filename is in dict. *)
  VAR
    fileHead  : FileHeader;
    fieldHead : FieldHeader;
    fieldSeq : CARDINAL;
    nextVirtCol : CARDINAL;  (* starting virtual col # of next field. *)
    widest, headRow : CARDINAL;
    oneLine  : LongNameType; (* one line of header for one field. *)
    frameWidth : CARDINAL;

BEGIN (* procedure SetupTableFromDict *)
  IF NOT DictDefined( dict) THEN
    HALT;                    (* program logic error. *)
  END; (* if NOT *)
  IF NOT GetFileHeader( dict, filename, fileHead) THEN
    TableError( "File is not listed in dictionary", filename, "");
    RETURN FALSE;
  END; (* if NOT *)
  VStorage.DosAlloc( table, SIZE(table^));

  WITH table^ DO
    WITH fileHead DO
      THD.tabDict    := dict;
      THD.tabFileSeq := FIL.mySeqNum;
      THD.tabFrame   := frame;
      THD.tabFrameName := frame^.ThisFrame;
      THD.nFields    := NumberOfFields( fileHead);
      THD.nRecs      := 0;
      THD.nFieldsBefore  := FieldListTotal( frame);
      THD.fieldToStartAt := 0;
      (* Compute the virtual row # of blank row between header and data, *)
      (* and the # of first virtual col # to use. *)
      WITH frame^ DO
        IF EntryBox[0] = 0C THEN
          (* formerly:       IF box = "N" THEN*)
          THD.virtRow0    := 1;
          nextVirtCol := 1;
          frameWidth  := endcol - startcol + 1;
        ELSE
          THD.virtRow0    := 2;
          nextVirtCol := 2;
          frameWidth  := endcol - startcol - 1;
        END; (* if box *)
        THD.virtRow0 := Max( THD.virtRow0, headline+1) + FIL.nHeadRows;
        headline := THD.virtRow0;      (* new 11/92 *)
      END; (* with frame^ *)
    END; (* with fileHead *)
    VStorage.DosAlloc( THD.virtCol, THD.nFields * SIZE(CARDINAL));
    (* Fill in the table headers. Leave one space between columns. *)
    (* In later version, leave more space if there is room on screen. *)
    SetNormalColors(frame);
    FOR fieldSeq := 1 TO THD.nFields DO
      GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
      AdjustNumWidth( fieldHead);
      headRow := THD.virtRow0 - fieldHead.FLD.nHeadLines;
      widest := fieldHead.FLD.width;
      IF widest > frameWidth THEN
        DisposeTable( table);
        TableError( "Field is too wide for display frame",
                    fileHead.FIL.fileName, fieldHead.FLD.fieldName);
        RETURN FALSE;
      END; (* if widest *)
      WHILE StrEdit2.ExtractToDelimiter( fieldHead.FLD.tableHeading,
                                         HeadLineDelim, oneLine)
      DO
        widest := Max(widest, Length(oneLine));
        WriteToFrame( frame, nextVirtCol, headRow, oneLine);
        INC(headRow);
      END; (* while StrEdit2.ExtractToDelimiter *)
      (* data will be centered under heading: *)
      THD.virtCol^[ fieldSeq] := nextVirtCol +
                   (widest + fieldHead.FLD.width) DIV 2 - fieldHead.FLD.width;
      INC( nextVirtCol, widest + 1);
    END; (* for fieldSeq *)
    THD.nImagesBefore := ListLength( frame^.ImageList);
    THD.init := InitValTable;
  END; (* with table^ *)
  RETURN TRUE;
END SetupTableFromDict; (* procedure *)


PROCEDURE ResetTable( table : DictionaryTable);
  (* returns table to the state it was in after SetupTableFromDict, *)
  (* and before any rows were added to the table. *)
BEGIN (* procedure ResetTable *)
  WITH table^ DO
    IF THD.nRecs > 0 THEN
      WITH THD.tabFrame^ DO
        ListDelete( FieldList, THD.nFieldsBefore+1, 9999);
        ListDelete( ImageList, THD.nImagesBefore+1, 9999);
        CurrentField := 1;
        DEC(VirtualHeight, THD.nRecs);
      END; (* with THD.tabFrame^ *)
      THD.fieldToStartAt := 0;
      THD.nRecs := 0;
    END; (* if THD.nRecs *)
  END; (* with table^ *)
END ResetTable; (* procedure *)

PROCEDURE MarkRowInFrame
          ( table : DictionaryTable;             (* in - current table *)
            row   : CARDINAL                     (* in - row to look for *)
          );
  (* Finds the row in the table frame and marks it so that ControlTable *)
  (* in DbaseTable can land on that field on an "edit" after an "add" *)
  (* Changes table^.THD.fieldToStartAt *)
  VAR
    rowHeads  : CARDINAL;              (* index to fields that are row heads *)
    rowFromFrame  : CARDINAL;          (* row to test from table^.frame *)
BEGIN (* procedure MarkRowInFrame *)
  rowHeads := table^.THD.nFieldsBefore + 1;
  REPEAT
    (* row number is the second field *)
    GetCardField( table^.THD.tabFrame, rowHeads+1, rowFromFrame );
    IF rowFromFrame = row  THEN
      table^.THD.fieldToStartAt := rowHeads;       (* mark this row *)
      RETURN;
    END; (* if rowFromFrame *)
    INC( rowHeads, table^.THD.nFields );
  UNTIL rowHeads > FieldListTotal( table^.THD.tabFrame );
  table^.THD.fieldToStartAt := 0;        (* error, non-fatal *)
END MarkRowInFrame; (* procedure *)

PROCEDURE TableDefined( table : DictionaryTable) : BOOLEAN;
  (* internal. *)
BEGIN (* procedure TableDefined *)
  RETURN (table # NIL) AND (table^.THD.init = InitValTable);
END TableDefined; (* procedure *)

PROCEDURE CheckTableDefined( table : DictionaryTable);
BEGIN (* procedure CheckTableDefined *)
  IF NOT TableDefined( table) THEN
    HALT;
  END; (* if NOT *)
END CheckTableDefined; (* procedure *)


PROCEDURE CheckRowNum(table : DictionaryTable; rowNum : CARDINAL);
BEGIN (* procedure CheckRowNum *)
  IF (rowNum = 0) OR (rowNum > table^.THD.nRecs) THEN
    HALT;
  END; (* if rowNum *)
END CheckRowNum; (* procedure *)


PROCEDURE DisposeTable( VAR table : DictionaryTable);
BEGIN (* procedure DisposeTable *)
  IF TableDefined( table) THEN
    WITH table^ DO
      THD.init := 0;
      VStorage.DosDealloc( THD.virtCol, THD.nFields * SIZE(CARDINAL));
    END; (* with table^ *)
    VStorage.DosDealloc( table, SIZE(table^));
  END; (* if TableDefined *)
END DisposeTable; (* procedure *)


PROCEDURE RowDataChanged
          (   table          : DictionaryTable;  (* in *)
              tableRow       : CARDINAL          (* in - row to test *)
          ) : BOOLEAN;
(* Have any of the fields for this row been modified? *)
(* Only looks at frame changed indicator - could have been changed and *)
(* then changed back to original, would then count as changed. *)
  VAR
    frameFieldNum : CARDINAL;
    fieldBefore : CARDINAL;
    eachField   : InputFieldPtr;
BEGIN (* procedure RowDataChanged *)
  CheckTableDefined( table);
  CheckRowNum(table, tableRow);
  WITH table^  DO
    fieldBefore := THD.nFieldsBefore + ((tableRow-1) * THD.nFields);
    FOR frameFieldNum := 1 TO THD.nFields DO
      GetFieldPtr( THD.tabFrame, fieldBefore + frameFieldNum, eachField );
      IF eachField^.ChangeMade THEN
        RETURN( TRUE );
      END; (* if eachField^ChangeMade *)
    END; (* for frameFieldNum *)
    RETURN( FALSE );                     (* no changes were detected *)
  END; (* with table^ *)
END RowDataChanged; (* procedure *)



PROCEDURE AddRowToTable
          (     table        : DictionaryTable;  (* in^out *)
                data         : GenList           (* in *)
          );
  (* The data list must contain a list of field contents, in same order *)
  (* as the table definition. These strings are added to the table frame, *)
  (* as input fields. *)
  VAR
    fieldSeq : CARDINAL;
    fileHead : FileHeader;
    fieldHead: FieldHeader;
    row      : CARDINAL;     (* virtual row within frame for this record *)
    string   : ARRAY [0..80] OF CHAR;
    fieldsInFrame : CARDINAL;
BEGIN (* procedure AddRowToTable *)
  CheckTableDefined( table);
  WITH table^ DO
    IF (THD.nFields # ListLength(data)) OR
       NOT Equal( THD.tabFrameName, THD.tabFrame^.ThisFrame)
    THEN
      HALT;    (* data list must match table; frame must not have changed. *)
    END; (* if THD.nFields *)
    fieldsInFrame := FieldListTotal( THD.tabFrame);
    IF fieldsInFrame # THD.nFieldsBefore + THD.nRecs * THD.nFields THEN
      HALT;                  (* not allowed to add fields between rows. *)
    END; (* if FieldListTotal *)
    GetFileHeadBySeq( THD.tabDict, THD.tabFileSeq, fileHead);
    INC(THD.nRecs);
    row := THD.virtRow0 + THD.nRecs;
    FOR fieldSeq := 1 TO THD.nFields DO
      GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
      AdjustNumWidth( fieldHead);
      GetStr( data, fieldSeq, string);
      (* Right trim empty decimal zeroes and decimal point if they exist.
        Repertoire will right trim more if necessary to fit in field width. *)
      IF (fieldHead.FLD.fieldDec < 0) THEN
        StrEdit.CutTrailingChars(" ", string);
        IF Present(".", string) THEN
          StrEdit.CutTrailingChars("0", string);
          StrEdit.CutTrailingChars(".", string);
        END;
        StrEdit.RightJustify( string, fieldHead.FLD.width);
      END;
      AddFieldToFrame( THD.tabDict, string, fieldHead, THD.tabFrame,
                       THD.virtCol^[fieldSeq], row, MAX(CARDINAL),
                       fileHead.FIL.treatAsNew );
    END; (* for fieldSeq *)
    INC( THD.tabFrame^.VirtualHeight );
  END; (* with table^ *)
END AddRowToTable; (* procedure *)



PROCEDURE AddRowToFrame
          (    table         : DictionaryTable;  (* in - table holding data *)
               startRow      : CARDINAL;         (* in - where to insert row *)
               newRecord     : BOOLEAN;          (* in - TRUE if new record *)
           VAR startSeqField : CARDINAL          (* out - field where add started *)
          );
  (* inserts a row of data into the frame lists of the given table at row *)
  (* startRow, which begins with row 0. *)
  (* this is done to avoid reloading the entire frame after an add *)
  VAR
    startFieldSpot, startImageSpot, fieldSeq, row, col : CARDINAL;
    fileHead : FileHeader;
    fieldHead : FieldHeader;
    string : ARRAY [0..80] OF CHAR;    (* field value *)

BEGIN (* procedure AddRowToFrame *)
  GetFileHeadBySeq( table^.THD.tabDict, table^.THD.tabFileSeq, fileHead );
  startFieldSpot := table^.THD.nFieldsBefore + startRow * table^.THD.nFields +1;
  IF (startFieldSpot > FieldListTotal( table^.THD.tabFrame )+1) THEN
    HALT;
  END; (* if startFieldSpot *)
  startImageSpot :=
      table^.THD.nImagesBefore + startRow * table^.THD.nFields + 1;
  row := table^.THD.virtRow0 + startRow + 1;
  (* Create and initialize Image and Field lists for fields in the row *)
  FOR fieldSeq := table^.THD.nFields TO 1 BY -1 DO
    GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead );
    AdjustNumWidth( fieldHead);
    col := table^.THD.virtCol^[ fieldSeq ];
    string := "";
    (* make a blank string with width of the field *)
    StrEdit.InsertTimes( ' ', string, 0, fieldHead.FLD.width );
    InsertNewField( table^.THD.tabFrame, col, row, startFieldSpot,
                    startImageSpot, fieldSeq - 1, string );
    (* adjust other data in the field just inserted *)
    AddFieldToFrame( table^.THD.tabDict, string, fieldHead, table^.THD.tabFrame,
                     0, 0, startFieldSpot, newRecord);
  END; (* for fieldSeq *)
  INC( table^.THD.nRecs );
  INC( table^.THD.tabFrame^.VirtualHeight );
  (* now restore the integrity of the lists that have just been mangled *)
  AdjFrameFields( table^.THD.tabFrame, startFieldSpot+table^.THD.nFields,
                  table^.THD.nFields, MoveRowsDown );
  (* and report back where first change was made *)
  startSeqField := startFieldSpot;
END AddRowToFrame; (* procedure *)


PROCEDURE ChangeTableColumn
          (    table         : DictionaryTable;  (* in - table to use *)
               string        : ARRAY OF CHAR;    (* in - has new data *)
               colNum        : CARDINAL          (* in - column to change *)
          );
  (* replaces the column indicated by colNum with the value in string *)
  (* for all rows of the table. *)
  VAR
    imageRec  : ImageElement;          (* decoded data to change *)
    colSeq    : CARDINAL;              (* seq of fields in the column *)
    row       : CARDINAL;              (* row index for table *)
BEGIN (* procedure ChangeTableColumn *)
  IF table^.THD.nRecs # 0 THEN
    colSeq := table^.THD.nFieldsBefore + colNum;
    FOR row := 0 TO table^.THD.nRecs-1 DO
      GetFieldImageRec( table^.THD.tabFrame, colSeq, imageRec );
      (* replace the old value for the field in the ImageList *)
      Assign( string, imageRec.text );
      PutFieldImageRec( imageRec, table^.THD.tabFrame, colSeq );
      INC( colSeq, table^.THD.nFields );     (* same position, next row *)
    END; (* for row *)
  END; (* if table^.THD.nRecs *)
END ChangeTableColumn; (* procedure *)


PROCEDURE DelRowInFrame
          (    table         : DictionaryTable;  (* in - table with data *)
               startRow      : CARDINAL          (* in - row to remove *)
          );
  (* Moves rows in frame up after startRow has been deleted.  Meant to *)
  (* save time by avoiding total re-creation of the frame *)
  (* startRow is numbered from 0, not 1 *)
  VAR
    fieldPtr : InputFieldPtr;
    startSeq : CARDINAL;
BEGIN (* procedure DelRowInFrame *)
  CheckRowNum( table, startRow+1 );
  (* Compute the starting field sequence number of the deleted row *)
  startSeq := table^.THD.nFieldsBefore + startRow * table^.THD.nFields + 1;
  GetFieldPtr( table^.THD.tabFrame, startSeq, fieldPtr );
  (* Get rid of all fields in the row with 2 calls *)
  ListDelete( table^.THD.tabFrame^.ImageList, fieldPtr^.ImageNum,
              table^.THD.nFields );
  ListDelete( table^.THD.tabFrame^.FieldList, startSeq, table^.THD.nFields );
  AdjFrameFields( table^.THD.tabFrame, startSeq, table^.THD.nFields,MoveRowsUp);
  DEC( table^.THD.nRecs );                 (* one fewer record in table *)
END DelRowInFrame; (* procedure *)


PROCEDURE UpdateFromTableRow
          (     table        : DictionaryTable;  (* in *)
                rowNum       : CARDINAL;         (* in *)
                data         : GenList           (* in^out *)
          ) : BOOLEAN;
  (* Opposite of AddRowToTable. Updates strings in data list, from table. *)
  (* Returns TRUE if the table row changed *)
  VAR
    fieldSeq    : CARDINAL;
    fieldBefore : CARDINAL;
    dataListStr : ARRAY [0..255] OF CHAR;
    anyChanges  : BOOLEAN;
    inputFieldP : InputFieldPtr;
    fieldContents : AnyFieldType;
BEGIN (* procedure UpdateFromTableRow *)
  CheckTableDefined( table);
  CheckRowNum(table, rowNum);
  WITH table^ DO
    IF THD.nFields # ListLength(data) THEN
      HALT;
    END; (* if THD.nFields *)
    fieldBefore := THD.nFieldsBefore + (rowNum-1)  * THD.nFields;
    anyChanges := FALSE;
    FOR fieldSeq := 1 TO THD.nFields DO
      GetFieldPtr( THD.tabFrame, fieldBefore+fieldSeq, inputFieldP );
      IF inputFieldP^.ChangeMade THEN
        GetStr( data, fieldSeq, dataListStr );   (* copy for testing *)
        GetFieldText( THD.tabFrame, fieldBefore + fieldSeq, fieldContents);
        IF NOT Equal( fieldContents, dataListStr ) THEN
          anyChanges := TRUE;
          inputFieldP^.ChangeMade := FALSE;
          (* Frame data differs, so copy into data list *)
          ListReplace( fieldContents, StrCode, data, fieldSeq);
        END; (* if NOT Equal *)
      END; (* if inputFieldP *)
    END; (* for fieldSeq *)
  END; (* with table^ *)
  RETURN( anyChanges );      (* Did the frame row have changes? *)
END UpdateFromTableRow; (* procedure *)


PROCEDURE DisplayTable( table : DictionaryTable);
  (* Displays the table on the screen. *)
BEGIN (* procedure DisplayTable *)
  CheckTableDefined( table);
  ShowDisplayFrame( table^.THD.tabFrame,0,0,0,0);
END DisplayTable; (* procedure *)

VAR
  saveKeyHandler  : AKeyHandler;
  tableControlled : DictionaryTable;
  tableSubmitted  : BOOLEAN;


PROCEDURE TableKeyHandler
          (     frame     : DisplayFrame;
            VAR LastKey   : CARDINAL;
            VAR NextFrame : AFrameName
          );
  (**** Table key handler does not handle zoom Choices yet. *)
  (* This is modelled directly on DbaseZoom.ZoomKeyHandler. *)
BEGIN (* procedure TableKeyHandler *)
  WITH tableControlled^ DO
    IF (frame = THD.tabFrame) AND Equal(frame^.ThisFrame, THD.tabFrameName) THEN
      tableSubmitted := LastKey = SubmitKey;
      IF NOT tableSubmitted AND (frame^.CurrentField > THD.nFieldsBefore) THEN
        (* if the current field is zoomable, then zoom. *)
        NextFrame := ContinueInput;
        IF LastKey = Key.Return THEN
          LastKey := Key.Tab;   (* to move out of a zoomable, not editable  *)
          RETURN
        ELSIF LastKey = ZoomKeystroke THEN
          LastKey := 0;
          ZoomOnFrameField( frame, THD.tabDict, THD.tabFileSeq,
            (frame^.CurrentField - THD.nFieldsBefore - 1) MOD THD.nFields + 1);
          RETURN
        ELSIF LastKey = ChoicesKeystroke THEN
          LastKey   := 0;
          ChoicesForFrameField( frame, THD.tabDict, THD.tabFileSeq,
            (frame^.CurrentField - THD.nFieldsBefore - 1) MOD THD.nFields + 1);
          RETURN
        END; (* if LastKey *)
      END; (* if NOT *)
    END; (* if frame *)
    saveKeyHandler( frame, LastKey, NextFrame);
  END; (* with tableControlled^ *)
END TableKeyHandler; (* procedure *)



PROCEDURE ControlTable
          (     table        : DictionaryTable;  (* in/out *)
                doEdit       : BOOLEAN;          (* in - edit before validt *)
            VAR frameChanged : BOOLEAN;          (* out - user did something? *)
            VAR abandon      : BOOLEAN           (* out = pls cancel changes *)
          )                  : BOOLEAN;          (* out - validated. *)
  (* Allows user to edit the table contents, including zooming to linked *)
  (* databases and editing them, via the TableKeyHandler. *)
  (* if doEdit is FALSE, table will only be edited if validation fails. *)
  (* If user submits table frame, it is checked for validity of zooms. *)
  (* If abandon true, caller should not keep changes which are now in table. *)
  (**** MAYBE Recursive; not concurrently re-entrant, because global vars. *)

  (*** June 12, 2008 - crude hack in ControlTable: If option /NEWANALGROUP, don't
    ** edit if validation error; just return false.
    ** Should be done with a procedure parameter.
   **)

  VAR
    nextFrame : AFrameName;
    oldKeyHandler : AKeyHandler;
    oldTable      : DictionaryTable;
    firstField    : CARDINAL;
    warningMsg    : ARRAY [0..100] OF CHAR;
    fileHead      : FileHeader;
    autoNewAnal   : BOOLEAN;


  PROCEDURE ValidateTable() : BOOLEAN;
    VAR
      fieldsBeforeRow : CARDINAL;
      tabRec          : CARDINAL;
      badFieldSeq     : FieldSeqNum;
  BEGIN (* procedure ValidateTable *)
    WITH table^ DO
      fieldsBeforeRow := THD.nFieldsBefore;
      FOR tabRec := 1 TO THD.nRecs DO
        IF NOT ValidateRecInFrame( THD.tabDict, fileHead, THD.tabFrame,
                             fieldsBeforeRow, badFieldSeq)
        THEN
          firstField := fieldsBeforeRow + badFieldSeq;
          Concat( "This value is not defined. Press <Enter>, ",
                  "then edit the field or Zoom on it.", warningMsg);
          RETURN FALSE;
        END; (* if NOT *)
        INC( fieldsBeforeRow, THD.nFields);
      END; (* for tabRec *)
    END; (* with table^ *)
    RETURN TRUE;
  END ValidateTable; (* procedure *)


BEGIN (* procedure ControlTable *)
  CheckTableDefined( table);
  WITH table^ DO
    GetFileHeadBySeq( THD.tabDict, THD.tabFileSeq, fileHead);
    firstField := THD.fieldToStartAt;
  END;

  frameChanged := FALSE;
  abandon := FALSE;
  warningMsg := "";
  IF NOT doEdit THEN
    autoNewAnal   := OsInterface.CheckCommandLine( "/NEWANALGROUP");

    IF NOT RequiredFilled( table^.THD.tabFrame, firstField) THEN
      IF autoNewAnal THEN
        RETURN FALSE
      END;
      warningMsg :=  "This field must be filled in. Press <Enter>.";
    ELSIF ValidateTable() THEN
      RETURN TRUE;            (* table was validated, so no need to edit. *)
    ELSE
      DiagLog.MsgEOL("AA");
      IF autoNewAnal THEN
        DiagLog.MsgEOL("BB");
        RETURN FALSE
      END;
      PassError.MessageBox1(
          "There are errors in the table. Entering Edit mode temporarily");
    END;
  END;

  (* save global variables so ControlTable will be recursive. *)
  oldKeyHandler  := saveKeyHandler;
  oldTable       := tableControlled;
  (* save context so that TableKeyHandler can know when it must zoom, etc. *)
  tableControlled:= table;
  saveKeyHandler := TheKeyHandler;
  (* Temporary change to key handler, so zoom will work: *)
  TheKeyHandler  := TableKeyHandler;
  (* we do not change the keyset because F2 and F3 are already defined. *)
  LOOP
    tableSubmitted := FALSE;
    WITH table^ DO
      ControlFrame( THD.tabFrame, firstField, warningMsg,FALSE, nextFrame);
      firstField := THD.tabFrame^.CurrentField;
      frameChanged := THD.tabFrame^.FrameChanged;
    END;
    warningMsg := "";
    IF tableSubmitted THEN
      IF ValidateTable() THEN
        EXIT;                (* leaving with flying colors. *)
      END; (* if ValidateTable *)
      (* loop back to edit, with firstField & warningMsg set by ValidateTable *)
    ELSIF NOT frameChanged THEN
      EXIT;                  (* no change made, so no worry. *)
    ELSIF PassError.AskYesNo( "Are you sure you want to stop editing the ",
                    "table without checking whether your changes were OK? ")
    THEN
      abandon :=
      PassError.AskYesNo( "Do you want to cancel (undo) all the changes ",
          "that made to the table during this Edit command?");
      EXIT;
    END; (* if tableSubmitted *)
    (* loop back to edit, with no firstField & warningMsg *)
  END; (* loop  *)
  table^.THD.fieldToStartAt := firstField;

  (* Restore original context: *)
  TheKeyHandler  := saveKeyHandler;
  saveKeyHandler := oldKeyHandler;
  tableControlled:= oldTable;
  RETURN tableSubmitted;
END ControlTable; (* procedure *)


PROCEDURE ResetFrameChanged( table : DictionaryTable );
  (* Allow higher-level procs access to this frame variable so that it can *)
  (* be cleared at will.  Helps tell when lists need updating. *)
BEGIN (* procedure ResetFrameChanged *)
  table^.THD.tabFrame^.FrameChanged := FALSE;
END ResetFrameChanged; (* procedure *)


PROCEDURE MakeFieldCurrent
          (     table         : DictionaryTable;  (* in *)
                rowNum        : CARDINAL;         (* in *)
                fieldSeq      : FieldSeqNum       (* in *)
          );
  (* Internal proc (now), makes specified field in specified row current. *)
BEGIN (* procedure MakeFieldCurrent *)
  CheckTableDefined( table);
  CheckRowNum( table, rowNum);
  WITH table^ DO
    THD.tabFrame^.CurrentField :=
              THD.nFieldsBefore + (rowNum-1)*THD.nFields + fieldSeq;
  END; (* with table^ *)
END MakeFieldCurrent; (* procedure *)

PROCEDURE ZoomOnTableField
          (     table        : DictionaryTable;  (* in *)
                rowNum       : CARDINAL;         (* in *)
                fieldSeq     : FieldSeqNum       (* in *)
          );
  (* Assuming the table's frame is active, zoom on a field in a row. *)
BEGIN (* procedure ZoomOnTableField *)
  MakeFieldCurrent( table, rowNum, fieldSeq);
  WITH table^ DO
    ZoomOnFrameField( THD.tabFrame, THD.tabDict, THD.tabFileSeq, fieldSeq);
  END; (* with table^ *)
END ZoomOnTableField; (* procedure *)



PROCEDURE MakeTableLink
          (     table        : DictionaryTable;  (* in *)
                goal         : ARRAY OF CHAR;    (* in - field to find. *)
                forcedType   : CHAR;             (* in - constrains fieldtype *)
            VAR link         : TableLink         (* out - how to find it. *)
          )                  : BOOLEAN;          (* out - link made ok. *)
  (* Given a (possibly qualified) fieldname as a goal, return a table link *)
  (* which will permit that field's contents to be retrieved later. *)
  (* Qualified fieldname must be of the form "linkfield ... goalfield" *)
  (* If fieldtype is blank, there is no check on the type of the field *)
  (* linked to. If it is "C" or "N", then this must match the type of the *)
  (* field. If it is "I", then the type must be numeric, and the number *)
  (* of decimal places must be 0 (integer/cardinal field). *)
  (* Note: to ensure that a link is explicitly not defined, as opposed *)
  (* to indeterminate, you can call this proc with an empty goal string *)

  VAR
    fileHead  : FileHeader;
    fieldHead : FieldHeader;
    nextName  : FieldNameType;
    nextFileSeq : FileSeqNum;
    done, error : BOOLEAN;
    linkCount   : CARDINAL;
BEGIN (* procedure MakeTableLink *)
  StrEdit.CrunchBlanks( goal);
  IF goal[0] = 0c THEN
    link := NIL;
    RETURN FALSE;
  END; (* if goal *)
  VStorage.DosAlloc( link, SIZE(link^));
  nextFileSeq := table^.THD.tabFileSeq;
  linkCount := 0;
  REPEAT
    done := NOT StrEdit2.ExtractToDelimiter( goal, " ", nextName);
    IF NOT done THEN
      error := TRUE;
      INC(linkCount);
      IF (nextFileSeq # 0) AND (linkCount <= MaxLinkDepth)  THEN
        GetFileHeadBySeq( table^.THD.tabDict, nextFileSeq, fileHead);
        error := NOT GetFieldHeader( fileHead, nextName, fieldHead);
        link^.TLR.links[linkCount] := fieldHead.FLD.mySeqNum;
        nextFileSeq := fieldHead.FLD.zoomFileSeq;
      END; (* if nextFileSeq *)
    END; (* if NOT *)
  UNTIL done OR error;

  forcedType := CAP(forcedType);
  done := done AND
          (   (forcedType = " ")
           OR (forcedType = fieldHead.FLD.fieldType)
           OR ( ( forcedType="I") AND (fieldHead.FLD.fieldType="N") AND
                ( fieldHead.FLD.fieldDec = 0)
              )
          );
  IF NOT done OR (linkCount = 0) THEN
    VStorage.DosDealloc( link, SIZE(link^));
    RETURN FALSE;
  END; (* if NOT *)
  WITH link^ DO
    TLR.init := InitValLink;
    TLR.nLinks := linkCount;
  END; (* with link^ *)
  RETURN TRUE;
END MakeTableLink; (* procedure *)


PROCEDURE LinkDefined( link : TableLink) : BOOLEAN;
BEGIN (* procedure LinkDefined *)
  RETURN (link # NIL) AND (link^.TLR.init = InitValLink);
END LinkDefined; (* procedure *)


PROCEDURE DisposeTableLink( VAR link : TableLink);
  (* Use this when done with link, to recover storage. *)
  (* Can't be safely called if MakeTableLink was not previously called. *)
BEGIN (* procedure DisposeTableLink *)
  IF LinkDefined( link) THEN
    link^.TLR.init := 0;
    VStorage.DosDealloc( link, SIZE(link^));
  END; (* if LinkDefined *)
END DisposeTableLink; (* procedure *)


PROCEDURE GetLinkedData
          (     table        : DictionaryTable;  (* in *)
                rowNum       : CARDINAL;         (* in *)
                link         : TableLink;        (* in - how to find . *)
            VAR fieldHead    : FieldHeader;      (* out -info re result field*)
            VAR string       : ARRAY OF CHAR     (* out - field contents. *)
          )                  : BOOLEAN;          (* out - field found. *)
  (* Gets the actual contents of linked field, starting with current *)
  (* contents of the table. Also returns the fieldHeader for this field. *)
  VAR
    zoomFileSeq : FileSeqNum;
    zoomValue   : ZoomKey;
    linkCount   : CARDINAL;
    ok          : BOOLEAN;
    fileHead    : FileHeader;
BEGIN (* procedure GetLinkedData *)
  IF NOT LinkDefined( link) THEN
    RETURN FALSE;
  END; (* if NOT *)
  CheckRowNum( table, rowNum);
  WITH link^ DO
    MakeFieldCurrent( table, rowNum, TLR.links[1]);
    WITH table^ DO
      (* The next 2 lines are not absolutely needed if nLinks > 1, but  we *)
      (* do them so that if there is an error, we will know the fieldname *)
      GetFileHeadBySeq( THD.tabDict, THD.tabFileSeq, fileHead);
      GetFieldHeadBySeq( fileHead, TLR.links[1], fieldHead);
      IF TLR.nLinks=1 THEN
        GetFieldText( THD.tabFrame, THD.tabFrame^.CurrentField, string);
      ELSE
        IF NOT MakeZoomKeyFromFrame( THD.tabFrame, THD.tabDict, THD.tabFileSeq,
                             TLR.links[1], FALSE, zoomFileSeq, zoomValue)
        THEN RETURN FALSE;
        END; (* if NOT *)
        (* The following loop reads data for a level, disposes of the *)
        (* zoom key for that level, and prepares the zoom key for the *)
        (* next level, except at the last level, where we use the data. *)
        FOR linkCount := 2 TO TLR.nLinks DO
          ok := ReadRecordWithKey( THD.tabDict, zoomFileSeq, zoomValue);
          DisposeZoomKey( zoomValue);
          IF NOT ok THEN
            RETURN FALSE;
          END; (* if NOT *)
          (* for all except the final field, it must be a zoom link: *)
          IF (linkCount < TLR.nLinks) AND
              NOT MakeKeyForZoom( THD.tabDict, zoomFileSeq,
                                  TLR.links[linkCount], zoomFileSeq, zoomValue)
          THEN RETURN FALSE;
          END; (* if linkCount *)
        END; (* for linkCount *)
        DictData.GetSubfileFieldHeadAndData( THD.tabDict, zoomFileSeq,
                                    TLR.links[TLR.nLinks], fieldHead, string);
      END; (* if TLR.nLinks=1 *)
    END; (* with table^ *)
  END; (* with link^ *)
  RETURN TRUE;
END GetLinkedData; (* procedure *)


PROCEDURE GetAndValidateLinkedData
          (     table        : DictionaryTable;  (* in *)
                rowNum       : CARDINAL;         (* in *)
                link         : TableLink;        (* in - how to find . *)
                fieldLocMsg  : ARRAY OF CHAR;    (* in - help user find it. *)
            VAR result       : ARRAY OF BYTE     (* out - field contents.   *)
          )                  : BOOLEAN;          (* out - field ok.         *)
  (* Gets the actual contents of linked field, starting with current
    contents of the table (by calling GetLinkedData).
    Error message and FALSE return if can't link to the field. Otherwise:

    If the field is string type, returns it.
    If the field is numeric type, presumes the result to be either cardinal
    or real depending on the size of result. (If cardinal, there must be
    zero decimal places specified in the dictionary.)

    If the field def and the result size do not match, the program halts;
    thus the database field types must have been validated when the link
    was created.

    If the result does not fall in the range for this field,
    error message and FALSE return.

    fieldLocMsg should be "in chan xx", or "in group record", etc.
    so that together with the long field name, the user can locate the field
    by the error message.
   *)

  (* If linked data not found, displays an error message,  of the form:      *)
  CONST
    NotFound1 = "Cannot zoom to data in database field "; (* <LongFieldName> *)
    NotFound2 = ". A zoom field is incorrect, ";  (* <fieldLocMsg>            *)

    (* Used to figure out the type of the actual "result" parameter: *)
    CardSize = SIZE(CARDINAL);
    RealSize = SIZE(Real8);
  VAR
    fieldHead : FieldHeader;
    inString  : AnyFieldType;
    userInput :
      RECORD
        CASE CARDINAL OF
          0 : str  : AnyFieldType; |
          1 : card : CARDINAL; |
          2 : real : Real8;
        END; (* case CARDINAL *)
      END; (* record  *)


BEGIN (* procedure GetAndValidateLinkedData *)
  fieldHead.FLD.fieldDesc := "unknown";
  IF NOT GetLinkedData( table, rowNum, link, fieldHead, inString) THEN
    PassError.MessageBox4( NotFound1, fieldHead.FLD.fieldDesc,
                           NotFound2, fieldLocMsg);
    RETURN FALSE;
  END; (* if NOT *)
  IF fieldHead.FLD.fieldType = "N" THEN
    (* convert and validate numeric field: *)
    CASE HIGH(result)+1 OF
      CardSize :
        IF NOT DictData.ConvertAndValidateCard( inString, fieldHead,
                                                 fieldLocMsg, userInput.card)
        THEN
          RETURN FALSE;
        END; (* if NOT *)
    | RealSize :
        IF NOT DictData.ConvertAndValidateReal( inString, fieldHead,
                                                 fieldLocMsg, userInput.real)
        THEN
          RETURN FALSE;
        END; (* if NOT *)
    ELSE
        (* Numeric field type, but not cardinal or real parameter. *)
        (* We could just pass the string along, if that would be useful, *)
        (* but for now let's have more restrictive behavior: *)
        HALT;
    END; (* case HIGH *)
  ELSE
    (* character string type *)
    userInput.str := inString;
  END; (* if fieldHead.fieldType *)

  (* Linking, nconversion and validation done; copy result. *)
  LowLevel.Move( ADR(userInput), ADR(result), HIGH(result)+1);
  RETURN TRUE;
END GetAndValidateLinkedData; (* procedure *)



PROCEDURE DumpRowToFile
          (     table        : DictionaryTable;  (* in *)
                rowNum       : CARDINAL;         (* in *)
                handle       : CARDINAL;         (* in *)
                errMsg       : ARRAY OF CHAR     (* in - has channel *)
          )                  : BOOLEAN;          (* out - success. *)
  (* Copies all data from this row of the table (including linked data  *)
  (* indented) to the specified file, which must be opened. *)

  PROCEDURE WriteField( level : CARDINAL;
                        name, descrip, value : ARRAY OF CHAR);
    VAR
      i : CARDINAL;
      longName : LongNameType;
      line : ARRAY [0..200] OF CHAR;
  BEGIN (* procedure WriteField *)
    StrEdit.CrunchBlanks( name);
    StrEdit.CrunchBlanks( descrip);
    StrEdit.CrunchBlanks( value);
    StrEdit2.Concat4( name, " [", descrip, "]: ", line);
    StrEdit.InsertTimes(" ", line, 0, level*2);
    StrEdit.Append( line, value);
    WriteEol( handle, line);
  END WriteField; (* procedure *)


  PROCEDURE OutputZoomField
            (     dict       : DataDictionary;   (* in - dict to use *)
                  fileSeq    : FileSeqNum;       (* in - this fields's file *)
              VAR keyValue   : ZoomKey;          (* in/out - this rec's key *)
                  level      : CARDINAL;         (* in - recursive depth *)
                  fieldName  : ARRAY OF CHAR     (* in - for error msg *)
            )                : BOOLEAN;          (* out - all done ok *)
    (* Output the specified field and all of its linked (sub)fields. *)
    (* To do this, this proc calls itself recursively. *)
    (* Before doing this, it disposes of keyValue:ZoomKey, so that *)
    (* we don't get these accumulating unnecessarily. *)
    VAR
      ok       : BOOLEAN;
      fileHead : FileHeader;
      fieldSeq : FieldSeqNum;
      fieldHead : FieldHeader;
      string   : AnyFieldType;
      zoomFile : FileSeqNum;
      zoomValue: ZoomKey;
      fullZoomNames : ARRAY [0..66] OF CHAR;     (* 6 zoom levels max *)
  BEGIN (* procedure OutputZoomField *)
    INC(level);
    ok := ReadRecordWithKey( dict, fileSeq, keyValue);
    DisposeZoomKey( keyValue);
    IF NOT ok THEN
      PassError.MessageBox3(
"A record does not exist that must be Zoomed to from field ", fieldName,
errMsg );
      RETURN FALSE;
    END; (* if NOT *)
    GetFileHeadBySeq( dict, fileSeq, fileHead);
    FOR fieldSeq := 1 TO NumberOfFields(fileHead) DO
      DictData.GetSubfileFieldHeadAndData( dict, fileSeq, fieldSeq, fieldHead,
                                          string);
      (* Don't output or descend if privacy field is non-zero *)
      IF (fieldHead.FLD.privacyLevel = 0) THEN
        WriteField( level, fieldHead.FLD.fieldName, fieldHead.FLD.fieldDesc,
                    string);
        IF MakeKeyForZoom( dict, fileSeq, fieldSeq, zoomFile, zoomValue) THEN
          StrEdit2.Concat4( fieldName, " ", fieldHead.FLD.fieldName, "",
                            fullZoomNames);
          IF NOT OutputZoomField( dict, zoomFile, zoomValue, level,
                                  fullZoomNames )
          THEN
            RETURN FALSE;
          END; (* if NOT *)
        END; (* if MakeKeyForZoom *)
      END; (* if fieldHead.privacyLevel *)
    END; (* for fieldSeq *)
    RETURN TRUE;
  END OutputZoomField; (* procedure *)


  VAR
    level : CARDINAL;
    field : FieldSeqNum;
    string: AnyFieldType;
    tabFileHead : FileHeader;
    fieldHead   : FieldHeader;
    zoomValue   : ZoomKey;
    zoomFile    : FileSeqNum;
BEGIN (* procedure DumpRowToFile *)
  CheckTableDefined( table);
  CheckRowNum( table, rowNum);         (* redundant *)
  level := 0;
  WITH table^ DO
    GetFileHeadBySeq( THD.tabDict, THD.tabFileSeq, tabFileHead);
    FOR field := 1 TO THD.nFields DO
      MakeFieldCurrent( table, rowNum, field);
      GetFieldText( THD.tabFrame, THD.tabFrame^.CurrentField, string);
      GetFieldHeadBySeq( tabFileHead, field, fieldHead);
      (* Here is the check on the Privacy Level.  0 is public *)
      (* Don't output or descend (zoom) on private data *)
      IF (fieldHead.FLD.privacyLevel = 0) THEN
        WriteField( level, fieldHead.FLD.fieldName, fieldHead.FLD.fieldDesc,
                    string);
        IF MakeZoomKeyFromFrame( THD.tabFrame, THD.tabDict, THD.tabFileSeq,
                                 field, FALSE, zoomFile, zoomValue)
        THEN
          IF NOT OutputZoomField( THD.tabDict, zoomFile, zoomValue, level,
                                  fieldHead.FLD.fieldName )
          THEN
            RETURN FALSE;
          END; (* if NOT *)
        END; (* if MakeZoomKeyFromFrame *)
      END; (* if fieldHead.privacyLevel *)
    END; (* for field *)
  END; (* with table^ *)
  RETURN TRUE;
END DumpRowToFile; (* procedure *)


BEGIN  (* module DbaseTable *)
  saveKeyHandler := AKeyHandler(NIL);
  tableControlled:= NIL;
END DbaseTable. (* implementation module *)
(* CRC = 01992;108 06 12 15 25 38 *)
