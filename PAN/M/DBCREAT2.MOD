IMPLEMENTATION MODULE DBCreat2;
(*
Copyright (c) Delta Software, 1992-1996. All rights reserved.
System:     General library.
Last Edit:  March 19, 1996 9:29 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Create DBF file.

Revision History:
  January 27-29, 1992 - new
  April 3, 1994 - add type FieldListPointer and proc GetFieldListPointer.
    Change CreateFile to include memory allocation and safety off.
  March 2, 1995 - improve error message when memory shortage.
    Adapt to change in BuildDBF (follow it by call to ModBase3.SetDBBuffer.)
  March 19, 1996 - validate # decimal places in AddField.
    Make list param be VAR in procs AddField, AddFields (b/c may be disposed).
*)
FROM SYSTEM IMPORT SIZE, ADR;
IMPORT ModBase3, DBCreate, VStorage, PosUtils, M2Strings, StringIO, Drectory,
  StrConv, StrEdit;
IMPORT DBMisc, FileModes, StrEdit2, PassError;

TYPE
  FieldArrayHead =
    RECORD
      numAlloc    : CARDINAL;  (* number of fields actually allocated *)
      bytesAlloc  : CARDINAL;  (* number of bytes allocated (incl header) *)
      numDef      : CARDINAL;  (* number of fields defined so far. *)
    END; (* record  *)
  FieldArrayData =
    RECORD
      head    : FieldArrayHead;
      fields  : ModBase3.DBFieldArray; (* indexed from 1 *)
    END; (* record  *)
  FieldList = POINTER TO FieldArrayData;


PROCEDURE InitFieldList( VAR list : FieldList; maxFields : CARDINAL) : BOOLEAN;
  (* Must be followed by repeated calls to AddField, then CreateFile. *)
  (* Returns FALSE if maxFields is out of range. *)
  (* Aborts if no memory. *)
  VAR
    fieldArraySize : CARDINAL;
BEGIN (* procedure InitFieldList *)
  IF (maxFields < 1) OR (maxFields > ModBase3.MaxField) THEN
    RETURN FALSE;
  END; (* if maxFields *)
  fieldArraySize := SIZE(FieldArrayHead) + 
                 (SIZE( ModBase3.DBFieldDescriptor) + 1) DIV 2 * 2 * maxFields;

  IF NOT VStorage.DosAvail( fieldArraySize) THEN
    PassError.MemoryShortage("dBase field list", TRUE);
  END;
  VStorage.DosAlloc( list, fieldArraySize);
  WITH list^.head DO
    numAlloc   := maxFields;
    bytesAlloc := fieldArraySize;
    numDef     := 0;
  END; (* with list^.head *)
  RETURN TRUE;
END InitFieldList; (* procedure *)


PROCEDURE AddField
          ( VAR list         : FieldList;        (* in^out/out *)
            fieldName        : ARRAY OF CHAR;    (* 1-10 chars. *)
            fieldType        : CHAR;             (* Char,Num,Logic,Date,Memo *)
            fieldLength      : CARDINAL;
            fieldDec         : CARDINAL
          ) : BOOLEAN;                           (* success/failure *)
  (* Doesn't do much checking right now: just type and nonzero length and
    decimals.
  *)
  VAR
    index : CARDINAL;
