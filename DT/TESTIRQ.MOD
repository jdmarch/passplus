MODULE TestIRQ;
(*
Last Edit:  April 22, 1988 8:54 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

  Why does loading an overlay prevent IRQ5 from being enabled?
*)
FROM SYSTEM IMPORT INWORD;
FROM RTSMain IMPORT Status;
IMPORT Devices;
IMPORT Overlay;

VAR
  IRQbits : BITSET;
  id   : Overlay.OverlayId;
  done : Overlay.ErrorCode;
  status:Status;
CONST
  IRQ = 5;

BEGIN (* module TestIRQ *) 
  Devices.SetDeviceStatus( IRQ, TRUE);
  id := Overlay.InstallOverlay( "dummy.ovl", done, status);
  Devices.SetDeviceStatus( IRQ, FALSE);
  Devices.SetDeviceStatus( IRQ, TRUE);
  INWORD( 21h, IRQbits);
  IF IRQ IN IRQbits THEN
    HALT;
  END; (* if 5 *)
END TestIRQ. (* module *)

