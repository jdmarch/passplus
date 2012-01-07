IMPLEMENTATION MODULE DT2821P6;
(*
System:     Hardware interface
Last Edit:  August 15, 1994 5:56 PM 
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
  August 13, 1994 - P3. mixed; usually does hardware interrupts, but when
    they don't take, does an SWI.
  August 13, 1994 - P4. Replace IsADDoneOrError with proc Touch.
  August 13, 1994 - P5. Add replacement timer routines, to begin to
    automate Touch.
  August 15, 1994 - P6. New proc SetTimerCounter, instead of getting
    param from user directly. Also don't call Touch from TimerISR, and
    in Touch, just Touch (as in P4), don't process the interrupt (as in P5).
    **** Also test that board responds, in proc InterfaceSettings.
    Don't Reset timer in StopDigitizing; wait until term proc, to be sure
    that it's not happening inside a timer interrupt. (superfluous??)

*)
FROM SYSTEM IMPORT OUTWORD, INWORD, WORD, CODE, SWI, ADDRESS, 
  DISABLE, ENABLE, OUTBYTE;
IMPORT Devices, RTSIntPROC;
IMPORT RTSMain;
FROM LowLevel IMPORT ShiftLeft;
FROM MathLib0 IMPORT ln, entier;
FROM OsInterface IMPORT CheckCommandLine;

FROM IntHandler IMPORT IRQRange,
  DefineInterrupt, StartInterrupt, RemoveInterrupt, InterruptOff;


VAR
  IRQNumber     : IRQRange;   (* interrupt configuration *)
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

  (* 8253 Timer chip registers and command register control value: *)
  TimerCmdReg  = 43H;
  TimerCh0Reg  = 40H;
  TimerProgMode3 = 3 *  2H;
  TimerProgLoHi  = 3 * 10H;
  TimerProgChan0 = 0 * 40H;
  TimerCommandVal = TimerProgMode3 + TimerProgLoHi + TimerProgChan0;


  (* Timer Vector, and place where it is stashed during program run. *)
  TimerVector   = 8;
  SpareVector   = 61H;         (**** NOTE this value should be configurable. *)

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

  origSpareVector   : ADDRESS;
  timerVectorChanged : BOOLEAN;
  timerLatchCount : CARDINAL;
  timerBIOSdivider : CARDINAL;
  timerBIOScounter : CARDINAL;



