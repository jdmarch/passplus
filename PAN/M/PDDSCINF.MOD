IMPLEMENTATION MODULE PDDScInfo;
(*
Copyright (c) Delta Software, 1993-2004. All rights reserved.
System:     PASS PLUS
Last Edit:  March 2, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Display SCORING INFO on the screen during visual scoring.

Revision History:
  August 6-9, 1993 - new: rough draft of display.
  August 25, 1993 - Omit headings if contents are blank. Keep same fields in
    same screen columns (fixed positions).
  October 15, 1993 - don't check PC.changedFromRecord (variable eliminated);
    do check new var PC.badData.
  October 21, 1993 - Use new var PC.tentativeStage.
  October 23, 1993 - add ClearDisplay;
  November 8-13, 1993 - add scoring ID params to proc Display.
    Move comment to its own line, so add proc NumberOfDisplayRows.
    Also move "CORRUPTED PAGE" msg to comment line, and change spacing.
    Text calls to DigScope are now to DTMonText.
    Show registration on comment line when no scoring is being shown.
    (I tried also putting it up when blank commment during scoring, but
    this seemed too distracting).
  December 5, 1993 - Trim registration info so won't end in mid-word.
  December 14, 1993 - omit any of registration name following parentheses.
    Fix bug: garbage appeared after reg name because proc BreakPoint uses
    HIGH rather than Length of its source string.
  April 2, 1994 - ScoreCode is now imported from PassTypes not PDDMulti.
  July 22, 1994 - change ShowRegistration not to destroy register1!
  July 22, 1994 - implement tentative artifact, just like tentative Stage.
  July 25, 1994 - color scoring line red for REM, blue for NREM.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  January 3, 1995 - extract most of ShowRegistration to new PassRegister.MOD.
  January 4, 1995 - oops, new module is called PassReg2, not PassRegister.
  3/10/97 - add proc SetScoringLineNum.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
	March 1-2, 2004 - double-sized stage code unless disabled with /SMALLSTAGE

*)
IMPORT SYSTEM;
IMPORT LowLevel, StrEdit, StrConv, PosUtils, M2Strings;
IMPORT StrEdit2, Colors, VGAGraphics, OsInterface;
IMPORT PassTypes, DTMonText, DTChannels, DigScop0;
IMPORT PDDScore, PDDPageContents, PDDParms, PassColor, PassReg2;

CONST
  NumLinesUsed = 2;
	DoubleSize = 1C; (***** Should be exported from VGAGraphics. *)
VAR
  ScoringLine, CommentLine : INTEGER;
	largeStageChar : BOOLEAN;
	stageLabelStr : ARRAY [0..8] OF CHAR;(* "Stage " or "Stage  @"  (DoubleSize) *)

PROCEDURE CheckLargeStage() : BOOLEAN;
BEGIN
	largeStageChar := NOT OsInterface.CheckCommandLine("/SMALLSTAGE");
	RETURN largeStageChar;
END CheckLargeStage;

PROCEDURE SetScoringLineNum( lineNum : INTEGER );
  (*  2 for second line, -3 for third line from bottom *)
BEGIN
  ScoringLine := lineNum;
	stageLabelStr := "Stage ";
	IF CheckLargeStage() THEN
		M2Strings.Concat("Stage  ", DoubleSize, stageLabelStr);
		IF lineNum > 0 THEN
			INC(ScoringLine);  (* leave space above top scoring line for large stage char. *)
			(**** Note: half a line would suffice, and would look neater. *)
		END;
	END;
  CommentLine := ScoringLine + 1;
END SetScoringLineNum;


PROCEDURE NumberOfDisplayRows() : CARDINAL;
  (* tells how many text rows this module uses for display. *)
BEGIN
	IF CheckLargeStage() THEN
  	RETURN NumLinesUsed + 1;
	ELSE
  	RETURN NumLinesUsed;
	END;
END NumberOfDisplayRows;


