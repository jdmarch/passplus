IMPLEMENTATION MODULE SmoExecute;
(*
Copyright (c) Delta Software, 1994-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  August 2, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Smooth procs to execute one or more command lines.

Revision History:
  December 15, 1994 - new
  January 17-18, 1995 - add proc ExecuteRemainder.
    Support continuation when line ends in comma. (So must also check
    for comment when line begins with "(" or "COMMENT", usurping some
    functions of module SmooCommand.)
  January 30, 1995 - Cut leading and trailing blanks, NOT CrunchBlanks,
    because that can mess up a string literal including multiple blanks.
  February 4, 1995 - display each command as it is executed:
    on prompt line in graphics mode, or in PleaseWait box in text mode.
  March 17-18, 1996 - notify SmooCommand when execution flow is broken
    (purpose: IF command).
  March 18, 1996 - (done with above): support INCLUDE command.
  March 19, 1996 - improve handling of error in included file.
  March 24, 1996 - fix bug: stops processing include file at blank line.
  April 8-16, 1996 - change continuation character from comma to backslash.
    Add semicolon as comment character.
    Enhance Include command to support section names.
    Move large arrays out of the critical path for stack memory (i.e.
    nested Includes).
    Bug: Multiple nested buffers end up returning to wrong buffers; so
    use new SmooEditor.GotoHandle.
    Remove extra blanks between continuation lines.
    Adapt to possible error return from SmoSubst.SubstParameters.
    Default paths for include files, and if a file is in a buffer
    already, use that copy, not a new one.
  April 21-22, 1996 - support replacement command line parameters in
    INCLUDE statement, recursively. Add proc OpenCommandFile.
    Require double backslash, not single, for continuation.
  April 27-28, 1996 - support "HIDDEN" files, in which execution will
    not stop unless they were already in a buffer before execution.
    Support new "commandType" param returned by ExecuteCommand, so
    now support CALL (instead of INCLUDE; not expanded in false part
    of IF statement), RETURN, and REPEAT.
    Always NotifyExecutionBreak after error (so no possibility of
    continuing correctly in a nested IF).
  May 3-7, 1996 - support WHILE command (1 level) instead of REPEAT.
    Support DEFAULT CALL command (and * to invoke it)
    Never inherit param line from previous level of call (even if
    it's blank now).
    Fix bug from last week with implicit returns (never exited loop
    when section not found).
    Support 4 levels of nested WHILE within the same section.
    Support call [..] * to indicate parameters are inherited.
    Experiment: if param substitution error, change command to "STOP"
    so it can be bypassed if appropriate (e.g. in IF or WHILE).
  May 14, 1996 - adapt to change in ExecuteCommand params.
  August 2-3, 2008 - SmooEditor.GotoHandle no longer returns boolean.
   Fix old bug which could make wrong buffer current if read failed:
   in ReadCommandFile, if failure, return to buffer that had been current.
*)
IMPORT StrEdit, PosUtils, M2Strings;
IMPORT Break2, PassError, DTMonText, StrEdit2, OvlTermProc;
IMPORT PassTypes, SmooEditor, SmoSubst, SmooCommand, SmooDraw;

CONST
  CommentChar1 = "(";
  CommentChar2 = ";";
  CommentCommand = "COMMENT";
  ContinueChar = "\";  (* need 2 of these at EOL to continue. *)
  BlankChar    = " ";
  SectionDelimLeft = "[";
  SectionDelimRight = "]";
  DefaultCallString = "*";
  InheritParamString = "*";
  MaxLoopDepth = 4;

TYPE
  ExecMode = ( XLine, XBlock, XRemainder, XAll, XCallFile, XCallSection);
  HideStatus = (MustHide, MayHide, CanShow);
    (* the value MayHide can only be held briefly; see notes below. *)
  LoopLineStackType = ARRAY [0..MaxLoopDepth-1] OF CARDINAL;

VAR
  TheBuffers : SmooEditor.BuffersOpaque;
  NotifyDirtyProc : PROC;
  recentBufHandle : SmooEditor.BufferHandle;
  loopLineStack : LoopLineStackType;
  loopDepth : CARDINAL;
  expectedLine : CARDINAL;
  pCommand : POINTER TO ARRAY [0..SmooCommand.MaxCommandLine] OF CHAR;
  defaultCallFileName : PassTypes.LongFileName;
  callDepth : CARDINAL;


PROCEDURE Init
          ( Buffers          : SmooEditor.BuffersOpaque;
            NotifyDirty      : PROC
          );
  (* call after the Buffers have been initialized, to pass them in for
    later use by the other procs in this module. For reentrancy, would
    need to keep this as a param for all procs.
    Also inform what proc to call when screen has been dirtied by
    an execution.
  *)
BEGIN
  TheBuffers := Buffers;
  NotifyDirtyProc := NotifyDirty;
  recentBufHandle := 0;
  expectedLine    := 0;
  OvlTermProc.AllocateAuto( pCommand, SmooCommand.MaxCommandLine+1,
                            "Smooth command line");
END Init;


PROCEDURE ReadCommandFile
          ( VAR filename     : ARRAY OF CHAR;              (* in/out *)
            VAR prevHandle   : SmooEditor.BufferHandle;    (* out *)
            VAR alreadyOpen  : BOOLEAN                     (* out *)
          )                  : BOOLEAN;                    (* out: found? *)
  (* Local proc.
    If file can be opened, goes to the buffer (maybe alreadyOpen) containing it.
    Otherwise, returns false after returning to buffer that was current on entry.
  *)
BEGIN
  prevHandle := SmooEditor.GetBufferHandle(TheBuffers);
  StrEdit.CAPstr( filename);
  alreadyOpen := SmooEditor.GotoBufferName( TheBuffers, filename);
  IF NOT alreadyOpen THEN
    SmooEditor.OpenNewBuffer( TheBuffers);
    IF NOT SmooEditor.ReadBuffer( TheBuffers, filename) THEN
      (* ReadBuffer will kill buffer if it fails; we need to go back to where we started. *)
      GotoHandle(prevHandle);
      RETURN FALSE;
    END;
  END;
  RETURN TRUE;
END ReadCommandFile;


PROCEDURE GotoHandle( handle : SmooEditor.BufferHandle);
BEGIN
  SmooEditor.GotoHandle( TheBuffers, handle); (* aborts if handle not found. *)
END GotoHandle;


PROCEDURE MultipleExecute
          ( mode           : ExecMode;   (* in *)
            VAR hideStatus : HideStatus  (* in/out *)
          )                : BOOLEAN;    (* out - false if stopped *)
  (* local proc
    Executes, as a command, multiple lines.
    If XAll, executes every line in current buffer.
    If XRemainder, executes from current line to end of buffer.
    If XBlock, executes from current line to next blank line.
    If XLine, executes current line only.
    In the above cases, checks for continuity of command sequence.

    If XCallFile, executes the entire buffer, w/o continuity check.
    If XCallSection, searches for the section whose name is in
      pCommand^ (error if not found) and begins executing at the
      following line. No continuity check.

    Returns immediately if error or control-break or line begins with
      SectionDelimLeft.
    Leaves cursor on error line if any, else on next line.

    "hideStatus" need not be defined when called at the top level;
    in these cases, it will be set to CanShow when we enter this proc.

    In the nested cases (XCallSection/All): If it is CanShow or
    MustHide, it will not be changed. If it is MayHide, it will
    immediately (on the first line of the file, hence before any
    'call', and before returning) be set to MustHide or CanShow
    depending on whether or not the file is internally marked as HIDDEN.

    This value will be passed back to the caller (so the caller
    will know how to dispose of this buffer in case of error).
    It will also be used by any nested calls, (along with
    whether the nested call file was already open) to pass down
    to the next recursion of MultipleExecute.
  *)
  VAR
    bufHandleNow : SmooEditor.BufferHandle;
    lineNum, endLine : CARDINAL;
    commandType : SmooCommand.ResultType;
    continuing, ignoreBlank, screenIsDirty, ok : BOOLEAN;
    searchingForSection, passingBlank : BOOLEAN;
    firstSectionChar : CHAR;


  PROCEDURE ContinueError() : BOOLEAN;
  BEGIN
    IF continuing THEN
      ok := FALSE;
      PassError.MessageBox1( "Missing continuation line (following '\\')");
    END;
    RETURN continuing;
  END ContinueError;

  PROCEDURE StartsWithLiteral( VAR str : ARRAY OF CHAR;
                                   lit : ARRAY OF CHAR) : BOOLEAN;
    (* only call with an exact-length literal argument, so HIGH will work. *)
    VAR
      i : CARDINAL;
  BEGIN
    FOR i := 0 TO HIGH(lit) DO
      IF lit[i] # CAP(str[i]) THEN
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END StartsWithLiteral;

  TYPE
    ProcessLineStatus = (KeepGoing, FoundSectionLabel, CommandReady, AllDone);

  PROCEDURE ProcessLine() : ProcessLineStatus;
    VAR
      string : SmooEditor.EditLineType;
      lastPos : CARDINAL;

    PROCEDURE CommentLine() : BOOLEAN;
    BEGIN
      RETURN (string[0] = CommentChar1) OR
             (string[0] = CommentChar2) OR
             StartsWithLiteral( string, CommentCommand);
    END CommentLine;

  BEGIN (* procedure ProcessLine *)
    IF lineNum <= endLine THEN
      SmooEditor.GetBufferLine( TheBuffers, lineNum, string);
      StrEdit.CutLeadingChars( BlankChar, string);
      IF (lineNum = 1) AND (hideStatus = MayHide) THEN
        IF (string[0] = ";") AND PosUtils.Present( "*HIDDEN*", string) THEN
          hideStatus := MustHide;
        ELSE
          hideStatus := CanShow;
        END;
      END;
    ELSIF searchingForSection THEN
      PassError.MessageBox2( "Did not find section ", pCommand^);
      ok := FALSE;
      RETURN AllDone;
    ELSE
      (* EOF is treated like reaching a section delimiter. *)
      string := SectionDelimLeft;
    END;
    IF searchingForSection THEN
      (* We process "string" directly for 2 reasons. One is speed. The
        other is that pCommand^ still holds the label we are looking for,
        so we mustn't dirty it until we find the label.
      *)
      IF (string[0] = SectionDelimLeft) AND
         (CAP(string[1]) = firstSectionChar)
      THEN
        StrEdit.CutTrailingChars( BlankChar, string);
        StrEdit.CAPstr( string);
        IF PosUtils.Equal(string, pCommand^) THEN
          RETURN FoundSectionLabel;
        END;
      END;
      RETURN KeepGoing;
    END; (* if searchingForSection *)
    IF string[0] = SectionDelimLeft THEN
      IF ContinueError() THEN
        RETURN AllDone;
      END;
      string := "RETURN";  (* implicit return at section or EOF. *)
    END;
    StrEdit.CutTrailingChars( BlankChar, string);
    IF PosUtils.IsBlank( string) THEN
      IF ContinueError() THEN
        RETURN AllDone;
      END;
      IF NOT ignoreBlank THEN
        passingBlank := TRUE;
      END;
    ELSE
      IF passingBlank THEN
        (* we stop here, at first nonblank after a blank line *)
        RETURN AllDone;
      END;
      ignoreBlank := mode >= XRemainder;
      IF continuing OR NOT CommentLine() THEN
        lastPos := M2Strings.Length( string)-1;
        continuing := (lastPos > 1) AND
                       (string[lastPos] = ContinueChar) AND
                       (string[lastPos-1] = ContinueChar);
        IF continuing THEN
          string[lastPos-1] := 0C;
          StrEdit.CutTrailingChars( BlankChar, string);
          (* blank separates continuation lines: *)
          StrEdit.Append( string, BlankChar );
        END;
        IF M2Strings.Length( pCommand^) + M2Strings.Length( string) >
           SmooCommand.MaxCommandLine
        THEN
          PassError.MessageBox1("Command line is too long");
          ok := FALSE;
          RETURN AllDone;
        END;
        StrEdit.Append( pCommand^, string);
        IF NOT continuing THEN
          (* No more continuation lines; process the command. *)
          RETURN CommandReady;
        END;
      END; (* if continuing *)
    END; (* if PosUtils.IsBlank *)
    RETURN KeepGoing;
  END ProcessLine;


  PROCEDURE ProcessCall() : BOOLEAN;
    (* Called after initial "call" has been removed from command line.
      returns true if no error.
      Leaves new (i.e. not already opened) buffer opened iff:
        it reads ok but fails during execution, and is not marked hidden.
    *)
    VAR
      topHandle : SmooEditor.BufferHandle;
      saveLoopLines : LoopLineStackType;
      saveLoopDepth : CARDINAL;
      fileSpecified, sectionSpecified, newParams : BOOLEAN;
      alreadyOpened : BOOLEAN;         (* only defined if fileSpecified. *)
      hideStatus2 : HideStatus;
      ok2 : BOOLEAN;

    PROCEDURE Err;
    BEGIN
      PassError.MessageBox1(
        "Missing or incorrect filename or [section name]");
    END Err;

    PROCEDURE CallParsedOK() : BOOLEAN;
      VAR
        (* these large arrays are deliberately not on the stack of the
          recursive proc ProcessCall.
        *)
        filename : PassTypes.LongFileName;
        paramLine : ARRAY [0..SmooCommand.MaxCommandLine] OF CHAR;
        p1 : CARDINAL;

      PROCEDURE ExtractFilename() : BOOLEAN;
      BEGIN
        RETURN StrEdit2.ExtractToDelimiter( pCommand^, BlankChar, filename);
      END ExtractFilename;

      PROCEDURE CheckForSection;
      BEGIN
        StrEdit.CutLeadingChars( BlankChar, pCommand^);
        sectionSpecified := pCommand^[0] = SectionDelimLeft;
      END CheckForSection;

      PROCEDURE InsertIntoParamLine( str : ARRAY OF CHAR);
      BEGIN
        M2Strings.Insert( str, paramLine, 0);
      END InsertIntoParamLine;


    BEGIN (* procedure CallParsedOK *)
      CheckForSection;
      IF sectionSpecified THEN
        fileSpecified := FALSE;
        filename := "''";    (* empty, for insertion into paramLine *)
        alreadyOpened := TRUE;
      ELSIF NOT ExtractFilename() THEN
        Err;
        RETURN FALSE;
      ELSE
        fileSpecified := TRUE;
        IF PosUtils.EqualVal( filename, DefaultCallString) THEN
          IF defaultCallFileName[0] = 0C THEN
            PassError.MessageBox1("There is no DEFAULT CALL filename");
            RETURN FALSE;
          END;
          filename := defaultCallFileName;
        END;
        (* ensure that in case of nested error, top level buffer will be
          correctly positioned *)
        SmooEditor.CenterLine( TheBuffers, lineNum);
        IF NOT ReadCommandFile( filename, topHandle, alreadyOpened) THEN
          RETURN FALSE;
        END;
        CheckForSection;
      END;

      IF sectionSpecified THEN
        IF NOT PosUtils.PresentPos( SectionDelimRight, pCommand^, p1) THEN
          Err;
          RETURN FALSE;
        END;
        INC(p1);
        (* save the replacement parameter line if any *)
        M2Strings.Copy( pCommand^, p1, M2Strings.Length(pCommand^)-p1,
                        paramLine);
        pCommand^[p1] := 0C;         (* truncate after section name *)
        StrEdit.CAPstr( pCommand^);    (* section name *)
      ELSE
        M2Strings.Assign( pCommand^, paramLine);
      END;
      StrEdit.CutLeadingChars(BlankChar, paramLine);
      StrEdit.CutTrailingChars(BlankChar, paramLine);
      newParams := NOT PosUtils.EqualVal( paramLine, InheritParamString);
      IF newParams THEN
        (* create a bogus DOS command line, beginning w/filename. *)
        InsertIntoParamLine( " ");
        InsertIntoParamLine( filename);
        IF NOT SmoSubst.PushParamLine( paramLine) THEN
          RETURN FALSE;
        END;
      END;
      RETURN TRUE;
    END CallParsedOK;

  BEGIN (* procedure ProcessCall *)
    IF NOT CallParsedOK() THEN
      RETURN FALSE;
    END;
    (* hideStatus will have been resolved (in MultipleExecute)
      to either MustHide (which is hereditary) or CanShow (which is
      hereditary unless this new call file isn't yet open, in which
      case it is MayHide, until it learns what the file says about itself.)
      In can only be MayHide very briefly between here and processing
      the first line of the called file.
      If we're CanShow, then we will flip to MustHide in any generation
      in which the buffer's not opened and the file's marked HIDDEN.
      Once we're MustHide, then all our descendents will be too.
    *)
    IF hideStatus = MayHide THEN HALT END;  (* by the time we are processing a call, this would be resolved *)
    IF (hideStatus = CanShow) AND NOT alreadyOpened THEN
      (* Only in this case will we be influenced by a "HIDDEN" indicator *)
      hideStatus2 := MayHide;          (* briefly *)
    ELSE
      hideStatus2 := hideStatus;
    END;
    INC(callDepth);
    saveLoopLines := loopLineStack;
    saveLoopDepth := loopDepth;
    loopDepth := 0;
    IF sectionSpecified THEN
      ok2 := MultipleExecute( XCallSection, hideStatus2);
    ELSE
      ok2 := MultipleExecute( XCallFile, hideStatus2);
    END;
    loopDepth := saveLoopDepth;
    loopLineStack := saveLoopLines;
    DEC(callDepth);
    IF newParams THEN
      SmoSubst.PopParamLine;
    END;
    IF NOT ok2 AND (hideStatus2 = CanShow) THEN
      (* So that the call to CenterLine (when we leave the enclosing
        MultipleExecute) will keep us right here.
        Note that once we execute this line at one level, we will
        execute it again and again at each higher level, b/c ok2=FALSE
        will be passed up, and it's logically impossible to have
        MustHide at a high level and CanShow at a low level (b/c
        MustHide is always inherited, see notes above).
      *)
      lineNum := SmooEditor.CurrentLine( TheBuffers);
    ELSE
      IF NOT alreadyOpened THEN
        SmooEditor.KillBuffer( TheBuffers);
      END;
      IF fileSpecified THEN
        GotoHandle( topHandle);
      END;
    END;
    RETURN ok2;
  END ProcessCall;


  PROCEDURE DisplayCommandOnPromptLine;
    VAR
      promptLine : ARRAY [0..100] OF CHAR;
  BEGIN
    M2Strings.Concat( "Working... ", pCommand^, promptLine);
    IF SmooDraw.ReportGraphicMode() THEN
      DTMonText.PromptMessage( promptLine);
    ELSE
      PassError.PleaseWait1( promptLine);
    END;
  END DisplayCommandOnPromptLine;


BEGIN (* procedure MultipleExecute *)
  bufHandleNow := SmooEditor.GetBufferHandle(TheBuffers);
  lineNum := 1;
  searchingForSection := FALSE;
  IF mode = XCallSection THEN
    searchingForSection := TRUE;
    StrEdit.CAPstr( pCommand^);
    firstSectionChar := pCommand^[1];    (* for speed *)
  ELSIF mode # XCallFile THEN
    hideStatus := CanShow;
    callDepth := 0;
    IF mode = XAll THEN
      expectedLine := 0;
    ELSE
      lineNum := SmooEditor.CurrentLine( TheBuffers);
    END;
    IF (bufHandleNow # recentBufHandle) OR (expectedLine # lineNum) THEN
      SmooCommand.NotifyExecutionBreak;
      loopDepth := 0;
    END;
  END;
  endLine := SmooEditor.BufferLength( TheBuffers);
  Break2.BreakHasHappened := FALSE;

  ignoreBlank   := TRUE;       (* always ignore blank first lines. *)
  screenIsDirty := FALSE;
  ok            := TRUE;
  continuing    := FALSE;
  passingBlank  := FALSE;
  LOOP
    (* don't zap command if searching for section, b/c that's where name is. *)
    IF NOT continuing AND NOT searchingForSection THEN
      pCommand^ := "";
    END;
    CASE ProcessLine() OF
        KeepGoing: ;
      | AllDone :
          EXIT;
      | FoundSectionLabel :
          pCommand^ := "";
          searchingForSection := FALSE;
      | CommandReady :
          IF NOT SmoSubst.SubstParameters( pCommand^) THEN
            M2Strings.Insert( "STOP Substitution error: ", pCommand^, 0);
          END;
          DisplayCommandOnPromptLine;
          ok := SmooCommand.ExecuteCommand( pCommand^, FALSE, commandType,
                                       screenIsDirty);
          IF Break2.BreakHasHappened THEN
            PassError.MessageBox1(
            "Smooth command execution interrupted by Control-Break keystroke");
            ok := FALSE;
          END;
          IF ok THEN
            CASE commandType OF
              SmooCommand.NormalResult:
            | SmooCommand.StopResult: ok := FALSE;
            | SmooCommand.CallResult: ok := ProcessCall();
            | SmooCommand.ReturnResult: EXIT;
            | SmooCommand.WhileResult:
                IF loopDepth = MaxLoopDepth THEN
                  PassError.MessageBox1(
             "'WHILE' commands are nested too deeply within the same section");
                  ok := FALSE;
                ELSE
                  loopLineStack[loopDepth] := lineNum;
                  INC(loopDepth);
                END;
            | SmooCommand.ContinueWhileResult:
                DEC(loopDepth);
                lineNum := loopLineStack[loopDepth] - 1;
            | SmooCommand.DefaultCallResult:
                M2Strings.Assign( pCommand^, defaultCallFileName);
                StrEdit.CrunchBlanks( defaultCallFileName);
            END;
          END; (* if ok *)
          IF NOT ok THEN
            EXIT;                (* pointing to error line *)
          END;
          IF mode = XLine THEN
            passingBlank := TRUE;
          END;
    END; (* case *)
    INC(lineNum);
  END; (* loop  *)
  IF screenIsDirty THEN
    NotifyDirtyProc;
  END;
  SmooEditor.CenterLine( TheBuffers, lineNum);
  recentBufHandle := bufHandleNow;
  IF ok THEN
    expectedLine := lineNum;
  ELSE
    expectedLine := 0;
  END;
  RETURN ok;
END MultipleExecute;


PROCEDURE ExecuteCurrentLine;
  VAR
    dumStatus : HideStatus;
BEGIN
  IF MultipleExecute( XLine, dumStatus) THEN END;
END ExecuteCurrentLine;


PROCEDURE ExecuteBlock;
  VAR
    dumStatus : HideStatus;
BEGIN
  IF MultipleExecute( XBlock, dumStatus) THEN END;
END ExecuteBlock;


PROCEDURE ExecuteRemainder;
  VAR
    dumStatus : HideStatus;
BEGIN
  IF MultipleExecute( XRemainder, dumStatus) THEN END;
END ExecuteRemainder;


PROCEDURE ExecuteAll() : BOOLEAN;
  VAR
    dumStatus : HideStatus;
BEGIN
  RETURN MultipleExecute( XAll, dumStatus);
END ExecuteAll;


PROCEDURE OpenCommandFile( VAR filename : ARRAY OF CHAR) : BOOLEAN;
  (* opens a buffer containing the specified file but does not switch to it. *)
  VAR
    handleNow : SmooEditor.BufferHandle;
    alreadyOpened : BOOLEAN;
BEGIN
  IF ReadCommandFile( filename, handleNow, alreadyOpened) THEN
    GotoHandle( handleNow);
    RETURN TRUE;
  END;
  RETURN FALSE;
END OpenCommandFile;

BEGIN
  TheBuffers := SmooEditor.BuffersOpaque(NIL);
  NotifyDirtyProc := PROC(NIL);
END SmoExecute.
(* CRC = 49865;108 08 03 17 20 10 *)
