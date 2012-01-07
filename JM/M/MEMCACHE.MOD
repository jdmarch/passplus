IMPLEMENTATION MODULE MemCache;
(*
Copyright (c) Delta Software, 2007-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  August 2, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Maintain a cache of memory blocks from a source not directly addressable.
  A block enters the cache when it is locked.
  It becomes eligible to age out when it is unlocked.
  This module organizes the cache, but does not actually
  read/write from/to it, which is done by the client module.

Implementation:
  Page size is implementation-configurable, not fixed by memory model
  (as EMS module was.)
  In this implementation, page size is 8 KB ( x8 pages).
  We age on a page-by-page basis (i.e. no fine-scale replacement
  of blocks within a page.)
  Once a page fills up, it is used as-is until it is completely emptied.
  See proc FindGoodFitForBlock for alignment criteria of a new block.

Revision History:
  Aug 25 - Sept 18, 2007 - new as part of converting EMS.MOD to XMS.
  October 3-5, 2007 - workaround PMI use of fragile pointers, more pervasive
    than I realized, so prevent most recently unlocked block from being
    re-used. Its page is already protected by the aging algorithm, but
    must also protect its block number/descriptor when these are being
    re-used.  See changes in FreeAnOldBlock and refs to RecentlyUnlockedBlk.
    Disable error ULBL1 when unlocking is fault tolerant (i.e. pgm is
    already aborting).
    Add param writeBack to proc RemoveBlockFromCache (false during dealloc).
    Add prog MemStats (at present, just to screen, not log.)
  October 24, 2007 - add assertion FRBL1. Correct computation of MaxTotalBytesUsed.
  November 14, 2007 - comment-out logging.
  August 2, 2008 - DiagLog2 is now part of DiagLog.

 -------------------

**** Tuning notes:
 when possible, should log actual usage. E.G when screen file is opened,
 one handle is repeatedly l/u in page 0, then deallocd; then page 0 gets
 age 7 since it is empty.
 Then another handle size 6552 is allocd in page 1 (hmmm b/c page 0
 was aged to 7). This will be the genlist root, I think.
 Then a zillion size 24 are alloc'd, locked, unlocked. Between each of
 them the 6552 is also L/U, so it keeps young.
 Need to trace this more carefully.

 Clearly 128 handles is not enough with current algorithm. May need
 some more subtle cache aging (freq of use, not just recency?)

 Increase to 512 handles (in EMS which calls/sets).

*)

IMPORT SYSTEM, Numbers;
IMPORT VStorage, InitLogitech;
IMPORT DiagLog;
IMPORT PassError;

CONST
  NPages = 8;  (* NB: If this is larger, domino effect via TPageNumSet *)
  MaxPageNum = NPages-1; (* page numbers are zero-based *)
  AgeOldest = MaxPageNum;
  PageSize = 2000H;  (* = Frame size (64K) / NumPages *)
  LoBlockNdx = 1;
TYPE
  TPageNums = [0..MaxPageNum];
  TPageNumSet = SET OF TPageNums;
CONST
  AllPageNumSet = TPageNumSet{0..MaxPageNum};
  MaxPageNumSetNdx= ORD(CHAR(SYSTEM.BYTE((AllPageNumSet))));(****COERCE
          *** implementation specific. All bits set. Value = 255. *)
  AssertValue255 = 1 DIV ORD(MaxPageNumSetNdx=255);

VAR
  PageDescriptor : ARRAY [0..MaxPageNum] OF
    RECORD PGDSC : RECORD
      lockCount : CARDINAL; (* how many blocks have a lock on this page? *)
      bytesUsed : CARDINAL;
      age       : CARDINAL; (* 0 is youngest, freshest *)
      finalBlkInPage : TCacheID;
      (* this is the root of a single-linked list of the blocks in this
       page, beginning with the final block and ending with the first
       block in this page. The blocks are linked through
       BLDSC.prevBlkInPage. The only unusual aspect of these lists is that
       each multipage block is the terminal node of lists which begin on
       several pages. This is only possible because every multipage block
       is always the first block in every page that it occupies.
      *)
    END; END;

  PageForAge : ARRAY [0..AgeOldest] OF [0..MaxPageNum];
    (* such that PageDescriptor[PageForAge[iage]].age = iage for all iage *)

TYPE
  BlockStatusEnum = (
    BSFree,     (* descriptor is unused, completely available. *)
    BSUnmapped, (* block in cache is not yet free but is no longer mapped;
                 It would be free except that it has newer mapped/cached
                 block following it. The need for this status reflects the
                 strategy that we only free blocks at the end of each
                 page, to avoid gaps within pages.  *)
    BSUnlocked,  (* block is mapped but can be aged out *)
    BSLocked     (* block is mapped and cannot be removed except during
                  abnormal termination (ForceUnlock) *)
    );

  TBlockDescriptor =
    RECORD BLDSC : RECORD
      filler             : SYSTEM.BYTE;
      CASE status : BlockStatusEnum OF
        BSFree :
          nextFreeDescriptor : CARDINAL; (* this chain is not
                                  necessarily in block storage order *)
      ELSE
          sourceID      : TSourceID; (**** not used when BSUnmapped, so
                                      *** could be used as a list link *)
          cacheAddress  : TCacheAddress;
          size          : TBlockSize;
          prevBlkInPage : TCacheID; (* =BadCacheID for 1st blk in page *)
      END;
    END; END;
