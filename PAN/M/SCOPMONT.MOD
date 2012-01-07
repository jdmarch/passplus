IMPLEMENTATION MODULE ScopMontage;
(*
Copyright (c) Delta Software, 1990-2000
System:     PASS Plus
Last Edit:  March 22, 2000 6:07PM
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description:
  Defines the data structures used to support the screen montage of raw channel
  data.

Revision History:
  August 12, 1990 - mbc.  Created.
  September 24, 1990 - mbc.  Add Save and Restore for Mailbox use.
  September 26, 1990 - mbc.  InitMontageSpecs -> AllocMontageSpecs.
    Variant record to deal with type incompatibility with MailBox2.
  October 8, 1990 - mbc.  Change testing conditions in AllocMontSpecs and
    DisposeMontSpecs.
  October 28, 1990 - mbc.  Removed montCount from Save and Restore;
    substitute global nMontages.  Add new block.
  October 31, 1990 - mbc.  Add mailbox names.
  November 1, 1990 - mbc.  Add termproc to release memory.
  December 1, 1990 - correct range type for nChannels param in Alloc.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  April 11, 1993 - new MontChanRange and related types and constants.
  November 19, 1994 - in Save/Restore, use record SCM, not panelWidthSecs.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
  March 22, 2000 - New procs ValidateLo/HiFilterLimit.
*)
(* Logi *)
IMPORT SYSTEM, RTSMain;
(* PMI *)
IMPORT VStorage;
(* JM *)
IMPORT MailBox2;
(* PASS *)
IMPORT PassError, DTChannels;


CONST
  MontageMailName = "ScopMontage";     (* label for mailbox system *)
  PanelWidthMailName = "MontPanelWidth";  (* panel width for all montages *)

PROCEDURE AllocMontageSpecs
          (     whichMont : MontageRange;        (* montage to allocate *)
                nChannels : MontChanCount        (* size *)
          );
  (* Allocate storage for montageSpecs, one montage at a time. *)
  (* Space for channels used is computed, stored, and allocated. *)
  (* Note that storage may have been previously allocated and not released *)
  (* due to some validation error, etc. *)
  VAR
    newSize : CARDINAL;      (* to compare with existing size *)

BEGIN
  (* Compute the amount of storage required *)
  (* Make sure storage size is for word-aligned structures *)
  newSize := (((SYSTEM.SIZE( MontRecType ) + 1) DIV 2) * 2) +
             SYSTEM.SIZE( CARDINAL ) +
             nChannels * (((SYSTEM.SIZE( MontageChannel ) + 1) DIV 2) * 2);
  IF (montageSizes[ whichMont ] # 0) AND (newSize # montageSizes[ whichMont ])
  THEN
    (* deallocate if not the same size *)
    VStorage.DosDealloc( montageSpecs.montPtrArray[ whichMont ],
                         montageSizes[ whichMont ]);
    montageSizes[ whichMont ] := 0;
  END;
  IF montageSizes[ whichMont ] = 0 THEN
    (* storage must be allocated, since either new montage or new size *)
    IF NOT VStorage.DosAvail( newSize ) THEN
      PassError.MemoryShortage
                ( " initialization of montage structures", TRUE ); (* FATAL *)
    END;
    VStorage.DosAlloc( montageSpecs.montPtrArray[ whichMont ], newSize );
    montageSizes[ whichMont ] := newSize;
  END;
END AllocMontageSpecs;


PROCEDURE InitMontageStorage;
  (* set all montage pointers to NIL and sizes to 0 *)
  (* can only be called when no storage has been allocated, or will cause *)
  (* memory LEAK. *)
  VAR
    montIndx : MontageRange;
BEGIN
  FOR montIndx := 1 TO MaxMontNum DO
    montageSpecs.montPtrArray[ montIndx ] := NIL;
    montageSizes[ montIndx ] := 0;
  END;
END InitMontageStorage;


PROCEDURE DisposeMontSpecs;
  (* Get rid of storage allocated for montageSpecs *)
  (* Only needs to be called once after data has been sent to mailbox or *)
  (* upon overlay exit. *)
  VAR
    montIndx : MontageRange;
BEGIN
  FOR montIndx := 1 TO MaxMontNum DO
    IF montageSizes[ montIndx ] # 0 THEN
      VStorage.DosDealloc( montageSpecs.montPtrArray[ montIndx ],
                           montageSizes[ montIndx ] );
      montageSizes[ montIndx ] := 0;
    END;
  END;
END DisposeMontSpecs;


PROCEDURE Save;
  (* Save the montage information in the Mailbox. *)
BEGIN
  MailBox2.PutFixed( PanelWidthMailName, SCM);
  MailBox2.PutManyBlocks( MontageMailName, nMontages, montageSpecs.addrEquiv,
                          montageSizes );
  DisposeMontSpecs;          (* storage no longer needed after mailbox put *)
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* Restore the montage information from the Mailbox, if possible. *)
  VAR
    montIndx : MontageRange;
BEGIN
  (* trouble if any montageSpecs or montageSizes are non-NIL/zero: *)
  (* they are about to be overwritten! *)
  FOR montIndx := 1 TO MaxMontNum DO
    IF (montageSpecs.montPtrArray[ montIndx ] # NIL) OR
       (montageSizes[ montIndx ] # 0)
    THEN
      HALT;     (* internal inconsistency - these should have been cleared *)
    END;
  END;

  RETURN( MailBox2.GetFixed( PanelWidthMailName, SCM) AND
          MailBox2.GetManyBlocks( MontageMailName, nMontages,
                                  montageSpecs.addrEquiv, montageSizes )
        );
END Restore;


PROCEDURE FilterSetSub( cut, relMax, tenPower : REAL; digChan : CARDINAL;
                        VAR scaled : CARDINAL
                      ) : BOOLEAN;
  VAR
    samHz, relCut, cutTimes10power : REAL;
BEGIN
  samHz := FLOAT(DTChannels.CHI.ChannelInfo[digChan].OCH.sampleFreq);
  relCut := cut / samHz;
  cutTimes10power := cut * tenPower;
  IF (relCut > relMax)
    OR (cutTimes10power > FLOAT(MAX(CARDINAL)-1) )
    OR (cutTimes10power < 0.0)
  THEN
    RETURN FALSE;
  END;
  scaled := TRUNC(cutTimes10power + 0.5);
  RETURN TRUE;
END FilterSetSub;


PROCEDURE ValidateLoFilterLimit( cut : REAL; digChan : CARDINAL;
                                 VAR scaled : CARDINAL ) : BOOLEAN;
  (* if valid, sets scaled result *)
BEGIN
  RETURN FilterSetSub( cut, LoFilterRelativeMax, 1000.0, digChan,
                       scaled);
END ValidateLoFilterLimit;

PROCEDURE ValidateHiFilterLimit( cut : REAL; digChan : CARDINAL;
                                 VAR scaled : CARDINAL ) : BOOLEAN;
  (* if valid, sets scaled result *)
BEGIN
  RETURN FilterSetSub( cut, HiFilterRelativeMax, 10.0, digChan,
                       scaled);
END ValidateHiFilterLimit;


BEGIN  (* module ScopMontage *)
  RTSMain.InstallTermProc( DisposeMontSpecs );
  InitMontageStorage;
END ScopMontage. (* implementation module *)
(* CRC = 23109;100 03 22 20 04 44 *)
