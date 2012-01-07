IMPLEMENTATION MODULE Environ2;
(*
Copyright (c) Delta Software, 1988-2000. All rights reserved.
System:     Repertoire extension
Last Edit:  May 25, 2000 8:08PM
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Extensions to Repertoire Environment utilities module

Revision History:
  June 2, 1988 - ValidFilename.
  June 4,18 1988 - DefaultExtension
  June 19, 1988 - in ValidFilename, look for NoMoreFiles, not FileNotFound.
  June 23, 1988 - CompareFileTimes.
  February 26, 1990 - import M2Strings instead of Strings.
  January 10, 1991 - mbc.  Add GetExtension.
  January 14, 1991 - mbc.  Bug in GetExtension.
  April 8, 1991 - add NormalizePath, LongFileTime. Qualify imports.
  December 16, 1992 - add RemoveExtension (from SmooConv).
  November 15, 1994 - add RemoveFilenameFromPath.
  November 16-17, 1994 - change ValidFilename to return more information.
    Add proc MakeDir which can create multiple levels of subdir if needed.
  December 18, 1994 - ValidFilename should reject blanks in filename.
  April 17, 1996 - extract GetExePath from Passover.mod.
  April 19, 1996 - simplify and improve RemoveFilenameFromPath.
  July 28, 1996 - in NormalizePath, include CrunchBlanks just in case.
	May 25, 2000 -  in NormalizePath, take blanks from ends, not crunch from middle,
		so LFNs will be supported.
*)
FROM SYSTEM IMPORT DOSCALL;
IMPORT Drectory, M2Strings, Numbers, StrEdit, StringIO, PosUtils,
  EnvironUtils;
IMPORT PassTypes;            (* for LongFileName *)

PROCEDURE ValidFilename
          ( VAR str          : ARRAY OF CHAR;
            VAR erms         : StringIO.ErrorMessage
          )                  : BOOLEAN;          (* if NoError. *)
  (* Check if this filename could be created.
    If not, erms says why not. Note sets erms=FileExistsErr when
    filename is in use but is not a file or is protected.
  *)
  CONST
    UntouchableFileModes = Drectory.ModeSet{
      Drectory.ReadOnlyFile, Drectory.HiddenFile, Drectory.SystemFile,
      Drectory.VolumeLabelFile, Drectory.SubdirectoryFile };
  VAR
    fileInfo : Drectory.FileInfoRec;
BEGIN
  IF PosUtils.Present(" ", str) THEN
    erms := StringIO.AccessDenied;
    RETURN FALSE;
  END;
  erms := Drectory.FindFirstFile( str, fileInfo);
  IF erms = StringIO.NoError THEN
    IF fileInfo.attribute * UntouchableFileModes = Drectory.ModeSet{} THEN
      RETURN TRUE;           (* ok, file exists but can be overwritten. *)
    END;
    erms := StringIO.FileExistsErr;    (* no, filename is in use. *)
  ELSIF erms = StringIO.NoMoreFiles THEN
    (* implication is it might have been, so name is ok *)
    erms := StringIO.NoError;
    RETURN TRUE;
  END;
  RETURN FALSE;
END ValidFilename;


PROCEDURE DefaultExtension( VAR fname : ARRAY OF CHAR; ext : ARRAY OF CHAR);
  (* if the filename does not already contain an extension, append it. *)
  VAR
    i : CARDINAL;
