(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE M2Strings;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1986 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  December 1, 1992 - jdm - make CompareStr params be VAR, for efficiency
    and to avoid memory protection errors.
 *)


FROM LowLevel IMPORT Address8086, Move, ScanEQ, ShiftArrayLeft,
     ShiftArrayRight;
FROM SYSTEM IMPORT ADR;
IMPORT PosUtils;

  PROCEDURE Assign(VAR source : ARRAY OF CHAR; VAR dest : ARRAY OF CHAR);
    VAR
      size1, size2 : CARDINAL;
    BEGIN
      size1 := HIGH(source)+1;
      size2 := HIGH(dest)+1;
      IF size1>=size2 THEN
        Move(ADR(source), ADR(dest), size2);
      ELSE
        Move(ADR(source), ADR(dest), size1);
        dest[size1] := 0C;
      END;
    END Assign;


  PROCEDURE Insert(substr : ARRAY OF CHAR; VAR str : ARRAY OF CHAR;
      inx : CARDINAL);
    VAR
      room, lngth1, size2 : CARDINAL;
    BEGIN
      lngth1 := Length(substr);
      IF (lngth1=0) OR (inx>HIGH(str)) THEN
        RETURN;
      END;
      size2 := HIGH(str)+1;
      room := size2-inx;
      ShiftArrayRight(ADR(str[inx]), room, lngth1);
      IF lngth1>room THEN
        Move(ADR(substr), ADR(str[inx]), room);
      ELSE
        Move(ADR(substr), ADR(str[inx]), lngth1);
      END;
    END Insert;


  PROCEDURE Delete(VAR str : ARRAY OF CHAR; inx : CARDINAL; len :
      CARDINAL);
    VAR
      room, lngth : CARDINAL;
    BEGIN
      lngth := Length(str);
      IF (len=0) OR (inx>=lngth) THEN
        RETURN;
      END;
      room := lngth-inx;
      IF len>room THEN
        len := room;
      END;
      IF room>1 THEN
        ShiftArrayLeft(ADR(str[inx]), room, len);
      END;
      str[lngth-len] := 0C;
    END Delete;


  PROCEDURE Pos(substr, str : ARRAY OF CHAR) : CARDINAL;
    BEGIN
      RETURN PosUtils.Pos(substr,str);
    END Pos;


  PROCEDURE Copy(str : ARRAY OF CHAR; inx : CARDINAL; len : CARDINAL;
    VAR result : ARRAY OF CHAR);
    VAR
      lngth1, size2, room : CARDINAL;
    BEGIN
      lngth1 := Length(str);
      size2 := HIGH(result)+1;
      result[0] := 0C;
        (*This sets result to null in case we return from the
          procedure in the next statement.*)
      IF (len=0) OR (inx>=lngth1) THEN
        RETURN;
      END;
      room := lngth1-inx;
      IF len>room THEN
        len := room;
      END;
      IF len>=size2 THEN
        Move(ADR(str[inx]), ADR(result), size2);
      ELSE
        Move(ADR(str[inx]), ADR(result), len);
        result[len] := 0C;
      END;
    END Copy;


  PROCEDURE Concat(s1, s2 : ARRAY OF CHAR; VAR result : ARRAY OF CHAR);
    BEGIN
      Assign(s2, result);
      Insert(s1, result, 0);
    END Concat;


  PROCEDURE Length(VAR str : ARRAY OF CHAR) : CARDINAL;
    VAR
      StrSize, skipped : INTEGER;
    BEGIN
      StrSize := INTEGER(HIGH(str)+1);
      skipped := ScanEQ(StrSize,0C,ADR(str));
      RETURN CARDINAL(skipped);
    END Length;


  PROCEDURE CompareStr(VAR s1, s2 : ARRAY OF CHAR) : INTEGER;
    VAR
      TmpAdr1, TmpAdr2 : Address8086;
      len1, len2, CompLen, cnt : CARDINAL;
    BEGIN
      TmpAdr1.a := ADR(s1);
      TmpAdr2.a := ADR(s2);
      len1 := Length(s1);
      len2 := Length(s2);
      CompLen := len1;
      IF CompLen>len2 THEN
        CompLen := len2;
      END;
      cnt := 0;
      WHILE cnt<CompLen DO
        IF TmpAdr1.b^#TmpAdr2.b^ THEN
          IF TmpAdr1.b^>TmpAdr2.b^ THEN
            RETURN 1;
          ELSE
            RETURN -1;
          END;
        ELSE
          INC(cnt);
          INC(TmpAdr1.off);
          INC(TmpAdr2.off);
        END;
      END;
      IF len1=len2 THEN
        RETURN 0;
      ELSIF len1>len2 THEN
        RETURN 1;
      ELSE
        RETURN -1;
      END;
    END CompareStr;


  END M2Strings.
(* CRC = 33872; 92 12 01 14 36 08 *)
