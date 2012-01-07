IMPLEMENTATION MODULE PCTParms;
(*
Copyright (c) Delta Software, 1994-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  September 1, 2000 7:28PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Contains specifications for cycle/hour totalling.
  Used for inter-task communication (between setup and totalling).

  Command line Parameters:
 		/SUBSEQ n    - subject sequence number
    /USERFIELD xxxxx  - user field in output database.
    /SCODE xx - score code field
    /CHANNUM n - channel number
    /ARTLIST xx,yy,zz... - artifacts to exclude. Must use commas, not spaces.
      To use in a batch file, enclose list in quotes: /ARTLIST "xx,yy,zz"
    /SIGNAL  xxxxxx - signal name


Revision History:
  April 1-5, 1994 - new. Temporary version for Lorex data.
  May 2-4, 1994 - actually using mailbox; add proc Validate, whose
    contents are extracted from proc PCTMain.ValidateSpecs.
    Rename module from PCTSpec to PCTParms.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  March 6, 1995 - validate CTS.chanNum if new CTS.chanNumSpecd.
    Validate CTS.artifactList.
	September 3, 1998 - support command line parameters /SUBSEQ  and /USERFIELD
		(especially for use in RUNTOT).
  March 12, 2000 - support param /SCODE (score code) for use in RUNTOT.
  April 13, 2000 - param /CHANNUM for use in RUNTOT
  August 29, 2000 - param /ARTLIST xx,yy,zz  and param /SIGNAL
    Also fix bug: when /CHANNUM, must set CTS.chanNumSpecd TRUE.
  August 30, 2000 - fix bug in CheckCommandLineString - was returning
    empty strings because not trimming lead blanks.
  August 31, 2000 - permit asterisks in artifact list (for Ian - but this
    may be foolish.)
    Permit semicolons as separators in artifact list (to avoid batch file
    problems with commas.)
  September 1, 2000 - remove semicolons; they're no better than commas under
    Win95/98 batch files. But replace quotes with spaces for cleaner use
    in batch files.


 **** Feature note: it would be a lot easier if the user could just specify the
 ***  name of a parameter file instead of needing to specify each one individually.
 ***  Permitting non-wildcard asterisks in artifact strings may be potentially
 ***  confusing.
*)

(* PMI: *)
IMPORT StrEdit, PosUtils, Numbers, M2Strings, EnvironUtils;
IMPORT MailBox2, PassError, OsInterface, StrEdit2;
IMPORT PassTypes, DTChannels, DTConfig;

CONST
  MailName = "PCTParms";
  BlankChar = " ";
  Comma     = ",";
  QuoteMark = '"';

PROCEDURE Save;
  (* Save the specs in the Mailbox. *)
BEGIN
  MailBox2.PutFixed( MailName, CTS);
END Save;

PROCEDURE CheckCommandLineString
          (     string     : ARRAY OF CHAR;
            VAR result     : ARRAY OF CHAR
          )                : BOOLEAN;
  (* Check if string is contained in the (upper-cased) command line. *)
  (* If it is, and if there is a string which follows it, return it. *)
  (**** We really should process quote marks here; see Smooth. *)
  VAR
    progParams : ARRAY [0..128] OF CHAR;
    findLoc    : CARDINAL;
BEGIN (* procedure CheckCommandLineString *)
  EnvironUtils.GetProgParams( progParams);
  StrEdit.CAPstr( progParams);
  findLoc := M2Strings.Pos( string, progParams);
  IF findLoc < HIGH(progParams) THEN
		M2Strings.Delete( progParams, 0, findLoc+ M2Strings.Length(string));
    StrEdit.CutLeadingChars(" ", progParams);
		IF NOT StrEdit2.ExtractToDelimiter( progParams, " ", result) THEN
		END;
    RETURN TRUE;
  END; (* if findLoc *)
  RETURN FALSE;
END CheckCommandLineString; (* procedure *)

PROCEDURE Restore() : BOOLEAN;
  (* Restore the specs from the Mailbox, if possible. *)
	VAR
		subseqnum : CARDINAL;
		userInfo : UserField;
    scoreCode : PassTypes.ScoreCode;
    chanNum : CARDINAL;
    artifactList : Artifacts;
    signalLabel : DTChannels.SignalLabelType;
