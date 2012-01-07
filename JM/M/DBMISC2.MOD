IMPLEMENTATION MODULE DBMisc2;
(*
Copyright (c) Delta Software, 1987-1993. All rights reserved.
System:      Extension to MODBASE
Last Edit:   November 12, 1993 10:28 PM 
Author:      Jonathan March
Language:    Logitech Modula-2/86 Version 2

Description:	
  Dbase access procs that require indexed files.

Revision History:
  November 12, 1993 - extracted from DBMisc.  

*)

FROM SYSTEM IMPORT ADDRESS;
FROM DBMisc IMPORT PDBF;
IMPORT DBIndxes, M2Strings, StrConv;
IMPORT Environ2, FileModes;

CONST
  DBXExtension = "NDX"; (* database index file extension. *)


PROCEDURE GetPrevIndexValue
          (    dbIndex       : PDBX;             (* in - index to database *)
               searchStr     : ARRAY OF CHAR;    (* in - look for this *)
           VAR prevKey       : ARRAY OF CHAR     (* out - result *)
          ) : BOOLEAN;
  (* Looks up the searchStr using index dbIndex. *)
  (* dbIndex must be open when the proc. is called. *)
  (* Returns TRUE with the prevKey set to the previous to searchStr *)
  (* if searchStr was found; FALSE if searchStr was first rec or not found *)
  VAR
    found : BOOLEAN;
    recno : LONGINT;
BEGIN (* procedure GetPrevIndexValue *)
  DBIndxes.FindPositionCh( dbIndex, searchStr, found );
  (* now look for previous key *)
  IF NOT DBIndxes.PrevRecord( dbIndex, recno ) THEN
    prevKey[0] := 0C;
    RETURN FALSE;
  ELSE
    DBIndxes.CurrentKeyCh( dbIndex, prevKey );  
  END; (* if NOT *)
  RETURN TRUE;
END GetPrevIndexValue; (* procedure *)




PROCEDURE NewDBIndex
          ( VAR dbx          : PDBX;             (* out - inx header ptr *)
                DBFEnviron   : ARRAY OF CHAR;    (* in - path env. var *)
                fname        : ARRAY OF CHAR;    (* in - filename *)
                dbp          : PDBF;             (* in - index of this file *)
                keyField     : CARDINAL;         (* in - primary key. *)
                access       : FileModes.FileMode (* in - file access mode *)
          )                  : BOOLEAN;          (* out - success/failure. *)
  (* **** Does not use the DBFEnviron parameter; should be removed. **** *)
  (* Creates (if necessary) and opens an index file for this db file. *)
  (* Uses only path information that is already in fname. If the existing *)
  (* index file is older than the dbase file, it will be rebuilt. *)
  (* NOTE: fname MUST NOT have drive and path info in it now. *)
    (* How many nodes? This is a complex question, and one that should
       receive some input from the client module. However, for now we
       make do with the following (NB each node is 512 bytes, of which
       8 bytes are overhead, and the rest are entries. If the keys
       are numeric, then entries are 16 bytes, so 31 entries per node.
       If the keys are character, then the entries are 9+length, rounded
       up to even length. So for a 5-character key, they are 14 long, so
       36 per node. I do not make use of this in a flexible way yet.
    *)
  CONST
    EntriesPerNode = 36; (**** Est; could be calculated using param keyField *)
    MaxNumNodes = 10;
    NumRecsForMaxNumNodes = EntriesPerNode * (MaxNumNodes-1);
  VAR
    fullFile    : ARRAY [0..100] OF CHAR;
    numNodes    : CARDINAL;

  PROCEDURE OpenWithMode() : BOOLEAN;
    VAR
      ok : BOOLEAN;
  BEGIN (* procedure OpenWithMode *)
    FileModes.SetMode( access);
    ok := DBIndxes.OpenIndex( dbx);
    FileModes.RestoreMode;
    RETURN ok;
  END OpenWithMode; (* procedure *)

BEGIN (* procedure NewDBIndex *)
  IF (dbp # NIL) AND dbp^.open THEN
    IF dbp^.numofrecords >= VAL(LONGINT, NumRecsForMaxNumNodes) THEN
      numNodes := MaxNumNodes;
    ELSE
      numNodes := VAL(CARDINAL, dbp^.numofrecords) DIV EntriesPerNode + 1;
    END; (* if dbp^.numofrecords *)
    M2Strings.Assign( fname, fullFile);
    Environ2.DefaultExtension( fullFile, DBXExtension);
    DBIndxes.InitIndex( fullFile, dbx, dbp^, numNodes, TRUE);
    IF OpenWithMode() AND
       (Environ2.CompareFileTimes( DBIndxes.FileHandle(dbx), dbp^.fileID) >= 0)
    THEN
      RETURN TRUE;
    END; (* if OpenIndex *)
    (* Index file is either absent or out of date, so must be rebuilt. *)
    (* No matter what access was requested, clearly write access needed now *)
    FileModes.SetMode( FileModes.RWAccess + FileModes.ShareNone);
    DBIndxes.CloseIndex( dbx);       (* does nothing if not open *)
    DBIndxes.BuildIndex( dbx, dbp^, dbp^.fieldlist^[keyField].name );
    FileModes.RestoreMode;
    RETURN OpenWithMode();
  END; (* if dbp *)
  RETURN FALSE;
END NewDBIndex; (* procedure *)


PROCEDURE DisposeDBIndex( VAR dbx : PDBX);       (* in/out - returned NIL *)
BEGIN (* procedure DisposeDBIndex *)
  IF ADDRESS(dbx) # NIL THEN
    DBIndxes.CloseIndex( dbx);
    DBIndxes.DisposeIndex( dbx);
  END; (* if dbx *)
END DisposeDBIndex; (* procedure *)


PROCEDURE FindCardinalPosition
          (     inx          : PDBX;             (* in^out - database index *)
                key          : CARDINAL;         (* in - value to look for *)
            VAR recno        : LONGINT           (* out - rec pos in DBF *)
          )                  : BOOLEAN;          (* out - found in index? *)
  (* the index already has been opened. Search it for a record whose key *)
  (* is the string value of the cardinal key. *)
  VAR
    string : ARRAY [0..5] OF CHAR;
    found  : BOOLEAN;
BEGIN (* procedure FindCardinalPosition *)
  StrConv.CardinalToStr( key, 5, string);
  DBIndxes.FindPositionN( inx, string, found);
  IF found THEN
    recno := DBIndxes.CurrentRec(inx);
  END; (* if found *)
  RETURN found;
END FindCardinalPosition; (* procedure *)

END  DBMisc2. (* implementation module *)
(* CRC = 38134; 93 11 12 22 28 08 *)
