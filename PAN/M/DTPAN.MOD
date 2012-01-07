(* (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)*)
IMPLEMENTATION MODULE DTPAN;
(*
Copyright (c) Delta Software, 1988-2008. All rights reserved.
System:     PASS
Last Edit:  June 9, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Period/amplitude analysis control.

Revision History:
  May 19, 1988 - first draft - dummy testing only.
  July 8-10, 1988 - actual PAN in progress
  July 11, 1988 - remove "doAnalysis" - must be handled at higher level.
  July 11, 1988 - InitPan as separate proc; was module initialization.
    Remove trailing "." for BLX and DZX output.
  July 12, 1988 - for zero output, just put "0".
  July 13, 1988 - remove extra blank line after output header.
    Output an old-style PAN header at the start of pan file. **** TEMP.
  July 16, 1988 - Assume and use Time Code Interval = 10, & starting time code
  July 29, 1988 - make FreqCalc array param be VAR, for efficiency.
  August 8-12, 1989 - Fix initialization bugs, which caused range error
    in FreqCalc for open input signals: RiseTime=1, not 0, and hipassY =
    8 * baseline. Also add some comments.
  August 25, 1989 - replace Storage with VStorage
    Have InitPan return FALSE if output file not openable, not abort.
  January 24-26, 1990 - use variable Pan specs in DTChannel.
    Includes new proc CleanupInitPan.
  January 27, 1990 - use, then dispose of, new PanSpecs array in DTChannel.
    avoid unnecessary duplication of freq band cutoff array.
    Also make consistent that freq band limits are indexed from 1,
    whereas epoch sums and cutoff limits are indexed from 0.
    Increase MaxNumAllocs from 40 to 200.
  February 4, 1990 - fix bug in new proc InitEpochSums (no VAR).
  February 6, 1990 - tidy up while looking for bug (was not here.)
  February 12, 1990 - eliminate dummy speedFactor; include SpeedupFactor.
    (But note that this only affects the header in the output anyway.)
  February 25-26, 1990 - add dbase output format option; incorporate DTPanDB.
  February 27, 1990 - include rudimentary time code detection.
  March 15, 1990 - fix bug: when no time code, epochOfLastCode used, uninitzd.
    Change CheckTimeCode to permit actual TC to fall behind, while not
    letting simulated TC to do so.
  March 16, 1990 - PanSpecs now imported from DTPanSpecs not DTChannels.
  August 30, 1990 - change DTChannels references to include qualifier .CHI,
    and DTimeCode references to include qualifier .TCI.
  September 3, 1990 - change reference to changed var names in DTimeCode.
  September 6, 1990 - some vars now from DTConfig, not DTChannels.
  October 21, 1990 - change DTChannels references to include qualifier .OCH
  November 2, 1990 - use PDITermProc instead of RTSMain.
  December 3, 1990 - analfile name now in DTChannels...CHT, not .OCH.
  December 4, 1990 - extract initialization into DTPAN1, access via DTPAN0.
    Purpose is to overlay it.
  December 7, 1990 - buffer pan output to reduce number of dos calls.
  February 15, 1991 - move CheckCheckSums from here to DTAnalysis.
  March 9-12, 1991 - Remove TC detection. Instead, call DTimeQuery.
  March 13, 1991 - replace PDITermProc with OvlTermProc.

  April 9, 1991 - disable checks and optimize in entire module ****
    (last bug found in PAN code (non-TimeCode) was 8/89, and no substantive
    changes for a year, so should be ok.)
  April 19, 1991 - exporting ClosePanFiles; make it not bomb if called again.
  April 21, 1991 - use EPI.updatePeriod/Count. Also use DTDigIO.TimeAvailable.
  April 27, 1991 - comment out DiagLog calls.
  May 21-22, 1991 - add shorthand qualifier PAI (PanInfo). Support DC signals.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Qualify PassTypes imports.
  December 15, 1992 - DTPAN0.samFreq array is not used: remove it.
  January 14, 1993 - Profile showed that 30% of reanalysis time was in
    proc Output, because of slow numeric to string conversion.
    Use new jm Numbers2.RealToStr & FloatLongInt, and
    Logitech NumberConversion.LongIntToString for (hopefully) big improvement.
  July 15, 1994 - adapt to new PanSpecs data format.
  September 8, 1994 - add proc CloseOutputFile (for a single channel;
    extracted from proc ClosePanFiles).
  January 28, 1995 - EnvironUtils.GetDate now has fewer params.
  February 17, 1995 - add return values to proc Analyze, instead of aborting
    on file error.
  March 3-4, 1995 - eliminate support code for extended text output: all
    output is now dbase format.
    Constant 1000 byte EpochOutBuf is no longer big enough.
    Now use EpochBufferAdr and EPI.recLen (both set in DTPAN1.InitPanProc)
  March 16-April 1, 1995 - include FFT. Stop using EPI.recLen.
    New procs FFTAnalysis and OutputAllFFT (and their sub-procs).
    During file close, feed zeros to Analyze while FFTOutputPending.
  May 8, 1996 - change EPI.secsPerEpoch & epochEndSecs to REAL.
	September 18, 1998 - DC output now adds in new EPI.dcOffset (which at
		least in theory can produce negative results).
  March 14, 2000 - fix a theoretical bug in Filter: if no hipass filter was
    specified, the signal would never come down to zero baseline.
  June 9, 2008 - fix bug in proc CombineFFTBands: when first band (DC) was
    just 1 bin, then that bin was added twice (so power in DC band was doubled.)
    This revision includes diagnostic code used to find bug and test the fix.
  June 9, 2008 - remove diagnostic code.

*)
IMPORT SYSTEM;
IMPORT NumberConversion, MathLib0;
IMPORT EnvironUtils, FileIO, StringIO, LowLevel, VStorage, Numbers;
IMPORT Numbers2, FFTReal;

