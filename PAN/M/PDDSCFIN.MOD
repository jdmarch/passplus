IMPLEMENTATION MODULE PDDScFind;
(*
Copyright (c) Delta Software, 1993-1998. All rights reserved.
System:     PASS PLUS
Last Edit:  September 26, 1998 7:55PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Search a scored record to find user-specified values.

Revision History:
  October 30-November 1, 1993 - new.
  November 12, 1993 - text call to DigScope is now from DTMonText.
  September 26, 1998 - to support findNext/findPrevious, don't modify
    globals searchField, searchString, searchMode unless FindWhich will
    return true (so if it is cancelled, the previous search params will
    still be valid).
*)
IMPORT StrEdit, PosUtils;
IMPORT StrEdit2;
IMPORT DTMonText, PDDScore, PDDTypes, PDDPageContents;

CONST
  SearchStringLen = 40;      (* must fit on same line as prompt. *)
  MatchAny = "*";
  MatchNone= "";
  (* Input entry field lengths: *)
  ILStage = 10;
  ILComment = SearchStringLen;
  ILEvent = PDDPageContents.EventLen;
  ILArtifact = PDDPageContents.ArtifactLen;
  ILEye = 2;

TYPE
  SearchString = ARRAY [0..SearchStringLen] OF CHAR;

VAR
  lastStage     : SearchString;
  lastArtifact  : SearchString;
  lastEye       : SearchString;
  lastEvent     : SearchString;
  lastComment   : SearchString;

  (* **** The following three fields pass parameters between FindWhat and
     ***  FindWhere. They make this module non-reentrant and are bad design.
  *)
  searchField     : PDDTypes.ScoreFieldType;
  searchString    : SearchString;
  searchMode      : PDDScore.SearchMode;


PROCEDURE FindWhat( whichField   : PDDTypes.ScoreFieldType) : BOOLEAN;
  (* Asks user to enter search string for the specified field. Saves
    that search field and string for next FindWhere.
    Returns false if cancelled.
    **** Note: this dependence on static data between the two procs
    ***  is bad design. It is necessitated by PDDMenus limited
    ***  parameter-passing capabilities to message handlers.
  *)
  CONST
    StagePrompt="Find what stages? (1234RNWM, * = transition, blank = none):";
  PROCEDURE WhatSub() : BOOLEAN;
  BEGIN
    CASE whichField OF
        PDDTypes.Stage :
            RETURN GetWhatString( StagePrompt,     ILStage,    lastStage);
      | PDDTypes.Artifact:
            RETURN WhatString( "artifact code",    ILArtifact, lastArtifact);
      | PDDTypes.EMCount:
            RETURN WhatString( "eye movement count", ILEye,    lastEye);
      | PDDTypes.Event:
            RETURN WhatString( "event text",       ILEvent,    lastEvent);
      | PDDTypes.Comment:
            RETURN WhatString( "comment fragment", ILComment,  lastComment);
    END;
  END WhatSub;
BEGIN (* procedure FindWhat *)
  IF WhatSub() THEN
    searchField := whichField; (* save for FindWhere *)
    RETURN TRUE;
  END;
  RETURN FALSE;
END FindWhat; (* procedure *)


PROCEDURE GetWhatString
          (     prompt       : ARRAY OF CHAR;
                inputLength  : CARDINAL;
            VAR lastOne      : SearchString
          )                  : BOOLEAN;
  (* lastOne holds the last search string for this field, and will be
    updated unless user cancels command.
  *)
  CONST
    Blank = " ";
  VAR
    tempStr : SearchString;
BEGIN (* procedure GetWhatString *)
  (* use tempStr to protect searchString against changes (including appended
      blanks by ReadString) when Escape is pressed. *)
  tempStr := lastOne;
  IF DTMonText.ReadString( prompt, tempStr, inputLength) THEN
    searchString := tempStr;
    StrEdit.CAPstr( searchString);
    StrEdit.CutLeadingChars(  Blank, searchString);
    StrEdit.CutTrailingChars( Blank, searchString);
    IF    PosUtils.EqualVal( searchString, MatchNone) THEN
      searchMode := PDDScore.SearchEmpty;
    ELSIF PosUtils.EqualVal( searchString, MatchAny) THEN
      searchMode := PDDScore.SearchAny;
    ELSE
      searchMode := PDDScore.SearchMatch;
    END;
    lastOne := searchString;
    RETURN TRUE;
  END;
  RETURN FALSE;
END GetWhatString; (* procedure *)



PROCEDURE WhatString
          (     name         : ARRAY OF CHAR;
                inputLength  : CARDINAL;
            VAR lastOne      : SearchString
          )                  : BOOLEAN;
  (* Same as GetWhatString, except constructs prompt first, from name. *)
  VAR
    prompt : ARRAY [0..100] OF CHAR;
BEGIN (* procedure WhatString *)
  StrEdit2.Concat4( "Find what ", name, "? (* = any, blank = none):", "",
                    prompt);
  RETURN GetWhatString( prompt, inputLength, lastOne);
END WhatString; (* procedure *)



PROCEDURE FindWhere
          ( VAR sNight       : PDDScore.ScoredNight;       (* in *)
                where        : SearchWhere;                (* in *)
                pageNow      : PDDScore.PageNumber;        (* in *)
                maxPage      : PDDScore.PageNumber;        (* in - end of rec *)
            VAR pageFound    : PDDScore.PageNumber         (* out *)
          )                  : BOOLEAN;                    (* out - found? *)
  (* Actually search at specified location of specified night,
    using the field and string specified in the previous call to FindWhat.
    Return page where found if any. Caller should check if it is too high,
    because this proc doesn't know the difference between end of record
    and no more scoring info.
  *)
  CONST
    LowPage  = PDDScore.FirstPageNum;
  VAR
    firstPage, lastPage : PDDScore.PageNumber;

BEGIN (* procedure FindWhere *)
  CASE where OF
      SearchNext : firstPage := pageNow + 1; lastPage := maxPage;
    | SearchPrev : IF pageNow = LowPage THEN RETURN FALSE END;
                   firstPage := pageNow - 1; lastPage := LowPage;
    | SearchFirst: firstPage := LowPage;     lastPage := maxPage;
    | SearchLast : firstPage := maxPage;    lastPage := LowPage;
  END;
  RETURN PDDScore.Search( sNight, firstPage, lastPage, searchField, searchMode,
                   searchString, pageFound);
END FindWhere;


BEGIN  (* module PDDScFind *)
  lastStage     := " ";
  lastArtifact  := " ";
  lastEye       := " ";
  lastEvent     := " ";
  lastComment   := " ";
  searchField   := PDDTypes.Stage;
  searchString  := "";
  searchMode    := PDDScore.SearchMatch;
END PDDScFind. (* implementation module *)
(* CRC = 60956; 98 09 26 19 55 46 *)
