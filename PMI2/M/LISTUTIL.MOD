IMPLEMENTATION MODULE ListUtils;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *
 *  For GenList manipulation routines that don't need access to
 *  the internal structure of a GenList.

  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  February 22, 1995 - add WhichPartOfFile enum type, and use as param
    for TextFileToList. So even if file is too large to read, we may
    be able to use part of it (depending on param whichPart).
    Replace all WARN calls with HALT (to save space; these are programmer,
    not user diags anyway.)
    Replace LowLevel address manipulation calls with native M2 ops.
  April 26, 1996 - plug obvious leaks in TextFileToList (buffer not
    deallocd when read fails). But there's still a more subtle leak uncaught:
    when we call it with not NeedAll, and we're low on memory, it succeeds,
    but the dos alloc'd block never gets disposed of during cleanup.
    Aha! problem is that GenLists.BlockToList does not explicitly signal
    insufficient memory; just sets a global flag, which was not
    being checked.
    Use EMS for text buffer, instead of Dos mem.
    To increase odds of EMS being lockable, set MaxStorage to 16K
    instead of 65000.
    Fix EMS lock bug in InsertElmtsOf, which was causing occasional
    bizarre errors with Editor clipboard.
  September 9, 2007 - correct bug - VStorage.AvailMem does not find
    contiguous EMS, but total, so use new EMS.LargestEMSAvail.

 *)


IMPORT ByteFiddler;
IMPORT EnvironUtils;
IMPORT FileIO;
IMPORT GenLists;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT Numbers;
IMPORT PosUtils;
IMPORT StrEdit;
IMPORT StringIO;
IMPORT SYSTEM;
IMPORT VStorage, EMS;



  PROCEDURE CharCount( TheList : GenLists.GenList;
      StartLine, EndLine: CARDINAL ): LONGINT;
    VAR
      tmp2: LONGINT;
      lngth, cnt: CARDINAL;
    BEGIN
      tmp2 := 0L;
      lngth := GenLists.ListLength( TheList );
      IF EndLine > lngth THEN
        EndLine := lngth;
      END;
      FOR cnt := StartLine TO EndLine DO
        INC(tmp2, ElmtSize(TheList, cnt) );
      END;
      RETURN tmp2;
    END CharCount;


