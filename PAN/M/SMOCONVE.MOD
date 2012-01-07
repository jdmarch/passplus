IMPLEMENTATION MODULE SmoConvert;
(*
Copyright (c) Delta Software, 1991-1996. All rights reserved.
System:     PASS PLUS / Smooth
Last Edit:  May 22, 1996 2:39 PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Converts a DBF file to SHD (short data) format.
  Particularly intended for use converting a PAN output file into
  a file that can be used for smooth input.
  Each input record is a single epoch, all variables, for one channel.
  Each output record is a single variable, all epochs.

Revision History:
  May 5-6, 1991 - new
  May 20, 1991 - fix bug, was ignoring output filename in CopyFiles.
  June 5, 1991 - make varInfo.HighRange for TIM, DTM, be constant instead of
    dependent on epoch length. **** This is temporary until smooth gets smart.
    Also make BLX range be round and reasonable.
    Adjust TIM range upt to 2000 with expectation of lowering in SMC file.
  August 11,14, 1991 - in CopyFiles, permit multiple passes through dbase file,
    in case there is not enough memory for all variables in one pass.
  August 20-21, 1991 - fileInfo no longer contains explicit subj, night, cond.
  February 8, 1992 - in CopyFiles, add var someData to catch when dbf empty.
  December 1, 1992 - use new PosUtils.EqualVal when needed.
  January 29-February 1, 1995 - when defining CharField, set new CharSize.
    Add mustComplete=FALSE param calling ReadFileData.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo,
    but range of field is still kept in VarInfo.
  April 3-5, 1995 - adapting to be more generic (reason is to support
    FFT Power variables, and make a greater variety of data ranges
    possible. Eliminate type PanConversionInfo; instead, use var epochLength,
    and procvar FieldRangeProc.
  March 20, 1996 - fileInfo.label no longer exists. fileInfo.interval now
    named fileInterval, and no longer implies filetype info. Adapt to
    SmooFiles procs that now have VAR params. Set info.writeable.
    SaveFileData now has 3rd (count) parameter.
  April 20, 1996 - call ForgetAllFileDefs instead of EraseAllFileDefs.
  May 8, 1996 - keep some EMS memory away from ReadFileData in case
    SaveFileData needs it during NdxFiles internals.
  May 22, 1996 - in batch mode, don't pause when input file can't be opened.
  September 9, 2007 - fix misuse of proc VStorage.AvailMem (it returns
   total available, not necessarily contiguous). Instead, use
   EMS.LargestEMSAvail.

*)
IMPORT M2Strings, StrEdit, PosUtils, Numbers, VStorage, EMS;
IMPORT PassError, DBMisc, FileModes, Environ2;
IMPORT SmooVariables, SmooFileDefs, SmooArrays, PassBegEnd;

CONST
  MinReserve = 10000;
  MaxReserve = 65000;

PROCEDURE OpenDBFile( VAR dbp : DBMisc.PDBF; VAR dbFile : ARRAY OF CHAR)
          : BOOLEAN;
BEGIN
  IF NOT DBMisc.NewDBFile( dbp, dbFile, "",
                           FileModes.ReadAccess + FileModes.ShareRead)
  THEN
    IF NOT PassBegEnd.batchMode THEN
      PassError.MessageBox3("File ", dbFile, " could not be opened");
    END;
    RETURN FALSE;
  END;
  RETURN TRUE;
END OpenDBFile; (* procedure *)


PROCEDURE DefineVars
          ( dbp              : DBMisc.PDBF;
            FieldRangeProc   : FieldRangeProcType
          )                  : BOOLEAN;
  VAR
    fieldNum : CARDINAL;
    varInfo  : SmooVariables.VariableInfo;
    fieldType : CHAR;
    fieldLen  : CARDINAL;
BEGIN
  FOR fieldNum := 1 TO dbp^.numberoffields DO
    WITH dbp^.fieldlist^[fieldNum] DO
      (* get info from dbase field descriptor *)
      fieldType := CAP(fldtype);
      M2Strings.Assign( name, varInfo.name);
      fieldLen := size;
    END;
    StrEdit.CrunchBlanks( varInfo.name);
    M2Strings.Assign( varInfo.name, varInfo.FieldName);
    IF fieldType = "N" THEN
      varInfo.kind := SmooVariables.NumberField;
      varInfo.LoRange := 0.0;
      varInfo.HiRange := FieldRangeProc( varInfo.name, dbp^.numofrecords);
    ELSE
      varInfo.kind := SmooVariables.CharField;
      varInfo.CharSize := Numbers.Min(fieldLen, SmooVariables.MaxCharSize);
    END;

    IF NOT SmooVariables.NewVariable( varInfo) THEN
      RETURN FALSE;
    END;
  END; (* for fieldNum *)
  RETURN TRUE;
END DefineVars;


PROCEDURE CopyFiles
          ( VAR dbFile       : ARRAY OF CHAR;    (* in - .DBF filename *)
            VAR shFile       : ARRAY OF CHAR;    (* in - .SHD filename *)
                interval     : REAL              (* in *)
          )                  : BOOLEAN;
  CONST
    FileIn  = "INFILE";
    FileOut = "OUTFILE";
  VAR
    fileInfoIn  : SmooFileDefs.FileDefInfo;
    fileInfoOut : SmooFileDefs.FileDefInfo;
    fileInDef   : SmooFileDefs.FileDef;
    ok, more, someData : BOOLEAN;
    reserveHandle : VStorage.MemHandle;
    actualReserve : CARDINAL;
    tempLong : LONGINT;

BEGIN
  fileInfoIn.name := FileIn;
  M2Strings.Assign( dbFile, fileInfoIn.filename);
  fileInfoIn.fileInterval  := interval;
  fileInfoIn.type := "D";
  fileInfoIn.writeable := FALSE;

  fileInfoOut := fileInfoIn;
  fileInfoOut.name := FileOut;
  M2Strings.Assign( shFile, fileInfoOut.filename);
  fileInfoOut.fileInterval := interval;
  fileInfoOut.type := "S";
  fileInfoOut.writeable := TRUE;

  Environ2.DefaultExtension( fileInfoOut.filename, "SMD");
  ok :=  SmooFileDefs.NewFileDef( fileInfoIn) AND
         SmooFileDefs.NewFileDef( fileInfoOut) AND
         SmooFileDefs.OpenInputFile( fileInfoIn.name) AND
         SmooFileDefs.FindFileDef( fileInfoIn.name, fileInDef) AND
         (* Make sure outfile is opened before we try to read as many *)
         (* vars from infile is possible (to avoid memory error). *)
         SmooFileDefs.SaveFileData( fileInfoIn.name, fileInfoOut.name, 0);

  (* Loop is in case there is not enough memory to read all dbase *)
  (* variables at once. Each loop passes through the file once; not *)
  (* real efficient, but easy to code! *)
  someData := FALSE;
  LOOP
    IF NOT ok THEN EXIT; END;
    tempLong := EMS.LargestEMSAvail();
    IF tempLong > VAL(LONGINT, MaxReserve) THEN
      actualReserve := MaxReserve;
    ELSE
      actualReserve := VAL( CARDINAL, tempLong);
    END;
    IF (actualReserve < MinReserve) OR
       NOT VStorage.AllocMem(reserveHandle, actualReserve)
    THEN
      PassError.MemoryShortage("reserve mem", TRUE);
    END;
    more := SmooFileDefs.ReadFileData( fileInfoIn.name, MAX(CARDINAL), FALSE);
    VStorage.DeallocMem( reserveHandle, actualReserve);
    IF NOT more THEN
      EXIT;
    END;
    someData := TRUE;
    ok := SmooFileDefs.SaveFileData( fileInfoIn.name, fileInfoOut.name, 0) AND
          SmooArrays.EraseAllVarsWhichHaveArrays( fileInDef );
  END;
  SmooFileDefs.ForgetAllFileDefs;
  RETURN ok AND someData;
END CopyFiles;


PROCEDURE DbaseToShort
          (     dbFile       : ARRAY OF CHAR;    (* in - .DBF filename *)
                shFile       : ARRAY OF CHAR;    (* in^out - .SHD filename *)
                interval     : REAL;             (* in - SHD point interval *)
                FieldRangeProc : FieldRangeProcType (* in *)
          )                  : BOOLEAN;          (* out - sucess/failure *)
  (* The dbFile is read; each variable is scaled to some kind of integer.
    "interval" is the time interval in user units (minutes, for PASS PLUS)
    between records (epochs) in the file.
    Given the name of each variable in the dbFile, FieldRangeProc returns
    its maximum (truncation) value, which is used to scale the integer data.
  *)

  VAR
    dbp      : DBMisc.PDBF;
BEGIN
  IF NOT OpenDBFile( dbp, dbFile) OR
     NOT DefineVars( dbp, FieldRangeProc)
  THEN
    RETURN FALSE;
  END;
  DBMisc.DisposeDBFile( dbp);
  RETURN CopyFiles( dbFile, shFile, interval);
END DbaseToShort;

END SmoConvert.
(* CRC = 45320;107 09 09 19 02 40 *)
