MODULE BensMerge;
(*
System:     Pass - auxiliary for Benson old visual scoring data
Last Edit:  April 16, 1991 10:12 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Merge visual scoring data from benson lab with time code info from
  a pan output file.

  Input:
    pan .dbf file
    environment variable PASSDBFS to locate file digchans.dbf.
    digchans.dbf to lookup subject code from pan file name
    visual .rw0 file. Format (ASCII):
      /hhmmpppS  (hour minute page stage) or
      pppS
      Stage 0 = awake, 5 = rem, 6 = artifact.
    time code at lights out
    time code at awakening.

   Output:
      page .dbf file: one record per epoch, contains stage and page.
      structure:
        epochnum: num[5]
        pagenum:  num[nnnn.nn]   24 * 60 * 3 = 4320
        timecode: num[nnnn.nn]
        stage: char[1]
        stagealt: char[2]

   Usage:
    BENSMERG  panfileName  lightscode  wakecode
    full path, but no extension needed on panfileName
    time codes can have decimal places.

Revision History:
  April 14-17, 1991 - new
*)
IMPORT InitLogitech, DebugPMD, SYSTEM;
(* Logitech *)
IMPORT ErrorCode, RTSMain;
(* PMI *)
IMPORT DBIndxes, Drectory, EnvironUtils, FileIO, M2Strings, ModBase3,
  PosUtils, StrConv, StrEdit, StringIO, VStorage;
(* JM *)
IMPORT DBMisc, Environ2, FileModes;

CONST
  MaxLongArray = 0FFE0H DIV SYSTEM.SIZE(LONGINT);   (* 64K alloc limit. *)
  (* the following constant is used so that fractional values can be *)
  (* stored in a long integer. Thus 123.456 will be stored as 123456 *)
  LONGMULT = 1000;
  (*$A-*)
TYPE
  LongFileName = ARRAY [0..80] OF CHAR;

  LongArrayPointer = POINTER TO ARRAY [0..MaxLongArray] OF LONGINT;
  CardArrayPointer = POINTER TO ARRAY [0..MaxLongArray] OF CARDINAL;
  CharArrayPointer = POINTER TO ARRAY [0..MaxLongArray] OF CHAR;

  LineInStageFile = 
    RECORD
      (* format is either /HHMMpppS or pppS *)
      CASE CARDINAL OF
        0 : buff  : ARRAY [0..10] OF CHAR;
      | 1 : page  : ARRAY [0..2] OF CHAR;
            stage : CHAR;
      | 2 : Hour   : ARRAY [0..1] OF CHAR;
            Minute : ARRAY [0..1] OF CHAR;
            timePage  : ARRAY [0..2] OF CHAR;
            timeStage : CHAR;
      END; (* case  *)
    END; (* record  *)

  MergeParmsType =
    RECORD
      panFileName : LongFileName;
      lightsOutTC, wakingTC : REAL;
    END; (* record  *)

  PanEpochDataType = 
    RECORD
      numEpochs     : CARDINAL;
      firstEpochNum : CARDINAL;
      arrayBytes    : CARDINAL;
      timeCodes     : LongArrayPointer;          (* scaled by LONGMULT *)
    END; (* record  *)

  StageDataType =
    RECORD
      numTimeMarks : CARDINAL;
      timeMarks    : LongArrayPointer;
      pageAtTimeMarks : CardArrayPointer;
      numStageChanges : CARDINAL;
      scoredPages  : CardArrayPointer;
      stageChanges : CharArrayPointer;
    END; (* record  *)

  MergedDataType =
    RECORD
      
    END; (* record  *)
  (*$A=*)


PROCEDURE RealToLongMult( x : REAL) : LONGINT;
  (* convert a real to longint by multiplying by LONGMULT first. *)
  (* Note: could be done much faster using native FPP ops *)
  VAR
    y : REAL;
    longParts :
      RECORD
        CASE CARDINAL OF
          0 : long : LONGINT; |
          1 : low, high : CARDINAL;
        END; (* case CARDINAL *)
      END; (* record  *)
