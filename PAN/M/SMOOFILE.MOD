IMPLEMENTATION MODULE SmooFileDefs;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  August 31, 1997 9:10 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Maintain named file definitions in the Smooth identifier list.
  Process input and output files.

Revision History:
  May 7-9,14, 1987 - first draft.
  May 21, 1987 - adjust calls to NdxFileRead/Write, DbaseRead.
  May 25, 1987 - OpenInputFile, OpenOutputFile.
    in NewFileDef, set all possible file info data; remove numberTimePoints.
  May 26, 1987 - correct sloppy error handling calls.
    Check for file open before doing read.
  May 28, 1987 - OpenOutputFile cleanup - calls new OpenNdxFile procs..
    CloseFile had undefined function return.
    Change specs of OpenInputFile and SaveFileData.
    OpenOutPutFile must set/test interval with other ID.
    remove FileDefInfo.numberPoints.
  May 30, 1987 - use new MarkArraySaved, EraseArraysForFile, GetUnsavedArray,
    instead of obsolete lower level SmooArray procedures.
  May 31, 1987 - use ErrorBox2 in NewFileDef and in other error messages.
  June 2, 1987 - Open not required before read.
  June 4, 1987 - don't abort Save if input file not open.
  September 24, 1987 - cleaning up per m2check.
  January 11, 1989 - overlaying Dbase file routines.
  January 20, 1989 - overlays still not working, and can't be debugged, so
    we won't overlay for now.
  March 11, 1990 - change TSIZE to SIZE, etc. Import SmooDbo1 not SmooDbase3,
    as part of overlaying Smooth a bit.
  November 28, 1990 - Change SmooDbo1 to SmooDb0.
  January 14, 1991 - mbc.  Check filename extension in NewFileDef.
  January 17, 1991 - add EraseAllFileDefs; consequently, extract 2 more
    internal procs: CloseFileDef and FileDefErase.
  May 22, 1991 - fix old bug; output (smd) file was never marked as "opened";
    thus it was never closed!
  August 20, 1991 - fileInfo now has label & startTime, not Subj, Cond, Night.
    Qualify record members.
  February 8, 1992 - permit saving data to be interrupted/aborted.
  April 7, 1993 - replace SmooErrors with PassError and HALT;
  February 1, 1995 - add mustComplete param to proc ReadFileData.
    Move keystroke checking to SmooNdxFiles.
  February 4, 1996 - add param to call to MarkArraySaved.
  March 15, 1996 support proc GetFileDefInfo even for NoFileDef, so that
    non-file-arrays can be labeled without special processing.
  March 20-26, 1996 - Change all name params to VAR. Qualify imports.
    Reformat some comments. Merge OpenOutputFile into SaveFileData.
    Remove info.label. Rename info.interval to fileInterval
    (to distinguish more easily from arrayInfo.interval.) Don't use interval
    to distinguish types; instead, use new info.type. Remove info.startTime.
    Rename fdefInfo to userInfo. Add proc InheritInterval.
    Only permit .SM* and .DB* extensions.
    Remove unused proc UnsavedData.
    Add numrecs param to SaveFileData.
    Close files after Read or Save, unless we're in mid-conversion (i.e.
    called from SmoConvert.)
  April 14, 1996 - adapt to change in NewSmoothIdent params.
  April 20, 1996 - change EraseAllFileDefs to ForgetAllFileDefs, and
    make it dispose of each identifier as well as its data.
  August 29-31, 1997 - remove fileInterval param from DbaseRead & NdxFileRead:
    poor structure. Change InheritInterval to handle start time also.
    In proc OpenFile, set startTime to 0 if it has not already been set.
*)
IMPORT SYSTEM, PosUtils, StrEdit;
IMPORT Environ2, PassError, Numbers2;
IMPORT SmooArrays, SmooDb0, SmooIdent, SmooNdxFiles;
(*IMPORT SmooOverlay;*)

CONST
  DBFformat = "D";
  SMDformat = "S";
