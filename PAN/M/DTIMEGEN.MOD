IMPLEMENTATION MODULE DTimeGen;
(*
System:     PASS PLUS
Last Edit:  March 18, 1991 1:05 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Generate time code signal. This time code may be either binary or BCD.
  There are 3 user-settable output levels, corresponding to a 1-bit, a 0-bit,
  and a "between bits gap" level, which comes between consecutive bits and
  also between time codes. Optionally, there can be a slightly longer gap
  between every (typically) 4th bit, to make BCD or hex/binary easier
  to read. To ready binary codes as octal, one could have the gap every
  3rd bit instead.

  The user-given specifications for the type of time code desired are
  in DTimeCode.TCI.

  The technique that is used at present is that the D/A converter is used
  as the time code output device. Each time the A/D interrupt handler
  is invoked, it may also change the time code signal level. Thus the
  time code pulse width must be a multiple of the DMA buffer time.

  The procedure NextPulse is called by the DMA A/D interrupt handler when
  each pulse is over, so it will know the size and duration (in A/D
  interrupts of the next pulse.)

  Note that TCI.CurrentTC is the time code last completed, not the one
  in progress. Also note that the "Starting Time Code" is never actually
  generated; it is considered to have just ended at the moment when
  digitization begins, and it is considered to be the current time code
  until one full interval later, when its successor has been fully
  generated.

Revision History:
  March 5-10, 1991 - first draft
  March 18, 1991 - oops! didn't convert starting code from binary to BCD.
*)
IMPORT DTConfig;
FROM DTimeCode IMPORT TCI;


CONST
  MaxPulsesInTimeCodeCycle = 32;       (* 16 bits and 16 gaps *)

(* The following constants are used in computing BCD carries. *)
CONST
  Mask1  = BITSET(0FH);
  Mask2  = BITSET(0F0H);
  Mask3  = BITSET(0F00H);
  Mask4  = BITSET(0F000H);

  Test1  = BITSET(0AH);
  Test2  = BITSET(0A0H);
  Test3  = BITSET(0A00H);
  Test4  = BITSET(0A000H);

  Carry1 = 10H   - CARDINAL(Test1);
  Carry2 = 100H  - CARDINAL(Test2);
  Carry3 = 1000H - CARDINAL(Test3);
  Carry4 = 0     - INTEGER(Test4);   (* Wraps around from 9999 to 0000. *)


VAR
  (* this is the time code, either in BCD or in binary. *)
  bitPattern : CARDINAL;

  pulseSize, pulseDuration : ARRAY [0..MaxPulsesInTimeCodeCycle-1] OF CARDINAL;
    (* index 0 is the size and duration of the low order bit (bit 0). *)
    (* index 1 is the size and duration of the gap that precedes bit 0. *)
    (* index 2 is the size and duration of bit 1.  *)
    (* index 3 is the size and duration of the gap that precedes bit 1. *)
    (* Etc... *)

  pulseIndex : CARDINAL;     (* index into the 2 arrays just above. *)

PROCEDURE ResetAllBitPulses;
  (* Set all the even indexed pulse sizes to correspond to the bits in *)
  (* bitPattern. *)
  (* Not very fast, but not very frequent (every 5 or 8 time codes.) *)
  VAR
    i : CARDINAL;
BEGIN (* procedure ResetAllBitPulses *)
  FOR i := 0 TO TCI.NumBits - 1 DO
    IF i IN BITSET(bitPattern) THEN
      pulseSize[ 2*i] := TCI.OnePulse;
    ELSE
      pulseSize[ 2*i] := TCI.ZeroPulse;
    END; (* if i *)
  END; (* for i *)
END ResetAllBitPulses; (* procedure *)


PROCEDURE Init;
  VAR
    i,j, tempTC : CARDINAL;
