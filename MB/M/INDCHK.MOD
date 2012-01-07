(*Start of JPI directives :
(*$D DATA*)
(*$M ModBase*)
  End of JPI directives*)


MODULE KeyChk;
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
    FindPositionCh, OpenIndex, BuildIndex, DBIndex, NextRecord, PrevRecord;

  FROM StrConv IMPORT
    CardinalToStr;

  FROM EnvironUtils IMPORT ParsedParam;

  FROM StringIO IMPORT
    ReadStr, WriteStr, WriteEol;

  FROM M2Strings IMPORT
    Assign, CompareStr,Concat;

  FROM BigSets IMPORT InitSet,InSet,InclSet;

  FROM Storage IMPORT ALLOCATE, DEALLOCATE;

  IMPORT InitStonyBrook;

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
    LastKey  : ARRAY[ 0 .. 127 ] OF CHAR;
    str,string      :ARRAY[0..79] OF CHAR;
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
  FindPositionCh( ndx, '', dumbool );
  InclSet(set^,VAL(CARDINAL,ndx.currentkey.recordnum));
  Assign( ndx.currentkey.value, LastKey );

  WHILE NextRecord( ndx, CurRec ) DO
    cardrec:=VAL(CARDINAL,CurRec);
    IF InSet(set^,cardrec)
    THEN
      error:=TRUE;
      Concat('duplicate entry for ',ndx.currentkey.value,str);
      Concat(str,' record number ',str);
      CardinalToStr(cardrec,1,string);
      Concat(str,string,str);
      WriteEol(outp,str);
    ELSE
      InclSet(set^,cardrec);
    END;
    INC(Keys);
    IF CompareStr( LastKey, ndx.currentkey.value ) > 0
    THEN
      WriteEol(outp,'sort error in index');
      error:=TRUE;
    END (* if *);
    Assign( ndx.currentkey.value, LastKey );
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

BEGIN

  WriteEol( outp,
            'This program will test index files.' );

  IF NOT ParsedParam(1,Name) THEN
    WriteStr(outp,'Enter full Index Name:');
    ReadStr(inp,Name);
  END;

  OpenIndex( Name, ndx, 400 );
  WHILE ~ndx.open DO
    WriteStr(outp,'Not Opened Renter full Index Name:');
    ReadStr(inp,Name);

    OpenIndex( Name, ndx, 400 );

  END (* while *);


  NDXChk(ndx);
  WriteEol( outp, 'Index checking complete.' );
END KeyChk.

