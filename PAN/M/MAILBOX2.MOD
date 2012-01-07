IMPLEMENTATION MODULE MailBox2;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     Repertoire supplement
Last Edit:  February 25, 1995 7:03 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Extension of module MailBox. 

Revision History:
  August 30, 1990 - new
  September 18, 1990 - in GetBLock remove maxSize param; make size be input.
    New Put/GetManyBlocks; use these in Put/GetBlock now.
  March 20, 1991 - adapt Put/GetManyBlocks to accept empty/NIL params.
  November 12, 1992 - add PutList, GetList.
  October 6, 1993 - should not DisposeList ("just in case") at beginning
    of GetList. 
  February 25, 1995 - add PutFixed and GetFixed, same as Put/GetBlock with
    data of fixed size.
*)
FROM SYSTEM IMPORT ADDRESS, ADR, BYTE, SIZE;
IMPORT GenLists, LowLevel, Numbers, VStorage, MailBox;

CONST
  MailBoxBlockCode    = 30692;  (* arbitrary cardinal *)
  MailBoxNilBlockCode = 30693;  (* arbitrary cardinal *)
  DummyNilBlockSize = 1;


PROCEDURE PutBlock
          (     name         : ARRAY OF CHAR;    (* name of msg *)
                addr         : ADDRESS;          (* location of data block *)
                size         : CARDINAL          (* # bytes in data block *)
          );
  (* Using routines in MailBox: does Lookup, Put, and Release of a named *)
  (* message whose only content is a single block of data. *)
  (* Note; this is a bit inefficient; overall, we make a list unnecessarily. *)
  VAR
    arAdd    : ARRAY [0..0] OF ADDRESS;
    arSiz    : ARRAY [0..0] OF CARDINAL;
BEGIN (* procedure PutBlock *)
  arAdd[0] := addr;
  arSiz[0] := size;
  PutManyBlocks( name, 1, arAdd, arSiz);
END PutBlock; (* procedure *)



PROCEDURE GetBlock
          (     name         : ARRAY OF CHAR;    (* name of msg *)
                addr         : ADDRESS;          (* addr to put data block *)
                size         : CARDINAL          (* data block size *)
          )                  : BOOLEAN;          (* out - found and gotten *)
  (* Opposite of PutBlock; read a block of data which is the only *)
  (* element in the list whose message name is given. *)
  (* The block must exist and be of the specified size, or returns FALSE. *)
  (* Note; this is a bit inefficient; overall, we make a list unnecessarily. *)
  VAR
    ok : BOOLEAN;
    arAdd    : ARRAY [0..0] OF ADDRESS;
    arSiz    : ARRAY [0..0] OF CARDINAL;
    nBlocks  : CARDINAL;
BEGIN (* procedure GetBlock *)
  ok := FALSE;
  IF GetManyBlocks( name, nBlocks, arAdd, arSiz) THEN
    (* we don't need to check nBlocks because if we are here, it will be 1, *)
    (* because empty or oversize lists cause GetManyBlocks return FALSE. *)
    IF arSiz[0]=size THEN
      LowLevel.Move( arAdd[0], addr, size);
      ok := TRUE;
    END; (* if arSiz *)
    VStorage.DosDealloc( arAdd[0], arSiz[0]);
  END; (* if GetManyBlocks *)
  RETURN ok;
END GetBlock; (* procedure *)



PROCEDURE PutManyBlocks
          (     name         : ARRAY OF CHAR;    (* name of msg *)
                nBlocks      : CARDINAL;         (* # blocks in msg *)
                ptr          : ARRAY OF ADDRESS; (* ptr to each block *)
                size         : ARRAY OF CARDINAL (* size of each block *)
          );
  (* Using routines in MailBox: does Lookup, Put, and Release of a named *)
  (* message whose content is several blocks of data. *)
  (* Size can be zero (in which case ptr is ignored.) *)
  VAR
    list    : GenLists.GenList;
    i, sz   : CARDINAL;
BEGIN (* procedure PutManyBlocks *)
  GenLists.NewList( list);
  FOR i := 1 TO nBlocks DO
    sz := size[i-1];
    IF sz # 0 THEN
      GenLists.ListInsertAdr( ptr[i-1], sz, MailBoxBlockCode, list, i);
    ELSE
      (* No block; insert a tiny dummy element, type-coded differently. *)
      GenLists.ListInsertAdr( ADR(sz), DummyNilBlockSize,
                              MailBoxNilBlockCode, list, i);
    END; (* if sz *)
  END; (* for i *)
  PutList( name, list);
END PutManyBlocks; (* procedure *)



PROCEDURE GetManyBlocks
          (     name         : ARRAY OF CHAR;    (* name of msg *)
            VAR nBlocks      : CARDINAL;         (* out - # blocks in msg *)
            VAR ptr          : ARRAY OF ADDRESS; (* out - ptr to each block *)
            VAR size         : ARRAY OF CARDINAL (* out - size of each block *)
          )                  : BOOLEAN;          (* out - found and got. *)
  (* Get the blocks of data which were saved by PutManyBlocks under the *)
  (* specified name. Storage is actually allocated for the blocks, and their *)
  (* addresses and sizes are passed back via the arrays ptr and size, each of *)
  (* which must must be large enough to hold all this info. If they are not, *)
  (* or if the message is not found, returns false. Then other output params *)
  (* are undefined. *)
  (* If a returned size is zero, then the matching pointer will be NIL. *)
  (* See PutManyBlocks. *)
  VAR
    ok : BOOLEAN;
    list    : GenLists.GenList;
    typeCode : CARDINAL;
    tempAddr, newPtr : ADDRESS;
    tempSize : CARDINAL;
    maxBlocks: CARDINAL;
    i, j     : CARDINAL;
BEGIN (* procedure GetManyBlocks *)
  ok := FALSE;
  maxBlocks := Numbers.Max(HIGH(ptr), HIGH(size)) + 1;
  IF MailBox.Lookup( name) THEN
    MailBox.Get( list);    (* creates list. Later, disposes it automatically. *)
    nBlocks := GenLists.ListLength( list);
    IF nBlocks <= maxBlocks THEN
      FOR i := 1 TO nBlocks DO
        GenLists.GetElmtAdr( list, i, tempAddr, tempSize, typeCode);
        IF typeCode = MailBoxBlockCode THEN
          VStorage.DosAlloc( newPtr, tempSize);
          LowLevel.Move( tempAddr, newPtr, tempSize);
        ELSIF (typeCode = MailBoxNilBlockCode) AND (tempSize=DummyNilBlockSize)
        THEN
          tempSize := 0;
          newPtr   := NIL;
        ELSE
          (* bad list contents; dispose of memory already allocated. *)
          FOR j := 1 TO i-1 DO
            tempSize := size[j-1];
            IF tempSize # 0 THEN
              VStorage.DosDealloc( ptr[j-1], tempSize);
            END; (* if tempSize *)
          END; (* for j *)
          MailBox.Release;
          RETURN FALSE;
        END; (* if size *)
        ptr[i-1]  := newPtr;
        size[i-1] := tempSize;
        ok := TRUE;
      END; (* for i *)
    END; (* if nBlocks *)
  END; (* if MailBox.Locate *)
  MailBox.Release;
  RETURN ok;
END GetManyBlocks; (* procedure *)


PROCEDURE PutList
          (     name         : ARRAY OF CHAR;    (* name of msg *)
            VAR list         : GenLists.GenList  (* in - source ; out - NIL *)
          );
  (* Using routines in MailBox: does Lookup, Put, and Release of a named *)
  (* list. List is NIL on return. *)
  VAR
    dumbool : BOOLEAN;
BEGIN (* procedure PutList *)
  dumbool := MailBox.Lookup( name);
  MailBox.Put( list);  (* note: this absorbs list, so we can't Dispose. *)
  MailBox.Release;
  GenLists.NilList( list);
END PutList; (* procedure *)


PROCEDURE GetList
          (     name         : ARRAY OF CHAR;    (* name of msg *)
            VAR list         : GenLists.GenList  (* out - destination *)
          )                  : BOOLEAN;          (* out - found and got. *)
  (* Get the list which was saved by PutList under the specified name. *)
  (* Returns false if not found. list should be uninitialized before call. *)
  VAR
    templist : GenLists.GenList;
BEGIN (* procedure GetList *)
  IF NOT MailBox.Lookup( name) THEN
    RETURN FALSE;
  END; (* if NOT *)
  MailBox.Get( templist); (* creates list which is still internal mailbox *)
  GenLists.CopyList( templist, list);
  MailBox.Release;           (* causes templist to be disposed of. *)
  RETURN TRUE;
END GetList; (* procedure *)


PROCEDURE PutFixed( name : ARRAY OF CHAR; VAR data : ARRAY OF BYTE);
  (* Same as PutBlock, when size of data is fixed. *)
BEGIN
  PutBlock( name, ADR(data), SIZE(data));
END PutFixed;


PROCEDURE GetFixed( name : ARRAY OF CHAR; VAR data : ARRAY OF BYTE) : BOOLEAN;
  (* Same as GetBlock, when size of data is fixed. *)
BEGIN
  RETURN GetBlock( name, ADR(data), SIZE(data));
END GetFixed;

  
END MailBox2. (* implementation module *)
(* CRC = 60515; 95 02 25 07 03 36 *)
