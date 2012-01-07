IMPLEMENTATION MODULE SmooFor0;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  February 5, 1995 6:05 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:	
  Overlay support for SmooFormulas.

Revision History:
  February 5, 1995 - New TransientFormula to calculate formulas on the fly.
  February 4, 1995 - new
*)
BEGIN  (* module SmooFor0 *)
  NewFormula                := NewFormulaProcType(NIL);
  DisposeFormula            := DisposeFormulaProcType(NIL);
  FormulaDependsOnVariable  := FormulaDependsOnVariableProcType(NIL);
  FormulaDependsOnTransform := FormulaDependsOnTransformProcType(NIL);
  FormulaDependsOnFile      := FormulaDependsOnFileProcType(NIL);
  CalcFormula               := CalcFormulaProcType(NIL);
  TransientFormula          := TransientFormulaProcType(NIL);
END  SmooFor0. (* implementation module *)
(* CRC = 36931; 95 02 05 06 05 56 *)

