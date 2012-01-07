IMPLEMENTATION MODULE Timer2;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     General utility
Last Edit:  August 16, 1994 12:14 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Modify the interrupt rate of the system clock

Revision History:
  August 16, 1994 - new (extracted from Pentium testing module DT2821P6).
    **** Not tested after being extracted) ****
    ***  Also, requires that spare vector be 61H: see later asterisks.
*)
FROM SYSTEM IMPORT OUTWORD, INWORD, WORD, CODE, SWI, ADDRESS, 
  DISABLE, ENABLE, OUTBYTE;
IMPORT Devices, RTSIntPROC;
IMPORT RTSMain;

CONST
  (* 8253 Timer chip registers and command register control value: *)
  TimerCmdReg  = 43H;
  TimerCh0Reg  = 40H;
  TimerProgMode3 = 3 *  2H;
  TimerProgLoHi  = 3 * 10H;
  TimerProgChan0 = 0 * 40H;
  TimerCommandVal = TimerProgMode3 + TimerProgLoHi + TimerProgChan0;


  (* Timer Vector, and place where it is stashed during program run. *)
  TimerVector   = 8;
  SpareVectorConst = 61H;

VAR
  spareVectorNum     : CARDINAL;
  origSpareVector    : ADDRESS;
  timerVectorChanged : BOOLEAN;
  timerLatchCount    : CARDINAL;
  timerBIOSdivider   : CARDINAL;
  timerBIOScounter   : CARDINAL;
  userTimerProc      : PROC;

  
PROCEDURE SetTimer( n : CARDINAL);
  (* Internal. *)
  VAR
    lo, hi : CARDINAL;
BEGIN
  hi := n DIV 100H;
  lo := n MOD 100H;
  OUTBYTE( TimerCmdReg, TimerCommandVal);
  OUTBYTE( TimerCh0Reg, lo);
  OUTBYTE( TimerCh0Reg, hi);
END SetTimer;


PROCEDURE Set
          ( counter          : CARDINAL;         (* timer interval. *)
            spareVector      : CARDINAL;         (* inactive or unused *)
            handler          : PROC              (* called per tick. *)
          );
  (* "counter" specifies the delay between timer interrupts:
        0=64K = 18.2 Hz (normal),
        6.4K  = 182 Hz,
        etc. 
      **** Computes how often to call BIOS timer ISR, but this is only
      ***  approximate. We should really do this in double precision
      ***  (i.e. Bresenham) to keep system clock accurate. Now, this
      ***  will only be exactly correct if counter divides 64K exactly.
  *)
  VAR
    origTimerVector : ADDRESS;
  
BEGIN
  timerLatchCount := counter;
  IF timerLatchCount = 0 THEN
    timerBIOSdivider := 1;   (* because 0 implies 2^16. *)
  ELSE
    timerBIOSdivider := MAX(CARDINAL) DIV timerLatchCount;
  END;

  IF spareVector # SpareVectorConst THEN HALT END; (* implem restriction. *)

  spareVectorNum := spareVector;
  userTimerProc  := handler;
  
  timerBIOScounter := timerBIOSdivider;
  Devices.SaveInterruptVector( TimerVector, origTimerVector);
  (* We will summon original timer vector by sofware int to spareVector. *)
  Devices.RestoreInterruptVector( spareVector, origTimerVector);
  RTSMain.InstallTermProc( Reset);

  (* critical section: *)
  DISABLE;
  RTSIntPROC.SetIntPROC( TimerISR, TimerVector);
  SetTimer( timerLatchCount);
  timerVectorChanged := TRUE;
  ENABLE;
END Set;


PROCEDURE TimerISR;
  VAR
    localSpareVector : CARDINAL;
BEGIN
  userTimerProc();
  DEC(timerBIOScounter);
  IF timerBIOScounter = 0 THEN
    timerBIOScounter := timerBIOSdivider;
    localSpareVector := spareVectorNum;
    CODE(55H); SWI( SpareVectorConst); CODE(5DH); (**** Implem restriction:
                                                   ***  requires constant # *)
  END;
END TimerISR;


PROCEDURE Reset;
  (* This is automatically called on program termination. 
    Can be recalled without effect. Do not call from an ISR.
  *)
BEGIN
  IF timerVectorChanged THEN
    (* restore timer and spare vectors to original condition. Critical: *)
    DISABLE;
    RTSIntPROC.RemoveIntPROC( TimerVector);
    Devices.RestoreInterruptVector( spareVectorNum, origSpareVector);
    SetTimer( 0);
    timerVectorChanged := FALSE;
    ENABLE;
  END;
END Reset;

END Timer2.
(* CRC = 20142; 94 08 16 12 14 02 *)


