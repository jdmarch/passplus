(*Start of JPI directives :
(*$D DATA*)
(*$M Emstorag*)
  End of JPI directives*)

IMPLEMENTATION MODULE EMPrims;
(*
 *  EmsStorage
 *  Release 1.1
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
 *)


FROM LowLevel IMPORT regpack;

IMPORT ErrorManager;
IMPORT LowLevel;
IMPORT PosUtils;
IMPORT SYSTEM;

  PROCEDURE GetIntVector(Interrupt : CARDINAL) : SYSTEM.ADDRESS;
    VAR
      TheRegs : LowLevel.regpack;
      RtnAddr : LowLevel.Address8086;
    BEGIN
      LowLevel.Fill( SYSTEM.ADR(TheRegs), SYSTEM.TSIZE(regpack), 0C );
      TheRegs.a.h := CHR(35H);
      TheRegs.a.l := CHR(Interrupt);
      LowLevel.msdos(TheRegs);
(*
      IF LowLevel.FlaggedError(TheRegs.flags) THEN
        ErrorManager.WARN("Couldn't get EMM vector");

Commented out because JPI's int21 function causes a spurious
error message when you execute this function.  It's hard to
imagine what the error could be, anyway.

      END;
*)
      RtnAddr.seg := TheRegs.es;
      RtnAddr.off := TheRegs.b.x;
      RETURN RtnAddr.a;
    END GetIntVector;


  PROCEDURE DecodeErr(InChar : CHAR) : PrimError;
    VAR
      ErrValu : CHAR;
    BEGIN
      IF InChar=0C THEN
        RETURN EMNoError;
      ELSIF (InChar>=CHR(80H)) AND (InChar<=CHR(8FH)) THEN
      (* We test to prevent cardinal overflows below. *)
        ErrValu := CHR(ORD(InChar)-7FH);
        RETURN PrimError(ErrValu);
      ELSE
        RETURN EMErrUndefined;
      END;
    END DecodeErr;


  PROCEDURE Status() : PrimError;
  (* Tells you whether the EMM is present and whether the
     hardware is working correctly. *)
    VAR
      EMMAddr : LowLevel.Address8086;
      TheRegs : LowLevel.regpack;
      TmpStr : ARRAY [0..7] OF CHAR;
    BEGIN
      EMMAddr.a := GetIntVector(67H);
      EMMAddr.off := 000AH;
      TmpStr := 'EMMXXXX0';
      IF 0=PosUtils.PosAdr(TmpStr,EMMAddr.a,8) THEN
        LowLevel.EMInterrupt(TheRegs, 40H);
        RETURN DecodeErr(TheRegs.a.h);
      ELSE
        RETURN EMNotInstalled;
      END;
    END Status;


  PROCEDURE PageFrameAddress() : SYSTEM.ADDRESS;
