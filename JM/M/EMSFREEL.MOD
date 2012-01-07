IMPLEMENTATION MODULE EMSFreeList;
(*
Copyright (c) Delta Software, 2007. All rights reserved.
System:     PASS PLUS
Last Edit:  September 9, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Manage the list of free blocks of memory used in EMS.MOD

Revision History:
  Aug 30 - Sep 1, 2007, 2007 - extracted from EMS.MOD as part of
    converting it to XMS. Just some minor refactoring - proc names and
    "with" stmts, and the use of a callback proc in MovePack to extract
    the non-freelist-related code.
 September 9, 2007 - modify proc Avail to also return the largest
    contiguous block available.
*)
IMPORT SYSTEM;
IMPORT VStorage;

TYPE
  FreePtr = POINTER TO FreeRec;
  FreeRec =
    RECORD
      this :
        RECORD
          addr, size : MemStoreOffset;
        END;
      next, prev : FreePtr;
    END;

VAR
  FreeList : FreePtr;
  (* FreeList is a circularly linked list of free blocks,
    sorted by the MemStoreOffset of the block *)

PROCEDURE Init(totalSizeKB : CARDINAL);
  (* specify total size of initial free space. *)
BEGIN
  VStorage.DosAlloc(FreeList, SYSTEM.SIZE(FreeList^));
  WITH FreeList^ DO
    this.addr := 0L;
    this.size := VAL(LONGINT, totalSizeKB) * 1024L;
    next := FreeList;
    prev := FreeList;
  END;
END Init;

PROCEDURE FindFreeBlock(thesize : CARDINAL; VAR emsize : MemStoreOffset) : BOOLEAN;
(* find a free block of memory big enough for [thesize],
   and set FreeList pointing to the block.
 *)
VAR
  FreeStart : FreePtr;
BEGIN
  emsize := VAL(MemStoreOffset, thesize);
  FreeStart := FreeList; (* position in FreeList we started looking for space *)
  LOOP
    (* scan thru free list until find block big enough for needed size *)
    WITH FreeList^ DO
      IF emsize <= this.size THEN
        RETURN TRUE;
      END;
      FreeList := next;
    END;
    IF FreeList=FreeStart THEN
      RETURN FALSE;
    END;
  END; (* loop *)
END FindFreeBlock;


PROCEDURE AllocFreeBlock(thesize : CARDINAL; VAR theaddr : MemStoreOffset) :
    BOOLEAN;
(* find a free block of memory big enough for [thesize], take
   it out of the free list, and return the EMS address of the
   block *)
VAR
  emsize : MemStoreOffset;
  FreePrev : FreePtr;
BEGIN
  IF NOT FindFreeBlock(thesize, emsize) THEN
    RETURN FALSE;
  END;
  WITH FreeList^ DO
    theaddr := this.addr;
    (* The EMS address of the free block found *)
    (* Now, take this old free space out of the FreeList *)
    IF emsize # this.size THEN
      (* if this allocation did not completely use up the
         free block, adjust the size and address of block *)
      INC( this.addr, thesize);
      DEC( this.size, thesize);
    ELSIF next # FreeList THEN
    (* this free block completely used, so delete it from
       the FreeList *)
      FreePrev := prev;
      FreePrev^.next := next;
      next^.prev := FreePrev;
      VStorage.DosDealloc(FreeList, SYSTEM.SIZE(FreeList^));
      FreeList := FreePrev;
    ELSE
    (* the freelist is completely used up *)
      this.size := 0L;
    END;
  END; (* with *)
  RETURN TRUE;
END AllocFreeBlock;


PROCEDURE PositionLess(theaddr : MemStoreOffset) : BOOLEAN;
(* internal *)
(* set FreeList to point to last FreePtr element less than
 [theaddr], or to first element greater than [theaddr].
 returns TRUE if an element less than is found *)
BEGIN
  IF FreeList^.this.addr < theaddr THEN
  (* starting point is less than this.addr wanted *)
    LOOP
      WITH FreeList^ DO
        IF (next^.this.addr >= theaddr) OR (this.addr >= next^.this.addr) THEN
          EXIT;
        END;
      END;
      FreeList := FreeList^.next; (* cycle up to just before this block *)
    END;
    RETURN TRUE;
  END;
  (* starting point is greater than this.addr wanted *)
  LOOP
    WITH FreeList^ DO
      IF (theaddr >= this.addr) OR (prev^.this.addr >= this.addr) THEN
        EXIT;
      END;
     END;
    FreeList := FreeList^.prev; (* cycle back to just before this block *)
  END;
  (* return TRUE if an address before this one was found *)
  RETURN FreeList^.this.addr < theaddr;
END PositionLess;


PROCEDURE DeallocBlock( addrToFree : MemStoreOffset; sizeToFree : CARDINAL );
(* Add this space back to the FreeList *)
  VAR
    emtest : MemStoreOffset;
    FreeNext : FreePtr;
