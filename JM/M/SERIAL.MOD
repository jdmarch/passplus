IMPLEMENTATION MODULE Serial;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 7, 1993 9:15 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Simple low-throughput text I/O via serial port.

Revision History:
  September 5, 1993 - new; BIOS access. Works ok talking to internal modem.
  September 6, 1993 - Change WaitBrieflyForChar so timer not checked unless 
    wait. Return 377C char if break received. Problems running with null
    modem setup, so use registers directly instead of BIOS for I/O (BIOS
    version is saved as serial1.mod).

    Now gives more control over RTS, which BIOS apparently handles
    assuming an actual modem. See Jourdain, Dettman, and Duncan re serial
    port access.

    The PCMag TSR utility LITES.COM is very useful for monitoring
    the actual status register contents at both ends, though it does lead
    to data overruns.

    Programs TSTSER??.MOD are simple test applications.

  September 7, 1993 - clean up comments.
*)

FROM SYSTEM IMPORT AX, DX, SETREG, GETREG, SWI, OUTBYTE, INBYTE;
IMPORT TimeDate;
(*IMPORT SerTest;              (* **********TEST *)*)

CONST
  (* BIOS interrupt 14H functions: *)
  InitFunc  = 0000H;
  WriteFunc = 0100H;
  ReadFunc  = 0200H;
  StatusFunc= 0300H;
  
  (* register base addresses of serial ports 1-4 *)
  Base1 = 03F8H;
  Base2 = 02F8H;
  Base3 = 03E8H;
  Base4 = 02E8H;

  (* offsets of serial port registers relative to base. *)
  ReceiveOffset  = 0;
  TransmitOffset = 0;
  ModemConOffset  = 4;
  LineStatOffset = 5;
  ModemStatOffset= 6;

  (* bits in line status register: *)
  DataReceived = 0;

  (* bits in modem control register: *)
  SetRTS = 1;
  SetDTR = 0;

  (* Bits in modem status register *)
  GetDCD = 7;
  GetDSR = 5;
  GetCTS = 4;

  Errors = {TimeOut, DataError, FramingErr, ParityErr, OverrunErr};
  SeriousStuff = Errors + {BreakDetect, DataReady};

TYPE
  (* for use by procs PrepareTiming and TimeHasPassed (and their clients) *)
  TimerData =
    RECORD
      startMin, startMil, delay : CARDINAL;
      clockRunning : BOOLEAN;
    END; (* record  *)

VAR
  portInfo : ARRAY ComPort OF
    RECORD
      (* register addresses: *)
      ReceiverReg : CARDINAL;
      TransmitReg : CARDINAL;
      ModemConReg : CARDINAL;
      LineStatReg : CARDINAL;
      ModemStatReg: CARDINAL;
      held : BOOLEAN;        (* got a char or an error waiting. *)
      err  : BOOLEAN;        (* if held AND err then an error occurred. *)
      chr  : CHAR;           (* if held AND NOT err, this is the nxt char. *)
    END; (* record  *)


PROCEDURE TurnRTS( which : ComPort; on : BOOLEAN);
  (* Internal. *)
  VAR
    setting : BITSET;
BEGIN
  setting := {SetDTR};
  IF on THEN
    INCL( setting, SetRTS);
  END; (* if on *)
  OUTBYTE( portInfo[which].ModemConReg, setting);
END TurnRTS; (* procedure *)



PROCEDURE InitPort( which : ComPort; settings : CARDINAL) : BOOLEAN;
  (* Returns FALSE if time out. Does not flush input. *)
  VAR
    ch  : CHAR;
    baseReg : CARDINAL;
    result : BITSET;
BEGIN (* procedure InitPort *)
  CASE which OF
      1 : baseReg := Base1;
    | 2 : baseReg := Base2;
    | 3 : baseReg := Base3;
    | 4 : baseReg := Base4;
    ELSE RETURN FALSE;
  END; (* case which *)
  WITH portInfo[which] DO
    ReceiverReg := baseReg + ReceiveOffset;
    TransmitReg := baseReg + TransmitOffset;
    ModemConReg := baseReg + ModemConOffset;
    LineStatReg := baseReg + LineStatOffset;
    ModemStatReg:= baseReg + ModemStatOffset;
    held := FALSE;
  END; (* with portInfo *)
  
  (* Call ROM BIOS Serial Port initialization function. *)
  SETREG( DX, which - 1);
  SETREG( AX, InitFunc + settings);
  SWI(14H);
  GETREG( AX, result);
  SerialStatus[which] := result;
  IF TimeOut IN result THEN
    RETURN FALSE;
  END;
  TurnRTS( which, TRUE);
  RETURN TRUE;
