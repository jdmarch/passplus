IMPLEMENTATION MODULE SmooQualify;
(*
Copyright (c) Delta Software, 1994-1996. All rights reserved.
System:     PASS PLUS
Last Edit:  May 7, 1996 5:37 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Defines constant used to construct qualified variables,
  and procs to parse them.

Revision History:
  March 24, 1994 - new
  May 3, 1996 - add procs ParseQualifiedVar, FindQualifiedVar, and
    GetQualifiedData (all from SmooCommand.MOD, with revisions),
    and type ExactVariable (from SmooGraphs).
  May 5-7, 1996 - add "verbose" param to all procs.
*)
IMPORT M2Strings, PosUtils;
IMPORT PassError, StrEdit2;
IMPORT SmooFileDefs, SmooVariables, SmooArrays, SmooIdent;

PROCEDURE Err2( verbose : BOOLEAN; s1, s2 : ARRAY OF CHAR);
BEGIN
  IF verbose THEN
    PassError.MessageBox2( s1, s2);
  END;
END Err2;


PROCEDURE ParseQualifiedVar
          ( VAR token        : ARRAY OF CHAR;          (* in - unchanged *)
                verbose      : BOOLEAN;                (* in - msg on err? *)
            VAR fileID       : SmooFileDefs.FileDef;   (* out *)
            VAR varname      : ARRAY OF CHAR           (* out *)
          )                  : BOOLEAN;
  (* Process variable id of the form of "variable.file".
    Only returns false (with error msg if "verbose") if bad syntax:
    (missing variable, or invalid file).
    Doesn't validate the variable name. If no file ID is present,
    sets fileID to NoFileDef (which will be interpreted to mean
    "current file" in some cases.)
  *)
  VAR
    token2 : ARRAY [0..SmooIdent.MaxIdentLength*3] OF CHAR;
BEGIN
  M2Strings.Assign( token, token2);
  IF NOT StrEdit2.ExtractToDelimiter( token2, FileDelim, varname)
     OR PosUtils.IsBlank(varname)
  THEN
    Err2( verbose, "Missing variable ID in ", token);
    RETURN FALSE;
  END;
  IF PosUtils.IsBlank(token2) THEN
    fileID := SmooFileDefs.NoFileDef;    (* default fileID *)
  ELSIF NOT SmooFileDefs.FindFileDef( token2, fileID) THEN
    Err2( verbose, token2, " is not a file ID");
    RETURN FALSE;
  END;
  RETURN TRUE;
END ParseQualifiedVar;


PROCEDURE FindQualifiedVar
          ( VAR token        : ARRAY OF CHAR;    (* in - unchanged *)
                verbose      : BOOLEAN;          (* in - msg on err? *)
            VAR exact        : ExactVariable;    (* out *)
                required     : BOOLEAN    (* ermsg if non-variable found? *)
          )                  : BOOLEAN;   (* found an existing var? *)
  (* Returns true if finds existing variable. Otherwise, false,
    but only w/error msg if bad syntax or "required", or xxx.fileID
    where xxx is not a variable.
  *)
  VAR
    varname : ARRAY [0..SmooIdent.MaxIdentLength*2] OF CHAR;
BEGIN
  IF ParseQualifiedVar( token, verbose, exact.fileID, varname)  THEN
    IF SmooVariables.FindVariable( varname, exact.variID) THEN
      RETURN TRUE;
    END;
    IF required OR (exact.fileID # SmooFileDefs.NoFileDef) THEN
      Err2( verbose, varname, " is not a variable ID");
    END;
  END;
  RETURN FALSE;
END FindQualifiedVar;


PROCEDURE GetQualifiedData
          ( VAR token        : ARRAY OF CHAR;         (* in - unchanged *)
                verbose      : BOOLEAN;               (* in - msg on err? *)
                defaultFile  : SmooFileDefs.FileDef;  (* in *)
            VAR dataID       : SmooArrays.DataArray;  (* out *)
            VAR dataInfo     : SmooArrays.ArrayInfo   (* out *)
          )                  : BOOLEAN;
  (* Returns false, with error msg, if not a valid variable or
    can't retrieve data.
  *)
  VAR
    exact     : ExactVariable;
BEGIN
  IF FindQualifiedVar( token, verbose, exact, TRUE) THEN
    IF exact.fileID = SmooFileDefs.NoFileDef THEN
      exact.fileID := defaultFile;
    END;
    IF SmooArrays.GetOrCreateArray( exact.fileID, exact.variID,
                                    SmooArrays.AnyData, dataID)
    THEN
      SmooArrays.GetArrayInfo( dataID, dataInfo);
      RETURN TRUE;
    END;
    Err2( verbose, "Can't compute ", token);
  END;
  RETURN FALSE;
END GetQualifiedData;


END SmooQualify.
(* CRC = 56839; 96 05 07 17 37 22 *)

