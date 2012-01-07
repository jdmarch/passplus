IMPLEMENTATION MODULE PDSTimeCode;
(*
System:     PASS
Last Edit:  May 7, 1992 1:57 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Validate time code parameters during PassDigSetup.

  **** See changes below to make; also this should be done after
  channel validation so that channel sample rate can be validated too.

Revision History:
  March 12, 1991 - new
  March 17, 1991 - pulse sizes now given in volts, so convert them.
    Add consistency checks with channel info.
  March 25, 1991 - don't do validation if neither Generating nor Decoding.
  May 7, 1992 - remove restriction on duration caused by limit of 16000 time
    codes, which was removed from DTimeQuery in 12/91.
*)
FROM NumTypes IMPORT Real8;
IMPORT Numbers;

FROM DTimeCode  IMPORT TCI;
FROM DTChannels IMPORT CHI;
FROM DTConfig   IMPORT COI;
IMPORT PassError;

PROCEDURE Validate( zeroLevel, oneLevel, noneLevel : Real8) : BOOLEAN;
  (* validate all the data in DTimeCode, already filled in, and  *)
  (* validate, convert, and put the above parameters in DTimeCode too. *)
  VAR
    dmaPerSec : Real8;
    codeWidth : CARDINAL;    (* length of entire code (pulsewidths) *)
    codeRange : Real8;       (* base-to-peak voltage of TC channel *)
    outOfRange : BOOLEAN;

  PROCEDURE Convert( voltage : Real8) : CARDINAL;
    (* converts a voltage to AD or DA LSB units, offset binary (0-4095) *)
    (*  (actually will use 1-4095) *)
    (**** Note if the DA is jumpered differently, this will be wrong. *)
    VAR
      ratio : Real8;
  BEGIN (* procedure Convert *)
    ratio := voltage /codeRange;
    IF (ratio > 1.0) OR (ratio < -1.0) THEN
      PassError.MessageBox1(
        "Time code pulse heights are too large or too negative. ");
      outOfRange := TRUE;
      ratio := 0.0;
    END; (* if ratio^2 *)
    RETURN TRUNC( ratio * 2047.0 +  2048.5 );
  END Convert; (* procedure *)

BEGIN (* procedure Validate *)
  TCI.CurrentTC := TCI.StartTC;
  IF NOT (TCI.Decoding OR TCI.Generating) THEN
    RETURN TRUE;
  END; (* if NOT *)
  IF (TCI.NumBits > 16) OR (TCI.NumBits = 0) THEN
    PassError.MessageBox1(
            "Number of bits in time code must be between 1 and 16");
    RETURN FALSE;
  END; (* if TCI.NumBits *)

  (* How many DMA buffers per time code pulse?  *)
  (* Just get as close as we can. Then readjust pulsewidth accordingly. *)
  IF TCI.Generating THEN
    dmaPerSec := FLOAT( COI.NDMABufsPerSec);
    TCI.DmaPerPulse := TRUNC( TCI.PulseWidth * dmaPerSec + 0.5);
    IF TCI.DmaPerPulse = 0 THEN
      TCI.DmaPerPulse := 1;
    END; (* if TCI.DmaPerPulse *)
    TCI.PulseWidth := FLOAT(TCI.DmaPerPulse) /dmaPerSec;
  END; (* if TCI.Generating *)

  IF TCI.ExtraWhen=0 THEN
    TCI.ExtraWhen := MAX(CARDINAL);         (* i.e. actually never. *)
  END; (* if TCI.ExtraWhen=0 *)

  (* Compute time of gap between codes by taking the total time code *)
  (* interval, and subtracting the pulse widths, the gap widths (same size *)
  (* as pulse widths) and the optional extra space. *)
  codeWidth := 2*TCI.NumBits-1 +
               ((TCI.NumBits-1) DIV TCI.ExtraWhen) * TCI.ExtraSpace;
  TCI.PauseWidth := FLOAT(TCI.Interval) - FLOAT(codeWidth) * TCI.PulseWidth;
  IF TCI.PauseWidth < 1.0 THEN
    PassError.MessageBox2(
    "Interval between time codes must be at least 1 second more than the ",
    "duration of each time code (including space between the pulses.)");
    RETURN FALSE;
  END; (* if TCI.PauseWidth *)

  (**** Crude *** *)
  (* Determine base-to-peak voltage of code channel. *)
  IF TCI.Generating THEN
    codeRange := 10.0;       (* voltage range of default jumpered D/A *)
  ELSE
  
    codeRange := 0.0005 *   (* convert pk-pk millivolts to base-pk volts *)
        FLOAT(CHI.ChannelInfo[TCI.ADChanIn].OCH.rangePTPmV);
  END; (* if TCI.Generating *)

  TCI.NonPulse  := Convert(noneLevel);
  TCI.ZeroPulse := Convert(zeroLevel);
  TCI.OnePulse  := Convert(oneLevel);

  (* Check whether time code specs are consistent with channel specs. *)
  IF TCI.Decoding THEN
    WITH CHI.ChannelInfo[TCI.ADChanIn] DO
      IF NOT OCH.inUse OR OCH.doAnalysis THEN
        PassError.MessageBox2(
          "The input time code channel must be digitized (listed in the ",
          "setup table), but cannot be analyzed");
        RETURN FALSE;
      END; (* if NOT *)
      IF TCI.PulseWidth * FLOAT(OCH.sampleFreq) < 2.0 THEN
        PassError.MessageBox2(
          "The sampling rate on the input time code channel must be ",
          "at least 2 divided by the time code pulse width");
        RETURN FALSE;
      END; (* if TCI.PulseWidth *)
    END; (* with CHI.ChannelInfo *)
    CHI.ChannelInfo[TCI.ADChanIn].OCH.wantedNow := TRUE;
  END; (* if TCI.Decoding *)

  RETURN TRUE;
END Validate; (* procedure *)

END PDSTimeCode. (* implementation module *)
(* CRC = 20868; 92 05 07 13 57 58 *)
