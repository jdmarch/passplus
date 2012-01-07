(*Start of JPI directives :
(*$D DATA*)
(*$M ModBase*)
  End of JPI directives*)

IMPLEMENTATION MODULE DBCopier;
  FROM M2Strings IMPORT
    Delete, Pos, Length, Assign, CompareStr, Concat;

  FROM SYSTEM IMPORT
    BYTE, ADR,  TSIZE, ADDRESS;

  FROM DBFields IMPORT
    ReplaceL, ReplaceD, GetLogicalField, GetDateField, Replace;

  FROM ErrorManager IMPORT
    WARN;

  FROM MemoFunctions IMPORT
    GetMemoField, ReplaceM;

  FROM ModBase3 IMPORT
    AppendBlank, Deleted, ReadDBRec, WriteDBRec, DBFile, DBFieldDescriptor,
    UpdateDBFile, GetField, CloseDBF, InitDBF, SetDBBuffer,OpenDBF;

  FROM FileIO IMPORT
    FindFile, FileOffSet, CreateFile, OpenFile, EndReached, BlockWrite,
    CloseHandle, SetFilePtr, FileExists, BlockRead;

  FROM StringIO IMPORT
     ErrorMessage, WriteStr, ReadStr, WriteEol, PrintMessage;

  FROM DBCreate IMPORT
    BuildDBF;

  FROM Drectory IMPORT
    RenameFile, DeleteFile;

  FROM LowLevel IMPORT
    Move;

  FROM VStorage IMPORT
    DosAlloc, DosDealloc;

  PROCEDURE DEALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
  BEGIN
    DosDealloc(loc,size);
  END DEALLOCATE;

  PROCEDURE ALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
  BEGIN
    DosAlloc(loc,size);
  END ALLOCATE;

  (* all routines assume dbase3 file naming conventions *)

  PROCEDURE CompareDescriptor
            ( VAR a,
                  b    : ARRAY OF DBFieldDescriptor;
                  size : CARDINAL                   ) : BOOLEAN;

  VAR
    i : CARDINAL;

  BEGIN
    FOR i := 0 TO size-1 DO
      IF CompareStr( a[i].name, b[i].name ) # 0
      THEN
        RETURN FALSE;
      END (* if CompareStr *);
      IF a[i].size # b[i].size
      THEN
        RETURN FALSE;
      END (* if a *);
      IF a[i].fldtype # b[i].fldtype
      THEN
        RETURN FALSE;
      END (* if a *);
      IF a[i].fldtype = 'N'
      THEN
        IF a[i].decplaces # b[i].decplaces
        THEN
          RETURN FALSE;
        END (* if a *);
      END (* if a *);
    END (* for *);
    RETURN TRUE;
  END CompareDescriptor;


  PROCEDURE DBPack
            ( VAR dbf : DBFile );

  VAR
    indexes:ADDRESS;
    pos,
    handle  : CARDINAL;
    TempDBF : DBFile;
    oldname,
    newname,
    string,
    memo    : ARRAY[ 0 .. 30 ] OF CHAR;


  BEGIN
    IF NOT OpenDBF(dbf)
    THEN
      WARN('Not able to open file in DBPack');
    END;
    indexes:=dbf.IndexList;
    (* Should consider a better Temp name system *)
    BuildDBF( '@@tempfi.dbf', dbf.fieldlist^,dbf.numberoffields, TempDBF );
    DBCopy( dbf, TempDBF, FALSE );
    CloseDBF( dbf );
    CloseDBF( TempDBF );
    PrintMessage( DeleteFile( dbf.name ) );
    IF dbf.hasmemo
    THEN
      Assign( dbf.name, string );
      pos := Pos( '.', string ) + 1;
      Delete( string, pos, 3 );
      Concat( string, 'DBT', string );
      PrintMessage( DeleteFile( string ) );
      PrintMessage( RenameFile( '@@tempfi.dbt', string ) );
    END (* if *);
    PrintMessage( RenameFile( '@@tempfi.dbf', dbf.name ) );
    dbf.IndexList:=indexes;
  END DBPack;


  PROCEDURE DBFieldCopy
            ( VAR Source     : DBFile;
              VAR Dest       : DBFile );

  VAR
    i,
    j          : CARDINAL;
    ok         : BOOLEAN;
    string     : POINTER TO ARRAY[ 0 .. 5000 ] OF CHAR;(* for memo *)
    SourceName,
    DestName   : ARRAY[ 0 .. 9 ] OF CHAR;

  BEGIN
    NEW(string);
    Dest.currentrec^[1] := Source.currentrec^[1];   (* copy delete mark *)
    FOR i := 1 TO Source.numberoffields DO
      FOR j := 1 TO Dest.numberoffields DO
        IF CompareStr( Source.fieldlist^[i].name, Dest.fieldlist^[j].name ) = 0
        THEN
          IF Source.fieldlist^[i].fldtype = Dest.fieldlist^[j].fldtype
          THEN
            IF Source.fieldlist^[i].fldtype = 'M'
            THEN
              GetMemoField( Source, i, string^ );
              ReplaceM( Dest, j, string^ );
            ELSE
              GetField( Source, i, string^, ok );
              Replace( Dest, j, string^ );
            END (* if *);
          END (* if *);
        END (* if *);
      END (* for *);
    END (* for *);
    DISPOSE(string);
  END DBFieldCopy;


  PROCEDURE DBCopy
            ( VAR Source      : DBFile;
              VAR Dest        : DBFile;
                  CopyDeleted : BOOLEAN );

  VAR

    CurRec        : LONGINT;
    oldbuffer,
    pos,i           : CARDINAL;
    CopyMemo,
    SameStructure,
    ok            : BOOLEAN;
    string        : ARRAY[ 0 .. 29 ] OF CHAR;
    OldSafety     : BOOLEAN;
    memo          : POINTER TO ARRAY[0..5000] OF CHAR;

  BEGIN
    IF NOT OpenDBF(Source)
    THEN
      WARN('Not able to open Source file in DBCopy');
    END;
    IF NOT OpenDBF(Dest)
    THEN
      WARN('Not able to open Dest file in DBCopy');
    END;
    oldbuffer:=Source.buffersize;
    SetDBBuffer( Source, 32000 );
    OldSafety:=Dest.Safety;
    Dest.Safety:=FALSE;
    IF Source.hasmemo AND Dest.hasmemo
    THEN
      CopyMemo := TRUE;
    ELSE
      CopyMemo := FALSE;
    END (* if Source.hasmemo *);
    SameStructure := FALSE;
    IF ( Source.numberoffields = Dest.numberoffields )
    THEN
      IF CompareDescriptor( Source.fieldlist^, Dest.fieldlist^,
                            Source.numberoffields )
      THEN
        SameStructure := TRUE;
      END (* if *);
    END (* if *);
    IF SameStructure AND CopyMemo
    THEN
      NEW(memo);
    END;
    CurRec := VAL( LONGINT, 1 );
    WHILE CurRec <= Source.numofrecords DO
      ReadDBRec( Source, CurRec );
      IF CopyDeleted OR NOT Deleted( Source )
      THEN
        AppendBlank( Dest );
        IF SameStructure
        THEN
          Move( Source.currentrec, Dest.currentrec, Source.length );
          IF CopyMemo
          THEN
            (* both structures are the same *)
            FOR i := 1 TO Dest.numberoffields DO
              IF Source.fieldlist^[i].fldtype = 'M'
              THEN
                GetMemoField( Source, i, memo^ );
                ReplaceM( Dest, i, memo^ );
              END (* if *);
            END (* for *);
          END (* IF COPY MEMO *);
        ELSE
          DBFieldCopy( Source,  Dest );
        END (* if *);
        WriteDBRec( Dest );
      END (* if *);
      INC( CurRec );
    END (* while *);
    Dest.Safety:=OldSafety;
    UpdateDBFile(Dest);
    IF SameStructure AND CopyMemo
    THEN
      DISPOSE(memo);
    END;
    SetDBBuffer( Source, oldbuffer );
  END DBCopy;



END DBCopier.
