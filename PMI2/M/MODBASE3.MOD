IMPLEMENTATION MODULE ModBase3;
(* *  ModBase *  Release 1.2 *  (c) Copyright 1986, 1987 Donald G. Fletcher
   (c) Copyright 1986, 1987 PMI *  4536 SE 50th *  Portland, Oregon 97206
   All Rights Reserved 
   
   Portions Copyright (c) Delta Software, 1988-1995.
   
   *  August 6, 1987 - modifications to use Logitech 3.0
   This Module exports a type called DBFile which contains pertinent
   information concerning the structure of the dBase file. All operations on a
   dBase data file must specify this parameter usually as an "alias" using the
   first 2 or 3 letters of the dBase Filename. Date of Last Modification: April
   16, 1987. Repertoire Input Output routines used.

   5/11/88 added safety to modbase if TRUE file integrity should
  be preserved as long as the power doesn't fail during a write;
  also added changes concerning memos to be finished later

   6/88 Changed to add transparent handling of memo files

   10/20/88 changes to add the following:
   Automatic updating of dbindexes
   Made fieldlist a pointer, and only allocate that as needed,
      saving quite a bit of memory
   Added appending flag to speed append operations
   Changed to make Opens automatic as needed

    April 9, 1991 - JDM - add fileChanged to header to avoid inappropriate
    updates to dbfile.

    November 25, 1992 - jdm - new types RecordPointer, DBBufferType.
      New dbBuffer replaces dbbuffer, and BufferOffset replaces BufferPtr.
      Change type of currentrec to RecordPointer. Eliminate SavePtr,
      readingBuffer, and procs SetCurrToDBBuffer & SetCurrToDBCur.
      The point of all this is to permit data buffer to be in EMS.
      Also eliminate type IndexCheckProcedure, procvar UpDateIndexes,
      record elements IndexList and appending, and procs SetCurrToDBCurr etc,
      because we do not use the ability to have indices automatically updated.
      Streamline AppendBlank by calling WriteDBRec instead of re-inventing
      the wheel.
    November 9, 1993 - jdm - in proc MakeDBFile, use EMS instead
      of stack for local var dbh, which is 4K! and can o/flow the stack.
  January 28, 1995 - use new fewer args to EnvironUtils.GetDate.
  March 2, 1995 - increase MaxField from 128 (dbase 3) to 255 (dbase 4)
    This also changes (implicitly): MaxHeaderLen, DBFieldArray, and
    DBFile.fieldlist
    Add error checking in ALLOCATE, because with big records, we are more
    likely to run out of memory (allocation sizes varies with db structure).
    Qualify imports.

 *)

  FROM SYSTEM IMPORT ADDRESS, ADR, TSIZE, SIZE;
  IMPORT M2Strings, StrEdit, EnvironUtils, FileIO, LowLevel, Numbers,
    ErrorManager, ErrorNames, VStorage, StringIO;
  IMPORT PassError;

  TYPE
    DBBufferType = VStorage.MemHandle; (* implement opaque type. *)

  CONST
    Blank           = " ";
    Null            = 0C;
    EndOfHeader     = 0DH;
    HdrLenPos       = 8;
    DatePosition    = 1;  (* position of the first byte of the last update *)
    RecNumLoPos     = 4;
    RecNumHiPos     = 6;
    FieldNameLength = 10;
    InitCode        =61353;

  (* ************************* EXPORTED PROCEDURES **************************)

  PROCEDURE InitDBF(filename: ARRAY OF CHAR; VAR alias:
      DBFile; BufferSize:CARDINAL; safety:BOOLEAN );


  BEGIN
    WITH alias DO
      open:=FALSE;
      fileChanged := TRUE; (* JDM: so DBCreate will cause update. *)
      MemoOpen:=FALSE;
      Safety:=safety;
      Init:=InitCode;
      M2Strings.Assign(filename,name);
      fieldlist:=NIL;
      currentrec:=NIL;
      BufferOffset:=MAX(CARDINAL);
      VStorage.NilHandle( dbBuffer);
      size:=0;
      buffersize:=BufferSize;
    END;

  END InitDBF;

  PROCEDURE SetDBSafetyOn(VAR alias: DBFile);
  BEGIN
    UpdateDBFile(alias);
    alias.Safety:=TRUE;
  END SetDBSafetyOn;

  PROCEDURE SetDBSafetyOff(VAR alias: DBFile);
  BEGIN
    alias.Safety:=FALSE;
  END SetDBSafetyOff;

  PROCEDURE DEALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
  BEGIN
    VStorage.DosDealloc(loc,size);
  END DEALLOCATE;


  PROCEDURE OpenDBF
            (  VAR alias    : DBFile  ):BOOLEAN;
    VAR
      firstbyte : CHAR;
      i         :CARDINAL;
      FileError : StringIO.ErrorMessage;

    PROCEDURE MemErrOpen;
      VAR
        msg : ARRAY [0..NameLen+20] OF CHAR;
    BEGIN
      M2Strings.Concat("opening dBase file ", alias.name, msg);
      PassError.MemoryShortage( msg, TRUE);
    END MemErrOpen;



    PROCEDURE ALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
    BEGIN
      IF NOT VStorage.DosAvail( size) THEN
        MemErrOpen;
      END;
      VStorage.DosAlloc(loc,size);
    END ALLOCATE;




    PROCEDURE MakeDBFile;
      VAR
        (* JDM changed dbh (large local var) to pdbh. *)
        pdbh : POINTER TO ARRAY[ 0 .. MaxHeaderLen - 1 ] OF CHAR;
        memHandle : VStorage.MemHandle;

      PROCEDURE ReadDBHeader;
      (* HeaderLength must always be 32n+2 where n is a number equal to one
         more than the number of fields in the record *)
      BEGIN
        FileIO.SetFilePtr( alias.fileID, FileIO.FromStart, 
                           VAL( LONGINT, HdrLenPos ) );
        FileError := FileIO.BlockRead( alias.fileID, ADR( alias.headerlength),
                                       2 );
        FileIO.SetFilePtr( alias.fileID, FileIO.FromStart, 0L );
        FileError := FileIO.BlockRead( alias.fileID, pdbh, alias.headerlength);
      END ReadDBHeader;


      PROCEDURE GetLastUpdate;
        VAR
          i : CARDINAL;
      BEGIN
        FOR i := 0 TO 2 DO
          alias.lastupdate[i] := ORD( pdbh^[1 + i] );
        END;   (* for *)
      END GetLastUpdate;


      PROCEDURE GetNumberOfRecords;
      BEGIN
        LowLevel.Move( ADR( pdbh^[4] ), ADR( alias.numofrecords ), 4 )
      END GetNumberOfRecords;


      PROCEDURE GetHeaderLength;
      BEGIN
        alias.headerlength := ( ORD( pdbh^[9] ) * 100H ) + ORD( pdbh^[8] );
      END GetHeaderLength;


      PROCEDURE GetRecordLength;
      BEGIN
        alias.length := ( ORD( pdbh^[11] ) * 100H ) + ORD( pdbh^[10] );
      END GetRecordLength;


      PROCEDURE GetFieldList;

        VAR
          j,
          k,
          fieldindex : CARDINAL;
          finished   : BOOLEAN;


        PROCEDURE InitFieldList;
        BEGIN
          FOR j := 1 TO alias.numberoffields DO
            LowLevel.Fill( ADR( alias.fieldlist^[j].name), FieldNameLength, 0C);
            alias.fieldlist^[j].fldtype := " ";
            alias.fieldlist^[j].size := 0;
            alias.fieldlist^[j].decplaces := 0;
            alias.fieldlist^[j].offset := 0;
            (* index position in CurrentRecord *)
          END;   (* FOR *)
        END InitFieldList;

      BEGIN (* GetFieldList *)
        alias.numberoffields:= (alias.headerlength DIV 32)-1;
        ALLOCATE(alias.fieldlist,
          (TSIZE(DBFieldArray)DIV MaxField)*(alias.numberoffields));
        InitFieldList;
        alias.fieldlist^[1].offset := 2;
        finished := FALSE;
        FOR j:=1 TO alias.numberoffields DO
          fieldindex := ( j - 1 ) * 32;
          k := 0;
          LowLevel.Move( ADR( pdbh^[32 + fieldindex] ), 
                         ADR( alias.fieldlist^[j].name ),
                         FieldNameLength );
          alias.fieldlist^[j].fldtype := pdbh^[43 + fieldindex];
          alias.fieldlist^[j].size := ORD( pdbh^[48 + fieldindex] );
          (* Get fieldsize *)
          alias.fieldlist^[j].decplaces := ORD( pdbh^[49 + fieldindex] );
          (* Get number of decimal places *)
          IF j > 1
          THEN
            alias.fieldlist^[j].offset := alias.fieldlist^[j - 1].offset +
                                         alias.fieldlist^[j - 1].size;
          END;   (* IF *)
        END;   (* for *)
      END GetFieldList;

    BEGIN (* MakeDBFile *)
      (* JDM - use VStorage instead of local (stack) var for dbh/pdbh *)
      IF NOT VStorage.AllocMem( memHandle, SIZE( pdbh^)) THEN
        MemErrOpen;
      END;
      pdbh := VStorage.LockMem( memHandle);
      ReadDBHeader;
      (* Fill out the Record *)
      GetNumberOfRecords;
      GetLastUpdate;
      GetRecordLength;
      GetHeaderLength;
      GetFieldList;
      VStorage.UnLockMem( memHandle);
      VStorage.DeallocMem( memHandle, SIZE( pdbh^));
    END MakeDBFile;

    (* Procedure Description -- OpendBF -- Looks up a file with the parameter
       given as a name -- Checks to see if it is a dBaseIII type file --
       Creates a record of the type DBFile containing the pertinent information
       from the header of the dBase File -- If the file is already opened it
       does nothing *)

  BEGIN (* OpenDBF *)
    IF alias.Init=InitCode
    THEN
      IF alias.open
      THEN
        RETURN TRUE;
      END;
    ELSE
      ErrorNames.WarningName("DBOpen");
    END;
    IF FileIO.OpenFile( alias.fileID, alias.name ) # StringIO.NoError
    THEN
      RETURN FALSE;
    END;
    (* make sure the file is a dBase file *)
    IF StringIO.NoError # FileIO.BlockRead( alias.fileID, ADR( firstbyte ), 1 )
    THEN
      RETURN FALSE
    END;
    IF ( firstbyte = CHR( 03H ) )
    THEN
      alias.hasmemo := FALSE;
      alias.open := TRUE;
    ELSIF ( firstbyte = CHR( 83H ) )
    THEN
      alias.hasmemo := TRUE;
      alias.open := TRUE;
    ELSE
      FileError := FileIO.CloseHandle( alias.fileID );
      alias.open := FALSE;
      RETURN FALSE;
    END;   (* IF *)
    (* construct a dBFileDesc *)
    IF alias.open
    THEN
      MakeDBFile;
      ALLOCATE( alias.currentrec, alias.length );
      IF alias.numofrecords=0L
      THEN
        alias.currentrecnum:=0L;
      ELSE
        alias.currentrecnum:=1L;
      END;
      alias.NumRecords :=  0 ;
      alias.start := 0L;
      alias.size := 0;
      SetDBBuffer(alias,alias.buffersize);
      IF alias.hasmemo THEN
        alias.MemoOpen:=FALSE;
        M2Strings.Assign(alias.name,alias.MemoName);
        i:=M2Strings.Pos( ".", alias.MemoName);
        IF i<=HIGH(alias.MemoName)  THEN
          alias.MemoName[i]:=0C;
        END;
        StrEdit.Append(alias.MemoName,'.DBT' );
      END;
    END;   (* IF alias.open *)
    alias.fileChanged := FALSE;         (* JDM *)
    RETURN TRUE;
  END OpenDBF;

  PROCEDURE SetDBBuffer(VAR alias:DBFile ;BufferSize:CARDINAL );
    VAR 
      bufAdr : ADDRESS;
  BEGIN
    alias.buffersize:=BufferSize;
    IF alias.open THEN
    IF alias.size#0
    THEN
      VStorage.DeallocMem(alias.dbBuffer, alias.size );
    END;
    (* calculate buffer size *)
    alias.MaxRecords := BufferSize DIV alias.length ;
    IF alias.MaxRecords=0
    THEN
      alias.MaxRecords:=1;
    END;
    alias.size := alias.MaxRecords  *
                          alias.length;

    IF NOT VStorage.AllocMem(alias.dbBuffer, alias.size ) THEN
      PassError.MemoryShortage("processing dBase file", TRUE);
    END;
    alias.start:=0L;
    alias.NumRecords:=0;
    IF alias.numofrecords > 0L THEN
      ReadDBRec( alias, alias.currentrecnum ); (* read current record *)
    ELSE
      alias.BufferOffset := 0;
      LowLevel.Fill(  alias.currentrec, alias.length, 0C );
      bufAdr := VStorage.LockMem( alias.dbBuffer);
      (* Clear the whole buffer, jdm. Formerly, just cleared length bytes: *)
      LowLevel.Fill(  bufAdr, alias.size, 0C );
      VStorage.UnLockMem( alias.dbBuffer);
    END (* if alias.numofrecords *);
   END;
  END SetDBBuffer;

  PROCEDURE UpdateDBHeader(VAR alias :DBFile );
  VAR
    month,
    day,
    year    : CARDINAL;
    datestr : ARRAY[ 1 .. 3 ] OF CHAR;

    FileError : StringIO.ErrorMessage;

  BEGIN
    IF NOT alias.open OR NOT alias.fileChanged   (* JDM *)
    THEN
      RETURN;
    END (* if not alias.open *);

    EnvironUtils.GetDate( month, day, year);
    FileIO.SetFilePtr( alias.fileID, FileIO.FromStart, 
                       VAL(LONGINT, DatePosition));
    datestr[1] := CHR( year MOD 100 );
    datestr[2] := CHR( month );
    datestr[3] := CHR( day );
    FileError := FileIO.BlockWrite( alias.fileID, ADR( datestr ), 3 );
    FileError := FileIO.BlockWrite( alias.fileID, ADR( alias.numofrecords), 4);
    FileError := FileIO.BlockWrite( alias.fileID, ADR( alias.headerlength), 2);
    alias.fileChanged := FALSE;        (* JDM *)
  END UpdateDBHeader;

  PROCEDURE UpdateDBFile(VAR alias :DBFile);

  BEGIN
    IF alias.open
    THEN
      UpdateDBHeader(alias);
      FileIO.UpdateDisk(alias.fileID);
      IF alias.MemoOpen
      THEN
        FileIO.UpdateDisk(alias.MemoHandle);
      END;
    END;
  END UpdateDBFile;

  PROCEDURE CloseDBF
            ( VAR alias : DBFile );
  (* updates the header and closes the file *)
   VAR
    FileError : StringIO.ErrorMessage;

  BEGIN
    IF NOT alias.open
    THEN
      RETURN;
    END (* if not alias.open *);
    UpdateDBHeader(alias);
    DEALLOCATE(alias.fieldlist,
      (TSIZE(DBFieldArray)DIV MaxField)*(alias.numberoffields));
    VStorage.DeallocMem( alias.dbBuffer, alias.size );
    DEALLOCATE( alias.currentrec, alias.length );
    FileError := FileIO.CloseHandle( alias.fileID );
    IF alias.MemoOpen
    THEN
      FileError := FileIO.CloseHandle( alias.MemoHandle );
      alias.MemoOpen := FALSE;
    END;
    alias.open := FALSE;
  END CloseDBF;