BEGIN (* procedure RealToLongMult *)
  y := x * FLOAT(LONGMULT) + 0.5;
  longParts.high := TRUNC(y / 65536.0);
  longParts.low := TRUNC( y - FLOAT(longParts.high)*65536.0);
  RETURN longParts.long;
END RealToLongMult; (* procedure *)


PROCEDURE UserError2( str1, str2 : ARRAY OF CHAR);
  (* terminates program. *)
BEGIN (* procedure UserError2 *)
  StringIO.WriteStr( StringIO.outp, str1);
  StringIO.WriteEol( StringIO.outp, str2);
  ErrorCode.SetErrorCode( 1);
  RTSMain.Terminate( RTSMain.Normal);
END UserError2; (* procedure *)

PROCEDURE OutOfMemory;
BEGIN (* procedure OutOfMemory *)
  UserError2("Not enough memory available.","");
END OutOfMemory; (* procedure *)


PROCEDURE ReadParams
          ( VAR mergeParms   : MergeParmsType    (* out *)
          );
  (* If params not available or valid, program terminates. *)
  CONST
    Usage = "Usage: BENSMERG  panfileName TClights  TCwake.";
  VAR  
    lightsOutTCString, wakingTCString : ARRAY [0..20] OF CHAR;
BEGIN (* procedure ReadParams *)
  IF NOT EnvironUtils.ParsedParam( 1, mergeParms.panFileName) OR
     NOT EnvironUtils.ParsedParam( 2, lightsOutTCString) OR
     NOT EnvironUtils.ParsedParam( 3, wakingTCString)
  THEN
    UserError2( Usage, "");
  END; (* if NOT *)

  IF NOT StrConv.StrToReal( lightsOutTCString, 0, mergeParms.lightsOutTC) OR
     NOT StrConv.StrToReal( wakingTCString,    0, mergeParms.wakingTC)
  THEN
    UserError2( Usage, "");
  END; (* if NOT *)
END ReadParams; (* procedure *)


PROCEDURE OpenPanFile
          ( VAR filename     : ARRAY OF CHAR;    (* in *)
            VAR db           : DBMisc.PDBF       (* out *)
          );
  (* open pan dbase data file *)
BEGIN (* procedure OpenPanFile *)
  IF NOT DBMisc.NewDBFile( db, filename, "",
                    FileModes.ReadAccess + FileModes.ShareRead)
  THEN
    UserError2("Cannot open pan file ", filename);
  END; (* if NOT *)
END OpenPanFile; (* procedure *)


PROCEDURE BlankLeftZeroes( VAR numStr : ARRAY OF CHAR);
  (* Blank all leading zeroes except last char of numStr. *)
  VAR
    i : INTEGER;
BEGIN (* procedure BlankLeftZeroes *)
  FOR i := 0 TO M2Strings.Length(numStr) - 2 DO
    IF numStr[i] = '0' THEN
      numStr[i] := ' ';
    ELSE
      RETURN;
    END; (* if numStr *)
  END; (* for i *)
END BlankLeftZeroes; (* procedure *)


PROCEDURE ValidatePanFileName
          ( VAR panFileName  : ARRAY OF CHAR;    (* in/out: (extension added) *)
            VAR path         : ARRAY OF CHAR;    (* out: D:\path\   *)
            VAR groupKey     : ARRAY OF CHAR;    (* out: nnnnX, left blanked *)
            VAR chanKey      : ARRAY OF CHAR     (* out: nn, left blanked  *)
          );
  (* validate pan fileName syntax. Terminate program if not valid. *)
  CONST
    GroupNumLen = 4;         (* nnnn *)
    GroupLetLen = 1;         (* A *)
    ChanNumLen  = 2;         (* nn *)
    ExtensionLen = 4;        (* .DBF *)
    PanFileNameLength = GroupNumLen + GroupLetLen + ChanNumLen + ExtensionLen;
    GroupNumPos = 0;
    GroupLetPos = GroupNumPos + GroupNumLen;
    ChanNumPos  = GroupLetPos + GroupLetLen;
  VAR
    drive : CHAR;
    file  : ARRAY [0..20] OF CHAR;
