IMPLEMENTATION MODULE SmooVariables;
(*
Copyright (c) Delta Software, 1987-1996. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  May 8, 1996 5:55 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:	
  Maintain data variables in Smooth identifier list.

Revision History:
  May 14, 1987 - first draft
  May 29, 1987 - import EraseArraysForVariable.
  May 30, 1987 - comments, cleanup.
    Correct ForVariablesDependentOn - was backwards! Put in submodule
  May 31, 1987 - add const DEBUGGING to ForVariablesDependentOn for
    test output; correct undefined return and incomplete operation 
    in ForVariablesAffecting. ErrorBox2 in NewVariable.
  June 2, 1987 - simplify ForVariablesDependentOn - it was a maze!
    add FormulaDefinition
  June 3, 1987 - set DEBUGGING FALSE;
  September 24, 1987 - clean up per M2check.
  April 9, 1988 - comment only
  December 2, 1988 - Parse now returns an attempt at range of formula var.
  December 21, 1988 - line 60, coerce to VariProc, to pass JPI bug
  February 22, 1990 - mbc.  M2CHECK.
  March 11, 1990 - use M2Strings.
  July 30, 1990 - mbc. Experiment to try and solve leak problem.  As of
    8/1/90, not found. 
  May 17, 1991 - add ChangeVariableInfo.
  December 14, 1992 - plug leaks: when EraseVariable, must DisposeFormula;
    also, new termproc VarTermProc.
  April 7, 1993 - replace SmooError with PassError and HALT.
  March 6-7, 1994 - extract formula definition from SmooVari.DEF
    to SmooFormulas.MOD. As a result, rename proc DependsOnVar to
    Var1DependsOnVar2, and export it. Part of this gets extracted
    to new proc SmooFormulas.FormulaDependsOnVariable.
    Note that KindOfVariable NumberTransform is apparently never used anywhere!
    Still we leave it in for now. Qualify imports.
    In proc EraseDependentData, add a call to DisposeAssociatedData, to stop
    leak if a formula is redefined.
  March 15, 1994 - when a formula variable is erased, change it to a regular
    numeric variable (proc DisposeAssociatedData) to stop a bug (see comment
    there).
  December 4, 1994 - adapt NewFormula call to new params (no range values
    returned in value parms).
  January 17, 1995 - initialize NInstances in NewVariable, and check that
    it is zero at end of internal DisposeAssociatedData.
  January 21-25, 1995 - SmooVariables.NumberTransform no longer exists.
    In proc DisposeAssociatedData, set kind to new enum value ErasedVar.
    When calling GetOrCreateArray, use new param ArrayOrScalar.
  January 29-31, 1995 - validate CharSize in proc NewVariable.
    Add proc NVariables.
    In FormulaDefinition, call EraseDependentData before parsing formula
    (was done at the end, as part of NewVariable).
    Also check for ErasedVar before checking dependencies, etc.
  February 4, 1995 - Range of an array is no longer stored here, but in Arrays.
    So don't zeroize it in proc FormulaDefinition.
  December 15, 1995 - support new KindOfVariable CharFormula, and FormulaKinds
  February 11-12, 1996 - New KindOfVariable FormulaVar (instead of 2 kinds).
    Change ArrayOrScalar to AnyData.
  March 16, 1996 - export VarTermProc, for better control over order.
  March 18, 1996 - change proc EraseVariable not to compute dependent arrays.
    Reason: it's trying to compute these for files that wouldn't ever use it,
    causing spurious error messages. Also the side effects are a little too
    subtle, inconsistent. Better to have an explicit "compute" command when 
    this kind of action is needed.
  March 28-30, 1996 - for protection, don't permit a field variable to be
    redefined as a formula (must Replace, or first erase).
    Tidy comments.
  April 14-16, 1996 - adapt to change in NewSmoothIdent params.
    In Var1DependsOnVar2, check for disposed formula.
    Qualify variable pointer.
  April 20, 1996 - replace VarTermProc with ForgetAllVars.
    change DisposeAssocData param from VAR to value.
  April 30, 1996 - varinfo.formula is now named .vformula.
  May 2-8, 1996 - new EraseVariableID (buggy, then fixed). 
    Change string params to VAR.

  **** 1/95 The design, of when objects get erased as Identiifiers, 
  ***  vs marked as ErasedVar, has gotten confusing, possibly buggy.
*)
(* Logitech modules: *)
IMPORT SYSTEM, RTSMain;
IMPORT StrEdit, M2Strings, Numbers;
IMPORT PassError;
IMPORT SmooFormulas, SmooArrays, SmooFileDefs, SmooIdent;

