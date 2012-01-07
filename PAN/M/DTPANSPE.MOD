IMPLEMENTATION MODULE DTPanSpecs;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     PASS
Last Edit:  April 2, 1995 9:06 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Contains specifications for signal analysis.
  Used for inter-task communication (between setup and digitization.)

Revision History:
  March 16, 1990 - extracted from DTChannels.
  August 30, 1990 - add Save and Restore, for keeping specs in MailBox.
  September 17, 1990 - use simpler params for MailBox2.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  July 14-15, 1994 - use VirtualArrays instead of one huge array of specs.
    Also qualify PanSpecsType record with shorthand PSP.
    New proc GetSpecPtr.
  March 2, 1995 - Don't export virtual array; instead, new procs Get and Put.
  March 15, 1995 - modify internal proc ElemSize to include FFT bands.
  April 2, 1995 - Add BandTypeEnum, and procs BandOffset, BandValue, BandCount,
    to replace BandOffset constants.
*)
IMPORT SYSTEM;
IMPORT RTSMain;
IMPORT LowLevel;
IMPORT VirtArrays;
IMPORT PassTypes;

CONST
  PanSpecsInfoMailName="DTPanSpecs";

VAR
  (* This virtual array is allocated during initialization of PassDigSetup;
    filled, saved, and disposed of during PassDigSetup; reallocated,
    restored, used, and disposed of during initialization of PassDigitization.
  *)
  PanSpecsVirtArray   : VirtArrays.VirtualArray;
  virtArrayExists : BOOLEAN;


PROCEDURE InitPanSpecs;
  (* Initialize PanSpecsVirtArray, which will initially have no elements. *)
BEGIN
  DisposePanSpecs;
  VirtArrays.New( PanSpecsVirtArray, PassTypes.MaxChanNum);
  virtArrayExists := TRUE;
END InitPanSpecs;


PROCEDURE DisposePanSpecs;
  (* Dispose of all storage associated with the pan specifications array. *)
BEGIN
  IF virtArrayExists THEN
    VirtArrays.Dispose( PanSpecsVirtArray);
    virtArrayExists := FALSE;
  END;
END DisposePanSpecs;


PROCEDURE ElemSize( VAR spec : PanSpecType) : CARDINAL;
BEGIN
  RETURN SYSTEM.SIZE(PanSpecType) - 
         ( HIGH(spec.PSP.allBands) - 
           (spec.PSP.ZC.nBands  + spec.PSP.DZ.nBands + spec.PSP.FFT.nBands +
            NKindsOfBands
           )
         )
         * SYSTEM.SIZE(APanBand);
END ElemSize;


PROCEDURE Put
          (     chan : PassTypes.ChannelRange;
            VAR spec : PanSpecType
          );
BEGIN
  VirtArrays.PutAdr( PanSpecsVirtArray, chan,
                     SYSTEM.ADR(spec), ElemSize( spec));
END Put;


PROCEDURE GetSpecPtrAndCount
          (     chan : PassTypes.ChannelRange;
            VAR psp  : PanSpecPtrType;
            VAR bytes: CARDINAL
          )          : BOOLEAN;
BEGIN 
  RETURN VirtArrays.GetAdr( PanSpecsVirtArray, chan, psp, bytes) AND
         (ElemSize( psp^) = bytes);
END GetSpecPtrAndCount;

  
PROCEDURE Get
          (     chan : PassTypes.ChannelRange;
            VAR spec : PanSpecType
          )          : BOOLEAN;
  VAR
    psp   : PanSpecPtrType;
    bytes : CARDINAL;
BEGIN
  IF NOT GetSpecPtrAndCount( chan, psp, bytes) THEN
    RETURN FALSE;
  END;
  LowLevel.Move( psp, SYSTEM.ADR(spec), bytes);
  RETURN TRUE;
END Get;


PROCEDURE GetSpecPtr
          (     chan : PassTypes.ChannelRange;
            VAR psp  : PanSpecPtrType
          )          : BOOLEAN;
  (* Get a volatile pointer to the pan specs for the specified channel. *)  
  (* Returns false if no spec exists for this channel. *)
  VAR
    dum : CARDINAL;
BEGIN
  RETURN GetSpecPtrAndCount( chan, psp, dum);
END GetSpecPtr;


PROCEDURE Save;
  (* Save the Pan specs information in the Mailbox, and disposes of them. *)
BEGIN
  (* The following call includes a Dispose, implicitly. *)
  VirtArrays.MailBoxSave( PanSpecsInfoMailName, PanSpecsVirtArray);
  virtArrayExists := FALSE;
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* Restore the Pan specs information from the Mailbox, if possible. *)
BEGIN
  DisposePanSpecs;
  virtArrayExists := 
    VirtArrays.MailBoxRestore( PanSpecsInfoMailName, PanSpecsVirtArray);
  RETURN virtArrayExists;
END Restore;


PROCEDURE BandOffset
          ( VAR panSpec      : PanSpecType;      (* in *)
                which        : BandTypeEnum      (* in *)
          )                  : CARDINAL;         (* out *)
  (* what is the index, in panSpec.PSP.allBands, of the first band of
    the specified type?
  *)
BEGIN
  CASE which OF
      Baseline : RETURN 1;
    | Deriv    : RETURN 2 + panSpec.PSP.ZC.nBands;
    | FFT      : RETURN 3 + panSpec.PSP.ZC.nBands + panSpec.PSP.DZ.nBands;
  END;
END BandOffset;


PROCEDURE BandCount
          ( VAR panSpec      : PanSpecType;      (* in *)
                which        : BandTypeEnum      (* in *)
          )                  : CARDINAL;         (* out *)
  (* what is the count, in panSpec.PSP.allBands, of bands of
    the specified type? (This will be one less than the number of
    band limits, because each band is delimited above and below.)
  *)
BEGIN
  CASE which OF
      Baseline : RETURN panSpec.PSP.ZC.nBands;
    | Deriv    : RETURN panSpec.PSP.DZ.nBands;
    | FFT      : RETURN panSpec.PSP.FFT.nBands;
  END;
END BandCount;


PROCEDURE BandValue
          ( VAR panSpec      : PanSpecType;      (* in *)
                which        : BandTypeEnum;     (* in *)
                index        : CARDINAL          (* in - 1+ *)
          )                  : APanBand;         (* out *)
  (* what is the value, in panSpec.PSP.allBands, of the "index" band of
    the specified type?
  *)
BEGIN
  RETURN panSpec.PSP.allBands[ BandOffset( panSpec, which) + index - 1];
END BandValue;


BEGIN  (* module *)
  virtArrayExists := FALSE;
  RTSMain.InstallTermProc( DisposePanSpecs);
END DTPanSpecs.
(* CRC = 34836; 95 04 02 21 06 10 *)
