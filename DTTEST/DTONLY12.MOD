MODULE DTOnly12;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  August 18, 1994 8:39 PM 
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

*)
IMPORT InitLogitech, StringIO;
IMPORT Keyboard, LowLevel;
IMPORT WriteOut, InOut;
IMPORT DT2821, DMA, IntHandler;

CONST
  BaseAddr = 576;
  IntDevice = 15;
  NDMABuffers = 2;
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
  DMAbuf1, DMAbuf2 : DMA.BufferHeader;
  ch : CHAR;
  intOn : BOOLEAN;
  bufBHistory : ARRAY [0..100] OF CARDINAL;
  bufBCount : CARDINAL;
  i : CARDINAL;

PROCEDURE Message( str : ARRAY OF CHAR);
BEGIN
  WriteOut.WriteSE( str);
END Message;


PROCEDURE HandleADError() : BOOLEAN;
BEGIN
  ADError  := TRUE;
  ADErrBuf := NBuffersDigitized;
  DigitizingDone := TRUE;
  RETURN FALSE;
END HandleADError;


PROCEDURE HandleFullBuffer( bufB : BOOLEAN) : BOOLEAN;
  (* called from the DT2821 Interrupt Service Routine when each DMA
    buffer has been filled. Return TRUE if should continue.
  *)
BEGIN
  INC(NBuffersDigitized);
  IF bufB THEN
    DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
    bufBHistory[ bufBCount] := VAL(CARDINAL, NBuffersDigitized);
    INC(bufBCount);
  ELSE
    DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);
  END;
  newBuffer := TRUE;
  RETURN TRUE;
END HandleFullBuffer;


BEGIN (* module DTOnly *) 
  InOut.WriteString(" DMA Buff Size?: ");
  InOut.ReadCard( DMABufSize);

  IF NOT DT2821.InterfaceSettings( BaseAddr, IntDevice, FALSE ) THEN HALT END;
  IF NOT DT2821.Initialize() THEN HALT END;
  IF NOT DT2821.SpecifyClockFrequency(SamFreq1, samFreq) THEN HALT END;

  IF NOT DMA.InitBuffer( DMAbuf1, DMABufSize) THEN HALT END;
  IF NOT DMA.InitBuffer( DMAbuf2, DMABufSize) THEN HALT END;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);

  DT2821.SpecifySequentialADChannels( FirstChan, NumChans, ADGain);

  DigitizingDone:= FALSE;
  ADError := FALSE;
  NBuffersDigitized := 0L;
  newBuffer := FALSE;
  intOn := TRUE;
  bufBCount := 0;

  DT2821.BeginDigitizing( HandleFullBuffer, HandleADError);
  REPEAT 
    IF newBuffer THEN
      newBuffer := FALSE;
      IF NBuffersDigitized = 1L THEN
        LowLevel.Fill( DMAbuf1.addr, DMABufSize, 377C);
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
  UNTIL DigitizingDone;
  DT2821.StopDigitizing;

  IF ADError THEN 
    WriteOut.WriteSLE("*** AD Error after buffer : ",
                             ADErrBuf, 7);
  ELSE
    WriteOut.WriteSLE("Key hit. Buffers digitized: ",
                             NBuffersDigitized, 7);
  END;
  FOR i := 1 TO bufBCount DO
    WriteOut.WriteSCE(" Buf B set in buffer ", bufBHistory[i-1], 5);
  END;
  INC( DMAbuf1.addr, DMABufSize * 2 - 2);
  WriteOut.WriteSCE( "Last word of first buf : ", 
                     CARDINAL(DMAbuf1.addr^), 5 );
END DTOnly12.
(* CRC = 99999; 99 99 99 99 99 99 *)

