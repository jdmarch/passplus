IMPLEMENTATION MODULE DictMail;
(*
Copyright (c) Delta Software, 1991-1996. All rights reserved.
System:     Repertoire extension
Last Edit:  July 28, 1996 10:25 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Save and restore data dictionary structures to/from mailbox.

Revision History:
  April 7-8, 1991 - new
  April 9, 1991 - fix bug; date/time filename wrong.
    Use read only mode when opening dictionary to check its time.
  May 8, 1992 - don't FatalError if can't open dbase files.
  November 29, 1992 - adapt to use of VirtArrays for field headers.
  December 7, 1992 - field headers are now opaque in DbaseDi0.
    The use of VirtArrays for mailbox storage is internal to DictMail.
  December 11, 1992 - use changed DbaseDi0 and VirtArray procs, so only
    process field heads in use, not the maximum number for each file.
  December 12, 1992 - fix out-of-order cleanup stmts at end of RestoreDict.
  November 12, 1993 - PDBX now from DBMisc2 not DBMisc.
  March 3-4, 1995 - because FieldHeaderArray is now much larger (MaxFields
    is bigger), we have to be more careful with it. In proc RestoreFieldHeads,
    allocate some EMS memory temporarily instead of passing a fragile pointer.
    In proc SaveFieldHeads, we can't have the array on the stack any more,
    so here too we use EMS instead.
    Check to be sure there are not too many fields in each file.
  July 28, 1996 - Error if environment variable is not found.
*)
FROM SYSTEM IMPORT ADDRESS, ADR, SIZE;
IMPORT EnvironUtils, FileIO, M2Strings, NdxTypes, StrEdit, StringIO,
  VStorage, LowLevel, PosUtils;
IMPORT DbaseDictionary, DbaseDi0, DBMisc, Environ2, FileModes, MailBox2,
  VirtArrays, DBMisc2;
IMPORT PassError, PassTypes;

CONST
  NamePrefix = "DIC";
  FieldPrefix = "DCF";
  NSingleBlocks = 3;         (* datetime, dict header, file headers. *)

TYPE
  (*$A-*)
  DictMailHeader = 
    RECORD
      dateTime : LONGINT;    (* time/date of dictionary dbf file *)
    END;

  MailPtrsType =
    RECORD
      CASE BOOLEAN OF
        TRUE :
          addr : ARRAY [1..NSingleBlocks] OF ADDRESS; |
        FALSE : 
          dictMailPtr : POINTER TO DictMailHeader;
          dictHeadPtr : DbaseDi0.DictionaryHeaderPtr;
          fileHeadPtr : DbaseDi0.FileHeadersPtr;
      END;
    END;

  MailSizesType =
    RECORD
      CASE BOOLEAN OF
        TRUE :
          all : ARRAY [1..NSingleBlocks] OF CARDINAL; |
        FALSE : 
          dictMailSize : CARDINAL;
          dictHeadSize : CARDINAL;
          fileHeadSize : CARDINAL;
      END;
    END;
  (*$A=*)

VAR
  dbfPath, dbLongName  : PassTypes.LongFileName;
  tempFieldHeadHandle  : VStorage.MemHandle;

PROCEDURE GetDbfPath( dbfEnviron : ARRAY OF CHAR) : BOOLEAN;
  (* Read the environment variable specified in OpenDictionary param. *)
  (* Normalizes it and saves it in global var dbfPath. *)
BEGIN 
  EnvironUtils.ReadEnvironment( dbfEnviron, dbfPath);
  IF PosUtils.IsBlank(dbfPath) THEN
    PassError.MessageBox3("Environment variable ", dbfEnviron,
                          " is not defined. It should be");
    RETURN FALSE;
  END;
  Environ2.NormalizePath( dbfPath);
  RETURN TRUE;
END GetDbfPath; 

PROCEDURE ConcatPathAndName( dbName : ARRAY OF CHAR);
  (* Assumes that dbfPath has already been set. *)
BEGIN 
  M2Strings.Concat( dbfPath, dbName, dbLongName);
END ConcatPathAndName; 

PROCEDURE DictionaryDateTime( dicName : ARRAY OF CHAR) : LONGINT;
  VAR
    handle : CARDINAL;
    dateTime : LONGINT;
    erms     : StringIO.ErrorMessage;
BEGIN 
  ConcatPathAndName( dicName);
  Environ2.DefaultExtension( dbLongName, "DBF");
  IF StringIO.NoError # FileModes.OpenWithMode(handle, dbLongName,
                                  FileModes.ReadAccess + FileModes.ShareRead)
  THEN
    RETURN 0L;
  END;
  dateTime := Environ2.LongFileTime( handle);
  erms := FileIO.CloseHandle( handle);
  RETURN dateTime;
