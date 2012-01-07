(*Start of JPI directives :
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE Speaker;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844

  23 Dec 87:  incorporated Steve Turley's fix for the Calibrate
              procedure.
  March 24, 1990 - MBC  Change calibration to make delay work
    (uses module CalibDelay).
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  September 9, 1994 - jdm - calibration and delay loop is too slow
    for a Pentium. Fix this by making the calibration more adaptable,
    with a Longint calibration counter instead of cardinal. 
    Also just bring proc CalibrateDelay in from module CalibDelay; no
    real reason to keep it separate. And fix bug in CalibrateDelay:
    when fast machine (zero interval), it returned wrong result.
*)
IMPORT TimeDate;
IMPORT LowLevel;
IMPORT Numbers;
IMPORT SYSTEM;

  CONST
    (* FirstCalibApprox is set about right for the slowest expected machine.
      It is used as the first approx value for variable calibrate.
      (Several adjustment loops may be needed if this approx is much too low).
      Known values (when compiled with error checking off, LTech Version 4:)
      20 MHz 386:   2200
      90 MHz Pent: 22000
    *)
    FirstCalibApprox = 2000L;   (* about right for 20 MHz 386 *)

    (* We don't want to spend too much startup time calibrating: *)
    NominalCalibDuration = 100;  (* in hundredths of seconds. *)

  TYPE
    SplitByte =
      RECORD
        CASE : BOOLEAN OF
          TRUE :
          word1 : CARDINAL;
        | FALSE :
          lobyte, hibyte : CHAR;
        END;
      END;

  CONST
    MaxClock = 1193182;  (* the HZ input rate to the 8255 timer*)
    PB8255 = 61H;
    Cntrl8253 = 43H;
    CntTwo8253 = 42H;

  VAR
    calibration : LONGINT;
    timer1, timer2 : SplitByte;


PROCEDURE CalibrateDelay(nominalDuration : CARDINAL) : REAL;
  (* Returns the approx ratio of nominal time to actual time. *)
  (* On machines faster than the IBM PC, this factor will increase the  *)
  (* delay, so cardinal overflow should be accounted for. *)
  (* Note DOS timing resolution is 50-60ms! *)

  CONST
    MinutesInDay = 24.0 * 60.0;
    MillisecondsInMinute = 60.0 * 1000.0;
  VAR
    startTime, stopTime : TimeDate.Time;
    interval, dayFactor : REAL;

BEGIN
  TimeDate.GetTime( startTime );
  Delay( nominalDuration );
  TimeDate.GetTime( stopTime );
  (* make sure that this works at all times of the year! *)
  IF startTime.day # stopTime.day THEN
    dayFactor := 1.0;                    (* went past midnight *)
  ELSE
    dayFactor := 0.0;
  END; (* if startTime.day *)
  (* compute number of milliseconds *)
  interval := FLOAT(stopTime.millisec) - FLOAT(startTime.millisec) +
             (dayFactor * MinutesInDay +
              ( FLOAT(stopTime.minute) - FLOAT(startTime.minute) )
             ) * MillisecondsInMinute;
  interval := interval / 10.0;          (* convert to hundredths *)
  (* If the clock didn't tick during the delay, let's assume that
     the interval was half a tick wide. *)
  IF interval < 10.0 THEN
    interval := 10.0;
  END;
  RETURN( FLOAT( nominalDuration ) / interval );
END CalibrateDelay; (* procedure *)




  PROCEDURE Delay(pause : CARDINAL);
    (* pause is supposed to be the delay in centi-seconds. *)
    VAR
      i : CARDINAL;
      count : LONGINT;
      test1, test2 : CARDINAL;
    BEGIN
      test2 := 1000;
      FOR i := 1 TO pause DO
        count := calibration;
        WHILE count > 0L DO
          test1 := test2 DIV 100;
          DEC(count);
        END;
      END;
    END Delay;

  PROCEDURE StartNoise(infreq : CARDINAL);
  (* starts speaker generating frequency, infreq *)
    VAR
      PBWord : RECORD
          CASE : BOOLEAN OF
            TRUE : set : BITSET; |
            FALSE : byte : SYSTEM.BYTE;
          END (* case *);
        END (* record *);
    BEGIN
      (* RegAL programs channel 2 of the 8253 for mode 3,
         square wave generation*)
      LowLevel.OutByte( Cntrl8253, 0B6H );
      (* OUT: Write RegAL to Port 43H, the 8253 command register *)
      timer1.word1 := Numbers.C( MaxClock DIV Numbers.Lc(infreq) );
      (* split the number of ticks per second into hi and lo bytes*)
      (* now, write lo, then hi, bytes to channel 2's access port *)
      LowLevel.OutByte( CntTwo8253, timer1.lobyte );
      LowLevel.OutByte( CntTwo8253, timer1.hibyte );
      (* now, we turn on speaker by enabling bits 0 & 1 in the
         8255's PB port. *)
      LowLevel.InByte( PB8255, PBWord.byte );
      (* read current 8255 PB port *)
      INCL(PBWord.set, 0);
      INCL(PBWord.set, 1);
      (* bit 0 connects timer 2 output, bit 1 connects speaker input*)
      LowLevel.OutByte( PB8255, PBWord.byte );
      (* writes new PB to 8255 *)
    END StartNoise;

  PROCEDURE StopNoise();
    VAR
      PBWord : RECORD
          CASE : BOOLEAN OF
            TRUE : set : BITSET; |
            FALSE : byte : SYSTEM.BYTE;
          END (* case *);
        END (* record *);
    BEGIN
      (* turn off clock by disabling bits 0 & 1 in the
         8255's PB port. *)
      LowLevel.InByte( PB8255, PBWord.byte );
      (* read current 8255 PB port *)
      EXCL(PBWord.set, 0);
      EXCL(PBWord.set, 1);
      (* bit 0 connects timer 2 output, bit 1 connects speaker input*)
      LowLevel.OutByte( PB8255, PBWord.byte );
      (* writes new PB to 8255 *)
    END StopNoise;

  PROCEDURE TimedNoise(thefreq, thetime : CARDINAL);
    BEGIN
      StartNoise(thefreq);
      Delay(thetime);
      StopNoise();
    END TimedNoise;

  PROCEDURE Noise(kind : SoundTypes; pitch : SoundLevels; duration :
        SoundTimes);
    VAR
      i, dur, p1, d1 : CARDINAL;
    BEGIN
      (*noise*)
      CASE pitch OF
        Low :
        p1 := 100;
      | Normal :
        p1 := 440;
      | High :
        p1 := 1100;
      | RealHigh :
        p1 := 1800;
      END;
      CASE duration OF
        Short :
        d1 := 10;
      | Medium :
        d1 := 30;
      | Long :
        d1 := 60;
      END;
      IF kind=Beep THEN
        TimedNoise(p1, d1);
      ELSE
        dur := d1 DIV 2;
        FOR i := 1 TO 2 DO
          TimedNoise(p1+500, dur);
          TimedNoise(p1, dur);
        END;
      END;
    END Noise;

  PROCEDURE AdjustCalib;
    (* Adjust the value of "calibration" after assessing the result
      of a test with the present value.
      If there is a big increase in "calibration" as a result of the
      adjustment, then the old value was too short to get a good
      measurement, so try again with the new one.
    *)
    VAR
      prevCalib : LONGINT;
  BEGIN 
    calibration := FirstCalibApprox;
    REPEAT
      prevCalib := calibration;
      calibration := Numbers.R8ToL(
        Numbers.LToR8(calibration) * CalibrateDelay( NominalCalibDuration)
        );
    UNTIL calibration < prevCalib * 3L;
  END AdjustCalib;


  BEGIN (* module *)
    AdjustCalib;
  END Speaker.
(* CRC = 59519; 94 09 09 19 59 04 *)