END InitPort; (* procedure *)


PROCEDURE GetStatus( which : ComPort) : BITSET;
  (* gets status registers in BIOS-compatible form, i.e. with the port
     status in the high byte and modem status in the low byte.
     For test purposes, if str is non-empty and 
  *)
  VAR
    high, low : CARDINAL;
    status    : BITSET;
BEGIN (* procedure GetStatus *)
  WITH portInfo[which] DO
    INBYTE( LineStatReg, high);
    INBYTE( ModemStatReg, low);
  END; (* with portInfo *)
  (*$R-*)
  status := BITSET(high * 256 + low);
  (*$R=*)
  SerialStatus[ which] := status;
  RETURN status;
END GetStatus; (* procedure *)

(****
PROCEDURE TestStatus( id : ARRAY OF CHAR; which : ComPort);
  (**** internal, for TEST only. Terminates prog if any serial errors. *)
BEGIN (* procedure TestStatus *)
  status := GetStatus( which);
  SerTest.Check( id, Errors * status = {});
END TestStatus; (* procedure *)
****)




PROCEDURE PrepareTiming( VAR st : TimerData; delayMSec : CARDINAL);
  (* call before starting to check whether time has elapsed. *)
  (* very quick. delayMSec must be less than 5 seconds. *)
BEGIN (* procedure PrepareTiming *)
  WITH st DO
    clockRunning := FALSE;
    delay := delayMSec;
  END; (* with st *)
END PrepareTiming; (* procedure *)


PROCEDURE TimeHasPassed( VAR st : TimerData) : BOOLEAN;
  (* call repeatedly, including once early on to start the clock running. *)
  (* Returns true when specified delay has passed. *)
  VAR
    timeNow : TimeDate.Time;