TYPE
  FileDef = POINTER TO FileDefRecord;
  FileDefRecord =
    RECORD
      FDR: (* shorthand qualifier. *)
        RECORD
          userInfo : FileDefInfo;
          opened : BOOLEAN;
          CASE CHAR OF
              DBFformat : db3Ptr : SmooDb0.Dbase3Pointer;       (* input *)
            | SMDformat : ndxPtr : SmooNdxFiles.NdxFilePointer; (*in/out?*)
          END;
        END;
    END;


CONST
  FileIDSize = SYSTEM.SIZE(FileDefRecord);

PROCEDURE NewFileDef( info : FileDefInfo)                 (* in *)
                    : BOOLEAN;                (* out - success/failure *)
  (* Create a new file definition to the specifications in info.
    Erases and redefines if file def already exists. Error if identifier
    is in use for a different type of data.
    Initializes unknown file info.
    If info.fileInterval is zero, then it must be an SMD file which already
    exists or any file which will be "saved" from another file.
  *)
  TYPE
    FileExtension = ARRAY [0..3] OF CHAR;
  VAR
    fDefRec : FileDefRecord;
    fExt    : FileExtension;

  PROCEDURE ExtEquals( ext : FileExtension) : BOOLEAN;
  BEGIN
    RETURN (fExt[0] = ext[0]) AND (fExt[1] = ext[1]);
  END ExtEquals;

BEGIN (* procedure NewFileDef *)
  WITH fDefRec DO            (* shorthand FDR *)
    FDR.userInfo  := info;
    FDR.opened := FALSE;
    (* Filename should already be upper case *)
    Environ2.GetExtension( FDR.userInfo.filename, fExt );
    fExt[2] := 0C;           (* truncate to 2 chars. *)
    IF ExtEquals("DB") THEN
      FDR.userInfo.type := DBFformat;
    ELSIF ExtEquals("SM") THEN
      FDR.userInfo.type := SMDformat;
    ELSE
      PassError.MessageBox2( FDR.userInfo.filename,
                             " does not have extension .DB* or .SM*");
      RETURN FALSE;
    END;

    IF NOT SmooIdent.NewSmoothIdent( info.name, SmooIdent.FileIDCode, "file",
                                     fDefRec, EraseFileDef2)
    THEN
      RETURN FALSE;
    END;
    RETURN TRUE;
  END;
END NewFileDef;


PROCEDURE FindFileDef( VAR name : ARRAY OF CHAR;          (* in *)
                       VAR fdef : FileDef)                (* out *)
                     : BOOLEAN;                (* out - success/failure *)
BEGIN
  RETURN SmooIdent.SmoothFind( name, SmooIdent.FileIDCode, FileIDSize, fdef);
END FindFileDef;


PROCEDURE RequiredFileDef
          ( VAR name : ARRAY OF CHAR;  (* in *)
            VAR fdef : FileDef         (* out *)
          ) : BOOLEAN;                 (* out - success? *)
  (* gives error message, using str, if filedef undefined. *)
BEGIN
  IF NOT FindFileDef( name, fdef) THEN
    PassError.MessageBox2( name, " is not defined as file ID");
    RETURN FALSE;
  END;
  RETURN TRUE;
END RequiredFileDef;


PROCEDURE FindNextFileDef( VAR FromStart : BOOLEAN;     (* in/out *)
                           VAR fdef : FileDef)         (* out *)
                         : BOOLEAN;         (* out - success/failure *)
  (* If FromStart, starts search for next file definition at start
    of list; else resumes search after last one found. Always sets
    FromStart to FALSE. Returns TRUE, and sets fdef if found.
  *)
BEGIN
  RETURN SmooIdent.SmoothFindNext( FromStart, SmooIdent.FileIDCode,
                                   FileIDSize, fdef);
END FindNextFileDef;


PROCEDURE GetFileDefInfo( fdef : FileDef;              (* in *)
                          VAR info : FileDefInfo);     (* out *)
  (* return the specifications of this file definition. *)
BEGIN
  IF fdef = NoFileDef THEN
    info.name     := "*";
    info.filename := "*";
  ELSE
    info := fdef^.FDR.userInfo;
  END; (* if fdef *)
END GetFileDefInfo;


PROCEDURE DisposeAssocData( fdef : FileDef);
  (* INTERNAL PROC used by EraseFileDef and ForgetAllFileDefs. *)