PROCEDURE InterfaceSettings
          (   base           : BaseAddress;      (* in *)
              IRQ            : IRQRange;         (* in *)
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


BEGIN (* procedure InterfaceSettings *)
  simulate := simulated;     (* save  *)         (* save globally. *)
  IF base MOD 16 # 0 THEN
    RETURN FALSE;            (* base must be xx0H *)
  END; (* if base *)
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
  END; (* case IRQ *)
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
END InterfaceSettings; (* procedure *)


PROCEDURE ClearSetupFlags();
BEGIN (* procedure ClearSetupFlags *)
  ClockSpeed := 0;
  NumberADChannels := 0;
END ClearSetupFlags; (* procedure *)


(* main purpose of the following tiny routines is to enforce type checking. *)
(* Also to intercept i/o register access in case of simulated AD board. *)

PROCEDURE WordOut( port : CARDINAL; w : WORD);
  (* Does nothing if simulate is true. *)
BEGIN (* procedure WordOut *)
  IF NOT simulate THEN
    OUTWORD(port, w);
  END; (* if not *)
END WordOut; (* procedure *)

PROCEDURE WordIn( port : CARDINAL; VAR w : WORD);
  (* Returns zero if simulate is true. *)
BEGIN (* procedure WordIn *)
  IF simulate THEN
    w := VAL(WORD,0);
  ELSE
    INWORD(port, w);
  END; (* if not *)
END WordIn; (* procedure *)


PROCEDURE SuperCSROut( bits : BITSET);
BEGIN (* procedure SuperCSROut *)
  WordOut( SuperCSR, bits);
END SuperCSROut; (* procedure *)

PROCEDURE ADCSROut( bits : BITSET);
BEGIN (* procedure ADCSROut *)
  WordOut( ADCSR, bits);
END ADCSROut; (* procedure *)

PROCEDURE ChanCSROut( num : CARDINAL);
BEGIN (* procedure ChanCSROut *)
  WordOut( ChannelCSR, num);
END ChanCSROut; (* procedure *)


PROCEDURE Initialize() : BOOLEAN;
  (* clear the 2821 board of any activity, and reserve interrupt memory. *)
BEGIN (* procedure Initialize *)
  SuperCSROut(  {BoardInitialize});
  IF NOT initialized THEN
    (* clear the 2821 board of any activity, and reserve interrupt memory. *)
    initialized := DefineInterrupt( IRQNumber, 900); (**** testing. 900 ok. *)
    IF initialized THEN
      DISABLE;
      ReconfigTimer;
      RTSMain.InstallTermProc( DTTermProc);
      ENABLE;
    END; (* if initialized *)
  END; (* if NOT *)
  RETURN initialized;
END Initialize; (* procedure *)


PROCEDURE NoADChannels;
  (* prepare for repeated call to SpecifyADChannel: *)
BEGIN (* procedure NoADChannels *)
  NumberADChannels := 0;
END NoADChannels; (* procedure *)


PROCEDURE SpecifyADChannel
          (   chan           : ADChannel;        (* in *)
              gain           : ADGain);          (* in *)
  (* Specify the next channel in channel-gain list. *)
  (* Gain should be 1,2,4, or 8; if not, round down to prevent truncation. *)
  VAR  
    gainCode : [0..3];
BEGIN (* procedure SpecifyADChannel *)
  IF gain <= 4 THEN          (* gains 1,2-3,4-7,8+ ==> codes 0,1,2,3  *)
    gainCode := gain DIV 2;
  ELSIF gain < 8 THEN
    gainCode := 2;
  ELSE
    gainCode := 3;
  END; (* if gain *)
  INC(NumberADChannels);
  ChannelList[NumberADChannels] := chan MOD 10h + gainCode*10h;
END SpecifyADChannel; (* procedure *)


PROCEDURE SpecifySequentialADChannels
          (   first          : ADChannel;        (* in *)
              num            : ADChanCount;      (* in *)
              gain           : ADGain);          (* in *)
  (* Specify a simple setup, with some channels digitized in sequential *)
  (* order (NB 14,15,0,1,2 is ok) and all at the same gain. *)
  VAR  
    channel  : ADChannel;
BEGIN (* procedure SpecifySequentialADChannels *)
  NoADChannels;
  FOR channel := 0 TO num-1 DO
    SpecifyADChannel( (channel+first) MOD (ADMaxChan+1), gain);
  END; (* for channel *)
END SpecifySequentialADChannels; (* procedure *)


PROCEDURE SpecifyClockFrequency
          (     freqWanted   : REAL;             (* in *)
            VAR freqUsed     : REAL              (* out - approx of wanted *)
          )                  : BOOLEAN;          (* out - freq is possible *)
  PROCEDURE log2(x : REAL) : REAL;
  BEGIN (* procedure log2 *)
    RETURN ln(x) / ln(2.0);
  END log2; (* procedure *)
  CONST
    BaseFreq    = 4.0E6;
    MaxCounter  = 255;
    MaxPrescale = 15;
    SkippedPrescale = 1;     (* DT2821 has no useful prescale value of 1! *)
    MinFreq = 0.50;           (* board minimum speed (approx). *)
    MaxFreq = 70.0E3;        (* board maximum speed is 50K, per specs. *)
  VAR
    prescale : INTEGER;
    prescaleDivisor, counter : CARDINAL;
    approxPrescaleDivisor, prescaledFreq : REAL;
BEGIN (* procedure SpecifyClockFrequency *)
  IF (freqWanted < MinFreq) OR (freqWanted > MaxFreq) THEN
    RETURN FALSE;
  END; (* if freqWanted *)
  (* The timer counter register contains a prescale value 0-15 (but not 1) *)
  (* which determines a prescale frequency divisor of 2^prescale. *)
  (* It also contains (the complement of) a counter value, 1-255. The *)
  (* timer's base frequency is divided by the prescale divisor and by the *)
  (* counter, to yield the clock frequency. *)
  (* How do we choose prescale & counter, to achieve a desired frequency? *)
  (* For maximum accuracy, we want to make counter as large as possible. *)
  (* So we want to make prescale as small as possible. *)
  (* So we compute the (non-integer) prescale which would produce the *)
  (* rounded maximum counter; then round it up to integer (actual) prescale. *)

  approxPrescaleDivisor := BaseFreq / (0.5+FLOAT(MaxCounter)) / freqWanted;
  prescale := entier( log2(approxPrescaleDivisor) ) + 1;
  IF prescale < 0 THEN
    prescale := 0;
  ELSIF prescale = SkippedPrescale THEN
    INC(prescale);           (* can't get smaller, so must get bigger *)
  ELSIF prescale > MaxPrescale THEN
    HALT;                    (* should not be possible:  freq < MinFreq *)
  END; (* if prescale *)
  (* actual prescaleDivisor := 2^prescale *)
  prescaleDivisor := 1;
  ShiftLeft( prescaleDivisor, prescale);
  prescaledFreq := BaseFreq/FLOAT(prescaleDivisor);
  (* Non-rounded counter normally is in range 127.75+ to 255.50-. Round it. *)
  counter := TRUNC( 0.5 + prescaledFreq/freqWanted);
  IF (counter = 0) THEN
    HALT;                    (* should not be possible: freq > MaxFreq *)
  ELSIF counter > MaxCounter THEN
    counter := MaxCounter;   (* in unlikely case of tiny rounding error. *)
  END; (* if counter *)
  freqUsed := prescaledFreq / FLOAT(counter);
  ClockSpeed := CARDINAL(prescale)*100h + 255-counter;
  RETURN TRUE;
END SpecifyClockFrequency; (* procedure *)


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
  (* It should operate quickly. Its return is whether to continue. *)
  VAR
    csr : BITSET;
    count : CARDINAL;
    channel : ADChanCount;
BEGIN (* procedure BeginDigitizing *)
  IF (NumberADChannels = 0) OR (ClockSpeed = 0) THEN
    HALT;                    (* programmer error, setup not done. *)
  END; (* if NOT *)
  BufferProc := bufProc;
  ADErrProc  := errProc;
  SuperCSROut(  {ADCInitialize, BufferB, ClearDMADone});

  (* set clock speed and channel gain list: *)
  WordOut( TimerCounter, ClockSpeed);
  ChanCSROut( NumberADChannels - 1 + LoadListEnable);
  FOR channel := 1 TO NumberADChannels DO
    WordOut( ADCSR, ChannelList[channel]);
  END; (* for channel *)
  ChanCSROut( NumberADChannels-1 + LoadListDisable);

  (* preload multiplexer with first A/D channel, wait for it to settle. *)
  SuperCSROut( {PreloadMux});
  LOOP   (* purpose of this loop is to provide an exit from FOR loop. *)
    FOR count := 1 TO 1000 DO
      WordIn( ADCSR, csr);
      IF NOT (MuxBusy IN csr) THEN
        EXIT;
      END; (* if NOT *)
    END; (* for count *)
    HALT;                    (* Mux will not clear *)
  END; (* loop  *)
  StartInterrupt( DTISR);
  ADCSROut( {ADClockEnable, InterruptOnADDone});
  (* continuous clocked DMA mode, internal clock trigger: *)
  SuperCSROut( SupCSRNormalSettings + {SoftwareTrigger});
END BeginDigitizing; (* procedure *)


PROCEDURE TimerISR;
BEGIN
  DEC(timerBIOScounter);
  IF timerBIOScounter = 0 THEN
    timerBIOScounter := timerBIOSdivider;
    CODE(55H); SWI( SpareVector ); CODE(5DH);
  END;
END TimerISR;


PROCEDURE SetTimer( n : CARDINAL);
  VAR
    lo, hi : CARDINAL;
BEGIN
  hi := n DIV 100H;
  lo := n MOD 100H;
  OUTBYTE( TimerCmdReg, TimerCommandVal);
  OUTBYTE( TimerCh0Reg, lo);
  OUTBYTE( TimerCh0Reg, hi);
END SetTimer;



PROCEDURE ReconfigTimer;
  VAR
    origTimerVector : ADDRESS;
BEGIN
  timerBIOScounter := timerBIOSdivider;
  Devices.SaveInterruptVector( TimerVector, origTimerVector);
  (* We will summon original timer vector by sofware int to spareVector. *)
  Devices.RestoreInterruptVector( SpareVector, origTimerVector);
  RTSIntPROC.SetIntPROC( TimerISR, TimerVector);
  SetTimer( timerLatchCount);
  timerVectorChanged := TRUE;
END ReconfigTimer;


PROCEDURE RestoreTimer;
BEGIN
  IF timerVectorChanged THEN
    (* restore timer and spare vectors to original condition. *)
    RTSIntPROC.RemoveIntPROC( TimerVector);
    Devices.RestoreInterruptVector( SpareVector, origSpareVector);
    SetTimer( 0);
    timerVectorChanged := FALSE;
  END;
END RestoreTimer;



PROCEDURE StopDigitizing();
BEGIN (* procedure StopDigitizing *)
  (* clear A/D conversions and pipeline, disable interrupts: *)
  ADCSROut( {});
  SuperCSROut(  {ADCInitialize});
  InterruptOff;
END StopDigitizing; (* procedure *)


PROCEDURE DTTermProc;
BEGIN
  StopDigitizing;
  DISABLE;
  RestoreTimer;
  ENABLE;
END DTTermProc;


PROCEDURE Touch;
  (* On Pentium, gives the DT2821 a chance to get its foot in the door
    and trigger an interrupt. 
  *)
  VAR
    supcsr : BITSET;
    dumbool: BOOLEAN;
BEGIN
  WordIn(SuperCSR, supcsr);
END Touch;


PROCEDURE DTISR();
  (* Interrupt Service Routine for DT2821 *)
  (* called from the actual IntHandler.ISR, for each interrupt. *)
  (**** Note 8/94: we no longer attempt to support continuing after ADError;
   ***  this was not used in PassDigi anyway.
  *)
  VAR
    acsr, supcsr    : BITSET;
BEGIN
  IF NOT Continue THEN 
    RETURN 
  END;
  WordIn(ADCSR, acsr);
  WordIn(SuperCSR, supcsr);
  IF ADError IN acsr THEN    (**** To continue, would need to try to restart. *)
    Continue := ADErrProc(); (**** Expect this to be false, in practice *)
  ELSIF DMADone IN supcsr THEN
    SuperCSROut(  SupCSRNormalSettings + {ClearDMADone});
    Continue := BufferProc( BufferB IN supcsr);            (* process data *)
  ELSIF simulate  THEN
    Continue := BufferProc( simulateBufferB);
    simulateBufferB := NOT simulateBufferB;
  ELSE
    (**** here we assume that it was already SWI'd in proc Touch. *)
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
BEGIN (* procedure DAconvert *)
  WordOut( DADIOCSR, BITSET(chan*CARDINAL({YChanSelect})) + {SingleChanSelect});
  WordOut( DAData, outValue);
  (***** Don't know if I have to keep all the AD bits set in Super CSR: *)
  SuperCSROut( SupCSRNormalSettings + {DACSingleConv});
END DAconvert; (* procedure *)



PROCEDURE SetTimerCounter( counter : CARDINAL);
  (* What is the delay between timer interrupts? 0=64K=18.2 Hz, 6.4K=182 Hz,
     etc. Note that no DT operations are done on timer interrupt.
  *)
BEGIN
  timerLatchCount := counter;
  IF timerLatchCount = 0 THEN
    timerBIOSdivider := 1;   (* because 0 implies 2^16. *)
  ELSE
    timerBIOSdivider := MAX(CARDINAL) DIV timerLatchCount;
  END; (* if timerLatchCount *)
END SetTimerCounter;


BEGIN  (* module *)
  SetTimerCounter(0);        (* default *)
  IF NOT InterfaceSettings(240h, 15, TRUE) THEN
    HALT;                    (* internal error; these settings should work!*)
  END; (* if NOT *)
  ClearSetupFlags;
  Continue := TRUE;
  initialized := FALSE;
  simulateBufferB := TRUE;
  timerVectorChanged := FALSE;
END DT2821P6. (* implementation module *)
(* CRC = 19912; 90 08 26 00 06 16 *)
