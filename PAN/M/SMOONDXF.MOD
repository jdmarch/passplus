IMPLEMENTATION MODULE SmooNdxFiles;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  August 29, 1997 2:46 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Handles creation and access to Smooth internal file storage.
  Its name reflects that it is an interface with Repertoire NdxFiles.

Revision History:
  May 9, 21-22 1987 - first draft
  May 25, 1987 - temporary klutzy PutFieldAdr, GetFieldAdr.
  May 28, 1987 - debugging. was incomplete, inconsistent.
  May 29, 1987 - consolidate OpenInput, OpenOutput. (was bug; no Get hdr).
    Please wait message while saving.
  May 30, 1987 - don't read arrays that already exist.
    Adjust to replacement of ArrayInfo.elemsize with arrayBytes.
    No varInfo param to NdxFileWrite.
  June 4, 1987 - aborts if field not exist in NdxFile.
  June 8, 1987 - handle data of type CharField.
  June 10, 1987 - include filename in PleaseWait messages.
  July 15-7, 1987 - use new Array procs to use EMS, in Read and Write.
  October 8, 1987 - force alignment off in FileHeaderType, for
    consistency of disk-stored data.
  April 1, 1988 - converting to Repertoire 1.5: relocate 3 NdxFile procs.
  April 9, 1988 - use new NdxFiles Get/PutFieldAdr.
  May 13, 1988 - fix bug in NdxFileWrite: varHead.nPoints not initialized.
  December 21, 1988 - REAL --> Real8, and re-arrange forwards for JPI.
  February 16, 1990 - mbc.  IMPORT Real8 from PMI for Logitech.
  March 11, 1990 - use M2Strings.
  April 9, 1991 - set file access modes for opening ndx files.
  May 3, 1991 - replace Messages w/PassError.
  May 17, 1991 - in NdxFileRead, get range info from file if not already in
    variable info.
  August 21-22, 1991 - fileInfo now has label (user-defined) instead of
    explicit, rigid Subj, Cond, Night. However we are not yet changing
    the file format; wait for larger redesign of SMD file format.
    Add variable name to please wait message when saving data.
  February 7, 1992 - qualify imports. Shorten please wait msg to fit better.
  December 12, 1992 - Use new PassError.DisplayCount/Msg.
  January 30, 1995 - support longer char fields.
  February 1, 1995 - add error message in NdxFileRead if no variables are
    read. Check Control-Break and other keystroke interrupts.
  February 1, 1995 - add StopWaitingPlease when needed.
  February 2, 1995 - adapt to new GetArrayPointer params.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo,
    Fields from SMD files are not given ranges in VarInfo at all.
    (This is just for pre-defining the range in a DBF file).
  February 11, 1996 - set new fields dataKind and charsPerElem in ArrayInfo.
  March 20-24, 1996 - fileInfo.label no longer exists; .interval is now named
    fileInterval. Replace Real8 by REAL.
    Replace procs NdxFileOpenInput/Output by NdxOpen.
  May 4, 1996 - disable "no unread variables" error msg and return
  May 5, 1996 - don't turn safety on. (Experiment). ****
  August 29, 1997 - remove fileInterval param from NdxFileRead: poor
    structure. Instead, get it explicitly from fileInfo. Get new
    startTime from fileInfo to dataInfo.

  (**** poor error handling still. *)
*)
IMPORT LowLevel, Numbers, NdxBones, NdxTypes, NdxFiles, M2Strings,
  Drectory, KbdInput;
IMPORT FileModes, PassError, Break2, KeyProcess;
IMPORT SmooArrays, SmooFileDefs, SmooVariables, PassTypes;

(*  A smooth internal file is stored as a Repertoire index file.
    The first record of the file is named "FileHeader" and has only
    the field FileHeader present, containing file header info, including
    identifier info.
    All other records are data records, named the same as the original
    raw variable whose data is being stored; these each have 2 fields:
      VariHeader, containing the information about the data;
      DataField, containing the actual data array.
    Note that all the records in one internal file should come from
    the same source file, so will have the same identifier info.
    This could change in future designs.
*)
CONST
  Structure = "FileHeader, VariHeader, DataField";
  FileHeader = "FileHeader";
  VariHeader = "VariHeader";
  DataField  = "DataField";
  HeaderRecName = "SmoothFileHeader"; (* key value for header record. *)
  FileTypeCode = 1;
  VariTypeCode = 2;
  DataTypeCode = 3;

