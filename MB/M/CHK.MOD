
MODULE Chk;
(*
 *  ModBase
 *  Release 2.1
 *  By Don Fletcher & John McMonagle
 *  (c) Copyright 1986, 1987, 1988 PMI
 *  4536 SE 50th
 *  Portland, Oregon  97206
 *  All Rights Reserved
 *
 *)


  FROM DBIndxes IMPORT
    GoTop, OpenIndex, BuildIndex, DBIndex, NextRecord, PrevRecord,
    InitIndex,CurrentRec,CurrentKeyCh,CurrentKeyN,KeyType;

  FROM StrConv IMPORT
    CardinalToStr;

  FROM EnvironUtils IMPORT ParsedParam;

  FROM StringIO IMPORT
    ReadStr, WriteStr, WriteEol;

  FROM M2Strings IMPORT
    Assign, CompareStr,Concat;

  FROM BigSets IMPORT InitSet,InSet,InclSet;

  FROM Storage IMPORT ALLOCATE, DEALLOCATE;

  FROM NumTypes IMPORT Real8;

  FROM StrConv IMPORT RealToStr;

  IMPORT
    InitJPI;


  CONST
    inp      = 0;
    outp     = 1;
    prn      = 4;
    stderror = 2;

  VAR
    ndx      : DBIndex;
    Name: ARRAY[0..70] OF CHAR;
PROCEDURE NDXChk(VAR ndx:DBIndex);
VAR
    KeyStr,LastKey  : ARRAY[ 0 .. 127 ] OF CHAR;
    str,string      :ARRAY[0..127] OF CHAR;
    cardrec, Keys     :CARDINAL;
    CurRec   : LONGINT;
    ok,
    error,
    dumbool  : BOOLEAN;
    set      : POINTER TO ARRAY[0..4095] OF BITSET;

BEGIN
  NEW( set);
  error:=FALSE;
  Keys:=1;
  InitSet(set^);
  GoTop( ndx );
  InclSet(set^,VAL(CARDINAL,CurrentRec(ndx)));
  CurrentKeyCh( ndx, LastKey );

  WHILE NextRecord( ndx, CurRec ) DO
    cardrec:=VAL(CARDINAL,CurRec);
    CurrentKeyCh(ndx,KeyStr);
    IF InSet(set^,cardrec)
    THEN
      error:=TRUE;
      Concat('duplicate entry for ',KeyStr,str);
      Concat(str,' record number ',str);
      CardinalToStr(cardrec,1,string);
      Concat(str,string,str);
      WriteEol(outp,str);
    ELSE
      InclSet(set^,cardrec);
    END;
    INC(Keys);
    IF CompareStr( LastKey, KeyStr ) > 0
    THEN
      WriteEol(outp,'sort error in index');
      error:=TRUE;
      HALT;
    END (* if *);
    Assign( KeyStr, LastKey );
  END (* while *);
  FOR cardrec:=1 TO Keys DO
    IF NOT InSet(set^,cardrec)
    THEN
      CardinalToStr(cardrec,1,string);
      Concat('record number not in index ',string,str);
      WriteEol(outp,str);
    END;
  END (* for *);


  CardinalToStr(Keys,8,LastKey);
  WriteStr( outp, LastKey );
  WriteEol( outp ,' keys found.');
  IF error
  THEN
    WriteEol( outp, 'SORTING ERRORS FOUND');
  END;
  DISPOSE(set);
END NDXChk;

PROCEDURE NDXChkN(VAR ndx:DBIndex);
VAR
    KeyNum,LastKey  : Real8;
    str,string      :ARRAY[0..127] OF CHAR;
    cardrec, Keys     :CARDINAL;
    CurRec   : LONGINT;
    ok,
    error,
    dumbool  : BOOLEAN;
    set      : POINTER TO ARRAY[0..4095] OF BITSET;

BEGIN
  NEW( set);
  error:=FALSE;
  Keys:=1;
  InitSet(set^);
  GoTop( ndx );
  InclSet(set^,VAL(CARDINAL,CurrentRec(ndx)));
  LastKey:=CurrentKeyN( ndx );

  WHILE NextRecord( ndx, CurRec ) DO
    cardrec:=VAL(CARDINAL,CurRec);
    KeyNum:=CurrentKeyN(ndx);
    IF InSet(set^,cardrec)
    THEN
      error:=TRUE;
      RealToStr(KeyNum,2,10,string);
      Concat('duplicate entry for ',string,str);
      Concat(str,' record number ',str);
      CardinalToStr(cardrec,1,string);
      Concat(str,string,str);
      WriteEol(outp,str);
    ELSE
      InclSet(set^,cardrec);
    END;
    INC(Keys);
    IF  LastKey> KeyNum
    THEN
      WriteEol(outp,'sort error in index');
      error:=TRUE;
      HALT;
    END (* if *);
    LastKey:= KeyNum;
  END (* while *);
  FOR cardrec:=1 TO Keys DO
    IF NOT InSet(set^,cardrec)
    THEN
      CardinalToStr(cardrec,1,string);
      Concat('record number not in index ',string,str);
      WriteEol(outp,str);
    END;
  END (* for *);


  CardinalToStr(Keys,8,str);
  WriteStr( outp, str );
  WriteEol( outp ,' keys found.');
  IF error
  THEN
    WriteEol( outp, 'SORTING ERRORS FOUND');
  END;
  DISPOSE(set);
END NDXChkN;

BEGIN

  WriteEol( outp,
            'This program will test index files.' );

  IF NOT ParsedParam(1,Name) THEN
    WriteStr(outp,'Enter full Index Name:');
    ReadStr(inp,Name);
  END;

  InitIndex( Name, ndx, 400,TRUE );
  WHILE ~OpenIndex(ndx) DO
    WriteStr(outp,'Not Opened Renter full Index Name:');
    ReadStr(inp,Name);


  END (* while *);
  IF KeyType(ndx)='C'
  THEN
    NDXChk(ndx)
  ELSE
    NDXChkN(ndx)
  END;
  WriteEol( outp, 'Index checking complete.' );
END Chk.
