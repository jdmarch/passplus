IMPLEMENTATION MODULE PDBMain;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass
Last Edit:  August 4, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Permits a non-overlaid version of PassDicBuild;

Revision History:
  April 8, 1991 - new
  April 14, 1991 - mbc.  Fix re-analysis sub dict codes
  April 15, 1991 - mbc.  Document sub dictionary codes.
  June 7, 1991 - new dict code M extracted from code D.
  May 8, 1992 - don't PMD when dictionary not found or in error.
  May 9, 1992 - delete .NDX files before rebuilding dictionary.
  November 29, 1992 - add OvlTermProc, SavePMD.
  December 8, 1992 - use module DicBuild (new name for DbaseDi1.)
    Check that index files exist before deleting (avoid "File Not Found" msg.)
  December 16, 1992 - optional DiagLog file (now will log OvlTermProc usage.)
  December 24, 1992 - use new module PDBSub to define subfile codes.
  February 16, 1995 - DiagLog now init'd in PassBegEnd, not here.
  July 31, 2008 - use PassBegEnd.DeleteNdxFiles instead of local version.
*)
IMPORT Exec;
IMPORT EnvironUtils, StrEdit, Drectory, StringIO;
IMPORT DbaseDictionary, DictMail, Environ2, OvlTermProc, SavePMD, DicBuild,
  OsInterface;
IMPORT PassBegEnd; PassError, PassOptions, PassTypes, PDBSub;

CONST
  PassDictFileName = "PASSDICT";
  (* Environment variable name used to find .DBF, .NDX files *)
  DBFEnviron = "PASSDBFS";
VAR
  staticMem : ARRAY [1..40000] OF CHAR;  (* for use by OvlTermProc *)


PROCEDURE Build( whichSub : PDBSub.SubDict) : BOOLEAN;
  VAR
    subCodes : PDBSub.CodeString;
    dict : DbaseDictionary.DataDictionary;
BEGIN (* procedure Build *)
  PDBSub.GetCodes( whichSub, subCodes);
  IF NOT DicBuild.BuildDictionary( dict, PassDictFileName,
                                   DbaseDictionary.createMissingFiles,
                                   PassOptions.Danger+1, DBFEnviron, subCodes)
  THEN
    PassError.MessageBox1(
        "Data dictionary, PASSDICT.DBF, can't be opened or processed");
    RETURN FALSE;
  END; (* if NOT *)
  DictMail.SaveDict( dict,  PassDictFileName, DBFEnviron, subCodes);
  DbaseDictionary.CloseDictionary( dict);
  RETURN TRUE;
END Build; (* procedure *)


PROCEDURE DictionaryBuild( overlaid : BOOLEAN);
  (* Read the data dictionary and build the dictionary structures in *)
  (* the mailbox. *)
  VAR
    dumbool : BOOLEAN;
    which   : PDBSub.SubDict;
    codes   : PDBSub.CodeString;
BEGIN (* procedure DictionaryBuild *)
  OvlTermProc.Init( staticMem, 5, 40, 10); (* # termproc, allocs, handles *)
  SavePMD.Install;           (* call after all term procs are installed. *)
  PassBegEnd.DeleteNdxFiles;

  FOR which := MIN(PDBSub.SubDict) TO MAX(PDBSub.SubDict) DO
    IF NOT Build( which) THEN
      RETURN;
    END; (* if NOT *)
  END; (* for which *)
END DictionaryBuild; (* procedure *)

END PDBMain. (* implementation module *)
(* CRC = 33784;108 08 04 10 50 14 *)
