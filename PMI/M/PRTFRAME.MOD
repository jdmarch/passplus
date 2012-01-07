(*Start of JPI directives :
(*$D DATA*)
(*$M ScrnSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE PrtFrame;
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


IMPORT FileIO;
IMPORT GenLists;
IMPORT ListWrite;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT Numbers;
IMPORT ScrnTypes;
IMPORT ScrnUtl1;
IMPORT StrEdit;
IMPORT StringIO;
IMPORT SYSTEM;

  PROCEDURE PrintDisplayFrame(VAR TheFrame: ScrnTypes.DisplayFrame;
      FilHandl, LeftMargin : CARDINAL);
    (* Prints the screen in frecord to the passed file handle *)

      VAR
        BlankStr, TmpStr, String: ARRAY [0..255] OF CHAR;
        ImageCount, leng, cnt, EdWindowWidth, EdWindowHeight,
            TypeCode: CARDINAL;
        TxtList, TmpList : GenLists.GenList;
        ImageRec: ScrnTypes.ImageElement;
        FieldRec: ScrnTypes.InputFieldRecord;

    PROCEDURE PrintAt( col, row: CARDINAL; TheTxt : ARRAY OF CHAR);
      BEGIN
        WHILE GenLists.ListLength( TxtList) < row DO
          (* add new lines needed before this write *)
          GenLists.ListInsert( '', GenLists.StrCode, TxtList, row);
        END;
        GenLists.GetElmt( TxtList, row, TmpStr, TypeCode);
        leng := M2Strings.Length( TmpStr);
        IF col > leng THEN
          (* if adding at end of line *)
          StrEdit.SetLength( BlankStr, col - leng - 1);
          StrEdit.Append( TmpStr, BlankStr);
          StrEdit.Append( TmpStr, TheTxt);
        ELSE
          (* insert into existing line *)
          M2Strings.Delete( TmpStr, col-1, M2Strings.Length( TheTxt));
          M2Strings.Insert( TheTxt, TmpStr, col-1);
        END;
        GenLists.ListReplace( TmpStr, GenLists.StrCode, TxtList, row);
      END PrintAt;

    BEGIN (* PrintDisplayFrame *)
      LowLevel.Fill( SYSTEM.ADR( BlankStr), HIGH(BlankStr) + 1, ' ');
      IF ScrnUtl1.NumberOfImages( TheFrame ) = 0 THEN
        RETURN;
      END;
      GenLists.NewList( TxtList);
      ImageCount := 1;
      REPEAT
        ScrnUtl1.GetImageRec( TheFrame, ImageCount, ImageRec );
        IF (ImageRec.field = 0) THEN
          PrintAt( ImageRec.col, ImageRec.row, ImageRec.text );
        ELSIF ScrnUtl1.ListFromEdField(TheFrame, ImageRec.field, TmpList) THEN
          EdWindowWidth := ScrnUtl1.FieldWidth( TheFrame, ImageRec.field );
          EdWindowHeight := GenLists.ListLength( TmpList );
          FOR cnt := 1 TO EdWindowHeight DO
            GenLists.GetElmt( TmpList, cnt, TmpStr, TypeCode );
            IF M2Strings.Length( TmpStr ) > EdWindowWidth THEN
              StrEdit.SetLength( TmpStr, EdWindowWidth );
            END;
            PrintAt( ImageRec.col, ImageRec.row + (cnt - 1), TmpStr );
          END;
        ELSE
          ScrnUtl1.GetFieldRec( TheFrame, ImageRec.field, FieldRec );
            (* Print choice name in all caps if it is selected;
               added 12 Oct 88, courtesy of Ulrik Schmidt. *)
          IF (FieldRec.typ = ScrnTypes.GroupMember) AND FieldRec.selected THEN
            StrEdit.AssignStr( ImageRec.text, String );
            StrEdit.CAPstr( String );
            PrintAt( ImageRec.col, ImageRec.row, String );
          ELSE
            PrintAt( ImageRec.col, ImageRec.row, ImageRec.text );
          END;
        END;
        INC( ImageCount );
      UNTIL (ImageCount > ScrnUtl1.NumberOfImages( TheFrame ) );
      leng := GenLists.ListLength( TxtList);
      FOR cnt := 1 TO leng DO
        (* write the text to the file *)
        GenLists.GetElmt( TxtList, cnt, TmpStr, TypeCode);
        StringIO.PrintMessage( FileIO.FillFile( FilHandl,
            LeftMargin, ' ' ) );
        StringIO.WriteEol( FilHandl, TmpStr);
      END;
      GenLists.DisposeList( TxtList);
    END PrintDisplayFrame;


  PROCEDURE PrintFrameData( VAR TheFrame: ScrnTypes.DisplayFrame;
      FileHandle, LeftMargin : CARDINAL );
    VAR
      FieldRec: ScrnTypes.InputFieldRecord;
      ImageRec: ScrnTypes.ImageElement;
      LastField, cnt : CARDINAL;
      TmpList: GenLists.GenList;
      duml: LONGINT;
    BEGIN
      LastField := ScrnUtl1.FieldListTotal( TheFrame );
      FOR cnt := 1 TO LastField DO
        ScrnUtl1.GetFieldRec( TheFrame, cnt, FieldRec );
        IF FieldRec.fnam[0] # 0C THEN
          StringIO.PrintMessage( FileIO.FillFile( FileHandle,
              LeftMargin, ' ' ) );
          StringIO.WriteStr( FileHandle, FieldRec.fnam );
          StringIO.WriteEol( FileHandle, ':' );
          CASE FieldRec.typ OF
            ScrnTypes.DispCode, ScrnTypes.StringCode,
                ScrnTypes.IntCode, ScrnTypes.RealCode:
              ScrnUtl1.GetFieldImageRec( TheFrame, cnt, ImageRec );
              StringIO.PrintMessage( FileIO.FillFile( FileHandle,
                  LeftMargin + 2, ' ' ) );
              StringIO.WriteEol( FileHandle, ImageRec.text );
          | ScrnTypes.GotoCode: (* do nothing *)
          | ScrnTypes.GroupMember:
              ScrnUtl1.GetFieldImageRec( TheFrame, cnt +
                  (ScrnUtl1.WhichChoiceNum( TheFrame, cnt ) -
                  1), ImageRec );
              StringIO.PrintMessage( FileIO.FillFile( FileHandle,
                  LeftMargin + 2, ' ' ) );
              StringIO.WriteEol( FileHandle, ImageRec.text );
          | ScrnTypes.EditorCode:
              IF ScrnUtl1.ListFromEdField(TheFrame, cnt, TmpList) THEN
                ListWrite.PrintList( FileHandle, TmpList, LeftMargin + 2,
                    StringIO.CrLf );
              END;
          END;
        END;
      END;
    END PrintFrameData;


END PrtFrame.

