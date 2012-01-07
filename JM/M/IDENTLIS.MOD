IMPLEMENTATION MODULE IdentLists;
(*
Copyright (c) Delta Software, 1987-1996. All rights reserved.
System:			REPERTOIRE extension - jdm
Last Edit:  April 20, 1996 11:15 AM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 3

Description:	
  Set up and maintain a list of identifiers, each of which has a name,
  a typecode, flags, and a data area. Duplication of identifier value
  is not permitted. Null identifier or zero typecode are not permitted.
  Data areas for all identifiers of the same type should be the same size.

Revision History:
  May 22, 1987 - first draft
  May 25, 1987 - Case insensitivity for identifier names, via CAPstr(name);
  July 21, 1987 - use UseEMS in IdentInsert so identifier info won't be
    stored in EMS, so GetElmtAdr will produce defined results. TEMPORARY ***
  August 21, 1987 - insert dummy before LastSearch, to avoid bug in
    compiler 2.99e.
  September 4-5, 1987 - using new Hash module, and an internal list for
    each type defined, for IdentFindNext.
  September 24, 1987 - clean up per m2check.
  October 10-13, 1987 - change calls to Hash modules - new specifications.
  April 3, 1988 - use PMI short names, qualified, for Hash calls.
  February 26, 1990 - import M2Strings instead of Strings.
  March 11, 1990 - use VStorage.
  August 22, 1991 - insert at end, not beginning of list, so that
    normal list retrieval will be FIFO, not LIFO, for clarity.
    (To do this, make lists be doubly linked. Also streamlines deletion.)
    Qualify records with shorthand.
  April 20, 1996 - fix old bug in IdentDelete (which was never used);
    Wrong deallocation size.
*)
(* Logitech modules *)
FROM M2Strings IMPORT
  Assign, Length;
FROM SYSTEM IMPORT
  BYTE, ADDRESS, ADR, SIZE;

(* Repertoire modules *)
FROM LowLevel IMPORT
  Move, Fill;
FROM Numbers IMPORT
  Min;
FROM StrEdit IMPORT
  CAPstr;
FROM VStorage IMPORT DosAlloc, DosDealloc;

(* JDM modules *)
IMPORT Hash;

CONST
  HashTableLength = 50;

TYPE
  IdType  = ARRAY [0..20] OF CHAR;

  NodePtr = POINTER TO IdentNode;
  IdentNode =
    RECORD
      IDN :                  (* shorthand qualifier. *)
        RECORD
          id    : IdType;
          iFlags : IdentFlags;   (* user-defined flags. *)
          iType : IdentTypeCode; (* user-defined identifier type. *)
          pData : ADDRESS;       (* pointer to user data. *)
          size  : CARDINAL;      (* size of user data. *)
          next  : NodePtr;       (* forward link chain ends with NIL. *)
          prev  : NodePtr;       (* backward link chain is circular *)
        END; (* record  *)
    END ; (* record  *)

  TypeHeader =
    RECORD
      TPH :                  (* shorthand qualifier *)
        RECORD
          first, current : NodePtr;
        END; (* record  *)
    END ; (* record  *)
  TypeHeadPtr = POINTER TO TypeHeader;

  (* There is a separate doubly linked list for each type code. *)
  (* The following is the overall header which includes an array of *)
  (* headers for these lists. *)
  IdentListHeader =
    RECORD
      ILH :                  (* shorthand qualifier *)
        RECORD
          hash  : Hash.HashTable;
          types : ARRAY IdentTypeCode OF TypeHeadPtr; (* one elem per type. *)
          lastID : NodePtr;     (* last identifier accessed. *)
        END; (* record  *)
    END ; (* record  *)
  IdentList = POINTER TO IdentListHeader;


PROCEDURE IdentNew( VAR list : IdentList);                  (* out *)
  (* Must be called to set up a list before any other operations done. *)
  VAR
    i : CARDINAL;
