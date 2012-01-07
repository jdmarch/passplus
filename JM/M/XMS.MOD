IMPLEMENTATION MODULE XMS;
(*
Copyright (c) Delta Software, 2007. All rights reserved.
System:     PASS PLUS
Last Edit:  September 6, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  XMS (Extended Memory Specification) access
  May require /numhandles=XXX after himem.sys in config.nt
  Default is 32, maximum might be 128?

Resources:
http://www.brain.uni-freiburg.de/~klaus/pascal/sources/xms.pas
http://www.frontiernet.net/~fys/faq/gen2.txt quoted here:
XMS usage - short recipe:
1.  Verify have at least 286 (pushf; pop AX; test AX,AX; js error).
2.  Verify vector 2Fh set (DOS 3+ sets it during boot).
3.  AX=4300h, Int 2Fh, verify AL=80h (means XMS installed).
4.  AX=4310h, Int 2Fh, save ES:BX as dword XmsDriverAddr.
5.  AH=8, call [XmsDriverAddr] - returns ax=largest free XMS memory
    block size in kB (0 if error).
    [*** JDM: actually ax=total, dx=largest]
6.  AH=9, DX=required size in kB, call [XmsDriverAddr] - allocates
    memory (returns handle in DX - save it).
7.  AH=0Bh, DS:SI->structure {
        dword size (in bytes and must be even),
        word source_handle,
        dword source_offset,
        word destination_handle,
        dword destination_offset }
    (if any handle is 0, the "offset" is Real Mode segment:offset)
8.  AH=0Fh, BX=new size in kB, DX=handle, call [XmsDriverAddr] - changes
    memory block size (without losing previous data).
9.  AH=0Ah, DX=handle, call [XmsDriverAddr] - free handle and memory.

Initially, should process #1-#6, then can use #7 to put data in/get data
from XMS memory, or #8 to change XMS memory block size.  On exit, use #9
to free allocated memory and handle.

Hint:  handle cannot be 0, since zero is used as "no handle allocated"
value.
Errors for XMS calls (except AH=7 - Query A20) are signaled by AX=0.
Error code returned in BL, few codes can check for are:
    80h - not implemented,
    81h - VDISK detected (and it leaves no memory for XMS),
    82h - A20 error (e.g., fail to enable address line A20),
    A0h - all allocated,
    A1h - all handles used,
    A2h - invalid handle,
    A3h/A4h - bad source handle/offset,
    A5h/A6h - bad destination handle/offset,
    A7h - bad length,
    A8h - overlap (on copy, with source > destination - otherwise ok.),
    A9h - parity error (hardware error in memory),
    Abh - block is locked,
    00h - OK

Revision History:
  August 21-22, 2007 - new
  September 6, 2007 - remove 2 calls to internal proc AsserNoError with
    proc-specific inline code. Use TFatalEnum instead of boolean.
*)
IMPORT SYSTEM;
IMPORT StrEdit2;
IMPORT PassError, DiagLog;

VAR
  XMSInstalled : BOOLEAN;
  XMSDriver : PROC;

PROCEDURE Init;
(* check whether XMS driver exists; if it does, save XMS Driver address *)
VAR
  checkResult : SYSTEM.BYTE;
  driverLocal : SYSTEM.ADDRESS;
BEGIN
  XMSInstalled := FALSE;
  (* test that XMS driver is installed *)
  SYSTEM.SETREG(SYSTEM.AX, 4300h);
  SYSTEM.SWI(2FH);
  SYSTEM.GETREG(SYSTEM.AX, checkResult);
  IF (ORD(checkResult) = 80h) THEN
    (* Get address of XMS Driver access routine *)
    SYSTEM.SETREG(SYSTEM.AX, 4310h);
    SYSTEM.SWI(2FH);
    SYSTEM.GETREG(SYSTEM.BX, driverLocal.OFFSET);
    SYSTEM.GETREG(SYSTEM.ES, driverLocal.SEGMENT);
    XMSDriver := PROC(driverLocal);
    XMSInstalled := TRUE;
  END;
END Init;

PROCEDURE Check( VAR maxAvail, totAvail : CARDINAL);
(* Return max contiguous and total available XMS in KB *)
VAR
  maxLocal, totLocal : CARDINAL;
BEGIN
  IF NOT XMSInstalled THEN
    maxAvail := 0;
    totAvail := 0;
    RETURN;
  END;
  (* Get total and max contiguous XMS available *)
  SYSTEM.SETREG(SYSTEM.AX,0800h);
  XMSDriver;
  SYSTEM.GETREG(SYSTEM.DX, maxLocal);
  SYSTEM.GETREG(SYSTEM.AX, totLocal);
  maxAvail := maxLocal;
  totAvail := totLocal;
END Check;

TYPE
  TFatalEnum = (NotFatal,IsFatal);

PROCEDURE LogError(
  str : ARRAY OF CHAR;
  errorWord : CARDINAL;
  fatalEnum : TFatalEnum);
(* if fatal, terminates program *)
  PROCEDURE HexDig(n : CARDINAL) : CHAR;
  BEGIN
    IF n<10 THEN
      RETURN CHR(ORD("0") + n);
    ELSE
      RETURN CHR(ORD("A") + n-10);
    END;
  END HexDig;
VAR
  errorByte : CARDINAL;
  hex : ARRAY[0..3] OF CHAR;
  msgStr : ARRAY [0..30] OF CHAR;
BEGIN
  hex := "??h";
  errorByte := errorWord MOD 100H;
  hex[0] := HexDig(errorByte DIV 10H);
  hex[1] := HexDig(errorByte MOD 10H);
  StrEdit2.Concat4("XMS ", str, " error ", hex, msgStr);
  IF fatalEnum=IsFatal THEN
    DiagLog.MoreLog;
  END;
  DiagLog.MsgEOL(msgStr);
  IF fatalEnum=IsFatal THEN
    DiagLog.Save;
    PassError.FatalError1(msgStr);
  END;
