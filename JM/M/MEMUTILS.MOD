IMPLEMENTATION MODULE MemUtils;
(*
Copyright (c) Delta Software, 1988-2007. All rights reserved.
System:     General
Last Edit:  August 23, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Available base memory

Revision History:
  July 6, 1988 - first draft
  December 1, 1988 - Compass (East) now imported from VWindows.
  March 16, 1991 - different parameters now returned by MemAvailable.
    Make more useful output, also include EMS in ShowMemAvailable.
  May 3, 1991 - burden on stack is too great; allocate descriptor table
    instead of having it be a local array.
  August 23, 2007 - change "EMS" to "XMS" in msg.
*)
FROM SYSTEM IMPORT ADDRESS, SIZE;
FROM NumTypes IMPORT Real8;
FROM Storage IMPORT ALLOCATE, DEALLOCATE, Available;
  (* Note, we don't use VStorage for this, no point in tracking it. *)
IMPORT EnvironUtils, StrConv, StrEdit, VStorage;
IMPORT PassError;

CONST
  MaxAlloc = 65520;

PROCEDURE MemAvailable   (* all parameters are output *)
          ( VAR unfraggedKB  : CARDINAL;
            VAR fragmentedKB : CARDINAL;
            VAR averageBlockBytes : CARDINAL;
            VAR percentFragmented : CARDINAL
          );
  (**** Due to apparent bug in Storage, we can't allocate as much as  *)
  (* Available tells we can, sometimes. This means that our estimate is *)
  (* a bit low. *)
  (* The average block size is computed as the expectation of the size *)
  (* of the block that a randomly selected byte will be in. *)
  (* I.e. it is average block size weighted by block size. *)
  (* Experimentally, we are trying expressing percent fragmentation *)
  (* as 100 - (average chunk size / max chunk size) * 100  *)
  CONST
    MaxChunks = 500;
  VAR
    nBlocks : CARDINAL;
    pDescriptors : POINTER TO ARRAY [1..MaxChunks] OF
      RECORD
        addr : ADDRESS;
        size : CARDINAL;
      END; (* record  *)
    sumBlockSizes, sumBlockSizesSquared : Real8;
    unfragMem, avgBytes : Real8;

  PROCEDURE AnotherBlock( a : ADDRESS; n : CARDINAL);
    VAR
      x : Real8;
  BEGIN (* procedure AnotherBlock *)
    IF nBlocks >= MaxChunks THEN
      RETURN;
    END; (* if nBlocks *)
    INC( nBlocks);
    WITH pDescriptors^[ nBlocks] DO
      size := n;
      addr := a;
    END; (* with descriptors *)
    x := FLOAT(n);
    sumBlockSizes := sumBlockSizes + x;
    sumBlockSizesSquared := sumBlockSizesSquared + x*x;
  END AnotherBlock; (* procedure *)

  VAR
    next : CARDINAL;
    ad   : ADDRESS;

BEGIN (* procedure MemAvailable *)
  nBlocks := 0;
  sumBlockSizes := 0.0;
  sumBlockSizesSquared := 0.0;

  pDescriptors := NIL;
  IF Available( SIZE(pDescriptors^)) THEN
    NEW(pDescriptors);
    (* Allocate blocks of maximum size: *)
    WHILE Available(MaxAlloc) DO
      ALLOCATE( ad, MaxAlloc);
      AnotherBlock( ad, MaxAlloc);
    END; (* while Available *)
    unfraggedKB := TRUNC( sumBlockSizes / 1024.0 + 0.5);

    (* Allocate smaller blocks: *)
    LOOP
      next := EnvironUtils.MemAvail(16);
      IF next >= 900*16 THEN
        (* trying to prevent failed allocation due to storage bug. *)
        DEC(next, 16);
      END; (* if next *)
      IF next > 0 THEN
        ALLOCATE( ad, next);
        AnotherBlock(ad, next);
      ELSE
        EXIT;
      END; (* if next *)
    END; (* loop  *)
  END; (* if Available *)

  fragmentedKB := TRUNC( sumBlockSizes / 1024.0 + 0.5) - unfraggedKB;
  IF sumBlockSizes = 0.0 THEN
    avgBytes := 0.0;
  ELSE
    avgBytes     := sumBlockSizesSquared / sumBlockSizes;
  END; (* if sumBlockSizes *)
  averageBlockBytes := TRUNC( avgBytes + 0.5);
  percentFragmented := 100 - TRUNC(100.0 * avgBytes / FLOAT(MaxAlloc) + 0.5);

  (* Deallocate all blocks: *)
  WHILE nBlocks > 0 DO
    WITH pDescriptors^[nBlocks] DO
      DEALLOCATE( addr, size);
    END; (* with descriptors *)
    DEC(nBlocks);
  END; (* while nBlocks *)
  IF pDescriptors # NIL THEN
    DISPOSE(pDescriptors);
  END; (* if pDescriptors *)
END MemAvailable; (* procedure *)


PROCEDURE ShowMemAvailable;
  (* Display available memory in a box *)
  VAR
    msgStr : ARRAY [0..120] OF CHAR;
    unfrag, frag, avg, percentFrag, emsKB: CARDINAL;

  PROCEDURE AddToMsg( str1 : ARRAY OF CHAR;
                      num, ndigs : CARDINAL;
                      str2 : ARRAY OF CHAR);
    VAR
      numStr : ARRAY [0..8] OF CHAR;
  BEGIN (* procedure AddToMsg *)
    StrEdit.Append( msgStr, str1);
    StrConv.CardinalToStr( num, ndigs, numStr);
    StrEdit.Append( msgStr, numStr);
    StrEdit.Append( msgStr, str2);
  END AddToMsg; (* procedure *)

BEGIN (* procedure AddToMsgMemAvailable *)
  MemAvailable( unfrag, frag, avg, percentFrag);
  msgStr := "";
  AddToMsg( "DOS memory available:", unfrag + frag, 4, " KB ");
  AddToMsg( "(", percentFrag, 3,  "% fragmentation).       ");
  IF VStorage.UsingEms() THEN
    emsKB := VAL(CARDINAL, ( VStorage.AvailMem() + 512L )  DIV 1024L);
  ELSE
    emsKB := 0;
  END; (* if VStorage.UsingEMS *)
  AddToMsg("XMS mem available: ", emsKB , 5, " KB");
  PassError.MessageBox1( msgStr);
END ShowMemAvailable; (* procedure *)

END MemUtils. (* implementation module *)
(* CRC = 11129;107 08 23 00 04 08 *)
