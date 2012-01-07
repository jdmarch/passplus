(*Start of JPI directives :
(*$D DATA*)
(*$M ModBase*)
  End of JPI directives*)
IMPLEMENTATION MODULE DBIndxes;
(* May 21, 1990 - JDM/MBC.    Capitalize key in FindPositionCh, AddRecord.
   January 27, 1991 - rcvd from JMcM: db3 compat changes, and bug fix
     in FindPositionR. JDM streamline this bug fix.
   February 7, 1991 - speed up streamline normal case.
   March 16, 1991 - jdm - add proc FileHandle so user program
    can get info about the file from dos.
   April 15, 1991 - jdm - Don't update index when no changes have happened.
   August 18, 1991 - jdm - in BuildCompIndex, make indexing buffer size
    be 16000 not 32000 bytes, prevent failure when fragmented; but slower.
   November 23, 1992 - make IndexRec smaller by making HeaderNode smaller
    by storing KeyExpression in EMS instead of DOS memory.
   November 25, 1992 - Removing the ability to do automatic updating of
    indexes; not sure it was coded correctly in Modbase, and I'm not using it.
    Consequently, don't import ModBase3.SetCurrToDBBuffer,SetCurrToDBCur,
    and eliminate procs UpdateUnique, AddToUpdateList, UpdateDBIndxes.
    Note that since ModBase3.SetCurrToDBBuffer & SetCurrToDBCur have been
    eliminated, I bring them here (commented out) for reminder if we
    want to reinstate them in the future.
    In this case, note that the vars used by these procs, 
    namely SavePtr and readingbuffer, were not used
    anywhere else so were eliminated from the dbase alias record in
    ModBase3.DEF, and would need to be replaced below by local vars.
    Similarly, alias.appending was eliminated.

   **** Would like to put more (e.g. index nodes) into EMS, but too tricky
   ***  for now.
 *
 *  ModBase
 *  Release 2.2
 *  (c) Copyright 1986 - 1990 Donald G. Fletcher
 *  (c) Copyright 1986 - 1990 PMI
     Portions Copyright 1988 - 1990 John McMonagle
 *  P.O.Box 82897
 *  Portland, Oregon  97282
 *  All Rights Reserved
 *)


(*
  - DBIndex
  - Bug in CloseIndex fixed April 2, 1987
  - DeleteEntry rewritten April 2, 1987
  - CloseIndex does not write its rootnode unless ndx^.open is TRUE
  - Most FOR loops have been rewritten to use Move or ShiftArrayRight
  - September 14, 1987 - Rewritten with LONGINT for Logitech 3.0

*)
(*Logitech modules*)
FROM SYSTEM IMPORT ADR,ADDRESS,SIZE,BYTE;
FROM M2Strings IMPORT Assign,CompareStr, Copy,Length,Concat;
(*PMI modules*)
FROM LowLevel IMPORT Move, Fill, ShiftArrayRight,Address8086;
IMPORT StringIO; (*from Repertoire*)
IMPORT FileIO;   (*from Repertoire*)
FROM Numbers IMPORT Max;
FROM StrEdit IMPORT CrunchBlanks,CAPstr,Append;
FROM PosUtils IMPORT Equal;
FROM NumTypes IMPORT Real8;
(*ModBase modules*)
FROM ErrorManager IMPORT WARN;
FROM StrConv IMPORT StrToReal;
IMPORT VStorage;
FROM ModBase3 IMPORT DBFile, ReadDBRec,  GetField, SetDBBuffer, OpenDBF;
IMPORT DBRelate;

(*   IMPORT ChkInd;   *)
(*key numbering convention node[0] contains the number of keys but
  getkey etc. the first one is 1 not 0. *)

  PROCEDURE DEALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
  BEGIN
    VStorage.DosDealloc(loc,size);
  END DEALLOCATE;

  PROCEDURE ALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
  BEGIN
    VStorage.DosAlloc(loc,size);
  END ALLOCATE;

CONST
  FirstKey = 0;  (* the number of the first key in a node *)
  MaxReal=(*  MAX(Real8)*) 1.79E+308;
  MaxKey = 128;
  RecNumLen = 4;
  NodeSize = 512;
  IndexNameLength = 80;
  MaxField = 128;
  MaxDepth = 24;
  FirstNode = 0;
  RootNodePtrPos = 4;
  NextFreeNodePtrPos = 8;
  KeyLenPos = 12;
  KeyEntPos = 14;
  KeyTypePos = 22;
  KeyExpPos = 24;
  DepthPosition = 256;
  InitCode  =56317;

TYPE
  (* jdm 11/92 remove KeyExpression to save space (but see below): *)
  HeaderNodeType=
    RECORD
      rootptr,
      nextfreenode,
      FreeList   :LONGINT;
      keylength,
      keyspernode:CARDINAL;
      NumType,fill:BOOLEAN;
      entrylength:CARDINAL;
      Multi,CRC:BYTE;
      fill2:CARDINAL;
    END (* record *);

  (* But must keep the following to write to disk, for dbase compatibility: *)
  KeyExpressionType =
    RECORD
      ke : ARRAY[0..487] OF CHAR;
    END; (* record  *)
  KeyExpressionPtr  = POINTER TO KeyExpressionType;
  DiskHeaderNodeType = 
    RECORD
      vars   : HeaderNodeType;
      keyExp : KeyExpressionType;
    END; (* record  *)


  NodeType = ARRAY [0..NodeSize-1] OF CHAR;

  IndexBuffer = POINTER TO NodeBuffType;
  NodeBuffType =
    RECORD
      node: NodeType;
    (*  clean:CARDINAL; diag to test for overwriting node *)
      number: LONGINT;
      next, prev: IndexBuffer;
      Lock,NeedToWrite:BOOLEAN;
    END;

  KeyPosType = RECORD
    buffer:  IndexBuffer ;
    keynum : CARDINAL;
  END;

  Route = ARRAY [0..MaxDepth] OF KeyPosType;

  EntryType =
    RECORD
      lowernode: LONGINT;
      recordnum: LONGINT;
      value    : ARRAY [0..MaxKey] OF CHAR;
    END;
  KeyPointer=POINTER TO EntryType;
  RealEntry =
    RECORD
      lowernode: LONGINT;
      recordnum: LONGINT;
      key:Real8;
    END;
  RealKeyPointer=POINTER TO RealEntry;

  DBIndex= POINTER TO IndexRec;
  IndexRec =
    RECORD
      name: ARRAY [1..IndexNameLength] OF CHAR;
      f: CARDINAL; (* this is the file handle *)
      open: BOOLEAN;
      Safety: BOOLEAN;
      fileChanged : BOOLEAN;                     (* jdm *)
      KeyNumber,
      depth,
      Init:CARDINAL;
      alias:POINTER TO DBFile;
      Header:HeaderNodeType;
      keyExpPtr : KeyExpressionPtr;  (* jdm. = NIL if not changed. *)
      KeyProc  :KeyProcedure;
      posarray: Route;
      CASE :BOOLEAN OF
        TRUE: currentkey: EntryType;|
        FALSE: numkey    : RealEntry;
      END;
    first, last: IndexBuffer;
    currsize: CARDINAL;
    buffsize: CARDINAL;
    (* number of Nodes in Buffer *)
    UpdateList:DBIndex;(* consider having list in seperate record
          so that Index can be updated from more than one DBF *)
  END;



PROCEDURE InitPosarray(VAR ndx: DBIndex);
VAR
  i:CARDINAL;
BEGIN
  FOR i:= 0 TO MaxDepth DO
    ndx^.posarray[i].buffer:=NIL;
  END;
END InitPosarray;

PROCEDURE InBuffer(VAR ndx: DBIndex; nodenumber: LONGINT; VAR
    BufPtr: IndexBuffer): BOOLEAN;

BEGIN
  IF ndx^.first = NIL THEN
    RETURN FALSE
  ELSE
    BufPtr :=ndx^.first ;
    LOOP
      WITH BufPtr^ DO
        IF (number = nodenumber) THEN
          RETURN TRUE
        END;
        IF  (next = NIL) THEN
          RETURN FALSE
        END;
      END (* WITH *);
      BufPtr := BufPtr^.next;
    END; (* loop *)
  END;
END InBuffer;

PROCEDURE AddBuffer(VAR ndx:DBIndex;VAR buffer: IndexBuffer );
BEGIN
  (* always add to top *)
  buffer^.next:=ndx^.first;
  buffer^.prev:=NIL;
  IF buffer^.next=NIL
  THEN
    ndx^.last:=buffer;
  ELSE
    ndx^.first^.prev:=buffer;
  END;
  ndx^.first:=buffer;
  buffer^.Lock:=TRUE;
  INC(ndx^.currsize);
END AddBuffer;

