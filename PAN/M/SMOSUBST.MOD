IMPLEMENTATION MODULE SmoSubst;
(*
Copyright (c) Delta Software, 1987-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 23, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Smooth Parameter substitution.

Revision History:
  December 15, 1994 - new; extracted from SmoMain.
  April 9, 1995 - hacking a quick fix to an unknown bug which makes
    ParsedParam not work after the first call.
  February 24, 1996 - ignore all command line params after first switch;
    this permits Smooth2.MOD to check general switches.
  March 29, 1996 - permit quoted command line parameters, which can, in
    particular, contain spaces. Allow long parameters (LineType; limit was
    60 chars).
  April 8, 1996 - export GetParameter; consolidate refs to NParmsBefore1.
  April 14-15, 1996 - extract GetParam from obsolete SmooComParm, and rename
    to GetVarParam. Add error return to SubstParameters.
    Make param substitution be non-recursive.
    Permit param refs of the form %name.
    Support SmooArrays long strings.
  April 22, 1996 - remove procs IsAutoExecute, GetCommandFilename.
  April 27-28, 1996 - support explicit (but still not implicit) nesting
    of parameter substitution: %(abc%(%def))
  May 3-7, 1996 - support %var.file, and permit %var to be a numeric scalar
    (convert it to 10.5, with trimming).
    Use new SmooCommand.MaxCommandLine, and check line length after parameter
    substitution.
    Don't give err msg if param not found (b/c even a line that is being
    skipped is parsed first); instead, leave the original % expression,
    in the line,  return false, and let the caller deal with the error.
  May 19, 1996 - we shouldn't be stopping at switch character "/" except
    for actual dos command line.
  May 26, 2000 - extracted new StrEdit2.ExtractNextToken from GetParameter.
  July 23, 2008 - top level commands only come from command line now (not
    from SmooPass). Possible because we no longer support an overlaid version,
    so in auto mode, PassOver will put SMC name on command line.
*)
IMPORT SYSTEM;
IMPORT M2Strings, PosUtils, EnvironUtils, VStorage;
IMPORT PassError, Numbers2;
IMPORT SmooIdent, SmooVariables, SmooArrays, SmooFileDefs,
  SmooQualify, SmooCommand;

IMPORT StrEdit, StrEdit2;

CONST
  PercentChar = "%";
  NParmsBefore1 = 1;
  LeftParen = "(";
  RightParen = ")";
  MaxParam = 200;

TYPE
  LineType = ARRAY [0..SmooCommand.MaxCommandLine] OF CHAR;
  StackedParamLine =
    RECORD
      prevHandle : VStorage.MemHandle;
      thisLine   : LineType;
    END;
CONST
  StackElemSize = SYSTEM.SIZE(StackedParamLine);

VAR
  handleNow : VStorage.MemHandle;
  stackDepth : CARDINAL;


PROCEDURE PushParamLine( VAR str : ARRAY OF CHAR) : BOOLEAN;
  (* Pushes string onto a local stack of parameter lines; until next
    Push or Pop, this string will be the source of all numbered params.
    Returns false if insufficient memory available.
  *)
  VAR
    newParams : StackedParamLine;
BEGIN
  newParams.prevHandle := handleNow;
  M2Strings.Assign( str, newParams.thisLine);
  IF NOT VStorage.AllocMem( handleNow, StackElemSize ) THEN
    PassError.MemoryShortage( "INCLUDE parameters", FALSE);
    RETURN FALSE;
  END;
  VStorage.WriteMem( handleNow, 0,
                     SYSTEM.ADR(newParams), StackElemSize);
  INC(stackDepth);
  RETURN TRUE;
END PushParamLine;


PROCEDURE ReadParms( VAR parms : StackedParamLine);
BEGIN
  VStorage.ReadMem( handleNow, 0, SYSTEM.ADR(parms), StackElemSize);
END ReadParms;


PROCEDURE PopParamLine;
  (* Undoes the effect of a previous successful PushParamLine. *)
  VAR
    prevParms : StackedParamLine;
BEGIN
  IF stackDepth=0 THEN HALT END;
  ReadParms( prevParms);
  VStorage.DeallocMem( handleNow, StackElemSize);
  handleNow := prevParms.prevHandle;
  DEC(stackDepth);
END PopParamLine;


