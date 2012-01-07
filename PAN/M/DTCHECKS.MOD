IMPLEMENTATION MODULE DTCheckSums;
(*
Copyright (c) Delta Software, 1988-1995. All rights reserved.
System:     PASS Digitization
Last Edit:  February 18, 1995 6:21 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  This module has no intrinsic value. It is used to check program operation
  by checking data validity.

  Set and compare a checksum of the contents of a digitized data buffer.
  Maintain checksums in one fifo circular array per channel.
  If the checksum production gets too far ahead of checksum consumption
  (checking), then production will be halted permanently, and consumption
  will be halted when supply vanishes.

  (Future enhancement possible: resume production when consumption recovers.
  Not urgent, because if consumption is far behind, then buffer validity
  will be pretty well tested in the process of using up the supply.)

Revision History:
  May 19, 1988 - first draft
  July 6, 1988 - allocate table on heap to save overlay data space.   
  July 9, 1988 - allow check arrays to wrap around, for longer checking.
  July 13, 1988 - only allocate space to channels being analyzed.
  July 29, 1988 - have initialization explicit, not implicit. 
  August 14, 1989 - fix potential mem leakage in deallocating checksumarray;
    may need to deallocate array for channel which is not "ok". 
  August 25, 1989 - replace Storage with VStorage
  August 26, 1989 - handle memory shortage error better.
  October 31, 1989 - fix bug when not enough memory avail for checksum.
  November 1-7, 1989 - make checksums card, not long, but twice as many.
    Also don't halt consumption until supply is exhausted.
  February 11, 1990 - initialize only if "saveDigData", not if "inUse".
    (enhancement for channels digitized but not saved to disk; no checksum
    needed for this).
  August 30, 1990 - change DTChannels references to include qualifier .CHI.
  October 21, 1990 -change DTChannels references to include qualifier .OCH.
  November 2, 1990 - use PDITermProc instead of RTSMain.
  December 1, 1990 - use EMS memory instead of DOS mem.
  March 13, 1991 - replace PDITermProc with OvlTermProc.
  April 9, 1991 - optimize (& no error checks) inner loop.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use OCH.doAnalysis, not CalibrateScale to see if anal is happening.
  July 14, 1994 - use NativeChanRange instead of ChanRange, to avoid
    unnecessary storage allocation.
  February 15, 1995 - Before flagging checksum error, see if checksum
    production was actually implicitly turned off, i.e. if saveDigData
    was turned off behind our backs.
  February 18, 1995 - fix bug from 2/15: must unlock EMS in that case.
*)
FROM SYSTEM IMPORT SIZE;
IMPORT VStorage;
IMPORT PassTypes, DTChannels, OvlTermProc, PassError;

CONST
  ArrayMax  = 2000;          (* Number of checksums storable per channel *)

TYPE
  ArrayIndex    = [1..ArrayMax];
  CheckSumType  = CARDINAL;
  CheckSumArray = ARRAY ArrayIndex OF CheckSumType;
CONST
  ArraySize = SIZE(CheckSumArray);

VAR
  cs : ARRAY PassTypes.NativeChanRange OF
    RECORD
      csHandle   : VStorage.MemHandle; (* handle to cksum array for chan. *)
      setIndex   : ArrayIndex;         (* points to next chksum to produce *)
      chkIndex   : ArrayIndex;         (* points to next chksum to consume *)
      supply     : CARDINAL;           (* only used when no production. *)
      production : BOOLEAN;            (* whether still occuring *) 
      consumption: BOOLEAN;            (* whether still occuring *)
      allocated  : BOOLEAN;            (* whether memory was allocated. *)
    END; (* record  *)


PROCEDURE InitCheckSums;
  (* Initialize checksum arrays, depending on what channels will be used. *)
VAR
  chan : PassTypes.NativeChanRange;
