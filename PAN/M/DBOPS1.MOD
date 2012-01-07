IMPLEMENTATION MODULE DBOps1;
(*
System:     ModBase extension.
Last Edit:  December 11, 1989 5:00 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  List- and screen-oriented manipulation of dbase files.

Revision History:
  June 2, 1988 - first draft.
  June 3, 1988 - exclude deleted records from Choice.
  June 25, 1988 - in ChoiceFromDBFile, widen left margin, and make
    specified fieldwidth exact to prevent left justification. 
  July 1, 1989 - Rep 1.5e change: test new EntryBox[0] instead of box.
  November 16, 1989 - mbc.  Remove ChoiceFromDBFile to DbaseChoice.
*)
FROM DBFields     IMPORT Replace;
FROM GenLists IMPORT
  GenList, StrCode, NewList, ListInsert, ShellSortList,
  ListLength;
FROM ListUtils IMPORT GetStr;
FROM ModBase3  IMPORT GetField;

FROM DBMisc    IMPORT PDBF;


PROCEDURE DBRecordToList( db : PDBF; VAR list : GenList);
  (* puts all the data from current record into a GenList. *)
  VAR
    string : ARRAY [0..255] OF CHAR;
    ok : BOOLEAN;
    fieldNum : CARDINAL;
BEGIN (* procedure DBRecordToList *)
  NewList(list);
  WITH db^ DO
    FOR fieldNum := 1 TO numberoffields DO
      GetField( db^, fieldNum, string, ok);
      IF NOT ok THEN
        HALT;                (* should not be possible - bad field number. *)
      END; (* if NOT *)
      ListInsert( string, StrCode, list, fieldNum);
    END; (* for fieldNum *)
  END; (* with db^ *)
END DBRecordToList; (* procedure *)


PROCEDURE DBRecordFromList( db : PDBF; list : GenList);
  (* gets all the data for the current record from a GenList. *)
  (* Requires list length to be equal to number of fields. *)
  VAR
    string : ARRAY [0..255] OF CHAR;
    fieldNum : CARDINAL;
BEGIN (* procedure DBRecordFromList *)
  WITH db^ DO
    IF numberoffields # ListLength(list) THEN
      HALT;
    END; (* if numberoffields *)
    FOR fieldNum := 1 TO numberoffields DO
      GetStr( list, fieldNum, string);
      Replace( db^, fieldNum, string);
    END; (* for fieldNum *)
  END; (* with db^ *)
END DBRecordFromList; (* procedure *)


BEGIN  (* module DBOps1 *)
END DBOps1. (* implementation module *)


(* CRC = 05456; 89 12 11 16 59 56 *)