BEGIN (* procedure IdentNew *)
  DosAlloc( list, SIZE(list^));
  WITH list^ DO              (* shorthand ILH *)
    Hash.Define( ILH.hash, HashTableLength, SIZE(NodePtr) );
    FOR i := 0 TO HIGH(ILH.types)  DO
      ILH.types[i] := NIL;
    END ; (* for i *)
    ILH.lastID := NIL;
  END ; (* with list *)
END IdentNew; (* procedure  *)

  
PROCEDURE  IdentDispose( VAR list : IdentList);             (* in/out *)
  (* disposes of all storage associated with list. *)
  VAR
    i : CARDINAL;
    typHeadPtr : TypeHeadPtr;
    nodePtr : NodePtr;
    nextPtr : NodePtr;
BEGIN (* procedure IdentDispose *)
  Hash.Dispose( list^.ILH.hash);
  FOR i := 0 TO HIGH(list^.ILH.types)  DO
    typHeadPtr := list^.ILH.types[i];
    IF typHeadPtr # NIL THEN
      nodePtr := typHeadPtr^.TPH.first;
      DosDealloc(typHeadPtr, SIZE(typHeadPtr^));
      WHILE nodePtr#NIL DO
        WITH nodePtr^ DO
          DosDealloc( IDN.pData, IDN.size);  (* get rid of the user data. *)
          nextPtr := IDN.next;
        END ; (* with nodePtr *)
        DosDealloc( nodePtr, SIZE( nodePtr^));  (* get rid of the node. *)
        nodePtr := nextPtr;
      END ; (* while nodePtr *)
    END ; (* if typHeadPtr *)
  END ; (* for i *)
  DosDealloc(list, SIZE(list^));
END IdentDispose; (* procedure  *)

PROCEDURE NormalizeID(     name     : ARRAY OF CHAR;        (* in *)
                       VAR id       : IdType);              (* out *)
  (* copies name to id, with zero filling on the right, so that Hash *)
  (* will be able to deal with the name consistently, taken as a whole. *)
BEGIN (* procedure NormalizeID *)
  CAPstr( name);
  (* zero pad id because hash takes the id as a whole. *)
  Fill( ADR(id), HIGH(id)+1, 0C);
  Move( ADR(name), ADR(id), Min( Length(name), HIGH(id)+1) );
END NormalizeID; (* procedure  *)

  
PROCEDURE IdentInsert( list     : IdentList;                (* in *)
                       name     : ARRAY OF CHAR;            (* in *)
                       typecode : IdentTypeCode;            (* in *)
                       flags    : IdentFlags;               (* in *)
                       data     : ARRAY OF BYTE);           (* in *)
  (* moves the data into the ident list. *)
  (* assumes that it did not exist before. *)
  (* puts the node pointer in the hash list, keyed by name (id). *)
  VAR
    typHeadPtr : TypeHeadPtr;
    newNodePtr : NodePtr;
    wasLast : NodePtr;
BEGIN (* procedure IdentInsert *)
  (* make new node, with user info in it. *)
  DosAlloc( newNodePtr, SIZE(newNodePtr^));
  WITH newNodePtr^ DO
    NormalizeID( name, IDN.id);
    IDN.iFlags := flags;
    IDN.iType  := typecode;
    IDN.size  := HIGH(data) + 1;
    IDN.next := NIL;
    DosAlloc( IDN.pData, IDN.size);
    Move( ADR(data), IDN.pData, IDN.size);
    Hash.Insert( list^.ILH.hash, IDN.id, newNodePtr);
  END ; (* with newNodePtr *)
  (* Get or create pointer to head of existing list for this type. *)
  typHeadPtr := list^.ILH.types[typecode];
  IF typHeadPtr = NIL THEN
    (* list for this type does not yet exist, so create a header for it. *)
    DosAlloc(typHeadPtr, SIZE(typHeadPtr^));
    list^.ILH.types[typecode] := typHeadPtr;
    typHeadPtr^.TPH.first := NIL;
  END ; (* if typHeadPtr *)
  (* Now the type header exists; update it, and insert the new node at end. *)
  (* There are 4 links to make:
      from header.current to new node
      if was empty
        from header.first to new node
      else
        from previous end node down to new node
        from new node back to prev end node.
      endif
      from first node back to new node ( NB: first is self if was empty)
         (note this is how we find last node: previous to first node.)
  *)
  WITH typHeadPtr^ DO
    TPH.current := newNodePtr;
    IF TPH.first = NIL THEN
      TPH.first := newNodePtr;
    ELSE
      wasLast := TPH.first^.IDN.prev;
      wasLast^.IDN.next := newNodePtr;
      newNodePtr^.IDN.prev := wasLast;
    END; (* if TPH.first *)
    TPH.first^.IDN.prev := newNodePtr;
  END ; (* with typHeadPtr *)
  list^.ILH.lastID := newNodePtr;   (* corresponds to current *)
