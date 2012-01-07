IMPLEMENTATION MODULE DBCreate;(*$O+ *)
(*
 *  ModBase
 *  Release 1.2
 *  (c) Copyright 1986, 1987 Donald G. Fletcher
 *  (c) Copyright 1986, 1987 PMI
 *  4536 SE 50th
 *  Portland, Oregon  97206
 *  All Rights Reserved
 *
 *  Handles the creation of dBaseIII type data
 *  files.
 November 9, 1993 - jdm - VAR params instead of value, to save stack space,
  in proc BuildDBF.
  January 28, 1995 - use new fewer args to EnvironUtils.GetDate.
  March 2, 1995 - improve error message if memory shortage.
    Remove call to SetDBBuffer at very end of BuildDBF: it uses EMS,
    so we now require user to call it herself.
 *
 *)

FROM SYSTEM IMPORT ADR,ADDRESS;
(* Repertoire modules *)
IMPORT EnvironUtils;
FROM SYSTEM IMPORT TSIZE;
IMPORT FileIO;
IMPORT LowLevel;
IMPORT StringIO;
IMPORT StrEdit;
IMPORT VStorage;
FROM ErrorManager IMPORT WARN;
FROM ModBase3 IMPORT DBFile, DBFieldDescriptor,
     MaxField,SetDBBuffer,InitDBF,DBFieldArray, NameLen;
FROM MiscFunctions IMPORT  FieldNameChar,Alph;
FROM M2Strings IMPORT Assign,Pos, Concat;

IMPORT PassError;

PROCEDURE InitMemo(handle:CARDINAL) ;
VAR
   buf:ARRAY[0..511] OF CHAR;
   i  :CARDINAL;
BEGIN
  FOR i:=1 TO 511 DO
    buf[i]:=0C;
  END (* for *);
  buf[0]:=1C;
  StringIO.PrintMessage(FileIO.BlockWrite(handle,ADR(buf),512));
END InitMemo;


