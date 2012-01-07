IMPLEMENTATION MODULE SmooFormulas;
(*
Copyright (c) Delta Software, 1987-1996. All rights reserved.
System:     Smooth
Last Edit:  April 16, 1996 8:20 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:	
  Interface for overlay of smooth formulas (implemented in SmooFor2.MOD).

Revision History:
  February 4, 1995 - new (old SmooForm.MOD is now SmooFor2.MOD).
  February 5, 1995 - New TransientFormula to calculate formulas on the fly.
    Make NewFormula string a VAR param. Add newCopy param to CalcFormula
  February 7-10, 1996 - add vari param to TransientFormula,
    so that a variable can be assigned a computed value on the fly.
    Remove redundant newCopy param from CalcFormula.
  April 16, 1996 - make form param to CalcFormula be VAR (so can be
    zapped if desired).
*)
IMPORT SmooArrays, SmooFileDefs, SmooVariables, SmooTransforms, SmooFor0;

PROCEDURE NewFormula
          (     destination  : SmooVariables.Variable;     (* in *)
            VAR formString   : ARRAY OF CHAR;              (* in *)
            VAR form         : SmooVariables.Formula       (* out *)
          )                  : BOOLEAN;       (* out - success/failure *)
BEGIN
  RETURN SmooFor0.NewFormula( destination, formString, form);
END NewFormula;

  
PROCEDURE DisposeFormula( VAR form : SmooVariables.Formula);
BEGIN
  SmooFor0.DisposeFormula( form);
END DisposeFormula;


PROCEDURE FormulaDependsOnVariable
          ( form  : SmooVariables.Formula;                 (* in *)
            vari  : SmooVariables.Variable                 (* in *)
          )       : BOOLEAN;            (* out - depends? *)
BEGIN
  RETURN SmooFor0.FormulaDependsOnVariable( form, vari);
END FormulaDependsOnVariable;


PROCEDURE FormulaDependsOnTransform
          ( form  : SmooVariables.Formula;                 (* in *)
            trans : SmooTransforms.Transform               (* in *)
          )       : BOOLEAN;            (* out - depends? *)
BEGIN
  RETURN SmooFor0.FormulaDependsOnTransform( form, trans);
END FormulaDependsOnTransform;


PROCEDURE FormulaDependsOnFile
          ( form  : SmooVariables.Formula;                 (* in *)
            file  : SmooFileDefs.FileDef                   (* in *)
          )       : BOOLEAN;            (* out - depends? *)
BEGIN
  RETURN SmooFor0.FormulaDependsOnFile( form, file);
END FormulaDependsOnFile;


PROCEDURE CalcFormula
          (     fdef         : SmooFileDefs.FileDef;       (* in *)
            VAR form         : SmooVariables.Formula;      (* in *)
                vari         : SmooVariables.Variable;     (* in^in/out *)
            VAR dataOut      : SmooArrays.DataArray        (* out *)
          )                  : BOOLEAN;     (* out - success/failure *)
BEGIN
  RETURN SmooFor0.CalcFormula( fdef, form, vari, dataOut);
END CalcFormula;


PROCEDURE TransientFormula
          (     fdef         : SmooFileDefs.FileDef;       (* in *)
                vari         : SmooVariables.Variable;     (* in *)
            VAR string       : ARRAY OF CHAR;              (* in *)
            VAR dataOut      : SmooArrays.DataArray        (* out *)
          )                  : BOOLEAN;     (* out - success/failure *)
BEGIN
  RETURN SmooFor0.TransientFormula( fdef, vari, string, dataOut);
END TransientFormula;


END  SmooFormulas. (* implementation module *)
(* CRC = 07912; 96 04 16 08 20 14 *)
