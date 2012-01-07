IMPLEMENTATION MODULE SmooFor1;
(*
Copyright (c) Delta Software, 1987-2002. All rights reserved.
System:     Smooth program.
Last Edit:  November 2, 2002
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  First half of implementation of SmooFormula.
  Formula creation, parsing, destruction.
  Defines types which are also used internally in calculation in SmooFormula.


Revision History:
  March 11-12, 1994 - extracted from SmooFormula. Fix bugs parsing string const.
    Fix bug at end of GetExp when ErrorOp.
  March 13, 1994 - add OpRange.
  December 1-3, 1994 - add OpSqrt, OpLog10, OpTime, OpSum, OpMean, OpAdev
  December 4-5, 1994 - Remove low and high params from proc NewFormula,
    and eliminate related range computation code, which has actually
    been obsolete since March. Move proc CheckSimStack into proc
    NewFormula to eliminate last remaining global variable, simStackSize
    (so now proc NewFormula is re-entrant FWIW).
    Rename OpRange to OpRangePend, and add OpIdentity.
    Use @RANGE function instead of $ range operator.
    For this, now have COS.stackDif to permit temporary unstacking of
    an operator. (Also new internal proc UnstackOperator).
    Support real numbers with E exponent or beginning with decimal point.
  January 16-17, 1995 - add OpSDev, OpCount, OpMedian. Rename OpAdev to OpADev.
  January 19-25, 1995 - add OpInterpol, OpTransform. Add
    new StepType SetTransform, and change proc GetVariable to
    GetVarOrTrans. OpResids not yet supported.
    Add new StepTypes FilePrefix, NullStep.
    Support operands of the form varID.fileID.
    Add OpReduce, OpRound, OpResize, OpInterval, OpGetRange.
    Change keyword from RANGE to SETRANGE.
    Add proc NameOfOperation.
  January 30-31, 1995 - add StringPrefix, SetLongString, MaxLongString
    to support longer string constants. Add OpElement, OpMin, OpMax.
  February 5, 1995 - make formula string a VAR param.
    In proc PeekAheadChar, use CAP, so caller need not CAPstr before calling.
    Add OpElements. Rename OpIndex to OpStringPos.
    Replace OpTime by OpTimeIndex.
    Check for circular variable dependency in NewFormula.
  December 14, 1995 - add OpOrCarry.
  December 15, 1995 - add OpSubString.
  February 15-March 14, 1996 - add OpConcat, OpStringLen, OpUpper, OpLower,
    OpConstant. Replace COS.stackDif with COS.nOperands.
    Add OpIF3 (internal use only), OpAny, OpAll.
    Permit underscores in single tokens.
    Bring in MaxFormulaSteps from .DEF file.
    Fix bug: crashes on double quotes or @ followed by non-alphanumeric;
    now call new proc MisplacedChar when this (or others) happens.
    Don't capitalize inside of quotes.
    Support OpErrPend
    Fix old bug: @setrange(@setrange(... was not being caught.
    Speed up proc FunctionCall by checking first letter of @name first.
    Permit @SR as alias for @SETRANGE.
  March 26-31, 1996 - OpMod, OpAppend.
    Remove old /WHOMP debugging switch, and edit comment.
  April 8-16, 1996 - OpParam. Allow semicolon to terminate a formula (to
    begin a comment). Remove non-essential spaces (and trailing comment) from
    formula text. New PFH shorthand for pFormula. Don't save formula text
    after parsing, and save formula steps in EMS not DOS memory.
    Support OpNeg, OpNumString, OpNum, OpAbort.
    Fix bug: didn't validate "(" after function name.
    Via kludge, support formula of the form: PARAM string literal.
    Allow empty string in formula.
    Replace local proc InNameSet with SmooIDent.ValidNameChar.
    LongString stored with MemHandle not with pointer.
    Make DisposeFormula check if it was already disposed. (b/c now a strict
    constant formula may be disposed after computation.)
    Rename SetConstant to SetRealConstant.
  April 18, 1996 - OpInfo. Change # params for OpParam from 2 to 3.
  April 26, 1996 - OpEval, OpType.
  April 30, 1996 - OpType has 2, not 1 param.
  May 5-10, 1996 - OpExists, OpCutRight, OpCutLeft.
    OpNum: 2 params, not 1. Export ResetNumberParse & IsPartOfSameNumber.
    OpInterpol: 3 params, not 2
  May 11, 1996 - OpSetInterval.
  May 20, 1996 - OpExtract.
  August 25-September 13, 1997 - OpStartTime, OpSetStartTime, OpForceStartTime,
    OpArray, OpForceInterval.
    Use new internal proc SetA to permit compiler to reuse function name
    strings (by removing the @ sign before each name in the proc call).
    New OpSetRangeMean, OpSetRangeMedian.
    Add 2nd parameter to ADEV.
 July 23, 1999 - fix bug; was crashing if misplaced comma in formula.
 November 2, 2002 - OpReplaceString
*)
IMPORT SYSTEM;
IMPORT M2Strings, StrConv, PosUtils, VStorage, LowLevel, StrEdit;
IMPORT PassError, StrEdit2;  (* JDM *)
IMPORT SmooVariables, SmooIdent, SmooTransforms, SmooFileDefs;

CONST
  VarFileSep = ".";
  SpaceChar  = " ";
  CommentChar = ";"; (* also in SmooCommand and SmooExecute *)
  (* Maximum number of components (operands or operators) in formula: *)
  MaxFormulaSteps = 100;
  PARAMconst = "PARAM ";
  PARAMsize  = 6;            (* including the space. *)

CONST
  (* used in GetExp; EndOp is also used in proc IsNotEnd. *)
  ErrorOp = 377C;
  EndOp   = 0C;
  LTEQ    = 1C;
  GTEQ    = 2C;

TYPE
  RealStateType = (RealStart, RealDecimal,RealStartExp, RealExponent);
  LongestOperand = LongString; (* Note: must hold at least ident.ident,
                                  as well as any string or parameter. *)

VAR
  realState : RealStateType;
  finalDestinationVar : SmooVariables.Variable;


PROCEDURE NameOfOperation( op : OperationType; VAR name : ARRAY OF CHAR);
  (* return the name of the operation (for use in messages) *)

  PROCEDURE Set( str : ARRAY OF CHAR);
  BEGIN
    M2Strings.Assign( str, name);
  END Set;

  PROCEDURE SetA( str : ARRAY OF CHAR);
  BEGIN
    M2Strings.Concat( "@", str, name);
  END SetA;

BEGIN
  CASE op OF
    OpAdd:      Set("+");  |
    OpSubtract,
    OpNeg:      Set("-");  |
    OpMultiply: Set("*");  |
    OpDivide:   Set("/");  |

    OpLT:       Set("<");  |
    OpLE:       Set("<="); |
    OpGT:       Set(">");  |
    OpGE:       Set(">="); |
    OpEQ:       Set("=");  |
    OpNE:       Set("#");  |

    OpAnd:      Set("&");  |
    OpOr:       Set("|");  |
    OpNot:      Set("~");  |

    OpADev:         SetA("ADEV");        |
    OpAbort:        SetA("ABORT");       |
    OpAll:          SetA("ALL");         |
    OpAny:          SetA("ANY");         |
    OpAppend:       SetA("APPEND");      |
    OpArray:        SetA("ARRAY");       |
    OpConcat:       SetA("CONCAT");      |
    OpConstant:     SetA("CONSTANT");    |
    OpCount:        SetA("COUNT");       |
    OpCutLeft:      SetA("CUTLEFT");     |
    OpCutRight:     SetA("CUTRIGHT");    |
    OpElement:      SetA("ELEMENT");     |
    OpElements:     SetA("ELEMENTS");    |
    OpErrPend:      SetA("ERR");         |
    OpEval:         SetA("EVAL");        |
    OpExists:       SetA("EXISTS");      |
    OpExtract:      SetA("EXTRACT");     |
    OpForceInterval:SetA("FORCEINTERVAL");|
    OpForceStartTime: SetA("FORCESTARTTIME");|
    OpGetRange:     SetA("RANGE");       |
    OpIF,
    OpIF3,
    OpIFNot:        SetA("IF");          |
    OpIdentity:     Set("");             |
    OpInfo:         SetA("INFO");        |
    OpInterpol:     SetA("INTERPOLATE"); |
    OpInterval:     SetA("INTERVAL");    |
    OpLog10:        SetA("LOG10");       |
    OpLower:        SetA("LOWER");       |
    OpMax:          SetA("MAX");         |
    OpMean:         SetA("MEAN");        |
    OpMedian:       SetA("MEDIAN");      |
    OpMin:          SetA("MIN");         |
    OpMod:          SetA("MOD");         |
    OpNum:          SetA("NUM");         |
    OpNumString:    SetA("NUMSTRING");   |
    OpOrCarry:      SetA("ORCARRY");     |
    OpParam:        SetA("PARAM");       |
    OpRangePend:    SetA("SETRANGE");    |
    OpReplaceString:SetA("REPLACE");      |
    OpReduce:       SetA("REDUCE");      |
    OpResids:       Set("?");            |
    OpResize:       SetA("RESIZE");      |
    OpRound:        SetA("ROUND");       |
    OpSDev:         SetA("SDEV");        |
    OpSetInterval:  SetA("SETINTERVAL")  |
    OpSetRangeMean: SetA("SETRANGEMEAN");|
    OpSetRangeMedian: SetA("SETRANGEMEDIAN");|
    OpSetStartTime: SetA("SETSTARTTIME");|
    OpSqrt:         SetA("SQRT");        |
    OpStartTime:    SetA("STARTTIME");   |
    OpStringLen:    SetA("STRINGLEN");   |
    OpStringPos:    SetA("STRINGPOS");   |
    OpSubString:    SetA("SUBSTRING");   |
    OpSum:          SetA("SUM");         |
    OpTimeIndex:    SetA("TIMEINDEX");   |
    OpTransform:    SetA("TRANSFORM");   |
    OpUpper:        SetA("UPPER");
  END;
END NameOfOperation;



PROCEDURE ConvertFormulaToPointer( form : SmooVariables.Formula) : PFormula;
BEGIN
  RETURN PFormula( form);    (**** Coercion *)
END ConvertFormulaToPointer;


PROCEDURE ConvertPointerToFormula( p : PFormula) : SmooVariables.Formula;
BEGIN
  RETURN SmooVariables.Formula( p);    (**** Coercion. *)
END ConvertPointerToFormula;


PROCEDURE ResetNumberParse;
  (* Call before first call to IsPartOfSameNumber. *)
BEGIN
  realState := RealStart;
END ResetNumberParse;


PROCEDURE IsPartOfSameNumber( c : CHAR) : BOOLEAN;
  (* This is to be called before StrConv.StringToReal.
     Here, we're just worried about isolating a numeric token; we
     are not trying to fully validate it. We don't want to grab too much,
     becaue if we do, StrConv won't flag an error, it will just
     ignore the tail. It also won't catch double decimal points.
     It will, however, flag error if token ends in E or E+ or E-,
     so we don't need to check for these.
     Does not support a leading sign.
  *)
  VAR
    ok : BOOLEAN;
BEGIN
  CASE c OF
      "0".."9":
        (* The only time a number changes the state is after an "E" *)
        IF realState # RealStartExp THEN
          RETURN TRUE;
        END;
        ok := TRUE;
        (* will increment to RealExponent *)
    | ".":
        ok := realState = RealStart;
        (* will increment to RealDecimal if ok *)
    | "E", "e":
        ok := realState < RealStartExp;
        realState := RealDecimal;
        (* will increment to RealStartExp if ok *)
    | "+","-":
        ok := realState = RealStartExp;
        (* will increment to RealExponent if ok *)
    ELSE
        ok := FALSE;
  END;
  IF ok THEN
    (* if we are here, then realState <= RealStartExp, so INC is fine: *)
    INC(realState);
  END;
  RETURN ok;
END IsPartOfSameNumber;


PROCEDURE IsPartOfVarOrTrans( c : CHAR) : BOOLEAN;
  (* Period is allowed to separate a variable and a filename specifier. *)
BEGIN
  RETURN SmooIdent.ValidNameChar(c) OR (c=VarFileSep);
END IsPartOfVarOrTrans;



PROCEDURE IsNotSingleQuote( ch : CHAR) : BOOLEAN;
BEGIN
  RETURN ch # "'";
END IsNotSingleQuote;


PROCEDURE IsNotDoubleQuote( ch : CHAR) : BOOLEAN;
BEGIN
  RETURN ch # '"';
END IsNotDoubleQuote;

PROCEDURE IsNotEnd( ch : CHAR) : BOOLEAN;
BEGIN
  RETURN ch # EndOp;
END IsNotEnd;



PROCEDURE GetVarOrTrans( VAR string : ARRAY OF CHAR;
                       VAR stepRecord : ARRAY OF CodedStep  (* out *)
                       ) : BOOLEAN;                    (* out - success *)
  (* Looks up variable or transform by name. If doesn't exist, return FALSE.
    Sets stepRecord[0] to the variable/tranform.
    If variable.file, also sets [1] to file.
  *)
  VAR
    firstToken : SmooIdent.IdentType;
    varID      : SmooVariables.Variable;

  PROCEDURE SecondTokenExists() : BOOLEAN;
  BEGIN
    RETURN NOT PosUtils.IsBlank( string);
  END SecondTokenExists;

BEGIN
  IF NOT StrEdit2.ExtractToDelimiter( string, VarFileSep, firstToken) THEN
    HALT;        (* impossible, because string began with alpha char. *)
  END;
  IF SmooVariables.FindVariable( firstToken, varID) THEN
    IF SmooVariables.Var1DependsOnVar2( varID, finalDestinationVar) THEN
      PassError.MessageBox2( firstToken, ": variable defined circularly");
      RETURN FALSE;
    END;
    IF SecondTokenExists() THEN
      IF NOT SmooFileDefs.FindFileDef( string, stepRecord[1].COS.fileDef) THEN
        PassError.MessageBox2( string, " is not a file identifier");
        RETURN FALSE;
      END;
      stepRecord[1].COS.step := FilePrefix;
    END;
    stepRecord[0].COS.variable := varID;
    stepRecord[0].COS.step := SetVariable;
  ELSE
    IF NOT SmooTransforms.FindTransform( firstToken, stepRecord[0].COS.transform)
    THEN
      PassError.MessageBox2( firstToken,
              " is not a variable or transform identifier");
      RETURN FALSE;
    END;
    IF SecondTokenExists() THEN
      PassError.MessageBox4( firstToken, VarFileSep, string,
          " is not allowed: a transform identifier must stand alone");
      RETURN FALSE;
    END;
    stepRecord[0].COS.step := SetTransform;
  END;
  RETURN TRUE;
END GetVarOrTrans;


PROCEDURE GetReal( VAR string : ARRAY OF CHAR;            (* in *)
                   VAR stepRecord : ARRAY OF CodedStep    (* out *)
                 ) : BOOLEAN;                          (* out - success *)
  (* converts constant value, and adds it to formula. *)
  (* If invalid number, return FALSE. *)
BEGIN
  stepRecord[0].COS.step := SetRealConstant;
  IF NOT StrConv.StrToReal( string, 0, stepRecord[0].COS.constant) THEN
    PassError.MessageBox2(string, ": invalid number format in formula");
    RETURN FALSE;
  END;
  RETURN TRUE;
END GetReal;


PROCEDURE GetString( VAR string : ARRAY OF CHAR;         (* in *)
                     VAR stepRecord : ARRAY OF CodedStep (* out *)
                   ) : BOOLEAN;                          (* out - success *)
  (* Normally sets stepRecord[0] to the string.
    If string is long, sets [1] to StringPrefix, [0] to String pointer.
  *)
  VAR
    len : CARDINAL;
    handle : VStorage.MemHandle;
    ptr : LongStringPtr;
BEGIN
  len := M2Strings.Length( string);
  IF len <= MaxConstString THEN
    stepRecord[0].COS.step := SetString;
    M2Strings.Assign( string, stepRecord[0].COS.string);
  ELSIF NOT VStorage.AllocMem( handle, len+1) THEN
    PassError.MessageBox1("Not enough memory for formula");
    RETURN FALSE;
  ELSE
    VStorage.WriteMem( handle, 0, SYSTEM.ADR(string), len+1);
    stepRecord[1].COS.step   := StringPrefix;
    stepRecord[1].COS.strLen := len;
    stepRecord[0].COS.step   := SetLongStr;
    stepRecord[0].COS.longString := handle;
  END;
  RETURN TRUE;
END GetString;


PROCEDURE DisposeSteps( VAR stepArray : ARRAY OF CodedStep; nSteps : CARDINAL);
  VAR
    index : CARDINAL;
    strLen   : CARDINAL;
BEGIN
  strLen := 0;
  FOR index := 1 TO nSteps  DO
    WITH stepArray[index - 1] DO  (* shorthand COS *)
      IF COS.step = StringPrefix THEN
        strLen := COS.strLen;
      ELSE
        IF COS.step = SetLongStr THEN
          VStorage.DeallocMem( COS.longString, strLen+1);
        END;
        strLen := 0;
      END;
    END;
  END;
END DisposeSteps;



PROCEDURE DisposeFormula( VAR form : SmooVariables.Formula);
  (* Dispose of the storage associated with formula. *)
  (* Compare to final lines of procedure NewFormula. *)
  VAR
    pFormula : PFormula;
    pCodedSteps : PCodedSteps;
BEGIN
  pFormula := ConvertFormulaToPointer( form);
  IF pFormula # NIL THEN
    WITH pFormula^ DO
      pCodedSteps := VStorage.LockMem( PFH.stepsHandle);
      DisposeSteps( pCodedSteps^, ORD(PFH.nSteps));
      VStorage.UnLockMem( PFH.stepsHandle);
      VStorage.DeallocMem( PFH.stepsHandle, ORD(PFH.nSteps) * CodedStepSize);
      PFH.nSteps := VAL(SHORTCARD, 0);
    END;
    VStorage.DosDealloc(pFormula, SYSTEM.SIZE(pFormula^));
    form := ConvertPointerToFormula( NIL);
  END; (* if pFormula *)
END DisposeFormula;



PROCEDURE NewFormula
          (     destination  : SmooVariables.Variable;     (* in *)
            VAR formString   : ARRAY OF CHAR;              (* in *)
            VAR form         : SmooVariables.Formula       (* out *)
          )                  : BOOLEAN;       (* out - success/failure *)
  (* parse text formula, and return its coded representation.
    Destination is needed so circular references can be detected.
    Allocates memory for "form" if successful. If failure, form is undefined.
  *)

  TYPE
    Operator = CHAR;
    Precedence  = (EndLevel, ParenLevel, CommaLevel, OrLevel, AndLevel,
                   CompareLevel, AddLevel, MultLevel,
                   UnaryLevel
                  );
  VAR
    (* temporary storage for coded formula, and counter within it: *)
    stepCounter : CARDINAL;
    tempSteps : CodedStepArray; (**** could be pointer, but not crit. path *)
    simStackSize : INTEGER;   (* how big would the evaluation stack be now? *)
    inQuote : BOOLEAN;
    maxStackDepth : CARDINAL;
    PARAMkludge : BOOLEAN;

  PROCEDURE CheckSimStack( dif : INTEGER) : BOOLEAN;
  BEGIN
    simStackSize := simStackSize + dif;
    IF simStackSize < 1 THEN HALT END;  (* parser error. *)
    IF simStackSize > VAL(INTEGER, maxStackDepth) THEN
      maxStackDepth := simStackSize;
      IF maxStackDepth > MaxEvalStackDepth THEN
        PassError.MessageBox1("Formula is too deeply nested to evaluate");
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END CheckSimStack;


  MODULE GetCharacter;
    IMPORT SYSTEM, LowLevel, M2Strings, PassError;
    IMPORT formString, inQuote, EndOp, CommentChar, SpaceChar, ErrorOp;
    EXPORT NextChar, PeekAheadChar, ReUseChar, lastChar, MisplacedChar,
      TrimFormulaText;
    VAR
      formulaIndex, formulaLength : CARDINAL;
      lastChar : CHAR;       (* equals last char returned by NextChar *)

    PROCEDURE PeekAheadChar() : CHAR;
      VAR
        cc : CHAR;
    BEGIN
      IF formulaIndex >= formulaLength THEN
        RETURN EndOp;
      END ;
      cc := formString[formulaIndex];
      IF NOT inQuote THEN
        cc := CAP(cc);
      END;
      RETURN cc;
    END PeekAheadChar;

    PROCEDURE NextChar( filterSpaces : BOOLEAN) : CHAR;
      (* sets lastChar and returns its value. Returns EndOp if no more. *)
      (* removes spaces if filterSpaces is true. *)
    BEGIN
      LOOP
        lastChar := PeekAheadChar();
        IF lastChar = EndOp THEN
          EXIT;
        END;
        IF NOT (filterSpaces AND (lastChar = SpaceChar)) THEN
          EXIT;
        END;
        (* delete non-essential space, and keep looping for a non-space *)
        LowLevel.ShiftArrayLeft( SYSTEM.ADR(formString[formulaIndex]),
                                 formulaLength - formulaIndex, 1);
        DEC(formulaLength);
        formString[formulaLength] := 0C;
      END;
      INC(formulaIndex);
      RETURN lastChar;
    END NextChar;


    PROCEDURE ReUseChar();
      (* Note: lastChar is undefined. *)
    BEGIN
      IF formulaIndex = 0 THEN HALT END;
      DEC( formulaIndex);
    END ReUseChar;

    PROCEDURE TruncateFormula;
    BEGIN
      IF formulaIndex < formulaLength THEN
        formString[formulaIndex] := 0C;
      END;
    END TruncateFormula;

    PROCEDURE MisplacedChar() : CHAR;
    BEGIN
      (* Truncate the formula at the problem: *)
      TruncateFormula;
      PassError.MessageBox2(
          "Error in formula: meaningless or misplaced character at: ",
          formString);
      RETURN ErrorOp;
    END MisplacedChar;


    PROCEDURE TrimFormulaText;
    BEGIN
      IF lastChar = CommentChar THEN
        DEC(formulaIndex);
      END;
      TruncateFormula;
    END TrimFormulaText;

  BEGIN (* module GetCharacter *)
    formulaIndex := 0;
    formulaLength := M2Strings.Length(formString);
  END GetCharacter; (* module  *)


  PROCEDURE GetExp( prevLevel : Precedence) : Operator;
    (* recursive procedure, gets and stacks operands and operators while *)
    (* greater than the previous precedence level. Returns last operator, *)
    (* or ErrorOp if error, or EndOp if formula successfully completed. *)
    TYPE
      CharTestProc = PROCEDURE( CHAR) : BOOLEAN;
      ConvStringProc=PROCEDURE( VAR ARRAY OF CHAR, VAR ARRAY OF CodedStep
                              ) : BOOLEAN;
    VAR
      thisOp    : Operator;    (* read at this level from input string. *)
      thisLevel : Precedence;  (* to pass to the next level of recursion *)
      opCode    : OperationType; (* at this level *)


    PROCEDURE CheckFormulaSize() : BOOLEAN; (* success/failure *)
      (* side effect : increments stepCounter if room *)
    BEGIN
      IF stepCounter = MaxFormulaSteps THEN
        PassError.MessageBox1(
            "Formula has too many steps for program to process");
        RETURN FALSE;
      END;
      INC(stepCounter);
      (* ensure that the step won't be undefined for failure cleanup: *)
      tempSteps[stepCounter].COS.step := NullStep;
      RETURN TRUE;             (* success *)
    END CheckFormulaSize;


    PROCEDURE CheckForDipthong;
      VAR
        found : BOOLEAN;
        nextChar : CHAR;

      PROCEDURE Check( str : ARRAY OF CHAR; newOp : Operator);
      BEGIN
        IF NOT found AND (thisOp = str[0]) AND (nextChar = str[1]) THEN
          found := TRUE;
          nextChar := NextChar( FALSE);        (* confirm the read. *)
          thisOp := newOp;
        END;
      END Check;

    BEGIN
      found := FALSE;
      nextChar := PeekAheadChar();
      Check( "<=", LTEQ);
      Check( ">=", GTEQ);
    END CheckForDipthong;


    PROCEDURE GetNextOperator;
    BEGIN
      thisOp := NextChar(TRUE);
      CheckForDipthong;
    END GetNextOperator;



    PROCEDURE GetToken
              ( VAR token    : ARRAY OF CHAR; (* out *)
                    charTest : CharTestProc         (* in *)
              )              : BOOLEAN;
      (* Begins with existing lastChar, which MUST pass "charTest".
        (Reason for testing is that numeric chartest must keep track
        of state.) Keeps each char until one occurs which fails chartest.
        Always terminates successful token with 0C.
      *)
      VAR
        index : CARDINAL;
        c : CHAR;
    BEGIN
      index := 0;
      WHILE charTest( lastChar) DO
        token[index] := lastChar; (* copy char to output token. *)
        INC(index);
        IF index > HIGH(token) THEN
          PassError.MessageBox2(token, "... in formula is too long");
          RETURN FALSE;
        END;
        c := NextChar(FALSE);          (* don't filter spaces in token *)
      END;
      token[index] := 0C;
      RETURN TRUE;
    END GetToken;


    PROCEDURE StackOperand( charTest : CharTestProc;  (* in *)
                            convString:ConvStringProc (* in *)
                          ) : BOOLEAN;            (* out - success/failure *)
      (* Be sure there is room on the stack for var name or constant value,
        read it from the formula being parsed, convert it, and stack it.
        Sets thisOp to equal the terminator (the character for which charTest
        returned false).

        Calls convString (procvar) to process the string up to but not
        including the terminator. This proc is assumed to place one
        element in its output array parameter (i.e. in twoSteps[0]).
        It may place another element in twoSteps[1]. If it does, this
        element will actually precede the one in twoSteps[0].
      *)
      VAR
        token    : LongestOperand;
        twoSteps : ARRAY [0..1] OF CodedStep;
    BEGIN
      IF NOT CheckFormulaSize() THEN RETURN FALSE END;
      IF NOT GetToken( token, charTest) THEN RETURN FALSE END;
      (* after name or number, spaces should be ignored to get operator. *)
      IF lastChar # SpaceChar THEN
        thisOp := lastChar;
        CheckForDipthong;
      ELSE
        GetNextOperator;
      END;
      twoSteps[1].COS.step := NullStep;    (* usually not used. *)
      IF NOT (convString( token, twoSteps ) AND CheckSimStack(1) ) THEN
        RETURN FALSE;
      END;
      IF twoSteps[1].COS.step # NullStep THEN
        tempSteps[stepCounter] := twoSteps[1];
        IF NOT CheckFormulaSize() THEN RETURN FALSE END;
      END;
      tempSteps[stepCounter] := twoSteps[0];
      RETURN TRUE;
    END StackOperand;


    PROCEDURE StackOperator
              ( opCode       : OperationType;
                nOperands    : INTEGER          (* used only in CheckSimStack *)
              )              : BOOLEAN;
      (* returns false if no room on stack. *)
    BEGIN
      IF NOT CheckFormulaSize() THEN RETURN FALSE; END;
      IF opCode = NotAnOp THEN HALT END;
      WITH tempSteps[stepCounter] DO
        COS.step := DoOperation;
        COS.operation := opCode;
        COS.nOperands := nOperands;
        RETURN CheckSimStack( 1 - VAL(INTEGER, nOperands));
      END;
    END StackOperator;


    PROCEDURE UnstackOperator
              ( VAR opCode   : OperationType;
                VAR nOperands: CARDINAL
              )              : BOOLEAN;
      (* If top of stack is not an operator, returns false and does nothing.
        Else, unstacks it and returns the parms with which it was stacked.
      *)
    BEGIN
      IF stepCounter = 0 THEN HALT END;
      WITH tempSteps[stepCounter] DO
        IF COS.step # DoOperation THEN
          RETURN FALSE;
        END;
        opCode    := COS.operation;
        nOperands := COS.nOperands;
        IF NOT CheckSimStack( VAL(INTEGER, nOperands) - 1) THEN HALT END;
      END;
      DEC(stepCounter);
      RETURN TRUE;
    END UnstackOperator;



    PROCEDURE FunctionCall() : BOOLEAN;
      VAR
        token : SmooIdent.IdentType;
        nameOK, funcOK : BOOLEAN;


      PROCEDURE FunctionParms( funcOp : OperationType; nParms : CARDINAL
                             ) : BOOLEAN;
        VAR
          parmCount : CARDINAL;
          savedNParm: CARDINAL;
          savedOp   : OperationType;


        PROCEDURE CheckForPendingOp( checkOp : OperationType ) : BOOLEAN;
          (* If @RANGE or @ERR is applied to a single operand,
            then that operand must first have the identity operator applied to
            it. With this standardization, the way @RANGE/@ERR works is to
            insert itself before the previous operator, so it will be able
            to notify that operator of the pending range change/error count.
            Note this also entails different processing at the
            end of proc FunctionParms.

            We also ensure that there's no direct nesting of pending ops.
          *)
          VAR
            oldOp : OperationType;

          PROCEDURE CheckDoubleOpPending( chkOld : OperationType) : BOOLEAN;
            VAR
              s1, s2 : ARRAY [0..10] OF CHAR;
          BEGIN
            IF oldOp = chkOld THEN
              NameOfOperation( chkOld,  s1);
              NameOfOperation( checkOp, s2);
              PassError.MessageBox4( s2, "(", s1, "(... is illegal");
              RETURN FALSE;
            END;
            RETURN TRUE;
          END CheckDoubleOpPending;

        BEGIN (* procedure CheckForPendingOp *)
          IF (funcOp = checkOp) AND (parmCount = 1) THEN
            IF UnstackOperator( savedOp, savedNParm) THEN
              WITH tempSteps[stepCounter] DO
                IF COS.step = DoOperation THEN
                  oldOp := COS.operation;
                  IF NOT ( CheckDoubleOpPending( OpRangePend) AND
                           CheckDoubleOpPending( OpErrPend))
                  THEN
                    RETURN FALSE;
                  END;
                END;
              END; (* with *)
            ELSE
              savedOp    := OpIdentity;
              savedNParm := 1;
            END;
          END;
          RETURN TRUE;
        END CheckForPendingOp;

        PROCEDURE FuncErr( str : ARRAY OF CHAR) : BOOLEAN;
        BEGIN
          PassError.MessageBox3(str, " for @", token);
          RETURN FALSE;
        END FuncErr;

      BEGIN (* procedure FunctionParms *)
        ReUseChar();
        IF NextChar(TRUE) # "(" THEN
          RETURN FuncErr("Missing left parenthesis");
        END;
        IF NextChar(TRUE) = ")" THEN
          parmCount := 0;
          (* Another way of supporting zero params would be to modify GetExp
            so that it could recognize and return "missing operand" condition,
            which would apply here, also for default operands.
          *)
        ELSE
          ReUseChar();
          parmCount := 1;
          LOOP
            CASE GetExp(CommaLevel)  OF
                ",": IF NOT CheckForPendingOp(OpRangePend) THEN
                       RETURN FALSE;
                     END;
              | ")": IF NOT CheckForPendingOp(OpErrPend) THEN
                       RETURN FALSE;
                     END;
                     EXIT;
              | ErrorOp:
                  RETURN FALSE;
              | EndOp:
                  RETURN FuncErr("Missing right parenthesis");
              ELSE
                  HALT;
            END ; (* case GetExp *)
            INC(parmCount);
          END; (* loop  *)
        END;
        IF parmCount < nParms THEN
          RETURN FuncErr("Missing parameters");
        ELSIF parmCount > nParms THEN
          RETURN FuncErr("Too many parameters");
        END;
        GetNextOperator;     (* doesn't affect stack etc. *)
        IF NOT StackOperator( funcOp, nParms) THEN
          RETURN FALSE;
        ELSIF (funcOp = OpRangePend) OR (funcOp = OpErrPend) THEN
          (* now we can do the saved final operator of the first param. *)
          RETURN StackOperator( savedOp, savedNParm);
        END;
        RETURN TRUE;
      END FunctionParms;


      PROCEDURE CheckFunc
                ( str        : ARRAY OF CHAR;
                  op         : OperationType;
                  nParm      : CARDINAL
                )            : BOOLEAN;
        (* Return value says whether token matches; if true, then
          funcOK is set to whether function was called correctly.
          nameOK and funcOK will be false on entry.
        *)
      BEGIN
        IF PosUtils.Equal( str, token) THEN
          nameOK := TRUE;
          funcOK := FunctionParms( op, nParm);
        END;
        RETURN nameOK;
      END CheckFunc;

    BEGIN (* proc FunctionCall *)
      IF NOT GetToken( token, SmooIdent.ValidNameChar) THEN RETURN FALSE END;
      nameOK := FALSE;
      funcOK := FALSE;
      CASE token[0] OF
          "A":  IF  CheckFunc( "ADEV"        , OpADev      ,2) OR
                    CheckFunc( "ALL"         , OpAll       ,1) OR
                    CheckFunc( "ANY"         , OpAny       ,1) OR
                    CheckFunc( "APPEND"      , OpAppend    ,2) OR
                    CheckFunc( "ABORT"       , OpAbort     ,1) OR
                    CheckFunc( "ARRAY"       , OpArray     ,3)
                                                               THEN END;
        | "C":  IF  CheckFunc( "CONCAT"      , OpConcat    ,2) OR
                    CheckFunc( "CONSTANT"    , OpConstant  ,2) OR
                    CheckFunc( "COUNT"       , OpCount     ,1) OR
                    CheckFunc( "CUTLEFT"     , OpCutLeft   ,2) OR
                    CheckFunc( "CUTRIGHT"    , OpCutRight  ,2)
                                                               THEN END;
        | "E":  IF  CheckFunc( "ELEMENT"     , OpElement   ,2) OR
                    CheckFunc( "ELEMENTS"    , OpElements  ,3) OR
                    CheckFunc( "ERR"         , OpErrPend   ,1) OR
                    CheckFunc( "EVAL"        , OpEval      ,1) OR
                    CheckFunc( "EXISTS"      , OpExists    ,1) OR
                    CheckFunc( "EXTRACT"     , OpExtract   ,3)
                                                               THEN END;
        | "F":  IF  CheckFunc( "FORCEINTERVAL",OpForceInterval,2) OR
                    CheckFunc( "FORCESTARTTIME",OpForceStartTime,2)
                                                               THEN END;
        | "I":  IF  CheckFunc( "IF"          , OpIF        ,3) OR
                    CheckFunc( "INFO"        , OpInfo      ,3) OR
                    CheckFunc( "INTERPOLATE" , OpInterpol  ,3) OR
                    CheckFunc( "INTERVAL"    , OpInterval  ,1)
                                                               THEN END;
        | "L":  IF  CheckFunc( "LOG10"       , OpLog10     ,1) OR
                    CheckFunc( "LOWER"       , OpLower     ,1)
                                                               THEN END;
        | "M":  IF  CheckFunc( "MAX"         , OpMax       ,1) OR
                    CheckFunc( "MEAN"        , OpMean      ,1) OR
                    CheckFunc( "MEDIAN"      , OpMedian    ,1) OR
                    CheckFunc( "MIN"         , OpMin       ,1) OR
                    CheckFunc( "MOD"         , OpMod       ,2)
                                                               THEN END;
        | "N":  IF  CheckFunc( "NUM"         , OpNum       ,2) OR
                    CheckFunc( "NUMSTRING"   , OpNumString ,3)
                                                               THEN END;
        | "O":  IF  CheckFunc( "ORCARRY"     , OpOrCarry   ,2)
                                                               THEN END;
        | "P":  IF  CheckFunc( "PARAM"       , OpParam     ,3)
                                                               THEN END;
        | "R":  IF  CheckFunc( "RANGE"       , OpGetRange  ,1) OR
                    CheckFunc( "REDUCE"      , OpReduce    ,3) OR
                    CheckFunc( "REPLACE"     , OpReplaceString, 3) OR
                    CheckFunc( "RESIZE"      , OpResize    ,3) OR
                    CheckFunc( "ROUND"       , OpRound     ,1)
                                                               THEN END;
        | "S":  CASE token[1] OF
             "D": IF CheckFunc( "SDEV"       , OpSDev      ,1)
                                                               THEN END;
           | "E": IF CheckFunc( "SETINTERVAL",OpSetInterval,2) OR
                     CheckFunc( "SETRANGE"   ,OpRangePend ,2) OR
                     CheckFunc( "SETRANGEMEAN",OpSetRangeMean ,2) OR
                     CheckFunc( "SETRANGEMEDIAN",OpSetRangeMedian ,2) OR
                     CheckFunc( "SETSTARTTIME",OpSetStartTime,3)
                                                               THEN END;
           | "R": IF CheckFunc( "SR"          , OpRangePend ,2)
                                                               THEN END;
           | "Q": IF CheckFunc( "SQRT"        , OpSqrt      ,1)
                                                               THEN END;
           | "T": IF CheckFunc( "STARTTIME"   , OpStartTime, 1) OR
                     CheckFunc( "STRINGLEN"   , OpStringLen ,1) OR
                     CheckFunc( "STRINGPOS"   , OpStringPos ,2)
                                                               THEN END;
           | "U": IF CheckFunc( "SUM"         , OpSum       ,1) OR
                     CheckFunc( "SUBSTRING"   , OpSubString ,3)
                                                               THEN END;
             ELSE;
             END; (* case token[1] *)
        | "T":  IF  CheckFunc( "TIMEINDEX"   , OpTimeIndex ,1) OR
                    CheckFunc( "TRANSFORM"   , OpTransform ,2) OR
                    CheckFunc( "TYPE"        , OpType      ,2)
                                                               THEN END;
        | "U":  IF  CheckFunc( "UPPER"       , OpUpper     ,1)
                                                               THEN END;
        ELSE ;
      END; (* case token *)
      IF NOT nameOK THEN
        PassError.MessageBox3( "@", token, " is not a valid function");
      END;
      RETURN funcOK;
    END FunctionCall;


  PROCEDURE SetOp( newLevel : Precedence; newOp : OperationType);
  BEGIN
    thisLevel := newLevel;
    opCode    := newOp;
  END SetOp;


  PROCEDURE ProcessQuote( quoteTest : CharTestProc ) : BOOLEAN;
  BEGIN
    inQuote := TRUE;
    thisOp := NextChar(FALSE);   (* to move past quote *)
    IF NOT StackOperand( quoteTest, GetString) THEN
      RETURN FALSE;
    END;
    inQuote := FALSE;
    GetNextOperator;
    RETURN TRUE;
  END ProcessQuote;

  PROCEDURE ProcessUnaryOp( unOp : OperationType) : BOOLEAN;
  BEGIN
    thisOp := GetExp(UnaryLevel);
    RETURN (thisOp # ErrorOp) AND StackOperator(unOp, 1);
  END ProcessUnaryOp;


  BEGIN (* procedure GetExp *)
    IF PARAMkludge THEN
      M2Strings.Delete( formString, 0, PARAMsize);
      StrEdit.CutLeadingChars( SpaceChar, formString);
      IF ProcessQuote( IsNotEnd) THEN
        RETURN EndOp;
      END;
      RETURN ErrorOp;
    END;
    opCode := NotAnOp;       (* for testing. *)
    CASE NextChar(TRUE)  OF
      (* only unary op, var, constant, or left paren can start expression. *)
      (* Stack the next operand, and put the following operator in thisOp. *)
        "A".."Z":
          IF NOT StackOperand( IsPartOfVarOrTrans, GetVarOrTrans) THEN
            RETURN ErrorOp;
          END ;
      | "0".."9",".":
          ResetNumberParse;
          IF NOT StackOperand( IsPartOfSameNumber, GetReal) THEN
            RETURN ErrorOp;
          END ;
      | '"':
          IF NOT ProcessQuote( IsNotDoubleQuote) THEN
            RETURN ErrorOp;
          END;
      | "'":
          IF NOT ProcessQuote( IsNotSingleQuote) THEN
            RETURN ErrorOp;
          END;
      | "@":
          thisOp := NextChar(FALSE);   (* to move past @ *)
          IF NOT FunctionCall() THEN
            RETURN ErrorOp;
          END;

      | "(":
          (* get everything up to the matching right parenthesis. *)
          CASE GetExp(ParenLevel)  OF
              ")":
                GetNextOperator;
            | ErrorOp:
                RETURN ErrorOp; (* pass error flag up *)
            | EndOp:
                PassError.MessageBox1("Missing right parenthesis");
                RETURN ErrorOp;
            ELSE
                HALT; (* Formula parser corrupted. *)
          END ; (* case GetExp *)

      (* NOT and NEGATE are the only unary operators at present:
        The operand will be treated, below, as any operand. *)
      | "~":
          IF NOT ProcessUnaryOp( OpNot) THEN
            RETURN ErrorOp;
          END;
      | "-":
          IF NOT ProcessUnaryOp( OpNeg) THEN
            RETURN ErrorOp;
          END;

      ELSE
        RETURN MisplacedChar();
    END ; (* case *)


    LOOP
      (* Loop through operator/operand pairs at one level only, *)
      (* e.g.  A + B + C + D.  Another level of recursion is invoked *)
      (* if higher precedence of operators is encountered, e.g  *)
      (* A + B*C + D, and then the loop continues at its level. *)
      (* Determine the precedence level of the current operator: *)
      CASE thisOp  OF
        (* Sets thisLevel and opCode: *)
          "+"    :  SetOp( AddLevel,     OpAdd);
        | "-"    :  SetOp( AddLevel,     OpSubtract);
        | "*"    :  SetOp( MultLevel,    OpMultiply);
        | "/"    :  SetOp( MultLevel,    OpDivide);
        | "&"    :  SetOp( AndLevel,     OpAnd);
        | "|"    :  SetOp( OrLevel,      OpOr);
        | "<"    :  SetOp( CompareLevel, OpLT);
        | ">"    :  SetOp( CompareLevel, OpGT);
        | LTEQ   :  SetOp( CompareLevel, OpLE);
        | GTEQ   :  SetOp( CompareLevel, OpGE);
        | "="    :  SetOp( CompareLevel, OpEQ);
        | "#"    :  SetOp( CompareLevel, OpNE);
        | ","    :  SetOp( CommaLevel,   NotAnOp);
        | ")"    :  SetOp( ParenLevel,   NotAnOp);
        | CommentChar,
          EndOp  :  thisOp := EndOp;
                    SetOp( EndLevel,     NotAnOp);
        | ErrorOp:  RETURN ErrorOp; (* pass the error flag up  *)
        ELSE
          RETURN MisplacedChar();
      END ; (* case thisOp *)
      IF thisLevel <= prevLevel THEN
        (* precedence of the operator preceding this expression has *)
        (* been reached, so return to the calling level with this operator. *)
        (* Note that the operand that has been stacked will serve as the *)
        (* second operand of the previous level's operator.*)
        RETURN thisOp;
      END;
      IF thisLevel = ParenLevel THEN
        (* prevLevel must be EndLevel, or we would have returned already. *)
        PassError.MessageBox1("Unmatched right parenthesis in formula");
        RETURN ErrorOp;
      END;
      IF thisLevel = CommaLevel THEN
        (* prevLevel must be EndLevel or ParenLevel, or we would have returned already. *)
        RETURN MisplacedChar();
      END;
      (* Since this operator is still of higher precedence than the *)
      (* previous one, the preceding operand will serve as the *)
      (* first operand for this operator. Now get the second operand. *)
      (* This will automatically include any higher precedence expressions. *)
      thisOp := GetExp(thisLevel);
      (* Stack the original operator, RPN style, after the two operands. *)
      IF (thisOp = ErrorOp) OR NOT StackOperator(opCode, 2) THEN
        RETURN ErrorOp;
      END;
    END ; (* loop  *)
  END GetExp;

  VAR
    pFormula : PFormula;
    nBytes   : CARDINAL;
    PARAMvar : ARRAY [0..PARAMsize-1] OF CHAR;
BEGIN (* procedure NewFormula *)
  IF PosUtils.IsBlank( formString) THEN
    PassError.MessageBox1("Formula is blank");
    RETURN FALSE;
  END;
  (* check if this is really a PARAM assigment (a literal string.) *)
  M2Strings.Assign( formString, PARAMvar);
  StrEdit.Append( PARAMvar, SpaceChar); (* in case of a nul param statement. *)
  StrEdit.CAPstr( PARAMvar);
  PARAMkludge := PosUtils.EqualVal( PARAMvar, PARAMconst);
  inQuote := FALSE;
  stepCounter   := 0;
  simStackSize  := 0;
  maxStackDepth := 0;
  finalDestinationVar := destination;
  (* highest level of call to GetExp. *)
  CASE GetExp(EndLevel)  OF
      ErrorOp :
        DisposeSteps( tempSteps, stepCounter);
        RETURN FALSE; (* failure *)
    | EndOp   : ;            (* success *)
    ELSE
      HALT; (* Parser bug - top level parse returned illegal value. *)
  END;
  IF simStackSize # 1 THEN HALT END;
  VStorage.DosAlloc( pFormula, SYSTEM.SIZE(pFormula^));
  WITH pFormula^ DO
    PFH.nSteps   := VAL(SHORTCARD, stepCounter);
    PFH.maxDepth := VAL(SHORTCARD, maxStackDepth);
    nBytes := stepCounter * CodedStepSize;
    IF NOT VStorage.AllocMem( PFH.stepsHandle, nBytes) THEN
      PassError.MemoryShortage( "formula", FALSE);
      DisposeSteps( tempSteps, stepCounter);
      RETURN FALSE;
    END;
    VStorage.WriteMem( PFH.stepsHandle, 0, SYSTEM.ADR(tempSteps), nBytes);
    TrimFormulaText;         (* in case caller needs to display it. *)
  END ; (* with *)
  form := ConvertPointerToFormula( pFormula);
  RETURN TRUE;
END NewFormula;

END SmooFor1. (* implementation module *)
(* CRC = 15179;102 11 02 21 32 50 *)