PROCEDURE Display
          ( page : PDDScore.ScoredPage;                (* in *)
            subjectLabel : DTChannels.SubjectLabelType;(* in *)
            scoreCode    : PassTypes.ScoreCode;        (* in *)
            scoreFileName: ARRAY OF CHAR               (* in *)
          );
  CONST
    NormalSeparator = "   ";
    LongSeparator   = "    ";

  VAR
    pc : PDDPageContents.PageContents;
    labelLine : ARRAY [0..100] OF CHAR;

  PROCEDURE Append( str : ARRAY OF CHAR);
    (* Append characters to the developing label line. *)
  BEGIN
    StrEdit.Append( labelLine, str);
  END Append;

  PROCEDURE BS( nameStr, contents : ARRAY OF CHAR);
    (* build string. *)
  BEGIN
    Append( LongSeparator);
    IF PosUtils.IsBlank( contents) THEN
      (* Blank out field name string too *)
      LowLevel.Fill( SYSTEM.ADR( nameStr), M2Strings.Length( nameStr), " ");
    END;
    Append( nameStr);
    Append( contents);
  END BS;

  PROCEDURE BSCard( nameStr : ARRAY OF CHAR; num : CARDINAL);
    (* 3-digit number: cycle or eye movment. Assumes normal range is < 100,
      so nameStr should not end in a blank.
      Converts number to either ___ or _9_ or _99 or 999
    *)
    CONST
      NumWidth = 3;
    VAR
      numstr : ARRAY [0..NumWidth] OF CHAR;      (* has 3 elements. *)
  BEGIN
    IF num < 10 THEN
      numstr := " 0 ";
      INC(numstr[1], num);
      IF num = 0 THEN
        numstr[1] := " ";
      END;
    ELSE
      StrConv.CardinalToStr( num, NumWidth, numstr);
    END;
    BS(nameStr, numstr);
  END BSCard;

  PROCEDURE DisplayScoreLine;
    VAR
      saveForeground : Colors.AColor;
  BEGIN
    saveForeground := VGAGraphics.GetForeground();
    WITH pc DO
      IF NOT PC.tentativeStage THEN
        IF PC.stage IN PDDParms.CYP.stagesInREM THEN
          VGAGraphics.SetForeground( PassColor.REMScore);
        ELSIF PC.stage IN PDDParms.CYP.stagesInNREM THEN
          VGAGraphics.SetForeground( PassColor.NREMScore);
        END;
      END;
    END;
		IF largeStageChar THEN
    	DTMonText.DrawExtraLine( ScoringLine-1, ""); (* ensure no residual from previous large stage char. *)
		END;
    DTMonText.DrawExtraLine( ScoringLine, labelLine);
    VGAGraphics.SetForeground( saveForeground);
  END DisplayScoreLine;



BEGIN (* procedure Display *)
  PDDPageContents.Get( page, pc);
  WITH pc DO
    StrEdit2.Concat4( subjectLabel, NormalSeparator, scoreCode,
                      NormalSeparator, labelLine);
    IF PC.changedFromFile THEN
      Append( "*");
    ELSE
      Append( " ");
    END;
    BSCard( "Cycle", PC.cycle);
    BS(stageLabelStr, PC.stage);
    IF PC.tentativeStage THEN
      Append("??")
    ELSE
      Append("  ");
    END;
    BS("Artifact ", PC.artifact);
    IF PC.tentativeArtif THEN
      Append("??")
    ELSE
      Append("  ");
    END;
    BSCard( "EM", PC.eye);
    BS("Event ", PC.event);

    DisplayScoreLine;

    (* Comment line is (in priority order):
        1) corrupt + comment, 2) corrupt only, 3) comment only, 4) registration.
    *)
    IF PC.badData THEN
      labelLine := " CORRUPTED PAGE ";
    ELSE
      labelLine := "";
    END;
    IF NOT PosUtils.IsBlank( PC.comment) THEN
      Append( "Comment: ");
      Append( PC.comment);
    (** The following also shows registration whenever no comment or corrupt,
        but it seems too distracting, so commented out:
    ELSE
      IF NOT PC.badData THEN
        ShowRegistration;
        RETURN;
      END;
    **)
    END;
    DTMonText.DrawExtraLine( CommentLine, labelLine);
  END; (* with pc *)
END Display;


PROCEDURE ShowRegistration;
  CONST
    Indent = 1;  (**** Assumes DrawExtraLine leaves one column blank. *)
  VAR
    str : ARRAY [0..200] OF CHAR;
BEGIN
  PassReg2.GetRegString( str, DigScop0.ScreenWidthChars-Indent);
  DTMonText.DrawExtraLine( CommentLine, str);
END ShowRegistration;


PROCEDURE ClearDisplay( subjectLabel : DTChannels.SubjectLabelType);
BEGIN
  DTMonText.DrawExtraLine( ScoringLine, subjectLabel);
  ShowRegistration;
END ClearDisplay;


END PDDScInfo. (* implementation module *)
(* CRC = 26689;104 03 02 07 21 10 *)