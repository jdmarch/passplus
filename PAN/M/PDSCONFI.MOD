IMPLEMENTATION MODULE PDSConfig;
(*
Copyright (c) Delta Software, 1988-2006. All rights reserved.
System:     Pass
Last Edit:  February 28, 2006 12:11 PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Routines to initialize and validate the data in DTConfig.
  Used in PassDigSetup (PDS).

Revision History:
  August 30, 1990 - extracted from DTConfig.
  September 4, 1990 - remove most params of InitDTConfig; now assumes globals
    were set.
  October 16-18, 1990 - permit multiple DMA bufs per FIFO buf.
    Extensive commenting and reworking of buffer sizing.
  October 21, 1990 - remove temporary values for new COI vars (now can be
    set in PDSLinks as intended.) Remove params from InitDTConfig.
    Change DTChannels references to include qualifier .OCH
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  December 29, 1992 - only check hardware setup values if digsMode=SetupDigi.
    (in particular, don't check for foreign files).
  March 8, 1995 - improve checking of sample frequency limits. (Hoping to
    stop a problem (bug?) reported by Sunao when digitizing 14 channels
    at 256 Hz, speedup factor 4: the actual sampling rate ended up very slow;
    perhaps there was also a channel with a non-power-of-two sample rate?)
  May 24-25, 1996 - change interpretation of DMA and FIFO buffer durations
    when speedup is > 1. Multiply the number of buffers by speedup, so that
    the realtime (not effective time) duration remains as specifed. Purpose:
    robustness. Potential problem: insufficient memory.
    Improve error messages when LCM is too high: distinguish between
    inter-channel conflicts, and channel vs DMA rate conflicts.
  September 5, 1996 - minim allowed TotDMABufSeconds should be 1, not 2.
    Improve error message in ChanFreqErr (when total sample rate is too high
    but channel freqs are not incompatible.)
  February 28, 2006 - don't check dig rate accuracy on DT2821 except before digitization 
    NB not for foreign files

*)
FROM SYSTEM IMPORT SIZE;
IMPORT Numbers;
IMPORT Numbers2;
IMPORT DTHardware, PassError, DTChannels, PassTypes, PDSMode, DT2821Clock;
FROM DTConfig IMPORT COI;


PROCEDURE InitDTConfig() : BOOLEAN;          (* ok? *)
  (* Validates those values in DTConfig.COI which have been set from user
    input, and computes the others, namely:
      EffectiveBaseFreq, NDMAsPerFIFO, DMABufSize, FIFOBufSize,
      TotDMABufSeconds, TotFIFOBufSeconds.
    Also, may adjust NFIFOBufsPerSec and NDMABuffers, which were already set.

    The following values in DTChannels are also set, because they are
    intimately related to the buffer size work done here:
       skipInterval, nSamplesPerBuf, splitBufOffset 
    *)

  VAR
      (* the sum of all sample frequencies: *)
    totalSampleFreq : CARDINAL;
      (* the LCM and the GCD of {all sample freqs} AND dma buf freq:  *)
    overallLCM, overallGCD : CARDINAL;

  PROCEDURE ValidateSampleFrequencies() : BOOLEAN;
    (* Computes the LCM and GCD (Least Common Multiple and
      Greatest Common Divisor) of the sample frequencies.
      The GCD also must be a divisor  of dma buf freq.
      The LCM also must be a multiple of dma buf freq.
      (Not clear this latter is essential, but keeps things simpler.)
      If the LCM gets too big, then the AD board can't handle it, so error.
      Also computes sum of all sample frequencies.
    *)

    CONST (** These limits are somewhat arbitrary: *)
      FastestBoardRate = 50000; (* Hz, overall sampling rate *)
      FastestBoardRateStr = "50 KHz";
      LargestDMABuf    = 10000; (* in samples *)
    VAR
      chan    : CARDINAL;
      samFreq : CARDINAL;
      maxFreq : CARDINAL;
      maxAllowedLCM : CARDINAL;
      saveLCM       : CARDINAL;
      maxAllowedTot : CARDINAL;
      freq1, freq2  : REAL;
      relativeError : REAL;
      dumClock : CARDINAL;

    PROCEDURE BadLCM( freq : CARDINAL) : BOOLEAN;
    BEGIN
      overallLCM := Numbers2.LCMultipleCard( freq, overallLCM);
      RETURN (overallLCM=0) OR (overallLCM > maxAllowedLCM);
    END BadLCM;

    PROCEDURE ChanFreqErr(s1, s4 : ARRAY OF CHAR);
    BEGIN
      IF maxFreq # overallLCM THEN
        PassError.MessageBox4(s1,        (* caller provides "T" or "t": *)
"he sample freqs of the different channels must have more divisors in common. ",
"Please adjust some sample frequencies so that they are not so different",
        s4);
      ELSE  
        PassError.MessageBox3(s1, 
        "he sampling rate is too fast for the AD board. Please decrease it",
        s4);
      END; (* if *)
    END ChanFreqErr;

    PROCEDURE DMARateErr(s1, s2 : ARRAY OF CHAR);
    BEGIN
      PassError.MessageBox4(
 "'Number DMA Buffers Per Second' is incompatible with the sample rates of ",
 "the channels. See 'Database file DIGCONFG.DBF' in the User's Manual", 
      s1, s2);
    END DMARateErr;

    PROCEDURE TryDMA( maybeNow, maybeBetter : CARDINAL; 
                      strBetter : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      IF (COI.NDMABufsPerSec = maybeNow) AND ( saveLCM MOD maybeBetter = 0) 
      THEN
        DMARateErr(". A value that might work is ", strBetter);
        RETURN TRUE;
      END;
      RETURN FALSE;
    END TryDMA;

  BEGIN 
    totalSampleFreq := 0;
    maxFreq := 0;
    overallGCD := COI.NDMABufsPerSec;
    overallLCM := 1; (* we'll include NDMABufsPerSec after the channels. *)
    (* Can't have a overall sample rate too fast for the board,
       nor a huge DMA buffer size. (see comments on next proc.)
    *)
    maxAllowedTot := FastestBoardRate DIV COI.SpeedupFactor;
    maxAllowedLCM := Numbers.Min( maxAllowedTot DIV COI.NumChannels, 
        Numbers2.MulDiv( LargestDMABuf, COI.NDMABufsPerSec, COI.NumChannels));
      
    FOR chan := 0 TO PassTypes.MaxChanNum DO
      IF DTChannels.CHI.ChannelInfo[chan].OCH.inUse THEN
        samFreq := DTChannels.CHI.ChannelInfo[chan].OCH.sampleFreq;
        maxFreq := Numbers.Max(maxFreq, samFreq);
        IF maxAllowedTot - totalSampleFreq < samFreq THEN
          PassError.MessageBox3(
"The total of the sample frequencies, across all channels, multiplied by the ",
"playback speedup rate, must not exceed ", FastestBoardRateStr);
          RETURN FALSE;
        END;
        INC( totalSampleFreq, samFreq); (* note this is <= maxAllowedTot *)
        overallGCD := Numbers2.GCDivisor(      samFreq, overallGCD);
        IF BadLCM( samFreq) THEN
          IF COI.SpeedupFactor > 1 THEN
            ChanFreqErr( "With the current playback speedup rate, t",
              ", or decrease the speedup rate");
          ELSE
            ChanFreqErr( "T", "");
          END;
          RETURN FALSE;
        END;
      END; (* if CHI.ChannelInfo *)
    END; (* for chan *)
    saveLCM := overallLCM;
    IF BadLCM( COI.NDMABufsPerSec) THEN
      IF NOT TryDMA(10, 8, "8 Hz") AND
         NOT TryDMA(8, 10,"10 Hz")
      THEN
        DMARateErr("", "");
      END;
      RETURN FALSE;
    END;

    COI.EffectiveBaseFreq  := overallLCM;

    IF PDSMode.digsMode = PDSMode.SetupDigi THEN
    	(* February 28, 2006, don't check this except before digitization - NB not for foreign files *)
    	(* actual physical sample rate requested (between adjacent samples): *)
	    freq1 := FLOAT(overallLCM) * FLOAT( COI.NumChannels * COI.SpeedupFactor);
	    IF NOT DT2821Clock.CheckFrequency( freq1, freq2, dumClock) THEN
	      HALT;
	    END;
	    relativeError := ABS(1.0 - freq1/freq2);
	    IF relativeError > 0.008 THEN HALT END;
	    RETURN (relativeError <= 0.004) OR PassError.AskYesNo(
			"On this A/D board, the specified sample frequencies and speedup can only be provided ",
			"within 0.8% of your request (usually they are within 0.4%). Do you want to continue?");
	  END;
	  RETURN TRUE;		
  END ValidateSampleFrequencies; 


  PROCEDURE ComputeBufferSizes;
    (* Compute the sizes of the DMA and FIFO buffers, based on their
      requested frequencies (# of buffers per second), and on the sample
      frequencies.  After adjustment, actual FIFO buffer frequency may be
      less than requested by user.

      This proc makes heavy use of overallGCD and overallLCM computed
      in ValidateSampleFrequencies, just above.

      While each channel has its own requested sample rate, in fact all chans
      are physically sampled at the same rate (into a DigBuf (DMABuf), and
      then unneeded samples are discarded (as the data is moved into
      a data buffer (FIFObuf).)

      Define a SET as a set of one sample from each channel.

      Define a MINICHUNK as the smallest possible repeatable data buffer.
        (repeatable in the sense that the positions of the desired samples
        for each channel in the buffer would be periodic.)

      The base frequency is the rate at which sets of all channels are
      sampled (measured in Sets/sec). This is the LCM of the requested sample
      frequencies of all the channels (and also of nDmaBufsPerSec, because
      we require (perhaps unnecessarily) that the DMA buffer contain an
      integral number of sets of data.)

        overallLCM = sets/sec

      Note that in this whole discussion we are speaking of effective seconds,
      not necessarily of apparent, physical, seconds, which may be different
      because there may be a SpeedupFactor > 1.

      The GCD of all the requested sample frequencies, since it is common
      to all channels, can be used to divide 1 second up into equal portions
      in which each channel's requested samples occur an integral number of
      times. Thus

        sampleGCD = miniChunks/sec

      The basic requirements for the fifobuf frequency (# bufs/sec) are that
      it must divide the dmaBuf frequency, because each fifobuf is composed
      of an integer number of dmabufs;
      and that it must also divide   miniChunks/sec = sampleGCD,
      because a fifo is composed of an integer number of miniChunks.

      In other words, it must divide "overallGCD."
    *)
  BEGIN 

    (* Now find a FIFObuf frequency which is low enough to accomodate both *)
    (* an integer number of DMA bufs and an integer number of miniChunks. *)

    WHILE overallGCD MOD COI.NFIFOBufsPerSec # 0 DO
      DEC( COI.NFIFOBufsPerSec);
    END;

    (* The following will be exact, by how we have just set NFIFOBufsPerSec:
       it will divide NDMABufsPerSec, and it will also divide each of the
       individual channel sample freqs, and therefore will divide their total.
    *)
    COI.NDMAsPerFIFO := COI.NDMABufsPerSec DIV COI.NFIFOBufsPerSec;
    COI.FIFOBufSize  := totalSampleFreq    DIV COI.NFIFOBufsPerSec;

    (* samples per dma buf = (sets/sec) / (dmabufs/sec) * samples/set *)
    (* Won't overflow because overallLCM was checked when computed. *)
    COI.DMABufSize := overallLCM DIV COI.NDMABufsPerSec * COI.NumChannels;
  END ComputeBufferSizes; 


  PROCEDURE CalcChannelBufInfo;
    (* Once the dma and fifo bufs have been determined, then for each *)
    (* channel, figure what the interval is, in the fifobufs, between *)
    (* requested samples. Also figure how many samples there are for this *)
    (* channel in the fifobuf. *)
    VAR
      chan, samFreq, nextOffset : CARDINAL;
  BEGIN 
    nextOffset := 0;
    FOR chan := 0 TO PassTypes.MaxChanNum DO
      WITH DTChannels.CHI.ChannelInfo[chan] DO
        IF OCH.inUse THEN
          samFreq := OCH.sampleFreq;
          (* The following DIVs will be exact, because EffectiveBaseFreq *)
          (* is a multiple of all sample freqs, and NFifoBufsPerSec is a *)
          (* divisor of all sample freqs. *)
          OCH.skipInterval   := COI.EffectiveBaseFreq  DIV  samFreq *
                            COI.NumChannels;
          OCH.nSamplesPerBuf := samFreq  DIV  COI.NFIFOBufsPerSec;

          OCH.splitBufOffset := nextOffset;
          INC(nextOffset, OCH.nSamplesPerBuf * SIZE(PassTypes.SAMPLE) );

        END; (* if inUse *)
      END; (* with DTChannels.CHI.ChannelInfo *)
    END; (* for chan *)
  END CalcChannelBufInfo; 


  VAR
    rangeError : BOOLEAN;

  PROCEDURE RangeCheck( test, low, high : CARDINAL; name : ARRAY OF CHAR);
  BEGIN 
    IF (test < low) OR (test > high) THEN
      PassError.MessageBox4(
        "Warning! The data dictionary file may be corrupted. ",
        "Invalid configuration field '", name,
        "'. This should have been caught during normal validation. ");
      rangeError := TRUE;
    END; (* if test *)
  END RangeCheck; 

BEGIN (* procedure InitDTConfig *)
  IF COI.NumChannels=0 THEN
    HALT;                    (* we shouldn't even be here. *)
  END;

  rangeError := FALSE;
  RangeCheck( COI.SpeedupFactor, 1, 100, "Speedup");

  RangeCheck( COI.NDMABufsPerSec,    1, 100,"DMAfreq");
  RangeCheck( COI.NFIFOBufsPerSec,   1, 20, "FIFOfreq");

  RangeCheck( COI.TotDMABufSeconds,  1, 999 DIV COI.SpeedupFactor, "TotDMA");
  RangeCheck( COI.TotFIFOBufSeconds, 5, 3200 DIV COI.SpeedupFactor,"TotFIFO");

  RangeCheck( COI.DigFileBufSize, 100h, 8000h, "FileBuf");

  IF PDSMode.digsMode = PDSMode.SetupDigi THEN
    (* hardware-related, for DT2821: *)
    RangeCheck( COI.BaseAddress,DTHardware.ADBaseMin,DTHardware.ADBaseMax,"Base");
    RangeCheck( COI.DTDevice,DTHardware.ADIRQMin,  DTHardware.ADIRQMax,   "Devc");
    RangeCheck( COI.DMA1,   DTHardware.DMAChanMin, DTHardware.DMAChanMax, "DMA1");
    RangeCheck( COI.DMA2,   DTHardware.DMAChanMin, DTHardware.DMAChanMax, "DMA2");
  END;

  IF rangeError OR NOT ValidateSampleFrequencies() THEN
    RETURN FALSE;
  END;

  ComputeBufferSizes;
  (* 5/96: Multiply the number of buffers by speedup, so that the real time 
    (not effective time) duration remains as specifed. 
    Purpose: robustness. Potential problem: insufficient memory.
  *)
  COI.NDMABuffers  := COI.TotDMABufSeconds  * COI.NDMABufsPerSec * 
                      COI.SpeedupFactor;
  COI.NFIFOBuffers := COI.TotFIFOBufSeconds * COI.NFIFOBufsPerSec *
                      COI.SpeedupFactor;
  CalcChannelBufInfo;
  RETURN TRUE;
END InitDTConfig; 

END PDSConfig.
(* CRC = 35324;106 02 28 13 11 52 *)
