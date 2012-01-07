MODULE SCM;
(*
System:     Repertoire utility
Last Edit:  March 15, 1991 9:23 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Crude macro preprocessor for screen compiler.
  Usage: SCM inputfile outputfile

Revision History:
  March 15, 1991 - new
*)
IMPORT DebugPMD, ErrorCode;
IMPORT InitLogitech;
IMPORT StringIO, ListUtils, GenLists, EnvironUtils;
IMPORT SCMacro;

VAR
  file1, file2 : ARRAY [0..80] OF CHAR;
  list : GenLists.GenList;

BEGIN (* module SCM *) 
  IF EnvironUtils.ParsedParam( 1, file1) AND
     EnvironUtils.ParsedParam( 2, file2)
  THEN
    GenLists.NewList( list);
    StringIO.PrintMessage( ListUtils.TextFileToList( file1, list));
    IF SCMacro.ProcessMacros( list) THEN
      StringIO.PrintMessage( ListUtils.TextListToFile( list, file2));
    ELSE
      ErrorCode.SetErrorCode( 1);
    END; (* if SCMacro.ProcessMacros *)
  END; (* if EnvironUtils.ParsedParam *)
END SCM. (* module *)

(* CRC = 21934; 91 03 15 21 23 52 *)
