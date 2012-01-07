(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE Diagnostics;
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



IMPORT ErrorManager;
IMPORT GenLists;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT StrConv;
IMPORT StrEdit;
IMPORT StringIO;
IMPORT SYSTEM;


  PROCEDURE diagA(str1 : ARRAY OF CHAR; TheAddr : SYSTEM.ADDRESS );
    VAR
      LocalStr: ARRAY [0..79] OF CHAR;
      dummy : ARRAY [0..5] OF CHAR;
    BEGIN
      M2Strings.Assign( str1, LocalStr );
      StrEdit.Append( LocalStr, ':  ' );
      StrConv.CardinalToStr(LowLevel.seg(TheAddr), 0, dummy);
      StrEdit.Append( LocalStr, dummy );
      StrEdit.Append( LocalStr, ':' );
      StrConv.CardinalToStr(LowLevel.ofs(TheAddr), 0, dummy);
      StrEdit.Append( LocalStr, dummy );
      ErrorManager.WARN( LocalStr );
    END diagA;


  PROCEDURE diagB( str1: ARRAY OF CHAR; TheSet: BITSET );
    VAR
      cnt: CARDINAL;
      LocalStr: ARRAY [0..255] OF CHAR;
    BEGIN
      M2Strings.Assign( str1, LocalStr );
      StrEdit.Append( LocalStr, '  ' );
      FOR cnt := 0 TO 15 DO
        IF cnt IN TheSet THEN
          StrEdit.Append( LocalStr, '1' );
        ELSE
          StrEdit.Append( LocalStr, '0' );
        END;
      END;
      ErrorManager.WARN( LocalStr );
    END diagB;


  PROCEDURE diagS(str1, str2 : ARRAY OF CHAR);
    VAR
      LocalStr: ARRAY [0..255] OF CHAR;
    BEGIN
      M2Strings.Assign( str1, LocalStr );
      StrEdit.Append( LocalStr, ' "' );
      StrEdit.Append( LocalStr, str2 );
      StrEdit.Append( LocalStr, '".' );
      ErrorManager.WARN( LocalStr );
    END diagS;

  PROCEDURE diagC(str1 : ARRAY OF CHAR; TheCard : CARDINAL);
    VAR
      LocalStr: ARRAY [0..79] OF CHAR;
      dummy : ARRAY [0..5] OF CHAR;
    BEGIN
      M2Strings.Assign( str1, LocalStr );
      StrEdit.Append( LocalStr, ': ' );
      StrConv.CardinalToStr(TheCard, 0, dummy);
      StrEdit.Append( LocalStr, dummy );
      ErrorManager.WARN( LocalStr );
    END diagC;


  PROCEDURE diagI(str1 : ARRAY OF CHAR; TheInt :
      INTEGER);
    VAR
      LocalStr: ARRAY [0..79] OF CHAR;
      dummy : ARRAY [0..5] OF CHAR;
    BEGIN
      M2Strings.Assign( str1, LocalStr );
      StrEdit.Append( LocalStr, ': ' );
      StrConv.IntegerToStr(TheInt, 0, dummy);
      StrEdit.Append( LocalStr, dummy );
      ErrorManager.WARN( LocalStr );
    END diagI;


  PROCEDURE diagL(str1 : ARRAY OF CHAR; TheLong : LONGINT);
    VAR
      LocalStr: ARRAY [0..79] OF CHAR;
      KeyHit: CARDINAL;
      dummy : ARRAY [0..15] OF CHAR;
    BEGIN
      M2Strings.Assign( str1, LocalStr );
      StrEdit.Append( LocalStr, ': ' );
      StrConv.LongIntegerToStr(TheLong, 0, dummy);
      StrEdit.Append( LocalStr, dummy );
      ErrorManager.WARN( LocalStr );
    END diagL;


  PROCEDURE CheckList( TheList: GenLists.GenList );
    VAR
      DataSize, TotalElems, TotalSize: LONGINT;
      TotalSubs: CARDINAL;
    BEGIN
(*
      DataSize := Storage.MemoryInUse;
      TotalSize := Storage.MaxMemoryUsed;
*)
      DataSize := GenLists.ListSize( TheList, TotalElems,
          TotalSubs, TotalSize );
    END CheckList;

END Diagnostics.

