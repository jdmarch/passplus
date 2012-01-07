MODULE Dsk2File;
(*
Copyright (c) Delta Software, 2002. All rights reserved.
System:     Stand-alone utility
Last Edit:  November 12, 2002
Author:     Jonathan March
Language:   Logitech Modula-2

Description: Copy the raw contents of a disk to a file.

For Dos 5 functions, see:
 http://www.clipx.net/ng/dos5/index.php


Revision History:
  November 12, 2002 - new
*)
IMPORT SYSTEM, Break, Terminal;
IMPORT StringIO, FileIO, EnvironUtils, LowLevel, Critical, ErrorManager;
IMPORT WriteOut;

VAR
  inDrive : CHAR;
  outHandle : CARDINAL;
  sectorSize, sectorsPerCluster, numClusters : CARDINAL;
  buffer : ARRAY [0..32*1024] OF SYSTEM.BYTE;


PROCEDURE AdjustDrive( VAR drive : CHAR ) : BOOLEAN;
BEGIN
  drive := CAP(drive);
  IF (drive < "A") OR (drive > "Z") THEN
    RETURN FALSE;
  END;
  DEC(drive, ORD("A"));
  RETURN TRUE;
END AdjustDrive;

PROCEDURE GetDriveAllocInfo
  ( drive : CHAR;
    VAR sectorSize, sectorsPerCluster, numClusters : CARDINAL
  ) : BOOLEAN;
  VAR
    rgstr : LowLevel.regpack;
BEGIN
  IF NOT AdjustDrive( drive) THEN
    RETURN FALSE;
  END;
  INC(drive);
  WITH rgstr DO
    a.h := 034C; (* Function 28 (1cH)*)
    d.l := drive;
    Critical.CallDos( rgstr);
    IF LowLevel.FlaggedError(flags) THEN
      RETURN FALSE;
    ELSE
      sectorSize := c.x;
      sectorsPerCluster := ORD(a.l);
      numClusters := d.x;
    END;
  END;
  RETURN TRUE;
END GetDriveAllocInfo;


PROCEDURE AbsoluteRead
    ( drive : CHAR; firstSector : LONGINT; numSectors : CARDINAL;
      ptr : SYSTEM.ADDRESS) : StringIO.ErrorMessage;
VAR
    (*$A-*)
    rgstr : LowLevel.regpack;
    diskIOParams :
    RECORD
      sectorNum : LONGINT;
      sectorsPerRead : CARDINAL;
      bufferPtr : SYSTEM.ADDRESS;
    END;
    (*$A=*)
BEGIN
  IF NOT AdjustDrive( drive) THEN
    RETURN StringIO.UnknownDisk;
  END;
  WITH diskIOParams DO
    sectorNum := firstSector;
    sectorsPerRead := numSectors;
    bufferPtr := ptr;
  END;
  WITH rgstr DO
    a.l := drive;
    c.x := 0FFFFH;
    ds := LowLevel.seg(SYSTEM.ADR(diskIOParams));
    b.x := LowLevel.ofs(SYSTEM.ADR(diskIOParams));
    LowLevel.Interrupt( 25H, rgstr);
    IF LowLevel.FlaggedError(flags) THEN
      RETURN StringIO.MessageType(a.l);
    END;
    RETURN StringIO.NoError;
  END;
END AbsoluteRead;


PROCEDURE GetParams() : BOOLEAN;
  (* Get and check parameters from the command line *)
  (* Give usage message and return FALSE if erroneous or file not found. *)
  VAR
    outFile : ARRAY [0..128] OF CHAR;
BEGIN (* procedure GetParams *)
  IF EnvironUtils.ParsedParam( 1, inDrive ) AND
     GetDriveAllocInfo( inDrive, sectorSize, sectorsPerCluster, numClusters) AND
     EnvironUtils.ParsedParam( 2, outFile )
  THEN
    WriteOut.WriteS3E( "Drive ", inDrive, ":");
    WriteOut.WriteSCE("Bytes/sector    = ", sectorSize, 5);
    WriteOut.WriteSCE("Sectors/cluster = ", sectorsPerCluster, 5);
    WriteOut.WriteSCE("Clusters/disk   = ", numClusters, 5);
    WriteOut.WriteSRE("MBytes/disk     = ", FLOAT(sectorSize) *
      FLOAT(sectorsPerCluster) * FLOAT(numClusters) / (1024.0*1024.0),
      11,3);
    WriteOut.WriteS2E("Output file     = ", outFile);
    StringIO.PrintMessage( FileIO.CreateFile( outHandle, outFile));
    RETURN TRUE;
  END; (* if ParsedParam *)
  WriteOut.WriteSE( "Dsk2File copies all sectors of a FAT-16 drive to a specified new file." );
  WriteOut.WriteSE( "Usage is:  Dsk2File DriveIn fileOut" );
  RETURN FALSE;
END GetParams; (* procedure *)

PROCEDURE DoCopy;
  VAR
    sectorNum : LONGINT;
    clustersPerRead : CARDINAL;
    sectorsPerRead : CARDINAL;
    clustersRemaining : CARDINAL;
    count80 : CARDINAL;
BEGIN
  (* read whole clusters *)
  clustersPerRead := SYSTEM.SIZE(buffer) DIV (sectorSize * sectorsPerCluster);
  sectorsPerRead := clustersPerRead * sectorsPerCluster;
  clustersRemaining := numClusters;
  sectorNum := 0L;
  count80 := clustersRemaining DIV clustersPerRead DIV 80;
  INC(count80);
  WriteOut.WriteSCE("sectors/block   = ", sectorsPerRead, 5);
  WriteOut.WriteSE("");
  WriteOut.WriteSE("Press Ctrl+Break to interrupt");
  IF count80 > 4 THEN
    WriteOut.WriteSE(
    "0%-----------------25%-----------------50%-----------------75%-------------100%");
  END; (* if *)
  WHILE clustersRemaining > 0 DO
    IF clustersRemaining < clustersPerRead THEN
      sectorsPerRead := clustersRemaining * sectorsPerCluster;
      clustersRemaining := 0;
    ELSE
      DEC(clustersRemaining, clustersPerRead);
    END; (* if *)
    StringIO.PrintMessage( AbsoluteRead( inDrive, sectorNum, sectorsPerRead,
                                         SYSTEM.ADR(buffer) ) );
    StringIO.PrintMessage( FileIO.BlockWrite( outHandle, SYSTEM.ADR(buffer),
                                              sectorsPerRead * sectorSize));
    INC(sectorNum, sectorsPerRead);
    IF VAL(CARDINAL,(sectorNum DIV VAL(LONGINT,sectorsPerRead))) MOD count80 = 0 THEN
      Terminal.Write(".");
    END; (* if *)
  END; (*while *)
END DoCopy;

PROCEDURE ConfirmAbort( TheMessage: ARRAY OF CHAR ): BOOLEAN;
BEGIN
  WriteOut.WriteSE("");
  WriteOut.WriteS3E(" ***** ERROR : ", TheMessage, " *****");
  RETURN TRUE;
END ConfirmAbort;

BEGIN (* module Dsk2File *)
  ErrorManager.AbortConfirmed := ConfirmAbort;
  IF GetParams() THEN
    DoCopy;
  END; (* if *)
END Dsk2File. (* module *)
(* CRC = 56338;102 11 12 19 49 20 *)
