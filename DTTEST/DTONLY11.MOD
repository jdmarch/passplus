MODULE DTOnly11;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  August 18, 1994 5:22 PM 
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
  August 15, 1994 - DTOnly9 uses DT2821P6, also does D/A conversion,
    optional disk and VGA output, and keeps a test log. (To send to Gateway
    for testing with their P90 machine).
  August 18, 1994 - DTOnly11 uses revised DT2821, which handles AD error.
    Takes nADErr, bufBErr, lastBufB from DTOnly10.
    Also remove touch and timerLatchCount parameters.

*)
FROM SYSTEM IMPORT ADR, CODE, SWI;
IMPORT DebugPMD, DiagLog, RTSMain, Break2;
IMPORT InitLogitech, StringIO, FileIO;
IMPORT Keyboard;
IMPORT WriteOut, InOut, VGAGraphics;
IMPORT DT2821, DMA;

CONST
  ADGain = 1;
  DAChannel = 0;
  NDMABuffers = 2;
  FirstChan = 0;

  NumChansCard = 16;
  NumChansReal = 16.0;
  BaseFreqCard = 1000;
  BaseFreq     = 1000.0;

  SamFreq1 = BaseFreq * NumChansReal;
  SamFreqCard = BaseFreqCard * NumChansCard;

VAR
  DMABufSize : CARDINAL;
  buffersPerSec : LONGINT;
  diskBufSize : CARDINAL;
  dotInterval : LONGINT;
  diskInterval: LONGINT;
  screenInterval : LONGINT;
  color1, color2 : VGAGraphics.AColor;

  samFreq : REAL;
  DigitizingDone : BOOLEAN;
  ADError : BOOLEAN;
  newBuffer, timeToTalk, timeForDisk, timeForScreen : BOOLEAN;
  NBuffersDigitized : LONGINT;
  DMAbuf1, DMAbuf2 : DMA.BufferHeader;
  ch : CHAR;

  simulate : BOOLEAN;
  BaseAddr : CARDINAL;
  DMA1, DMA2 : CARDINAL;
  IRQ : CARDINAL;
  vgaMode : CARDINAL;
  yTransition : CARDINAL;

  fileHandle1, fileHandle2 : CARDINAL;

  nADErr : CARDINAL;
  lastBufB : BOOLEAN;
  bufBErr : BOOLEAN;
  ADErrBlock : LONGINT;

PROCEDURE GetParam( str : ARRAY OF CHAR) : CARDINAL;
  VAR
    result : CARDINAL;
BEGIN
  InOut.WriteString( str);
  InOut.ReadCard( result);
  IF Break2.BreakHasHappened THEN RTSMain.Terminate( RTSMain.Normal); END;
  InOut.WriteLn;
  DiagLog.MsgCardEOL( str, result);
  RETURN result;
END GetParam;


PROCEDURE GetLongParam( str : ARRAY OF CHAR) : LONGINT;
BEGIN
  RETURN VAL(LONGINT, GetParam( str));
END GetLongParam;



PROCEDURE GetBool( str : ARRAY OF CHAR) : BOOLEAN;
  VAR
    ch : CHAR;
    result : BOOLEAN;
BEGIN (* procedure GetBool *)
  InOut.WriteString( str);
  LOOP
    InOut.Read( ch);
    IF Break2.BreakHasHappened THEN RTSMain.Terminate( RTSMain.Normal); END;
    ch := CAP(ch);
    result := ch = "Y";
    IF result OR (ch = "N") THEN
      InOut.Write(ch); InOut.WriteLn;
      DiagLog.Msg( str);
      IF result THEN
        DiagLog.MsgEOL("YES");
      ELSE
        DiagLog.MsgEOL("NO");
      END;
      RETURN result;
    END;
  END;
END GetBool;


PROCEDURE WriteResult( str : ARRAY OF CHAR; long : LONGINT);
BEGIN
  WriteOut.WriteSLE( str, long, 9);
  DiagLog.MsgLongEOL( str, long);
  DiagLog.Save;
