IMPLEMENTATION MODULE PDSTable;
(*
Copyright (c) Delta Software, 1988-1993. All rights reserved.
System:     PASS
Last Edit:  November 12, 1993 11:06 PM 
Author:     Jonathan March/Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  PASS Digitization Setup Table - this is the interface between Passdigs 
  and DbaseTable.  Most of the table bookkeeping for keeping track of the
  various rows (channels) in the table is managed here.  

  This version has been somewhat generalized over the procedures from
  PassDigs; they may be made more general later to accomodate other
  tables besides the channel table.

Revision History:

  November 9, 1989 - mbc.  Procedures extracted from PassDigs.
  November 10, 1989 - mbc.  Changed order of procedures; removed GoThruTable.
  November 21, 1989 - mbc.  Added call to MarkNewRowField for support of edit
    landing on the last row added.
  November 30, 1989 - mbc.  Re-worked to eliminate proc. RowByID; introduce 
    "changed" field in table that is TRUE if row has been changed by user.
    Added frame parameter to FillTableFrame.
  December 7, 1989 - mbc.  Modified UpdateDataListsFromTable and UpdateFile-
    FromList to improve efficiency.  Add RowChanged to make "changed" table
    variable available to callers.
  December 8, 1989 - mbc.  Add procs VerifyTableRowChanged and 
    AnyChangesInTable to provide comparisons of table and file data lists
    to see if data "really" changed - a reverse change now is no change!
  January 10, 1990 - mbc.  Add FrameRowForRowID to tell where in frame a
    particular rowID is.
  January 20, 1990 - mbc.  Safety check for empty table in DeleteOneRow.
  January 23, 1990 - mbc.  Remove rowID from rowData array.
  June 6, 1990 - mbc.  Detect added rows or deleted rows in AnyChangesInTable.
  July 25, 1990 - mbc.  Fix bug(s) in VerifyTableRowChanged.
  September 10, 1990 - change some imports from DbaseDict to DictData.
  October 8, 1990 - now that EMS bug is fixed, remove calls to PassEMS in
    FillTableFrame.
  August 26, 1991 - fix bug: after AppendBlank in UpdateFileFromList, must
    update record number fileRec. Qualify imports.
  November 15, 1992 - remove SetTableIDs (gives a false sense of generality).
    Define TableRowRange in terms of PassTypes.ChannelRange.
  November 12, 1993 - PDBX now from DBMisc2 not DBMisc.
*)
(* pmi *)
IMPORT DBIndxes, GenLists, ListUtils, ModBase3, PosUtils, ScrnTypes;
(* jdm *)
IMPORT DbaseDictionary, DictData, DbaseTable, DBMisc, DBMisc2, GenList2;
IMPORT PassTypes;

CONST
  (* IDs are channel numbers *)
  FirstID = PassTypes.MinChanNum;
  LastID  = PassTypes.MaxChanNum;

  TableRowMax = LastID - FirstID;

TYPE
  TableRowRange = [0..TableRowMax];

