IMPLEMENTATION MODULE DT2821;
(*
Copyright (c) Delta Software, 1988-1995. All rights reserved.
System:     Hardware interface
Last Edit:  March 8, 1995 9:29 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Interface handler for Data Translation 2821 board:
  A/D, D/A conversion.
  *** Now only does continuous dual-DMA A/D conversion.

  *** NOTE- structure of term procs and ISR module needs some tidying.

Revision History:
  April 20-21, 1988 - first draft - adapted from dt.mod
  April 22, 1988 - Initialize should not ClearSetupFlags.
    have a test of it.
  April 28, 1988 - termProc for StopDigitizing.
  April 29-30, 1988 - modify to allow IRQs 10 or 15 (trial).
  May 6, 1988 - fix bug - was digitizing one channel too high.
  May 7, 1988 - fix bug - omitted {} around {PreloadMux}. Was adding channel.
  June 28, 1988 - NoADChannels, SpecifyADChannel.
  June 30, 1988 - round gains down that are not 1,2,4, or 8.
  July 1, 1988 - add deallocation in term proc.
  August 25, 1989 - replace Storage with VStorage
    Make ISR workspace reserved during Initialize, rather than startup,
  August 26, 1989 - make workspace static for now, since it doesn't
    get deallocated anyway until run is over, and if we move the module
    into a higher overlay later, it will be as if it were dynamic.
      so that we can have memory issues resolved before the last minute.
  August 28, 1989 - fix long irksome bug; IRQ 15 was masked out, because
    in SetDeviceStatus, I cleared bit n, should have been bit n-8.
    - Testing: don't halt when unexplained interrupt, to allow SWI.
    also count explained & unexplained interrupts, as part of same test.
  August 29, 1989 - extract module IntHandler from this, and
    change Initialize to allocate memory and return boolean.
  October 31, 1989 - support command line option /SIMULATE;
  August 23, 1990 - add simulated parameter to InterfaceSettings.
    When this is set, don't access AD board at all.
  August 25, 1990 - add simple DA conversion. Streamline AD access to SupCSR.
  July 31-August 1, 1994 - testing Pentium. Simplify DTISR some: explicitly
    assume that ADError will terminate digitization (for simplicity).
  August 16-18, 1994 - In proc InterfaceSettings, check board's responsiveness.
    For the first time, try to handle AD Error effectively: Extract proc
    TurnOnConversion from BeginDigitizing, so it can also be called in
    DTISR when ADError. Qualify imports, remove useless end comments.
  March 8, 1995 - extract heart of proc SpecifyClockFrequency to new 
    DT2821Clock.CheckFrequency.
*)
IMPORT SYSTEM;
IMPORT RTSMain, MathLib0;
IMPORT LowLevel, IntHandler;
IMPORT OsInterface;
IMPORT DT2821Clock;


VAR
  IRQNumber     : IntHandler.IRQRange;   (* interrupt configuration *)
  (* register definitions: *)
  ADCSR,                   (* A/D control register R/W *)
  ChannelCSR,              (* A/D channel list control register *)
  ADData,                  (* A/D data register R/O *)
  DADIOCSR,                (* D/A and DIO CSR R/W *)
  DAData,                  (* D/A data register R/W *)
  DIOData,                 (* DIO data register R/W *)
  SuperCSR,                (* DMA control register R/W *)
  TimerCounter : CARDINAL; (* Timer/Counter register R/W *)


CONST
  (* bit assignments for ADCSR: *)
  ADError           = 15;
  ADClockEnable     = 9;
  MuxBusy           = 8;
  ADDone            = 7;
  InterruptOnADDone = 6;

  (* bit assignments for DACSR: *)
  DAError            = 15;
  YChanSelect        = 9;
  SingleChanSelect   = 8;
  DACReady           = 7;
  InterruptOnDACReady= 6;
  DAClockEnable      = 5;
  DIOHiBitOutputEnable = 1;
  DIOLoBitOutputEnable = 0;

  (* bit assignment for Channel-Gain List Register *)
  LoadListEnable  = CARDINAL({15});
  LoadListDisable = 0;

  (* bit assigments for SUPCSR: *)
  DMADone         = 15;
  InterruptOnError= 14;
  ClearDMADone    = 13;
  DualDMA         = 12;
  NoDMA           = {};
  ADClockDMA      = {10};
  DAClockDMA      = {11};
  ADTriggDMA      = {10,11};
  BufferB         = 9;
  ScanDone        = 8;
  DACSingleConv   = 7;
  ADCInitialize   = 6;
  DACInitialize   = 5;
  PreloadMux      = 4;
  SoftwareTrigger = 3;
  ExternalTrigger = 2;
  ExternalClock   = 1;
  BoardInitialize = 0;

  (* Settings of SupCSR that remain throughout the run: *)
  (* Note that BufferB must be written as 0 except at startup. *)
  SupCSRNormalSettings = {InterruptOnError, DualDMA} + ADClockDMA;

