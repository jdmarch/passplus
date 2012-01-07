IMPLEMENTATION MODULE DBMisc;
(*
Copyright (c) Delta Software, 1987-1993. All rights reserved.
System:      Extension to MODBASE
Last Edit:   November 12, 1993 10:31 PM 
Author:      Jonathan March
Language:    Logitech Modula-2/86 Version 2
Revision History:
  2/27 - first draft
  March 2, 1987 - pass DBFile as a VAR parameter for efficiency.
    GetFieldByName. Correct bug: ModBase truncates, not fills, var names.
  June 4, 1987 - change specs of DBFieldNumber, GetFieldByName, returning
    success/failure code.
  June 1, 1988 - add GetRequiredField, Get/PutDBCardinal;
  June 4, 1988 - NewDBFile, DisposeDBFile. Change old params to PDBF.
  June 16, 1988 - NewDBIndex, DisposeDBIndex.
  June 23, 1988 - only rebuild index if it is older than dbf file.
  July 8, 1988 - TESTING.. WHY DOES Open not use FindFile fully?
  January 9, 1989 - with ModBase 1.2, DBIndex is now an opaque pointer.
    also ModBase3.fieldlist changed slightly; InitDBF is new.
  July 1, 1989 - FROM SYSTEM IMPORT ADDRESS, for logitech.
    new: const NODESPERINDEX, as first approx.
  August 25, 1989 - temp DiagStorage, not Storage. Later, VStorage.
  September 7, 1989 - bug in NewDBIndex; InitIndex must be after FindFile.
  Sept. 18, 1989 - mbc.  Add GetDBReal, PutDBReal.
  Sept. 24, 1989 - mbc.  GetDBCardinal - blanks in field generate 0.
      **** NOTE: no longer possible to distinguish between blanks and 0
      ***          for cardinal numbers in fields.
  October 6, 1989 - merge jdm 9/7 changes with mbc Sept changes.
    Remove unnecessary REAL -- Real8 conversions.
    Add MissingReal return from GetDBReal.
  October 12, 1989 - mbc.  Modify NewDBFile to use environment var. for
    path to find .DBF files on.  NewDBIndex now looks for .DBX in same
    place as .DBF.
  October 13, 1989 - mbc.  NewDBFile returns false if can't find dbase
    files instead of HALTing.  
  October 14, 1989 - tighten NewDBIndex changes, replace Strings by M2Strings.
  October 16, 1989 - mbc.  Replace NEW, DISPOSE with DosAlloc, DosDealloc in
    NewDBFile.
  May 15, 1990 - mbc.  Small changes to support V2.2 of PMI ModBase.
  June 5, 1990 - mbc.  In NewDBIndex, change test for drive or directory
    indicators to solve problem of index file not being built in proper
    directory.
  January 30, 1991 - speed up NewDBFile and NewDBIndex by having them
    not search through current and load directories before trying to
    open filename as given, directly.
  February 4, 1991 - mbc.  Add GetPrevIndexValue.
  March 16, 1991 - reinstitute full date/time checking on index files,
    using new proc DbIndxes.FileHandle. No longer searches for index
    file, just uses given path info if any. (Normally caller would set
    this to be same as dbf's path. Change index extension to standard .NDX.
    Qualify imports.
  April 9, 1991 - add FileMode to restrict access.
  April 15, 1991 - improve FileMode during index rebuild
  November 24, 1992 - in NewDBIndex, make number of nodes depend on number
    of records in DBF. Could fine-tune by also using key length.
  December 16, 1992 - add proc GetDBLongInt from DicBuild.
  November 12, 1993 - extract index-related types and procs to new DBMisc2.
*)

FROM SYSTEM  IMPORT SIZE;
IMPORT DBFields, StrEdit, StringIO, FileIO, M2Strings,
  ModBase3, PosUtils, StrConv, VStorage;
IMPORT Numbers2, Environ2, FileModes;

CONST
  MaxRealWidth = 20;    (* max. field width for dbase reals *)

PROCEDURE DBFieldNumber
          (     dbp          : PDBF;              (* in *)
                fieldname    : ARRAY OF CHAR;     (* in *)
            VAR fieldNum     : CARDINAL           (* out *)
          )                  : BOOLEAN;           (* out - field exists. *)
  (* look up a field by name, returning the number of the field in the file *)
  VAR
    fullname : ARRAY [0..9] OF CHAR;
    i : CARDINAL;
BEGIN (* procedure DBFieldNumber *)
  IF NOT dbp^.open THEN
    RETURN FALSE;
  END ; (* if NOT *)
  M2Strings.Assign( fieldname, fullname);
  StrEdit.CAPstr( fullname);
  StrEdit.CrunchBlanks( fullname);
  FOR i := 1 TO dbp^.numberoffields  DO
    IF M2Strings.CompareStr( fullname, dbp^.fieldlist^[ i].name) = 0 THEN
      fieldNum := i;
      RETURN TRUE;
    END ; (* if CompareStr *)
  END ; (* for i *)
  RETURN FALSE;
END DBFieldNumber; (* procedure  *)



PROCEDURE GetFieldByName
          (     dbp          : PDBF;              (* in *)
                fieldname    : ARRAY OF CHAR;     (* in *)
            VAR result       : ARRAY OF CHAR      (* out *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* reads string contents of field, in current record. *)
  VAR
    ok : BOOLEAN;
    fieldNum : CARDINAL;
BEGIN (* procedure GetFieldByName *)
  IF DBFieldNumber( dbp, fieldname, fieldNum) THEN
    ModBase3.GetField( dbp^, fieldNum, result, ok);
    RETURN ok;
  END ; (* if DBFieldNumber *)
  RETURN FALSE;
END GetFieldByName; (* procedure  *)


PROCEDURE GetRequiredField
          (    dbp           : PDBF;             (* in *)
               fieldNum      : CARDINAL;         (* in *)
           VAR result        : ARRAY OF CHAR     (* out *)
          );
  (* Get contents of a field which is already known to exist. *)
  VAR ok : BOOLEAN;
BEGIN (* procedure GetRequiredField *)
  ModBase3.GetField( dbp^, fieldNum, result, ok);
  IF NOT ok THEN
    HALT;                (* inconsistency in program; field exists! *)
  END; (* if NOT *)
END GetRequiredField; (* procedure *)

PROCEDURE GetDBCardinal
          (    dbp           : PDBF;             (* in *)
               fieldNum      : CARDINAL;         (* in *)
           VAR result        : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* out - success/failure *)
  VAR numStr : ARRAY [0..12] OF CHAR;
BEGIN (* procedure GetDBCardinal *)
  GetRequiredField( dbp, fieldNum, numStr);
  IF PosUtils.IsBlank( numStr )  THEN
    result := 0;
    RETURN( TRUE );
  ELSE
    RETURN StrConv.StrToCardinal(numStr, 0, result);
  END; (* if IsBlank *)
END GetDBCardinal; (* procedure *)


PROCEDURE PutDBCardinal
          (    dbp           : PDBF;             (* in *)
               fieldNum      : CARDINAL;         (* in *)
               card          : CARDINAL          (* in *)
          );
  VAR
    str : ARRAY [0..5] OF CHAR;
BEGIN (* procedure PutDBCardinal *)
  (* note: CardinalToStr pads left with blanks. If width is not enough, *)
  (* it will exceed width, if it can without overflowing str size. *)
  StrConv.CardinalToStr( card, dbp^.fieldlist^[fieldNum].size, str);
  DBFields.Replace( dbp^, fieldNum, str);
END PutDBCardinal; (* procedure *)


PROCEDURE GetDBReal
          (    dbp           : PDBF;             (* in *)
               fieldNum      : CARDINAL;         (* in *)
           VAR result        : REAL;            (* out *)
           VAR realStatus    : RealNumType       (* out - fail reason *)
           )                 : BOOLEAN;          (* out - success/failure *)
  (* Convert string in DB field into a real number *)
  VAR
    numStr : ARRAY [0..MaxRealWidth] OF CHAR;
BEGIN   (* Procedure GetDBReal *)
  GetRequiredField( dbp, fieldNum, numStr );
  IF PosUtils.IsBlank(numStr) THEN
    result := 0.0 ;
    realStatus := MissingReal;
    RETURN FALSE;
  ELSIF StrConv.StrToReal( numStr, 0, result )  THEN
    (* Have valid data - convert to proper type and set status *)
    realStatus := GoodReal;
    RETURN TRUE;
  ELSE
    result := 0.0 ;
    realStatus := BadReal;
    RETURN FALSE;
  END; (* if IsBlank *)
END GetDBReal;  (* Procedure *)


PROCEDURE GetDBLongInt
          (    dbp           : PDBF;             (* in *)
               fieldNum      : CARDINAL;         (* in *)
           VAR result        : LONGINT           (* out *)
          )                  : BOOLEAN;          (* out - success/failure *)
  VAR
    numStr : ARRAY [0..12] OF CHAR;
BEGIN (* procedure GetDBLongInt *)
  GetRequiredField( dbp, fieldNum, numStr);
  IF PosUtils.IsBlank( numStr )  THEN
    result := 0L;
    RETURN TRUE;
  ELSE
    RETURN StrConv.StrToLongInteger(numStr, 0, result);
  END; (* if IsBlank *)
END GetDBLongInt; (* procedure *)



PROCEDURE PutDBReal
          (   dbp            : PDBF;             (* in *)
              fieldNum       : CARDINAL;         (* in *)
              decimals       : INTEGER;          (* in - decimal places *)
              thisReal       : REAL;            (* in - number to convert *)
          VAR realStatus     : RealNumType       (* out - result of PUT *)
          );
  (* convert thisReal into a string with given # of decimal places *)
  VAR 
    numStr : ARRAY [0..MaxRealWidth] OF CHAR;
    sizecompare : INTEGER;
BEGIN   (* Procedure PutDBReal *)
  (* Note - underflow and overflow are both possible on output *)
  sizecompare := dbp^.fieldlist^[fieldNum].size - CARDINAL(decimals) - 2;
  IF (thisReal > 0.) THEN 
    sizecompare := sizecompare + 1;
  END; (* if thisReal *)
  IF (ABS( thisReal ) > Numbers2.PowerOfTen( sizecompare )) THEN
    realStatus := OverFlowReal;
    RETURN;
  ELSE
    IF (thisReal # 0.) AND (ABS( thisReal ) < Numbers2.PowerOfTen( -decimals ))
    THEN
      realStatus := UnderFlowReal;
      RETURN;
    ELSE
      StrConv.RealToStr( thisReal, decimals, dbp^.fieldlist^
       [fieldNum].size, numStr );
      DBFields.Replace( dbp^, fieldNum, numStr );
      realStatus := GoodReal;
      RETURN;
    END; (* if thisReal *)
  END; (* if ABS *)
END PutDBReal;  (* Procedure *)


PROCEDURE NewDBFile
          ( VAR dbp          : PDBF;             (* out - dbase header ptr *)
                fname        : ARRAY OF CHAR;    (* in - filename *)
                environVar   : ARRAY OF CHAR;    (* in -environ search path *)
                access       : FileModes.FileMode (* in - access mode for file. *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* First tries to open file using only fname. If this does not succeed, *)
  (* finds DBF file in current or load dirs or in environ path. Opens it. *)
  (* If open is successful, dbp will be returned set, else NIL *)
  (* Default extension (if none specified) is ".DBF" *)

  VAR
    fullFile : ARRAY [0..100] OF CHAR;
    handle : CARDINAL;
  CONST
    SAFETY = TRUE;
    BUFSIZE = 512;
BEGIN (* procedure NewDBFile *)
  M2Strings.Assign( fname, fullFile);
  Environ2.DefaultExtension( fullFile, "DBF");
  VStorage.DosAlloc( dbp, SIZE( dbp^ ));                 (* Replaces NEW *)
  ModBase3.InitDBF( fullFile, dbp^, BUFSIZE, SAFETY);
  FileModes.SetMode( access);
  IF ModBase3.OpenDBF( dbp^) THEN
    FileModes.RestoreMode;
    RETURN TRUE;
  END; (* if OpenDBF *)
  (* didn't find it as specified, so hunt around. *** How useful is this?? *)

  IF FileIO.FindFile( handle, fullFile, environVar ) = StringIO.NoError THEN
    IF FileIO.CloseHandle( handle) # StringIO.NoError THEN
      HALT;                  (* if file opens, it should close! *)
    END; (* if CloseHandle *)
    IF ModBase3.OpenDBF( dbp^) THEN
      FileModes.RestoreMode;
      RETURN TRUE;
    END; (* if OpenDBF *)
  END; (* if FindFile *)
  VStorage.DosDealloc( dbp, SIZE( dbp^ ));        (* Replaces Dispose *)
  FileModes.RestoreMode;
  RETURN FALSE;
END NewDBFile; (* procedure *)


PROCEDURE DisposeDBFile( VAR dbp : PDBF);      (* in/out - returned as NIL *)
BEGIN (* procedure DisposeDBFile *)
  IF dbp # NIL THEN
    ModBase3.CloseDBF(dbp^);
    VStorage.DosDealloc( dbp, SIZE( dbp^ ));       (* Replaces Dispose *)
  END; (* if dbp *)
END DisposeDBFile; (* procedure *)


END  DBMisc. (* implementation module *)
(* CRC = 24900; 93 11 12 22 31 14 *)
