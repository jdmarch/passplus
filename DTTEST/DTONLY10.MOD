MODULE DTOnly10;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  August 17, 1994 11:37 PM 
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
  August 16, 1994 - DTONLY10, from DTONLY. Uses temporary DT2821 that
    includes forced ADError.

*)
IMPORT InitLogitech, StringIO;
IMPORT DebugPMD;
IMPORT Keyboard;
IMPORT WriteOut, InOut;
IMPORT DT2821, DMA;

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
  newBuffer : BOOLEAN;
  NBuffersDigitized : LONGINT;
  DMAbuf1, DMAbuf2 : DMA.BufferHeader;
  ch : CHAR;
  nADErr : CARDINAL;
  lastBufB : BOOLEAN;
  bufBErr : BOOLEAN;

PROCEDURE Message( str : ARRAY OF CHAR);
BEGIN
  WriteOut.WriteSE( str);
END Message;


PROCEDURE HandleADError() : BOOLEAN;
  (* Note in real life, error buffer handling should keep the buffer
    sequence consecutive. This does not. *)
BEGIN
  INC( nADErr);
  lastBufB := FALSE;
  ADError := TRUE;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);
  RETURN TRUE;
END HandleADError;


PROCEDURE HandleFullBuffer( bufB : BOOLEAN) : BOOLEAN;
  (* called from the DT2821 Interrupt Service Routine when each DMA
    buffer has been filled. Return TRUE if should continue.
  *)
BEGIN
  IF lastBufB=bufB THEN
    bufBErr := TRUE;
    RETURN FALSE;
  END;
  lastBufB := bufB;          (* just a reliability check. *)

  INC(NBuffersDigitized);
  IF bufB THEN
    DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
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
  nADErr := 0;
  lastBufB := FALSE;
  bufBErr := FALSE;

  DT2821.BeginDigitizing( HandleFullBuffer, HandleADError);
  REPEAT 
    IF ADError THEN
      ADError := FALSE;
      StringIO.WriteStr( StringIO.outp, "*");
    END;
    IF newBuffer THEN
      newBuffer := FALSE;
      IF NBuffersDigitized MOD DotInterval = 0L THEN
        StringIO.WriteStr( StringIO.outp, ".");
      END;
      DigitizingDone := Keyboard.KeyPressed();
      IF DigitizingDone  THEN
        Keyboard.Read( ch);
      END;

    END; (* if newBuffer *)
  UNTIL DigitizingDone;
  DT2821.StopDigitizing;

  IF ADError THEN 
    WriteOut.WriteSLE("*** AD Error ***. Buffers digitized: ",
                             NBuffersDigitized, 7);
  ELSE
    WriteOut.WriteSLE("Key hit. Buffers digitized: ",
                             NBuffersDigitized, 7);
  END;
  IF bufBErr THEN
    WriteOut.WriteSE( "Buffer B parity error");
  END;
  WriteOut.WriteSCE("Number of AD errors: ", nADErr, 5);
END DTOnly10.
(* CRC = 99999; 99 99 99 99 99 99 *)