VAR
  initialized   : BOOLEAN;  (* memory allocated & term proc installed *)
  Continue      : BOOLEAN;  (* set false when digitization must stop. *)

  (* user-supplied data and error handlers: *)
  BufferProc    : BufferHandler;
  ADErrProc     : ADErrorHandler;

  (* user-specified frequency yields clock speed parameters: *)
  ClockSpeed    : CARDINAL;

  (* user-specified channel and gain list: *)
  NumberADChannels : CARDINAL;
  ChannelList      : ARRAY ADChanCount OF CARDINAL;

  simulate         : BOOLEAN;   (* Whether AD interrupts are being simulated;
                                   set in proc InterfaceSettings.           *)
  simulateBufferB  : BOOLEAN;   (* used when simulate, to toggle DMA bufs *)


PROCEDURE InterfaceSettings
          (   base           : BaseAddress;      (* in *)
              IRQ            : IntHandler.IRQRange;         (* in *)
              simulated      : BOOLEAN           (* in - no board exists *)
          )                  : BOOLEAN;          (* out - info is ok. *)
(* Do this first, to define the board's interface. *)

  PROCEDURE ADClockEnabled() : BOOLEAN;
    VAR
      adcsr : BITSET;
  BEGIN
    WordIn(ADCSR, adcsr);
    RETURN ADClockEnable IN adcsr;
  END ADClockEnabled;

BEGIN
  simulate := simulated;     (* save  *)         (* save globally. *)
  IF base MOD 16 # 0 THEN
    RETURN FALSE;            (* base must be xx0H *)
  END;
  ADCSR       := base;     (* A/D control register R/W *)
  ChannelCSR  := base+2;   (* A/D channel list control register *)
  ADData      := base+4;   (* A/D data register R/O *)
  DADIOCSR    := base+6;   (* D/A and DIO CSR R/W *)
  DAData      := base+8;   (* D/A data register R/W *)
  DIOData     := base+10;  (* DIO data register R/W *)
  SuperCSR    := base+12;  (* DMA control register R/W *)
  TimerCounter:= base+14;  (* Timer/Counter register R/W *)
  CASE IRQ OF
    3,5,7, 10, 15 :
      IRQNumber := IRQ;
    ELSE
      RETURN FALSE;          (* not supported by DT2821. *)
  END;
  IF NOT simulated THEN
    (* Rudimentary test that board is responsive. We want to do a bit more
       than just writing and reading the same bit, so we ensure that we
       can write a bit in ADCSR, and that initialization clears it.
    *)
    SuperCSROut(  {BoardInitialize});
    IF ADClockEnabled() THEN RETURN FALSE END;
    ADCSROut( {ADClockEnable});
    IF NOT ADClockEnabled() THEN RETURN FALSE END;
    SuperCSROut(  {BoardInitialize});
    IF ADClockEnabled() THEN RETURN FALSE END;
  END;
  RETURN TRUE;
END InterfaceSettings;


PROCEDURE ClearSetupFlags();
BEGIN
  ClockSpeed := 0;
  NumberADChannels := 0;
END ClearSetupFlags;


(* main purpose of the following tiny routines is to enforce type checking. *)
(* Also to intercept i/o register access in case of simulated AD board. *)

PROCEDURE WordOut( port : CARDINAL; w : SYSTEM.WORD);
  (* Does nothing if simulate is true. *)
BEGIN
  IF NOT simulate THEN
    SYSTEM.OUTWORD(port, w);
  END;
END WordOut;

PROCEDURE WordIn( port : CARDINAL; VAR w : SYSTEM.WORD);
  (* Returns zero if simulate is true. *)
BEGIN 
  IF simulate THEN
    w := VAL(SYSTEM.WORD,0);
  ELSE
    SYSTEM.INWORD(port, w);
  END;
END WordIn; 


PROCEDURE SuperCSROut( bits : BITSET);
BEGIN 
  WordOut( SuperCSR, bits);
END SuperCSROut; 

PROCEDURE ADCSROut( bits : BITSET);
BEGIN 
  WordOut( ADCSR, bits);
END ADCSROut; 

PROCEDURE ChanCSROut( num : CARDINAL);
BEGIN 
  WordOut( ChannelCSR, num);
END ChanCSROut; 


PROCEDURE Initialize() : BOOLEAN;
  (* clear the 2821 board of any activity, and reserve interrupt memory. *)
BEGIN 
  SuperCSROut(  {BoardInitialize});
  IF NOT initialized THEN
    (* clear the 2821 board of any activity, and reserve interrupt memory. *)
    initialized := 
      IntHandler.DefineInterrupt( IRQNumber, 900); (**** testing. 900 ok. *)
    IF initialized THEN
      RTSMain.InstallTermProc( StopDigitizing);
    END;
  END;
  RETURN initialized;
END Initialize; 


PROCEDURE NoADChannels;
  (* prepare for repeated call to SpecifyADChannel: *)
BEGIN 
  NumberADChannels := 0;
END NoADChannels; 


PROCEDURE SpecifyADChannel
          (   chan           : ADChannel;        (* in *)
              gain           : ADGain);          (* in *)
  (* Specify the next channel in channel-gain list. *)
  (* Gain should be 1,2,4, or 8; if not, round down to prevent truncation. *)
  VAR  
    gainCode : [0..3];
BEGIN 
  IF gain <= 4 THEN          (* gains 1,2-3,4-7,8+ ==> codes 0,1,2,3  *)
    gainCode := gain DIV 2;
  ELSIF gain < 8 THEN
    gainCode := 2;
  ELSE
    gainCode := 3;
  END;
  INC(NumberADChannels);
  ChannelList[NumberADChannels] := chan MOD 10h + gainCode*10h;
END SpecifyADChannel; 


PROCEDURE SpecifySequentialADChannels
          (   first          : ADChannel;        (* in *)
              num            : ADChanCount;      (* in *)
              gain           : ADGain);          (* in *)
  (* Specify a simple setup, with some channels digitized in sequential *)
  (* order (NB 14,15,0,1,2 is ok) and all at the same gain. *)
  VAR  
    channel  : ADChannel;
BEGIN 
  NoADChannels;
  FOR channel := 0 TO num-1 DO
    SpecifyADChannel( (channel+first) MOD (ADMaxChan+1), gain);
  END;
END SpecifySequentialADChannels; 


PROCEDURE SpecifyClockFrequency
          (     freqWanted   : REAL;             (* in *)
            VAR freqUsed     : REAL              (* out - approx of wanted *)
          )                  : BOOLEAN;          (* out - freq is possible *)
BEGIN
  RETURN DT2821Clock.CheckFrequency( freqWanted, freqUsed, ClockSpeed);
END SpecifyClockFrequency; 



PROCEDURE TurnOnConversion;
  (* This proc takes about 300 microseconds on a 20 MHz 386. So maybe
    it could be streamlined when restarting digitization after error,
    but that's not enough time to worry about.
  *)
  VAR
    csr : BITSET;
    count : CARDINAL;
    channel : ADChanCount;
BEGIN
  SuperCSROut(  {ADCInitialize, BufferB, ClearDMADone});

  (* set clock speed and channel gain list: *)
  WordOut( TimerCounter, ClockSpeed);
  ChanCSROut( NumberADChannels - 1 + LoadListEnable);
  FOR channel := 1 TO NumberADChannels DO
    WordOut( ADCSR, ChannelList[channel]);
  END;
  ChanCSROut( NumberADChannels-1 + LoadListDisable);

  (* preload multiplexer with first A/D channel, wait for it to settle. *)
  SuperCSROut( {PreloadMux});
  count := 0;
  REPEAT
    INC(count);
    IF count > 1000  THEN HALT END;    (* Mux will not clear. *)
    WordIn( ADCSR, csr);
  UNTIL NOT (MuxBusy IN csr);

  ADCSROut( {ADClockEnable, InterruptOnADDone});
  (* continuous clocked DMA mode, internal clock trigger: *)
  SuperCSROut( SupCSRNormalSettings + {SoftwareTrigger});
END TurnOnConversion;


PROCEDURE BeginDigitizing
          (   bufProc : BufferHandler;   (* called on each full buffer. *)
              errProc : ADErrorHandler); (* called on each A/D error *)
  (* Begin continuous performance Dual-DMA A-D conversion. *)
  (* Channel list and clock speed must have been set up already. *)
  (* DMA channels & buffers must have been set up already (module DMA).*)

  (**** NOTE - DT2821.TUR sample program sets most of the registers, *)
  (**** including DualDMA before initializing the DMA channels, *)
  (**** then sets Software Trigger afterwards. But this way seems ok. *)

  (* A buffer handler is called by the A-D ISR when a buffer has been *)
  (* filled with data. It should operate quickly, and not have DOS calls. *)
  (* Its parameter is whether BufferB is now filling (Buffer A ready).  *)
  (* Its return is: whether to continue digitizing. *)

  (* An AD error handler is called by the ISR when an AD error is detected *)
  (* It should operate quickly. Its return is whether to continue. If it *)
  (* wants to continue, the AD error handler must re-init both DMA chans. *)

BEGIN
  IF (NumberADChannels = 0) OR (ClockSpeed = 0) THEN
    HALT;                    (* programmer error, setup not done. *)
  END;
  BufferProc := bufProc;
  ADErrProc  := errProc;
  IntHandler.StartInterrupt( DTISR);
  TurnOnConversion;
END BeginDigitizing;




PROCEDURE StopDigitizing();
BEGIN 
  (* clear A/D conversions and pipeline, disable interrupts: *)
  ADCSROut( {});
  SuperCSROut(  {ADCInitialize});
  IntHandler.InterruptOff;
END StopDigitizing; 


PROCEDURE DTISR();
  (* Interrupt Service Routine for DT2821 *)
  (* called from the actual IntHandler.ISR, for each interrupt. *)
  VAR
    acsr, supcsr    : BITSET;

  PROCEDURE Delay;
    VAR
      i : CARDINAL;
  BEGIN
    FOR i := 1 TO 1000 DO
      WordIn(ADCSR, acsr);
    END;
  END Delay;

BEGIN
  IF NOT Continue THEN 
    RETURN 
  END;

  WordIn(ADCSR, acsr);
  WordIn(SuperCSR, supcsr);
  IF ADError IN acsr THEN
    (* Note: without the following sequence of events, we get channel
       rollover, i.e. channel 0 is shifted later in the DMA buffer, and
       everything else is shifted after it. Don't know why exactly. *)
    ADCSROut( {});
    SuperCSROut( {ClearDMADone});
    IF ADErrProc() THEN
      (* Note that error proc, if returns true, must have reset DMA bufs. *)
      TurnOnConversion;
    ELSE
      Continue := FALSE;
    END;
  ELSIF DMADone IN supcsr THEN
    SuperCSROut(  SupCSRNormalSettings + {ClearDMADone});
    Continue := BufferProc( BufferB IN supcsr);            (* process data *)
  ELSIF simulate  THEN
    Continue := BufferProc( simulateBufferB);
    simulateBufferB := NOT simulateBufferB;
  ELSE
    HALT;                    (* Why did the interrupt occur?? *)
  END;
  IF NOT Continue THEN
    StopDigitizing;
  END;
END DTISR;


PROCEDURE DAconvert
          (   chan           : DAChannel;        (* in - DA channel # *)
              outValue       : CARDINAL);        (* in - value to convert *)
  (* Send the specified value out to the DA converter. *)
  (* Assumes Board has been initialized. *)
BEGIN 
  WordOut( DADIOCSR, BITSET(chan*CARDINAL({YChanSelect})) + {SingleChanSelect});
  WordOut( DAData, outValue);
  (***** Don't know if I have to keep all the AD bits set in Super CSR: *)
  SuperCSROut( SupCSRNormalSettings + {DACSingleConv});
END DAconvert; 



BEGIN  (* module DT2821 *)
  (* Default interface settings: *)
  IF NOT InterfaceSettings(240h, 15, TRUE) THEN
    HALT;                    (* internal error; these settings should work!*)
  END;
  ClearSetupFlags;
  Continue := TRUE;
  initialized := FALSE;
  simulateBufferB := TRUE;
END DT2821. (* implementation module *)
(* CRC = 42309; 95 03 08 21 29 56 *)
