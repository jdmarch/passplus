IMPLEMENTATION MODULE SCMacro;
(*
Copyright (c) Delta Software, 1991-1994. All rights reserved.
System:     Repertoire enhancement
Last Edit:  December 20, 1994 12:48 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Implements a crude screen compiler macro preprocessor.
  Given a text list which came from a screen compiler .EDT source file,
  translate any macros.

  1. Define a macro:
    !BEGIN Name of macro
    contents of macro
    !END
  Use the macro:
    ! Name of macro

  Extra blanks between or before the "!XXX" or the words of a macro name
  are not significant.
  Macro names are case-sensitive.
  A macro can be invoked inside another macro's definition.

  No line may begin with a "!" (or "   !") unless it is a macro keyword
  or a macro invocation.
  
  Later, we should permit the programmer who needs to begin a line of text
  with a "!", to use a double "!!" for the first character only.

  2. Automatic insertion of blank lines for correct line spacing:
    !LINE 0                         (begins a spacing section.)
     ... many lines ...
    !LINE 15
    .... more lines ...
    !LINE 24
  will insert enough blank lines to ensure that there are 15 lines
  between LINE 0 and LINE 15, and 24 lines between LINE 0 and LINE 24.
  (note: this includes comments, screen compiler directives, etc (not
  very useful), so best just to use it bracketing straight text.

  Counts are not expanded until the final macro expansion, so may
  be used at will within macros with the desired results.

  This module is used in the standalone preprocessor program SCM,
  which generates an output file. This is useful for debugging the
  output. However for normal use, one may simply use the screen
  compiler, as this module (SCMacro) is invoked by the (revised)
  screen compiler internally before compiling any .EDT file in
  batch mode. In this case, note that line numbers in screen compiler
  error messages will be wrong, because they will be line numbers
  of the output of the preprocessor.

  3. Extra indentation of lines, for standardized formatting:
    !INDENT nnn            to add nnn blank cols before the following lines.
       ... text
    !INDENT mmm
      .... text
    !INDENT 0

   4. Include external file; this file may include macro definitions,
   providing nesting restrictions are followed.
     !INCLUDE filename

   5. Automatically fill in appropriate values for FrameAbove and FrameBelow,
   by finding the anteprevious/next frame name and substituting it.
     !ABOVE
     !BELOW

Revision History:
  March 15, 1991 -new
  March 17, 1991 - !INCLUDE
  December 20, 1994 - PassError.MessageBox4 not WindowPrims.MsgBox.
    Extract SubstrMatch from PosUtils (was commented out there in 92).
    New commands !ABOVE and !BELOW.

*)
IMPORT SYSTEM;
IMPORT GenLists, ListUtils, StrEdit, Hash, M2Strings, Numbers, PosUtils,
  StrConv, StringIO, KbdInput, PassError;

PROCEDURE ProcessMacros( list : GenLists.GenList) : BOOLEAN;
  (* preprocesses all macros in list, returns false if error. *)

  CONST
    MacroChar = "!";
    NumberHashBins = 20;

  VAR
    nLines        : CARDINAL;   (* # lines of text in list *)
    index         : CARDINAL;   (* line # in list (NB: lines move) *) 
    originalIndex : CARDINAL;   (* original index of this line *)
    extraInBuffer : CARDINAL;   (* # lines added by macros, ahead of index *)
    indentLevel   : CARDINAL;   (* # cols blanks to add at left. *)
    lineMarker    : CARDINAL;   (* used to add blank lines *)
    line, line2   : ARRAY [0..200] OF CHAR;     (* line buffer *)
    macroName : ARRAY [0..30] OF CHAR;
    inMacro : BOOLEAN;
    hashNames    : Hash.HashTable;
    newChunk : GenLists.GenList;     (* contents of a macro *)
    linesInNewChunk, linesInOldChunk : CARDINAL;
    listOfLists : GenLists.GenList;            (* used to rundown lists *)  

  PROCEDURE Rundown;
  BEGIN (* procedure Rundown *)
    GenLists.DisposeList( listOfLists);
    Hash.Dispose( hashNames);
  END Rundown; (* procedure *)


  PROCEDURE SubStrMatch( str1: ARRAY OF CHAR; StartingAt1,
      EndingAt1: CARDINAL; VAR str2: ARRAY OF CHAR; StartingAt2,
      EndingAt2: CARDINAL ): BOOLEAN;
    VAR
      size1, size2, tmpc: CARDINAL;
    BEGIN
      size1 := M2Strings.Length(str1);
      size2 := M2Strings.Length(str2);
      IF (size1 <= StartingAt1) OR (size2 <= StartingAt2) OR
          (StartingAt1 > EndingAt1) OR (StartingAt2 > EndingAt2) THEN
        RETURN FALSE;
      END;
      size1 := Numbers.Min( EndingAt1 + 1, size1) - StartingAt1;
      size2 := Numbers.Min( EndingAt2 + 1, size2) - StartingAt2;
      tmpc := PosUtils.PatternScan( SYSTEM.ADR(str1[StartingAt1]), size1,
          SYSTEM.ADR(str2[StartingAt2]), size2 );
      RETURN tmpc = 0;
    END SubStrMatch;



  PROCEDURE CheckKeyword( key : ARRAY OF CHAR) : BOOLEAN;
    (* Return true if line2 begins with key. *)
    (* If it does, key will have been deleted from line 2, *)
    (* along with any blanks that immediately follow it. *)
    VAR
      len : CARDINAL;
  BEGIN (* procedure CheckKeyword *)
    len := M2Strings.Length( key);
    IF SubStrMatch( key, 0, len-1, line2, 0, len-1) THEN
      M2Strings.Delete( line2, 0, len);
      StrEdit.CutLeadingChars( " ", line2);
      RETURN TRUE;
    END;
    RETURN FALSE;
  END CheckKeyword; (* procedure *)


  PROCEDURE CheckNumber( VAR num : CARDINAL) : BOOLEAN;
  BEGIN (* procedure CheckNumber *)
    RETURN StrConv.StrToCardinal( line2, 0, num);  
  END CheckNumber; (* procedure *)



  PROCEDURE Error( str1, str2 : ARRAY OF CHAR);
    VAR
      numStr    : ARRAY [0..5] OF CHAR;
  BEGIN (* procedure Error *)
    StrConv.CardinalToStr( originalIndex, 1, numStr);
    PassError.MessageBox4( str1, str2, " in line ", numStr);
    Rundown;
  END Error; (* procedure *)

  PROCEDURE ExtractMacroName( startPos : CARDINAL) : BOOLEAN;
    (* Note that macro names consist of multiple words, CrunchBlanked. *)
    VAR
      len, i : CARDINAL;
  BEGIN (* procedure ExtractMacroName *)
    M2Strings.Copy( line2, startPos, 999, macroName);
    StrEdit.CrunchBlanks( macroName);
    len := M2Strings.Length( macroName);
    IF len = 0 THEN
      Error("Macro name expected","");
      RETURN FALSE;
    END; (* if len *)
    FOR i := len TO HIGH(macroName) DO
      (* the entire array macroName must be consistent for Hash. *)
      macroName[i] := 0C;
    END; (* for i *)
    RETURN TRUE;
  END ExtractMacroName; (* procedure *)


  PROCEDURE DeleteLine;
  BEGIN (* procedure DeleteLine *)
    GenLists.ListDelete(list, index, 1);
    DEC(nLines);
    DEC(index);
  END DeleteLine; (* procedure *)


  PROCEDURE InsertLine( str : ARRAY OF CHAR);
  BEGIN
    INC( index);
    INC( nLines);
    GenLists.ListInsert( str, GenLists.StrCode, list, index );
  END InsertLine;



  PROCEDURE BeginMacroDefinition() : BOOLEAN;
  BEGIN (* procedure BeginMacroDefinition *)
    IF inMacro THEN
      Error("Macro defined inside of another macro","");
      RETURN FALSE;
    END; (* if inMacro *)
    inMacro := TRUE;
    IF NOT ExtractMacroName( 0) THEN
      RETURN FALSE;
    END; (* if NOT *)
    IF Hash.KeyFind( hashNames, macroName) THEN
      Error("Duplicate macro name ", macroName);
      RETURN FALSE;
    END; (* if Hash.KeyFind *)
    GenLists.NewList( newChunk);
    GenLists.ListInsert( newChunk, GenLists.ListCode, listOfLists, 1);
    linesInNewChunk := 0;
    Hash.Insert( hashNames, macroName, newChunk);
    RETURN TRUE;
  END BeginMacroDefinition; (* procedure *)


  PROCEDURE CopyLineToMacroDef;
  BEGIN (* procedure CopyLineToMacroDef *)
    INC( linesInNewChunk);
    GenLists.ListInsert( line, GenLists.StrCode, newChunk, linesInNewChunk);
  END CopyLineToMacroDef; (* procedure *)


  PROCEDURE EndMacroDefinition() : BOOLEAN;
  BEGIN (* procedure EndMacroDefinition *)
    IF NOT inMacro THEN
      Error("End macro without begin","");
      RETURN FALSE;
    END; (* if NOT *)
    inMacro := FALSE;
    RETURN TRUE;
  END EndMacroDefinition; (* procedure *)


  PROCEDURE InsertListHere( insertList : GenLists.GenList);
    VAR
      length : CARDINAL;
  BEGIN (* procedure InsertListHere *)
    length := GenLists.ListLength( insertList);
    ListUtils.InsertElmtsOf( insertList, 1, length, list, index+1);
    INC( nLines, length);
    INC( extraInBuffer, length);
  END InsertListHere; (* procedure *)


  PROCEDURE ExpandMacro() : BOOLEAN;
    VAR
      macroList : GenLists.GenList;
  BEGIN (* procedure ExpandMacro *)
    IF NOT ExtractMacroName(1) THEN
      RETURN FALSE;
    ELSIF NOT Hash.KeyFind( hashNames, macroName) THEN
      Error(macroName, ": undefined macro name invoked");
      RETURN FALSE;
    END; (* if NOT *)
    (* get expanded macro text *)
    Hash.GetData( hashNames, macroList);
    InsertListHere( macroList);
    RETURN TRUE;
  END ExpandMacro; (* procedure *)


  PROCEDURE LineKeyword() : BOOLEAN;
    VAR
      num : CARDINAL;
      count : CARDINAL;
  BEGIN (* procedure LineKeyword *)
    IF NOT CheckNumber(num) THEN
      Error("Missing number in LINE command", "");
      RETURN FALSE;
    END; (* if NOT *)
    IF num = 0 THEN
      lineMarker := index;
    ELSIF num < index - lineMarker THEN
      Error("Too many lines precede LINE command","");
      RETURN FALSE;
    ELSE
      FOR count := 1 TO num - (index - lineMarker) DO
        InsertLine( "");
      END;
    END; (* if num *)
    RETURN TRUE;
  END LineKeyword; (* procedure *)

  PROCEDURE IncludeKeyword() : BOOLEAN;
    VAR
      includeList : GenLists.GenList;
  BEGIN (* procedure IncludeKeyword *)
    StrEdit.CrunchBlanks( line2);
    GenLists.NewList( includeList);
    IF ListUtils.TextFileToList( line2, includeList) # StringIO.NoError THEN
      Error("Can't read INCLUDE file ", line2);
      RETURN FALSE;
    END; (* if ListUtils.TextListToFile *)
    InsertListHere( includeList);
    RETURN TRUE;
  END IncludeKeyword; (* procedure *)


  PROCEDURE IndentKeyword() : BOOLEAN;
  BEGIN (* procedure IndentKeyword *)
    IF NOT CheckNumber(indentLevel) THEN
      Error("Missing number in INDENT command", "");
      RETURN FALSE;
    END; (* if NOT *)
    IF indentLevel > 80 THEN
      Error("Indent level is too big", "");
      RETURN FALSE;
    END; (* if indentLevel *)
    RETURN TRUE;
  END IndentKeyword; (* procedure *)


  PROCEDURE InsertFrameName( str : ARRAY OF CHAR; relPos : INTEGER) : BOOLEAN;
    VAR
      lineNum : INTEGER;
      lineInc : INTEGER;
  BEGIN
    IF relPos > 0 THEN
      lineInc := 1;
    ELSE
      lineInc := -1;
    END;
    (* At this point, the original ! line has been deleted, and index DEC'd *)
    lineNum := index + 1;
    WHILE Numbers.IntIsBetween(1, lineNum, nLines) DO
      ListUtils.GetStr( list, lineNum, line2);
      StrEdit.CrunchBlanks( line2);
      IF line2[0] = ":" THEN
        relPos := relPos - lineInc;
        IF relPos = 0 THEN
          M2Strings.Delete( line2, 0, 1);
          M2Strings.Insert( str, line2, 0);
          InsertLine( line2);
          RETURN TRUE;
        END;
      END;
      lineNum := lineNum + lineInc;
    END;
    Error("Can't find frame name for ", str);
    RETURN FALSE;
  END InsertFrameName;


  PROCEDURE ProcessSpecialLine() : BOOLEAN;
    (* processes a line beginning with a "!" *)
  BEGIN (* procedure ProcessSpecialLine *)
    DeleteLine;
    IF CheckKeyword("!BEGIN ") THEN
      IF NOT BeginMacroDefinition() THEN
        RETURN FALSE;
      END; (* if NOT *)

    ELSIF CheckKeyword("!END") THEN
      IF NOT EndMacroDefinition() THEN
        RETURN FALSE;
      END; (* if NOT *)

    ELSIF inMacro THEN
      CopyLineToMacroDef;

    (* We are not in a macro definition, so can expand macros, etc. *)
    ELSIF CheckKeyword("!INCLUDE ") THEN
      IF NOT IncludeKeyword() THEN
         RETURN FALSE;
      END; (* if not *)
    ELSIF CheckKeyword("!LINE ") THEN
      IF NOT LineKeyword() THEN
        RETURN FALSE;
      END; (* if NOT *)

    ELSIF CheckKeyword("!INDENT ") THEN
      IF NOT IndentKeyword() THEN
        RETURN FALSE;
      END; (* if NOT *)
    ELSIF CheckKeyword("!ABOVE") THEN
      IF NOT InsertFrameName("FrameAbove: ", -2) THEN
        RETURN FALSE;
      END;
    ELSIF CheckKeyword("!BELOW") THEN
      IF NOT InsertFrameName("FrameBelow: ", 1) THEN
        RETURN FALSE;
      END;
    ELSIF NOT ExpandMacro() THEN
      RETURN FALSE;
    END; (* if CheckKeyword *)
    RETURN TRUE;
  END ProcessSpecialLine; (* procedure *)


BEGIN (* procedure ProcessMacros *)
  index := 0;
  originalIndex := 0;
  indentLevel := 0;
  lineMarker  := 0;
  extraInBuffer := 0;

  nLines := GenLists.ListLength( list);
  inMacro := FALSE;
  Hash.Define( hashNames, NumberHashBins, SYSTEM.SIZE(GenLists.GenList));
  GenLists.NewList( listOfLists);
  WHILE index < nLines DO
    INC( index);
    IF extraInBuffer > 0 THEN
      DEC(extraInBuffer)
    ELSE
      INC( originalIndex);
    END; (* if extraInBuffer *)
    (* Note that throughout the code which follows, index will *)
    (* point to the line which is being processed or has just been processed. *)
    (* Note: "line" is not modified. "line2" is chopped up quite a bit. *)
    ListUtils.GetStr( list, index, line);
    StrEdit.AssignStr( line, line2);
    StrEdit.CutLeadingChars( " ", line2);
    IF line2[0]= MacroChar THEN
      IF NOT ProcessSpecialLine() THEN
        RETURN FALSE;
      END; (* if NOT *)

    ELSIF inMacro THEN
      CopyLineToMacroDef;
      DeleteLine;
    ELSE
      (* line will stay and be used; check indentation. *)
      IF indentLevel # 0 THEN
        StrEdit.InsertTimes( " ", line, 0, indentLevel);
        GenLists.ListReplace( line, GenLists.StrCode, list, index);
      END; (* if indentLevel *)
    END; (* if line2 *)
  END; (* while index *)
  Rundown;
  RETURN TRUE;
END ProcessMacros; (* procedure *)

END SCMacro. (* implementation module *)
(* CRC = 54528; 94 12 20 12 48 04 *)
