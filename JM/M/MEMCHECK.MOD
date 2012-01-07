IMPLEMENTATION MODULE MemCheck;
(*$A-*) (* must not align structures; what you see is what you get. *)
(*
System:     Development utility
Last Edit:  October 22, 1989 6:13 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Validate the run-time system's memory structures. Logitech-specific.
  (Note: does not validate EMS at all.)

Revision History:
  October 22, 1989 - first draft of version for Logitech 3.X.
*)
FROM SYSTEM IMPORT ADDRESS, ADR, SIZE;
FROM RTSMain IMPORT blockList, InstallTermProc;
IMPORT VStorage;

(*
  There are 3 levels of memory structures. At each level, there are
  pointers or sizes which link the memory blocks.
  Note: a paragraph is 16 bytes.

-----------------------------------------------------------------------------
  1. DOS. Each block is preceded by a 1 paragraph "arena header", including:
    bytes 3-4: block size in paragraphs (not including arena header).

    I don't know where the chain begins.

    Soft-Ice "MAP" command gives the addresses (offset 0) and sizes of
    the blocks, not including the arena headers.
*)
CONST
  ArenaSizeOffset = 3;

(*
-----------------------------------------------------------------------------
  2. Logitech DOS blocks. Each mem block that Logitech's DosMemory module
    gets from DOS is put into a linked chain. This doubly linked list
    begins at RSTMain.blockList, and ends with a zero link.
    The header takes one paragraph; the pointers in the header are segment
    numbers of other headers in this chain. (see TYPE DOSBlockHeader,
    copied from Storage.MOD.)

    Note that when the user program requests a block of memory sized over
    900 paragraphs, it is given one of these blocks, rather than
    going into the next step, below. Also these blocks are used directly
    for overlay loading.
*)


(* from Logitech's Storage.MOD: *)
TYPE
    BlockPtr    = RECORD
                    CASE BOOLEAN OF
                      TRUE  : p : POINTER TO DOSBlockHeader |
                      FALSE : a : ADDRESS;
                    END;
                  END;


    DOSBlockHeader = RECORD
                       nextBlockSeg,
                       prevBlockSeg  : CARDINAL;
                       nextProceSeg,
                       prevProceSeg  : CARDINAL;
                       blockParaSize : CARDINAL;
                       dynamic       : BOOLEAN;
                       reserved      : ARRAY [0..4] OF CHAR;
                     END;

(*
----------------------------------------------------------------------------
  3. Logitech dynamic memory. All requests to Storage.ALLOCATE for up to
    900 paragraphs are satisfied through this method. Blocks
    of 1000 paragraphs (03E8 hex) are requested. (Not including either the
    Logitech DOS header, or the DOS arena header; so the size shown in
    a memory map is 03E9 paragraphs, and the actual memory consumed is
    03EA paras.)

    Each block has yet another header, followed by a hodgepodge of used
    and unused memory chunks, to be described.

    The header is described implicitly (and confusingly) in DynMem.ASM.
    Fields are 2 bytes each. Here is my current understanding.
    Offsets are relative to this header's start (i.e. the segment is one
    greater than the segment in Logitech's DOS header or the segment
    in the Soft-Ice memory map.)
*)
CONST
  ParasPerDynBlock   = 3E9H;
  BytesAvailDynBlock = 3E70H; (* this figure is used in DynMem, though odd. *)
  LastWordInBlock    = 3E80H-2; (* relative to DynMem segment start. *)
  MinChunkSize       = 8;
  LastChunkStart     = LastWordInBlock +2 - MinChunkSize;