VAR
  RowData   : ARRAY TableRowRange OF             (* Holds table info. *)
    RECORD
      listReflectsFile  : GenLists.GenList; (* reflects contents in file. *)
      listReflectsTable : GenLists.GenList; (* reflects contents in table. *)
      inTable : BOOLEAN; (* whether listReflectsFile holds live data. *)
      inFile  : BOOLEAN; (* whether listReflectsTable holds live data. *)
      fileRec : LONGINT; (* record # of row data in file. *)
      changed : BOOLEAN;     (* Table data in this row changed vrs. frame? *)
    END; (* RECORD *)

(*
  The following procedures are designed to provide access to table
  variables by higher-level procedures (i.e. PassDigs).  Row ID's
  are sequential CARDINAL indices to the table array.
*)

PROCEDURE RowChanged( rowIDToCheck : CARDINAL ) : BOOLEAN;
  (* Allow higher-level acces to RowData.changed *)
  (* returns the changed element of RowData; accessed by row ID *)
BEGIN (* procedure RowChanged *)
  RETURN( RowData[ rowIDToCheck - FirstID ].changed );
END RowChanged; (* procedure *)


PROCEDURE InFile( rowIDToCheck : CARDINAL ) : BOOLEAN;
  (* Allow higher-level acces to RowData.inFile *)
  (* returns the inFile element of RowData; accessed by row ID *)
BEGIN (* procedure InFile *)
  RETURN( RowData[ rowIDToCheck - FirstID ].inFile );
END InFile; (* procedure *)


PROCEDURE InTable( rowIDToCheck : CARDINAL ) : BOOLEAN;
  (* Allow higher-level acces to RowData.inTable *)
  (* returns the inTable element of RowData; accessed by row ID *)
BEGIN (* procedure InTable *)
  RETURN( RowData[ rowIDToCheck - FirstID ].inTable );
END InTable; (* procedure *)


PROCEDURE FileRec( rowIDToCheck : CARDINAL ) : LONGINT;
  (* Allow higher-level access to RowData.fileRec *)
  (* returns the fileRec element of RowData; accessed by row ID *)
BEGIN (* procedure FileRec *)
  RETURN( RowData[ rowIDToCheck - FirstID ].fileRec );
END FileRec; (* procedure *)


PROCEDURE TableFieldReplace
          (    rowIDtoChange : CARDINAL;         (* in - which row *)
               fieldSeq  : DbaseDictionary.FieldSeqNum;(* in - seq to replace*)
               string        : ARRAY OF CHAR     (* in - value to replace *)
          );
  (* change a string field value in the listReflectsTable list of RowData. *)
  (* RowData is indexed by row ID; the list is accessed by fieldSeq *)
BEGIN (* procedure TableFieldReplace *)
  WITH RowData[ rowIDtoChange - FirstID ]  DO
    GenLists.ListReplace( string, GenLists.StrCode, listReflectsTable,
                          fieldSeq );
  END; (* with RowData *)
END TableFieldReplace; (* procedure *)


PROCEDURE TableFieldStr
          (     rowID        : CARDINAL;         (* in - row for value *)  
                fieldSeq : DbaseDictionary.FieldSeqNum;(* in: seqno  of field*)
            VAR string   : DbaseDictionary.AnyFieldType (* out - field value*)
          );
  (* allows access by row ID to the string value of a field indicated by *)
  (* fieldSeq. *)
BEGIN (* procedure TableFieldStr *)
  WITH RowData[ rowID - FirstID ] DO
    ListUtils.GetStr( listReflectsTable, fieldSeq, string );
  END;  (* WITH RowData *)
END TableFieldStr; (* procedure *)


PROCEDURE SetInFile
          (     rowID        : CARDINAL;         (* in - row to set in *)
                inFileVal    : BOOLEAN           (* in - value to set *)
          );
  (* change the value of the inFile field of specified row in table array *)
  (* The table array is indexed by row ID *)
BEGIN (* procedure SetInFile *)
  RowData[ rowID - FirstID ].inFile := inFileVal;
END SetInFile; (* procedure *)


PROCEDURE VerifyTableRowChanged( rowIDToCheck : CARDINAL ) : BOOLEAN;
  (* Compares, if necessary, the table data list with the file data list *)
  (* for the given table row to see if the table list, which changed *)
  (* relative to the frame fields, REALLY changed relative to the file. *)
  (* Returns TRUE if the table row changed; FALSE otherwise. *)
  (* Saves disk I/O at the expense of CPU.  Affects "changed" table field *)
  VAR
    tableStr, fileStr : ARRAY [0..255] OF CHAR;  (* items to compare *)
    allEqual : BOOLEAN;                (* TRUE if no change in row vrs file *)
    fieldSeq : CARDINAL;
BEGIN (* procedure VerifyTableRowChanged *)
  WITH RowData[ rowIDToCheck - FirstID ] DO
    (* only look at certain "well-qualified" rows *)
    IF changed AND inFile AND inTable THEN
      allEqual := TRUE;
      fieldSeq := 1;
      (* only compare until one difference is found *)
      WHILE (fieldSeq <= GenLists.ListLength( listReflectsTable )) AND
            allEqual
      DO
        ListUtils.GetStr( listReflectsTable, fieldSeq, tableStr );
        ListUtils.GetStr( listReflectsFile, fieldSeq, fileStr );
        IF NOT PosUtils.Equal( tableStr, fileStr ) THEN
          allEqual := FALSE;
        END; (* if NOT *)
        INC( fieldSeq );
      END; (* while fieldSeq *)
      changed := NOT allEqual;
    END; (* if changed *)
    RETURN( changed );                    (* bug fix - was NOT allEqual *)
  END; (* with RowData *)
END VerifyTableRowChanged; (* procedure *)


PROCEDURE AnyChangesInTable() : BOOLEAN;    
  (* Returns TRUE if there have been any detectable changes in the table *)
  (* "changes" is interpreted rigorously: must differ from both frame and *)
  (* file data for the row to be considered changed. *)
  VAR
    anyRowsChanged : BOOLEAN;
    row : CARDINAL;
BEGIN (* procedure AnyChangesInTable *)
  anyRowsChanged := FALSE;
  row := 0;
  WHILE (row <= TableRowMax) AND (NOT anyRowsChanged) DO
    WITH RowData[ row ]  DO
      IF inTable # inFile THEN
        anyRowsChanged := TRUE;
      ELSIF inTable AND changed THEN
        (* check the individual fields to make sure *)
        anyRowsChanged := VerifyTableRowChanged( FirstID + row ) 
                          OR anyRowsChanged;
      END; (* if inTable *)
    END; (* with RowData *)
    INC( row );
  END; (* while row *)
  RETURN( anyRowsChanged );
END AnyChangesInTable; (* procedure *)


PROCEDURE UpdateDataListsFromTable( table : DbaseTable.DictionaryTable );
  (* for all rows, change data list to reflect current contents of table. *)
  (* Should only be called if the frame has changed. *)
  (* Affects the "changed" field in the global table array RowData. *)
  VAR
    tableRow : TableRowRange;
    row  : CARDINAL;
BEGIN (* procedure UpdateDataListsFromTable *)
  IF nRowsInTable # 0 THEN
    row := 1;
    FOR tableRow := 0 TO TableRowMax DO
      WITH RowData[tableRow] DO
        IF inTable THEN      
          (* note the following cannot be made selective, as it is not yet *)
          (* known if any fields in the row have changed.   *)
          changed := (DbaseTable.UpdateFromTableRow(
                                        table, row, listReflectsTable)
                     OR
                     changed); 
          INC(row);
        END; (* if inTable *)
      END; (* with ChannelData *)
    END; (* for chan *)
  END; (* if nRowsInTable *)
END UpdateDataListsFromTable; (* procedure *)
  

PROCEDURE ResetTableLists;
  (* clear the lists which reflect the table and file records. *)
  (* affects global table array fields *)
  VAR
    tableRow : TableRowRange;
BEGIN (* procedure ResetTableLists *)
  FOR tableRow := 0 TO TableRowMax DO
    WITH RowData[tableRow] DO
      inTable := FALSE;
      inFile  := FALSE;
      changed := FALSE;
    END; (* with RowData *)
  END; (* for tableRow *)
  nRowsInTable  := 0;
END ResetTableLists; (* procedure *)


PROCEDURE InitTableLists;
  (* Initialize lists in the table *)
  VAR tableRow : TableRowRange;
BEGIN (* procedure InitTableLists *)
  FOR tableRow := 0 TO TableRowMax DO
    WITH RowData[tableRow] DO
      GenLists.NewList(listReflectsFile);
      GenLists.NewList(listReflectsTable);
    END; (* with RowData *)
  END; (* for tableRow *)
END InitTableLists; (* procedure *)


PROCEDURE DisposeTableLists;
  (* Release storage for lists associated with table rows *)
  VAR tableRow : TableRowRange;
BEGIN (* procedure DisposeTableLists *)
  FOR tableRow := 0 TO TableRowMax DO
    WITH RowData[tableRow] DO
      GenLists.DisposeList( listReflectsTable);
      GenLists.DisposeList( listReflectsFile);
    END; (* with RowData *)
  END; (* for tableRow *)
END DisposeTableLists; (* procedure *)


PROCEDURE FillTableFrame
          (    table : DbaseTable.DictionaryTable;      (* in/out *)
               frame : ScrnTypes.DisplayFrame (* in/out - access to changed *)
          );
  (* empty the table frame data and refill it from the data list. *)
  VAR
    tableRow : TableRowRange;
BEGIN (* procedure FillTableFrame *)
  DbaseTable.ResetTable( table); (* kills out ChangeMade for each field *)
  frame^.FrameChanged := FALSE;             (* reset - PMI does not *)
  IF nRowsInTable # 0 THEN
    FOR tableRow := 0 TO TableRowMax DO
      WITH RowData[tableRow] DO
        IF inTable THEN
          DbaseTable.AddRowToTable( table, listReflectsTable);
        END; (* if inTable *)
      END; (* with RowData *)
    END; (* for tableRowNum *)
  END; (* if nRowsInTable *)
END FillTableFrame; (* procedure *)


PROCEDURE RefreshTable( table : DbaseTable.DictionaryTable );
BEGIN (* procedure RefreshTable *)
  DbaseTable.DisplayTable( table );
END RefreshTable; (* procedure *)


PROCEDURE DeleteAllRowsOfTable( table : DbaseTable.DictionaryTable );
BEGIN (* procedure DeleteAllRowsOfTable *)
  ResetTableLists;
  DbaseTable.ResetTable( table);
END DeleteAllRowsOfTable; (* procedure *)


PROCEDURE LoadRow
          (   rowIDtoLoad    : CARDINAL;          (* in - ID to load *)
              rowFileHead  : DbaseDictionary.FileHeader;(* in - file w/data *)
              recno          : LONGINT            (* in - record in file *)
          );
  (* Load a row of data from a data file into the table array *)
  (* Allows row ID numbers to differ from table array indices *)
BEGIN (* procedure LoadRow *)
  WITH RowData[ rowIDtoLoad - FirstID ] DO
    DictData.DBFDataToList( rowFileHead, listReflectsFile);
    GenList2.CopyOrReplaceList( listReflectsFile, listReflectsTable);
    inTable := TRUE;
    inFile  := TRUE;
    changed := FALSE;
    fileRec := recno;
  END; (* with RowData *)
  INC( nRowsInTable );
END LoadRow; (* procedure *)


PROCEDURE ChangeFieldAllRows
          (   fieldStr   : ARRAY OF CHAR;        (* in - new value *)
              fieldSeq   : DbaseDictionary.FieldSeqNum;(* in: position in file*)
          VAR tableChanged  : BOOLEAN            (* out - change in table? *)
          );
  (* Change values of a field for all rows of the table array *)
  (* Affects global table array fields inFile, changed *)
  VAR
      tableRow : TableRowRange;
BEGIN (* procedure ChangeFieldAllRows *)
  tableChanged := FALSE;
  IF nRowsInTable # 0 THEN
    FOR tableRow := 0 TO TableRowMax DO
      WITH RowData[tableRow] DO
        IF inTable THEN
          inFile       := FALSE;       (* table no longer reflects file *)
          changed      := TRUE;        (* this row has been changed *)
          tableChanged := TRUE;        (* and the whole table probably, too *)
          GenLists.ListReplace( fieldStr, GenLists.StrCode, listReflectsTable,
                                fieldSeq);
        END; (* if inTable *)
      END; (* with RowData *)
    END; (* for tableRow *)
  END; (* if nRowsInTable *)
END ChangeFieldAllRows; (* procedure *)


PROCEDURE DeleteOneRow( rowIDtoDel : CARDINAL );
BEGIN (* procedure DeleteOneRow *)
  RowData[ rowIDtoDel - FirstID ].inTable := FALSE;    
  IF nRowsInTable > 0 THEN
    DEC( nRowsInTable);
  END; (* if nRowsInTable *)
END DeleteOneRow; (* procedure *)


PROCEDURE FrameRowForRowID ( rowIDtoFind : CARDINAL ) : CARDINAL;
  (* returns the frame row, numbered from 0, that the rowID is found *)
  (* in (or would be in - may already have been marked as deleted). *)
  VAR
    tableRow : TableRowRange;
    rowCount : CARDINAL;
BEGIN (* procedure FrameRowForRowID *)
  rowCount := 0;
  FOR tableRow := 0 TO TableRowMax DO
    WITH RowData[ tableRow ] DO
      IF tableRow = (rowIDtoFind - FirstID) THEN
        RETURN( rowCount );
      ELSE
        IF inTable THEN
          INC( rowCount );
        END; (* if inTable *)
      END; (* if rowID *)
    END; (* with RowData *)
  END; (* for tableRow *)
  RETURN( MAX( CARDINAL ));  (* uh-oh! *)
END FrameRowForRowID; (* procedure *)


PROCEDURE AddEmptyRow
          (    rowIDtoAdd : CARDINAL;            (* in - where to add row *)
               nFields    : CARDINAL             (* in - # fields in rec *)
          );
  (* add channel to table, as part of current group. *)
  (* affects global table array for the row in question *)
  VAR
    nelem     : CARDINAL;
    fieldSeq  : DbaseDictionary.FieldSeqNum;
BEGIN (* procedure AddEmptyRow *)
  INC( nRowsInTable);
  WITH RowData[ rowIDtoAdd - FirstID ] DO
    inTable := TRUE;
    changed := TRUE;
    nelem   := GenLists.ListLength( listReflectsTable);
    IF nelem = 0 THEN
      FOR fieldSeq := 1 TO nFields DO
        GenLists.ListInsert( "", GenLists.StrCode, listReflectsTable,
                             fieldSeq);
      END; (* for fieldSeq *)
    ELSIF nelem = nFields THEN
      FOR fieldSeq := 1 TO nFields DO
        GenLists.ListReplace("", GenLists.StrCode, listReflectsTable, fieldSeq);
      END; (* for fieldSeq *)
    ELSE
      HALT;                (* corrupted list - internal error. *)
    END; (* if nelem *)
  END; (* with RowData *)
  (* Allow ControlTable to land on the first field of this row *)
END AddEmptyRow; (* procedure *)


PROCEDURE UpdateFileFromList
          (    rowID         : CARDINAL;         (* in - row to update *)
               fileHead : DbaseDictionary.FileHeader;(* in - file to update *)
               fileDB        : DBMisc.PDBF;    (* in - modbase ptr *)
               fileDBX       : DBMisc2.PDBX     (* in - index file ptr *)
          );
  (* Copies table list for designated row into file structure *)
  (* Only perform this operation if the row has changed *)
  (* Affects global table fields "inFile" and "changed". *)
BEGIN (* procedure UpdateFileFromList *)
  WITH RowData[ rowID - FirstID ] DO
    IF changed THEN
      GenList2.CopyOrReplaceList( listReflectsTable, listReflectsFile );
      changed := FALSE;
      IF inFile THEN
        ModBase3.ReadDBRec( fileDB^, fileRec ); (**** NOTE WASTE OF TIME *)
      ELSE
        ModBase3.AppendBlank( fileDB^);
        fileRec := fileDB^.currentrecnum;
      END; (* if inFile *)
      DictData.DBFListToData( listReflectsFile, fileHead );
      ModBase3.WriteDBRec( fileDB^);
      IF NOT inFile THEN
        DBIndxes.AddRecord( fileDB^, fileDBX);
        inFile := TRUE;
      END; (* if NOT *)
    END; (* if changed *)
  END; (* with RowData *)
END UpdateFileFromList; (* procedure *)


END PDSTable. (* implementation module *)
(* CRC = 58904; 93 11 12 23 06 08 *)