BEGIN
  IF CloseFileDef( fdef) THEN END;
  SmooArrays.EraseArraysForFile( fdef);
END DisposeAssocData;


PROCEDURE EraseFileDef( VAR name : ARRAY OF CHAR);         (* in *)
  (* dispose of the file definition.
    Need to close the file, and dispose of any data arrays that
    derive from it.
  *)
  VAR
    fdef : FileDef;
BEGIN
  IF FindFileDef( name, fdef) THEN
    SmooIdent.SmoothIdentErase;
    DisposeAssocData( fdef);
  END;
END EraseFileDef;


PROCEDURE EraseFileDef2( name : ARRAY OF CHAR);
  (**** necessitated by the (undesirable?) fact that NewSmoothIdent wants
   ***  a value, not var, parameter for this proc. *)
BEGIN
  EraseFileDef( name);
END EraseFileDef2;


PROCEDURE ForgetAllFileDefs;
  (* dispose of all file definitions (and so of their data.) *)
BEGIN
  SmooIdent.SmoothIdentForgetType(
      SmooIdent.FileIDCode, FileIDSize,
      SmooIdent.AddrProc(DisposeAssocData));  (**** COERCE procvar *)
END ForgetAllFileDefs;


PROCEDURE OpenFile
          ( fdef             : FileDef;
            writeMode        : BOOLEAN;
            showErms         : BOOLEAN     (* we prefer not in SMOCONV *)
          )                  : BOOLEAN;
BEGIN
  WITH fdef^ DO              (* shorthand FDR *)
    IF writeMode AND NOT FDR.userInfo.writeable THEN
      PassError.MessageBox2( FDR.userInfo.name,
                             " was not defined with WRITE permission");
      RETURN FALSE;
    END;
    IF NOT FDR.opened THEN
      IF FDR.userInfo.startTime < 0.0 THEN
        FDR.userInfo.startTime := 0.0; (* Default start time. *)
      END;
      CASE FDR.userInfo.type OF
          DBFformat :
            (**** SmooOverlay.Load(SmooOverlay.DbaseFiles); *)
            FDR.opened := SmooDb0.DbaseOpen( FDR.userInfo.filename,
                                             FDR.userInfo.writeable,
                                             FDR.db3Ptr);
        | SMDformat :
            FDR.opened := SmooNdxFiles.NdxOpen( fdef, writeMode,
                                                FDR.ndxPtr);
        ELSE
          HALT;
      END;
      IF NOT FDR.opened AND showErms THEN
        PassError.MessageBox2( "Can't open ", FDR.userInfo.filename);
      END;
    END;
    RETURN FDR.opened;
  END ; (* with *)
END OpenFile;


PROCEDURE OpenInputFile( VAR name : ARRAY OF CHAR) : BOOLEAN;
  (* For the identifier "name", open the file.
    If fileInterval was not already set for .SMD, sets it.
    In practice, this is only called from Smoconvert.mod
  *)
  VAR
    fdef : FileDef;
BEGIN
  RETURN
    RequiredFileDef( name, fdef) AND
    OpenFile( fdef, FALSE, FALSE);
END OpenInputFile;