BEGIN
  IF NOT MailBox2.GetFixed( MailName, CTS) THEN
    CTS.validParms := FALSE;
	ELSE
		IF OsInterface.CheckCommandLineNum("/SUBSEQ", subseqnum) THEN
			CTS.subjectSeqNum := subseqnum;
		END;
		IF CheckCommandLineString("/USERFIELD", userInfo) THEN
			CTS.userField := userInfo;
		END;
    IF CheckCommandLineString("/SCODE", scoreCode) THEN
      CTS.scoreCode := scoreCode;
    END;
    IF OsInterface.CheckCommandLineNum("/CHANNUM", chanNum) THEN
      CTS.chanNum := chanNum;
      CTS.chanNumSpecd := TRUE;
    END;
    IF CheckCommandLineString("/ARTLIST", artifactList) THEN
      CTS.artifactList := artifactList;
    END;
    IF CheckCommandLineString("/SIGNAL", signalLabel) THEN
      CTS.signalLabel := signalLabel;
    END;
  END;
  RETURN CTS.validParms;
END Restore;


PROCEDURE Validate() : BOOLEAN;
  (* Validate the specifications.
    (Done after Restore has been called to init the specs.)
    For now, we do not validate outputFileName.
  *)
  VAR
    chan      : PassTypes.ChannelRange;
    error     : BOOLEAN;

  PROCEDURE Check( ok : BOOLEAN; str : ARRAY OF CHAR);
  BEGIN
    IF NOT error AND NOT ok THEN
      error := TRUE;
      PassError.MessageBox3("Cycle/Hour Totalling specification ", str,
                            " is not valid");
    END;
  END Check;


  PROCEDURE ChannelMatches( chan : CARDINAL) : BOOLEAN;
    (* Are the subj seq num and signal label of this channel correct? *)
    VAR
      tempInfo  : DTChannels.ChannelTempInfoType;
  BEGIN
    WITH DTChannels.CHI.ChannelInfo[chan] DO     (* OCH *)
      IF OCH.inUse THEN
        DTChannels.GetChanTemp( chan, tempInfo);
        IF (tempInfo.subjectSeqNum = CTS.subjectSeqNum) THEN
          StrEdit.CAPstr( tempInfo.signalLabel);
          IF PosUtils.Equal( tempInfo.signalLabel, CTS.signalLabel) THEN
            RETURN TRUE;
          END;
        END;
      END;
    END;
    RETURN FALSE;
  END ChannelMatches;



BEGIN
  IF NOT CTS.validParms THEN
    PassError.MessageBox1(
      "No valid cycle total parameters have been specified");
    RETURN FALSE;
  END;

  error := FALSE;
  Check( Numbers.CardIsBetween( 1, CTS.subjectSeqNum,
                                 DTConfig.COI.NumSubjectsInGroup),
        "subject sequence number");

  StrEdit.CAPstr( CTS.scoreCode);
  Check( M2Strings.Length( CTS.scoreCode) = 2,
         "scoring code (must be 2 characters long)");
  Check( NOT PosUtils.IsBlank( CTS.outputFileName),
         "(blank) output file name");

  (* Normalize artifact list to one of three forms:
    empy string
    wildcard: "*"
    " X XX X XX "  (single blank before and after each element in list.)
    This list may not begin with a wildcard character.
  *)
  StrEdit.ReplaceStr( Comma, BlankChar, CTS.artifactList);
  StrEdit.ReplaceStr( QuoteMark, BlankChar, CTS.artifactList);
  StrEdit.CrunchBlanks( CTS.artifactList);
  IF NOT PosUtils.IsBlank( CTS.artifactList) THEN
    IF CTS.artifactList[0] = WildCard THEN
      Check( M2Strings.Length( CTS.artifactList) = 1,
             "wildcard character * begins artifact list");
    ELSE
      StrEdit.CAPstr( CTS.artifactList);
      M2Strings.Insert( BlankChar, CTS.artifactList, 0);
      StrEdit.Append( CTS.artifactList, BlankChar);
    END;
  END;

  IF error  THEN
    RETURN FALSE;
  END;

  StrEdit.CAPstr( CTS.signalLabel);
  IF CTS.chanNumSpecd THEN
    IF Numbers.CardIsBetween( PassTypes.MinChanNum, CTS.chanNum,
                              PassTypes.MaxChanNum)
       AND ChannelMatches( CTS.chanNum)
    THEN
      RETURN TRUE;
    END;
    Check( FALSE,
      "channel number does not match subject seq number or signal label, so");
  ELSE
    (* User *)
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      IF ChannelMatches( chan) THEN
        (* this is the channel that we want. *)
        CTS.chanNum := chan;
        RETURN TRUE;
      END;
    END;
    Check( FALSE, "signal name");
  END; (* if CTS.chanNumSpecd *)
  RETURN FALSE;
END Validate;


END PCTParms.
(* CRC = 48873;100 09 01 19 28 54 *)
