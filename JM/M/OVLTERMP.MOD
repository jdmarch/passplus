IMPLEMENTATION MODULE OvlTermProc;
(*
Copyright (c) Delta Software, 1990-1996. All rights reserved.
System:     General purpose
Last Edit:  May 30, 1996 4:27 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Install, call termination procedures for PassDigi.
  Used to get around the implementation limit in RTSMain which
  resulted in having too many term procs.
  So one Logitech term proc calls lots of other ones.

Revision History:
  November 2, 1990 - new
  December 4, 1990 - add AllocateAuto, from DTPAN. Add AvailMemory handling.
  March 11, 1991 - add AllocateAutoHandle.
  March 13-14, 1991 - renamed from PDITermProc to OvlTermProc;
    Must now be explicitly initialized with static pool and max counts.
  December 15, 1992 - keep stats on usage, and output to DiagLog.
  November 6, 1993 - call term procs in reverse order: less fragile.
  December 1, 1994 - so module can be put in root, re-init globals in
    proc Init, not just in module init. Do this with new proc ClearGlobals.
  May 9, 1996 - streamline the DiagLog msgs at end of run.
  May 30, 1996 - add proc MemAvail.

*)
FROM SYSTEM IMPORT ADDRESS, ADR, BYTE, SIZE;
IMPORT RTSMain;
IMPORT VStorage;
IMPORT PassError, DiagLog;
TYPE
  AllocRecord = 
    RECORD
      add : ADDRESS;
      siz : CARDINAL;
    END;

  HandleRecord = 
    RECORD
      han  : VStorage.MemHandle;
      siz  : CARDINAL;
    END;

VAR
  NextPoolAddr  : ADDRESS;
  PoolSize      : CARDINAL;
  LeftInPool    : CARDINAL;
  dosAllocTot   : LONGINT;

  MaxNumTermProcs, MaxNumAllocs, MaxNumHandles : CARDINAL;
  nTermProcs     , nAllocations, nHandles      : CARDINAL;

  pTermProcs   : POINTER TO ARRAY [1..5999] OF PROC;
  pAllocations : POINTER TO ARRAY [1..5999] OF AllocRecord;
  pHandles     : POINTER TO ARRAY [1..5999] OF HandleRecord;


PROCEDURE ClearGlobals;
BEGIN
  nTermProcs   := 0;
  nAllocations := 0;
  nHandles     := 0;
  MaxNumAllocs    := 0;
  MaxNumTermProcs := 0;
  MaxNumHandles   := 0;
  LeftInPool      := 0;
END ClearGlobals;


PROCEDURE Init
          ( VAR staticPool    : ARRAY OF BYTE;
                maxTermProcs  : CARDINAL;
                maxAllocs     : CARDINAL;
                maxHandles    : CARDINAL
          );
  (* Must be called before any other procedures here are called. *)
  (* staticPool is an area of memory that is available to be *)
  (* given away in pieces when AllocateAuto is called. Typically, *)
  (* it will be a static data area in otherwise unused memory area. *)
  CONST
    ErrorString = "internal arrays in OvlTermProc";
BEGIN 
  ClearGlobals;
  PoolSize     := HIGH(staticPool) + 1;
  LeftInPool   := PoolSize;
  dosAllocTot  := 0L;
  NextPoolAddr := ADR(staticPool);

  INC( maxAllocs, 3);        (* to allow for the 3 internal calls below. *)
  MaxNumAllocs    := maxAllocs;
  MaxNumTermProcs := maxTermProcs;
  MaxNumHandles   := maxHandles;

  AllocateAuto( pAllocations, maxAllocs * SIZE(AllocRecord), ErrorString);
  AllocateAuto( pTermProcs, maxTermProcs * SIZE(PROC), ErrorString);
  AllocateAuto( pHandles, maxHandles * SIZE(HandleRecord), ErrorString);
  RTSMain.InstallTermProc( CallAllTermProcs);
END Init; 


PROCEDURE Install( p : PROC);
  (* Install a procedure to be run when this overlay is terminated. *)
BEGIN 
  IF nTermProcs >= MaxNumTermProcs THEN
    HALT;                    (* too many term procs to handle. *)
  END;
  INC(nTermProcs);
  pTermProcs^[ nTermProcs] := p;
