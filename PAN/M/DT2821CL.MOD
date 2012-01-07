IMPLEMENTATION MODULE DT2821Clock;
(*
Copyright (c) Delta Software, 1995-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  March 8, 1995 9:30 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Validates clock speed for DT2821 A/D converter.

Revision History:
  March 8, 1995 - extracted from DT2821.
*)
IMPORT MathLib0;
IMPORT LowLevel;

PROCEDURE CheckFrequency
          (     freqWanted   : REAL;    (* in *)
            VAR freqUsed     : REAL;    (* out - approx of wanted *)
            VAR clockReg     : CARDINAL (* out - clock to make this freq. *)
          )                  : BOOLEAN; (* out - is freq possible? *)
  (* Validate the desired sample frequency; return the actual possible sample
    frequency. Internally, save the clock counter value which would create
    this frequency.

    Normally, the clock counter is between 128 and 254 (closest integer),
    so freqUsed will be within 1/256 of freqWanted. However in the one
    case of the skipped prescale (i.e. where the prescaled frequency should
    have been 2 MHz, we have to use 1 MHz instead, with a lower clock
    counter, i.e. between 64 and 127. In this case, the freq can only be
    assured accurate to within 1/128.
  *)
  
  PROCEDURE log2(x : REAL) : REAL;
  BEGIN 
    RETURN MathLib0.ln(x) / MathLib0.ln(2.0);
  END log2; 

  CONST
    BaseFreq    = 4.0E6;
    MaxCounter  = 255;
    MaxPrescale = 15;
    SkippedPrescale = 1;     (* DT2821 has no useful prescale value of 1! *)
    MinFreq = 0.50;           (* board minimum speed (approx). *)
    MaxFreq = 50.0E3;        (* board maximum speed is 50K, per specs. *)
  VAR
    prescale : INTEGER;
    prescaleDivisor, counter : CARDINAL;
    approxPrescaleDivisor, prescaledFreq : REAL;
BEGIN (* procedure CheckFrequency *)
  IF (freqWanted < MinFreq) OR (freqWanted > MaxFreq) THEN
    RETURN FALSE;
  END;
  (* The timer counter register contains a prescale value 0-15 (but not 1) *)
  (* which determines a prescale frequency divisor of 2^prescale. *)
  (* It also contains (the complement of) a counter value, 1-255. The *)
  (* timer's base frequency is divided by the prescale divisor and by the *)
  (* counter, to yield the clock frequency. *)
  (* How do we choose prescale & counter, to achieve a desired frequency? *)
  (* For maximum accuracy, we want to make counter as large as possible. *)
  (* So we want to make prescale as small as possible. *)
  (* So we compute the (non-integer) prescale which would produce the *)
  (* rounded maximum counter; then round it up to integer (actual) prescale. *)

  approxPrescaleDivisor := BaseFreq / (0.5+FLOAT(MaxCounter)) / freqWanted;
  prescale := MathLib0.entier( log2(approxPrescaleDivisor) ) + 1;
  IF prescale < 0 THEN
    prescale := 0;
  ELSIF prescale = SkippedPrescale THEN
    INC(prescale);           (* can't get smaller, so must get bigger *)
  ELSIF prescale > MaxPrescale THEN
    HALT;                    (* should not be possible:  freq < MinFreq *)
  END;
  (* actual prescaleDivisor := 2^prescale *)
  prescaleDivisor := 1;
  LowLevel.ShiftLeft( prescaleDivisor, prescale);
  prescaledFreq := BaseFreq/FLOAT(prescaleDivisor);
  (* Non-rounded counter normally is in range 127.75+ to 255.50-. Round it. *)
  counter := TRUNC( 0.5 + prescaledFreq/freqWanted);
  IF (counter = 0) THEN
    HALT;                    (* should not be possible: freq > MaxFreq *)
  ELSIF counter > MaxCounter THEN
    counter := MaxCounter;   (* in unlikely case of tiny rounding error. *)
  END;
  freqUsed := prescaledFreq / FLOAT(counter);
  clockReg := CARDINAL(prescale)*100h + 255-counter;
  RETURN TRUE;
END CheckFrequency;

END DT2821Clock.
(* CRC = 22495; 95 03 08 21 30 24 *)