TYPE
  DynMemHeadPtr = POINTER TO DynMemHeader;
  DynMemHeader =
    RECORD
      Search,   (* Start of free chunk list (offset in segment.)            *)
      Size,     (* Bytes available = Block size - 10 hex = 3E70 hex.        *)
      Head,     (* Size of dummy free chunk = 0 (maybe ff at times??)            *)
      Fwd,      (* Fwd ptr in dummy, points to first empty (=4 if none)     *)
      Back,     (* Back ptr in dummy, points to last empty (=4 if none)     *)
      Q0,       (* Don't know what this is for.                             *)
      QFFFF     (* Don't know what this is for.                             *)
         : CARDINAL;
    END; (* record  *)
  (* The rest of the block is filled by the chunks.*)
  (* An empty chunk has the following format:*)
  FreeChunkPtr =
    RECORD
      CASE BOOLEAN OF
        TRUE: p : POINTER TO FreeChunkHeader;
      | FALSE:a : ADDRESS;
      END; (* case BOOLEAN *)
    END; (* record  *)
  FreeChunkHeader = 
    RECORD
      Size : INTEGER; (* Chunk size in bytes, including size, pointers,...  *)
      Fwd,      (* Offset of next free chunk, = 4 if this is last one.      *)
      Back      (* Offset of prev free chunk, = 4 if this is first one.     *)
          : CARDINAL;
      (* last word:       Size repeated *)
    END; (* record  *)
  (* A used chunk has the following format (4 bytes overhead):*)
  (*   First word: Minus chunk size. *)
  (*   Last word:  Minus chunk size. *)

  (* Thus the chunks can be traversed sequentially by using sizes, and      *)
  (* the free chunks can be traversed by using the linked list.             *)
  

PROCEDURE CheckDynMem( dosP : BlockPtr);
  VAR
    tempAddr : ADDRESS;
    dosParas : CARDINAL;
    DMP : DynMemHeadPtr;
    i, link, chunkSizeAbs : CARDINAL;
    chunkSize             : INTEGER;
    chunkAddr, nextChunkAddr : ADDRESS;
    freeChunkTotal, freeChunkTotal2 : CARDINAL;
    FreeP : FreeChunkPtr;
    prevLink, endLink : CARDINAL;
BEGIN (* procedure CheckDynMem *)
  dosParas := dosP.p^.blockParaSize;
  IF dosParas # ParasPerDynBlock THEN
    HALT;  (* currently all dyn mem blocks are the same size. *)
  END; (* if dosParas *)

  (* addresses in the dyn mem block start 1 paragraph after block header. *)
  tempAddr := dosP.a;
  INC( tempAddr.SEGMENT);
  DMP := DynMemHeadPtr( tempAddr);

  (* Check the header for consistency *)

  IF DMP^.Size # BytesAvailDynBlock THEN
    HALT;
  END;
  IF DMP^.Head # 0 THEN
    HALT;
  END;
  IF DMP^.Fwd > LastChunkStart THEN
    HALT;
  END;
  IF DMP^.Back > LastChunkStart THEN
    HALT;
  END;
  (* The following 2 checks may be incorrect. *)
  IF DMP^.Q0 # 0 THEN
    HALT;
  END;
  IF DMP^.QFFFF # 0FFFFH THEN
    HALT;
  END;

  (* Now check that the chunk sizes all match *)
  (* Also check and sum free chunks. *)
  chunkAddr := ADDRESS(DMP);
  chunkAddr.OFFSET := SIZE(DynMemHeader);
  freeChunkTotal := 0;
  
  WHILE chunkAddr.OFFSET < LastWordInBlock DO
    chunkSize := INTEGER(chunkAddr^);
    chunkSizeAbs := ABS(chunkSize);
    IF chunkSizeAbs < MinChunkSize THEN
      HALT;
    END; (* if chunkSizeAbs *)
    nextChunkAddr := chunkAddr;
    INC( nextChunkAddr, chunkSizeAbs);
    IF nextChunkAddr.OFFSET > LastWordInBlock THEN
      HALT;
    END; (* if nextChunkAddr.OFFSET *)

    (* Check that end of chunk size is same as beginning of chunk size. *)
    DEC( nextChunkAddr, 2);
    IF chunkSize # INTEGER( nextChunkAddr^) THEN
      HALT;
    END; (* if chunkSize *)
    INC( nextChunkAddr, 2);

    (* If free chunk, check pointers and add size to free chunk total *)
    IF chunkSize > 0 THEN
      FOR i := 1 TO 2 DO
        INC( chunkAddr, 2);
        link := CARDINAL( chunkAddr^);
        IF (link < 4) OR (link > LastChunkStart) THEN
          HALT;
        END; (* if link *)
      END; (* for i *)
      INC( freeChunkTotal, CARDINAL(chunkSize));
    END; (* if chunkSize *)
    chunkAddr := nextChunkAddr;
  END; (* while chunkP *)
  (* we now have chunkAddr.OFFSET = LastWordInBlock, because if it was *)
  (* less, we wouldn't have left the while loop, and if it was bigger, we *)
  (* would have halted inside the loop. *)
  IF CARDINAL( chunkAddr^) # 0FFFFH THEN
    HALT;                    (* last word of block *)
  END; (* if CARDINAL *)

  (* Now make sure that the chain of free chunks totals the same as the *)
  (* free chunks found during sequential checking. *)

  FreeP.a := ADR( DMP^.Head);
  prevLink := FreeP.a.OFFSET;
  endLink := prevLink;
  freeChunkTotal2 := 0;
  FreeP.a.OFFSET := FreeP.p^.Fwd;

  WHILE FreeP.a.OFFSET # endLink DO
    IF FreeP.p^.Size < MinChunkSize THEN
      HALT;                  (* not a free chunk *)
    END;
    IF FreeP.p^.Back # prevLink THEN
      HALT;
    END;
    IF FreeP.p^.Fwd > LastChunkStart THEN
      HALT;
    END; (* if FreeP.p^.Fwd *)

    INC(freeChunkTotal2, FreeP.p^.Size);

    (* onward to next free chunk *)
    prevLink := FreeP.a.OFFSET;
    FreeP.a.OFFSET := FreeP.p^.Fwd;
  END; (* while FreeP^.p.Fwd *)

  IF freeChunkTotal # freeChunkTotal2 THEN
    HALT;
  END; (* if freeChunkTotal *)
END CheckDynMem; (* procedure *)




PROCEDURE CheckMem;
  (* Validates all DOS & Logitech memory structures; halts if corruption. *)
  VAR
    dosMemP  : BlockPtr;
    prevDosSeg : CARDINAL;
    arenaSizeP  : ADDRESS;
BEGIN (* procedure CheckMem *)
  (* Initialize traversal of Logitech block list. *)
  IF blockList = NIL THEN
    RETURN;                  (* no storage used in pgm. *)
  END; (* if blockList *)
  IF blockList.OFFSET # 0 THEN
    HALT;   (* corrupted head of Logitech memory lists *)
  END; (* if blockList.OFFSET *)

  dosMemP.a := blockList;
  prevDosSeg := 0;

  (* Traverse Logitech block list: *)
  WHILE dosMemP.a.SEGMENT # 0 DO
    IF dosMemP.p^.prevBlockSeg # prevDosSeg THEN
      HALT; (* corrupted Logitech linked list of Dos Mem blocks *)
    END; (* if dosMemP.p^.prevBlockSeg *)

    (* Check that the DOS arena header shows same size as Logitech header. *)
    arenaSizeP := dosMemP.a;
    DEC(arenaSizeP.SEGMENT);
    INC(arenaSizeP, ArenaSizeOffset);
    IF CARDINAL( arenaSizeP^) # dosMemP.p^.blockParaSize THEN
      HALT; (* block size in DOS arena header .NE. size in Logitech header *)
    END; (* if CARDINAL *)

    (* If this block is used for dynamic memory chunks, check them: *)
    IF dosMemP.p^.dynamic THEN
        CheckDynMem(dosMemP);
    END; (* if dosMemP.p^.dynamic *)

    (* onward to the next Logitech block *)
    prevDosSeg := dosMemP.a.SEGMENT;
    dosMemP.a.SEGMENT := dosMemP.p^.nextBlockSeg;

  END; (* while dosMemP.p^.nextBlockSeg *)
END CheckMem; (* procedure *)


(* The following type defs are only necessary because PMI sloppily and *)
(* persistently refuses to define types for the procs that they export, *)
(* making it impossible to save and restore their values. GRRRR! *)

TYPE AllocProcType = PROCEDURE( VAR ADDRESS, CARDINAL );

VAR
  saveAlloc, saveDealloc : AllocProcType;
  pap : POINTER TO AllocProcType;      (* needed because of VStorage slop. *)
  autocheck : BOOLEAN;
  skipCount, freq, freqCount : CARDINAL;

PROCEDURE MCAlloc( VAR a : ADDRESS; c : CARDINAL);
BEGIN (* procedure MCAlloc *)
  IF autocheck THEN
    CheckCheck;
  ELSE
    HALT;
  END; (* if autocheck *)
  saveAlloc( a, c);
END MCAlloc; (* procedure *)

PROCEDURE MCDealloc( VAR a : ADDRESS; c : CARDINAL);
BEGIN (* procedure MCDealloc *)
  IF autocheck THEN
    CheckCheck;
  ELSE
    HALT;
  END; (* if autocheck *)
  saveDealloc( a, c);
END MCDealloc; (* procedure *)


PROCEDURE CheckCheck;
BEGIN (* procedure CheckCheck *)
  IF skipCount > 0 THEN
    DEC(skipCount);
  ELSIF freqCount > 0 THEN
    DEC(freqCount);
  ELSE
    freqCount := freq;
    CheckMem;
  END; (* if skipCount *)
END CheckCheck; (* procedure *)


PROCEDURE AutoMemCheck( skip, n : CARDINAL);
  (* Causes every n'th call to VStorage.Dos(De)Allocate, after skipping  *)
  (* the next skip calls, to be preceded by a call to CheckMem. *)
  (* Turns off when n=0. *)
BEGIN (* procedure AutoMemCheck *)
  IF (n#0) THEN
    IF NOT autocheck THEN
      (* setting up new autochecking. *)
      saveAlloc := AllocProcType(VStorage.DosAlloc);
      saveDealloc := AllocProcType(VStorage.DosDealloc);
      VStorage.DosAlloc   := MCAlloc;
      VStorage.DosDealloc := MCDealloc;
      autocheck := TRUE;
    END; (* if NOT *)
    skipCount := skip;
    freq := n-1;
    freqCount := n-1;
  ELSIF autocheck THEN
    (* cancelling autochecking. *)
    (* Can't do the following assignments with stupid VStorage.DEF. *)
(*    VStorage.DosAlloc   := saveAlloc;*)
(*    VStorage.DosDealloc := saveDealloc;*)
    (* Instead, we must do them in the grotesque way which follows: *)
    pap  := ADR(VStorage.DosAlloc);
    pap^ := saveAlloc;
    pap  := ADR(VStorage.DosDealloc);
    pap^ := saveDealloc;
    autocheck := FALSE;
  END; (* if n#0 *)
END AutoMemCheck; (* procedure *)


PROCEDURE AutoMemOff;
  (* Only used as a termination procedure. Necessary if MemCheck is in *)
  (* an overlay which is unloaded before VStorage. *)
BEGIN (* procedure AutoMemOff *)
  AutoMemCheck(0,0);
END AutoMemOff; (* procedure *)


BEGIN  (* module MemCheck *)
  InstallTermProc( AutoMemOff);
  autocheck := FALSE;
END MemCheck. (* implementation module *)

(* CRC = 51179; 89 10 22 18 13 10 *)