END LogError;

PROCEDURE AssertXMSInstalled;
BEGIN
  IF NOT XMSInstalled THEN
    LogError("not installed", 0, IsFatal);
  END;
END AssertXMSInstalled;


PROCEDURE Alloc( sizeKB : CARDINAL; VAR handle : XMSHandle) : BOOLEAN;
(* Allocate XMS and return handle. *)
  VAR
    handleLocal : XMSHandle;
    errorWord : CARDINAL;
BEGIN
  AssertXMSInstalled;
  SYSTEM.SETREG(SYSTEM.DX, sizeKB);
  SYSTEM.SETREG(SYSTEM.AX, 0900h);
  XMSDriver;
  SYSTEM.GETREG(SYSTEM.DX, handleLocal);
  SYSTEM.GETREG(SYSTEM.BX, errorWord);
  IF handleLocal=0 THEN
    LogError("Alloc", errorWord, NotFatal);
    RETURN FALSE;
  END;
  handle := handleLocal;
  RETURN TRUE;
END Alloc;

PROCEDURE Resize( handle : XMSHandle; newSizeKB : CARDINAL) : BOOLEAN;
  VAR
    errorWord, errorFlag : CARDINAL;
BEGIN
  AssertXMSInstalled;
  SYSTEM.SETREG(SYSTEM.DX, handle);
  SYSTEM.SETREG(SYSTEM.BX, newSizeKB);
  SYSTEM.SETREG(SYSTEM.AX, 0F00h);
  XMSDriver;
  SYSTEM.GETREG(SYSTEM.BX, errorWord);
  SYSTEM.GETREG(SYSTEM.AX, errorFlag);
  IF errorFlag = 0 THEN
    LogError("Resize", errorWord, NotFatal);
    RETURN FALSE
  END;
  RETURN TRUE;
END Resize;

PROCEDURE Dealloc( handle : XMSHandle);
  VAR
    errorWord, errorFlag : CARDINAL;
BEGIN
  AssertXMSInstalled;
  SYSTEM.SETREG(SYSTEM.DX, handle);
  SYSTEM.SETREG(SYSTEM.AX, 0A00h);
  XMSDriver;
  SYSTEM.GETREG(SYSTEM.BX, errorWord);
  SYSTEM.GETREG(SYSTEM.AX, errorFlag);
  IF errorFlag = 0 THEN
    LogError("dealloc", errorWord, IsFatal);
  END;
END Dealloc;

PROCEDURE CopySub(
  sourceHandle : XMSHandle;
  sourceOffset : LONGINT;
  destHandle : XMSHandle;
  destOffset : LONGINT;
  size : LONGINT
  );
(*$A-*)
VAR
  moveInfo : RECORD
    size : LONGINT;
    sourceHandle : XMSHandle;
    sourceOffset : LONGINT;
    destHandle : XMSHandle;
    destOffset : LONGINT;
  END;
(*$A=*)
  infoAddr : SYSTEM.ADDRESS;
  dataSegmentAddr : SYSTEM.ADDRESS;
  errorWord, errorFlag : CARDINAL;
BEGIN
  AssertXMSInstalled;
  IF ODD(size) THEN
    DiagLog.Long(size);
    LogError("copy odd size", 0, IsFatal);
  END;
  moveInfo.size := size;
  moveInfo.sourceHandle := sourceHandle;
  moveInfo.sourceOffset := sourceOffset;
  moveInfo.destHandle := destHandle;
  moveInfo.destOffset := destOffset;

  (* Coax the call to DriverAddr, below, to use ES, not DS. *)
  dataSegmentAddr := SYSTEM.ADR(XMSDriver);
  SYSTEM.SETREG(SYSTEM.ES, dataSegmentAddr.SEGMENT);
  infoAddr := SYSTEM.ADR(moveInfo);
  SYSTEM.SETREG(SYSTEM.DS, infoAddr.SEGMENT);
  SYSTEM.SETREG(SYSTEM.SI, infoAddr.OFFSET);
  SYSTEM.SETREG(SYSTEM.AX, 0B00h);
  XMSDriver;
  SYSTEM.GETREG(SYSTEM.BX, errorWord);
  SYSTEM.GETREG(SYSTEM.AX, errorFlag);
  IF errorFlag = 0 THEN
    LogError("copy", errorWord, IsFatal);
  END;
END CopySub;

PROCEDURE CopyToXMS(
  sourceAddr : SYSTEM.ADDRESS;
  destHandle : XMSHandle;
  destOffset : LONGINT;
  size : LONGINT);
 (* size is in bytes and must be even. *)
BEGIN
  CopySub( 0, LONGINT(sourceAddr), destHandle, destOffset, size);
END CopyToXMS;

PROCEDURE CopyFromXMS(
  sourceHandle : XMSHandle;
  sourceOffset : LONGINT;
  destAddr : SYSTEM.ADDRESS;
  size : LONGINT);
 (* size is in bytes and must be even. *)
BEGIN
  CopySub( sourceHandle, sourceOffset, 0, LONGINT(destAddr), size);
END CopyFromXMS;

PROCEDURE CopyWithinXMS(
  sourceHandle : XMSHandle;
  sourceOffset : LONGINT;
  destHandle : XMSHandle;
  destOffset : LONGINT;
  size : LONGINT);
 (* size is in bytes and must be even. *)
BEGIN
  CopySub( sourceHandle, sourceOffset, destHandle, destOffset, size);
END CopyWithinXMS;

BEGIN (* module XMS *)
  Init;
END XMS.
(* CRC = 16826;107 09 07 16 16 22 *)