BEGIN (* procedure Init *)
  (* The pulse pattern consists of a pause followed by a bit, repeated. *)
  (* The first pause of each pattern is a long pause, between time codes. *)
  FOR i := 0 TO TCI.NumBits - 1 DO
    j := 2*i;
    pulseDuration[ j]     := TCI.DmaPerPulse;
    pulseDuration[ j + 1] := TCI.DmaPerPulse;
    IF (i+1) MOD TCI.ExtraWhen = 0 THEN
      INC( pulseDuration[ j + 1], TCI.ExtraSpace * TCI.DmaPerPulse);
    END; (* if TCI.ExtraWhen *)
    pulseSize[     j + 1] := TCI.NonPulse;
  END; (* for i *)

  (* The duration of the very first pulse is much longer than the others: *)
  pulseIndex := 2 * TCI.NumBits;     (* will be decremented before use. *)
  pulseDuration[pulseIndex -1] := 
      TRUNC(TCI.PauseWidth * FLOAT(DTConfig.COI.NDMABufsPerSec) + 0.5);
  IF TCI.BCD THEN
    tempTC := (TCI.StartTC + 1) MOD 10000;       (* only 4 digits allowed *)
    (* convert binary to BCD *)
    bitPattern := 0;
    j := 1;                             (* j will be the BCD placeholder *)
    LOOP
      (* We use a LOOP instead of the cleaner WHILE in place of equally *)
      (* ugly alternatives to prevent an overflow of j*16 on final pass. *)
      INC(bitPattern, tempTC MOD 10 * j);
      tempTC := tempTC DIV 10;
      IF tempTC = 0 THEN
        EXIT;
      END; (* if tempTC *)
      j := j * 16;         
    END; (* loop  *)
  ELSE
    bitPattern := TCI.StartTC + 1;
  END; (* if TCI.BCD *)
  TCI.CurrentTC := TCI.StartTC;
  ResetAllBitPulses;
END Init; (* procedure *)


PROCEDURE NextPulse( VAR nextInterval : CARDINAL) : CARDINAL;
  (* Should be called at the beginning of the run, then periodically *)
  (* thereafter. Returns the value to which the D-A converter should *)
  (* now be set. Also, sets nextInterval to the number of timing *)
  (* intervals before the next D-A value should be set. *)
  (* After this many timing intervals, NextPulse should once again be *)
  (* called. *)
  (* Side Effect: Next Pulse will increment the current time code *)
  (* at the beginning of the first pulse of each time code*)

BEGIN (* procedure NextPulse *)
  (* Check if we are in mid-code; then there would be very little to do. *)
  IF pulseIndex = 0 THEN
    (* We have just completed the last bit of a time code. *)
    (* Now we need to increment the pulse pattern for the next time code. *)
    (* This is designed to be quick; half the time we need to do almost *)
    (* nothing, and 90% of the time we need to do only a few bit carries. *)
    (* Only about 10% of the time do we need to call ResetAllBitPulses. *)

    INC( bitPattern);
    INC( TCI.CurrentTC);
    IF ODD( bitPattern) THEN
      (* The pattern only has changed in the low bit, so no carries. *)
      pulseSize[0] := TCI.OnePulse;
    ELSE
      (* We have to check for carries into high bits. *)
      (* Ensure that the BCD carry is performed as needed. *)
      IF TCI.BCD AND (BITSET(bitPattern) * Mask1 = Test1) THEN
        INC( bitPattern, Carry1);
        IF BITSET(bitPattern) * Mask2 = Test2 THEN
          INC( bitPattern, Carry2);
          IF BITSET(bitPattern) * Mask3 = Test3 THEN
            INC( bitPattern, Carry3);
            IF BITSET(bitPattern) * Mask4 = Test4 THEN
              INC( bitPattern, Carry4);
            END;
          END;
        END;
        (* this was a decimal carry; easiest just to reset the pulse values. *)
        ResetAllBitPulses;
      (* Else this was either bcd w/out carry, or was decimal, so do the *)
      (* minimum adjustment of pulses needed to reflect low binary carries. *)
      ELSIF 1 IN BITSET( bitPattern) THEN
        pulseSize[0] := TCI.ZeroPulse;
        pulseSize[2] := TCI.OnePulse;
      ELSIF 2 IN BITSET( bitPattern) THEN
        pulseSize[0] := TCI.ZeroPulse;
        pulseSize[2] := TCI.ZeroPulse;
        pulseSize[4] := TCI.OnePulse;
      ELSE
        ResetAllBitPulses;
      END; (* if TCI.BCD *)
    END; (* if ODD *)
    pulseIndex := TCI.NumBits * 2; (* once for each bit, once for each gap. *)
  END; (* if pulseIndex *)

  (* Return the next pulse duration and size *)
  DEC(pulseIndex);
  nextInterval := pulseDuration[pulseIndex];
  RETURN pulseSize[ pulseIndex];

END NextPulse; (* procedure *)

END DTimeGen. (* implementation module *)

(* CRC = 01934; 91 03 18 13 05 16 *)
