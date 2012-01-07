(*Start of JPI directives :
(*$D DATA*)
(*$M ModBase*)
  End of JPI directives*)


IMPLEMENTATION MODULE MiscFunctions;
(*
 *  ModBase
 *  Release 2.0
 *  By Don Fletcher & John McMonagle
 *  (c) Copyright 1986, 1987, 1988 PMI
 *  4536 SE 50th
 *  Portland, Oregon  97206
 *  All Rights Reserved
 *
 *)


  CONST
    Tab = 11C;
    EOL = 36C;

  PROCEDURE Trim(VAR str : ARRAY OF CHAR);
    (* Strips trailing blanks from a string *)
    VAR
      i : CARDINAL;
    BEGIN
      i := 0;
      WHILE (i<HIGH(str)) AND (str[i]#0C) DO
        INC(i);
      END;
      IF (i>0) AND (str[i]=0C) THEN
        DEC(i);
      END;
      WHILE (str[i]=" ") AND (i>0) DO
        DEC(i);
      END;
         (* WHILE *)
      IF str[i]=' ' THEN
        str[i] := 0C;
      ELSIF HIGH(str)>=(i+1) THEN
        str[i+1] := 0C;
      END;
    END Trim;

  PROCEDURE Upper(VAR str : ARRAY OF CHAR);
    VAR
      i : CARDINAL;
    BEGIN
      i := 0;
      WHILE (i<HIGH(str)) AND (str[i]#0C) DO
        str[i] := CAP(str[i]);
        INC(i);
      END;
    END Upper;

  PROCEDURE Alph(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN ((c>='a') AND (c<='z')) OR ((c>='A') AND (c<='Z'));
    END Alph;

  PROCEDURE Digit(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN (c>='0') AND (c<='9');
    END Digit;

  PROCEDURE AlphaNum(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN (Alph(c)) OR (Digit(c));
    END AlphaNum;

  PROCEDURE Punc(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN (NOT AlphaNum(c)) AND (c>=' ');
    END Punc;

  PROCEDURE Printable(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN (c>=' ') AND (c<='~');
    END Printable;

  PROCEDURE IsLower(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN ((c>='a') AND (c<='z'));
    END IsLower;

  PROCEDURE IsUpper(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN ((c>='A') AND (c<='Z'));
    END IsUpper;

  PROCEDURE IsSpace(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN (c=' ') OR (c=EOL) OR (c=12C) OR (c=15C) OR (c=Tab);
    END IsSpace;

  PROCEDURE FieldName(str : ARRAY OF CHAR) : BOOLEAN;
    VAR
      legal : BOOLEAN;
      i : CARDINAL;
    BEGIN
      Trim(str);
      i := 0;
      WHILE (i<HIGH(str)) AND (str[i]#0C) DO
        INC(i);
      END;
      IF (i>0) AND (str[i]=0C) THEN
        DEC(i);
      END;
      legal := (i<10) AND (Alph(str[0]));
      WHILE (i>0) AND legal DO
        legal := FieldNameChar(str[i]);
        DEC(i);
      END;
      RETURN legal;
    END FieldName;

  PROCEDURE FieldNameChar(c : CHAR) : BOOLEAN;
    BEGIN
      RETURN (AlphaNum(c)) OR (c='_');
    END FieldNameChar;

  BEGIN
  END MiscFunctions.
