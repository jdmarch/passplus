(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE VStorage;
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


IMPORT ErrorManager;
IMPORT LowLevel;
IMPORT Numbers;
IMPORT StringIO;
IMPORT SYSTEM;

TYPE
  MemHandle = POINTER TO SYSTEM.ADDRESS;

VAR
  LockedHandles: CARDINAL;

  PROCEDURE MemAvail(within: CARDINAL) : CARDINAL;
    VAR
      lasttry, lowtry, try : CARDINAL;
    BEGIN
      lasttry := 65535;
      try := 65535;
      lowtry := 0;
      LOOP
        WHILE (NOT DosAvail(try)) AND (try>16) DO
          lasttry := try;
          try := lowtry + (try-lowtry) DIV 2;
        END;
        IF ((lasttry-try) > within) AND (try>16) THEN
          lowtry := try;
          try := try + (lasttry-try) DIV 2;
        ELSE
          EXIT;
        END;
      END;
      IF try<=16 THEN
        RETURN 0;
      ELSE
        RETURN try;
      END;
    END MemAvail;



PROCEDURE AvailDOS(): LONGINT;
(* Returns the # of bytes of DOS memory currently available; the
   standard Storage module doesn't have such a function.*)
  BEGIN
    RETURN Numbers.Lc( MemAvail( 50) );
  END AvailDOS;


PROCEDURE IsAvailDOS( NumOfBytes: CARDINAL ): BOOLEAN;
  BEGIN
    RETURN DosAvail( NumOfBytes );
  END IsAvailDOS;

PROCEDURE AllocDOS( VAR handle: MemHandle; size: CARDINAL): BOOLEAN;
  (* Allocate a block of DOS memory of given size in bytes, and
   return a handle to that memory. *)
  BEGIN
    IF NOT DosAvail( size) THEN
      RETURN FALSE;
    ELSE
      DosAlloc( handle, size);
      RETURN TRUE;
    END;
  END AllocDOS;

PROCEDURE DeallocDOS( handle: MemHandle; size: CARDINAL);
(* Deallocate the block of DOS memory of specified size
   associated with the given handle. *)
  BEGIN
    DosDealloc( handle, size);
  END DeallocDOS;

PROCEDURE LockDOS( handle: MemHandle): SYSTEM.ADDRESS;
(* Locks the DOS memory associated with the given handle into
   real memory and returns the real starting address. *)
  BEGIN
    INC( LockedHandles );
    IF LockedHandles > 4 THEN
      ErrorManager.WARN( "Danger. More than 4 handles locked");
    END;
    RETURN handle;
  END LockDOS;

PROCEDURE UnLockDOS( handle: MemHandle);
(* Unlock the DOS memory associated with the given handle. *)
  BEGIN
  (* we don't need to do anything to unlock DOS memory *)
    IF LockedHandles = 0 THEN
      ErrorManager.WARN( "Handle not locked");
    ELSE
      DEC( LockedHandles );
    END;
  END UnLockDOS;

PROCEDURE ReadDOS( handle: MemHandle; offset: CARDINAL;
   dest: SYSTEM.ADDRESS; size: CARDINAL);
(* Moves size bytes starting at offset bytes from the beginning
   of virtual memory for handle to real memory address dest. *)
  BEGIN
    LowLevel.Move( LowLevel.AddAddr(SYSTEM.ADDRESS( handle),
        offset), dest, size);
  END ReadDOS;

PROCEDURE WriteDOS( handle: MemHandle; offset: CARDINAL;
   source: SYSTEM.ADDRESS; size: CARDINAL);
(* Moves size bytes from real memory address source to offset
   bytes from the beginning of virtual memory for handle. *)
  BEGIN
    LowLevel.Move( source, LowLevel.AddAddr(SYSTEM.ADDRESS(
        handle), offset), size);
  END WriteDOS;

PROCEDURE NotInEms( TheHandle: MemHandle ): BOOLEAN;
  BEGIN
    RETURN FALSE;
  END NotInEms;

PROCEDURE NotUsing(): BOOLEAN;
  BEGIN
    RETURN FALSE;
  END NotUsing;

PROCEDURE NilHandle( VAR TheHandle: MemHandle );
  BEGIN
    TheHandle := NIL;
  END NilHandle;

PROCEDURE SameHandle( handle1, handle2: MemHandle ): BOOLEAN;
  BEGIN
    RETURN handle1 = handle2;
  END SameHandle;

PROCEDURE Reminder1( dumc: CARDINAL): BOOLEAN;
  BEGIN
    StringIO.WriteStr( StringIO.outp,
        "Please assign VStorage.DosAvail (IMPORT Init...;).");
    HALT;
    RETURN FALSE;
  END Reminder1;

PROCEDURE Reminder2( VAR dumadr: SYSTEM.ADDRESS; dumsize: CARDINAL );
  BEGIN
    StringIO.WriteStr( StringIO.outp,
"Please assign a DOS memory allocator to VStorage.DosAlloc (IMPORT Init...;).");
    HALT;
  END Reminder2;

PROCEDURE Reminder3( VAR dumadr: SYSTEM.ADDRESS; dumsize: CARDINAL );
  BEGIN
    StringIO.WriteStr( StringIO.outp, "Please assign VStorage.DosDealloc.");
    HALT;
  END Reminder3;

BEGIN  (* VStorage *)
  LockedHandles := 0;
  AvailMem := AvailDOS;
  InEms := NotInEms;
  IsAvailable := IsAvailDOS;
  AllocMem := AllocDOS;
  DeallocMem := DeallocDOS;
  LockMem := LockDOS;
  UnLockMem := UnLockDOS;
  ReadMem := ReadDOS;
  WriteMem := WriteDOS;
  UsingEms := NotUsing;
  DosAvail := Reminder1;
  DosAlloc := Reminder2;
  DosDealloc := Reminder3;
END VStorage.
(* CRC = 45115; 88 12 01 10 33 14 *)
