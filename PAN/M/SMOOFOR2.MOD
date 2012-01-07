IMPLEMENTATION MODULE SmooFor2;
(*
Copyright (c) Delta Software, 1987-2008. All rights reserved.
System:     Smooth - time series smoothing
Last Edit:  August 3, 2008
Author:     Jonathan March
Language:   Logitech Modula2

Description:
  Validates and computes formulas - a variable that is a function of others.
  Current limitations: (some are marked **** in text):
    Storage allocation inefficient.
    2-array mult and divide are floating point, so slow.
    Can't handle negative constants (either primitive or computed.)
    No checking circular references.
    Most operators only take cardinal (array or constant) operands.
    Should reorganize so that all array allocation and locking occurs in
      a loop right after parameter type-checking (note some ops will first
      need to specify how big the result array should be).
    OP.alreadyReleased is kind of helter-skelter; need automatic recognition
      of when it is needed.
    Doesn't check for 0C corruption in database fields; could cause problems.
    Non-reentrant.
    Equality checking is deliberately fuzzy... too fuzzy? (see Tolerance).
    @Reduce has some quirks: bad interface + inefficient memory use.
    Some ops could be speeded by pre-copying one operand to output.

    **** April 16, 1996 : New Strict constant processing is a little tricky
    ***  and did not yield much payoff. It could be eliminated by removing
    ***  two sections from SmooArrays.GetOrCreateArray, and by removing
    ***  references to var strictConstant here. The other changes that
    ***  were required were pretty harmless (VAR param to CalcFormula,
    ***  and checking for NIL formula here, in SmooFor1, and in SmooVar.

Revision History:
   April 10 - May 7, 1987 - first draft.
   August 26, 1997 -remove comments from 5/87 through 12/94.
  January 16-17, 1995 - add OpSDev, OpCount, OpMedian. Rename OpAdev to OpADev
    and make it more precise.
    Guard against a variable being redefined with a different range.
  January 19-26, 1995 - add OpInterpol, OpTransform. (So need
    to support operands of type Transform). OpResids not yet supported.
    Support FilePrefix (to specify a specific file for a var in a formula).
    SmooVariables.NumberTransform no longer exists.
    Add proc FormulaDependsOnTransform.
    Make constant-valued results (e.g. OpMean) have scalar output.
    Add OpReduce, OpRound, OpResize, OpInterval, OpGetRange.
    Permit assigment var = constant, using new ArrayInfo.scalarValue.
    Extract proc NameOfOperation to SmooFor1.MOD.
    Add proc FormulaDependsOnFile.
    Incorporate RealTolerance and CardTolerance into numeric comparison
    operations.
    Fix bug in OpIndex: stringLen init'd late, so default output range
    was undefined.
    Fix early bug in TopConstant: when comparing array :: scalar (in
    that order) I switched the comparison operator, but did it to the
    negation operator instead of the greater/lesser symmetric operator
    as I should have.
  January 30-31, 1995 - support variable arrays of longer strings (only
    relevant for OpIndex at present). Related, support longer string
    constants by adding StringPrefix, SetLongString.
    Support any array operand for OpTime, OpCount, and OpInterval.
    Add OpElement, OpMin, OpMax.
  February 2-3, 1995 - adapt to new GetArrayPointer params, and use new
    procs Get2ArrayPointers and Get3ArrayPointers. This will usually
    make it unnecessary to have copies of 2 arrays in DOS at once, but
    entailed significant rewriting of parts of MixedOperation and
    TwoArrayOperation.
    Speed up MakeTempSpace by allocating EMS directly, instead of a
    brief and unused DOS allocation.
  February 4, 1995 - overlay this module; in the process, rename
    from SmooFormulas to SmooFor2. Prefix the names of the 6 procs
    which are assigned to SmooFor0 procvars, with X, to avoid linker
    naming conflicts.
  February 4-5, 1995 - Range of data is now found in ArrayInfo not VarInfo.
    CalcFormula now checks for fdef = NoFileDef when getting a variable
    operand: this permits formula to be used more widely.
    New public proc XTransientFormula to calculate formulas on the fly.
    Make NewFormula string a VAR param. Add newCopy param to CalcFormula.
    Add OpElements. Rename OpIndex to OpStringPos.
    Replace OpTime by OpTimeIndex.
  December 14, 1995 - add OpOrCarry.
  December 14-15, 1995 - support KindOfVariable CharFormula.
    Add OpSubstring that returns this kind. For now, substring length
    must be an integer constant, which becomes the length of CharFormula.
    Fix undiscovered bug in ProcessOpStringPos (would allocate too much mem
    for result if input char var was not single character.)
  December 16, 1995 - fix bug when processing the result of the formula:
    Obsolete assumption, that loading an operand on the stack always takes
    one step (we now have prefixes). Instead, we use the more general method
    of testing whether the remaining value is temporary.
    Fix old bug: globalOperator was assigned in XCalcFormula, s.b. in
    DoOperator.
  February 7-15, 1996 - add vari param to XTransientFormula, so that a
    variable can be assigned a computed value on the fly. Remove redundant
    newCopy param from XCalcFormula. Modify internal proc NormalizeRetVal
    to handle destinations which are fields (i.e. REPLACE command).
    Support new ArrayInfo fields dataKind, charsPerElem, and scalarString.
    Begin to lay the groundwork for scalar string functions.
    Adapt to new KindOfVariable FormulaVar (instead of 2 kinds); so now
    no need to tweak variable kind after formula is evaluated.
    Make (correct) assumption that HiRange is already known when array
    is enlisted.
    Change ArrayOrScalar to AnyData.
    Support variety of params to OpSubstr
    Fix bug: was assuming that all data arrays/scalars in a formula had
    the same filedef; but this has not been true for several years.
  February 15- March 13, 1996 - add OpConcat, OpStringLen, OpUpper, OpLower.
    Support character variables for OpElement, OpElements, OpResize, OpIF,
    OpIdentity, and comparison operators.
    This gives a reasonable set of character operations.
    Complete rewrite of type-checking.
    Stacked operator now has COS.nOperands instead of stackDif.
    Strings and integer scalars are now loaded during param checking;
    arrays are disposed of at the end instead of op by op.
    Change OpReduce to use standard array memory procedures, at the cost
    of a little temporarily wasted memory space.
    Add OpConstant. Support OpIF with 3 array operands (internally, use
    OpIF3 for this). Add OpAny, OpAll.
    Define @count(scalar) = 0.
    Support OpErrPend to have message-free handling of errors (for now,
    only supports errors during an operation, not during operand fetch.)
    Support holding string variable on stack, type StackedStringVar.
  March 16, 1996 - allow data with no file association (=NoFileDef).
  March 19, 1996 - fix bug in new feature: when destIsField, would return
    an array with no fileID.
  March 26-27, 1996 - OpMod, OpAppend.
  April 8-16, 1996 - OpParam. Use new PFH shortcut for pFormula.
    Adapt to new pFormula (uses EMS instead of DOS mem for coded steps,
    and allocates operand stack on heap only as large as needed, instead
    of a maximum-sized one on the stack; I expect this to greatly reduce
    stack usage.) Also move destVarInfo off of XCalcFormula stack, which is
    recursive. Support OpNeg, OpNumString, OpNum, OpAbort.
    Try to avoid unnecessary truncation during subtraction. Don't scale
    numbers down before subtracting. Support empty string scalar.
    LongString stored with MemHandle not with pointer.
    Support long strings in SmooArrays too.
    Rename SetConstant to SetRealConstant.
    Dispose of strict constant (only constant operands) after computing.
    (so formula param to XCalcFormula must now be VAR, and CheckDependency
    must check for NIL formula pointer.)
  April 18, 1996 - Add OpInfo. Add 3rd param to OpParam to (optionally)
    include a prompt to user.
    Set PosUtils to CaseSensitive during formula evaluation (I thought it
    was already).
  April 19, 1996 - in OpInfo, if string not found in file, return empty
    result instead of error.
  April 23, 1996 - in XQInfo, permit multiple levels of search (e.g.
    "\ANALCODE\ZCSPECS\BAND01".) Also, if final op is empty, take the
    rest of the line rather than failing.
  April 26-27, 1996 - OpEval: only implemented for "var.file" parameter.
    OpType: for variable, just returns "V", not specific type of variable.
    OpAdd: permit to be equivalent to OpConcat for string operands.
    Support new variable kind ValueByFile.
    In OpInfo, require that entire file be read, not just first part.
  April 28, 1996 - in OpInfo, permit initial wildcard character in
    search string, and if final op is empty, return the entire line.
  April 30, 1996 - OpType: add second parameter. If nonzero (true), then
    for variables, specify String/Num/Chararray/Data, instead of just "V".
  May 2-10, 1996 - OpType: if not a valid ident name, return " ".
    OpNumString: don't leave trailing decimal point when decimals = 0.
    OpReduce: Don't prohibit parity mismatch between width & focus.
    Use new SmooQualify.FindQualifiedVar in ProcessOpEval. Also use
    SmooQualify.FileDelim. Use SmooArrays.GetLongString's new capacity
    to get short string too.
    OpType: support var.file, and return detailed type for ValueByFile
    just as for formulas.
    new OpExists, OpCutRight, OpCutLeft
    OpNum: 2nd param is default value if not a number, and be stricter
    about numeric validation here (use newly exported IsPartOfSameNumber).
    OpInterpol: add 3rd param that says how to interpret points not in bool
    array.
  May 11, 1996 - OpSetInterval.
  May 14, 1996 - OpType: ("fieldvar", 0) just returns "V", and (,1) returns
    "V" if array does not exist (so is same as other variable types now,
    and allows one to see if the field exists yet.)
  May 16-19, 1996 - OpSetInterval: fix bug when sum should be maxcard, but
    gets bigger from rounding, so overflow.
    OpRound: Round() not robust (large numbers).
    OpDivide: change default range of x/y (was MaxCard*range(x)/range(y),
      which is much too high). Instead, use 16*ratio (see note.)
  May 19-20, 1996 - OpExtract.
  August 25-September 13, 1997 - OpStartTime, OpSetStartTime, OpForceTime.
    Support new startTime attribute of data arrays. Don't require that arrays
    have the same number of points or start times; instead, just match the
    points that overlap between two arrays, and ignore the rest (except for
    append, which ignores the second array start time, and interpol and
    extract, which both keep the start time and size of the first input array.)
    Change call to InheritInterval to include startTime also.
    Change MakeTempSpace to permit array re-use for char ops (e.g. upper, lower,
    setstarttime) and to update startTime if array is re-used.
    Let OpIF reuse an input character array for output if it fits.
    Extract some procs to Numbers2.
    Change OpSetInterval & OpReduce to support nonzero start times: the
    output start time may change slightly so it will be a multiple of interval.
    New OpArray, OpForceInterval (both more useful for testing than for users).
    Change cardinal parameter types ZS and PS to IS and JS, and introduce new
    real nonnegative types OS and PS.
    New OpSetRangeMean, OpSetRangeMedian.
    Add 2nd parameter to ADEV (what midpoint should be used for computation).
  September 21, 1997 - remove dead experimental code from OpSetInterval.
  June 27, 2002 - in proc CheckArrayIntervalsEqual, allow intervals to
    differ proportionately by RealTolerance.
  November 2-3, 2002 - OpReplaceString - only handles scalar params; desirable
    to handle arrays, though.
  August 3, 2008 - for OpInfo (proc XQInfo.ReadMode), open file as ReadOnly.
*)

IMPORT SYSTEM, MathLib0;
IMPORT StrEdit, M2Strings, Numbers, PosUtils, VStorage, LowLevel, StrConv,
  GenLists, ListUtils, StringIO, FileIO;
IMPORT PassError, Numbers2, MedianCard, StrEdit2, DiagLog, DTMonText;
IMPORT SmooFor0, SmooFor1, SmooFileDefs, SmooArrays, SmooVariables,
  SmooTransforms, SmooCalTransform, SmoInterpolate, SmooSpec, SmoSubst,
  SmooIdent, SmooQualify;

FROM SmooFor1 IMPORT
  DoOperation, SetRealConstant, SetString, SetVariable, SetTransform,
  FilePrefix, StringPrefix, SetLongStr,
  NotAnOp,
  OpAdd, OpSubtract, OpMultiply, OpDivide, OpNeg,
  OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE,
  OpAnd, OpOr, OpNot, OpAny, OpAll,
  OpMod,
  OpIF, OpIFNot, OpIF3,
  OpStringPos, OpSubString, OpReplaceString,
  OpConcat, OpStringLen, OpUpper, OpLower,
  OpCutRight, OpCutLeft,
  OpErrPend, OpRangePend, OpGetRange, OpSetRangeMean, OpSetRangeMedian,
  OpIdentity, OpConstant, OpArray,
  OpSqrt, OpLog10, OpRound,
  OpTimeIndex,
  OpSum, OpMean, OpADev, OpSDev, OpMedian, OpElement, OpMin, OpMax,
  OpInterval, OpCount,
  OpInterpol, OpResize, OpElements, OpAppend,
  OpTransform, OpResids, OpReduce, OpSetInterval, OpForceInterval,
  OpOrCarry, OpParam, OpInfo, OpExists,
  OpNumString, OpNum, OpAbort,
  OpEval, OpType, OpExtract,
  OpStartTime, OpSetStartTime, OpForceStartTime;

IMPORT FileModes; (* Mystery: if this is placed above the FROM statement, compiler gives block error *)

CONST
  BlankChar = " ";

TYPE
  StackElementType = (StackedRealConstant,
                      StackedString, StackedLongString, StackedTempLongString,
                      StackedStringVar, StackedCardArray, StackedCharArray,
                      StackedTransform);
  SetOfStackElements = SET OF StackElementType;
CONST
  NumericElementTypes =
    SetOfStackElements{ StackedRealConstant, StackedCardArray};
  CharElementTypes =
    SetOfStackElements{ StackedString, StackedLongString,
                        StackedTempLongString,
                        StackedStringVar, StackedCharArray};
  ArrayElementTypes =
    SetOfStackElements{ StackedCardArray, StackedCharArray};

  FileDelim = SmooQualify.FileDelim;

TYPE
  StackElement =
    RECORD SEL : RECORD
      CASE type : StackElementType  OF
          StackedRealConstant :
            realConstant : REAL;
        | StackedCardArray, StackedCharArray, StackedStringVar :
            data : SmooArrays.DataArray;
            range    : REAL;           (* only used for CardArray. *)
        |  StackedString :
            stringConst : SmooFor1.ConstString;
        | StackedLongString, StackedTempLongString :
            (* At present the only difference between these two is that
              LongStrings are alloc'd and disposed of with the formula,
              whereas TempLongStrings are a&d with their stack element.
            *)
            strHandle : VStorage.MemHandle;
        | StackedTransform :
            transform : SmooTransforms.Transform;
      END;
      strLen : CARDINAL; (* length of all string/character elements. *)
      (* The largest element path is data(4)+range(8)+strLen(2) *)
    END; END; (* record  *)
  StackType = ARRAY [1..SmooFor1.MaxEvalStackDepth] OF StackElement;
  RealFunctionType = PROCEDURE(REAL) : REAL;

CONST
  StackElemSize = (SYSTEM.SIZE( StackElement) + 1 ) DIV 2 * 2;

  (**** The different length limits of the different strings is clumsy,
   ***  but at least there's a consistent limit of 80 for the user.
   ***  At present, we have 2 types of string constants, defined in SmooFor1:
   ***      MaxConstString = 8;  (implementation-bound; invisible to user)
   ***      MaxLongString  = 80; (arbitrary)
   ***  Two kinds of scalar string variable data, defined in SmooArrays:
   ***      MaxScalarChars = 28; (implementation-bound)
   ***      and LongScalarChars (no intrinsic maximum length)
   ***  Finally, we have the string array var, defined in SmooVariables (??!!):
   ***      MaxCharSize    = 80; (arbitrary, but bigger than
   ***                            DbaseDict.LongestFieldLength = 35)

   ***  We assume, here, that an array of length MaxLongString+1 can hold
   ***  any of the others, including 0C at end.
   ***  I don't think there's any necessary reason for MaxCharSize to be
   ***  greater than MaxScalarChars.
  *)
  (* Produce compile-time divide-by-zero error if assertion fails: *)
  AssertString =
      1 DIV ORD(  (SmooFor1.MaxLongString >= SmooArrays.MaxScalarChars)
                    AND
                  (SmooFor1.MaxLongString >= SmooVariables.MaxCharSize)
               );

  MaxCard = MAX(CARDINAL);
  MaxCardFloat = 65535.0;    (**** Non-portable = FLOAT(MAX(CARDINAL)) *)
  (* 5/19/96: Default range is 16* ratio of ranges (was MaxCard*ratio,
    which is much too high). Reason we use 16 instead of 256: we
    assume that variables being divided will tend to covary.
    Example: if input ranges are equal, ratio is 1, then quotient range
    is 16, and sensitivity is 1/4K. So a result of 16 will fit, and
    a result of 1/16 will be held with sensitivity of 1 part in 256.
  *)
  DefaultDivideRange = 16.0;

  NumArrayElemSize = SYSTEM.SIZE(CARDINAL);
  MaxArraySize = 48*1024;   (**** non-portable - ideally, this should be
                             *** almost 64KB, but EMS may require 5 pages
                             *** over 48K, so we'll stick w/this for now.
                             **** actually NdxFiles can't handle >32K. NB!
                             *)

  MaxNumArrayElements = MaxArraySize DIV NumArrayElemSize;
  LN10 = 2.302585093;
  RealTolerance = 1.0E-4;    (**** relative zero when comparing two reals *)
  CardTolerance = 6;         (**** effective zero when comparing two cards *)

VAR
  rangeOpPending : BOOLEAN;  (**** Makes non-reentrant; to make re-entrant,
                              make these and all related procs local to
                              CalcFormula. Or pass them always down. *)
  rangeOpValue   : REAL;
  errOpPending   : BOOLEAN;
  pendingErrCount : CARDINAL;
  globalOperator : SmooFor1.OperationType;       (* only used for err msgs. *)
  nGets          : CARDINAL; (* number of data arrays active.
                                only used during an operation *)
  nTempEnlists       : CARDINAL;  (* counts data arrays enlisted, and temp strings
                                recursive, but not re-entrant *)
  recursionLevel : CARDINAL;  (* recursive, not re-entrant *)
  globalReal     : REAL;      (* used for OpMod. *)

PROCEDURE Log10( x : REAL) : REAL;
BEGIN
  IF x <= 0.0 THEN
    RETURN 0.0
  END;
  RETURN MathLib0.ln(x) / LN10;
END Log10;


PROCEDURE Round( x : REAL) : REAL;
  VAR
    neg : BOOLEAN;
    y : REAL;
BEGIN
  neg := x < 0.0;
  y := ABS(x);
  IF y > MaxCardFloat THEN
    RETURN x;                (**** Don't try to round beyond card range. *)
  ELSE
    y := FLOAT(TRUNC( y + 0.5));
    IF neg THEN
      RETURN -y
    ELSE
      RETURN y;
    END;
  END; (* if ABS *)
END Round;


PROCEDURE RealMod( x : REAL) : REAL;
  (* x must be >= 0; globalReal must be >0 *)
  VAR
    y : REAL;
    yc : CARDINAL;
BEGIN
  y := x / globalReal + RealTolerance;
  IF y > MaxCardFloat THEN
    yc := MaxCard;
  ELSE
    yc := TRUNC(y);
  END;
  y := x - FLOAT(yc) * globalReal;
  IF y < 0.0 THEN
    RETURN 0.0;
  ELSE
    RETURN y;
  END;
END RealMod;


PROCEDURE FillLong( dst : SYSTEM.ADDRESS; nDst : CARDINAL;
                    src : SYSTEM.ADDRESS; nSrc : CARDINAL);
  (* fills destination by repeatedly copying an arbitrary source field *)
BEGIN
  IF nDst < nSrc THEN HALT END;
  LowLevel.Move( src, dst, nSrc);
  LowLevel.Move( dst, dst + nSrc, nDst - nSrc);
END FillLong;


PROCEDURE StringCopy( VAR src, dst : ARRAY OF CHAR; count : CARDINAL);
  (* Only use when you know length of src is at least count, and one
    of the following is true (does no checking):
    - the length of dst is at least count+1 (then adds a terminating 0C).
    - the length of dst and its declared type are both = count (no 0C).
    In particular, DO NOT use it when length(dst)<=count but its declared
    type is greater.
  *)
BEGIN
  LowLevel.Move( SYSTEM.ADR(src), SYSTEM.ADR(dst), count);
  IF count <= HIGH(dst) THEN
    dst[count] := 0C;
  END;
END StringCopy;



PROCEDURE CountGets( n : CARDINAL);
BEGIN
  INC( nGets, n);
END CountGets;


PROCEDURE XNewFormula
          (     destination  : SmooVariables.Variable;     (* in *)
            VAR formString   : ARRAY OF CHAR;              (* in *)
            VAR form         : SmooVariables.Formula       (* out *)
          )                  : BOOLEAN;       (* out - success/failure *)
  (* parse text formula, and return its coded representation.
    Destination is needed so circular references can be detected.
    Allocates memory for "form" if successful. If failure, form is undefined.
  *)
BEGIN
  RETURN SmooFor1.NewFormula( destination, formString, form);
END XNewFormula;


PROCEDURE XDisposeFormula( VAR form : SmooVariables.Formula);
  (* dispose of the storage associated with formula. *)
BEGIN
  SmooFor1.DisposeFormula( form);
END XDisposeFormula;




TYPE
  DependencyProcType = PROCEDURE( VAR SmooFor1.CodedStep) : BOOLEAN;

PROCEDURE TestDependency
          ( form             : SmooVariables.Formula;
            stepType         : SmooFor1.StepType;
            depProc          : DependencyProcType
          )                  : BOOLEAN;
  (* Does the formula depend on the variable, either directly or indirectly?
    (Local proc, used in FormulaDependsOnVariable/Transform/File.)
  *)
  VAR
    pFormula  : SmooFor1.PFormula;
    codedStep : SmooFor1.CodedStep;
    pSteps    : SmooFor1.PCodedSteps;
    i : CARDINAL;
    locked : BOOLEAN;
BEGIN
  pFormula := SmooFor1.ConvertFormulaToPointer( form);
  IF pFormula # NIL THEN
    locked := FALSE;
    WITH pFormula^ DO
      FOR i := 1 TO ORD(PFH.nSteps)  DO
        IF NOT locked THEN
          pSteps := VStorage.LockMem( PFH.stepsHandle);
          locked := TRUE;
        END;
        codedStep := pSteps^[i];
        IF codedStep.COS.step = stepType THEN
          VStorage.UnLockMem( PFH.stepsHandle);
          locked := FALSE;
          IF depProc( codedStep) THEN
            RETURN TRUE;
          END;
        END;
      END ; (* for *)
      IF locked THEN
        VStorage.UnLockMem( PFH.stepsHandle);
      END;
    END; (* with pFormula *)
  END;
  RETURN FALSE;
END TestDependency;


VAR
  (* used only in these procvars which are called from TestDependency;
     set in the FormulaDependsOn procs which follow these:
  *)
  tempVari   : SmooVariables.Variable;
  tempTrans  : SmooTransforms.Transform;
  tempFile   : SmooFileDefs.FileDef;

PROCEDURE StepDependsOnVar( VAR step : SmooFor1.CodedStep) : BOOLEAN;
BEGIN
  RETURN SmooVariables.Var1DependsOnVar2( step.COS.variable, tempVari);
END StepDependsOnVar;

PROCEDURE StepDependsOnTrans( VAR step : SmooFor1.CodedStep) : BOOLEAN;
BEGIN
  RETURN step.COS.transform = tempTrans;
END StepDependsOnTrans;

PROCEDURE StepDependsOnFile( VAR step : SmooFor1.CodedStep) : BOOLEAN;
BEGIN
  RETURN step.COS.fileDef = tempFile;
END StepDependsOnFile;


PROCEDURE XFormulaDependsOnVariable
          ( form  : SmooVariables.Formula;                 (* in *)
            vari  : SmooVariables.Variable                 (* in *)
          )       : BOOLEAN;            (* out - depends? *)
  (* Does the formula depend on the variable, either directly or indirectly? *)
BEGIN
  tempVari := vari;
  RETURN TestDependency( form, SetVariable, StepDependsOnVar);
END XFormulaDependsOnVariable;


PROCEDURE XFormulaDependsOnTransform
          ( form  : SmooVariables.Formula;                 (* in *)
            trans : SmooTransforms.Transform               (* in *)
          )       : BOOLEAN;            (* out - depends? *)
  (* Does the formula depend directly on the transform? *)
BEGIN
  tempTrans := trans;
  RETURN TestDependency( form, SetTransform, StepDependsOnTrans);
END XFormulaDependsOnTransform;


PROCEDURE XFormulaDependsOnFile
          ( form  : SmooVariables.Formula;                 (* in *)
            file  : SmooFileDefs.FileDef                   (* in *)
          )       : BOOLEAN;            (* out - depends? *)
  (* Does the formula depend directly on the file? *)
BEGIN
  tempFile := file;
  RETURN TestDependency( form, FilePrefix, StepDependsOnFile);
END XFormulaDependsOnFile;



PROCEDURE ArrayIsTemporary( VAR arrayInfo : SmooArrays.ArrayInfo    (* in *)
                          )               : BOOLEAN;
BEGIN
  RETURN SmooVariables.VariablesEqual( SmooVariables.NoVariable,
                                       arrayInfo.varID);
END ArrayIsTemporary;


PROCEDURE PreEnlistData
          ( VAR dataInfo : SmooArrays.ArrayInfo; (* in/out *)
                dataKind : SmooArrays.DataKind   (* in *)
          );
  (* Assumes that interval, nelems, arrayBytes, HiRange, startTime,
    charsPerElem, scalarValue, &/or scalarString are already set if defined
    for this kind.

    All temp arrays will be identified by nil varID and fileID. This even
    applies to arrays that are not specifically pre-enlisted, because
    the array must have come from another array; it can't have come from
    a named variable, so it must have come from another temp array, which
    will already be marked as temporary.
  *)
BEGIN
  dataInfo.varID  := SmooVariables.NoVariable;
  dataInfo.fileID := SmooFileDefs.NoFileDef;
  dataInfo.dataKind := dataKind;
  IF dataKind = SmooArrays.NumericArray THEN
    dataInfo.LoRange := 0.0;
  END;
  dataInfo.saveStatus := SmooArrays.SSVar;
END PreEnlistData;


PROCEDURE MemError( fatal : BOOLEAN);
BEGIN
  PassError.MemoryShortage("formula calculation", fatal);
END MemError;


PROCEDURE MakeTempSpace( VAR dataInfo : SmooArrays.ArrayInfo;  (* in/out *)
                         VAR data     : SmooArrays.DataArray;  (* out *)
                             dataKind : SmooArrays.DataKind;   (* in *)
                             elemSize : CARDINAL;              (* in *)
                             reusingArray : BOOLEAN            (* in *)
                          );
  (* Set up data area, save in array list, and return DatArray type. *)
  (* Assumes interval, nelems, arrayBytes already set. *)

  (* Speed tests show: Alloc/Dealloc pair costs 1 msec + 30 usec     ****
    for each area already alloc'd. Pool not critical for this draft, ***
    but would make a difference eventually. ***

    Info we need to keep, for each temp array:
      #elems, interval, actual data.
    The disadvantage is we go into the array module to create,
    modify, and erase arrays, perhaps too much overhead...
  *)
  VAR
    handle : VStorage.MemHandle;
BEGIN
  IF reusingArray THEN
    SmooArrays.ReuseTempArray( data, dataInfo);
  ELSE
    dataInfo.arrayBytes := dataInfo.nelems * elemSize;
    IF NOT VStorage.AllocMem( handle, dataInfo.arrayBytes) THEN
      MemError( TRUE);                (* fatal; *)
    END;
    PreEnlistData( dataInfo, dataKind);
    SmooArrays.EnlistArrayGivenHandle( handle, dataInfo, data);
    INC( nTempEnlists);
  END;
END MakeTempSpace;


PROCEDURE MakeTempSpaceNum( VAR dataInfo : SmooArrays.ArrayInfo;  (* in/out *)
                            VAR arrayElement : StackElement;      (* in/out *)
                                reusingArray : BOOLEAN            (* in *)
                          );
  (* Assumes interval, startTime, nelems already set in dataInfo.
     Assumes arrayElement.SEL.range already set.
     If re-using, then arrayElement.SEL.data should have been set to the
     temporary array. Sets more of dataInfo, and sets arrayElement.SEL.data (if
     not reusing) and SEL.type.

     If reusingArray, just has the effect of updating the array range
     and startTime.
  *)
BEGIN
  dataInfo.HiRange := arrayElement.SEL.range;
  MakeTempSpace( dataInfo, arrayElement.SEL.data, SmooArrays.NumericArray,
                   NumArrayElemSize, reusingArray);
  arrayElement.SEL.type := StackedCardArray;
END MakeTempSpaceNum;


PROCEDURE MakeTempSpaceChar( VAR dataInfo : SmooArrays.ArrayInfo;  (* in/out *)
                             VAR arrayElement : StackElement;      (* in/out *)
                                reusingArray : BOOLEAN            (* in *)
                          );
  (* Assumes interval, startTime, nelems already set in dataInfo.
     Assumes arrayElement.SEL.strLen already set.
     If re-using, then arrayElement.SEL.data should have been set to the
     temporary array. Sets more of dataInfo, and sets arrayElement.SEL.data (if
     not reusing) and SEL.type.
  *)
BEGIN
  dataInfo.charsPerElem := arrayElement.SEL.strLen;
  MakeTempSpace( dataInfo, arrayElement.SEL.data, SmooArrays.CharArray,
                 arrayElement.SEL.strLen, reusingArray);
  arrayElement.SEL.type := StackedCharArray;
END MakeTempSpaceChar;


PROCEDURE EnlistScalar
          ( VAR dataInfo   : SmooArrays.ArrayInfo;       (* in *)
                dataKind   : SmooArrays.DataKind;        (* in *)
            VAR dataOut    : SmooArrays.DataArray        (* out *)
          );
  VAR
    dumPtr     : SmooArrays.ArrayDataPointer;
BEGIN
  PreEnlistData( dataInfo, dataKind);
  dumPtr.pcards := NIL;
  SmooArrays.EnlistArray( dumPtr, dataInfo, dataOut);
  INC( nTempEnlists);
END EnlistScalar;


PROCEDURE EnlistNumScalar( xx : REAL; VAR dataOut : SmooArrays.DataArray);
  VAR
    arrayInfo  : SmooArrays.ArrayInfo;
BEGIN
  arrayInfo.scalarValue := xx;
  EnlistScalar( arrayInfo, SmooArrays.NumericScalar, dataOut);
END EnlistNumScalar;


PROCEDURE AllocStringMem
          ( VAR str          : SmooFor1.LongString;
            VAR handle       : VStorage.MemHandle;
                len          : CARDINAL
          )                  : BOOLEAN;
BEGIN
  IF NOT VStorage.AllocMem( handle, len+1) THEN
    MemError(FALSE);
    RETURN FALSE;
  END;
  VStorage.WriteMem( handle, 0, SYSTEM.ADR(str), len+1);
  RETURN TRUE;
END AllocStringMem;


PROCEDURE EnlistCharScalar
          ( VAR str          : SmooFor1.LongString;
            VAR dataOut      : SmooArrays.DataArray;
                len          : CARDINAL
          )                  : BOOLEAN;
  VAR
    arrayInfo  : SmooArrays.ArrayInfo;
BEGIN
  IF len <= SmooArrays.MaxScalarChars THEN
    StringCopy( str, arrayInfo.scalarString, len );
    EnlistScalar( arrayInfo, SmooArrays.CharScalar, dataOut);
  ELSE
    IF NOT AllocStringMem( str, arrayInfo.longStringHandle, len) THEN
      RETURN FALSE;
    END;
    arrayInfo.longStringSize   := len;
    EnlistScalar( arrayInfo, SmooArrays.LongCharScalar, dataOut);
  END;
  RETURN TRUE;
END EnlistCharScalar;



PROCEDURE OpErr1( msg : ARRAY OF CHAR) : BOOLEAN;
  VAR
    name : ARRAY [0..20] OF CHAR;
    str  : ARRAY [0..200] OF CHAR;
BEGIN
  IF globalOperator = NotAnOp THEN
    M2Strings.Concat( "Error returning formula result: ", msg, str);
  ELSE
    SmooFor1.NameOfOperation( globalOperator, name);
    StrEdit2.Concat4( "Error computing a formula, during '", name,
                      "' operation: ", msg, str);
  END;
  IF errOpPending THEN
    DiagLog.MsgEOL( str);
    INC( pendingErrCount);
  ELSE
    PassError.MessageBox1( str);
  END;
  RETURN FALSE;
END OpErr1;


PROCEDURE OpErr3( msg1, msg2, msg3 : ARRAY OF CHAR) : BOOLEAN;
  VAR
    erms : ARRAY [0..80] OF CHAR;
BEGIN
  StrEdit2.Concat4( msg1, msg2, msg3, "", erms);
  RETURN OpErr1( erms);
END OpErr3;


PROCEDURE IsOpErr( err : BOOLEAN; msg : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN err AND NOT OpErr1( msg);
END IsOpErr;


PROCEDURE CheckArrayIntervalsEqual( VAR info1, info2 : SmooArrays.ArrayInfo
                                   ) : BOOLEAN;
  VAR
    diff, sum : REAL;
BEGIN
  diff := info1.interval - info2.interval;
  IF diff # 0.0 THEN
    sum := info1.interval + info2.interval;
    IF (sum = 0.0) OR (ABS(diff/sum) > RealTolerance) THEN
      RETURN OpErr1( "Two input arrays have different time intervals");
    END;
  END;
  RETURN TRUE;
END CheckArrayIntervalsEqual;


PROCEDURE RangeForbidden( type : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN OpErr3( "Can't set the range of a ", type, " expression");
END RangeForbidden;


PROCEDURE Comparison
          ( operation    : SmooFor1.OperationType;  (* must be a comparison *)
            ii           : INTEGER                  (* must be  -1,0, or 1 *)
          )              : BOOLEAN;
BEGIN
  CASE operation OF
      OpLT : RETURN ii <  0;
    | OpLE : RETURN ii <= 0;
    | OpGT : RETURN ii >  0;
    | OpGE : RETURN ii >= 0;
    | OpEQ : RETURN ii  = 0;
    | OpNE : RETURN ii  # 0;
    ELSE HALT;
  END; (* case  *)
END Comparison;


PROCEDURE CardCompare( n1, n2 : CARDINAL) : INTEGER;
BEGIN
  IF n1 <= n2 THEN
    IF n2 - n1 > CardTolerance THEN
      RETURN -1;          (* n1 strictly less than n2 *)
    END;
  ELSE
    IF n1 - n2 > CardTolerance THEN
      RETURN 1;           (* n1 strictly greater than n2 *)
    END;
  END;
  RETURN 0;               (* n1 roughly equal to n2 *)
END CardCompare;


PROCEDURE ScalarOperation
          (     constant1,
                constant2    : REAL;                       (* in *)
                operation    : SmooFor1.OperationType;     (* in *)
            VAR result       : REAL                        (* out *)
          )                  : BOOLEAN;                    (* success? *)
  (* when used for unary op, uses first constant only. *)

  VAR
    y, x : REAL;
    nn : INTEGER;

  PROCEDURE SetResult( xx : REAL);
  BEGIN
    result := xx;
  END SetResult;

  PROCEDURE SetBool( b : BOOLEAN);
  BEGIN
    IF b THEN
      SetResult( 1.0);
    ELSE
      SetResult( 0.0);
    END;
  END SetBool; (* procedure *)

  PROCEDURE C1() : BOOLEAN;
  BEGIN
    RETURN constant1 # 0.0
  END C1;

  PROCEDURE C2() : BOOLEAN;
  BEGIN
    RETURN constant2 # 0.0
  END C2;


BEGIN (* procedure ScalarOperation *)
    CASE operation  OF
        OpAdd     : SetResult( constant1 + constant2);
      | OpSubtract: SetResult( constant1 - constant2);
      | OpMultiply: SetResult( constant1 * constant2);
      | OpDivide  :
          IF constant2 = 0.0 THEN
            RETURN OpErr1("scalar division by zero");
          END;
          SetResult( constant1 / constant2);
      | OpNeg : SetResult( -constant1);
      | OpMod :
          IF constant1 < 0.0 THEN
            RETURN OpErr1("negative number not allowed");
          END;
          SetResult( RealMod( constant1));
      | OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE :
          (**** Note about comparison operators:
          ***  We want two numbers to be considered equal when they are within
          ***  RealTolerance (ratio), so we have to
          ***  adjust all the other comparisons (LT, LE, etc) for consistency.
          *)
          y := constant1 - constant2;
          x := ABS(constant1) + ABS(constant2);
          IF (x = 0.0) OR (ABS(y/x) < RealTolerance) THEN
            nn := 0;
          ELSIF y > 0.0 THEN
            nn := 1;
          ELSE
            nn := -1;
          END;
          SetBool( Comparison( operation, nn));

      | OpAnd : SetBool( C1() AND C2() );
      | OpOr : SetBool( C1() OR C2() );

      (* unary ops use constant1 only: *)
      | OpNot: SetBool( NOT C1());
      | OpSqrt:
          IF constant1 < 0.0 THEN
            RETURN OpErr1("scalar square root of negative");
          END;
          SetResult( MathLib0.sqrt(constant1) );
      | OpLog10:
          IF constant1 <= 0.0 THEN
            RETURN OpErr1("scalar logarithm of negative or zero");
          END;
          SetResult( Log10( constant1));
      | OpRound: SetResult( Round(constant1));
      ELSE HALT;
    END ; (* case operation *)
    RETURN TRUE;
END ScalarOperation; (* procedure  *)


PROCEDURE RealToCard( x : REAL) : CARDINAL;
BEGIN
  IF x < 0.5 THEN
    RETURN 0;
  ELSIF x >= MaxCardFloat - 0.5 THEN
    RETURN MaxCard;
  ELSE
    RETURN TRUNC( x + 0.5);
  END;
END RealToCard;


PROCEDURE RealIsOK
          (     x            : REAL;             (* in *)
            VAR n            : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* success? *)
  (* rounds x into n. x<0 and x huge are errors.
   *)
BEGIN
  IF IsOpErr( x < 0.0,         "Illegal negative scalar value") OR
     IsOpErr( x > MaxCardFloat,
              "Scalar value is too large, compared to data range")
  THEN
    RETURN FALSE;
  END;
  n := TRUNC(x + 0.5);
  RETURN TRUE;
END RealIsOK;


PROCEDURE ConvertRealToRealRange
          (     xx           : REAL;             (* in *)
            VAR array        : StackElement      (* in *)
          )                  : REAL;
  (* Converts an unscaled number to the real value of what it would
    be were it a cardinal in the specified array.   *)
BEGIN
  RETURN xx * MaxCardFloat / array.SEL.range;
END ConvertRealToRealRange;



PROCEDURE ConvertRealToRange
          (     xx           : REAL;             (* in *)
            VAR array        : StackElement;     (* in *)
            VAR nn           : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* out - success *)
  (* checks if xx is within the specified range;
    If so, returns nn accordingly.
    Otherwise gives error message and returns false.
  *)
BEGIN
  RETURN RealIsOK( ConvertRealToRealRange( xx, array), nn);
END ConvertRealToRange;


PROCEDURE ApproximateRatio
          (     ratio        : REAL;             (* in *)
            VAR top, bot     : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* out *)
BEGIN
  IF ratio >= 0.0 THEN
    Numbers2.ApproximateRatio( ratio, top, bot);
    IF bot # 0 THEN
      RETURN TRUE;
    END;
  END;
  RETURN OpErr1(
    "Parameters have incompatible ranges or illegal negative values");
END ApproximateRatio;


PROCEDURE ApproximateRange
          (     xx           : REAL;             (* in *)
            VAR array        : StackElement;     (* in *)
            VAR top, bot     : CARDINAL          (* out *)
          )                  : BOOLEAN;          (* out *)
BEGIN
  RETURN ApproximateRatio( xx / array.SEL.range, top, bot);
END ApproximateRange;


PROCEDURE CardTruncAdd(a,b : CARDINAL) : CARDINAL;
  (* Add two cardinals; if the result would overflow, return MAXCARD. *)
(*$R-*)(*$T-*) (* seem to need both, to prevent function return error check. *)
BEGIN
  SYSTEM.SETREG( SYSTEM.AX, a);
  SYSTEM.SETREG( SYSTEM.BX, b);
  SYSTEM.CODE( 001H, 0D8H);          (*  ADD   AX, BX   *)
  SYSTEM.CODE( 073H, 003H);          (*  JNC   past next instruction   *)
  SYSTEM.CODE( 0B8H, 0FFH, 0FFH);    (*  MOV   AX, FFFF *)
  SYSTEM.CODE( 0C9H );               (*  LEAVE          *)
  SYSTEM.CODE( 0C2H, 004H, 000H);    (*  RET   4        *)
END CardTruncAdd;
(*$R=*)(*$T=*)


PROCEDURE PrepareBoolOutput
          ( VAR arrayOut     : StackElement;     (* in/out *)
            VAR trueValue    : CARDINAL          (* out *)
          )                  : BOOLEAN;
  (* If not rangeOpPending, output range will be set. If rangeOpPending, it
    is already set; returns false if it is set badly.
  *)
BEGIN
  IF rangeOpPending THEN
    IF (arrayOut.SEL.range < 1.0) OR (arrayOut.SEL.range > MaxCardFloat) THEN
      RETURN OpErr1(
" the range of a boolean (true/false) result must be between 1 and 65535");
    END
  ELSE
    arrayOut.SEL.range := 1.0;
  END;
  trueValue := RealToCard( MaxCardFloat / arrayOut.SEL.range);
  RETURN TRUE;
END PrepareBoolOutput;



PROCEDURE PrepareStartTime
          ( VAR infoIn    : SmooArrays.ArrayInfo;   (* in *)
            VAR infoOut   : SmooArrays.ArrayInfo;   (* in/out *)
                newStart  : REAL;
            VAR nDif      : CARDINAL;               (* out *)
            VAR operation : SmooFor1.OperationType  (* out *)
          )               : BOOLEAN;
  (* validates and sets new output start time and nelems. If new start is
    later than old start, changes operation to OpExtract and sets nDif
    to the number of input elements that will be skipped.
    Otherwise sets nDif to the number that will be filled before copying
    the input array.
    *)
  VAR
    nLag : LONGINT;
BEGIN
  infoOut.startTime := newStart;
  nLag := SmooArrays.LagCount( infoOut) - SmooArrays.LagCount( infoIn);
                                  (* both >= 0, so can't overflow. *)
  IF nLag >= 0L THEN
    (* the output start time is later than the input, so we extract. *)
    IF nLag >= VAL(LONGINT, infoIn.nelems) THEN
      RETURN OpErr1("New start time is after end of array");
    END;
    operation := OpElements;
    nDif := VAL(CARDINAL, nLag);
    DEC( infoOut.nelems, nDif);
  ELSE (* output precedes input, so we fill, then copy *)
    nDif := Numbers2.LongToCard( -nLag);
    IF MaxNumArrayElements - infoOut.nelems < nDif THEN
      RETURN OpErr1("New size is too big");
    END;
    INC( infoOut.nelems, nDif);
  END;
  RETURN TRUE;
END PrepareStartTime;


PROCEDURE AdjustSkipGen( skipA  : CARDINAL;
                      VAR infoA, infoOut : SmooArrays.ArrayInfo
                    ) : BOOLEAN;
  (* skipA is the number of points to be skipped in array A.
    The output count and startTime will be adjusted if necessary.
    NOTE: infoOut MUSt already have been initialized to one of the input
    arrays.
    *)
BEGIN
  IF skipA >= infoA.nelems THEN
    RETURN OpErr1(
      "No points to process; one input array ends before another starts");
  END;
  infoOut.nelems := Numbers.Min( infoOut.nelems, infoA.nelems - skipA);
  IF infoOut.startTime < infoA.startTime THEN
    infoOut.startTime := infoA.startTime;
  END;
  RETURN TRUE;
END AdjustSkipGen;


PROCEDURE SumAllPoints
          ( pIn : SmooArrays.CardArrayPointer;
            count : CARDINAL;
            whichOp : SmooFor1.OperationType;
            mult  : REAL    (* for OpSetRangeMean *)
          ) : REAL;
  (* Used for OpSum, OpMean, OpSDev, OpSetRangeMean functions. *)
  VAR
    rawSum, rawMean, xx, sum2, fCount : REAL;
    i : CARDINAL;
    longTot : LONGINT;
BEGIN
  fCount := FLOAT(count);
  sum2    := 0.0;
  longTot := 0L;
  FOR i := 1 TO count  DO
    INC(longTot, pIn^[i]);
  END;
  rawSum  := Numbers2.FloatLongInt( longTot);
  rawMean := rawSum / fCount;
  CASE whichOp OF
      OpSum :
        RETURN rawSum;

    | OpMean:
        RETURN rawMean;

    | OpSDev, OpSetRangeMean:
        FOR i := 1 TO count  DO
          xx := FLOAT(pIn^[i]);
          sum2 := sum2 + xx*xx;
        END;
        xx := MathLib0.sqrt(sum2/fCount - rawMean * rawMean);
        IF whichOp = OpSetRangeMean THEN
          xx := rawMean + mult*xx;
            (* result had been holding parm2 (the sdev multiplier) *)
        END;
        RETURN xx;
  END;
END SumAllPoints;


PROCEDURE AvgDev
          ( pIn           : SmooArrays.CardArrayPointer;
            count         : CARDINAL;
            centerScaled  : REAL
          )               : REAL;
  (* Used for OpADev, OpSetRangeMedian functions. *)
  VAR
    sum : REAL;
    i : CARDINAL;
BEGIN
  sum := 0.0;
  FOR i := 1 TO count  DO
    sum := sum + ABS( FLOAT(pIn^[i]) - centerScaled);
  END;
  RETURN sum / FLOAT(count);
END AvgDev;


PROCEDURE RawMedian
          ( pIn           : SmooArrays.CardArrayPointer;
            count         : CARDINAL
          )               : REAL;
  VAR
    n1, n2 : CARDINAL;
BEGIN
  MedianCard.Median( pIn^, count, n1, n2);
  RETURN (FLOAT(n1)+FLOAT(n2)) * 0.5;
END RawMedian;



PROCEDURE MixedOperation
          ( VAR arrayIn      : StackElement;               (* in *)
                realConstant : REAL;                       (* in *)
                auxConstant  : REAL;                       (* in - trinary op *)
                operation    : SmooFor1.OperationType;     (* in *)
            VAR arrayOut     : StackElement                (* out *)
          )                  : BOOLEAN;          (* success/failure *)
  (* compute result of operation where first operand is constant,
    and second is a data array.
    auxConstant is used only for trinary operations (OpIF).
    Note - this handles all permutations of basic operands, because
    multiplication and addition are commutative, and for division and
    subtraction, a constant second operand can be inverted, and the
    operation changed to multiplication or addition. This is done before
    this procedure is called.
  *)
  VAR
    infoIn, infoOut : SmooArrays.ArrayInfo;
    pIn, pOut : SmooArrays.CardArrayPointer; (* array element pointers *)
    count, i  : CARDINAL;  (* array element counters *)
    n1        : CARDINAL;  (* first numeric operand (from realConstant) *)
    n2        : CARDINAL;  (* second operand (usually not used). *)
    firstWidth: CARDINAL;  (* used in OpReduce *)
    extraCount: INTEGER;   (* used to adjust ExpandReduceArray *)
    bool1     : BOOLEAN;   (* first boolean operand (from realConstant) *)
    nTop, nTop2, nBot : CARDINAL;  (* for use with proc MulDiv *)
    trueValue : CARDINAL;  (* "true" value of output booleans. *)
    arrayPointerIn, arrayPointerOut : SmooArrays.ArrayDataPointer;
    arrayInIsTemp, outOverlaysIn : BOOLEAN;
    tempReal : REAL;   (* used in prescaling for Mul and Div. *)
    arrayMinusConst : BOOLEAN;         (* only relevant for OpAdd *)

  PROCEDURE BoolValue( bool : BOOLEAN) : CARDINAL;
    (* Return the scaled representation of the input boolean value. *)
  BEGIN
    IF bool THEN
      RETURN trueValue
    ELSE
      RETURN 0;
    END;
  END BoolValue;

  PROCEDURE ConvertRealConstantToN1( VAR array : StackElement) : BOOLEAN;
  BEGIN
    RETURN ConvertRealToRange( realConstant, array, n1);
  END ConvertRealConstantToN1;

  PROCEDURE ConvertAuxConstantToN2Out() : BOOLEAN;
  BEGIN
    RETURN ConvertRealToRange( auxConstant, arrayOut, n2);
  END ConvertAuxConstantToN2Out;


  PROCEDURE SetRealFunctionRange( realFunc : RealFunctionType);
    (* The default output range is realFunc(input range) *)
    VAR
      xx : REAL;
  BEGIN
    IF NOT rangeOpPending THEN
      xx := realFunc( arrayIn.SEL.range);
      IF xx <= 0.0 THEN
        xx := MaxCardFloat;
      END;
      arrayOut.SEL.range := xx;
    END;
  END SetRealFunctionRange;


  PROCEDURE CalcRealFunction( realFunc : RealFunctionType);
    (* Used in OpLog10, OpSqrt, OpRound, OpMod.
      Can be used for other functions.
      realFunc must accept all non-negative values,
      Requires that pIn, pOut, count be initialized.
      See proc SetRealFunctionRange for the setting of the output range.
      If that is not called, then the output range is
      not touched, so remains the same as input range.
    *)
    VAR
      i : CARDINAL;
      scale1, scale2 : REAL;
      pInLoc, pOutLoc : SmooArrays.CardArrayPointer;
  BEGIN
    (* local vars are faster than non-local. *)
    pInLoc    := pIn;
    pOutLoc   := pOut;
    scale1    := arrayIn.SEL.range / MaxCardFloat;
    scale2    := MaxCardFloat / arrayOut.SEL.range;
    FOR i := 1 TO count  DO
      pOutLoc^[i]:=
         RealToCard( realFunc( FLOAT(pInLoc^[i]) * scale1) * scale2);
    END;
  END CalcRealFunction;


  PROCEDURE ConstantOutput( nn : CARDINAL);
    VAR
      pOutLoc : SmooArrays.CardArrayPointer;
      i : CARDINAL;
  BEGIN
    pOutLoc := pOut;
    FOR i := 1 TO count  DO
      pOutLoc^[i] := nn;
    END;
  END ConstantOutput;


  PROCEDURE SetPrescaleConstants( topRatio : REAL) : BOOLEAN;
  BEGIN
    RETURN ApproximateRange( topRatio, arrayOut, nTop, nBot);
  END SetPrescaleConstants;


  PROCEDURE ComputeRangeRatio() : BOOLEAN;
  BEGIN
    RETURN SetPrescaleConstants( arrayIn.SEL.range);
  END ComputeRangeRatio;


  PROCEDURE ScaleInToOut( offset : CARDINAL);
    (* used in OpAdd, OpMultiply, OpIdentity, OpResize, OpElements.
      ** Don't try this with negative offset! (dest could destroy source).
    *)
    VAR
      i : CARDINAL;
  BEGIN
    IF nTop # nBot THEN
      FOR i := 1 TO count  DO
        pOut^[i] := Numbers2.MulDiv( pIn^[i + offset], nTop, nBot);
      END;
    ELSIF NOT outOverlaysIn THEN
      LowLevel.Move( SYSTEM.ADR(pIn^[1 + offset]), pOut,
                     count * NumArrayElemSize);
    END;
  END ScaleInToOut;


  PROCEDURE ScaleOut;
  BEGIN
    IF nTop # nBot THEN
      FOR i := 1 TO count  DO
        pOut^[i] := Numbers2.MulDiv( pOut^[i ], nTop, nBot);
      END;
    END;
  END ScaleOut;

  PROCEDURE IntervalMultipleOut( x : REAL ) : REAL;
    (* used in OpSetInterval *)
  BEGIN
    RETURN
      Numbers2.FloatLongInt(Numbers.R8ToL( x / infoOut.interval + 0.5)) *
      infoOut.interval;
  END IntervalMultipleOut;


  PROCEDURE ExpandReduceArray( MM, NN  : CARDINAL; extraCount : INTEGER);
    (* In effect, we expand by MM, then reduce by NN.
      extraCount is positive  (.lt. NN/2) if the output array starts before
      the input array; is negative (.gt. -NN/2) if it starts after.
    *)
    VAR
      j, k, inxIn, inxOut, num, sum : CARDINAL;

    PROCEDURE IncSum( jk : CARDINAL);
      (* Adds "jk" instances of "num" into the current sum (preaveraged by
        dividing by NN). Avoids cardinal overflow and wrong sum, when sum
        should be MaxCard but gets bigger from rounding.
      *)
      VAR
        ninc : CARDINAL;
    BEGIN
      ninc := Numbers2.MulDiv(num, jk, NN);
      IF sum < MaxCard - ninc THEN
        INC(sum, ninc);
      ELSE
        sum := MaxCard;
      END;
    END IncSum;

  BEGIN
    (** Here is the obvious code for small integers M and N,
     ** with no adjustment for non-matching start times. The
     ** actual code below is derived from this, but changing the
     ** inner loop into a multiplication (plus division to replace
     ** the final average). Thus M and N can be any cardinals,
     ** and there are no long operands, but the rounding takes place
     ** sooner, with some loss of accuracy. On each pass of the inner
     ** loop, we increment either the in or the out index, so we make
     ** no more than countIn + countOut (+1?) passes, regardless of
     ** the values of M and N.

    k := 0;
    inxIn := 0;
    FOR i := 1 TO countOut DO
      sumLong := VAL(LONGINT, N DIV 2);    // adjustment for rounding
      FOR j := 1 TO N DO
        IF k = 0 THEN
          INC(inxIn);
          num := pIn^[inxIn];    // we'll add this number, M times.
          k := M;
        END;
        DEC(k);                  // countdown to M
        INC(sumLong, num);
      END;   // for j
      pOut^[i] := Numbers2.LongDivCard( sumLong, N); // was the sum of N nums.
    END; // for i
    **)
    (* We may use the first element more or less times than normal, if the
      input starting time doesn't exactly fit the new interval size. *)
    IF extraCount >= 0 THEN (* the first element gets used extra times. *)
      num := pIn^[1]; (* this will be summed as we enter the loop. *)
      k := extraCount;
      IF CARDINAL(extraCount) <= MaxCard - MM THEN
        INC(k, MM); (* we can sum this element completely on the first round. *)
        inxIn := 1;
      ELSE
        inxIn := 0; (* to avoid oflo, will use pIn^[1] for 2nd round, of MM. *)
      END;
    ELSE (* we diminish or even skip some of the first input elements: *)
      extraCount := -extraCount;
      k := MM - CARDINAL(extraCount) MOD MM;
      inxIn := CARDINAL(extraCount) DIV MM + 1;
      num := pIn^[inxIn];
    END;
    FOR inxOut := 1 TO infoOut.nelems DO
      sum := 0;
      j := NN;  (* effective count of numbers to compose next result element *)
      LOOP
        IF k <= j THEN  (* note this is always true on first pass. *)
          IncSum(k);   (* this input element can be exhausted now. *)
          IF inxIn < count THEN (* if no more input nums, keep using last one *)
            INC(inxIn);
            num := pIn^[inxIn];
          END;
          DEC(j, k);
          k := MM;  (* effective count of using this input element. *)
          IF j = 0 THEN
            EXIT;
          END;
        ELSE
          IncSum(j); (* this output element has been filled now. *)
          DEC(k, j);
          EXIT;
        END;
      END; (* loop  *)
      pOut^[inxOut] := Numbers2.MulDiv( sum, nTop, nBot);
    END; (* for i *)
  END ExpandReduceArray;

  PROCEDURE ProcessComputedRange( relativeRange : REAL );
    (* avoid error messages by arbitrarily restricting new range *)
    CONST
      MinRelative = 10.0;
      MaxRelative = MaxCardFloat * MaxCardFloat / 10.0;
  BEGIN
    SmooArrays.ReleaseArrayData( arrayIn.SEL.data, FALSE);
    IF relativeRange < MinRelative THEN
      relativeRange := MinRelative;
    END;
    IF relativeRange > MaxRelative THEN
      relativeRange := MaxRelative;
    END;
    arrayOut.SEL.range := relativeRange * arrayIn.SEL.range / MaxCardFloat;
    IF NOT ComputeRangeRatio() THEN
      (* Approximates in.range/out.range = MaxCard / relativeRange, which by
        the above is between 1/6400 and 6400. *)
      HALT;
    END;
  END ProcessComputedRange;


BEGIN (* procedure MixedOperation *)
  (* determine size and location of input data. *)
  IF operation = OpArray THEN
    infoOut.interval := arrayIn.SEL.realConstant; (* actually not an array. *)
    infoOut.nelems := RealToCard( realConstant); (* we know is in 1..MaxCard *)
    IF infoOut.nelems > MaxNumArrayElements THEN
      RETURN OpErr1("Array size is too big");
    END;
    infoOut.startTime := 0.0;
    realConstant := auxConstant; (* for compatibility with OpConstant. *)
    operation := OpConstant;
    arrayInIsTemp := FALSE;
  ELSE
    SmooArrays.GetArrayInfo( arrayIn.SEL.data, infoIn);
    infoOut := infoIn;     (* copy size, interval, etc, from in to out. *)
    arrayInIsTemp := ArrayIsTemporary( infoIn );
  END; (* if *)
  count := infoOut.nelems;

  (* Do input and output scaling: *)
  IF rangeOpPending THEN
    IF (operation = OpSetRangeMean) OR (operation = OpSetRangeMedian) THEN
      RETURN OpErr1(
      "Should not be called immediately inside @SETRANGE operation");
    END;
    arrayOut.SEL.range := rangeOpValue;
  ELSIF operation = OpTimeIndex THEN
    (* we do this here b/c arrayIn.SEL.range is undefined if char array *)
    arrayOut.SEL.range := FLOAT(count);
  ELSIF operation = OpConstant THEN
    IF arrayIn.SEL.type = StackedCardArray THEN
      arrayOut.SEL.range := Numbers2.MaxReal(realConstant, arrayIn.SEL.range);
    ELSIF realConstant > 0.0 THEN
      arrayOut.SEL.range := realConstant;
    ELSE
      arrayOut.SEL.range := 1.0;
    END;
  ELSE
    arrayOut.SEL.range := arrayIn.SEL.range;     (* may be overridden below *)
  END;

  CASE operation OF
      OpAdd, OpSubtract :
        arrayMinusConst := (operation = OpAdd) AND (realConstant < 0.0);
        IF arrayMinusConst OR (operation = OpSubtract) THEN
          (* We will scale after subtracting, to avoid truncation. *)
          IF arrayMinusConst  THEN
            realConstant := -realConstant;
          END;
          IF NOT ConvertRealConstantToN1( arrayIn) THEN
            RETURN FALSE;
          END;
        ELSE
          (* we will scale before adding, to avoid overflow. *)
          IF NOT ConvertRealConstantToN1( arrayOut) THEN
            RETURN FALSE;
          END;
        END;
        IF NOT ComputeRangeRatio() THEN
          RETURN FALSE;
        END;
    | OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE :
        IF NOT PrepareBoolOutput( arrayOut, trueValue) OR
           NOT ConvertRealConstantToN1( arrayIn)
        THEN
          RETURN FALSE;
        END;
    | OpIF :
        (* OpIFNot is not needed when both alternatives are constants. *)
        IF NOT rangeOpPending THEN
          arrayOut.SEL.range := Numbers2.MaxReal( realConstant, auxConstant);
          IF arrayOut.SEL.range <= 0.0 THEN
            arrayOut.SEL.range := 1.0; (* for if both are neg or zero. *)
          END;
        END;
        IF NOT ConvertRealConstantToN1( arrayOut) OR
           NOT ConvertAuxConstantToN2Out()
        THEN
          RETURN FALSE;
        END;

    | OpAnd, OpOr, OpNot:
        IF NOT PrepareBoolOutput( arrayOut, trueValue) THEN
          RETURN FALSE;
        END;
        bool1 := realConstant # 0.0;

    | OpMultiply, OpIdentity :
        tempReal := arrayIn.SEL.range;
        IF operation = OpMultiply THEN
          tempReal := tempReal * realConstant;
        END;
        IF NOT rangeOpPending AND (tempReal > 0.0) THEN
          arrayOut.SEL.range := tempReal;
          (* Else, If input array is temporary, the input array will just
            be passed on unchanged. This is handled at the OpMultiply
            case later on.
          *)
        END;
        (* The number X was formerly held as
              MaxCard * X / oldRange.
           After the multiplication operation, it should be held as
              MaxCard * (X * realConstant) / newRange.
           So to get the new held value, we multiply the old held value by:
              realConstant * oldRange / newRange.
          *)
        IF NOT SetPrescaleConstants( tempReal) THEN
          RETURN FALSE;
        END;

    | OpDivide :
        tempReal := ConvertRealToRealRange( realConstant, arrayIn);
        IF NOT rangeOpPending THEN
          IF tempReal > 0.0 THEN
            (* so all non-zero input will work ok, newRange is
                  realConst / (oldRange/MaxCard)
            *)
            arrayOut.SEL.range := tempReal;
          ELSE
            arrayOut.SEL.range := arrayIn.SEL.range;
          END;
        END;
        (* The number X was formerly held as
              MaxCard * X / oldRange.
           After the division operation, it should be held as
              MaxCard * (realConstant / X) / newRange.
           So to get the new held value, we divide the old held value into:
              MaxCard^2 * realConstant / (oldRange * newRange)
           For use in MulDiv, we try to express this as accurately as possible
           as the product of two cardinals, top * top2. We do this by making
           top small, and top2 large, >=32K, so it, and therefore their
           product, can be good to one part in 32K or better).
        *)
        tempReal := tempReal / arrayOut.SEL.range;
        IF NOT RealIsOK( tempReal, nTop) THEN
          RETURN FALSE;
        END;
        IF nTop < MaxCard THEN
          INC(nTop);
        END;
        IF NOT RealIsOK( tempReal * MaxCardFloat / FLOAT(nTop), nTop2)
        THEN
          RETURN FALSE;
        END;

    | OpTimeIndex:
        IF NOT SetPrescaleConstants( MaxCardFloat) THEN
          RETURN FALSE;
        END;

    | OpConstant:
        IF NOT ConvertRealConstantToN1( arrayOut) THEN
          RETURN FALSE;
        END;

    (* adjust the output range for these functions: *)
    | OpSqrt :  SetRealFunctionRange( MathLib0.sqrt );
    | OpLog10 : SetRealFunctionRange( Log10 );
    | OpRound : ; (* range doesn't change for this function. *)
    | OpMod   :
        IF NOT rangeOpPending THEN
          arrayOut.SEL.range := globalReal;
        END;

    | OpReduce:
        (* n1 and n2 are reduce width and focus, respectively.
           They have already been checked for nonzero, non-huge.
        *)
        n1 := RealToCard( realConstant);
        n2 := RealToCard( auxConstant);
        IF (n1 > SmooSpec.MaxSort) OR (n1 < n2) THEN
          RETURN OpErr1("Invalid width or focus");
        END;
        IF rangeOpPending AND NOT ComputeRangeRatio() THEN
          RETURN FALSE;
        END;
        SmooCalTransform.PresizeReduction( n1, n2, infoIn, infoOut, firstWidth);

    | OpSetInterval:
        infoOut.interval := realConstant;
        IF NOT ApproximateRatio( realConstant/infoIn.interval, n1, n2) OR
           NOT ComputeRangeRatio()
        THEN
          RETURN FALSE;
        END;
        infoOut.startTime := IntervalMultipleOut( infoIn.startTime);
        infoOut.nelems :=
          RealToCard(
            ( IntervalMultipleOut( infoIn.startTime +
                                   infoIn.interval * FLOAT(infoIn.nelems) )
              - infoOut.startTime
            ) / infoOut.interval);
        IF infoOut.nelems  = 0 THEN
          RETURN OpErr1("New interval is too big");
        ELSIF infoOut.nelems  > MaxNumArrayElements THEN
          RETURN OpErr1("New interval is too small");
        END;
        extraCount := MathLib0.entier(
          (infoIn.startTime - infoOut.startTime) / infoIn.interval * FLOAT(n1)
          + 0.5);

    | OpSetRangeMean:
        SmooArrays.GetArrayPointer( arrayIn.SEL.data, arrayPointerIn,
                                    SmooArrays.Lock);
        ProcessComputedRange(
            SumAllPoints( arrayPointerIn.pcards, infoIn.nelems, operation,
                          realConstant));

    | OpSetRangeMedian:
        (**** NoLock Implicitly makes a copy of array so it can be modified: *)
        SmooArrays.GetArrayPointer( arrayIn.SEL.data, arrayPointerIn,
                                    SmooArrays.NoLock);
        tempReal := RawMedian( arrayPointerIn.pcards, count );
        (* on entry, 'realConstant' is multiplier for deviation: *)
        ProcessComputedRange(
            AvgDev( arrayPointerIn.pcards, count, tempReal) * realConstant +
            tempReal);

    | OpForceInterval:
        IF NOT ComputeRangeRatio() THEN
          RETURN FALSE;
        END;
        infoOut.interval := realConstant;

    | OpForceStartTime:
        IF NOT ComputeRangeRatio() THEN
          RETURN FALSE;
        END;
        infoOut.startTime := realConstant;

    | OpSetStartTime:
        IF NOT ( ComputeRangeRatio() AND
                 ConvertAuxConstantToN2Out() AND
                 PrepareStartTime( infoIn, infoOut, realConstant,
                                   n1, operation)
               )
        THEN
          RETURN FALSE;
        END;

    | OpResize:
        (* n1 and n2 are new # elems, and fill-in value, respectively.
           n1 has already been checked for nonzero, non-huge.
        *)
        n1 := RealToCard( realConstant);
        IF NOT ( ConvertAuxConstantToN2Out() AND
                 ComputeRangeRatio()
               )
        THEN
          RETURN FALSE;
        END;
        IF n1 > MaxNumArrayElements THEN
          RETURN OpErr1("New size is too big");
        END;
        infoOut.nelems := n1;

    | OpElements:
        (* n1 and n2 are first and last elems to keep.
          They have already been checked for nonzero, non-huge.
        *)
        n1 := RealToCard( realConstant);
        n2 := RealToCard( auxConstant);
        IF NOT ComputeRangeRatio()  OR
           IsOpErr( NOT Numbers.CardIsBetween(n1, n2, count),
                    "Index params are out of sequence or too large")
        THEN
          RETURN FALSE;
        END;
        DEC(n1, 1);
        infoOut.nelems := n2 - n1;
        infoOut.startTime := infoOut.startTime + infoOut.interval * FLOAT(n1);
    ELSE HALT;
  END; (* case *)

  (* If input data is temporary, then we can reuse the space for the
    output data. Otherwise, we will need to get new space for output.
    (Unless this is overridden during setup below).
  *)
  outOverlaysIn := arrayInIsTemp AND (infoOut.nelems = infoIn.nelems);

  (* NOTE: effective 2/2/95, we are NOT assuming that pIn^ can be modified;
    it may be locked in place, or it may be identical to pOut^.
  *)
  arrayOut.SEL.data := arrayIn.SEL.data;  (* only relevant if outOverlaysIn  *)
  (* infoOut was copied from infoIn above, setting some fields. *)
  MakeTempSpaceNum( infoOut, arrayOut, outOverlaysIn);
  IF (operation = OpConstant) OR (operation = OpTimeIndex) THEN
    CountGets(1);
    SmooArrays.GetArrayPointer( arrayOut.SEL.data, arrayPointerOut,
                                SmooArrays.Lock);
  ELSE
    CountGets(2);
    SmooArrays.Get2ArrayPointers( arrayIn.SEL.data, arrayOut.SEL.data,
                                  arrayPointerIn,   arrayPointerOut);
    pIn  := arrayPointerIn.pcards;
  END;
  pOut := arrayPointerOut.pcards;

  CASE operation  OF
  (*$R-*)
      OpAdd :
        IF arrayMinusConst THEN
          FOR i := 1 TO count  DO
            n2 := pIn^[i];
            IF n2 > n1 THEN
              DEC(n2, n1);
            ELSE
              n2 := 0;
            END;
            pOut^[i] := n2;
          END;
          ScaleOut;
        ELSE
          ScaleInToOut(0);
          FOR i := 1 TO count  DO
            pOut^[i] := CardTruncAdd( n1, pOut^[i]);
          END;
        END; (* if arrayMinusConst *)
    | OpSubtract :
        FOR i := 1 TO count  DO
          n2 := pIn^[i];
          IF n2 < n1 THEN
            pOut^[i] := n1 - n2;
          ELSE
            pOut^[i] := 0;
          END;
        END;
        ScaleOut;
  (*$R=*)
    | OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE :
        FOR i := 1 TO count  DO
          pOut^[i] := BoolValue(
                   Comparison( operation, CardCompare( n1, pIn^[i]) )
                               );
        END;

    | OpAnd, OpOr :
        (* If the constant operand is true (for OR) or false (for AND), then
           the operation result is uniformly true or false, respectively.
        *)
        IF bool1 = (operation = OpOr) THEN
          ConstantOutput( BoolValue( bool1 ));
        ELSE
          FOR i := 1 TO count  DO
            pOut^[i] := BoolValue( pIn^[i] # 0 );
          END;
        END;
    | OpNot:
        FOR i := 1 TO count  DO
          pOut^[i] := BoolValue( pIn^[i] = 0 );
        END;

    | OpIF :
        (* Beware temptation to prefill the output with n1; the output
          array may be identical to the input array.
        *)
        FOR i := 1 TO count  DO
          IF pIn^[i] # 0 THEN
            pOut^[i] := n1;
          ELSE
            pOut^[i] := n2;
          END;
        END;
    | OpMultiply, OpIdentity :
        ScaleInToOut(0);
    | OpDivide :
        FOR i := 1 TO count  DO
          pOut^[i] := Numbers2.MulDiv( nTop, nTop2, pIn^[i] );
        END;

    | OpSqrt:  CalcRealFunction( MathLib0.sqrt );
    | OpLog10: CalcRealFunction( Log10 );
    | OpRound: CalcRealFunction( Round );
    | OpMod:   CalcRealFunction( RealMod);
    | OpTimeIndex:
        FOR i := 1 TO count  DO
          pOut^[i] := Numbers2.MulDiv( i, nTop, nBot);
        END;
    | OpConstant:
        LowLevel.FillWord( pOut, count, n1);
    | OpReduce:
        SmooCalTransform.CalculateReduction( pIn, n1, n2, infoIn, infoOut,
                                             firstWidth, FALSE, pOut);
        IF rangeOpPending THEN
          FOR i := 1 TO infoOut.nelems DO
            pOut^[i] := Numbers2.MulDiv( pOut^[i], nTop, nBot);
          END;
        END;
    | OpSetInterval:
        ExpandReduceArray(n2, n1, extraCount);
    | OpForceStartTime,
      OpForceInterval,
      OpSetRangeMean,
      OpSetRangeMedian:
        ScaleInToOut(0);

    | OpSetStartTime: (* if start time increased, op was changed to OpElements.
                         Here, it decreased, so we fill, then move. *)
        LowLevel.FillWord( pOut, n1, n2);
        FOR i := 1 TO infoIn.nelems DO
          pOut^[n1 + i] := Numbers2.MulDiv(pIn^[i], nTop, nBot);
        END;
    | OpResize:
        count := Numbers.Min( count, infoOut.nelems);
        ScaleInToOut(0);
        FOR i := count + 1 TO infoOut.nelems DO
          pOut^[i] := n2;
        END;
    | OpElements:
        count := infoOut.nelems;
        ScaleInToOut(n1);

    ELSE HALT;
  END; (* case operation *)

  RETURN TRUE;
END MixedOperation;





PROCEDURE PrescaleAndSkip( inPlace : BOOLEAN;
                    VAR pIn : SmooArrays.CardArrayPointer; (* in/out *)
                    pOut    : SmooArrays.CardArrayPointer; (* in*)
                    count    : CARDINAL;
                    nToSkip  : CARDINAL;
                    top, bot : CARDINAL);
  (* If NOT inPlace, puts results in pOut and sets pIn to pOut.
    Does either prescaling (when top # bot) or pre-lagging (when nToSkip # 0)
    or both.
  *)
  VAR
    i : CARDINAL;
    pScaled : SmooArrays.CardArrayPointer;
BEGIN
  IF (top # bot) OR (nToSkip # 0) THEN
    IF inPlace THEN
      pScaled := pIn;
    ELSE
      pScaled := pOut;
    END;
    IF top # bot THEN
      FOR i := 1+nToSkip TO count  DO
        pScaled^[i-nToSkip] := Numbers2.MulDiv( pIn^[i], top, bot);
      END;
    ELSE
      FOR i := 1+nToSkip TO count  DO
        pScaled^[i-nToSkip] := pIn^[i];
      END;
    END;
    pIn := pScaled;
  END;
END PrescaleAndSkip;


PROCEDURE TwoArrayOperation
          ( VAR arrayIn1     : StackElement;               (* in *)
            VAR arrayIn2     : StackElement;               (* in *)
                auxConstant  : REAL;                       (* in - trinary op *)
                operation    : SmooFor1.OperationType;     (* in *)
            VAR arrayOut     : StackElement                (* out (+in:OpIF3 *)
          )                  : BOOLEAN;          (* success/failure *)
  (* may create an array, use an existing one, or release one,
    depending on whether arrayIn1 and arrayIn2 are temporary data.
    auxConstant is used only for trinary operations (OpIF, OpIFNot).
    for OpIF3, arrayOut is preset to boolean operand.
  *)
  VAR
    infoIn0, infoIn1, infoIn2, infoOut : SmooArrays.ArrayInfo;
    pIn0, pIn1, pIn2, pOut    : SmooArrays.CardArrayPointer;
    i, n1, n2 : CARDINAL;
    nTop1, nBot1, nTop2, nBot2 : CARDINAL;  (* used in prescaling. *)
    nTop3, nBot3 : CARDINAL; (* for postscaling subtraction. *)
    nLag0, nLag1, nLag2, maxLag : LONGINT; (* n points not present at start of
                                            array (from info.startTime). *)
    nSkip0, nSkip1, nSkip2 : CARDINAL; (* n points to skip at start of array.
                                         Is complement of nLag. *)
    trueValue : CARDINAL;  (* "true" value of output booleans. *)
    outOverlaysIn1, outOverlaysIn2 : BOOLEAN;
    in2IsTemp : BOOLEAN;
    arrayPointerIn0, arrayPointerIn1, arrayPointerIn2, arrayPointerOut :
              SmooArrays.ArrayDataPointer;
    senseOfIF : BOOLEAN;
    in1Scales : BOOLEAN;
    holdBool  : BOOLEAN;     (* OpOrCarry, OpExtract *)
    extractOrInterpol : BOOLEAN;
    forceCopy : CARDINAL;
    tempReal, scaler : REAL;          (* used in scaling Mult and Div *)


  PROCEDURE MaxInputRange() : REAL;
  BEGIN
     RETURN Numbers2.MaxReal( arrayIn1.SEL.range, arrayIn2.SEL.range);
  END MaxInputRange;


  PROCEDURE SetPrescaleConstants( resultRange : REAL) : BOOLEAN;
    (* Determine scaling factors for each of the input arrays, such that
      after application of the scaling factors, the two arrays will have
      the same range, resultRange

      Note:
      If the two input arrays have the same range, then they will be
      given the same scaling here.
      If the resultRange equals an input range, then the scaling factors
      will be equal and no scaling will actually be done.
    *)
  BEGIN
    RETURN ApproximateRatio( arrayIn1.SEL.range / resultRange, nTop1, nBot1)
           AND
           ApproximateRatio( arrayIn2.SEL.range / resultRange, nTop2, nBot2)
  END SetPrescaleConstants;



  PROCEDURE BoolValue( bool : BOOLEAN) : CARDINAL;
    (* Return the scaled representation of the input boolean value. *)
  BEGIN
    IF bool THEN
      RETURN trueValue
    ELSE
      RETURN 0;
    END;
  END BoolValue;

  PROCEDURE Extractable(ix : CARDINAL) : BOOLEAN;
    (* Used in OpExtract; logic is identical to proc SmoInterpol.Missing.
      ix is the index in the input data array. *)
    VAR
      indexBool : CARDINAL;
  BEGIN
    indexBool := ix + nSkip2;
    IF indexBool > nSkip1 THEN
      DEC(indexBool, nSkip1);
      IF indexBool <= infoIn2.nelems THEN
        RETURN pIn2^[indexBool] # 0; (* corresponding element from bool array *)
      END;
    END;
    RETURN holdBool;       (* bool value of third param (auxConstant) *)
  END Extractable;


  PROCEDURE AdjustSkip( skipA  : CARDINAL;
                        VAR infoA : SmooArrays.ArrayInfo
                     ) : BOOLEAN;
    (* skipA is the number of points to be skipped in array A.
      The output count and startTime will be adjusted if necessary.
      NOTE: infoOut MUSt already have been initialized to one of the input
      arrays.
      *)
  BEGIN
    RETURN AdjustSkipGen( skipA, infoA, infoOut);
  END AdjustSkip;

BEGIN (* procedure TwoArrayOperation *)
  (* Do input and output scaling: *)
  IF rangeOpPending THEN
    arrayOut.SEL.range := rangeOpValue;
  ELSE
    arrayOut.SEL.range := arrayIn1.SEL.range;    (* only for a few *)
  END;
  nTop1 := 0;   (* by default, no prescaling of 1st op needed. *)
  nBot1 := 0;
  nTop2 := 0;   (* by default, no prescaling of 2nd op needed. *)
  nBot2 := 0;
  nSkip1 := 0;  (* by default, both arrays have the same starting time. *)
  nSkip2 := 0;
  CASE operation OF
      OpAdd, OpSubtract, OpIF3, OpAppend :
        (* For addition, we will prescale to the output range; for
          subtraction, we will prescale to the max input range, then
          postscale to the output range.
        *)
        scaler := MaxInputRange();
        IF NOT rangeOpPending THEN
          (* default output range IS the max input range: *)
          arrayOut.SEL.range := scaler;
        END;
        IF operation = OpSubtract THEN
          IF NOT ApproximateRatio( scaler / arrayOut.SEL.range, nTop3, nBot3)
          THEN
            RETURN FALSE;
          END;
        ELSE
          scaler := arrayOut.SEL.range;
        END;
        IF NOT SetPrescaleConstants( scaler) THEN
          RETURN FALSE;
        END;
    | OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE :
        IF NOT PrepareBoolOutput( arrayOut, trueValue) OR
           NOT SetPrescaleConstants( MaxInputRange() )
        THEN
          RETURN FALSE;
        END;
    | OpIF, OpIFNot :
        IF NOT rangeOpPending THEN
          arrayOut.SEL.range :=
            Numbers2.MaxReal( arrayIn2.SEL.range, auxConstant);
        END;
        IF NOT ConvertRealToRange( auxConstant, arrayOut, n2) OR
           NOT ApproximateRange( arrayIn2.SEL.range, arrayOut, nTop2, nBot2)
        THEN
          RETURN FALSE;
        END;
    | OpAnd, OpOr, OpNot, OpOrCarry:
        IF NOT PrepareBoolOutput( arrayOut, trueValue) THEN
          RETURN FALSE;
        END;
    | OpMultiply :
        tempReal := arrayIn1.SEL.range * arrayIn2.SEL.range;
        IF NOT rangeOpPending THEN
          arrayOut.SEL.range := tempReal;
        END;
        scaler := tempReal / (arrayOut.SEL.range * MaxCardFloat)
    | OpDivide :
        tempReal := arrayIn1.SEL.range / arrayIn2.SEL.range;
        IF NOT rangeOpPending THEN
          arrayOut.SEL.range := tempReal * DefaultDivideRange;
        END;
        scaler := ConvertRealToRealRange( tempReal, arrayOut);
    | OpInterpol,
      OpExtract :
        IF NOT ApproximateRange( arrayIn1.SEL.range, arrayOut, nTop1, nBot1)
        THEN
          RETURN FALSE;
        END;

    ELSE HALT;
  END; (* case *)

  SmooArrays.GetArrayInfo( arrayIn1.SEL.data, infoIn1);
  SmooArrays.GetArrayInfo( arrayIn2.SEL.data, infoIn2);
  in2IsTemp      := ArrayIsTemporary( infoIn2 );
  IF NOT CheckArrayIntervalsEqual( infoIn1, infoIn2) THEN
    RETURN FALSE;
  END;

  infoOut := infoIn1;    (* so unspecified fields will be same as input *)
  outOverlaysIn1 := FALSE;
  outOverlaysIn2 := FALSE;
  extractOrInterpol := FALSE;
  IF operation = OpAppend THEN (* should be ok with lagged array, no change *)
    INC(infoOut.nelems, infoIn2.nelems);
    IF infoOut.nelems > MaxNumArrayElements THEN
      RETURN OpErr1("Too many elements in the combined array");
    END;
  ELSE (* not append *)
    nLag1 := SmooArrays.LagCount( infoIn1);
    nLag2 := SmooArrays.LagCount( infoIn2);
    maxLag := Numbers2.MaxLong(nLag1, nLag2);
    nSkip1 := Numbers2.LongToCard( maxLag - nLag1);
    nSkip2 := Numbers2.LongToCard( maxLag - nLag2);
    IF operation = OpExtract THEN
      extractOrInterpol := TRUE;
      SmooArrays.GetArrayPointer( arrayIn2.SEL.data, arrayPointerIn2,
                                  SmooArrays.Lock);
      pIn2 := arrayPointerIn2.pcards;
      (* third param is bool which tells how to interpret the missing head or
         tail (if any) of the bool array. If true, extract them all too.  *)
      holdBool := auxConstant # 0.0;
      infoOut.nelems := 0;
      (* do a practice extraction, to calculate size of arrayOut. *)
      FOR i := 1 TO infoIn1.nelems  DO
        IF Extractable(i) THEN
          IF infoOut.nelems = 0 THEN
            infoOut.startTime := infoOut.startTime + infoOut.interval * FLOAT(i-1);
          END;
          INC(infoOut.nelems);
        END;
      END;
      SmooArrays.ReleaseArrayData( arrayIn2.SEL.data, FALSE);
      IF infoOut.nelems = 0 THEN
        RETURN OpErr1("No elements were extracted");
      END;
    ELSIF operation = OpIF3 THEN
      (* Because this is really an operation w/3 input arrays, not 2, we
        kluge and use arrayOut to hold the specs for what is actually
        parm1 but which we call parm0 here: the boolean array.
        Therefore we must not mess with arrayOut before this point.

        Since the output array is already fully committed, we do not try to
        overlay arrayOut over in0; we get a completely new pointer to in0,
        after which arrayOut can be used normally for output, prescaling, etc.
      *)
      SmooArrays.GetArrayInfo( arrayOut.SEL.data, infoIn0);
      IF NOT CheckArrayIntervalsEqual( infoIn1, infoIn0) THEN
        RETURN FALSE;
      END;
      nLag0 := SmooArrays.LagCount( infoIn0);
      maxLag := Numbers2.MaxLong(maxLag, nLag0);
      nSkip0 := Numbers2.LongToCard( maxLag - nLag0);
      nSkip1 := Numbers2.LongToCard( maxLag - nLag1);
      nSkip2 := Numbers2.LongToCard( maxLag - nLag2);
      IF NOT ( AdjustSkip( nSkip1, infoIn1) AND
               AdjustSkip( nSkip2, infoIn2) AND
               AdjustSkip( nSkip0, infoIn0)
             )
      THEN
        RETURN FALSE;
      END;
      CountGets(1);
      SmooArrays.GetArrayPointer( arrayOut.SEL.data, arrayPointerIn0,
                                  SmooArrays.NoLock);
      pIn0 := arrayPointerIn0.pcards;
    ELSIF operation = OpInterpol THEN
      (* for OpInterpol, the starting time and count are not adjusted *)
      extractOrInterpol := TRUE;
    ELSIF NOT ( AdjustSkip( nSkip1, infoIn1) AND
                AdjustSkip( nSkip2, infoIn2)
              )
    THEN
      RETURN FALSE;
    END; (* if operation *)
    (* All ops end up here except append. Output will overlay in1 or in2
      if one of these is temporary data and is the correct size. *)
    outOverlaysIn1 := ArrayIsTemporary( infoIn1 ) AND
                      (infoOut.nelems = infoIn1.nelems);
    outOverlaysIn2 := NOT outOverlaysIn1 AND in2IsTemp AND
                      (infoOut.nelems = infoIn2.nelems) AND
                      ( NOT extractOrInterpol OR (nSkip1 = 0));
                       (* avoid Interpol or Extract overwriting lagged bool array *)
    IF outOverlaysIn1 THEN
      arrayOut.SEL.data := arrayIn1.SEL.data;
    ELSIF outOverlaysIn2 THEN
      arrayOut.SEL.data := arrayIn2.SEL.data;
    END;
  END; (* if operation *)

  MakeTempSpaceNum( infoOut, arrayOut, outOverlaysIn1 OR outOverlaysIn2);

  (*  There's got to be an easier way to explain the following!
    The code is actually quite simple. Probably better to skip the
    explanation, study the code, then come back and read the explanation
    if you want.

    If In1 needs scaling:
      If In1 is a temp, then outOverlaysIn1 and we can scale in place = Out.
      If In1 is a var, then
        If In2 is a temp, then outOverlaysIn2, so we must FORCE COPY of In1
          and scale in place.
        If In2 is a var, then out is a new var, so we can scale into Out.

    If In2 needs scaling:
      If In2 is a temp, we can scale in place.
      If In2 is a var, then see if Out is available for scaling:
        If In1 is a temp, then outOverlaysIn1, so Out is not available.
        If In1 is a var and needs scaling, then Out is not available.
        In these cases, we must FORCE COPY of In2 and scale in place.

        Otherwise (In1 is a var w/o scaling), we can scale into out.

    To visualize the situation when in2Scaled:
    draw a Venn diagram, with the universe of in2Scaled, and
    three overlapping circles for outOverlaysIn1, in2IsTemp, and in1Scaled.
    Note that outOverlaysIn2 = In2IsTemp - outOverlaysIn1).
    (Using "+" for OR and "-" for AND NOT)
    This Venn diagram is not used to understand in1Scaled, only in2Scaled:

    In summary, assuming in1Scaled and in2Scaled respectively,
    we force a copy of an input array when:
      1:  outOverlaysIn2
      2:  (outOverlaysIn1 + In1Scales) - in2IsTemp

    And, again assuming in1Scaled and in2Scaled respectively,
    we prescale in place when:
      1:  outOverlaysIn2
      2:  in2IsTemp + outOverlaysIn1 + in1Scaled
          (i.e. whenever we force copy of In2, plus when In2 is temp.)

    Below, if in1Scaled:
      we tell Prescale to scale In1 in place if outOverlaysIn2.
      Otherwise we scale to Out, then set pIn1 := pOut
    Therefore, after this possible prescale, pOut = pIn1 when
        outOverlaysIn1 OR (in1Scaled AND NOT outOverlaysIn2)

    Then, if in2Scaled:
      we tell Prescale to scale In2 in place if pOut = pIn1, which, as just
      stated, is equal to:
        outOverlaysIn1 + (in1Scaled - outOverlaysIn2)
      But pOut = pIn2 when outOverlaysIn2, so we will actually be scaling
      in place then too, so overall, we are scaling in place when:
         outOverlaysIn1 + (in1Scaled - outOverlaysIn2) + outOverlaysIn2
       = outOverlaysIn1 + in1Scaled + outOverlaysIn2
       = outOverlaysIn1 + in1Scaled + (in2IsTemp - outOverlaysIn1)
       = outOverlaysIn1 + in1Scaled + in2IsTemp
      which is exactly when we decided we would prescale in place, above.


    Another note:

    When both In1 and In2 need prescaling, AND they are the same array
    (this can only happen for OpAdd and OpSubtract, because comparisons
    between equals don't scale at all, and OpIF doesn't scale in1):
    Then they are not temporary (because each temp array is unique).
    Then we can scale them (it) just once (into Out), avoiding both
    an unnecessary extra array copy, and also error of double scaling.
    **** Based on assumption that they both need same prescaling, true.

  *)
  forceCopy := 0;
  in1Scales := (operation # OpInterpol) AND ((nTop1 # nBot1) OR (nSkip1 # 0));
  IF in1Scales AND outOverlaysIn2 THEN
    forceCopy := 1; (* force array1 to be copied so we can scale it in place. *)
    (* in2 is temp, in1 is not, so it is ok to skip the next tests: *)
  ELSIF (nTop2 # nBot2) OR (nSkip2 # 0) THEN
    IF in1Scales AND (arrayIn1.SEL.data = arrayIn2.SEL.data) THEN
      (* In1 will be scaled into Out, so In2 should point there too.
        Note that if they are the same, then there won't be any lag. *)
      arrayIn2.SEL.data := arrayOut.SEL.data;
      nTop2 := nBot2;      (* avoid double scaling of In1 = In2. *)
    ELSIF NOT in2IsTemp AND (outOverlaysIn1 OR in1Scales) THEN
      forceCopy := 2;  (* force array2 to be copied so we can scale it in place. *)
    END;
  END;
  CountGets(3);
  SmooArrays.Get3ArrayPointers(
                  arrayIn1.SEL.data, arrayIn2.SEL.data, arrayOut.SEL.data,
                  arrayPointerIn1,   arrayPointerIn2,   arrayPointerOut,
                  forceCopy);

  pIn1 := arrayPointerIn1.pcards;
  pIn2 := arrayPointerIn2.pcards;
  pOut := arrayPointerOut.pcards;

  (* To avoid unnecessary array allocation, we prescale into the output
    array once if possible. Here, the first param, "inPlace", is true
    if we can't prescale into output (must prescale in place).
    We must scale array 1 in place if array2 is identical to arrayOut.
    Then, we must scale array 2 in place if array1 is.
    Scaling in place for one array is guaranteed by the forceCopy
    parameter in the mumbo-jumbo described above.
    WARNING (8/97): now that Prescale also skips the first nSkip_ elements
    of the array, we can no longer use .nelems as the count of valid data;
    must use .nelems - nSkip.
  *)
  IF NOT extractOrInterpol THEN
    PrescaleAndSkip( outOverlaysIn2, pIn1, pOut, infoIn1.nelems, nSkip1,
                     nTop1, nBot1);
    PrescaleAndSkip( pIn1 = pOut,    pIn2, pOut, infoIn2.nelems, nSkip2,
                     nTop2, nBot2);
  END;

  CASE operation  OF
    (*$R-*)
      OpAdd :
        FOR i := 1 TO infoOut.nelems  DO
          pOut^[i] := CardTruncAdd( pIn1^[i], pIn2^[i]);
        END;
    | OpSubtract :
        FOR i := 1 TO infoOut.nelems  DO
          n1 := pIn1^[i];
          n2 := pIn2^[i];
          IF n2 < n1 THEN
            pOut^[i] := Numbers2.MulDiv( n1 - n2, nTop3, nBot3);
          ELSE
            pOut^[i] := 0;
          END;
        END;
    (*$R=*)

    | OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE :
        FOR i := 1 TO infoOut.nelems  DO
          pOut^[i] := BoolValue(
                   Comparison( operation, CardCompare( pIn1^[i], pIn2^[i]) )
                               );
        END;

    | OpAnd :
        FOR i := 1 TO infoOut.nelems  DO
          pOut^[i] := BoolValue(  (pIn1^[i] # 0) AND (pIn2^[i] # 0) );
        END;
    | OpOr :
        FOR i := 1 TO infoOut.nelems  DO
          pOut^[i] := BoolValue(  (pIn1^[i] # 0) OR (pIn2^[i] # 0) );
        END;
    | OpOrCarry :
        (* output is true if first op is true, or if second op is true
           and previous output element was true.
        *)
        holdBool := FALSE;
        FOR i := 1 TO infoOut.nelems  DO
          holdBool := (pIn1^[i] # 0) OR (holdBool AND (pIn2^[i] # 0));
          pOut^[i] := BoolValue( holdBool );
        END;

    | OpIF, OpIFNot :
        (* Here, pIn2 is the second param (the TRUE alternative),
          and n2 is the third param (FALSE alternative);
          (except reverse 2 and 3 for IFNot.)
          **** Here and in OpIF3, we could save time by knowing which array
          ***  already occupies the output space. But this could be tricky.
        *)
        senseOfIF := operation = OpIF;
        FOR i := 1 TO infoOut.nelems  DO
          IF (pIn1^[i] # 0) = senseOfIF THEN
            pOut^[i] := pIn2^[i];
          ELSE
            pOut^[i] := n2;
          END;
        END;
    | OpIF3 :
        (* Here, pIn1 is the second param (the TRUE alternative) and
          pIn2 is the third param (FALSE alternative).
        *)
        FOR i := 1 TO infoOut.nelems  DO
          IF pIn0^[i+nSkip0] # 0 THEN
            pOut^[i] := pIn1^[i];
          ELSE
            pOut^[i] := pIn2^[i];
          END;
        END;

    | OpMultiply :
        FOR i := 1 TO infoOut.nelems  DO
          pOut^[i] := RealToCard( FLOAT(pIn1^[i]) * FLOAT(pIn2^[i]) * scaler);
        END;
    | OpDivide :
        FOR i := 1 TO infoOut.nelems  DO
          n2 := pIn2^[i];
          IF n2 = 0 THEN
            n1 := MaxCard;
          ELSE
            n1 := RealToCard( FLOAT(pIn1^[i]) / FLOAT(n2) * scaler);
          END;
          pOut^[i] := n1;
        END;
    | OpInterpol :
        SmoInterpolate.InterpCard( pIn1, pIn2, pOut, (**** alias arrays*)
                                   infoIn1.nelems, nSkip1,
                                   infoIn2.nelems, nSkip2,
                                   auxConstant # 0.0);
        IF nTop1 # nBot1 THEN
          FOR i := 1 TO infoOut.nelems  DO
            pOut^[i] := Numbers2.MulDiv( pOut^[i], nTop1, nBot1);
          END;
        END;

    | OpExtract :
        n1 := 0;
        FOR i := 1 TO infoIn1.nelems  DO
          IF Extractable(i) THEN
            INC(n1);
            pOut^[n1] := Numbers2.MulDiv( pIn1^[i], nTop1, nBot1);
          END;
        END;

    | OpAppend :
        (* Move second array first in case it was prescaled into Out. *)
        IF pIn2 = pOut THEN
          LowLevel.ShiftArrayRight( pOut, infoOut.arrayBytes,
                                    infoIn1.arrayBytes);
        ELSE
          LowLevel.Move( pIn2, SYSTEM.ADDRESS( pOut) + infoIn1.arrayBytes,
                         infoIn2.arrayBytes);
        END;
        IF pIn1 # pOut THEN
          LowLevel.Move( pIn1, pOut, infoIn1.arrayBytes);
        END;

    ELSE HALT;
  END; (* case *)

  RETURN TRUE;
END TwoArrayOperation;


PROCEDURE ArrayToScalarOperation
          ( VAR arrayIn      : StackElement;               (* in *)
                operation    : SmooFor1.OperationType;     (* in *)
            VAR result       : REAL;                       (* in/out *)
            VAR alreadyReleased : BOOLEAN        (* in/out- defaults false *)
          )                  : BOOLEAN;          (* success/failure *)
  VAR
    infoIn : SmooArrays.ArrayInfo;
    arrayPointerIn : SmooArrays.ArrayDataPointer;
    pIn    : SmooArrays.CardArrayPointer;
    count  : CARDINAL;  (* array element count *)
    i, n1, n2 : CARDINAL;
    arrayInIsTemp : BOOLEAN;

  PROCEDURE LockPointer;
  BEGIN
    CountGets(1);
    SmooArrays.GetArrayPointer( arrayIn.SEL.data, arrayPointerIn,
                                SmooArrays.Lock);
  END LockPointer;

  PROCEDURE RealResult( xx : REAL);
  BEGIN
    result := xx * arrayIn.SEL.range / MaxCardFloat;
  END RealResult;

  PROCEDURE BoolOrCardResult( boolOp : SmooFor1.OperationType);
    (* n1 holds the result of the min or max of the array. *)
  BEGIN
    IF operation # boolOp THEN
      RealResult( FLOAT(n1));
    ELSIF n1 # 0 THEN
      result := 1.0;
    ELSE
      result := 0.0;
    END;
  END BoolOrCardResult;

BEGIN (* procedure ArrayToScalarOperation *)
  (* determine size and location of input data. *)
  SmooArrays.GetArrayInfo( arrayIn.SEL.data, infoIn);
  arrayInIsTemp := ArrayIsTemporary( infoIn);
  count  := infoIn.nelems;
  CASE operation OF
      OpSum, OpMean, OpSDev:
        LockPointer;
        RealResult( SumAllPoints(arrayPointerIn.pcards, count, operation, 0.0));

    | OpADev:
        LockPointer;
        (* on entry, 'result' is central value from which devs are calcd. *)
        RealResult( AvgDev( arrayPointerIn.pcards, count,
                            ConvertRealToRealRange( result, arrayIn)
                          ));

    | OpMedian:
        (* don't lock unless temp array: it will be modified (re-ordered) *)
        IF arrayInIsTemp THEN
          LockPointer;
        ELSE
          (**** Implicitly makes a copy of array so it can be modified: *)
          CountGets(1);
          SmooArrays.GetArrayPointer( arrayIn.SEL.data, arrayPointerIn,
                                      SmooArrays.NoLock);
        END;
        RealResult( RawMedian(arrayPointerIn.pcards, count ));

    | OpMax, OpAny:
        LockPointer;
        pIn  := arrayPointerIn.pcards;
        n1 := 0;
        FOR i := 1 TO count  DO
          n1 := Numbers.Max(pIn^[i], n1);
        END;
        BoolOrCardResult( OpAny);
    | OpMin, OpAll :
        LockPointer;
        pIn  := arrayPointerIn.pcards;
        n1 := MaxCard;
        FOR i := 1 TO count  DO
          n1 := Numbers.Min(pIn^[i], n1);
        END;
        BoolOrCardResult( OpAll);
    | OpCount:
        alreadyReleased := TRUE;
        result := FLOAT(count);
    | OpInterval:
        alreadyReleased := TRUE;
        result := infoIn.interval;
    | OpStartTime:
        alreadyReleased := TRUE;
        result := infoIn.startTime;
    | OpGetRange:
        alreadyReleased := TRUE;
        result := arrayIn.SEL.range;
    ELSE HALT;
  END;
  RETURN TRUE;
END ArrayToScalarOperation;


PROCEDURE OneCharArrayOperation
          ( VAR arrayIn    : StackElement;  (* param 1*)
                const2     : CARDINAL;      (* usually param2 if integer*)
                real2      : REAL;          (* usually param2 if real. *)
                const3     : CARDINAL; (* param3 if num, else len(str3) *)
            VAR const3Str  : SmooFor1.LongString;        (* param3 if str *)
            operation      : SmooFor1.OperationType;     (* in *)
            VAR arrayOut   : StackElement                (* data out *)
          )                : BOOLEAN;
  (* Used for :
      OpResize    :  "CA=CA,IS,CS."
      OpElements  :  "CA=CA,IS,IS."
      OpSetStartTime:   "CA=CA,NS,CS"
      OpForceStartTime: "CA=CA,NS."
      OpForceInterval:  "CA=CA,NS."
      OpUpper     :  "CA=CA."
      OpLower     :  "CA=CA."
      OpIdentity  :  "CA=CA."
      OpConstant  :  actually "CA=CS,*A.", but effectively "CA=CA,xx,CS."
      OpArray     : actually "CA=PS,JS,CS", but real2 & const2 used oddly.

    All of which have one array in and out; usually but not always the same
    number of elements; always the same string length except in OpConstant.
  *)
  VAR
    infoIn  : SmooArrays.ArrayInfo;
    infoOut : SmooArrays.ArrayInfo;
    outOverlaysIn : BOOLEAN;
    arrayPointerIn, arrayPointerOut : SmooArrays.ArrayDataPointer;
    charOffset, charOffset2 : CARDINAL;
    copyBytes : CARDINAL;
    charVal : CHAR;

  PROCEDURE CheckSize() : BOOLEAN;
  BEGIN
    RETURN CheckCharResultSize( arrayOut.SEL.strLen, TRUE, infoOut.nelems);
  END CheckSize;

  PROCEDURE CheckResize() : BOOLEAN;
    (* used in OpResize and OpSetStartTime *)
    VAR
      nTemp   : INTEGER;
  BEGIN
    IF NOT CheckSize() THEN
      RETURN FALSE;
    END;
    nTemp := INTEGER(arrayOut.SEL.strLen) - INTEGER(const3);
    IF nTemp < 0 THEN
      RETURN OpErr1("Third parameter is longer than the original strings");
    ELSIF nTemp > 0 THEN
      StrEdit.InsertTimes( BlankChar, const3Str, const3, nTemp);
    END;
    RETURN TRUE;
  END CheckResize;

  PROCEDURE FillWithConstant( ix : CARDINAL );
    (* ix is the 0-based index of the destination area to be filled.
      Used in OpSetStartTime and OpResize. *)
  BEGIN
    FillLong( SYSTEM.ADR( arrayPointerOut.pchars^[ix + 1]),
              infoOut.arrayBytes - copyBytes,
              SYSTEM.ADR( const3Str), arrayOut.SEL.strLen);
  END FillWithConstant;

BEGIN (* procedure OneCharArrayOperation *)
  IF operation = OpArray THEN
    infoOut.interval := real2;
    infoOut.nelems := const2;
    infoOut.startTime := 0.0;
  ELSE
    SmooArrays.GetArrayInfo( arrayIn.SEL.data, infoIn);
    arrayOut := arrayIn;       (* strLen is same; data may be the same. *)
    infoOut := infoIn;
  END;
  charOffset := 0;
  charOffset2 := 0;
  CASE operation OF
      OpResize:
        infoOut.nelems := const2;
        IF NOT CheckResize() THEN
          RETURN FALSE;
        END;
    | OpForceInterval:
        infoOut.interval := real2;
    | OpForceStartTime:
        infoOut.startTime := real2;

    | OpSetStartTime:
        IF NOT (PrepareStartTime( infoIn, infoOut, real2, const2, operation) AND
                CheckResize())
        THEN
          RETURN FALSE;
        END;
        (* If in.start <= out.start, then we turn this into OpExtract,
          which uses nonzero charOffset = the byte count skipped from input.
          Otherwise, we will copy the input, but to the end of the output
          (starting at nonzero charOffset2), then fill in the beginning of the
          output. *)
        charOffset2 := const2 * arrayIn.SEL.strLen;
        IF operation = OpElements THEN
          charOffset := charOffset2;
          charOffset2 := 0;
        END;
    | OpElements:
        (* const2 and const3 are first and last elems to keep. *)
        IF NOT Numbers.CardIsBetween(const2, const3, infoIn.nelems) THEN
          RETURN OpErr1( "Index params are out of sequence or too large");
        END;
        DEC(const2, 1);
        infoOut.nelems := const3 - const2;
        charOffset := const2 * arrayIn.SEL.strLen;
        infoOut.startTime := infoOut.startTime + infoOut.interval * FLOAT(const2);
    | OpConstant, OpArray:
        arrayOut.SEL.strLen := const3;
        IF NOT CheckSize() THEN
          RETURN FALSE;
        END;
        MakeTempSpaceChar( infoOut, arrayOut, FALSE);
        CountGets(1);
        SmooArrays.GetArrayPointer( arrayOut.SEL.data, arrayPointerOut,
                                    SmooArrays.Lock);
        FillLong( arrayPointerOut.pchars, infoOut.arrayBytes,
                  SYSTEM.ADR(const3Str),  const3);
        RETURN TRUE;
    ELSE ;
  END; (* case *)

  outOverlaysIn :=  ArrayIsTemporary( infoIn) AND
                    ( infoOut.nelems = infoIn.nelems);

  (* arrayOut was already set from arrayIn, so (in).data already = (out).data *)
  MakeTempSpaceChar( infoOut, arrayOut, outOverlaysIn);
  CountGets(2);
  SmooArrays.Get2ArrayPointers( arrayIn.SEL.data, arrayOut.SEL.data,
                                arrayPointerIn,   arrayPointerOut);
  copyBytes := Numbers.Min( infoOut.arrayBytes, infoIn.arrayBytes);
  IF NOT outOverlaysIn THEN
    LowLevel.Move( SYSTEM.ADDRESS( arrayPointerIn.pchars) + charOffset,
                   SYSTEM.ADDRESS( arrayPointerOut.pchars) + charOffset2,
                   copyBytes);
  END;

  CASE operation OF
      OpUpper :
        FOR charOffset := 1 TO infoOut.arrayBytes DO
          arrayPointerOut.pchars^[charOffset] :=
            CAP(arrayPointerOut.pchars^[charOffset]);
        END;
    | OpLower :
        FOR charOffset := 1 TO infoOut.arrayBytes DO
          charVal := arrayPointerOut.pchars^[charOffset];
          IF (charVal >= "A") AND (charVal <= "Z") THEN
            arrayPointerOut.pchars^[charOffset] :=
              CHR( ORD(charVal) + ORD("a") - ORD("A"));
          END;
        END;
    | OpSetStartTime :
        FillWithConstant(0);
    | OpResize :
        IF copyBytes < infoOut.arrayBytes THEN
          FillWithConstant(copyBytes);
        END;
    ELSE ;
  END;
  RETURN TRUE;
END OneCharArrayOperation;


PROCEDURE DisposeTempLongString( VAR element : StackElement);
BEGIN
  WITH element DO
    IF SEL.type = StackedTempLongString THEN
      VStorage.DeallocMem( SEL.strHandle, SEL.strLen+1);
      DEC(nTempEnlists);
    END;
  END;
END DisposeTempLongString;


PROCEDURE GetStackedString
          ( VAR element      : StackElement;               (* in *)
            VAR string       : SmooFor1.LongString         (* out *)
          )                  : BOOLEAN;                    (* is string? *)
BEGIN
  WITH element DO
    CASE SEL.type  OF
        StackedLongString,
        StackedTempLongString :
          VStorage.ReadMem( SEL.strHandle, 0, SYSTEM.ADR(string),
                            SEL.strLen+1);
      | StackedString :
          StringCopy( SEL.stringConst, string, element.SEL.strLen );
      | StackedStringVar :
          SmooArrays.GetLongString( SEL.data, string);
      ELSE
          RETURN FALSE;
    END;
  END; (* with element *)
  RETURN TRUE;
END GetStackedString;


PROCEDURE CheckCharResultSize
          ( size             : CARDINAL;         (* in - chars per string *)
            isArray          : BOOLEAN;          (* in -  array result? *)
            elemCount        : CARDINAL          (* in - # elems if array *)
          )                  : BOOLEAN;
  (* if scalar, normally elemCount = 1, but if = 0, then it is being enlisted
    so has a tighter size requirement.  **** Not true any more, so
    *** we might be able to simplify the calling code.
  *)

  PROCEDURE CheckCharSize
            ( max            : CARDINAL;
              maxStr         : ARRAY OF CHAR
            )                : BOOLEAN;
  BEGIN
    RETURN
      (size <= max) OR
      OpErr3( "Size of result string must not exceed ", maxStr,
              " characters");
  END CheckCharSize;

BEGIN
  IF isArray THEN
    IF size = 0 THEN
      RETURN OpErr1("Strings in the result array must not be empty");
    END;
    IF NOT CheckCharSize( SmooVariables.MaxCharSize,
                          SmooVariables.MaxCharSizeStr)
    THEN
      RETURN FALSE;
    END;
  ELSE
    IF NOT CheckCharSize( SmooFor1.MaxLongString,
                          SmooFor1.MaxLongStrMsg)
    THEN
      RETURN FALSE;
    END;
  END;
  (* Ensure that a char array can't have more elems than a card array,
    and that it can't be too big to allocate and lock.
    **** Is there a reason why we are also doing this when NOT isArray??:
  *)
  RETURN (MaxArraySize DIV Numbers.Max(size, NumArrayElemSize) >= elemCount)
    OR OpErr1(
    "Result array would be too large (number of strings * chars per string)");
END CheckCharResultSize;


PROCEDURE InitArraysForCharResult
          (     isArray1     : BOOLEAN;                    (* in *)
                isArray2     : BOOLEAN;                    (* in *)
                inData1      : SmooArrays.DataArray;       (* in if isArray1 *)
                inData2      : SmooArrays.DataArray;       (* in if isArray2 *)
            VAR charInfoOut  : SmooArrays.ArrayInfo;       (* in *)
            VAR resultElem   : StackElement;               (* out *)
            VAR pChar1       : SmooArrays.CharArrayPointer;(* out *)
            VAR ptrIn2       : SmooArrays.ArrayDataPointer;(* out *)
            VAR pCharOut     : SmooArrays.CharArrayPointer; (* out *)
                reuseArray   : BOOLEAN                      (* in *)
          );
  VAR
    ptrIn1, ptrOut : SmooArrays.ArrayDataPointer;
    ngets : CARDINAL;
BEGIN
  MakeTempSpaceChar( charInfoOut, resultElem, reuseArray);
  ngets := 3;
  IF NOT isArray1 THEN
    inData1 := SmooArrays.NoDataArray;
    DEC(ngets);
  END;
  IF NOT isArray2 THEN
    inData2 := SmooArrays.NoDataArray;
    DEC(ngets);
  END;
  (* Note that ngets can be as low as 1 for: @IF(x, "ab", "cd") *)
  CountGets(ngets);
  SmooArrays.Get3ArrayPointers( inData1, inData2, resultElem.SEL.data,
                                ptrIn1,  ptrIn2,  ptrOut,  0);
  pCharOut := ptrOut.pchars;
  pChar1 := ptrIn1.pchars;
  (* For the second input param, we leave the pointer type general. *)
END InitArraysForCharResult;


PROCEDURE DoAnOperation
          (     whichOp    : SmooFor1.OperationType;       (* in *)
                nOperands  : CARDINAL;                     (* in *)
            VAR stackSize  : CARDINAL;                     (* in/out *)
            VAR stack      : StackType                     (* in/out *)
          )                : BOOLEAN;                      (* success? *)
  (* Note that this does not need to be recursive. The recursive component
    of formula evaluation occurs when getting a variable's value. This proc
    is not called until all the operands are ready to rock and roll.
  *)
  TYPE
    OperandBaseEnum =
      ( IsNumber, (* scalar or array *)
        IsNonNegNum, IsPosNum, IsInteger, IsPosInteger, (* scalar only *)
        IsChar,   (* scalar or array *)
        IsTransform, BaseUnknown );
    OperandDimEnum =
      ( IsScalar, IsArray, DimUnknown );
    OneOp =
      RECORD OP : RECORD
        (* we don't make a variant record here so that we can initialize
          each of these to a default value regardless of actual type.
          Not much memory lost because this proc is not recursive.
        *)
        value : StackElement;
        string : SmooFor1.LongString;    (* all scalar strings go here. *)
        count : CARDINAL; (* integer value from "value" (for type I,J only). *)
        base  : OperandBaseEnum;
        dim   : OperandDimEnum;
        alreadyReleased : BOOLEAN;     (* only relevant for arrays. *)
      END; END;

  CONST
    (* The following constants are used for clarity, indexing ops[]: *)
    Parm0 = 0;               (* = result *)
    Parm1 = 1;
    Parm2 = 2;
    Parm3 = 3;
    MaxNOperands = 3;

  VAR
    ops : ARRAY [0..MaxNOperands] OF OneOp;
      (* ops[Parm0] is result; ops[Parm1 to nOperands] are operands. *)


  PROCEDURE SwapOps( p1, p2 : CARDINAL);
    VAR
      temp : OneOp;
  BEGIN
    IF p1 # p2 THEN
      temp := ops[p1];
      ops[p1] := ops[p2];
      ops[p2] := temp;
    END;
  END SwapOps;


  PROCEDURE XQTwoNumScalars() : BOOLEAN;
    (* when used for unary op, first op is the one used, but second
      must be a number to avoid NaN errors.
    *)
  BEGIN
    RETURN
      ScalarOperation( ops[Parm1].OP.value.SEL.realConstant,
                       ops[Parm2].OP.value.SEL.realConstant, whichOp,
                       ops[Parm0].OP.value.SEL.realConstant);
  END XQTwoNumScalars;


  PROCEDURE XQOneNumArray( swap12 : BOOLEAN) : BOOLEAN;
    (* Normally, parm1 is array, parm2 is scalar, auxiliary is parm 3.
      IF swap12 is true, then parm1 is scalar, parm2 array.
    *)
  BEGIN
    RETURN
      MixedOperation(  ops[Parm1 + ORD(swap12)].OP.value,
                       ops[Parm2 - ORD(swap12)].OP.value.SEL.realConstant,
                       ops[Parm3].OP.value.SEL.realConstant, whichOp,
                       ops[Parm0].OP.value);
  END XQOneNumArray;


  PROCEDURE XQArrayToReal() : BOOLEAN;
  BEGIN
    IF whichOp = OpADev THEN
      ops[Parm0].OP.value.SEL.realConstant :=
                                          ops[Parm2].OP.value.SEL.realConstant;
    END;
    RETURN
      ArrayToScalarOperation( ops[Parm1].OP.value, whichOp,
                              ops[Parm0].OP.value.SEL.realConstant,
                              ops[Parm1].OP.alreadyReleased
                              );
  END XQArrayToReal;


  PROCEDURE XQCount() : BOOLEAN;
  BEGIN
    IF ops[Parm1].OP.dim = IsScalar THEN
      ops[Parm0].OP.value.SEL.realConstant := 0.0;
      RETURN TRUE;
    ELSE
      RETURN  XQArrayToReal();
    END;
  END XQCount;


  PROCEDURE XQElement() : BOOLEAN;
    (*  OpElement: "*S=*A,IS."   *)
    VAR
      infoIn : SmooArrays.ArrayInfo;
      arrayPointerIn : SmooArrays.ArrayDataPointer;
      n1, strLen : CARDINAL;
  BEGIN
    SmooArrays.GetArrayInfo( ops[Parm1].OP.value.SEL.data, infoIn);
    n1 :=     ops[Parm2].OP.count;
    IF n1 > infoIn.nelems THEN
      RETURN OpErr1("Index is too big");
    END;
    CountGets(1);
    SmooArrays.GetArrayPointer( ops[Parm1].OP.value.SEL.data,
                                arrayPointerIn, SmooArrays.Lock);

    IF ops[Parm1].OP.base = IsNumber THEN
      ops[Parm0].OP.value.SEL.realConstant :=
        FLOAT(arrayPointerIn.pcards^[n1]) * ops[Parm1].OP.value.SEL.range /
        MaxCardFloat;
    ELSE
      strLen := ops[Parm1].OP.value.SEL.strLen;
      WITH ops[Parm0] DO
        OP.value.SEL.strLen := strLen;
        arrayPointerIn := SmooArrays.ArrayDataPointer
                        ( SYSTEM.ADDRESS( arrayPointerIn) + (n1-1) * strLen
                        );
        StringCopy( arrayPointerIn.pchars^, OP.string, strLen)
      END; (* with ops *)
    END;
    RETURN TRUE;
  END XQElement;


  PROCEDURE P2ArrayP1Scalar() : BOOLEAN;
    (* operand order is P1, P2 *)
  BEGIN
    RETURN XQOneNumArray( TRUE);
  END P2ArrayP1Scalar;


  PROCEDURE P1ArrayP2Scalar() : BOOLEAN;
    (* The second  operand is a constant, but the calculation proc
      MixedOperation assumes that the first operand is constant. For the
      commutative operations (add, mul, eq, ne, and, or) this is fine.
      For sub & div, we invert the constant and use add or mul accordingly.
      For lt, le, gt, & ge) we use the symmetric operator so the operand
      switch is appropriate.
      After these adjustements, the operand order becomes P2, P1.
    *)
  BEGIN
    CASE whichOp OF
        OpSubtract :
          whichOp := OpAdd;
          ops[Parm2].OP.value.SEL.realConstant :=
                             -ops[Parm2].OP.value.SEL.realConstant;
      | OpDivide:
          whichOp := OpMultiply;
          IF ops[Parm2].OP.value.SEL.realConstant = 0.0 THEN
            (* better M2 exception handling would be nice here... *)
            RETURN OpErr1( "Division by scalar 0 in formula");
          END;
          ops[Parm2].OP.value.SEL.realConstant :=
                  1.0/ops[Parm2].OP.value.SEL.realConstant;
      | OpLT : whichOp := OpGT;
      | OpGE : whichOp := OpLE;
      | OpGT : whichOp := OpLT;
      | OpLE : whichOp := OpGE;
      ELSE ;
    END; (* case whichOp *)
    (* Now we can switch the operands: *)
    RETURN XQOneNumArray( FALSE);
  END P1ArrayP2Scalar;


  PROCEDURE XQTwoNumArrays( swap23 : BOOLEAN) : BOOLEAN;
    (* second array comes from parm 3 iff swap23 is true. *)
  BEGIN
    RETURN
      TwoArrayOperation( ops[Parm1].OP.value,
                         ops[Parm2 + ORD(swap23)].OP.value,
                         ops[Parm3 - ORD(swap23)].OP.value.SEL.realConstant,
                         whichOp,
                         ops[Parm0].OP.value);
  END XQTwoNumArrays;


  PROCEDURE XQNumUnary() : BOOLEAN;
  BEGIN
    (* Scalar 2 is ignored, in the called procs, when processing unary ops: *)
    IF (ops[Parm1].OP.dim = IsScalar) THEN
      RETURN XQTwoNumScalars();
    ELSE
      RETURN P1ArrayP2Scalar();
    END;
  END XQNumUnary;

  PROCEDURE XQMod() : BOOLEAN;
  BEGIN
    globalReal := FLOAT( ops[Parm2].OP.count );
    RETURN XQNumUnary();
  END XQMod;


  PROCEDURE XQTimeIndex() : BOOLEAN;
    (* Parm 1 can be num or char array; it is never actually accessed. *)
  BEGIN
    ops[Parm1].OP.alreadyReleased := TRUE;
    RETURN P1ArrayP2Scalar();
  END XQTimeIndex;


  PROCEDURE VerifyNotPending;
  BEGIN
    IF errOpPending THEN HALT END;           (* parser error *)
    IF rangeOpPending THEN HALT END;         (* parser error *)
  END VerifyNotPending;

  PROCEDURE XQErrOp() : BOOLEAN;
  BEGIN
    VerifyNotPending;
    pendingErrCount := 0;
    RETURN TRUE;
  END XQErrOp;


  PROCEDURE XQRangeOp() : BOOLEAN;
    (* If successful, saves operand in rangeOpValue: no result on stack. *)
  BEGIN
    VerifyNotPending;
    rangeOpValue := ops[Parm1].OP.value.SEL.realConstant;
    RETURN TRUE;
  END XQRangeOp;


  PROCEDURE GetCharParam
            (     opIndex      :    CARDINAL;              (* in-which parm?*)
              VAR isArray      :    BOOLEAN;               (* out - array? *)
              VAR strLen       :    CARDINAL;              (* out - length *)
              VAR stringValue  :    SmooFor1.LongString;   (* out if scalar *)
              VAR elemCount    :    CARDINAL;              (* out if array *)
              VAR data         :    SmooArrays.DataArray;  (* out *)
              VAR dataInfo     :    SmooArrays.ArrayInfo   (* out if array *)
            );
    (* Note some output params are only set depending on isArray. *)
  BEGIN
    WITH ops[opIndex] DO
      isArray := OP.dim = IsArray;
      IF isArray THEN
        data    := OP.value.SEL.data;
        SmooArrays.GetArrayInfo( data, dataInfo);
        elemCount  := dataInfo.nelems;
      ELSE
        stringValue := OP.string;
      END;
      strLen := OP.value.SEL.strLen;
    END;
  END GetCharParam;


  PROCEDURE XQ2CharParms() : BOOLEAN;
    (* Used for:
       OpStringPos "N*=C*,C*."
       Comparisons "N*=C*,C*."
       OpConcat    "C*=C*,C*."       OpAdd is equivalent
       OpIF        "CA=NA,C*,C*."
       OpAppend    "CA=CA,CA."
       OpCutLeft,
       OpCutRight  "CS=CS,CS"
    *)
    VAR
      p1, p2 : CARDINAL;
      len1, len2, nelems : CARDINAL;
      isArray1, isArray2, isArrayOut : BOOLEAN;
      nLag0, nLag1, nLag2, maxLag : LONGINT;
      nSkip0, nSkip1, nSkip2 : CARDINAL;
      string1, string2 : SmooFor1.LongString;
      pIn1, pIn2, pOutC : SmooArrays.CharArrayPointer;
      pIn0, pOutN : SmooArrays.CardArrayPointer;
      data0, data1, data2 : SmooArrays.DataArray;
      info0, info1, info2, infoOut : SmooArrays.ArrayInfo;
      iElem     : CARDINAL;           (* counts elements in arrays *)
      j, index1, index2, indexOut : CARDINAL;
      trueValue : CARDINAL;  (* value for boolean "true" result *)
      nTop, nBot : CARDINAL;

    PROCEDURE AdjustSkip( skipA  : CARDINAL;
                          VAR infoA : SmooArrays.ArrayInfo
                      ) : BOOLEAN;
    BEGIN
      RETURN AdjustSkipGen( skipA, infoA, infoOut);
    END AdjustSkip;

    (* --- subprocs for character results (OpIF, OpConcat(OpAdd), OpAppend): *)

    PROCEDURE InitCharResult( lenOut : CARDINAL) : BOOLEAN;
      VAR
        tempArrPtr : SmooArrays.ArrayDataPointer;
        outOverlaysIn : BOOLEAN;

      PROCEDURE CheckOverlaidArray
                (     isArrayN : BOOLEAN;
                  VAR infoInN  : SmooArrays.ArrayInfo;
                      parmN    : CARDINAL
                )              : BOOLEAN;
        (* for now, just used in OpIF.
          Assumes that infoIn, if it an array, is a char array with the same
          element length as the output array. *)
      BEGIN
        IF isArrayN AND ArrayIsTemporary(infoInN) AND
           (infoInN.nelems = infoOut.nelems)
        THEN
          ops[Parm0].OP.value.SEL.data := ops[parmN].OP.value.SEL.data;
          RETURN TRUE;
        END;
        RETURN FALSE;
      END CheckOverlaidArray;

    BEGIN
      ops[Parm0].OP.value.SEL.strLen := lenOut;
      IF NOT CheckCharResultSize( lenOut, isArrayOut, nelems) THEN
        RETURN FALSE;
      END;
      IF isArrayOut THEN
        outOverlaysIn := FALSE;
        IF whichOp = OpIF THEN
          outOverlaysIn :=
            CheckOverlaidArray(isArray1, info1, p1) OR
            CheckOverlaidArray(isArray2, info2, p2);
            (* note that p1 is Parm2 and p2 is Parm3 here. *)
          CountGets(1);
          (* Get an unlocked pointer to the boolean array. *)
          SmooArrays.GetArrayPointer( ops[Parm1].OP.value.SEL.data,
                                      tempArrPtr, SmooArrays.NoLock);
          pIn0 := tempArrPtr.pcards;
        END;
        InitArraysForCharResult( isArray1, isArray2, data1, data2,
                                 infoOut, ops[Parm0].OP.value,
                                 pIn1, tempArrPtr, pOutC, outOverlaysIn);
        pIn2  := tempArrPtr.pchars;
        indexOut := 0;
      END;
      RETURN TRUE;
    END InitCharResult;


    PROCEDURE InitSameLen() : BOOLEAN;
      (* for OpIF, OpAppend *)
    BEGIN
      IF len1 = len2 THEN
        RETURN InitCharResult( len1); (* For OpIF, also gets boolean array ptr. *)
      ELSE
        RETURN
          OpErr1(
            "String length of the last parameter does not match previous");
      END;
    END InitSameLen;


    PROCEDURE MoveString
              ( VAR strIn    : ARRAY OF CHAR;
                    inx      : CARDINAL;
                    len      : CARDINAL
              );
      (* used for OpIF and Concat *)
      VAR
        i : INTEGER;
    BEGIN
      FOR i := 0 TO INTEGER(len)-1 DO
        INC(indexOut);        (* b/c pCharOut^ is indexed from 1, not 0 *)
        pOutC^[indexOut ] := strIn[inx + CARDINAL(i)];
      END;
    END MoveString;

    PROCEDURE MoveString1;
    BEGIN
      IF isArray1 THEN
        MoveString( pIn1^, index1, len1);
      ELSE
        MoveString( string1, 0, len1);
      END;
    END MoveString1;

    PROCEDURE MoveString2;
    BEGIN
      IF isArray2 THEN
        MoveString( pIn2^, index2, len2);
      ELSE
        MoveString( string2, 0, len2);
      END;
    END MoveString2;

    PROCEDURE IncIndices;
    BEGIN
      INC(index1, len1);
      INC(index2, len2);
    END IncIndices;

    (* --- subprocs for numeric results (OpStringPos and logical ops): *)

    PROCEDURE InitNumResult() : BOOLEAN;
      VAR
        ngets : CARDINAL;
        arrayPointerIn1, arrayPointerIn2, arrayPointerOut :
                                                 SmooArrays.ArrayDataPointer;
    BEGIN
      ngets := 3;
      IF NOT isArray1 THEN
        StrEdit.CAPstr( string1);
        data1 := SmooArrays.NoDataArray;
        DEC(ngets);
      END;
      IF NOT isArray2 THEN
        StrEdit.CAPstr( string2);
        data2 := SmooArrays.NoDataArray;
        DEC(ngets);
      END;
      IF isArrayOut THEN
        IF rangeOpPending THEN
          ops[Parm0].OP.value.SEL.range := rangeOpValue;
        ELSIF whichOp = OpStringPos THEN
          (* largest possible return value is the length of the second string. *)
          IF len2 > 0 THEN
            ops[Parm0].OP.value.SEL.range := FLOAT(len2);
          ELSE
            ops[Parm0].OP.value.SEL.range := 1.0;
          END;
        (* normal range of boolean result is set below in PrepareBoolOutput. *)
        END;

        IF whichOp = OpStringPos THEN
          IF NOT ApproximateRange( MaxCardFloat, ops[Parm0].OP.value,
                                   nTop, nBot)
          THEN
            RETURN FALSE;
          END;
        ELSIF NOT PrepareBoolOutput( ops[Parm0].OP.value, trueValue) THEN
          RETURN FALSE;
        END;

        MakeTempSpaceNum( infoOut, ops[Parm0].OP.value, FALSE);
        IF ngets = 1 THEN HALT END;
        CountGets(ngets);
        SmooArrays.Get3ArrayPointers( data1, data2,
                                      ops[Parm0].OP.value.SEL.data,
                                      arrayPointerIn1,  arrayPointerIn2,
                                      arrayPointerOut, 0);
        pIn1 := arrayPointerIn1.pchars;
        pIn2 := arrayPointerIn2.pchars;
        pOutN := arrayPointerOut.pcards;
      ELSE
        trueValue := 1;
        nTop := 1;
        nBot := 1;
      END; (* if isArrayOut *)
      RETURN TRUE;
    END InitNumResult;

    PROCEDURE Op2Strings() : CARDINAL;
      VAR
        n : CARDINAL;
    BEGIN
      IF whichOp = OpStringPos THEN
        n := PosUtils.Pos1by1( string1, string2) + 1;
        (**** Depends on Pos1by1 returning "notfound" if either is nul. *)
        IF n > len2 THEN
          RETURN 0;
        END;
        RETURN Numbers2.MulDiv( n, nTop, nBot);
      ELSIF Comparison( whichOp, M2Strings.CompareStr( string1, string2)) THEN
        RETURN trueValue;
      ELSE
        RETURN 0;
      END;
    END Op2Strings;

  BEGIN (* procedure XQ2CharParms *)
    IF whichOp = OpIF THEN
      p1 := Parm2;
    ELSE
      p1 := Parm1;
    END;
    p2 := p1 + 1;
    nelems := 1;
    (* each of the following 2 lines will set nelems if isArray. If both are
       arrays, then nelems will be recalculated after skip adjustment. *)
    GetCharParam( p1, isArray1, len1, string1, nelems, data1, info1);
    GetCharParam( p2, isArray2, len2, string2, nelems, data2, info2);
    nLag1 := 0L;
    nLag2 := 0L;
    nSkip1 := 0;
    nSkip2 := 0;
    IF isArray2 THEN
      infoOut := info2; (* will be superceded by info1 if it's also an array. *)
      nLag2 := SmooArrays.LagCount(info2);
    END;
    IF isArray1 THEN
      infoOut := info1;
      nLag1 := SmooArrays.LagCount(info1);
      IF isArray2 THEN
        IF NOT CheckArrayIntervalsEqual( info1, info2) THEN
          RETURN FALSE;
        END;
        maxLag := Numbers2.MaxLong(nLag1, nLag2);
        IF (whichOp # OpIF) AND (whichOp # OpAppend) THEN
          nSkip1 := Numbers2.LongToCard( maxLag - nLag1);
          nSkip2 := Numbers2.LongToCard( maxLag - nLag2);
          IF NOT ( AdjustSkip( nSkip1, info1) AND
                    AdjustSkip( nSkip2, info2)
                )
          THEN
            RETURN FALSE;
          END;
          nelems := infoOut.nelems;
        END; (* if *)
      END;
    END;
    isArrayOut := ops[Parm0].OP.dim = IsArray;
    index1 := nSkip1 * len1;
    index2 := nSkip2 * len2;

    CASE whichOp OF
        OpLT, OpLE, OpGT, OpGE, OpEQ, OpNE, OpStringPos :
          IF NOT InitNumResult() THEN
            RETURN FALSE;
          END;
          IF isArrayOut THEN
            FOR iElem := 1 TO nelems DO
              IF isArray1 THEN
                FOR j:= 0 TO len1-1 DO
                  INC(index1);
                  string1[j] := CAP(pIn1^[index1]);
                END;
                string1[len1] := 0C;
              END;
              IF isArray2 THEN
                FOR j:= 0 TO len2-1 DO
                  INC(index2);
                  string2[j] := CAP(pIn2^[index2]);
                END;
                string2[len2] := 0C;
              END;
              pOutN^[iElem] := Op2Strings();
            END;
          ELSE
            ops[Parm0].OP.value.SEL.realConstant := FLOAT( Op2Strings());
          END;

      | OpConcat, OpAdd :
          IF NOT InitCharResult( len1 + len2) THEN
            RETURN FALSE;
          END;
          IF isArrayOut THEN
            FOR iElem := 1 TO nelems DO
              MoveString1;
              MoveString2;
              IncIndices;
            END;
          ELSE
            M2Strings.Concat( string1, string2, ops[Parm0].OP.string);
          END;
      | OpCutLeft, OpCutRight :
          IF len2 # 1 THEN
            RETURN OpErr1("Second param must be one character");
          END;
          IF whichOp = OpCutLeft THEN
            StrEdit.CutLeadingChars( string2[0], string1);
          ELSE
            StrEdit.CutTrailingChars( string2[0], string1);
          END;
          ops[Parm0].OP.string := string1;
          SetResultStringLength;

      | OpAppend :
          nelems := info1.nelems + info2.nelems;
          infoOut.nelems := nelems;
          IF NOT InitSameLen() THEN
            RETURN FALSE;
          END;
          LowLevel.Move( pIn1, pOutC, info1.arrayBytes);
          LowLevel.Move( pIn2, SYSTEM.ADDRESS(pOutC) + info1.arrayBytes,
                         info2.arrayBytes);

      | OpIF :
          (* If we are here, the boolean was array and the result is array  *)
          SmooArrays.GetArrayInfo( ops[Parm1].OP.value.SEL.data, info0);
          IF NOT (isArray1 OR isArray2) THEN
            infoOut := info0;
          END;
          nLag0 := SmooArrays.LagCount(info0);
          maxLag := Numbers2.MaxLong(nLag0, Numbers2.MaxLong(nLag1, nLag2));
          nSkip0 := Numbers2.LongToCard( maxLag - nLag0);
          nSkip1 := Numbers2.LongToCard( maxLag - nLag1);
          nSkip2 := Numbers2.LongToCard( maxLag - nLag2);
          IF NOT AdjustSkip( nSkip0, info0) OR
            (isArray1 AND
              NOT ( CheckArrayIntervalsEqual( info0, info1) AND
                    AdjustSkip( nSkip1, info1)
            )     ) OR
            (isArray2 AND
              NOT ( CheckArrayIntervalsEqual( info0, info2) AND
                    AdjustSkip( nSkip2, info2)
            )     )
          THEN
            RETURN FALSE;
          END;
          index1 := nSkip1 * len1;
          index2 := nSkip2 * len2;
          nelems  := infoOut.nelems;

          IF NOT InitSameLen() THEN  (* also gets boolean array ptr pIn0. *)
            RETURN FALSE;
          END;

          FOR iElem := 1 TO nelems DO
            IF pIn0^[iElem+nSkip0] # 0 THEN
              MoveString1;
            ELSE
              MoveString2;
            END;
            IncIndices;
          END;

      ELSE HALT;
    END; (* case *)
    RETURN TRUE;
  END XQ2CharParms;


  PROCEDURE XQSubstring() : BOOLEAN;
    (*   USAGE:  @SUBSTR( source string, starting index, result length)
      The first two expressions (char, num) can be either scalar or array;
      if both are array, the intervals must match.
      The final param must be a scalar number.
      Thne result is a char array unless first 2 args are both scalar.
      If there are not enough characters in the source string to produce
      the requested result length, then the result is blank-padded.
      Whenever starting index is zero, result is all blank.
    *)
    VAR
      (* these don't change once set: *)
      charDataIn, numDataIn : SmooArrays.DataArray;
      numInfoIn, charInfoIn, charInfoOut : SmooArrays.ArrayInfo;
      numPtrIn : SmooArrays.ArrayDataPointer;
      nLag1, nLag2, maxLag : LONGINT;
      nSkip1, nSkip2 : CARDINAL;
      charIsArray : BOOLEAN;           (* else parm1 is scalar *)
      numIsArray  : BOOLEAN;           (* else parm2 is scalar *)
      resultIsArray : BOOLEAN;         (* charIsArray OR numIsArray *)
      elemCount  : CARDINAL;           (* n elems in arrays; 1 if scalar *)
      strLenIn  : CARDINAL;            (* size of input string(s) *)
      charSize  : CARDINAL;            (* Size of output strings *)
      nTop, nBot : CARDINAL;           (* for scaling index array elements *)
      scalarString  : SmooFor1.LongString; (* inp &/or out string if scalar *)
      index1    : CARDINAL;            (* starting index if fixed. *)

      pCharIn, pCharOut : SmooArrays.CharArrayPointer;
      pNumIn            : SmooArrays.CardArrayPointer;
      iElem      : CARDINAL;           (* counts elements in arrays *)
      indexIn0   : CARDINAL;           (* index of start of current in str *)
      indexIn, indexOut : CARDINAL;    (* index in strings *)
      charCount  : CARDINAL;           (* counts output chars per element *)
      nextChar   : CHAR;

  BEGIN (* procedure XQSubstring *)
    (* Get first param *)
    elemCount := 1;          (* in case it's not an array. *)
    GetCharParam( Parm1, charIsArray, strLenIn, scalarString, elemCount,
                  charDataIn, charInfoIn);
    charInfoOut := charInfoIn;         (* only defined if charIsArray *)

    (* validate second param *)
    numIsArray := ops[Parm2].OP.dim = IsArray;
    resultIsArray := numIsArray OR charIsArray;
    nSkip1 := 0;
    nSkip2 := 0;
    IF numIsArray THEN
      (* set up the conversion of elements of parm2, the starting indices: *)
      IF NOT ApproximateRatio( ops[Parm2].OP.value.SEL.range / MaxCardFloat,
                               nTop, nBot)
      THEN
        RETURN FALSE;
      END;
      numDataIn := ops[Parm2].OP.value.SEL.data;
      SmooArrays.GetArrayInfo( numDataIn, numInfoIn);
      IF charIsArray THEN
        IF NOT CheckArrayIntervalsEqual( numInfoIn, charInfoIn) THEN
          RETURN FALSE;
        END;
        nLag1 := SmooArrays.LagCount(charInfoIn);
        nLag2 := SmooArrays.LagCount(numInfoIn);
        maxLag := Numbers2.MaxLong(nLag1, nLag2);
        nSkip1 := Numbers2.LongToCard( maxLag - nLag1);
        nSkip2 := Numbers2.LongToCard( maxLag - nLag2);
        IF NOT ( AdjustSkipGen( nSkip1, charInfoIn, charInfoOut) AND
                 AdjustSkipGen( nSkip2, numInfoIn, charInfoOut)
               )
        THEN
          RETURN FALSE;
        END;
        elemCount := charInfoOut.nelems;
      ELSE
        (* if charIsArray, the following were already set: *)
        charInfoOut := numInfoIn;   (* copy interval, etc, from in to out. *)
        elemCount  := numInfoIn.nelems;
      END; (* if charIsArray *)
    ELSE
      index1 := RealToCard( ops[Parm2].OP.value.SEL.realConstant);
      IF (index1 = 0) OR (index1 > strLenIn) THEN
        index1 := strLenIn;  (* i.e. copies nothing from input string. *)
      ELSE
        DEC(index1); (* convert from user's 1-base to M2's 0-base str indx *)
      END;
    END;

    (* validate third param *)
    charSize := ops[Parm3].OP.count;
    ops[Parm0].OP.value.SEL.strLen := charSize;
    IF NOT CheckCharResultSize( charSize, resultIsArray, elemCount) THEN
      RETURN FALSE;
    END;

    IF NOT resultIsArray THEN
      WITH ops[Parm0] DO
        (**** We rely on Copy's checking ALL sizes before operating: *)
        M2Strings.Copy( scalarString, index1, charSize, OP.string);
        IF index1 >= strLenIn THEN
          indexOut := 0;
        ELSE
          (* The next dest index, if the source was copied down to its end *)
          indexOut := strLenIn - index1;
        END;
        IF indexOut < charSize THEN
          StrEdit.InsertTimes( BlankChar, OP.string, indexOut,
                               charSize - indexOut);
        END;
      END; (* with *)
      RETURN TRUE;
    END;

    (* initialize arrays and indices: *)
    InitArraysForCharResult( charIsArray, numIsArray, charDataIn, numDataIn,
                             charInfoOut, ops[Parm0].OP.value,
                             pCharIn, numPtrIn, pCharOut, FALSE);
    IF numIsArray THEN
      pNumIn  := numPtrIn.pcards;
    END;
    IF charIsArray THEN
      indexIn0 := 1 + nSkip1 * strLenIn; (* 1-based index of 1st char of 1st elem *)
    ELSE
      indexIn0 := strLenIn; (* 0-based index just past the input string. *)
    END;
    indexOut := 1;          (* 1-based output index *)

    FOR iElem := 1 TO elemCount  DO
      (* set indexIn to 0-based index, w/in element, of 1st char to copy *)
      IF numIsArray THEN
        indexIn := Numbers2.MulDiv( pNumIn^[iElem+nSkip2], nTop, nBot);
        IF (indexIn = 0) OR (indexIn > strLenIn) THEN
          indexIn := strLenIn;   (* i.e. copies nothing from string *)
        ELSE
          (* convert from user's 1-base to M2's 0-base str indx *)
          DEC(indexIn);
        END;
      ELSE
        indexIn := index1;
      END;
      IF charIsArray THEN
        INC( indexIn,  indexIn0); (* 1-based array index of 1st char to copy *)
        INC( indexIn0, strLenIn); (* 1-based index of next element *)
      END;

      (* So now indexIn is the actual index, within either the scalar string
        or the character array, of the first char to copy.
        And indexIn0 is the index of the char just past the input string.
      *)

      FOR charCount := 1 TO charSize DO
        IF indexIn >= indexIn0 THEN
          nextChar := BlankChar;
        ELSE
          IF charIsArray THEN
            nextChar := pCharIn^[indexIn];
          ELSE
            nextChar := scalarString[indexIn];
          END;
          INC(indexIn);
        END;
        pCharOut^[indexOut] := nextChar;
        INC(indexOut);
      END; (* for charCount *)
    END; (* for iElem *)
    RETURN TRUE;
  END XQSubstring;


  PROCEDURE XQIF() : BOOLEAN;
    (*  @IF( boolean, value if true, value if false)
      See special processing of OpIF params in proc CheckOp,
      because the base type of the result is based on parm2 not parm1.

      General rule for operators that can return an array or scalar:
      If any operand is array, then the result is array, usually
      matching all the input arrays in nelems and interval. (So if there
      are two input arrays, they must generally match each other.)

      **** However we do permit a scalar boolean to select between
      ***  two arrays which do not match... don't know if this is proper.
    *)
    VAR
      numeric : BOOLEAN;

    PROCEDURE PassThrough( pUse, pMatch : CARDINAL) : BOOLEAN;
      (* Uses one operand (passes it through); if a scalar, will expand it
        to be an array matching the other operand (if it is an array).
      *)
    BEGIN
      SwapOps( Parm1, pUse);
      IF (ops[Parm1].OP.dim = IsScalar) AND (ops[pMatch].OP.dim = IsArray)
      THEN
        SwapOps( Parm2, pMatch);
        RETURN XQConstant();
      ELSE
        ops[pMatch].OP.alreadyReleased := TRUE; (* b/c we never "Get" it. *)
        RETURN XQIdentity();
      END;
    END PassThrough;

  BEGIN (* procedure XQIF *)
    numeric := ops[Parm2].OP.base = IsNumber;

    IF ops[Parm1].OP.dim = IsScalar THEN
      (* Result is either operand 2 or 3 (as an array if either is array).
        We must be careful neither to duplicate nor obliterate array operands,
        so that they can be disposed of properly after we're done.
      *)
      IF ops[Parm1].OP.value.SEL.realConstant # 0.0 THEN   (* scalar TRUE *)
        RETURN PassThrough( Parm2, Parm3);
      ELSE                                                 (* scalar FALSE *)
        RETURN PassThrough( Parm3, Parm2);
      END;
    END;

    IF ops[Parm2].OP.base = IsChar THEN
      RETURN XQ2CharParms();
    END;

    IF ops[Parm2].OP.dim = IsScalar THEN
      IF  ops[Parm3].OP.dim = IsScalar THEN
        RETURN XQOneArray();
      END;
      whichOp := OpIFNot;    (* because we're swapping operands 2 & 3 *)
      RETURN XQTwoNumArrays( TRUE);
    END;
    IF  ops[Parm3].OP.dim = IsScalar THEN
      RETURN XQTwoNumArrays( FALSE);
    END;
    (* We have 3 array operands, so we kludge and hold the first in parm0 *)
    whichOp := OpIF3;
    ops[Parm0] := ops[Parm1];          (* 1:1,2,3 *)
    SwapOps( Parm1, Parm2);            (* 1:2,1,3 *)
    RETURN XQTwoNumArrays( TRUE);      (* 1:2,3,(1) - b/c TRUE -> swap23:
                                          swap of parm23 order, not parms *)
  END XQIF;


  PROCEDURE XQTransform() : BOOLEAN;
    (* @Transform( numarray, transform) *)
    (**** We don't yet support @RESIDUALS, because we don't yet support
     ***  signed arrays.
    *)
    VAR
      rawData, transformed, resids : SmooArrays.DataArray;
  BEGIN
    rawData := ops[Parm1].OP.value.SEL.data;

    IF NOT SmooCalTransform.CalcTransform( rawData,
                                           ops[Parm2].OP.value.SEL.transform,
                                           transformed, resids)
    THEN
      RETURN FALSE;
    END;

    (* If a transformation occurred, it Enlisted the result & resid arrays,
      We must account for these.
      These are not currently locked (or copied) so should not be released.
      The resids (if any) can just be erased; it was never counted here.
      The result array will be saved, must be accounted for.
      The raw data has already been released (but not erased if temp).
    *)
    IF SmooArrays.EraseInactiveTemp( resids, FALSE) THEN END;
    IF NOT SmooArrays.ArraysEqual( transformed, rawData) THEN
      (* A transformed array was created; it is perforce temporary,
        so we must account for it. If the raw data was temporary, we
        erase it and the accounting balance is even. Otherwise, count
        the new array.
      *)
      IF NOT SmooArrays.EraseInactiveTemp( rawData, FALSE) THEN
        INC( nTempEnlists);   (* rawData still here, so count the new one. *)
      END;
      (* The new data, count, and interval have already been set by
        CalcTransform, as attributes of "transformed".
      *)
      ops[Parm1].OP.value.SEL.data  := transformed;
    END;

    (* At this point, the transformed (or not) array is in Parm1, and
      is not active. If range scaling is needed, we do it w/OpIdentity.
    *)
    IF rangeOpPending THEN
      RETURN XQIdentity();
    ELSE
      ops[Parm0].OP.value := ops[Parm1].OP.value;
      ops[Parm0].OP.alreadyReleased := TRUE;
      ops[Parm1].OP.alreadyReleased := TRUE;
      RETURN TRUE;
    END;
  END XQTransform;


  PROCEDURE SetResultStringLength;
  BEGIN
    WITH ops[Parm0] DO
      OP.value.SEL.strLen := M2Strings.Length( OP.string);
    END;
  END SetResultStringLength;


  PROCEDURE XQOpParam() : BOOLEAN;
    (* Param 1 is the command line param number (SMC name file name is #0).
       Param 2 is the default value if none is specified on command line.
       Param 3 is a prompt if none is specified on command line.
       Returns false only if user presses escape during prompt.
    *)
  BEGIN (* procedure XQOpParam *)
    WITH ops[Parm0] DO
      IF NOT SmoSubst.GetParameter( ops[Parm1].OP.count, OP.string)
         OR (OP.string[0] = 0C)
      THEN
        (* not specified on command line*)
        ops[Parm0] := ops[Parm2];      (* set default value *)
        IF ops[Parm3].OP.string[0] # 0C THEN
          PassError.Beep;
          IF NOT DTMonText.ReadString( ops[Parm3].OP.string, OP.string,
                                       SmooFor1.MaxLongString)
          THEN
            RETURN FALSE;
          END;
          StrEdit.CutTrailingChars( BlankChar, OP.string);
        END;
      END;
    END; (* with ops *)
    SetResultStringLength;
    RETURN TRUE;
  END XQOpParam;


  PROCEDURE XQReplaceString() : BOOLEAN;
    (* Param 1 is the source string
       Param 2 is the string to search for within the source string.
       Param 3 is the string to replace each instance of the search string.
       Returns false only if user presses escape during prompt.

     For now, only handles scalar params; desirable to handle arrays, though.
    *)
  BEGIN (* procedure XQOpParam *)
    ops[Parm0] := ops[Parm1]; (* copy source string to output. *)
    StrEdit.ReplaceStr( ops[Parm2].OP.string, ops[Parm3].OP.string,
                        ops[Parm0].OP.string);
    SetResultStringLength;
    RETURN TRUE;
  END XQReplaceString;


  PROCEDURE XQOpType() : BOOLEAN;
    (* param1 is a string containing an identifier name
      Returns the first letter of the type of identifier:
        File,Trans,Graph,Keywd,Undef,Erase, or blank if not a valid ident.
        For variables: if param2 is zero: Variable.
          else, if computes ok: String, Number, CharArray, Data(numeric).
          else (after msg but not error return): Variable.
          (no msg if field type has not been read).
    *)
    PROCEDURE Sub() : CHAR;
      VAR
        erased, strong : BOOLEAN;
        ii, length : CARDINAL;
        typeCode : SmooIdent.SmooTypeCode;
        fileID   : SmooFileDefs.FileDef;
        vari     : SmooVariables.Variable;
        data     : SmooArrays.DataArray;
        dataInfo : SmooArrays.ArrayInfo;
        varname   : SmooFor1.LongString;

      PROCEDURE NoQualAllowed( ch : CHAR) : CHAR;
      BEGIN
        IF fileID # SmooFileDefs.NoFileDef THEN
          RETURN BlankChar;
        END;
        RETURN ch;
      END NoQualAllowed;

    BEGIN
      IF NOT SmooQualify.ParseQualifiedVar( ops[Parm1].OP.string, FALSE,
                                            fileID, varname)
      THEN
        RETURN BlankChar;
      END;
      typeCode := SmooIdent.SmoothLookupType( varname, erased, strong);
      IF erased THEN
        RETURN "E";
      END;
      CASE typeCode OF
          0 :
            length := M2Strings.Length( varname);
            IF NOT Numbers.CardIsBetween(1, length, SmooIdent.MaxIdentLength)
            THEN
              RETURN BlankChar;
            END;
            FOR ii := 0 TO length-1 DO
              IF NOT SmooIdent.ValidNameChar( varname[ii]) THEN
                RETURN BlankChar;
              END;
            END;
            RETURN "U";
        | SmooIdent.VarIDCode   :
            IF NOT SmooVariables.FindVariable( varname, vari) THEN
              HALT;
            END;
            IF (ops[Parm2].OP.count = 0) OR
               NOT SmooArrays.GetOrCreateArray( fileID, vari,
                                                SmooArrays.AnyData, data)
            THEN
              RETURN "V";
            END;
            SmooArrays.GetArrayInfo( data, dataInfo);
            CASE dataInfo.dataKind OF
              SmooArrays.NumericArray  : RETURN "D"; |
              SmooArrays.CharArray     : RETURN "C"; |
              SmooArrays.NumericScalar : RETURN "N"; |
              SmooArrays.CharScalar,
              SmooArrays.LongCharScalar  : RETURN "S";
            ELSE HALT;
            END; (* case *)
        | SmooIdent.FileIDCode  : RETURN NoQualAllowed( "F");
        | SmooIdent.TransIDCode : RETURN NoQualAllowed( "T");
        | SmooIdent.GraphIDCode : RETURN NoQualAllowed( "G");
        ELSE                      RETURN NoQualAllowed( "K");
      END; (* case *)
    END Sub;
  BEGIN
    WITH ops[Parm0] DO
      OP.string[0] := Sub();
      OP.string[1] := 0C;
    END;
    SetResultStringLength;
    RETURN TRUE;
  END XQOpType;



  PROCEDURE XQInfo() : BOOLEAN;
    VAR
      textList : GenLists.GenList;
      oneLine : ARRAY [0..2*SmooFor1.MaxLongString] OF CHAR;
      ok : BOOLEAN;

    PROCEDURE EmptyErr() : BOOLEAN;
    BEGIN
      RETURN OpErr1("Parameters 1 & 2 must not be empty");
    END EmptyErr;

    PROCEDURE ReadFile() : BOOLEAN;
      VAR
        erms : StringIO.ErrorMessage;
    BEGIN
      FileModes.SetMode(FileModes.ReadAccess+FileModes.ShareRead);
      erms := ListUtils.TextFileToList( ops[Parm1].OP.string, textList,
                                        ListUtils.NeedAll);
      FileModes.RestoreMode;
      IF erms # StringIO.NoError THEN
        PassError.ShowDosError("Cannot read file ", ops[Parm1].OP.string,
                                erms);
        RETURN OpErr1("");
      END;
      RETURN TRUE;
    END ReadFile;


    PROCEDURE Search() : BOOLEAN;
      VAR
        lineNum, tokenLen, p2 : CARDINAL;
        delim : CHAR;
        token : SmooFor1.LongString;
        wildcard : BOOLEAN;

      PROCEDURE NextToken() : BOOLEAN;
        (* Extract next token from param 2; if it begins w/wildcard
          character, set "wildcard" true and remove it from the token.
        *)
        CONST
          WildcardChar = "*";
      BEGIN
        IF StrEdit2.ExtractToDelimiter( ops[Parm2].OP.string, delim, token)
        THEN
          tokenLen := M2Strings.Length(token);
          IF tokenLen # 0 THEN
            wildcard := token[0] = WildcardChar;
            IF wildcard THEN
              M2Strings.Delete(token, 0, 1);
            END;
            RETURN TRUE;
          END;
        END;
        RETURN FALSE;
      END NextToken;

      PROCEDURE TokenMatched() : BOOLEAN;
        (* Normal: Test if oneLine begins with token.
           Wildcard: Test if oneLine contains the token anywhere.
           In either case: if found, delete up through token from oneLine.
        *)
        VAR
          p1,p2 : CARDINAL;
      BEGIN
        IF wildcard THEN
          IF NOT PosUtils.PresentPos( token, oneLine, p1) THEN
            RETURN FALSE;
          END;
        ELSE
          FOR p1 := 0 TO tokenLen-1 DO
            IF token[p1] # oneLine[p1] THEN
              RETURN FALSE;
            END;
          END;
          p1 := 0;
        END;
        M2Strings.Delete( oneLine, 0, p1 + tokenLen);
        RETURN TRUE;
      END TokenMatched;

    BEGIN (* proc Search *)
      WITH ops[Parm2] DO
        delim := ops[Parm2].OP.string[0];
        IF StrEdit2.IsAlphaNumeric(delim) OR (delim = BlankChar) THEN
          RETURN
            OpErr1("Parameter 2 must begin with a delimiter");
        END;
      END;
      (* delete initial delimiter, and extract the first token: *)
      IF NOT (NextToken() OR NextToken()) THEN
        RETURN EmptyErr();
      END;
      FOR lineNum := 1 TO GenLists.ListLength( textList) DO
        ListUtils.GetStr( textList, lineNum, oneLine);
        IF TokenMatched() THEN
          IF NOT NextToken() THEN
            (* this was the last token, so take result from this line *)
            WITH ops[Parm3] DO
              (* If final delimiter is specified, delete up to it,
                and trim blanks. If not specified, return the whole
                line unmodified.
              *)
              IF OP.value.SEL.strLen = 0  THEN
                ListUtils.GetStr( textList, lineNum, oneLine);
              ELSIF PosUtils.PresentPos( OP.string, oneLine, p2) THEN
                M2Strings.Delete( oneLine, 0, p2 + OP.value.SEL.strLen);
                StrEdit.CutTrailingChars( BlankChar, oneLine);
                StrEdit.CutLeadingChars( BlankChar, oneLine);
              ELSE
                RETURN OpErr1("Line was found but terminator was not");
              END;
            END; (* with *)
            RETURN TRUE;
          END;
        END; (* if TokenMatched *)
      END; (* for *)
      oneLine := "";
      RETURN TRUE;
    END Search;

  BEGIN (* proc XQInfo *)
    IF (ops[Parm1].OP.value.SEL.strLen = 0) OR
       (ops[Parm2].OP.value.SEL.strLen = 0)
    THEN
      RETURN EmptyErr();
    END;
    GenLists.NewList( textList);
    ok := ReadFile() AND Search();
    GenLists.DisposeList( textList);
    IF ok THEN
      M2Strings.Assign( oneLine, ops[Parm0].OP.string);
      SetResultStringLength;
    END;
    RETURN ok;
  END XQInfo;


  PROCEDURE XQExists() : BOOLEAN;
  BEGIN
    ops[Parm0].OP.value.SEL.realConstant :=
      FLOAT( ORD( FileIO.FileExists( ops[Parm1].OP.string) ));
    RETURN TRUE;
  END XQExists;


  PROCEDURE XQOneArray() : BOOLEAN;
    (* Used when we have one array in and out:
        OpResize    :  "*A=*A,JS,*S."
        OpElements  :  "*A=*A,JS,JS."
        OpReduce    :  "NA=NA,JS,JS."
        OpSetInterval:   "NA=NA,PS"
        OpForceInterval :"*A=*A,PS"
        OpSetStartTime  :"*A=*A,OS,*S"
        OpForceStartTime:"*A=*A,OS"
        OpUpper     :  "CA=CA."
        OpLower     :  "CA=CA."
        OpIdentity  :  "*A=*A."
        OpIF        :  "NA=*A,NS,NS."  (* note char case done elsewhere. *)
    *)
    VAR
      count : CARDINAL;
  BEGIN
    IF ops[Parm1].OP.base = IsNumber THEN
      RETURN XQOneNumArray( FALSE);
    ELSE
      WITH ops[Parm3] DO
        IF OP.base = IsChar THEN
          count := OP.value.SEL.strLen; (* length of the fill-in string *)
        ELSE
          count := OP.count; (* integer param for OpElements *)
        END;
      END;
      RETURN
        OneCharArrayOperation( ops[Parm1].OP.value, ops[Parm2].OP.count,
                               ops[Parm2].OP.value.SEL.realConstant,
                               count,
                               ops[Parm3].OP.string, whichOp,
                               ops[Parm0].OP.value);
    END;
  END XQOneArray;


  PROCEDURE XQIdentity() : BOOLEAN;
  BEGIN
    whichOp := OpIdentity;
    WITH ops[Parm1] DO
      IF OP.dim = IsArray THEN
        RETURN XQOneArray();
      ELSE
        ops[Parm0].OP := OP;
        RETURN TRUE;
      END;
    END;
  END XQIdentity;


  PROCEDURE XQCharCopy() : BOOLEAN;
    (* Used for:
        OpUpper     :  "C*=C*."
        OpLower     :  "C*=C*."
    *)
  BEGIN
    IF ops[Parm1].OP.dim = IsArray THEN
      RETURN XQOneArray();
    ELSE
      ops[Parm0] := ops[Parm1];
      IF whichOp = OpUpper THEN
        StrEdit.CAPstr( ops[Parm0].OP.string);
      ELSIF whichOp = OpLower THEN
        StrEdit.LowerStr( ops[Parm0].OP.string);
      ELSE
        HALT;
      END;
    END;
    RETURN TRUE;
  END XQCharCopy;


  PROCEDURE XQNumBinary() : BOOLEAN;
    (* Process the regular binary operations: *)
  BEGIN
    IF (ops[Parm1].OP.dim = IsScalar) AND (ops[Parm2].OP.dim = IsScalar) THEN
      RETURN XQTwoNumScalars();
    ELSIF ops[Parm2].OP.dim = IsScalar THEN
      RETURN P1ArrayP2Scalar();
    ELSIF ops[Parm1].OP.dim = IsScalar THEN
      RETURN P2ArrayP1Scalar();
    ELSE
      RETURN XQTwoNumArrays( FALSE);
    END;
  END XQNumBinary;


  PROCEDURE XQBinary() : BOOLEAN;
  BEGIN
    IF ops[Parm1].OP.base = IsNumber THEN
      RETURN XQNumBinary();
    ELSE
      RETURN XQ2CharParms();
    END;
  END XQBinary;


  PROCEDURE XQStrLen() : BOOLEAN;
  BEGIN
    ops[Parm1].OP.alreadyReleased := TRUE;
    ops[Parm0].OP.value.SEL.realConstant :=
                             FLOAT( ops[Parm1].OP.value.SEL.strLen);
    RETURN TRUE;
  END XQStrLen;


  PROCEDURE XQNumString() : BOOLEAN;
    CONST
      MaxWidth = 20;
    VAR
      width, deci  : CARDINAL;
  BEGIN
    width := ops[Parm2].OP.count;
    deci  := ops[Parm3].OP.count;
    IF NOT Numbers.CardIsBetween( 1 + deci + ORD(deci#0), width, MaxWidth)
    THEN
      RETURN OpErr1("Invalid width or decimal places");
    END;
    WITH ops[Parm0] DO
      StrConv.RealToStr( ops[Parm1].OP.value.SEL.realConstant, deci, width,
                             ops[Parm0].OP.string);
      IF deci = 0 THEN
        StrEdit.CutTrailingChars( ".", OP.string);
      END;
    END; (* with *)
    SetResultStringLength;
    RETURN TRUE;
  END XQNumString;


  PROCEDURE XQNum() : BOOLEAN;
    (* @NUM(string, defaultvalue) *)
    VAR
      result : REAL;
    PROCEDURE Sub() : BOOLEAN;
      VAR
        string : SmooFor1.LongString;
        i : CARDINAL;
        early : BOOLEAN;
        ch : CHAR;
    BEGIN
      string := ops[Parm1].OP.string;
      early := TRUE;
      SmooFor1.ResetNumberParse;
      FOR i := 0 TO HIGH(string) DO
        ch := string[i];
        IF ch = 0C THEN
          RETURN StrConv.StrToReal( string, 0, result);
        END;
        IF early  AND (ch # BlankChar) AND (ch # "-") THEN
          (* StrConv can catch double neg now, so don't worry about it. *)
          early := FALSE;
        END;
        IF NOT (early OR SmooFor1.IsPartOfSameNumber(ch)) THEN
          RETURN FALSE;
        END;
      END;
      RETURN FALSE;
    END Sub;
  BEGIN
    IF NOT Sub() THEN
      result := ops[Parm2].OP.value.SEL.realConstant;
    END;
    ops[Parm0].OP.value.SEL.realConstant := result;
    RETURN TRUE;
  END XQNum;


  PROCEDURE XQConstant() : BOOLEAN;
    (* "*A=*S,*A."  Second (array) operand is only used to establish
      number of elements and time interval.
    *)
  BEGIN
    ops[Parm2].OP.alreadyReleased := TRUE; (* b/c we never "Get" it. *)
    whichOp := OpConstant; (* because also called for OpIf, if PassThrough. *)
    IF ops[Parm1].OP.base = IsNumber THEN
      RETURN XQOneNumArray( TRUE);
    ELSE
      RETURN
        OneCharArrayOperation( ops[Parm2].OP.value, 0, 0.0,
                               ops[Parm1].OP.value.SEL.strLen,
                               ops[Parm1].OP.string, whichOp,
                               ops[Parm0].OP.value);
    END;
  END XQConstant;

  PROCEDURE XQOpArray() : BOOLEAN;
    (* "*A=PS,JS,*S."  *)
  BEGIN
    IF ops[Parm3].OP.base = IsNumber THEN
      RETURN XQOneNumArray( FALSE);
    ELSE
      RETURN
        OneCharArrayOperation( ops[Parm1].OP.value, (* not used *)
                               ops[Parm2].OP.count, (* nelems *)
                               ops[Parm1].OP.value.SEL.realConstant, (* interval *)
                               ops[Parm3].OP.value.SEL.strLen,
                               ops[Parm3].OP.string, whichOp,
                               ops[Parm0].OP.value);
    END;
  END XQOpArray;



  PROCEDURE CheckOp( specStr : ARRAY OF CHAR) : BOOLEAN;
    (* Parse the type specification string for this operator.
      See note in proc ValidateAndDoOp about string format.

      Validates the specification against the real parameter; if the spec is
      generic, fills it in based on the real parameter.

      Sets ops[Parm1 to nOperands], then sets ops[Parm0] for result.

      Not yet adapted to variable number of parameters, but would not take
      much (nOperands is already set on entry)

      If the operand count is incorrect, we halt (logic error), because
      SmooFor1 validates the operand count during parsing. So we can
      assume operand count is correct when doing stack/array cleanup.
    *)
    VAR
      iStr, iParm : CARDINAL;
      operationOK : BOOLEAN;
      genericResultDim : OperandDimEnum;

    PROCEDURE NextChar() : CHAR;
      VAR
        c : CHAR;
    BEGIN
      c := specStr[iStr];
      INC( iStr);
      RETURN c;
    END NextChar;

    PROCEDURE ErrCheck1( ok : BOOLEAN; str : ARRAY OF CHAR);
      (* if not ok, displays error msg and sets operationOK false. *)
      VAR
        ii : CARDINAL;
        str1 : ARRAY [0..8] OF CHAR;
    BEGIN
      IF NOT ok THEN
          ii := iParm;
          IF whichOp = OpRangePend THEN
            INC(ii);   (* internally, it uses one operand, but user thinks 2 *)
          END;
          CASE ii OF
            1 : str1 := "First"; |
            2 : str1 := "Second"; |
            3 : str1 := "Third";
          END;
          operationOK := OpErr3( str1, " parameter must be ", str);
      END;
    END ErrCheck1;

  BEGIN (* procedure CheckOp *)
    iStr := 0;
    iParm := Parm1;
    genericResultDim := IsScalar;
    operationOK := TRUE;
    LOOP
      (* processing sequence is iParm := 1 [2 [3]] 0 *)
      WITH ops[iParm] DO
        OP.alreadyReleased := FALSE;   (* default *)
        (* Decode the required type specification for this operator. *)
        CASE NextChar() OF
            "N" : OP.base := IsNumber;  |
            "O" : OP.base := IsNonNegNum;  | (* only scalar *)
            "P" : OP.base := IsPosNum;  |    (* only scalar *)
            "I" : OP.base := IsInteger; |    (* only scalar allowed now *)
            "J" : OP.base := IsPosInteger; | (* only scalar allowed now *)
            "C" : OP.base := IsChar;    |
            "T" : OP.base := IsTransform; |
            "1" : OP.base := ops[1].OP.base; |
            "2" : OP.base := ops[2].OP.base; |
            "3" : OP.base := ops[3].OP.base; |
            "*" : OP.base := BaseUnknown;
          ELSE    HALT;
        END;
        CASE NextChar() OF
            "S" : OP.dim := IsScalar; |
            "A" : OP.dim := IsArray; |
            "*" : OP.dim := DimUnknown;
          ELSE    HALT;
        END;

        IF iParm > Parm0 THEN
          (* Get the actual operand: string, real, or opaque type. *)
          OP.value := stack[stackSize - nOperands + iParm];

          (* If the param is a string scalar, get it now (this unifies
            the four different ways that a string may have been stacked,
            so that operators don't have to think about that).
          *)
          IF GetStackedString( OP.value, OP.string) THEN
          END;

          (* Now validate the actual parameter against this specification. *)
          CASE OP.base OF
              IsNumber, IsNonNegNum, IsPosNum, IsInteger, IsPosInteger :
                ErrCheck1( OP.value.SEL.type IN NumericElementTypes,
                           "numeric");
            | IsChar:
                ErrCheck1( OP.value.SEL.type IN CharElementTypes,
                           "character")
            | IsTransform:
                ErrCheck1( OP.value.SEL.type = StackedTransform,
                           "a transform")
            ELSE
                IF OP.value.SEL.type IN NumericElementTypes THEN
                  OP.base := IsNumber;
                ELSE
                  OP.base := IsChar;
                  ErrCheck1( OP.value.SEL.type IN CharElementTypes,
                             "numeric or character");
                END;
          END; (* case *)

          CASE OP.dim OF
              IsArray :
                ErrCheck1( OP.value.SEL.type IN ArrayElementTypes,
                           "an array");
            | IsScalar :
                ErrCheck1( NOT (OP.value.SEL.type IN ArrayElementTypes),
                           "a scalar");
                (* we check op type before value b/c it may have failed above *)
                IF OP.value.SEL.type = StackedRealConstant THEN
                  CASE OP.base OF
                      IsPosInteger, IsInteger:
                        ErrCheck1( RealIsOK( OP.value.SEL.realConstant, OP.count),
                                    "not very big");
                        IF operationOK AND (OP.base = IsPosInteger) THEN
                          ErrCheck1( OP.count # 0, "non-zero");
                        END;
                    | IsNonNegNum :
                        ErrCheck1( OP.value.SEL.realConstant >= 0.0,
                                   "non-negative");
                    | IsPosNum :
                        ErrCheck1( OP.value.SEL.realConstant > 0.0,
                                   "positive");
                    ELSE;
                  END; (* case *)
                END; (* if *)
            ELSE
                IF OP.value.SEL.type IN ArrayElementTypes THEN
                  OP.dim := IsArray;
                  genericResultDim := IsArray;
                ELSE
                  OP.dim := IsScalar;
                END;
          END; (* case *)
          IF NextChar() = "\" THEN
            IF iParm # nOperands THEN HALT END;
            iParm := 0;
          ELSE
            INC( iParm);
            IF iParm > nOperands THEN HALT END;
          END;
          IF operationOK AND (OP.base = IsChar) AND
               (OP.value.SEL.strLen > SmooFor1.MaxLongString)
          THEN
            HALT
          END;
        ELSE
          (* iParm = Parm0. We now have enough information to determine the
            type of the result. From this, validate rangeOpPending
            (only allowed for num array result).
          *)
          IF OP.base = BaseUnknown THEN HALT END;
          IF OP.dim = DimUnknown THEN
            OP.dim := genericResultDim; (* array if any unknown op was array. *)
          END;
          IF rangeOpPending THEN
            IF OP.dim # IsArray THEN
              RETURN RangeForbidden("scalar");
            END;
            IF OP.base # IsNumber THEN
              RETURN RangeForbidden("non-numeric");
            END;
          END;
          RETURN operationOK;
        END; (* if iParm *)
      END; (* with *)
    END; (* loop *)
  END CheckOp;


  PROCEDURE ValidateAndDoOp() : BOOLEAN;
    (* Parameter specification format:
      "xx[,yy][,zz]\ww.", where ww is the result, and xx,yy,zz are operands:

      NA, NS, or N* : numeric array or scalar, or either, respectively.
      CA, CS, or C* : char array or scalar, or either, respectively;
                      (empty scalar permitted)

      These are for validation of input params, not description of output:
      OS  : zero or positive real numeric scalar
      PS  : positive real numeric scalar
      IS : zero or positive integer scalar (not for parm0 result)
      JS : positive integer scalar (typically an index) (not for parm0 result)

      *A, *S: either numeric or character; must be array or scalar, rsp.
      **: any numeric or character, array or scalar type.
      1A, 1S, or 1*: same num/char as parm1.
      2A, 2S, or 2*: same num/char as parm2.

      TS: transform

      If result dim is unknown [*], then it's array iff any operand whose
      dim was also unknown [*] was array.
    *)

    VAR
      result : BOOLEAN;

    PROCEDURE CheckOpB(str : ARRAY OF CHAR);
    BEGIN
      result := CheckOp( str) AND XQBinary();
    END CheckOpB;

    PROCEDURE CheckOp1A(str : ARRAY OF CHAR);
    BEGIN
      result := CheckOp( str) AND XQOneArray();
    END CheckOp1A;


  BEGIN
    result := FALSE;
    CASE whichOp OF
        OpAdd       : CheckOpB( "**,1*\1*" ); (* for char, == OpConcat*)

      | OpSubtract,
        OpMultiply,
        OpDivide,
        OpAnd,
        OpOr        : CheckOpB( "N*,N*\N*" );

      | OpLT,
        OpLE,
        OpGT,
        OpGE,
        OpEQ,
        OpNE        : CheckOpB( "**,1*\N*" );

      | OpInterpol,
        OpExtract   : CheckOpB( "NA,NA,NS\NA" );

      | OpOrCarry   : CheckOpB( "NA,NA\NA" );

      | OpNot,
        OpSqrt,
        OpLog10,
        OpRound     : result := CheckOp( "N*\N*" )    AND XQNumUnary();
      | OpMod       : result := CheckOp( "N*,JS\N*" ) AND XQMod();
      | OpNeg       : result := CheckOp( "NS\NS")     AND XQNumUnary();

      | OpTimeIndex : result := CheckOp( "*A\NA" )    AND XQTimeIndex();

      | OpConstant  : result := CheckOp( "*S,*A\1A")  AND XQConstant();
      | OpArray     : result := CheckOp( "PS,JS,*S\3A") AND XQOpArray();
      | OpIdentity  : result := CheckOp( "**\1*" )    AND XQIdentity();

      | OpSum,
        OpMean,
        OpSDev,
        OpMedian,
        OpMin,
        OpMax,
        OpAny,
        OpAll,
        OpGetRange  : result := CheckOp( "NA\NS" )    AND XQArrayToReal();

      | OpADev      : result := CheckOp( "NA,OS\NS" ) AND XQArrayToReal();

      | OpInterval,
        OpStartTime : result := CheckOp( "*A\NS" )    AND XQArrayToReal();

      | OpCount     : result := CheckOp( "**\NS" )    AND XQCount();

      | OpIF        : result := CheckOp( "N*,**,2*\2*")  AND XQIF();

      | OpStringPos : CheckOpB( "C*,C*\N*" );
      | OpConcat    : CheckOpB( "C*,C*\C*" );
      | OpReplaceString: result:=CheckOp( "CS,CS,CS\CS" ) AND XQReplaceString();

      | OpSubString : result := CheckOp( "C*,N*,JS\C*")  AND XQSubstring();

      | OpStringLen : result := CheckOp( "C*\NS" )       AND XQStrLen();
      | OpNumString : result := CheckOp( "NS,JS,IS\CS")  AND XQNumString();
      | OpNum:        result := CheckOp( "CS,NS\NS")     AND XQNum();

      | OpUpper,
        OpLower     : result := CheckOp( "C*\C*" )       AND XQCharCopy();
      | OpCutLeft,
        OpCutRight  : CheckOpB( "CS,CS\CS");

      (* While from the user's perspective, @SETRANGE has two operands,
        the internal operator has one operand and leaves no result on stack.
      *)
      | OpRangePend : DEC(nOperands);  (* from 2 to 1 *)
                      result := CheckOp( "PS\NS" )       AND XQRangeOp();
      (* likewise, @ERR has one op, but internally it has none. *)
      | OpErrPend :  nOperands := 0;              result := XQErrOp();

      | OpElement   :     result := CheckOp( "*A,JS\1S" )    AND XQElement();
      | OpAppend    :     CheckOpB( "*A,1A\1A");

      | OpResize    :     CheckOp1A( "*A,JS,1S\1A" );
      | OpElements  :     CheckOp1A( "*A,JS,JS\1A" );
      | OpReduce    :     CheckOp1A( "NA,JS,JS\NA");
      | OpSetInterval,
        OpSetRangeMean,
        OpSetRangeMedian: CheckOp1A( "NA,PS\NA");
      | OpForceInterval:  CheckOp1A( "*A,PS\1A");
      | OpSetStartTime:   CheckOp1A( "*A,OS,1S\1A");
      | OpForceStartTime: CheckOp1A( "*A,OS\1A");

      | OpTransform : result := CheckOp( "NA,TS\NA" )   AND XQTransform();
      | OpParam     : result := CheckOp( "JS,CS,CS\CS") AND XQOpParam();
      | OpInfo      : result := CheckOp( "CS,CS,CS\CS") AND XQInfo();
      | OpType      : result := CheckOp( "CS,IS\CS")    AND XQOpType();
      | OpExists    : result := CheckOp( "CS\NS")       AND XQExists();
      ELSE HALT; (* including OpAbort & OpEval *)
    END; (* case whichOp *)
    RETURN result;
  END ValidateAndDoOp;


  PROCEDURE ReleaseOperands( first : CARDINAL; arraysActive : BOOLEAN);
    (**** This procedure needs all the array operands to be defined still,
     ***  so that they can be released. Therefore the XQ procs must not
     ***  overwrite these, though it may exchange them.
     *** Also: operators should not return false after activating any arrays,
     ***  because this proc won't be called if operator fails.

     The params are for processing OpErrPend; first = Parm0 if we are going
     to discard the result before stacking the error value, and arraysActive
     is false when the operands were not loaded so don't need to be released,
     but do need to be erased here because we're not going to clear the
     stack.
    *)
    VAR
      iParm : CARDINAL;
  BEGIN
    DEC( stackSize, nOperands);
    FOR iParm := first TO nOperands DO
      WITH ops[iParm] DO
        IF OP.dim = IsArray THEN
          (* This will do all the necessary housekeeping; whether the array
            was re-used (changed), and whether it was temporary:
          *)
          IF arraysActive AND NOT OP.alreadyReleased THEN
            SmooArrays.ReleaseArrayData( OP.value.SEL.data, FALSE);
            DEC( nGets);
          END;
          IF SmooArrays.EraseInactiveTemp( OP.value.SEL.data, TRUE) THEN
            DEC(nTempEnlists);
          END;
        ELSIF iParm # Parm0 THEN
          DisposeTempLongString( OP.value);
        END; (* if OP.dim *)
      END; (* with *)
    END; (* for *)
  END ReleaseOperands;

  PROCEDURE ReleaseAndStackResult() : BOOLEAN;
    (* Release/unlock the changed array only after all other locks have ended
      (necessary b/c if it's not locked, it will need to be copied, which
      can't be done when any other lock is active.)
      **** I'm not certain that the operand stack will be left in good
      ***  condition if there is a memory error (when this returns false).
    *)
  BEGIN
    WITH ops[Parm0] DO
      IF OP.dim = IsArray THEN
        IF NOT OP.alreadyReleased THEN
          SmooArrays.ReleaseArrayData( OP.value.SEL.data, TRUE);
          DEC( nGets);
        END;
      ELSIF OP.base = IsNumber THEN
        OP.value.SEL.type := StackedRealConstant;
      ELSIF OP.value.SEL.strLen <= SmooFor1.MaxConstString THEN
        OP.value.SEL.type := StackedString;
        StringCopy( OP.string, OP.value.SEL.stringConst, OP.value.SEL.strLen);
      ELSE
        OP.value.SEL.type   := StackedTempLongString;
        IF NOT AllocStringMem( OP.string, OP.value.SEL.strHandle,
                               OP.value.SEL.strLen)
        THEN
          RETURN FALSE;
        END;
        INC(nTempEnlists);
      END;
      INC( stackSize);
      stack[stackSize] := OP.value;
    END; (* with *)
    RETURN TRUE;
  END ReleaseAndStackResult;

  VAR
    opOK : BOOLEAN;

BEGIN (* proc DoAnOperation *)
  globalOperator := whichOp;           (* for ermsgs only. *)
  nGets := 0;

  (* Set these so they can be passed safely even for ops w/1 or 2 operands. *)
  ops[Parm2].OP.value.SEL.realConstant := 0.0;
  ops[Parm3].OP.value.SEL.realConstant := 0.0;
  ops[Parm2].OP.string := "";
  ops[Parm3].OP.string := "";
  ops[Parm2].OP.count := 0;
  ops[Parm3].OP.count := 0;
  opOK := ValidateAndDoOp();
  IF errOpPending THEN
    ReleaseOperands(Parm1 - ORD(opOK), opOK);
    WITH ops[Parm0] DO
      OP.dim  := IsScalar;
      OP.base := IsNumber;
      OP.value.SEL.realConstant := FLOAT(pendingErrCount);
    END;
    opOK := ReleaseAndStackResult();
    errOpPending := FALSE;
  ELSIF opOK THEN
    ReleaseOperands( Parm1, TRUE);
    rangeOpPending := whichOp = OpRangePend;
    errOpPending := whichOp = OpErrPend;
    IF NOT (rangeOpPending OR errOpPending) THEN
      opOK := ReleaseAndStackResult();
    END;
  END;
  IF nGets # 0 THEN HALT END;
  globalOperator := NotAnOp;
  RETURN opOK;
END DoAnOperation;



PROCEDURE XCalcFormula
          (     fdefIn       : SmooFileDefs.FileDef;       (* in *)
            VAR form         : SmooVariables.Formula;      (* in *)
                variDest     : SmooVariables.Variable;     (* in *)
            VAR dataOut      : SmooArrays.DataArray        (* out *)
          )                  : BOOLEAN;     (* out - success/failure *)
  (* calculate the data value of a formula for one file/variable array. *)

  VAR
    stackSize : CARDINAL;
    expectedStackSize : CARDINAL;   (* just used for validity check *)
    expectedTempEnlists : CARDINAL;
    pStack     : POINTER TO StackType;
    pTempSteps  : SmooFor1.PCodedSteps;
    stackBytes, stepsBytes : CARDINAL;
    stepNum    : CARDINAL;
    pFormula      : SmooFor1.PFormula;
    formulaDependsOnFile : BOOLEAN;
    strictConstant: BOOLEAN;
    destIsVar     : BOOLEAN;         (* destination is a variable *)
    filePending   : BOOLEAN;
    stringPending : BOOLEAN;
    saveCase      : BOOLEAN;
    pendingFile : SmooFileDefs.FileDef;
    pendingStrLen : CARDINAL;

  PROCEDURE UnwindRecursion;
  BEGIN
    DEC(recursionLevel);
    IF nTempEnlists # expectedTempEnlists THEN HALT END;
  END UnwindRecursion;

  PROCEDURE SetCase( yn : BOOLEAN);
  BEGIN
    PosUtils.CaseSensitive := yn;
  END SetCase;


  PROCEDURE DisposeOfRemainingStack;
    (* dispose of all temporary storage on the stack. *)
    VAR
      stackIndex : CARDINAL;
  BEGIN
    FOR stackIndex := stackSize TO 1 BY -1  DO
      WITH pStack^[stackIndex] DO
        CASE SEL.type  OF
            StackedRealConstant,
            StackedString,
            StackedLongString,
            StackedStringVar,
            StackedTransform :; (* no action needed. *)

          | StackedTempLongString :
              DisposeTempLongString( pStack^[stackIndex]);

          | StackedCharArray,
            StackedCardArray :
              IF SmooArrays.EraseInactiveTemp( SEL.data, FALSE) THEN
                DEC(nTempEnlists);
              END;
          ELSE
            HALT; (* Evaluation stack corrupted: invalid type found. *)
        END ; (* case type *)
      END ; (* with stack *)
    END ; (* for stackIndex *)
  END DisposeOfRemainingStack; (* procedure  *)


  PROCEDURE CheckAndIncrementStack();
    (* increment the stack index if possible *)
  BEGIN
    IF stackSize >= SmooFor1.MaxEvalStackDepth THEN
      HALT; (* Formula evaluation stack overflowed; logic error, not user. *)
    END;
    INC(stackSize);
  END CheckAndIncrementStack; (* procedure  *)


  PROCEDURE SetARealConstant( x : REAL);
  BEGIN
    CheckAndIncrementStack;
    WITH pStack^[stackSize] DO
      SEL.type := StackedRealConstant;
      SEL.realConstant := x;
    END;
  END SetARealConstant;


  PROCEDURE SetAShortString( stringConst : SmooFor1.ConstString);
  BEGIN
    CheckAndIncrementStack;
    WITH pStack^[stackSize] DO
      SEL.type := StackedString;
      SEL.stringConst := stringConst;
      SEL.strLen := M2Strings.Length(stringConst);
    END;
  END SetAShortString;


  PROCEDURE SetALongString( longString : VStorage.MemHandle);
  BEGIN
    CheckAndIncrementStack;
    WITH pStack^[stackSize] DO
      SEL.type := StackedLongString;
      SEL.strLen := pendingStrLen;
      SEL.strHandle := longString;
    END;
    stringPending := FALSE;
  END SetALongString;


  PROCEDURE SetAVariable( whichVar : SmooVariables.Variable) : BOOLEAN;
    VAR
      arrayData  : SmooArrays.DataArray;
      arrayInfo  : SmooArrays.ArrayInfo;
      fileDef    : SmooFileDefs.FileDef;

    PROCEDURE ErrVar(str1, str3, str4 : ARRAY OF CHAR) : BOOLEAN;
      VAR
        oldVarInfo : SmooVariables.VariableInfo;
    BEGIN
      SmooVariables.GetVariableInfo( whichVar, oldVarInfo);
      PassError.MessageBox4( str1, oldVarInfo.name, str3, str4);
      RETURN FALSE;
    END ErrVar;

    PROCEDURE Error( str : ARRAY OF CHAR) : BOOLEAN;
      VAR
        fileInfo   : SmooFileDefs.FileDefInfo;
    BEGIN
      SmooFileDefs.GetFileDefInfo( fileDef, fileInfo);
      RETURN ErrVar( str, FileDelim, fileInfo.name);
    END Error;

  BEGIN (* procedure SetAVariable *)
    IF filePending THEN
      fileDef := pendingFile;          (* specified explicitly by user. *)
    ELSE
      fileDef := fdefIn;               (* from the input data. *)
    END;

    SetCase( saveCase);
    IF NOT SmooArrays.GetOrCreateArray( fileDef, whichVar,
                                        SmooArrays.AnyData, arrayData)
    THEN
      RETURN Error("Can't locate data for variable ");
    END;
    SetCase( TRUE);

    SmooArrays.GetArrayInfo( arrayData, arrayInfo);
    IF NOT filePending AND (arrayInfo.fileID # SmooFileDefs.NoFileDef) THEN
      formulaDependsOnFile := TRUE;
    END;

    IF arrayInfo.dataKind = SmooArrays.NumericScalar THEN
      SetARealConstant( arrayInfo.scalarValue);
    ELSE
      CheckAndIncrementStack;
      WITH pStack^[stackSize] DO
        SEL.data := arrayData;
        CASE arrayInfo.dataKind  OF
            SmooArrays.CharScalar:
              SEL.type   := StackedStringVar;
              SEL.strLen := M2Strings.Length( arrayInfo.scalarString);
          | SmooArrays.LongCharScalar:
              SEL.type   := StackedStringVar;
              SEL.strLen := arrayInfo.longStringSize;
          | SmooArrays.CharArray:
              SEL.type   := StackedCharArray;
              SEL.strLen := arrayInfo.charsPerElem;
          ELSE
              SEL.type  := StackedCardArray;
              SEL.range := arrayInfo.HiRange; (**** Assuming LoRange = 0 *)
        END; (* case *)
      END; (* with stack *)
    END;
    filePending := FALSE;
    RETURN TRUE;
  END SetAVariable;


  PROCEDURE SetATransform( transform : SmooTransforms.Transform);
  BEGIN
    CheckAndIncrementStack;
    WITH pStack^[stackSize] DO
      SEL.transform := transform;
      SEL.type      := StackedTransform;
    END;
  END SetATransform;


  PROCEDURE GetDestVarInfo( VAR destVarInfo : SmooVariables.VariableInfo);
  BEGIN
    SmooVariables.GetVariableInfo( variDest, destVarInfo);
  END GetDestVarInfo;


  PROCEDURE FormulaError() : BOOLEAN;
    VAR
      fileInfo : SmooFileDefs.FileDefInfo;
      destVarInfo  : SmooVariables.VariableInfo;
  BEGIN
    DisposeOfRemainingStack;
    IF destIsVar THEN
      SmooFileDefs.GetFileDefInfo( fdefIn, fileInfo);
      GetDestVarInfo( destVarInfo);
      PassError.MessageBox4("... error while computing formula for variable: ",
                             destVarInfo.name, FileDelim, fileInfo.name);
    END;
    UnwindRecursion;
    SetCase( saveCase);
    RETURN FALSE;
  END FormulaError;


  PROCEDURE AllocDos( VAR add : SYSTEM.ADDRESS; size : CARDINAL) : BOOLEAN;
  BEGIN
    IF NOT VStorage.DosAvail( size) THEN
      MemError( FALSE);
      RETURN FALSE;
    END;
    VStorage.DosAlloc( add, size);
    RETURN TRUE;
  END AllocDos;

  PROCEDURE DisposeTempMem;
  BEGIN
    VStorage.DosDealloc( pTempSteps, stepsBytes);
    VStorage.DosDealloc( pStack, stackBytes);
  END DisposeTempMem;


  PROCEDURE FormulaErrorMem() : BOOLEAN;
  BEGIN
    IF FormulaError() THEN END;
    DisposeTempMem; (* must do after FormulaError b/c it disposes of stack *)
    RETURN FALSE;
  END FormulaErrorMem;


  PROCEDURE ProcessOpEval() : BOOLEAN;
    VAR
      expression, varName : SmooFor1.LongString;
      exactVar : SmooQualify.ExactVariable;

    PROCEDURE Err(s1 : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      globalOperator := OpEval;
      RETURN OpErr1(s1);
    END Err;


  BEGIN
    IF rangeOpPending THEN
      RETURN RangeForbidden("@EVAL");
    END;
    IF NOT GetStackedString( pStack^[stackSize], expression) THEN
      RETURN Err("Parameter must be a string");
    END;
    StrEdit.CrunchBlanks( expression);
    IF SmooQualify.FindQualifiedVar( expression, TRUE, exactVar, TRUE) THEN
      IF exactVar.fileID # SmooFileDefs.NoFileDef THEN
        pendingFile := exactVar.fileID;
        filePending := TRUE;
      END;
      DisposeTempLongString( pStack^[stackSize]);
      DEC(stackSize);
      IF SetAVariable( exactVar.variID) THEN
        RETURN TRUE;
      END;
    END;
    RETURN Err("");
  END ProcessOpEval;



  PROCEDURE NormalizeRetVal() : BOOLEAN;
    (* kinds of destinations:
      - formula variable (destVarInfo.kind is xxxFormula)
        or temporary array (variDest = NoVariable)
         - numeric scalar  (NumberFormula)
         - numeric array   ditto
         - char scalar     (CharFormula; but NumberFormula before first eval.)
         - char array      ditto

      - replaced variable (destVarInfo.kind should be respected):
         - numeric array   (NumberField)
         - char array      (CharField) - char length must match also
    *)
    VAR
      destIsField  : BOOLEAN;        (* destination is a field variable. *)
      destIsReplaceable : BOOLEAN;   (* dest is field or ValueByFile *)
      longString   : SmooFor1.LongString;
      resultIsTemporary : BOOLEAN; (* true except for named array *)
      fdefOut   : SmooFileDefs.FileDef;
      destVarInfo  : SmooVariables.VariableInfo;

    PROCEDURE CheckArrayResult
              ( matchKind : SmooVariables.KindOfVariable;
                strName   : ARRAY OF CHAR
              )           : BOOLEAN;
      VAR
        arrayInfo : SmooArrays.ArrayInfo;
    BEGIN
      SmooArrays.GetArrayInfo( pStack^[1].SEL.data, arrayInfo);
      resultIsTemporary := ArrayIsTemporary( arrayInfo);
      IF destIsVar THEN
        IF destIsField  THEN
          IF destVarInfo.kind # matchKind THEN
            PassError.MessageBox4( "Can't replace a non-", strName,
                                   " field with an array which is ", strName);
            RETURN FALSE;
          END;
          IF NOT SmooFileDefs.InheritInterval( arrayInfo.interval,
                                            arrayInfo.startTime, fdefOut,
                                            "data array and file definition")
          THEN
            RETURN FALSE;
          END;
        END;
        RETURN resultIsTemporary OR
              DoAnOperation( OpIdentity, 1, stackSize, pStack^);
      END;
      RETURN TRUE;
    END CheckArrayResult;

  BEGIN (* procedure NormalizeRetVal *)
    resultIsTemporary := TRUE;
    destIsReplaceable := TRUE;
    destIsField := FALSE;
    IF destIsVar THEN
      GetDestVarInfo( destVarInfo);
      CASE destVarInfo.kind OF
          SmooVariables.ErasedVar,
          SmooVariables.Residual :
            HALT;
        | SmooVariables.NumberField,
          SmooVariables.CharField :
            destIsField := TRUE;
        | SmooVariables.ValueByFile :
            ;
        | SmooVariables.FormulaVar:
            destIsReplaceable := FALSE;
      END;
      IF formulaDependsOnFile OR destIsReplaceable THEN
        fdefOut := fdefIn;
      ELSE
        fdefOut := SmooFileDefs.NoFileDef;
      END;
    END;

    WITH pStack^[1] DO           (* shortcut SEL *)
      (**** Implementation-dependent: SEL modified indirectly in OpIdentity: *)
      CASE SEL.type OF
          StackedRealConstant,
          StackedString,
          StackedLongString,
          StackedTempLongString,
          StackedStringVar :
            IF destIsField THEN
              PassError.MessageBox1(
               "REPLACE value must be an array, not a single (scalar) value");
              RETURN FALSE;
            END;
            IF GetStackedString( pStack^[1], longString) THEN
              IF EnlistCharScalar( longString, dataOut, pStack^[1].SEL.strLen)
              THEN
                DisposeTempLongString( pStack^[1]);
              ELSE
                RETURN FALSE;          (* will be disposed of with stack. *)
              END;
            ELSE
              EnlistNumScalar( SEL.realConstant, dataOut);
            END;

        | StackedCardArray :
            IF NOT CheckArrayResult( SmooVariables.NumberField, "numeric") THEN
              RETURN FALSE;
            END;
            dataOut := SEL.data;

        | StackedCharArray :
            IF NOT CheckArrayResult( SmooVariables.CharField, "character") THEN
              RETURN FALSE;
            END;
            IF destIsField AND (destVarInfo.CharSize # SEL.strLen) THEN
              PassError.MessageBox2(
                "You may only replace a character field variable with an ",
                "array whose elements have the same number of characters");
              RETURN FALSE;
            END;
            dataOut := SEL.data;

        | StackedTransform :
            PassError.MessageBox1(
              "A formula must not return a transform name");
            RETURN FALSE;
      END; (* case *)

      IF destIsVar THEN
        IF destIsReplaceable THEN
          (* If this is a formula, its previous contents and dependencies
            if any were already wiped out when we redefined it.
            But if a field, we must remove these now.
            This must be done before we associate the array with variID:
            If it is a replaced value for a particular file, we treat
            it just like a field.
            **** The only peculiarity is that if it is a replaced value
            ***  with no file qualifier, then we'll erase all existing
            ***  data (qualified or not) for this variable. Therefore:
            ***    var.file := x   is overridden by a subsequent:
            ***    var      := y
          *)
          SmooArrays.EraseArraysDependentOn( fdefOut, variDest);
          IF destIsField THEN
            SmooArrays.SetSaveStatus( dataOut, SmooArrays.SSChangedField);
          END;
        END;
        (* we know dataOut is temporary b/c scalars are always enlisted
          as temps, and a named array is always copied if destIsVar.
        *)
        SmooArrays.NameArray( dataOut, fdefOut, variDest);
        DEC( nTempEnlists);  (* result is no longer temporary *)
      ELSIF resultIsTemporary THEN
        DEC( nTempEnlists);  (* assume that caller will erase it when done. *)
      END;
    END; (* with *)
    RETURN TRUE;
  END NormalizeRetVal;

BEGIN (* procedure XCalcFormula *)
  saveCase := PosUtils.CaseSensitive;
  SetCase( TRUE);
  globalOperator := NotAnOp;
  stackSize := 0;
  destIsVar := variDest # SmooVariables.NoVariable;
  INC(recursionLevel);
  IF recursionLevel = 1 THEN
    nTempEnlists := 0;
  END;
  expectedTempEnlists := nTempEnlists;
  rangeOpPending := FALSE;
  errOpPending   := FALSE;
  filePending    := FALSE;
  stringPending  := FALSE;
  strictConstant := TRUE;
  formulaDependsOnFile := FALSE;
  pFormula := SmooFor1.ConvertFormulaToPointer( form);
  IF pFormula = NIL THEN HALT END; (* was disposed, why being calc'd again? *)
  WITH pFormula^ DO (* shorthand PFH *)
    stackBytes := ORD(PFH.maxDepth) * StackElemSize;
    stepsBytes := ORD(PFH.nSteps) * SmooFor1.CodedStepSize;
    IF NOT ( AllocDos( pStack, stackBytes) AND
             AllocDos( pTempSteps, stepsBytes) )
    THEN
      RETURN FormulaError();
    END;
    VStorage.ReadMem( PFH.stepsHandle, 0, pTempSteps, stepsBytes);
    FOR stepNum := 1 TO ORD(PFH.nSteps)  DO
      WITH pTempSteps^[stepNum] DO  (* shorthand COS *)
        IF (rangeOpPending OR
            errOpPending) AND (COS.step # DoOperation) THEN HALT END;
        IF filePending    AND (COS.step # SetVariable) THEN HALT END;
        IF stringPending  #   (COS.step = SetLongStr)  THEN HALT END;
        CASE COS.step  OF
            SetRealConstant : SetARealConstant( COS.constant);
          | SetString       : SetAShortString( COS.string);
          | SetLongStr      : SetALongString( COS.longString);
          | SetVariable :
              strictConstant := FALSE;
              IF NOT SetAVariable( COS.variable) THEN
                RETURN FormulaErrorMem();
              END;
          | SetTransform :
              strictConstant := FALSE;
              SetATransform( COS.transform);
          | DoOperation :
              IF stackSize < COS.nOperands THEN HALT END;
              expectedStackSize := stackSize - COS.nOperands + 1;
                (* Note; for OpRangePend, COS.nOperands will be 2, but the
                  n operands used is 1, but since there is no stacked result,
                  expectedStackSize computation is done normally.
                  (There will always be another operand on the stack when
                  OpRangePend occurs, but it's used by the following operand.)
                *)
              IF COS.operation = OpEval THEN
                strictConstant := FALSE;
                IF NOT ProcessOpEval() THEN
                  RETURN FormulaErrorMem();
                END;
              ELSIF NOT DoAnOperation( COS.operation, COS.nOperands,
                                       stackSize, pStack^)
              THEN
                RETURN FormulaErrorMem();
              END;
              IF expectedStackSize # stackSize THEN HALT END;
          | FilePrefix:
              strictConstant := FALSE;
              filePending := TRUE;
              pendingFile := COS.fileDef;
          | StringPrefix:
              stringPending := TRUE;
              pendingStrLen := COS.strLen;
          ELSE
              HALT; (* Formula corrupted - undefined step encountered. *)
        END; (* case *)
      END; (* with *)
    END; (* for *)
  END; (* with pFormula *)

  IF rangeOpPending OR errOpPending OR filePending OR stringPending THEN
    HALT
  END;
  IF stackSize # 1 THEN HALT END; (* Too many operands; parser error? *)

  IF NormalizeRetVal() THEN
    DisposeTempMem;
    UnwindRecursion;
    IF strictConstant THEN
      XDisposeFormula(form);
    END;
    SetCase( saveCase);
    RETURN TRUE;
  END;
  RETURN FormulaErrorMem();
END XCalcFormula; (* procedure  *)


PROCEDURE XTransientFormula
          (     fdefIn       : SmooFileDefs.FileDef;     (* in *)
                vari         : SmooVariables.Variable;     (* in *)
            VAR string       : ARRAY OF CHAR;              (* in *)
            VAR dataOut      : SmooArrays.DataArray        (* out *)
          )                  : BOOLEAN;     (* out - success/failure *)
  (* For the specified file, compute the specified formula. If fdefIn is
    NoFileDef, then all variables in the formula must have file qualifiers.
  *)
  VAR
    form : SmooVariables.Formula;
    ok   : BOOLEAN;
BEGIN
  (**** Use NoVariable instead of vari here, so no circularity checking. *)
  IF NOT XNewFormula( SmooVariables.NoVariable, string, form) THEN
    RETURN FALSE;
  END;
  ok := XCalcFormula( fdefIn, form, vari, dataOut);
  XDisposeFormula( form);
  RETURN ok;
END XTransientFormula;


BEGIN
  SmooFor0.NewFormula                := XNewFormula;
  SmooFor0.DisposeFormula            := XDisposeFormula;
  SmooFor0.FormulaDependsOnVariable  := XFormulaDependsOnVariable;
  SmooFor0.FormulaDependsOnTransform := XFormulaDependsOnTransform;
  SmooFor0.FormulaDependsOnFile      := XFormulaDependsOnFile;
  SmooFor0.CalcFormula               := XCalcFormula;
  SmooFor0.TransientFormula          := XTransientFormula;
  recursionLevel := 0;
END  SmooFor2. (* implementation module *)
(* CRC = 61905;108 08 03 20 03 00 *)
