(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE ErrorManager;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844

    December 25, 1991 - per PMI's changes 9/25/90, add missing
    call to DoTermProcs() in proc CallHalt. There were many other
    changes in that version, but they seemed to pertain to two
    features not of interest: 1) OS/2 support, and 2) enhanced
    RemoveTermProc that lets you remove term procs out of order.
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
 *
 *)



FROM KbdInput IMPORT AnyKeyNum, CAPkey, KeyHit;
FROM LowLevel IMPORT msdos, regpack;
FROM M2Strings IMPORT Assign, Length;
FROM StrConv IMPORT CardinalToStr, LongIntegerToStr;
FROM StrEdit IMPORT Append;
FROM StringIO IMPORT ErrorOutp, WriteEol;
FROM SYSTEM IMPORT TSIZE;
FROM VStorage IMPORT DosAlloc, DosDealloc;

CONST
  MaxStaticProcs = 8;
TYPE
  AProcRecPtr = POINTER TO AProcRec;
  AProcRec =
    RECORD
      TheProc: ATermProc;
      prv: AProcRecPtr;
    END;

VAR
  TermProcStackTop : AProcRecPtr;
  TermProcsDoneOnce: BOOLEAN;
    (*This keeps us from getting in trouble with recursive calls
      to DoTermProcs.*)
  Aborting: BOOLEAN;
    (*And this prevents recursive calls to WARN.*)
  StaticProcs : ARRAY [1..MaxStaticProcs] OF ATermProc;
    (*We have this StaticProcs array because certain Repertoire
      modules need to add TermProcs in their initialization
      blocks, which are executed before the user tells us where
      DOS memory is coming from.  We can't allocate new elements
      of the TermProcList until we can get memory. *)
  ProcCount : CARDINAL;


  PROCEDURE CallHalt( TheMessage: ARRAY OF CHAR );
    BEGIN
      IF Aborting THEN
        RETURN
      ELSE
        Aborting := TRUE;
      END;
      IF (Length( TheMessage ) > 0) THEN
        IF NOT AbortConfirmed( TheMessage ) THEN
          Aborting := FALSE;
          RETURN;
        END;
      END;
      DoTermProcs();
      HALT();
    END CallHalt;

(***
  PROCEDURE StraightToDOS( TheMessage: ARRAY OF CHAR );
    VAR
      rgstr: regpack;
    BEGIN
      IF Aborting THEN
        RETURN
      ELSE
        Aborting := TRUE;
      END;
      IF (Length( TheMessage ) > 0) THEN
        IF NOT AbortConfirmed( TheMessage ) THEN
          Aborting := FALSE;
          RETURN;
        END;
      END;
      DoTermProcs();
      rgstr.a.h := 114C;
        (*Function 76 (hex 4C)--ends a program and returns an
          error code.*)
      rgstr.a.l := 1C;
      msdos( rgstr );
    END StraightToDOS;
***)


  PROCEDURE DoTermProcs();
    VAR
      LocalProcRecPtr: AProcRecPtr;
      count : CARDINAL;
    BEGIN
      IF TermProcsDoneOnce OR ((ProcCount = 0) AND
          (TermProcStackTop = NIL)) THEN
        RETURN
      ELSE
        TermProcsDoneOnce := TRUE;
      END;
      IF ProcCount >= MaxStaticProcs THEN
        LocalProcRecPtr := TermProcStackTop;
        WHILE LocalProcRecPtr # NIL DO
          LocalProcRecPtr^.TheProc();
          LocalProcRecPtr := LocalProcRecPtr^.prv;
            (* We don't attempt to deallocate the TermProc list as
               we go, because it's about to be released to the
               operating system anyway. *)
          DEC( ProcCount );
        END;
      END;
      IF ProcCount >= 1 THEN
        FOR count := ProcCount TO 1 BY -1 DO
          StaticProcs[count];
        END;
        ProcCount := 0;
      END;
    END DoTermProcs;


  PROCEDURE AddTermProc( TheTermProc: ATermProc );
    VAR
      LocalProcRecPtr: AProcRecPtr;
    BEGIN
      INC(ProcCount);
      IF ProcCount <= MaxStaticProcs THEN
        StaticProcs[ ProcCount ] := TheTermProc;
      ELSE
        DosAlloc( LocalProcRecPtr, TSIZE(AProcRec) );
        LocalProcRecPtr^.TheProc := TheTermProc;
        LocalProcRecPtr^.prv := TermProcStackTop;
        TermProcStackTop := LocalProcRecPtr;
      END;
    END AddTermProc;


(***
  PROCEDURE RemoveTermProc();
    VAR
      LocalProcRecPtr: AProcRecPtr;
    BEGIN
      DEC(ProcCount);
      IF (ProcCount + 1) > MaxStaticProcs THEN
        LocalProcRecPtr := TermProcStackTop;
        TermProcStackTop := LocalProcRecPtr^.prv;
        DosDealloc( LocalProcRecPtr, TSIZE(AProcRec) );
      END;
    END RemoveTermProc;
***)


  PROCEDURE DefaultConfirm( TheMessage: ARRAY OF CHAR ): BOOLEAN;
    VAR
      dummy: ARRAY [0..255] OF CHAR;
    BEGIN
      Assign( TheMessage, dummy );
      Append( dummy, '. Press C to continue, anything else to abort.' );
      WriteEol( ErrorOutp, '' );
      WriteEol( ErrorOutp, dummy );
      RETURN CAPkey( KeyHit(AnyKeyNum) ) # ORD('C');
    END DefaultConfirm;


BEGIN
  Aborting := FALSE;
  TermProcStackTop := NIL;
  TermProcsDoneOnce := FALSE;
  WARN := CallHalt;
  AbortConfirmed := DefaultConfirm;
  ProcCount := 0;
END ErrorManager.
(* CRC = 51081; 92 12 03 13 50 34 *)