END DictionaryDateTime; 


PROCEDURE AllocTempFieldHeadArray;
BEGIN
  IF NOT VStorage.AllocMem( tempFieldHeadHandle, DbaseDi0.MaxFieldHeadArraySize)
  THEN
    PassError.MemoryShortage("data dictionary", TRUE);
  END;
END AllocTempFieldHeadArray;


PROCEDURE DeallocTempFieldHeadArray;
BEGIN
  VStorage.DeallocMem( tempFieldHeadHandle, DbaseDi0.MaxFieldHeadArraySize);
END DeallocTempFieldHeadArray;


PROCEDURE LockTempFieldHeadArray() : ADDRESS;
BEGIN
  RETURN VStorage.LockMem( tempFieldHeadHandle);
END LockTempFieldHeadArray;


PROCEDURE UnLockTempFieldHeadArray;
BEGIN
  VStorage.UnLockMem( tempFieldHeadHandle);
END UnLockTempFieldHeadArray;


PROCEDURE SaveDict
          ( dict         : DbaseDictionary.DataDictionary;
            dictName     : ARRAY OF CHAR;        (* no path, no extension *)
            dbfEnviron   : ARRAY OF CHAR;        (* if defined, holds path *)
            subDict      : ARRAY OF CHAR
          );
  (* Saves the current dictionary to the mailbox; within the mailbox, *)
  (* this particular dictionary will be uniquely identified by the *)
  (* subdictionary value (not case-sensitive. *)
  (* Undefined if dictionary was not opened successfully. *)
  VAR
    dictHeadPtr : DbaseDi0.DictionaryHeaderPtr;  

  PROCEDURE SaveHeadInfo;
    VAR  
      mailBoxRecName : NdxTypes.RecNameStr;
      mailPtrs : MailPtrsType;
      mailSizes: MailSizesType;
      dictMailHead : DictMailHeader;
  BEGIN 
    mailPtrs.dictHeadPtr   := dictHeadPtr;
    mailSizes.dictHeadSize := SIZE( DbaseDi0.DictionaryHeader);
    dictMailHead.dateTime  := DictionaryDateTime( dictName);
    mailPtrs.dictMailPtr   := ADR(dictMailHead);
    mailSizes.dictMailSize := SIZE( DictMailHeader);
    WITH dictHeadPtr^ DO
      mailPtrs.fileHeadPtr   := DIC.fileHeaders;
      mailSizes.fileHeadSize  := DbaseDi0.FileHeaderSize * DIC.nFiles;
    END;
    (* Construct the mailbox record name, of the form "DICAAA.." *)
    M2Strings.Concat(NamePrefix, subDict, mailBoxRecName);
    MailBox2.PutManyBlocks( mailBoxRecName, NSingleBlocks,
                    mailPtrs.addr, mailSizes.all);
  END SaveHeadInfo; 

  PROCEDURE SaveFieldHeads;
    VAR
      mailBoxRecName : NdxTypes.RecNameStr;
      fileSeq       : CARDINAL;
      size          : CARDINAL;
      fileHead      : DbaseDictionary.FileHeader;
      fieldHeadsPtr1,
      fieldHeadsPtr2  : DbaseDi0.FieldHeadArrPtr;  (* copied from Ptr1. *)
      fieldHeadersTmp : VirtArrays.VirtualArray;   (* then to mailbox. *)

  BEGIN (* procedure SaveFieldHeads *)
    AllocTempFieldHeadArray;
    fieldHeadsPtr2 := LockTempFieldHeadArray();
    WITH dictHeadPtr^ DO
      VirtArrays.New( fieldHeadersTmp, DIC.nFiles);
      FOR fileSeq := 1 TO DIC.nFiles DO
        fileHead := DIC.fileHeaders^[ fileSeq];
        IF fileHead.FIL.nFieldsInFile > DbaseDi0.MaxFields THEN HALT END;
        DbaseDi0.GetFieldHeadArrPtr( fileHead, fieldHeadsPtr1);
        size := fileHead.FIL.nFieldsInFile * DbaseDi0.FieldHeaderSize;
        (* fieldHeadsPtr1 is too fragile to give to PutAdr: *)
        LowLevel.Move( fieldHeadsPtr1, fieldHeadsPtr2, size);
        VirtArrays.PutAdr( fieldHeadersTmp, fileSeq, fieldHeadsPtr2, size);
      END;
    END;
    UnLockTempFieldHeadArray;
    DeallocTempFieldHeadArray;

    (* Construct the mailbox record name, of the form "DCFAAA.." *)
    M2Strings.Concat( FieldPrefix, subDict, mailBoxRecName);
    VirtArrays.MailBoxSave( mailBoxRecName, fieldHeadersTmp); (* disposes too *)
  END SaveFieldHeads; 


BEGIN (* procedure SaveDict *)
  StrEdit.CAPstr( subDict);
  dictHeadPtr := DbaseDi0.FromDictType( dict);
  IF GetDbfPath( dbfEnviron) THEN (* affects global module variables. *)
    SaveHeadInfo;
    SaveFieldHeads;
  END;
END SaveDict; 


PROCEDURE RestoreDict
          ( VAR dict         : DbaseDictionary.DataDictionary;
                dictName     : ARRAY OF CHAR;        (* no path, no extension *)
                dbfEnviron   : ARRAY OF CHAR;
                subDict      : ARRAY OF CHAR
          )                  : BOOLEAN;
  (* Restore the specified subdictionary from the mailbox. *)
  (* The dbase files will be found in the path specified in dbfEnviron. *)
  VAR
    nMailBlocks : CARDINAL;
    mailPtrs : MailPtrsType;
    mailSizes: MailSizesType;

  PROCEDURE CleanupMailBlocks;
    VAR
      i : CARDINAL;
  BEGIN 
    FOR i := 1 TO nMailBlocks DO
      VStorage.DosDealloc( mailPtrs.addr[i], mailSizes.all[i]);
    END;
  END CleanupMailBlocks; 


  PROCEDURE GetHeadInfo() : BOOLEAN;
    VAR  
      mailBoxRecName : NdxTypes.RecNameStr;
  BEGIN 
    (* Construct the mailbox record name, of the form "DICAAA.." *)
    M2Strings.Concat(NamePrefix, subDict, mailBoxRecName);
    RETURN MailBox2.GetManyBlocks( mailBoxRecName, nMailBlocks,
                                   mailPtrs.addr, mailSizes.all)
  END GetHeadInfo; 


  PROCEDURE CheckHeadInfo() : BOOLEAN;
    (* Validate and set some general dictionary info and per-file info. *)
    VAR
      fileSeq : CARDINAL;
  BEGIN 
    (*  Check the individual blocks and fill in the pointer values.*)
    IF (nMailBlocks # NSingleBlocks) OR
      (mailSizes.dictMailSize # SIZE( DictMailHeader)) OR
      (mailSizes.dictHeadSize # SIZE( DbaseDi0.DictionaryHeader)) OR
      NOT DbaseDictionary.DictDefined( DbaseDi0.ToDictType(mailPtrs.dictHeadPtr)
      )
    THEN
      RETURN FALSE;
    END;
    WITH mailPtrs.dictHeadPtr^ DO     (* shorthand DIC *)
      DIC.fileHeaders := mailPtrs.fileHeadPtr;
      IF (mailPtrs.dictMailPtr^.dateTime # DictionaryDateTime( dictName)) OR
        (mailSizes.fileHeadSize # DbaseDi0.FileHeaderSize * DIC.nFiles)
      THEN
        RETURN FALSE;
      END;
      FOR fileSeq := 1 TO DIC.nFiles DO
        WITH DIC.fileHeaders^[ fileSeq] DO
          IF (FIL.mySeqNum # fileSeq) THEN
            RETURN FALSE;
          END;
          FIL.parentDict := dict;
          FIL.subFile := NIL;
          FIL.index   := DBMisc2.PDBX(NIL);
        END;
      END;
    END; (* with dictHeadPtr^ *)
    RETURN TRUE;
  END CheckHeadInfo; 


  PROCEDURE RestoreFieldHeads() : BOOLEAN;
    (* Gets the field header info in a temporary virtual array; checks
       these and then sends them to DbaseDi0 field head heaven.
     *)
    VAR  
      mailBoxRecName    : NdxTypes.RecNameStr;
      fieldHeadersTmp   : VirtArrays.VirtualArray;
      fileSeq, fieldSeq : CARDINAL;
      fieldHeadsPtr1,
      fieldHeadsPtr2    : DbaseDi0.FieldHeadArrPtr;
      fileHead          : DbaseDictionary.FileHeader;
      size              : CARDINAL;
      tempFieldHeadHandle   : VStorage.MemHandle;


    PROCEDURE DisposeTempVirt;
    BEGIN
      VirtArrays.Dispose( fieldHeadersTmp);
      UnLockTempFieldHeadArray;
      DeallocTempFieldHeadArray;
    END DisposeTempVirt;

  BEGIN 
    (* Construct the mailbox record name, of the form "DCFAAA.." *)
    M2Strings.Concat( FieldPrefix, subDict, mailBoxRecName);
    AllocTempFieldHeadArray;
    IF NOT VirtArrays.MailBoxRestore( mailBoxRecName, fieldHeadersTmp) THEN
      DeallocTempFieldHeadArray;
      RETURN FALSE;
    END;
    fieldHeadsPtr2 := LockTempFieldHeadArray();
    WITH mailPtrs.dictHeadPtr^ DO      (* shorthand DIC *)
      FOR fileSeq := 1 TO DIC.nFiles DO
        fileHead := DIC.fileHeaders^[fileSeq];
        IF NOT VirtArrays.GetAdr( fieldHeadersTmp, fileSeq, fieldHeadsPtr1,
                                  size)
           OR (size # fileHead.FIL.nFieldsInFile * DbaseDi0.FieldHeaderSize)
        THEN
          DisposeTempVirt;
          RETURN FALSE;
        END;
        LowLevel.Move( fieldHeadsPtr1, fieldHeadsPtr2, size);

        FOR fieldSeq := 1 TO fileHead.FIL.nFieldsInFile DO
          IF fieldHeadsPtr2^[fieldSeq].FLD.mySeqNum # fieldSeq THEN
            DisposeTempVirt;
            RETURN FALSE;
          END;
        END;
        DbaseDi0.PutFieldHeadArrPtr( fileHead, fieldHeadsPtr2);
      END; (* for fileSeq *)
    END; (* with dictHeadPtr^ *)
    DisposeTempVirt;
    RETURN TRUE;
  END RestoreFieldHeads; 


  PROCEDURE OpenDbfs() : BOOLEAN;
    VAR  
      fileSeq : CARDINAL;

    PROCEDURE OpenIndex( VAR fileHead : DbaseDictionary.FileHeader) : BOOLEAN;
      VAR
        fieldHead : DbaseDictionary.FieldHeader;
    BEGIN 
      WITH fileHead DO
        (* Get header for primary key. *)
        DbaseDictionary.GetFieldHeadBySeq( fileHead, FIL.keys[1],fieldHead);
        RETURN 
          DBMisc2.NewDBIndex( FIL.index, "", dbLongName, FIL.subFile,
                             fieldHead.FLD.fieldPos,
                             FileModes.RWAccess + FileModes.ShareRead)
      END;
    END OpenIndex; 

    PROCEDURE CloseDBFiles;    (* in case of error. *)
      VAR
        fileSeq : CARDINAL;
    BEGIN 
      WITH mailPtrs.dictHeadPtr^ DO
        FOR fileSeq := 1 TO DIC.nFiles DO
          WITH DIC.fileHeaders^[ fileSeq] DO
            DBMisc2.DisposeDBIndex( FIL.index);
            DBMisc.DisposeDBFile(  FIL.subFile);
          END;
        END;
      END;
    END CloseDBFiles; 

  BEGIN (* procedure OpenDbfs *)
    WITH mailPtrs.dictHeadPtr^ DO
      FOR fileSeq := 1 TO DIC.nFiles DO
        WITH DIC.fileHeaders^[ fileSeq] DO
          ConcatPathAndName( FIL.fileName);
          IF NOT DBMisc.NewDBFile( FIL.subFile, dbLongName, "",
                             FileModes.RWAccess + FileModes.ShareRead)
          THEN
            CloseDBFiles;
            PassError.MessageBox2( "Missing or corrupted database file ",
                                       dbLongName);
            RETURN FALSE;
          END;
          ConcatPathAndName( FIL.fileName);
          IF (FIL.nKeys # 0) AND NOT OpenIndex( DIC.fileHeaders^[ fileSeq]) THEN
            CloseDBFiles;
            PassError.MessageBox2( "Cannot index dbase file ", dbLongName);
            RETURN FALSE;
          END;
        END; (* with mailPtrs.fileHeadPtr^ *)
      END; (* for fileSeq *)
    END; (* with dictHeadPtr^ *)
    RETURN TRUE;
  END OpenDbfs; 


BEGIN (* procedure RestoreDict *)
  StrEdit.CAPstr( subDict);
  IF NOT (GetDbfPath( dbfEnviron) AND GetHeadInfo()) THEN
    RETURN FALSE;
  END;
  dict := DbaseDi0.ToDictType( mailPtrs.dictHeadPtr);
  IF NOT CheckHeadInfo() THEN
    CleanupMailBlocks;
    RETURN FALSE;
  END;
  DbaseDi0.InitFieldHeads( mailPtrs.dictHeadPtr); (* uses field counts *)
  IF NOT ( RestoreFieldHeads() AND OpenDbfs() ) THEN
    DbaseDi0.DisposeFields( mailPtrs.dictHeadPtr^.DIC.fieldHeaders);
    CleanupMailBlocks;
    RETURN FALSE;
  END;

  VStorage.DosDealloc( mailPtrs.dictMailPtr, mailSizes.dictMailSize);
    (* the dict head and file head areas are in use. *)

  RETURN TRUE;
END RestoreDict; 

END DictMail. (* implementation module *)
(* CRC = 58912; 96 07 28 10 25 02 *)