END IdentInsert; (* procedure  *)


PROCEDURE IdentFind( list     : IdentList;                  (* in *)
                    name      : ARRAY OF CHAR;              (* in *)
                    VAR type  : IdentTypeCode;              (* out *)
                    VAR flags : IdentFlags);                (* out *)
  (* returns type code and flags; 0 type if not found *)
  (* Side effect: list^.ILH.lastID is set to point to identifier node found. *)
  VAR
    id : IdType;
    nodePtr : NodePtr;
BEGIN (* procedure IdentFind *)
  NormalizeID( name, id);
  WITH list^ DO              (* shorthand ILH *)
    IF Hash.KeyFind( ILH.hash, id) THEN
      Hash.GetData(  ILH.hash, nodePtr);
      ILH.lastID := nodePtr;
      WITH nodePtr^ DO
        type  := IDN.iType;
        flags := IDN.iFlags;
      END ; (* with nodePtr *)
    ELSE
      type := 0;
      ILH.lastID := NIL;
    END ; (* if Hash.KeyFind *)
    
  END ; (* with list *)
END IdentFind; (* procedure  *)


PROCEDURE IdentFindNext( list         : IdentList;          (* in *)
                         type         : IdentTypeCode;      (* in *)
                         fromStart    : BOOLEAN;            (* in *)
                         VAR flags    : IdentFlags;         (* out *)
                         VAR name     : ARRAY OF CHAR)      (* out *)
                       : BOOLEAN;                 (* out - found/not found *)
  (* If "fromStart", then search will start at beginning of list. *)
  (* Otherwise, will start where the last search left off. *)
  (* Looks for element of specified type, returns FALSE if no more found. *)
  (* Side effect: list^.ILH.lastID is set to point to identifier node found. *)
  VAR
    typHeadPtr : TypeHeadPtr;
BEGIN (* procedure IdentFindNext *)
  typHeadPtr := list^.ILH.types[type];
  IF typHeadPtr # NIL  THEN
    (* there have been identifiers of this type: *)
    WITH typHeadPtr^ DO
      IF fromStart THEN
        (* return first identifier, if any. *)
        TPH.current := TPH.first;
      ELSIF TPH.current # NIL THEN
        TPH.current := TPH.current^.IDN.next;
      END ; (* if fromStart *)
      IF TPH.current # NIL THEN
        WITH TPH.current^ DO
          flags := IDN.iFlags;
          Assign( IDN.id, name);
        END ; (* with TPH.current *)
        list^.ILH.lastID := TPH.current;
        RETURN TRUE;
      END ; (* if TPH.current *)
    END ; (* with typHeadPtr *)
  END ; (* if typHeadPtr *)
  (* either no identifiers of this type exist, or no more are in list. *)
  list^.ILH.lastID := NIL;
  RETURN FALSE;
END IdentFindNext; (* procedure  *)


