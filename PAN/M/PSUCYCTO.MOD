IMPLEMENTATION MODULE PSUCycTot;
(*
Copyright (c) Delta Software, 1994-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  March 6, 1995 11:52 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Part of PSU (Parameter Summary specification) for cycle totalling.

Revision History:
  May 2-9, 1994 - new
  March 6, 1995 - add processing of new frame field, chanNum, to set
    value of new CTS.chanSpecd and possibly of CTS.chanNum.
    And read new frame field Artifacts to set new CTS.artifactList.
*)
IMPORT StrEdit, StrConv, PosUtils;
IMPORT PassError, DBMisc;
IMPORT PCTParms;
FROM PCTParms IMPORT CTS;


PROCEDURE ReadParmsFromRec( pdbf : DBMisc.PDBF) : BOOLEAN;
  (* Set contents of PCTSpec.CTS from current dbase record, and validate.
  *)
  
  VAR
    error : BOOLEAN;
    tempStr : ARRAY [0..10] OF CHAR;


  PROCEDURE CGetString( name : ARRAY OF CHAR; 
                       VAR result : ARRAY OF CHAR
                      );
  BEGIN
    IF NOT DBMisc.GetFieldByName( pdbf, name, result) THEN
      PassError.MessageBox2( 
      "Parameter database file has been corrupted. Missing field ",
      name);
      error := TRUE;
      RETURN;
    END; (* if NOT *)

    StrEdit.CrunchBlanks( result);
    StrEdit.CAPstr( result);
  END CGetString;


  PROCEDURE CGetNumber( name : ARRAY OF CHAR ) : CARDINAL;
    VAR
      result : CARDINAL;
      newValue : ARRAY [0..80] OF CHAR;
  BEGIN
    CGetString( name, newValue);
    IF NOT StrConv.StrToCardinal( newValue, 0, result) THEN
        PassError.MessageBox3( newValue,
        " is not a valid number. It occurs in field ", name);
        error := TRUE;
      RETURN 0;
    END; (* if NOT *)
    RETURN result;
  END CGetNumber;


BEGIN (* procedure ReadParmsFromRec *)
  CTS.validParms := FALSE;
  error := FALSE;
  CTS.subjectSeqNum := CGetNumber( "SubjSeq");
  CTS.pagesToTot    := CGetNumber( "PagesToTot");

  CGetString( "Comment",    CTS.comment);
  CGetString( "Signal",     CTS.signalLabel);
  CGetString( "ScoreCode",  CTS.scoreCode);
  CGetString( "ChanNum",    tempStr);
  CTS.chanNumSpecd := NOT PosUtils.IsBlank( tempStr);
  IF CTS.chanNumSpecd THEN
    CTS.chanNum := CGetNumber( "ChanNum");
  END;
  CGetString( "Artifacts",  CTS.artifactList);
  CGetString( "OutputFile", CTS.outputFileName);
  CGetString( "UserInfo",   CTS.userField);
  CGetString( "StartEvent", CTS.startAtEvent);

  CTS.validParms := NOT error;
  RETURN CTS.validParms AND PCTParms.Validate();
END ReadParmsFromRec;


END PSUCycTot.
(* CRC = 35384; 95 03 06 11 52 26 *)