END WriteResult;



PROCEDURE HandleADError() : BOOLEAN;
  (* Note in real life, error buffer handling should keep the buffer
    sequence consecutive. This does not. *)
BEGIN
  INC( nADErr);
  lastBufB := FALSE;
  ADError := TRUE;
  ADErrBlock := NBuffersDigitized;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);
  color1 := CHR( (ORD(color1)+1) MOD 16);
  color2 := CHR( (ORD(color2)+1) MOD 16);
  RETURN TRUE;
END HandleADError;



PROCEDURE HandleFullBuffer( bufB : BOOLEAN) : BOOLEAN;
  (* called from the DT2821 Interrupt Service Routine when each DMA
    buffer has been filled. Return TRUE if should continue.
  *)
BEGIN
  (*****
  IF lastBufB=bufB THEN
    bufBErr := TRUE;
    RETURN FALSE;
  END;
  ****)
  lastBufB := bufB;          (* just a reliability check. *)

  INC(NBuffersDigitized);
  IF bufB THEN
    DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  ELSE
    DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);
  END;
  DT2821.DAconvert( DAChannel, ORD(bufB));
  newBuffer := TRUE;
  timeToTalk := timeToTalk OR (NBuffersDigitized MOD dotInterval = 0L);
  timeForDisk := (diskInterval # 0L) AND
                 (timeForDisk OR (NBuffersDigitized MOD diskInterval = 1L));
  timeForScreen := (screenInterval # 0L) AND
                 (timeForScreen OR (NBuffersDigitized MOD screenInterval = 2L));
  RETURN TRUE;
END HandleFullBuffer;


PROCEDURE Talk;
BEGIN
  IF screenInterval = 0L THEN
    StringIO.WriteStr( StringIO.outp, ".");
  END; (* if screenInterval *)
  DiagLog.Long( NBuffersDigitized);
  DiagLog.EOL;
  DiagLog.Save;
END Talk;


PROCEDURE WriteToDisk;
  VAR
    handle : CARDINAL;
BEGIN
  IF ODD(NBuffersDigitized) THEN
    handle := fileHandle1;
  ELSE
    handle := fileHandle2;
  END;
  FileIO.SetFilePtr( handle, FileIO.FromStart, 0L);
  StringIO.PrintMessage(
    FileIO.BlockWrite( handle, ADR(NBuffersDigitized), diskBufSize));
END WriteToDisk;


PROCEDURE WriteToScreen;
BEGIN
  INC(yTransition, 3);
  IF yTransition >= VGAGraphics.Ymax THEN
    yTransition := 0;
  END;
  VGAGraphics.SetBackground( color1);
  VGAGraphics.ClearPixelRows( 0, yTransition);
  VGAGraphics.SetBackground( color2);
  VGAGraphics.ClearPixelRows( yTransition + 1, VGAGraphics.Ymax);
END WriteToScreen;

BEGIN (* module *) 
  DiagLog.Init("DTONLY.LOG");

  BaseAddr        := GetParam(    "Base Addr     ( 576 ) : ");
  DMA1            := GetParam(    "DMA chan 1    (   5 ) : ");
  DMA2            := GetParam(    "DMA chan 2    (   6 ) : ");
  IRQ             := GetParam(    "IRQ           (  15 ) : ");
  vgaMode         := GetParam(    "VGA mode      ( 106 ) : ");
  IF NOT VGAGraphics.SetModeNumber( CHR(vgaMode)) THEN
    vgaMode := 0;
  END;

  DMABufSize      := GetParam(    "DMA Buff Size (  16 ) : ");
  buffersPerSec   := VAL(LONGINT, SamFreqCard DIV DMABufSize);

  dotInterval     := GetLongParam("Talk time     (  10 ) : ") * buffersPerSec;

  diskBufSize     := GetParam    ("Disk buf size (2048 ) : ");
  diskInterval    := GetLongParam("Disk rate     (  10 ) : ");
  IF diskInterval # 0L THEN
    diskInterval := buffersPerSec DIV diskInterval;
    StringIO.PrintMessage(FileIO.CreateFile( fileHandle1, "DTONLY1.TMP"));
    StringIO.PrintMessage(FileIO.CreateFile( fileHandle2, "DTONLY2.TMP"));
  END;

  IF vgaMode # 0 THEN
    screenInterval:= GetLongParam("Screen rate   (  20 ) : ");
    IF screenInterval # 0L THEN
      screenInterval := buffersPerSec DIV screenInterval;
      yTransition := 0;
    END;
  ELSE
    screenInterval := 0L;
  END;
  
  simulate := FALSE;
  IF NOT DT2821.InterfaceSettings( BaseAddr, IRQ, simulate) THEN 
    simulate := TRUE;
    IF NOT DT2821.InterfaceSettings( BaseAddr, IRQ, simulate) THEN HALT END;
    DiagLog.MsgEOL("**** SIMULATION; no DT2821 present!! *****");
  END;
  DiagLog.Save;

  IF NOT DT2821.Initialize() THEN HALT END;
  IF NOT DT2821.SpecifyClockFrequency(SamFreq1, samFreq) THEN HALT END;

  IF NOT DMA.InitBuffer( DMAbuf1, DMABufSize) THEN HALT END;
  IF NOT DMA.InitBuffer( DMAbuf2, DMABufSize) THEN HALT END;
  DMA.PrepareWrite( DMAbuf1, DMA1, FALSE);
  DMA.PrepareWrite( DMAbuf2, DMA2, FALSE);

  DT2821.SpecifySequentialADChannels( FirstChan, NumChansCard, ADGain);

  DigitizingDone:= FALSE;
  ADError := FALSE;
  NBuffersDigitized := 0L;
  newBuffer := FALSE;
  timeToTalk := FALSE;
  timeForDisk := FALSE;
  timeForScreen := FALSE;
  nADErr := 0;
  lastBufB := FALSE;
  bufBErr := FALSE;
  color1 := VGAGraphics.Red;
  color2 := VGAGraphics.Blue;

  IF screenInterval # 0L THEN
    VGAGraphics.GraphicsMode( TRUE);
    VGAGraphics.DisplayOn( TRUE);
  END;

  DT2821.BeginDigitizing( HandleFullBuffer, HandleADError);
  REPEAT 
    IF simulate THEN
      CODE(55H); SWI(77H); CODE(5DH);      (* AD interrupt. *)
    END;
    IF ADError THEN
      ADError := FALSE;
      IF screenInterval = 0L THEN
        StringIO.WriteStr( StringIO.outp, "*");
      END;
      DiagLog.MsgLongEOL( "ADError at block", ADErrBlock);
      DiagLog.Save;
    END;
    IF newBuffer THEN
      newBuffer := FALSE;
      IF timeToTalk THEN
        timeToTalk := FALSE;
        Talk;
      END;
      IF timeForDisk THEN
        timeForDisk := FALSE;
        WriteToDisk;
      END;
      IF timeForScreen THEN
        timeForScreen := FALSE;
        WriteToScreen;
      END;
    END; (* if newBuffer *)
    DigitizingDone := Keyboard.KeyPressed();
    IF DigitizingDone  THEN
      Keyboard.Read( ch);
    END;
  UNTIL DigitizingDone;
  DT2821.StopDigitizing;

  IF screenInterval # 0L THEN
    VGAGraphics.TextMode;
    VGAGraphics.DisplayOn( TRUE);
  END;

  IF ADError THEN 
    WriteResult( "*** AD Error ***. Buffers digitized: ", NBuffersDigitized);
  ELSE
    WriteResult( "Key hit. Buffers digitized: ", NBuffersDigitized);
  END;
  IF bufBErr THEN
    WriteOut.WriteSE( "Buffer B parity error");
  END;
  WriteResult("Number of AD errors: ", VAL(LONGINT,nADErr));
END DTOnly11.
(* CRC = 99999; 99 99 99 99 99 99 *)