TYPE
  Variable = POINTER TO VariableRecord;
  VariableRecord =
    RECORD 
      VI : VariableInfo;
    END;

  (**** Note: Formula is actually implemented in SmooFormula, but to avoid
   ***   circular DEF file dependencies, it is nominally defined here, then
   ***   coerced and actually implemented there.
  *)
  Formula = SYSTEM.ADDRESS;
CONST
  VarIDSize = SYSTEM.SIZE(VariableRecord);  
VAR
  numOfVariables : ARRAY KindOfVariable OF CARDINAL;

PROCEDURE EraseDependentData( name : ARRAY OF CHAR);
  (* local - used by NewVariable, when "vari" is being redefined.
   ** NOTE: If we use this anwhere other than NewVariable, be careful
   ** of processing numOfVariables[ErasedVar].
  *)
  VAR
    vari : Variable;
    dumBool : BOOLEAN;
BEGIN
  IF NOT FindVariable( name, vari) THEN HALT END;
  IF vari^.VI.kind # ErasedVar THEN
    dumBool := ForVariablesDependentOn( vari, SmooArrays.EraseArraysForVariable);
    DisposeAssocData( vari); (* in particular, dispose formula if needed. *)
    DEC( numOfVariables[ErasedVar]);     (* was incremented in DisposeAssoc.. *)
  END;
END EraseDependentData;


PROCEDURE NewVariable( info : VariableInfo)                 (* in *)
                     : BOOLEAN;                (* out - success/failure *)
  (* Define or redefine a variable to the specifications in info. *)
BEGIN
  IF (info.kind = CharField) AND 
    NOT Numbers.CardIsBetween(1, info.CharSize, MaxCharSize)
  THEN
    PassError.MessageBox3( "The size of a CHAR field must be between 1 and ",
                           MaxCharSizeStr, " characters");
    RETURN FALSE;
  END;
  info.NInstances := 0;
  IF NOT SmooIdent.NewSmoothIdent( info.name, SmooIdent.VarIDCode, "variable",
                                   info, EraseDependentData) 
  THEN
    RETURN FALSE;
  END;
  INC( numOfVariables[info.kind]);
  RETURN TRUE;
END NewVariable;


PROCEDURE FormulaDefinition( VAR name, string : ARRAY OF CHAR) : BOOLEAN;
  (* create a new variable which will be computed from "string" formula *)
  VAR
    varInfo : VariableInfo;
    vari    : Variable;
BEGIN 
  IF FindVariable( name, vari) THEN
    IF vari^.VI.kind IN DatabaseFieldKinds THEN
      PassError.MessageBox3( name, 
        " is a field variable. Use REPLACE to change its contents,",
        " or erase it before redefining it as a formula");
      RETURN FALSE;
    END;
  ELSE
    vari := NoVariable;
  END;
  IF NOT SmooFormulas.NewFormula( vari, string, varInfo.vformula) THEN
    RETURN FALSE;
  END;
  M2Strings.Assign( name, varInfo.name);
  varInfo.kind := FormulaVar;
  IF NOT NewVariable( varInfo) THEN
    SmooFormulas.DisposeFormula( varInfo.vformula);
    RETURN FALSE;
  END;
  RETURN TRUE;
END FormulaDefinition;