(***
  PROCEDURE CheckLength(VAR TheList : GenLists.GenList;
      LeftMargin, LngthLimit : CARDINAL);
    VAR
      delimiters : ARRAY [0..15] OF CHAR;
      tmpsize, cnt, DumType, BreakSpot : CARDINAL;
      tmpadr: SYSTEM.ADDRESS;
    BEGIN
      delimiters := ' -,)]?+';
      cnt := 1;
      WHILE cnt <= GenLists.ListLength( TheList) DO
        tmpsize := ElmtSize( TheList, cnt );
          (* we assign this out here to make it easier to see in
             the RTD *)
        IF tmpsize > LngthLimit THEN
          GenLists.GetElmtAdr( TheList, cnt, tmpadr, tmpsize, DumType );
          tmpsize := LowLevel.ScanEQ( tmpsize, 0C, tmpadr );
            (*reduce size to real string length*)
          BreakSpot := PosUtils.BreakPtAdr( tmpadr, tmpsize, LngthLimit,
              delimiters) + 1;
          GenLists.ListInsertAdr( tmpadr + BreakSpot,
              (tmpsize -BreakSpot) + LeftMargin + 1, 0, TheList, cnt + 1 );
            (* We can't use StrCode as the type in this
               ListInsertAdr because we need to reserve room in
               the list element beyond the null. *)
          GenLists.ChangeTypeCode( TheList, cnt + 1, GenLists.StrCode );
          LowLevel.Fill( tmpadr + BreakSpot, 1, 0C );
            (*Make sure there's a null terminator at end of old
              string.*)
          IF LeftMargin > 0 THEN
            GenLists.GetElmtAdr( TheList, cnt + 1, tmpadr, tmpsize, DumType );
            LowLevel.ShiftArrayRight( tmpadr, tmpsize, LeftMargin );
            LowLevel.Fill( tmpadr, LeftMargin, ' ' );
          END;
        END;
        INC( cnt );
      END;
    END CheckLength;
***)


  PROCEDURE IndentationAt( TheList : GenLists.GenList;
      Line : CARDINAL ): CARDINAL;
    VAR
      tmpsize, indent, DumType: CARDINAL;
      tmpadr: SYSTEM.ADDRESS;
    BEGIN
      GenLists.GetElmtAdr( TheList, Line, tmpadr, tmpsize, DumType );
      tmpsize := LowLevel.ScanEQ( tmpsize, 0C, tmpadr );
      IF tmpsize = 0 THEN
        RETURN 65535;
      END;
      indent := LowLevel.ScanNE(tmpsize, ' ', tmpadr);
      RETURN indent;
    END IndentationAt;


  PROCEDURE ReformPara( VAR TheList : GenLists.GenList;
      LeftMargin, RightMargin : CARDINAL; VAR
      StartLine, CursorLine, CursorCol: CARDINAL;
      VAR LinesAdded, BytesAdded: INTEGER; VAR
      CursorBytePos: LONGINT );

    VAR
      blank : ARRAY [0..0] OF CHAR;
      delimiters : ARRAY [0..15] OF CHAR;
      tmpsize, cnt, indent, DumType, BreakSpot : CARDINAL;
      tmpadr: SYSTEM.ADDRESS;
      done : BOOLEAN;
    BEGIN
      blank[0] := ' ';
      delimiters := ' -,)]?+';
      cnt := StartLine;
      LinesAdded := 0;
      BytesAdded := 0;
      done := FALSE;
      WHILE (NOT done) AND (cnt <= GenLists.ListLength( TheList)) DO
        IF cnt = GenLists.ListLength( TheList ) THEN
          StartLine := cnt;
          done := TRUE;
        ELSE
          indent := IndentationAt( TheList, cnt + 1 );
        END;
        IF (NOT done) AND (indent = LeftMargin) THEN
          (* We bring the next line up and append it to this one.  Means the
             reformat stops when we reach a line where indentation <>
             LeftMargin. *)
          GenLists.GetElmtAdr( TheList, cnt, tmpadr, tmpsize, DumType );
          tmpsize := LowLevel.ScanEQ( tmpsize, 0C, tmpadr );
            (*reduce size to real string length*)
          IF (tmpsize > 0) AND
             (ByteFiddler.PeekChar(tmpadr + tmpsize - 1 ) # ' ')
          THEN
            (* If this line doesn't end with a blank. *)
            InsertIntoElmt( TheList, cnt, SYSTEM.ADR(blank), 1, 65535 );
              (*Append a blank to this line because we're not going to
                insert leading blanks from the line below.*)
            INC( BytesAdded );
          END;
          IF CursorLine > (cnt + 1) THEN
            DEC( CursorLine );
          ELSIF (CursorLine = (cnt + 1)) THEN
            DEC( CursorLine );
            CursorCol := CursorCol + ElmtSize(TheList, cnt);
          END;
          GenLists.GetElmtAdr( TheList, cnt + 1, tmpadr, tmpsize, DumType );
          InsertIntoElmt( TheList, cnt, tmpadr + indent,
              ElmtSize(TheList, cnt + 1) - indent, 65535 );
          BytesAdded := BytesAdded - INTEGER(indent) - 2;
            (* We've deleted leading spaces and separating CR/LF. *)
          GenLists.ListDelete( TheList, cnt + 1, 1 );
          DEC( LinesAdded );
        ELSE
          done := TRUE;
        END;

        GenLists.GetElmtAdr( TheList, cnt, tmpadr, tmpsize, DumType );
        tmpsize := LowLevel.ScanEQ( tmpsize, 0C, tmpadr );
          (*reduce size to real string length*)
        IF (tmpsize > RightMargin) THEN
          done := FALSE;
          BreakSpot := PosUtils.BreakPtAdr( tmpadr, tmpsize, RightMargin,
              delimiters) + 1;
          IF CursorLine > cnt THEN
            INC( CursorLine );
          ELSIF (CursorLine = cnt) AND (CursorCol >= BreakSpot) THEN
            INC( CursorLine );
            CursorCol := CursorCol - BreakSpot;
          END;
          GenLists.ListInsertAdr( tmpadr + BreakSpot,
              (tmpsize -BreakSpot) + LeftMargin + 1,
              0, TheList, cnt + 1 );
            (* We can't use StrCode as the type in this
               ListInsertAdr because we need to reserve room in
               the list element beyond the null. *)
          INC( LinesAdded );
          GenLists.ChangeTypeCode( TheList, cnt + 1, GenLists.StrCode );
          LowLevel.Fill( tmpadr + BreakSpot, 1, 0C );
            (*Make sure there's a null terminator at end of old
              string.*)
          IF LeftMargin > 0 THEN
            GenLists.GetElmtAdr( TheList, cnt + 1, tmpadr, tmpsize, DumType );
            LowLevel.ShiftArrayRight( tmpadr, tmpsize, LeftMargin );
            LowLevel.Fill( tmpadr, LeftMargin, ' ' );
            IF CursorLine = (cnt + 1) THEN
              CursorCol := CursorCol + LeftMargin;
            END;
            BytesAdded := BytesAdded + INTEGER(LeftMargin) + 2 ;
              (* We've added leading spaces on new line plus CR/LF
                 on this one. *)
          ELSE
            BytesAdded := BytesAdded + 2;
              (* We've added only the CR/LF. *)
          END;
        END;
        INC( cnt );
      END;
      IF CursorBytePos > 0L THEN
        (* They want us to compute new byte position. *)
        IF CursorLine > 1 THEN
          CursorBytePos := CharCount( TheList, 1, CursorLine - 1 ) +
              VAL( LONGINT, CursorCol );
        ELSE
          CursorBytePos := VAL( LONGINT,  CursorCol );
        END;
      END;
      StartLine := cnt;
    END ReformPara;


(***
PROCEDURE DeTabList( VAR TheList: GenLists.GenList; VAR
    ListChanged: BOOLEAN );
  VAR
    TmpStr: ARRAY [0..255] OF CHAR;
    ListEnd, StartingSpot, StrSpot: CARDINAL;
    TabStr: ARRAY [0..0] OF CHAR;
  BEGIN
    TabStr[0] := 11C;
    ListEnd := GenLists.ListLength( TheList );
    StartingSpot := 1;
    ListChanged := FALSE;
    WHILE (StartingSpot <= ListEnd) AND (StartingSpot # 0) DO
      StartingSpot := GenLists.ScanList( TabStr, TheList, StartingSpot,
          ListEnd, StrSpot );
      IF StartingSpot > 0 THEN
        ListChanged := TRUE;
        GetStr( TheList, StartingSpot, TmpStr );
        StrEdit.CutTrailingChars( ' ', TmpStr );
        StrEdit.ReplaceTabs( TmpStr );
        GenLists.ListReplace( TmpStr, GenLists.StrCode, TheList,
            StartingSpot );
      END;
    END;
  END DeTabList;
***)


(***
PROCEDURE EnTabList( VAR TheList: GenLists.GenList; VAR
    ListChanged: BOOLEAN );
  VAR
    TmpStr: ARRAY [0..255] OF CHAR;
    ListEnd, StartingSpot, StrSpot: CARDINAL;
    BlankStr: ARRAY [0..8] OF CHAR;
  BEGIN
    BlankStr := '        ';
    ListEnd := GenLists.ListLength( TheList );
    StartingSpot := 1;
    ListChanged := FALSE;
    WHILE (StartingSpot <= ListEnd) AND (StartingSpot # 0) DO
      StartingSpot := GenLists.ScanList( BlankStr, TheList, StartingSpot,
          ListEnd, StrSpot );
      IF StartingSpot > 0 THEN
        ListChanged := TRUE;
        GetStr( TheList, StartingSpot, TmpStr );
        StrEdit.CutTrailingChars( ' ', TmpStr );
        StrEdit.InsertTabs( TmpStr );
        GenLists.ListReplace( TmpStr, GenLists.StrCode, TheList,
            StartingSpot );
      END;
    END;
  END EnTabList;
***)


PROCEDURE ElmtSize( TheList: GenLists.GenList; spot: CARDINAL ): CARDINAL;
  VAR
    TheAddr: SYSTEM.ADDRESS;
    TheSize, TypeCode: CARDINAL;
  BEGIN
    GenLists.GetElmtAdr( TheList, spot, TheAddr, TheSize, TypeCode );
    IF TypeCode = GenLists.StrCode THEN
      TheSize := LowLevel.ScanEQ( TheSize, 0C, TheAddr );
    END;
    RETURN TheSize;
  END ElmtSize;


  PROCEDURE GetStr( TheList: GenLists.GenList; spot: CARDINAL; VAR
      TheStr: ARRAY OF CHAR );
    VAR
      TypeCode: CARDINAL;
    BEGIN
      GenLists.GetElmt( TheList, spot, TheStr, TypeCode );
      IF TypeCode # GenLists.StrCode THEN
        HALT;
      END;
    END GetStr;

  PROCEDURE HandleToList( TheHandle : VStorage.MemHandle;
      BlockSize : CARDINAL; delimiter1, delimiter2 : ARRAY OF
      CHAR; RecSize, TypeCode : CARDINAL; VAR TheList : GenLists.GenList);
    VAR
      BytesDone, Delim1Len, Delim2Len : CARDINAL;
      TwoDelimiters, FixedLengthRecs : BOOLEAN;

    PROCEDURE AnElmtStartsHere( OffSet: CARDINAL ): BOOLEAN;
      VAR
        TmpAdr: SYSTEM.ADDRESS;
      BEGIN
        IF FixedLengthRecs OR (NOT TwoDelimiters) THEN
          RETURN FALSE;
        END;
        TmpAdr := VStorage.LockMem( TheHandle );
        VStorage.UnLockMem( TheHandle );
        INC( TmpAdr, OffSet );
        IF (BytesDone >= BlockSize) OR (0 = PosUtils.PosAdr(
            delimiter1, TmpAdr, BlockSize - BytesDone)) THEN
          RETURN TRUE;
        END;
        RETURN FALSE;
      END AnElmtStartsHere;

    PROCEDURE AnElmtEndsHere( OffSet: CARDINAL ): BOOLEAN;
      VAR
        TmpAdr: SYSTEM.ADDRESS;
      BEGIN
        IF FixedLengthRecs OR (NOT TwoDelimiters) THEN
          RETURN FALSE;
        END;
        TmpAdr := VStorage.LockMem( TheHandle );
        VStorage.UnLockMem( TheHandle );
        INC( TmpAdr, OffSet );
        IF (BytesDone >= BlockSize) OR (0 = PosUtils.PosAdr(
            delimiter2, TmpAdr, BlockSize - BytesDone)) THEN
          RETURN TRUE;
        END;
        RETURN FALSE;
      END AnElmtEndsHere;

    PROCEDURE SizeOfElement( OldAdr: SYSTEM.ADDRESS ): CARDINAL;
      (*Returns the address of the first byte following delimiter2,
        but dist includes only the bytes preceding delimiter2.*)
      BEGIN
        IF FixedLengthRecs THEN
          RETURN RecSize;
        ELSE
         RETURN PosUtils.PosAdr( delimiter2, OldAdr, BlockSize-BytesDone);
        END;
      END SizeOfElement;

    PROCEDURE MakeOneList( TheList : GenLists.GenList );
      VAR
        TmpTypeCode, TmpSize: CARDINAL;
        TmpAdr: SYSTEM.ADDRESS;
        SubList : GenLists.GenList;
      BEGIN
        LOOP
          IF TwoDelimiters THEN
            LOOP
              (*Skip the leading delim1, if there is one, and
                move at least to the byte just beyond the next
                delim1.*)
              IF AnElmtStartsHere(BytesDone) THEN
                INC( BytesDone, Delim1Len );
                EXIT;
              ELSE
                INC( BytesDone, Delim1Len );
              END;
            END;
          END;
          IF (BytesDone >= BlockSize) THEN
            EXIT;
          END;
          IF (TypeCode < 65000)
              AND (NOT FixedLengthRecs)
              AND TwoDelimiters THEN
            TmpAdr := VStorage.LockMem( TheHandle );
            INC( TmpAdr, BytesDone );
            LowLevel.Move( TmpAdr, SYSTEM.ADR(TmpTypeCode), 2);
            VStorage.UnLockMem( TheHandle );
            INC( BytesDone, 2 );
          ELSE
            TmpTypeCode := TypeCode;
          END;
          IF (TmpTypeCode = GenLists.ListCode) OR AnElmtStartsHere(
              BytesDone ) THEN
            GenLists.NewList( SubList );
            IF AnElmtEndsHere( BytesDone ) THEN
              (*Null list.*)
              INC( BytesDone, Delim2Len );
            ELSE
              MakeOneList( SubList );
            END;
            GenLists.ListInsert( SubList, GenLists.ListCode, TheList, 65535 );
          ELSE
            TmpAdr := VStorage.LockMem( TheHandle );
            VStorage.UnLockMem( TheHandle );
            INC( TmpAdr, BytesDone );
            TmpSize := SizeOfElement( TmpAdr );
            GenLists.ListInsertAdr( TmpAdr, TmpSize, TmpTypeCode,
                TheList, 65535 );
            INC( BytesDone, TmpSize + Delim2Len );
          END;
          IF (BytesDone >= BlockSize) OR (AnElmtEndsHere(BytesDone)) THEN
            (*Increment past the delimiter2 that ends the whole list.*)
            INC( BytesDone, Delim2Len );
            EXIT;
          END;
        END;
      END MakeOneList;

    BEGIN
    (*HandleToList*)
      IF NOT GenLists.Initialized( TheList ) THEN
        HALT;
      END;
      Delim1Len := M2Strings.Length(delimiter1);
      Delim2Len := M2Strings.Length(delimiter2);
      TwoDelimiters := FALSE;
      IF ((Delim1Len>0) OR (Delim2Len>0)) AND (RecSize>0) THEN
        HALT;
      END;
      FixedLengthRecs := RecSize>0;
      IF FixedLengthRecs THEN
        IF ((BlockSize MOD RecSize) # 0) THEN
          HALT;
        END;
      ELSE
        IF NOT PosUtils.Equal(delimiter1,delimiter2) THEN
          TwoDelimiters := TRUE;
        END;
      END;

      BytesDone := 0;

      MakeOneList( TheList );

      VStorage.DeallocMem( TheHandle, BlockSize );
    END HandleToList;



  PROCEDURE ListToFileHandle( TheList: GenLists.GenList; TheHandle:
      CARDINAL; delim1, delim2: ARRAY OF CHAR;
      InitialNestingLevel: CARDINAL; VAR BytesWritten:
      LONGINT ): StringIO.ErrorMessage;
    VAR
      TmpAdr: SYSTEM.ADDRESS;
      LstCount, LstLngth, TypeCode, TmpSize, DumRecSz,
          Delim1Lngth, Delim2Lngth, tmpc: CARDINAL;
      SubList: GenLists.GenList;
      NilList, TwoDelimiters: BOOLEAN;
      SavedMessage: StringIO.ErrorMessage;
      TmpL, TmpBytesWritten: LONGINT;

    BEGIN
      BytesWritten := 0L;
      Delim1Lngth := M2Strings.Length( delim1 );
      Delim2Lngth := M2Strings.Length( delim2 );
      TwoDelimiters := (Delim1Lngth > 0) AND (Delim2Lngth > 0);
        (*We begin and end the procedure by bracketing the
          entire block with a StartSep and EndSep, if the
          parameter list indicates that they're in use.  That's
          the convention NdxFiles uses to indicate that the block
          as a whole represents a list.*)
      IF (Delim1Lngth > 0) AND (InitialNestingLevel = 0) THEN
        SavedMessage := FileIO.BlockWrite( TheHandle,
            SYSTEM.ADR(delim1), Delim1Lngth );
        TmpL := VAL( LONGINT, Delim1Lngth);
          (*Necessary because of a bug in Logitech's LONGINT
            addition.*)
        BytesWritten := BytesWritten + TmpL;
      END;
      IF TwoDelimiters AND (InitialNestingLevel = 0) THEN
        tmpc := GenLists.ListCode;
          (*We have to do this because some implementations won't
            give us the address of a constant.*)
        SavedMessage := FileIO.BlockWrite( TheHandle,
            SYSTEM.ADR(tmpc), SYSTEM.TSIZE(CARDINAL) );
        BytesWritten := BytesWritten + VAL( LONGINT, SYSTEM.TSIZE(CARDINAL));
      END;
      IF GenLists.Initialized( TheList ) THEN
        NilList := FALSE;
      ELSE
        GenLists.NewList( TheList );
        NilList := TRUE;
      END;
      GenLists.ListToBlock( TheList, delim1, delim2,
          TmpAdr, TmpSize, DumRecSz);
      IF (GenLists.ErrorFlag = GenLists.NoListError) THEN
        SavedMessage := FileIO.BlockWrite( TheHandle,
            TmpAdr, TmpSize );
        (*Write the Ndx as a single block.*)
        VStorage.DosDealloc( TmpAdr, TmpSize);
        (*Get rid of temporary buffer space used.*)
        BytesWritten := BytesWritten + VAL( LONGINT, TmpSize);
        IF (Delim2Lngth > 0) AND (InitialNestingLevel = 0) THEN
          SavedMessage := FileIO.BlockWrite( TheHandle,
              SYSTEM.ADR(delim2), Delim2Lngth );
          BytesWritten := BytesWritten + VAL( LONGINT, Delim2Lngth);
        END;
        IF NilList THEN
          GenLists.DisposeList( TheList );
        END;
        RETURN SavedMessage;
      END;
      (*Write the NdxElements one by one if there isn't
        enough memory to write them as a block.*)
      LstLngth := GenLists.ListLength( TheList );
      LstCount := 1;
      WHILE LstCount <= LstLngth DO
        GenLists.GetElmtAdr( TheList, LstCount, TmpAdr,
            TmpSize, TypeCode );
        IF Delim1Lngth > 0 THEN
          SavedMessage := FileIO.BlockWrite( TheHandle,
              SYSTEM.ADR(delim1), Delim1Lngth );
          BytesWritten := BytesWritten + VAL( LONGINT, Delim1Lngth);
        END;
        IF TwoDelimiters THEN
          SavedMessage := FileIO.BlockWrite( TheHandle,
              SYSTEM.ADR(TypeCode), SYSTEM.TSIZE(CARDINAL) );
          BytesWritten := BytesWritten + VAL( LONGINT, SYSTEM.TSIZE(CARDINAL));
        END;
        IF TypeCode = GenLists.ListCode THEN
          GenLists.GetChildList( TheList, LstCount, SubList );
          SavedMessage := ListToFileHandle( SubList, TheHandle,
              delim1, delim2, InitialNestingLevel + 1,
              TmpBytesWritten );
          BytesWritten := BytesWritten + TmpBytesWritten;
          IF SavedMessage # StringIO.NoError THEN
            IF NilList THEN
              GenLists.DisposeList( TheList );
            END;
            RETURN SavedMessage;
          END;
        ELSE
          SavedMessage := FileIO.BlockWrite( TheHandle,
              TmpAdr, TmpSize );
          BytesWritten := BytesWritten + VAL( LONGINT,  TmpSize );
        END;
        IF Delim2Lngth > 0 THEN
          SavedMessage := FileIO.BlockWrite( TheHandle,
              SYSTEM.ADR(delim2), Delim2Lngth );
          BytesWritten := BytesWritten + VAL( LONGINT, Delim2Lngth);
        END;
        INC(LstCount);
      END;
      IF (Delim2Lngth > 0) AND (InitialNestingLevel = 0) THEN
        SavedMessage := FileIO.BlockWrite( TheHandle,
            SYSTEM.ADR(delim2), Delim2Lngth );
        BytesWritten := BytesWritten + VAL( LONGINT, Delim2Lngth);
      END;
      IF NilList THEN
        GenLists.DisposeList( TheList );
      END;
      RETURN SavedMessage;
    END ListToFileHandle;


  PROCEDURE InsertElmtsOf( List1: GenLists.GenList; StartingAt,
      NumberOfLines: CARDINAL; VAR List2: GenLists.GenList;
      InsertionPoint: CARDINAL );
      (**** In practice (4/96) InsertElmtsOf is only used in Editor
       ***  (to copy to and from the delete buffer), and in the screen
       ***  compiler (but I think only in menu mode which I don't use).
      *)
    VAR
      cnt, tmpsize, TypeCode, List2Lngth : CARDINAL;
      tmpadr: SYSTEM.ADDRESS;
      bufSize : CARDINAL;
      bufAdr  : SYSTEM.ADDRESS;

    PROCEDURE ZapOld;
      (* deallocate the previous buffer, and specify size of new buffer
         (which is irrelevant when used at the end to clean up).
      *)
    BEGIN
      IF bufSize = 0 THEN
        bufSize := Numbers.Max( 100, tmpsize);
      ELSE
        VStorage.DosDealloc( bufAdr, bufSize);
        bufSize := tmpsize;
      END;
    END ZapOld;

    BEGIN
      NumberOfLines := Numbers.Min( NumberOfLines,
          GenLists.ListLength( List1 ) );
      List2Lngth := GenLists.ListLength( List2 );
      IF VAL( LONGINT, InsertionPoint) +
          VAL( LONGINT,  NumberOfLines ) > 65535L THEN
        InsertionPoint := List2Lngth + 1;
      END;
      bufSize := 0;
      FOR cnt := 1 TO NumberOfLines DO
        GenLists.GetElmtAdr( List1, StartingAt + cnt - 1, tmpadr,
            tmpsize, TypeCode );
        (**** Added JDM 4/96 to fix PMI EMS lock error: *)
        IF tmpsize > bufSize THEN
          ZapOld;
          VStorage.DosAlloc( bufAdr, bufSize);
        END; (* if tmpsize *)
        LowLevel.Move( tmpadr, bufAdr, tmpsize);
        GenLists.ListInsertAdr( bufAdr, tmpsize, TypeCode, List2,
            InsertionPoint + (cnt - 1) );
      END;
      ZapOld;
    END InsertElmtsOf;


  PROCEDURE InsertIntoElmt( VAR TheList: GenLists.GenList;
      ListSpot: CARDINAL; StrAdr: SYSTEM.ADDRESS; StrSize:
      CARDINAL; ElmtSpot: CARDINAL );
    VAR
      tmpadr1, tmpadr2: SYSTEM.ADDRESS;
      TypeCode, tmpsize: CARDINAL;
    BEGIN
      GenLists.GetElmtAdr( TheList, ListSpot, tmpadr1, tmpsize, TypeCode );
      IF TypeCode # GenLists.StrCode THEN
        HALT;
      END;
      tmpsize := LowLevel.ScanEQ( tmpsize, 0C, tmpadr1 );
      IF ElmtSpot > tmpsize THEN
        ElmtSpot := tmpsize;
      END;
      VStorage.DosAlloc( tmpadr2, tmpsize + StrSize );
      LowLevel.Move( tmpadr1, tmpadr2, ElmtSpot );
      LowLevel.Move( StrAdr, tmpadr2 + ElmtSpot, StrSize );
      LowLevel.Move( tmpadr1 + ElmtSpot, tmpadr2 + ElmtSpot + StrSize,
                     tmpsize - ElmtSpot );
      GenLists.ListReplaceAdr( tmpadr2, tmpsize + StrSize, GenLists.StrCode,
          TheList, ListSpot );
      VStorage.DosDealloc( tmpadr2, tmpsize + StrSize );
    END InsertIntoElmt;


  PROCEDURE IsBlankList( TheList: GenLists.GenList ): BOOLEAN;
    (*We use this procedure to test Editor fields that have been
      marked "required."*)
    VAR
      SomethingFound: BOOLEAN;
      lngth, cnt, TypeCode: CARDINAL;
      LocalStr: ARRAY [0..127] OF CHAR;
    BEGIN
      IF NOT GenLists.Initialized(TheList) THEN
        RETURN TRUE;
      END;
      SomethingFound := FALSE;
      lngth := GenLists.ListLength( TheList );
      cnt := 1;
      WHILE (cnt <= lngth) AND (NOT SomethingFound) DO
        GenLists.GetElmt( TheList, cnt, LocalStr, TypeCode );
        SomethingFound := (TypeCode # GenLists.StrCode) OR (NOT
            PosUtils.IsBlank( LocalStr ));
        INC(cnt);
      END;
      RETURN NOT SomethingFound;
    END IsBlankList;


(***
  PROCEDURE ListToString( TheList: GenLists.GenList; VAR TheStr: ARRAY OF CHAR);
    VAR
      tmpstr: ARRAY [0..255] OF CHAR;
      lngth, TypeCode, cnt: CARDINAL;
    BEGIN
      lngth := GenLists.ListLength( TheList );
      StrEdit.SetLength( TheStr, 0 );
      FOR cnt := 1 TO lngth DO
        GenLists.GetElmt( TheList, cnt, tmpstr, TypeCode );
        IF TypeCode = GenLists.StrCode THEN
          StrEdit.Append( TheStr, tmpstr );
        END;
      END;
    END ListToString;
***)



(***
  PROCEDURE LongestLine( TheList: GenLists.GenList ): CARDINAL;
    VAR
      LstLngth, lngth, cnt, longest: CARDINAL;
    BEGIN
      LstLngth := GenLists.ListLength( TheList );
      longest := 0;
      FOR cnt := 1 TO LstLngth DO
        lngth := ElmtSize( TheList, cnt );
        IF lngth > longest THEN
          longest := lngth;
        END;
      END;
      RETURN longest;
    END LongestLine;
***)


  PROCEDURE OverwriteElmt( VAR TheList: GenLists.GenList;
      ListSpot: CARDINAL; StrAdr: SYSTEM.ADDRESS; StrSize:
      CARDINAL; ElmtSpot: CARDINAL );
    VAR
      tmpadr1, tmpadr2: SYSTEM.ADDRESS;
      excess, TypeCode, tmpsize: CARDINAL;
    BEGIN
      GenLists.GetElmtAdr( TheList, ListSpot, tmpadr1, tmpsize, TypeCode );
      IF TypeCode # GenLists.StrCode THEN
        HALT;
      END;
      IF tmpsize >= (ElmtSpot + StrSize) THEN
        LowLevel.Move( StrAdr, tmpadr1 + ElmtSpot, StrSize );
      ELSE
        excess := (ElmtSpot + StrSize) - tmpsize;
        VStorage.DosAlloc( tmpadr2, tmpsize + excess );
        LowLevel.Move( tmpadr1, tmpadr2, ElmtSpot );
        LowLevel.Move( StrAdr, tmpadr2 + ElmtSpot, StrSize );
        GenLists.ListReplaceAdr( tmpadr2, tmpsize + excess,
            GenLists.StrCode, TheList, ListSpot );
        VStorage.DosDealloc( tmpadr2, tmpsize + excess );
      END;
    END OverwriteElmt;


  PROCEDURE ObjectSpot( BinaryObject : ARRAY OF SYSTEM.BYTE;
      TheList : GenLists.GenList; StartingAt, EndingAt :
      CARDINAL) : CARDINAL;
    VAR
      cnt, ListEnd, ObjSize, TmpSize, TypeCode : CARDINAL;
      TmpAdr : SYSTEM.ADDRESS;
    BEGIN
    (*ObjectSpot*)
      ListEnd := GenLists.ListLength( TheList );
      IF ListEnd < EndingAt THEN
        EndingAt := ListEnd;
      END;
      IF StartingAt > EndingAt THEN
        RETURN 0;
      END;
      ObjSize := HIGH( BinaryObject ) + 1;
      FOR cnt := StartingAt TO EndingAt DO
        GenLists.GetElmtAdr( TheList, cnt, TmpAdr, TmpSize, TypeCode );
        IF TmpSize = ObjSize THEN
          IF PosUtils.PatternScan( SYSTEM.ADR(BinaryObject), ObjSize,
              TmpAdr, TmpSize ) = 0 THEN
            RETURN cnt;
          END;
        END;
      END;
      RETURN 0;
     (*BinaryObject not found between StartingAt and EndingAt.*)
    END ObjectSpot;


  PROCEDURE TextFileToList
            ( TheFile        : ARRAY OF CHAR;
              TheList        : GenLists.GenList;
              whichPart      : WhichPartOfFile
            )                : StringIO.ErrorMessage;
    (* finds the file, reads it into the list, closes the file *)
    CONST
      MaxStorage = 16*1024;
      MaxStorageLong = VAL(LONGINT, MaxStorage);
    VAR
      SizeLeft, DoSizeL : LONGINT;
      ResultErr : StringIO.ErrorMessage;
      NextList: GenLists.GenList;
      DoSizeC, TheHandl : CARDINAL;
      GoBack : INTEGER;
      memHandle : VStorage.MemHandle;
      buffer: SYSTEM.ADDRESS;

      PROCEDURE Unlock;
      BEGIN
        VStorage.UnLockMem( memHandle);
      END Unlock;

      PROCEDURE Err;
        VAR
          erms : StringIO.ErrorMessage;
      BEGIN
        VStorage.DeallocMem( memHandle, DoSizeC);
        erms := FileIO.CloseHandle( TheHandl);
      END Err;

    BEGIN
      IF NOT GenLists.Initialized( TheList ) THEN
        HALT;
      END;
      ResultErr := FileIO.FindFile( TheHandl, TheFile, 'PATH');
      IF StringIO.NoError # ResultErr THEN
        RETURN ResultErr;
      END;
      SizeLeft := FileIO.FileLength( TheHandl);

      WHILE SizeLeft # 0L DO
        IF SizeLeft > MaxStorageLong THEN
          DoSizeC := MaxStorage;
        ELSE
          DoSizeC := VAL( CARDINAL, SizeLeft);
        END;
        IF VStorage.IsAvailable(DoSizeC) THEN
          DoSizeL := VAL( LONGINT, DoSizeC);
        ELSE
          DoSizeL := EMS.LargestEMSAvail();
          DoSizeC := VAL(CARDINAL, DoSizeL);
        END;
        IF whichPart = NeedAll THEN
          DEC( SizeLeft, DoSizeC);
        ELSE
          (* We don't need the whole file; just use one buf's worth *)
          IF whichPart = NeedEnd THEN
            FileIO.SetFilePtr( TheHandl, FileIO.FromEnd, -DoSizeL);
          END;
          SizeLeft := 0L;
        END;
        IF NOT VStorage.AllocMem( memHandle, DoSizeC ) THEN HALT END;
        buffer := VStorage.LockMem( memHandle);
        ResultErr := FileIO.BlockRead( TheHandl, buffer, DoSizeC);
        IF ResultErr # StringIO.NoError THEN
          Unlock;
          Err;
          RETURN ResultErr;
        END;
        IF SizeLeft # 0L THEN
          IF whichPart # NeedAll THEN HALT END;  (* logic error *)
          GoBack := LowLevel.ScanEQ( -32000, 12C, buffer + DoSizeC - 1) ;
            (* to locate a cut-ff line, look for the last
               line-feed character before the end of the block *)
          IF GoBack = -32000 THEN
            (* No LF found in last 32000 bytes of block *)
            Unlock;
            Err;
            RETURN StringIO.BadData;
          END;
          DoSizeL := VAL( LONGINT, GoBack );     (* is negative *)
          SizeLeft := SizeLeft - DoSizeL;
          FileIO.SetFilePtr( TheHandl, FileIO.FromCurrent, DoSizeL);
          (* change file position and counters to start from
             beginning of the line that was cut off *)
        END;
        Unlock;
        GenLists.NewList( NextList );
        GenLists.BlockToList( SYSTEM.ADDRESS(memHandle), DoSizeC,
                 StringIO.CrLf, StringIO.CrLf, 0, GenLists.StrCode, NextList);
        IF GenLists.ErrorFlag = GenLists.InsuffMem THEN
          Err;
          GenLists.DisposeList( NextList);
          RETURN StringIO.TooLittleMemory;
        END;
        GenLists.JoinLists( NextList, TheList, 65535);
      END;
      ResultErr := FileIO.CloseHandle( TheHandl);
      RETURN StringIO.NoError;
    END TextFileToList;


  PROCEDURE TextListToFile
            ( TheList        : GenLists.GenList;
              TheFile        : ARRAY OF CHAR
            )                : StringIO.ErrorMessage;
    (* creates the file; writes the list to it and closes file *)
    VAR
      StrAdr1, StrAdr2: SYSTEM.ADDRESS;

      StrSize, DumType, SizeL, TheHandl, cnt: CARDINAL;
      ResultErr: StringIO.ErrorMessage;
      TmpCrLf: ARRAY [0..2] OF CHAR;
    BEGIN
      StrEdit.AssignStr( StringIO.CrLf, TmpCrLf );
      ResultErr := FileIO.CreateFile( TheHandl, TheFile);
      IF StringIO.NoError # ResultErr THEN
        RETURN ResultErr;
      END;
      SizeL := GenLists.ListLength( TheList);
      FOR cnt := 1 TO SizeL DO
        GenLists.GetElmtAdr( TheList, cnt, StrAdr1, StrSize, DumType);
        StrSize := LowLevel.ScanEQ( StrSize, 0C, StrAdr1 );
          (* Reduce StrSize to number of bytes before the null. *)
        VStorage.DosAlloc( StrAdr2, StrSize + 2 );
        LowLevel.Move( StrAdr1, StrAdr2, StrSize );
        LowLevel.Move( SYSTEM.ADR(TmpCrLf), StrAdr2 + StrSize, 2 );
        ResultErr := FileIO.BlockWrite( TheHandl,
            StrAdr2, StrSize + 2 );
        VStorage.DosDealloc( StrAdr2, StrSize + 2 );
        IF StringIO.NoError # ResultErr THEN
          RETURN ResultErr;
        END;
      END;
      ResultErr := FileIO.CloseHandle( TheHandl);
      RETURN ResultErr;
    END TextListToFile;


PROCEDURE TypeCheck( TheList: GenLists.GenList; spot: CARDINAL ): CARDINAL;
  VAR
    DumAddr: SYSTEM.ADDRESS;
    TheSize, TypeCode: CARDINAL;
  BEGIN
    GenLists.GetElmtAdr( TheList, spot, DumAddr, TheSize, TypeCode );
    RETURN TypeCode;
  END TypeCheck;


END ListUtils.
(* CRC = 27797;107 09 09 19 27 44 *)
