IMPLEMENTATION MODULE PSUVisual;
(*
Copyright (c) Delta Software, 1994-1998. All rights reserved.
System:     PASS PLUS
Last Edit:  September 26, 1998 10:27PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Part of PSU (Parameter Summary specification) for visual scoring.

Revision History:
  May 2-9, 1994 - new
  September 8, 1994 - validate new fields CYP.boxWidth, CYP.boxHeight,
    CYP.REMforcesEM, CYP.onlyREMhasEM. New internal procs VGetReal,
    VGetBool.
  January 11, 1995 - remove unusused (historical) default values.
    Retrieve new fields CYP.stagePrompt, legalStageChars, unknownStageChar.
    Include validation that was formerly in PDDCycle.MOD.
  September 26, 1998 - new field Explicit -> CYP.explicitStages.
*)
IMPORT M2Strings, StrConv, StrEdit;
IMPORT PassError, DBMisc, StrEdit2;
IMPORT PDDParms;

FROM PDDParms IMPORT CYP;

CONST
  NoStages = PDDParms.SetOfStages{};

PROCEDURE ReadParmsFromRec( pdbf : DBMisc.PDBF) : BOOLEAN;
  (* Set contents of PDDParms.CYP from current dbase record and validate. *)
  VAR
    error : BOOLEAN;


  PROCEDURE VGetString( name : ARRAY OF CHAR; VAR result : ARRAY OF CHAR);
  BEGIN
    IF NOT DBMisc.GetFieldByName( pdbf, name, result) THEN
      PassError.MessageBox2(
      "Parameter database file has been corrupted. Missing field ",
      name);
      error := TRUE;
      RETURN;
    END; (* if NOT *)
    StrEdit.CrunchBlanks( result);
  END VGetString;


  PROCEDURE VGetStringCAP( name : ARRAY OF CHAR; VAR result : ARRAY OF CHAR);
  BEGIN
    VGetString( name, result);
    StrEdit.CAPstr( result);
  END VGetStringCAP;


  PROCEDURE VGetStages( name : ARRAY OF CHAR;
                       VAR result : PDDParms.SetOfStages;
                       required : BOOLEAN
                       );
    (* assumes that CYP.legalStages has been initialized, which is done
      by calling GetStagePrompt
    *)
    VAR
      newValue : ARRAY [0..80] OF CHAR;
      ch : CHAR;
      i, len : CARDINAL;
  BEGIN
    VGetStringCAP( name, newValue);
    result := NoStages;
    len := M2Strings.Length( newValue);
    IF required AND (len = 0) THEN
      PassError.MessageBox3( "Field ", name,
                             " must include at least one stage letter");
      error := TRUE;
      RETURN;
    END;
    FOR i := 1 TO len DO
      ch := newValue[i-1];
      IF (ch >= MIN(PDDParms.StageChar)) AND (ch <= MAX(PDDParms.StageChar))
         AND (ch IN CYP.legalStages)
      THEN
        INCL( result, ch);
      ELSE
        PassError.MessageBox3( ch,
        " is not a valid sleep stage. It occurs in field ", name);
        error := TRUE;
        RETURN;
      END;
    END;
  END VGetStages;


  PROCEDURE VGetNumber( name : ARRAY OF CHAR ) : CARDINAL;
    VAR
      result : CARDINAL;
      newValue : ARRAY [0..80] OF CHAR;
  BEGIN
    VGetString( name, newValue);
    IF NOT StrConv.StrToCardinal( newValue, 0, result) THEN
        PassError.MessageBox3( newValue,
        " is not a valid number. It occurs in field ", name);
        error := TRUE;
      RETURN 0;
    END; (* if NOT *)
    RETURN result;
  END VGetNumber;


  PROCEDURE VGetReal( name : ARRAY OF CHAR) : REAL;
    VAR
      result : REAL;
      newValue : ARRAY [0..80] OF CHAR;
  BEGIN
    VGetString( name, newValue);
    IF NOT StrConv.StrToReal( newValue, 0, result) THEN
        PassError.MessageBox3( newValue,
        " is not a valid real number. It occurs in field ", name);
        error := TRUE;
      RETURN 0.0;
    END;
    RETURN result;
  END VGetReal;


  PROCEDURE VGetBool( name : ARRAY OF CHAR) : BOOLEAN;
    VAR
      newValue : ARRAY [0..80] OF CHAR;
  BEGIN
    VGetString( name, newValue);
    StrEdit.CrunchBlanks( newValue);
    StrEdit.CAPstr( newValue);
    IF M2Strings.Length(newValue) = 1 THEN
      CASE newValue[0] OF
          "T", "Y" : RETURN TRUE;
        | "F", "N" : RETURN FALSE;
      END; (* case newValue *)
    END;
    PassError.MessageBox3( newValue,
      " is not a valid boolean (T,F,Y,N) value. It occurs in field ", name);
    error := TRUE;
    RETURN FALSE;
  END VGetBool;


  PROCEDURE GetStagePrompt() : BOOLEAN;
    VAR
      value1, value2, token : ARRAY [0..80] OF CHAR;
      stagePrompt: PDDParms.StagePromptString;
      gotStageChar : BOOLEAN;
      iIn, iOut : CARDINAL;
      ch : CHAR;
      stageChar : CHAR;

    PROCEDURE Out( c : CHAR);
    BEGIN
      IF iOut <= HIGH( CYP.stagePrompt) THEN
        CYP.stagePrompt[iOut] := c;
        INC(iOut);
      END;
    END Out;

  BEGIN
    CYP.legalStages := NoStages;
    CYP.legalStageChars := "";

    VGetString( "Stages1", value1);
    VGetString( "Stages2", value2);

    StrEdit2.Concat4( value1, " ", value2, "", stagePrompt);
    StrEdit.CrunchBlanks( stagePrompt);
    iOut := 0;
    gotStageChar := FALSE;   (* only needed for post-loop assertion *)
    WHILE StrEdit2.ExtractToDelimiter( stagePrompt, " ", token) DO
      gotStageChar := FALSE;
      FOR iIn := 0 TO M2Strings.Length( token) - 1 DO
        ch := token[iIn];
        IF NOT gotStageChar AND
           ( ((ch >= "A") AND (ch <= "Z")) OR
             ((ch >= "0") AND (ch <= "9"))
           )
        THEN
          gotStageChar := TRUE;
          Out(PDDParms.EmphasisChar);
          stageChar := ch;
        END;
        Out( ch);
      END; (* for *)
      IF NOT gotStageChar THEN
        PassError.MessageBox2( token,
        " is not a valid stage prompt: must contain a character A-Z or 0-9");
        error := TRUE;
        RETURN FALSE;
      END;
      IF stageChar IN CYP.legalStages THEN
        PassError.MessageBox2( stageChar,
           " was used twice as a stage character in the stage prompt");
        error := TRUE;
        RETURN FALSE;
      END;
      IF M2Strings.Length( stagePrompt) # 0 THEN
        (* This is a regular stage prompt. *)
        INCL( CYP.legalStages, stageChar);
        StrEdit.Append( CYP.legalStageChars, stageChar);
        Out(" ");
      ELSE
        (* this was the final token, so this was not the stage prompt,
           but the prompt for unknown stage
        *)
        CYP.unknownStageChar := stageChar;
        gotStageChar := FALSE;         (* only needed for post-loop assertion *)
      END;
    END; (* while *)
    (* post-loop assertion: that final token was not a stage token: *)
    IF gotStageChar  THEN HALT END;
    Out( 0C);
    IF CYP.legalStages = NoStages THEN
      PassError.MessageBox1(
        "No stage prompt was specified (fields STAGES1 and STAGES2)");
      error := TRUE;
      RETURN FALSE;
    END;
    RETURN TRUE;
  END GetStagePrompt;


  PROCEDURE VerifyNonzero( n : CARDINAL; str : ARRAY OF CHAR);
  BEGIN
    IF n = 0 THEN
      PassError.MessageBox2( str, " must not be zero");
      error := TRUE;
    END;
  END VerifyNonzero;