BEGIN (* procedure ValidatePanFileName *)
  StrEdit.CAPstr( panFileName);
  Environ2.DefaultExtension( panFileName, "DBF");
  Drectory.GetDrivePathAndName( panFileName, drive, path, file);
  M2Strings.Insert( drive, path, 0);
  M2Strings.Insert( ":", path, 1);   (* now path includes drive. *)
  M2Strings.Copy( file, GroupNumPos, GroupNumLen, groupKey);
  M2Strings.Copy( file, ChanNumPos, ChanNumLen, chanKey);
  IF (M2Strings.Length(file) # PanFileNameLength) OR
    NOT PosUtils.IsNumber( groupKey, 0) OR
    NOT PosUtils.IsNumber( chanKey, 0) OR
    NOT PosUtils.IsAlphaChar( file[GroupLetPos])
  THEN
    UserError2(file, " is not a valid name of a pan dbase file: nnnnXnn.DBF.");
  END; (* if M2Strings.Length *)
  BlankLeftZeroes( groupKey);
  BlankLeftZeroes( chanKey);
  StrEdit.Append( groupKey, file[GroupLetPos]);
END ValidatePanFileName; (* procedure *)


PROCEDURE OpenChannelInfoFile
          (     keyFieldNum  : CARDINAL;         (* in *)
            VAR db           : DBMisc.PDBF;      (* out - dbase file *)          
            VAR inx          : DBMisc.PDBX       (* out - index file *)
          );
  (* Open channel info file and its index file. *)
  VAR
    dictPathname, fileName : LongFileName;
BEGIN (* procedure OpenChannelInfoFile *)
  EnvironUtils.ReadEnvironment( "PASSDBFS", dictPathname);
  Environ2.NormalizePath( dictPathname);
  M2Strings.Concat( dictPathname, "DIGCHAN.DBF", fileName);
  IF NOT DBMisc.NewDBFile( db, fileName, "",
                    FileModes.ReadAccess + FileModes.ShareRead)
  THEN
    UserError2("Cannot open channel identification file ", fileName);
  END; (* if NOT *)

  (* Open channel info index file. *)
  M2Strings.Concat( dictPathname, "DIGCHAN.NDX", fileName );
  IF NOT DBMisc.NewDBIndex( inx, "", fileName, db, keyFieldNum,
                            FileModes.ReadAccess + FileModes.ShareRead)
  THEN
    UserError2("Cannot open channel index file ", fileName);
  END; (* if NOT *)
END OpenChannelInfoFile; (* procedure *)


PROCEDURE FindChannelRecord
          (     chanDB       : DBMisc.PDBF;      (* in - already open *)
                chanNX       : DBMisc.PDBX;      (* in - already open *)
                groupFldNum  : CARDINAL;         (* in *)
                chanFldNum   : CARDINAL;         (* in *)
            VAR groupKey     : ARRAY OF CHAR;    (* in *)
            VAR chanKey      : ARRAY OF CHAR     (* in *)
          );
  (* Search for this group and channel number in this file *)
  (* If successful, desired record will be in the data buffer for the dbf. *)
  (* Swiped from PGVMain.MOD, with alterations. *)
  VAR
    foundGroup : BOOLEAN;
    recno      : LONGINT;
    group2, chan2 : ARRAY [0..20] OF CHAR;
BEGIN (* procedure FindChannelRecord *)
  DBIndxes.FindPositionCh( chanNX, groupKey, foundGroup );
  IF foundGroup  THEN
    recno := DBIndxes.CurrentRec( chanNX );
    LOOP
      ModBase3.ReadDBRec( chanDB^, recno);
      IF NOT ModBase3.Deleted( chanDB^) THEN
        (* got a non-deleted channel record; see if group # is ok: *)
        DBMisc.GetRequiredField( chanDB, groupFldNum, group2);
        IF NOT PosUtils.Equal( group2, groupKey) THEN
          EXIT;
        END; (* if NOT *)

        (* We are in the group. See if channel # matches. *)
        DBMisc.GetRequiredField( chanDB, chanFldNum, chan2);
        IF PosUtils.Equal( chan2, chanKey) THEN
          (* found the desired record. *)
          RETURN;
        END; (* if PosUtils.Equal *)
      END; (* if NOT *)
      IF NOT DBIndxes.NextRecord( chanNX, recno) THEN
        EXIT
      END; (* if NOT *)
    END; (* loop  *)
  END; (* if foundGroup *)
  UserError2( "Can't find any record of this group and channel in ",
              "the channel info database DIGCHAN.DBF.");
END FindChannelRecord; (* procedure *)


PROCEDURE LookupSubjCode
          ( VAR groupKey     : ARRAY OF CHAR;    (* in *)
            VAR chanKey      : ARRAY OF CHAR;    (* in *)
            VAR subjCode     : ARRAY OF CHAR     (* out *)
          );
  CONST
    GroupFieldNum = 1; (* field number of GroupNum in Digchans.dbf *)
    ChanFieldNum  = 2; (* field number of channel number in digchans.dbf *)
  VAR
    chanDBF  : DBMisc.PDBF;
    chanNDX  : DBMisc.PDBX;
BEGIN (* procedure LookupSubjCode *)
  OpenChannelInfoFile( GroupFieldNum, chanDBF, chanNDX);
  FindChannelRecord( chanDBF, chanNDX, GroupFieldNum, ChanFieldNum,
                     groupKey, chanKey);
  (* found the desired record. Read subject number. *)
  IF NOT DBMisc.GetFieldByName( chanDBF, "SUBJNUM", subjCode) THEN
    UserError2("No SUBJNUM field in channel info file.","");
  END; (* if NOT *)
  DBMisc.DisposeDBFile( chanDBF);
  DBMisc.DisposeDBIndex( chanNDX);
END LookupSubjCode; (* procedure *)


PROCEDURE OpenStagingFile
          ( VAR path         : ARRAY OF CHAR;    (* in *)
            VAR file         : ARRAY OF CHAR;    (* in *)
            VAR handle       : CARDINAL          (* out *)
          );
  VAR
    fullname : LongFileName;
BEGIN (* procedure OpenStagingFile *)
  M2Strings.Concat( path, file, fullname);
  Environ2.DefaultExtension( fullname, "RW0");
  IF StringIO.NoError # FileIO.OpenFile( handle, fullname) THEN
    UserError2( "Cannot open staging file ", fullname);
  END; (* if StringIO.NoError *)
END OpenStagingFile; (* procedure *)



PROCEDURE ReadPanFile
          (     panDBFile    : DBMisc.PDBF;      (* in *)
            VAR panEpochData : PanEpochDataType  (* out *)
          );
  VAR
    recno, epoch, prevEpoch : CARDINAL;
    timeCode : REAL;
    epochFieldNum, tcFieldNum : CARDINAL;
    realStatus : DBMisc.RealNumType;   (* error enumeration; not used. *)
BEGIN (* procedure ReadPanFile *)
  panEpochData.numEpochs := VAL(CARDINAL, panDBFile^.numofrecords);
  IF NOT DBMisc.DBFieldNumber( panDBFile, "EPOCHNUM", epochFieldNum) OR
     NOT DBMisc.DBFieldNumber( panDBFile, "TIMECODE", tcFieldNum)
  THEN
    UserError2("Pan database missing either EPOCHNUM or TIMECODE field.","");
  END;
  panEpochData.arrayBytes := panEpochData.numEpochs * SYSTEM.SIZE(LONGINT);
  IF NOT VStorage.DosAvail( panEpochData.arrayBytes) THEN
    OutOfMemory;
  END; (* if NOT *)
  VStorage.DosAlloc( panEpochData.timeCodes, panEpochData.arrayBytes);
  FOR recno := 1 TO panEpochData.numEpochs DO
    ModBase3.ReadDBRec( panDBFile^, VAL(LONGINT,recno));
    IF NOT DBMisc.GetDBCardinal( panDBFile, epochFieldNum, epoch) OR
       NOT DBMisc.GetDBReal( panDBFile, tcFieldNum, timeCode, realStatus)
    THEN
      UserError2("",
        "Pan database has been corrupted (EPOCHNUM or TIMECODE fields.)");
    END; (* if NOT *)
    IF recno = 1  THEN
      panEpochData.firstEpochNum := epoch;
    ELSIF prevEpoch + 1 # epoch THEN
      UserError2("Epoch numbers are not consecutive in pan database.","");
    END; (* if recno *)
    prevEpoch := epoch;
    panEpochData.timeCodes^[recno] := RealToLongMult( timeCode);
  END; (* for recno *)
END ReadPanFile; (* procedure *)

PROCEDURE ReadStageFile
          (     stagingHandle : CARDINAL;        (* in *)
            VAR stageData    : StageDataType     (* out *)
          );
BEGIN (* procedure ReadStageFile *)
END ReadStageFile; (* procedure *)



PROCEDURE ReadFiles
          ( VAR panFileName  : ARRAY OF CHAR;    (* in *)
            VAR panEpochData : PanEpochDataType; (* out *)
            VAR stageData    : StageDataType     (* out *)
          );
  (* Opens existing pan file whose name is given. *)
  (* Also opens DIGCHANS.DBF and looks for the channel record which *)
  (* describes the pan file. *)
  (* From this, gets the subject number. From this, looks for the  *)
  (* visual scoring file, and opens it. *)
  (* If successful so far, reads all records in pan file and visual file. *)
  VAR
    groupKey, chanKey, subjCode : ARRAY [0..30] OF CHAR;
    dataPath : LongFileName;
    panDBFile : DBMisc.PDBF;
    stagingHandle : CARDINAL;
    erms : StringIO.ErrorMessage;
BEGIN (* procedure ReadFiles *)
  ValidatePanFileName( panFileName, dataPath, groupKey, chanKey);
  OpenPanFile( panFileName, panDBFile);
  LookupSubjCode( groupKey, chanKey, subjCode);
  OpenStagingFile( dataPath, subjCode, stagingHandle);
  ReadPanFile( panDBFile, panEpochData);
  DBMisc.DisposeDBFile( panDBFile);
  ReadStageFile( stagingHandle, stageData);
  erms := FileIO.CloseHandle( stagingHandle);
END ReadFiles; (* procedure *)



PROCEDURE GetInput
          ( VAR mergeParms   : MergeParmsType;   (* out *)
            VAR panEpochData : PanEpochDataType; (* out *)
            VAR stageData    : StageDataType     (* out *)
          );
BEGIN (* procedure GetInput *)
  ReadParams( mergeParms);
  ReadFiles( mergeParms.panFileName, panEpochData, stageData);
END GetInput; (* procedure *)


PROCEDURE MergeFiles
          (     mergeParms   : MergeParmsType;   (* in *)
                panEpochData : PanEpochDataType; (* in *)
                stageData    : StageDataType;    (* in *)
            VAR mergedData   : MergedDataType    (* out *)
          );
BEGIN (* procedure MergeFiles *)
END MergeFiles; (* procedure *)


PROCEDURE WriteOutput( mergedData : MergedDataType);
BEGIN (* procedure WriteOutput *)
END WriteOutput; (* procedure *)


PROCEDURE Dispose
          ( VAR panEpochData : PanEpochDataType; (* in/out *)
            VAR stageData    : StageDataType;    (* in/out *)
            VAR mergedData   : MergedDataType    (* in/out *)
          );
BEGIN (* procedure Dispose *)
END Dispose; (* procedure *)


PROCEDURE DoMerge;
  VAR
    mergeParms   : MergeParmsType;
    panEpochData : PanEpochDataType;
    stageData    : StageDataType;
    mergedData   : MergedDataType;
BEGIN (* procedure DoMerge *)
  GetInput( mergeParms, panEpochData, stageData);
  MergeFiles( mergeParms, panEpochData, stageData, mergedData);
  WriteOutput( mergedData);
  Dispose( panEpochData, stageData, mergedData);
END DoMerge; (* procedure *)


BEGIN (* module BensMerge *) 
  DoMerge;
END BensMerge. (* module *)