BEGIN (* procedure InitCheckSums *)
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH cs[chan] DO
      production := FALSE;
      consumption:= FALSE;
      allocated  := FALSE;
      VStorage.NilHandle(csHandle);
    END; (* with cs *)
  END; (* for chan *)
  OvlTermProc.Install( DisposeCSTable);
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH cs[chan] DO
      WITH DTChannels.CHI.ChannelInfo[chan] DO   (* OCH *)
        IF OCH.saveDigData AND OCH.doAnalysis THEN
          IF VStorage.AllocMem( csHandle, ArraySize) THEN
            allocated  := TRUE;
            production := TRUE;
            consumption:= TRUE;
            setIndex := 1;
            chkIndex := 1;
          ELSE
            PassError.MemoryShortage(
                " PAN buffer checksum arrays. ", FALSE (* not fatal *) );
            (* If user permits program to continue, don't try for more bufs: *)
            RETURN;
          END; (* if VStorage.AllocMem *)
        END; (* if OCH.saveDigData *)
      END; (* with DTChannels.CHI.ChannelInfo *)
    END; (* with cs *)
  END; (* for chan *)
END InitCheckSums; (* procedure *)



PROCEDURE CheckSum( pData : PassTypes.PSamples; nSamp : CARDINAL)
                  : CheckSumType;
  VAR
    total : CheckSumType;
    i  : CARDINAL;
BEGIN (* procedure CheckSum *)
  total := VAL(CheckSumType, 0);
  (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)
  FOR i := 0 TO nSamp-1 DO
    (*$R-*)                  (* permit wraparound on checksum overflow. *)
    INC(total, pData^[i]);
    (*$R=*)
  END; (* for i *)
  (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)
  RETURN total;
END CheckSum; (* procedure *)


PROCEDURE SetCheckSum
          ( channel : CARDINAL;        (* in *)
            pIn     : PassTypes.PSamples;        (* in *)
            nSamp   : CARDINAL);       (* in *)
  (* Produces checksum for the data in the next buffer for this channel. *)
  (* If there is no room in the checksum array, sets production to FALSE, *)
  (* and sets supply in preparation for counting final consumption. *)
  VAR
    i : ArrayIndex;
    pCheckSum : POINTER TO CheckSumArray;
BEGIN (* procedure SetCheckSum *)
  IF channel > PassTypes.MaxNativeChanNum THEN HALT END;
  WITH cs[channel] DO
    IF production THEN
      i := setIndex;           (* note: this is the index about to be used. *)
      pCheckSum := VStorage.LockMem( csHandle);
      pCheckSum^[i] := CheckSum(pIn, nSamp);      (* produce a new checksum *)
      VStorage.UnLockMem( csHandle);
      IF i=ArrayMax THEN       (* increment index for next production *)
        i := 1;
      ELSE
        INC(i);
      END; (* if i=ArrayMax *)
      setIndex := i;
      IF i = chkIndex THEN
        (* Note: this way we may not produce quite as much, but we avoid *)
        (* the confusion of setIndex = checkIndex when array empty. *)
        production  := FALSE;  (* Stop! or you will overwrite unused chksum. *)
        supply      := ArrayMax; (* Will consume existing checksums. *)
      END; (* if i *)
    END; (* if production *)
  END; (* with cs *)
END SetCheckSum; (* procedure *)



PROCEDURE CheckCheckSum
          ( channel : CARDINAL;        (* in *)
            pIn     : PassTypes.PSamples;        (* in *)
            nSamp   : CARDINAL);       (* in *)
  (* Check the checksum for the data for the next buffer for this channel. *)
  (* If production has been stopped, only consumes the remaining supply. *)
  VAR
    i   : ArrayIndex;
    sum : CheckSumType;
    pCheckSum : POINTER TO CheckSumArray;
    checkOK : BOOLEAN;
BEGIN (* procedure CheckCheckSum *)
  IF channel > PassTypes.MaxNativeChanNum THEN HALT END;
  WITH cs[channel] DO
    IF consumption THEN
      i := chkIndex;
      sum := CheckSum(pIn, nSamp);
      pCheckSum := VStorage.LockMem( csHandle);
      checkOK := pCheckSum^[i] = sum;
      VStorage.UnLockMem( csHandle);
      IF NOT checkOK THEN
        IF NOT DTChannels.CHI.ChannelInfo[channel].OCH.saveDigData  THEN
          (* checksum production was turned off behind our backs! *)
          production := FALSE;
          consumption := FALSE;
          RETURN;
        END;
        HALT;        (* total does not match original total; suspicious. *)
      END; (* if CheckSums *)
      IF i=ArrayMax THEN       (* increment index for next consumption *)
        chkIndex := 1;
      ELSE
        chkIndex := i+1;
      END; (* if i=ArrayMax *)
      IF NOT production THEN
        DEC(supply);
        IF supply=0 THEN
          consumption := FALSE;
        END; (* if supply=0 *)
      END; (* if NOT *)
    END; (* if consumption *)
  END; (* with cs *)
END CheckCheckSum; (* procedure *)



PROCEDURE DisposeCSTable;
VAR
  chan : PassTypes.NativeChanRange;
BEGIN (* procedure DisposeCSTable *)
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH cs[chan] DO
      production := FALSE;
      consumption:= FALSE;
      IF allocated THEN
        VStorage.DeallocMem( csHandle, ArraySize);
        allocated := FALSE;
      END; (* if allocated *)
    END; (* with cs *)
  END; (* for chan *)
END DisposeCSTable; (* procedure *)


END DTCheckSums. (* implementation module *)
(* CRC = 45985; 95 02 18 06 21 40 *)
