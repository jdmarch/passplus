(*Start of JPI directives :
(*$D DATA*)
(*$M ModBase*)
  End of JPI directives*)


IMPLEMENTATION MODULE DBList;
(*
 *  ModBase
 *  Release 2.1
 *  By Don Fletcher & John McMonagle
 *  (c) Copyright 1986, 1987, 1988 PMI
 *  4536 SE 50th
 *  Portland, Oregon  97206
 *  All Rights Reserved
 *
 *)

(*Repertoire modules*)
FROM StrConv IMPORT LongIntegerToStr;
FROM StringIO IMPORT outp, WriteStr,
     WriteEol;
FROM M2Strings IMPORT CompareStr;
FROM ModBase3 IMPORT DBFile, ReadDBRec, GetField;
FROM MiscFunctions IMPORT AlphaNum;

CONST ColumnSeparation = 1;
      Null             = 0C;
      MaxField         = 32;
      Blank            = " ";

PROCEDURE Space(spaces: CARDINAL);
BEGIN
  WHILE spaces > 0 DO
    WriteStr( outp, ' ');
    DEC(spaces)
  END;
END Space;


PROCEDURE IsFldNameChar(c: CHAR): BOOLEAN;
 BEGIN
   IF AlphaNum(c) OR (c = '_') THEN
     RETURN TRUE;
   ELSE
     RETURN FALSE;
   END; (* IF *)
 END IsFldNameChar;


PROCEDURE LengthOfName(name: ARRAY OF CHAR): CARDINAL;
  VAR length: CARDINAL;
  BEGIN
    length := 0;
    WHILE (length <= HIGH(name)) AND IsFldNameChar(name[length]) DO
        INC(length)
    END;
    RETURN length;
  END LengthOfName;

PROCEDURE FldNamEqual(name1, name2: ARRAY OF CHAR): BOOLEAN;
   VAR compareOK: BOOLEAN;
       i: CARDINAL;
   BEGIN
     compareOK := TRUE;
     i := 0;
     WHILE (compareOK)
         AND (i <= HIGH(name1))
         AND (i <= HIGH(name2))
         AND (IsFldNameChar(name1[i]))
         AND (IsFldNameChar(name2[i])) DO
           (* Note -- this statement takes advantage of "short
              circuit evaluation to prevent range overflow
              which would occur if IsfldNameChar were
              evaluated with i > HIGH of the string involved *)
       compareOK := (name1[i] = name2[i]);
       INC(i);
     END;
     IF compareOK = TRUE THEN
       IF (i > HIGH(name1)) AND (i <= HIGH(name2)) THEN
         compareOK := (name2[i] = Blank) OR (name2[i] = Null)
           (* i.e.--if one string has terminated the other must have
              either a blank or a null as the next character *)
       ELSIF (i > HIGH(name2)) AND (i <= HIGH(name1)) THEN
         compareOK := (name1[i] = Blank) OR (name1[i] = Null)
       END;
     END;
       (* This loop checks to be sure that a short name is not
          declared to be equal to a longer name with the first
          letters the same as the shorter name -- i.e. name #
          nameofclass *)
     RETURN compareOK
   END FldNamEqual;