BEGIN (* procedure TimeHasPassed *)
  TimeDate.GetTime( timeNow);
  WITH st DO
    IF NOT clockRunning THEN
      clockRunning := TRUE;
      startMin := timeNow.minute;
      startMil := timeNow.millisec;
    ELSE
      IF timeNow.minute # startMin THEN
        (* ok, it won't overflow, as long as delayMSec < 5536 *)
        (* because millisec must be pretty low still, since minute changed. *)
        INC( timeNow.millisec, 60000);
      END; (* if timeNow.minute *)
      IF timeNow.millisec > startMil + delay THEN
        RETURN TRUE;         (* requested time has expired. *)
      END; (* if timeNow.millisec *)
    END; (* if firstTime *)
  END; (* with st *)
  RETURN FALSE;
END TimeHasPassed; (* procedure *)



PROCEDURE WriteChar( which: ComPort; ch : CHAR) : BOOLEAN;
  (* returns false if timed out without sending. *)
  (**** Note: assumes no characters coming in, because does not
    check for them. In particular, I believe that any errors will be
    lost because they are only shown once in status register. Also, of
    course, overrun could be caused by not handling incoming chars quickly.
  *)
  CONST
    CanSend = {ShiftEmpty, HoldEmpty};
    TimeOutMSec = 1000;
  VAR
    status : BITSET;
    waiter : TimerData;
BEGIN (* procedure WriteChar *)
  PrepareTiming( waiter, TimeOutMSec);
  LOOP
    status := GetStatus( which);
    IF (status * CanSend = CanSend) AND (GetCTS IN status) THEN
      EXIT;
    END; (* if status *)
    IF TimeHasPassed( waiter) THEN
      RETURN FALSE;
    END; (* if TimeHasPassed *)
  END; (* loop  *)
  OUTBYTE( portInfo[which].TransmitReg, ch);
  RETURN TRUE;               
END WriteChar; (* procedure *)


PROCEDURE WriteLine( which : ComPort; str : ARRAY OF CHAR) : BOOLEAN;
  (* returns success/failure. *)
  CONST
    CReturn = 15C;
  VAR
    i : CARDINAL;
    ch : CHAR;
BEGIN (* procedure WriteLine *)
  i := 0;
  LOOP
    ch := str[i];
    IF ch = 0C THEN
      EXIT;
    END; (* if ch *)
    IF NOT WriteChar( which, ch) THEN
      RETURN FALSE;
    END; (* if NOT *)
    INC(i);
    IF i > HIGH(str) THEN
      EXIT;
    END; (* if i *)
  END; (* loop  *)
  RETURN WriteChar( which, CReturn);
END WriteLine; (* procedure *)



PROCEDURE ReadyToRead( which : ComPort) : BOOLEAN;
  (* returns TRUE if a character is available for reading from com port.
    Filters out Line Feeds.
    Actually reads if available, then stores for later request.
    If a character was read from port, turns off RTS until char is consumed.
  *)
  CONST
    LineFeed = 12C;
    BreakIndicator = 377C;
  VAR
    status : BITSET;
BEGIN (* procedure ReadyToRead *)
  WITH portInfo[which] DO
    IF NOT held THEN
      status := GetStatus( which);
      IF status * SeriousStuff # {} THEN
        TurnRTS( which, FALSE); (* until char is used, send no more please *)
        held := TRUE;
        err  := FALSE;
        IF Errors * status # {} THEN
          err  := TRUE;
        ELSIF BreakDetect IN status THEN
          chr := BreakIndicator;
        ELSE  (* DataReady *)
          INBYTE( ReceiverReg, chr);
          IF chr = LineFeed THEN
            held := FALSE;
            TurnRTS( which, TRUE);
          END; (* if chr *)
        END;
      END; (* if status *)
    END; (* if NOT *)
    RETURN held;
  END; (* with portInfo *)
END ReadyToRead; (* procedure *)


PROCEDURE ReadChar( which: ComPort; VAR ch : CHAR) : BOOLEAN;
  (* Reads char if available, else returns false. Also returns false
     if serial error. Filters out Line Feeds. 
     Return 377C char if break received.
     Turns on RTS after consuming the char.
   *)
BEGIN (* procedure ReadChar *)
  IF ReadyToRead( which) THEN
    WITH portInfo[which] DO
      ch   := chr;
      held := FALSE;
      TurnRTS( which, TRUE);        (* ok, send away! *)
      RETURN NOT err;
    END; (* with portInfo *)
  END; (* if ReadyToRead *)
  RETURN FALSE;
END ReadChar; (* procedure *)



PROCEDURE WaitBrieflyForChar( which: ComPort; delayMSec : CARDINAL) : BOOLEAN;
  (* Waits briefly for character and returns true if one is found
    within the specified time, but does not actually read it yet.
    delayMSec must be less than 5000, or else either 1 minute delay
    or arithmetic overflow may occur.
   *)
 VAR
  waiter : TimerData;
BEGIN (* procedure WaitBrieflyForChar *)
  PrepareTiming( waiter, delayMSec);
  WHILE NOT ReadyToRead( which) DO
    IF TimeHasPassed( waiter) THEN
      RETURN FALSE;
    END; (* if TimeHasPassed *)
  END; (* while NOT *)
  RETURN TRUE;
END WaitBrieflyForChar; (* procedure *)


PROCEDURE ClearInput( which : ComPort);
  (* Flush input. *)
  VAR
    dum : BOOLEAN;
    ch  : CHAR;
BEGIN (* procedure ClearInput *)
  WHILE WaitBrieflyForChar( which, 50)  DO
    dum := ReadChar( which, ch);
  END; (* while WaitBrieflyForChar *)
END ClearInput; (* procedure *)


PROCEDURE ReadWithTimeOut( which: ComPort; delayMSec : CARDINAL;
                           VAR ch : CHAR) : BOOLEAN;
  (* Returns false if time out or serial error. Else reads and sets ch. *)
BEGIN (* procedure ReadWithTimeOut *)
  RETURN WaitBrieflyForChar( which, delayMSec) AND ReadChar( which, ch);
END ReadWithTimeOut; (* procedure *)



PROCEDURE ReadLine( which: ComPort; VAR str : ARRAY OF CHAR) : BOOLEAN;
  (* Should be called after it is known that a character is available.
     Then expects all characters to come fairly rapidly, terminated by CR.
     Returns false if string fills up or serial port error or 
     time out before CR received.
  *)
  CONST
    TimeOut = 100;
    CReturn = 15C;
  VAR
    i : CARDINAL;
    ch: CHAR;
BEGIN (* procedure ReadLine *)
  FOR i := 0 TO HIGH( str) DO
    IF NOT ReadWithTimeOut( which, TimeOut, ch) THEN
      RETURN FALSE;
    END; (* if NOT *)
    IF ch = CReturn THEN
      str[i] := 0C;
      RETURN TRUE;
    END; (* if ch *)
    str[i] := ch;
  END; (* for i *)
  RETURN FALSE;              (* string full. *)
END ReadLine; (* procedure *)

END Serial. (* implementation module *)
(* CRC = 12825; 93 09 07 09 15 46 *)