PROCEDURE BuildDBF
          ( VAR filename     : ARRAY OF CHAR;              (* JDM VAR *)
            VAR fields       : ARRAY OF DBFieldDescriptor; (* JDM VAR *)
                NumFields    : CARDINAL; 
            VAR alias        : DBFile);

    (**** 3/95: The following call MUST now follow a call to BuildDBF:
     ***      SetDBBuffer(alias,1);
     ***  (It was removed from BuildDBF because it uses EMS, and we are
     ***  only allowed to lock 2 at a time still, and we want to be able
     ***  to have both fields and alias locked.)
    *)
    (* THIS PROCEDURE WILL SILENTLY OVERWRITE ANY FILE WITH THE
       SAME NAME AS filename -- When used in a program, the
       existing files must be checked and an appropriate warning
       should be given. *)
    (* THIS PROCEDURE DOES NOT CLOSE THE CREATED FILE -- CloseDBF
       must be called to close the file *)
    (* The procedure is to read each field descriptor in the
       array until an illegal name (ie. any name that doesn't
       begin with a letter) is encountered) *)
    (* NOTE THAT FIELDNAMES IN DBASE3 ARE PADDED WITH 0C  *)

    VAR month, day, year, i, j, offset: CARDINAL;
      zstr: ARRAY [1..50] OF CHAR;
      (* zstr is initialized to nulls (0C) and used with
         FileError := FileIO.BlockWrite to write blanks to the
         file *)
      FileError: StringIO.ErrorMessage;
      tmpchar: CHAR; (* used to write CHAR values with BlockWrite *)
      longtmp: LONGINT; (* used to avoid Function Type Coercion *)

    PROCEDURE MemErrOpen;
      VAR
        msg : ARRAY [0..NameLen+20] OF CHAR;
    BEGIN
      Concat("creating dBase file ", filename, msg);
      PassError.MemoryShortage( msg, TRUE);
    END MemErrOpen;

    PROCEDURE ALLOCATE(VAR loc:ADDRESS;size:CARDINAL);
    BEGIN
      IF NOT VStorage.DosAvail( size) THEN
        MemErrOpen;
      END;
      VStorage.DosAlloc(loc,size);
    END ALLOCATE;

    BEGIN
      InitDBF(filename,alias,0,FALSE);
      alias.hasmemo := FALSE;
      alias.length := 1; (* even with no fields, the length is 1 *)
      alias.headerlength := 0;
      alias.numofrecords := VAL(LONGINT,0);
      alias.currentrecnum:= VAL(LONGINT,0);
      alias.open := TRUE;
      EnvironUtils.GetDate( month, day, year);
      FileError := FileIO.CreateFile(alias.fileID, filename);
      LowLevel.Fill(ADR(zstr),HIGH(zstr), 0C);
      FileError := FileIO.BlockWrite(alias.fileID, ADR(zstr),32);
      (* Initialize the first 32 bytes of the header structure *)
      i := 0;
      offset := 2;
      WHILE (i <= HIGH(fields)) AND Alph(fields[i].name[0]) DO
        fields[i].offset := offset;
        FOR j := 0 TO 9 DO
          IF FieldNameChar(fields[i].name[j]) THEN
            FileError := FileIO.BlockWrite(alias.fileID,
                ADR(fields[i].name[j]), 1);
          ELSE
            FileError := FileIO.BlockWrite(alias.fileID,
                ADR(zstr), 1);
          END;
        END; (* for *)
        FileError := FileIO.BlockWrite(alias.fileID, ADR(zstr),
            1); (* puts a byte in the 11th space *)
        IF CAP(fields[i].fldtype) = 'M' THEN
          alias.hasmemo := TRUE;
          fields[i].size := 10;
        ELSIF CAP(fields[i].fldtype) = 'L' THEN
          fields[i].size := 1;
        ELSIF CAP(fields[i].fldtype) = 'D' THEN
          fields[i].size := 8;
        ELSIF (CAP(fields[i].fldtype) # 'C') AND
            (CAP(fields[i].fldtype) # 'N') THEN
          WARN('Illegal type encountered in BuildDBF');
        END;
        tmpchar := CAP(fields[i].fldtype);
        FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
        FileError := FileIO.BlockWrite(alias.fileID, ADR(zstr), 4);
        FileError := FileIO.BlockWrite(alias.fileID,
            ADR(fields[i].size), 1);
        offset := offset + fields[i].size;
        IF CAP(fields[i].fldtype) = 'N' THEN
          FileError := FileIO.BlockWrite(alias.fileID,
              ADR(fields[i].decplaces), 1);
        ELSE
          FileError := FileIO.BlockWrite(alias.fileID, ADR(zstr), 1)
        END;
        FileError := FileIO.BlockWrite(alias.fileID, ADR(zstr), 14);
        alias.length := alias.length + fields[i].size;
        INC(i);
      END; (* while *)
      alias.numberoffields :=  i ;
      IF NumFields<i THEN
        alias.numberoffields:=NumFields
      END;
      ALLOCATE(alias.fieldlist,
          (TSIZE(DBFieldArray)DIV MaxField)*(alias.numberoffields));
      FOR i := 0 TO alias.numberoffields-1 DO
        alias.fieldlist^[i+1] := fields[i];
      END;
      tmpchar := CHR(0DH);
      FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
      (* write the header terminator *)
      longtmp := FileIO.GetFilePtr(alias.fileID);
      alias.headerlength := VAL(INTEGER,longtmp);
      (*
      alias.headerlength := VAL(INTEGER,FileIO.GetFilePtr(alias.fileID));
      *)
        (* Next, set the first byte of the file to 03H or 83H *)
      FileIO.SetFilePtr(alias.fileID,FileIO.FromStart,VAL(LONGINT,0));
      IF alias.hasmemo THEN
        tmpchar := CHR(83H); (* the file has memo fields *)
        FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
        Assign(alias.name,alias.MemoName);
        i:=Pos( ".", alias.MemoName);
        IF i<=HIGH(alias.MemoName)  THEN
          alias.MemoName[i]:=0C;
        END;
        StrEdit.Append(alias.MemoName,'.DBT' );
        StringIO.PrintMessage(FileIO.CreateFile(alias.MemoHandle,alias.MemoName));
        alias.MemoOpen:=TRUE;
        InitMemo(alias.MemoHandle);
      ELSE
        tmpchar := 03C;
        FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
        (* the file doesn't have memos *)
      END; (* if *)
      tmpchar := CHR(year MOD 100);
      FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
        (* Write the year *)
      tmpchar := CHR(month);
      FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
        (* Write the month *)
      tmpchar := CHR(day);
      FileError := FileIO.BlockWrite(alias.fileID, ADR(tmpchar), 1);
        (* Write the day *)
      FileIO.SetFilePtr(alias.fileID, FileIO.FromStart, VAL(LONGINT,8));
      FileError := FileIO.BlockWrite(alias.fileID,
          ADR(alias.headerlength), 2);
      FileError := FileIO.BlockWrite(alias.fileID,
          ADR(alias.length), 2);
      alias.size:=0;
      ALLOCATE(alias.currentrec,alias.length);
    END BuildDBF;

BEGIN
END DBCreate.
(* CRC = 65069; 95 03 03 07 37 28 *)
