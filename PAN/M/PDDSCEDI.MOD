IMPLEMENTATION MODULE PDDScEdit;
(*
Copyright (c) Delta Software, 1993-2001. All rights reserved.
System:     PASS PLUS
Last Edit:  March 26, 2001 4:36PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Provides functions to use to edit a scored page.

Revision History:
  August 19, 1993 - new.
  August 25, 1993 - force Artifact and Event info to be upper case.
  August 27, 1993 - add "?" = " " stage
  August 28, 1993 - PC.changed  is now PC.changedFromRecord.
    Stage change was not marked as change.
  October 12, 1993 - new ScoreFieldType instead of separate procs.
    Also, procs now return whether command was cancelled.
  October 15, 1993 - return new EditResultType instead of boolean; no more
    PC.changedFromRecord.
  October 19-20, 1993 - test and clear PC.tentativeStage in proc EditStage.
    Use "U" instead of "?" for unknown stage key.
  October 23, 1993 - set changedFromFile when edit, though it may be
    inaccurate.
  October 31, 1993 - extract ScoreFieldType to new module PDDTypes.
  November 9-12, 1993 - comment entry prompt must be short, because
    comment is now long.
    Text calls to DigScope are now to DTMonText.
  December 5-10, 1993 - new var previousArtifact permits last artifact entered
    or edited to be the default value when an artifact is entered into
    a blank field. Modifying proc EdStage for sticky stage menu, using newly
    exported PDDMenus.DoMenu and new enum value (EditResultType) Confirm
    (so that spacebar will work in stage menu as well as edit menu).
    Add procs REMNeedsEMCount and DoesREMNeedEMCount.
  July 22, 1994 - add "Disconnect" stage menu option.
  July 22, 1994 - implement tentative artifact, just like tentative Stage.
  September 8, 1994 - add procs EMCountNeedsREM and DoesEMCountNeedREM,
    and when it is set, zeroize EM count accordingly when not stage REM,
    using new internal proc ClearEMAfterNotREM, and also internal to
    proc EdEMCount.
  January 11, 1995 - use new PDDParms.CYP.stagePrompt, CYP.legalStageChars,
    CYP.unknownStageChar, instead of having hard-coded stage prompts.
    Also use CYP.stagesInREM instead of literal "R" to determine when
    to prompt user for EM count.
  May 26, 1996 - support shortcut to artifact menu while in stage menu.
    Requires shortening max stage prompt by 2 chars.
  November 9, 1998 - permit EM counts up to 14 in shortcut entry (EMChars),
    and up to 30 in direct entry (EyeMax).
  July 16, 1999 - EM counts up to 99 in direct entry (EyeMax).
    EM shortcut entry menu should stay from page to page, so it's quicker to
    enter REM w/EM.
  August 5-6, 1999 - fix bug; recent changes disabled REM entry when autoEM
    is turned off! Also auto EM is not correct; change so it is done in the
    next call to EdStage, not the same call that "R" is pushed.
    Solution: simplify EdStage.
  March 26, 2001 - add hidden shortcut to event menu, while in stage menu.
    Keystroke is "=". Note kludgy because I did not put it in the prompt.
*)
IMPORT StrEdit, Key, PosUtils, M2Strings;
IMPORT PassError, KbdInp2, StrEdit2;
IMPORT DTMonText, PDDScore, PDDPageContents, PDDTypes, PDDMenus, PDDParms;

CONST
  StageMenuHelpFrame    = "PDDStageMenuHelp";
  StagePrompt1 = "Edit Stage menu: ";
                (*123456789 1234567*)
  StagePrompt1Len = 17;
  Spacebar = " ";
  ArtAndEventShortcutChars = "/=";
  StagePrompt3 = "/Art Space=OK";
                (*123456789 123*)
  StagePrompt3Len = 13;
  (* Count includes leading space before StagePrompt3: *)
  StagePrompt13Len = StagePrompt1Len + 1 + StagePrompt3Len;
  MaxPrompt = 99;            (* from DTMonText internals *)
  MaxStagePrompt2 = MaxPrompt - StagePrompt13Len;          (* = 68 *)
  (* Compile time assertion that two constants are identical: NOT PORTABLE ****)
  DumTest = 1 DIV ORD( MaxStagePrompt2 = PDDParms.MaxStagePrompt );

