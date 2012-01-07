IMPLEMENTATION MODULE DicBuild;
(*
Copyright (c) Delta Software, 1990-1996. All rights reserved.
System:     General-purpose - Modbase extension.
Last Edit:  September 25, 1998 12:47PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Read and validate Dbase dictionary file and set up the dictionary
  structures so that these can be saved for later use in the mailbox.

  Subsequent accesses to the dictionary will be through DbaseDi2.

Revision History:
  DbaseDi1:
  --------
  September 9, 1990 - new
  December 6, 1990 put temporary array of dictionary info in EMS if available.
    consolidate some code.
  January 30, 1991 - adapt to changes in DBMisc.NewDBFile, NewDBIndex.
  February 10, 1991 - mbc.  Add support for multiple (sub) dictionaries.
  February 19, 1991 - mbc.  Fix bug with fieldID used as index.  Remove
    setcodes from dict array.  Skip records with blank setcodes.
  April 7, 1991 - use new shorthands: DIC, FLD, FIL.
  April 8, 1991 - use new Environ2.NormalizePath. Eliminate SubDictionaryType.
    Use To/FromDictType.
  April 9, 1991 - use appropriate file access modes on opening dbf,ndx files.
  May 7-8, 1992 - Revise LoadDictArrayRow to correct false assumption that
    range limits for a field with 0 decimals must be cardinal. Add proc
    GetDBLongInt, which should be in DBMisc. Don't PMD for dictionary not
    found. DisposeTempMem before error message, to avoid Lock error.
    Initialize dictionary better so can be closed even in mid-init.
  November 19, 1992 - modify inappropriate use of LongestFieldLength.
  November 28-29, 1992 - use LongHeaderType. Adapt to use of VirtArrays
    for field header storage. Slight cleanup in ConnectZoomLinks.
    Take array of dict info out of EMS, to avoid locking conflicts with
    dbase and virtarrays. Use OvlTermProcs.AllocateAuto. Move some
    initialization of file header vars from OpenSubFile to AllocFileAndFieldMem.
  DicBuild
  --------
  December 7-9, 1992 - adapt to use new opaque type DbaseDi0.DictFields,
    so VirtArrays not used here directly now. Rename module to DicBuild.
    Rename proc OpenDictionary to BuildDictionary, for export, and
    change type of its dictionary param from pointer to opaque type.
    Qualify imports. While processing dict records, display progress onscreen.
  December 11-12, 1992 - can't use AllocateAuto for array of fileHeaders because
    the dictionary is opened and closed repeatedly while building.
    Similarly, need to AutoAllocate dictInfoPtr once only, not once for
    each time dictionary is read! Display all values of recCount.
    Use new PassError.DisplayCount/Msg.
  December 16, 1992 - Extract proc GetDBLongInt to DBMisc.
    Initialize FIL.treatAsNew;
  December 28, 1992 - adapt to significant changes in dictionary format:
    Field names changed; see MAKESUB1.PRG. Guard field removed.
    Authorization (AUTH) is now character, and its digits correspond to
    the positions of CODE.
  November 12, 1993 - PDBX now from DBMisc2 not DBMisc.
  May 9, 1994 - process new dictionary field CHWD, goes into FLD.choiceWid.
  November 17, 1994 - process new dict field CHOICEHEAD into FLD.choiceHead.
    Must also decrease MaxRecords (was 430, now 400).
  March 4, 1995 - check counters vs MaxRecords, MaxFiles, MaxFields.
  July 28, 1996 - Error if environment variable is not found.
  September 25, 1998 - adapt to FLD.fieldDec now being integer, not cardinal.
*)

FROM SYSTEM IMPORT SIZE, ADR;
IMPORT PassTypes;
IMPORT EnvironUtils, M2Strings, Numbers, PosUtils, StrEdit, VStorage, StrConv;
IMPORT DBFields, ModBase3;
IMPORT Environ2, Numbers2, StrEdit2, FileModes, OvlTermProc, DBMisc, PassError,
  DBMisc2;
IMPORT DbaseDi0, DbaseDictionary;
CONST
  MaxRecords = 400;     (* max. number of records in one subdictionary:
                           this is a pretty hard limit based on 64K segment *)