CONST
  TBlockDescriptorRecordSize = SYSTEM.SIZE(TBlockDescriptor);
  (* must be even (that's what field filler is for): *)
  AssertSizeEven = 1 DIV ((1+TBlockDescriptorRecordSize) MOD 2);


VAR
  pBlockDescriptor : POINTER TO ARRAY [LoBlockNdx..4000] OF TBlockDescriptor;
  HiBlockNdx, NBlocks, MaxNBlocks, FirstFreeBlockNdx : CARDINAL;
  TotalBytesUsed, MaxTotalBytesUsed, NForceFreeBlocks : LONGINT;
  NPagesLocked : CARDINAL;
  WriteBackProc : TWriteBackProc;
  NUnmappedBlocks : CARDINAL; (* for statistics only, at present *)
  RecentlyUnlockedBlk : TCacheID; (* will be briefly protected against unmapping *)

(* Lookup table, used for aligning multipage blocks in the cache. Each
  index in the lookup table is (coerced to ordinal) a set of page numbers,
  each set element (bit) representing a page which is was specified by the
  user as unavailable. For each such set, this table gives the longest run
  of available pages (i.e. the longest run of zero bits): starting page
  num, and num of pages. Initialized by InitAgePageTable, does not change.
*)
CONST
  (* final 3 elements of full table would be irrelevant, so we omit them.
     (they have longest runs of 1, 1, and zero, respectively.) *)
  LastLookupTableIndex = MaxPageNumSetNdx-3;
VAR
  AgePageLookupTable : ARRAY [0..LastLookupTableIndex] OF SYSTEM.BYTE;
    (* high nibble is position, low nibble is size *)

(* Table which reflects the current aging of the pages, used with
  lookup table above. For a given age, AgingCutoffs[age] has age bits set,
  indicating which pages have ages younger than that age, so would not be
  available for mapping at that age cutoff. Since this array is only used
  for multi-page mapping, it omits the final element, which would only
  allow a single page. Note that the first element [0] is always {},
  since no pages have ages less than zero.
*)
CONST
  LastCutoffIndex = AgeOldest-1;
VAR
  AgingCutoffs : ARRAY [0..LastCutoffIndex] OF
    RECORD
      CASE CARDINAL OF
        1 : cutoffSet : TPageNumSet;
      | 2 : index : SYSTEM.BYTE; (* used as index into AgePageLookupTable *)
      END;
    END;

(* Here are the most significant calling dependencies between procs:

 LockBlock
    ClearPages
      UnmapBlock
        CallWriteBack
        DemotePageToOldest
    FindGoodFitForBlock
    FreeAnOldBlock
      UnmapBlock
        (see above)
    RecordPageLocks
      PromotePageToYoungest

 Reset, ForceReset
    ClearPages
      (see above)

  UnlockBlock
    RecordPageUnlocks
      DemotePageToAge

  RemoveBlockFromCache
    UnmapBlock
      (see above)
*)


PROCEDURE InitAgePageLookupTable;
(* Particularities of having 8 pages:
  - We cannot have more than 1 run of 4 or longer.
  - If there are 2 runs of 3 then neither one crosses the center so it
    does not matter which we list (in practice, we'll use whichever
    survives the aging elimination.)
  - But we could have multiple runs of 2, including one crossing center,
    in which case we avoid reporting the latter, see "oddball" note below.
  - We are not interested in runs of 1; we don't use this table for them.
 **** After debugging, consider moving this table to a constant array,
 ***  c.f. Font8x14.ASM. This proc takes about 300 bytes.
 *)
  VAR
    index, page1, page2, runLength : CARDINAL;
    indexAsSet : TPageNumSet;
    longestRunLocal, firstRunPageLocal : CARDINAL;
BEGIN
  FOR index := 0 TO LastLookupTableIndex  DO
    indexAsSet := TPageNumSet(CHR(index)); (**** COERCION, non-portable. *)
    longestRunLocal := 1;
    firstRunPageLocal := 0; (* arbitrary since we're not interested in 1-runs *)
    page1 := 0;  (* potential start of a run of zeroes *)
    WHILE page1+longestRunLocal <= MaxPageNum DO
      page2 := page1;
      IF NOT (page1 IN indexAsSet) THEN
        REPEAT (* Scan to see how long is this run of zeroes. *)
          INC(page2);
        UNTIL (page2 > MaxPageNum) OR (page2 IN indexAsSet);
        runLength := page2-page1;
        IF runLength > longestRunLocal THEN
          longestRunLocal := runLength;
          firstRunPageLocal := page1;
        END; (* if *)
      END; (* if *)
      page1 := page2+1;  (* try the next potential run of zeroes *)
    END; (* while *)
    (* Deal with the oddball case where we found a 2-run at the center,
       but we should report one at the far end instead.
       **** NB this is highly specific to having 8 pages.
     *)
    IF (firstRunPageLocal = 3) AND (longestRunLocal = 2) AND
       (indexAsSet * TPageNumSet{6,7} = TPageNumSet{})
    THEN
      firstRunPageLocal := 6;
    END;
    AgePageLookupTable[index] :=
          SYSTEM.BYTE(CHR(firstRunPageLocal*10H + longestRunLocal));
  END; (* for index *)
END InitAgePageLookupTable;


(**** testing only PROCEDURE DumpLookupTable;
   this proc not yet converted to 2 nibble storage format.
  VAR
    index : CARDINAL;
    indexAsSet : TPageNumSet;
    itemp : CARDINAL;
    ch : CHAR;
BEGIN
  FOR index := 0 TO LastLookupTableIndex  DO
    indexAsSet := TPageNumSet(CHR(index));
    FOR itemp := 0 TO 7 DO
      ch := CHR(ORD("0")+ORD(itemp IN indexAsSet));
      DiagLog.Msg(ch);
    END;
    DiagLog.Msg("  ");
    WITH AgePageLookupTable[index] DO
      DiagLog.Card(ORD(longestRun));
      DiagLog.MsgCardEOL(" ", ORD(firstRunPage));
    END;
  END;
END DumpLookupTable;
*)

PROCEDURE ASSERT( good : BOOLEAN; str : ARRAY OF CHAR );
  CONST
    intro = "Memcache logic error: ";
BEGIN
  IF NOT good THEN
    DiagLog.Strong2( intro, str);
    PassError.FatalError2(intro, str);
  END;
END ASSERT;

PROCEDURE ReInitCache;
  VAR
    iblock, ipage, iage : CARDINAL;
    whichBits : TPageNumSet;
BEGIN
  NBlocks := 0;
  TotalBytesUsed := 0L;
  FirstFreeBlockNdx := LoBlockNdx;
  NPagesLocked := 0;
  NUnmappedBlocks := 0;
  RecentlyUnlockedBlk := BadCacheID;
  FOR iblock := LoBlockNdx TO HiBlockNdx DO
    WITH pBlockDescriptor^[iblock] DO
      BLDSC.status := BSFree;
      BLDSC.nextFreeDescriptor := iblock+1; (**** caution at EOList *)
    END;
  END;
  pBlockDescriptor^[HiBlockNdx].BLDSC.nextFreeDescriptor := BadCacheID;
  FOR ipage := 0 TO MaxPageNum DO
    WITH PageDescriptor[ipage] DO
      PGDSC.lockCount := 0;
      PGDSC.bytesUsed := 0;
      PGDSC.age := ipage;
      PGDSC.finalBlkInPage := BadCacheID;
    END;
    PageForAge[ipage] := ipage; (*** NB assumes age range = page range *)
  END;
  whichBits := TPageNumSet{};
  FOR iage := 0 TO LastCutoffIndex  DO
    AgingCutoffs[iage].cutoffSet := whichBits;
    INCL(whichBits, iage);
  END;
END ReInitCache;


PROCEDURE InitCache
  ( numCacheIDs : CARDINAL;      (* needs experimental tuning - o(100) *)
    writeBack : TWriteBackProc
  );
  (* MUST be called before any other procs *)
BEGIN
  ASSERT(HiBlockNdx=0,"Init");
  WriteBackProc := writeBack;
  VStorage.DosAlloc( pBlockDescriptor,
            numCacheIDs*TBlockDescriptorRecordSize);
  HiBlockNdx := numCacheIDs;
  InitAgePageLookupTable;
  ReInitCache;
END InitCache;

PROCEDURE TermCleanup;
  (* should be called by client termination proc *)
BEGIN
  IF HiBlockNdx # 0 THEN
    VStorage.DosDealloc( pBlockDescriptor,
                         HiBlockNdx*TBlockDescriptorRecordSize);
  END;
  HiBlockNdx := 0;
END TermCleanup;


PROCEDURE CalcPageCountGivenSize( size : TBlockSize ) : CARDINAL;
BEGIN
  RETURN ((size-1) DIV PageSize) + 1;
END CalcPageCountGivenSize;

(*VAR*)
(*  testSourceID : CARDINAL;*)


PROCEDURE FindGoodFitForBlock
  ( size              : TBlockSize;
    VAR pageNumInCache : CARDINAL;
    VAR offsetInPage  : CARDINAL
  )                   : BOOLEAN;
 (* Small (<= 1 page) blocks can be appended to existing blocks if there
   is room for them in some page. For larger blocks, see discussion in
   subproc FindMultipageFit.
 *)
  VAR
    nPagesInBlock : CARDINAL;

  PROCEDURE FindOnePageFit() : BOOLEAN;
  (* this block could fit in one page; is there is actually room? *)
    VAR
      ipage : CARDINAL;
      iage : CARDINAL;
  BEGIN
    FOR iage := 0 TO AgeOldest DO
      ipage := PageForAge[iage];
      WITH PageDescriptor[ipage] DO
        IF (PGDSC.bytesUsed + size <= PageSize) THEN
          (* freshest page with enough space *)
          offsetInPage := PGDSC.bytesUsed;
          pageNumInCache := ipage;
          RETURN TRUE;
        ELSIF (iage = AgeOldest) AND (NPagesLocked < NPages) THEN
          (* stalest unlocked page to clear and re-use *)
          pageNumInCache := ipage;
          RETURN TRUE;
        END; (* if *)
      END; (* with *)
    END; (* for *)
    RETURN FALSE;
  END FindOnePageFit;


  PROCEDURE FindMultiPageFit() : BOOLEAN;
    (* Find a good fit for a multi-page block.
      **** TODO: Allow multi-page blocks to start mid-page. (Now, only
      ***  at page boundaries - much easier implementation.)
      In addition, we have the following constraints on their alignment:
      Initially, I considered making each such block stay within the
      smallest possible power-of-two-pages. So a 2-page block could not
      occupy pages 1&2, (This was to prevent blocks from  making it
      impossible for other similar future blocks to fit. But not sure if
      this would be useful, so for now just prevent crossing of center
      divider except by long blocks (which is all that PASS requires)
      or when there is no alternative (which does not now arise.)
    *)
    VAR
      ageCutoff : CARDINAL;
      longestRunPacked, firstRunPage, longestRun : CARDINAL;
      savePageNumInCache : CARDINAL;
      centerCrossingPlacementFound : BOOLEAN;
    CONST
      HalfOfPages = NPages DIV 2;

    PROCEDURE AvoidsCenter() : BOOLEAN;
    BEGIN
      RETURN (pageNumInCache DIV HalfOfPages) =
             ((pageNumInCache + nPagesInBlock -1) DIV HalfOfPages);
    END AvoidsCenter;

  VAR
    acIndex : CARDINAL;
  BEGIN  (* FindMultipageFit *)
    ageCutoff := MaxPageNum+1-nPagesInBlock;
    centerCrossingPlacementFound := FALSE;
    WHILE ageCutoff >= NPagesLocked DO
      acIndex := ORD(AgingCutoffs[ageCutoff].index);
      longestRunPacked := ORD(AgePageLookupTable[acIndex]);
      firstRunPage := longestRunPacked DIV 10H; (* unpack the run pos *)
      longestRun := longestRunPacked MOD 10H;   (*    and length *)
      IF longestRun >= nPagesInBlock THEN
        pageNumInCache := firstRunPage;
        IF nPagesInBlock > HalfOfPages THEN
          RETURN TRUE; (* big block always crosses center; just go with it *)
        END;
        (* medium block (length 2..4); try to avoid crossing the center *)
        IF AvoidsCenter() THEN
          RETURN TRUE; (* placing at beginning of run avoids the center *)
        END;
        IF longestRun - nPagesInBlock > 0 THEN
          pageNumInCache := longestRun - nPagesInBlock + firstRunPage;
          IF AvoidsCenter() THEN
            RETURN TRUE; (* placing at end of run avoids the center *)
          END;
        END; (* if trying end of run *)
        (* With this cutoff age, we could not avoid the center; we'll
           continue trying smaller (less restrictive) cutoff ages,
           and if they don't find anything, then we'll come back here *)
        IF NOT centerCrossingPlacementFound THEN
          centerCrossingPlacementFound := TRUE;
          savePageNumInCache := pageNumInCache;
        END;
      END; (* if longest run is long enough. *)
      DEC(ageCutoff);
    END; (* while: try decreasing age cutoffs *)
    pageNumInCache := savePageNumInCache;
    RETURN centerCrossingPlacementFound;
  END FindMultiPageFit;

BEGIN (* FindGoodFitForBlock *)
  offsetInPage := 0; (* always 0 except for some small blocks *)
  nPagesInBlock := CalcPageCountGivenSize(size);
  IF nPagesInBlock = 1 THEN
    RETURN FindOnePageFit();
  END;
  RETURN FindMultiPageFit();
END FindGoodFitForBlock;


(* Notes for proc ToggleCutoff:
When a page's age is promoted or demoted, update the AgingCutoffs
array (in this explanation referred to as just cutoff[].)

Recall that the ages of the pages are a permutation of the page
numbers. The youngest page has age 0, ... the oldest page has age
MaxPageNum. Promoting or demoting a page (call it the "triggering"
page) permutes the ages of exactly the pages whose ages are between
that page's old and new ages, inclusive.

Recall that whether the page represented by bit p is available to be
mapped at cutoff age = i, is shown by cutoff[i]{bit p}:
  if age(page p) < i,  then bit = 1 (Unavailable page)
  if age(page p) >= i, then bit = 0 (Available page)

The question is how to efficiently update the cutoffs array during
a promotion or demotion, without full recalculation.

We deduce for which values of i there is a change in cutoff[i],
and what that change is: it turns out that each cutoff element is
either unchanged, or else toggles both a 1 bit and a 0 bit (leaving
the total bit count of the cutoff element unchanged.)

We refer to the initial age of the triggering page as "old", and its
final age as "new". Let min=min(old,new), and let max=max(old,new).

cutoff[i] is unchanged when:
  i <= min
because for every page p which is permuted, age(page p) >= min >= i
so the page is Available both before and after the permutation.

cutoff[i] is unchanged when:
  i > max
because for every page4 p which is permuted, age(page p) <= max < i
so the page is Unavailable both before and after the permutation.

So cutoff[i] changes only when min < i <= max.

DURING A PROMOTION, which bits change in these sets?

** The triggering page (whose initial age is "old" and whose final age
is "new") toggles from 0 to 1 at these cutoff levels, because:
It's a promotion, so: old > new, so max=old and min=new, so:
  before promotion, age(page) = old = max >= i, so page Available (0);
  after promotion, age(page) = new = min < i, so page Unavailable (1).

All other pages which permute have their ages increase by 1. So:

** The page whose initial age is i-1, and whose final age is i, always
toggles from 1 to 0 at these cutoff levels, because:
  before promotion, age(page) = i-1 < i, so page Unavailable (1);
  after promotion, age(page) = i >= i, so page Available (0);

All other pages whose ages are permuted do not have their availability
changed. Those (if any) whose initial ages are between i and old-1,
inclusive, and whose final ages are between i+1 and old, are Available
both before and after the promotion. Those (if any) whose initial ages
are between new and i-2, inclusive, and whose final ages are between
new+1 and i-1, are Unavailable both before and after the promotion.

DURING A DEMOTION: Since this is just the inverse of a promotion,
it follows that the triggering page (whose age goes from old to new)
toggles from 1 to 0, and that the page whose age goes from i to i-1
toggles from 0 to 1.
*)
PROCEDURE ToggleCutoff( whichCutoffAge, bitToSet, bitToClear : CARDINAL);
BEGIN
  IF whichCutoffAge <= LastCutoffIndex THEN
    WITH AgingCutoffs[whichCutoffAge] DO
      ASSERT( NOT (bitToSet IN cutoffSet), "TGCO1");
      ASSERT( bitToClear IN cutoffSet, "TGCO2");
      INCL(cutoffSet, bitToSet);
      EXCL(cutoffSet, bitToClear);
    END;
  END;
END ToggleCutoff;

PROCEDURE SetPageToAge( ipage2, iage2 : CARDINAL  );
BEGIN
  PageForAge[iage2] := ipage2;
  PageDescriptor[ipage2].PGDSC.age := iage2;
END SetPageToAge;

PROCEDURE PromotePageToYoungest( ppage : CARDINAL );
  (* and adjust all other page ages correspondingly *)
  CONST
    YoungestAge = 0;
  VAR
    iage, pageForIageM1 : CARDINAL;
BEGIN
  (* permute the ages, and toggle bits in cutoff[i] for
   min < i <= max, i in descending order: oldage down to newage+1: *)
  FOR iage := PageDescriptor[ppage].PGDSC.age TO YoungestAge+1 BY -1 DO
    pageForIageM1 := PageForAge[iage-1];
    SetPageToAge( pageForIageM1, iage);
    ToggleCutoff(iage, ppage, pageForIageM1);
  END;
  SetPageToAge(ppage, YoungestAge);
END PromotePageToYoungest;

PROCEDURE DemotePageToAge( ppage, newage : CARDINAL );
  (* and adjust all other page ages correspondingly *)
  VAR
    iage, pageForIage : CARDINAL;
BEGIN
  (* permute the ages, and toggle bits in cutoff[i] for
   min < i <= max, i in ascending order: oldage+1 to newage: *)
  FOR iage := PageDescriptor[ppage].PGDSC.age+1 TO newage DO
    pageForIage := PageForAge[iage];
    SetPageToAge(pageForIage, iage-1);
    ToggleCutoff(iage, pageForIage, ppage);
  END;
  SetPageToAge(ppage, newage);
END DemotePageToAge;

PROCEDURE DemotePageToOldest( ppage : CARDINAL );
BEGIN
  DemotePageToAge(ppage, AgeOldest);
END DemotePageToOldest;


PROCEDURE RecordPageLocks
  ( firstPage : CARDINAL;
    nPages : CARDINAL;
    size : CARDINAL; (** size=0 if just relocking a still-cached block *)
    cacheID : TCacheID;  (* only used if size # 0 *)
    VAR prevBlkInPage : TCacheID (* out: only used if size # 0 *)
  );
(* Only affects PGDSC, not BLDSC, except for output param prevBlkInPage
   which links the block into the block list for the page. *)
  VAR
    ipage, remainingSize, sizeInPage : CARDINAL;
BEGIN
  remainingSize := size;
  FOR ipage := firstPage TO firstPage + nPages - 1 DO
    WITH PageDescriptor[ipage] DO (* abbreviated PGDSC *)
      IF PGDSC.lockCount = 0 THEN
        INC(NPagesLocked);
      END;
      INC(PGDSC.lockCount);
      IF size # 0 THEN
        sizeInPage := Numbers.Min(remainingSize, PageSize);
        DEC(remainingSize, sizeInPage);
        INC(PGDSC.bytesUsed, sizeInPage);
        (* assert that multipage blocks, are always the first block
           in the list for each page they occupy: *)
        ASSERT( (nPages=1) OR (PGDSC.finalBlkInPage=BadCacheID), "RCPL1");
        prevBlkInPage := PGDSC.finalBlkInPage;
        PGDSC.finalBlkInPage := cacheID;
      END;
      PromotePageToYoungest(ipage);
    END; (* with *)
  END; (* for each page used by this block *)
  ASSERT(remainingSize = 0, "RCPL2");
END RecordPageLocks;


PROCEDURE RecordPageUnlocks
  ( firstPage : CARDINAL;
    nPages : CARDINAL
  );
(* Only affects PGDSC, not BLDSC *)
  VAR
    ipage : CARDINAL;
BEGIN
  FOR ipage := firstPage TO firstPage + nPages - 1 DO
    WITH PageDescriptor[ipage] DO (* abbreviated PGDSC *)
      DEC(PGDSC.lockCount);
      IF PGDSC.lockCount = 0 THEN
        DEC(NPagesLocked);
        (* block remains in cache so free space is not affected *)
        ASSERT(PGDSC.age <= NPagesLocked, "RCPGU");
  (****
        DiagLog.MsgCard("; Rec UL page= ", ipage);
        DiagLog.MsgCard(", age= ", PGDSC.age);
        DiagLog.MsgCardEOL(", NPgLocked= ", NPagesLocked);
  ****)
        IF PGDSC.age < NPagesLocked THEN
          DemotePageToAge( ipage, NPagesLocked);
  (****
          DiagLog.MsgCard("age 0 pg= ", PageForAge[0]);
          DiagLog.MsgCard(",age 1 pg= ", PageForAge[1]);
          DiagLog.MsgCardEOL(",age 2 pg= ", PageForAge[2]);
  ****)
        END;
      END;
    END; (* with *)
  END; (* for *)
END RecordPageUnlocks;


PROCEDURE CallWriteBack( iblock : TCacheID; writeBack : BOOLEAN );
  (* Allows client to write data from cache back to source if desired.
     Also serves to notify client that this data is no longer cached, so
     client should associated sourceID with BadCacheID rather than
     existing cacheID. See proc LockBlock.
  *)
BEGIN
  WITH pBlockDescriptor^[iblock] DO
    IF writeBack THEN
(****
      DiagLog.MsgCard("  WB src= ", BLDSC.sourceID);
      DiagLog.MsgCard(", blk= ", iblock);
      DiagLog.MsgCard(", cad= ", BLDSC.cacheAddress);
      DiagLog.MsgCardEOL(", siz= ", BLDSC.size);
****)
      WriteBackProc( BLDSC.cacheAddress, BLDSC.sourceID, iblock, BLDSC.size);
    END;
    BLDSC.status := BSUnmapped;
    INC(NUnmappedBlocks);
    IF RecentlyUnlockedBlk = iblock THEN
      RecentlyUnlockedBlk := BadCacheID;
    END;
  END;
END CallWriteBack;

PROCEDURE AssertPage( ipage2 : CARDINAL );
  (* thoroughly checks the head of the block list in this page *)
  VAR
    startOfPage, startAddr, testAddr : TCacheAddress;
BEGIN
  WITH PageDescriptor[ipage2] DO
    IF PGDSC.finalBlkInPage = BadCacheID THEN
      ASSERT(PGDSC.bytesUsed = 0, "ASSP1");
    ELSE
      WITH pBlockDescriptor^[PGDSC.finalBlkInPage] DO
        startOfPage := ipage2*PageSize;
        startAddr := BLDSC.cacheAddress;
        IF BLDSC.size <= PageSize THEN
          ASSERT( startAddr >= startOfPage, "ASSP2");
          DEC(startAddr, startOfPage);
          ASSERT( PGDSC.bytesUsed >= BLDSC.size, "ASSP3");
          ASSERT( startAddr = PGDSC.bytesUsed - BLDSC.size, "ASSP4");
          IF BLDSC.prevBlkInPage = BadCacheID THEN
            ASSERT(startAddr = 0, "ASSP5");
          ELSE
            WITH pBlockDescriptor^[BLDSC.prevBlkInPage].BLDSC DO
              testAddr := cacheAddress + size;  (* for assertion only *)
            END;
            ASSERT( BLDSC.cacheAddress = testAddr, "ASSP6");
          END;
        ELSE  (* big block *)
          ASSERT( (startAddr MOD PageSize = 0) AND
                  (startAddr <= startOfPage) AND
                  (VAL(LONGINT,startAddr) + VAL(LONGINT,BLDSC.size) >
                   VAL(LONGINT,startOfPage)), "ASSP7");
          ASSERT( BLDSC.prevBlkInPage = BadCacheID, "ASSP8");
        END;
      END;
    END;
  END;
END AssertPage;


PROCEDURE UnmapBlock( iblock : TCacheID; writeBack : BOOLEAN );
(* only called when block status is BSUnlocked or BSLocked (with force)
   Never leaves an unmapped block at the end of a page or following another
   unmapped block (in these cases, the block is freed.)
 *)
  VAR
    ipage : CARDINAL;
    prevSize : TBlockSize;
    prevBlock : TCacheID;

  PROCEDURE FreeBlock( iblock2 : TCacheID );
  BEGIN
    WITH pBlockDescriptor^[iblock2] DO
      ASSERT(BLDSC.status = BSUnmapped, "FRBL1");
      BLDSC.status := BSFree;
      DEC(NUnmappedBlocks);
      (* put this block at the head of the linked list of free blocks *)
      BLDSC.nextFreeDescriptor := FirstFreeBlockNdx;
      FirstFreeBlockNdx := iblock2;
      DEC(NBlocks);
    END;
  END FreeBlock;

  PROCEDURE FreeFinalBlockInPage( iblock2 : TCacheID );
  BEGIN
    WITH PageDescriptor[ipage] DO
      WITH pBlockDescriptor^[iblock2] DO
        PGDSC.finalBlkInPage := BLDSC.prevBlkInPage;
        DEC(PGDSC.bytesUsed, BLDSC.size);
        DEC(TotalBytesUsed, BLDSC.size);
      END;
    END;
    FreeBlock(iblock2);
  END FreeFinalBlockInPage;

  PROCEDURE PreviousBlockIsUnmapped() : BOOLEAN;
  BEGIN
    RETURN (prevBlock # BadCacheID) AND
           (pBlockDescriptor^[prevBlock].BLDSC.status = BSUnmapped);
  END PreviousBlockIsUnmapped;

BEGIN (* UnmapBlock *)
  ASSERT(iblock # BadCacheID, "UNMP1");
  WITH pBlockDescriptor^[iblock] DO
    ASSERT(BLDSC.status # BSFree, "UNMP2");
    ipage := BLDSC.cacheAddress DIV PageSize;
    IF BLDSC.status > BSUnmapped THEN
      CallWriteBack( iblock, writeBack); (* also sets status to BSUnmapped *)
    END;
    LOOP (* through all pages containing this block *)
      WITH PageDescriptor[ipage] DO
        prevBlock := BLDSC.prevBlkInPage;
        IF iblock = PGDSC.finalBlkInPage THEN
          IF BLDSC.size <= PageSize THEN
            (** CASE 1 - block is in one piece, at the end of this page *)
            FreeFinalBlockInPage(iblock);
            IF PreviousBlockIsUnmapped() THEN
              FreeFinalBlockInPage( prevBlock);
            END;
            IF PGDSC.bytesUsed = 0 THEN
              ASSERT(PGDSC.finalBlkInPage = BadCacheID, "UNMP3");
              DemotePageToOldest(ipage);
            END;
            EXIT;
          ELSE
            (** CASE 2 - this piece of block fills this page; block *)
            (* extends into next page, so shrink, not remove it *)
            DEC(BLDSC.size, PageSize);
            DEC(TotalBytesUsed, PageSize);
            INC(BLDSC.cacheAddress, PageSize);
            ASSERT(BLDSC.prevBlkInPage = BadCacheID, "UNMP4");
            PGDSC.bytesUsed := 0;
            PGDSC.finalBlkInPage := BadCacheID;
            DemotePageToOldest(ipage); (**** is this redundant? *)
          END; (* if *)
        (** CASES 3 & 4 - block is in 1 piece, followed by other data *)
        (*   so block is unmapped but can not be freed yet *)
        ELSIF PreviousBlockIsUnmapped() THEN
          (* CASE 3 - block follows other unmapped data - join them *)
          prevSize := pBlockDescriptor^[prevBlock].BLDSC.size;
          INC(BLDSC.size, prevSize);
          DEC(BLDSC.cacheAddress, prevSize);
          ASSERT( BLDSC.cacheAddress =
                  pBlockDescriptor^[prevBlock].BLDSC.cacheAddress,
                  "UNMP5");
          BLDSC.prevBlkInPage :=
            pBlockDescriptor^[prevBlock].BLDSC.prevBlkInPage;
          FreeBlock(prevBlock);
          (**** We should loop because we could have multiple unmapped -
            *** or else doubly link the list so we could avoid such.
           *)
          EXIT; (* since this block piece is small, this is last page *)
        ELSE
          (* CASE 4 - unmapped block is isolated - do nothing with it *)
          EXIT;
        END; (* if final block in page... elsif... *)
      END; (* with *)
      AssertPage(ipage);
      INC(ipage);
    END; (* loop *)
    AssertPage(ipage);
  END; (* with *)
END UnmapBlock;


TYPE
  TForceUnlock = (NoForceUnlock, ForceUnlock);

PROCEDURE ClearPages( firstPage, nPages : CARDINAL; force : TForceUnlock );
  (* lockcount for each page must already be zero, or force=ForceUnlock.
    May clear additional pages if a long cleared block extends into them.
    Also updates ages (demotes) these pages.
  *)
  VAR
    ipage, iblock : CARDINAL;
BEGIN
  FOR ipage := firstPage  TO firstPage + nPages-1 DO
    WITH PageDescriptor[ipage] DO
      IF PGDSC.lockCount # 0 THEN
        ASSERT(force=ForceUnlock, "CLPG1");
        PGDSC.lockCount := 0; (* ok, ForceUnlock as requested *)
        DEC(NPagesLocked);
      END;
      WHILE PGDSC.bytesUsed > 0 DO
        iblock := PGDSC.finalBlkInPage;
        UnmapBlock(iblock, TRUE);
      END;
    END; (* with PageDescriptor *)
  END; (* for *)
END ClearPages;


PROCEDURE FreeAnOldBlock;
  (* somewhat arbitrary: frees the newest block (easiest to find)
   in the oldest possible page
   October 3, 2007 - changes to work around PMI's tendency to use recently
   unlocked (fragile) blocks.
   * Don't free the block which was most recently unlocked.
   * If encounter locked (or recently unlocked) block, look underneath it
   rather than abandoning the page that contains it.
   * Only free one block, not all possible in one page **** is this wise?
     (this is an attempted performance tweak, not part of the PMI workaround
   *)
  VAR
    iage : CARDINAL;
    iblock, nextBlock, unMappedAbove : TCacheID;
BEGIN
  DiagLog.EOL;
  DiagLog.MsgCardEOL("Force free block. NUnmapped = ", NUnmappedBlocks);
  INC(NForceFreeBlocks);
  FOR iage := AgeOldest TO 0 BY -1 DO
    unMappedAbove := BadCacheID;
    iblock := PageDescriptor[PageForAge[iage]].PGDSC.finalBlkInPage;
    LOOP (* blocks within this page *)
      IF iblock = BadCacheID THEN
        EXIT; (* nothing more in this page; go on to next page *)
      END;
      WITH pBlockDescriptor^[iblock] DO
        IF (iblock = RecentlyUnlockedBlk) OR (BLDSC.status = BSLocked) THEN
          (* cannot free it and won't be able to combine it with blk below *)
          unMappedAbove := BadCacheID;
        ELSE
          UnmapBlock(iblock, TRUE);
          IF unMappedAbove # BadCacheID THEN
            UnmapBlock(unMappedAbove, TRUE); (* try to combine with blk above *)
          END;
          IF NBlocks < HiBlockNdx THEN
            RETURN;  (* success *)
          END;
          (* can't free this blk yet, but remember it so we can try to
             combine it with the blk below which we will try to free next: *)
          unMappedAbove := iblock;
        END; (* if *)
        iblock := BLDSC.prevBlkInPage;
      END; (* with *)
    END; (* loop *)
  END; (* for *)
  ASSERT(FALSE,"FROB");
END FreeAnOldBlock;


PROCEDURE LockBlock
  ( sourceID        : TSourceID;  (* client module refers to block with this. *)
    size            : TBlockSize;
    VAR cacheID     : TCacheID;  (* in/out - may suggest existing cache spot,
                                    returns actual cache spot. *)
    VAR cacheAddress: TCacheAddress (* returns location of block in cache *)
  )                 : BOOLEAN; (* success/failure *)
  (* A locked block can not be removed from the cache until it is unlocked.
     This proc does not read from source to cache; the caller
     must do so after return, if desired.

     Client is responsible to associate each sourceID with a cacheID.
     Initially a source's cacheID is BadCacheID, and this proc's call
     will reflect that. Then when the block is locked, this proc will
     return a valid cacheID which the client will use in calling other
     procs, as well as in future calls to this proc. The cacheID is
     not changed just from unlocking a block.

     However if the data is removed from the cache (aging or deallocation)
     then WriteBackProc will be called, to which the client must respond
     by (in part) resetting the source's associated cacheID to BadCacheID.
     See proc CallWriteBack.
   *)
  VAR
    nPagesInBlock : CARDINAL;
    pageNumInCache, offsetInPage : CARDINAL;
    dummyCacheID : TCacheID;
    testAddr : TCacheAddress;
BEGIN (* LockBlock *)
(****
  DiagLog.EOL;
  DiagLog.MsgCard("LK src= ", sourceID);
  DiagLog.MsgCard(", blk= ", cacheID);
  DiagLog.MsgCardEOL(", siz= ", size);
  testSourceID := sourceID;
****)
  ASSERT(NOT ODD(size), "LKBL5");
  nPagesInBlock := CalcPageCountGivenSize(size);
  (* If block already in cache then lock and return it. *)
  IF cacheID # BadCacheID THEN
    ASSERT(cacheID <= HiBlockNdx, "LKBL0");
    WITH pBlockDescriptor^[cacheID] DO
      ASSERT( (BLDSC.status = BSUnlocked), "LKBL1a");
    (* check that the client's cacheID indexes the correct data: *)
      ASSERT( (BLDSC.size = size) AND
              (BLDSC.sourceID = sourceID), "LKBL1b");
      cacheAddress := BLDSC.cacheAddress;
      pageNumInCache := cacheAddress DIV PageSize;
      BLDSC.status := BSLocked;
      RecordPageLocks(pageNumInCache, nPagesInBlock, 0,
                      BadCacheID, dummyCacheID);
          (* size 0 so no new space will be taken; final 2 params ignored. *)
      RETURN TRUE;
    END; (* with *)
  END; (* if *)
  IF NBlocks = HiBlockNdx THEN
    FreeAnOldBlock;
  END;
  IF NOT FindGoodFitForBlock( size, pageNumInCache, offsetInPage) THEN
    RETURN FALSE;
  END;
  IF offsetInPage=0 THEN (* does nothing to pages that are already clear *)
    ClearPages(pageNumInCache, nPagesInBlock, NoForceUnlock);
  END;
  (* Ensure that a free block descriptor exists: *)
  cacheAddress := pageNumInCache*PageSize + offsetInPage;
  cacheID := FirstFreeBlockNdx;
  WITH pBlockDescriptor^[cacheID] DO
    ASSERT(BLDSC.status = BSFree, "LKBL2");
    RecordPageLocks(pageNumInCache, nPagesInBlock, size,
                    cacheID, BLDSC.prevBlkInPage);
    FirstFreeBlockNdx := BLDSC.nextFreeDescriptor;
    BLDSC.status := BSLocked;
    BLDSC.sourceID := sourceID;
    BLDSC.cacheAddress := cacheAddress;
    BLDSC.size := size;
    AssertPage(pageNumInCache);
    ASSERT( (offsetInPage=0) OR (BLDSC.prevBlkInPage # BadCacheID), "LKBL3");
    IF offsetInPage # 0 THEN
      WITH pBlockDescriptor^[BLDSC.prevBlkInPage].BLDSC DO
        testAddr := cacheAddress + size;  (* for assertion only *)
      END;
      ASSERT( BLDSC.cacheAddress = testAddr, "LKBL4");
    END;
  END; (* with *)
  INC(NBlocks);
  IF NBlocks > MaxNBlocks THEN
    MaxNBlocks := NBlocks;
  END;
  INC(TotalBytesUsed, size);
  IF TotalBytesUsed > MaxTotalBytesUsed  THEN
    MaxTotalBytesUsed := TotalBytesUsed;
  END;
  RETURN TRUE;
END LockBlock;


PROCEDURE UnlockBlock
  ( cacheID         : TCacheID;
    sourceID        : TSourceID;
    size            : TBlockSize;
    faultTolerant   : BOOLEAN
  );
  (* Notify that this block can be removed from the cache if necessary.
     sourceID and size are redundant but provide a validity check.
     faultTolerant can be true when called during termination so we don't get
     distracted/confused by secondary errors.
  *)
BEGIN
(****
  DiagLog.MsgCard("UL src= ", sourceID);
  DiagLog.MsgCard(", blk= ", cacheID);
  DiagLog.MsgCard(", siz= ", size);
****)
  IF (cacheID = BadCacheID) OR (cacheID > HiBlockNdx) THEN
    ASSERT(faultTolerant, "ULBL1");
    RETURN;
  END;
  WITH pBlockDescriptor^[cacheID] DO
    ASSERT( (BLDSC.sourceID = sourceID) AND (BLDSC.size = size), "ULBL2");
    IF BLDSC.status # BSLocked THEN
      IF faultTolerant THEN
        RETURN;
      END;
      ASSERT( FALSE, "ULBL3");
    END;
    BLDSC.status := BSUnlocked;
    RecordPageUnlocks( BLDSC.cacheAddress DIV PageSize,
                       CalcPageCountGivenSize(BLDSC.size));
    RecentlyUnlockedBlk := cacheID;
  END; (* with *)
END UnlockBlock;


PROCEDURE RemoveBlockFromCache
  ( cacheID         : TCacheID;
    sourceID        : TSourceID;
    size            : TBlockSize;
    writeBack       : BOOLEAN
  );
  (* This block is no longer cachable.
     sourceID and size are redundant but provide a validity check.
     writeBack is true if block should be written back from cache to source.
  *)
  (* The space is no longer claimed by the block but only the parts
     that are alone in a page will be fully freed. If part of this block
     is sharing a page, it will have status BSUnmapped (available
     for remapping but not yet freed.)
   *)
BEGIN
(****
  DiagLog.MsgCard("RM src= ", sourceID);
  DiagLog.MsgCard(", blk= ", cacheID);
  DiagLog.MsgCard(", siz= ", size);
****)
  IF cacheID # BadCacheID THEN
    ASSERT(cacheID <= HiBlockNdx, "RBFC1");
    WITH pBlockDescriptor^[cacheID] DO
      (* the following assertions should not be removed because they
         check not only internal logic but also the client module's. *)
      ASSERT( (BLDSC.sourceID = sourceID) AND (BLDSC.size = size), "RBFC1");
      IF BLDSC.status = BSUnlocked THEN
        UnmapBlock(cacheID, writeBack);
      ELSE
        ASSERT( BLDSC.status = BSUnmapped, "RBFC2");
      END;
    END; (* with *)
  END;
END RemoveBlockFromCache;


PROCEDURE Reset() : BOOLEAN;
  (* Empty the cache, rewriting blocks as needed.
     If any blocks are locked then returns false and does nothing.
   *)
BEGIN
  (**** DumpLookupTable; ( **** TESTING *)
  IF NPagesLocked # 0 THEN
    RETURN FALSE;
  END;
  ClearPages(0, NPages, NoForceUnlock); (* faster to walk block list once,
                                         but probably irrelevant *)
  ReInitCache;
  RETURN TRUE;
END Reset;

PROCEDURE ForceReset;
  (* even if some blocks are locked *)
BEGIN
  ClearPages(0, NPages, ForceUnlock);
  ReInitCache;
END ForceReset;

PROCEDURE MemStats;
  (* show memory stats if enabled *)
BEGIN
  InitLogitech.LongMessage("Max Cache Blocks: ", VAL(LONGINT, MaxNBlocks));
  InitLogitech.LongMessage("Max Cache Bytes : ", MaxTotalBytesUsed);
  InitLogitech.LongMessage("Force Free Blks : ", NForceFreeBlocks);
END MemStats;



BEGIN
  HiBlockNdx := 0;  (* not yet initialized *)
  MaxNBlocks := 0;
  MaxTotalBytesUsed := 0L;
  NForceFreeBlocks := 0L;
END MemCache.
(* CRC = 18174;108 08 02 17 32 12 *)
