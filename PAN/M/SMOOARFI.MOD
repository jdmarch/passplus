IMPLEMENTATION MODULE SmooArFiles;

NOTE: August 21, 1991 - in progress **************
in the midst of defining the file format. May be premature,
because the big question is what is causing EMS and heap fragmentation
when doing smooth conversion.

(*
System:			Smooth - time series smoother
Last Edit:  December 12, 1992 2:27 PM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	
  Handles creation and access to Smooth internal file storage.

Revision History:
  August 20, 1991 - new: interface modeled on SmooNdxFiles (which it replaces).
  December 12, 1992 - Use new PassError.DisplayCount

*)
(* Repertoire: *)
IMPORT LowLevel, Numbers, NumTypes, M2Strings;
(* jdm: *)
IMPORT FileModes, PassError;
(* Smooth: *)
IMPORT SmooArrays, SmooFileDefs, SmooVariables;

(*  Format of smooth internal file (file of named arrays):
    The first record of the file contains file header info, including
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
  ArrayFile = POINTER TO ArfInfo;
  ArfInfo =
    RECORD
      handle : CARDINAL;
      ....
    END; (* record  *)

  (*$A-*)
  (* Describe physical contents of file: *)
  IndexEntry = 
    RECORD
      hash : LONGINT;
      filePtr : LONGINT;
    END; (* record  *)

  (* This is the physical start of the file. *)
  FileHeaderType =
    RECORD
      fileCode  : ARRAY [0..3] OF CHAR;          (*="ARF" *)
      version   : CARDINAL;                      (* version # of file format *)
      label     : ARRAY [0..40] OF CHAR;         (* user-defined file descrip *)
      startTime : NumTypes.Real8;                (* user-def coord of 1st pt *)
      interval  : NumTypes.Real8;                (* user-def; between points *)
    END ; (* record  *)
  (*$A=*)
  VariableHeaderType =
    RECORD
      low     : NumTypes.Real8;
      high    : NumTypes.Real8;
      nPoints : CARDINAL;
    END ; (* record  *)


PROCEDURE CheckExisting
          ( VAR fileInfo     : SmooFileDefs.FileDefInfo; (* in/out *)
            VAR arf          : ArrayFile         (* out *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* INTERNAL PROCEDURE *)
  (* The Repertoire Arf described in fileInfo has just been opened, *)
  (* and is pointed to by arf. Check that it is a Smooth data file. *)
  (* Fill in the identifier info, from the file header, into fileInfo. *)
  VAR
    fileHeaderRecord : FileHeaderType;
    typeCode : CARDINAL;
BEGIN (* procedure CheckExisting *)
  (* Read and check the file header record. *)
  IF NOT  GetField( arf, HeaderRecName, FileHeader, typeCode,
                    fileHeaderRecord)  OR
     (typeCode # FileTypeCode)
  THEN
    PassError.MessageBox2( arf^.name, " exists but is not a smooth data file");
    RETURN FALSE;
  END ; (* if NOT *)
  (* opened existing file ok: *)
  SafetyOn( arf);
  (* get the information from the file header record. *)
  fileInfo.label     := fileHeaderRecord.label
  fileInfo.interval  := fileHeaderRecord.interval;
  fileInfo.timeStart := fileHeaderRecord.timeStart;
  RETURN TRUE;
END CheckExisting; (* procedure  *)


PROCEDURE OpenOutput
          ( VAR outFileInfo  : SmooFileDefs.FileDefInfo; (* in/out *)
            VAR outArf       : ArrayFile         (* out *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Open the Repertoire output Arf specified in outFileInfo. *)
  (* outFileInfo must also contain the identifier info from the input file *)
  (* which is being linked to this output file. *)
  (* The output file must not be open yet; it may exist, or not. *)
  (* If it does not yet exist, it will be created and the existing *)
  (* identifier information will be used to permanently identify the file. *)
  (* If it already exists, then its existing identifier information will *)
  (* replace the information already in outFileInfo. *)
  (* Note: Once the file has been opened for output, it may be read without *)
  (* being opened again. *)
  (* ****** NOTE - this is not at all generalized **** needs better design. *)
  (* **** Should have better error handling in NdxUserOps ***** *)
  VAR
    outFileHeader : FileHeaderType;
BEGIN (* procedure OpenOutput *)
  FileModes.SetMode( FileModes.RWAccess + FileModes.ShareNone);
  IF OpenArf( outArf, outFileInfo.filename) THEN
    FileModes.RestoreMode;
    RETURN CheckExisting( outFileInfo, outArf);
  ELSE
    (* file does not exist; create it and create the header record. *)
    CreateArf( outArf, outFileInfo.filename, Structure);
    FileModes.RestoreMode;
    SafetyOn( outArf);
    outFileHeader.label    := outFileInfo.label;
    outFileHeader.startTime:= outFileInfo.startTime;
    outFileHeader.interval := outFileInfo.interval;
    IF PutField( outArf, HeaderRecName, FileHeader, FileTypeCode,
                 outFileHeader) AND
       WriteRecord( outArf, HeaderRecName)
    THEN
      (* File created ok, and header record written. *)
      RETURN TRUE;
    ELSE
      PassError.MessageBox2( "Cannot create output data file ",
            outFileInfo.filename);
      RETURN FALSE;
    END ; (* if PutField *)
  END ; (* if OpenArf *)
END OpenOutput; (* procedure  *)


PROCEDURE OpenInput
          ( VAR fileInfo     : SmooFileDefs.FileDefInfo; (* in/out *)
            VAR arf          : ArrayFile         (* out *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Open the existing Repertoire Arf specified in fileInfo. *)
  (* Fill in the identifier info, from the header, into fileInfo. *)
  (* The file is not already open; if it were, we wouldn't be here. *)
  (* ****** NOTE - this is not at all generalized **** needs better design. *)
BEGIN (* procedure OpenInput *)
  (* Open the file, and read and check the file header record. *)
  FileModes.SetMode( FileModes.ReadAccess + FileModes.ShareRead);
  IF NOT OpenArf( arf, fileInfo.filename)  THEN
    FileModes.RestoreMode;
    PassError.MessageBox2( fileInfo.filename,
                  " input file doesn't exist or is damaged");
    RETURN FALSE;
  END ; (* if NOT *)
  FileModes.RestoreMode;
  RETURN CheckExisting( fileInfo, arf);
END OpenInput; (* procedure  *)



PROCEDURE Read
          (     arf          : ArrayFile;        (* in *)
                MaxRecs      : CARDINAL;         (* in *)
                fileDef      : SmooFileDefs.FileDef;  (* in *)
                fileInterval : NumTypes.Real8    (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Read the data for a specified number of records, into data array. *)
  (* Note - will NOT replace existing arrays; to do that, erase them first. *)
  VAR
    fromStart : BOOLEAN;
    vari      : SmooVariables.Variable;
    varInfo   : SmooVariables.VariableInfo;
    varHead : VariableHeaderType;
    dataInfo  : SmooArrays.ArrayInfo;
    data      : SmooArrays.DataArray;
    typeCode  : CARDINAL;
    tempDataPtr : SmooArrays.CardArrayPointer;
    tempDataSize: CARDINAL;
    arrayPointer : SmooArrays.ArrayDataPointer;
    rangeOK   : BOOLEAN;

  CONST
    ELEMSIZE = 2;

BEGIN (* procedure Read *)
  IF (MaxRecs = 0) OR (arf = NIL) THEN
    RETURN FALSE;
  END ; (* if MaxRecs *)
  PassError.DisplayCountMsg( "Please wait briefly while I read file ",
                             arf^.name, "");
  fromStart := TRUE;
  WHILE SmooVariables.FindNextVariable( fromStart, vari) DO
    SmooVariables.GetVariableInfo( vari, varInfo);
    (* **** NOTE - only handles cardinal fields now.. *)
    (* Note: varInfo.FieldName refers to the original dbase field name. *)
    IF ((varInfo.kind=NumberField) OR (varInfo.kind=CharField)) AND
        NOT SmooArrays.ArrayExists( fileDef, vari) AND
        RecordExists( arf, varInfo.FieldName) THEN
      IF GetField( arf, varInfo.FieldName, VariHeader,typeCode,varHead)
         AND (typeCode=VariTypeCode) AND ( varHead.nPoints > 0)
      THEN
        IF varInfo.kind=CharField THEN
          rangeOK := (varHead.low=0.0) AND (varHead.high=0.0);
        ELSIF varInfo.kind=NumberField THEN
          IF varInfo.LowRange >= varInfo.HighRange  THEN
            (* range info for var had not yet been filled in, *)
            (* so do so now, from ndxfile. *)
            varInfo.LowRange  := varHead.low;
            varInfo.HighRange := varHead.high;
            SmooVariables.ChangeVariableInfo( vari, varInfo);
            rangeOK := TRUE;
          ELSE
            rangeOK := (varHead.low=varInfo.LowRange) AND
                       (varHead.high=varInfo.HighRange)
          END; (* if varInfo.LowRange *)
        ELSE
          rangeOK := FALSE;
        END; (* if kind=CharField *)
        IF NOT rangeOK THEN
          PassError.MessageBox2( arf^.name,
                     " has inconsistent range for a field. Not read");
          RETURN FALSE;
          
        END; (* if NOT *)

        WITH dataInfo DO
          fileID := fileDef;
          varID  := vari;
          saved  := TRUE;
          interval := fileInterval;
          nelems := Numbers.Min( varHead.nPoints, MaxRecs);
          IF varInfo.kind=CharField THEN
            arrayBytes := nelems;
          ELSE
            arrayBytes := nelems * ELEMSIZE;
          END ; (* if kind *)
(*          pcards := NIL;*)
        END ; (* with dataInfo *)
        IF GetFieldAdr( arf, varInfo.FieldName, DataField, typeCode,
                        tempDataPtr, tempDataSize) AND
           (typeCode=DataTypeCode) AND (tempDataSize >= dataInfo.arrayBytes)
        THEN
          SmooArrays.AllocateArray( dataInfo.arrayBytes, arrayPointer);
          LowLevel.Move( tempDataPtr, arrayPointer.pcards, dataInfo.arrayBytes);
          SmooArrays.EnlistArray( arrayPointer, dataInfo, data);
        ELSE
          PassError.MessageBox2( "Data array is corrupted in file ",
                  arf^.name);
          RETURN FALSE;
        END ; (* if GetFieldAdr *)
      ELSE
        PassError.MessageBox2( arf^.name,
                " has corrupted ndx file structure");
        RETURN FALSE;
      END ; (* if GetField *)
    END ; (* if kind *)
  END ; (* while FindNextVariable *)
  PassError.StopWaitingPlease;
  RETURN TRUE;
END Read; (* procedure  *)


PROCEDURE Write
          (     arf          : ArrayFile;        (* in *)
                data         : SmooArrays.DataArray  (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Write raw data to an index file. *)
  VAR
    varInfo  : SmooVariables.VariableInfo;
    dataInfo : SmooArrays.ArrayInfo;
    varHead : VariableHeaderType;
    ok : BOOLEAN;
    arrayPointer : SmooArrays.ArrayDataPointer;
BEGIN (* procedure Write *)
  SmooArrays.GetArrayInfo( data, dataInfo);
  IF (dataInfo.arrayBytes = 0) OR (arf = NIL) THEN
    RETURN FALSE;
  END ; (* if dataInfo *)
  (* *** NOTE - assumes, since it is unsaved, that it is a named variable, *)
  (* not an unnamed (temporary) variable. *)
  SmooVariables.GetVariableInfo( dataInfo.varID, varInfo);
  WITH varInfo DO
    WITH varHead DO
      IF kind=CharField THEN
        low := 0.0;
        high:= 0.0;
      ELSE
        low := LowRange;
        high:= HighRange;
      END ; (* if kind *)
      nPoints := dataInfo.nelems;
    END ; (* with varHead *)
    PassError.DisplayCountMsg(
          "Please wait briefly while I save data to file ", arf^.name,"");
    SmooArrays.GetArrayPointer( data, arrayPointer, FALSE);
    ok := PutField( arf, FieldName, VariHeader, VariTypeCode,
                    varHead) AND
          PutFieldAdr( arf, FieldName, DataField, DataTypeCode,
                       arrayPointer.pcards, dataInfo.arrayBytes) AND
          WriteRecord( arf, FieldName);
    SmooArrays.ReleaseArrayData( data, FALSE);
    PassError.StopWaitingPlease;
    RETURN ok;
  END ; (* with varInfo *)
END Write; (* procedure  *)


PROCEDURE Close
          ( VAR arf          : ArrayFile         (* in *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Closes the file associated with arf. *)
BEGIN (* procedure Close *)
  CloseArf( arf);
  RETURN TRUE;
END Close; (* procedure  *)

END  SmooArFiles. (* implementation module *)
(* CRC = 19909; 92 12 12 14 27 22 *)
