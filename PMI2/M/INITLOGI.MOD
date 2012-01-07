IMPLEMENTATION MODULE InitLogitech;
(*
 *  JDM: for PASS only: to avoid too many PMDs, don't import DebugPMD here.
    August 7, 1989
    May 10, 1992 JDM - import Break2 instead of Break.
    December 9, 1992 - jdm - keep memory allocation statistics.
    January 15, 1993 - new CopyrightText;
    October 18, 1993 - streamline statistics if no leak.
    February 26, 1995 - add proc GetStackUnused and use it in MemoryStats.
    March 6, 1995 - add asterisks to stack message if stack was getting low.
    September 4, 1997 - change final copyright date from 1993 to 1997
    April 25, 1999 - change final copyright date to 1999

 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)

(*JDM for PASS --- IMPORT DebugPMD;*)
IMPORT Break2;
IMPORT ErrorManager;
IMPORT LowLevel;
IMPORT RTSMain;
IMPORT Storage;
IMPORT SYSTEM;
IMPORT VStorage;

VAR
  nAllocs, nDeallocs, allocedNow, highWater : LONGINT;

  PROCEDURE CopyrightText;
    VAR
      a : ARRAY [0..80] OF CHAR;
  BEGIN (* procedure CopyrightText *)
    a :=
  "  PASS PLUS (c) Copyright Delta Software 1986-99. All rights reserved.  ";
  END CopyrightText; (* procedure *)


  PROCEDURE DiagAlloc( VAR ThePtr: SYSTEM.ADDRESS; TheSize: CARDINAL );
    BEGIN
      Storage.ALLOCATE( ThePtr, TheSize );
      LowLevel.Fill( ThePtr, TheSize, 377C );
      INC(nAllocs);
      INC(allocedNow, TheSize);
      IF allocedNow > highWater THEN
        highWater := allocedNow;
      END; (* if allocedNow *)
    END DiagAlloc;


  PROCEDURE DiagDealloc( VAR ThePtr: SYSTEM.ADDRESS; TheSize: CARDINAL );
    BEGIN
      LowLevel.Fill( ThePtr, TheSize, 377C );
      Storage.DEALLOCATE( ThePtr, TheSize );
      INC(nDeallocs);
      DEC(allocedNow, TheSize);
    END DiagDealloc;


  CONST
    StackHeaderSize = 20H;
    StackFillByte = 377C;
    StackFillWord = 0FFFFH;

  PROCEDURE FillStack;
    VAR
      stackAddr : SYSTEM.ADDRESS;
      SPnow     : CARDINAL;
  BEGIN
    SYSTEM.GETREG( SYSTEM.SS, stackAddr.SEGMENT);
    SYSTEM.GETREG( SYSTEM.SP, SPnow);
    DEC(SPnow, StackHeaderSize+20H);         (* approx used by Fill. *)
    stackAddr.OFFSET := StackHeaderSize;
    LowLevel.Fill( stackAddr, SPnow, StackFillByte);
  END FillStack;


  PROCEDURE GetStackUnused() : CARDINAL;
    VAR
      stackAddr : SYSTEM.ADDRESS;
      SPnow     : CARDINAL;
  BEGIN
    SYSTEM.GETREG( SYSTEM.SS, stackAddr.SEGMENT);
    SYSTEM.GETREG( SYSTEM.SP, SPnow);
    stackAddr.OFFSET := StackHeaderSize;
    IF ORD(stackAddr^) # StackFillWord THEN
      RETURN 0;
    END;
    RETURN LowLevel.ScanNE( SPnow, StackFillByte, stackAddr);
  END GetStackUnused;


  (* We can't call DiagLog directly from here (undefined order of  *)
  (* module initialization), so we use a procvar, which is initialized *)
  (* (in PASS) during PassBegEnd if /MEMSTATS switch is on. *)

  PROCEDURE MemoryStats;
    VAR
      unused : CARDINAL;
  BEGIN
    LongMessage(   "num DOS allocs  : ", nAllocs);
    IF nDeallocs # nAllocs THEN
      LongMessage( "****** deallocs : ", nDeallocs);
    END;
    IF allocedNow # 0L THEN
      LongMessage( "*** allocd now  : ", allocedNow);
    END;
    LongMessage(   "DOS high water  : ", highWater);
    unused := GetStackUnused();
    IF unused < 2000 THEN
      LongMessage( "******", 0L);
    END;
    LongMessage(   "Unused in stack : ", VAL(LONGINT, unused));
  END MemoryStats;


  PROCEDURE NoMessage( s : ARRAY OF CHAR; l : LONGINT);
  BEGIN
  END NoMessage;


  PROCEDURE AssignProcs();
    BEGIN
      VStorage.DosAvail := Storage.Available;
      VStorage.DosAlloc := DiagAlloc;
      VStorage.DosDealloc := DiagDealloc;
      FillStack;
      RTSMain.InstallTermProc( ErrorManager.DoTermProcs );
        (* This means that in the Logitech version of Repertoire,
           DoTermProcs will always be executed when the program
           terminates, even if through a runtime error or HALT(). *)
    END AssignProcs;

BEGIN
  CopyrightText;
  nAllocs := 0L;
  nDeallocs := 0L;
  allocedNow := 0L;
  highWater := 0L;
  LongMessage := NoMessage;
  RTSMain.InstallTermProc( MemoryStats);
  AssignProcs();

END InitLogitech.
(* CRC = 18284; 99 04 25 20 23 14 *)