PROCEDURE FindVariable( VAR name : ARRAY OF CHAR;           (* in *)
                        VAR vari : Variable)                (* out *)
                      : BOOLEAN;                (* out - success/failure *)
BEGIN 
  RETURN SmooIdent.SmoothFind( name, SmooIdent.VarIDCode, VarIDSize, vari);
END FindVariable;


PROCEDURE FindNextVariable( VAR FromStart : BOOLEAN;     (* in/out *)
                            VAR vari : Variable)         (* out *)
                          : BOOLEAN;         (* out - success/failure *)
  (* If FromStart, starts search for next variable at start *)
  (* of list; else resumes search after last one found. Always sets *)
  (* FromStart to FALSE. Returns TRUE, and sets vari if found. *)
BEGIN
  RETURN SmooIdent.SmoothFindNext( FromStart, SmooIdent.VarIDCode,
                                   VarIDSize, vari);
END FindNextVariable;


PROCEDURE GetVariableInfo( vari : Variable;              (* in *)
                           VAR info : VariableInfo);     (* out *)
  (* return the specifications of this variable. *)
BEGIN
  info := vari^.VI;
END GetVariableInfo;


PROCEDURE ChangeVariableInfo( vari : Variable;              (* in *)
                              info : VariableInfo);         (* in *)
  (* change the specifications of this variable (after GetVariableInfo). *)
  (* Use with care, as others may assume previous values of info. *)
BEGIN
  vari^.VI := info;
END ChangeVariableInfo;


PROCEDURE Var1DependsOnVar2( var1, var2 : Variable) : BOOLEAN;
  (* Is "var1" dependent on "var2", indirectly or directly? *)
