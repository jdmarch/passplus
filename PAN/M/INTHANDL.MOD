IMPLEMENTATION MODULE IntHandler[5]; (* see comment below re Priority # *)
(*
System:     PASS
Last Edit:  August 29, 1989 3:33 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  General-purpose interrupt handling routine, which calls
  a specified procedure variable on each interrupt.

  Not as efficient as having the handler do the work itself,
  but fine for something that only happens a few times per second.

  Note: only supports one interrupt handler, but could easily be modified
  to supprt several (possibly using an opaque type per handler defined.)

  Meaning of priority levels in Logitech implementation, on at AT:
   Prty   Disables:
    7      IRQ 0-7 (all interrupts)
    6      IRQ 1-7 (not timer)
    5      IRQ 2-7 (not timer, kbd)
    4      IRQ 3-7 (not timer, kbd, or AT interrupts 8-15)
    3      IRQ 4-7
    2      IRQ 5-7
    1      IRQ 6-7
    0      IRQ 7

  Based on sample module InputDevice in Logitech manual, chapter 8.
  Logitech does not support (as of version 3.03) IRQ 8-15 on the AT;
  one of the functions of this module is to provide that support.

Revision History:
  August 29, 1989 - extracted from DT2821 (qv)
*)

FROM SYSTEM IMPORT IOTRANSFER, TRANSFER, PROCESS, NEWPROCESS, ADDRESS, ADR,
    INWORD, INBYTE, OUTBYTE;
FROM RTSMain IMPORT InstallTermProc;
IMPORT Devices;
FROM VStorage IMPORT DosAlloc, DosDealloc, DosAvail;

TYPE IRQInfoType = 
    RECORD
      IRQNumber     : IRQRange;
      VectorNumber  : CARDINAL;
      active        : BOOLEAN;           (* has driver been activated? *)
      isrDisabled   : BOOLEAN;           (* has driver been deactivated? *)
      WSSize        : CARDINAL;
      aWorkspace    : ADDRESS;
      oldIntVector  : ADDRESS;
      oldDevStatus  : BOOLEAN;
    END; (* record  *)

VAR
  irqInfo : IRQInfoType;     (* could make an array or list or opaque def *)


(* Internal procs to compensate for Logitech's nonsupport of IRQ 8-15. *)
(* Note that IRQ2 must be enabled for any of IRQs 8-15 to be detected; *)
(* Thus 8-15 are disabled in a module of priority 5,6, or 7. *)
CONST
  EOI       = 20h;
  Slave8259 = 0a0h;
  SlaveMask = Slave8259+1;

PROCEDURE GetDeviceStatus( irq : IRQRange; VAR status : BOOLEAN);
  (* Same as Logitech's routine in module Devices. Status is set true *)
  VAR
    bits : SET OF [0..7];
BEGIN (* procedure GetDeviceStatus *)
  IF irq<8 THEN
    Devices.GetDeviceStatus( irq, status);
  ELSE
    INBYTE( SlaveMask, bits);
    status := NOT ( (irq-8) IN bits);
  END; (* if irq<8 *)
END GetDeviceStatus; (* procedure *)


PROCEDURE SetDeviceStatus( irq : IRQRange; status : BOOLEAN);
  VAR
    bits : SET OF [0..7];
BEGIN (* procedure SetDeviceStatus *)
  IF irq<8 THEN
    Devices.SetDeviceStatus( irq, status);
  ELSE
    INBYTE( SlaveMask, bits);
    IF status THEN
      EXCL(bits, irq-8);
    ELSE
      INCL(bits, irq-8);
    END; (* if status *)
    OUTBYTE( SlaveMask, bits);
  END; (* if irq<8 *)
END SetDeviceStatus; (* procedure *)


PROCEDURE DefineInterrupt
          (   IRQ            : IRQRange; 
              workspaceSize  : CARDINAL  (* c 500 bytes or more *)
          )                  : BOOLEAN;  (* success or failure *)
  (* Define an interrupt. Only one successful call to DefineInterrupt *)
  (* may be made during the life of a given overlay. *)
BEGIN (* procedure DefineInterrupt *)
  WITH irqInfo DO
    IF aWorkspace # NIL THEN
      HALT;                  (* can't define it twice! *)
    END; (* if aWorkspace *)
    IF DosAvail( workspaceSize) THEN
      WSSize := workspaceSize;
      DosAlloc( aWorkspace, workspaceSize);    (* workspace for ISR *)
      IRQNumber := IRQ;
      IF IRQ < 8 THEN
        VectorNumber := IRQ+8;
      ELSE
        VectorNumber := IRQ+68H;
      END; (* if IRQ *)
      RETURN TRUE;
    END; (* if aWorkspace *)
  END; (* with irqInfo *)
  RETURN FALSE;
END DefineInterrupt; (* procedure *)


(* The following variables are used to hold, very briefly, *)
(* procedure and process variables defined in StartInterrupt. *)
(* StartInterrupt then transfers control to ISR, which immediately *)
(* saves these values locally. So this does not interfere with *)
(* reentrance. *)
VAR
  tempWorker : PROC;
  tempISRProcess, tempMainProcess : PROCESS;

PROCEDURE ISR();
  (* Interrupt Service routine. *)
  (* Started as a separate process, from StartInterrupt. *)
  VAR
    localVector : CARDINAL; (* to bypass Logitech compiler limitation *)
    localProc   : PROC;
    localISR, localMain : PROCESS;
BEGIN (* procedure ISR *)
  (* non-portable Logitech call to speed up interrupt handling. *)
  localProc := tempWorker;
  localISR  := tempISRProcess;
  localMain := tempMainProcess;
  WITH irqInfo DO
    localVector := VectorNumber;
    Devices.InstallHandler( localISR, localVector);
    LOOP
      IOTRANSFER( localISR, localMain, localVector);
      (* handle the interrupt here, each time... *)
      IF IRQNumber >7 THEN
        (* Logitech sends EOI to the master controller, but not the slave. *)
        OUTBYTE( Slave8259, EOI);
      END; (* if IRQNumber *)
      localProc();
    END; (* loop  *)
  END; (* with irqInfo *)
END ISR; (* procedure *)


PROCEDURE StartInterrupt( handlerWork : PROC);
  (* Start the interrupt, specifying the the routine *)
  (* which is to be called on each interrupt. At some point, this *)
  (* routine will call DisableInterrupt. *)
  (* Only one call to StartInterrupt for a given IRQ may be given *)
  (* during the life of a given overlay. *)
BEGIN (* procedure StartInterrupt *)
  WITH irqInfo DO
    IF isrDisabled THEN
      HALT;                  (* can't call Start after End called. *)
    END; (* if isrDisabled *)
    IF NOT active THEN
      active := TRUE;
      (* save interrupt vector and status for later restoral. *)
      Devices.SaveInterruptVector( VectorNumber, oldIntVector);
      GetDeviceStatus( IRQNumber, oldDevStatus);
      tempWorker := handlerWork;
      (* initialize and start the ISR process. *)
      NEWPROCESS( ISR, aWorkspace, WSSize, tempISRProcess);
      TRANSFER( tempMainProcess, tempISRProcess);
    END; (* if not *)
    (* Enable this interrupt level: *)
    SetDeviceStatus( IRQNumber, TRUE);
  END; (* with irqInfo *)
END StartInterrupt; (* procedure *)


PROCEDURE RemoveInterrupt;
  (* Turn off the specified interrupt permanently. *)
  (* It cannot be restarted in this overlay. *)
  (* Note: this will be called automatically on overlay termination, *)
  (* but may be called earlier if desired. *)
  (* OLDER COMMENT: which is true???: *)
  (* Note - this should only be done at the end of the program, as    *)
  (* an installed Termination procedure, not between digitizing runs. *)
BEGIN (* procedure RemoveInterrupt *)
  WITH irqInfo DO
    IF active THEN
      isrDisabled := TRUE;
      SetDeviceStatus( IRQNumber, oldDevStatus);
      Devices.RestoreInterruptVector( VectorNumber, oldIntVector);
    END; (* if active *)
    IF aWorkspace # NIL THEN
      DosDealloc( aWorkspace, WSSize);    (* workspace for ISR *)
    END; (* if aWorkspace *)
  END; (* with irqInfo *)
END RemoveInterrupt; (* procedure *)


PROCEDURE InterruptOff; 
  (* Temporarily turn off the specified interrupt. *)
  (* It can be restarted with InterruptOn, or acceessed with *)
  (* a sofware interrupt call. *)
BEGIN (* procedure InterruptOff *)
  SetDeviceStatus( irqInfo.IRQNumber, FALSE);
END InterruptOff; (* procedure *)


PROCEDURE InterruptOn;
  (* Turn interrupt back on after InterruptOff *)
BEGIN (* procedure InterruptOn *)
  SetDeviceStatus( irqInfo.IRQNumber, TRUE);
END InterruptOn; (* procedure *)


BEGIN  (* module IntHandler *)
  WITH irqInfo DO
    active := FALSE;
    isrDisabled := FALSE;
    aWorkspace := NIL;
    (* Ensure that device will be disabled on overlay termination: *)
    InstallTermProc(RemoveInterrupt);
  END; (* with irqInfo *)
END IntHandler. (* implementation module *)