PROCEDURE RemoveBuffer(VAR ndx:DBIndex;VAR buffer: IndexBuffer );
BEGIN
  IF buffer^.next=NIL
  THEN
    IF buffer^.prev=NIL
    THEN
      ndx^.first:=NIL;
      ndx^.last:=NIL;
    ELSE
      ndx^.last:=buffer^.prev;
      buffer^.prev^.next:=buffer^.next;
    END;
  ELSE
    IF buffer^.prev=NIL
    THEN
      ndx^.first:=buffer^.next;
      buffer^.next^.prev:=buffer^.prev;
    ELSE
      buffer^.next^.prev:=buffer^.prev;
      buffer^.prev^.next:=buffer^.next;
    END;
  END;
  DEC(ndx^.currsize);
END RemoveBuffer;


PROCEDURE WriteNode(VAR ndx: DBIndex; nodenumber: LONGINT;
    nodeblock: NodeType);
VAR pos: LONGINT;
FileError: StringIO.ErrorMessage;

(*PROCEDURE Errorchk;(* diag *)
VAR
  buffer:IndexBuffer;
  i:CARDINAL;
BEGIN
  IF  NOT InBuffer(ndx,nodenumber,buffer)
  THEN
    HALT;
  END;
  FOR i:=0 TO 511 DO
    IF buffer^.node[i]#nodeblock[i]
    THEN
      HALT;
    END;
  END;
END Errorchk;*)

BEGIN
(*  IF nodenumber>VAL(LONGINT,1)
  THEN
    Errorchk
  END; *)
  pos := nodenumber * VAL(LONGINT, NodeSize);
  FileIO.SetFilePtr(ndx^.f, FileIO.FromStart, pos);
  FileError := FileIO.BlockWrite(ndx^.f, ADR(nodeblock), NodeSize);
  IF FileError # StringIO.NoError THEN
    WARN('Block write failure in WriteNode');
  END;
  ndx^.fileChanged := TRUE;                      (* jdm *)
  IF ndx^.Safety
  THEN
    FileIO.UpdateDisk(ndx^.f);
  END;

END WriteNode;

PROCEDURE InitNode(VAR node: NodeType);
BEGIN
  Fill(ADR(node), NodeSize, 0C);
END InitNode;

PROCEDURE FindFreeBuffer(VAR ndx:DBIndex;VAR buffer: IndexBuffer ):BOOLEAN;
BEGIN
  buffer:=ndx^.last;
  WHILE buffer^.Lock
  DO
    IF buffer^.prev=NIL
    THEN
      RETURN FALSE;
    END;
    buffer:=buffer^.prev;
 END;
  (* as if one is looking for buffer it will be reused so write it
  out if safety is off *)
  IF buffer^.NeedToWrite
  THEN
    WriteNode(ndx,buffer^.number,buffer^.node);
  END;
  RETURN TRUE;
END FindFreeBuffer;

PROCEDURE GetBuffer(VAR ndx:DBIndex;VAR buffer: IndexBuffer );
BEGIN
  IF  (( ndx^.buffsize>ndx^.currsize) AND VStorage.DosAvail(4000))
  THEN
    NEW(buffer);
  ELSE;
    IF FindFreeBuffer(ndx,buffer)
    THEN
      RemoveBuffer(ndx,buffer)
    ELSE
      NEW (buffer)
    END;
  END;
  AddBuffer(ndx,buffer);
  (* init buffer *)
  buffer^.number:=99999; (* force error if not changed *)
  (* buffer^.clean:=37513;  diag *)
  buffer^.NeedToWrite:=FALSE;
  buffer^.Lock:=FALSE;
  InitNode(buffer^.node);
END GetBuffer;

PROCEDURE ReadNode(VAR ndx: DBIndex;
                       nodenumber: LONGINT;
                   VAR buffer: IndexBuffer);
    (* the file associated with the index must already be open *)
VAR pos: LONGINT;
FileError: StringIO.ErrorMessage;
BEGIN
  IF InBuffer(ndx,nodenumber,buffer)
  THEN
    RemoveBuffer(ndx,buffer);
    AddBuffer(ndx,buffer);
    RETURN
  END;
  GetBuffer(ndx,buffer);
  buffer^.number:=nodenumber;
  pos := nodenumber * VAL(LONGINT, NodeSize);
  FileIO.SetFilePtr(ndx^.f, FileIO.FromStart, pos);
  FileError := FileIO.BlockRead(ndx^.f, ADR(buffer^.node), NodeSize);
  IF FileError # StringIO.NoError THEN
    WARN('Block read failure in ReadNode');
  END;
END ReadNode;

PROCEDURE NewNode(VAR ndx:DBIndex;VAR buffer:IndexBuffer) ;
BEGIN
  IF ndx^.Header.FreeList=VAL(LONGINT,0)
  THEN
    GetBuffer(ndx,buffer);
    buffer^.number:=ndx^.Header.nextfreenode;
    INC(ndx^.Header.nextfreenode)
  ELSE
    ReadNode(ndx,ndx^.Header.FreeList,buffer);
    Move(ADR(buffer^.node),ADR(ndx^.Header.FreeList),4);
    InitNode(buffer^.node);
  END;

END NewNode;

PROCEDURE ReadIntoArray(VAR ndx :DBIndex;
                        nodenumber: LONGINT;
                        level :CARDINAL);
BEGIN
  IF ndx^.posarray[level].buffer#NIL
  THEN
    ndx^.posarray[level].buffer^.Lock:=FALSE;
  END;
  ReadNode(ndx, nodenumber, ndx^.posarray[level].buffer);
  ndx^.posarray[level].buffer^.number:=nodenumber;
  ndx^.posarray[level].buffer^.Lock:=TRUE;
END ReadIntoArray;



PROCEDURE GetKeyPtr(VAR node: NodeType;
                 VAR ndx:  DBIndex;
                 keynumber: CARDINAL):KeyPointer;

BEGIN
  RETURN ADR(node[4 +(keynumber * ndx^.Header.entrylength)]);
END GetKeyPtr;

PROCEDURE GetRealKeyPtr(VAR node: NodeType;
                 VAR ndx:  DBIndex;
                 keynumber: CARDINAL):RealKeyPointer;

BEGIN
  RETURN ADR(node[4 +(keynumber * ndx^.Header.entrylength)]);
END GetRealKeyPtr;



PROCEDURE GetKey(VAR node: NodeType;
                 VAR ndx:  DBIndex;
                 keynumber: CARDINAL;
                 VAR key: EntryType);

BEGIN
  (* entire procedure should be eliminated and placed in line.
  changes are based on assumption that the max key size is 128
  and 129 are avalable. error checking could be done in buildindex!!!!*)
  Move(ADR(node[4 +(keynumber * ndx^.Header.entrylength)]), ADR(key),
     ndx^.Header.entrylength);
  key.value[ndx^.Header.keylength]:=0C;
END GetKey;





PROCEDURE FindPositionCh(VAR ndx: DBIndex;
                          keystr: ARRAY OF CHAR;
                         VAR found: BOOLEAN);
VAR  level, crrntkeynum: CARDINAL;
    nextnode: LONGINT;
    TestStr:ARRAY[0..MaxKey] OF CHAR;
    key:KeyPointer;

  PROCEDURE FindEntryPosition(VAR ndx: DBIndex;
                                  keystr: ARRAY OF CHAR;
                                  worknode: NodeType;
                                  VAR position: CARDINAL;
                                  VAR found: BOOLEAN);

  VAR  keysinnode: CARDINAL;
       exactmatch: INTEGER;
       done: BOOLEAN;

    PROCEDURE CompareKey(VAR s1, s2 : ARRAY OF CHAR;size:CARDINAL) : INTEGER;
      VAR
        TmpAdr1, TmpAdr2 :  Address8086;
        cnt : CARDINAL;
      BEGIN
        TmpAdr1.a := ADR(s1);
        TmpAdr2.a := ADR(s2);
        cnt := 0;
        WHILE cnt<size DO
          IF TmpAdr1.b^#TmpAdr2.b^ THEN
            IF TmpAdr1.b^>TmpAdr2.b^ THEN
              RETURN 1;
            ELSE
              RETURN -1;
            END;
          ELSE
            INC(cnt);
            INC(TmpAdr1.off);
            INC(TmpAdr2.off);
          END;
        END;
        RETURN 0;
      END CompareKey;


    BEGIN
      keysinnode := ORD(worknode[0]);
      exactmatch := -1;
        (* Added 20 Jul 87 to prevent accidental positive results
           from FindEntryPosition that can happen if uninitialized
           value of exactmatch happened to be 0. *)
      position := 0;
      done := FALSE;
      LOOP
        key:=GetKeyPtr(worknode, ndx, position);
        IF (position < keysinnode) THEN
          exactmatch := (CompareKey(keystr, key^.value,ndx^.Header.keylength));
          done :=  (exactmatch <= 0)  ;
               (* enables loop to detect arrival at the last key *)
          IF  done THEN
            EXIT
          ELSE
            INC(position)
          END;