BEGIN
  IF PositionLess(addrToFree) THEN
  (* the position found is less than the address passed, so
     see if space freed can be put in lower block *)
    WITH FreeList^ DO
      emtest := this.addr + this.size;
      (* emtest is now the top of the block in the FreeList
         just below the one being freed *)
      IF (emtest = addrToFree) THEN
      (* freed block abutts the lower free block,
         so combine them *)
        INC(this.size, sizeToFree);
        INC(emtest, sizeToFree);
        (* emtest is now the top of the new combined block *)
        IF (emtest = next^.this.addr) THEN
        (* can combine also with upper block and eliminate it *)
          this.size := this.size + next^.this.size;
          FreeNext := next;
          next := FreeNext^.next;
          FreeNext^.next^.prev := FreeList;
          VStorage.DosDealloc(FreeNext, SYSTEM.SIZE(FreeNext^));
        END; (* if *)
        RETURN;
      END; (* if *)
    END; (* with *)
    FreeList := FreeList^.next;
  (* now FreeList points to a block above the new free one,
     (or at the low end of the FreeList) *)
  END;
(* Next, see if space freed can be combined into upper block
   currently pointed to by FreeList *)
  emtest := addrToFree;
  INC(emtest, sizeToFree);
  (* emtest is now the top of the block being freed *)
  WITH FreeList^ DO
    IF (emtest = this.addr) THEN
    (* the block being freed abutts the bottom of the upper
       free block, so combine them *)
      INC(this.size, sizeToFree);
      this.addr := addrToFree;
    ELSE
    (* the freed block does not abutt any other free block,
       so create and link in a new free pointer for it *)
      VStorage.DosAlloc(FreeNext, SYSTEM.SIZE(FreeNext^));
      FreeNext^.this.addr := addrToFree;
      FreeNext^.this.size := VAL(LONGINT, sizeToFree);
    (* fill new FreePtr with the block data *)
      FreeNext^.prev := prev;
      FreeNext^.next := FreeList;
      prev := FreeNext;
      FreeNext^.prev^.next := FreeNext;
    (* link it into FreeList *)
    END;
  END; (* with *)
END DeallocBlock;


PROCEDURE FreeAll;
(* free all the memory this system used *)
VAR
  tmpf, Startf : FreePtr;
BEGIN
  IF FreeList # NIL THEN
  (* dispose of the FreeList *)
    Startf := FreeList;
    REPEAT
      tmpf := FreeList;
      FreeList := FreeList^.next;
      VStorage.DosDealloc(tmpf, SYSTEM.SIZE(tmpf^));
    UNTIL FreeList=Startf;
  END;
  FreeList := NIL;
END FreeAll;

PROCEDURE Avail(VAR largest, total : MemStoreOffset);
(* Number of Bytes currently available *)
  VAR
    FreeStart, FreeRun : FreePtr;
    thisSize : MemStoreOffset;
BEGIN
  FreeStart := FreeList;
  FreeRun := FreeList;
  total := 0L;
  largest := 0L;
  REPEAT
    thisSize := FreeRun^.this.size;
    total := total + thisSize;
    IF thisSize > largest THEN
      largest := thisSize;
    END;
    FreeRun := FreeRun^.next;
  UNTIL FreeRun=FreeStart;
END Avail;

PROCEDURE Pack( MovePack : TMovePackProc);
  (* MovePack is a callback proc used to actually move the the memory
     and adjust the structures which point to it *)
  VAR
    StartHand : CARDINAL;
    top, bottom : MemStoreOffset;
    tmpfree : FreePtr;
BEGIN (* Pack *)
  IF FreeList = NIL THEN
    RETURN;
  END;
  LOOP
    (* Go to lowest address in FreeList *)
    WITH FreeList^ DO
      IF prev^.this.addr >= this.addr THEN
        EXIT;
      END;
      FreeList := prev;
    END; (* with *)
  END;

  StartHand := 1;
  (* Until FreeList is Packed into one block: *)
  WHILE FreeList^.next # FreeList DO
    WITH FreeList^ DO
      bottom := this.addr; (* bottom of this free block *)
      top := bottom + this.size; (* top of this free block *)
    END; (* with *)
    REPEAT
      (* move the next block from the top of the free space to the bottom.  *)
      MovePack( top, bottom, StartHand);
    UNTIL (FreeList^.next^.this.addr = top); (* until next block in FreeList *)
    WITH FreeList^ DO
      this.addr := bottom;
      (* combine shifted-up free block with existing free block
        at this position *)
      this.size := this.size + next^.this.size;
      tmpfree := next;
      next := next^.next;
    END; (* with *)
  (* dispose of pointer to upper block after they are combined: *)
    VStorage.DosDealloc(tmpfree, SYSTEM.SIZE(tmpfree^));
  END; (* while freelist is not fully packed *)
  FreeList^.prev := FreeList;
END Pack;


BEGIN (* module *)
  FreeList := NIL;
END EMSFreeList.
(* CRC = 40208;107 09 09 18 49 50 *)