BEGIN (* procedure AddField *)
  WITH list^.head DO
    IF numDef >= numAlloc THEN
      RemoveFieldList( list);
      RETURN FALSE;
    END; (* if numDef *)
    INC(numDef);
    index := numDef;
  END; (* with list^.head *)
  fieldType := CAP(fieldType);
  IF NOT PosUtils.Present( fieldType, "CNLDM") 
    OR ( fieldLength = 0) 
    OR ( (fieldDec # 0) AND 
         ( (fieldType # "N") OR ( fieldDec + 2 > fieldLength) )
       )
  THEN
    RemoveFieldList( list);
    RETURN FALSE;
  END; (* if NOT *)
  WITH list^.fields[index] DO
    M2Strings.Assign( fieldName, name);
    size      := fieldLength;
    decplaces := fieldDec;
    fldtype   := fieldType;
  END; (* with list^.fields *)
  RETURN TRUE;
END AddField; (* procedure *)



PROCEDURE AddFields( VAR list : FieldList; fieldString : ARRAY OF CHAR
                   ) : BOOLEAN;
  (* Shorthand way of specifying multiple fields. *)
  (* String is of format: "NAMX N4, NAMY C2, NAMZ L1, NAMW N6 3" *)
  (* Can be used in conjunction with AddField. *)
  CONST
    BetweenFields = ",";
    WithinField   = " ";     (* only if this is " ", redundant spaces are ok  *)
  VAR
    oneField, name, spec : ARRAY [0..20] OF CHAR;
    typeChar       : CHAR;
    length, dec    : CARDINAL;
BEGIN (* procedure AddFields *)
  StrEdit.CrunchBlanks( fieldString);
  WHILE StrEdit2.ExtractToDelimiter( fieldString, BetweenFields, oneField) DO
    StrEdit.CutLeadingChars( " ", fieldString);  (* just in case *)
    IF NOT (StrEdit2.ExtractToDelimiter( oneField, WithinField, name) AND
            StrEdit2.ExtractToDelimiter( oneField, WithinField, spec) AND
            StrConv.StrToCardinal( spec, 1, length)
           )
    THEN
      RemoveFieldList( list);
      RETURN FALSE;
    END; (* if NOT *)
    typeChar := spec[0];
    IF StrEdit2.ExtractToDelimiter( oneField, WithinField, spec) THEN
       IF NOT StrConv.StrToCardinal( spec, 0, dec) THEN
          RemoveFieldList( list);
          RETURN FALSE;
       END; (* if NOT *)
    ELSE
      dec := 0;
    END; (* if StrEdit2.ExtractToDelimiter *)
    IF NOT AddField( list, name, typeChar, length, dec) THEN
      RETURN FALSE;
    END; (* if NOT *)
  END; (* while StrEdit2.ExtractToDelimiter *)
  RETURN TRUE;
END AddFields; (* procedure *)


PROCEDURE CreateFile
          (     fileName     : ARRAY OF CHAR;
                list         : FieldList;
            VAR db           : DBMisc.PDBF       (* out *)
          )                  : BOOLEAN;          (* success/failure *)
  (* Allocates memory for db^ (dispose using DBMisc.DisposeDBFile)
    leaves dbase file open for use, with Safety Off. 
  *)

  (* Mode: Read/Write, allow shared read. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN (* procedure CreateFile *)
  (* Delete file needed because BuildDBF seems to use existing header if any. *)
  erms := Drectory.DeleteFile( fileName);
  WITH list^ DO
    IF head.numDef = 0 THEN
      RemoveFieldList(list);
      RETURN FALSE;
    END; (* if numDef *)
    IF NOT VStorage.DosAvail( SIZE(db^)) THEN
      PassError.MemoryShortage("creating dBase file", TRUE);
    END;
    VStorage.DosAlloc( db, SIZE( db^ ));
    db^.open := FALSE;
    FileModes.SetMode( FileModes.RWAccess + FileModes.ShareRead);
    DBCreate.BuildDBF( fileName, fields, head.numDef, db^);
    ModBase3.SetDBBuffer(db^,1);      (* 3/95 must always follow BuildDBF. *)
  END; (* with list^ *)
  db^.Safety := FALSE;
  ModBase3.UpdateDBFile( db^);
  FileModes.RestoreMode;
  RETURN TRUE;
END CreateFile; (* procedure *)


PROCEDURE RemoveFieldList( VAR list : FieldList);
  (* will be called automatically if AddField or CreateFile fail. *)
  (* User will normally call this after a successful CreateFile. *)
BEGIN (* procedure RemoveFieldList *)
  IF list # NIL THEN
    VStorage.DosDealloc( list, list^.head.bytesAlloc);
  END; (* if list *)
END RemoveFieldList; (* procedure *)



PROCEDURE GetFieldListPointer
          (     list         : FieldList;        (* in *)
            VAR ptr          : FieldListPointer; (* out - ModBase field list *)
            VAR nUsed        : CARDINAL;         (* out - used in field list *)
            VAR nAvail       : CARDINAL          (* out-unused in field list *)
          );
  (* for the field list which has been created, return a Modbase-style
     field list and its field count and num fields still available.
  *)
BEGIN
  WITH list^ DO
    nUsed := head.numDef;
    nAvail:= head.numAlloc - nUsed;
    ptr     := FieldListPointer(ADR(fields));       (**** COERCION *)
  END; (* with list^ *)
END GetFieldListPointer;


END DBCreat2. (* implementation module *)
(* CRC = 14203; 96 03 19 21 29 36 *)
