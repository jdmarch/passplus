IMPLEMENTATION MODULE DbaseDictionary;
(*
Copyright (c) Delta Software, 1991-1993. All rights reserved.
System:     General-purpose - Modbase extension.
Last Edit:  November 12, 1993 11:04 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
    Data dictionary defines multiple database files, and links between
    these files. In this implementation, the dictionary is itself a
    dBase3 file, accessed via ModBase. It contains one record for each
    field in each file in the system.
    Assumes function keys for zoom and choices are already defined.
    This version creates an index file for each dbase file, and
    leaves index file in the directory that contains the dbase files
    (specified by a DOS environment variable).

Revision History:
  June 3-6, 1988 - first draft *** Missing dbf files are not created yet ***
  June 7, 1988 - move header types and procs to access them, to .DEF file.
  June 16, 1988 - new procs for key lookup, data lists, and more complete
    access to structures.
  June 17, 1988 - extract & refer to RecKeySets; extract to DbaseZoom.
  June 18, 1988 - changing dictionary field names to match dbase's
    structure file field names. Fix bugs in CheckFileName, CheckKeyNum.
    Incorporate FieldHeaderPtr, FileHeaderPtr.
    Use CAPstr in GetField/FileSeqNum. Move index file open to CheckKeyNum.
  June 23, 1988 - adding "guarded".
  June 26, 1988 - GetSubfileField.
  June 29, 1988 - zoom field changes: don't force zoom field to be required;
    allow zoom field to match key field with different name, same specs.
  July 1, 1989 - MB 2.1 has opaque DBindex, so PDBX is opaque, so
    index must be coerced to PDPX(NIL) (in OpenSubFile).
    Also DBFile.fieldlist is now a pointer & must be dereferenced.
    (in CompareToDbaseFile)
  Sept. 19, 1989 - mbc.  Put zoomFile names in temporary memory structure
    (GenList for now) instead of in FieldHeaders.
    Allow real numeric types (positive # decimal places in dbf).
  October 6, 1989 - small tidying of refs to new zoomNameList.
    Use VStorage instead of Storage module (helps with profiling, testing.)
  October 12, 1989 - mbc.  Added DBFEnviron parameter to OpenDictionary.
  October 22, 1989 - fix bug in VStorage allocation; wrong size.

  January 8, 1990 - mbc.  Add new fields "privacyLevel" and "authorizeLevel".
  February 6, 1990 - mbc.  Major changes to keep dictionary data in arrays
    instead of GenLists.  Also, add check to make sure that fields are all in
    the expected sequence.
  February 11, 1990 - mbc.  Added DeallocArrays to fix memory leaks from
    changes above.
  February 26, 1990 - mbc.  Add SetAuthorizationLevel, GetAuthorizationLevel,
    SetTreatAsNew to support new authorization level feature.
  March 6, 1990 - mbc.  Remove references to guarded field.
  March 7, 1990 - mbc.  Fix SetTreatAsNew - was operating on a copy of the
    fileHeader rather than on the dictionary file header itself.
  March 16, 1990 - mbc.  Add range limit fields so that acceptable ranges for
    numeric fields can be specified in the dictionary.
  March 18, 1990 - new file attribute: authorization level. Introduce new
    record level, DI, in DictFileRecord, to make easier use of WITH stmts.
    Don't import Auth type from PassOptions. New proc LoadDictError.
  March 30, 1990 - mbc.  Key fields are forced to have authorization level
    9 (Danger+1).
  May 29, 1990 - mbc.  Import Danger from DBConstants.
  June 1, 1990 - add keyAuthLevel param to OpenDictionary; use this instead
    of Danger+1 to force auth level for key fields.
  September 9-10, 1990 - remove superfluous realOrInteger var from LimitType.
    Extract constants and types to new module DbaseDi0, and proc OpenDict to
    new module DbaseDi1, so that the latter can be overlaid.
    Qualify all exports, except from DbaseDi0.
    Change proc GetSubfileField to GetSubfileFieldHeadAndData.
    Extract procs to module DictData:
      FindFIeldsInDict, DBFDataToList,DBFListToData,
      GetSubfileFieldHeadAndData, GetDBFP, GetDBFieldNum, GetFieldPosBySeq.
  February 10, 1991 - mbc.  Add support for multiple (sub) dictionaries.
  April 7, 1991 - use new shortcuts DIC, FLD, FIL.
  April 8, 1991 - eliminate SubDictionaryType;
  May 8, 1992 - ErrorWarn not halt, just give message. Client must handle.
    Simplify roccocco CloseDictionary.
  November 26-December 1, 1992 - begin using VirtArrays to store field info.
    Wastes EMS because of (temporary) limitations in VirtArrays.
  December 7-8, 1992 - use new DbaseDi0 procs to make field array type opaque.
    Now this module has no knowledge of field storage implementation.
  December 11, 1992 - for speed, DbaseDi0 now gives a fragile pointer,
    so doesn't have a ReleaseFieldArrPtr proc.
  November 12, 1993 - PDBX now from DBMisc2 not DBMisc.

    **** Weakness: memory leakage if dbase file or index is opened,
    and not closed because of error condition. Also would use up handles.
    Solution would be to keep all dictionary headers in a linked list,
    and have a Termination procedure that would close up this list.
*)

FROM SYSTEM     IMPORT SIZE;

(* PMI: *)
IMPORT ListUtils, PosUtils, StrEdit, M2Strings, VStorage;

(* JDM: *)
IMPORT StrEdit2, DBMisc, DBMisc2, DbaseDi0, PassError;


TYPE DataDictionary = DbaseDi0.DictionaryHeaderPtr;


PROCEDURE DictDefined( dict : DataDictionary) : BOOLEAN;
  (* Has this dictionary been defined and opened successfully? *)
BEGIN (* procedure DictDefined *)
  RETURN (dict # NIL) AND (dict^.DIC.init = DbaseDi0.InitValDict);
END DictDefined; (* procedure *)


PROCEDURE NumberOfFiles(  dict : DataDictionary) : CARDINAL;
  (* How many files are in this dictionary? *)
BEGIN (* procedure NumberOfFiles *)
  RETURN dict^.DIC.nFiles;
END NumberOfFiles; (* procedure *)


PROCEDURE NumberOfFields( VAR fileHead : FileHeader) : CARDINAL;
  (* How many fields are listed in the dictionary for this file? *)
BEGIN (* procedure NumberOfFields *)
  RETURN fileHead.FIL.nFieldsInFile;
END NumberOfFields; (* procedure *)


PROCEDURE GetFileSeqNum
          (     dict         : DataDictionary;   (* in - search here. *)
                fname        : ARRAY OF CHAR;    (* in - search for this *)
            VAR fileSeq      : FileSeqNum        (* out *)
          )                  : BOOLEAN;          (* out - found? *)
  (* Given the (short) filename of a subfile, return that file's sequence *)
  (* number in the dictionary. *)
  VAR
    pos : CARDINAL;
BEGIN (* procedure GetFileSeqNum *)
  StrEdit.CAPstr(fname);
  WITH dict^ DO
    FOR pos := 1 TO NumberOfFiles(dict) DO
      IF PosUtils.Equal( fname, dict^.DIC.fileHeaders^[pos].FIL.fileName) THEN
        fileSeq := pos;
        RETURN TRUE;
      END; (* if PosUtils.Equal *)
    END; (* for pos *)
  END; (* with dict^ *)
  RETURN FALSE;
END GetFileSeqNum; (* procedure *)


PROCEDURE GetFieldSeqNum
          ( VAR fileHead     : FileHeader;       (* in - search here. *)
                fieldName    : ARRAY OF CHAR;    (* in - search for this *)
            VAR fieldSeq     : FieldSeqNum       (* out *)
          )                  : BOOLEAN;          (* out - found? *)
  (* Given a file and a field name, return that field's sequence number *)
  (* in this file in the dictionary. *)
  VAR
    fieldHead : FieldHeader;
BEGIN (* procedure GetFieldSeqNum *)
  IF GetFieldHeader( fileHead, fieldName, fieldHead) THEN
    fieldSeq := fieldHead.FLD.mySeqNum;
    RETURN TRUE;
  END; (* if GetFieldHeader *)
  RETURN FALSE;
END GetFieldSeqNum; (* procedure *)


PROCEDURE GetFileHeadBySeq
          (     dict         : DataDictionary;   (* in - search here. *)
                fileSeq      : CARDINAL;         (* in - file seq w/in dic *)
            VAR fileHead     : FileHeader        (* out *)
          );
  (* Given the sequence # of a subfile, return that file's header. *)
BEGIN (* procedure GetFileHeadBySeq *)
  fileHead := dict^.DIC.fileHeaders^[fileSeq];
END GetFileHeadBySeq; (* procedure *)


PROCEDURE GetFieldHeadBySeq
          ( VAR fileHead     : FileHeader;       (* in - search here. *)
                fieldSeq     : CARDINAL;         (* in - field seq in file *)
            VAR fieldHead    : FieldHeader       (* out *)
          );
  (* Given a file and a field seq num, return that field's header. *)
BEGIN (* procedure GetFieldHeadBySeq *)
  DbaseDi0.GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
END GetFieldHeadBySeq; (* procedure *)


PROCEDURE PutFieldHeadBySeq
          ( VAR fileHead     : FileHeader;       (* in/^out - put here. *)
                fieldSeq     : FieldSeqNum;      (* in - field seq in file *)
            VAR fieldHead    : FieldHeader       (* in *)
          );
  (* Given a file and a field seq num and a field header, put it away. *)
  VAR
    fieldHeadsPtr: DbaseDi0.FieldHeadArrPtr;
BEGIN (* procedure PutFieldHeadBySeq *)
  DbaseDi0.GetFieldHeadArrPtr( fileHead, fieldHeadsPtr);
  fieldHeadsPtr^[fieldSeq] := fieldHead;
END PutFieldHeadBySeq; (* procedure *)


PROCEDURE GetFileHeader
          (     dict         : DataDictionary;   (* in - search here. *)
                fname        : ARRAY OF CHAR;    (* in - search for this *)
            VAR fileHead     : FileHeader        (* out *)
          )                  : BOOLEAN;          (* out - found? *)
  (* Given the (short) filename of a subfile, return that file's header. *)
  VAR
    fileSeq : FileSeqNum;
BEGIN (* procedure GetFileHeader *)
  IF GetFileSeqNum( dict, fname, fileSeq) THEN
    GetFileHeadBySeq( dict, fileSeq, fileHead);
    RETURN TRUE;
  END; (* if GetFileSeqNum *)
  RETURN FALSE;
END GetFileHeader; (* procedure *)


PROCEDURE GetFieldHeader
          ( VAR fileHead     : FileHeader;       (* in - search here. *)
                fieldName    : ARRAY OF CHAR;    (* in - search for this *)
            VAR fieldHead    : FieldHeader       (* out *)
          )                  : BOOLEAN;          (* out - found? *)
  (* Given a file and a field name, return that field's header. *)
  VAR
    pos : CARDINAL;
    fieldHeadsPtr: DbaseDi0.FieldHeadArrPtr;
    found : BOOLEAN;
BEGIN (* procedure GetFieldHeader *)
  StrEdit.CAPstr(fieldName);
  DbaseDi0.GetFieldHeadArrPtr( fileHead, fieldHeadsPtr);
  pos   := NumberOfFields(fileHead);
  WHILE (pos > 0) AND
    NOT PosUtils.Equal( fieldName, fieldHeadsPtr^[pos].FLD.fieldName)
  DO
    DEC(pos);
  END; (* while pos *)
  found := pos > 0;
  IF found THEN
    fieldHead := fieldHeadsPtr^[pos];
  END; (* if found *)
  RETURN found;
END GetFieldHeader; (* procedure *)



PROCEDURE IsFieldKey
          ( VAR fileHead     : FileHeader;
                fieldSeq     : CARDINAL
          )                  : BOOLEAN;
  (* Is specified field in the specified file a key field in the file? *)
  VAR
    keySeq : KeyNumRange;
BEGIN (* procedure IsFieldKey *)
  WITH fileHead DO
    FOR  keySeq := 1 TO FIL.nKeys DO
      IF FIL.keys[keySeq] = fieldSeq THEN
        RETURN TRUE;
      END; (* if keys *)
    END; (* for keySeq *)
  END; (* with fileHead *)
  RETURN FALSE;
END IsFieldKey; (* procedure *)


PROCEDURE ErrorWarn( text1a, text1b, text2, file, field : ARRAY OF CHAR);
  (* Error handler processing dictionary file. *)
  (* Produces warning message of the form: *)
  (* text1atext1b. text2: data file file, field field. *)
  (*             --     ------------    --------     - *)
  (* Where the underlined sections are literals. *)
  (* Convention: This should be called at the lowest level possible. *)
  (**** Clients responsible to release all resources, but probably not done. *)
  VAR
    erms : ARRAY [0..255] OF CHAR;
BEGIN (* procedure ErrorWarn *)
  StrEdit2.Concat4( text1a, text1b, ". ", text2, erms);
  IF M2Strings.Length( file) > 0 THEN
    StrEdit.Append( erms, ": data file ");
    StrEdit.Append( erms, file);
  END;
  IF M2Strings.Length( field) > 0 THEN
    StrEdit.Append( erms, ", field ");
    StrEdit.Append( erms, field);
  END;
  PassError.MessageBox1( erms);
END ErrorWarn; (* procedure *)


PROCEDURE OpenDictionary
          ( VAR dict         : DataDictionary;
                filename     : ARRAY OF CHAR;
                missAction   : MissingAction;
                keyAuthLevel : AuthorizeLevel;
                dbfEnviron   : ARRAY OF CHAR;
                subDict      : ARRAY OF CHAR
          )                  : BOOLEAN;
  (* Open the dictionary file, and read its contents into the dict *)
  (* record, as an array of arrays: one for each data file.  *)
  (* Open each data file if possible. If not possible, take the action *)
  (* specified in missAction, in creating the files. *)
  (* Validate the fields in the data files against the dictionary, *)
  (* verifying that all dictionary fields exist and are consistent. *)
  (* dbfEnviron is the environment variable containing default path for .DBF 
     Files.   *)
  (* subDict is a string of characters which says which subdictionaries
     to load.  *)
  (* keyAuthLevel is the auth level to which all key fields should be forced;
     this should be higher than any possible user authorization level, because
     if a key field is edited by the user, the database indices will be
     corrupted. *)
BEGIN (* procedure OpenDictionary *)
  RETURN DbaseDi0.OpenDictionaryProcVar(
    dict, filename, missAction, keyAuthLevel, dbfEnviron, subDict);
END OpenDictionary; (* procedure *)



PROCEDURE CloseDictionary( VAR dict : DataDictionary);
  (* Close all dbase subfiles associated with dictionary, and dispose *)
  (* of all the dictionary's storage. *)
  VAR
    fileHead : FileHeader;
    fileSeq : CARDINAL;
    arrayMemoryReq : CARDINAL;

BEGIN (* procedure CloseDictionary *)
  IF DictDefined( dict) THEN
    WITH dict^ DO (* shorthand DIC *)
      IF DIC.nFiles > 0 THEN
        DbaseDi0.DisposeFields( DIC.fieldHeaders);
        FOR fileSeq := 1 TO DIC.nFiles DO
          GetFileHeadBySeq( dict, fileSeq, fileHead);

          (* Close the dbase file. *)
          WITH fileHead DO (* shorthand FIL *)
            DBMisc.DisposeDBFile( FIL.subFile);
            DBMisc2.DisposeDBIndex( FIL.index);
          END; (* with fileHead *)
        END; (* for fileSeq *)

        arrayMemoryReq := DIC.nFiles * DbaseDi0.FileHeaderSize;
        VStorage.DosDealloc( DIC.fileHeaders, arrayMemoryReq );
      END; (* if DIC.nFiles *)
      DIC.init := 0;
    END; (* with dict^ *)
    VStorage.DosDealloc( dict, SIZE(dict^));
  END; (* if DictDefined *)
END CloseDictionary; (* procedure *)


PROCEDURE SetAuthorizationLevel
          (    dict          : DataDictionary;      (* in - dict to use *)
               authLevel     : AuthorizeLevel       (* in - level to set *)
          );
  (* sets the dictionary authorization level based on the User's level *)
BEGIN (* procedure SetAuthorizationLevel *)
  dict^.DIC.dictAuthorizationLevel := authLevel;
END SetAuthorizationLevel; (* procedure *)


PROCEDURE GetAuthorizationLevel
          (    dict          : DataDictionary;     (* in - dict to use *)
           VAR authLevel     : AuthorizeLevel      (* out - dict auth. level *)
          );
  (* gets the dictionary authorization level *)
BEGIN (* procedure GetAuthorizationLevel *)
  authLevel := dict^.DIC.dictAuthorizationLevel;
END GetAuthorizationLevel; (* procedure *)


PROCEDURE SetTreatAsNew
          (    dict          : DataDictionary;    (* in - dict to use *)
               fileSeq       : FileSeqNum;        (* in^out - file to change *)
               newValue      : BOOLEAN       (* in - new value for treatAsNew *)
          );
  (* change the value of the "treatAsNew" field in the header for the  *)
  (* given database file. *)
BEGIN (* procedure SetTreatAsNew *)
  dict^.DIC.fileHeaders^[fileSeq].FIL.treatAsNew := newValue;
END SetTreatAsNew; (* procedure *)

END DbaseDictionary. (* implementation module *)
(* CRC = 22210; 93 11 12 23 04 42 *)
