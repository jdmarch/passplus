(*Start of JPI directives :
(*$D DATA*)
(*$M FileSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE NdxTypes;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)

FROM ErrorNames IMPORT WarningName;
FROM GenLists IMPORT NilList;
FROM Numbers IMPORT Lc;
FROM SYSTEM IMPORT TSIZE;
FROM VStorage IMPORT DosAlloc, DosAvail;

CONST
  InitKey = 46102;
    (*Arbitrary value.*)

  PROCEDURE CheckInit( NdxFile: NdxFileType );
    BEGIN
      IF (NdxFile = NIL) OR
         (NdxFile^.InitCheck # InitKey) THEN
        WarningName('BadNdx');
      END;
    END CheckInit;

  PROCEDURE InitNdxFile( VAR NdxFile: NdxFileType );
    BEGIN
      IF DosAvail( TSIZE(NdxRecord) ) THEN
        DosAlloc( NdxFile, TSIZE(NdxRecord) );
      ELSE
        WarningName( 'Mem' );
      END;
      NdxFile^.name := '';
      NdxFile^.handle := 0;
      NdxFile^.SafetyOn := FALSE;
      NdxFile^.InitCheck := InitKey;
      NdxFile^.NdxFilePtr := Lc( 0 );
      NdxFile^.UpdateNeeded := FALSE;
      NdxFile^.BufRecName := '';
      NilList( NdxFile^.Ndx );
      NilList( NdxFile^.AltKeys );
      NilList( NdxFile^.ListBuf );
      NilList( NdxFile^.StructLst );
      NdxFile^.FileBufPtr := NIL;
      NdxFile^.BufSizeNow := 0;
    END InitNdxFile;

END NdxTypes.
