(*Start of JPI directives :
(*$D DATA*)
(*$M FileSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE NdxSort;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *
 *  Written and contributed by Torbjorn Sund of
 *  Tromsoe, Norway.
 *
 *)

(*
   Function   : Alternate sort of Repertoire Indexed File.
   Author     : TS
   Date       : 870408
   Revisions  : 871110. Complete rewrite.

   Previous version kept the sorted record indexes in a private,
   dynamically allocated memory block, accessed as an array. This
   version is more in the line of Repertoire, and uses genlists
   throughout.

   The program keeps a temporary list of record names and sort
   fields for each record. To minimize demand for temporary
   storage, the file could instead have been accessed during the
   sort to get one sort criteria at a time. I tried it. It was
   SLOOOOW.

   To be as open-ended as possible, the calling program can
   initialize the list of record keys to be sorted, maybe to sort
   only parts of the file, or to start with an ordering other
   than that given by the sorted indexes. As the sort is stable
   (index ordering remains for equal sort keys), the routine can
   be called several times in succession to sort on different
   fields. (This takes more time and less temporary memory than
   sorting on all the fields at once.) If the list of indexes is
   empty, however, the whole file is sorted, using the
   NdxFile^.Ndx to access it.

   The string enumerating the field list is decoded, and each
   field name is checked against the NdxFile^.Structure to find
   its position in the genlist that contains the file record.
   This results in less work during the pass through the file to
   fetch the field values. The file is accessed according to the
   index list, building the temporary list of sort criteria. This
   list is then sorted.

   Finally, the sorted record keys are copied from the temporary
   list back to the original list, and the temporary list is
   disposed of. I tried to not duplicate the list of record keys,
   but could not find a way that was not either potentially time-
   consuming or required changing the SortList procedure.
*)

  FROM ErrorManager IMPORT WARN;
  FROM LowLevel IMPORT IncAddr;
  FROM StrEdit IMPORT SetLength, AssignStr, CrunchBlanks, CAPstr;
  FROM NdxTypes IMPORT RecNameLength, NdxFileType, RecNameStr,
      NdxTypeCode, NdxElement;
  FROM NdxFiles IMPORT FileStructure, RecordExists, GetField;
  FROM GenLists IMPORT GenList, ListCode, StrCode, NewList, DisposeList,
      GetElmt, GetElmtAdr, ListInsert, ListInsertAdr, ListLength,
      ElmtNow, NextElmt, Initialized, SortList;
  FROM M2Strings IMPORT Length, Copy, CompareStr;
  FROM PosUtils IMPORT Positn;
  FROM StrConv IMPORT StrToCardinal;
  FROM SYSTEM IMPORT ADDRESS;

  CONST
    AFTERLAST = 65535;
      (* clarifies list-append operation *)

  TYPE
    String = ARRAY [0..127] OF CHAR;

(* below taken from Repertoire book *)
  PROCEDURE TypeOf(TheList : GenList; TheElmt : CARDINAL) : CARDINAL;
    VAR
      TypeCode, DummySize : CARDINAL;
      DummyAddr : POINTER TO CARDINAL;
    BEGIN
      GetElmtAdr(TheList, TheElmt, DummyAddr, DummySize, TypeCode);
      RETURN TypeCode;
    END TypeOf;


(* PMI. Get1Parameter below is something I seem to end up implementing
   variations upon again and again. You might use your procedure to
   parse the structure string - or at closer look it seems to be convoluted
   enough already! You might consider implementing a general, useful,
   small, fast etc parsing routine ?
*)
  PROCEDURE Get1Parameter(TheStr : ARRAY OF CHAR; TheSep : CHAR;
      TheNum : CARDINAL; VAR ThePar : ARRAY OF CHAR) : BOOLEAN;
    VAR
      AtPos, Postpos, AtNo, len : CARDINAL;
    BEGIN
      len := Length(TheStr);
    (* search for separator number TheNum-1 *)
      AtNo := 1;
      AtPos := 0;
      WHILE (AtPos<len) AND (AtNo<TheNum) DO
        INC(AtNo);
        AtPos := Positn(TheSep,TheStr,AtPos)+1;
      END;
      IF (AtNo<TheNum) OR (AtPos>=len) THEN
      (* didn't find it *)
        RETURN FALSE;
      ELSE
      (* found it, so get the parameter *)
        IF AtPos>=len THEN
          SetLength(ThePar, 0);
        ELSE
          Postpos := Positn(TheSep,TheStr,AtPos);
          IF Postpos<len THEN
            Copy(TheStr, AtPos, Postpos-AtPos, ThePar);
          ELSE
          (* Postpos may be greater than len, so to be on the safe side: *)
            Copy(TheStr, AtPos, len-AtPos, ThePar);
          END;
        END;
        RETURN TRUE;
      END;
    (* shouldn't get here *)
      HALT();
    END Get1Parameter;


  PROCEDURE CompareCriteria(e1 : ADDRESS; l1 : CARDINAL; e2 : ADDRESS;
      l2 : CARDINAL) : INTEGER;
(* Compare routine for SortList. It is assumed here that
   (1) the elements to be sorted are themselves lists of equal length, and
   (2) there is at least one spot in the sublists with unequal elements of
   same type.
   These conditions are guaranteed by InitCriteriaList(...) below.
*)
    VAR
      count, spot : CARDINAL;
      maxcount : CARDINAL;
      RdAd1, RdAd2 : ADDRESS;
      GL1, GL2 : GenList;
      GLP1, GLP2 : POINTER TO GenList;
      Typ1, Typ2 : CARDINAL;
      Siz1, Siz2 : CARDINAL;
      Reslt : INTEGER;
      Str1, Str2 : String;
    BEGIN
    (* Note that it is not necessary to EXIT from the outer LOOP,
       the inner LOOP shall always RETURN (see conditions above).
    *)
      spot := 0;
      LOOP
        INC(spot);
      (* would have been nice to dereference directly through a construct
         like GLPType(e1)^, but Logitech won't take that one. Even more
         elegant of course would have been to declare e1 and e2 NOT as
         ADDRESS, but as POINTER TO GenList directly. Why couldn't a variable
         of type ADDRESS be compatible with any pointer type?
         Well, programming probably never was meant to be easy. Sigh ..
      *)
        GLP1 := e1;
        GL1 := GLP1^;
        Typ1 := TypeOf(GL1,spot);
        GLP2 := e2;
        GL2 := GLP2^;
        Typ2 := TypeOf(GL2,spot);
        IF Typ1=Typ2 THEN
                               (* should I compare apples and oranges ? *)
          IF Typ1=StrCode THEN
            GetElmt(GL1, spot, Str1, Typ1);
            GetElmt(GL2, spot, Str2, Typ2);
            Reslt := CompareStr(Str1,Str2);
            IF Reslt#0 THEN
              RETURN Reslt;
            END;
          ELSE
(* PMI! I never sort on anything else than strings,
   so this part of the code has probably never been
   executed.
*)
            GetElmtAdr(GL1, spot, RdAd1, Siz1, Typ1);
            GetElmtAdr(GL2, spot, RdAd2, Siz2, Typ2);
          (* block compare could come in handy here, but the one found in
             Logitech's block ops only returns true/false. Silly *)
            count := 0;
            maxcount := Siz1;
            IF Siz2>Siz1 THEN
              maxcount := Siz2;
            END;
          (* this is probably a good place to turn off run-time checks *)
            LOOP
              INC(count);
              IF count>maxcount THEN
                EXIT;
              END;
              IF CARDINAL(RdAd1^) > CARDINAL(RdAd2^) THEN
                RETURN -1;
              ELSIF CARDINAL(RdAd1^) < CARDINAL(RdAd2^) THEN
                RETURN 1;
              END;
              IncAddr( RdAd1, 1 );
              IncAddr( RdAd2, 1 );
            END;
          END;
        (* EXITed, elements equal so far. test lengths. *)
          IF Siz1>Siz2 THEN
            RETURN -1;
          ELSIF Siz1<Siz2 THEN
            RETURN 1;
          END;
        END;
           (* IF types equal *)
      (* proceed to next element in the two lists *)
      END;
         (* LOOP *)
    (* impossible to get here *)
      HALT();
    END CompareCriteria;


  (* routine to decode the string with sort fields and optionally lengths *)
  PROCEDURE DecodeFieldStr(TheFile : NdxFileType; FieldStr : ARRAY OF
      CHAR; VAR FieldList : GenList);
  (* Give this routine an NdxFile and a string containing names of
     fields in this file, the routine will exit with FieldList containing
     a list of the position of each field in the genlist that holds the
     file's data record. Fields that are not in the file are ignored.
     The names in the FieldStr are separated by blank(s). Each name may
     optionally be followed by parameters, separated from the name and from
     each other by comma. The first parameter signifies the maximum
     number of bytes used for keeping the copy of that field in the criteria
     list, default is DefMaxSize. Subsequent parameters are (currently)
     ignored, but could easily be stored in the FieldStr to be used
     while building the criteria list.
     Execution speed has not been a concern for the implementation.
  *)
    CONST
      FieldSep = ' ';
      ParSep = ',';
    VAR
      AFieldName, AString : String;
      FieldPart, NumbrPart : String;
      MaxPos, p, dummy, AType : CARDINAL;
      found : BOOLEAN;
    BEGIN
      CrunchBlanks(FieldStr);
      CAPstr(FieldStr);
      p := 0;
      LOOP
           (* on all fields in the input string *)
        INC(p);
        IF NOT Get1Parameter(FieldStr,FieldSep,p,AString) THEN
          EXIT;
        END;
        (* look into the substructure of this parameter *)
        IF Get1Parameter(AString,ParSep,1,FieldPart) AND (Length(
            FieldPart)>0) THEN
          IF Get1Parameter(AString,ParSep,2,NumbrPart) AND
              StrToCardinal(NumbrPart,0,MaxPos) AND (MaxPos>0) THEN
            IF MaxPos>255 THEN
              MaxPos := 255;
            END;
          ELSE
            MaxPos := DefMaxPos;
          END;
          (* is this a field of the file ? Could use Get1Parameter on the
             structure string instead of relying on internal details of the
             NdxFile-record.
          *)
          GetElmt(TheFile^.StructLst, 1, AFieldName, AType);
          LOOP
            IF CompareStr(FieldPart,AFieldName)=0 THEN
              found := TRUE;
              EXIT;
            ELSIF ElmtNow(TheFile^.StructLst)>=ListLength(TheFile^.
                StructLst) THEN
              found := FALSE;
              EXIT;
            END;
            NextElmt(TheFile^.StructLst, 1, AFieldName, AType);
          END;
               (* LOOP on structure list *)
          IF found THEN
            (* append the position and the max size *)
            dummy := ElmtNow(TheFile^.StructLst);
            ListInsert(dummy, 0, FieldList, AFTERLAST);
            ListInsert(MaxPos, 0, FieldList, AFTERLAST);
          END;
        END;
             (* IF FieldPart not empty *)
      END;
           (* LOOP on the input string *)
    END DecodeFieldStr;


  PROCEDURE InitCriteriaList(TheNdxFile : NdxFileType; TheIndexes :
      GenList; FldNums : GenList; VAR into : GenList);
  (* Initialize the "into" criteria list for those records in TheNdxFile
     that are selected by TheIndexes. For each record, use the fields
     that are indicated by the FldNums list.
     NB. To keep NewList and DisposeList on the same program level (easier to
     verify correctness), it is left to the calling program to do a
     NewList(into) before calling InitCriteriaList.
     The "into" GenList is structured as a list of lists, where each sublist
     corresponds to a record in TheNdxFile. The elements of each sublist contain
     values fetched from fields in each data record, and FldNums specifies which
     data fields shall enter as criterion.
     In addition, the next-to-last element of each sublist contains the original
     sequence number, this guarantees that the sort is stable, and makes the
     compare routine easier (will always find two elements that are unequal).
     The last element of the sublist contains a copy of the original record
     key. It is not used during the sort but is copied back into the output
     (sorted) list after the sort is finished..
  *)
    VAR
      AType : CARDINAL;
      SubList : GenList;
      AListPtr : POINTER TO GenList;
      TheRec : GenList;
      ReadAddr : ADDRESS;
      TheSize, MaxSiz : CARDINAL;
      TheNum : CARDINAL;
      IndexNo : CARDINAL;
      AnIndex : RecNameStr;
      AnNdxElmt : NdxElement;
      TypeOK : BOOLEAN;
    BEGIN
      IF ListLength(FldNums)=0 THEN
        RETURN;
      END;
      IndexNo := 0;
      (* Loop on the selected records in TheNdxFile *)
      WHILE IndexNo<ListLength(TheIndexes) DO
        INC(IndexNo);
        TypeOK := TRUE;
        CASE TypeOf(TheIndexes,IndexNo) OF
          NdxTypeCode :
          GetElmt(TheIndexes, IndexNo, AnNdxElmt, AType);
          AssignStr(AnNdxElmt.RecName, AnIndex);
        | StrCode :
          GetElmt(TheIndexes, IndexNo, AnIndex, AType);
        ELSE
          TypeOK := FALSE;
        END;
        IF NOT TypeOK THEN
          WARN('Improper type in TheIndexes in NdxSort.InitCriteriaList');
        ELSIF NOT RecordExists(TheNdxFile,AnIndex) THEN
          (* that's ok, no such record, not much to be done then *)
        ELSIF NOT GetField(TheNdxFile,AnIndex,'RECORD',AType,TheRec) THEN
          (* ? *)
          WARN('Corrupted RECORD in NdxSort.InitCriteriaList');
        ELSIF AType#ListCode THEN
          WARN('Corrupted GetField in NdxSort.InitCriteriaList');
        ELSE
          (* Move each sort field into the sublist. *)
          NewList(SubList);
          (* note structure of FldNums: REPEAT(fieldno maxfieldsize) *)
          GetElmt(FldNums, 1, TheNum, AType);
          NextElmt(FldNums, 1, MaxSiz, AType);
                                                (* could put this into loop *)
          LOOP
               (* on each selected field *)
            GetElmtAdr(TheRec, TheNum, ReadAddr, TheSize, AType);
            (* It doesn't make much sense to compare lists as addresses.
               So if the field is a list, use instead the first element of the
               list, and if that element is a list, use the first element, etc,
               etc, ... ad nauseatum
            *)
            LOOP
              IF AType#ListCode THEN
                EXIT;
              END;
              AListPtr := ReadAddr;
              IF ListLength(AListPtr^)=0 THEN
                EXIT;
              END;
              (* retry with the first elmt of the list *)
              GetElmtAdr(AListPtr^, 1, ReadAddr, TheSize, AType);
            END;
            ListInsertAdr(ReadAddr, TheSize, AType, SubList, AFTERLAST);
            IF ElmtNow(FldNums)>=ListLength(FldNums) THEN
              EXIT;
            END;
            NextElmt(FldNums, 1, TheNum, AType);
            NextElmt(FldNums, 1, MaxSiz, AType);
          END;
          (* append to SubList the original position number in the main list *)
          ListInsert(IndexNo, 0, SubList, AFTERLAST);
          (* append the record index to the sublist *)
          ListInsert(AnIndex, StrCode, SubList, AFTERLAST);
          (* finally append the sublist to the main list *)
          (* note that in 1.4c, the sublist is absorbed into the main list,
             so the sublist should not be disposed afterwards
          *)
          ListInsert(SubList, ListCode, into, AFTERLAST);
        END;
             (* IF index is proper type AND record found AND has proper type *)
      END;
           (* LOOP on all selected records *)
    END InitCriteriaList;


  PROCEDURE RefillSortedList(frm : GenList; VAR into : GenList);
    VAR
      AType : CARDINAL;
      AList : GenList;
      AString : String;
    BEGIN
      (* dispose of the original key sequence found in SortedList *)
      DisposeList(into);
      NewList(into);
      (* initialize loop with first element of list *)
      IF ListLength(frm)=0 THEN
        RETURN;
      END;
      GetElmt(frm, 1, AList, AType);
      LOOP
        IF AType#ListCode THEN
          WARN('Corrupted frm in NdxSort.RefillSortedList');
        ELSE
        (* index is in the last element of each (list) element of the frm list*)
          GetElmt(AList, ListLength(AList), AString, AType);
          IF AType#StrCode THEN
            WARN('Corrupted frm.sublist in NdxSort.RefillSortedList');
          ELSE
            ListInsert(AString, AType, into, AFTERLAST);
          END;
        END;
        IF ElmtNow(frm)>=ListLength(frm) THEN
          EXIT;
        END;
        NextElmt(frm, 1, AList, AType);
      END;
           (* LOOP *)
    END RefillSortedList;


  PROCEDURE AltNdxSort(TheFile : NdxFileType; TheFields : ARRAY OF CHAR;
    VAR TheRecordList : GenList);
(* Finally, the main driver routine. *)
    VAR
      FieldNumbers, CriteriaList : GenList;
    BEGIN
        (* NdxSort *)
      IF NOT Initialized(TheRecordList) THEN
        WARN(' Unitialized "TheRecordList" in call to NdxSort');
        NewList(TheRecordList);
      END;
    (* Decode the string with the list of fields to sort on *)
      NewList(FieldNumbers);
      DecodeFieldStr(TheFile, TheFields, FieldNumbers);
    (* Initialize the list of sort criteria *)
      NewList(CriteriaList);
      IF ListLength(TheRecordList)>0 THEN
      (* TheRecordList contains the list of ptrs to selected records *)
        InitCriteriaList(TheFile, TheRecordList, FieldNumbers,
            CriteriaList);
      ELSE
      (* otherwise, sort the whole file *)
        InitCriteriaList(TheFile, TheFile^.Ndx, FieldNumbers,
            CriteriaList);
      END;
    (* Sort the criteria list *)
      SortList(CriteriaList, CompareCriteria);
    (* dispose and refill the original list of record keys *)
      RefillSortedList(CriteriaList, TheRecordList);
    (* finally do away with all temporary lists *)
      DisposeList(CriteriaList);
      DisposeList(FieldNumbers);
    END AltNdxSort;


  BEGIN
    DefMaxPos := InitDefMaxPos;
  END NdxSort.
