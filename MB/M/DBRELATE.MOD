(*Start of JPI directives
(*$D DATA*)
(*$M ModBase*)
  End of JPI directives*)
IMPLEMENTATION MODULE DBRelate;
FROM ModBase3 IMPORT
   DBFile,ReadDBRec;
FROM DBIndxes IMPORT
   DBIndex,FindPositionCh,FindPositionN,CurrentRec,NumKeyType;

FROM PosUtils IMPORT Equal;
PROCEDURE ReadRelate(key:ARRAY OF CHAR;VAR ndx:DBIndex;
   VAR dbf:DBFile):BOOLEAN;
VAR
  ok:BOOLEAN;
BEGIN
  IF NumKeyType(ndx)
   THEN
    FindPositionN(ndx,key,ok);
  ELSE
    FindPositionCh(ndx,key,ok);
  END;
  IF NOT ok
  THEN
    RETURN FALSE;
  END;
  ReadDBRec(dbf,CurrentRec(ndx));
  (* assume if ReadDBREC fails program will terminate *)
  RETURN TRUE;
END ReadRelate;

PROCEDURE PosOfField(VAR alias: DBFile; fieldname: ARRAY OF CHAR): CARDINAL;
  VAR  i: CARDINAL;
  BEGIN
    i := 1;
    (* field names are null terminated *)
    WHILE (i <= alias.numberoffields) AND (NOT Equal(fieldname,

        alias.fieldlist^[i].name)) DO
      INC(i);
    END;
    IF i > alias.numberoffields THEN
     i := 0;
    END;
    RETURN i;
  END PosOfField;


END DBRelate.

