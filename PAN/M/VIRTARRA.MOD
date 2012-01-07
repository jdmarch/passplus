IMPLEMENTATION MODULE VirtArrays;
(*
System:     Repertoire extension
Last Edit:  December 12, 1992 11:13 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Generic Virtual Arrays with storage to mailbox: GenLists implementation, only
  efficient for arrays with relatively few entries: either sparse or small.

Revision History:
  November 12, 1992 - new
  December 9-12, 1992 - add procs MaxIndex, PutAdr, GetAdr.
*)
FROM SYSTEM IMPORT BYTE, SIZE, ADDRESS, ADR;
IMPORT GenLists, VStorage, LowLevel;
IMPORT MailBox2;

TYPE
  VirtualArray = GenLists.GenList;
  IndexEntry = CARDINAL;
CONST
  IndexEntrySize = SIZE(IndexEntry);
  MaxEntries =  0FFE0h DIV IndexEntrySize; (**** IMPLEMENTATION-DEPENDENT *)
  IndexPosition = 1;
  DummyTypeCode = 0;
TYPE
  IndexPointer = POINTER TO ARRAY [0..MaxEntries-1] OF IndexEntry;

PROCEDURE New( VAR v : VirtualArray; maxIndex : CARDINAL);
  (* maxIndex is the largest permitted index for this virtual array. *)
  VAR
    maxEntry : CARDINAL;
    pIndex : IndexPointer;
    indexSize : CARDINAL;
BEGIN (* procedure New *)
  maxEntry := maxIndex + 1;
  IF maxEntry > MaxEntries THEN
    HALT;
  END; (* if maxEntry *)
  indexSize := maxEntry * IndexEntrySize;
  VStorage.DosAlloc( pIndex, indexSize);
  LowLevel.FillWord( pIndex, maxEntry, 0);
  GenLists.NewList( v);
  GenLists.ListInsertAdr( pIndex, indexSize, DummyTypeCode, v, IndexPosition);
  VStorage.DosDealloc( pIndex, indexSize);
END New; (* procedure *)

  
PROCEDURE Dispose( VAR v : VirtualArray);
BEGIN (* procedure Dispose *)
  GenLists.DisposeList( v);
END Dispose; (* procedure *)


PROCEDURE GetIndexInfo
          (     v            : VirtualArray;     (* in *)
            VAR maxIndex     : CARDINAL;         (* out: max index allowed *)
            VAR pIndex       : IndexPointer      (* out: points to index *)
          );
  (* internal; get virtual array index info. *)
  VAR
    indexSize : CARDINAL;
    dumType : CARDINAL;
BEGIN (* procedure GetIndexInfo *)
  GenLists.GetElmtAdr( v, IndexPosition, pIndex, indexSize, dumType);
  maxIndex := indexSize DIV IndexEntrySize - 1;
END GetIndexInfo; (* procedure *)


PROCEDURE MaxIndex( v : VirtualArray) : CARDINAL;
  (* returns the largest permitted index for this virtual array. *)
  VAR
    maxIndex : CARDINAL;
    pIndex   : IndexPointer;
BEGIN (* procedure MaxIndex *)
  GetIndexInfo( v, maxIndex, pIndex);
  RETURN maxIndex;
END MaxIndex; (* procedure *)


PROCEDURE GetElemNum
          (     v            : VirtualArray;
                inx          : CARDINAL;         (* in: check for this index *)
            VAR spot         : CARDINAL;         (* out: list spot if any. *)
            VAR pIndex       : IndexPointer      (* out: points to index *)
          )                  : BOOLEAN;
  (* internal; return element number in list of this item if any. *)
  (* Also returns a very fragile pointer to the index. *)
  VAR
    maxIndex : CARDINAL;
BEGIN (* procedure GetElemNum *)
  GetIndexInfo( v, maxIndex, pIndex);
  IF inx > maxIndex THEN
    HALT;
  END; (* if inx *)
  spot := pIndex^[inx];
  IF spot > maxIndex+(IndexPosition+1) THEN
    HALT
  END;
  RETURN (spot # 0)
END GetElemNum; (* procedure *)


PROCEDURE PutAdr( v : VirtualArray; inx : CARDINAL;
                  adr : ADDRESS; size : CARDINAL);
  (* Copies array element from specified address/size. *)
  (* The address can be in EMS only if it is locked and is the only lock. *)
  (* The data will be unchanged. *)
  VAR
    spot : CARDINAL;
    pIndex : IndexPointer;
    maxIndex : CARDINAL;
BEGIN (* procedure PutAdr *)
  IF GetElemNum( v, inx, spot, pIndex) THEN
    GenLists.ListReplaceAdr( adr, size, DummyTypeCode, v, spot);
  ELSE
    spot := GenLists.ListLength( v) + 1;
    GenLists.ListInsertAdr( adr, size, DummyTypeCode, v, spot);
    GetIndexInfo( v, maxIndex, pIndex); (* because pIndex may have changed *)
    pIndex^[inx] := spot;
  END; (* if GetElemNum *)
END PutAdr; (* procedure *)

  
PROCEDURE Put( v : VirtualArray; inx : CARDINAL; VAR data : ARRAY OF BYTE);
BEGIN (* procedure Put *)
  PutAdr( v, inx, ADR(data), SIZE(data));
END Put; (* procedure *)


PROCEDURE GetAdr( v : VirtualArray; inx : CARDINAL; 
                  VAR adr : ADDRESS; VAR size : CARDINAL) : BOOLEAN;
  (* Sets adr and size to the actual array element. *)
  (* The address is fragile; it is not locked, and ANY EMS activity may *)
  (* make it invalid. The address may be used to modify the element. *)
  (* Returns false if element not found. *)
  VAR
    spot : CARDINAL;
    dumType : CARDINAL;
    pIndex : IndexPointer;
BEGIN (* procedure GetAdr *)
  IF GetElemNum( v, inx, spot, pIndex) THEN
    GenLists.GetElmtAdr( v, spot, adr, size, dumType);
    RETURN TRUE;
  END; (* if GetElemNum *)
  RETURN FALSE;
END GetAdr; (* procedure *)


PROCEDURE Get( v : VirtualArray; inx : CARDINAL; VAR data : ARRAY OF BYTE)
        : BOOLEAN;
  (* Returns false if element not found or wrong size. *)
  VAR
    size : CARDINAL;
    adr  : ADDRESS;
BEGIN (* procedure Get *)
  IF GetAdr( v, inx, adr, size) AND (size = SIZE(data)) THEN
    LowLevel.Move( adr, ADR(data), size);
    RETURN TRUE;
  END; (* if GetAdr *)
  RETURN FALSE;
END Get; (* procedure *)


PROCEDURE MailBoxSave( name : ARRAY OF CHAR; VAR v : VirtualArray);
  (* includes Dispose. *)
BEGIN (* procedure MailBoxSave *)
  MailBox2.PutList( name, v);
END MailBoxSave; (* procedure *)


PROCEDURE MailBoxRestore( name : ARRAY OF CHAR; VAR v : VirtualArray
                        ) : BOOLEAN;
  (* includes New. *)
BEGIN (* procedure MailBoxRestore *)
  RETURN MailBox2.GetList( name, v);
END MailBoxRestore; (* procedure *)


END VirtArrays. (* implementation module *)
(* CRC = 17063; 92 12 12 11 13 48 *)

