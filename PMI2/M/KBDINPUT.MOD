(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE KbdInput;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
 *)



FROM BigSets IMPORT AppendSet, InitSet, InSet;
FROM LowLevel IMPORT msdos, ofs, regpack, seg;
FROM M2Strings IMPORT Assign, Concat, Delete, Insert, Length;
FROM StrConv IMPORT CardinalToStr;
FROM StrEdit IMPORT Append;
FROM SYSTEM IMPORT ADR;

  PROCEDURE DefaultKeyHit( LegalKeys: KeyNumSet ): CARDINAL;
    VAR
      rgstr : regpack;
      bufch: CHAR;
      TmpResult: CARDINAL;
    BEGIN
      REPEAT
        IF TypeAheadLegal THEN
          rgstr.a.h := CHR(8);
        ELSE
          rgstr.a.h := CHR(0CH);
        END;
        rgstr.a.l := CHR(8);
        msdos( rgstr);
        bufch := rgstr.a.l;
        IF bufch=CHR(0) THEN
          rgstr.a.h := CHR(8);
          msdos( rgstr);
          TmpResult := ORD(rgstr.a.l) + Extended;
        ELSE
          TmpResult := ORD(rgstr.a.l);
        END;
      UNTIL InSet( LegalKeys, TmpResult );
      RETURN TmpResult;
    END DefaultKeyHit;


  PROCEDURE CAPkey( KeyNum: CARDINAL ): CARDINAL;
    (*This routine serves the same function for numeric key
      values that CAP serves for ASCII values.*)
    BEGIN
      IF (KeyNum >= 97) (*ORD('a')*)
         AND (KeyNum <= 122) (*ORD('z')*) THEN
        RETURN KeyNum - 32; (*ORD('a') - ORD('A')*)
      ELSE
        RETURN KeyNum;
      END;
    END CAPkey;


(***
  PROCEDURE ReassignKey(KeyCode : CARDINAL; NewDefn :
      ARRAY OF CHAR);
   (* This is implemented only through ANSI device *)

    PROCEDURE ANSIWriteStr( VAR TheStr : ARRAY OF CHAR );
      VAR
        rgstr : regpack;
      BEGIN
        Insert(' [', TheStr, 0);
        TheStr[0] := 33C;
        WITH rgstr DO
          b.x := 1;
          (*sends all output to the screen*)
          c.x := Length(TheStr);
          ds := seg(ADR(TheStr));
          d.x := ofs(ADR(TheStr));
          a.h := 100C;
          (*Write to a file or device command*)
        END;
        msdos( rgstr);
      END ANSIWriteStr;

    VAR
      dumstr1, dumstr2 : ARRAY [0..63] OF CHAR;
    BEGIN
      IF (KeyCode > Extended) THEN
        CardinalToStr(KeyCode, 0, dumstr2);
        Concat('0;', dumstr2, dumstr1);
        Append(dumstr1, ';');
        Append(dumstr1, NewDefn);
        Append(dumstr1, 'p');
        ANSIWriteStr(dumstr1);
      ELSE
        CardinalToStr(KeyCode, 0, dumstr1);
        Append(dumstr1, ';');
        Append(dumstr1, NewDefn);
        Append(dumstr1, 'p');
        ANSIWriteStr(dumstr1);
      END;
    END ReassignKey;
***)


  BEGIN
    KeyHit := DefaultKeyHit;
    TypeAheadLegal := TRUE;
    InitSet( AnyKeyNum );
    AppendSet( AnyKeyNum, "{0..400}" );
    InitSet( YorN );
    AppendSet( YorN, "{'y', 'Y', 'n', 'N'}" );
  END KbdInput.
(* CRC = 26420; 92 12 03 12 06 42 *)