PROCEDURE InheritInterval
          (     sourceInterval : REAL;           (* in *)
                sourceStart    : REAL;           (* in *)
            VAR targetFile     : FileDef;          (* in^(in/out) *)
                str            : ARRAY OF CHAR     (* in; part of err msg. *)
          )                    : BOOLEAN;          (* ok? *)
  (* If the target interval and start time are not known, they inherit from
    the source. If they are known then source and target must match,
    else error msg and return false.

    As of 8/97, this is called from 3 places:
     - Below, in SaveFileData, when data from one file is saved in another.
     - In SmooNdxFiles.NdxFileCheckExisting, when comparing a newly opened
       file to the existing filedef.
     - In SmooFor2.CheckArrayResult, when saving an array to a field variable,
       comparing the array's settings to the filedef's.
  *)

  PROCEDURE InheritOne
            (     missing : BOOLEAN;      (* whether target is missing *)
                  source  : REAL;         (* value to set or compare to target *)
              VAR target  : REAL;
                  which   : ARRAY OF CHAR
            )             : BOOLEAN;
    CONST
      NumStrLen = 10;
      NumDec    = 5;
      Tolerance = 1.0E-5;
      ErmsLength = NumStrLen * 2 + 50;
    VAR
      erms : ARRAY [0..ErmsLength] OF CHAR;

    PROCEDURE AppendNum( VAR x : REAL);
      VAR
        numStr : ARRAY [0..NumStrLen] OF CHAR;
    BEGIN
      Numbers2.RealToStr( x, NumDec, NumStrLen, TRUE, numStr);
      StrEdit.Append( erms, numStr);
    END AppendNum;

  BEGIN
    IF missing THEN
      target := source;
    ELSIF ABS( source - target) > Tolerance THEN
      erms := " are different: they are ";
      AppendNum( source ); StrEdit.Append( erms, " and ");
      AppendNum( target);
      PassError.MessageBox4( which, erms, ", respectively, for ", str);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END InheritOne;

BEGIN (* procedure InheritInterval *)
  WITH targetFile^ DO (* FDR *)
    RETURN
      InheritOne( FDR.userInfo.fileInterval <= 0.0,
                  sourceInterval, FDR.userInfo.fileInterval, "Two intervals")
      AND
      InheritOne( FDR.userInfo.startTime < 0.0,
                  sourceStart, FDR.userInfo.startTime, "Two start times");
  END;
END InheritInterval;


PROCEDURE CloseFileDef( fdef : FileDef) : BOOLEAN;
  (* Internal proc, called from CloseFile and DisposeAssocData. *)
BEGIN
  WITH fdef^ DO
    IF FDR.opened THEN
      CASE FDR.userInfo.type OF
          DBFformat :
            FDR.opened := NOT SmooDb0.DbaseClose( FDR.db3Ptr);
            IF NOT FDR.opened THEN
(*              SmooOverlay.UnLoad(SmooOverlay.DbaseFiles);*)
            END;
        | SMDformat :
            FDR.opened := NOT SmooNdxFiles.NdxFileClose( FDR.ndxPtr);
        ELSE
          HALT;
      END;
      RETURN NOT FDR.opened;
    ELSE
      RETURN TRUE;           (* if already closed, no problem. *)
    END ; (* if opened *)
  END ; (* with fdef *)
END CloseFileDef;


PROCEDURE CloseFile( VAR name : ARRAY OF CHAR) : BOOLEAN;
  (* No error if file is already closed. *)
  VAR
    fdef : FileDef;
BEGIN
  RETURN RequiredFileDef( name, fdef) AND CloseFileDef( fdef);
END CloseFile;


PROCEDURE ReadFileData( VAR name : ARRAY OF CHAR;           (* in *)
                        numrecs   : CARDINAL;               (* in *)
                        mustComplete : BOOLEAN              (* in *)
                      ) : BOOLEAN;             (* out - success/failure *)
  (* Read data from file for all defined raw variables that are in file.
    IFF mustComplete, then Dbase files give err msg when not all vars read.
    Closes file after read, if mustComplete or error (leaves open when
    not mustComplete, in SmooConvert, because may take several passes.)
  *)
  VAR
    fdef : FileDef;
    ok   : BOOLEAN;
BEGIN
  IF RequiredFileDef( name, fdef) THEN
    IF OpenFile( fdef, FALSE, TRUE) THEN
      WITH fdef^ DO
        IF FDR.userInfo.fileInterval <= 0.0 THEN
          PassError.MessageBox1(
            "You may not read from a file which has no interval specified");
          ok := FALSE;
        ELSE
          CASE FDR.userInfo.type OF
              DBFformat :
                ok := SmooDb0.DbaseRead( FDR.db3Ptr, numrecs, fdef,
                                         mustComplete);
            | SMDformat :
                ok := SmooNdxFiles.NdxFileRead( FDR.ndxPtr, numrecs, fdef);
            ELSE
              HALT;
          END;
        END;
      END; (* with *)
      IF mustComplete OR NOT ok THEN
        (* if NOT mustComplete then we'll be making another try, so
          leave the file open (i.e. from SmoConvert).
        *)
        IF CloseFileDef( fdef) THEN END;
      END;
      RETURN ok;
    END;
  END;
  RETURN FALSE;
