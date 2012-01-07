IMPLEMENTATION MODULE PDDPageContents;
(*
Copyright (c) Delta Software, 1993. All rights reserved.
System:     PASS PLUS
Last Edit:  July 22, 1994 6:25 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Defines and accesses the scoring info for each page of scored sleep record.

Revision History:
  July 26, 1993 - new. Quick and dirty implementation of page contents; in
    particular, does not allow for fuzzy stage implementation.
  August 4, 1993 - new MakeEmpty.
  August 28, 1993 - init PC.changedFromFile, changedFromRecord (was "changed").
  October 15, 1993 - new proc Differ.
  October 15, 1993 - eliminate PC.changedFromRecord, add PC.badData.
  October 19, 1993 - add PC.tentativeStage, use const NoStage.
  October 28, 1993 - replace proc Differ with Equal, which tests scoring
    and comment separately.
  November 2, 1993 - user new internal MakeBlank to completely blank-fill
    empty strings, not just a single blank.
  November 8, 1993 - add PC.cycle: in procs MakeEmpty and Equal.
  July 22, 1994 - add field tentativeArtif to PageContents.PC.
*)
IMPORT SYSTEM;
IMPORT PosUtils, LowLevel;
IMPORT PDDScore;
TYPE
  PCP = POINTER TO PageContents;

PROCEDURE MakeBlank( VAR str : ARRAY OF CHAR);
  (* fills str with all blanks except for zero terminator in last position. *)
  (**** Assumes that string fields in page have room for zero terminator. *)
BEGIN (* procedure MakeBlank *)
  LowLevel.Fill( SYSTEM.ADR( str), HIGH(str), " ");
  str[ HIGH(str)] := 0C;
END MakeBlank; (* procedure *)


PROCEDURE MakeEmpty( VAR pc : PageContents);
  (* Given a page contents structure, make it empty. *)
BEGIN (* procedure MakeEmpty *)
  WITH pc DO
    PC.stage := NoStage;
    PC.eye   := 0;
    PC.cycle := 0;
    MakeBlank( PC.artifact);
    MakeBlank( PC.event);
    MakeBlank( PC.comment);
    PC.changedFromFile  := FALSE;
    PC.badData := FALSE;
    PC.tentativeStage := FALSE;
    PC.tentativeArtif := FALSE;
  END; (* with pc *)
END MakeEmpty; (* procedure *)


PROCEDURE Get
          (     page         : PDDScore.ScoredPage;        (* in *)
            VAR pc           : PageContents                (* out *)
          );
  (* given a page, get its contents. *)
  VAR
    pcp : PCP;
BEGIN (* procedure Get *)
  pcp := PCP(page);
  pc  := pcp^;
END Get; (* procedure *)


PROCEDURE Put
          ( VAR pc           : PageContents;               (* in *)
            VAR page         : PDDScore.ScoredPage         (* out *)
          );
  (* Given page contents, put it into an existing page. *)
  VAR
    pcp : PCP;
BEGIN (* procedure Put *)
  pcp := PCP(page);
  pcp^  := pc;
END Put; (* procedure *)


PROCEDURE Equal( VAR pc1, pc2 : PageContents; VAR scoring, comments : BOOLEAN);
  (* Are the contents of the two pages the same? Responds separately for 
    scoring info and comments info. 
  *)
BEGIN
  scoring := 
    (pc1.PC.stage = pc2.PC.stage) AND
    (pc1.PC.eye   = pc2.PC.eye)   AND
    (pc1.PC.cycle = pc2.PC.cycle) AND
    PosUtils.Equal( pc1.PC.artifact, pc2.PC.artifact) AND
    PosUtils.Equal( pc1.PC.event, pc2.PC.event);
  comments := PosUtils.Equal( pc1.PC.comment, pc2.PC.comment)
END Equal; (* procedure *)


END PDDPageContents. (* implementation module *)
(* CRC = 54381; 94 07 22 18 25 54 *)