BEGIN
  IF var1 = NIL THEN
    RETURN FALSE;
  END;
  IF var1 = var2 THEN
    RETURN TRUE;
  END;
  WITH var1^ DO
    RETURN (VI.kind = FormulaVar) AND (VI.vformula # NIL) AND (var2 # NIL) AND
            SmooFormulas.FormulaDependsOnVariable( VI.vformula, var2)
  END;
END Var1DependsOnVar2;


PROCEDURE ForVariablesDependentOn
          (     vari         : Variable;          (* in - parent variable *)
                doProc       : VariProc           (* in - do it on children *)
          )                  : BOOLEAN;           (* out - error *)
  (* Performs "doProc" on all variables dependent on "vari", inclusive. *)
  (* if doProc returns FALSE at any time, immediately returns FALSE. *)
  VAR
    fromStart : BOOLEAN;
    testVar   : Variable;
BEGIN
  fromStart := TRUE;
  (* Test each defined variable, one for each iteration of WHILE: *)
  WHILE FindNextVariable( fromStart, testVar) DO
    IF Var1DependsOnVar2( testVar, vari) THEN
      (*     PassError.MessageBox2( testVar^.name, vari^.name);*)
      IF NOT doProc( testVar) THEN
        RETURN FALSE;
      END;
    END;
  END;
  RETURN TRUE;
END ForVariablesDependentOn;

(**** not using ComputeAllArrays March 18, 1996 : see proc EraseVariable below
PROCEDURE ComputeAllArrays( vari : Variable) : BOOLEAN;
  (* Internal procedure used in EraseVariable. *)
  (* be sure that vari data exists for all files, if possible. *)
  (* returns TRUE *)
  VAR
    fromStart : BOOLEAN;
    fdef      : SmooFileDefs.FileDef;
    data      : SmooArrays.DataArray;
    dumBool   : BOOLEAN;
BEGIN
  fromStart := TRUE;
  WHILE SmooFileDefs.FindNextFileDef( fromStart, fdef) DO
    dumBool := SmooArrays.GetOrCreateArray( fdef, vari, SmooArrays.AnyData, 
                                            data);
  END;
  RETURN TRUE;
END ComputeAllArrays;
**)

PROCEDURE DisposeAssocData( vari : Variable);
  (* internal. Cannot involve any calls changing SmooIdent's location! *)
  VAR
    dumbool : BOOLEAN;
BEGIN
  WITH vari^ DO
    IF VI.kind=ErasedVar THEN
      RETURN;
    END;
    IF VI.kind = FormulaVar THEN
      SmooFormulas.DisposeFormula( VI.vformula);
    END;
    DEC( numOfVariables[VI.kind]);
    VI.kind := ErasedVar;
    INC( numOfVariables[ErasedVar]);
      (*
      **** This should be checked whenever a variable is being processed.
      ***  The reason why this situation arises is that at times
      ***  (in particular in a GraphTrace), there is a reference to a
      ***  Variable rather than a variable's name. This reference will,
      ***  intentionally (is this foolish?) survive the erasure of the
      ***  variable, so there must be a way of stopping the reference
      ***  if the variable has not been re-instated by the time the
      ***  variable has been used.  - jdm March 15, 1994 
      *)
  END;
  dumbool := SmooArrays.EraseArraysForVariable( vari);
  IF vari^.VI.NInstances # 0 THEN HALT END;
END DisposeAssocData;



PROCEDURE EraseVariable( VAR name : ARRAY OF CHAR);          (* in *)  
  (* dispose of the variable.
    Does not alter the dependent variables, 
    **** (Not true as of March 18, 1996) : except that any dependent 
    ***  variables which have not yet been computed, will be. 
    ***  Reason for changing this: getting spurious error msgs after attempts
    ***  to compute dependent variables for files in which this variable
    ***  is not even defined.
    Erases all direct dependent arrays. 
    Does not remove the variable header; it is marked as erased; then 
    later, if it is redefined, ChangeVariableInfo will erase all 
    dependent arrays, which would otherwise be defined falsely. 
    NOTE: changes SmooIdent's current record pointer, so can't be looped. 
  *)
  VAR
    vari : Variable;
BEGIN
  IF FindVariable( name, vari)  AND (vari^.VI.kind # ErasedVar) THEN
    (* It's ok to erase the ident before disposing associated data,
      because SmoothIdentErase does not actually erase anything. 
      However this is poorly specified. 
    *)
    SmooIdent.SmoothIdentErase;
    (**
      dumbool := ForVariablesDependentOn( vari, ComputeAllArrays);
    **)
    DisposeAssocData( vari);
  END;
END EraseVariable;


PROCEDURE EraseVariableID( vari : Variable);
  (* dispose of the variable. *)
BEGIN
  (* This is inefficient, but we don't any way to access the ident list
    without the name:
  *)
  EraseVariable( vari^.VI.name);
END EraseVariableID;


PROCEDURE ForgetAllVars;
  (* Fully dispose of all variables and their data. *)
BEGIN
  SmooIdent.SmoothIdentForgetType( 
      SmooIdent.VarIDCode, VarIDSize, 
      SmooIdent.AddrProc(DisposeAssocData));       (**** COERCE procvar *)
END ForgetAllVars;


PROCEDURE VariablesEqual( vari1, vari2 : Variable) : BOOLEAN;
  (* Returns whether vari1 equals vari2 *)
BEGIN 
  RETURN vari1 = vari2;
END VariablesEqual;


PROCEDURE NVariables( whichKind : SetOfKind) : CARDINAL;
  (* report on the number of variables defined of the specified kind(s). *)
  VAR
    count : CARDINAL;
    kind  : KindOfVariable;
BEGIN
  count := 0;
  FOR kind := MIN(KindOfVariable) TO MAX(KindOfVariable) DO
    IF kind IN whichKind THEN
      INC( count, numOfVariables[kind]);
    END;
  END;
  RETURN count;
END NVariables;


PROCEDURE InitCounts;
  VAR
    kind  : KindOfVariable;
BEGIN
  FOR kind := MIN(KindOfVariable) TO MAX(KindOfVariable) DO
    numOfVariables[kind] := 0;
  END;
END InitCounts;


BEGIN (* module *)
  NoVariable := NIL;
  InitCounts;
END  SmooVariables.
(* CRC = 24902; 96 05 08 17 55 42 *)