BEGIN (* procedure DefaultExtension *)
  LOOP
    FOR i := M2Strings.Length(fname)-1 TO 0 BY -1 DO
      (* look backwards from the end of the filename towards the front. *)
      CASE fname[i] OF
        "."  :
            (* since we haven't found a path, must be part of extension. *)
            RETURN  |
        "\"  :
            (* part of a path, so there was no extension. *)
            EXIT;   |
        ELSE ;
      END; (* case fname *)
    END; (* for i *)
    EXIT;
  END; (* loop  *)
  (* no extension, so append the default. *)
  StrEdit.Append( fname, ".");
  StrEdit.Append( fname, ext);
END DefaultExtension; (* procedure *)


PROCEDURE GetExtension
          (     fname : ARRAY OF CHAR;           (* in - name to parse *)
            VAR ext   : ARRAY OF CHAR            (* out - file extension *)
          );
  (* returns the extension of the given file name.  NULL string if none. *)
  CONST
    MaxExtLength = 3;        (* maximum length of filename extension *)
  VAR
    extStart, extLength : CARDINAL;
    i : CARDINAL;
BEGIN (* procedure GetExtension *)
  LOOP
    FOR i := M2Strings.Length(fname)-1 TO 0 BY -1 DO
      (* look backwards from the end of the filename towards the front. *)
      CASE fname[i] OF
        "."  :
            (* since we haven't found a path, must be part of extension. *)
            EXIT;  |
        "\",":"  :
            (* part of a path, so there was no extension. *)
            ext[0] := 0c;
            RETURN;   |
        ELSE
          (* save a marker to the first character in the extension. *)
          extStart := i;
      END; (* case fname *)
    END; (* for i *)
    (* no period means no extension, so return NULL *)
    ext[0] := 0c;
    RETURN;
  END; (* loop  *)
  (* check the length of the extension - can't exceed MaxExtLength *)
  extLength := Numbers.Min( M2Strings.Length(fname)-extStart, MaxExtLength );
  (* have an extension - load into ext. *)
  M2Strings.Copy( fname, extStart, extLength, ext );
END GetExtension; (* procedure *)


PROCEDURE NormalizePath( VAR path : ARRAY OF CHAR); (* in/out *)
  (* be sure that path is such that a filename can be appended to it. *)
  (* Ensure that it ends in backslash unless it ends in colon or is "".  *)
    VAR
      len : CARDINAL;
      last: CHAR;
BEGIN
  StrEdit.CutLeadingChars(" ", path);
  StrEdit.CutTrailingChars(" ", path);
  len := M2Strings.Length( path);
  IF len > 0 THEN
    last := path[len-1];
    IF (last # ":") AND (last # "\") THEN
      StrEdit.Append( path, "\");
    END; (* if last=":" *)
  END; (* if len *)
END NormalizePath; (* procedure *)


PROCEDURE LongFileTime( handle : CARDINAL) : LONGINT;
  (* Get the date and time of the file, in a format convenient *)
  (* for numeric comparisons with other file times. *)
  (* Note: will fail in year 1980 + 64 = 2044 *)
  CONST
    DOSFileDateTime = 57h;
  VAR
    error : CARDINAL;
    dateTime :
      RECORD
        CASE CARDINAL OF
          0 : long : LONGINT;    |
          1 : time, date : CARDINAL;
        END; (* case *)
      END; (* record  *)
BEGIN (* procedure LongFileTime *)
  DOSCALL( DOSFileDateTime, handle, 0, dateTime.date, dateTime.time, error);
  IF error # 0 THEN
    HALT;
  END; (* if error *)
  RETURN dateTime.long;
END LongFileTime; (* procedure *)

PROCEDURE CompareFileTimes( handle1, handle2 : CARDINAL) : INTEGER;
  (* compares the file date/time stamps, returns -1 if #1 < #2, etc. *)
  VAR
    long1, long2 : LONGINT;
BEGIN (* procedure CompareFileTimes *)
  long1 := LongFileTime( handle1);
  long2 := LongFileTime( handle2);
  IF long1 < long2 THEN
    RETURN -1;
  ELSIF long2 < long1 THEN
    RETURN 1;
  ELSE
    RETURN 0;
  END; (* if long1 *)
END CompareFileTimes; (* procedure *)


PROCEDURE RemoveExtension
          ( VAR fname : ARRAY OF CHAR           (* in/out - name to parse *)
          );
  (* Removes the extension, if any, from the file. *)
  VAR
    i : CARDINAL;
BEGIN (* procedure RemoveExtension *)
  FOR i := M2Strings.Length(fname)-1 TO 0 BY -1 DO
    (* look backwards from the end of the filename towards the front. *)
    CASE fname[i] OF
      "."  :
          (* since we haven't found a path, must be part of extension. *)
          M2Strings.Delete( fname, i, 99);
          RETURN;
      |
      "\",":"  :
          (* part of a path, so there was no extension. *)
          RETURN;
      ELSE ;
    END; (* case fname *)
  END; (* for i *)
  (* no period means no extension, so no change. *)
END RemoveExtension; (* procedure *)


PROCEDURE RemoveFilenameFromPath( VAR str : ARRAY OF CHAR);
  (* cut from end back to last backslash or colon (which remains) *)
  CONST
    DrivePathSep = "\:";
  VAR
    len, p1 : CARDINAL;
BEGIN
  len := M2Strings.Length( str);
  p1 := PosUtils.BreakPoint( str, len, DrivePathSep) + 1;
  IF p1 > len THEN
    p1 := 0;
  END;
  StrEdit.SetLength(str, p1);
END RemoveFilenameFromPath;


PROCEDURE MakeDir
          ( VAR str          : ARRAY OF CHAR;
            VAR erms         : StringIO.ErrorMessage
          )                  : BOOLEAN;          (* if NoError. *)
  (* Create one or more levels of subdirectory. If can't, erms
    says why not.
    WARNING: This implementation removes the trailing backslash.
  *)
  CONST
    Colon = ":";
    PathSep = "\";
  VAR
    len : CARDINAL;
    partLen : CARDINAL;
    partPath : PassTypes.LongFileName;
    fileInfo : Drectory.FileInfoRec;
BEGIN
  len := M2Strings.Length( str);
  IF (len # 0) AND (str[len-1] = PathSep) THEN
    str[len-1] := 0C;        (* remove terminating backslash if any *)
    DEC(len);
  END;
  IF (len >= 2) AND (str[1] = Colon) THEN
    partLen := 3;            (* C:\ or C:X *)
  ELSE
    partLen := 1;            (* \ or X *)
  END;
  (* Note: if string is empty, or just has a drive letter, we are done. *)
  WHILE partLen <= len DO
    (* include everything up to but not including the next backslash *)
    WHILE (partLen < len) AND (str[partLen] # PathSep) DO
      INC(partLen)
    END;
    M2Strings.Copy( str, 0, partLen, partPath);

    (* Does partial path already exist? We check this first, because
      if we just try to create it and fail, DOS does not tell us the
      difference between when it exists as a directory, which
      is ok, and when it exists as a file, which is not.
    *)
    erms := Drectory.FindFirstFile( partPath, fileInfo);
    IF erms = StringIO.NoError THEN
      (* This name does exist. Is it a subdir? *)
      IF NOT (Drectory.SubdirectoryFile IN fileInfo.attribute) THEN
        erms := StringIO.FileExistsErr;
        RETURN FALSE;        (* exists but is not a directory name. *)
      END;
      (* partial path exists as a subdir, so we can proceed. *)

    ELSIF erms = StringIO.NoMoreFiles THEN
      (* Partial path does not exist. Try to create it. *)
      erms := Drectory.MkDir( partPath);
      IF erms # StringIO.NoError THEN
        RETURN FALSE;
      END;
      (* partial path was created ok, so we can proceed. *)

    ELSE
      RETURN FALSE;
    END;
    INC(partLen);
  END; (* while partLen *)
  erms := StringIO.NoError;
  RETURN TRUE;
END MakeDir;

PROCEDURE GetExePath( VAR str : ARRAY OF CHAR);
  (* returns path of .EXE file, up through the final "\" of the path. *)
BEGIN
  EnvironUtils.GetExeName( str);
  StrEdit.SetLength(str,
                 PosUtils.BreakPoint( str, M2Strings.Length(str), "\") + 1);
END GetExePath;

END Environ2. (* implementation module *)
(* CRC = 23684;100 05 25 20 08 46 *)
