MODULE DTOnly2;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  July 31, 1994 7:40 PM 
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
  July 30, 1994 - new (as DTOnly).
  July 31, 1994 - non-interrupt version DTOnly2 uses DT2821Poll.

*)
IMPORT DebugPMD;
IMPORT InitLogitech, StringIO;
IMPORT Keyboard;
IMPORT WriteOut;
IMPORT DT2821Poll, DMA;

CONST
  BaseAddr = 576;
  IntDevice = 15;
  NDMABuffers = 2;
  DMABufSize = 512;
  DMA1 = 5;
  DMA2 = 6;
  FirstChan = 0;
  NumChans = 16;
  NumChansReal = 16.0;
  ADGain = 1;
  BaseFreq = 1000.0;
  SamFreq1 = BaseFreq * NumChansReal;
  DotInterval = 1000L;
  Header = " 16 chan * 1000 Hz, 512 byte DMA buf, dot every 1000 bufs.";

VAR
  samFreq : REAL;
  DigitizingDone : BOOLEAN;
  ADError : BOOLEAN;
  newBuffer : BOOLEAN;
  NBuffersDigitized : LONGINT;
  DMAbuf1, DMAbuf2 : DMA.BufferHeader;
  ch : CHAR;

PROCEDURE Message( str : ARRAY OF CHAR);
BEGIN
  WriteOut.WriteSE( str);
END Message;


PROCEDURE HandleADError() : BOOLEAN;
BEGIN
  ADError  := TRUE;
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
  ELSE
    DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);
  END;
  newBuffer := TRUE;
  RETURN TRUE;
END HandleFullBuffer;


BEGIN (* module DTOnly2 *) 
  (*  Message(Header);*)
  IF NOT DT2821Poll.InterfaceSettings( BaseAddr, FALSE ) THEN HALT END;
  IF NOT DT2821Poll.Initialize() THEN HALT END;
  IF NOT DT2821Poll.SpecifyClockFrequency(SamFreq1, samFreq) THEN HALT END;

  IF NOT DMA.InitBuffer( DMAbuf1, DMABufSize) THEN HALT END;
  IF NOT DMA.InitBuffer( DMAbuf2, DMABufSize) THEN HALT END;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);

  DT2821Poll.SpecifySequentialADChannels( FirstChan, NumChans, ADGain);

  DigitizingDone:= FALSE;
  ADError := FALSE;
  NBuffersDigitized := 0L;
  newBuffer := FALSE;

  DT2821Poll.BeginDigitizing( HandleFullBuffer, HandleADError);
  REPEAT 
    DT2821Poll.WaitForADDone;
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
  DT2821Poll.StopDigitizing;

  IF ADError THEN 
    WriteOut.WriteSLE("*** AD Error ***. Buffers digitized: ",
                             NBuffersDigitized, 7);
  ELSE
    WriteOut.WriteSLE("Key hit. Buffers digitized: ",
                             NBuffersDigitized, 7);
  END;
END DTOnly2.
(* CRC = 99999; 99 99 99 99 99 99 *)