TYPE
  LongFileName = PassTypes.LongFileName;
  DictFileRecord =           (* all the fields in the dictionary *)
    RECORD DI :
      (* The purpose of this extra level of record nesting is to provide *)
      (* unambiguous references within a WITH statement. *)
      RECORD
        (** NOTE: As fields are added here, MaxRecords must be decreased. *)
        fileName   : DbaseDictionary.FileNameType;
        fileNum    : CARDINAL;                     (* sequential # of file *)
        fieldSeq   : CARDINAL;
        keyn       : CARDINAL;
        fieldName  : DbaseDictionary.FieldNameType;
        fieldType  : CHAR;
        fieldLen   : CARDINAL;
        fieldDec   : CARDINAL;
        choiceWid  : CARDINAL;
        choiceHead : DbaseDictionary.ChoiceHeadType;
        req        : BOOLEAN;
        zoomFile   : DbaseDictionary.FileNameType;
        longname   : DbaseDictionary.LongNameType;
        tableHead  : DbaseDictionary.LongHeaderType;
        guard      : BOOLEAN;
        privacy    : CARDINAL;
        authorize  : CARDINAL;
        lowLimit   : DbaseDictionary.LimitType;
        highLimit  : DbaseDictionary.LimitType;
      END;
    END;

VAR
  (**** Array for storing the dictionary file. Note; assumes only *)
  (***  one dictionary in use, else it could be sized wrong. *)
  dictInfoPtr : POINTER TO ARRAY [1..MaxRecords] OF DictFileRecord;



PROCEDURE BuildDictionary
          ( VAR dict         : DbaseDictionary.DataDictionary;   (* out *)
                filename     : ARRAY OF CHAR;                    (* in *)
                missAction   : DbaseDictionary.MissingAction;    (* in *)
                keyAuthLevel : DbaseDictionary.AuthorizeLevel;   (* in *)
                dbfEnviron   : ARRAY OF CHAR;                    (* in *)
                subDict      : ARRAY OF CHAR                     (* in *)
          )                  : BOOLEAN;        (* out - success/failure *)
  (* Open the dictionary file, and read its contents into the dict *)
  (* record, as an array of arrays: one for each data file.  *)
  (* Open each data file if possible. If not possible, take the action *)
  (* specified in missAction, in creating the files. *)
  (**** FILE CREATION NOT IMPLMENTED YET. *)
  (* Validate the fields in the data files against the dictionary, *)
  (* verifying that all dictionary fields exist and are consistent. *)
  (* Returns FALSE only if ErrorManager.WARN returned after being called. *)
  (* dbfEnviron is the environment variable containing default path for .DBF
     Files.   *)
  (* subDict is a string of characters which says which subdictionaries
     to load.  *)
  (* keyAuthLevel is the auth level to which all key fields should be forced;
     this should be higher than any possible user authorization level, because
     if a key field is edited by the user, the database indices will be
     corrupted. *)
  CONST
    DictFileRecSize = ((SIZE( DictFileRecord )+1) DIV 2) * 2;
  VAR
    dictP     : DbaseDi0.DictionaryHeaderPtr; (* = dict, unopaqued. *)
    dictDBP   : DBMisc.PDBF;        (* ModBase header for dictionary file. *)
    (* field numbers in dictionary file: *)
    setcodesN, fieldnameN, filenameN, fieldIDN, keynumN, typeN, widthN,
    chWidthN, choiceHeadN, reqN,
    zoomfileN, longnameN, tableheadN, fielddecN, privacyN,
    authorizeN, lowlimitN, highlimitN : CARDINAL;

    recCountInSubDict : CARDINAL;    (* index to non-deleted records (dict) *)
    maxRecsRead : CARDINAL;          (* actual number of records read *)
    result : DBMisc.RealNumType;     (* GetDBReal distinguishes blanks *)
    testForBlanks : ARRAY [0..20] OF CHAR;    (* holds number *)
    dbfPath, dbLongName  : LongFileName;


  PROCEDURE GetDbfPath() : BOOLEAN;
    (* Read the environment variable specified in BuildDictionary param. *)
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


  PROCEDURE ConcatPathAndName( VAR dbName : ARRAY OF CHAR);
    (* Assumes that dbfPath has already been set. *)
  BEGIN
    M2Strings.Concat( dbfPath, dbName, dbLongName);
  END ConcatPathAndName;


  PROCEDURE GetTokenFromDictFileRec( fieldnum : CARDINAL;
                                     VAR str : ARRAY OF CHAR);
    (* gets required field from dictionary file, trims blanks, and *)
    (* makes upper case *)
  BEGIN
    DBMisc.GetRequiredField( dictDBP, fieldnum, str);
    StrEdit.CrunchBlanks( str);
    StrEdit.CAPstr( str);
  END GetTokenFromDictFileRec;


  PROCEDURE OpenError( text, file, field : ARRAY OF CHAR) : BOOLEAN;
    (* Error handler processing dictionary file. *)
    (* Convention: This should be called at the lowest level possible. *)
  BEGIN
    DbaseDictionary.ErrorWarn( "Can't process data dictionary ", filename, text,
                               file, field);
    RETURN FALSE;
  END OpenError;


  PROCEDURE LoadDictError( str : ARRAY OF CHAR) : BOOLEAN;
    (* Consolidate location of error messages from LoadDictArrayRow *)
  BEGIN
    WITH dictInfoPtr^[recCountInSubDict]  DO
      RETURN OpenError( str, DI.fileName, DI.fieldName);
    END;
  END LoadDictError;





  PROCEDURE OpenDicDBFile() : BOOLEAN;
    (* try to open the dictionary file. *)

    VAR
      fieldMissing : BOOLEAN;
      missingFields: ARRAY [0..100] OF CHAR;

    PROCEDURE DicFieldNum( name : ARRAY OF CHAR; VAR fieldNum : CARDINAL);
    BEGIN
      IF NOT DBMisc.DBFieldNumber( dictDBP, name, fieldNum) THEN
        StrEdit.Append( missingFields, " ");
        StrEdit.Append( missingFields, name);
        fieldMissing := TRUE;
      END;
    END DicFieldNum;

  BEGIN (* procedure OpenDicDBFile *)
    ConcatPathAndName( filename);
    IF NOT DBMisc.NewDBFile( dictDBP, dbLongName, "",
                      FileModes.ReadAccess + FileModes.ShareRead)
       OR (dictDBP^.numofrecords > VAL(LONGINT, MAX(CARDINAL)))
    THEN
      RETURN OpenError( "Not found or corrupted", "","");
    END;
    fieldMissing  := FALSE;
    missingFields := "";
    DicFieldNum( "code",       setcodesN);
    DicFieldNum( "fieldname",  fieldnameN);
    DicFieldNum( "filename",   filenameN);
    DicFieldNum( "seq",        fieldIDN);
    DicFieldNum( "ky",         keynumN);
    DicFieldNum( "tp",         typeN);
    DicFieldNum( "len",        widthN);
    DicFieldNum( "chwd",       chWidthN);
    DicFieldNum( "choicehead", choiceHeadN);
    DicFieldNum( "rq",         reqN);
    DicFieldNum( "zoomfile",   zoomfileN);
    DicFieldNum( "longname",   longnameN);
    DicFieldNum( "tablehead",  tableheadN);
    DicFieldNum( "dec",        fielddecN);
    DicFieldNum( "pv",         privacyN);
    DicFieldNum( "auth",       authorizeN);
    DicFieldNum( "lowlimit",   lowlimitN);
    DicFieldNum( "highlimit",  highlimitN);
    IF fieldMissing THEN
      DBMisc.DisposeDBFile(dictDBP);
      RETURN OpenError( "Missing essential fields", "", missingFields);
    END;
    RETURN TRUE;
  END OpenDicDBFile;



  PROCEDURE OpenSubFile
            (     fname        : ARRAY OF CHAR;
              VAR fileHead     : DbaseDictionary.FileHeader
            )                  : BOOLEAN;
    (* Given the (short) filename of a subfile, open it and fill in header. *)
  BEGIN
    WITH fileHead DO
      M2Strings.Assign( fname, FIL.fileName);
      ConcatPathAndName( fname);
      IF NOT DBMisc.NewDBFile( FIL.subFile, dbLongName, "",
                      FileModes.RWAccess + FileModes.ShareRead)
      THEN
        RETURN OpenError( "DBase data file not found or badly formatted",
                          fname, "");
      END;

    END;
    RETURN TRUE;
  END OpenSubFile;


  PROCEDURE ReadDictFileToArray() : BOOLEAN;
    (* Read and load all records in the dictionary file into the temporary *)
    (* dictionary array, which is then used to create the actual dictionary *)
    (* Memory is allocated at the end of the procedure when the number of *)
    (* files and fields within them are known from the pass through the *)
    (* dbase dictionary file. *)
    (* Will terminate pgm if memory not available. *)
    (* Will return false if dictionary is corrupted. *)
    (* If it returns (true or false) dictInfoPtr^ will have been allocated. *)
    VAR
      countFields : ARRAY [1..DbaseDi0.MaxFiles] OF CARDINAL;
        (* collects the counts of the number of fields per file; later *)
        (* inserted into the file header. *)
      recnoInFile : LONGINT;
      subfileCount : CARDINAL;         (* count the subfiles in dict file *)
      fileNumber : CARDINAL;           (* index into file header array *)
      prevFieldID : CARDINAL;          (* Field ID from previous record *)
      dictArraySize : CARDINAL;        (* memory to allocate to dict array *)

    PROCEDURE LoadDictArrayRow(tentAuth : CARDINAL) : BOOLEAN;
      (* reads dictionary file record into the temporary array row.  Fields *)
      (* are converted from strings where necessary; if this fails, returns *)
      (* FALSE. *)
      (* tentAuth is the tentative authorization level, which was found *)
      (* when the codes were examined to see whether to include this record. *)
      VAR
        fieldID : CARDINAL;

      PROCEDURE CompareFileNames() : BOOLEAN;
        (* Sole purpose is to get around compiler restriction *)
      BEGIN
        IF PosUtils.Equal( dictInfoPtr^[recCountInSubDict-1].DI.fileName,
                           dictInfoPtr^[recCountInSubDict].DI.fileName )
        THEN
          RETURN( TRUE );
        ELSE
          RETURN( FALSE );
        END;
      END CompareFileNames;


      PROCEDURE MaxReal
              (     decimals     : INTEGER;           (* in - decimal places *)
                    FieldWidth   : CARDINAL         (* in - width of field *)
              )                  : REAL;
      (* computes the highest (positive) acceptable real number for field *)
      BEGIN
        RETURN( Numbers2.PowerOfTen( FieldWidth - 1 - CARDINAL(decimals) )
                - Numbers2.PowerOfTen( -decimals)
              );
      END MaxReal;



      PROCEDURE FieldIDInOrder
                (    subFile  : ARRAY OF CHAR;   (* subfile to check *)
                     id       : CARDINAL         (* id to be unique *)
                ) : BOOLEAN;
        (* look in the array read in so far and make sure that the given *)
        (* fieldID is unique within the subfile.  Subfiles are sorted by *)
        (* fieldID *)
      BEGIN
        (* first record is TRUE, of course *)
        IF (recCountInSubDict = 1) OR           (* short-circuiting here *)
           (NOT PosUtils.Equal( dictInfoPtr^[ recCountInSubDict-1].DI.fileName,
                                subFile ))
        THEN
          RETURN TRUE;
        END;
        (* ID's are in sorted order - only need to compare against prev *)
        IF id <= prevFieldID THEN
          RETURN FALSE;              (* shouldn't match - error *)
        END;
        (* made it to start without a match - only for first subfile *)
        RETURN TRUE;
      END FieldIDInOrder;


      PROCEDURE GetDictCard( fieldNum : CARDINAL; VAR result : CARDINAL;
                             str : ARRAY OF CHAR) : BOOLEAN;
        VAR
          erms : ARRAY [0..80] OF CHAR;
      BEGIN
        IF NOT DBMisc.GetDBCardinal( dictDBP, fieldNum, result) THEN
          M2Strings.Concat( str, " field corrupted", erms);
          RETURN LoadDictError( erms);
        END;
        RETURN TRUE;
      END GetDictCard;


      PROCEDURE ProcessRangeLimits() : BOOLEAN;
        (* Process the range data based on fieldType and fieldDec. *)
        CONST
          LowLimCorrupt = "Lower limit field corrupted";
          HighLimCorrupt = "Upper limit field corrupted";
          LimitsReversed = "Lower limit field is greater than upper limit";

      BEGIN
        WITH dictInfoPtr^[recCountInSubDict]  DO
          IF DI.fieldDec # 0 THEN      (** real *)

            IF NOT DBMisc.GetDBReal( dictDBP, lowlimitN, DI.lowLimit.realLimit,
                                       result)
            THEN
              IF result # DBMisc.MissingReal THEN
                RETURN LoadDictError( LowLimCorrupt);
              ELSE
                (* compute default low value for real limit *)
                DI.lowLimit.realLimit := -MaxReal( DI.fieldDec, DI.fieldLen-1);
              END;
            END;

            IF NOT DBMisc.GetDBReal( dictDBP, highlimitN,DI.highLimit.realLimit,
                                       result )
            THEN
              IF result # DBMisc.MissingReal THEN
                RETURN LoadDictError( HighLimCorrupt);
              ELSE
                (* compute default high value for real limit *)
                DI.highLimit.realLimit := MaxReal( DI.fieldDec, DI.fieldLen );
              END;
            END;

            IF DI.highLimit.realLimit < DI.lowLimit.realLimit THEN
              RETURN LoadDictError( LimitsReversed);
            END;

          ELSE           (** integer *)
            (* long integer; if cardinal range is needed, it will be
                checked at time of access, by DictData.ConvertAndValidateCard
            *)
            (* blanks automatically default to 0 *)
            IF NOT DBMisc.GetDBLongInt( dictDBP, lowlimitN,
                                                 DI.lowLimit.intLimit)
            THEN
                RETURN LoadDictError( LowLimCorrupt);
            END;

            GetTokenFromDictFileRec( highlimitN, testForBlanks );
            IF PosUtils.IsBlank( testForBlanks ) THEN
              DI.highLimit.intLimit := MAX(LONGINT); (* default = no limit. *)
            ELSIF NOT DBMisc.GetDBLongInt( dictDBP, highlimitN,
                                                 DI.highLimit.intLimit)
              THEN
                RETURN LoadDictError( HighLimCorrupt);
            END;
            IF DI.highLimit.intLimit < DI.lowLimit.intLimit THEN
              RETURN LoadDictError( LimitsReversed);
            END;
          END; (* if fieldDec *)
        END; (* with dictInfoPtr^ *)
        RETURN TRUE;
      END ProcessRangeLimits;



    BEGIN (* procedure LoadDictArrayRow *)
      WITH dictInfoPtr^[recCountInSubDict]  DO
        IF NOT GetDictCard( keynumN,   DI.keyn,     "KeyNum") OR
           NOT GetDictCard( widthN,    DI.fieldLen, "Width") OR
           NOT GetDictCard( fielddecN, DI.fieldDec, "Dec") OR
           NOT GetDictCard( chWidthN,  DI.choiceWid,"Choice width") OR
           NOT GetDictCard( fieldIDN,  fieldID,     "Field ID")
        THEN
          RETURN FALSE;
        END;
        IF NOT GetDictCard( privacyN,  DI.privacy,  "Privacy") THEN
          RETURN FALSE;
        END;
        IF tentAuth = 0 THEN
          RETURN LoadDictError(
                    "AUTH field does not match CODE field, or has zero");
        END;
        DI.authorize := tentAuth;
        IF DI.keyn > 0  THEN
          DI.authorize := keyAuthLevel;  (* key fields need highest auth. *)
        END;
        GetTokenFromDictFileRec( filenameN,  DI.fileName);
        GetTokenFromDictFileRec( fieldnameN, DI.fieldName);
        GetTokenFromDictFileRec( typeN,      DI.fieldType);
        GetTokenFromDictFileRec( zoomfileN,  DI.zoomFile );

        IF (DI.fieldType = 'N') AND NOT ProcessRangeLimits() THEN
          RETURN FALSE;
        END;

        DBFields.GetLogicalField( dictDBP^, reqN,      DI.req );
        DBMisc.GetRequiredField( dictDBP, longnameN, DI.longname );
        StrEdit.CrunchBlanks( DI.longname);    (* DONT capitalize this *)
        DBMisc.GetRequiredField( dictDBP, choiceHeadN, DI.choiceHead );

        (* Normalize table heading so that it does not begin or end *)
        (* with a delimiter "\" and has no unnecessary trailing blanks. *)
        DBMisc.GetRequiredField( dictDBP, tableheadN, DI.tableHead);
        StrEdit.CutLeadingChars(DbaseDictionary.HeadLineDelim, DI.tableHead);
        StrEdit.CutTrailingChars(" ", DI.tableHead);
        StrEdit.CutTrailingChars(DbaseDictionary.HeadLineDelim, DI.tableHead);

        (* now check that the sequence numbers are valid (rows in order) *)
        IF (recCountInSubDict > 1) AND CompareFileNames() THEN
          (* make sure fieldID is unique for this subfile *)
          IF NOT FieldIDInOrder( DI.fileName, fieldID )  THEN
            RETURN LoadDictError( "Field ID is not unique in subfile");
          END;
          IF countFields[subfileCount] >= DbaseDi0.MaxFields THEN
            RETURN LoadDictError( "Too many fields in subfile");
          END;
          INC( countFields[subfileCount] );
        ELSE
          (* Entered either on the first record or when the file name changes *)
          IF subfileCount >= DbaseDi0.MaxFiles THEN
            RETURN LoadDictError( "Too many subfiles");
          END;
          INC( subfileCount );
          countFields[ subfileCount ] := 1;
        END;
        DI.fieldSeq := countFields[subfileCount];
        prevFieldID := fieldID;
        (* this results in some redundancy, but saves time and code later *)
        DI.fileNum := subfileCount;
        RETURN( TRUE );
      END; (* with dictInfoPtr^ *)
    END LoadDictArrayRow;



    PROCEDURE RecordInSubDict(VAR authlevel : CARDINAL) : BOOLEAN;
      (* returns TRUE if the current dbase passdict record is in the *)
      (* sub-dictionary being loaded.  FALSE otherwise. *)
      (* Coding of sub-dictionaries:  Each record in the dbase file has *)
      (*   the field CODE, which has letters that group the record. *)
      (*   the "subDict" parameter contains the letters which are to be *)
      (*   included in the present sub-dictionary.  If any letter in *)
      (*   subDict matches any letter in CODE, the record is included *)
      (* The overall effect is to filter the dictionary records. *)
      (* Also sets authlevel based on the digit of the "AUTH" field *)
      (* whose location is the same as the code found in the CODE field. *)
      (* This will be zero if any screwups. *)
      (**** this documentation needs to be at a higher level as well *)
      VAR
        codesHere, authHere : ARRAY [0..9] OF CHAR;
        dig : CHAR;
        inx : CARDINAL;
    BEGIN
      (* get the sub-dictionary codes from the dictionary record. *)
      GetTokenFromDictFileRec( setcodesN, codesHere);
      GetTokenFromDictFileRec( authorizeN, authHere);
      (* do any of them match the subDict parameter? *)
      IF PosUtils.IsBlank( codesHere ) THEN
        RETURN FALSE;
      END;
      FOR inx := 0 TO M2Strings.Length( codesHere )-1 DO
        IF PosUtils.Present( codesHere[inx], subDict ) THEN
          dig := authHere[inx];
          authlevel := 0;
          IF (M2Strings.Length( codesHere) = M2Strings.Length(authHere)) AND
             PosUtils.IsNumericChar( dig)
          THEN
            authlevel := ORD(dig) - ORD("0");
          END;
          RETURN TRUE;                           (* use this record *)
        END;
      END; (* for inx *)
      RETURN FALSE;
    END RecordInSubDict;




  PROCEDURE AllocFileAndFieldMem;
    (* Now, all of the information is available about how many files and *)
    (* fields per file there are - go ahead and allocate all the memory *)
    VAR
      arrayMemoryReq : CARDINAL;       (* memory needed for temp. array *)
      keySeq : DbaseDictionary.KeyNumRange;
  BEGIN
    arrayMemoryReq := subfileCount * DbaseDi0.FileHeaderSize;
    WITH dictP^ DO
      IF NOT VStorage.DosAvail( arrayMemoryReq) THEN
        PassError.MemoryShortage( "array of file headers in dictionary", TRUE);
      END;
      VStorage.DosAlloc( DIC.fileHeaders, arrayMemoryReq);
      (* save subfileCount for future use and by destructors *)
      DIC.nFiles := subfileCount;

      (* loop through the subfiles, reserving memory for the fields in each *)
      FOR fileNumber := 1 TO subfileCount  DO
        WITH DIC.fileHeaders^[fileNumber] DO
          (* save the number of fields in this file and for destructors *)
          FIL.parentDict := dict;
          FIL.nFieldsInFile := countFields[ fileNumber];
          FIL.subFile := NIL;
          FIL.index   := DBMisc2.PDBX(NIL);
          FIL.nKeys   := 0;
          FOR keySeq := 1 TO DbaseDictionary.MaxKeyNum DO
            FIL.keys[keySeq] := 0;
          END;
          FIL.nHeadRows := 0;
          FIL.treatAsNew := FALSE;
          FIL.fileAuthLevel := 0;
          FIL.mySeqNum :=  fileNumber;
        END; (* with DIC.fileHeaders^ *)
      END; (* for fileNumber *)
    END; (* with dictP^ *)
    DbaseDi0.InitFieldHeads( dictP);  (* uses field counts in file heads *)
  END AllocFileAndFieldMem;


  VAR
    holdAuth : CARDINAL;     (* just passed between 2 procs here. *)

  BEGIN (* procedure ReadDictFileToArray *)
    (* Allocate space for the temporary array *)
    IF dictInfoPtr = NIL THEN
      dictArraySize := VAL( CARDINAL, dictDBP^.numofrecords) * DictFileRecSize;
      OvlTermProc.AllocateAuto( dictInfoPtr, dictArraySize,
                                "temp dictionary array");
    END;
    subfileCount := 0;
    recnoInFile  := 0L;
    recCountInSubDict := 0;
    WHILE recnoInFile < dictDBP^.numofrecords DO
      INC( recnoInFile );
      ModBase3.ReadDBRec( dictDBP^, recnoInFile);
      IF (NOT ModBase3.Deleted(dictDBP^)) AND RecordInSubDict(holdAuth) THEN
        IF recCountInSubDict >= MaxRecords THEN
          RETURN LoadDictError( "Too many records in subdictionary");
        END;
        INC( recCountInSubDict);
        IF NOT LoadDictArrayRow(holdAuth) THEN
          RETURN FALSE ;
        END;
      END;
    END;
    maxRecsRead := recCountInSubDict;
    AllocFileAndFieldMem;
    RETURN TRUE ;
  END ReadDictFileToArray;


  PROCEDURE ProcessDictRecord() : BOOLEAN;
    (* Process the current record in the dictionary file. *)
    (* Overall effect is to add a file header to the dictionary and open *)
    (* the corresponding dbase file, to add a field header for this  file, *)
    (* and validate the field descriptors in the data dictionary. *)
    VAR
      fieldHead : DbaseDictionary.FieldHeader;
      (* the following pointers is shared globally among the  *)
      (* local procedures.  Use of the pointer avoids having to copy the *)
      (* data from the temporary dictionary file array to local headers  *)
      (* and then copying the local headers into the dictionary arrays *)
      fileHeadPtr  : DbaseDictionary.FileHeaderPtr;

    (* The following 5 local procedures are only separated out for the *)
    (* sake of clarity. Each is called one time, in the order that they *)
    (* are defined here: *)

    PROCEDURE CheckFileName() : BOOLEAN;
      (* Gets file name from dictionary. Look up the file. *)
      (* If dbase file is not yet open, open it. Sets fileHead. *)
      VAR
        name : DbaseDictionary.FileNameType;
    BEGIN
      M2Strings.Assign( dictInfoPtr^[recCountInSubDict].DI.fileName, name );
      RETURN DbaseDictionary.GetFileHeader( dict, name, fileHeadPtr^) OR
             OpenSubFile( name, fileHeadPtr^)
    END CheckFileName;


    PROCEDURE CheckFieldName() : BOOLEAN;
      (* Assumes fileHead is set. Gets field name from dictionary.*)
      (* Sets 2 vars in the fieldHead: fieldName & fieldPos. *)
      (* Field name should not yet be in the field list for this file. *)
      (* Assumes that the dbase file for this subfile is open. *)
      (* Field name must be defined in the dbase file. *)
      VAR
        dumFieldHead : DbaseDictionary.FieldHeader;
        testFieldName : DbaseDictionary.FieldNameType;
    BEGIN
      WITH fileHeadPtr^ DO
        WITH fieldHead DO
          M2Strings.Assign( dictInfoPtr^[recCountInSubDict].DI.fieldName,
                            testFieldName);
          IF DbaseDictionary.GetFieldHeader( fileHeadPtr^, testFieldName,
                                             dumFieldHead)
          THEN
            RETURN OpenError( "Field name defined twice in dictionary",
                              FIL.fileName, testFieldName);
          ELSIF NOT DBMisc.DBFieldNumber( FIL.subFile, testFieldName,
                                          FLD.fieldPos)
          THEN
            RETURN OpenError( "Field is in dictionary but not in data file",
                              FIL.fileName, testFieldName);
          END;
        END; (* with fieldHead *)
      END; (* with fileHeadPtr^ *)
      RETURN TRUE;
    END CheckFieldName;


    PROCEDURE GetFieldDescriptors() : BOOLEAN;
      (* Copies fields from temporary dictionary file array into fieldHead *)
      (* dictionary. Includes numeric field validation, but not other *)
      (* validation. Also initializes all other fields in fieldHead. *)
      VAR
        keySeq : DbaseDictionary.KeyNumRange;
    BEGIN
      WITH fieldHead DO  (* Shorthand FLD *)
        (* this is the group of fields directly from the dictionary file *)
        (* array.  Preprocessed by LoadDictArrayRow *)
        WITH dictInfoPtr^[recCountInSubDict] DO       (* shorthand DI *)
          FLD.mySeqNum       := DI.fieldSeq;
          FLD.keyNum         := DI.keyn;
          FLD.width          := DI.fieldLen;
          FLD.fieldDec       := DI.fieldDec;
          FLD.choiceWid      := DI.choiceWid;
          FLD.privacyLevel   := DI.privacy;
          FLD.authorizeLevel := DI.authorize;
          FLD.fieldType      := DI.fieldType;
          FLD.required       := DI.req;
          FLD.lowLimit       := DI.lowLimit;
          FLD.highLimit      := DI.highLimit;
          M2Strings.Assign( DI.fieldName, FLD.fieldName );
          M2Strings.Assign( DI.choiceHead, FLD.choiceHead );
          M2Strings.Assign( DI.longname, FLD.fieldDesc );
          M2Strings.Assign( DI.tableHead, FLD.tableHeading );
        END;

        FLD.nHeadLines:= 1+ StrEdit2.CountChar(DbaseDictionary.HeadLineDelim, FLD.tableHeading);

        (* More zoom info will be filled in later if needed. Now, clear it. *)
        FLD.zoomFileSeq   := 0;
        FLD.nFieldsToZoom := 0;
        FOR keySeq := 1 TO DbaseDictionary.MaxKeyNum DO
          FLD.fieldsToZoom[keySeq] := 0;
        END;
      END; (* with fieldHead *)
      RETURN TRUE;
    END GetFieldDescriptors;

    PROCEDURE CompareToDbaseFile() : BOOLEAN;
      (* Check that the field type and width of this field, as specified *)
      (* in the dictionary, are the same as in the actual dbase file. *)
    BEGIN
      WITH fieldHead DO
        WITH fileHeadPtr^ DO
          WITH FIL.subFile^.fieldlist^[FLD.fieldPos] DO    (* modbase header *)
            IF (fldtype   # FLD.fieldType) OR
               (size      # FLD.width) OR
               (INTEGER(decplaces) # FLD.fieldDec )
            THEN
              RETURN OpenError(
                "Field definition is different than in dictionary",
                FIL.fileName, FLD.fieldName);
            END;
          END;
        END; (* with fileHeadPtr^ *)
      END; (* with fieldHead *)
      RETURN TRUE;
    END CompareToDbaseFile;


    PROCEDURE CheckKeyNum() : BOOLEAN;
      (* Validate keyNum for this field, and, if needed, update the key *)
      (* information for this file accordingly, in fileHead. *)
      (* Also forces the field to be required. *)
      (* Create an index for each primary key. *)
    BEGIN
      WITH fieldHead DO
        IF (FLD.keyNum > 0) THEN
          FLD.required := TRUE;
          (* Add this field as a key for this file. *)
          WITH fileHeadPtr^ DO
            IF (FLD.keyNum > DbaseDictionary.MaxKeyNum) OR
               (FIL.keys[FLD.keyNum] # 0)
            THEN
              RETURN OpenError( "KeyNum is too big or is duplicated",
                                FIL.fileName, FLD.fieldName);
            END;
          END;
          (* this is a key field, so mark it as such in the file header, *)
          (* and open an index for primary key. *)
          WITH fileHeadPtr^ DO
            FIL.keys[FLD.keyNum] := fieldHead.FLD.mySeqNum;
            FIL.nKeys := Numbers.Max(FIL.nKeys, FLD.keyNum);
            ConcatPathAndName( FIL.fileName);
            IF (FLD.keyNum = 1) AND
              NOT DBMisc2.NewDBIndex( FIL.index, "", dbLongName, FIL.subFile,
                              FLD.fieldPos,
                              FileModes.RWAccess + FileModes.ShareRead)
            THEN
              RETURN OpenError( "Cannot index dbase file", FIL.fileName,
                                FLD.fieldName);
            END;
          END;
        END; (* if keyNum *)
      END; (* with fieldHead *)
      RETURN TRUE;
    END CheckKeyNum;


  BEGIN (* procedure ProcessDictRecord *)
    WITH dictInfoPtr^[recCountInSubDict] DO    (* shorthand DI *)
      (* set the file and field headers to load based on recCountInSubDict *)
      fileHeadPtr :=  ADR( dictP^.DIC.fileHeaders^[DI.fileNum] );
      DbaseDictionary.GetFieldHeadBySeq( fileHeadPtr^, DI.fieldSeq, fieldHead);
    END;
    IF CheckFileName()       AND
       CheckFieldName()      AND
       GetFieldDescriptors() AND
       CompareToDbaseFile()  AND
       CheckKeyNum()
    THEN
      WITH fileHeadPtr^ DO
        WITH fieldHead DO
          (* update max num of rows needed for column headings for this file. *)
          FIL.nHeadRows := Numbers.Max( FIL.nHeadRows, FLD.nHeadLines);

          (* update file authorization level if field is not a key: *)
          IF (FLD.keyNum = 0) THEN
            FIL.fileAuthLevel := Numbers.Max( FIL.fileAuthLevel,
                                              FLD.authorizeLevel);
          END;
        END;
      END; (* with fileHeadPtr^ *)
      DbaseDictionary.PutFieldHeadBySeq( fileHeadPtr^, fieldHead.FLD.mySeqNum,
                         fieldHead);
      RETURN TRUE;
    END; (* if CheckFileName *)
    RETURN FALSE;
  END ProcessDictRecord;


  PROCEDURE CheckIndexFields() : BOOLEAN;
    (* All fields have been entered into the dictionary record. *)
    (* Make sure no key sequence numbers have been skipped. *)
    (* I.e if a file has a key 3, it must also have keys 1 and 2. *)
    VAR
      fileHead : DbaseDictionary.FileHeader;
      fileSeq  : CARDINAL;
      keySeq   : CARDINAL;
  BEGIN
    FOR fileSeq := 1 TO dictP^.DIC.nFiles DO
      DbaseDictionary.GetFileHeadBySeq( dict, fileSeq, fileHead);
      WITH fileHead DO
        FOR keySeq := 1 TO FIL.nKeys DO
          IF FIL.keys[keySeq] = 0 THEN
            RETURN OpenError( "Missing key sequence number", FIL.fileName, "");
          END;
        END;
      END;
    END; (* for fileSeq *)
    RETURN TRUE;
  END CheckIndexFields;


  PROCEDURE ConnectZoomLinks() : BOOLEAN;
    (* Now connect the zoom links. *)
    (* A zoom field must be the same in both files, and it must be a key *)
    (* field in the zoomed-to file. All other key fields in the zoomed-to *)
    (* file must also be in the zoomed-from file. *)
    VAR
      fileHead,
      fileHeadZoom  : DbaseDictionary.FileHeader;
      fieldHead   : DbaseDictionary.FieldHeader;
      fileSeq, fieldSeq : CARDINAL;
      reccount    : CARDINAL;
      zoomFile  : DbaseDictionary.FileNameType;

    PROCEDURE ZoomError( text : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      RETURN OpenError( text, fileHead.FIL.fileName, fieldHead.FLD.fieldName);
    END ZoomError;


    PROCEDURE CheckZoomKeys() : BOOLEAN;
      (* Check each key field in zoom-to-file. It must be matched in the *)
      (* zoom-from file, and one of these keys must be the zoom-from field.*)
      VAR
        fieldHeadZoom,                (* zoom key (key field in zoom file) *)
        fieldHead2     : DbaseDictionary.FieldHeader;
                                (* field in from file, match zoom key*)
        keySeq         : DbaseDictionary.KeyNumRange;
        zoomFieldMatched : BOOLEAN;
        dumbool        : BOOLEAN;
    BEGIN
      zoomFieldMatched := FALSE;
      WITH fileHeadZoom DO
        FOR keySeq := 1 TO FIL.nKeys DO
          (* for each key in the zoom-to file... *)
          DbaseDictionary.GetFieldHeadBySeq( fileHeadZoom, FIL.keys[keySeq],
                             fieldHeadZoom);
          (* If the zoom field has same name as the key field, match them. *)
          (* Else, match the key with a field with same name as key field. *)
          (* Else, match zoom field anyway, except can't match it twice.*)
          fieldHead2 := fieldHead;
          IF NOT PosUtils.Equal( fieldHeadZoom.FLD.fieldName,
                                     fieldHead.FLD.fieldName)
          THEN
            dumbool := DbaseDictionary.GetFieldHeader( fileHead,
                                       fieldHeadZoom.FLD.fieldName, fieldHead2);
          END;
          IF fieldHead2.FLD.mySeqNum = fieldHead.FLD.mySeqNum THEN
            IF zoomFieldMatched THEN
              (* the fact that it tried to match twice implies a mismatch. *)
              RETURN ZoomError(
                "Key field in zoom file is not matched in this file");
            END;
            zoomFieldMatched := TRUE;
          END;

          (* make sure the field descriptors match in the 2 files: *)
          IF (fieldHead2.FLD.fieldType # fieldHeadZoom.FLD.fieldType) OR
              (fieldHead2.FLD.width     # fieldHeadZoom.FLD.width    )
          THEN
            RETURN ZoomError(
               "Key field in zoom file is different than field in this file");
          END;
          fieldHead.FLD.fieldsToZoom[keySeq] := fieldHead2.FLD.mySeqNum;
        END; (* for keySeq *)
        fieldHead.FLD.nFieldsToZoom := FIL.nKeys;
        IF NOT zoomFieldMatched THEN
          RETURN ZoomError( "Zoom field is not a key in file zoomed to");
        END;
      END; (* with fileHeadZoom *)
      RETURN TRUE;
    END CheckZoomKeys;



  BEGIN (* procedure ConnectZoomLinks *)
    reccount := 0;
    FOR fileSeq := 1 TO dictP^.DIC.nFiles DO
      DbaseDictionary.GetFileHeadBySeq( dict, fileSeq, fileHead);
      FOR fieldSeq := 1 TO fileHead.FIL.nFieldsInFile DO
        INC( reccount );
        M2Strings.Assign( dictInfoPtr^[reccount].DI.zoomFile, zoomFile );
        IF NOT PosUtils.IsBlank(zoomFile) THEN
          DbaseDictionary.GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
          IF NOT DbaseDictionary.GetFileHeader( dict,zoomFile,fileHeadZoom)
          THEN
            RETURN ZoomError( "Zoom to a file which is not in dictionary");
          END;
          fieldHead.FLD.zoomFileSeq := fileHeadZoom.FIL.mySeqNum;
          IF NOT CheckZoomKeys() THEN
            RETURN FALSE;
          END;
          (* The zoom links have been made; put the field header back  *)
          (* with these links added. *)
          DbaseDictionary.PutFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
        END; (* if NOT *)
      END; (* for fieldSeq *)
    END; (* for fileSeq *)
    RETURN TRUE;
  END ConnectZoomLinks;


  PROCEDURE CloseDictionaryFudge() : BOOLEAN;
    (* Closes the dictionary and releases its storage. The purpose *)
    (* of this proc is to call DbaseDictionary.CloseDictionary, *)
    (* and get around the type checking restrictions for an opaque var. *)
    (* Also disposes of the temp mem array and of the dictionary file mem. *)
    (* and of the dictionary db file (which is distinct from the dictionary.)*)
    (* Always returns FALSE *)
  BEGIN
    DBMisc.DisposeDBFile( dictDBP);
    DbaseDictionary.CloseDictionary( dict);
    RETURN FALSE;
  END CloseDictionaryFudge;



BEGIN (* procedure BuildDictionary *)
  IF NOT (GetDbfPath() AND OpenDicDBFile()) THEN
    RETURN FALSE;
  END;

  VStorage.DosAlloc( dictP, SIZE(dictP^)); (* Close..Fudge releases this. *)
  dict := DbaseDi0.ToDictType(dictP); (* bypass type incompatibility. *)
  dictP^.DIC.init := DbaseDi0.InitValDict;
  dictP^.DIC.nFiles := 0;
  (* Read and process all records in the dictionary *)
  IF NOT ReadDictFileToArray() THEN   (* Note: this contains a big Mem Lock *)
    RETURN CloseDictionaryFudge();
  END;
  recCountInSubDict := 1;

  PassError.DisplayCountMsg( "Processing dictionary codes ", subDict,
                             ", record ");
  WHILE recCountInSubDict <= maxRecsRead DO
    PassError.DisplayCount( recCountInSubDict);
    IF NOT ProcessDictRecord() THEN
      PassError.StopWaitingPlease;
      RETURN CloseDictionaryFudge();
    END;
    INC( recCountInSubDict );
  END;
  PassError.StopWaitingPlease;

  IF NOT (CheckIndexFields() AND ConnectZoomLinks()) THEN
    RETURN CloseDictionaryFudge();
  END;

  (* Can now release memory for temporary dictionary file array. *)
  DBMisc.DisposeDBFile( dictDBP);
  RETURN TRUE;
END BuildDictionary;

BEGIN (* module *)
  dictInfoPtr := NIL;
END DicBuild. (* implementation module *)
(* CRC = 44557; 98 09 25 12 47 54 *)