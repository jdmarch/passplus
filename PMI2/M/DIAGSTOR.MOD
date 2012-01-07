IMPLEMENTATION MODULE  DiagStorage;

(* August 21, 1989 jdmarch additions:
    If the return address is close to the value of VStorage.(De)AllocMem,
    then it will not contain a lot of useful info for the user, so go
    back another level on the call chain and find who called (De)AllocMem,
    and use that address instead of the direct return address.

    In the process, change the return address tracing code to use BP
    instead of SP. First, it is needed to trace back a level. Second, it
    is more reliable even for the first level traceback, because it is not
    sensitive to the number of local variables, which using SP is.

    Note: this module must not be compiled using Logitech's 80286 code
    generation option, nor can any module which contains a procedure
    assigned to VStorage.(De)AllocMem. (In particular, modules VStorage
    and EMS.) This is because the procedure activation record, which BP
    points to, is formatted differently for a 286.
    (it has a "Display" on top of the dynamic link.

    Change the startup sequence so that the overlays are listed in order,
    not half-backward. Install an Overlay Initialization sequence,
    so that as new overlays are loaded, they will automatically generate
    overlay descriptor records to the STORAGE.LOG.
  August 23, 1989 
    - Add detection of indirection for GenLists.ListInsertAdr and ListInsert
    Note; I use the fact that ListInsertAdr immediately follows
    ListInsert within GenLists.MOD.
    Also note: this is set up so that when ListInsertAdr generates the
    element header, which is a GenLists internal structure, this is
    credited to GenLists (no indirection.) But when it allocates space
    for the data element, the calling routine gets the credit.
    
    - Rename LogType vars to be like JPI ones.
    - get types from new module LeakTypes, to share with LeakFinder.
    - move all initialization into InitDiag.
  December 14, 1992 - broaden the traceback from GenLists, and simplify
    from VStorage, by just checking the segment. (Turns out each module
    has a different segment.) Also check for EMS leaks.
*)

IMPORT SYSTEM;
IMPORT VStorage, GenLists, EMS;
IMPORT LowLevel;
IMPORT FileIO;
IMPORT StringIO;
IMPORT EnvironUtils;
IMPORT RTSMain;
IMPORT UserOps;
IMPORT M2Strings;
FROM   LeakTypes IMPORT LogType, RecVar, ShortCard;

TYPE
  AllocProcType = PROCEDURE( VAR SYSTEM.ADDRESS, CARDINAL);
VAR
  Log:BOOLEAN;
  handle:CARDINAL;
  rec:LogType;
  count:CARDINAL;
  oldAlloc, oldDealloc : AllocProcType;

  (* The following save the code segments of certain modules so that calls *)
  (* coming from these locations can be traced back another layer. *)
  vsSegment : CARDINAL;
  glSegment : CARDINAL;
  emSegment : CARDINAL;


PROCEDURE WriteOverlayRecord( p : RTSMain.OverlayPtr);
BEGIN (* procedure WriteOverlayRecord *)
  rec.v:=Overlay;
  M2Strings.Assign(p^.overlayName,rec.Name);
  rec.Seg:=p^.codeSegment;
  rec.size:=p^.memorySize;
  StringIO.PrintMessage(
      FileIO.BlockWrite( handle, SYSTEM.ADR(rec), SYSTEM.TSIZE(LogType)));
END WriteOverlayRecord; (* procedure *)


PROCEDURE RegisterNewOverlay;
  (* automatically called after an overlay is loaded, and before it *)
  (* is initialized. Write a record describing the new overlay. *)
BEGIN (* procedure RegisterNewOverlay *)
  WriteOverlayRecord( RTSMain.overlayList^.next);
END RegisterNewOverlay; (* procedure *)


PROCEDURE InitDiag;
  VAR
    p,start:RTSMain.OverlayPtr;
    tempAd : SYSTEM.ADDRESS;
  BEGIN
    count:=0;
    StringIO.PrintMessage(FileIO.CreateFile(handle,'Storage.LOG'));
    SYSTEM.GETREG(SYSTEM.SS,rec.Stack);
    rec.PSP :=EnvironUtils.GetPSP();
    rec.v:=Psp;
    StringIO.PrintMessage(FileIO.BlockWrite(handle,SYSTEM.ADR(rec),
            SYSTEM.TSIZE(LogType)));
    oldAlloc := AllocProcType(VStorage.DosAlloc);
    VStorage.DosAlloc := ALLOCATE;
    oldDealloc := AllocProcType(VStorage.DosDealloc);
    VStorage.DosDealloc := DEALLOCATE;
    VStorage.AllocMem := EMAlloc;
    VStorage.DeallocMem := EMDealloc;

    (* note the segment for modules VStorage, GenLists, etc, so that calls *)
    (* coming from them can be traced back one more level. *)
    tempAd := SYSTEM.ADDRESS(VStorage.AllocMem);
    vsSegment := tempAd.SEGMENT;
    tempAd := SYSTEM.ADDRESS( GenLists.NewList);
    glSegment := tempAd.SEGMENT;
    tempAd := SYSTEM.ADDRESS( EMS.EMSAlloc);
    emSegment := tempAd.SEGMENT;

    p:=RTSMain.overlayList;
    start:=p;
    REPEAT
      (* write records describing the overlays in loading order. *)
      WriteOverlayRecord(p);
      p:=p^.prev;
    UNTIL p=start;
    RTSMain.InstallInitProc( RegisterNewOverlay);
  END InitDiag;

PROCEDURE StartLog;
  BEGIN
    Log:=TRUE;
  END StartLog;

PROCEDURE EndLog;
  BEGIN
    Log:=FALSE;
  END EndLog;


PROCEDURE SaveAction( BP : LowLevel.Address8086; isAlloc: BOOLEAN;
                      adr, adrPtr : SYSTEM.ADDRESS; size : CARDINAL);
  (* BP must be retrieved directly by the traced proc. *)  
  (* iLevel is 0 for dos mem, 5 for EMS (arbitrary convention to ID EMS) *)
  (* isAlloc is FALSE for deallocations. *)
  (* adr is the allocation address or handle; adrPtr is the address of *)
  (* the pointer that holds it. They are passed separately because of *)
  (* type-checking complications when passing MemHandles. *)
BEGIN (* procedure SaveAction *)
  rec.Allocate:= isAlloc;
  rec.LocationOfObj:=adr;
  rec.Size:=size;
  rec.IndirectionLevel := VAL( ShortCard, 0);
  rec.LocationOfPtr := adrPtr;
  INC(BP.off,2);                  (* SS:BP+2 points to return address *)
  rec.Return:=BP.p^;
  (* If return address is in one of the system memory modules, *)
  (* then don't use it; rather use whoever called it. *)
  WHILE (rec.Return.SEGMENT = vsSegment) OR
        (rec.Return.SEGMENT = glSegment) OR
        (rec.Return.SEGMENT = emSegment)
  DO
    DEC(BP.off, 2);      (* BP points to dynamic link *)
    (* now get the dynamic link which = BP of calling proc *)
    BP.a.OFFSET := BP.x^;
    INC(BP.off,2);       (* caller's SP:BP+2 points to its return addr *)
    rec.Return:=BP.p^;
    INC( rec.IndirectionLevel);
  END; (* while *)
  rec.v:=Memory;
  INC(count);
  StringIO.PrintMessage(FileIO.BlockWrite(handle,SYSTEM.ADR(rec),
                        SYSTEM.TSIZE(LogType)));
END SaveAction; (* procedure *)



PROCEDURE ALLOCATE (VAR a: SYSTEM.ADDRESS; size: CARDINAL);
  VAR
    BP:LowLevel.Address8086;
BEGIN
  oldAlloc( a, size);
  IF Log THEN
    SYSTEM.GETREG(SYSTEM.BP,BP.off);
    SYSTEM.GETREG(SYSTEM.SS,BP.seg);
    SaveAction(BP, TRUE, a, SYSTEM.ADR(a), size);
  END;
END ALLOCATE;


PROCEDURE DEALLOCATE (VAR a: SYSTEM.ADDRESS; size: CARDINAL);
  VAR
    BP:LowLevel.Address8086;
BEGIN
  IF Log THEN
    SYSTEM.GETREG(SYSTEM.BP,BP.off);
    SYSTEM.GETREG(SYSTEM.SS,BP.seg);
    SaveAction(BP, FALSE, a, SYSTEM.ADR(a), size);
  END;
  oldDealloc( a, size);
END DEALLOCATE;


PROCEDURE EMAlloc(VAR a : VStorage.MemHandle; size: CARDINAL) : BOOLEAN;
  VAR
    BP:LowLevel.Address8086;
    addr : SYSTEM.ADDRESS;
BEGIN (* procedure EMAlloc *)
  IF EMS.EMSAlloc( a, size) THEN
    IF Log THEN
      addr := SYSTEM.ADDRESS(a);
      IF addr.SEGMENT = 0F000H THEN
        SYSTEM.GETREG(SYSTEM.BP,BP.off);
        SYSTEM.GETREG(SYSTEM.SS,BP.seg);
        SaveAction(BP, TRUE, addr, 0:0, size);
      END; (* if addr.SEGMENT *)
    END;
    RETURN TRUE;
  END; (* if EMS.EMSAlloc *)
  RETURN FALSE;
END EMAlloc; (* procedure *)


PROCEDURE EMDealloc (a: VStorage.MemHandle; size: CARDINAL);
  (* Note that because PMI made EMSDealloc handle be VAL not VAR (WHY?#@!) *)
  (* the location of the pointer is not available and will be incorrect on *)
  (* the printout. But the basic leak matching should work fine. *)
  VAR
    BP:LowLevel.Address8086;
    addr : SYSTEM.ADDRESS;
BEGIN
  IF Log THEN
    addr := SYSTEM.ADDRESS(a);
    IF addr.SEGMENT = 0F000H THEN
      SYSTEM.GETREG(SYSTEM.BP,BP.off);
      SYSTEM.GETREG(SYSTEM.SS,BP.seg);
      SaveAction(BP, FALSE, addr, 0:0, size);
    END; (* if addr.SEGMENT *)
  END;
  EMS.EMSDealloc(a, size);
END EMDealloc;


BEGIN (* module *)
  Log:=FALSE;
END DiagStorage.
(* CRC = 11494; 92 12 14 19 00 22 *)