BEGIN (* procedure ReadParmsFromRec *)
  CYP.validParms := FALSE;
  error := FALSE;

  VGetString( "Comment", CYP.comment);

  IF GetStagePrompt() THEN            (* MUST precede any call to VGetStages. *)
    VGetStages( "OnsetStart", CYP.onsetStartStages,        TRUE);
    VGetStages( "OnsetCont",  CYP.onsetContinueStages,     TRUE);
    VGetStages( "OnsetInt",   CYP.onsetInterruptStages,    FALSE);
    VGetStages( "REMStages",  CYP.stagesInREM,             TRUE);
    VGetStages( "NREMStages", CYP.stagesInNREM,            TRUE);
    VGetStages( "NREMStops",  CYP.stagesStopNREM,          TRUE);
    VGetStages( "Explicit",   CYP.explicitStages,          FALSE);

    IF CYP.stagesInREM - CYP.stagesStopNREM # NoStages THEN
      PassError.MessageBox1(
      "All Stages in REM must also be included as Stages that stop a NREM burst");
      error := TRUE;
    END;

    (* Note: because of the previous check, the following check also verifies
      that NREM and REM do not overlap:
    *)
    IF CYP.stagesInNREM * CYP.stagesStopNREM # NoStages THEN
      PassError.MessageBox2(
      "There must not be any overlap between Stages in NREM, and ",
      "Stages that stop a NREM burst");
      error := TRUE;
    END;

  END;

  CYP.secsPerPage := VGetNumber( "PageWidth");

  IF (CYP.secsPerPage = 0) OR (60 MOD CYP.secsPerPage # 0)
  THEN
    PassError.MessageBox1(
      "Page width (seconds) must evenly divide 60 seconds");
    error := TRUE;
  END;

  CYP.onsetDuration      := VGetNumber( "OnsetDur");
  CYP.onsetInterruptLimit:= VGetNumber( "OnsIntLim");

  CYP.minimumREMP   :=    VGetNumber("MinREMP2");
  CYP.minimumREMP1  :=    VGetNumber("MinREMP1");
  CYP.minimumOnsetREMP := VGetNumber("MinREMPOns");
  CYP.minimumNREMP  :=    VGetNumber("MinNREMP");

  IF CYP.minimumREMP1 > CYP.minimumREMP THEN
    PassError.MessageBox1(
    "Minimum pages in REMP1 cannot be larger than minimum pages in REMP 2 etc");
    error := TRUE;
  END;

  (* Therefore the following implies that minimumREMP # 0 too: *)
  VerifyNonzero( CYP.minimumREMP1, "Minimum pages in REMP1" );
  VerifyNonzero( CYP.minimumOnsetREMP, "Pages in REM to force onset");
  VerifyNonzero( CYP.minimumNREMP,  "Pages in minimum NREMP");
  VerifyNonzero( CYP.onsetDuration, "Pages required for onset" );

  VGetStringCAP( "OnsetCode", CYP.sleepOnsetCode);

  CYP.boxWidth     := VGetReal(   "BoxWidth");
  CYP.boxHeight    := VGetNumber( "BoxHeight");
  CYP.REMforcesEM  := VGetBool(   "REMneedsEM");
  CYP.onlyREMhasEM := VGetBool(   "EMneedsREM");

  CYP.validParms := NOT error;
  RETURN CYP.validParms AND PDDParms.Validate();
END ReadParmsFromRec;


END PSUVisual.
(* CRC = 25188; 98 09 26 22 27 32 *)

