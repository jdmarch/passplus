(*Start of JPI directives :
(*$D DATA*)
(*$M ListSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE ListWrite;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1986 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)


IMPORT Editor;
IMPORT ErrorManager;
IMPORT FileIO;
IMPORT GenLists;
IMPORT ListUtils;
IMPORT Numbers;
IMPORT PosUtils;
IMPORT ScrnTypes;
IMPORT StrConv;
IMPORT StringIO;
IMPORT SYSTEM;
IMPORT WindowPrims;

  PROCEDURE PrintList( fhandle: CARDINAL; TheList : GenLists.GenList;
      LeftMargin: CARDINAL; Separator: ARRAY OF CHAR );


    PROCEDURE PrintRecursive( fhandle: CARDINAL; TheList :
        GenLists.GenList; Separator: ARRAY OF CHAR; InSubList:
        BOOLEAN );
      VAR
        SubLeader, TmpStr : ARRAY [0..80] OF CHAR;
        SubList : GenLists.GenList;
        TmpSiz, cnt, ListLen, TypeCode, spot : CARDINAL;
        FirstTime: BOOLEAN;
        TmpAdr: SYSTEM.ADDRESS;

      BEGIN
        IF InSubList THEN
          StringIO.PrintMessage( FileIO.FillFile( fhandle,
              LeftMargin, ' ' ) );
          StringIO.WriteStr( fhandle, '{' );
        END;
        FirstTime := TRUE;
        spot := 1;
        ListLen := GenLists.ListLength(TheList);
        IF GenLists.ErrorFlag # GenLists.NoListError THEN
          ErrorManager.WARN('Uninitialized list?');
        END;
        REPEAT
          IF spot<=ListLen THEN
            GenLists.GetElmtAdr( TheList, spot, TmpAdr, TmpSiz, TypeCode );
            IF TypeCode=GenLists.ListCode THEN
              GenLists.GetChildList(TheList, spot, SubList);
              PrintRecursive( fhandle, SubList, Separator, TRUE);
            ELSE
              IF FirstTime THEN
                FirstTime := FALSE;
              ELSE
                StringIO.WriteStr( fhandle, Separator );
              END;
              IF TypeCode = GenLists.StrCode THEN
                ListUtils.GetStr( TheList, spot, TmpStr );
                IF PosUtils.Present( Separator, TmpStr ) THEN
                  StringIO.WriteStr( fhandle, '"' );
                  StringIO.WriteStr( fhandle, TmpStr );
                  StringIO.WriteStr( fhandle, '"' );
                ELSE
                  StringIO.PrintMessage( FileIO.FillFile( fhandle,
                      LeftMargin, ' ' ) );
                  StringIO.WriteStr( fhandle, TmpStr );
                END;
              ELSE
                StrConv.CardinalToStr( spot, 2, TmpStr );
                StringIO.PrintMessage( FileIO.FillFile( fhandle,
                            LeftMargin, ' ' ) );
                StringIO.WriteStr( fhandle, TmpStr );
                StringIO.WriteStr( fhandle, ':  ' );
                StringIO.WriteStr( fhandle, 'Size = ' );
                StrConv.CardinalToStr( TmpSiz, 4, TmpStr );
                StringIO.WriteStr( fhandle, TmpStr );
                StringIO.WriteStr( fhandle, '; Type = ' );
                StrConv.CardinalToStr( TypeCode, 0, TmpStr );
                StringIO.WriteStr( fhandle, TmpStr );
              END;
            END;
          END;
          INC(spot);
        UNTIL spot>ListLen;
        IF InSubList THEN
          StringIO.WriteStr( fhandle, '}' );
        END;
      END PrintRecursive;

    BEGIN  (* PrintList *)
      PrintRecursive( fhandle, TheList, Separator, FALSE );
        (*We don't call PrintList itself recursively because we
          don't want the CrLf from the WriteEol below to follow
          embedded lists.*)
      StringIO.WriteEol( fhandle, '' );
    END PrintList;


  PROCEDURE ShowList(TheList : GenLists.GenList);
    CONST
      col1 = 40;
      row1 = 2;
    VAR
      SavedScreen : WindowPrims.ScreenType;
      LineSize, dumtype, maxlength, BottomEdRow, TextRow1, CursorCol,
        CursorRow : CARDINAL;
      dumint : INTEGER;
      dumadr : SYSTEM.ADDRESS;
      TmpList : GenLists.GenList;
      ChangeMade, OldDoCounting : BOOLEAN;
      DummyFrame: ScrnTypes.DisplayFrame;

    BEGIN
      DummyFrame := NIL;
      OldDoCounting := Editor.DoCounting;
      Editor.DoCounting := FALSE;
      maxlength := 10;
      BottomEdRow := 1;
      WHILE BottomEdRow<=GenLists.ListLength(TheList) DO
        GenLists.GetElmtAdr(TheList, BottomEdRow, dumadr, LineSize, dumtype);
        IF LineSize>maxlength THEN
          maxlength := LineSize;
        END;
        INC(BottomEdRow);
      END;
      BottomEdRow := Numbers.Between(5,BottomEdRow,15);
      maxlength := Numbers.Between(10,maxlength,35);
      WindowPrims.ScreenSave(SavedScreen, col1, row1, maxlength+col1, BottomEdRow+
          row1);
      GenLists.CopyList(TheList, TmpList);
      TextRow1 := 1;
      CursorCol := 1;
      CursorRow := 1;
      dumint := Editor.ScrnEdit(col1,row1,maxlength,BottomEdRow,TmpList,
          TextRow1,CursorCol,CursorRow, ChangeMade, TRUE,
          DummyFrame);
      GenLists.DisposeList(TmpList);
      WindowPrims.ScreenRestore(SavedScreen, col1, row1);
      Editor.DoCounting := OldDoCounting;
    END ShowList;

  END ListWrite.