END ReadFileData;


PROCEDURE SaveFileData
          ( VAR inName       : ARRAY OF CHAR;    (* in *)
            VAR outName      : ARRAY OF CHAR;    (* in *)
                numrecs      : CARDINAL          (* in - only for DBFs *)
          )                  : BOOLEAN;
  (* Save all unsaved raw data arrays for input file, to the output file. *)

  VAR
    data    : SmooArrays.DataArray;
    intervalIn : REAL;
    inFdef, outFdef : FileDef;
    status, statusAfter : SmooArrays.SaveStatusEnum;
    firstIndex : CARDINAL;

  PROCEDURE CloseOutput;
  BEGIN
    IF CloseFileDef( outFdef) THEN END;
  END CloseOutput;

  PROCEDURE Err() : BOOLEAN;
  BEGIN
    CloseOutput;
    RETURN FALSE;
  END Err;

BEGIN
  IF RequiredFileDef( inName, inFdef) THEN
    (* This file does not need to be open now, just have data. *)
    intervalIn := inFdef^.FDR.userInfo.fileInterval;
    IF intervalIn <= 0.0 THEN
      PassError.MessageBox2( inFdef^.FDR.userInfo.name,
                             " has not been opened yet");
    ELSE
      IF PosUtils.IsBlank( outName) THEN
        (* operating on same file; only save changed fields, and lets
          them still be saved to another file (like any new field).
        *)
        status      := SmooArrays.SSChangedField;
        statusAfter := SmooArrays.SSUnsavedField;
        outFdef   := inFdef;
      ELSE
        (* operating on two files; save all fields not yet saved; but
          note that afterwards, these won't be saved to their own file.
        *)
        status      := SmooArrays.SSUnsavedField;
        statusAfter := SmooArrays.SSField;
        IF NOT ( RequiredFileDef( outName, outFdef) AND
                 InheritInterval( intervalIn, inFdef^.FDR.userInfo.startTime,
                                  outFdef, "input and output file definitions")
               )
        THEN
          RETURN FALSE;
        END;
      END; (* if PosUtils.IsBlank *)
      IF (numrecs # 0) AND (outFdef^.FDR.userInfo.type = SMDformat) THEN
        PassError.MessageBox1(
          "You may not specify a record count when saving to an .SMD file");
        RETURN FALSE;
      END;
      IF OpenFile( outFdef, TRUE, TRUE) THEN
        WITH outFdef^ DO
          CASE FDR.userInfo.type  OF
              DBFformat :
                IF NOT SmooDb0.DbaseWrite( FDR.db3Ptr, numrecs,
                                           inFdef, status, statusAfter)
                THEN
                  RETURN Err();
                END;

            | SMDformat :
                firstIndex := 1;
                WHILE SmooArrays.GetArrayByStatus( inFdef, status,
                                                   firstIndex, data)
                DO
                  IF NOT SmooNdxFiles.NdxFileWrite( FDR.ndxPtr, data) THEN
                    RETURN Err();
                  END;
                  SmooArrays.SetSaveStatus( data, statusAfter);
                END;
            ELSE
              HALT;
          END; (* case *)

        END; (* with *)
        IF NOT inFdef^.FDR.opened THEN
          (* if input file is still open (i.e. SmoConvert), then leave
            this open for another pass.
          *)
          CloseOutput;
        END;
        RETURN TRUE;
      END; (* if OpenFile *)
    END; (* if intervalIn *)
  END; (* if RequiredFileDef *)
  RETURN FALSE;
END SaveFileData;


PROCEDURE FileDefsEqual( fdef1, fdef2 : FileDef) : BOOLEAN;
  (* tests if fdef1 = fdef2. *)
BEGIN
  RETURN fdef1=fdef2;
END FileDefsEqual;


BEGIN (* module *)
  NoFileDef := NIL;
END  SmooFileDefs. (* implementation module *)
(* CRC = 06898; 97 08 31 21 10 34 *)
