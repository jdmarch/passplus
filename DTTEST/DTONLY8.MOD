MODULE DTOnly8;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  August 13, 1994 5:27 PM 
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
  August 1, 1994 - software interrupt version DTOnly3 uses DT2821P2.
  August 12, 1994 - increase base freq to 2500 Hz.
  August 13, 1994 - base freq back to 1000 Hz; variable buffer size.
  August 13, 1994 - DTOnly6 uses DT2821P3.
  August 13, 1994 - DTOnly7 uses DT2821P4, has "disable Ints" option.
  August 13, 1994 - DTOnly8 uses DT2821P5.

*)
FROM SYSTEM IMPORT ENABLE, DISABLE;
IMPORT DebugPMD;
IMPORT InitLogitech, StringIO;
IMPORT Keyboard;
IMPORT WriteOut, InOut;
IMPORT DT2821P5, DMA;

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
  Header = "1000 bufs/dot / (16*1000 samps/sec).";
  (* note this produces a dot every DMABufSize/16 seconds. *)

VAR
  DMABufSize : CARDINAL;
  samFreq : REAL;
  DigitizingDone : BOOLEAN;
  ADError : BOOLEAN;
  newBuffer : BOOLEAN;
  NBuffersDigitized : LONGINT;
  DMAbuf1, DMAbuf2 : DMA.BufferHeader;
  ch : CHAR;
  touch, disable : BOOLEAN;

PROCEDURE Message( str : ARRAY OF CHAR);
BEGIN
  WriteOut.WriteSE( str);
END Message;


PROCEDURE GetBool( str : ARRAY OF CHAR) : BOOLEAN;
  VAR
    ch : CHAR;
    result : BOOLEAN;
BEGIN (* procedure GetBool *)
  InOut.WriteString( str);
  LOOP
    InOut.Read( ch);
    ch := CAP(ch);
    result := ch = "Y";
    IF result OR (ch = "N") THEN
      InOut.Write(ch); InOut.Write(",");
      RETURN result;
    END;
  END;
END GetBool;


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


PROCEDURE Touch;
BEGIN
  IF touch THEN 
    IF disable THEN
      DISABLE;
    END;
    DT2821P5.Touch;
    IF disable THEN
      ENABLE;
    END;
  END;
END Touch;



BEGIN (* module *) 
  (*  Message(Header);*)
  InOut.WriteString(Header);
  InOut.WriteString(" DMA Buff Size?: ");
  InOut.ReadCard( DMABufSize);
  InOut.WriteLn;
  touch := GetBool( "Touch? (Y/N): ");
  IF touch THEN
    disable := GetBool( "IOF when touch?: ");
  END;

  IF NOT DT2821P5.InterfaceSettings( BaseAddr, IntDevice, FALSE ) THEN HALT END;
  IF NOT DT2821P5.Initialize() THEN HALT END;
  IF NOT DT2821P5.SpecifyClockFrequency(SamFreq1, samFreq) THEN HALT END;

  IF NOT DMA.InitBuffer( DMAbuf1, DMABufSize) THEN HALT END;
  IF NOT DMA.InitBuffer( DMAbuf2, DMABufSize) THEN HALT END;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);

  DT2821P5.SpecifySequentialADChannels( FirstChan, NumChans, ADGain);

  DigitizingDone:= FALSE;
  ADError := FALSE;
  NBuffersDigitized := 0L;
  newBuffer := FALSE;

  DT2821P5.BeginDigitizing( HandleFullBuffer, HandleADError);
  REPEAT 
    Touch;
    IF newBuffer THEN
      newBuffer := FALSE;
      IF NBuffersDigitized MOD DotInterval = 0L THEN
        StringIO.WriteStr( StringIO.outp, ".");
        Touch;
      END;
      DigitizingDone := Keyboard.KeyPressed();
      IF DigitizingDone  THEN
        Keyboard.Read( ch);
      END;
    END; (* if newBuffer *)
  UNTIL DigitizingDone;
  DT2821P5.StopDigitizing;

  IF ADError THEN 
    WriteOut.WriteSLE("*** AD Error ***. Buffers digitized: ",
                             NBuffersDigitized, 7);
  ELSE
    WriteOut.WriteSLE("Key hit. Buffers digitized: ",
                             NBuffersDigitized, 7);
  END;
END DTOnly8.
(* CRC = 99999; 99 99 99 99 99 99 *)