TYPE
  NdxFilePointer = NdxTypes.NdxFileType;
  (*$A-*)
  FileHeaderType =
    RECORD
      dumCard0 : CARDINAL;
      dumCard1 : CARDINAL;
      dumChar  : CHAR;
      interval : REAL;
    END ; (* record  *)
  VariableHeaderType =
    (* this awkward format ensures compatibility with earlier version, when
      low and high were both zero for charsize = 1, and no other charsizes
      were possible:
      **** It would be good to be able to save file and variable labels.
      ***  (the old fileHeader.label was never used.)
    *)
    RECORD
      CASE BOOLEAN OF
        TRUE:  low   : REAL;             (* if numfield (when high # 0.0) *)
      | FALSE: charSizeM1 : CARDINAL;    (* = CharSize-1 when high = 0.0 *)
      END;
      high    : REAL;                    (* = 0.0 if CharField. *)
      nPoints : CARDINAL;
    END ; (* record  *)
  (*$A=*)


PROCEDURE NdxFileCheckExisting
          ( VAR fdef         : SmooFileDefs.FileDef;  (* ^(in/out) *)
                startTime    : REAL;               (* in *)
            VAR ndxFilePtr   : NdxFilePointer     (* out *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* INTERNAL PROCEDURE
    The Repertoire NdxFile described in fileInfo has just been opened,
    and is pointed to by ndxFilePtr. Check that it is a Smooth data file.
    If fileInterval is still unknown, fill it in from the file header.
    The startTime parameter should be the value from the file def already.
  *)
  VAR
    fileHead : FileHeaderType;
    typeCode : CARDINAL;
BEGIN (* procedure NdxFileCheckExisting *)
  (* Read and check the file header record. *)
  IF NOT  NdxFiles.GetField( ndxFilePtr, HeaderRecName, FileHeader, typeCode,
                             fileHead)
     OR (typeCode # FileTypeCode)
     OR (fileHead.interval <= 0.0)
  THEN
    PassError.MessageBox2( ndxFilePtr^.name,
                    " exists but is not a smooth data file, or was damaged");
    RETURN FALSE;
  END;
  (* opened existing file ok: *)
(*  NdxFiles.SafetyOn( ndxFilePtr);*)
  RETURN SmooFileDefs.InheritInterval( fileHead.interval, startTime, fdef,
                                       "existing file and file definition");
END NdxFileCheckExisting;


PROCEDURE NdxOpen
          (     fileDef      : SmooFileDefs.FileDef;       (* in^(in/out) *)
                okToCreate   : BOOLEAN;                    (* in *)
            VAR ndxFile   : NdxFilePointer              (* out *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Open the smooth data file specified by fileDef.
    The output file must not be open yet. It may already exist.
    If it does not yet exist, and "okToCreate", then it will be created.
  *)
  VAR
    fileInfo   : SmooFileDefs.FileDefInfo;
    fileHeader : FileHeaderType;
BEGIN (* procedure NdxOpen *)
  SmooFileDefs.GetFileDefInfo( fileDef, fileInfo);
  IF fileInfo.writeable THEN
    FileModes.SetMode( FileModes.RWAccess + FileModes.ShareNone);
  ELSE
    FileModes.SetMode( FileModes.ReadAccess + FileModes.ShareRead);
  END;
  IF NdxBones.OpenNdxFile( ndxFile, fileInfo.filename) THEN
    FileModes.RestoreMode;
    RETURN NdxFileCheckExisting( fileDef, fileInfo.startTime, ndxFile);
  ELSIF okToCreate THEN
    (* file does not exist; create it and create the header record. *)
    NdxFiles.CreateNdxFile( ndxFile, fileInfo.filename, Structure);
    FileModes.RestoreMode;
(*    NdxFiles.SafetyOn( ndxFile);*)
    WITH fileHeader DO
      dumCard0 := 0;
      dumCard1 := 0;
      dumChar  := " ";
      interval := fileInfo.fileInterval;
    END ; (* with *)
    IF NdxFiles.PutField( ndxFile, HeaderRecName, FileHeader, FileTypeCode,
                          fileHeader)
       AND
       NdxFiles.WriteRecord( ndxFile, HeaderRecName)
    THEN
      RETURN TRUE;  (* File created ok, and header record written. *)
    ELSE
      PassError.MessageBox2( "Cannot create file ", fileInfo.filename);
    END ; (* if NdxFiles.PutField *)
  ELSE
    PassError.MessageBox2( "Cannot find or open file ", fileInfo.filename);
  END ; (* if OpenNdxFile *)
  RETURN FALSE;
END NdxOpen;



PROCEDURE CheckWhetherStop() : BOOLEAN;
  VAR
    theKey : CARDINAL;
BEGIN
  IF NOT Break2.BreakHasHappened AND KeyProcess.KeyStruck() THEN
    theKey := KbdInput.KeyHit( KbdInput.AnyKeyNum);  (* clear keystruck *)
    IF PassError.AskYesNo(
      "Are you sure you want to stop reading or writing the smooth data file?",
      "")
    THEN
      (* simulate a break if user wants to interupt the operation. *)
      Break2.BreakHasHappened := TRUE;
    END;
  END;
  RETURN Break2.BreakHasHappened;
END CheckWhetherStop;


PROCEDURE NdxFileRead
          (     ndxFilePtr   : NdxFilePointer;    (* in *)
                MaxRecs      : CARDINAL;          (* in *)
                fileDef      : SmooFileDefs.FileDef (* in *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Read the data for a specified number of records, into data array. *)
  (* Note - will NOT replace existing arrays; to do that, erase them first. *)
  VAR
    fromStart : BOOLEAN;
    fileInfo  : SmooFileDefs.FileDefInfo;
    vari      : SmooVariables. Variable;
    varInfo   : SmooVariables. VariableInfo;
    varHead   : VariableHeaderType;
    dataInfo  : SmooArrays.ArrayInfo;
    data      : SmooArrays.DataArray;
    typeCode  : CARDINAL;
    tempDataPtr : SmooArrays.CardArrayPointer;
    tempDataSize: CARDINAL;
    arrayPointer : SmooArrays.ArrayDataPointer;
    varWasRead: BOOLEAN;

  CONST
    ELEMSIZE = 2;

  PROCEDURE FieldError( str : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    PassError.StopWaitingPlease;
    PassError.MessageBox4( ndxFilePtr^.name, " contains field ",
                           varInfo.FieldName, str);
    RETURN FALSE;
  END FieldError;



BEGIN (* procedure NdxFileRead *)
  IF (MaxRecs = 0) OR (ndxFilePtr = NIL) THEN
    PassError.MessageBox1("Smooth data file not open or no records read");
    RETURN FALSE;
  END;
  SmooFileDefs.GetFileDefInfo( fileDef, fileInfo);
  varWasRead := FALSE;
  PassError.DisplayCountMsg( "Please wait; reading file ", ndxFilePtr^.name,"");
  fromStart := TRUE;
  WHILE SmooVariables. FindNextVariable( fromStart, vari) DO
    SmooVariables. GetVariableInfo( vari, varInfo);
    (* **** NOTE - only handles cardinal fields now.. *)
    (* Note: varInfo.FieldName refers to the original dbase field name. *)
    IF ( (varInfo.kind IN SmooVariables.DatabaseFieldKinds) AND
         NOT SmooArrays.ArrayExists( fileDef, vari) AND
         NdxFiles.RecordExists( ndxFilePtr, varInfo.FieldName)
       )
    THEN
      IF NdxFiles.GetField( ndxFilePtr, varInfo.FieldName, VariHeader,typeCode,
                            varHead)
         AND (typeCode=VariTypeCode) AND ( varHead.nPoints > 0)
      THEN
        IF CheckWhetherStop() THEN
          PassError.StopWaitingPlease;
          RETURN FALSE;
        END;
        dataInfo.fileID   := fileDef;
        dataInfo.varID    := vari;
        dataInfo.saveStatus := SmooArrays.SSUnsavedField;
        dataInfo.nelems   := Numbers.Min( varHead.nPoints, MaxRecs);
        dataInfo.interval  := fileInfo.fileInterval;
        dataInfo.startTime := fileInfo.startTime;
        IF varInfo.kind=SmooVariables.CharField THEN
          (* See the note for VariableHeaderType. *)
          IF (varHead.high # 0.0) OR
             (varHead.charSizeM1 + 1 # varInfo.CharSize)
          THEN
            RETURN FieldError(
                " which is not a CHAR field or is wrong size CHAR field");
          END;
          dataInfo.dataKind     := SmooArrays.CharArray;
          dataInfo.arrayBytes   := dataInfo.nelems * varInfo.CharSize;
          dataInfo.charsPerElem := varInfo.CharSize;
        ELSE
          IF (varHead.low # 0.0) OR (varHead.high <= varHead.low) THEN
            RETURN FieldError( "whose range is not valid");
          END;
          dataInfo.dataKind   := SmooArrays.NumericArray;
          dataInfo.arrayBytes := dataInfo.nelems * ELEMSIZE;
          dataInfo.LoRange    := varHead.low;
          dataInfo.HiRange    := varHead.high;
        END;

        IF NdxFiles.GetFieldAdr( ndxFilePtr, varInfo.FieldName, DataField,
                                 typeCode, tempDataPtr, tempDataSize) AND
           (typeCode=DataTypeCode) AND (tempDataSize >= dataInfo.arrayBytes)
        THEN
          SmooArrays.AllocateArray( dataInfo.arrayBytes, arrayPointer);
          LowLevel.Move( tempDataPtr, arrayPointer.pcards, dataInfo.arrayBytes);
          SmooArrays.EnlistArray( arrayPointer, dataInfo, data);
          varWasRead := TRUE;
        ELSE
          PassError.StopWaitingPlease;
          PassError.MessageBox2( "Data array is corrupted in file ",
                                 ndxFilePtr^.name);
          RETURN FALSE;
        END;
      ELSE
        PassError.StopWaitingPlease;
        PassError.MessageBox2( ndxFilePtr^.name,
                             " has corrupted ndx file structure");
        RETURN FALSE;
      END ; (* if NdxFiles.GetField *)
    END ; (* if kind *)
  END ; (* while FindNextVariable *)
  PassError.StopWaitingPlease;
  (**** May 4, 1996 commented out; don't delete: may restore w/option
  IF NOT varWasRead THEN
    PassError.MessageBox1( "There are no unread variables in this file");
    RETURN FALSE;
  END;
  **)
  RETURN TRUE;
END NdxFileRead; (* procedure  *)


PROCEDURE NdxFileWrite
          (     ndxFilePtr   : NdxFilePointer;    (* in *)
                data         : SmooArrays.DataArray          (* in *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Write raw data to an index file. *)
  VAR
    varInfo  : SmooVariables. VariableInfo;
    dataInfo : SmooArrays.ArrayInfo;
    varHead : VariableHeaderType;
    ok : BOOLEAN;
    arrayPointer : SmooArrays.ArrayDataPointer;
    dumDrive : CHAR;
    dumPath , filename : PassTypes.LongFileName;
BEGIN
  IF CheckWhetherStop() THEN
    RETURN FALSE;
  END;
  SmooArrays.GetArrayInfo( data, dataInfo);
  IF NOT (dataInfo.dataKind IN SmooArrays.ArrayKinds) OR (ndxFilePtr = NIL)
  THEN
    RETURN FALSE;
  END ; (* if dataInfo *)
  (**** Only supports saving field types, not scalars: *)
  IF dataInfo.arrayBytes = 0 THEN HALT END;
  SmooVariables.GetVariableInfo( dataInfo.varID, varInfo);
  IF varInfo.kind=SmooVariables.CharField THEN
    varHead.high:= 0.0;
    varHead.charSizeM1 := varInfo.CharSize - 1;
  ELSE
    varHead.low := dataInfo.LoRange;
    varHead.high:= dataInfo.HiRange;
  END;
  varHead.nPoints := dataInfo.nelems;
  Drectory.GetDrivePathAndName( ndxFilePtr^.name, dumDrive, dumPath,
                             filename);
  M2Strings.Insert(" to file ", filename, 0);
  PassError.DisplayCountMsg( "Please wait; saving ", varInfo.name,filename);
  SmooArrays.GetArrayPointer( data, arrayPointer, SmooArrays.NoLock);
  ok := NdxFiles.PutField( ndxFilePtr, varInfo.FieldName, VariHeader,
                           VariTypeCode, varHead)
        AND
        NdxFiles.PutFieldAdr( ndxFilePtr, varInfo.FieldName, DataField,
                              DataTypeCode, arrayPointer.pcards,
                              dataInfo.arrayBytes)
        AND
        NdxFiles.WriteRecord( ndxFilePtr, varInfo.FieldName);
  SmooArrays.ReleaseArrayData( data, FALSE);
  PassError.StopWaitingPlease;
  RETURN ok;
END NdxFileWrite; (* procedure  *)


PROCEDURE NdxFileClose
          ( VAR ndxFilePtr   : NdxFilePointer     (* in *)
          )                  : BOOLEAN;           (* out - success/failure *)
  (* Closes the file associated with ndxFilePtr. *)
BEGIN (* procedure NdxFileClose *)
  NdxFiles.CloseNdxFile( ndxFilePtr);
  RETURN TRUE;
END NdxFileClose; (* procedure  *)

END  SmooNdxFiles. (* implementation module *)
(* CRC = 54348; 97 08 29 14 46 30 *)
