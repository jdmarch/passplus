
MODULE CheckRegister;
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


IMPORT BigSets;
IMPORT DateFunctions;
IMPORT DBCreate;
IMPORT DBFields;
IMPORT DBIndxes;
IMPORT DBScreen;
IMPORT ErrorManager;
IMPORT FileIO;
IMPORT KbdInput;
IMPORT M2Strings;
IMPORT ModBase3;
IMPORT NumTypes;
IMPORT PosUtils;
IMPORT SmartScreen;
IMPORT StrConv;
IMPORT StrEdit;
IMPORT VWindows;
IMPORT WindowPrims;

IMPORT InitJPI(*Logitech*);

  VAR
    DataFile : ModBase3.DBFile;
    IndexFile : DBIndxes.DBIndex;
    DataFileName : ARRAY [0..28] OF CHAR;
    recnumber : LONGINT;
    open      :BOOLEAN;

  PROCEDURE CreateRegister();
    VAR
      temp : ARRAY [1..7] OF ModBase3.DBFieldDescriptor;

    PROCEDURE DefineRegister();
      BEGIN
        temp[1].name := 'NUMBER';
        temp[1].size := 5;
        temp[1].fldtype := 'N';
        temp[1].decplaces := 5;
        temp[2].name := 'DATE';
        temp[2].size := 8;
        temp[2].fldtype := 'D';
        temp[3].name := 'PAYEE';
        temp[3].size := 20;
        temp[3].fldtype := 'C';
        temp[4].name := 'DETAIL';
        temp[4].size := 25;
        temp[4].fldtype := 'C';
        temp[5].name := 'AMOUNT';
        temp[5].size := 12;
        temp[5].fldtype := 'N';
        temp[5].decplaces := 10;
        temp[6].name := 'ACCOUNT';
        temp[6].size := 10;
        temp[6].fldtype := 'C';
        temp[7].name := 'OUTSTNDING';
        temp[7].fldtype := 'L';
      END DefineRegister;

    BEGIN
        (* CreateRegister *)
      DefineRegister();
      DBCreate.BuildDBF(DataFileName, temp, 7,DataFile);
    END CreateRegister;


  PROCEDURE EditEntry();
    VAR
      num : ARRAY [1..5] OF CHAR;
      dat : ARRAY [1..8] OF CHAR;
      pay : ARRAY [1..20] OF CHAR;
      det : ARRAY [1..25] OF CHAR;
      amt : ARRAY [1..12] OF CHAR;
      acc : ARRAY [1..10] OF CHAR;
      AllOkay, ok : BOOLEAN;
      checkdated : DateFunctions.Date;
      checknumber, amount : NumTypes.Real8;
      KeyHit: CARDINAL;
    BEGIN
        (* EditEntry *)
      DBFields.GetNumField(DataFile, 1, checknumber);
      StrConv.RealToStr(checknumber, DataFile.fieldlist^[1].size, 0, num);
      DBFields.GetDateField(DataFile, 2, checkdated);
      DateFunctions.DateToStr(checkdated, dat, ok);
      ModBase3.GetField(DataFile, 3, pay, ok);
      ModBase3.GetField(DataFile, 4, det, ok);
      DBFields.GetNumField(DataFile, 5, amount);
      StrConv.RealToStr(amount, DataFile.fieldlist^[5].size, 2, amt);
      ModBase3.GetField(DataFile, 6, acc, ok);
      SmartScreen.ClearScreen();
      REPEAT
        AllOkay := TRUE;
        DBScreen.Say(5, 10, 'Transaction number ');
        DBScreen.Get(DBScreen.Row(), DBScreen.Col(), num);
        DBScreen.Say(DBScreen.Row()+2, 10, '              Date ');
        DBScreen.Get(DBScreen.Row(), DBScreen.Col(), dat);
        DBScreen.Say(DBScreen.Row()+2, 10, '             Payee ');
        DBScreen.Get(DBScreen.Row(), DBScreen.Col(), pay);
        DBScreen.Say(DBScreen.Row()+2, 10, '            Detail ');
        DBScreen.Get(DBScreen.Row(), DBScreen.Col(), det);
        DBScreen.Say(DBScreen.Row()+2, 10, '            Amount ');
        DBScreen.Get(DBScreen.Row(), DBScreen.Col(), amt);
        DBScreen.Say(DBScreen.Row()+2, 10, '           Account ');
        DBScreen.Get(DBScreen.Row(), DBScreen.Col(), acc);
        DBScreen.Say(DBScreen.Row()+3, 5,
            'Hit Esc to quit or skip to another transaction ');
        DBScreen.ReadGets();
        IF NOT StrConv.StrToReal(num, 0, checknumber) THEN
          WindowPrims.MsgBox(VWindows.NE,
              'Invalid transaction number. Press any key to continue.',
              KbdInput.AnyKeyNum, KeyHit);
          num[1] := 0C;
          AllOkay := FALSE;
        END;
        DateFunctions.StrToDate(dat, checkdated, ok);
        IF NOT ok THEN
          WindowPrims.MsgBox(VWindows.NE,
              'Invalid date. Press any key to continue.',
              KbdInput.AnyKeyNum, KeyHit);
          dat[1] := 0C;
          AllOkay := FALSE;
        END;
      UNTIL AllOkay;
      DBFields.ReplaceN(DataFile, 1, checknumber);
      DBFields.ReplaceD(DataFile, 2, checkdated);
      DBFields.Replace(DataFile, 3, pay);
      DBFields.Replace(DataFile, 4, det);
      IF NOT StrConv.StrToReal(amt,0,amount) THEN
        amount := 0.0;
      END;
      DBFields.ReplaceN(DataFile, 5, amount);
      DBFields.Replace(DataFile, 6, acc);
    END EditEntry;


  PROCEDURE Confirm(query : ARRAY OF CHAR) : BOOLEAN;
    VAR
      KeyHit : CARDINAL;
    BEGIN
      WindowPrims.MsgBox(VWindows.SE, query, KbdInput.YorN, KeyHit);
      RETURN KbdInput.CAPkey(KeyHit)=ORD('Y');
    END Confirm;


  PROCEDURE ChangeExtension(VAR name : ARRAY OF CHAR; ext : ARRAY OF
      CHAR);
    VAR
      i : CARDINAL;
    BEGIN
      StrEdit.CutTrailingChars(' ', name);
      IF PosUtils.PresentPos( '.', name, i ) THEN
        StrEdit.OverWrite( ext, name, i + 1 );
      ELSE
        StrEdit.Append( name, '.' );
        StrEdit.Append( name, ext );
      END;
    END ChangeExtension;


  PROCEDURE GetRegisterFile();
    VAR
      inputname : ARRAY [0..25] OF CHAR;
      i : CARDINAL;
      TmpStr : ARRAY [0..255] OF CHAR;
    BEGIN
      REPEAT
        inputname[0] := 0C;
        SmartScreen.ClearScreen();
        DBScreen.Say(5, 10, 'Enter the name of the check register file below');
        DBScreen.Say(6, 10, '(no filename extension is necessary)');
        DBScreen.Get(7, 15, inputname);
        DBScreen.Say(DBScreen.Row(), DBScreen.Col(), '.REG');
        DBScreen.ReadGets();
        IF inputname[0]#0C THEN
          M2Strings.Assign( inputname, DataFileName );
          StrEdit.CrunchBlanks( DataFileName );
          ChangeExtension(DataFileName, 'REG');
          ModBase3.InitDBF(DataFileName,DataFile,0,TRUE);
          IF NOT ModBase3.OpenDBF( DataFile) THEN
            StrEdit.AssignStr(
                'File not found.  Create a new register named ', TmpStr);
            StrEdit.CutTrailingChars( ' ', DataFileName );
            StrEdit.Append(TmpStr, DataFileName);
            StrEdit.Append(TmpStr, '?  (Y/N)');
            IF Confirm(TmpStr) THEN
              CreateRegister();
            ELSE
              inputname[0] := 0C;
              (* Forces us out of the loop. *)
            END;
          END;
        END;
      UNTIL (inputname[0]=0C) OR (DataFile.open);
    END GetRegisterFile;


  PROCEDURE EditRegister();
    VAR
      n : LONGINT;
      ok : BOOLEAN;
      i : CARDINAL;
      TransactionNumStr : ARRAY [0..4] OF CHAR;
    BEGIN
      TransactionNumStr := '     ';
      LOOP (* 1 *)
        REPEAT
          SmartScreen.ClearScreen();
          DBScreen.Say(10, 10,
              'Enter the transaction number (RETURN to exit) ');
          DBScreen.Get(DBScreen.Row(), DBScreen.Col(), TransactionNumStr);
          DBScreen.ReadGets();
          IF M2Strings.Length(TransactionNumStr)=0 THEN
            EXIT;
          END;
          IF PosUtils.IsNumber(TransactionNumStr,0) THEN
            DBIndxes.FindPositionN(IndexFile, TransactionNumStr, ok);
            IF (NOT ok) AND (NOT Confirm(
                'Record not found.  Care to try again? (Y/N)')) THEN
              EXIT;
            END;
          END;
        UNTIL ok;
        recnumber := DBIndxes.CurrentRec(IndexFile);
        LOOP (* 2 *)
          ModBase3.ReadDBRec(DataFile, recnumber);
          EditEntry();
          ModBase3.WriteDBRec(DataFile);
      (*    DBIndxes.DeleteCurrentEntry(IndexFile);
          DBIndxes.AddRecord(DataFile, IndexFile);  done automaticaly *)
          CASE DBScreen.lastdirection OF
            DBScreen.Ahead :
            IF DBIndxes.NextRecord(IndexFile,n) THEN
              recnumber := n;
            END;
          | DBScreen.Back :
            IF DBIndxes.PrevRecord(IndexFile,n) THEN
              recnumber := n;
            END;
          ELSE
            EXIT;
          END;
        END; (* LOOP 2 *)
      END; (* LOOP 1 *)
    END EditRegister;


  PROCEDURE AddToRegister();
    BEGIN
      LOOP
        ModBase3.AppendBlank(DataFile);
        EditEntry();
        ModBase3.WriteDBRec(DataFile);
       (* DBIndxes.AddRecord(DataFile, IndexFile);  done automaticaly *)
        IF NOT Confirm('Add another entry? (Y/N) ') THEN
          EXIT;
        END;
      END;
    END AddToRegister;


  PROCEDURE Add() : BOOLEAN;
    VAR
      EorA : KbdInput.KeyNumSet;
      KeyHit : CARDINAL;
    BEGIN
      BigSets.AppendSet(EorA, "{'e', 'E', 'a', 'A'}");
      WindowPrims.MsgBox(VWindows.SW,
          "Press E to edit entries or A to add new ones.", EorA, KeyHit);
      CASE KeyHit OF
        69, 101 :
               (*ORD('E'), ORD('e')*)
        RETURN FALSE;
      ELSE
        RETURN TRUE;
      END;
    END Add;


  BEGIN
      (* MAIN *)
    LOOP
      DataFile.open := FALSE;
      GetRegisterFile();
      IF DataFile.open THEN
        ChangeExtension(DataFileName, 'NUM');
        DBIndxes.InitIndex(DataFileName,IndexFile,DataFile,30,TRUE);

        (* safetys are set to true *)
        DBIndxes.AddToUpdateList(DataFile,IndexFile);
        (* AddToUpdateList will make indexfile be updated as
           needed *)
        IF NOT FileIO.FileExists(DataFileName) THEN
          DBIndxes.BuildIndex(IndexFile, DataFile, 'NUMBER');
          open:=DBIndxes.OpenIndex( IndexFile);
          AddToRegister();
        ELSE
          open:=DBIndxes.OpenIndex( IndexFile);
          IF Add() THEN
            AddToRegister();
          ELSE
            EditRegister();
          END;
        END;
        ModBase3.CloseDBF(DataFile);
        DBIndxes.CloseIndex(IndexFile);
      END;
      IF Confirm('Do you want to exit to DOS? ') THEN
        EXIT;
      END;
    END;
    SmartScreen.ClearScreen();
  END CheckRegister.