PROCEDURE IdentGet( list      : IdentList;                  (* in *)
                    size      : CARDINAL;                   (* in *)
                    VAR point : ADDRESS);                   (* out *)
  (* returns element that IdentFind or IdentFindNext just found.  *)
  (* Size must match size of element in list. *)
BEGIN (* procedure IdentGet *)
  WITH list^ DO              (* shorthand ILH *)
    IF (ILH.lastID=NIL) OR (ILH.lastID^.IDN.size # size) THEN
      HALT;
    END ;
    point := ILH.lastID^.IDN.pData;
  END ; (* with list *)
END IdentGet; (* procedure  *)


PROCEDURE IdentNewData( list  : IdentList;                  (* in *)
                        flags : IdentFlags;                 (* in *)
                        data  : ARRAY OF BYTE);             (* in *)
  (* set the flags and data for the element just found. *)  
  VAR
    newSize    : CARDINAL;
BEGIN (* procedure IdentNewData *)
  WITH list^ DO              (* shorthand ILH *)
    IF ILH.lastID=NIL THEN
      HALT;
    END ; 
    WITH ILH.lastID^ DO
      IDN.iFlags := flags;  
      newSize := HIGH(data) + 1;
      IF newSize # IDN.size THEN
        DosDealloc( IDN.pData, IDN.size);
        DosAlloc( IDN.pData, newSize);
      END ; (* if size *)
      Move( ADR(data), IDN.pData, newSize);
    END ; (* with ILH.lastID *)
  END ; (* with list *)
END IdentNewData; (* procedure  *)


PROCEDURE IdentNewFlags( list  : IdentList;                 (* in *)
                         flags : IdentFlags);               (* in *)
  (* set the flags for the element just found. *)
BEGIN (* procedure IdentNewFlags *)
  WITH list^ DO              (* shorthand ILH *)
    IF ILH.lastID=NIL THEN
      HALT;
    END ; 
    ILH.lastID^.IDN.iFlags := flags;  
  END ; (* with list *)
END IdentNewFlags; (* procedure  *)


PROCEDURE IdentDelete( list : IdentList);                   (* in *)
  (* Deletes element that IdentFind or IdentFindNext just found, *)
  (* or that IdentGet just got. *)
  VAR
    thisNode, prevNode, nextNode : NodePtr;
BEGIN (* procedure IdentDelete *)
  WITH list^ DO              (* shorthand ILH *)
    thisNode := ILH.lastID;
    IF thisNode = NIL THEN
      RETURN;
    END; 
    WITH thisNode^ DO
      nextNode := IDN.next;
      prevNode := IDN.prev;
      IF NOT Hash.KeyFind( ILH.hash, IDN.id) THEN
        HALT;                (* corrupted hash table or ID list. *)
      END ; (* if NOT *)
      Hash.Delete( ILH.hash);
      DosDealloc( IDN.pData, IDN.size); (* user data storage area. *)
      WITH ILH.types[IDN.iType]^ DO      (* shorthand TPH *)
        (* Unlink the current node (victim) from the linked list. *)
        IF nextNode # NIL THEN
          (* Victim has a successor, which gets victim's predecessor *)
          nextNode^.IDN.prev := prevNode;
        ELSE
          (* Victim has no successor, so first node gets victim's predecessor *)
          TPH.first^.IDN.prev := prevNode;
        END; (* if nextNode *)
        IF thisNode # TPH.first THEN
          (* Victim has a predecessor, which gets victim's successor *)
          prevNode^.IDN.next := nextNode;
        ELSE
          (* Victim is first node, so its successor becomes first. *)
          TPH.first := nextNode;
        END; (* if thisNode *)
        DosDealloc( thisNode, SIZE(thisNode^));

        TPH.current := TPH.first;
        ILH.lastID  := TPH.current;
      END; (* with ILH.types *)
    END; (* with thisNode^ *)
  END ; (* with list *)
END IdentDelete; (* procedure  *)

END  IdentLists. (* implementation module *)
(* CRC = 03145; 96 04 20 11 15 26 *)
