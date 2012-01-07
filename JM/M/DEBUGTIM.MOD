IMPLEMENTATION MODULE DebugTimer;
(*
Copyright (c) Delta Software, 2007. All rights reserved.
Last Edit:  November 7, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Hi-res timing for profiling.

Revision History:
  October 28-November 6, 2007 - initial revision

  NOTE:
  There appears to be a significant lag between the counter reaching zero and the system time
  being incremented. Therefore the following test:
    PROCEDURE Test2;
     VAR
       i, low : CARDINAL;
       high : LONGINT;
       done : BOOLEAN;
    BEGIN
     done := FALSE;
     LOOP
       DebugTimer.RawCounters(high, low);
       IF low > 65000 THEN
         DiagLog.EOL;
         FOR i := 1 TO 8 DO
           DebugTimer.RawCounters(high, low);
           DiagLog.Long(high);
           DiagLog.MsgCardEOL(", ", low);
           IF low=0 THEN
             done := TRUE;
           END;
         END;
       END;
       IF done THEN
         EXIT;
       END;
     END;
    END Test2;

  often shows results such as these:
       75867, 65081
       75867, 65167
       75867, 65249
       75867,     0
       75867,   130
       75867,   217
       75867,   304
       75867,   626

  or even, more strangely, these:
       75863, 65069
       75863, 65153
       75864, 65304
       75864, 65395
       75864, 65477
       75864,    22
       75864,   108
       75864,   195

  Which is why we include an adjustment in proc RawCounters.
*)

IMPORT SYSTEM;
IMPORT Numbers2;
IMPORT DiagLog;

CONST
  ClocksPerSec = 1193180.0;
  SysClockAddr = 0040H:006CH;
VAR
  pSysClock : POINTER TO LONGINT;
  prevhigh : LONGINT;
  prevlow : CARDINAL;
  simpleTimer: TTimer;

PROCEDURE TimeNow(VAR now : TTimer);
  (* returns absolute time now *)
  (* high counter is system time of day counter (approx 18 Hz since midnight)
     low counter is 2^16 times faster.
     http://www.osdev.org/wiki/Programmable_Interval_Timer
  *)
  CONST
    Chan0Port = 40H;
    ModeRegister = 43H;
  VAR
    count : RECORD CASE CARDINAL OF
      0 : lo, hi : CHAR;
    | 1 : card : CARDINAL;
    END; END;

BEGIN
  (* SYSTEM.DISABLE; *)
  now.high  := pSysClock^;
  SYSTEM.OUTBYTE( ModeRegister, 0);
  SYSTEM.INBYTE( Chan0Port, count.lo);
  SYSTEM.INBYTE( Chan0Port, count.hi);
  (*$R-*)
  now.low := CARDINAL(-INTEGER(count.card));
  (*$R=*)
  (* SYSTEM.ENABLE; *)
  (**** adjust (when possible) for the apparent lag in handling of the countdown interrupt *)
  IF now.high <= prevhigh THEN
    (**** Note with much faster CPU, where counter might not change at all (?!) this should be low < prevlow:  *)
    IF now.low <= prevlow THEN
      now.high := prevhigh + 1L;
      DiagLog.Msg("*");
    ELSE
      now.high := prevhigh;
    END;
  END;
  prevhigh := now.high;
  prevlow := now.low;
END TimeNow;


PROCEDURE Seconds(VAR timer : TTimer) : REAL;
  (* converts time (either absolute or differential) to seconds. *)
BEGIN
  RETURN (Numbers2.FloatLongInt(timer.high)*65536.0 + FLOAT(timer.low)) / ClocksPerSec;
END Seconds;


PROCEDURE TimerClear(VAR timer : TTimer);
  (* zeroizes differential timer *)
BEGIN
  timer.high := 0L;
  timer.low  := 0;
END TimerClear;


PROCEDURE TimerOn(VAR timer : TTimer);
  (* subtracts time now from differential timer *)
  VAR
    now : TTimer;
BEGIN
  TimeNow(now);
  timer.high := timer.high - now.high;
  IF timer.low < now.low THEN
    DEC(timer.high); (* carry from low to high (borrow from high for low) *)
  END;
  (*$R-*)
  DEC(timer.low, now.low);
  (*$R=*)
END TimerOn;


PROCEDURE TimerOff(VAR timer : TTimer);
  (* adds time now to differential timer *)
  VAR
    now : TTimer;
BEGIN
  TimeNow(now);
  timer.high := timer.high + now.high;
  (*$R-*)
  INC(timer.low, now.low);
  (*$R=*)
  IF timer.low < now.low THEN
    INC(timer.high); (* carry from low to high *)
  END;
END TimerOff;

PROCEDURE SecondsNow() : REAL;
  (* returns absolute time now, in seconds *)
  VAR
    now : TTimer;
BEGIN
  TimeNow(now);
  RETURN Seconds(now);
END SecondsNow;

PROCEDURE TimerLog( str: ARRAY OF CHAR; VAR timer : TTimer);
BEGIN
  DiagLog.MoreLog;
  DiagLog.MsgRealEOL(str, Seconds(timer),3);
  DiagLog.LessLog;
END TimerLog;

PROCEDURE SimpleStart;  (* clear and turn on  internal timer *)
BEGIN
  TimerClear(simpleTimer);
  TimerOn(simpleTimer);
END SimpleStart;

PROCEDURE SimpleMark( str : ARRAY OF CHAR); (* turn off, log, clear, and turn back on *)
BEGIN
  TimerOff(simpleTimer);
  TimerLog(str, simpleTimer);
  TimerClear(simpleTimer);
  TimerOn( simpleTimer);
END SimpleMark;

BEGIN
  pSysClock := SysClockAddr;
  prevlow := 0;
  prevhigh := 0L;
END DebugTimer.
(* CRC = 34833;107 11 07 19 56 46 *)