(*          IF ((position) = keysinnode)
          THEN
         (*   IF key^.lowernode#VAL(LONGINT,0)
               THEN
             DEC(position)
            END;*)
            EXIT
          END;    *)
        ELSE
          EXIT
        END;
      END; (*LOOP*)
      found := (exactmatch = 0);
         (* compare the key to the keys in the rootnode until the fieldstring
            <= currentkey or the last entry in the node is encountered *)
    END FindEntryPosition;


BEGIN
  (* JDM/MBC capitalize keystr *)
  CAPstr( keystr );                              (* JDM *)
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in FindPositionCh');
  END;
  key:=ADR(ndx^.currentkey);
  Fill(ADR(TestStr),MaxKey,' ');
  Copy(keystr,0,Length(keystr),TestStr);
  nextnode := ndx^.Header.rootptr;  (* start search with root node *)
  level := 0;
  LOOP
    ReadIntoArray(ndx, nextnode, level);
    WITH ndx^.posarray[level] DO
      FindEntryPosition(ndx, TestStr, buffer^.node,
        crrntkeynum, found);
      (* currentkey set by getkey in findentryposition *)
      nextnode:=key^.lowernode;
      keynum := crrntkeynum;
    END;
    IF nextnode#VAL(LONGINT,0) THEN
      INC(level);
    ELSE
      EXIT
    END;
  END; (* LOOP *)
  ndx^.depth:=level;
 (* IF (level#0) OR (ndx^.posarray[level].buffer^.node[0]#0C)
  THEN (* not empty index *) *)
    ndx^.currentkey:=key^
 (* END; *)
END FindPositionCh;


PROCEDURE FindPositionR(VAR ndx: DBIndex;
                        KeyValue: Real8;
                        VAR found: BOOLEAN);

VAR level, keysinnode, crrntkeynum: CARDINAL;
    done: BOOLEAN;
    keyptr:RealKeyPointer;
    nextnode: LONGINT;

BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in FindPositionR');
  END;
  (* keyptr:=ADR(ndx^.currentkey); *)
  nextnode := ndx^.Header.rootptr;  (* start search with root node *)
  level := 0;
  found:=FALSE;
  REPEAT
    ReadIntoArray(ndx, nextnode, level);
    WITH  ndx^.posarray[level] DO
      keysinnode := ORD(buffer^.node[0]);
      crrntkeynum := 0;
      done := FALSE;
     (* IF buffer^.clean# 37513 THEN HALT END;  diag *)
      LOOP
        keyptr:=GetRealKeyPtr(buffer^.node, ndx, crrntkeynum);
        WITH  keyptr^ DO
          IF crrntkeynum >= keysinnode THEN
            (* Last entry, so exit. Check if it is desired leaf. *)
            (* Note: if this is the last entry, the one that doesn't fully *)
            (* fit in the buffer, then we are (hopefully) guaranteed that *)
            (* this is not a leaf, so the real comparison doesn't happen. *)
            IF lowernode = VAL(LONGINT,0) THEN
              found := KeyValue = key;
            END; (* if lowernode *)
            EXIT;
          ELSIF KeyValue <= key THEN
            (* Since normally not here, quicker to do this; fewer flops *)
            found:= KeyValue = key;
            EXIT;
          END; (* if crrntkeynum *)
          INC(crrntkeynum);
        END;
      END;
         (* compare the key to the keys in the rootnode until the fieldstring
            <= currentkey or the last entry in the node is encountered *)
      keynum := crrntkeynum;
     (* currentkey set by getkey  *)
      nextnode:=keyptr^.lowernode;
    END;
    INC(level);
  UNTIL nextnode=VAL(LONGINT,0);
  ndx^.depth:=level-1;
  ndx^.numkey:=keyptr^;
END FindPositionR;

PROCEDURE FindPositionN(VAR ndx: DBIndex;
                        keystr: ARRAY OF CHAR;
                        VAR found: BOOLEAN);
VAR
    KeyValue:Real8;
BEGIN
  IF NOT StrToReal(keystr, 0,KeyValue) THEN KeyValue:=0.0 END;
  FindPositionR(ndx,KeyValue,found);
END FindPositionN;

PROCEDURE AddRecord(VAR alias: DBFile;
                      VAR ndx: DBIndex);
VAR
    fieldstring: ARRAY [1..MaxField] OF CHAR;
    found: BOOLEAN;
    key:
    RECORD
      CASE :BOOLEAN OF
        TRUE:num:Real8;|
        FALSE:str:ARRAY[0..7] OF CHAR;
      END;
    END;

BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in AddRecord');
  END;
(* get key from record *);
    ndx^.KeyProc(alias,ndx,fieldstring);
      IF ndx^.Header.NumType  THEN
        IF NOT StrToReal(fieldstring, 0,key.num) THEN key.num:=0.0 END;
        FindPositionR(ndx, key.num, found);
        InsertEntry(ndx, key.str, alias.currentrecnum);
      ELSE
        (* JDM/MBC - capitalize fieldstring. *)
        CAPstr( fieldstring );                             (* JDM *)
        FindPositionCh(ndx, fieldstring, found);
        InsertEntry(ndx, fieldstring, alias.currentrecnum);
      END; (* Now we have the position where the new Entry
            should be inserted *)
END AddRecord;

PROCEDURE DefaultKeyProcedure(VAR alias:  DBFile; VAR ndx: DBIndex;
     VAR str:ARRAY OF   CHAR );
VAR
  OK:BOOLEAN;
BEGIN
  GetField(alias, ndx^.KeyNumber, str, OK);

END DefaultKeyProcedure;

PROCEDURE AdjustUpperNode(VAR ndx: DBIndex;VAR KeyStr:ARRAY OF CHAR;
                      level: CARDINAL);
  (* need to pass keystring because may be fixing at the current level
   but not in the route level-1 must point to worknode!!*)
VAR offset: CARDINAL;
  upkey,key:KeyPointer;
BEGIN
  (* do not check to see if it is nessary but make sure level#0 *)
  IF (level=0)  THEN RETURN END;
  (*Adjust upernode*)
  IF (ndx^.posarray[level-1].keynum#
    ORD(ndx^.posarray[level-1].buffer^.node[0]))
  THEN  (* can simplify when changing upkey to upkey^ *)
    upkey:=GetKeyPtr(ndx^.posarray[level-1].buffer^.node,ndx,
      ndx^.posarray[level-1].keynum);
    Move(ADR(KeyStr), ADR(upkey^.value), ndx^.Header.keylength);
    IF ndx^.Safety
    THEN
      WriteNode(ndx, ndx^.posarray[level-1].buffer^.number,
      ndx^.posarray[level-1].buffer^.node);
    ELSE
      ndx^.posarray[level-1].buffer^.NeedToWrite:=TRUE;
    END;
  ELSE
    AdjustUpperNode(ndx,KeyStr,level-1);
  END;
END AdjustUpperNode;

PROCEDURE DeleteEntry(VAR ndx: DBIndex;
                      deletelevel: CARDINAL);
VAR offset: CARDINAL;
  upkey,key:KeyPointer;
  empty:BOOLEAN;
BEGIN
  (* 4/21/89 notes for changes pos is not need as parameter
    if top node is changed need to fix all the way down if
    needed not just one as it is there is some chance of error.
    cosider making procedure to fix uper node as it is used in
    move keys also *)
  (* Find the offset of the keyentry following
     the entry to be deleted, and then shift the rest of the
     node up to cover the deleted node *)
  offset := ((ndx^.posarray[deletelevel].keynum + 1) * (ndx^.Header.entrylength)) + 4;
  Move(ADR(ndx^.posarray[deletelevel].buffer^.node[offset]),
      ADR(ndx^.posarray[deletelevel].buffer^.node[offset-ndx^.Header.entrylength]),
       NodeSize-offset);
 (* not correct or nessisary ?
  Fill(ADR(ndx^.posarray[deletelevel].buffer^.
    node[offset -ndx^.Header.entrylength]), ndx^.Header.entrylength, 0C);*)

  (* Next decrement the number of keys in the node and
     write the decremented number in the first byte of the
     node. *)
  empty:=FALSE;
  empty:=(ndx^.posarray[deletelevel].buffer^.node[0])=0C;
  IF NOT empty THEN
    DEC(ndx^.posarray[deletelevel].buffer^.node[0]);
    empty:=(ndx^.posarray[deletelevel].buffer^.node[0]=0C) AND
      (deletelevel =ndx^.depth)
  END;
  IF (deletelevel > 0)
  THEN
    IF empty
    THEN (* THE NODE IS EMPTY *)
    (* posarray must be good *)
      (* put in freenode list *)
      Move(ADR(ndx^.Header.FreeList),
        ADR(ndx^.posarray[deletelevel].buffer^.node),4);
      ndx^.Header.FreeList:=ndx^.posarray[deletelevel].buffer^.number;
      DeleteEntry(ndx,deletelevel-1);
    ELSE;
      (* Check to see if deleted top node *)
      IF deletelevel=ndx^.depth
      THEN
        offset:=1
      ELSE
        offset:=0
      END;
      IF ndx^.posarray[deletelevel].keynum =
       ( ORD(ndx^.posarray[deletelevel].buffer^.node[0])+1-offset)
      THEN
        key:=GetKeyPtr(ndx^.posarray[deletelevel].buffer^.node,
        ndx,ndx^.posarray[deletelevel].keynum-1);
        AdjustUpperNode(ndx,
        key^.value,
        deletelevel);
      END;
    END;
  END; (* if *)

  IF ndx^.Safety
  THEN
    WriteNode(ndx, ndx^.posarray[deletelevel].buffer^.number,
    ndx^.posarray[deletelevel].buffer^.node);
  ELSE
    ndx^.posarray[deletelevel].buffer^.NeedToWrite:=TRUE;
  END;
END DeleteEntry;


PROCEDURE DeleteCurrentEntry(VAR ndx: DBIndex);
BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in DeleteCurrentEntry');
  END;
  DeleteEntry(ndx, ndx^.depth);
END DeleteCurrentEntry;

PROCEDURE UpdateIndexHeader(VAR ndx :DBIndex );
  (* If there is a KeyExpression allocated for the index, it will be *)
  (* written as part of the header, and then disposed of. *)
VAR
    Buffer:IndexBuffer;
    fullHeader : DiskHeaderNodeType;   (* jdm *)
    sizeToWrite : CARDINAL;            (* jdm *)
BEGIN
  WITH ndx^ DO
    IF NOT open OR NOT fileChanged THEN      (* jdm *)
      RETURN;
    END;
    fullHeader.vars   := Header;
    
    (* Key expression will be written to the header only when the index *)
    (* has just been  built (in BuildCompIndex.) *)
    IF keyExpPtr = NIL THEN
      sizeToWrite := SIZE(fullHeader.vars);
    ELSE
      sizeToWrite := SIZE(fullHeader);
      fullHeader.keyExp := keyExpPtr^;
      DISPOSE( keyExpPtr);
    END; (* if keyExpPtr *)

    FileIO.SetFilePtr(f,FileIO.FromStart,VAL(LONGINT,0));
    StringIO.PrintMessage( FileIO.BlockWrite( f,ADR(fullHeader), sizeToWrite));
  END; (* with ndx *)

  IF NOT ndx^.Safety THEN (* Write out Buffers  if safety off*)
    Buffer:=ndx^.first;
    WHILE Buffer#NIL
    DO
      IF Buffer^.NeedToWrite
      THEN
        WriteNode(ndx,Buffer^.number,Buffer^.node);
        Buffer^.NeedToWrite:=FALSE;
      END;
      Buffer:=Buffer^.next;
    END;
  END;
  ndx^.fileChanged := FALSE;                     (* jdm *)
END UpdateIndexHeader;



PROCEDURE InsertEntry(VAR  ndx: DBIndex;
                          kstr: ARRAY OF CHAR;
                          recno: LONGINT);
VAR i,  level, middle: CARDINAL;
    tempkey:EntryType;
    NewRoot,NewBuffer:IndexBuffer;
    noOverflow,InHighNode: BOOLEAN;
    oldnodenum, newnodenum, lowernodenum: LONGINT;
    key:
    RECORD
    CASE :BOOLEAN OF
      TRUE:num:Real8;|
      FALSE:str:ARRAY[0..7] OF CHAR;
    END;
    END;



PROCEDURE AddKeyTo( lower, recnum: LONGINT; VAR node: NodeType;
                            val: ARRAY OF CHAR);
     (* This procedure assumes that there is room in the node for another
        key entry; it does not test for correct positioning, it assumes
        that the ndx^.posarray has been correctly updated by all prior
        operations *)
   VAR moveblocksize, i,  entrypos, keystomove   : CARDINAL;

   BEGIN
     (* consider changing to copy into entry then move all *)
     entrypos := ndx^.posarray[level].keynum;
     keystomove := ORD(node[0])-entrypos+1;
     node[0] := CHR(ORD(node[0])+1);
     i := 4 + (entrypos * ndx^.Header.entrylength); (* 4 bytes reserved for key count *)
   (*  IF keystomove#1
     THEN   *)
       (* make space for the new entry *)
       moveblocksize := keystomove*ndx^.Header.entrylength+4;
       ShiftArrayRight((* from *) ADR(node[i]),
                     (* size *) moveblocksize ,
                 (* distance *) ndx^.Header.entrylength);
   (*  END;  *)
     Move(ADR(recnum), ADR(node[i+4]), 4);
     (* trims to size *)
     Move(ADR(val),ADR(node[i+8]), ndx^.Header.entrylength - 8);
     (*IF lower#VAL(LONGINT,0) (*level < ndx^.depth*) THEN  *)
       Move(ADR(lower), ADR(node[i]), 4);
       (* the Move statement modifies the pointer after the inserted key
          so that it points to the appropriate node.  It is hard to
          remember that the only reason an entry would be inserted into
          a node other than a leaf node is because the lower node was split. *)
(*     ELSE
       (* diag *)
       IF level < ndx^.depth THEN HALT END;

       node[i]   := 0C;
       node[i+1] := 0C;
       node[i+2] := 0C;
       node[i+3] := 0C;
       (* if the node is a leaf node the nodepointer is set to 0 *)
     END;    *)
     IF (keystomove=1) AND (ndx^.depth=level)
     THEN
       AdjustUpperNode(ndx,val,level);
     END;
   END AddKeyTo;

   PROCEDURE Split(VAR old, new: IndexBuffer);
   VAR
    c:CHAR;
    key:EntryType;
    i, j,  middlekeypos,
    keysinold: CARDINAL;
   BEGIN
     keysinold := ORD(old^.node[0]);
     new^.node := old^.node;
     (* if a key has been handed up from a split node it points to the
        newnode created by the last split *)
     (* save node numbers in case root node is being split *)
     newnodenum:=new^.number;
     oldnodenum:=old^.number;
     middle := (ndx^.Header.keyspernode DIV 2);
     keysinold := keysinold - middle;
     middlekeypos := 4 + (middle)* ndx^.Header.entrylength;
     (* middlekeypos is the END of the middlekey *)
     Fill(ADR(new^.node[middlekeypos]), NodeSize - middlekeypos, 0C);
     (* the new node gets the first  keys, the rest are nulled out *)
     Move(ADR((*from*) old^.node[middlekeypos]),
              (* to *) ADR(old^.node[4]),
              (*size*) (NodeSize-middlekeypos));
     Fill(ADR(old^.node[8+keysinold*ndx^.Header.entrylength]),
           NodeSize-(8+keysinold*ndx^.Header.entrylength),0C);
     new^.node[0] := CHR(middle);
     old^.node[0] := CHR(keysinold);
 (*    IF new=old
     THEN
       HALT;
     END; (* diag *)
*)
     IF ndx^.posarray[level].keynum <= middle THEN
       (* insert into new node ( lowernode ) *)
        (* new is yet in posarray so must trick  Addkeyto to not
        try and adjust upper node as it will be inserted latter*)
        INC(new^.node[0]);
        AddKeyTo(lowernodenum, recno, new^.node, kstr);
        DEC(new^.node[0]);
        INC(middle); (* because an entry has been inserted ahead of it *)
        GetKey(new^.node,ndx,middle-1,key); (* get key value to
        insert in lowernode before we lose it *)
        IF lowernodenum#VAL(LONGINT,0)
        THEN (* not at leaf DBASEIII does not store entire lastkey in non leaf
          nodes *)
         DEC(new^.node[0])
        END;
        (* force new pos array *)
        InHighNode:=FALSE;
        (* need to put writes here because the readintoarray
          will lose a node *)
        IF ndx^.Safety
        THEN
          WriteNode(ndx, new^.number, new^.node);
          WriteNode(ndx, old^.number, old^.node);
        ELSE
          new^.NeedToWrite:=TRUE;
          old^.NeedToWrite:=TRUE;
        END;
        ReadIntoArray(ndx, new^.number, level);
        old^.Lock:=FALSE;(* unlock other buffer *)
     ELSE
        (* insert into old (high) node *)
        GetKey(new^.node,ndx,middle-1,key); (* get key value to
        insert in lowernode before we lose it *)
        IF lowernodenum#VAL(LONGINT,0)
        THEN (* not at leaf DBASEIII does not store entire lastkey in non leaf
          nodes *)
          DEC(new^.node[0])
        END;
        ndx^.posarray[level].keynum := (ndx^.posarray[level].keynum - middle) ;
        (* eliminated -1 from above expession !!!!!!!! *)
        AddKeyTo(lowernodenum, recno, old^.node, kstr);
        IF ndx^.Safety
        THEN
          WriteNode(ndx, new^.number, new^.node);
          WriteNode(ndx, old^.number, old^.node);
        ELSE
          new^.NeedToWrite:=TRUE;
          old^.NeedToWrite:=TRUE;
        END;
        InHighNode:=TRUE;
        (* force new pos array *)
      (*  ReadIntoArray(ndx, old^.number, level); not neeed *)
        new^.Lock:=FALSE;(* unlock other buffer *)
     END;

     (* in order to place new node in tree, act as if was inserting
        the last key in the lower(new) node, so must save info *)
     lowernodenum:=newnodenum;
(*
     (* Get the middle entry *)
     i := 4 + (middle-1)  (*ORD(new^.node[0])-1 )*) * (ndx^.Header.entrylength);
     (* middle - 1 because we want the beginning of the entry *)
     Move(ADR(new^.node[i+4]), ADR(recno), 4);
     i := i+8;
     FOR j := 0 TO ndx^.Header.keylength-1 DO
       kstr[j] := new^.node[i];
       INC(i);
     END;
     j := ndx^.Header.keylength;
     IF j <= HIGH(kstr)  THEN
       kstr[j] := 0C;
     END;      *)
     Assign(key.value,kstr);
     recno:=key.recordnum;
   END Split;

   PROCEDURE Balance(level:CARDINAL);
     VAR
       offset,
       count,
       insertpos,
       keystomove,
       keys,
       downkeys,
       upkeys:CARDINAL;
       UpBuffer,DownBuffer:IndexBuffer;
       upkey,tempkey:EntryType;
    (*   found:BOOLEAN;(*diag *) *)

  PROCEDURE Movekeys ;
   BEGIN

     noOverflow:=TRUE;
     IF upkeys > downkeys
     THEN (* move to lower node *)
       keystomove:=(keys-downkeys+1) DIV 2;
       count:=keystomove;
       WHILE count>0  DO
         (* get key to move and save*)
         (* remove from bottom place on top *)
         GetKey(ndx^.posarray[level].buffer^.node,
          ndx, 0, tempkey);
          ndx^.posarray[level].keynum:=0;
          DeleteEntry(ndx,  level);
          ndx^.posarray[level].keynum:=ORD(DownBuffer^.node[0]);
          DEC(ndx^.posarray[level-1].keynum);
          AddKeyTo(tempkey.lowernode,tempkey.recordnum,
            DownBuffer^.node,tempkey.value);(* addkey does not write *)
          INC(ndx^.posarray[level-1].keynum);
          DEC(count);
       END (* while *);
(*
       (* fix upper node *)
        (* can simplify when changing upkey to upkey^ *)
        GetKey(DownBuffer^.node,ndx,
        ORD(DownBuffer^.node[0])-1,tempkey);

        GetKey(ndx^.posarray[level-1].buffer^.node,ndx,
        ndx^.posarray[level-1].keynum-1,upkey);

        upkey.value:=tempkey.value;
        upkey.recordnum:=tempkey.recordnum;
        offset := ((ndx^.posarray[level-1].keynum-1) *
           (ndx^.Header.entrylength)) + 4;
        Move(ADR(upkey),
        ADR(ndx^.posarray[level-1].buffer^.node[offset]),
        ndx^.Header.entrylength);
        IF ndx^.Safety
        THEN
          WriteNode(ndx, ndx^.posarray[level-1].buffer^.number,
          ndx^.posarray[level-1].buffer^.node);
        ELSE
          ndx^.posarray[level-1].buffer^.NeedToWrite:=TRUE;
        END; *)
       IF insertpos  >= keystomove THEN
         (* insert into new node ( lowernode ) *)
          ndx^.posarray[level].keynum:=insertpos-keystomove;
          AddKeyTo(lowernodenum, recno, ndx^.posarray[level].buffer^.node, kstr);
          (* force new pos array *)
          (* need to put writes here because the readintoarray
            will lose a node *)
          IF ndx^.Safety
          THEN
            WriteNode(ndx, ndx^.posarray[level].buffer^.number,
               ndx^.posarray[level].buffer^.node);
            WriteNode(ndx, DownBuffer^.number, DownBuffer^.node);
          ELSE
            ndx^.posarray[level].buffer^.NeedToWrite:=TRUE;
            DownBuffer^.NeedToWrite:=TRUE;
          END;
       ELSE
          (* insert into other node *)
          ndx^.posarray[level].keynum :=downkeys+insertpos;
          DEC(ndx^.posarray[level-1].keynum);
          AddKeyTo(lowernodenum, recno, DownBuffer^.node, kstr);
          IF ndx^.Safety
          THEN
            WriteNode(ndx, ndx^.posarray[level].buffer^.number,
                ndx^.posarray[level].buffer^.node);
            WriteNode(ndx, DownBuffer^.number, DownBuffer^.node);
          ELSE
            ndx^.posarray[level].buffer^.NeedToWrite:=TRUE;
            DownBuffer^.NeedToWrite:=TRUE;
          END;
          (* force new pos array *)
          ReadIntoArray(ndx, DownBuffer^.number, level);
       END;

     ELSE (* move to upper *)
       keystomove:=(keys-upkeys+1) DIV 2;
       count:=keystomove;
       WHILE count>0  DO
         (* get key to move and save*)
         (* remove from top place on bottom *)
         GetKey(ndx^.posarray[level].buffer^.node,
          ndx,ORD(ndx^.posarray[level].buffer^.node[0])-1, tempkey);
          ndx^.posarray[level].keynum:=
                ORD(ndx^.posarray[level].buffer^.node[0])-1;
          DeleteEntry(ndx,  level);
          ndx^.posarray[level].keynum:=0;
          AddKeyTo(tempkey.lowernode,tempkey.recordnum,
            UpBuffer^.node,tempkey.value);(* addkey does not write *)
          DEC(count);
       END (* while *);

       (* delete key fixed upper node *)
       IF insertpos  < ORD(ndx^.posarray[level].buffer^.node[0]) THEN
         (* insert into old node  *)
          ndx^.posarray[level].keynum:=insertpos;
          AddKeyTo(lowernodenum, recno, ndx^.posarray[level].buffer^.node, kstr);
          (* force new pos array *)
          (* need to put writes here because the readintoarray
            will lose a node *)
          IF ndx^.Safety
          THEN
            WriteNode(ndx, ndx^.posarray[level].buffer^.number,
               ndx^.posarray[level].buffer^.node);
            WriteNode(ndx, UpBuffer^.number, UpBuffer^.node);
          ELSE
            ndx^.posarray[level].buffer^.NeedToWrite:=TRUE;
            UpBuffer^.NeedToWrite:=TRUE;
          END;
       ELSE
          (* insert into other node *)
          ndx^.posarray[level].keynum :=
            insertpos-ORD(ndx^.posarray[level].buffer^.node[0]);
          INC(ndx^.posarray[level-1].keynum);
          AddKeyTo(lowernodenum, recno, UpBuffer^.node, kstr);
          IF ndx^.Safety
          THEN
            WriteNode(ndx, ndx^.posarray[level].buffer^.number,
             ndx^.posarray[level].buffer^.node);
            WriteNode(ndx, UpBuffer^.number, UpBuffer^.node);
          ELSE
            ndx^.posarray[level].buffer^.NeedToWrite:=TRUE;
            UpBuffer^.NeedToWrite:=TRUE;
          END;
          (* force new pos array *)
          ReadIntoArray(ndx, UpBuffer^.number, level);
       END;

     END;

   END Movekeys ;

   PROCEDURE CanBalance():BOOLEAN ;
   BEGIN
     IF (upkeys>=keys) AND (downkeys>=keys)
     THEN
       RETURN FALSE;
     ELSIF (upkeys>downkeys) AND (keys-downkeys=1)
     THEN (* downkey has only one place *)
       IF ndx^.posarray[level].keynum=0 THEN
         RETURN FALSE;
       END;
     ELSIF (upkeys<=downkeys) AND (keys-upkeys=1)
     THEN (* upkey has only one place *)
       IF (ndx^.posarray[level].keynum+1)>=keys THEN
         RETURN FALSE;
       END;
     END;
     RETURN TRUE;

   END CanBalance;

   BEGIN  (*balance *)
     downkeys:=65000;
     upkeys:=65000;
     DownBuffer:=NIL;
     UpBuffer:=NIL;
     IF (level=0) OR (level#ndx^.depth)
     THEN
     (* Because of complications do not balace nonleaf nodes *)
       NewNode(ndx,NewBuffer);
       Split(ndx^.posarray[level].buffer, NewBuffer);
       RETURN;
     END;
     insertpos:=ndx^.posarray[level].keynum;
     keys:=ORD(ndx^.posarray[level].buffer^.node[0]);
     IF  ndx^.posarray[level-1].keynum <
        (ORD(ndx^.posarray[level-1].buffer^.node[0])-1)
     THEN (* get uper node (same level *)
       GetKey(ndx^.posarray[level-1].buffer^.node,
        ndx, ndx^.posarray[level-1].keynum+1, tempkey);
       ReadNode(ndx,tempkey.lowernode,UpBuffer);
       UpBuffer^.Lock:=TRUE;
       upkeys:=ORD(UpBuffer^.node[0]);
     END;
     IF  ndx^.posarray[level-1].keynum > 0
     THEN (* get lowernode (same level) *)
       GetKey(ndx^.posarray[level-1].buffer^.node,
        ndx, ndx^.posarray[level-1].keynum-1, tempkey);
       ReadNode(ndx,tempkey.lowernode,DownBuffer);
       DownBuffer^.Lock:=TRUE;
       downkeys:=ORD(DownBuffer^.node[0]);
     END;
     (* determine if one can just move keys *)
     IF CanBalance()
     THEN
       Movekeys;
     (*  ChkInd.NDXChk(ndx);
       FindPositionCh(ndx,kstr,found);
       IF NOT found THEN HALT END;*)
     ELSE
       NewNode(ndx,NewBuffer);
       Split(ndx^.posarray[level].buffer, NewBuffer);
     END;
     IF DownBuffer#NIL THEN DownBuffer^.Lock:=FALSE END;
     IF UpBuffer#NIL THEN UpBuffer^.Lock:=FALSE END;
   END Balance;

BEGIN (* Insert Entry *)
  (* update current key to keep all up to date *)
  InHighNode:=FALSE;
  IF ndx^.Header.NumType
  THEN
    Move(ADR(kstr),ADR(ndx^.currentkey.value),8);
  ELSE
    Assign(kstr,ndx^.currentkey.value);
  END;
  ndx^.currentkey.lowernode:=VAL(LONGINT,0);
  ndx^.currentkey.recordnum:=recno;
  level := ndx^.depth;
  lowernodenum := VAL(LONGINT,0);
  REPEAT
    noOverflow := ORD(ndx^.posarray[level].buffer^.node[0]) < ndx^.Header.keyspernode;
    IF noOverflow THEN
      AddKeyTo(lowernodenum, recno, ndx^.posarray[level].buffer^.node, kstr);
      IF InHighNode
      THEN
        INC(ndx^.posarray[level].keynum);
      END;
      IF ndx^.Safety
      THEN
        WriteNode(ndx, ndx^.posarray[level].buffer^.number,
          ndx^.posarray[level].buffer^.node);
        ELSE
          ndx^.posarray[level].buffer^.NeedToWrite:=TRUE;
      END;
    ELSE
      Balance(level);
      (* find out where kstr belongs and insert it *)
      IF level = 0 THEN (* the root node was split *)
        INC(ndx^.buffsize,2);(* enlarge buffer *)
        INC(ndx^.depth);   (* prepare to add another level to the map *)
        FOR i := ndx^.depth TO 1 BY -1 DO
          ndx^.posarray[i] := ndx^.posarray[i-1]
        END;    (* slide all the keypositions in the map up one notch *)
        NewNode(ndx,NewRoot);
          (* force NewRoot into root position *)
        ndx^.Header.rootptr := NewRoot^.number;
        ReadIntoArray(ndx, NewRoot^.number, 0);
         (* KEYNUMBERS BEGIN at ZERO *)
        ndx^.posarray[0].keynum := 0;
(*        ReadNode(ndx,oldnodenum,NewBuffer);
        NewBuffer^.Lock:=TRUE;
        IF ndx^.depth>1 THEN
          GetKey(NewBuffer^.node,
          ndx, ORD(NewBuffer^.node[0]), tempkey);
        ELSE
          GetKey(NewBuffer^.node,
          ndx, ORD(NewBuffer^.node[0])-1, tempkey);
        END; *)
        NewBuffer^.Lock:=FALSE;
        AddKeyTo(oldnodenum, VAL(LONGINT,0), NewRoot^.node, '');
          (* the new node initially contains no key but points to the
          new node which was written when the old root was split *)
          (* the number of entries in the node is now 1 *)
          (* now a key is inserted ahead of the 'keyless' pointer *)
        AddKeyTo(newnodenum, recno, NewRoot^.node, kstr);
        ndx^.posarray[0].buffer^.node[0]:= 1C;(* top key does not count *)
        IF ndx^.posarray[1].buffer^.number = newnodenum THEN
          ndx^.posarray[0].keynum := 0
        ELSE
          ndx^.posarray[0].keynum := 1
        END;
        IF ndx^.Safety
        THEN
          WriteNode(ndx, ndx^.Header.rootptr, NewRoot^.node);
        ELSE
          NewRoot^.NeedToWrite:=TRUE;
        END;
        noOverflow := TRUE;
      END (* if *);
      (* if safety is on update header when a node splits *)
      IF ndx^.Safety
      THEN
        UpdateIndexHeader(ndx);
      END;

    END (* if *);
    IF level > 0 THEN
      DEC(level);
    END (* if *);
  UNTIL noOverflow;
 (* ChkInd.NDXChk(ndx);*)
 (*  !!!! diag *)
END InsertEntry;

PROCEDURE BuildIndex(VAR   ndx: DBIndex;
                     VAR alias: DBFile;
                        keyexp: ARRAY OF CHAR);
BEGIN
  IF NOT OpenDBF(alias)
  THEN (* check to make sure the file is open *)
    WARN('Not able to DBFile file in BuildIndex');
  END;
  CrunchBlanks(keyexp);
  CAPstr(keyexp);
  ndx^.KeyNumber:=DBRelate.PosOfField(alias,keyexp);
  IF ndx^.KeyNumber=0 THEN
    WARN('Bad index expression in BuildIndex');
  END;
  BuildCompIndex(ndx,alias.fieldlist^[ndx^.KeyNumber].fldtype,
  alias,keyexp,alias.fieldlist^[ndx^.KeyNumber].size);
END BuildIndex;



PROCEDURE BuildCompIndex(VAR   ndx: DBIndex;
                     type:CHAR; (* C or N *)
                     VAR alias: DBFile;
                        keyexp:ARRAY OF CHAR;
                         size: CARDINAL
                          );
VAR oldbuffsize,olddbbuffersize,i: CARDINAL;
     worknode: NodeType;
    recordnumber: LONGINT;
    oldsafety:BOOLEAN;
    FileError: StringIO.ErrorMessage;

BEGIN
  IF NOT alias.open THEN
    WARN('Unable to open DBFile in BuildCompIndex');
  END; 
  IF ndx^.Init#InitCode THEN
    WARN('Uninit DBIndex');
  END;
  Fill(ADR(ndx^.Header),SIZE(ndx^.Header),0);
  olddbbuffersize:=alias.buffersize;
  oldbuffsize:=ndx^.buffsize;
  oldsafety := ndx^.Safety;
  ndx^.Safety:=FALSE;
  SetDBBuffer( alias,16000 );          (**** Was 32000 in original. JDM 8/91 *)
  IF ndx^.buffsize<100 THEN SetIndexBuffers(ndx,100) END;
  CloseIndex(ndx);           (* no op unless already open. *)
  InitPosarray(ndx);
  FileError := FileIO.CreateFile(ndx^.f, ndx^.name);
  WITH ndx^ DO
    fileChanged := TRUE;                         (* jdm *)

    (* Save the key expression, for use when the header gets written to the *)
    (* index file during UpdateIndexHeader (called from CloseIndex). *)
    NEW( keyExpPtr);
    Fill( keyExpPtr, SIZE(KeyExpressionType), 0C);

    WITH keyExpPtr^ DO
      Assign(keyexp,ke);
      CrunchBlanks(ke);
      CAPstr(ke);
      KeyNumber := DBRelate.PosOfField(alias^, ke);
      Append(ke, ' ');(* do this to mimic dbase3 *)
    END; (* with *)

    Header.rootptr := VAL(LONGINT,1); (* the root begins as the second block *)
                    (* The anchor node is 0 *)
    Header.NumType := (type#'C');
    IF type#'C'
    THEN
      Header.keylength:=8;
      Header.entrylength :=16;
    ELSE
      Header.keylength :=  size;
      Header.entrylength := Header.keylength + 2 * RecNumLen+1;
      (*add 1 and make even to mimic dbase3 *)
      IF ODD(Header.entrylength) THEN INC(Header.entrylength) END;
    END;

    Header.keyspernode := (NodeSize - 8) DIV (Header.entrylength);
      (* a key 'entry' is made up of a pointer to a lower node and a
         record number in addition to the key value .  After the last key
         entry there is a pointer to a lowerlevel node containing keys with
         values greater than or equal to the the value of the key in the
         last key entry *)
    Header.nextfreenode := VAL(LONGINT,2);
    open := TRUE;
    depth := 0;
  END;
  InitNode(worknode);
  WriteNode(ndx, VAL(LONGINT,1), worknode);
  recordnumber := VAL(LONGINT,1);
  WHILE recordnumber <= alias.numofrecords DO
    ReadDBRec(alias, recordnumber);
    AddRecord(alias, ndx);
    INC(recordnumber);
  END;

  CloseIndex(ndx);

  ndx^.Safety:=oldsafety;
  ndx^.buffsize:= oldbuffsize;
  SetIndexBuffers(ndx,oldbuffsize);
  SetDBBuffer( alias,olddbbuffersize );
END BuildCompIndex;



PROCEDURE GoTop(VAR ndx: DBIndex);
VAR nextnodeptr: LONGINT;
    level: CARDINAL;
BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in GoTop');
  END;
  level := 0;
  ReadIntoArray(ndx, ndx^.Header.rootptr, level);
  Move(ADR(ndx^.posarray[level].buffer^.node[4]), ADR(nextnodeptr), 4);
    (* all searches commence with the root *)
    ndx^.posarray[level].keynum := FirstKey;
  WHILE nextnodeptr#VAL(LONGINT,0) DO
    INC(level);
    ReadIntoArray(ndx, nextnodeptr, level);
    ndx^.posarray[level].keynum := FirstKey;
    Move(ADR(ndx^.posarray[level].buffer^.node[4]), ADR(nextnodeptr), 4);
  END;
  GetKey(ndx^.posarray[level].buffer^.node, ndx, FirstKey, ndx^.currentkey);
  ndx^.depth:=level;
END GoTop;

PROCEDURE GoBottom(VAR ndx: DBIndex);
VAR
    level: CARDINAL;
BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in GoBottom');
  END;
  level := 0;
  ReadIntoArray(ndx, ndx^.Header.rootptr, level);
  GetKey(ndx^.posarray[level].buffer^.node, ndx,
     ORD(ndx^.posarray[level].buffer^.node[0])(*-1*), ndx^.currentkey);
    (* all searches commence with the root *)
    ndx^.posarray[level].keynum := ORD(ndx^.posarray[level].buffer^.node[0]);
  WHILE ndx^.currentkey.lowernode # VAL(LONGINT,0) DO
    INC(level);
    ReadIntoArray(ndx, ndx^.currentkey.lowernode, level);
    ndx^.posarray[level].keynum := ORD(ndx^.posarray[level].buffer^.node[0]);
    GetKey(ndx^.posarray[level].buffer^.node, ndx,
      ORD(ndx^.posarray[level].buffer^.node[0])(*-1*), ndx^.currentkey);
  END;
  ndx^.posarray[level].keynum := ORD(ndx^.posarray[level].buffer^.node[0])-1;
  GetKey(ndx^.posarray[level].buffer^.node, ndx,
      ORD(ndx^.posarray[level].buffer^.node[0])-1, ndx^.currentkey);
  ndx^.depth:=level;
END GoBottom;

(*******************

PROCEDURE AddToUpdateList( VAR alias: DBFile; VAR ndx:
      DBIndex);
BEGIN
  ndx^.UpdateList:=alias.IndexList;
  alias.IndexList:=ndx;
END AddToUpdateList;



  PROCEDURE SetCurrToDBBuffer(VAR alias: DBFile);
  BEGIN
    IF NOT alias.readingBuffer
    THEN
      alias.SavePtr:=alias.currentrec;
      alias.currentrec:=alias.BufferPtr;
      alias.readingBuffer:=TRUE;
    END;
  END SetCurrToDBBuffer;

  xxx PROCEDURE SetCurrToDBCur(VAR alias: DBFile);
  BEGIN
    IF alias.readingBuffer
    THEN
      alias.currentrec:=alias.SavePtr;
      alias.readingBuffer:=FALSE;
    END;
  END SetCurrToDBCur;


PROCEDURE UpdateDBIndxes(VAR alias:DBFile);
VAR
  ndx:DBIndex;

  PROCEDURE Update ;
  VAR
    NewKey,OldKey:ARRAY[0..MaxField-1] OF CHAR;
    found:BOOLEAN;
    num:LONGINT;

    PROCEDURE KeyLocatedC():BOOLEAN ;
      VAR
      found:BOOLEAN;
    BEGIN
        FindPositionCh(ndx,OldKey,found);
        LOOP
          IF NOT Equal(OldKey,ndx^.currentkey.value)
          THEN
            RETURN FALSE;
          END;
          IF (alias.currentrecnum = ndx^.currentkey.recordnum)
          THEN
            RETURN TRUE;
          END;
          IF NOT NextRecord(ndx,num)
          THEN
            RETURN FALSE;
          END;
        END;
     END KeyLocatedC ;

    PROCEDURE KeyLocatedN():BOOLEAN ;
      VAR
      found:BOOLEAN;
      key:Real8;
    BEGIN
        IF NOT StrToReal(OldKey, 0,key) THEN key:=0.0 END;
        FindPositionN(ndx,OldKey,found);
        LOOP
          IF ndx^.numkey.key # key
          THEN
            RETURN FALSE;
          END;
          IF (alias.currentrecnum = ndx^.currentkey.recordnum)
          THEN
            RETURN TRUE;
          END;
          IF NOT NextRecord(ndx,num)
          THEN
            RETURN FALSE;
          END;
        END;
    END KeyLocatedN ;

  BEGIN
    IF NOT alias.appending
    THEN
      SetCurrToDBBuffer(alias);
      ndx^.KeyProc(alias,ndx,OldKey);
      SetCurrToDBCur(alias);
      ndx^.KeyProc(alias,ndx,NewKey);
      IF Equal(OldKey,NewKey)
      THEN
        RETURN
      END;
      IF alias.currentrecnum # ndx^.currentkey.recordnum
      THEN
        (* find and delete old key if exists *)
        IF ndx^.Header.NumType
        THEN
          found:=KeyLocatedN();
        ELSE
          found:=KeyLocatedC();
        END;
      ELSE
        found :=TRUE;
      END;
      IF found
      THEN
        DeleteCurrentEntry(ndx);
      ELSE
        found:=FALSE; (* debugger trap *)
      END;
    END;
    AddRecord(alias,ndx);
  END Update;

BEGIN
  (* Nul Value of IndexList should be checked in Modbase *)
  ndx:=alias.IndexList;
  WHILE ndx#NIL  DO
    Update;
    ndx:=ndx^.UpdateList;
  END (* while *);
END UpdateDBIndxes;


PROCEDURE UpdateUnique( VAR alias: DBFile; VAR ndx:
      DBIndex):BOOLEAN;
VAR
    NewKey,OldKey:ARRAY[0..MaxField-1] OF CHAR;
    found:BOOLEAN;

BEGIN
    IF   OpenIndex(ndx)=FALSE
    THEN
      WARN('Error opening Index in UpdateUnique');
    END;
    SetCurrToDBCur(alias);
    ndx^.KeyProc(alias,ndx,NewKey);
    IF NOT alias.appending
    THEN
      SetCurrToDBBuffer(alias);
      ndx^.KeyProc(alias,ndx,OldKey);
      SetCurrToDBCur(alias);
      IF Equal(OldKey,NewKey)
      THEN
        RETURN TRUE;
      END;
    END;
    IF ndx^.Header.NumType
    THEN
      FindPositionN(ndx,NewKey,found);
    ELSE
      FindPositionCh(ndx,NewKey,found);
    END;
    RETURN NOT found;
END UpdateUnique;

***********************)


PROCEDURE SetSafetyOn(VAR ndx: DBIndex);
BEGIN
  UpdateIndex(ndx);
  ndx^.Safety:=TRUE;
END SetSafetyOn;


PROCEDURE SetSafetyOff(VAR ndx: DBIndex);
BEGIN
  ndx^.Safety:=FALSE;

END SetSafetyOff;

PROCEDURE SetIndexBuffers(VAR ndx: DBIndex;Buffers:CARDINAL);
VAR
  buffer:IndexBuffer;
BEGIN
  WITH ndx^ DO
    buffsize := Max(Buffers,depth+6);
    buffer:=last;
    WHILE buffsize<currsize DO
      WHILE buffer^.Lock DO
        buffer:=buffer^.prev;
      END;
      IF buffer^.NeedToWrite
      THEN
        WriteNode(ndx,buffer^.number,buffer^.node);
      END;
      RemoveBuffer(ndx,buffer);
      DISPOSE(buffer);
    END;
  END;
END SetIndexBuffers;


PROCEDURE DisposeIndex(VAR ndx: DBIndex);
BEGIN
  CloseIndex(ndx);
  IF ndx^.keyExpPtr # NIL THEN
    DISPOSE( ndx^.keyExpPtr);
  END;
  DISPOSE(ndx);
END DisposeIndex;

PROCEDURE CurrentKeyCh(VAR ndx: DBIndex;VAR val:ARRAY OF CHAR);
BEGIN
  Assign(ndx^.currentkey.value,val);
END CurrentKeyCh;

PROCEDURE CurrentKeyN(VAR ndx: DBIndex):Real8;
BEGIN
  RETURN ndx^.numkey.key;

END CurrentKeyN;


PROCEDURE CurrentRec(VAR ndx: DBIndex):LONGINT;
BEGIN
  RETURN ndx^.currentkey.recordnum;
END CurrentRec;

PROCEDURE NumKeyType(VAR ndx: DBIndex):BOOLEAN;
BEGIN
  RETURN ndx^.Header.NumType;
END NumKeyType;

PROCEDURE KeyLength(VAR ndx: DBIndex):CARDINAL;
BEGIN
  RETURN ndx^.Header.keylength;
END KeyLength;


PROCEDURE FileHandle(VAR ndx: DBIndex):CARDINAL;    
BEGIN (* procedure FileHandle *)
  RETURN ndx^.f;      (* what an abomination of a name! *)
END FileHandle; (* procedure *)


PROCEDURE InitCompIndex(indexname: ARRAY OF CHAR; VAR
      ndx: DBIndex;VAR alias:DBFile;Key :KeyProcedure; buffersize: CARDINAL
      ; safety:BOOLEAN);
BEGIN
  NEW(ndx);
  ndx^.alias:=ADR(alias);
  WITH ndx^ DO
    Init:=InitCode;
    Assign(indexname,name);
    open:=FALSE;
    fileChanged := FALSE;                        (* jdm *)
    depth:=0;
    KeyProc:=Key ;
    buffsize:=buffersize;
    Safety:=safety;
    first:=NIL;
    last:=NIL;
    currsize := 0;
    UpdateList:=NIL;
    keyExpPtr := NIL;
  END;
END InitCompIndex;

PROCEDURE InitIndex(indexname: ARRAY OF CHAR; VAR
      ndx: DBIndex;VAR alias:DBFile; buffersize: CARDINAL; safety:BOOLEAN);
BEGIN
  InitCompIndex(indexname,ndx,alias,DefaultKeyProcedure,buffersize,safety);
END InitIndex;




PROCEDURE OpenIndex( VAR ndx: DBIndex):BOOLEAN;
  (* Note: reads the key expression from the file header, but does not *)
  (* keep it; just validates it to get key number. *)
  VAR
    fullHeader : DiskHeaderNodeType;   (* jdm *)
BEGIN
  IF ndx^.Init=InitCode
  THEN
    IF ndx^.open
    THEN
      RETURN  TRUE;
    END;
  ELSE
    WARN('Uninitalized ndx in OpenIndex');
  END;
  ndx^.open := FALSE;
  IF FileIO.OpenFile(ndx^.f, ndx^.name) # StringIO.NoError THEN
    RETURN FALSE;
  ELSE
    InitPosarray(ndx);
    WITH ndx^ DO
      (* read header from file, move key expression into EMS *)
      IF FileIO.BlockRead(f,ADR(fullHeader),SIZE(fullHeader)) # StringIO.NoError
      THEN
        StringIO.PrintMessage(FileIO.CloseHandle(f));
        RETURN FALSE;
      END;
      Header    := fullHeader.vars;
      (* locate field used in key expression: *)
      CrunchBlanks( fullHeader.keyExp.ke);
      CAPstr( fullHeader.keyExp.ke);
      KeyNumber:=DBRelate.PosOfField(alias^, fullHeader.keyExp.ke);
      SetIndexBuffers( ndx, buffsize);
      open := TRUE;
    END;
    GoTop(ndx);
  END; (* IF *)
  RETURN TRUE;
END OpenIndex;


PROCEDURE NextRecord(VAR ndx: DBIndex;
                     VAR recno: LONGINT): BOOLEAN;

  PROCEDURE NextEntry(ndx: DBIndex; level: CARDINAL): BOOLEAN;

  VAR
    anotherkey: BOOLEAN;
    key:KeyPointer;
    factor:CARDINAL;
  BEGIN
    key:=ADR(ndx^.currentkey);
    LOOP
      IF level=ndx^.depth   (* ok depth becuse all of loop is in same route*)
      THEN
        factor:=1;
      ELSE
        factor:=0;
      END;
      anotherkey := ndx^.posarray[level].keynum <
         ( ORD(ndx^.posarray[level].buffer^.node[0]) - factor);
      IF anotherkey THEN
        (* there is another entry in the node *)
        (* note that the first entry is 0, so the number of the last entry
           is one less than the number of keys in the node *)
        WITH ndx^.posarray[level] DO
          INC(keynum);
          key:=GetKeyPtr(buffer^.node, ndx, keynum);
          EXIT;
        END;
      ELSE
        IF level = 0 THEN
          EXIT
        ELSE
          DEC(level)
        END;
      END;
    END; (* LOOP *)
    IF anotherkey THEN
      LOOP
        IF key^.lowernode#VAL(LONGINT,0) THEN (* node is not a leaf node *)
          INC(level);
          ReadIntoArray(ndx, key^.lowernode, level);
          WITH ndx^.posarray[level] DO
            keynum := FirstKey;
            key:=GetKeyPtr(buffer^.node, ndx, FirstKey);
          END;
        ELSE
          EXIT
        END;
      END; (* LOOP2 *)
      ndx^.depth:=level;
      ndx^.currentkey:=key^;
      RETURN TRUE;
    ELSE
      ndx^.depth:=level;
      ndx^.currentkey:=key^;
      RETURN FALSE;
    END;
  END NextEntry;

BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in NextRecord');
  END;
  IF NextEntry(ndx, ndx^.depth) THEN
    recno := ndx^.currentkey.recordnum;
    RETURN TRUE
  ELSE
    RETURN FALSE
  END;
END NextRecord;


PROCEDURE PrevRecord(VAR ndx: DBIndex;
                     VAR recno: LONGINT): BOOLEAN;

  PROCEDURE PrevEntry( ndx: DBIndex; level: CARDINAL): BOOLEAN;

  VAR anotherkey: BOOLEAN;
      lastkey: CARDINAL;
      key:KeyPointer;
  BEGIN
    key:=ADR(ndx^.currentkey);
    LOOP
      anotherkey := ndx^.posarray[level].keynum > 0;
      IF anotherkey THEN
        (* there is another entry in the node *)
        (* note that the first entry is 0, so the number of the last entry
           is one less than the number of keys in the node *)
        WITH ndx^.posarray[level] DO
          DEC(keynum);
          key:=GetKeyPtr(buffer^.node, ndx, keynum);
        END;
        EXIT;
      ELSE
        IF level = 0 THEN
          EXIT
        ELSE
          DEC(level)
        END;
      END;
    END; (* LOOP *)
    IF anotherkey THEN
      LOOP
        IF key^.lowernode#VAL(LONGINT,0) THEN (* node is not a leaf node *)
          INC(level);
          ReadIntoArray(ndx, key^.lowernode, level);
          WITH ndx^.posarray[level] DO
            lastkey := ORD(buffer^.node[0]);
            keynum := lastkey;
            key:=GetKeyPtr(buffer^.node, ndx, lastkey);
            IF key^.lowernode=VAL(LONGINT,0)
            THEN  (* backup one*)
              DEC(lastkey);
              keynum := lastkey;
              key:=GetKeyPtr(buffer^.node, ndx, lastkey);
            END;
          END;
        ELSE
          EXIT
        END;
      END; (* LOOP2 *)
      ndx^.depth:=level;
      ndx^.currentkey:=key^;
      RETURN TRUE;
    ELSE
      ndx^.depth:=level;
      ndx^.currentkey:=key^;
        RETURN FALSE;
    END;
  END PrevEntry;
BEGIN
  IF   OpenIndex(ndx)=FALSE
  THEN
    WARN('Error opening Index in PrevRecord');
  END;
  IF PrevEntry(ndx, ndx^.depth) THEN
    recno := ndx^.currentkey.recordnum;
    RETURN TRUE
  ELSE
    RETURN FALSE
  END;
END PrevRecord;

PROCEDURE UpdateIndex(VAR ndx :DBIndex);

BEGIN
  IF ndx^.open AND ndx^.fileChanged              (* jdm *)
  THEN
    UpdateIndexHeader(ndx);
    FileIO.UpdateDisk(ndx^.f);
  END;
END UpdateIndex;




PROCEDURE CloseIndex(VAR ndx: DBIndex);
VAR
  buffer:IndexBuffer;
  FileError: StringIO.ErrorMessage;
BEGIN
  IF NOT ndx^.open
  THEN
    RETURN;
  END;
  UpdateIndexHeader( ndx );
  FileError := FileIO.CloseHandle(ndx^.f);
  ndx^.open := FALSE;
  WHILE ndx^.currsize#0 DO
    buffer:=ndx^.last;
    RemoveBuffer(ndx,buffer);
    DISPOSE(buffer);
  END;

END CloseIndex;


END DBIndxes.
(* CRC = 23312; 92 11 25 14 30 42 *)