VAR
  previousArtifact : PDDPageContents.Artifact;
  REMNeedsEMSwitch : BOOLEAN;
  EMNeedsREMSwitch : BOOLEAN;
  stickyEMshortcut : BOOLEAN;


PROCEDURE EditField
          ( VAR page         : PDDScore.ScoredPage;
                which        : PDDTypes.ScoreFieldType
          )                  : EditResultType;
  (* In the specified page, let user enter/edit the specified field.  *)

BEGIN
  CASE which OF
      PDDTypes.Stage :     RETURN EdStage( page);
    | PDDTypes.Artifact:   RETURN EdArtifact( page);
    | PDDTypes.EMCount:    RETURN EdEMCount( page);
    | PDDTypes.Event:      RETURN EdEvent( page);
    | PDDTypes.Comment:    RETURN EdComment( page);
  END;
END EditField;


PROCEDURE EditEMAfterREM( VAR emCount : CARDINAL) : EditResultType;
  (* Does not permit full-fledged entry/edit of EM value, just a single
     keystroke after REM is selected (also permits Confirm).
     Returns Cancel as NoChange;
   *)
  TYPE
    MenuEnum = (Standard, CancelKey, HelpKey, ConfirmStage);
  CONST
    MenuCountBase = ORD(MAX(MenuEnum)) + 1;
    EMChars = " 0123456789ABCDE";
    Prompt1 =
"~Press key for EM value in REM: ~0 ~1 ~2 ~3 ~4 ~5 ~6 ~7 ~8 ~9 ";
    Prompt2 = "~A=10 ~B=11 ~C=12 ~D=13 ~E=14 ~F=15 Space=OK";
    MenuCharString = " 0123456789ABCDEF";
  VAR
    result : CARDINAL;
    prompt : ARRAY [0..120] OF CHAR;
    menuChars : ARRAY [0..20] OF CHAR;
BEGIN
  M2Strings.Concat(Prompt1, Prompt2, prompt);
  menuChars := MenuCharString;
  result := PDDMenus.DoMenu( prompt, menuChars);
  IF result <= ORD(MAX(MenuEnum)) THEN
    CASE VAL(MenuEnum, result ) OF
        Standard:   ;
      | CancelKey:  stickyEMshortcut := FALSE;
      | HelpKey:    PDDMenus.CallHelp( StageMenuHelpFrame);
      | ConfirmStage : RETURN Confirm;
    END; (* case VAL *)
    RETURN NoChange;
  ELSE
    emCount := result - MenuCountBase;
    (* don't check if count has changed because even if it hasn't, this may
       be needed as a confirmation of stage REM. *)
    RETURN Change;
  END;
END EditEMAfterREM;


