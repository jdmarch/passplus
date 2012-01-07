MODULE DTOnly4;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  August 13, 1994 6:31 AM 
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
  August 12, 1994 - interrupt version, but uses DT2821NR (No Reals) to
    see whether problem disappears when FPU is not in use.
  August 13, 1994 - variable buffer size

*)
IMPORT Keyboard;
IMPORT InOut, LongIO;
IMPORT DT2821NR, DMA;

CONST
  BaseAddr = 576;
  IntDevice = 15;
  NDMABuffers = 2;
  DMA1 = 5;
  DMA2 = 6;
  FirstChan = 0;
  NumChans = 16;
  ADGain = 1;
  BaseFreq = 1000;
  Prescale = 2;              (* i.e. 1E6 basic clock rate *)
  Counter  = 100 * (10000 DIV BaseFreq) DIV NumChans;
  DotInterval = 1000L;
  Header = "1000 bufs/dot / (16*1000 samps/sec).";
  (* note this produces a dot every DMABufSize/16 seconds. *)

VAR
  DMABufSize : CARDINAL;
  samFreq : CARDINAL;
  DigitizingDone : BOOLEAN;
  ADError : BOOLEAN;
  newBuffer : BOOLEAN;
  NBuffersDigitized : LONGINT;
  DMAbuf1, DMAbuf2 : DMA.BufferHeader;
  ch : CHAR;


PROCEDURE WriteSLE( str : ARRAY OF CHAR; num : LONGINT; len : CARDINAL);
  (* write a string, a LongInt, and an End of Line *)
BEGIN (* procedure WriteSLE *)
  InOut.WriteString(str);
  LongIO.WriteLongInt( num, len);
  InOut.WriteLn;
END WriteSLE; (* procedure *)


PROCEDURE Message( str : ARRAY OF CHAR);
BEGIN (* procedure WriteSE *)
  InOut.WriteString(str);
  InOut.WriteLn;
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


BEGIN (* module *) 
  (*  Message(Header);*)
  InOut.WriteString(Header);
  InOut.WriteString(" DMA Buff Size?: ");
  InOut.ReadCard( DMABufSize);

  IF NOT DT2821NR.InterfaceSettings( BaseAddr, IntDevice, FALSE ) THEN HALT END;
  IF NOT DT2821NR.Initialize() THEN HALT END;
  DT2821NR.SpecifyClockFrequency(Prescale, Counter);

  IF NOT DMA.InitBuffer( DMAbuf1, DMABufSize) THEN HALT END;
  IF NOT DMA.InitBuffer( DMAbuf2, DMABufSize) THEN HALT END;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);

  DT2821NR.SpecifySequentialADChannels( FirstChan, NumChans, ADGain);

  DigitizingDone:= FALSE;
  ADError := FALSE;
  NBuffersDigitized := 0L;
  newBuffer := FALSE;

  DT2821NR.BeginDigitizing( HandleFullBuffer, HandleADError);
  REPEAT 
    IF newBuffer THEN
      newBuffer := FALSE;
      IF NBuffersDigitized MOD DotInterval = 0L THEN
        InOut.Write(".");
      END;
      DigitizingDone := Keyboard.KeyPressed();
      IF DigitizingDone  THEN
        Keyboard.Read( ch);
      END;

    END; (* if newBuffer *)
  UNTIL DigitizingDone;
  DT2821NR.StopDigitizing;

  IF ADError THEN 
    WriteSLE("*** AD Error ***. Buffers digitized: ",
                             NBuffersDigitized, 7);
  ELSE
    WriteSLE("Key hit. Buffers digitized: ",
                             NBuffersDigitized, 7);
  END;
END DTOnly4.
(* CRC = 99999; 99 99 99 99 99 99 *)