(* Returns the real address of the page frame used for extended
   memory swapping *)
    VAR
      TheAddr : LowLevel.Address8086;
      TheRegs : LowLevel.regpack;
    BEGIN
      LowLevel.EMInterrupt(TheRegs, 41H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      TheAddr.seg := TheRegs.b.x;
      TheAddr.off := 0;
      RETURN TheAddr.a;
    END PageFrameAddress;


  PROCEDURE GetPageCounts(VAR TotalEmsPages, FreeEmsPages : CARDINAL);
  (* GetPageCounts gives you the number of unallocated pages as
     well as the total number of pages in expanded memory. *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      LowLevel.EMInterrupt(TheRegs, 42H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      FreeEmsPages := TheRegs.b.x;
      TotalEmsPages := TheRegs.d.x;
    END GetPageCounts;


  PROCEDURE AllocatePages(VAR NewHandle : PrimHandle; PagesWanted :
      CARDINAL);
  (* AllocatePages allocates the number of pages your program
     requests and assigns a unique EMM handle to these pages.
     The EMM handle "owns" these pages until your program
     deallocates them. *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.b.x := PagesWanted;
      LowLevel.EMInterrupt(TheRegs, 43H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      NewHandle := TheRegs.d.x;
    END AllocatePages;


  PROCEDURE MapHandlePage(TheHandle : PrimHandle; LogicalPage,
      PhysicalPage : CARDINAL);
(* Puts the specified logical page of the EM handle in the
   specified physical page so it can be accessed*)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.b.x := LogicalPage;
      TheRegs.a.l := CHR(PhysicalPage);
      TheRegs.d.x := TheHandle;
      LowLevel.EMInterrupt(TheRegs, 44H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END MapHandlePage;


  PROCEDURE DeallocatePages(TheHandle : PrimHandle);
(* Releases the EM pages allocated to the handle.  IF THIS IS NOT
   DONE WHEN A PROGRAM EXITS, THE EXPANDED MEMORY IS NOT RELEASED *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.d.x := TheHandle;
      LowLevel.EMInterrupt(TheRegs, 45H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END DeallocatePages;


(***
  PROCEDURE DecodeBCD(CodedChar : CHAR; VAR HiPart, LowPart : CARDINAL);
(* Returns the high and low digits of a Binary Coded Decimal Number *)
    VAR
      TheSet : BITSET;
    BEGIN
      HiPart := ORD(CodedChar);
      TheSet := BITSET(HiPart);
      LowLevel.ShiftRight(HiPart, 4);
      EXCL(TheSet, 7);
      EXCL(TheSet, 6);
      EXCL(TheSet, 5);
      EXCL(TheSet, 4);
      LowPart := CARDINAL(TheSet);
    END DecodeBCD;
***)


(***
  PROCEDURE GetEmmVersion(VAR MajorPart, MinorPart : CARDINAL);
(* Returns the version number of the EMM software installed *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      LowLevel.EMInterrupt(TheRegs, 46H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      DecodeBCD(TheRegs.a.l, MajorPart, MinorPart);
    END GetEmmVersion;
***)


(***
  PROCEDURE SavePageMap(TheHandle : PrimHandle);
(* Saves the Paging registers for all EMS boards.  Note that
   saving is by handle, so multiple saves cannot be done for this
   handle before a restore.  Saving is by handle so multiple
   programs or processes can save and restore properly. *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.d.x := TheHandle;
      LowLevel.EMInterrupt(TheRegs, 47H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END SavePageMap;
***)


(***
  PROCEDURE RestorePageMap(TheHandle : PrimHandle);
(* Restores the Paging registers to the state last saved with
   this handle.  See SavePageMap above. *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.d.x := TheHandle;
      LowLevel.EMInterrupt(TheRegs, 48H);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END RestorePageMap;
***)


(***
  PROCEDURE ActiveHandleCount() : CARDINAL;
(* Returns the number of active EM handles *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      LowLevel.EMInterrupt(TheRegs, 4BH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      RETURN TheRegs.b.x;
    END ActiveHandleCount;
***)


(***
  PROCEDURE PagesAllocated(TheHandle : PrimHandle) : CARDINAL;
(* Returns the number of pages allocated to an EM handle *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.d.x := TheHandle;
      LowLevel.EMInterrupt(TheRegs, 4CH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      RETURN TheRegs.b.x;
    END PagesAllocated;
***)


(***
  PROCEDURE GetAllHandles(VAR ActiveCount : CARDINAL; VAR
      HandleArray : ARRAY OF PrimHandleRecord);
(* Returns an Array of the active handles and the number of pages
   allocated to each, plus the total number of active handles
   (which equals the number of records in the Array). *)
    VAR
      TheRegs : LowLevel.regpack;
      ArrayAddr : LowLevel.Address8086;
    BEGIN
      ArrayAddr.a := SYSTEM.ADR(HandleArray);
      TheRegs.es := ArrayAddr.seg;
      TheRegs.di := ArrayAddr.off;
      TheRegs.b.x := 0;
      (* BX := 0 and CLD, to correct an  *)
      (* error in an Intel version of EMM.SYS *)
(*  CODE(0FCH); *)
      LowLevel.EMInterrupt(TheRegs, 4DH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      ActiveCount := TheRegs.b.x;
    END GetAllHandles;
***)


(***
  PROCEDURE GetEMRegisters(VAR RegArray : ARRAY OF SYSTEM.BYTE);
(* Saves the current EM paging registers in a packed format in
   RegArray *)
    VAR
      TheRegs : LowLevel.regpack;
      ArrayAddr : LowLevel.Address8086;
    BEGIN
      ArrayAddr.a := SYSTEM.ADR(RegArray);
      TheRegs.es := ArrayAddr.seg;
      TheRegs.di := ArrayAddr.off;
      TheRegs.a.l := 0C;
      LowLevel.EMInterrupt(TheRegs, 4EH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END GetEMRegisters;
***)


(***
  PROCEDURE SetEMRegisters(VAR RegArray : ARRAY OF SYSTEM.BYTE);
(* Sets the EM paging registers from the packed form stored in
   RegArray.  RegArray presumably was created previously using
   GetEMRegisters. *)
    VAR
      TheRegs : LowLevel.regpack;
      ArrayAddr : LowLevel.Address8086;
    BEGIN
      ArrayAddr.a := SYSTEM.ADR(RegArray);
      TheRegs.ds := ArrayAddr.seg;
      TheRegs.si := ArrayAddr.off;
      TheRegs.a.l := 1C;
      LowLevel.EMInterrupt(TheRegs, 4EH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END SetEMRegisters;
***)


(***
  PROCEDURE GetAndSetEMRegs(VAR GetArray, SetArray : ARRAY OF SYSTEM.BYTE);
(* Saves the current EM paging registers in GetArray, and then
   sets them to the packed form stored in SetArray.  RegArray
   presumably was created previously using GetAndSetEMRegs or
   GetEMRegisters. *)
    VAR
      TheRegs : LowLevel.regpack;
      ArrayAddr : LowLevel.Address8086;
    BEGIN
      ArrayAddr.a := SYSTEM.ADR(GetArray);
      TheRegs.es := ArrayAddr.seg;
      TheRegs.di := ArrayAddr.off;
      ArrayAddr.a := SYSTEM.ADR(SetArray);
      TheRegs.ds := ArrayAddr.seg;
      TheRegs.si := ArrayAddr.off;
      TheRegs.a.l := 2C;
      LowLevel.EMInterrupt(TheRegs, 4EH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
    END GetAndSetEMRegs;
***)


(***
  PROCEDURE SizeOfEMRegs() : CARDINAL;
(* Returns the number of bytes needed for storing the ARRAYs used
   in GetEMRegisters, SetEMRegisters, or GetAndSetEMRegs.  *)
    VAR
      TheRegs : LowLevel.regpack;
    BEGIN
      TheRegs.a.l := 3C;
      LowLevel.EMInterrupt(TheRegs, 4EH);
      EMRespond( DecodeErr( TheRegs.a.h ) );
      RETURN ORD(TheRegs.a.l);
    END SizeOfEMRegs;
***)


  PROCEDURE DefaultRespond(Err : PrimError);
    BEGIN
      CASE Err OF
        EMNoError :
        RETURN;
      | EMDriverErr :
        ErrorManager.WARN('EMDriverErr');
      | EMHWErr :
        ErrorManager.WARN('EMHWErr');
      | EMErr82 :
        ErrorManager.WARN('Undefined EM Error 82');
      | EMNoSuchHandle :
        ErrorManager.WARN('EMNoSuchHandle');
      | EMBadFunctCode :
        ErrorManager.WARN('EMBadFunctCode');
      | EMNoHandleAvail :
        ErrorManager.WARN('EMNoHandleAvail');
      | EMPageStillSaved :
        ErrorManager.WARN('EMPageStillSaved');
      | EMNotEnoughPages :
        ErrorManager.WARN('EMNotEnoughPages');
      | EMLackFreePages :
        ErrorManager.WARN('EMLackFreePages');
      | EMZeroPageReqest :
        ErrorManager.WARN('EMZeroPageReqest');
      | EMPageOutOfRange :
        ErrorManager.WARN('EMPageOutOfRange');
      | EMPhysPageOutOfR :
        ErrorManager.WARN('EMPhysPageOutOfR');
      | EMNoRoomToSave :
        ErrorManager.WARN('EMNoRoomToSave');
      | EMAlreadySaved :
        ErrorManager.WARN('EMHandleAlreadySaved');
      | EMHandlNotSaved :
        ErrorManager.WARN('EMHandleNotSaved');
      | EMNotInstalled :
        ErrorManager.WARN('EMNotInstalled');
      | EMSubFuncParam :
        ErrorManager.WARN('EMSubFuncParam');
      | EMErrUndefined :
        ErrorManager.WARN('EMErrorUndefined');
      END;
    END DefaultRespond;


  BEGIN
    EMRespond := DefaultRespond;
  END EMPrims.
(* CRC = 18007; 92 12 03 11 17 40 *)
