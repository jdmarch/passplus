
MODULE Pack;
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

  IMPORT InitJPI;

  FROM StrConv IMPORT
    CardinalToStr;

  FROM EnvironUtils IMPORT ParsedParam;

  FROM StringIO IMPORT
    ReadStr, WriteStr, WriteEol;

  FROM M2Strings IMPORT
    Assign, CompareStr,Concat;

  FROM ModBase3 IMPORT InitDBF,DBFile,OpenDBF;

  FROM DBCopier IMPORT DBPack;

  CONST
    inp      = 0;
    outp     = 1;
    prn      = 4;
    stderror = 2;

  VAR
    dbf      : DBFile;
    Name: ARRAY[0..70] OF CHAR;
BEGIN

  WriteEol( outp,
            'This program Pack Dbase3 Files.' );

  IF NOT ParsedParam(1,Name) THEN
    WriteStr(outp,'Enter full DBase3 file Name:');
    ReadStr(inp,Name);
  END;

  InitDBF( Name, dbf, 40000 ,FALSE);
  WHILE ~OpenDBF(dbf) DO
    WriteStr(outp,'Not Opened Renter full Dbase3 File Name:');
    ReadStr(inp,Name);


  END (* while *);


  DBPack(dbf);
  WriteEol( outp, 'Packing complete.' );
END Pack.