PROCEDURE GotNextFieldName (listoffields: ARRAY OF CHAR; VAR
    startpos: CARDINAL; VAR name: ARRAY OF CHAR): BOOLEAN;
    (* Perhaps this should be generalized to get next parameter *)
    VAR i: [0..10];
        paramexists: BOOLEAN;
    BEGIN
      (* blank out name *)
      FOR i := 0 TO 9 DO
        name[i] := " ";
      END;
      (* Initialize i *)
      i := 0;
      paramexists := TRUE;
      IF startpos > HIGH(listoffields) THEN
          paramexists := FALSE
      ELSE
        WHILE (startpos <= HIGH(listoffields))
              AND (listoffields[startpos] # 0C)
              AND (NOT IsFldNameChar(listoffields[startpos])) DO
          INC(startpos);
        END;
        IF (startpos > HIGH(listoffields)) OR
            (listoffields[startpos] = 0C) THEN
          paramexists := FALSE
        ELSE
          (* at this point startpos indexes a legal dBase
             fieldname character *)
          WHILE (startpos <= HIGH(listoffields)) AND
              (IsFldNameChar(listoffields[startpos])) DO
            name[i] := listoffields[startpos];
            INC (i);
            INC (startpos);
            IF i > 9 THEN
              WriteStr( outp,
                  "More than 10 characters in fieldname -- GotNextFieldName");
              HALT;
            ELSIF i < 9 THEN
              name[i] := Null;   (* terminate string *)
            END;
          END; (* WHILE *)
        END; (* IF *)
      END; (* IF *)
      RETURN paramexists
    END GotNextFieldName;

PROCEDURE PosOfField(VAR alias: DBFile; fieldname: ARRAY OF CHAR): CARDINAL;
  VAR  i: CARDINAL;
  BEGIN
    i := 1;
    (* field names are null terminated *)
    WHILE (i <= alias.numberoffields) AND (CompareStr(fieldname,

        alias.fieldlist^[i].name)#0) DO
      INC(i);
    END;
    IF i > alias.numberoffields THEN
     i := 0;
    END;
    RETURN i;
  END PosOfField;


PROCEDURE ListHeader(alias: DBFile; fields: ARRAY OF CHAR);
  VAR i, j, parampointer: CARDINAL;
      fldname: ARRAY [0..9] OF CHAR;
      (*   parampointer tells GotNextFieldName where to start looking
           for the next field *)
  BEGIN
    (* -- Print the heading *)
    WriteStr( outp, "  Record #");
    Space(ColumnSeparation);
    parampointer := 0;
    WHILE GotNextFieldName(fields ,parampointer, fldname) DO
        (* AT END OF ARRAY *)
      i := PosOfField(alias, fldname);
      IF i > 0 THEN
        WriteStr( outp, alias.fieldlist^[i].name);
        IF alias.fieldlist^[i].size >=
            LengthOfName(alias.fieldlist^[i].name) THEN
          Space(alias.fieldlist^[i].size -
              LengthOfName(alias.fieldlist^[i].name));
        END;
        (* IF -- spaces over the appropriate amount for the next
           heading *)
        Space(ColumnSeparation);
      END; (* IF *)
    END; (* FOR *)
    WriteEol( outp, '' );
    (* -- Print a line of dashes *)
    WriteStr( outp, "----------");
    Space(ColumnSeparation);
    parampointer := 0;
    WHILE GotNextFieldName(fields,parampointer, fldname) DO
      (* AT END OF ARRAY *)
      i := PosOfField(alias, fldname);
      j := 0;
      IF i > 0 THEN
        IF LengthOfName(alias.fieldlist^[i].name) <=
            alias.fieldlist^[i].size THEN
          REPEAT
            WriteStr( outp, "-");
            INC(j)
          UNTIL j >= alias.fieldlist^[i].size + ColumnSeparation;
        ELSE
          REPEAT
            WriteStr( outp, "-");
            INC(j)
          UNTIL j >= LengthOfName(alias.fieldlist^[i].name) +
              ColumnSeparation;
        END; (* IF *)
      END; (* IF *)
    END; (* FOR *)
    WriteEol( outp, '' );
  END ListHeader;

PROCEDURE ListRecord(VAR alias: DBFile; fields: ARRAY OF CHAR);
  (* The following procedure doesn't list deleted records *)
  (* At present the current record is printed and the next record
     is read *)
  VAR
    i, parampointer:   CARDINAL;
    fld: ARRAY [1..256] OF CHAR;
    fldname: ARRAY [0..9] OF CHAR;
    tmpstr: ARRAY [0..15] OF CHAR;
    OK: BOOLEAN;
  BEGIN    (* -- Print the fields in fieldset *)
    IF alias.currentrec^[1] # "*" THEN   (* if record not deleted *)
      LongIntegerToStr( alias.currentrecnum, 10, tmpstr );
      WriteStr( outp, tmpstr );
      Space(ColumnSeparation);
      parampointer := 0;
      WHILE GotNextFieldName(fields, parampointer, fldname) DO
          (* AT END OF ARRAY *)
        i := PosOfField(alias, fldname);
        GetField(alias, i, fld, OK);
        IF  OK THEN
          WriteStr( outp, fld);
          IF alias.fieldlist^[i].size <
              LengthOfName(alias.fieldlist^[i].name) THEN
            Space(LengthOfName(alias.fieldlist^[i].name) -
              alias.fieldlist^[i].size)
          END;
          (* IF -- fills in column if the heading is longer than
              the field*)
          Space(ColumnSeparation);
        END; (* IF *)
      END; (* FOR *)
      WriteEol( outp, '' );
    END; (* IF *)
  END ListRecord;

PROCEDURE GetNamedField(alias: DBFile; fldname: ARRAY OF CHAR;
    VAR field: ARRAY OF CHAR): BOOLEAN;
        (* operates on the currently active record *)
  VAR i, j, k: CARDINAL;
  BEGIN
    (* Find offset of field *)
    i := 0;
    REPEAT
      i := i + 1;
    UNTIL FldNamEqual(alias.fieldlist^[i].name, fldname) OR (i > MaxField);
    IF i <= MaxField THEN
      k := 0;
      FOR j := (alias.fieldlist^[i].offset) TO
          (alias.fieldlist^[i].offset + alias.fieldlist^[i].size - 1) DO
        field[k] :=  alias.currentrec^[j+1];
        k := k + 1;
      END; (* FOR *)
      IF k <= HIGH(field) THEN
        field[k] := Null
      END; (* IF -- adds a string terminator *)
      RETURN TRUE;
    ELSE
      RETURN FALSE;
    END; (* IF *)
  END GetNamedField;


(*
PROCEDURE MakeDBName(str, ext: ARRAY OF CHAR; VAR dbname: ARRAY OF CHAR);
(*  user must assure that dbname is large enough *)
  VAR i, j: CARDINAL;
    BEGIN
      (* look for period at end of name *)
      i := 0;
      WHILE (i <= HIGH(str)) AND (str[i] # '.') AND (str[i] # Null) DO
        dbname[i] := str[i];
        INC(i);
      END; (* while *)
      IF str[i] # '.'THEN
        dbname[i] := '.';
        FOR j := 0 TO HIGH(ext) DO
          INC(i);
          dbname[i] := ext[j];
        END; (* for *)
      dbname[i+1] := Null;
      END; (* IF *)
    END MakeDBName;
*)

PROCEDURE List (VAR alias: DBFile; scope: CARDINAL; fields: ARRAY
    OF CHAR);
  VAR recnum: LONGINT;
  BEGIN
    ListHeader(alias,fields);
    recnum := alias.currentrecnum;
    WHILE (scope > 0) AND (recnum <= alias.numofrecords) DO
      ReadDBRec(alias, recnum);
      ListRecord(alias, fields);
      DEC(scope);
      INC(recnum);
    END; (* WHILE *)
  END List;

BEGIN
END DBList.
