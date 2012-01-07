MODULE DTOnly13;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  August 19, 1994 10:55 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Only run digitization.
  Purpose is to discover why A/D error occurs intermittently
  when digitization is run on a Pentium. Apparently no VGA graphics,
  no disk activity, and no EMS are necessary to cause the crash.
  Seems to be a timing problem: something just happening too fast.

  I don't know if interrupts are involved; for the first cut, 
  I guess I'll leave interrupt processing in.

Revision History:
  July 30, 1994 - new.
  August 13, 1994 - variable dma buffer size.
  August 18, 1994 - DTOnly12 turns DT interrupt off to see when
    ADError occurs.
  August 19, 1994 - DTOnly13 has 10 DMA bufs, halts when they are
    mostly full so we can pmd and see what happened.

*)
FROM SYSTEM IMPORT ADDRESS;
IMPORT DebugPMD, SavePMD;
IMPORT InitLogitech, StringIO;
IMPORT Keyboard, LowLevel;
IMPORT WriteOut, InOut;
IMPORT DT2821, DMA, IntHandler;

CONST
  BaseAddr = 576;
  IntDevice = 15;
  NDMABuffers = 9;
  DMA1 = 5;
  DMA2 = 6;
  FirstChan = 0;
  NumChans = 16;
  NumChansReal = 16.0;
  ADGain = 1;
  BaseFreq = 1000.0;
  SamFreq1 = BaseFreq * NumChansReal;
  DotInterval = 1000L;

VAR
  DMABufSize : CARDINAL;
  samFreq : REAL;
  DigitizingDone : BOOLEAN;
  ADError : BOOLEAN;
  ADErrBuf : LONGINT;
  newBuffer : BOOLEAN;
  NBuffersDigitized : LONGINT;
  DMAbufs  : ARRAY [1..NDMABuffers] OF DMA.BufferHeader;
  ch : CHAR;
  intOn : BOOLEAN;
  bufBHistory : ARRAY [0..100] OF CARDINAL;
  bufBCount : CARDINAL;
  i : CARDINAL;
  nextDMA : CARDINAL;
  stopCount : CARDINAL;

PROCEDURE Message( str : ARRAY OF CHAR);
BEGIN
  WriteOut.WriteSE( str);
END Message;

PROCEDURE NextDMA( which : CARDINAL);
BEGIN
  DMA.PrepareWrite( DMAbufs[nextDMA], which, FALSE);
  INC(nextDMA);
END NextDMA;



PROCEDURE HandleADError() : BOOLEAN;
BEGIN
  ADError  := TRUE;
  INC(NBuffersDigitized,2);  (**** assumes that these were already filled. *)
  ADErrBuf := NBuffersDigitized;
  IF nextDMA > NDMABuffers THEN
    RETURN FALSE;
  END;
  NextDMA( DMA1);
  NextDMA( DMA2);
  RETURN TRUE;
END HandleADError;


PROCEDURE HandleFullBuffer( bufB : BOOLEAN) : BOOLEAN;
  (* called from the DT2821 Interrupt Service Routine when each DMA
    buffer has been filled. Return TRUE if should continue.
  *)
BEGIN
  INC(NBuffersDigitized);
  IF nextDMA > NDMABuffers THEN
    RETURN FALSE;
  END;
  IF bufB THEN
    NextDMA( DMA1);
    bufBHistory[ bufBCount] := VAL(CARDINAL, NBuffersDigitized);
    INC(bufBCount);
  ELSE
    NextDMA( DMA2);
  END;
  newBuffer := TRUE;
  RETURN TRUE;
END HandleFullBuffer;


PROCEDURE WriteOutBuffers;
  VAR
    i,j,k : CARDINAL;
    nn : INTEGER;
    p : ADDRESS;
BEGIN (* procedure WriteOutBuffers *)
  FOR i := 1 TO NDMABuffers DO
    InOut.WriteLn;
    p := DMAbufs[i].addr;
    FOR j := 1 TO 2 DO
      FOR k := 1 TO NumChans DO
        nn := INTEGER(p^);
        IF nn < 0 THEN
          InOut.WriteString(" ---");
        ELSE
          InOut.WriteInt( nn-2048, 4);
        END; (* if nn *)
        INC(p,2);
      END;
      InOut.WriteLn;
    END;
  END;
END WriteOutBuffers;



BEGIN (* module DTOnly *) 
  InOut.WriteString(" DMA Buff Size?: ");
  InOut.ReadCard( DMABufSize);
  InOut.WriteString(" Stop after how many?: ");
  InOut.ReadCard( stopCount);

  IF NOT DT2821.InterfaceSettings( BaseAddr, IntDevice, FALSE ) THEN HALT END;
  IF NOT DT2821.Initialize() THEN HALT END;
  IF NOT DT2821.SpecifyClockFrequency(SamFreq1, samFreq) THEN HALT END;

  FOR i := 1 TO NDMABuffers DO
    IF NOT DMA.InitBuffer( DMAbufs[i], DMABufSize) THEN HALT END;
    LowLevel.Fill( DMAbufs[i].addr, DMABufSize, 377C);
  END; (* for i *)
  InOut.WriteLn;

  nextDMA := 1;
  NextDMA( DMA1);
  NextDMA( DMA2);

  DT2821.SpecifySequentialADChannels( FirstChan, NumChans, ADGain);

  DigitizingDone:= FALSE;
  ADError := FALSE;
  NBuffersDigitized := 0L;
  ADErrBuf := 0L;
  newBuffer := FALSE;
  intOn := TRUE;
  bufBCount := 0;

  WHILE Keyboard.KeyPressed()  DO
    Keyboard.Read( ch);
  END;

  SavePMD.Install;

  DT2821.BeginDigitizing( HandleFullBuffer, HandleADError);
  LOOP
    IF newBuffer THEN
      IF NBuffersDigitized > VAL(LONGINT,stopCount) THEN
        EXIT;
      END;
      IF nextDMA >= NDMABuffers  THEN
        EXIT;
      END;
      newBuffer := FALSE;
      IF NBuffersDigitized = 1L THEN
        IntHandler.InterruptOff;
        intOn := FALSE;
      END;
    END; (* if newBuffer *)

    IF Keyboard.KeyPressed() THEN
      Keyboard.Read( ch);
      IF intOn THEN
        DigitizingDone := TRUE;
      ELSE
        IntHandler.InterruptOn;
        intOn := TRUE;
      END;
    END; (* if Keyboard.KeyPressed *)
    IF DigitizingDone THEN
      EXIT;
    END;
  END; (* loop  *)
  DT2821.StopDigitizing;
  WriteOutBuffers;

  WriteOut.WriteSLE("Buffers digitized: ", NBuffersDigitized, 3);
  WriteOut.WriteSLE("AD error was at ", ADErrBuf, 3);
  FOR i := 1 TO bufBCount DO
    WriteOut.WriteSCE(" Buf B set in buffer ", bufBHistory[i-1], 3);
  END;
END DTOnly13.
(* CRC = 99999; 99 99 99 99 99 99 *)