END Install; 



PROCEDURE CallAllTermProcs;
  VAR
    i : CARDINAL;
  PROCEDURE Info( str : ARRAY OF CHAR; n1, n2 : CARDINAL);
  BEGIN
    DiagLog.Msg( str);
    DiagLog.Card( n1);
    DiagLog.MsgCardEOL( " / ", n2);
  END Info;

BEGIN 
  DiagLog.MsgLongEOL("allocd by VStorage : ", dosAllocTot);
  Info("Left in pool: ", LeftInPool, PoolSize);
  Info("n allocs    : ", nAllocations, MaxNumAllocs);
  Info("n term procs: ", nTermProcs, MaxNumTermProcs);
  Info("n handles   : ", nHandles, MaxNumHandles);

  FOR i := nTermProcs TO 1 BY -1 DO
    pTermProcs^[i]();
  END;

  WHILE nHandles > 0 DO
    WITH pHandles^[nHandles] DO
      VStorage.DeallocMem( han, siz);
    END;
    DEC(nHandles);
  END;

  (* Note: if the allocation buffer did not fit in static mem, then the *)
  (* final deallocation will deallocate pAllocations^ itself. *)
  WHILE nAllocations > 0 DO
    WITH pAllocations^[nAllocations] DO
      VStorage.DosDealloc( add, siz);
    END;
    DEC(nAllocations);
  END;
END CallAllTermProcs; 



PROCEDURE MemAvail
          ( VAR addr         : ADDRESS;          (* out - addr of mem *)
            VAR size         : CARDINAL          (* in - size available *)
          );
  (* what is the address and size of the memory available from the static
    pool?
  *)
BEGIN
  size := LeftInPool;
  addr := NextPoolAddr;
END MemAvail;


PROCEDURE AllocateAuto
          ( VAR addr         : ADDRESS;          (* out - addr of mem *)
                size         : CARDINAL;         (* in - size requested *)
                string       : ARRAY OF CHAR     (* in - describes mem *)
          );
  (* If there is enough memory in the static pool, give it to the *)
  (* requestor. It will not need to be explicitly disposed of. Otherwise,  *)
  (* allocate DOS memory which will be disposed when PassDigi terminates. *)
  (* If memory not avail, calls PassError.MemoryShortage with string *)
  (* as argument for error message; in this case, overlay terminates. *)

  (**** WARNING: ALIASING: **** *)
  (* On initialization call, "addr" will be pAllocations, which is *)
  (* referenced before returning from proc. *)
BEGIN 
  size := (size + 1) DIV 2 * 2;        (* round up to even bytes *)
  IF size <= LeftInPool THEN
    addr := NextPoolAddr;
    DEC(LeftInPool, size);
    INC(NextPoolAddr, size);
    RETURN;
  END;
  IF nAllocations >= MaxNumAllocs THEN
    HALT;
  END;

  IF NOT VStorage.DosAvail( size ) THEN
    PassError.MemoryShortage( string, TRUE (* fatal error *));
  END;
  VStorage.DosAlloc( addr, size);

  INC( nAllocations);
  INC( dosAllocTot, size);
  WITH pAllocations^[nAllocations] DO
    add := addr;
    siz := size;
  END;
END AllocateAuto; 



PROCEDURE AllocateAutoHandle
          ( VAR hand         : VStorage.MemHandle;  (* out - alloc'd mem *)
                size         : CARDINAL;         (* in - size requested *)
                string       : ARRAY OF CHAR     (* in - describes mem *)
          );
  (* Allocate EMS memory which will be disposed when PassDigi terminates. *)
  (* If memory not avail, calls PassError.MemoryShortage with string *)
  (* as argument for error message; in this case, overlay terminates. *)
BEGIN 
  IF nHandles >= MaxNumHandles THEN
    HALT;
  END;

  IF NOT VStorage.AllocMem( hand, size ) THEN
    PassError.MemoryShortage( string, TRUE (* fatal error *));
  END;

  INC( nHandles);
  WITH pHandles^[nHandles] DO
    han := hand;
    siz := size;
  END;
END AllocateAutoHandle; 



BEGIN  (* module *)
  ClearGlobals;
END OvlTermProc.
(* CRC = 37827; 96 05 30 16 27 18 *)
