IMPLEMENTATION MODULE Params;
(*
System:     Repertoire extension
Last Edit:  March 17, 1988 7:34 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Read various parameters from the command line.
  Each procedure takes pnum, the parameter number starting at
  1 (after the invocation name) and returns success or failure.

Revision History:
  March 17, 1988 - first draft.
*)

FROM EnvironUtils IMPORT ParsedParam;
FROM NumberConversion IMPORT
  StringToCard, StringToInt, StringToLongInt;
FROM FileIO IMPORT
  OpenFile, CreateFile;
FROM StringIO IMPORT NoError;

PROCEDURE GetCard( pnum : CARDINAL; VAR result : CARDINAL) : BOOLEAN;
  VAR
    str : ARRAY [0..8] OF CHAR;
    ok  : BOOLEAN;
BEGIN (* procedure CardParam *)
  IF ParsedParam(pnum, str) THEN
    StringToCard( str, result, ok);
    RETURN ok;
  ELSE
    RETURN FALSE
  END; (* if ParsedParam *)
END GetCard; (* procedure *)


PROCEDURE GetInt( pnum : CARDINAL; VAR result : INTEGER) : BOOLEAN;
  VAR
    str : ARRAY [0..8] OF CHAR;
    ok  : BOOLEAN;
BEGIN (* procedure GetInt *)
  IF ParsedParam(pnum, str) THEN
    StringToInt( str, result, ok);
    RETURN ok;
  ELSE
    RETURN FALSE
  END; (* if ParsedParam *)
END GetInt; (* procedure *)



PROCEDURE GetLongInt( pnum : CARDINAL; VAR result : LONGINT) : BOOLEAN;
  VAR
    str : ARRAY [0..12] OF CHAR;
    ok  : BOOLEAN;
BEGIN (* procedure GetLongInt *)
  IF ParsedParam(pnum, str) THEN
    StringToLongInt( str, result, ok);
    RETURN ok;
  ELSE
    RETURN FALSE
  END; (* if ParsedParam *)
END GetLongInt; (* procedure *)


PROCEDURE GetString( pnum : CARDINAL; VAR result : ARRAY OF CHAR) : BOOLEAN;
BEGIN (* procedure GetString *)
  RETURN ParsedParam(pnum, result);
END GetString; (* procedure *)


PROCEDURE GetOldFile( pnum : CARDINAL; VAR handle : CARDINAL) : BOOLEAN;
  VAR
    str : ARRAY [0..80] OF CHAR;
BEGIN (* procedure GetOldFile *)
  RETURN ParsedParam(pnum, str) AND (OpenFile( handle, str) = NoError);
END GetOldFile; (* procedure *)


PROCEDURE GetNewFile( pnum : CARDINAL; VAR handle : CARDINAL) : BOOLEAN;
  VAR
    str : ARRAY [0..80] OF CHAR;
BEGIN (* procedure GetNewFile *)
  RETURN ParsedParam(pnum, str) AND (CreateFile( handle, str) = NoError);
END GetNewFile; (* procedure *)


END Params. (* implementation module *)


