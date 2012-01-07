IMPLEMENTATION MODULE SmooTransforms;
(*
Copyright (c) Delta Software, 1987-1996. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  April 30, 1996 8:24 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:	
  Maintain named data transformation specifications, as part of
  the Smooth identifier list. EraseTransform is the only tricky part.

Revision History:
   May 15-18, 1987 - first draft
   May 26, 1987 - modify GetTransformInfo for NIL transf.
     in NewTransform, validate info before creating transform.
   May 29-30, 1987 - import EraseArraysForVariables from SmooArrays, cleanup.
    in EraseTransform, include SmoothIdentErase;
  May 31, 1987 - ErrorBox2 in NewTransform;
    GetTransformInfo when null should give name "none".
  June 1, 1987 - use RemoveTransformFromGraphs in EraseTransforms.
  August 21, 1987 - insert dummy before PowerLabels to avoid bug in
    compiler 2.99e.
  September 24, 1987 - cleaning up per m2make. Note that NewTransform's
    return value appears to be of no use ****. Removed 8/21 dummy var.
  December 21, 1988 - for JPI, entier --> VAL(INTEGER
  February 16, 1990 - mbc. back to Logitech, VAL(INTEGER --> entier.  NOTE: I 
    believe these are NOT equivalent for negative numbers: INTEGER(-3.9)=-3,
    entier(-3.9) = -4. (**** What problems could this cause? *)
  November 4, 1990 - remove unnecessary calls to AssignStr.
  April 7, 1993 - replace SmooErrors with PassError and HALT;
  December 1, 1994 - eliminate power and scale transforms. Qualify imports.
  January 21, 1995 SmooVariables.NumberTransform no longer exists.
    Instead, in EraseTransform, variables may now be dependent on a transform
    via a formula. Also in EraseTransform, set reduceWidth to zero so
    an erased transform can't be used again.
  December 15, 1995 - use new FormulaKinds instead of just NumberFormula.
  February 11, 1996 - Adapt to new KindOfVariable FormulaVar (instead of 2 kinds).
  April 14, 1996 - adapt to change in NewSmoothIdent params.
  April 20, 1996 - add ForgetAllTransforms.
  April 30, 1996 - varinfo.formula is now named .vformula.
    
*)
IMPORT SYSTEM;
IMPORT PassError;
IMPORT SmooArrays, SmooCalTransform,  SmooGraphs, SmooIdent, SmooVariables,
  SmooFormulas;

TYPE
  Transform = POINTER TO TransformRecord;
  TransformRecord = TransformInfo;

CONST
  TransIDSize = SYSTEM.SIZE( TransformRecord);



PROCEDURE NewTransform( info : TransformInfo;               (* in *)
                        VAR trans : Transform)              (* out *)
                      : BOOLEAN;                (* out - success/failure *)
  (* Create a new transformation to specifications in info; return it. *)
  (* Validates info before creating transform. *)
  (* **** NOTE **** why is trans output needed at all??? **** *)
BEGIN
  IF NOT SmooCalTransform.ValidateTransform( info) THEN
    RETURN FALSE;
  END;
  IF NOT SmooIdent.NewSmoothIdent( info.name, SmooIdent.TransIDCode, 
                                   "transform", info, EraseTransform)
  THEN
    RETURN FALSE;
  END;
  RETURN SmooIdent.SmoothFind( info.name, SmooIdent.TransIDCode, 
                               TransIDSize, trans);
END NewTransform;


PROCEDURE FindTransform( name : ARRAY OF CHAR;             (* in *)
                         VAR trans : Transform)            (* out *)
                       : BOOLEAN;              (* out - success/failure *)
  (* Locate and return the transformation of given name. *)
BEGIN (* procedure FindTransform *)
  RETURN SmooIdent.SmoothFind( name, SmooIdent.TransIDCode, 
                               TransIDSize, trans);
END FindTransform; (* procedure  *)


PROCEDURE FindNextTransform( VAR FromStart : BOOLEAN;     (* in/out *)
                             VAR trans : Transform)          (* out *)
                            : BOOLEAN;         (* out - success/failure *)
  (* If FromStart, starts search for next transformation at start *)
  (* of list; else resumes search after last one found. Always sets *)
  (* FromStart to FALSE. Returns TRUE, and sets trans, if found. *)
BEGIN (* procedure FindNextTransform *)
  RETURN
    SmooIdent.SmoothFindNext( FromStart, SmooIdent.TransIDCode, 
                              TransIDSize, trans);
END FindNextTransform; (* procedure  *)


PROCEDURE GetTransformInfo( trans : Transform;              (* in *)
                            VAR info : TransformInfo);      (* out *)
  (* return the specifications of this transformation. *)
  (* Returns null transform if trans = NoTransform. *)
BEGIN (* procedure GetTransformInfo *)
  IF trans = NIL THEN
    WITH info DO
      name        := "none";
      reduceWidth := 1;
      reduceFocus := 1;
      smooth      := "";
    END ; (* with info *)
  ELSE
    info := trans^;
  END ; (* if trans *)
END GetTransformInfo; (* procedure  *)


PROCEDURE TransformsEqual( trans1, trans2 : Transform) : BOOLEAN;
BEGIN (* procedure TransformsEqual *)
  RETURN trans1 = trans2;
END TransformsEqual; (* procedure  *)


PROCEDURE DisposeAssocData( tranID : Transform);
  (* local proc *)
  VAR
    fromStart : BOOLEAN;
    vari      : SmooVariables.Variable;
    varInfo   : SmooVariables.VariableInfo;
BEGIN
  tranID^.reduceWidth := 0;  (* signals that transform is not defined. *)

  (* There are 2 forms of dependency on a transform.

      First, find all graphs which use this transform internally,
      and erase the result and residuals arrays. Note that if the
      transform is redefined, then the next display will recompute
      these erased arrays.
  *)
  SmooGraphs. RemoveTransformFromGraphs( tranID);

  (* Next, find all variables which are defined in terms of this
      transform, and all their dependent variables. Erase all arrays for
      all such variables.
  *)
  fromStart := TRUE;
  WHILE SmooVariables.FindNextVariable( fromStart, vari) DO
    SmooVariables.GetVariableInfo( vari, varInfo);
    IF (varInfo.kind = SmooVariables.FormulaVar) AND
      SmooFormulas.FormulaDependsOnTransform( varInfo.vformula, tranID) AND
      NOT SmooVariables.ForVariablesDependentOn(  vari, 
                                       SmooArrays.EraseArraysForVariable)
    THEN
      HALT; (* impossible: EraseArraysForVariable always returns true. *)
    END;
  END; (* while *)
END DisposeAssocData;


PROCEDURE EraseTransform( name : ARRAY OF CHAR);           (* in *)  
  (* Dispose of the transformation and set reduceWidth to zero. *)
  (* Need to erase all dependent arrays: dependent variables will *)
  (* remain defined, but will lose all their data. That way if the *)
  (* transform is redefined, the dependent variables will be too. *)
  VAR
    tranID : Transform;
BEGIN (* procedure EraseTransform *)
  IF FindTransform( name, tranID) THEN
    SmooIdent.SmoothIdentErase;
    DisposeAssocData( tranID);
  END;
END EraseTransform; (* procedure  *)


PROCEDURE ForgetAllTransforms;
  (* Fully dispose of all transforms and their data. *)
BEGIN;
  SmooIdent.SmoothIdentForgetType( 
      SmooIdent.TransIDCode, TransIDSize, 
      SmooIdent.AddrProc(DisposeAssocData));       (**** COERCE procvar *)
END ForgetAllTransforms;

  
BEGIN (* module *)
  NoTransform := NIL;
END  SmooTransforms. (* implementation module *)
(* CRC = 21731; 96 04 30 08 24 04 *)