PROCEDURE Init( fromCommandLine : BOOLEAN);
  (* July 25, 2008 - always from command line now, so param is ignored. *)
  VAR
    commandLine : LineType;
BEGIN
  handleNow := VStorage.MemHandle(NIL);  (**** COERCION *)
  stackDepth := 0;
  EnvironUtils.GetProgParams( commandLine);
  IF NOT PushParamLine( commandLine) THEN HALT END;
END Init;


PROCEDURE Dispose;
  (* Call at end. *)
BEGIN
  WHILE stackDepth # 0 DO
    PopParamLine;
  END;
END Dispose;


PROCEDURE GetParameter( n : CARDINAL; VAR string : ARRAY OF CHAR) : BOOLEAN;
  (*
  Gets the nth parameterfrom the command line.
  **** Cmdline parameter quote handling only recognizes an open quote (single
  ***  or double) at the start of a token; then the token is considered to
  *** extend to the next matching quote or EOL (no crunching inside quotes).
  *)
  VAR
    n1 : CARDINAL;
    tempLine : StackedParamLine;
    ii : CARDINAL;
BEGIN
  n1 := n + NParmsBefore1;
  IF stackDepth # 0 THEN
    (* read params from dos cmd line, or from an INCLUDE command.  *)
    ReadParms( tempLine);
    FOR ii := 1 TO n1 DO
      IF NOT StrEdit2.ExtractNextToken( tempLine.thisLine, string, stackDepth=1)
        (* final param is whether to explicitly check for switch (e.g. /XXX)
          and return false if found. i.e. we only do this for the command line itself. *)
      THEN
        RETURN FALSE;
      END;
    END; (* for *)
    RETURN TRUE;
  ELSE
    (* Fewer params than requested. *)
    RETURN FALSE;
  END;
END GetParameter;


PROCEDURE GetVarParam
          (    paramName     : ARRAY OF CHAR;    (* name of parameter *)
           VAR paramValue    : ARRAY OF CHAR     (* value retrieved *)
          )                  : BOOLEAN;
  (* Looks up the paramName and obtains existing value. *)
  (* Returns TRUE if the operation was successful. *)
  (* If parameter was not defined (or blank), return NULL for paramValue *)
  CONST
    RealWidth = 10;          (* arbitrary *)
    RealDeci  = 5;           (* arbitrary *)
  VAR
    vari : SmooVariables.Variable;
    data : SmooArrays.DataArray;
    dataInfo : SmooArrays.ArrayInfo;
BEGIN
  IF SmooQualify.GetQualifiedData( paramName, FALSE, SmooFileDefs.NoFileDef,
                                   data, dataInfo)
  THEN
    CASE dataInfo.dataKind OF
      SmooArrays.CharScalar,
      SmooArrays.LongCharScalar:
        SmooArrays.GetLongString( data, paramValue);
        RETURN TRUE;
    | SmooArrays.NumericScalar:
        Numbers2.RealToStr( dataInfo.scalarValue, RealDeci, RealWidth, TRUE,
                            paramValue);
        StrEdit.CrunchBlanks( paramValue);
        StrEdit.CutTrailingChars( "0", paramValue);
        StrEdit.CutTrailingChars( ".", paramValue);
        RETURN TRUE;
    ELSE;
    END; (* case dataInfo.dataKind *)
  END;
  paramValue[0] := 0C;
  RETURN FALSE;
END GetVarParam;