(* PASS *)
IMPORT DTimeQuery, DTChannels, OvlTermProc, DTPAN0;
IMPORT DTDigIO, PassTypes;

FROM DTPAN0 IMPORT TimeShiftMult;

CONST
  LongTimeShiftMult = VAL(LONGINT, TimeShiftMult);

VAR
  EpochOutPtr : SYSTEM.ADDRESS; (* is init'd := EpochBufferAdr, at epoch start *)
  termProcInstalled : BOOLEAN;

PROCEDURE Analyze
          (     chan         : PassTypes.ChannelRange;
                pData        : PassTypes.PSamples;
                nSamples     : CARDINAL;
            VAR fileError    : StringIO.ErrorMessage  (* out *)
          )                  : BOOLEAN;    (* out - false if file error  *)
  (* Analyze a series of samples for one channel. If error saving results,
    return false and set fileError accordingly.
    Relies on caller not to call again after error (else epochNumber will
    be incorrect in header when file is closed later).
  *)
  CONST
    FilterRound  = DTPAN0.FilterScaler DIV 2;
  VAR
    ThisPanChannelInfo : DTPAN0.PanInfoType;
    yp, maxp, sample   : PassTypes.SAMPLE;
    epochInfoPtr       : DTPAN0.EpochInfoPtrType;
    pBandSums : POINTER TO DTPAN0.FFTBandSumArray;

    (* The following vars were added, somewhat awkwardly, to ensure that
      Analyze doesn't process more than one epoch of data at a time. This
      prevents several PAA output records being written before the matching
      FFT fields are able to be added.
      Note that these are only used in PAA and FFT, not in DC analysis.
    *)
    pData2        : PassTypes.PSamples;
    nSamples2     : CARDINAL;
    nSamplesPrev  : CARDINAL;


  PROCEDURE Filter( in : PassTypes.SAMPLE) : PassTypes.SAMPLE;
    (* See comments in LSI PAN module Filter, 7/84, by JDM *)
    (*** For this feasibility stage, filter constants are not flexible. *)
    (*** The point now is to test throughput performance. *)
    VAR
      x, delta, quotient : INTEGER;
  BEGIN (* procedure Filter *)
    x := in * DTPAN0.FilterScaler;
    WITH ThisPanChannelInfo DO

      (* Apply the high-pass filter if any. x is the filter input and *)
      (* output. hiPassY is the DC component that is adjusted and then *)
      (* subtracted out. hiPassR is the remainter from the adjustment, *)
      (* that will be re-applied next time. *)
      (* Note that the hi pass filter is done by performing a lo-pass *)
      (* filter, and then subtracting it from x. Thus "hiPassY" is not *)
      (* the result of the previous hiPass, it is its complement. *)
      IF PAI.hiPassB # 0 THEN
        delta    := x - PAI.hiPassY + PAI.hiPassR;
        quotient := delta DIV PAI.hiPassB;
        INC( PAI.hiPassY, quotient);
        PAI.hiPassR := delta - quotient * PAI.hiPassB;
      END; (* if hiPassB *)
      DEC( x, PAI.hiPassY);

      (* Apply the low-pass filter. x is the filter input. Return the *)
      (* downscaled output. *)
      DEC(PAI.loPassY, x);
      IF PAI.loPassY < 0 THEN
        PAI.loPassY := x -
         INTEGER(Numbers2.MulDiv( -PAI.loPassY, PAI.loPassMul, PAI.loPassDiv));
      ELSE
        PAI.loPassY := x +
         INTEGER(Numbers2.MulDiv( PAI.loPassY, PAI.loPassMul, PAI.loPassDiv));
      END; (* if lowPassY *)

      (* Scale the final result back to original scale. *)
      RETURN (PAI.loPassY + FilterRound) DIV DTPAN0.FilterScaler;
    END; (* with ThisPanChannelInfo *)
  END Filter; (* procedure *)



  PROCEDURE FreqCalc(    y, yp : PassTypes.SAMPLE;                   (* in *)
                         waveTime : LONGINT;               (* in *)
                     VAR dTimeOld : CARDINAL;              (* in/out *)
                     VAR pCut     : ARRAY OF CARDINAL;     (* in - freq defs *)
                     VAR sumCount,
                         sumTime,
                         sumTimeLow : ARRAY OF DTPAN0.EpochSums   (* in/out *)
                    )  : CARDINAL;     (* out - freq band *)
  (* Given the current and previous sample values, and the number of whole *)
  (* sample intervals preceding the previous sample, and the fraction of *)
  (* a sample interval remaining from the previous crossing, compute *)
  (* the frequency band into which the halfwave falls; then increment *)
  (* the sumCount for that frequency band, add the halfwave period and *)
  (* its fractional part to sumTime and sumTimeLow. *)

    VAR
      dt, waveTimeLow : CARDINAL;
      addTime       : INTEGER;
      iCuts         : CARDINAL;
      timeDif       : INTEGER;
      freqBand      : CARDINAL;

  BEGIN (* procedure FreqCalc *)
    IF yp > 0 THEN
      (* note that y and yp are of different signs, not both 0. *)
      dt := Numbers2.MulDiv( yp, TimeShiftMult, (yp-y));
    ELSIF yp < 0 THEN
      dt := Numbers2.MulDiv(-yp, TimeShiftMult, (y-yp));
    ELSE
      dt := 0;
    END; (* if yp *)
    addTime := INTEGER(dt) - INTEGER(dTimeOld);
    IF addTime < 0 THEN
      DEC(waveTime);
      waveTimeLow := addTime + TimeShiftMult;(* range: 1..TimeShiftMult -1 *)
    ELSE
      waveTimeLow := addTime;                (* range: 0..TimeShiftMult -1 *)
    END; (* if addTime *)
    dTimeOld := INTEGER(dt);
    iCuts := 0;
    (**** In setup, should confirm that the following test always works, *)
    (****   i.e. no ultra-low freq cutoff: *)
    IF waveTime <= VAL(LONGINT, MAX(INTEGER)) THEN (* slow wave=lo freq band*)
      LOOP
        (**** We will get a range error on pCut if the wave time is 0; *)
        (****   however this should never happen. Later, remove range chk *)
        timeDif := VAL(INTEGER, waveTime) -
                  (*$R+*) VAL(INTEGER, pCut[iCuts]); (*$R=****)
        INC(iCuts);
        IF timeDif >= 0 THEN
          IF (timeDif > 0) OR (waveTimeLow > pCut[iCuts]) THEN
            EXIT;
          END; (* if timeDif *)
        END; (* if timeDif *)
        INC(iCuts);
      END; (* loop  *)
    END; (* if waveTime *)
    freqBand := iCuts DIV 2;
    INC( sumCount[freqBand]);

    sumTime [freqBand]   := sumTime[freqBand] + waveTime;
    INC( sumTimeLow[freqBand], waveTimeLow);
    RETURN freqBand;
  END FreqCalc; (* procedure *)


  PROCEDURE BaselineCrossing;
    VAR
      freqBand    : CARDINAL;
  BEGIN (* procedure BaselineCrossing *)
    WITH ThisPanChannelInfo DO
      freqBand := FreqCalc( sample, yp, PAI.waveTime, PAI.dtOld, PAI.pCutMain^,
                             PAI.pSumBLX^, PAI.pSumTime^, PAI.pSumTimeLow^ );
      IF PAI.startSw # 0 THEN
        (* still starting up? if so, clear the totals just added to, *)
        (* because we want to ignore the first 2 (phantom) crossings. *)
        DEC(PAI.startSw);
        PAI.pSumBLX^[ freqBand] := 0L;
        PAI.pSumTime^[ freqBand] := 0L;
        PAI.pSumTimeLow^[ freqBand] := 0L;
      ELSE
        PAI.pSumIAM^[ freqBand] := PAI.pSumIAM^[ freqBand] + PAI.waveIAM;
        IF PAI.peakSw > 0 THEN
          INC(PAI.waveCUL, ABS(PAI.yMaxOld));
        ELSE
          INC(PAI.waveCUL, 2 * maxp);
        END; (* if peakSw *)
        PAI.pSumCUL^[ freqBand] := PAI.pSumCUL^[ freqBand] + PAI.waveCUL;
      END; (* if startSw *)
      PAI.peakSw := -1;
      PAI.waveCUL := 0L;
      PAI.waveIAM := 0L;
      PAI.waveTime:= 0L;
    END; (* with ThisPanChannelInfo *)
  END BaselineCrossing; (* procedure *)


  PROCEDURE CheckDerivative;
    VAR
      dyp, dChange : PassTypes.SAMPLE;
      freqBand     : CARDINAL;
      ddyPeaks     : CARDINAL;
  BEGIN (* procedure CheckDerivative *)
    WITH ThisPanChannelInfo DO
      dyp := PAI.dy;
      PAI.dy  := sample - yp;
      INC( PAI.riseTime);
      IF PAI.slopePositive THEN
        dChange := sample - PAI.yMax;
      ELSE
        dChange := PAI.yMax - sample;
      END; (* if slopePositive *)
      IF dChange < 0 THEN
        (* not as high as the peak. Did we just dip down? *)
        IF NOT PAI.overTheTop THEN
          (* yes, just starting to fall from peak *)
          PAI.overTheTop := TRUE;          (* reset *)
          PAI.fallTime   := 0L;            (* zeroize falling time. *)
          PAI.dyIn       := dyp;           (* save for later interpolation. *)
          PAI.dyOut      := PAI.dy;        (* save for later interpolation. *)
          IF PAI.peakSw < 0 THEN
            PAI.peakSw := 0;
          END; (* if peakSw *)
        END; (* if NOT *)
        INC( PAI.fallTime);                (* inc time falling from peak. *)
        IF dChange >= PAI.dTol THEN
          RETURN;                      (* just a small fall *)
        END; (* if dChange *)
        (* The fall is big enough to make the last peak count as a peak, *)
        (* so determine freq band, increment count, and add to time. *)
        freqBand := FreqCalc( PAI.dyOut, PAI.dyIn, PAI.riseTime - PAI.fallTime,
                              PAI.ddtOld, PAI.pCutDerv^, PAI.pSumDZX^,
                              PAI.pSumDTime^, PAI.pSumDTimeLow^);

        (* Increase deriv curve length by peak-to-peak difference *)
        ddyPeaks := ABS( PAI.yMaxOld - PAI.yMax);
        INC(PAI.pSumDCL^[freqBand], ddyPeaks);

        (* check if still starting up; if so, don't keep epoch totals *)
        IF PAI.startSwDy # 0 THEN
          DEC(PAI.startSwDy);
          PAI.pSumDZX^[freqBand] := 0L;
          PAI.pSumDTime^[freqBand] := 0L;
          PAI.pSumDTimeLow^[freqBand] := 0L;
          PAI.pSumDCL^[freqBand] := 0L;
        END; (* if startSwDy *)

        (* Add to the accumulated curve length for this halfwave. Test  *)
        (* PeakSw to determine amount to add. *)
        IF PAI.peakSw >= 0 THEN
          IF PAI.peakSw > 0 THEN
            INC( PAI.waveCUL, ddyPeaks);
          ELSE
            INC( PAI.waveCUL, maxp);
            INC( PAI.peakSw);
          END; (* if peakSw *)
        END; (* if peakSw *)

        (* Prepare to meet the next peak. *)
        PAI.yMaxOld := PAI.yMax;
        PAI.slopePositive := NOT PAI.slopePositive;
        PAI.riseTime := PAI.fallTime;
      END; (* if dChange *)
      PAI.yMax := sample;        (* new potential peak value. *)
      PAI.overTheTop := FALSE;
    END; (* with ThisPanChannelInfo *)
  END CheckDerivative; (* procedure *)


  PROCEDURE PanAnalysis() : BOOLEAN;
    VAR
      yAbs : PassTypes.SAMPLE;
      i    : CARDINAL;
  BEGIN
    WITH ThisPanChannelInfo DO
      FOR i:= 0 TO nSamples2-1 DO
        (* current vars become previous *)
        sample := Filter( pData2^[i]);
        yp := PAI.y;
        PAI.y := sample;
        maxp := PAI.max;
        INC( PAI.waveTime);

        (* Look for baseline crossing. This occurs when the sign changed, or *)
        (* value drops from non-zero to 0. Also set yAbs to absolute value *)
        (* of sample, and update  half-wave maximum. If crossing, process it. *)
        yAbs := ABS(sample);
        IF yAbs # 0 THEN
          IF yp # 0 THEN
            (* This and previous are non-zero. Test for crossing. *)
            (* Compare signs. System dependent. ****)
            IF INTEGER(BITSET(sample) / BITSET(yp)) >= 0 THEN
              (* signs are the same, so no crossing - check maximum *)
              IF yAbs > PAI.max THEN
                PAI.max := yAbs;
              END; (* if yAbs *)
            ELSE
              (* crossing; start of new halfwave. *)
              PAI.max := yAbs;
              BaselineCrossing;
            END; (* if INTEGER *)
          ELSE
            (* prev sample non-zero, so crossing. *)
            PAI.max := yAbs;
          END; (* if yp *)
        ELSIF yp # 0 THEN
          (* this sample zero, previous not, so crossing. *)
          PAI.max := 0;
          BaselineCrossing;
        ELSE
          (* this and previous sample both zero: old crossing. *)
          PAI.waveTime := 0L;
        END; (* if yAbs *)
        CheckDerivative;
        INC( PAI.waveIAM, yAbs);

        (* Check point counter for this epoch. *)
        DEC( PAI.countEpoch);
        IF PAI.countEpoch = 0L THEN
          PAI.countEpoch := PAI.pointsPerEpoch;
          IF PAI.doFFT THEN
            PAI.fftOutputPending := TRUE;
          END;
          IF NOT SaveEpoch( TRUE, TRUE, NOT PAI.doFFT)
          THEN
            RETURN FALSE;
          END;
        END;
      END; (* for i:= *)
    END;
    RETURN TRUE;
  END PanAnalysis;


  PROCEDURE FFTAnalysis() : BOOLEAN;
    VAR
      pFFTRawPoints : PassTypes.PSamples;

    PROCEDURE UnlockPoints;
    BEGIN
      VStorage.UnLockMem( ThisPanChannelInfo.PAI.pointHandle);
    END UnlockPoints;


    PROCEDURE UnlockBandSums;
    BEGIN
      VStorage.UnLockMem( epochInfoPtr^.EPI.bandSumHandle);
    END UnlockBandSums;


    PROCEDURE CopyPointsToFFTArray;
      (* assumes that pFFTRawPoints has been set. *)
      VAR
        realIndex : CARDINAL;
        i : CARDINAL;
        zeroCount : CARDINAL;
        zeroSize : CARDINAL;

      PROCEDURE Zeroize;
        (* zeroizes zeroSize bytes starting at pFFTArray^[realIndex] *)
      BEGIN
        IF zeroSize # 0 THEN
          LowLevel.Fill( SYSTEM.ADR(DTPAN0.pFFTArray^[realIndex]), zeroSize,
                         0C);
          INC( realIndex, zeroCount);
        END;
      END Zeroize;

    BEGIN
      zeroCount := epochInfoPtr^.EPI.halfZeroPoints;
      zeroSize := zeroCount * SYSTEM.SIZE(DTPAN0.FFTElementType);
      realIndex := 0;
      Zeroize;
      FOR i := 0 TO ThisPanChannelInfo.PAI.pointsFilled-1 DO
        DTPAN0.pFFTArray^[realIndex] :=
          MathLib0.real(pFFTRawPoints^[i]-PassTypes.OffsetRawSample);
        INC(realIndex);
      END;
      Zeroize;
    END CopyPointsToFFTArray;


    PROCEDURE PreparePointBufForNextFFT;
      (* Reset PAI.pointsFilled and PAI.pointsUnfilled, and shift any points
        which overlap between buffers, into their new positions.
        Assumes that pFFTRawPoints has been set.
      *)
      VAR
        overlapCount : CARDINAL;
    BEGIN
      WITH ThisPanChannelInfo DO       (* shorthand PAI *)
        overlapCount := epochInfoPtr^.EPI.overlapPoints;
        PAI.pointsUnfilled := PAI.pointsFilled - overlapCount;
        PAI.pointsFilled := overlapCount;
        IF overlapCount # 0 THEN
          LowLevel.Move( SYSTEM.ADR( pFFTRawPoints^[PAI.pointsUnfilled]),
                         SYSTEM.ADR( pFFTRawPoints^[0]),
                         overlapCount * SYSTEM.SIZE( PassTypes.SAMPLE)
                       );
        END;
      END;
    END PreparePointBufForNextFFT;


    PROCEDURE CalculatePSD;
      (* Applies the taper multipliers to the FFT array, and calculates
        the PSD.
        Locks and unlocks the taper EMS (so a lock must be available).
      *)
      VAR
        taperCount, i : CARDINAL;
        fftIndex1, fftIndex2   : CARDINAL;
        pTaperArray : DTPAN0.TaperArrayPointer;
    BEGIN
      WITH epochInfoPtr^ DO (* shorthand EPI *)
        taperCount := EPI.halfTaperPoints;
        IF taperCount # 0 THEN
          fftIndex1 := EPI.halfZeroPoints;
          fftIndex2 := EPI.fftPoints - 1 - fftIndex1;
          pTaperArray := VStorage.LockMem( EPI.taperHandle);
          FOR i := 0 TO taperCount-1 DO
            (* Note that re-indexing is quicker than a local real var. *)
            DTPAN0.pFFTArray^[fftIndex1] := DTPAN0.pFFTArray^[fftIndex1] *
                                            pTaperArray^[i];
            DTPAN0.pFFTArray^[fftIndex2] := DTPAN0.pFFTArray^[fftIndex2] *
                                            pTaperArray^[i];
            INC(fftIndex1);
            DEC(fftIndex2);
          END;
          VStorage.UnLockMem( EPI.taperHandle);
        END;
        FFTReal.PSD( DTPAN0.pFFTArray^, EPI.fftPoints);
      END;
    END CalculatePSD;


    PROCEDURE CombineFFTBands;
      (* First copy the band specs from EMS to a stack variable.
        Then lock EMS pointing to the band totals for this channel,
        and increment those totals.
        Leaves pBandSums locked into EPI.bandSumHandle.
      *)
      VAR
        nBands, band : CARDINAL;
        bin, previousBin  : INTEGER;
        bandDefs : DTPAN0.FFTBandDefArray;  (**** If gets greedy, move to heap *)
        addr : SYSTEM.ADDRESS;
        bandDef : DTPAN0.FFTBandDef;
        remainingFraction : REAL;
        bandSum : REAL;

      PROCEDURE AddTobandSum( bin : CARDINAL; x : REAL);
      BEGIN
        bandSum := bandSum + x;
      END AddTobandSum;

    BEGIN
      WITH epochInfoPtr^ DO  (* shorthand EPI *)
        addr := VStorage.LockMem( EPI.bandDefHandle);
        nBands := EPI.nBandsFFT;
        LowLevel.Move( addr, SYSTEM.ADR(bandDefs),
                       nBands * SYSTEM.SIZE( DTPAN0.FFTBandDef));
        VStorage.UnLockMem( EPI.bandDefHandle);
        pBandSums := VStorage.LockMem( EPI.bandSumHandle);
        previousBin  := -1;
        FOR band := 0 TO nBands-1 DO
          bandSum := 0.0;
          bandDef := bandDefs[band];
          (* If last bin of previous band was split, add in the remainder of it.
            The previousBin condition (i.e. not band 0) was added June 9, 2008 to fix bug -
            when that band was composed of just 1 bin, then that bin was added twice. *)
          IF (previousBin >= 0) AND (remainingFraction # 0.0) THEN
            AddTobandSum( previousBin, remainingFraction * DTPAN0.pFFTArray^[previousBin]);
          END;
          (* Add in the middle bins if any; these are never split *)
          FOR bin := previousBin + 1 TO VAL(INTEGER,bandDef.lastIndex)-1 DO
            AddTobandSum( bin, DTPAN0.pFFTArray^[ bin]);
          END;
          (* Add in whatever fraction of the final bin will be in this band (usually all). *)
          AddTobandSum( bandDef.lastIndex,
                        bandDef.fractionOfLast * DTPAN0.pFFTArray^[ bandDef.lastIndex]);
          pBandSums^[band] := pBandSums^[band] + bandSum;
          (* Whatever fraction of this band was unused, is in the next one: *)
          previousBin := bandDef.lastIndex;
          remainingFraction := 1.0 - bandDef.fractionOfLast; (* for non-split bins, remainingFraction will always be zero *)
        END;
      END;
    END CombineFFTBands;


    PROCEDURE FFTControl() : BOOLEAN;
      VAR
        nInRemaining : CARDINAL;
        nCopy, indexIn : CARDINAL;
    BEGIN
      WITH ThisPanChannelInfo DO           (* shorthand PAI *)
        nInRemaining := nSamples2;
        indexIn := 0;
        REPEAT
          IF nInRemaining >= PAI.pointsUnfilled THEN
            nCopy := PAI.pointsUnfilled;
          ELSE
            nCopy := nInRemaining;
          END;
          pFFTRawPoints := VStorage.LockMem( PAI.pointHandle);
          LowLevel.Move( SYSTEM.ADR( pData2^[indexIn]),
                         SYSTEM.ADR( pFFTRawPoints^[PAI.pointsFilled]),
                         SYSTEM.SIZE(PassTypes.SAMPLE) * nCopy);
          INC(PAI.pointsFilled, nCopy);
          DEC(PAI.pointsUnfilled, nCopy);
          IF PAI.pointsUnfilled = 0 THEN
            epochInfoPtr := DTPAN0.EpochInfoPtrs[chan];
            CopyPointsToFFTArray;
            PreparePointBufForNextFFT;
            UnlockPoints;
            CalculatePSD;
            CombineFFTBands; (* leaves EPI.bandSumHandle locked. *)
            WITH epochInfoPtr^ DO (* shorthand EPI *)
              INC( EPI.countFFTs);
              IF EPI.countFFTs = EPI.FFTsPerEpoch THEN
                EPI.countFFTs := 0;
                PAI.fftOutputPending := FALSE;
                IF NOT SaveEpoch( NOT PAI.doPAA, FALSE, TRUE) THEN
                  UnlockBandSums;
                  RETURN FALSE;
                END;
              END;
            END;
            UnlockBandSums;
          ELSE
            UnlockPoints;
          END;
          INC(indexIn, nCopy);
          DEC(nInRemaining, nCopy);
        UNTIL nInRemaining = 0;
      END;
      RETURN TRUE;
    END FFTControl;


  BEGIN (* proc FFTAnalysis *)
    RETURN FFTControl();
  END FFTAnalysis;


  PROCEDURE DCAnalysis() : BOOLEAN;
    (** DC signal analysis is just min, max, and mean *)
    VAR
      i       : CARDINAL;
      sample  : PassTypes.SAMPLE;
  BEGIN
    WITH ThisPanChannelInfo DO
      FOR i:= 0 TO nSamples-1 DO
        (* We do not subtract the AD sample offset here; this
				  is included in the final output computation per epoch. *)
        sample := pData^[i];
        INC( PAI.sumSamp, sample);
        IF sample < PAI.min THEN
          PAI.min := sample;
        END;
        IF sample > PAI.max THEN
          PAI.max := sample;
        END;
        (* Check point counter for this epoch. *)
        DEC( PAI.countEpoch);
        IF PAI.countEpoch = 0L THEN
          PAI.countEpoch := PAI.pointsPerEpoch;
          IF NOT SaveEpoch( TRUE, FALSE, TRUE) THEN
            RETURN FALSE;
          END;
        END;
      END; (* for i:= *)
    END;
    RETURN TRUE;
  END DCAnalysis;

  PROCEDURE SaveEpoch
            ( writeHeader    : BOOLEAN;
              panNow         : BOOLEAN;
              writeFooter    : BOOLEAN
            )                : BOOLEAN;
    (* return false if file error. *)
    VAR
      band   : CARDINAL;
      timeCodeNow    : CARDINAL;

  
    PROCEDURE MoveToBuf( addr : SYSTEM.ADDRESS; length : CARDINAL);
    BEGIN
      LowLevel.Move( addr, EpochOutPtr, length);
      INC( EpochOutPtr, length);
    END MoveToBuf;


    PROCEDURE WriteLSE( long : LONGINT; width : CARDINAL);
      (* fixed format based on LSI pan output format. *)
      VAR
        strL : ARRAY [0..12] OF CHAR;
    BEGIN
      NumberConversion.LongIntToString( long, strL, width);
      MoveToBuf( SYSTEM.ADR(strL), width);
    END WriteLSE;


    PROCEDURE Output( VAR numOut : LONGINT; scale : REAL; width, dec : INTEGER);
      (* output a number, then zeroize it. *)
      VAR
        str : ARRAY [0..16] OF CHAR;
      CONST
        SpacesThenZero = "                   0";
        BigWidth= 20;  (*"123456789.123456789." *)
    BEGIN
      IF numOut=0L THEN
        (* field will be all blanks except for a final zero. *)
        MoveToBuf( SYSTEM.ADR(SpacesThenZero)+BigWidth-CARDINAL(width), width);
      ELSE
        IF dec=0 THEN
          NumberConversion.LongIntToString( numOut, str, width);
          (* This takes 240 usec; PMI's StrConv takes 470. Using Numbers2
            via a real conversion takes 360 usec. *)
        ELSE
          (* Note: the "FALSE" param here means that the number
              has already been scaled to integer magnitude. *)
          Numbers2.RealToStr( Numbers2.FloatLongInt(numOut) * scale,
                             dec, width, FALSE, str);
        END;
        MoveToBuf( SYSTEM.ADR(str), width);
      END;
      numOut := 0L;
    END Output;

    PROCEDURE OutputDC( numOut : REAL);
      VAR
        str : ARRAY [0..16] OF CHAR;
    BEGIN
      Numbers2.RealToStr( numOut, DTPAN0.DCdecim, DTPAN0.DCwidth,  FALSE, str);
      MoveToBuf( SYSTEM.ADR(str), DTPAN0.DCwidth);
    END OutputDC;


  
    PROCEDURE OutputBand( pSums : DTPAN0.PEpochSumArray; scale : REAL;
                             width, dec : INTEGER);
      (* output one number from this array, then zeroize it. *)
      (* uses the higher level variable bands as an index in the array. *)
    BEGIN
      Output( pSums^[ band], scale, width, dec);
    END OutputBand;

    PROCEDURE OutputAllDC;
			(*  Note: As of 9/98, this can now produce negative results, which would
				cause errors to be logged (and truncated to zero) when read by smooth.
				But at least the DBFs will be correct (and negatives won't be common).
			*)
    BEGIN
      WITH epochInfoPtr^ DO            (* shorthand EPI *)
        WITH ThisPanChannelInfo DO     (* shorthand PAI *)
          OutputDC( Numbers2.FloatLongInt(PAI.sumSamp)
														       * EPI.avgScale    + EPI.dcOffset);
          OutputDC( FLOAT(PAI.min) * EPI.minMaxScale + EPI.dcOffset);
          OutputDC( FLOAT(PAI.max) * EPI.minMaxScale + EPI.dcOffset);
          (* re-init min and max: *)
					PAI.sumSamp := 0L;
          PAI.min := MAX(PassTypes.SAMPLE);
          PAI.max := MIN(PassTypes.SAMPLE);
        END; (* with ThisPanChannelInfo *)
      END; (* with *)
    END OutputAllDC;


    PROCEDURE OutputAllPan;
    BEGIN
      WITH epochInfoPtr^ DO            (* shorthand EPI *)
        WITH ThisPanChannelInfo DO     (* shorthand PAI *)
          FOR band := 0 TO PAI.nBandsMain-1 DO
            PAI.pSumTime^[ band] :=
                PAI.pSumTime^[ band] +
                PAI.pSumTimeLow^[ band] DIV LongTimeShiftMult;
            PAI.pSumTimeLow^[ band] := 0L;
            OutputBand( PAI.pSumBLX, EPI.blxScale,  DTPAN0.BLXwidth, 0);
            OutputBand( PAI.pSumTime,EPI.timScale,
                             DTPAN0.TIMwidth, DTPAN0.TIMdecim);
            OutputBand( PAI.pSumCUL, EPI.culScale,
                             DTPAN0.CULwidth, DTPAN0.CULdecim);
            OutputBand( PAI.pSumIAM, EPI.iamScale,
                             DTPAN0.IAMwidth, DTPAN0.IAMdecim);
          END; (* for band *)
          FOR band := 0 TO PAI.nBandsDerv-1 DO
            PAI.pSumDTime^[ band] :=
                PAI.pSumDTime^[ band] +
                PAI.pSumDTimeLow^[ band] DIV LongTimeShiftMult;
            PAI.pSumDTimeLow^[ band] := 0L;
            OutputBand( PAI.pSumDZX,  EPI.blxScale,  DTPAN0.BLXwidth, 0);
            OutputBand( PAI.pSumDTime,EPI.timScale,
                             DTPAN0.TIMwidth, DTPAN0.TIMdecim);
            OutputBand( PAI.pSumDCL,  EPI.culScale,
                             DTPAN0.CULwidth, DTPAN0.CULdecim);
          END; (* for band *)
        END; (* with ThisPanChannelInfo *)
      END; (* with *)
    END OutputAllPan;


    PROCEDURE OutputAllFFT;
      (* Expects pBandSums to be set. *)
      VAR
        band : CARDINAL;
        str : ARRAY [0..16] OF CHAR;
    BEGIN
      WITH epochInfoPtr^ DO
        FOR band := 0 TO EPI.nBandsFFT-1 DO
          (* The "FALSE" param here means that the number
              has already been scaled to integer magnitude: *)
          Numbers2.RealToStr( pBandSums^[band] * EPI.fftScale,
                              DTPAN0.FFTdecim, DTPAN0.FFTwidth, FALSE, str);
          MoveToBuf( SYSTEM.ADR(str), DTPAN0.FFTwidth);
        END;
        LowLevel.Fill( pBandSums,
                       EPI.nBandsFFT * SYSTEM.SIZE(DTPAN0.BandSumType), 0C);
      END;
    END OutputAllFFT;

  
  BEGIN (* procedure SaveEpoch *)
    epochInfoPtr := DTPAN0.EpochInfoPtrs[chan];
    WITH epochInfoPtr^ DO
      EpochOutPtr := DTPAN0.EpochBufferAdr;

      IF writeHeader THEN
        (* Note: Epoch number is written 1 char wider than actually is, *)
        (* so the record will start with a blank "deleted record" char. *)
        WriteLSE( EPI.epochNumber, DTPAN0.EPNUMwidth+1);
        INC(EPI.epochNumber);

        timeCodeNow :=
          DTimeQuery.TimeCodeAtSec( Numbers.R8ToL( EPI.epochEndSecs));
        WriteLSE( VAL(LONGINT, timeCodeNow), DTPAN0.TIMCODwidth);
        EPI.epochEndSecs := EPI.epochEndSecs + EPI.secsPerEpoch;
      END;

      IF ThisPanChannelInfo.PAI.DCsignal THEN
        OutputAllDC;
      ELSIF panNow THEN
        OutputAllPan;
      ELSE
        OutputAllFFT;
      END;

      fileError :=
        FileIO.BlockWrite( EPI.outHandle, DTPAN0.EpochBufferAdr,
                           EpochOutPtr.OFFSET - DTPAN0.EpochBufferAdr.OFFSET);
      IF fileError # StringIO.NoError THEN
        RETURN FALSE;
      END;

      IF writeFooter THEN
        (* To make staggered updates of output files in directory: *)
        IF EPI.updateCount # 0 THEN
          DEC(EPI.updateCount);
        ELSIF DTDigIO.TimeAvailable THEN
          FileIO.UpdateDisk( EPI.outHandle);
          EPI.updateCount := EPI.updatePeriod;
        END;
      END; (* if writeFooter *)
    END; (* with *)
    RETURN TRUE;
  END SaveEpoch;


BEGIN (* procedure Analyze *)
  ThisPanChannelInfo := DTPAN0.PanChannelInfoPtrs[chan]^;
  WITH ThisPanChannelInfo DO           (* shorthand PAI *)
    IF PAI.DCsignal THEN
      IF NOT DCAnalysis() THEN
        RETURN FALSE;
      END;
    ELSE
      nSamplesPrev := 0;
      REPEAT
        (* The caller might give us a huge buffer of data, but we have to
          keep the processing of PAA and FFT in synch with each other,
          because they both write their output to the same db file.
          So we only analyze enough points to get to the end of the next
          PAA epoch, or the next FFT window, whichever comes first.
        *)
        nSamples2 := nSamples - nSamplesPrev;
        pData2 := PassTypes.PSamples( SYSTEM.ADR(pData^[nSamplesPrev]));
        IF PAI.doPAA AND PAI.doFFT THEN
          IF PAI.fftOutputPending AND (PAI.pointsUnfilled < nSamples2) THEN
            nSamples2 := PAI.pointsUnfilled;
          ELSIF PAI.countEpoch < VAL(LONGINT, nSamples2) THEN
            nSamples2 := VAL(CARDINAL, PAI.countEpoch);
          END;
        END;

        IF (PAI.doPAA AND NOT PanAnalysis()) OR
           (PAI.doFFT AND NOT FFTAnalysis())
        THEN
          RETURN FALSE;
        END;
        INC( nSamplesPrev, nSamples2);
      UNTIL nSamplesPrev = nSamples;
    END;
  END;
  DTPAN0.PanChannelInfoPtrs[chan]^ := ThisPanChannelInfo;
  RETURN TRUE;
END Analyze;


PROCEDURE InitPan( chan : PassTypes.ChannelRange) : BOOLEAN;
  (* initialize this channel for Analyzed output. *)
  (* Returns FALSE if insufficient resources to do and save analysis; *)
  (* in this case, CleanupInitPan will have been called before return. *)
BEGIN (* procedure InitPan *)
  IF NOT termProcInstalled THEN
    (* Note the following cannot be called during module initialization: *)
    OvlTermProc.Install( ClosePanFiles);
    termProcInstalled := TRUE;
  END; (* if not *)
  RETURN DTPAN0.InitPanProc( chan);
END InitPan; (* procedure *)


PROCEDURE CleanupInitPan;
  (* After Pan initialization has been done for all channels, dispose of *)
  (* storage which is no longer needed. *)
BEGIN (* procedure CleanupInitPan *)
  DTPAN0.CleanupInitPanProc;
END CleanupInitPan; (* procedure *)


PROCEDURE UpdateDBHead( handle : CARDINAL; numOfRecords : LONGINT);
  (* adapted from ModBase3.UpdateDBHeader. *)
VAR
  month, day, year    : CARDINAL;
  fileError : StringIO.ErrorMessage;

  (*$A-*)    (* must not align head. *)
  head :
    RECORD
      yearChar, monthChar, dayChar : CHAR;
      count : LONGINT
    END; (* record  *)
  (*$A=*)

CONST
  DatePosition = 1L;  (* pos in db header of data field. *)

BEGIN (* procedure UpdateDBHead *)
  EnvironUtils.GetDate( month, day, year);
  FileIO.SetFilePtr( handle, FileIO.FromStart, DatePosition );
  head.yearChar  := CHR( year MOD 100 );
  head.monthChar := CHR( month );
  head.dayChar   := CHR( day );
  head.count     := numOfRecords;
  fileError  := FileIO.BlockWrite( handle, SYSTEM.ADR( head),
                                   SYSTEM.SIZE(head) );
END UpdateDBHead;



PROCEDURE CloseOutputFile( chan : PassTypes.ChannelRange);
  (* Optional. Can be called to close output file before term proc called. *)
  CONST
    TempBufCount = 1024;
  VAR
    dumErms : StringIO.ErrorMessage;
    epochInfoPtr   : DTPAN0.EpochInfoPtrType;
    tempBuf : ARRAY [0..TempBufCount-1] OF PassTypes.SAMPLE;
BEGIN
  LowLevel.FillWord( SYSTEM.ADR(tempBuf), TempBufCount,
                     PassTypes.OffsetRawSample);
  epochInfoPtr := DTPAN0.EpochInfoPtrs[chan];
  IF (epochInfoPtr # NIL) AND (DTChannels.CHI.ChannelInfo[chan].OCH.inUse) THEN
    WITH epochInfoPtr^ DO  (* shorthand EPI *)
      WITH DTPAN0.PanChannelInfoPtrs[chan]^ DO   (* shorthand PAI. *)
        WHILE NOT PAI.DCsignal AND PAI.doFFT AND PAI.fftOutputPending AND
              Analyze( chan, PassTypes.PSamples( SYSTEM.ADR(tempBuf)),
                       Numbers.Min(TempBufCount, PAI.pointsUnfilled), dumErms
                     )
        DO
        END;
      END;
      IF EPI.outHandle # 0 THEN
        UpdateDBHead( EPI.outHandle, EPI.epochNumber-1L);
        dumErms := FileIO.CloseHandle( EPI.outHandle);
        EPI.outHandle := 0;
      END;
    END; (* with *)
  END; (* if *)
END CloseOutputFile;


PROCEDURE ClosePanFiles;
  (* This is a termination procedure, so is called automatically when *)
  (* the overlay is unloaded. *)
  VAR
    chan : PassTypes.ChannelRange;
BEGIN
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    CloseOutputFile( chan);
  END;
END ClosePanFiles;


PROCEDURE InitPtrArrays;
  VAR
    chan : PassTypes.ChannelRange;
BEGIN
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    DTPAN0.PanChannelInfoPtrs[chan] := NIL;
    DTPAN0.EpochInfoPtrs[chan] := NIL;
  END;
END InitPtrArrays;

BEGIN  (* module *)
  InitPtrArrays;
  termProcInstalled := FALSE;
END DTPAN.
(* CRC = 40390;108 06 09 14 34 52 *)
