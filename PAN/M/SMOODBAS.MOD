IMPLEMENTATION MODULE SmooDbase3;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  September 22, 1998 8:24PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Interface with dBase3 input files.

Revision History:
  Feb 27- March 6, 1987 - SmooData.MOD contains first ModBase3 interface.
  (entries removed here 2/92)
  July 18, 1990 - mbc.  Remove unused references to Storage module.
  April 9, 1991 - open dbase file in Read Only mode.
  May 3, 1991 - replace Messages w/PassError.
  May 10, 1991 - allocate the tentative (Un-Enlisted) data arrays in
    EMS not DOS memory.
  May 17, 1991 - skip any field which has no range defined.
  August 11, 1991 - add param errorIfNotComplete to proc MakeVariableList.
  August 13-14, 1991 - reserve memory in MakeVariableList before allocating
    memory for variables, so some will be left afterwards.
  August 21-22, 1991 - remove references to Subject, Night, Condition; these
    are no longer present in fileInfo. Just have blank "label" now.
    Undo some memory reservation from 8/13 (leak fixed, so not all needed.)
    Remove DebugSwitch (I don't even remember what it was for.)
    Make Please wait message include the filename, and every 10th rec num.
    Qualify imports.
    In DbaseRead, make StrToReal be inline, much faster (2x faster).
  August 24, 1991 - in DbaseRead, hold data so can be moved to EMS in
    chunks instead of one number at a time.
  August 24, 1991 - move varDefArray from stack (overflowing) to heap.
  August 25, 1991 - restrict files read to 15K records, to avoid 32K
    SMD records (either raw or encoded (bigger)).
  December 5-6, 1991 - remove refs to SmooErrors, and fatal errors. Especially,
    report corrupted numbers in dbase file, don't crash.
  December 25, 1991 - created NdxFileOverhead constant (was unnamed constant
    in MakeVariableList), and increased it from 2000 to 4000 bytes. (Still
    quite arbitrary, but got a crash at Davis lab, out of memory.
  February 8, 1992 - permit interruption to abort reading of dbase file.
    Shorten PleaseWait filename to prevent possible overflow.
  December 12, 1992 - Use new PassError.DisplayCount/Msg.
  March 14, 1994 - Interpret an all-blank field as zero, not error.
    (change one line at end of ConvertDBReal.)
  January 29-February 1, 1995 - support longer char fields. Have more flexible,
    usually longer, holding buffer, so can avoid constant EMS Lock/Unlocks.
    Use Numbers2.PowerOfTen instead of recalcing here.
    Add message when DbaseRead returns b/c file not open.
    Add mustComplete param to DbaseRead.
    Check Control-Break during file read, and simulate Break if key struck
    and user wants to stop.
  February 1, 1995 - fix bug: varDefArrayP first index was 0, s.b. 1.
    Add StopWaitingPlease when needed.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo,
    but range of field is still kept in VarInfo.
  February 11, 1996 - Support new dataKind and charsPerElem in ArrayInfo.
    Therefore remove charField and charsPerElem from VDA.
  March 20-25, 1996 - fileInfo.label no longer exists.
    Pass filename to DbaseOpen instead of fileInfo.
    For display msg, take filename from DB record, not from fileInfo.
    Add proc DbaseWrite. Turn safety off in DbaseOpen.
  May 4-9, 1996 - when NO unread variables (all have been read already):
    - for "mustcomplete" (normal operation), disable errmsg; return true.
    - for NOT "mustcomplete": (smoconvert): was no msg; still return false.
    For dbfs w/large # records, screen out too-large char fields,
    and clarify the truncation of the database for num fields.
    Allow reading start of long database (>64K records) (but can still
    only read 15000 records).
  August 29, 1997 - remove fileInterval param from DbaseRead: poor
    structure. Instead, get it explicitly from fileInfo. Get new
    startTime from fileInfo to dataInfo.
  September 2, 1997 - default numeric range based on field width.
  September 22, 1998 - change error message for bad numbers to include
    negative numbers as well (can happen with DC calibration now).

*)

IMPORT SYSTEM;
IMPORT VStorage, Numbers, StrConv, StrEdit, LowLevel,
  ModBase3, Drectory, KbdInput;
IMPORT FileModes, PassError, DBMisc, KeyProcess, Numbers2, Break2;
IMPORT SmooArrays, SmooFileDefs, SmooVariables, PassTypes;

TYPE
  Dbase3Pointer = DBMisc.PDBF;
  DBRecPointer = POINTER TO ARRAY [1..ModBase3.MaxRecLength] OF CHAR;
                 (* taken directly from ModBase3 *)

CONST
  MAXCARDREAL = 65535.0;     (* = 0ffff hex *)
  ELEMSIZE = 2;              (* cardinal array element size. *)
  NdxFileOverhead = 4000;    (* arbitrary amount to save so NdxFiles work *)
  CountStringLength = 5;     (* in please wait msg *)
  MaxDBFNumWidth = 20;       (* from Numbers2.RealToStr ****)

  (**** Restrict # recs read, because of bugs in pmi NdxFiles which
    *** make pgm fail when field size >=32KB. We leave some slack room
    *** because record can expand when encoded by NdxFiles.
    *** We check each char variable depending on its size.
    *)
  MaxDataArray = 30000;
  MaxPossibleRecs = MaxDataArray DIV ELEMSIZE;

TYPE
  VDARec =
    RECORD                (* shorthand qualifier. *)
      multiplier   : REAL; (* = MAXCARD / (high - low) *)
      CASE CARDINAL OF
          0 : arrayHandle  : VStorage.MemHandle;         (* used in Read *)
              highMinusLow : REAL; (* = high - low *)
        | 1 : dataID       : SmooArrays.DataArray;       (* used in Write *)
              decimals     : CARDINAL;
      END;
      dataInfo    : SmooArrays.ArrayInfo;
      posInDBBuf  : CARDINAL;
      fieldLength : CARDINAL;   (* in db record *)
      posInHold   : CARDINAL;   (* in first rec in holdingBuf. *)
      lenInHold   : CARDINAL;
    END;

  VarDef =
    RECORD
      VDA : VDARec;
    END;

CONST
  VarDefElemSize = (SYSTEM.SIZE(VarDef) + 1) DIV 2 * 2;

TYPE
  HoldFieldPtrType =
    RECORD
      CASE CARDINAL OF
        0 : addr : SYSTEM.ADDRESS;
      | 1 : pcard: POINTER TO CARDINAL;
      | 2 : pchar: POINTER TO CHAR;
      END;
    END;

VAR
  holdingBuf : SYSTEM.ADDRESS;  (* holds all vars for several recs *)
  holdingBufSize : CARDINAL;    (* bytes in holdingBuf^ *)


PROCEDURE SqueezeLongToCard( long : LONGINT) : CARDINAL;
BEGIN
  IF long >= VAL(LONGINT, MAX(CARDINAL)) THEN
    RETURN MAX(CARDINAL);
  ELSE
    RETURN VAL(CARDINAL, long);
  END;
END SqueezeLongToCard;


PROCEDURE PrepareAppend( db : DBMisc.PDBF);
  (* Set a db file to prepare for appending a record to end of file.
    Copied from PDDScore.MOD.
    As of 5/96 we can't get here for an overlong db file, b/c the
    size of an array is constrained to be << max card.
  *)
BEGIN
  WITH db^ DO
    NumRecords:=1;
    BufferOffset := 0;
    INC( numofrecords );
    currentrecnum := numofrecords;
    start := numofrecords;
    LowLevel.Fill(  currentrec, length, " " );
  END; (* with db *)
END PrepareAppend; (* procedure *)


PROCEDURE DbaseOpen
          ( VAR filename     : PassTypes.LongFileName ;    (* in/out *)
                writeable     : BOOLEAN;                    (* in *)
            VAR dbPtr        : Dbase3Pointer               (* out *)
          )                  : BOOLEAN;                    (* out - success *)
  (* Open the specified dBase file, which must already exist. *)
  CONST
    SEARCHPATH = "";
  VAR
    mode : FileModes.FileMode;
BEGIN
  IF writeable THEN
    mode := FileModes.RWAccess + FileModes.ShareNone;
  ELSE
    mode := FileModes.ReadAccess + FileModes.ShareRead;
  END;
  IF NOT DBMisc.NewDBFile( dbPtr, filename, SEARCHPATH, mode) THEN
    RETURN FALSE;
  END;
  dbPtr^.Safety := FALSE;
  WITH dbPtr^ DO
    IF NOT writeable AND (numofrecords = 0L) THEN
      DBMisc.DisposeDBFile(dbPtr);
      RETURN FALSE;
    END;
  END;
  RETURN TRUE;
END DbaseOpen;


PROCEDURE DbaseClose
          (     dbPtr        : Dbase3Pointer      (* in *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Closes the file associated with dbPtr. *)
BEGIN
  DBMisc.DisposeDBFile(dbPtr);
  RETURN TRUE;
END DbaseClose;


PROCEDURE MemShort;
BEGIN
  PassError.MemoryShortage("reading or writing dbase file", FALSE);
END MemShort;

PROCEDURE AllocHoldBuf
          (     recSize            : CARDINAL;
            VAR nRecsInBuf         : CARDINAL
          )                        : BOOLEAN;
  VAR
    nn, lo, hi : CARDINAL;
BEGIN
  lo := recSize;
  hi := MAX(CARDINAL) - 16;
  nn := hi;
  REPEAT
    IF VStorage.DosAvail( nn) THEN
      lo := nn;
    ELSE
      hi := nn;
    END;
    nn := lo DIV 2 + hi DIV 2;
  UNTIL hi - lo < 128;
  nRecsInBuf  := lo DIV recSize;
  holdingBufSize := nRecsInBuf * recSize;
  IF NOT VStorage.DosAvail( holdingBufSize) THEN
    MemShort;
    RETURN FALSE;
  END;
  VStorage.DosAlloc( holdingBuf, holdingBufSize);
  RETURN TRUE;
END AllocHoldBuf;


PROCEDURE CleanupReadWrite;
  (* used in DbaseRead/Write. *)
BEGIN
  VStorage.DosDealloc( holdingBuf, holdingBufSize);
  PassError.StopWaitingPlease;
END CleanupReadWrite;


PROCEDURE BeginCountMsg( dbPtr : Dbase3Pointer; msg : ARRAY OF CHAR);
  VAR
    dumDrive : CHAR;
    dumPath  : PassTypes.LongFileName;
    filename : PassTypes.LongFileName;
BEGIN
  Drectory.GetDrivePathAndName( dbPtr^.name, dumDrive, dumPath, filename);
  PassError.DisplayCountMsg("Please wait while I ", msg, filename);
END BeginCountMsg;


PROCEDURE CheckWhetherStop(msg : ARRAY OF CHAR) : BOOLEAN;
  VAR
    theKey : CARDINAL;
BEGIN
  IF NOT Break2.BreakHasHappened AND KeyProcess.KeyStruck() THEN
    theKey := KbdInput.KeyHit( KbdInput.AnyKeyNum);  (* clear keystruck *)
    IF PassError.AskYesNo( msg,
        " the database file; are you sure you want to stop?")
    THEN
      (* simulate a break if user wants to interupt the operation. *)
      Break2.BreakHasHappened := TRUE;
    END;
  END;
  RETURN Break2.BreakHasHappened;
END CheckWhetherStop;

PROCEDURE DbaseRead
          (     dbPtr        : Dbase3Pointer;              (* in *)
                MaxRecs      : CARDINAL;                   (* in *)
                fileDef      : SmooFileDefs.FileDef;       (* in *)
                mustComplete : BOOLEAN            (* in - partialread=error? *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Read the data for a specified number of records, into data array. *)
  (* Creates data array for each variable, then reads the data into it. *)
  (* The database must have been opened already. *)

  VAR
    varDefArrayP : POINTER TO ARRAY [1..ModBase3.MaxField] OF VarDef;
    varDefArrayBytes : CARDINAL;
    nRecs, nVars : CARDINAL;
    retval  : BOOLEAN;
    bytesPerHoldRec : CARDINAL;        (* bytes in holdingBuf for 1 rec. *)


  PROCEDURE MakeVariableList() : BOOLEAN;
    (* Sets nVars, and varDefArrayP^[1..nVars]. Includes setting up
        array storage for each variable which is in the database.
        If mustComplete is true then there will be an error msg
        if either not enough mem for all dbase vars, or if there are no
        dbase vars defined.
    *)
    VAR
      fromStart    : BOOLEAN;
      vari         : SmooVariables.Variable;
      fNum         : CARDINAL;
      varInfo      : SmooVariables.VariableInfo;
      tempHandle   : VStorage.MemHandle;
      tempMemSize  : CARDINAL;
      isCharType   : BOOLEAN;
      fileInfo     : SmooFileDefs.FileDefInfo;
      tempDecimals : CARDINAL;


  PROCEDURE VariableCanBeProcessed() : BOOLEAN;
    (* returns false if not suitable for reading from DB file. *)
  BEGIN
    CASE varInfo.kind OF
      SmooVariables.CharField:
        RETURN varInfo.CharSize <= MaxDataArray DIV nRecs;
    | SmooVariables.NumberField:
        RETURN TRUE;
        (*  RETURN varInfo.HiRange > 0.0;*)
    ELSE RETURN FALSE;
    END;
  END VariableCanBeProcessed;



  BEGIN (* procedure MakeVariableList *)
    nVars := 0;
    bytesPerHoldRec := 0;
    fromStart := TRUE;
    varDefArrayBytes := VarDefElemSize *
      Numbers.Max( dbPtr^.numberoffields,
                  SmooVariables.NVariables( SmooVariables.DatabaseFieldKinds)
                 );
    VStorage.DosAlloc( varDefArrayP, varDefArrayBytes);
    (* Keep memory unallocated, for NdxFiles to use later: *)
    tempMemSize := nRecs * 3 + NdxFileOverhead; (**** 3 assumes card fields? *)
    IF NOT VStorage.AllocMem( tempHandle, tempMemSize) THEN
      MemShort;
      RETURN FALSE;
    END;
    SmooFileDefs.GetFileDefInfo( fileDef, fileInfo);

    LOOP
      IF NOT SmooVariables.FindNextVariable( fromStart, vari) THEN
        EXIT;
      END;
      SmooVariables.GetVariableInfo( vari, varInfo);
      IF VariableCanBeProcessed() AND
              (* if we have previously read it, don't re-read it. *)
         NOT SmooArrays.ArrayExists( fileDef, vari)
      THEN
        isCharType := varInfo.kind = SmooVariables.CharField;
        IF DBMisc.DBFieldNumber( dbPtr, varInfo.FieldName, fNum)
          AND (isCharType OR (dbPtr^.fieldlist^[fNum].fldtype = "N") )
          (* i.e. we permit any kind of db field to go to a char variable,
             but only a numeric db field can go to a numeric variable.
          *)
        THEN
          (* This field exists in database; we'll use it. *)
          INC(nVars);
          WITH varDefArrayP^[nVars] DO  (* shorthand is VDA *)
            IF isCharType THEN
              VDA.dataInfo.dataKind := SmooArrays.CharArray;
            ELSE
              VDA.dataInfo.dataKind := SmooArrays.NumericArray;
            END;
            WITH dbPtr^.fieldlist^[fNum] DO
              VDA.posInDBBuf  := offset;
              VDA.fieldLength := size;
              tempDecimals    := decplaces;
            END;
            VDA.dataInfo.fileID   := fileDef;
            VDA.dataInfo.varID    := vari;
            VDA.dataInfo.saveStatus := SmooArrays.SSUnsavedField;
            VDA.dataInfo.interval  := fileInfo.fileInterval;
            VDA.dataInfo.startTime := fileInfo.startTime;
            VDA.dataInfo.nelems   := nRecs;
            VDA.posInHold         := bytesPerHoldRec;
            IF VDA.dataInfo.dataKind = SmooArrays.CharArray THEN
              VDA.dataInfo.charsPerElem := varInfo.CharSize;
              VDA.lenInHold := Numbers.Min(varInfo.CharSize, VDA.fieldLength);
              VDA.dataInfo.arrayBytes := VDA.dataInfo.nelems * varInfo.CharSize;
            ELSE
              IF varInfo.HiRange <= 0.0 THEN
                IF tempDecimals > 0 THEN
                  INC(tempDecimals);
                END;
                varInfo.HiRange :=
                  Numbers2.PowerOfTen(VDA.fieldLength - tempDecimals);
              END;
              VDA.highMinusLow := varInfo.HiRange - varInfo.LoRange;
              VDA.dataInfo.LoRange := varInfo.LoRange;
              VDA.dataInfo.HiRange := varInfo.HiRange;
              VDA.multiplier   := MAXCARDREAL / VDA.highMinusLow;
              VDA.lenInHold    := ELEMSIZE;
              VDA.dataInfo.arrayBytes := VDA.dataInfo.nelems * ELEMSIZE;
            END;

            IF NOT VStorage.AllocMem( VDA.arrayHandle,
                                      VDA.dataInfo.arrayBytes)
            THEN
              (* not fatal; user can proceed with just the existing vars. *)
              IF mustComplete THEN
                MemShort;
              END;
              DEC(nVars);
              EXIT;
            END; (* if *)
            IF (VDA.dataInfo.dataKind = SmooArrays.CharArray) AND
               (VDA.dataInfo.charsPerElem > VDA.lenInHold)
            THEN
              (* since the actual db field is shorter, pre-fill with blanks *)
              LowLevel.Fill( VStorage.LockMem( VDA.arrayHandle),
                             VDA.dataInfo.arrayBytes, " ");
              VStorage.UnLockMem( VDA.arrayHandle);
            END;
            INC( bytesPerHoldRec, VDA.lenInHold);
          END ; (* with varDefArrayP *)
        END ; (* if DBFieldNumber *)
      END ; (* if kind *)
    END; (* loop  *)

    VStorage.DeallocMem( tempHandle, tempMemSize);
    (**** May 4, 1996 commented out; don't delete: may restore w/option
    IF nVars = 0 THEN
      IF mustComplete THEN
        PassError.MessageBox1( "There are no unread variables in this file");
      END;
      RETURN FALSE;
    END;
    **)
    RETURN TRUE;
  END MakeVariableList;



  PROCEDURE ReadDataFromFile() : BOOLEAN;
    CONST
      MaxErrorsToList = 10;
    VAR
      recnum, varnum : CARDINAL;       (* loop indices *)
      x  : REAL;             (* converted dbase value. *)
      dumData : SmooArrays.DataArray;
      arrayPtr : SmooArrays.ArrayDataPointer;
      countStr  : ARRAY [0..CountStringLength] OF CHAR;
      dbRecordPtr : DBRecPointer;
      recnum2       : CARDINAL;          (* close to recnum *)
      charIndx      : CARDINAL;          (* for array offsets for strings *)
      lastRecInHoldBuf  : CARDINAL;
      errorInRecord : BOOLEAN;
      errorCount    : CARDINAL;
      badRecs    : ARRAY [0..MaxErrorsToList*CountStringLength] OF CHAR;
      holdFieldPtr : HoldFieldPtrType;
      recsInHoldBuf  : CARDINAL;    (* # recs that fit in holdingBuf. *)
      isNumType     : BOOLEAN;

    PROCEDURE ConvertDBReal
              (    start, len : CARDINAL;       (* pos and size of string *)
               VAR x          : REAL            (* result *)
              )               : BOOLEAN;        (* good data? *)
      (* Returns false if any format other than "   ddd  " or " ddd. "
         or "  ddd.  ", where the blanks are optional, and d is digit. *)
      VAR
        iChar, chunk, nDigitsInChunk : CARDINAL;
        blankSoFar, decimal, done : BOOLEAN;
        c : CHAR;

      PROCEDURE AddInChunk;
      BEGIN
        IF decimal THEN
          x := x + FLOAT(chunk) * Numbers2.PowerOfTen(-INTEGER(nDigitsInChunk));
        ELSE
          x := x * Numbers2.PowerOfTen(nDigitsInChunk) + FLOAT( chunk);
          nDigitsInChunk := 0;
        END;
        chunk := 0;
      END AddInChunk;

    BEGIN (* procedure ConvertDBReal *)
      blankSoFar := TRUE;
      done := FALSE;
      decimal := FALSE;
      x := 0.0;
      chunk := 0;
      nDigitsInChunk := 0;

      FOR iChar := start TO start+len-1 DO
        c := dbRecordPtr^[iChar];
        CASE c OF
            " "  :
            IF NOT blankSoFar THEN
              done := TRUE;
            END;

         | "0".."9":
            IF done THEN
              RETURN FALSE;
            END;
            blankSoFar := FALSE;
            chunk := chunk*10 + ORD(c) - ORD("0");
            INC(nDigitsInChunk);
            IF chunk > 6500 THEN
              (* better transfer, can't take another mult by 10. *)
              AddInChunk;
            END;

          | "."  :
            IF done OR blankSoFar OR decimal THEN
              RETURN FALSE;
            END;
            AddInChunk;
            decimal := TRUE;
          ELSE
            RETURN FALSE;
          END; (* case dbRecordPtr^ *)
      END; (* for iChar *)
      IF blankSoFar THEN
        RETURN TRUE;         (**** Just make this FALSE to reject all blanks. *)
      END; (* if blankSoFar *)
      AddInChunk;
      RETURN TRUE;
    END ConvertDBReal;

    PROCEDURE DisposeArrays;
      VAR
        varnum : CARDINAL;
    BEGIN
      FOR varnum := 1 TO nVars  DO
        WITH varDefArrayP^[varnum] DO
          VStorage.DeallocMem( VDA.arrayHandle, VDA.dataInfo.arrayBytes);
        END;
      END;
    END DisposeArrays;

  BEGIN (* procedure ReadDataFromFile *)
    IF nVars = 0 THEN
      (* normally (mustComplete), we can ignore this, so we return true.
         But in smoconvert (NOT mustComplete), we return false as a signal.
      *)
      RETURN mustComplete;
    END;
    IF NOT AllocHoldBuf( bytesPerHoldRec, recsInHoldBuf) THEN
      DisposeArrays;
      RETURN FALSE;
    END;
    BeginCountMsg( dbPtr, "read file ");
    errorCount := 0;
    badRecs := "";
    holdFieldPtr.addr := holdingBuf;
    lastRecInHoldBuf := 0;
    FOR recnum := 1 TO nRecs  DO
      IF recnum MOD 10 = 1 THEN
        PassError.DisplayCount( recnum-1);
        IF CheckWhetherStop("Reading") THEN
          DisposeArrays;
          CleanupReadWrite;
          RETURN FALSE;
        END;
      END;

      ModBase3.ReadDBRec( dbPtr^, VAL( LONGINT, recnum));
      dbRecordPtr := DBRecPointer(dbPtr^.currentrec);      (**** COERCION *)
      errorInRecord := FALSE;
      FOR varnum := 1 TO nVars  DO
        WITH varDefArrayP^[varnum] DO (* shorthand is VDA *)
          IF VDA.dataInfo.dataKind = SmooArrays.NumericArray THEN
            IF NOT ConvertDBReal( VDA.posInDBBuf, VDA.fieldLength, x) THEN
              errorInRecord := TRUE;
              x := 0.0;
            END;
            x := x - VDA.dataInfo.LoRange;
            IF x > VDA.highMinusLow THEN
              x := VDA.highMinusLow;
            ELSIF x < 0.0 THEN
              x := 0.0;
            END;
            holdFieldPtr.pcard^ := TRUNC(0.5 + VDA.multiplier * x);
          ELSIF VDA.lenInHold = 1 THEN
            holdFieldPtr.pchar^ := dbRecordPtr^[VDA.posInDBBuf];
          ELSE
            LowLevel.Move( SYSTEM.ADR(dbRecordPtr^[VDA.posInDBBuf]),
                           holdFieldPtr.addr, VDA.lenInHold);
          END;
          INC(holdFieldPtr.addr, VDA.lenInHold);
        END; (* with *)
      END; (* for *)
      IF errorInRecord THEN
        INC(errorCount);
        IF errorCount < MaxErrorsToList THEN
          StrConv.CardinalToStr( recnum, CountStringLength, countStr);
          StrEdit.Append( badRecs, countStr);
        END;
      END; (* if errorInRecord *)

      IF (recnum MOD recsInHoldBuf = 0) OR (recnum = nRecs) THEN
        (* move converted data from temp buff to EMS buffers. *)

        (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*) (* no range-checking here: *)
        FOR varnum := 1 TO nVars  DO
          WITH varDefArrayP^[varnum] DO (* shorthand is VDA *)
            arrayPtr.pcards := VStorage.LockMem( VDA.arrayHandle);
            holdFieldPtr.addr := holdingBuf + VDA.posInHold;
            isNumType := VDA.dataInfo.dataKind = SmooArrays.NumericArray;
            IF NOT isNumType THEN
              charIndx := lastRecInHoldBuf * VDA.dataInfo.charsPerElem + 1;
            END;
            FOR recnum2 := lastRecInHoldBuf+1 TO recnum DO
              IF isNumType THEN
                arrayPtr.pcards^[ recnum2] := holdFieldPtr.pcard^;
              ELSIF VDA.dataInfo.charsPerElem = 1 THEN
                arrayPtr.pchars^[ recnum2] := holdFieldPtr.pchar^;
              ELSE
                LowLevel.Move( holdFieldPtr.addr,
                               SYSTEM.ADR( arrayPtr.pchars^[charIndx]),
                               VDA.lenInHold);
                INC(charIndx, VDA.dataInfo.charsPerElem);
              END;
              INC(holdFieldPtr.addr, bytesPerHoldRec);
            END;
            VStorage.UnLockMem( VDA.arrayHandle);
          END ; (* with varDefArrayP *)
        END ; (* for varnum *)
        (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O+*)

        holdFieldPtr.addr := holdingBuf;    (* for refilling holdingBuf *)
        lastRecInHoldBuf := recnum;
      END; (* if *)
    END ; (* for recnum *)
    IF errorCount > 0 THEN
      StrConv.CardinalToStr( errorCount, CountStringLength, countStr);
      StrEdit.CrunchBlanks( badRecs);
      PassError.MessageBox4("Negative or invalid numbers in ", countStr,
           " database records were changed to zero. Record numbers:",
           badRecs);
    END;
    FOR varnum := 1 TO nVars  DO
      WITH varDefArrayP^[varnum] DO
        SmooArrays.EnlistArrayGivenHandle( VDA.arrayHandle, VDA.dataInfo,
                                           dumData);
      END;
    END;
    CleanupReadWrite;
    RETURN TRUE;
  END ReadDataFromFile;


  PROCEDURE NoneRead() : BOOLEAN;
  BEGIN
    PassError.MessageBox1("Database not open or no records read");
    RETURN FALSE;
  END NoneRead;

BEGIN (* procedure DbaseRead *)
  nRecs := Numbers.Min( Numbers.Min( MaxRecs, MaxPossibleRecs),
                        SqueezeLongToCard( dbPtr^.numofrecords) );
  IF nRecs = 0 THEN
    RETURN NoneRead();
  END;
  retval := MakeVariableList() AND ReadDataFromFile();
  VStorage.DosDealloc( varDefArrayP, varDefArrayBytes);
  RETURN retval;
END DbaseRead;


PROCEDURE DbaseWrite
          (     dbPtr        : Dbase3Pointer;              (* in^out *)
                MaxRecs      : CARDINAL;                   (* in: 0=implicit*)
                inFileDef    : SmooFileDefs.FileDef;       (* in *)
                statusNow    : SmooArrays.SaveStatusEnum;  (* in *)
                statusAfter  : SmooArrays.SaveStatusEnum   (* in *)
          )                  : BOOLEAN;                    (* out *)
  (* Write all field arrays, whose saveStatus is at least "statusNow",
    in the specified file. "statusNow" should be SSUnsavedField when
    saving from one database to another, or SSChangedField when updating
    one database.

    The number of records written will be MaxRecs if it is nonzero; otherwise
    it will be the number of points in the longest field being saved.
    If this count is greater than the file length, then records will
    be appended to the file; if it is less, the remaining records will
    be unaffected by this operation.

    Variables with fewer points than the number of records being written
    will be end-filled with blanks (char) or zeros (numeric).
    Fields not being saved will not be changed (except that if records are
    added to the file, these fields will be blank in the appended records).

    If the operation succeeds, the saved arrays will have their saveStatus
    changed to "statusAfter".
  *)

  VAR
    varDefArrayP : POINTER TO ARRAY [1..ModBase3.MaxField] OF VarDef;
    varDefArrayBytes : CARDINAL;
    nRecs, nVars, varNum : CARDINAL;
    retval  : BOOLEAN;
    bytesPerHoldRec : CARDINAL;        (* bytes in holdingBuf for 1 rec. *)

  PROCEDURE MakeVariableList() : BOOLEAN;
    VAR
      dataID    : SmooArrays.DataArray;
      arrayInfo : SmooArrays.ArrayInfo;
      varInfo   : SmooVariables.VariableInfo;
      firstIndex : CARDINAL;
      isCharType: BOOLEAN;
      fNum      : CARDINAL;

      PROCEDURE TypeMatches( VAR fld : ModBase3.DBFieldDescriptor) : BOOLEAN;
        (**** Note: in DbaseRead, we permit any dbase field type to be read
         ***  into a smooth character array. But the inverse would require
         ***  special validation, so we don't permit it here in DbaseWrite.
        *)
      BEGIN
        IF fld.size = 0 THEN
          RETURN FALSE;
        END;
        IF isCharType THEN
          RETURN fld.fldtype = "C";
        ELSE
          RETURN (fld.fldtype = "N") AND (fld.size <= MaxDBFNumWidth) AND
                 ((fld.decplaces = 0) OR (fld.decplaces + 2 <= fld.size));
        END;
      END TypeMatches;

  BEGIN (* procedure MakeVariableList *)
    nVars := 0;
    bytesPerHoldRec := 0;
    nRecs := 0;

    varDefArrayBytes := VarDefElemSize * dbPtr^.numberoffields;
    VStorage.DosAlloc( varDefArrayP, varDefArrayBytes);
    firstIndex := 1;
    WHILE SmooArrays.GetArrayByStatus( inFileDef, statusNow, firstIndex,
                                       dataID)
    DO
      SmooArrays.GetArrayInfo( dataID, arrayInfo);
      isCharType := arrayInfo.dataKind = SmooArrays.CharArray;
      IF arrayInfo.varID = SmooVariables.NoVariable THEN HALT END;
      SmooVariables.GetVariableInfo( arrayInfo.varID, varInfo);
      IF DBMisc.DBFieldNumber( dbPtr, varInfo.FieldName, fNum)
         AND TypeMatches( dbPtr^.fieldlist^[fNum])
      THEN
        (* Field exists in database and the type matches; we'll use it. *)
        INC(nVars);
        WITH varDefArrayP^[nVars] DO  (* shorthand is VDA *)
          VDA.dataID   := dataID;
          VDA.dataInfo := arrayInfo;
          nRecs := Numbers.Max(nRecs, arrayInfo.nelems);
          WITH dbPtr^.fieldlist^[fNum] DO
            VDA.posInDBBuf  := offset;
            VDA.fieldLength := size;
            VDA.decimals    := decplaces;
          END;
          VDA.posInHold := bytesPerHoldRec;

          IF isCharType THEN
            VDA.lenInHold := Numbers.Min( arrayInfo.charsPerElem,
                                          VDA.fieldLength);
          ELSE
            VDA.multiplier   := (arrayInfo.HiRange - arrayInfo.LoRange) *
                                Numbers2.PowerOfTen( VDA.decimals) /
                                MAXCARDREAL;
            VDA.lenInHold    := ELEMSIZE;
          END;
          INC( bytesPerHoldRec, VDA.lenInHold);
        END; (* with *)
      END; (* if DBMisc.DBFieldNumber *)
    END;
    IF nVars = 0 THEN
      PassError.MessageBox1( "There are no arrays to save");
      RETURN FALSE;
    END;
    (* The parameter, if any, overrides the array counts, but the result
      cannot be less than the current db file length.
    *)
    IF MaxRecs # 0 THEN
      nRecs := MaxRecs;
    END;
    RETURN TRUE;
  END MakeVariableList;


  PROCEDURE WriteDataToFile() : BOOLEAN;
    VAR
      recnum, varnum : CARDINAL;       (* loop indices *)
      x  : REAL;             (* converted dbase value. *)
      arrayPtr : SmooArrays.ArrayDataPointer;
      dbRecordPtr   : DBRecPointer;
      recnum2       : CARDINAL;          (* close to recnum *)
      charIndx      : CARDINAL;          (* for array offsets for strings *)
      isNumType     : BOOLEAN;
      numStr        : ARRAY [0..MaxDBFNumWidth] OF CHAR;
      holdFieldPtr, fieldPtr : HoldFieldPtrType;
      recsInFile    : CARDINAL;
      recsInHoldBuf  : CARDINAL;    (* # recs that fit in holdingBuf. *)

  BEGIN (* procedure WriteDataToFile *)
    IF NOT AllocHoldBuf( bytesPerHoldRec, recsInHoldBuf) THEN
      RETURN FALSE;
    END;
    recsInFile := SqueezeLongToCard( dbPtr^.numofrecords);
    BeginCountMsg( dbPtr, "write file ");
    FOR recnum := 1 TO nRecs  DO
      IF recnum MOD 10 = 1 THEN
        PassError.DisplayCount( recnum-1);
        IF CheckWhetherStop("Writing") THEN
          CleanupReadWrite;
          RETURN FALSE;
        END;
      END;

      IF recnum MOD recsInHoldBuf = 1 THEN
        LowLevel.Fill( holdingBuf, holdingBufSize, " ");
        (* move internal data from arrays to temp buff. *)
        (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*) (* no range-checking here: *)
        FOR varnum := 1 TO nVars  DO
          WITH varDefArrayP^[varnum] DO (* shorthand is VDA *)
            SmooArrays.GetArrayPointer( VDA.dataID, arrayPtr, SmooArrays.Lock);
            holdFieldPtr.addr := holdingBuf + VDA.posInHold;
            isNumType := VDA.dataInfo.dataKind = SmooArrays.NumericArray;
            IF NOT isNumType THEN
              (**** Must have range-checking off here; may overflow if N/A: *)
              charIndx := (recnum - 1) * VDA.dataInfo.charsPerElem + 1;
            END;
            FOR recnum2 := recnum TO recnum - 1 + recsInHoldBuf DO
              IF recnum2 > VDA.dataInfo.nelems THEN
                IF isNumType THEN
                  (* if char type, was already blank-filled. *)
                  holdFieldPtr.pcard^ := 0;
                END;
              ELSIF isNumType THEN
                holdFieldPtr.pcard^ := arrayPtr.pcards^[ recnum2];
              ELSIF VDA.dataInfo.charsPerElem = 1 THEN
                holdFieldPtr.pchar^ := arrayPtr.pchars^[ recnum2];
              ELSE
                LowLevel.Move( SYSTEM.ADR( arrayPtr.pchars^[charIndx]),
                               holdFieldPtr.addr,
                               VDA.lenInHold);
                INC(charIndx, VDA.dataInfo.charsPerElem);
              END;
              INC(holdFieldPtr.addr, bytesPerHoldRec);
            END;
            SmooArrays.ReleaseArrayData( VDA.dataID, FALSE);
          END ; (* with varDefArrayP *)
        END ; (* for varnum *)
        (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O+*)
        holdFieldPtr.addr := holdingBuf;    (* for emptying holdingBuf *)
      END; (* if *)

      IF recnum <= recsInFile THEN
        ModBase3.ReadDBRec( dbPtr^, VAL( LONGINT, recnum));
      ELSE
        PrepareAppend( dbPtr);
      END;

      dbRecordPtr := DBRecPointer(dbPtr^.currentrec);      (**** COERCION *)
      FOR varnum := 1 TO nVars  DO
        WITH varDefArrayP^[varnum] DO (* shorthand is VDA *)
          fieldPtr.addr := SYSTEM.ADR(dbRecordPtr^[VDA.posInDBBuf]);
          IF VDA.dataInfo.dataKind = SmooArrays.NumericArray THEN
            x := FLOAT(holdFieldPtr.pcard^) * VDA.multiplier +
                 VDA.dataInfo.LoRange;
            Numbers2.RealToStr( x, VDA.decimals, VDA.fieldLength, FALSE,
                                numStr);
            IF (VDA.decimals = 0) AND (numStr[VDA.fieldLength-1] = ".") THEN
              (* strip trailing decimal from integer field & right-justify. *)
              fieldPtr.pchar^ := " ";
              LowLevel.Move( SYSTEM.ADR(numStr), fieldPtr.addr + 1,
                             VDA.fieldLength - 1);
            ELSE
              LowLevel.Move( SYSTEM.ADR(numStr), fieldPtr.addr,
                             VDA.fieldLength);
            END;
          ELSE
            IF VDA.lenInHold < VDA.fieldLength THEN
              LowLevel.Fill( fieldPtr.addr, VDA.fieldLength, " ");
            END;
            IF VDA.lenInHold = 1 THEN
              fieldPtr.pchar^ := holdFieldPtr.pchar^;
            ELSE
              LowLevel.Move( holdFieldPtr.addr, fieldPtr.addr, VDA.lenInHold);
            END;
          END;
          INC(holdFieldPtr.addr, VDA.lenInHold);
        END; (* with *)
      END; (* for *)

      ModBase3.WriteDBRec( dbPtr^);
    END ; (* for recnum *)
    ModBase3.UpdateDBFile( dbPtr^);
    CleanupReadWrite;
    RETURN TRUE;
  END WriteDataToFile;


BEGIN (* procedure DbaseWrite *)
  retval := MakeVariableList() AND WriteDataToFile();
  IF retval THEN
    FOR varNum := 1 TO nVars DO
      WITH varDefArrayP^[varNum] DO
        SmooArrays.SetSaveStatus( VDA.dataID, statusAfter);
      END;
    END;
  END;
  VStorage.DosDealloc( varDefArrayP, varDefArrayBytes);
  RETURN retval;
END DbaseWrite;

END  SmooDbase3. (* implementation module *)
(* CRC = 45041; 98 09 22 20 24 16 *)
