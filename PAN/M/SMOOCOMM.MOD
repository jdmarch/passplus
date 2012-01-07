IMPLEMENTATION MODULE SmooCommand;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     All-night sleep data smoother.
Last Edit:  September 20, 1997 4:11 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Interprets smooth commands.
Revision History:
   March 3-4, 1987 - first draft.
   March 5, 1987 - change SmootEd to SmooEditor
     add ViewGraphicDisplay, command error message box;
     accept blank lines. Accept Cancel of nonexistent variable.
     remove StringPointer references.
   March 30-April 2, 1987 - major rewrite to new syntax; different ident
     types now imported from diffferent modules, not all from SmooData.
     Remove ViewGraphicDisplay,...
   I may have over-used proc ErrorCheck here. Sometimes it obscures...
   May 14, 1987 - FindGraph becomes GetOrCreateGraph.
   May 17, 1987 - calls to AddGraphToDisplay, GetOrCreateGraph changing..
   May 22, 1987 - put Scale before Smooth in transform definition.
     Correct Formula definition.
     Include after "OPEN fn", an option of: "TO fm",
     using OpenInputFile, OpenOutputFile.
   May 25, 1987 - in FileDefinition, distinguish between dbase & ndxfiles,
     by whether INTERVAL is specified. Adjust spec of call to IdentInsert.
   May 26, 1987 - surround = with spaces before ExtractToken.
     OkToClearData bug fixed; had undefined return.
     Invalid formula definition can leave limbo variable.
     Formula syntax updated to use FormulaKeyword.
     GraphDefinition had undefined return.
     GraphDefinition didn't define NoTransform when none specified.
   May 28, 1987 - FileDefinition had undefined return. Tidied up others.
     FileDefinition for index file did not define ID.
     new: SAVE command; replaces OPEN.. TO option.
   May 29, 1987 - new BEEP command.
   May 30, 1987 - don't abort in GraphDefinition, from erased var or file.
    Smooth string no longer in quotes.
  May 31, 1987 - convert formula and smooth string to upper case.
    improve error messages. Restore ViewGraphicDisplay, simplify display cmd.
  June 1, 1987 - convert filename to upper case for readability.
    add multiple transform capability in Graph command (using "WITH");
  June 2, 1987 - no FORMULA keyword (just equation.) improve Erase err msg.
    no OPEN keyword (implicit). Permit erase to continue after error.
  June 4, 1987 - clarify errmsg when '=' not found in Assignment.
  June 9, 1987 - include FIELD nnnn CHAR, and MARK command.
  June 10, 1987 - include BY interval, in TIME command.
  June 13, 1987 - no error message erasing undefined identifier.
  August 21, 1987 - add dummy variable in module GlobalFindProcs, because
    of compiler bug.
  September 24, 1987 - cleanup up per m2check - remove 8/21 dummy var.
  October 7, 1988 - include DETECT PEAKS command - start.
  November 12-14, 1988 - Finish DETECT, and include SUMMARIZE and DOS commands.
  December 1, 1988 - Compass imported from VWindows now.
  December 21-24, 1988 - converting to JPI.

  March 22, 1989 - in SummarizePeaks, add timeCodeVar parameter.
  March 24, 1989 - new: Vertical Numbering command.
  March 26, 1989 - add scaling parameter to DisplayCommand.
  February 19, 1990 - mbc.  Change back to Logitech.  Changes to DosCommand.
  March 11, 1990 - use M2Strings.
  March 15, 1990 - ignore command lines beginning with "(".
    new Label command; alphabetize commands and keywords.
    Use new SmooIdent imports so that IdentList is no longer imported.
  March 22, 1990 - TEMP testing; Memcheck at start of each command,
    and in DisplayCommand.
  July 9, 1990 - mbc.  NoneToMany from XYGraphs.
  July 19, 1990 - mbc.  Add support (types and code) for user-defined
    parameters (form of %xxxx%).
  November 4, 1990 - remove unnecessary AssignStr call.
  May 3, 1991 - replace Messages w/PassError.
  May 17, 1991 - In proc LabelCommand, permit label of undefined identifier,
    e.g. "VARNAME(FILE)".  Comment out MemCheck calls (from 3/22/90).
    In proc FieldDefinition, do not require numeric range for num field
    definition (info is already present in .SMD file.)
  November 15, 1991 - add EXPORT.
  November 19, 1991 - add MISSING. Internally, add proc KeepRequiredToken.
  May 10, 1992 - Replace SmooError procs with PassError procs.
  December 3, 1992 - use PosUtils.EqualVal, not CompareStr;
  April 7-8, 1993 - add COLORS and TITLE commands.
    Pass keyword instead of imported enumerated type NoneToMany.
  November 11, 1993 - add calls to CheckForPirate and Corruption.
  March 8, 1994 - only surround "=" with blanks once per line, to avoid
    messing up new <= and >= operators. New proc ReplaceOnce, to do this.
    Qualify Repertoire imports.
  March 19, 1994 - add comment re support of new format (see SmooDisp.MOD).
    LABEL Y(variable) = /aaa/b//cc/ddd/
  March 20, 1994 - add optional VERTICAL keyword at tail of GRAPH command.
  March 21, 1994 - change format of MISSING and MARK commands: they now take
    boolean, not character variable, and have no "= C" component now.
  March 22-23, 1994 - remove MISSING command. Change MARK command to just
    specify the mark location, not variable. Add MARK and OMIT keywords
    (with "variable(file)" parameters) to GRAPH command, instead (and
    consolidate code in graph command). Add STOP command.
  March 24, 1994 - change format of qualified variable names from VAR(FILE)
    to VAR.FILE, using new constants SmooQualify.QualLeft, QualRight.
  March 24-25, 1994 - because SmooDisp.DisplayDisplay no longer calls
    EndGraphicsMode when done, we do that here, in a few strategic places.
  March 26, 1994 - add "KEYS" command
  December 1, 1994 - eliminate POWER and SCALE options from transform
  December 9, 1994 - don't call EndGraphicsMode after all, because we're
    now editing in graphics mode.
  December 14, 1994 - add dirtyScreen param to proc ExecuteCommand.
  December 18, 1994 - import color constants from Colors.DEF.
  January 17, 1995 - add PENWIDTH command.
  January 23-28, 1995 - SUMMARIZE and EXPORT dirty the screen with pleasewait.
    Add SHOW and TEST commands. In ViewGraphicDisplay, call KeyStuff.Restore.
  January 29-February 1, 1995 - in FIELD definition add optional CHAR size
    param. READ command defaults to read all records in file.
    Support long CHAR variables and multiple indices in SHOW, TEST commands.
    When SHOW a blank char, put a "þ" char instead, and eliminate quotemarks,
    for clearer output. Add mustComplete=TRUE param calling ReadFileData.
  February 2-3, 1995 - adapt to new GetArrayPointer params.
    Speed up TestCommand by assuming LowRange = 0.0 and removing some
    redundant calculations (was 100 uSec per num element, vs 20 uSec normal).
  February 4, 1995 - add CLEARSCREEN command.
    Export and Summarize no longer necessarily dirty the screen.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo,
    but range of field is still kept in VarInfo.
    Change CLEARSCREEN to CLEAR SCREEN.
    New DELETE FILE xxxx.xxx command.
    Change format of TEST/SHOW command to take any formula, and NOT explicit
    indices. Warn user if DOS command failed.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  December 15, 1995 - adapt TestCommand to new CharFormula.
  December 16, 1995 - round values displayed in TestCommand. Also omit
    trailing decimal point. Allow "GRAY" and "LGRAY" not just "GREY" "LGREY".
  December 17, 1995 - new COPY FILE xxx yyy, RENAME FILE xxx yyy commands.
  December 18, 1995 - new CREATE f WITH variable list. Begin new REPLACE.
  February 7-11, 1996 - new REPLACE v.f WITH formula. (Note; this leaves
    TestCommand mostly as it was, after a flirtation w/common code.)
    In TestCommand, support new ArrayInfo fields dataKind, charsPerElem,
    and scalarString.
  March 3-14, 1996 - in CREATE, count fields before passing them down.
    Change the sense of TEST (now show/stop when value is zero or blank).
    Fix bug: surrounding one "=" with spaces can break a test or show cmd.
    Instead, preprocess with proc PrepareCommandString.
    When showing scalar char (as already for array char), replace spaces
    with dummy character (change this from grey shade to dot).
  March 17-18, 1996 - Support IF/ELSE IF/ELSE/END IF. Add proc
    NotifyExecutionBreak (to support single-step IF).
    Remove vestiges of never-implemented FORGET command.
    Remove comment and blank line detection (done in SmooExec now).
  March 19, 1996 - add COMPUTE command. Fix bugs in CreateCommand.
  March 20-29, 1996 - Allow scalar numeric variable for all numbers.
    In proc FileDefinition, support keyword WRITE.
    Remove unused proc OkToClearData.
    Modify SaveCommand to SAVE f1 [TO f2] [count]
    Support DELETE FILE fileID, and forbid DELETE FILE xxxx.SMD/DBF.
    In proc ParamDefinition, call PutParam instead of PutLabel (currently
    these are equivalent, but this is cleaner/clearer.) And CrunchBlanks
    before this call is redundant, so remove it.
  April 8-14, 1996 - simplify call to PutParam when PARAM assignment.
    Ignore comment ( after " ;") after most commands (in LABEL, PARAM,
    MESSAGE, or TITLE, semicolons will be treated literally; in
    formulas, they are passed and truncated there when appropriate.
    Therefore at present, semicolon can't be passed in KEYS cmd.)
    Support "kkk" parameter in Display command (for window-specific
    keystrokes). Support two more optional params in PENWIDTH command (for
    thickness of vertical lines and points.)
    Make CommandString param VAR, save lots of stack.
    Eliminate var fileToken at top of proc ExecuteCommand; it hogs 80
    bytes on stack critical path.
    In label, only cut leading and trailing chars; don't CrunchBlanks.
    Increase saveFormula from 200 to 500 chars (b/c continuation lines,
    see SmooExecute.)
    Eliminate PARAM keyword and processing; this is now done as part
    of formula parsing.
    Fix small parsing bugs: after GRAPH error, don't keep parsing;
    and if ExtractToken fails, token should be empty.
  April 18, 1996 - BROWSE FILE command.
  April 19, 1996 - conditional assignment operator: var =? formula
    is only done if var is undefined or erased. (Also with other assigments,
    file, graph, transform.) Add CLEAR ALL.
  April 21-22, 1996 - un-implement conditional assigment "=?". Instead,
    implement strong assignments "==" which override any later simple (weak)
    assigments. In NotifyExecutionBreak, always end pending control sequence.
    Add OPEN COMMAND FILE command.
  April 26, 1996 - extend REPLACE command to arbitrary variables, not
    just fields. Support var = BAND IAM00 2 TO 4
  April 28-29, 1996 - when statement is out of sequence, don't ask,
    just revert to top level, TopState.
    Support 10 levels of nesting of IF statements.
    New ResultType and commandType param set by ExecuteCommand.
    Support CALL/RETURN/REPEAT (so increase nesting to 20 levels).
    No return from NotifyExecutionBreak.
  May 3-7, 1996 - Permit REPLACE w/no filename. Extract Qualified Variable
    procs to SmooQualify. Define a := b as equivalent to REPLACE a with b.
    Support WHILE/END  and DEFAULT CALL filename. Eliminate REPEAT command.
    (Started to support general LOOP, but exiting from nested IF is a
    little messy. Also "while" is a more widely used verb than "loop".
    Use new exported MaxCommandLine.
    Let STOP line contain optional message.
  May 13-14, 1996 - fix bugs: when command (wrongly) begins w/GRAPH, FIELD,
    etc, pgm halts. Uninitialized "count" in SaveCommand.
    Add oneShot param to ExecuteCommand (to support standalone Show).
  May 17, 1996 - when "DISPLAY", "KEYS", (redisplay), behave intuitively,
    i.e. apply the new keys to the redisplay. Also if there has been
    any display (or redisplay), clear keys when a new KEYS is given.
  May 20-21, 1996 - support @size in DISPLAY command (and permit the
    modifiers to be in any order).
  July 29, 1996  - no need to reserve keyword "OMIT" (nor ONLY, etc).
  August 25-29, 1997 - Add  optional START argument to FILE definition.
    Remove keyword COMMAND from OPEN FILE command.
  September 1-11, 1997 - Extract proc IsNumeric to Numbers2.
    Remove support for DOS command.
  September 19-20, 1997 - add ORIGIN keyword to GRAPH definition, and permit
    MARK, VERTICAL, OMIT, ONLY, and ORIGIN to be in any order.

*)
IMPORT SYSTEM;
(* Logitech *)
IMPORT Exec, MathLib0;

(* REPERTOIRE modules *)
IMPORT PosUtils, M2Strings, StrEdit, StrConv, Speaker, Numbers, StringIO,
  Drectory, FileIO, LowLevel;
(* jdm modules *)
IMPORT StrEdit2, PassError, KeyStuff, Colors, Numbers2, Environ2, Browser;
IMPORT PassBegEnd, PassTypes;
(* Smooth modules *)
IMPORT SmooDisplay, SmooFileDefs, SmooGraphs, SmooIdent, SmooPeaks, SmooDraw,
  SmooTransforms, SmooVariables, SmooExport, SmooQualify,
  SmooArrays, SmooFormulas, SmooDBCreate, SmoExecute;
CONST
  MaxCardFloat = 65535.0;    (**** Non-portable = FLOAT(MAX(CARDINAL)) *)

TYPE
  TokenType = PassTypes.LongFileName;  (* longest allowed token *)
TYPE
  KindOfToken =( UndefinedWord,
                (* reserved words; not commands: *)
                FieldKeyword, FileKeyword,
                GraphKeyword, TransformKeyword,
                ReservedKeyword,

                (* reserved words which are commands: *)
                BandKeyword,        BeepKeyword,        BrowseKeyword,
                CallKeyword,        ClearKeyword,       CloseKeyword,
                ColorsKeyword,      ComputeKeyword,     CopyKeyword,
                CreateKeyword,      DefaultKeyword,     DeleteKeyword,
                DetectKeyword,      DisplayKeyword,
                ElseKeyword,        EndKeyword,
                EraseKeyword,       ExportKeyword,
                IfKeyword,          KeysKeyword,        LabelKeyword,
                MarkKeyword,        MessageKeyword,
                OpenKeyword,
                ReadKeyword,        RenameKeyword,      ReplaceKeyword,
                ReturnKeyword,
                SaveKeyword,        ShowKeyword,        StopKeyword,
                SummarizeKeyword,   TestKeyword,        ThicknessKeyword,
                TimeKeyword,        TitleKeyword,       VerticalKeyword,
                WhileKeyword,

                (* user-defined identifier categories: *)
                FileIDType, GraphIDType, TransformIDType, VarIDType);

  AssignmentEnum = (NoAssignment, WeakAssignment, StrongAssignment,
                    ReplaceAssignment);

  ControlStateEnum =
    (TopState, IfBlock, IfSkipping, ElseBlock, ElsifSkipping, ElseSkipping,
     WhileBlock, WhileSkipping);
  ControlStateSet = SET OF ControlStateEnum;
CONST
  SkippingStates = ControlStateSet{IfSkipping, ElsifSkipping, ElseSkipping,
                                   WhileSkipping};
  IfStates = ControlStateSet{IfBlock, IfSkipping, ElseBlock, ElsifSkipping,
                             ElseSkipping};
  WhileStates = ControlStateSet{WhileBlock, WhileSkipping};

  BrowseHelpFrameName = "SmooBrowseHelp";
  SpaceChar = " ";
  EqualChar = "=";
  ColonChar = ":";
  ReplaceChar1 = ColonChar;
  ReplaceSpaceChar = "";
  CommentChar = ";";         (* also in SmooExecute.MOD *)
  SingleQuote = "'";
  DoubleQuote = '"';
  MaxNest = 20;

VAR
  pirate : BOOLEAN;
  controlState : ControlStateEnum;
  controlStateStack : ARRAY [0..MaxNest] OF ControlStateEnum;
  controlStackIndex : CARDINAL;  (* index of next unused slot, from 0 *)
  displayedSinceLastKeys : BOOLEAN;


PROCEDURE ReserveKeyword( name : SmooIdent.IdentType; function : KindOfToken);
  (* used to initialize keywords in SmooIdent. *)
  (* Here for efficiency; avoid many long proc calls. *)
BEGIN
  SmooIdent.SmoothKeywordInit( name, ORD(function));
END ReserveKeyword;


PROCEDURE ViewGraphicDisplay();
  (* repeat last valid display command *)
  VAR
    dumBool : BOOLEAN;
BEGIN
  IF displayedSinceLastKeys THEN
    KeyStuff.Restore;
  ELSE
    KeyStuff.Save;
    displayedSinceLastKeys := TRUE;
  END;
  dumBool := SmooDisplay.DisplayDisplay();
END ViewGraphicDisplay;


PROCEDURE ResetControlState;
  (* Note: Whenever controlStackIndex > 0, controlState # TopState, because
    then we will always be at some stage of executing or skipping some
    level of IF statement.
  *)
BEGIN
  controlStackIndex := 0;
  controlState := TopState;
END ResetControlState;


PROCEDURE NotifyExecutionBreak;
  (* Notifies this module that the next command to be executed was not the
    natural successor to the previous line. (Relevant if a sequence, e.g.
    in IF command, is in progress.)
    Implementation:
      3/96: ends control sequence only if user says not to continue here.
      4/96: always ends control sequence; asks user whether to continue here.
      4/96: always end control sequence; continue w/o asking.
  *)
BEGIN
  ResetControlState;
END NotifyExecutionBreak;


PROCEDURE EqualsNONE(VAR token :ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN PosUtils.EqualVal( token, "NONE");
END EqualsNONE;


PROCEDURE ErrorCheck2( ok : BOOLEAN; msg1, msg2 : ARRAY OF CHAR) : BOOLEAN;
  (* display msgs if not ok. Return ok *)
BEGIN
  IF NOT ok THEN
    PassError.MessageBox2(msg1, msg2);
  END;
  RETURN ok;
END ErrorCheck2;


PROCEDURE ErrorCheck1( ok : BOOLEAN; msg : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN ErrorCheck2( ok, msg, "");
END ErrorCheck1;


PROCEDURE FindExactVar
          ( VAR token : ARRAY OF CHAR;
            VAR exact : SmooQualify.ExactVariable
          )           : BOOLEAN;
BEGIN
  (* "NONE" may be used in lieu of a variable name in a mark or omit list. *)
  IF EqualsNONE(token) THEN
    exact.fileID := SmooFileDefs.NoFileDef;
    exact.variID := SmooVariables.NoVariable;
    RETURN TRUE;
  END;
  RETURN SmooQualify.FindQualifiedVar( token, TRUE, exact, FALSE);
END FindExactVar;


MODULE GlobalFindProcs;
  (* The following 3 constants, 3 arrays, and 3 procedures are here *)
  (* because the procedures need to be global so that they can be passed *)
  (* as parameters in ExecuteCommand. AssignmentCommand. GraphDefinition. *)
  IMPORT PosUtils, SmooVariables, SmooFileDefs, SmooTransforms,
    SmooQualify, StrEdit2, PassError;
  IMPORT TokenType, FindExactVar, EqualsNONE;
  EXPORT QUALIFIED
    VarList, FileList, TransList, MarkList, OmitList,
    FindVariable2, FindFile2, FindTransform2, FindMark2, FindOmit2,
    MaxVars, MaxFiles, MaxTrans, MaxOmit, MaxMark;
  CONST
    MaxVars   = 30;
    MaxFiles  = 30;
    MaxTrans  = 20;
    MaxOmit   = 20;
    MaxMark   = 20;
  VAR
    VarList   : ARRAY [1..MaxVars]  OF SmooVariables.Variable;
    FileList  : ARRAY [1..MaxFiles] OF SmooFileDefs.FileDef;
    TransList : ARRAY [1..MaxTrans] OF SmooTransforms.Transform;
    MarkList  : ARRAY [1..MaxMark]  OF SmooQualify.ExactVariable;
    OmitList  : ARRAY [1..MaxOmit]  OF SmooQualify.ExactVariable;


  PROCEDURE FindVariable2( token : ARRAY OF CHAR; index : CARDINAL) : BOOLEAN;
  BEGIN
    RETURN SmooVariables.FindVariable( token, VarList[index]);
  END FindVariable2;

  PROCEDURE FindFile2( token : ARRAY OF CHAR; index : CARDINAL) : BOOLEAN;
  BEGIN
    RETURN SmooFileDefs.FindFileDef( token, FileList[index]);
  END FindFile2;

  PROCEDURE FindTransform2( token : ARRAY OF CHAR; index : CARDINAL) : BOOLEAN;
  BEGIN
    IF EqualsNONE(token) THEN
      TransList[index] := SmooTransforms.NoTransform;
      RETURN TRUE;
    END;
    RETURN SmooTransforms.FindTransform( token, TransList[index]);
  END FindTransform2;


  PROCEDURE FindMark2( token : ARRAY OF CHAR; index : CARDINAL) : BOOLEAN;
  BEGIN
    RETURN FindExactVar( token, MarkList[index]);
  END FindMark2;

  PROCEDURE FindOmit2( token : ARRAY OF CHAR; index : CARDINAL) : BOOLEAN;
  BEGIN
    RETURN FindExactVar( token, OmitList[index]);
  END FindOmit2;

END GlobalFindProcs; (* module  *)



PROCEDURE ExecuteCommand
          ( VAR CommandString          : ARRAY OF CHAR;    (* in/out *)
                oneShot                : BOOLEAN;          (* in *)
            VAR commandType            : ResultType;       (* out *)
            VAR dirtyScreen            : BOOLEAN           (* out *)
          )                            : BOOLEAN;          (* out: success? *)
  (* given a command string, interprets and executes it.
    If oneShot, ignores current control status (loops, conditionals);
      In this case, the effects of a control command are undefined.
    Otherwise, sets commandType to indicate type of command.
    Sets dirtyScreen TRUE if command affects screen; otherwise
      leaves dirtyScreen untouched.
    Returns FALSE if command is illegal; then commandType is undefined.
    If returns TRUE, then sets commandType.
  *)
  (* See Case listing below for sample of each command. *)
  VAR
    token : TokenType;
    commandEnum : KindOfToken;
    TokenReuse : BOOLEAN;
    TokenIsQuote : BOOLEAN;
    assignmentType : AssignmentEnum;
    strongIdent: BOOLEAN;

  PROCEDURE ErrorCheckToken( ok : BOOLEAN; msg : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    RETURN ErrorCheck2( ok, msg, token);
  END ErrorCheckToken;


  PROCEDURE SurroundWithSpaces( c : CHAR);
    VAR
      padded : ARRAY [0..3] OF CHAR;
  BEGIN
    padded := "   ";
    padded[1] := c;
    StrEdit.ReplaceStr( c, padded, CommandString);
  END SurroundWithSpaces;


  PROCEDURE CheckForAssignment;
    (* Scan the command line for "=" (simple assigment) or "==" (strong
      assignment) or ":=" (replace assignment). Sets var "assignmentType"
      accordingly. If found, replaces equals by spaces so that the
      command can be broken into space-delimited tokens.

      Assumes leading spaces have already been removed.
    *)
    VAR
      i : CARDINAL;
      pastFirst : BOOLEAN;
      dumbool : BOOLEAN;

    PROCEDURE TestNextEqual( which : AssignmentEnum) : BOOLEAN;
    BEGIN
      INC(i);
      IF CommandString[i] = EqualChar THEN
        assignmentType := which;
        CommandString[i] := SpaceChar;
        RETURN TRUE;
      END;
      RETURN FALSE;
    END TestNextEqual;

  BEGIN
    pastFirst := FALSE;      (* past the first token *)
    assignmentType := NoAssignment;
    (* we don't look in [0] b/c "=" there would not be an assignment. *)
    FOR i := 1 TO HIGH(CommandString) DO
      CASE CommandString[i] OF
        0C: RETURN;
      | EqualChar:
          assignmentType := WeakAssignment;
          CommandString[i] := SpaceChar;
          dumbool := TestNextEqual( StrongAssignment);
          RETURN;
      | ReplaceChar1:
          IF TestNextEqual( ReplaceAssignment) THEN
            CommandString[i-1] := SpaceChar;  (* zap colon *)
          END;
          RETURN;
      | SpaceChar:
          pastFirst := TRUE;
      ELSE
        IF pastFirst THEN
          RETURN;
        END;
      END; (* case *)
    END; (* for i *)
  END CheckForAssignment;


  PROCEDURE StripTrailingComment;
    VAR
      pos : CARDINAL;
  BEGIN
    IF PosUtils.PresentPos( CommentChar, CommandString, pos) THEN
      CommandString[pos] := 0C;
      StrEdit.CutTrailingChars( SpaceChar, CommandString);
    END;
  END StripTrailingComment;


  PROCEDURE ExtractToken() : BOOLEAN;
  (* resulting token will be empty if it does not exist in command string.
    Leaves CommandString with no leading spaces.
    If token was a quote, it is returned with a double quote in the first
    position (as a signal) and TokenIsQuote true, but NOT including the
    trailing quote mark.
    Otherwise, token is capitalized before return.

  *)
    VAR
      found : BOOLEAN;
      delim : CHAR;
  BEGIN
    IF TokenReuse THEN
      TokenReuse := FALSE;
      RETURN TRUE;
    END;
    TokenIsQuote := FALSE;
    CASE CommandString[0] OF
      CommentChar : RETURN FALSE; |
      SingleQuote, DoubleQuote :
        delim := CommandString[0];
        (* temporarily zap the quote so the last one can be found by Extract *)
        CommandString[0] := SpaceChar;
        TokenIsQuote := TRUE;
      ELSE
        delim := SpaceChar;
    END;
    token := "";
    found := StrEdit2.ExtractToDelimiter( CommandString, delim, token);
    StrEdit.CutLeadingChars( SpaceChar, CommandString);
    IF TokenIsQuote THEN
      token[0] := DoubleQuote;   (**** It may actually have been single too *)
    ELSE
      StrEdit.CAPstr( token);
    END;
    RETURN found;
  END ExtractToken;


  PROCEDURE ReRequireToken;
    (* next "Requiredxxxxx" call will re-use current token. *)
    (* Not defined if such a call is not issued immediately! *)
  BEGIN
    TokenReuse := TRUE;
  END ReRequireToken;


  PROCEDURE ExtractQuotedToken(VAR qToken : TokenType) : BOOLEAN;
    (* returns true with contents of quote, or false with unchanged qToken. *)
  BEGIN
    IF ExtractToken() THEN
      IF TokenIsQuote THEN
        qToken := token;
        M2Strings.Delete( qToken, 0, 1);
        RETURN TRUE;
      ELSE
        ReRequireToken;
      END;
    END;
    RETURN FALSE;
  END ExtractQuotedToken;


  PROCEDURE TokenExists() : BOOLEAN;
  BEGIN
    IF ExtractToken() THEN
      ReRequireToken;
      RETURN TRUE;
    END;
    RETURN FALSE;
  END TokenExists;


  PROCEDURE RequiredToken() : BOOLEAN;
  BEGIN
    RETURN ErrorCheck1( ExtractToken(), "Incomplete command; expected more");
  END RequiredToken;


  PROCEDURE KeepRequiredToken( VAR keptToken : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
    IF RequiredToken() THEN
      M2Strings.Assign( token, keptToken);
      RETURN TRUE;
    ELSE
      RETURN FALSE;
    END;
  END KeepRequiredToken;


  PROCEDURE ComputeVariable( VAR dataInfo : SmooArrays.ArrayInfo ) : BOOLEAN;
    VAR
      data : SmooArrays.DataArray;
  BEGIN
    RETURN SmooQualify.GetQualifiedData( token, TRUE, SmooFileDefs.NoFileDef,
                                         data, dataInfo);
  END ComputeVariable;


  PROCEDURE RealToken( VAR x : REAL) : BOOLEAN;
    VAR
      info   : SmooArrays.ArrayInfo;
  BEGIN
    IF PosUtils.IsAlphaChar( token[0]) THEN
      IF NOT ( ComputeVariable( info) AND
               ErrorCheckToken( info.dataKind = SmooArrays.NumericScalar,
                                "Variable is not a numeric scalar: ")
             )
      THEN
        RETURN FALSE;
      END;
      x := info.scalarValue;
      RETURN TRUE;
    ELSE
      RETURN ErrorCheckToken( Numbers2.IsNumeric(token) AND
                              StrConv.StrToReal( token, 0, x),
                              "Expected number or numeric variable; found: ");
    END;
  END RealToken;


  PROCEDURE RequiredReal( VAR x : REAL) : BOOLEAN;
  (* get real value of next token; return success/failure.  *)
  BEGIN
    RETURN RequiredToken() AND RealToken( x);
  END RequiredReal;

  PROCEDURE RequiredNonNeg( VAR x : REAL; name : ARRAY OF CHAR ) : BOOLEAN;
  BEGIN
    RETURN RequiredReal(x) AND ErrorCheck2( x >= 0.0, name,
                                            " must not be negative")
  END RequiredNonNeg;



  PROCEDURE RequiredCardinal( VAR n : CARDINAL) : BOOLEAN;
    (* get cardinal value of next token; return success/failure.  *)
    VAR
      x : REAL;
  BEGIN
    IF RequiredNonNeg( x, "Number") THEN
      IF ErrorCheckToken( x < MaxCardFloat,
                          "Very large number is not allowed: ")
      THEN
        n := TRUNC( x + 0.5);
        RETURN TRUE;
      END;
    END;
    RETURN FALSE;
  END RequiredCardinal;


  PROCEDURE RequiredCardinalNZ( VAR n : CARDINAL) : BOOLEAN;
    (* get cardinal value of next token; return success/failure.  *)
  BEGIN
    RETURN
      RequiredCardinal( n) AND
      ErrorCheckToken( n # 0, "Zero value is not allowed: ");
  END RequiredCardinalNZ;


  PROCEDURE OptionalCardinalNZ( VAR nn : CARDINAL; default : CARDINAL
                              ) : BOOLEAN;
    (* If anything left, next token must be cardinal. Else use default value.
      Returns false only if a token exists which is not a cardinal.
    *)
  BEGIN
    nn := default;
    RETURN NOT TokenExists() OR RequiredCardinalNZ( nn);
  END OptionalCardinalNZ;


  PROCEDURE TokenMatches( string : ARRAY OF CHAR) : BOOLEAN;
    (* checks if token matches string. *)
  BEGIN
    RETURN PosUtils.EqualVal(string, token);
  END TokenMatches;


  PROCEDURE RequiredLiteral( string : ARRAY OF CHAR) : BOOLEAN;
    (* next token is required to be equal to string. *)
    (* Note - string should already be upper case. *)
    VAR
      msg : ARRAY [0..50] OF CHAR;
  BEGIN
    IF NOT ( ExtractToken() AND TokenMatches( string)) THEN
      M2Strings.Concat('Did not find "',string, msg);
      PassError.MessageBox2(msg,  '" as required.');
      RETURN FALSE;
    END;
    RETURN TRUE;
  END RequiredLiteral;



  PROCEDURE RequiredLiteralTO() : BOOLEAN;
  BEGIN
    RETURN RequiredLiteral("TO");
  END RequiredLiteralTO;


  PROCEDURE RequiredLiteralWITH() : BOOLEAN;
  BEGIN
    RETURN RequiredLiteral("WITH");
  END RequiredLiteralWITH;


  PROCEDURE RequiredFILE( VAR fileToken : TokenType) : BOOLEAN;
  BEGIN
    RETURN RequiredLiteral("FILE") AND KeepRequiredToken( fileToken);
  END RequiredFILE;


  PROCEDURE TokenBeginsOrIs( ch : CHAR) : BOOLEAN;
    (* Supports a character followed by a token, where the two may be
      concatenated into one token, or may be in separate tokens.
      If char is found, returns true, and the following (or remainder)
      token will be treated as the next token.
    *)
  BEGIN
    IF token[0] # ch THEN
      RETURN FALSE;
    END;
    IF token[1] # 0C THEN
      M2Strings.Delete(token, 0, 1);
      ReRequireToken;
    END;
    RETURN TRUE;
  END TokenBeginsOrIs;


  PROCEDURE LookupToken(VAR strong : BOOLEAN) : KindOfToken;
    VAR
      typeCode : SmooIdent.SmooTypeCode;
      erased   : BOOLEAN;
  BEGIN
    (* Note: "erased" is not returned to caller. It is the responsibility
       of the lower level routines to check whether an identifier
       has been erased (which is what flags indicates), and to
       return error values if needed, accordingly.
    *)
    typeCode := SmooIdent.SmoothLookupType( token, erased, strong);
    CASE typeCode OF
        SmooIdent.VarIDCode   : RETURN VarIDType;
      | SmooIdent.FileIDCode  : RETURN FileIDType;
      | SmooIdent.TransIDCode : RETURN TransformIDType
      | SmooIdent.GraphIDCode : RETURN GraphIDType;
      ELSE            RETURN VAL(KindOfToken, typeCode);
    END;
  END LookupToken;


  PROCEDURE Replace( VAR destName : ARRAY OF CHAR) : BOOLEAN;
    (* used in the equivalent expressions:
          REPLACE var.file WITH expression
          var.file := expression
       destName holds "var.file".
       CommandString holds the expression.
    *)
    VAR
      varname : TokenType;
      varInfo : SmooVariables.VariableInfo;
      exact   : SmooQualify.ExactVariable;
      dumData : SmooArrays.DataArray;
      dumbool : BOOLEAN;
  BEGIN
    IF NOT SmooQualify.ParseQualifiedVar( destName, TRUE, exact.fileID,
                                          varname)
    THEN
      RETURN FALSE;
    END;
    IF SmooVariables.FindVariable( varname, exact.variID) THEN
      SmooVariables.GetVariableInfo( exact.variID, varInfo);
      CASE varInfo.kind OF
        SmooVariables.FormulaVar :
          SmooVariables.EraseVariableID( exact.variID);
          PassError.MessageBox2( varname,
        " is defined by a formula. You must erase it before you can replace it");
          RETURN FALSE;
      | SmooVariables.CharField,
        SmooVariables.NumberField :
          IF exact.fileID = SmooFileDefs.NoFileDef THEN
            IF exact.fileID = SmooFileDefs.NoFileDef THEN
              PassError.MessageBox2( "missing '.fileID' after ", varname);
              RETURN FALSE;
            END
          END;
      ELSE;
      END; (* case *)
    ELSE
      M2Strings.Assign( varname, varInfo.name);
      varInfo.kind := SmooVariables.ValueByFile;
      IF NOT SmooVariables.NewVariable( varInfo) THEN
        RETURN FALSE;
      END;
      dumbool := SmooVariables.FindVariable( varname, exact.variID);
    END;
    RETURN SmooFormulas.TransientFormula( exact.fileID, exact.variID,
                                          CommandString, dumData);
  END Replace;


  PROCEDURE AssignmentCommand() : BOOLEAN;
    (* first token in command was not a keyword, so it must be an *)
    (* assignment statement. Process the rest of the command thus. *)

    VAR
      saveFormula : ARRAY [0..MaxCommandLine] OF CHAR;
      assignedIdentifier : SmooIdent.IdentType;
      erased : BOOLEAN;


    MODULE GraphDef;
      (* Process a graph definition command. *)
      (* Format of graph definition is: *)
      (* nnn = GRAPH  v1 v2.. FROM f1 f2..
              [ WITH [NONE] t1 t2..]
              [VERTICAL]
              [OMIT var[(file)]]
              [MARK var[(file)]]
              [ORIGIN nn.nn]
      *)
      (* Note: until a graph is ERASEd, each graph command with the *)
      (* same name will add traces to the existing list. *)
      FROM GlobalFindProcs IMPORT
        VarList, FileList, TransList, MarkList, OmitList,
        FindVariable2, FindFile2, FindTransform2, FindMark2, FindOmit2,
        MaxVars, MaxFiles, MaxTrans, MaxOmit, MaxMark;
      IMPORT ErrorCheck1, ErrorCheckToken, TokenMatches, ExtractToken, token,
             assignedIdentifier, ReRequireToken, RequiredNonNeg;
      IMPORT PassError;
      IMPORT SmooGraphs, SmooFileDefs, SmooTransforms, SmooVariables,
        SmooQualify;
      EXPORT GraphDefinition;

      TYPE                   (* for passing the procs as params *)
        FindProcType = PROCEDURE( ARRAY OF CHAR, CARDINAL) : BOOLEAN;



      PROCEDURE GraphDefinition() : BOOLEAN;
        VAR
          NumVars, NumFiles, NumTrans, NumOmit, NumMark : CARDINAL;
          v, f, t, vomit, vmark : CARDINAL;
          graf      : SmooGraphs.Graph;
          info      : SmooGraphs.TraceInfo;


        PROCEDURE Parse() : BOOLEAN;
          VAR
            another   : BOOLEAN;
            ok        : BOOLEAN;

          PROCEDURE ReadTokenList
                    (     description      : ARRAY OF CHAR;     (* in *)
                             maxCount         : CARDINAL;          (* in *)
                             findProc         : FindProcType;      (* in *)
                             VAR count            : CARDINAL           (* out *)
                    )                      : BOOLEAN;           (* success? *)
            (* read a list of tokens, until they change type. *)
          BEGIN
            count := 0;
            LOOP                 (* false loop; used to exit "repeat" *)
              REPEAT
                IF NOT ExtractToken() THEN
                  another := FALSE;
                  EXIT;
                END;
                INC(count);
                IF count > maxCount THEN
                  PassError.MessageBox2( "Graph command can't list so many ",
                                                 description);
                  RETURN FALSE;
                END;
              UNTIL  NOT findProc( token, count);
              DEC(count);
              another := TRUE;
              EXIT;
            END ; (* loop  *)
            IF count = 0 THEN
              PassError.MessageBox2( "Graph command incomplete; expected some ",
                                                 description);
              RETURN FALSE;
            END;
            RETURN TRUE;
          END ReadTokenList;


          PROCEDURE NextKeyword
                    (     keyword          : ARRAY OF CHAR; (* in *)
                          description      : ARRAY OF CHAR; (* in *)
                          maxCount         : CARDINAL;      (* in *)
                          findProc         : FindProcType;  (* in *)
                      VAR count            : CARDINAL       (* in/out *)
                    );
            (* If count is zero, requires that keyword be found.
               Sets "another" to false if no more to read or error.
            *)
          BEGIN
            IF NOT ok THEN
              RETURN;
            END;
            IF another AND TokenMatches( keyword) THEN
              IF NOT ReadTokenList( description, maxCount, findProc, count)
              THEN
                ok := FALSE;
                another := FALSE;
              END;
            ELSE
              IF count = 0 THEN
                PassError.MessageBox3( keyword,
                  " keyword is missing in GRAPH command. Instead, found: ",
                  token);
                ok := FALSE;
                another := FALSE;
              END;
            END;
          END NextKeyword;

          PROCEDURE BadKeyword;
          BEGIN
            PassError.MessageBox2(token,
                  " is not a GRAPH keyword, or is mis-placed");
          END BadKeyword;


          PROCEDURE NextOmitOrOnly() : BOOLEAN;
            (* return true if keyword has been processed or nothing to process. *)
          BEGIN
            IF another THEN
              IF    TokenMatches("OMIT") THEN
                info.useBool := SmooGraphs.OmitBool;
              ELSIF TokenMatches("OMITPLUS") THEN
                info.useBool := SmooGraphs.OmitBoolPlus;
              ELSIF TokenMatches("ONLY") THEN
                info.useBool := SmooGraphs.OnlyBool;
              ELSIF TokenMatches("ONLYPLUS") THEN
                info.useBool := SmooGraphs.OnlyBoolPlus;
              ELSE
                RETURN FALSE;
              END;
              IF  NOT (
                  ErrorCheck1( OmitList[1].variID = SmooVariables.NoVariable,
                               "Only 1 OMIT or ONLY keyword allowed")
                  AND
                  ReadTokenList( "omits or onlys", MaxOmit, FindOmit2, NumOmit)
                  )
              THEN
                ok := FALSE;
                another := FALSE;
              END;
            END;
            RETURN TRUE;
          END NextOmitOrOnly;


        BEGIN (* procedure Parse *)
          (* required components: name = GRAPH variables FROM files *)
          ok := SmooGraphs.GetOrCreateGraph( assignedIdentifier, graf);
          another := ok;
          NextKeyword("GRAPH",  "variables", MaxVars,  FindVariable2, NumVars);
          NextKeyword("FROM",   "files",     MaxFiles, FindFile2,     NumFiles);
          WHILE another DO
            IF TokenMatches("WITH") THEN
              IF NOT ErrorCheck1(
                      TransList[1] = SmooTransforms.NoTransform,
                      "Only 1 WITH keyword allowed")
              THEN
                RETURN FALSE;
              END;
              NextKeyword("WITH","transforms",MaxTrans,FindTransform2,NumTrans);
            ELSIF TokenMatches("MARK") THEN
              IF NOT ErrorCheck1(
                      MarkList[1].variID = SmooVariables.NoVariable,
                      "Only 1 MARK keyword allowed")
              THEN
                RETURN FALSE;
              END;
              NextKeyword("MARK", "marks",  MaxMark,  FindMark2,   NumMark);
            ELSIF NOT NextOmitOrOnly() THEN
              IF TokenMatches("VERTICAL") THEN
                info.connectVertically := TRUE;
              ELSIF TokenMatches("ORIGIN") THEN
                IF NOT RequiredNonNeg( info.origin, "Origin") THEN
                  RETURN FALSE;
                END;
              ELSE
                BadKeyword;
                RETURN FALSE;
              END;
              another := ExtractToken();
            END;
          END; (*while *)
          RETURN ok;
        END Parse;

        PROCEDURE FillInFile( VAR exact : SmooQualify.ExactVariable;
                              fileID : SmooFileDefs.FileDef);
        BEGIN
          IF exact.fileID = SmooFileDefs.NoFileDef THEN
            exact.fileID := fileID;
          END;
        END FillInFile;


      BEGIN (* procedure GraphDefinition *)
        (* set trace defaults: *)
        NumVars  := 0;
        NumFiles := 0;
        NumTrans := 1;
        NumMark  := 1;
        NumOmit  := 1;
        TransList[1] := SmooTransforms.NoTransform;
        MarkList[1].variID := SmooVariables.NoVariable;
        OmitList[1].variID := SmooVariables.NoVariable;
        info.useBool := SmooGraphs.IgnoreBool;
        info.connectVertically := FALSE;
        info.origin := 0.0;
        IF Parse() THEN
          FOR v := 1 TO NumVars        DO info.variID := VarList[v];
            FOR f := 1 TO NumFiles     DO info.fileID := FileList[f];
              FOR t := 1 TO NumTrans   DO info.trans  := TransList[t];
                FOR vomit := 1 TO NumOmit DO
                  info.boolData.var := OmitList[vomit];
                  FOR vmark := 1 TO NumMark DO
                    info.markData.var := MarkList[vmark];
                    FillInFile( info.markData.var, info.fileID);
                    FillInFile( info.boolData.var, info.fileID);
                    IF NOT SmooGraphs.AddTraceToGraph( graf, info) THEN
                      RETURN FALSE;      (* can't add trace *)
                    END ; (* if NOT *)
                  END ; (* for vmark *)
                END ; (* for vomit *)
              END ; (* for t *)
            END ; (* for f *)
          END ; (* for v *)
          RETURN TRUE;     (* all traces added. *)
        END ; (* if Parse *)
        RETURN FALSE;        (* error in command. *)
      END GraphDefinition;

    END GraphDef; (* module (has no body (initialization) *)


    PROCEDURE FileDefinition() : BOOLEAN;
      (* format of file definition is:
          xxxx = FILE name.ext [INTERVAL nnn.n]  [START n.nn] [WRITE]
        Where the interval spec is required for input .DBF files and for
        output files created from new, and the start time defaults to -1
        initially (which means that it can inherit the start time from
        another file; otherwise, the default will become 0.
      *)
      VAR
        fileInfo : SmooFileDefs.FileDefInfo;
    BEGIN
      M2Strings.Assign( assignedIdentifier, fileInfo.name);
      IF NOT KeepRequiredToken( fileInfo.filename) THEN
        RETURN FALSE;
      END;
      fileInfo.fileInterval := 0.0; (* if interval specified elsewhere. *)
      fileInfo.startTime := -1.0;  (* default *)
      fileInfo.writeable := FALSE;
      WHILE ExtractToken() DO
        IF TokenMatches("WRITE") THEN
          fileInfo.writeable := TRUE;
        ELSIF TokenMatches("START") THEN
          IF NOT RequiredNonNeg(fileInfo.startTime, "Start time") THEN
            RETURN FALSE;
          END;
        ELSIF NOT (
            ErrorCheckToken( TokenMatches("INTERVAL"),
            "Only 'write', 'interval n', or 'start n' can follow filename; found: ")
            AND RequiredReal(fileInfo.fileInterval)
            AND ErrorCheck1( fileInfo.fileInterval > 0.0,
                            "Interval must be positive")
            )
        THEN
          RETURN FALSE;
        END;
      END; (* while *)
      RETURN SmooFileDefs.NewFileDef( fileInfo);
    END FileDefinition;


    PROCEDURE FormulaDefinition() : BOOLEAN;
      (* Format of formula definition is:
          v1 = arithmetic expression...
      *)
    BEGIN
      RETURN
        SmooVariables.FormulaDefinition( assignedIdentifier, saveFormula);
    END FormulaDefinition;


    PROCEDURE FieldDefinition() : BOOLEAN;
      (* Format: varname = FIELD fieldname 0 TO highrange
         Or:     varname = FIELD fieldname
                    (numeric, with range from file)
         Or:     varname = FIELD fieldname CHAR [size]
      *)
      VAR
        fieldInfo : SmooVariables.VariableInfo;
    BEGIN
      IF NOT KeepRequiredToken(fieldInfo.FieldName) THEN RETURN FALSE; END;
      M2Strings.Assign( assignedIdentifier, fieldInfo.name);
      fieldInfo.kind := SmooVariables.NumberField;
      IF NOT ExtractToken() THEN
        fieldInfo.LoRange := 0.0;
        fieldInfo.HiRange := 0.0;
      ELSIF TokenMatches( "CHAR") THEN
        fieldInfo.kind := SmooVariables.CharField;
        IF NOT OptionalCardinalNZ( fieldInfo.CharSize, 1) THEN
          RETURN FALSE;
        END;
      ELSE
        ReRequireToken;
        IF NOT
          ErrorCheck1( RequiredReal( fieldInfo.LoRange) AND
                    (fieldInfo.LoRange = 0.0) AND
                    RequiredLiteralTO() AND
                    RequiredReal( fieldInfo.HiRange) AND
                    (fieldInfo.LoRange < fieldInfo.HiRange),
                    "Missing or invalid range in field definition")
        THEN
          RETURN FALSE;
        END ; (* if NOT *)
      END ; (* if NOT *)
      RETURN SmooVariables.NewVariable( fieldInfo);
    END FieldDefinition;


    PROCEDURE BandDefinition() : BOOLEAN;
      (* Format: varname = BAND name 3 DIGITS n1 TO n2
        Equivalent to:
          name+n1 = FIELD name+n1
          ...
          name+n2 = FIELD name+n2
          varname = name+n1 + ... + name+n2
        If succeeds, will have constructed saveFormula, and should be
        followed by call to FormulaDefinition().
      *)
      VAR
        varInfo   : SmooVariables.VariableInfo;
        fieldRoot : TokenType;
        numDigits, n1, n2, nn : CARDINAL;
        numString : ARRAY [0..5] OF CHAR;
        dumVari : SmooVariables.Variable;
    BEGIN
      IF NOT KeepRequiredToken(fieldRoot) THEN RETURN FALSE; END;
      varInfo.kind := SmooVariables.NumberField;
      varInfo.LoRange := 0.0;
      varInfo.HiRange := 0.0;
      saveFormula := "";
      IF NOT (
          RequiredCardinalNZ( numDigits) AND
          RequiredLiteral( "DIGITS") AND
          RequiredCardinal( n1) AND
          RequiredLiteralTO() AND
          RequiredCardinal( n2) AND
          ErrorCheck1( n1 <= n2, "field index numbers are out of order")
          )
      THEN
        RETURN FALSE;
      END;
      FOR nn := n1 TO n2 DO
        StrEdit2.CardinalToZeroStr( nn, numDigits, numString);
        M2Strings.Concat( fieldRoot, numString, varInfo.FieldName);
        M2Strings.Assign( varInfo.FieldName, varInfo.name);
        StrEdit.Append( saveFormula, varInfo.FieldName);
        IF nn < n2 THEN
          StrEdit.Append( saveFormula, "+");
        END;
        IF NOT (
          SmooVariables.FindVariable( varInfo.name, dumVari) OR
          SmooVariables.NewVariable( varInfo)
          )
        THEN
          RETURN FALSE;
        END;
      END;
      RETURN TRUE;
    END BandDefinition;


    PROCEDURE TransformDefinition() : BOOLEAN;
      (* Format of a transform definition is (on one line).
         identifier =
          TRANSFORM [REDUCE w f] [SMOOTH smoothstring]
         Square brackets are not typed; they enclose optional sections.
         w and f are the width and focus of the reduction; e.g. replace
          each 5 points by taking the mean of their median 3 points.
         The smooth string is described in SmooTransform
      *)
      VAR
        transformInfo : SmooTransforms.TransformInfo;
        transform : SmooTransforms.Transform;
    BEGIN
      LOOP
        WITH transformInfo DO
          M2Strings.Assign( assignedIdentifier, name);
          (* set defaults, which are no transforms: *)
          reduceWidth := 1;
          reduceFocus := 1;
          smooth := "";
          IF NOT ExtractToken() THEN EXIT; END;
          IF TokenMatches( "REDUCE") THEN
            IF NOT (RequiredCardinalNZ( reduceWidth) AND
                    RequiredCardinalNZ( reduceFocus))
            THEN PassError.MessageBox1("Did not find 2 values for REDUCE");
              RETURN FALSE;
            END;
            IF NOT ExtractToken() THEN EXIT; END;
          END ; (* if TokenMatches *)
          IF TokenMatches( "SMOOTH") THEN
            StripTrailingComment;
            M2Strings.Assign(CommandString, smooth);
            StrEdit.CAPstr(smooth);
            EXIT;
          END;
          PassError.MessageBox1("Unrecognized keyword in transform definition");
          RETURN FALSE;
        END ; (* with transformInfo *)
      END ; (* loop  *)
      RETURN SmooTransforms.NewTransform( transformInfo, transform);
    END TransformDefinition;


    VAR
      dumbool : BOOLEAN;
      tokenKind : KindOfToken;
      ok : BOOLEAN;
  BEGIN (* procedure AssignmentCommand *)
    CASE assignmentType  OF
      NoAssignment:
        PassError.MessageBox2( token,
        " is not a recognized smooth command. Perhaps '=' is missing after it");
        RETURN FALSE;
    | ReplaceAssignment:
        RETURN Replace( token);
    | WeakAssignment:
        IF strongIdent THEN
          (* this weak assignment cannot override the existing strong
            assignment of this identifier.
          *)
          RETURN TRUE;
        END;
    ELSE ;
    END; (* case *)
    M2Strings.Assign( token, assignedIdentifier);
    StrEdit.CutLeadingChars( SpaceChar, CommandString);
    M2Strings.Assign( CommandString, saveFormula);
    IF NOT RequiredToken() THEN
      RETURN FALSE;
    END;
    tokenKind := LookupToken(dumbool);
    CASE tokenKind OF
      (* Note - a reassignment on an erased identifier is legitimate *)
      (* as long as the type does not change thereby. *)
        FileKeyword :
          ok := FileDefinition();
      | FieldKeyword :
          ok := FieldDefinition();
      | BandKeyword :
          ok := BandDefinition() AND FormulaDefinition();
      | TransformKeyword :
          ok := TransformDefinition();
      | GraphKeyword :
          ok := GraphDefinition();
      ELSE
        ok := FormulaDefinition();
    END ; (* case *)
    IF ok AND (assignmentType = StrongAssignment) THEN
      SmooIdent.SetStrong( assignedIdentifier);
    END;
    RETURN ok;
  END AssignmentCommand;



  PROCEDURE LabelCommand() : BOOLEAN;
    (* Format is   LABEL identifier = label string
      where identifier is user-defined: file, var, graph, or transform id.
      Identifier may also be undefined: for use, e.g., as VARIABLE(FILE)
      Label is an arbitrary string that will be included on some output.

      Another supported form is Y(variable) = /aaa/b//cc/ddd/ etc
      where "/" is an arbitrary non-blank delimiter character, "aaa" is
      a string used to label 0 on the y-axis, "b" labels y=1, y=2 has
      no label, y=3 is labelled "cc", etc.
    *)

    VAR
      idName    : TokenType;
      dumbool : BOOLEAN;
  BEGIN
    IF NOT RequiredToken()  THEN
      RETURN FALSE;
    END;
    CASE LookupToken(dumbool) OF
        VarIDType, FileIDType, TransformIDType, GraphIDType, UndefinedWord : ;
      ELSE
        PassError.MessageBox1(
        "You cannot assign a label to a command or reserved word");
        RETURN FALSE;
    END;
    M2Strings.Assign( token, idName);
    IF NOT RequiredLiteral(EqualChar) THEN
      RETURN FALSE;
    END;
    RETURN SmooIdent.PutLabel( idName, CommandString);
  END LabelCommand;


  PROCEDURE EraseCommand();
    (* erase all possible identifiers on the rest of the line. *)
    VAR
      dumbool : BOOLEAN;
  BEGIN
    WHILE ExtractToken() DO
      CASE LookupToken(dumbool)  OF
        (* Note: all the following erases will accept (as no action) *)
        (* a command to erase an identifier that is already erased. *)
          FileIDType :
            SmooFileDefs.EraseFileDef( token);
        | VarIDType :
            SmooVariables.EraseVariable( token);
        | TransformIDType :
            SmooTransforms.EraseTransform( token);
        | GraphIDType :
            SmooGraphs.EraseGraph( token);
        | UndefinedWord : ;
(*            PassError.MessageBox2( token, " is undefined. Can't erase it");*)
        ELSE
            PassError.MessageBox2( token,
                                   " is a reserved keyword. Can't erase it");
      END ; (* case UserIDType *)
    END ; (* while ExtractToken *)
  END EraseCommand;


  PROCEDURE ClearCommand() : BOOLEAN;
  BEGIN
    IF ExtractToken() THEN
      IF TokenMatches("SCREEN") THEN
        SmooDraw.ClearScreen;
        dirtyScreen := TRUE;
        RETURN TRUE;
      ELSIF TokenMatches("ALL") THEN
        SmooIdent.ForgetAllUserIdents;
        RETURN TRUE;
      END;
    END;
    PassError.MessageBox1("CLEAR requires SCREEN or ALL");
    RETURN FALSE;
  END ClearCommand;



  PROCEDURE DisplayCommand() : BOOLEAN;
    (* Usage is "DISPLAY g1 [* xx.xx] [@ 0.xxx] ["kkk"] ... gn  [COMBINE]"
      The optional "* xxx.xxx" parameter specifies a starting scaling
      factor for this graph in this display.
      The optional "@ xxx.xxx" parameter specifies a relative size
      (between 0 and 1) for this graph in this display.
      The optional '"kkk"' parameter specifies display keystrokes that are to
      be applied to this window when it is initialized.
      These modifiers may be in any relative order.
    *)
    VAR
      scale, size : REAL;
      graphName : SmooIdent.IdentType;
      keystuff : TokenType;
      dumbool : BOOLEAN;

  BEGIN
    displayedSinceLastKeys := TRUE;
    SmooDisplay.NewDisplay();
    WHILE ExtractToken() DO
      M2Strings.Assign( token, graphName);
      scale := 1.0;          (* default scale *)
      size  := 0.0;          (* default size *)
      keystuff := "";
      LOOP
        IF ExtractToken() THEN
          IF TokenBeginsOrIs("*") THEN
            IF NOT RequiredReal(scale) THEN
              RETURN FALSE;
            END;
          ELSIF TokenBeginsOrIs("@") THEN
            IF NOT RequiredReal(size) THEN
              RETURN FALSE;
            END;
          ELSE
            ReRequireToken;
            IF NOT ExtractQuotedToken(keystuff) THEN
              EXIT;
            END;
          END;
        ELSE
          EXIT;
        END;
      END; (* loop  *)
      IF NOT SmooDisplay.AddGraphToDisplay( graphName, keystuff, scale, size)
      THEN
        RETURN FALSE
      END;
    END ; (* while ExtractToken *)
    dirtyScreen := TRUE;
    RETURN SmooDisplay.DisplayDisplay();
  END DisplayCommand;


  PROCEDURE TimeCommand() : BOOLEAN;
    (*  TIME low TO high BY tickinterval *)
    VAR
      x1, x2, int : REAL;
  BEGIN
    int := 0.0;              (* default *)
    RETURN
      (RequiredReal(x1) AND RequiredLiteralTO() AND RequiredReal(x2))
      AND
      (NOT TokenExists() OR (RequiredLiteral( "BY")  AND RequiredReal( int)))
      AND
      SmooDisplay.SetXRange( x1, x2, int);
  END TimeCommand;


  PROCEDURE MarkCommand() : BOOLEAN;
    (*    "MARK n1 TO n2"  *)
    VAR
      n1, n2 : CARDINAL;
  BEGIN
    RETURN
          RequiredCardinalNZ(n1)
      AND RequiredLiteralTO()
      AND RequiredCardinalNZ( n2)
      AND SmooDisplay.SetMarkLines( n1, n2);
  END MarkCommand;


  PROCEDURE DetectCommand() : BOOLEAN;
    (* Format is "DETECT variablename SMOOTHED PEAKS OVER nnn (units)" *)
    (*  or "DETECT variablename SMOOTHED PEAKS OFF" *)
    (* This identifies the specified variable as one in which gross *)
    (* peak detection will be performed before display of smoothed graph. *)
    (* All peaks and troughs will be detected whose vertical distance from *)
    (* preceding trough or peak is at least nnn user units. *)
    (* The second form of the command cancels peak detection. *)
    VAR
      varname     : TokenType;
      minimumPeak : REAL;
  BEGIN
    IF NOT
      (KeepRequiredToken(varname) AND
       RequiredLiteral( "SMOOTHED") AND RequiredLiteral("PEAKS") AND
       RequiredToken())
      THEN
        RETURN FALSE;
    END; (* if NOT *)
    IF TokenMatches("OVER") THEN
      RETURN RequiredReal( minimumPeak) AND
             SmooPeaks.SetPeakSize( varname, minimumPeak);
    END;
    ReRequireToken;
    RETURN RequiredLiteral("OFF") AND SmooPeaks.CancelPeakDetection( varname);
  END DetectCommand;



  PROCEDURE ParseTextOutCommand
            ( VAR graphname   : TokenType;       (* out *)
              VAR fileToken   : TokenType;       (* out *)
              VAR width, digs : CARDINAL         (* out *)
            )                 : BOOLEAN;         (* out; ok? *)
    (* Parses the common elements in Summarize and Export commands. *)

  BEGIN
    IF NOT (KeepRequiredToken(graphname) AND
            RequiredLiteralTO() AND KeepRequiredToken(fileToken))
    THEN
      RETURN FALSE;
    END;
    IF NOT (RequiredLiteral("WIDTH") AND
            RequiredCardinalNZ(width) AND RequiredCardinal(digs))
    THEN
      PassError.MessageBox1(
          "Missing or incomplete 'WIDTH ww d' specification after filename");
      RETURN FALSE;
    END;
    RETURN TRUE;
  END ParseTextOutCommand;


  PROCEDURE ExportCommand() : BOOLEAN;
    (* EXPORT graphname TO filename WIDTH ww dd
      Writes a text file containing, in 3 columns:
        - the (possibly reduced and transformed) unsmoothed data;
        - the smoothed data;
        - the residuals.
      The results are appended to the file.

      If there are multiple smoothed traces in the graph, each is appended
      to the file in turn (not usually convenient for external analysis.)
    *)
    VAR
      graphname     : TokenType;
      fileToken     : TokenType;
      width, digs   : CARDINAL;
  BEGIN
    IF NOT ParseTextOutCommand( graphname, fileToken, width, digs) THEN
      RETURN FALSE;
    END;
    RETURN SmooExport.ExportSmoothedData( graphname, fileToken, width, digs);
  END ExportCommand;


  PROCEDURE SummarizeCommand() : BOOLEAN;
    (* SUMMARIZE graphname TO filename WIDTH 10 2 [TIMECODE var] *)
    (* Measures all peaks and troughs for all variables in the *)
    (* specified graph for which peak detection has been defined. *)
    (* The results are appended to the file. *)
    VAR
      graphname     : TokenType;
      fileToken     : TokenType;
      timeCodeVarName : TokenType;
      headings      : BOOLEAN;
      width, digs   : CARDINAL;
  BEGIN
    IF NOT ParseTextOutCommand( graphname, fileToken, width, digs) THEN
      RETURN FALSE;
    END;
    (* initialize optional parameters: *)
    timeCodeVarName := "";
    headings := TRUE;        (* for now, always true; not an option! *)
    IF ExtractToken() AND TokenMatches("TIMECODE") AND
       NOT KeepRequiredToken( timeCodeVarName)
    THEN
      RETURN FALSE;
    END;
    RETURN SmooPeaks.SummarizePeaks( graphname, fileToken, timeCodeVarName,
                                     width, digs, headings);
  END SummarizeCommand;



  PROCEDURE VerticalCommand() : BOOLEAN;
    (* change the formatting of vertical numeric labels in the display. *)
    (* Format: VERTICAL NUMBERING [NONE FEW SOME MANY] [WIDTH 4] *)
    VAR
      spacing : TokenType;
      width   : CARDINAL;
  BEGIN
    width   := 0;
    IF NOT ( RequiredLiteral("NUMBERING") AND RequiredToken() )THEN
      RETURN FALSE;
    END;

    IF TokenMatches("WIDTH") THEN
      ReRequireToken;
      spacing := "";
    ELSE
      (* let low level module validate spacing qualifier: *)
      spacing := token;
    END;
    IF ExtractToken() THEN
      ReRequireToken;
      IF NOT ( RequiredLiteral("WIDTH") AND RequiredCardinalNZ(width) ) THEN
        RETURN FALSE;
      END;
    END;
    RETURN SmooDisplay.SetYNumericLabels(width, spacing);
  END VerticalCommand;



  PROCEDURE DeleteCommand() : BOOLEAN;
    (* format: DELETE FILE name1 [name2 ...] *)
    VAR
      erms : StringIO.ErrorMessage;
      fileID : SmooFileDefs.FileDef;
      fileInfo : SmooFileDefs.FileDefInfo;
      fExt : ARRAY [0..3] OF CHAR;
      fileToken : TokenType;
  BEGIN
    IF NOT RequiredFILE(token) THEN
      RETURN FALSE;
    END;
    REPEAT
      IF SmooFileDefs.FindFileDef( token, fileID) THEN
        SmooFileDefs.GetFileDefInfo( fileID, fileInfo);
        IF NOT fileInfo.writeable THEN
          PassError.MessageBox2( token,
                                 " was not defined with WRITE permission");
          RETURN FALSE;
        END;
        token := fileInfo.filename;
      ELSE
        Environ2.GetExtension( token, fExt );
        IF PosUtils.EqualVal(fExt, "SMD") OR PosUtils.EqualVal(fExt, "DBF")
        THEN
          PassError.MessageBox2( token,
 " error: you may not delete .DBF & .SMD files by filename, only by file ID");
          RETURN FALSE;
        END;
      END;
      erms := Drectory.DeleteFile( token);
      IF (erms # StringIO.NoError) AND (erms # StringIO.FileNotFound) THEN
        PassError.ShowDosError("Could not delete file ", token, erms);
        RETURN FALSE;
      END;
    UNTIL NOT ExtractToken();
    RETURN TRUE;
  END DeleteCommand;


  PROCEDURE FileErrCheck
            ( erms           : StringIO.ErrorMessage;
              str1, str2     : ARRAY OF CHAR
            )                : BOOLEAN;
  BEGIN
    IF erms # StringIO.NoError THEN
      PassError.ShowDosError( str1, str2, erms);
      RETURN FALSE;
    END;
    RETURN TRUE;
  END FileErrCheck;


  PROCEDURE CopyCommand() : BOOLEAN;
    (* format: COPY FILE name1 name2 *)
    VAR
      filename1 : TokenType;
      fileHandle : CARDINAL;
      erms : StringIO.ErrorMessage;
      ok : BOOLEAN;
  BEGIN
    fileHandle := 0;
    ok := RequiredFILE( filename1) AND RequiredToken()
      AND FileErrCheck( FileIO.OpenFile( fileHandle, filename1),
                        "Could not open copy source file ", filename1)
      AND FileErrCheck( Drectory.CopyFile( fileHandle, token),
                        "Could not copy to destination file ", token);
    IF fileHandle # 0 THEN
      erms := FileIO.CloseHandle( fileHandle);
    END;
    RETURN ok;
  END CopyCommand;


  PROCEDURE RenameCommand() : BOOLEAN;
    (* format: RENAME FILE name1 name2 *)
    VAR
      filename1 : TokenType;
  BEGIN
    RETURN RequiredFILE( filename1) AND RequiredToken()
      AND FileErrCheck( Drectory.RenameFile( filename1, token),
                        "Could not rename file ", filename1);
  END RenameCommand;


  PROCEDURE KeysCommand() : BOOLEAN;
  BEGIN
    StripTrailingComment;
    IF PosUtils.IsBlank( CommandString) THEN
      KeyStuff.Clear;
    ELSE
      IF displayedSinceLastKeys THEN
        KeyStuff.Clear;
      END;
      displayedSinceLastKeys := FALSE;
      IF NOT KeyStuff.AppendCoded( CommandString) THEN
        PassError.MessageBox3( 'Error at "KEYS ', CommandString, '"');
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END KeysCommand;



  PROCEDURE TestCommand( alwaysShow : BOOLEAN) : BOOLEAN;
    (* Syntax:  [TEST | SHOW] formula
      Computes the formula. All variables in the formula must have
      explicit file specifiers.
      Returns false if any error in specification or evaluation.
      For TEST command, shows the value & returns false, if zero or blank.
      For SHOW command, always shows the value and returns true.

      For multiple indices in TEST command, shows all values beginning
      with the first non-zero (or blank).
    *)
    CONST
      RealWidth = 12;                  (* must not be greater than 20 *)
      ValueWidth = SmooVariables.MaxCharSize;
      AssertTest = 1 DIV ORD(ValueWidth >= RealWidth); (****)

      RealDec   = RealWidth-2;         (* must not be greater than Width-2 *)
      CardWidth = 5;
      MaxManyLen= 200;
      LogE = 0.434294481;
      MaxCardInv      = 1.0/65535.0;
      MaxCardInvRound = 1.0/65534.5;
    VAR
      dataArray : SmooArrays.DataArray;
      arrayInfo : SmooArrays.ArrayInfo;
      index     : CARDINAL;
      oneNum    : CARDINAL;
      oneValue  : ARRAY [0..ValueWidth] OF CHAR;
      manyValues: ARRAY [0..MaxManyLen] OF CHAR;
      manyLen, oneLen : CARDINAL;
      dataPtr   : SmooArrays.ArrayDataPointer;
      show, firstShow : BOOLEAN;
      j         : CARDINAL;
      chtemp    : CHAR;
      multiplier : REAL;
      decimals  : INTEGER;
      dumbool : BOOLEAN;

    PROCEDURE ProcessReal( xx : REAL; decimals : CARDINAL);
    BEGIN
      Numbers2.RealToStr( xx, decimals, RealWidth, TRUE, oneValue);
      StrEdit.CrunchBlanks( oneValue);
      StrEdit.CutTrailingChars( "0", oneValue);
      StrEdit.CutTrailingChars( ".", oneValue);
    END ProcessReal;

    PROCEDURE InitManyString;
      VAR
        indexStr : ARRAY [0..CardWidth] OF CHAR;
    BEGIN
      StrConv.CardinalToStr( index, 1, indexStr);
      StrEdit2.Concat4( CommandString, "[", indexStr, "] =", manyValues);
      manyLen := M2Strings.Length( manyValues);
    END InitManyString;

  BEGIN (* procedure TestCommand *)
    IF NOT SmooFormulas.TransientFormula( SmooFileDefs.NoFileDef,
                                          SmooVariables.NoVariable,
                                          CommandString, dataArray)
    THEN
      RETURN FALSE;
    END;

    SmooArrays.GetArrayInfo( dataArray, arrayInfo);

    show  := alwaysShow;
    CASE arrayInfo.dataKind OF
    SmooArrays.NumericScalar:
      show := show OR (arrayInfo.scalarValue = 0.0);
      IF show THEN
        ProcessReal( arrayInfo.scalarValue, RealDec);
        PassError.MessageBox3( CommandString, " = ", oneValue);
      END;
    |
    SmooArrays.CharScalar,
    SmooArrays.LongCharScalar:
      SmooArrays.GetLongString( dataArray, oneValue);
      show := show OR PosUtils.IsBlank(oneValue);
      IF show THEN
        StrEdit.ReplaceStr( SpaceChar, ReplaceSpaceChar, oneValue);
        PassError.MessageBox3( CommandString, " = ", oneValue);
      END;
    ELSE
      (* array, either numeric or character *)
      firstShow := TRUE;
      SmooArrays.GetArrayPointer( dataArray, dataPtr, SmooArrays.Lock);
      IF arrayInfo.dataKind IN SmooArrays.NumericKinds THEN
        (**** Assuming LoRange = 0.0. *)
        multiplier := arrayInfo.HiRange * MaxCardInv;
        (* The number of decimals that we need is
            -entier(log(range/(maxcard-.5)))
          because: suppose that range = maxcard-.5. The formula evaluates to 0.
          This is correct, because every integer will map to itself, up to
          maxcard which will map to maxcard-.5 which rounds to maxcard.
          Therefore no two distinct stored values can be confused, so there
          is no need to display any decimal points. If range is a little larger,
          the number of decimals doesn't change. But if it is at all smaller,
          then maxcard will map to less than maxcard, so some two stored values
          will round to the same integer, so we need one decimal place.
        *)
        decimals := -MathLib0.entier(
                             MathLib0.ln(arrayInfo.HiRange * MaxCardInvRound) *
                             LogE);
        IF decimals < 0 THEN
          decimals := 0;
        ELSIF decimals > RealDec THEN
          decimals := RealDec;
        END;
      END; (* if arrayInfo.kind *)
      index := 0;
      LOOP
        INC( index);
        IF index > arrayInfo.nelems THEN
          IF show THEN
            PassError.MessageBox1( manyValues);
          END;
          EXIT;
        END;
        IF arrayInfo.dataKind = SmooArrays.NumericArray THEN
          oneNum := dataPtr.pcards^[index];
          show := show OR (oneNum = 0);
          IF show THEN
            ProcessReal( FLOAT(oneNum) * multiplier, decimals );
          END;
        ELSE
          (*  CharArray *)
          oneValue[0] := SingleQuote;
          FOR j:= 1 TO arrayInfo.charsPerElem DO
            chtemp := dataPtr.pchars^[(index-1)* arrayInfo.charsPerElem + j];
            IF chtemp = SpaceChar THEN
              chtemp := ReplaceSpaceChar;
            END;
            oneValue[j-1] := chtemp;
          END;
          oneValue[arrayInfo.charsPerElem] := 0C;
          show := show OR PosUtils.IsBlank( oneValue);
        END;
        IF show THEN
          IF firstShow THEN
            firstShow := FALSE;
            InitManyString;
          END;
          oneLen := M2Strings.Length( oneValue) + 1;
          IF manyLen + oneLen > MaxManyLen THEN
            IF NOT PassError.AskYesNo( manyValues, " Show more?") THEN
              EXIT;
            END;
            InitManyString;
          END;
          INC( manyLen, oneLen);
          StrEdit.Append( manyValues, SpaceChar);
          StrEdit.Append( manyValues, oneValue);
        END;
      END; (* loop  *)
      SmooArrays.ReleaseArrayData( dataArray, FALSE);
    END; (* case *)
    dumbool := SmooArrays.EraseInactiveTemp( dataArray, FALSE);
    RETURN alwaysShow OR NOT show; (* only false when a test showed *)
  END TestCommand;


  PROCEDURE ParseColor( VAR color : CARDINAL) : BOOLEAN;
    VAR
      cc : CHAR;
  BEGIN
    IF    TokenMatches("BLACK"   ) THEN cc := Colors.Black;
    ELSIF TokenMatches("BLUE"    ) THEN cc := Colors.Blue;
    ELSIF TokenMatches("GREEN"   ) THEN cc := Colors.Green;
    ELSIF TokenMatches("CYAN"    ) THEN cc := Colors.Cyan;
    ELSIF TokenMatches("RED"     ) THEN cc := Colors.Red;
    ELSIF TokenMatches("MAGENTA" ) THEN cc := Colors.Magenta;
    ELSIF TokenMatches("BROWN"   ) THEN cc := Colors.Brown;
    ELSIF TokenMatches("LGREY"   ) THEN cc := Colors.LightGrey;
    ELSIF TokenMatches("LGRAY"   ) THEN cc := Colors.LightGrey;

    ELSIF TokenMatches("GREY"    ) THEN cc := Colors.DarkGrey
    ELSIF TokenMatches("GRAY"    ) THEN cc := Colors.DarkGrey
    ELSIF TokenMatches("LBLUE"   ) THEN cc := Colors.LightBlue;
    ELSIF TokenMatches("LGREEN"  ) THEN cc := Colors.LightGreen;
    ELSIF TokenMatches("LCYAN"   ) THEN cc := Colors.LightCyan;
    ELSIF TokenMatches("LRED"    ) THEN cc := Colors.LightRed;
    ELSIF TokenMatches("LMAGENTA") THEN cc := Colors.LightMagenta;
    ELSIF TokenMatches("YELLOW"  ) THEN cc := Colors.Yellow;
    ELSIF TokenMatches("WHITE"   ) THEN cc := Colors.BrightWhite;
    ELSE
      color := 0;
      RETURN FALSE;
    END;
    color := ORD(cc);
    RETURN TRUE;
  END ParseColor;


  PROCEDURE SetColors() : BOOLEAN;
    (* Set the list of standard colors. *)
    (* Format: COLORS c1 c2 c3 .... *)
    (* where the c are color keywords. *)
    VAR
      dumbool : BOOLEAN;
      color   : CARDINAL;
  BEGIN
    dumbool := SmooDisplay.AddColor(-1);
    WHILE ExtractToken() DO
      IF NOT ParseColor(color) THEN
        PassError.MessageBox2(token, " is not a valid color");
        RETURN FALSE;
      END;
      dumbool := SmooDisplay.AddColor(color)
    END;
    RETURN TRUE;
  END SetColors;


  PROCEDURE CreateCommand() : BOOLEAN;
    (* Format: CREATE f1 WITH varn(12,3) varc(4) varn(5)...
      where f1 must be a dbf, and the vars must be field variable identifiers.
      Maybe safeguard against destroying old one.
    *)
    VAR
      fileID : SmooFileDefs.FileDef;
      varID  : SmooVariables.Variable;
      fieldCount, width, decimals : CARDINAL;

    PROCEDURE CancelFieldList() : BOOLEAN;
    BEGIN
      SmooDBCreate.Cancel;
      RETURN FALSE;
    END CancelFieldList;

  BEGIN
    StripTrailingComment;
    fieldCount := PosUtils.ByteCount( M2Strings.Length(CommandString), "(",
                                      SYSTEM.ADR(CommandString));
    IF NOT (    RequiredToken()
            AND ErrorCheckToken( SmooFileDefs.FindFileDef( token, fileID),
                                 "File ID required; found: ")
            AND RequiredLiteralWITH()
            AND SmooDBCreate.InitCreate( fileID, fieldCount)
           )
    THEN
      RETURN FALSE;
    END;
    SurroundWithSpaces("(");
    SurroundWithSpaces(")");
    SurroundWithSpaces(",");

    WHILE ExtractToken() DO
      decimals := 0;
      IF NOT (    ErrorCheckToken( SmooVariables.FindVariable( token, varID),
                                   "Variable ID is required; found: ")
              AND RequiredLiteral("(")
              AND RequiredCardinalNZ( width)
              AND RequiredToken()
             )
      THEN
        RETURN CancelFieldList();
      END;
      IF TokenMatches( ",") THEN
        IF NOT RequiredCardinal( decimals) THEN
          RETURN CancelFieldList();
        END;
      ELSE
        ReRequireToken();
      END;
      IF NOT (    RequiredLiteral(")")
              AND SmooDBCreate.AddField( varID, width, decimals)
             )
      THEN
        RETURN CancelFieldList();
      END;
    END ; (* while *)
    RETURN SmooDBCreate.Create();
  END CreateCommand;


  PROCEDURE ReplaceCommand() : BOOLEAN;
    (* Format: REPLACE var.f1 WITH expression
      If var is a field, then expression must match the type of var (num or
      char (of same length)). Does not save to file, just creates or replaces
      a data array, which it marks unsaved. User can then SAVE if desired.
    *)
    VAR
      destination : TokenType;
  BEGIN
    RETURN
      KeepRequiredToken(destination) AND
      RequiredLiteralWITH() AND
      Replace( destination);
  END ReplaceCommand;


  PROCEDURE ComputeCommand() : BOOLEAN;
    (* Format: COMPUTE  var1.f1  var2.f2  var3
      Calculates the value of each variable.
    *)
    VAR
      dataInfo    : SmooArrays.ArrayInfo;
  BEGIN
    WHILE ExtractToken() DO
      IF NOT ComputeVariable( dataInfo) THEN
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END ComputeCommand;


  PROCEDURE SaveCommand() : BOOLEAN;
    (* Format: SAVE f1 [TO f2] [count]
      If 'TO f2' is present:
        All unsaved fields in f1 are copied to f2.
      Otherwise:
        All changed fields in f1 are saved in f1.

      For SMD target file, "count" is not allowed.
      See SmooDbase.DbaseWrite for the effect of "count" on DBF target file.

      This command does not create any arrays of the form var.f2;
      If such arrays already exist, they will be ignored and unchanged.
      Otherwise, f2 must be explicitly read before such arrays will exist.
    *)
    VAR
      fileToken, fileToken2 : TokenType;
      count : CARDINAL;
  BEGIN
    IF KeepRequiredToken(fileToken) THEN
      fileToken2 := fileToken;
      count := 0;
      IF ExtractToken() THEN
        IF TokenMatches("TO") THEN
          IF NOT KeepRequiredToken(fileToken2) THEN
            RETURN FALSE;
          END;
        ELSE
          ReRequireToken;
        END;
        IF NOT OptionalCardinalNZ( count, 0) THEN
          RETURN FALSE;
        END;
      END;
      RETURN SmooFileDefs.SaveFileData( fileToken, fileToken2, count);
    END;
    RETURN FALSE;
  END SaveCommand;


  PROCEDURE ReadCommand() : BOOLEAN;
    VAR
      fileToken : TokenType;
      n1 : CARDINAL;
  BEGIN
    pirate := PassBegEnd.CheckForPirate();
    RETURN
      KeepRequiredToken(fileToken) AND
      OptionalCardinalNZ( n1, MAX(CARDINAL)) AND
      SmooFileDefs.ReadFileData( fileToken, n1, TRUE);
  END ReadCommand;


  PROCEDURE BrowseCommand() : BOOLEAN;
    VAR
      fileToken : TokenType;
  BEGIN
    IF RequiredFILE( fileToken) AND
       Browser.Browse( fileToken, BrowseHelpFrameName, Browser.NeedEnd)
    THEN
      dirtyScreen := TRUE;
      RETURN TRUE;
    END;
    RETURN FALSE;
  END BrowseCommand;


  PROCEDURE OpenCommand() : BOOLEAN;
    VAR
      fileToken : TokenType;
  BEGIN
    RETURN
      RequiredFILE( fileToken) AND
      SmoExecute.OpenCommandFile( fileToken);
  END OpenCommand;


  PROCEDURE ThicknessCommand() : BOOLEAN;
    (* Usage: PENWIDTH  pointThick  lineThick [ vertPoint [vertLine]]
    *)
    VAR
      n1, n2, n3, n4 : CARDINAL;
  BEGIN
    RETURN RequiredCardinalNZ( n1)     AND RequiredCardinalNZ( n2)     AND
           OptionalCardinalNZ( n3, n1) AND OptionalCardinalNZ( n4, n2) AND
           SmooDisplay.SetThickness(n1, n2, n3, n4);
  END ThicknessCommand;


  PROCEDURE BooleanControlClause
            (     yesVal, noVal  : ControlStateEnum;
                  name           : ARRAY OF CHAR;
              VAR sense          : BOOLEAN
            )                    : BOOLEAN;
    VAR
      dataArray : SmooArrays.DataArray;
      arrayInfo : SmooArrays.ArrayInfo;
      ok : BOOLEAN;
      dumbool : BOOLEAN;
  BEGIN
    IF SmooFormulas.TransientFormula( SmooFileDefs.NoFileDef,
                                      SmooVariables.NoVariable,
                                      CommandString, dataArray)
    THEN
      SmooArrays.GetArrayInfo( dataArray, arrayInfo);
      ok := arrayInfo.dataKind = SmooArrays.NumericScalar;
      IF ErrorCheck2( ok, name,
                      " condition must be a numeric scalar expression")
      THEN
        sense := arrayInfo.scalarValue # 0.0;
        IF sense THEN
          controlState := yesVal;
        ELSE
          controlState := noVal;
        END;
      END;
      dumbool := SmooArrays.EraseInactiveTemp( dataArray, FALSE);
      RETURN ok;
    END;
    RETURN FALSE;
  END BooleanControlClause;


  PROCEDURE IfClause() : BOOLEAN;
    VAR
      dumbool : BOOLEAN;
  BEGIN
    RETURN BooleanControlClause(IfBlock, IfSkipping, "IF", dumbool);
  END IfClause;


  PROCEDURE PushControl() : BOOLEAN;
  BEGIN
    IF controlStackIndex > MaxNest THEN
      PassError.MessageBox1("IF & CALL statements are nested too deeply");
      RETURN FALSE;
    END;
    controlStateStack[controlStackIndex] := controlState;
    INC(controlStackIndex);
    RETURN TRUE;
  END PushControl;


  PROCEDURE PopControl;
  BEGIN
    IF controlStackIndex = 0 THEN HALT END;
    DEC(controlStackIndex);
    controlState := controlStateStack[controlStackIndex];
  END PopControl;


  PROCEDURE IfCommand() : BOOLEAN;
  BEGIN
    IF NOT PushControl() THEN
      RETURN FALSE;
    END;
    IF controlState IN SkippingStates THEN
      (* This will skip all of this "if" statement while checking that any
        else and loop clauses are sequenced correctly.
      *)
      controlState := ElsifSkipping;
      RETURN TRUE;
    END;
    RETURN IfClause();
  END IfCommand;


  PROCEDURE ElseCommand() : BOOLEAN;
    (* state = ElsifSkipping after we have done the IF block, and have
      encountered an ELSE IF, so that another ELSE or ELSE IF would be ok.
      state = ElseSkipping is similar, after encountering an ELSE. No
      more ELSE is appropriate then.
    *)
    VAR
      more : BOOLEAN;
  BEGIN
    more := TokenExists();
    IF more AND NOT RequiredLiteral( "IF")  THEN
      RETURN FALSE;
    END;
    IF (controlState = IfBlock) OR (controlState = ElsifSkipping) THEN
      IF more THEN
        controlState := ElsifSkipping;
      ELSE
        controlState := ElseSkipping;
      END;
    ELSIF controlState = IfSkipping THEN
      IF more THEN
        RETURN IfClause();
      END;
      controlState := ElseBlock;
    ELSE
      PassError.MessageBox1( "An ELSE command is not appropriate here");
      RETURN FALSE;
    END;
    RETURN TRUE;
  END ElseCommand;


  PROCEDURE EndCommand() : BOOLEAN;

    PROCEDURE RequireMatching( lit : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      RETURN ErrorCheck2( ExtractToken() AND TokenMatches(lit),
                          "Expected END ", lit);
    END RequireMatching;

  BEGIN
    IF controlState IN WhileStates THEN
      IF NOT RequireMatching("WHILE") THEN
        RETURN FALSE;
      END;
      IF controlState = WhileBlock THEN
        commandType := ContinueWhileResult;
      END;
    ELSIF controlState IN IfStates THEN
      IF NOT RequireMatching("IF") THEN
        RETURN FALSE;
      END;
    ELSE
      PassError.MessageBox1("No IF or WHILE is active here");
      RETURN FALSE;
    END;
    PopControl;
    RETURN TRUE;
  END EndCommand;


  PROCEDURE CallCommand() : BOOLEAN;
  BEGIN
    IF NOT PushControl() THEN
      RETURN FALSE;
    END;
    controlState := TopState;
    commandType  := CallResult;
    RETURN TRUE;
  END CallCommand;


  PROCEDURE ReturnCommand;
  BEGIN
    WHILE controlState # TopState DO
      PopControl;
    END;
    IF controlStackIndex # 0 THEN
      PopControl;
    END;
    commandType  := ReturnResult;
  END ReturnCommand;


  PROCEDURE WhileCommand() : BOOLEAN;
    (* Each iteration of a while command is a new event. If false, we don't
      notify the command sequencer; just wait for the matching END WHILE,
      at which point we'll forget all about it.
      If true, the command sequencer is notified (to remember this line)
      and we proceed until the END WHILE, at which time we notify the
      command sequencer to take us back to the top.
    *)
    VAR
      sense : BOOLEAN;
  BEGIN
    IF NOT PushControl() THEN
      RETURN FALSE;
    END;
    IF controlState IN SkippingStates THEN
      controlState := WhileSkipping;
      RETURN TRUE;
    END;
    IF BooleanControlClause(WhileBlock, WhileSkipping, "WHILE", sense) THEN
      IF sense THEN
        commandType  := WhileResult;
      END;
      RETURN TRUE;
    END;
    RETURN FALSE;
  END WhileCommand;


  PROCEDURE DefaultCommand() : BOOLEAN;
  BEGIN
    commandType  := DefaultCallResult;
    RETURN RequiredLiteral("CALL");
  END DefaultCommand;


  PROCEDURE StopCommand;
  BEGIN
    IF NOT PosUtils.IsBlank(CommandString) THEN
      PassError.MessageBox1(CommandString);
    END;
    commandType  := StopResult;
  END StopCommand;

BEGIN (* procedure ExecuteCommand *)
  CheckForAssignment;
  TokenReuse := FALSE;
  commandType := NormalResult;         (* default. *)

  IF pirate THEN PassError.Corruption END;
  IF NOT ExtractToken() THEN
    RETURN TRUE;
  END;
  commandEnum := LookupToken(strongIdent);

  IF NOT oneShot AND (controlState IN SkippingStates) THEN
    (* ignore all except control commands. *)
    CASE commandEnum OF
        IfKeyword, ElseKeyword, EndKeyword, WhileKeyword : ; (* process below *)
    ELSE RETURN TRUE;
    END;
  END;

  CASE commandEnum OF
      UndefinedWord, FileIDType, TransformIDType, VarIDType, GraphIDType :
        RETURN AssignmentCommand();
    | BeepKeyword      : Speaker.Noise( Speaker.Warble, Speaker.Normal,
                                        Speaker.Medium)
    | BrowseKeyword    : RETURN BrowseCommand();
    | ClearKeyword     : RETURN ClearCommand();
    | CallKeyword      : RETURN CallCommand();
    | CloseKeyword     : RETURN RequiredToken() AND
                                SmooFileDefs.CloseFile( token);
    | ColorsKeyword    : RETURN SetColors();
    | ComputeKeyword   : RETURN ComputeCommand();
    | CopyKeyword      : RETURN CopyCommand();
    | CreateKeyword    : RETURN CreateCommand();
    | DefaultKeyword   : RETURN DefaultCommand();
    | DeleteKeyword    : RETURN DeleteCommand();
    | DetectKeyword    : RETURN DetectCommand();
    | DisplayKeyword   : RETURN DisplayCommand();
    | ElseKeyword      : RETURN ElseCommand();
    | EndKeyword       : RETURN EndCommand();
    | EraseKeyword     : EraseCommand;
    | ExportKeyword    : RETURN ExportCommand();
    | IfKeyword        : RETURN IfCommand();
    | KeysKeyword      : RETURN KeysCommand();
    | LabelKeyword     : RETURN LabelCommand();
    | MarkKeyword      : RETURN MarkCommand();
    | MessageKeyword   : PassError.MessageBox1(CommandString);
    | OpenKeyword      : RETURN OpenCommand();
    | ReadKeyword      : RETURN ReadCommand();
    | RenameKeyword    : RETURN RenameCommand();
    | ReplaceKeyword   : RETURN ReplaceCommand();
    | ReturnKeyword    : ReturnCommand;
    | SaveKeyword      : RETURN SaveCommand();
    | ShowKeyword      : RETURN TestCommand(TRUE);
    | StopKeyword      : StopCommand;
    | SummarizeKeyword : RETURN SummarizeCommand();
    | TestKeyword      : RETURN TestCommand(FALSE);
    | ThicknessKeyword : RETURN ThicknessCommand();
    | TimeKeyword      : RETURN TimeCommand();
    | TitleKeyword     : SmooDisplay.SetTitle(CommandString);
    | VerticalKeyword  : RETURN VerticalCommand();
    | WhileKeyword     : RETURN WhileCommand();
    ELSE
      PassError.MessageBox3( "'", token, "' is a reserved word");
      RETURN FALSE;
  END ; (* case *)
  RETURN TRUE;
END ExecuteCommand;


BEGIN (* module	*)
  pirate := FALSE;
  displayedSinceLastKeys := TRUE;
  ResetControlState;
  (* Reserved words which are not commands: *)
  ReserveKeyword( "BAND",       BandKeyword);
  ReserveKeyword( "FIELD",      FieldKeyword);
  ReserveKeyword( "FILE",       FileKeyword);
  ReserveKeyword( "GRAPH",      GraphKeyword);
  ReserveKeyword( "TRANSFORM",  TransformKeyword);

  ReserveKeyword( "FROM",       ReservedKeyword);
  ReserveKeyword( "NONE",       ReservedKeyword);
  ReserveKeyword( "PARAM",      ReservedKeyword);
  ReserveKeyword( "WITH",       ReservedKeyword);

  (* Reserved words which are commands: *)
  ReserveKeyword( "BEEP",       BeepKeyword);
  ReserveKeyword( "BROWSE",     BrowseKeyword);
  ReserveKeyword( "CALL",       CallKeyword);
  ReserveKeyword( "CLEAR",      ClearKeyword);
  ReserveKeyword( "CLOSE",      CloseKeyword);
  ReserveKeyword( "COLORS",     ColorsKeyword);
  ReserveKeyword( "COMPUTE",    ComputeKeyword);
  ReserveKeyword( "COPY",       CopyKeyword);
  ReserveKeyword( "CREATE",     CreateKeyword);
  ReserveKeyword( "DEFAULT",    DefaultKeyword);
  ReserveKeyword( "DELETE",     DeleteKeyword);
  ReserveKeyword( "DETECT",     DetectKeyword);
  ReserveKeyword( "DISPLAY",    DisplayKeyword);
  ReserveKeyword( "ERASE",      EraseKeyword);
  ReserveKeyword( "ELSE",       ElseKeyword);
  ReserveKeyword( "END",        EndKeyword);
  ReserveKeyword( "EXPORT",     ExportKeyword);
  ReserveKeyword( "IF",         IfKeyword);
  ReserveKeyword( "KEYS",       KeysKeyword);
  ReserveKeyword( "LABEL",      LabelKeyword);
  ReserveKeyword( "MARK",       MarkKeyword);
  ReserveKeyword( "MESSAGE",    MessageKeyword);
  ReserveKeyword( "OPEN",       OpenKeyword);
  ReserveKeyword( "READ",       ReadKeyword);
  ReserveKeyword( "RENAME",     RenameKeyword);
  ReserveKeyword( "RETURN",     ReturnKeyword);
  ReserveKeyword( "REPLACE",    ReplaceKeyword);
  ReserveKeyword( "SAVE",       SaveKeyword);
  ReserveKeyword( "SHOW",       ShowKeyword);
  ReserveKeyword( "STOP",       StopKeyword);
  ReserveKeyword( "SUMMARIZE",  SummarizeKeyword);
  ReserveKeyword( "PENWIDTH",   ThicknessKeyword);
  ReserveKeyword( "TEST",       TestKeyword);
  ReserveKeyword( "TIME",       TimeKeyword);
  ReserveKeyword( "TITLE",      TitleKeyword);
  ReserveKeyword( "VERTICAL",   VerticalKeyword);
  ReserveKeyword( "WHILE",      WhileKeyword);
END  SmooCommand. (* implementation module *)
(* CRC = 11992; 97 09 20 16 11 20 *)