PROCEDURE SubstParameters( VAR string : ARRAY OF CHAR) : BOOLEAN;
  (* Substitute command line parameters into the string.
    substitute parameters %0...%99 and parameters %name in string.
    Order of replacement is left-to-right, NOT recursive.

    If % is followed by a numeric character, %n is assumed.
    1 or 2 digit param number is ok. Will always assume 2-digit if
    2nd following char is a digit too, so if you want to follow a
    param number by a digit, be sure to express it in 2 digits, e.g.
    var = field TIM%013 .. the %01 is the param, the 3 is a literal.

    Note: %0 is the SMC filename on the command line, etc.

    %% is translated to %.

    %punctuation is left intact.

    %name or %name% is replaced by the value of the named string variable.
    can be ended by any non-namespace character, which will be left
    intact unless it is %.
  *)
  VAR
    p0, p1    : CARDINAL;   (* index of first %, and subsequent chars. *)
    ch        : CHAR;
    len, len2 : CARDINAL;  (* string length *)
    pnum      : CARDINAL;  (* parameter number 1-9 *)
    ptext     : ARRAY [0..MaxParam] OF CHAR;
    paramName : SmooIdent.IdentType;             (* name of parameter *)
    tooLong   : BOOLEAN;

  PROCEDURE Delete( n : CARDINAL);
  BEGIN
    M2Strings.Delete( string, p0, n);
    DEC(len, n);
  END Delete;

  PROCEDURE Insert;
    VAR
      leninc : CARDINAL;
  BEGIN
    leninc := M2Strings.Length(ptext);
    INC(len, leninc);
    IF len > HIGH(string) THEN         (* allow room for 0C *)
      tooLong := TRUE;
    ELSE
      M2Strings.Insert( ptext, string, p0);
    END;
    INC(p0, leninc);  (* because non-recursive. *)
  END Insert;

  PROCEDURE ConvDigit() : BOOLEAN;
  BEGIN
    IF (ch >= "0") AND (ch <= "9") THEN
      (*$R-*)
      pnum := pnum * 10 + ORD(ch)-ORD("0");
      (*$R=*)
      RETURN TRUE;
    END;
    RETURN FALSE;
  END ConvDigit;

BEGIN
  p0  := 0;
  len := M2Strings.Length( string);
  tooLong := FALSE;
  LOOP
    p0 := PosUtils.Positn( PercentChar, string, p0);
    p1 := p0 + 1;
    IF p1 >= len THEN
      EXIT;   (* either a % at end of string, or none at all *)
    END;
    ch := string[p1];       (* char after the % *)
    pnum := 0;
    IF ch = LeftParen THEN
      (* find matching right parenthesis: *)
      INC(p1); (* start of text between parens. *)
      len2 := 0;  (* will be the length of text between matching parens *)
      LOOP
        CASE string[p1 + len2] OF
          LeftParen : INC(pnum);
        | RightParen :
            IF pnum = 0 THEN
              EXIT;
            END;
            DEC(pnum);
        ELSE;
        END; (* case *)
        INC(len2);
      END; (* loop  *)
      IF len2 > MaxParam THEN
        tooLong := TRUE;
        EXIT;
      END;
      M2Strings.Copy( string, p1, len2, ptext);
      IF NOT SubstParameters( ptext) THEN
        RETURN FALSE;
      END;
      (* we do this instead of looping to isolate the parenthesized
        expression from whatever follows.
      *)
      M2Strings.Insert( PercentChar, ptext, 0);
      IF NOT SubstParameters( ptext) THEN
        RETURN FALSE;
      END;
      Delete( len2 + 3);     (* from the percent through the right paren. *)
      Insert;
    ELSIF ConvDigit() THEN
      Delete( 2);            (* zap % and one digit *)
      ch := string[p0];      (* next char has slipped back to this pos *)
      IF ConvDigit() THEN
        Delete( 1);
      END;
      IF GetParameter( pnum, ptext) THEN
        Insert;
      END;
    ELSE
      (* Not %digit. Either a variable substitution or %punctuation *)
      WHILE SmooIdent.ValidNameChar(ch) OR (ch = SmooQualify.FileDelim) DO
        INC(p1);
        IF p1 = len THEN
          ch := 0C;
        ELSE
          ch := string[p1];
        END;
      END;
      DEC(p1);        (* last char of valid parameter name if any *)
      IF p1 = p0 THEN
        INC(p0);             (* just punctuation; skip over the % *)
      ELSE
        (* There is a name here. Extract it and look it up. *)
        len2 := p1-p0;     (* length of param name *)
        M2Strings.Copy( string, p0+1, len2, paramName );
        IF GetVarParam( paramName, ptext) THEN
          Delete( len2 + 1 );    (* Get rid of %xxxx *)
          Insert;
        ELSE
          RETURN FALSE;
        END;
      END; (* if *)
      IF ch = PercentChar THEN
        Delete( 1 ); (* get rid of the final % (also in case of %%). *)
      END;
    END ; (* if c *)
    IF tooLong THEN
      EXIT;
    END;
  END ; (* loop  *)
  IF tooLong THEN
    PassError.MessageBox1( "Parameter substitution is too long");
    RETURN FALSE;
  END;
  RETURN TRUE;
END SubstParameters;


END SmoSubst.
(* CRC = 41917;108 07 25 20 19 00 *)
