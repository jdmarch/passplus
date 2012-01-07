(*Start of JPI directives :
(*$D DATA*)
(*$M ScrnSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE LogicInput;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)


IMPORT ListUtils;
IMPORT ScrnTypes;
IMPORT ScrnUtl1;
IMPORT StrLogic;

  PROCEDURE WhatTheySaid(VAR TheFrame : ScrnTypes.DisplayFrame; FieldName :
    ARRAY OF CHAR) : CARDINAL;
    VAR
      ExprString: ARRAY [0..511] OF CHAR;
      TmpStr: ARRAY [0..79] OF CHAR;
      FieldNumber : CARDINAL;
    BEGIN
      IF FieldName[0] # 0C THEN
        FieldNumber := ScrnUtl1.FieldNum( TheFrame, FieldName );
      ELSE
        FieldNumber := TheFrame^.CurrentField;
      END;
      ScrnUtl1.GetFieldText( TheFrame, FieldNumber, TmpStr );
      ListUtils.ListToString( TheFrame^.DataList, ExprString );
      RETURN (StrLogic.ExpressionTest( TmpStr, ExprString));
    END WhatTheySaid;

END LogicInput.