PROCEDURE ClearEMAfterNotREM( VAR emCount : CARDINAL) : EditResultType;
BEGIN
  IF EMNeedsREMSwitch AND (emCount # 0) THEN
    emCount := 0;
    RETURN Change;
  ELSE
    RETURN NoChange; (* it's ok if the stage actually changed; we'll detect this
                        before leaving EdStage *)
  END;
END ClearEMAfterNotREM;



PROCEDURE EdStage( VAR page : PDDScore.ScoredPage) : EditResultType;
  (* In the specified page, let user enter the sleep/wake stage field.  *)
  (* We sometimes return "Change" when actually nothing changed. This is
     ok because PDDScore.PutPage checks before marking a page as changed. *)
  TYPE
    MenuEnum = (Standard, CancelKey, HelpKey,
                ConfirmStage, ArtifactShortcut, EventShortcut, UnknownStage);
  CONST
    MenuCharBase = ORD(HelpKey) + 1;
  VAR
    pc : PDDPageContents.PageContents;
    oldStage : CHAR;
    oldEM : CARDINAL;
    stageChars : ARRAY [0..PDDParms.MaxNumStages+3] OF CHAR;
    result : CARDINAL;
    returnVal : EditResultType;
    prompt :
      (* include room ("+1") for artifact shortcut emphasis char: *)
      ARRAY [0..PDDParms.MaxStagePromptString + 1 + StagePrompt13Len] OF CHAR;
BEGIN (* proc EdStage *)
  PDDPageContents.Get( page, pc);
  oldStage := pc.PC.stage;
  oldEM := pc.PC.eye;
  IF stickyEMshortcut AND (oldStage IN PDDParms.CYP.stagesInREM) THEN
    returnVal := EditEMAfterREM( pc.PC.eye);
    IF returnVal # Change THEN
      RETURN returnVal;
    END;
  ELSE
    stickyEMshortcut := FALSE;
    StrEdit2.Concat4( Spacebar, ArtAndEventShortcutChars,
                      PDDParms.CYP.unknownStageChar,
                      PDDParms.CYP.legalStageChars,  stageChars);
    StrEdit2.Concat4( PDDParms.EmphasisChar, StagePrompt1,
                      PDDParms.CYP.stagePrompt, Spacebar, prompt);
    StrEdit2.Concat4( prompt, PDDParms.EmphasisChar, StagePrompt3, "", prompt);
    result := PDDMenus.DoMenu( prompt, stageChars);
    IF result <= ORD(MAX(MenuEnum)) THEN
      CASE VAL(MenuEnum, result ) OF
          Standard: RETURN NoChange;
        | CancelKey:RETURN Cancel;
        | HelpKey:  PDDMenus.CallHelp( StageMenuHelpFrame);
                    RETURN NoChange;
        | UnknownStage :
            pc.PC.stage := PDDPageContents.NoStage;
            IF NOT pc.PC.tentativeStage THEN
              pc.PC.changedFromFile := TRUE;
            END;
        | ArtifactShortcut : RETURN EdArtifact( page);
        | EventShortcut : RETURN EdEvent( page);
        | ConfirmStage : RETURN Confirm;
      END; (* case VAL *)
    ELSE
      pc.PC.stage := stageChars[result - MenuCharBase];
      IF pc.PC.tentativeStage OR (oldStage # pc.PC.stage) THEN
        pc.PC.changedFromFile := TRUE;
      END;
    END;
    (*  A stage key (or unknown) was pressed. *)
    IF pc.PC.stage IN PDDParms.CYP.stagesInREM THEN
      IF REMNeedsEMSwitch  THEN
        stickyEMshortcut := TRUE; (* Will convert the next EdStage call to auto EM. *)
      END; (* if *)
    ELSIF EMNeedsREMSwitch THEN
      pc.PC.eye := 0;
    END;
  END; (* if *)

  IF oldEM # pc.PC.eye THEN
    pc.PC.changedFromFile := TRUE; (* only affects the current "change" asterisk *)
  END;
  pc.PC.tentativeStage := FALSE;
  PDDPageContents.Put( pc, page);
  RETURN Change;  (* PDDScore.PutPage compares data before actually saving. *)
END EdStage;


PROCEDURE EdArtifact( VAR page : PDDScore.ScoredPage ) : EditResultType;
  (* In the specified page, let user edit the artifact field.  *)
  VAR
    pc : PDDPageContents.PageContents;
    artifact : PDDPageContents.Artifact;
BEGIN
  PDDPageContents.Get( page, pc);
  artifact := pc.PC.artifact;
  StrEdit.CAPstr( artifact);
  IF PosUtils.IsBlank( artifact) AND NOT PosUtils.IsBlank( previousArtifact)
  THEN
    artifact := previousArtifact;
  ELSE
    previousArtifact := artifact;
  END;
  IF DTMonText.ReadString( "Please edit artifact code: ", artifact,
                           PDDPageContents.ArtifactLen)
  THEN
    StrEdit.CAPstr( artifact);
    previousArtifact := artifact;
    IF pc.PC.tentativeArtif THEN
      pc.PC.tentativeArtif := FALSE;
    ELSIF PosUtils.Equal( artifact,pc.PC.artifact) THEN
      RETURN NoChange;
    END;
    pc.PC.artifact := artifact;
    pc.PC.changedFromFile := TRUE;
    PDDPageContents.Put( pc, page);
    RETURN Change;
  END;
  RETURN Cancel;
END EdArtifact;


PROCEDURE EdEMCount( VAR page : PDDScore.ScoredPage ) : EditResultType;
  (* In the specified page, let user edit the eye movement count field.  *)
  VAR
    pc : PDDPageContents.PageContents;
    eye : CARDINAL;
  CONST
    EyeWidth = 2;
    EyeMax = 99;
BEGIN
  PDDPageContents.Get( page, pc);
  IF EMNeedsREMSwitch AND NOT (pc.PC.stage IN PDDParms.CYP.stagesInREM) THEN
    PassError.Beep;
    IF pc.PC.eye = 0 THEN
      RETURN NoChange;
    ELSE
      pc.PC.eye := 0;
      pc.PC.changedFromFile := TRUE;
      PDDPageContents.Put( pc, page);
      RETURN Change;
    END;
  END;
  eye := MAX(CARDINAL);      (* so no initial value displayed. *)
  IF DTMonText.ReadCardinal( "Please enter Eye Movement count: ",
                            eye, EyeWidth)
  THEN
    IF eye > EyeMax THEN
      PassError.Beep;
    ELSE
      IF pc.PC.eye = eye THEN
        RETURN NoChange;
      END;
      pc.PC.eye := eye;
      pc.PC.changedFromFile := TRUE;
      PDDPageContents.Put( pc, page);
      RETURN Change;
    END;
  END;
  RETURN Cancel;
END EdEMCount;


PROCEDURE EdEvent( VAR page : PDDScore.ScoredPage ) : EditResultType;
  (* In the specified page, let user edit the event field.  *)
  VAR
    pc : PDDPageContents.PageContents;
    event : PDDPageContents.UserEvent;
BEGIN
  PDDPageContents.Get( page, pc);
  event := pc.PC.event;
  StrEdit.CAPstr( event);
  IF DTMonText.ReadString( "Please edit event code: ", event,
                           PDDPageContents.EventLen)
  THEN
    StrEdit.CAPstr( event);
    IF PosUtils.Equal( event,pc.PC.event) THEN
      RETURN NoChange;
    END;
    pc.PC.event := event;
    pc.PC.changedFromFile := TRUE;
    PDDPageContents.Put( pc, page);
    RETURN Change;
  END;
  RETURN Cancel;
END EdEvent;


PROCEDURE EdComment( VAR page : PDDScore.ScoredPage ) : EditResultType;
  (* In the specified page, let user edit the comment field.  *)
  VAR
    pc : PDDPageContents.PageContents;
    comment : PDDPageContents.UserComment;
BEGIN
  PDDPageContents.Get( page, pc);
  comment := pc.PC.comment;
  IF DTMonText.ReadString( "Comment:", comment, PDDPageContents.CommentLen)
  THEN
    IF PosUtils.Equal( comment,pc.PC.comment) THEN
      RETURN NoChange;
    END;
    pc.PC.comment := comment;
    pc.PC.changedFromFile := TRUE;
    PDDPageContents.Put( pc, page);
    RETURN Change;
  END;
  RETURN Cancel;
END EdComment;


PROCEDURE REMNeedsEMCount( switch : BOOLEAN);
  (* defines whether user must enter EM value after specifying stage REM. *)
BEGIN
  REMNeedsEMSwitch := switch;
END REMNeedsEMCount;


PROCEDURE DoesREMNeedEMCount() : BOOLEAN;
  (* returns the present value of the switch set in previous proc. *)
BEGIN
  RETURN REMNeedsEMSwitch;
END DoesREMNeedEMCount;


PROCEDURE EMCountNeedsREM( switch : BOOLEAN);
  (* defines whether user may enter EM value only when in stage REM. *)
BEGIN
  EMNeedsREMSwitch := switch;
END EMCountNeedsREM;


PROCEDURE DoesEMCountNeedREM() : BOOLEAN;
  (* returns the present value of the switch set in previous proc. *)
BEGIN
  RETURN EMNeedsREMSwitch;
END DoesEMCountNeedREM;


BEGIN
  previousArtifact := " ";
  REMNeedsEMSwitch := FALSE;
  EMNeedsREMSwitch := FALSE;
  stickyEMshortcut := FALSE;
END PDDScEdit. (* implementation module *)
(* CRC = 57282;101 03 26 16 36 54 *)
