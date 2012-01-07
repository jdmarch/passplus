IMPLEMENTATION MODULE Serial;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 6, 1993 3:48 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Simple low-throughput text I/O via serial port.

Revision History:
  September 5, 1993 - new. Works ok talking to internal modem.
  September 6, 1993 - Change WaitBrieflyForChar so timer not checked unless 
    wait. Return 377C char if break received.

    Solved problem running with null modem setup. Strangely, the port will
    apparently not receive a character over a null modem unless its RTS 
    (Request To Send) is turned on (this comes through at the sending end
    as Clear To Send). Moreover, when the BIOS reads a character
    it apparently turns RTS off, so we need to turn it back on.

    This appears to be different from its defined use, and is not discussed 
    in Duncan, Dettman, or Jourdain. Jourdain (378) defines the bits.
    Duncan's example (105) and the Logitech driver (RS232*.MOD) turn on RTS 
    once only. The PCMag TSR utility LITES.COM is very useful for monitoring
    the actual status register contents at both ends.

*)
FROM SYSTEM IMPORT AX, DX, SETREG, GETREG, SWI, OUTBYTE;
IMPORT TimeDate;

CONST
  InitFunc  = 0000H;
  WriteFunc = 0100H;
  ReadFunc  = 0200H;
  StatusFunc= 0300H;

  Errors = {TimeOut, DataError, BreakDetect, 
            FramingErr, ParityErr, OverrunErr};

VAR
  hold : ARRAY ComPort OF
    RECORD
      held : BOOLEAN;        (* got a char or an error waiting. *)
      err  : BOOLEAN;        (* if held AND err then an error occurred. *)
      chr  : CHAR;           (* if held AND NOT err, this is the nxt char. *)
    END; (* record  *)

PROCEDURE ComBIOS( which : ComPort; settings : CARDINAL) : BITSET;
  (* Internal. Both returns result and puts it in SerialStatus. *)
  VAR
    result : BITSET;
BEGIN (* procedure ComBIOS *)
  SETREG( DX, which - 1);
  SETREG( AX, settings);
  SWI(14H);
  GETREG( AX, result);
  SerialStatus[which] := result;
  RETURN result;
END ComBIOS; (* procedure *)


PROCEDURE TurnOnRTS( which : ComPort);
  (* Internal. *)
  (* PC ROM BIOS seems to turn RTS off whenever it receives a character *)  
  VAR
    modemCR : CARDINAL;      (* modem control register. *)
BEGIN (* procedure TurnOnRTS *)
  CASE which OF
      1 : modemCR := 03FCH;
    | 2 : modemCR := 02FCH;
    | 3 : modemCR := 03ECH;
    | 4 : modemCR := 02ECH;
  END; (* case which *)
  OUTBYTE(modemCR, 3); (* set DTR and RTS signals *)
END TurnOnRTS; (* procedure *)


PROCEDURE InitPort( which : ComPort; settings : CARDINAL) : BOOLEAN;
  (* Returns FALSE if time out. Does not flush input. *)
  VAR
    ch  : CHAR;
BEGIN (* procedure InitPort *)
  hold[which].held := FALSE;
  IF TimeOut IN ComBIOS( which, settings + InitFunc) THEN
    RETURN FALSE;
  END;
  TurnOnRTS( which);
  RETURN TRUE;
END InitPort; (* procedure *)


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


PROCEDURE WriteChar( which: ComPort; ch : CHAR) : BOOLEAN;
  (* returns success/failure. *)
BEGIN (* procedure WriteChar *)
  RETURN NOT (DataError IN ComBIOS( which, ORD(ch) + WriteFunc));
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


PROCEDURE InternalReadyToRead( which : ComPort) : BOOLEAN;
  (* internal. *)
BEGIN 
  RETURN DataReady IN ComBIOS( which, StatusFunc);
END InternalReadyToRead; (* procedure *)


PROCEDURE InternalReadChar( which: ComPort; VAR ch : CHAR) : BOOLEAN;
  (* Internal. Must call InternalReadyToRead first. Returns success/failure. *)
  (* Return 377C char if break received. *)
  VAR
    result : BITSET;
BEGIN
  result := ComBIOS( which, ReadFunc);
  TurnOnRTS( which);
  IF BreakDetect IN result THEN
    ch := 377C;
  ELSE
    ch := CHR(CARDINAL(result) MOD 256);
  END; (* if BreakDetect *)
  RETURN NOT (DataError IN result);
END InternalReadChar; (* procedure *)


PROCEDURE ReadyToRead( which : ComPort) : BOOLEAN;
  (* returns TRUE if a character is available for reading from com port. *)
  (* Filters out Line Feeds. *)
  (* Actually reads if available, then stores for later request *)
  CONST
    LineFeed = 12C;
BEGIN (* procedure ReadyToRead *)
  WITH hold[which] DO
    IF NOT held THEN
      IF InternalReadyToRead( which) THEN
        IF InternalReadChar( which, chr) THEN
          held := chr # LineFeed;
        ELSE
          held := TRUE;
          err  := TRUE;
        END; (* if InternalReadChar *)
      END; (* if InternalReadyToRead *)
    END; (* if NOT *)
    RETURN held;
  END; (* with hold *)
END ReadyToRead; (* procedure *)


PROCEDURE ReadChar( which: ComPort; VAR ch : CHAR) : BOOLEAN;
  (* Reads char if available, else returns false. Also returns false
     if serial error. Filters out Line Feeds. 
     Return 377C char if break received.
   *)
BEGIN (* procedure ReadChar *)
  IF ReadyToRead( which) THEN
    WITH hold[which] DO
      ch   := chr;
      held := FALSE;
      RETURN err;
    END; (* with hold *)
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
    timeNow : TimeDate.Time;
    startMin, startMil : CARDINAL;
    firstTime : BOOLEAN;
BEGIN (* procedure WaitBrieflyForChar *)
  firstTime := TRUE;
  WHILE NOT ReadyToRead( which) DO
    TimeDate.GetTime( timeNow);
    IF firstTime THEN
      firstTime := FALSE;
      startMin := timeNow.minute;
      startMil := timeNow.millisec;
    ELSE
      IF timeNow.minute # startMin THEN
        (* ok, it won't overflow, as long as delayMSec < 5536 *)
        (* because millisec must be pretty low still, since minute changed. *)
        INC( timeNow.millisec, 60000);
      END; (* if timeNow.minute *)
      IF timeNow.millisec > startMil + delayMSec THEN
        RETURN FALSE;        (* Time out. *)
      END; (* if timeNow.millisec *)
    END; (* if firstTime *)
  END; (* while NOT *)
  RETURN TRUE;
END WaitBrieflyForChar; (* procedure *)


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
(* CRC = 99999; 99 99 99 99 99 99 *)

