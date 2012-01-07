IMPLEMENTATION MODULE EMS;
(*
 *  EmsStorage
 *  Release 1.1
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *  Subsequently modified enormously by Jonathan March, Delta Software:

 October 7, 1990 - JDM. Fix old bug that has been crashing programs for
 years. Repertoire frequently counts on being able to have 2 EMS pointers
 valid at once. However MapSingle, below, failed to properly update the
 CurrentMap array, so that the "least-recently" used purging wasn't working,
 so that at times the second page would supplant the first, unnecessarily,
 making the first pointer invalid.

 The other problem was that if a 2-page map followed a 1-page map to frame 1
 (the second frame) then it would also supplant it. This was in ReadWrite.

 December 2-3, 1990 - JDM. Simplify UnDupMap; no logical difference, though.

 Also: Widespread changes to permit 2 simultaneous locks, as long as
 neither one occupies more than 2 pages (to ensure this, user max size
 for each such lock must be 16K; single locks still may be larger.)

 Consider the problem of aging when 2 simulataneous locks are in use.
 Suppose there is no lock, then a lock, A is placed. Then A will be the
 youngest, already; no change needed. Now any read/write/scan operation
 can only be with that handle (this is a restriction which limits
 functionality some, but worth it for now.) So we won't update the aging
 table at all if there was already a lock.

 Now suppose another lock, B, is placed. We still don't update the aging
 table. The critical time comes if we unlock A before B.
 At this point, B must be rejuvenated, so it will have juniority and
 be preserved when lock C is made.

 These changes are not specifically marked, but they are at all the locations
 containing the string "Lock".

  August 21, 1991 - when tiny ( < 10 bytes) EMS allocation request,
    just give it DOS memory. This is an experiment; the idea is to
    avoid fragmentation of EMS memory, and speed things up a little.
  August 23, 1991 - fix bug in ReadWrite: should not call UnDupMap if
    the original PagesNeeded was 5 or more (i.e. for Read or Write operations).
    To fix this, introduce new variable "multiplePasses".

    Also, change HandSetSize from 64 to 512. So each HandleArray will
    now occupy c. 3K, instead of 384 bytes. On the upside, there will
    now typically just be 1 or 2 handle arrays to cycle through, instead
    of (in large app) 6-15 arrays. This will only be undesirable in an
    application which uses EMS, but has relatively few EMS allocations,
    and is tight on DOS memory.

    A different system might be preferable, in which the array is recopied
    into a larger array when need be. Would take a little longer as it
    grew, but quickest in other ops, and most careful with space.


  General info about handles:
    An EMS handle may just be a standard 2 word address, in which case it
    is not in EMS.
    Otherwise, (in EMS), the high word is F000, and the low word is
      (see proc GoToHand):   ptrndx * HandSetSize  + aryndx.
      where ptrndx is an index into a list of handle arrays (more below)
      and aryndx is the index within the specified array.
    The list of handle arrays is entered through the array whose index is
      CurHandPtr, i.e. the array most recently accessed.
      The starting value of CurHandPtr is 0, for the original array.
    This list can grow (arrays can be added to its head by NewHandlePtr)
    but it cannot shrink except when FreeEMS frees all EMS in use.

  December 9, 1992 - jdm - keep memory allocation statistics.

  December 11, 1992 - testing only. Put a tag on the end of each allocation,
    and test it for corruption.
  December 14, 1992 - fix bug in testing code! In PackFreeList, change calls
    to EMSRead and EMSWrite to calls to ReadWrite, to avoid the offset
    adjustment of the test code. Also include offset adjustment in ScanEMS,
    just in case, even though it is not used.
  January 14, 1993 - revert to 12/9/92 version (pre-test code version).
  October 18, 1993 - streamline statistics output if no leak.
  December 4, 1993 - jdm: new proc EMSUnLockAll to avoid lock errors when
    aborting (too many handles locked).
  December 4, 1993 - add Aborting switch to avoid new lock errors when
    aborting (not enough handles locked!)
  November 15, 1994 - don't even pretend to lock DOS memory; this permits
    Lock/Unlock commands to work on DOS memory (i.e. no effect) even when
    2 locks or a big lock are already in effect.
    Also, for neatness/performance, replace LowLevel.AddAddr and
    LowLevel.IncAddr by direct operations.
  January 3, 1995 - jdm: new proc PackEMS (extract PackFreeList from
    proc FindFreeBlock). NotifyPack only called when packing is requested
    automatically, not when PackEMS called by client. Also don't permit
    packing when AHandleLocked.
  January 3, 1995 - default NotifyPack (proc DontNotify) now returns
    false (don't pack) instead of true.
  February 1, 1995 - add proc IsLockable. Fix bug in PackEMS: needs
    to check whether EMS is in use before accessing FreeList.
  February 2, 1995 - Add proc IsGreedy.
  July 9, 1999 - fix longstanding bug: if DOS memory not available for a new
    handle array, crashes rather than returning gracefully. (Especially likely
    if lots of small EMS allocations, which actually use DOS instead of EMS.)
    To do this, make NewHandlePtr and GetNewHandle return boolean.
  July 10, 1999 - Wanted to be able to free large handle arrays when they are
    excessive in size, but decided it wasn't worth it, abandoned revisions in
    progress, reverting to July 9 version.
  August 22-September 19, 2007 - converting from EMSPrims to XMS because
    EMS is no longer consistently supported (e.g. in MS Virtual PC with
    file sharing, and apparently via MS's CONFIG.NT EMM command on Intel
    Core Duo processors.) XMS memory model is different than EMS - all
    memory gets copied back and forth between XMS and DOS memory rather
    than hardware-mapped into a page frame, so will be considerably
    slower. No idea how much problem this will be in performance.

    For plug compatibility with former module (PASS PLUS expects to be
    able to lock 2 blocks of up to 32 KB each, or 1 block even larger), we
    still use a 64 KB frame.

    **** At least initially, this frame is in DOS lower memory (modules
    *** XMSFrame and XMSFram2) rather than in upper memory (like the EMS
    *** page frame), which will make a significant hit on DOS memory. May
    *** require moving additional arrays from DOS to XMS.

    These changes are accompanied by a major refactoring of this module:
    * Obviously, obsolescence of EMPrims.MOD.
    * XMS.MOD: XMS API interface.
    * MemCache.MOD: Decisions about cache (page frame) layout.
      (note the actual copying of data between XMS and cache is done
      here in EMS.MOD (via calls to XMS.MOD), following MemCache's layout.
      See note below about performance improvements in MemCache.
    * EMSFreeList.MOD: Maintenance of the list of free space in XMS.
    * EMS.DEF: Outright removal or non-export of various unused procs.
    * Change type XMSOffset from page:byte to LONGINT, reflecting the
      change from paged EMS to unpaged XMS.

    The module now supports an arbitrary number of locks (limited mostly
    by frame size), but for now Pass Plus does not make use of this.

    We attempt to offset the performance hit (from copying back and forth
    between XMS and the Frame) by only writing back to XMS when necessary.
    We do this by the following enhancements in MemCache.MOD:
    - only writing a block back to XMS when it is about to be removed
      from the cache (in general, not after an unlock).
    - packing the frame much more efficiently so that many more blocks
      can be retained in cache simultaneously.
    - exporting new proc DoNotCopyDataUnlocked
      to let the client program limit the amount of copying required.
    - Likewise, do not copy from XMS during Lock immediately after Alloc.

    To speed cache access, though at considerable memory cost, we add
    cacheID field to HandleRec

  October 4-6, 2007 - add param writeBack to calls to MemCache.RemoveBlockFromCache
    (to avoid unnecessary writeback when deallocating a handle.)
    Increase EMSMinAllocSize from 12 to 21 because EXMS overhead in DOS
    is 8 bytes per handle plus 10 bytes per cached handle.
    Remove some debug trace code.
    Include MemCache and XMS stats.
  November 9, 2007 - removing test code, notably CheckMem, which made
    a huge performance hit.
  August 2, 2008 - DiagLog2 is now part of DiagLog.

    *** RemoveBlockFromCache should only be for deallocating.
    *** EMSRead should be smarter -- if a block is cached, copy it from
    *** the cache (and leave it there); otherwise copy directly from XMS.
    *** (note September 18, 2007)

    **** Need to coordinate MemStats so they can also go in DiagLog
    ***  (currently run after DiagLog closes.)

    **** would like to re-enable proc DoNotCopyDataUnLocked for slight
    *** performance gain, but maybe not worth it.
 *)

IMPORT SYSTEM;
IMPORT Numbers;
IMPORT InitLogitech, ErrorManager, LowLevel, VStorage;
IMPORT DiagLog;
IMPORT XMS, XMSFrame, XMSFram2, EMSFreeList, MemCache;
IMPORT PassError;

(*IMPORT MemCheck, TESTER, DebugTimer;*)

CONST
  XMSHalfFrame = 8000H;
  HandSetSize = 512;
  BadEMSHandle = 0;
  BadXMSAddr = -1L;

TYPE
  EMSHandle = CARDINAL;
  XMSOffset = EMSFreeList.MemStoreOffset;
  HandleRec =
    RECORD HAR: RECORD
      offset : XMSOffset;
      size : CARDINAL;
      cacheID : INTEGER; (* if negative, need not write back to source
                            when evicted from cache. *)
    END; END;
  HandleArray = ARRAY [1..HandSetSize] OF HandleRec;
  HandPtr = POINTER TO HandRec;
  HandRec =
    RECORD HLR: RECORD
      hands : HandleArray;
      next, prev : HandPtr
      (* ; handlecount : CARDINAL; *)
    END; END;

VAR
  (**
  unlockTimer,
  lockTimer,
  packTimer,
  allocTimer,
  deallocTimer,
  readTimer,
  writeTimer
              : DebugTimer.TTimer;
  **)

  CurHandPtr : CARDINAL;
  (* Current position of HandleList pointer in linked list *)
  HandleList : HandPtr;
  (* Pointer to array of addresses and sizes for handles passed
     out to users of this module.  HandleList = NIL until
     EMSAlloc, EMSAvailable, or EMSAvail has been called. *)
  LastFreeHandle : EMSHandle;
  (* last handle freed or used = starting spot to look for a
     free handle in the HandleList *)
  XMSBaseHandle : XMS.XMSHandle;   (* XMS handle used for all mapping in this module *)
  EMSframe : SYSTEM.ADDRESS;
  (* starting address in DOS memory where EMS memory is mapped *)
  EMSExists, EmsNowInUse : BOOLEAN;
  (* TRUE if EMS is installed *)
  (* TRUE if EMS is installed AND the calling program has not
     indicated EMS is not to be used *)
  Aborting : BOOLEAN;      (* true after call to EMSUnLockAll. *)
  CopyBlockBackToXMSWhenLeavingCache : BOOLEAN; (* FALSE only between
                            calls to DoNotCopyDataUnLocked & EMSUnLock *)
  NewHandleWithUndefinedContents : EMSHandle; (* avoid unneeded copying
                                               from XMS to cache *)
  temporaryLock : VStorage.MemHandle;

VAR
  nAllocs, nDeallocs, allocedNow, highWater : LONGINT;
  XMSCopyCnt, XMSCopySiz, XMSWriteCnt, XMSWriteSiz, XMSReadCnt, XMSReadSiz : LONGINT;

CONST
  EMSMinAllocSize=21;

PROCEDURE Fatal( str : ARRAY OF CHAR );
  CONST intro = "XMS use error: ";
BEGIN
  DiagLog.Strong2(intro, str);
  PassError.FatalError2(intro, str);
END Fatal;

PROCEDURE ASSERT( good : BOOLEAN; str : ARRAY OF CHAR );
BEGIN
  IF NOT good THEN
    Fatal( str);
  END;
END ASSERT;

PROCEDURE RoundMemSize( VAR asize : CARDINAL );
BEGIN
  IF asize >= EMSMinAllocSize THEN
    asize := ((asize+3) DIV 4) * 4;
  END;
END RoundMemSize;


PROCEDURE MemAvail(within : CARDINAL) : CARDINAL;
  VAR
    lasttry, lowtry, try : CARDINAL;
BEGIN
  lasttry := 65535;
  try := 65535;
  lowtry := 0;
  LOOP
    WHILE (NOT VStorage.DosAvail(try)) AND (try>16) DO
      lasttry := try;
      try := lowtry+(try-lowtry) DIV 2;
    END;
    IF ((lasttry-try)>within) AND (try>16) THEN
      lowtry := try;
      try := try+(lasttry-try) DIV 2;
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

PROCEDURE InitHandleArray(VAR handles : HandleArray);
  VAR
    i : CARDINAL;
BEGIN
  FOR i := 1 TO HandSetSize DO
    handles[i].HAR.offset := BadXMSAddr;
  END;
END InitHandleArray;


PROCEDURE NewHandlePtr(VAR thehandles : HandPtr; theprev : HandPtr) : BOOLEAN;
(* inserts a new handle array in the handle list *)
BEGIN
  IF NOT VStorage.DosAvail(SYSTEM.SIZE(thehandles^)) THEN
    RETURN FALSE;
  END;
  VStorage.DosAlloc(thehandles, SYSTEM.SIZE(thehandles^));
  WITH thehandles^ DO
    HLR.next := NIL;
    HLR.prev := theprev;
    InitHandleArray(HLR.hands);
  END;
  RETURN TRUE;
END NewHandlePtr;


PROCEDURE XMSAvailKB() : CARDINAL;
  VAR
    maxAvail, totAvail : CARDINAL; (* in KB *)
BEGIN
 XMS.Check( maxAvail, totAvail); (* totAvail is not used *)
 RETURN maxAvail;
END XMSAvailKB;


PROCEDURE InitEMS();
(* allocate the EMS memory this system will use *)
  VAR
    KBToUse : CARDINAL;
BEGIN
(*  DiagLog.MsgAddrEOL("frame addr= ", EMSframe);*)
  (**** Limit # cache blocks so HAR.cacheID will fit in integer. *)
  MemCache.InitCache( Numbers.Min(MAX(INTEGER), MaxCacheBlocks), WriteBackProc);
  KBToUse := Numbers.Min(XMSAvailKB(), MaxKBAllowed);
  IF NOT XMS.Alloc(KBToUse, XMSBaseHandle) THEN
    Fatal("Init2")
  END;
  EMSFreeList.Init(KBToUse);
  IF NOT NewHandlePtr(HandleList, NIL) THEN
    Fatal("Init3")
  END;
(* initialize the HandleList *)
END InitEMS;


TYPE
LongAndShort =
  RECORD
    CASE : BOOLEAN OF
      TRUE :
      long : VStorage.MemHandle; (* dos memory address *)
    | FALSE :
      short, hifill : EMSHandle;
    END;
  END;


PROCEDURE LongToShort(longhandl : VStorage.MemHandle) : EMSHandle;
(* Converts a 32-bit MemHandle into the 16-bit EMShandle.
 The 16-bit EMShandle is simply the lower 16 bits of the
 32-bit MemHandle. *)
  VAR
    convert : LongAndShort;
BEGIN
  convert.long := longhandl;
  RETURN convert.short;
END LongToShort;


PROCEDURE ShortToLong(shorthandl : EMSHandle) : VStorage.MemHandle;
(* Converts the 16-bit EMShandle into a 32-bit MemHandle
 by prefixing it with 0F000H. *)
  VAR
    convert : LongAndShort;
BEGIN
  convert.hifill := 0F000H;
  (* We do this so that all Memhandles handed out by EMS
     will be in the F page, so they can be easily
     identified *)
  convert.short := shorthandl;
  RETURN convert.long;
END ShortToLong;



PROCEDURE InEMS
  (longhandl : VStorage.MemHandle; VAR shorthand : EMSHandle) : BOOLEAN;
(* Returns TRUE if this is an EMS handle.
 If TRUE, returns the EMSHandle in shorthand
 *)
  VAR
    convert : LongAndShort;
BEGIN
  convert.long := longhandl;
  shorthand := convert.short;
  RETURN convert.hifill = 0F000H;
  (* All Memhandles handed out by this module are in the F page
     (see ShortToLong above) *)
END InEMS;


PROCEDURE GoToHand(handle : EMSHandle; VAR aryndx : CARDINAL) : BOOLEAN;
  VAR
    ptrndx : CARDINAL;
(* moves HandleList to the array for the desired handle and
 returns the index of the handle in the proper array.
 Returns FALSE if this handle is outside the handle list *)
BEGIN
  ptrndx := handle DIV HandSetSize;
  aryndx := handle MOD HandSetSize;
  IF aryndx=0 THEN
    DEC(ptrndx);
    aryndx := HandSetSize;
  END;
  WHILE (CurHandPtr<ptrndx) AND (HandleList^.HLR.next#NIL) DO
  (* if the desired array is after the current one, move to it *)
    HandleList := HandleList^.HLR.next;
    INC(CurHandPtr);
  END;
  WHILE CurHandPtr>ptrndx DO
  (* if the desired array is before the current one, back up
     to it *)
    HandleList := HandleList^.HLR.prev;
    DEC(CurHandPtr);
  END;
  RETURN (CurHandPtr=ptrndx);
END GoToHand;


PROCEDURE GetHandleRec(handle : EMSHandle; VAR therec : HandleRec
  ) : BOOLEAN;
(* Gets the EMS address and size associated with a handle.  *)
  VAR
    aryndx : CARDINAL;
BEGIN
  IF NOT GoToHand(handle,aryndx) THEN
    RETURN FALSE;
  ELSE
    therec := HandleList^.HLR.hands[aryndx];
    RETURN TRUE;
  END;
END GetHandleRec;


PROCEDURE SetHandleRec(handle : EMSHandle; VAR therec : HandleRec);
(* Store the handlerec into the specified location in the handle list. *)
  VAR
    aryndx : CARDINAL;
BEGIN
  IF NOT GoToHand(handle,aryndx) THEN
    Fatal("SETH");
  END;
  HandleList^.HLR.hands[aryndx] := therec;
END SetHandleRec;


PROCEDURE CheckHandle(handle : EMSHandle; VAR therec : HandleRec) :
  BOOLEAN;
(* finds the EMS address and size associated with a handle.
 returns FALSE if handle not initialized. *)
BEGIN
  RETURN
    (HandleList#NIL) AND
    GetHandleRec(handle,therec) AND
    (therec.HAR.offset # BadXMSAddr);
END CheckHandle;


PROCEDURE GetNewHandle(VAR handle : EMSHandle) : BOOLEAN;
(* Gets a new handle *)
  VAR
    aryndx : CARDINAL;
BEGIN
  handle := LastFreeHandle;
  IF NOT GoToHand(handle,aryndx) THEN
  (* handle doesn't exist, so link in new handle array *)
    IF NOT NewHandlePtr(HandleList^.HLR.next, HandleList) THEN
      RETURN FALSE;
    END;
    HandleList := HandleList^.HLR.next;
    INC(CurHandPtr);
  END;
  WHILE HandleList^.HLR.hands[aryndx].HAR.offset # BadXMSAddr DO
    INC(handle);
    INC(aryndx);
    IF aryndx>HandSetSize THEN
    (* if at end of this array, go to new one *)
      aryndx := 1;
      IF HandleList^.HLR.next=NIL THEN
        IF NOT NewHandlePtr(HandleList^.HLR.next, HandleList) THEN
          RETURN FALSE;
        END;
      END;
      HandleList := HandleList^.HLR.next;
      INC(CurHandPtr);
    END;
  END; (* while *)
  INC(LastFreeHandle);
  RETURN TRUE;
END GetNewHandle;


PROCEDURE SaveHandle
  ( handle : EMSHandle;
    theaddr : XMSOffset;
    thesize : CARDINAL
  );
  VAR
    emrec : HandleRec;
BEGIN
  emrec.HAR.offset := theaddr;
  emrec.HAR.size := thesize;
  emrec.HAR.cacheID := MemCache.BadCacheID; (* initially, nothing to cache *)
  SetHandleRec(handle,emrec);
END SaveHandle;


PROCEDURE FreeHandle(handle : EMSHandle);
(* Set handle to free  *)
  VAR
    emrec : HandleRec;
BEGIN
  emrec.HAR.offset := BadXMSAddr;
  SetHandleRec(handle,emrec);
(* save fact that this handle is now free *)
  IF (handle<=LastFreeHandle) OR CheckHandle(LastFreeHandle,
      emrec) THEN
  (* if this handle is lower in list than last freed handle,
     or if old last free is now being used, save this handle
     as the last free. *)
    LastFreeHandle := handle;
  END;
END FreeHandle;



PROCEDURE MovePack( VAR top, bottom : XMSOffset; VAR StartHand : CARDINAL );
(* this is a callback proc passed by PackEMS to EMSFreeList.Pack
 It moves the block from top to bottom, and finds and adjusts the
 relevant handle (looking for it starting at StartHand)
 *)
  VAR
    NextHand : VStorage.MemHandle;
    HandSize : CARDINAL;

  PROCEDURE FindAddrHandle
      (     addrs     : XMSOffset;
        VAR handle    : VStorage.MemHandle;
        VAR size      : CARDINAL
      )               : BOOLEAN;
  (* Finds the handle that is using the EMS block starting at
      logical EMS address [addrs] *)
    VAR
      arrayndx : CARDINAL;
      handl : EMSHandle;

    PROCEDURE AtEndOfList() : BOOLEAN;
    BEGIN
      INC(arrayndx);
      IF arrayndx>HandSetSize THEN
        (* at end of this array, so go to new one *)
        arrayndx := 1;
        INC(CurHandPtr);
        IF HandleList^.HLR.next=NIL THEN
          RETURN TRUE; (* handle not found - at end of list *)
        END;
        HandleList := HandleList^.HLR.next;
      END;
      RETURN FALSE; (* not yet at end of list *)
    END AtEndOfList;

  BEGIN (* FindAddrHandle *)
    IF NOT GoToHand(StartHand,arrayndx) THEN
      RETURN FALSE; (* handle doesn't exist *)
    END;
    WHILE (HandleList^.HLR.hands[arrayndx].HAR.offset < addrs) DO
      (* start at last point where an addresss this high may
        exist in the handle list*)
      INC(StartHand);
      IF AtEndOfList() THEN
        RETURN FALSE;
      END;
    END;
    handl := StartHand;
    WHILE (HandleList^.HLR.hands[arrayndx].HAR.offset # addrs) DO
      INC(handl);
      IF AtEndOfList() THEN
        RETURN FALSE;
      END;
    END;
    (* find the handle that has this address *)
    size := HandleList^.HLR.hands[arrayndx].HAR.size;
    handle := ShortToLong(handl);
    RETURN TRUE; (* handle found, return size also *)
  END FindAddrHandle;

BEGIN (* MovePack *)
  IF NOT FindAddrHandle(top, NextHand, HandSize) THEN
    (**** Formerly returned false but surely this shows corruption? *)
    PassError.FatalError1("XMS pack failure");
  END;
  (**** Changed August 23, 2007. If problems, look here *)
  (* assumes memory not cached, true because we called MemCache.Reset. *)
  XMS.CopyWithinXMS( XMSBaseHandle, top, XMSBaseHandle, bottom, VAL(LONGINT,HandSize));
  INC(XMSCopyCnt);
  INC(XMSCopySiz,  HandSize);
  SaveHandle(LongToShort(NextHand), bottom, HandSize);
  (* slide up to new addresses after moved block: *)
  INC(bottom, HandSize);
  INC(top, HandSize);
END MovePack;


PROCEDURE PackEMS() : BOOLEAN;
BEGIN
(*  DiagLog.EOL;*)
(*  DiagLog.MsgEOL("PackEMS");*)
  UnlockTemporary;
  (* Invalidate all cache mapping. *)
  IF NOT MemCache.Reset() THEN
    RETURN FALSE; (* cannot do - a block is locked. *)
  END;
(*  DebugTimer.TimerOn(packTimer);*)
  EMSFreeList.Pack(MovePack);
(*  DebugTimer.TimerOff(packTimer);*)
  RETURN TRUE;
END PackEMS;


PROCEDURE EMSAlloc(VAR handle : VStorage.MemHandle; size : CARDINAL) : BOOLEAN;
(* Allocate a block of expanded memory of [size] bytes,
 and return a handle to that memory. Returns TRUE if memory
 successfully allocated *)
  VAR
    emaddr : XMSOffset;
    shorthand : EMSHandle;
    tmpaddr : SYSTEM.ADDRESS;
BEGIN
  UnlockTemporary;
  IF NOT EmsNowInUse OR (size < EMSMinAllocSize) THEN
  (* If using DOS memory only *)
    VStorage.DosAlloc(tmpaddr, size);
(*    DiagLog.EOL;*)
(*    DiagLog.MsgAddr("DOS allocat ", tmpaddr);*)
(*    DiagLog.MsgCardEOL(", size= ", size);*)
    handle := VStorage.MemHandle(tmpaddr);
    RETURN TRUE;
  END;
  RoundMemSize(size);
  IF HandleList=NIL THEN
    InitEMS();
  END;

  (* July 9, 1999 switched GetNewHandle and AllocFreeBlock so we don't
   run the risk of having a free block but no handle to put it in.
   beware of possible side effects (none apparent by August 2007) *)
  IF NOT GetNewHandle(shorthand) THEN   (* get an open handle *)
    RETURN FALSE;
  END;
  (* Find space for block *)
(*  DebugTimer.TimerOn(allocTimer);*)
  IF NOT EMSFreeList.AllocFreeBlock(size,emaddr) THEN
    DEC(LastFreeHandle); (* Does this suffice to return new handle fully?
                          See GetNewHandle. *)
(*    DebugTimer.TimerOff(allocTimer);*)
    RETURN FALSE;
  END;
  SaveHandle(shorthand, emaddr, size);  (* save the handle, address, and size *)
  handle := ShortToLong(shorthand);
  NewHandleWithUndefinedContents := shorthand; (* no need to cache it *)
  INC(nAllocs);
  INC(allocedNow, size);
  IF allocedNow > highWater THEN
    highWater := allocedNow;
  END; (* if allocedNow *)
(*  DiagLog.EOL;*)
(*  DiagLog.MsgCard("Alloc src= ", shorthand);*)
(*  DiagLog.MsgCardEOL(", siz= ",size);*)
(*  DebugTimer.TimerOff(allocTimer);*)
  RETURN TRUE;
END EMSAlloc;


PROCEDURE EMSDealloc(handle : VStorage.MemHandle; thesize : CARDINAL);
(* Deallocate the block of expanded memory of size [thesize]
 associated with the given handle.  Note: thesize is only used
 if EMS is not installed and DOS memory is used instead *)
  VAR
    emrec : HandleRec;
    shorthand : EMSHandle;
    tmpaddr : SYSTEM.ADDRESS;
BEGIN
  UnlockTemporary;
  IF NOT InEMS(handle,shorthand) THEN
(*    DiagLog.EOL;*)
(*    DiagLog.MsgAddr("DOS dealloc ", SYSTEM.ADDRESS(handle));*)
(*    DiagLog.MsgCardEOL(", size= ", thesize);*)
  (* If handle is from DOS memory *)
    tmpaddr := SYSTEM.ADDRESS(handle);
    VStorage.DosDealloc(tmpaddr, thesize);
(*  MemCheck.CheckMem; *)
    RETURN;
  END;
(*  DebugTimer.TimerOn(deallocTimer);*)
  IF NOT CheckHandle(shorthand,emrec) THEN
    (* not currently allocated *)
    Fatal("DALN");
  END;
  INC(nDeallocs);
  DEC(allocedNow, emrec.HAR.size);
(*  DiagLog.EOL;*)
(*  DiagLog.Msg("Dealloc ");*)
  MemCache.RemoveBlockFromCache( ABS(emrec.HAR.cacheID), shorthand,
    emrec.HAR.size, FALSE);
  FreeHandle(shorthand);
  EMSFreeList.DeallocBlock(emrec.HAR.offset, emrec.HAR.size);
  (* MemCheck.CheckMem; *)
(*  DebugTimer.TimerOff(deallocTimer);*)
END EMSDealloc;


PROCEDURE EMSAvailable(NumBytes : CARDINAL) : BOOLEAN;
(* Returns TRUE if [NumBytes] bytes are available in Expanded
 Memory that this program may use *)
  VAR
    emsize : XMSOffset;
BEGIN
  IF NOT EmsNowInUse THEN
  (* If using DOS memory only *)
    RETURN VStorage.DosAvail(NumBytes);
  END;
  IF HandleList=NIL THEN
    InitEMS();
  END;
  RoundMemSize(NumBytes);
  RETURN EMSFreeList.FindFreeBlock(NumBytes,emsize);
END EMSAvailable;


PROCEDURE TotalEMSAvail() : LONGINT;
(* Number of Bytes currently available, only in Expanded Memory
  that this program may use.
  Does *not* imply that the bytes are contiguous, though some PMI
  routines previously made that assumption, fixed September 9, 2007.
*)
  VAR
    largest, total : LONGINT;
BEGIN
  IF NOT EmsNowInUse THEN
  (* If using DOS memory only *)
    RETURN VAL(LONGINT,MemAvail(50)); (**** suspect this wrong, but not important *)
  END;
  IF HandleList=NIL THEN
    InitEMS();
  END;
  EMSFreeList.Avail(largest, total);
  RETURN total;
END TotalEMSAvail;

PROCEDURE LargestEMSAvail() : LONGINT;
  VAR
    largest, total : LONGINT;
BEGIN
  IF NOT EmsNowInUse THEN
    RETURN VAL(LONGINT,MemAvail(50));
  END;
  IF HandleList=NIL THEN
    InitEMS();
  END;
  EMSFreeList.Avail(largest, total);
  RETURN largest;
END LargestEMSAvail;


PROCEDURE EMSRead
  ( handle  : VStorage.MemHandle;
    offset  : CARDINAL;
    dest    : SYSTEM.ADDRESS;
    size    : CARDINAL);
(* Moves [size] bytes at location [offset] from the beginning of
   the EMS memory defined by [handle] to address [dest]. *)
  VAR
    shorthand : EMSHandle;
    offset0 : LONGINT;
    sizeEven : CARDINAL;
    rec: HandleRec;
    finalBytes : ARRAY [0..1] OF SYSTEM.BYTE;
    finalPtr :
      RECORD
        CASE CARDINAL OF
          1 : a : SYSTEM.ADDRESS;
        | 2 : p : POINTER TO SYSTEM.BYTE;
        END;
      END;
BEGIN (* EMSRead *)
  UnlockTemporary;
(*  DebugTimer.TimerOn(readTimer);*)
  IF NOT InEMS(handle,shorthand) THEN
    (* This handle uses DOS memory instead of EMS *)
      LowLevel.Move(SYSTEM.ADDRESS(handle) + offset, dest, size);
  ELSE
    sizeEven := size;
    IF ODD(size) THEN
      (* can only transfer even number of bytes from XMS, & must not
         overflow the DOS memory, so need to transfer the final (odd)
         byte later. *)
       DEC(sizeEven);
    END;
    IF NOT CheckHandle(shorthand, rec) THEN
      Fatal("EMRD1");
    END;
    ASSERT(size <= rec.HAR.size, "EMRD2");
    offset0 := rec.HAR.offset;
    INC(offset0, offset);
(*    DiagLog.EOL;*)
(*    DiagLog.Msg("Read ");*)
    MemCache.RemoveBlockFromCache( ABS(rec.HAR.cacheID), shorthand,
      rec.HAR.size, TRUE);
    XMS.CopyFromXMS( XMSBaseHandle, offset0, dest, VAL(LONGINT,sizeEven));
    INC(XMSReadCnt);
    INC(XMSReadSiz,  sizeEven);
    IF ODD(size) THEN
      INC(offset0,sizeEven);
      XMS.CopyFromXMS( XMSBaseHandle, offset0, SYSTEM.ADR(finalBytes), 2L);
      INC(XMSReadCnt);
      finalPtr.a := dest + sizeEven;
      finalPtr.p^ := finalBytes[0]; (* copy that final oddball byte into place.  *)
    END; (* if odd *)
  END; (* if not in ems else*)
(*  DebugTimer.TimerOff(readTimer);*)
END EMSRead;


PROCEDURE EMSWrite
  ( handle  : VStorage.MemHandle;
    offset  : CARDINAL;
    dest    : SYSTEM.ADDRESS;
    size    : CARDINAL);
(* Moves [size] bytes from address [dest] to location [offset]
   from the beginning of the EMS (XMS) memory defined by [handle]. *)
  VAR
    shorthand : EMSHandle;
    offset0 : LONGINT;
    rec: HandleRec;
BEGIN
  UnlockTemporary;
(*  DebugTimer.TimerOn(writeTimer);*)
  IF NOT InEMS(handle,shorthand) THEN
    (* This handle uses DOS memory instead of EMS *)
    LowLevel.Move(dest, SYSTEM.ADDRESS(handle) + offset, size);
  ELSE
    IF NewHandleWithUndefinedContents = shorthand THEN
      (* now the content of this handle will not be undefined,
         so if we lock it, we'll need to copy from XMS to cache *)
      NewHandleWithUndefinedContents := BadEMSHandle;
    END;
    IF ODD(size) THEN
      (* can only transfer even number of bytes to XMS, but
         we always allocate from XMS in even amounts, so it's ok to
         overwrite an odd chunk by 1 byte if need be. *)
      INC(size);
    END;
    IF NOT CheckHandle(shorthand, rec) THEN
      Fatal("EMWR1");
    END;
    ASSERT(size <= rec.HAR.size, "EMWR2");
    offset0 := rec.HAR.offset;
    INC(offset0, offset);
(*    DiagLog.EOL;*)
(*    DiagLog.Msg("Write ");*)
    MemCache.RemoveBlockFromCache( ABS(rec.HAR.cacheID), shorthand,
        rec.HAR.size, TRUE);
    XMS.CopyToXMS( dest, XMSBaseHandle, offset0, VAL(LONGINT,size));
    INC(XMSWriteCnt);
    INC(XMSWriteSiz,  size);
  END; (* if not in ems else*)
(*  DebugTimer.TimerOff(writeTimer);*)
END EMSWrite;


PROCEDURE ResizeHandle
          ( VAR handle       : VStorage.MemHandle;         (* in/out *)
                oldSize      : CARDINAL;                   (* in *)
                newSize      : CARDINAL                    (* in *)
          )                  : BOOLEAN;                    (* success? *)
  (* Returns new handle to new, different-sized memory, with appropriate
    contents copied from old to new memory. Disposes of old memory.
   **** TEMPORARY RESTRICTION: both old and new memory must be in XMS (still called "EMS").
   ***  Need a little more logic to work around this.
  *)
  VAR
    newHandle : VStorage.MemHandle;
    shortHand1, shortHand2 : EMSHandle;
    rec1, rec2 : HandleRec;
    copySize : CARDINAL;
BEGIN (* procedure ResizeHandle *)
  UnlockTemporary;
  IF newSize = oldSize THEN
    RETURN TRUE;
  END;
  ASSERT( newSize # 0, "RESZ1");
  IF NOT VStorage.AllocMem( newHandle, newSize) THEN
    RETURN FALSE;
  END;
  IF oldSize # 0 THEN
    IF InEMS(handle, shortHand1) AND
      InEMS(newHandle, shortHand2) AND
      CheckHandle(shortHand1, rec1) AND
      CheckHandle(shortHand2, rec2)
    THEN
(*      DiagLog.EOL;*)
(*      DiagLog.Msg("Resize ");*)
      MemCache.RemoveBlockFromCache( ABS(rec1.HAR.cacheID), shortHand1,
        rec1.HAR.size, TRUE);
      (* Alloc will have said this handle is undefined, but not true! *)
      NewHandleWithUndefinedContents := BadEMSHandle;
      copySize := Numbers.Min(rec1.HAR.size, rec2.HAR.size);
      XMS.CopyWithinXMS(XMSBaseHandle, rec1.HAR.offset,
                        XMSBaseHandle, rec2.HAR.offset, VAL(LONGINT,copySize));
      INC(XMSCopyCnt);
      INC(XMSCopySiz,  copySize);
    ELSE
      Fatal("RESZ2");
    END;
  END;
  VStorage.DeallocMem( handle, oldSize);
  handle := newHandle;
  RETURN TRUE;
END ResizeHandle;


PROCEDURE IsGreedy( handle: VStorage.MemHandle) : BOOLEAN;
  (* Return true if this handle, if locked, would block another lock of
    the same size, i.e. it would occupy more than half of the XMS frame.
  **** in PP, ONLY used in SmooArray.MOD (search for "LockSmall") *)
  VAR
    shorthand : EMSHandle;
    emrec : HandleRec;
BEGIN
  IF NOT InEMS(handle, shorthand) THEN
    RETURN FALSE;
  END;
  IF NOT CheckHandle(shorthand,emrec) THEN
    Fatal("ISGR");
  END;
  RETURN emrec.HAR.size  > XMSHalfFrame;
END IsGreedy;


PROCEDURE EMSLock(handle : VStorage.MemHandle) : SYSTEM.ADDRESS;
(* Map the memory associated with handle into real
  memory and return the real memory starting address.
  Two handles may be locked at once, if both are <= 32 KB.
  (2007: With XMS model multiple small handles can be locked.)
  A handle which is already locked may not be locked again.
*)
  VAR
    shorthand : EMSHandle;
    cacheAddress : MemCache.TCacheAddress;
    cacheIDLocal : MemCache.TCacheID;
    dest : SYSTEM.ADDRESS;
    aryndx : CARDINAL;
BEGIN
  UnlockTemporary;
  IF NOT InEMS( handle, shorthand) THEN
    RETURN SYSTEM.ADDRESS(handle);
  END;

(*  DebugTimer.TimerOn(lockTimer);*)
  IF (HandleList = NIL) OR NOT GoToHand(shorthand, aryndx) THEN
    Fatal("LOCK1");
  END;
  WITH HandleList^.HLR.hands[aryndx] DO (* shortcut HAR *)
    ASSERT(HAR.offset # BadXMSAddr, "LOCK2");
    (* default assumption is that later we'll write cache back to XMS: *)
    cacheIDLocal := ABS(HAR.cacheID); (* negative value prevents writeback *)
    IF NOT MemCache.LockBlock(
            shorthand, HAR.size, cacheIDLocal, cacheAddress)
    THEN
      Fatal("Lock2");
    END;
    dest := EMSframe + cacheAddress;
    (**** I think this code allows for an impossibility, namely that
     ***  cacheID may have changed from one nonzero value to another.
     ***  Rather, I think that either it's zero, or it hasn't changed.
     ***  But double check this before updating code.
     ***  Also, double check all the places where I inserted ABS before
     ***  HAR.cacheID today. (September 19, 2007)
     *)
    IF ABS(HAR.cacheID) = INTEGER(cacheIDLocal) THEN
      (* the block was already in the cache, don't need to get from XMS *)
      ASSERT(NewHandleWithUndefinedContents # shorthand, "Lock3");
    ELSE
      ASSERT(HAR.cacheID = MemCache.BadCacheID, "Lock4");
      HAR.cacheID := cacheIDLocal;
      IF NewHandleWithUndefinedContents = shorthand THEN
        (* if this handle was just allocated then its XMS memory is
           undefined, so don't copy it to cache this time. *)
        NewHandleWithUndefinedContents := BadEMSHandle; (* copy next time*)
      ELSE
        XMS.CopyFromXMS( XMSBaseHandle, HAR.offset, dest, VAL(LONGINT,HAR.size));
        INC(XMSReadCnt);
        INC(XMSReadSiz,  HAR.size);
      END; (* if *)
    END; (* if else *)
  END; (* with *)
(*  DebugTimer.TimerOff(lockTimer);*)
  RETURN dest;
END EMSLock;

PROCEDURE UnlockTemporary;
BEGIN
  (* MemCheck.CheckMem; *)
  IF SYSTEM.ADDRESS(temporaryLock) # NIL THEN
    EMSUnLock(temporaryLock);
(*    DiagLog.MsgEOL("  ULtemp");*)
    temporaryLock := VStorage.MemHandle( NIL);
  END;
END UnlockTemporary;

PROCEDURE LockMemTemporarily(handle : VStorage.MemHandle): SYSTEM.ADDRESS;
    (* memory will remain locked until the next lock request *)
  VAR
    retaddr : SYSTEM.ADDRESS;
BEGIN
  retaddr := EMSLock(handle); (* begins with UnlockTemporary *)
  temporaryLock := handle;
(*    DiagLog.MsgEOL("  LKtemp");*)
  RETURN retaddr;
END LockMemTemporarily;


PROCEDURE DoNotCopyDataUnLocked;
  (* call immediately before EMSUnLock if there are no data changes
     to be saved. *)
BEGIN;
  (**** TEMPORARILY DISABLING THIS FOR TESTING
   *** (to see if this causes SparsArray problems in PDDScore)
   ***  BE SURE TO RE-ENABLE IT (fixed, if need be)

  CopyBlockBackToXMSWhenLeavingCache := FALSE;

  ***)
END DoNotCopyDataUnLocked;


PROCEDURE EMSUnLock(handle : VStorage.MemHandle);
(* Allows another handle to subsequently be locked instead of
   the current one [handle].  Aborts if [handle] is not
   currently locked.

   Does not actually move [handle]'s data out of its currently mapped
   location, so it will still be there until the space is needed
   by another handle Lock (not necessarily the next Lock).
 *)
   VAR
     shorthand : EMSHandle;
     aryndx : CARDINAL;
     copyBackLocal : BOOLEAN;
BEGIN
  copyBackLocal := CopyBlockBackToXMSWhenLeavingCache;
  CopyBlockBackToXMSWhenLeavingCache := TRUE;
  IF NOT InEMS( handle, shorthand) THEN
    RETURN;
  END;
  IF (HandleList = NIL) OR NOT GoToHand(shorthand, aryndx) THEN
    IF Aborting THEN
      RETURN;
    END;
    Fatal("ULNA1");
  END;
  WITH HandleList^.HLR.hands[aryndx] DO
    IF HAR.offset = BadXMSAddr THEN
      IF Aborting  THEN
        RETURN;
      END;
      Fatal("ULNA2");
    END;
    MemCache.UnlockBlock(ABS(HAR.cacheID), shorthand, HAR.size, Aborting);
    IF NOT copyBackLocal THEN
      HAR.cacheID := -ABS(HAR.cacheID); (* signal to WriteBackProc *)
    END;
  END; (* with *)
END EMSUnLock;


PROCEDURE InitGlobals();
(* Initializes the global EMS variables.
   Also called from term proc to remove invalid pointers.
  *)
BEGIN
  HandleList := NIL;
  CurHandPtr := 0;
  LastFreeHandle := 1;
  XMSBaseHandle := XMS.BadXMSHandle;
  temporaryLock := VStorage.MemHandle(NIL);
END InitGlobals;


PROCEDURE MemoryStats;
(*  PROCEDURE TimeLong( timer : DebugTimer.TTimer ) : LONGINT;*)
(*  BEGIN*)
(*    RETURN VAL(LONGINT, TRUNC(DebugTimer.Seconds(timer)* 1000.0))*)
(*  END TimeLong;*)
BEGIN (* procedure MemoryStats *)
  InitLogitech.LongMessage(   "num XMS allocs  : ", nAllocs);
  IF nAllocs # nDeallocs THEN
    InitLogitech.LongMessage( "****** deallocs : ", nDeallocs);
  END;
  IF allocedNow # 0L THEN
    InitLogitech.LongMessage( "**** allocd now : ", allocedNow);
  END; (* if allocedNow *)
  InitLogitech.LongMessage( "XMS high water  : ", highWater);
  InitLogitech.LongMessage( "XMS copy count  : ", XMSCopyCnt);
  InitLogitech.LongMessage( "XMS copy size   : ", XMSCopySiz);
  InitLogitech.LongMessage( "XMS write count : ", XMSWriteCnt);
  InitLogitech.LongMessage( "XMS write size  : ", XMSWriteSiz);
  InitLogitech.LongMessage( "XMS read count  : ", XMSReadCnt);
  InitLogitech.LongMessage( "XMS read size   : ", XMSReadSiz);
(*  InitLogitech.LongMessage( "Unlock time msec: ", TimeLong(unlockTimer));*)
(*  InitLogitech.LongMessage( "Lock time msec  : ", TimeLong(lockTimer));*)
(*  InitLogitech.LongMessage( "pack time msec  : ", TimeLong(packTimer));*)
(*  InitLogitech.LongMessage( "alloc time msec : ", TimeLong(allocTimer));*)
(*  InitLogitech.LongMessage( "deall time msec : ", TimeLong(deallocTimer));*)
(*  InitLogitech.LongMessage( "read time msec  : ", TimeLong(readTimer));*)
(*  InitLogitech.LongMessage( "write time msec : ", TimeLong(writeTimer));*)

  MemCache.MemStats;
END MemoryStats; (* procedure *)


PROCEDURE FreeEMSTermProc();
(* Free all memory used.  *)
  VAR
    tmph : HandPtr;
BEGIN
  IF HandleList#NIL THEN
  (* dispose of the HandleList *)
    WHILE HandleList^.HLR.prev#NIL DO
      HandleList := HandleList^.HLR.prev;
    END;
    WHILE HandleList#NIL DO
      tmph := HandleList;
      HandleList := HandleList^.HLR.next;
      VStorage.DosDealloc(tmph, SYSTEM.SIZE(tmph^));
    END;
  END;
  EMSFreeList.FreeAll;

  IF XMSBaseHandle # XMS.BadXMSHandle THEN
  (* deallocate the underlying XMS memory *)
    XMS.Dealloc(XMSBaseHandle);
  END;
  MemCache.TermCleanup;

  InitGlobals();         (* reset all now-invalid pointers etc. *)

  MemoryStats;           (* report memory usage. *)
END FreeEMSTermProc;


PROCEDURE UseEMS(whether : BOOLEAN);
(* If TRUE is passed, VStorage and EMS will use EMS from now on;
   if pass FALSE, they will use DOS from now on. *)
BEGIN
  EmsNowInUse := whether AND EMSExists;
(* Only use EMS if it exists. *)
END UseEMS;

PROCEDURE UsingEMS() : BOOLEAN;
BEGIN
  RETURN EmsNowInUse;
END UsingEMS;


PROCEDURE InEms( TheHandle: VStorage.MemHandle ): BOOLEAN;
  VAR
    shorthand : EMSHandle;
BEGIN
  RETURN InEMS( TheHandle, shorthand );
END InEms;


PROCEDURE EMSUnLockAll;
  (* for use during unusual termination conditions when locking client
     does not have a chance to clean itself up soon enough or at all.
  *)
BEGIN
(*  DiagLog.EOL;*)
(*  DiagLog.MsgEOL("EMS UnlockAll");*)
  MemCache.ForceReset;
  Aborting := TRUE;
END EMSUnLockAll;


PROCEDURE WriteBackProc
  ( cacheAddress : MemCache.TCacheAddress;
    sourceID : MemCache.TSourceID;
    blockCacheID  : MemCache.TCacheID; (* for validity check only *)
    blockSize : MemCache.TBlockSize  (* for validity check only *)
  );
  (* called from MemCache just before a block is evicted from the cache *)
  VAR
    aryndx : CARDINAL;
    cacheIDLocal : INTEGER;
    writeBackNeeded : BOOLEAN;
    srcAddr : SYSTEM.ADDRESS;
BEGIN
  IF NOT GoToHand(sourceID,aryndx) THEN
    Fatal("WBP1");
  END;
  WITH HandleList^.HLR.hands[aryndx] DO
    ASSERT(HAR.size = blockSize, "WBP2");
    cacheIDLocal := HAR.cacheID;
    writeBackNeeded := cacheIDLocal > 0;
    IF NOT writeBackNeeded THEN
      cacheIDLocal := -cacheIDLocal;
    END;

    ASSERT( INTEGER(blockCacheID) = cacheIDLocal, "WBP2");
    srcAddr := EMSframe + CARDINAL(cacheAddress);
    (*** DiagLog.MsgHexEOL("WB begins: ", CARDINAL(srcAddr^)); ***)
    IF writeBackNeeded THEN
      XMS.CopyToXMS( srcAddr, XMSBaseHandle, HAR.offset, VAL(LONGINT,blockSize));
      INC(XMSWriteCnt);
      INC(XMSWriteSiz,  blockSize);
    END;
    LowLevel.FillWord( srcAddr, blockSize DIV 2, 0AAAAH); (**** Diag *)
    HAR.cacheID := MemCache.BadCacheID; (* handle record shows that block is uncached *)
  END;
END WriteBackProc;


BEGIN  (* module EMS *)
(*  DebugTimer.TimerClear(unlockTimer);*)
(*  DebugTimer.TimerClear(lockTimer);*)
(*  DebugTimer.TimerClear(packTimer);*)
(*  DebugTimer.TimerClear(allocTimer);*)
(*  DebugTimer.TimerClear(deallocTimer);*)
(*  DebugTimer.TimerClear(readTimer);*)
(*  DebugTimer.TimerClear(writeTimer);*)

  (* check location of XMS mapping frame *)
  XMSFrame.AssertFramesContiguous(
    SYSTEM.ADR(XMSFrame.Frame),
    SYSTEM.ADR(XMSFram2.Frame2));
  (* Memory statistics initialization: *)
  nAllocs := 0L;
  nDeallocs := 0L;
  allocedNow := 0L;
  highWater := 0L;
  XMSCopyCnt := 0L;
  XMSCopySiz := 0L;
  XMSWriteCnt := 0L;
  XMSWriteSiz := 0L;
  XMSReadCnt := 0L;
  XMSReadSiz := 0L;
  Aborting := FALSE;
  CopyBlockBackToXMSWhenLeavingCache := TRUE; (* normal value *)
  NewHandleWithUndefinedContents := BadEMSHandle;

  EMSExists := XMSAvailKB() > 0;
  UseEMS(TRUE);  (* As default, use EMS if it exists. *)
  InitGlobals();
  (* Set up the internal global EMS variables *)
  IF EmsNowInUse THEN
    VStorage.InEms := InEms;
    VStorage.AvailMem := TotalEMSAvail;
    VStorage.IsAvailable := EMSAvailable;
    VStorage.AllocMem := EMSAlloc;
    VStorage.DeallocMem := EMSDealloc;
    VStorage.LockMem := EMSLock;
    VStorage.UnLockMem := EMSUnLock;
    VStorage.ReadMem := EMSRead;
    VStorage.WriteMem := EMSWrite;
    EMSframe := XMSFrame.AddressOfFrame(SYSTEM.ADR(XMSFrame.Frame));
    LowLevel.FillWord( EMSframe, 8000H, 0AAAAH);
    (* MemCheck.CheckMem; *)

    (* The DOS memory spot where EMS is mapped *)
    VStorage.UsingEms := UsingEMS;
    MaxKBAllowed := MAX(CARDINAL); (* by default, unrestricted *)
    MaxCacheBlocks := 256; (* default - why not heeded?? ****)
    (* These three globals the user may later change *)
    ErrorManager.AddTermProc(FreeEMSTermProc);
    (* Add FreeEms to the list of procedures that will be
       executed when program terminates *)
  END;
  END EMS.
(* CRC = 03508;108 08 02 17 26 38 *)
