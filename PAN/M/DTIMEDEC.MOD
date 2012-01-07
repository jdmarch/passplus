IMPLEMENTATION MODULE DTimeDecode;
(*
System:     Pass
Last Edit:  March 13, 1991 2:35 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Given a digitized time code signal (BCD or binary), try to decode it.
  Records the code and the time at which it was finished (this is the
  time at which it is considered to have occurred.)

Revision History:
  March 11-13, 1991 - new.
*)
IMPORT Numbers;
IMPORT DTChannels, DTimeQuery;
FROM PassTypes IMPORT PSamples;
FROM DTimeCode IMPORT TCI;

CONST
  ScaleDown = 8;             (* keeps numbers manageable. *)
  CurveLenDiv = 6;           (* see usage; more than half of ScaleDown. *)
VAR
  timeCode      : CARDINAL;  (* last TC detected *)
  timeSecs      : LONGINT;   (* time since start of digitization *)
  blackoutSecs  : CARDINAL;  (* secs to ignore after a TC *)
  blackoutCount : CARDINAL;  (* samples left in blackout period *)
  blackedOut    : BOOLEAN;   (* to indicate start of non-blackout period. *)  
  prevSamp      : CARDINAL;  (* previous sample value *)
  sampsPerSec   : CARDINAL;  (* samples per sec on TC channel *)
  sampPerSecCount : CARDINAL; (* countdown for each second *)
  (* Curvelength thresholds and measured totals: *)
  secThreshold, codeThreshold : CARDINAL;
  totForSec, runningTotal     : CARDINAL;


PROCEDURE Init;
  VAR
    bitThreshold : CARDINAL;
BEGIN (* procedure Init *)
  IF NOT TCI.Decoding THEN
    HALT;
  END; (* if NOT *)
  DTimeQuery.InitCodeStorage;
  timeCode := TCI.StartTC;
  timeSecs := 0L;
  blackoutSecs := TRUNC(TCI.PauseWidth);
  IF blackoutSecs > 0 THEN
    DEC(blackoutSecs);
  END; (* if blackoutSecs *)
  blackoutCount := 0;        (* first code could come at any time? *)
  blackedOut := TRUE;        (* so prevSamp will be set ok on starting. *)
  sampsPerSec := DTChannels.CHI.ChannelInfo[TCI.ADChanIn].OCH.sampleFreq;
  sampPerSecCount := sampsPerSec;
  (* Compute a low estimate of the curvelength per bit. *)
  (* The best estimate would be DIV 8 (for scaling) * 2 (for rise/fall). *)
  bitThreshold := 
    Numbers.Min( ABS( INTEGER(TCI.NonPulse) - INTEGER(TCI.ZeroPulse)),
                 ABS( INTEGER(TCI.NonPulse) - INTEGER(TCI.OnePulse)) )
    DIV CurveLenDiv;
  codeThreshold := bitThreshold * TCI.NumBits;
  (* about half of the expected curvelength per second (including gaps): *)
  secThreshold := bitThreshold * TRUNC(0.25 / TCI.PulseWidth);
  totForSec := 0;
  runningTotal := 0;
END Init; (* procedure *)


PROCEDURE Analyze( pData : PSamples; nSamples : CARDINAL);
  (* Analyze a series of samples for the time code channel. *)
  (**** This implementation does not actually decode the signal, *)
  (*    just looks for lots of activity and increments the TC periodically. *)
  (* After a TC is detected, it refuses to detect another one for a while, *)
  (* which we call blackout time. *)

  VAR
    sampIndex : CARDINAL;
    samp      : CARDINAL;

  PROCEDURE TimeCodeDetected;
    VAR
      nLeftInBuffer : CARDINAL;
  BEGIN (* procedure TimeCodeDetected *)
    INC(timeCode);
    INC(TCI.CurrentTC);
    DTimeQuery.HereIsACode( timeSecs, timeCode);
    INC( timeSecs, blackoutSecs);
    blackoutCount := blackoutSecs * sampsPerSec;
    nLeftInBuffer := nSamples - sampIndex;
    IF blackoutCount >=  nLeftInBuffer THEN
      DEC(blackoutCount, nLeftInBuffer);
      sampIndex := nSamples;
    ELSE
      INC(sampIndex, blackoutCount);
      blackoutCount := 0;
    END; (* if blackoutCount *)
    blackedOut := TRUE;
  END TimeCodeDetected; (* procedure *)

BEGIN (* procedure Analyze *)
  IF blackoutCount >= nSamples THEN
    (* Just skip these samples *)
    DEC(blackoutCount, nSamples);
    (* We don't need to update timeSecs because that is done as part of *)
    (* setting up blackoutCount. *)
    RETURN;
  END; (* if blackoutCount *)

  sampIndex := blackoutCount;
  blackoutCount := 0;
  WHILE sampIndex < nSamples DO
    samp := pData^[sampIndex] DIV ScaleDown;
    INC(sampIndex);
    IF blackedOut THEN
      (* first sample after blackout is just used as starting point. *)
      blackedOut := FALSE;
    ELSIF totForSec < codeThreshold THEN
      (* prevent overflow *)
      INC( totForSec, ABS( VAL(INTEGER, samp) - VAL(INTEGER, prevSamp) ) );
    END; (* if blackedOut *)
    prevSamp := samp;

    (* no further processing except at the end of each second. *)
    DEC( sampPerSecCount);
    IF sampPerSecCount=0 THEN
      (* This happens at the end of each second: *)
      INC( timeSecs);
      sampPerSecCount := sampsPerSec;
      runningTotal := runningTotal + totForSec;
      IF runningTotal > codeThreshold THEN
        TimeCodeDetected;
        runningTotal := 0;
      ELSIF totForSec < secThreshold THEN
        (* Prevent the accumulation of noise between time codes. *)
        runningTotal := totForSec;
      END; (* if runningTotal *)
      totForSec := 0;
    END; (* if sampPerSecCount=0 *)
  END; (* while sampIndex *)
END Analyze; (* procedure *)

END DTimeDecode. (* implementation module *)

(* CRC = 30229; 91 03 13 14 35 14 *)