(*$O- *)

  PROCEDURE ReadDBRec
            ( VAR alias  : DBFile;
                  recnum : LONGINT );
  (* deposits the fetched string in the currentrec field of alias *)

  VAR
    recordpos : LONGINT;
    long1,long2 :LONGINT;
    FileError : StringIO.ErrorMessage;
    bufAdr : ADDRESS;

  BEGIN
    IF NOT alias.open
    THEN (* check to make sure the file is open *)
      ErrorNames.WarningName("DBOpen");
    END;
    (* compiler bug forced braking down *)
    long1:= recnum - alias.start;
    long2:=VAL(LONGINT,alias.NumRecords) - 1L;
    IF ( long1 < 0L ) OR (long1 > long2) THEN
      (* is not in buffer *)
      IF  ( recnum > alias.numofrecords ) OR (recnum = 0L) THEN
        ErrorManager.WARN( "Record number out of range in ReadDBRec" )
      END;   (* IF *)
      IF VAL(LONGINT,alias.MaxRecords) > alias.numofrecords THEN(* underflow *)
        alias.start := 1L;
        alias.NumRecords := VAL(CARDINAL,alias.numofrecords);
      ELSE
        alias.NumRecords := alias.MaxRecords;
        IF recnum < alias.start THEN
          (* currec at top going down *)
          IF recnum > VAL(LONGINT,alias.MaxRecords) THEN
            alias.start := recnum - VAL(LONGINT,alias.MaxRecords) + 1L;
             (* 2 to give 1 overlap ??*)
          ELSE
            alias.start := 1L;
          END (* if recnum *);
        ELSE   (* recnum at bottom going up*)
          IF ( recnum + VAL(LONGINT,alias.MaxRecords) - 1L ) >
             alias.numofrecords
          THEN
            alias.start := alias.numofrecords - VAL(LONGINT,alias.MaxRecords)
                                   + 1L;
          ELSE
            alias.start := recnum;
          END ;
        END ;
      END;
      recordpos := ( alias.start - 1L ) *
           VAL( LONGINT,alias.length ) + VAL( LONGINT, alias.headerlength );
      FileIO.SetFilePtr( alias.fileID, FileIO.FromStart, 
                         VAL(LONGINT, recordpos));

      bufAdr := VStorage.LockMem( alias.dbBuffer);
      FileError := FileIO.BlockRead( alias.fileID,  bufAdr, 
                              alias.length * alias.NumRecords  );
      IF (FileError # StringIO.NoError) AND (FileError # StringIO.PartialRead)
      THEN
        VStorage.UnLockMem( alias.dbBuffer);
        ErrorManager.WARN( "Error reading dbase file");  
      END; (* if FileError *)
    ELSE
      (* required record is already in buffer. *)
      bufAdr := VStorage.LockMem( alias.dbBuffer);
    END (* if *);
    recordpos:=recnum - alias.start;
    alias.BufferOffset := alias.length * VAL( CARDINAL, recordpos );
    INC(bufAdr.OFFSET, alias.BufferOffset);
    (* Copy relevant portion of buffer into current record buffer *)
    LowLevel.Move( bufAdr, alias.currentrec, alias.length);
    VStorage.UnLockMem( alias.dbBuffer);
    alias.currentrecnum := recnum;
  END ReadDBRec;(*$O= *)


  PROCEDURE WriteDBRec
            ( VAR alias : DBFile );

  VAR
    recordpos : LONGINT;
    FileError : StringIO.ErrorMessage;
    bufAdr : ADDRESS;

  BEGIN
    IF NOT alias.open
    THEN (* check to make sure the file is open *)
      ErrorNames.WarningName("DBOpen");
    END;
    (* consider a return if currentrec^ equals contents of buffer (offset) *)
    (* Find the file position for the BEGINNING of the record *)
    recordpos := ( alias.currentrecnum - 1L ) * VAL( LONGINT,alias.length)
                  + VAL( LONGINT, alias.headerlength );
    FileIO.SetFilePtr( alias.fileID, FileIO.FromStart, VAL(LONGINT, recordpos));
    (* Write the current record *)
    FileError := FileIO.BlockWrite( alias.fileID, alias.currentrec,
                                    alias.length );
    IF FileError # StringIO.NoError THEN
      ErrorManager.WARN("Error writing to dbase file");
    END; (* if FileError *)
    (* copy into buffer *)
    bufAdr := VStorage.LockMem( alias.dbBuffer);
    INC( bufAdr, alias.BufferOffset);
    LowLevel.Move(alias.currentrec, bufAdr, alias.length);
    VStorage.UnLockMem( alias.dbBuffer);
    alias.fileChanged := TRUE;         (* JDM *)
    IF alias.Safety THEN
      (* Presumably, the reason there is no call to UpdateDBHeader here *)
      (* is that the record count is crucial but the update date is not. *)
      FileIO.UpdateDisk(alias.fileID);
      IF alias.MemoOpen THEN
        FileIO.UpdateDisk(alias.MemoHandle);
      END;
    END;
  END WriteDBRec;


  PROCEDURE GetField
            ( VAR alias       : DBFile;
                  fieldnumber : CARDINAL;
              VAR field       : ARRAY OF CHAR;
              VAR ok          : BOOLEAN       );
  (* operates on the currently active record *)

  VAR
    limit : CARDINAL;

  BEGIN
    (* Find offset of field *)
    IF ( fieldnumber <= alias.numberoffields ) AND ( fieldnumber > 0 )
    THEN
      WITH  alias.fieldlist^[fieldnumber] DO
        limit := Numbers.Min( HIGH( field )+1, size );
        LowLevel.Move( ADR( alias.currentrec^[ offset] ),
         ADR( field ), limit );
      END;
      IF ( limit <= HIGH( field ) )
      THEN
        field[limit] := 0C
      END (* if *);
      ok := TRUE;
    ELSE
      ok := FALSE
    END;   (* IF *)
  END GetField;

   (* $O- *)

  PROCEDURE AppendBlank
            ( VAR alias : DBFile );

  VAR
    pos : LONGINT;
    FileError : StringIO.ErrorMessage;

  BEGIN
    IF NOT alias.open
    THEN (* check to make sure the file is open *)
      ErrorNames.WarningName("DBOpen");
    END;
    (* Go to the end of the File *)
    (* set buffer values *)
    alias.NumRecords:=1;
    alias.BufferOffset := 0;
    INC( alias.numofrecords );
    alias.currentrecnum := alias.numofrecords;
    alias.start:=alias.numofrecords;
    LowLevel.Fill(  alias.currentrec, alias.length, Blank );
    WriteDBRec( alias);
    IF alias.Safety THEN
      alias.fileChanged := TRUE;         (* JDM *)
      UpdateDBHeader(alias);
    END;
  END AppendBlank;

  (* $O= *)


  PROCEDURE DeleteRecord
            ( VAR alias : DBFile );

  BEGIN
    alias.currentrec^[1] := '*';
    WriteDBRec( alias );
  END DeleteRecord;


  PROCEDURE UnDeleteRecord
            ( VAR alias : DBFile );

  BEGIN
    alias.currentrec^[1] := Blank;
    WriteDBRec( alias );
  END UnDeleteRecord;


  PROCEDURE Deleted
            ( VAR alias : DBFile ) : BOOLEAN;

  BEGIN
    RETURN alias.currentrec^[1] = '*';
  END Deleted;

BEGIN
END ModBase3.
(* CRC = 50557; 95 03 03 07 38 30 *)
