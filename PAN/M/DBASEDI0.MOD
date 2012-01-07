IMPLEMENTATION MODULE DbaseDi0;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     General-purpose - Modbase extension.
Last Edit:  March 4, 1995 6:01 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  This module is subsidiary to DbaseDictionary, and should only
  be used by it and by DbaseDi1.

  It contains constants and types, and a VAR, for the interface between 
  those two modules; these constants are not in DbaseDict so that
  they will not be part of its public interface, and they are
  not in DbaseDi1 so that it can be overlaid if necessary.

Revision History:
  September 9, 1990 - new
  April 8, 1991 - add From/ToDictType.
  December 7-8, 1992 - add type FieldHeadArrPtr, procs GetFieldHeadBySeq,
    GetFieldHeadArrPtr, ReleaseFieldHeadArrPtr, DisposeFields, InitFieldHeads.
    New opaque type DictFields instead of explicit pointer to fields or
    virtual array. So we assume less about implementation of field storage.
    For now, keep crude VirtualArray implementation, just changing interface.
  December 11, 1992 - make GetFieldHeadArrPtr be fragile, and add proc
    PutFieldHeadAdr.
  March 3-4, 1995 - FieldHeaderArray can now be much larger (MaxFields large),
    so can't have it be on the stack. Therefore proc PutFieldHeadArrPtr
    can no longer take a fragile pointer as its param.
    Check to be sure there are not too many fields in each file.
*)
IMPORT SYSTEM;
FROM DbaseDictionary IMPORT DataDictionary, FieldHeader, FileHeader,
  FieldSeqNum;
IMPORT VirtArrays, VStorage, LowLevel, PassError;
  
TYPE 
  DictFields = VirtArrays.VirtualArray;          (* implement opaque type. *)

(* The following 2 procs are simply for type-checked coercions. *)
PROCEDURE FromDictType( dic : DataDictionary) : DictionaryHeaderPtr;
BEGIN 
  RETURN DictionaryHeaderPtr( dic);
END FromDictType; 

PROCEDURE ToDictType( ptr : DictionaryHeaderPtr) : DataDictionary;
BEGIN 
  RETURN DataDictionary( ptr);
END ToDictType; 


PROCEDURE InitFieldHeads( ptr : DictionaryHeaderPtr);
  (* Must be called once to initialize ptr^.fieldHeaders *)
  VAR
    dictP   : DictionaryHeaderPtr;
    fileSeq : CARDINAL;
    size    : CARDINAL;
    nFields : CARDINAL;
    tempFieldHeadHandle : VStorage.MemHandle;
    fieldHeadsPtr       : FieldHeadArrPtr;

BEGIN 
  WITH ptr^ DO               (* shorthand DIC *)
    VirtArrays.New( DIC.fieldHeaders, DIC.nFiles);
    IF NOT VStorage.AllocMem( tempFieldHeadHandle, MaxFieldHeadArraySize) THEN
      PassError.MemoryShortage("data dictionary", TRUE);
    END;
    fieldHeadsPtr:= VStorage.LockMem( tempFieldHeadHandle);
    (* for diagnostics: *)
    LowLevel.Fill( fieldHeadsPtr, MaxFieldHeadArraySize, 377C);

    FOR fileSeq := 1 TO DIC.nFiles DO
      nFields := DIC.fileHeaders^[fileSeq].FIL.nFieldsInFile;
      IF nFields > MaxFields THEN HALT END;
      size := FieldHeaderSize * nFields;
      VirtArrays.PutAdr( DIC.fieldHeaders, fileSeq, fieldHeadsPtr, size);
    END;
    VStorage.UnLockMem( tempFieldHeadHandle);
    VStorage.DeallocMem( tempFieldHeadHandle, MaxFieldHeadArraySize);
  END;
END InitFieldHeads; 


PROCEDURE GetAndCheckFragilePtr
          ( VAR fileHead     : FileHeader;       (* in *)
            VAR fieldHeadsPtr: FieldHeadArrPtr;  (* out *)
            VAR size         : CARDINAL          (* out *)
          );
  (* internal. Halts if not found or badly formatted.*)
  VAR
    dictP : DictionaryHeaderPtr;
BEGIN 
  WITH fileHead DO
    dictP := FromDictType( FIL.parentDict);
    WITH dictP^ DO           (* shorthand DIC *)
      IF NOT VirtArrays.GetAdr( DIC.fieldHeaders, FIL.mySeqNum,
                                fieldHeadsPtr, size)
         OR (size #  FIL.nFieldsInFile * FieldHeaderSize)
      THEN
        HALT;
      END;
    END;
  END;
END GetAndCheckFragilePtr; 


PROCEDURE GetFieldHeadBySeq
          ( VAR fileHead     : FileHeader;       (* in - search here. *)
                fieldSeq     : FieldSeqNum;      (* in - field seq in file *)
            VAR fieldHead    : FieldHeader       (* out *)
          );
  (* Given a file and a field seq num, return that field's header. *)
  VAR
    fieldHeadsPtr: FieldHeadArrPtr;
    size : CARDINAL;
BEGIN 
  GetAndCheckFragilePtr( fileHead, fieldHeadsPtr, size);
  fieldHead := fieldHeadsPtr^[fieldSeq];
END GetFieldHeadBySeq; 



PROCEDURE GetFieldHeadArrPtr
          ( VAR fileHead     : FileHeader;       (* in - which file^dict? *)
            VAR fieldHeadsPtr: FieldHeadArrPtr   (* out *)
          );
  (* Slightly lower level access than GetFieldHeadBySeq; for multi-field *)
  (* access; however may be less efficient for single field access. *)
  (* The number of array elements pointed to is the number specified in *)
  (* fileHead. Changes made to this area will be retained between calls. *)
  (* The pointer is fragile, and no EMS locks are placed; any EMS *)
  (* activity may make pointer invalid. *)
  VAR
    size : CARDINAL;
BEGIN 
  GetAndCheckFragilePtr( fileHead, fieldHeadsPtr, size);
END GetFieldHeadArrPtr; 

  
PROCEDURE PutFieldHeadArrPtr
          ( VAR fileHead     : FileHeader;       (* in^out - which file^dict? *)
            VAR fieldHeadsPtr: FieldHeadArrPtr   (* in *)
          );
  (* The number of array elements pointed to is the number specified in
    fileHead. The pointer must not be fragile; if it is in EMS, it must
    be locked and be the only lock.
  *)
  VAR
    dictP : DictionaryHeaderPtr;
    size  : CARDINAL;
BEGIN 
  WITH fileHead DO
    dictP := FromDictType( FIL.parentDict);
    size := FIL.nFieldsInFile * FieldHeaderSize;
    VirtArrays.PutAdr( dictP^.DIC.fieldHeaders, FIL.mySeqNum,
                       fieldHeadsPtr, size);
  END;
END PutFieldHeadArrPtr; 


PROCEDURE DisposeFields( VAR fieldHeaders : DictFields);
  (* distructor for field header info. *)
BEGIN 
  VirtArrays.Dispose( fieldHeaders);
END DisposeFields; 

  
BEGIN
  OpenDictionaryProcVar := OpenDictionaryProcType(NIL);
END DbaseDi0. (* implementation module *)
(* CRC = 59436; 95 03 04 06 01 46 *)
