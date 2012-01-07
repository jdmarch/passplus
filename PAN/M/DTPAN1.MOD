IMPLEMENTATION MODULE DTPAN1;
(*
Copyright (c) Delta Software, 1990-2008. All rights reserved.
System:     PASS Digitization
Last Edit:  June 5, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Contains initialization for module DTPAN. Can be in an overlay,
  or can be linked in same executable as DTPAN. In either case,
  uses module DTPAN0 as the interface.

  Switch : /FFTDETAILS to output FFT parameter details to log file.

Revision History:
  December 4, 1990 - new, extracted from DTPAN.MOD
  January 30, 1991 - mbc.  Change group number to name.
  March 12, 1991 - remove initialization of ad hoc time code detection.
  March 13, 1991 - replace PDITermProc with OvlTermProc.
  March 17, 1991 - Soon to have separate filter specs for ZC and Deriv
    measures. For now though, use ZC specs for both. ****
  April 9, 1991 - set access modes for text file output.
  April 22, 1991 - add updateCount, updatePeriod.
  May 21-22, 1991 - use qualifier PAI for PanInfo. Initialize DC analysis too.
    Qualify imports.
  November 11-12, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use GetChanTemp CTI instead of CHT.
  December 15, 1992 - DTPAN0.samFreq array is not used: remove it.
  January 14, 1993 - include power of ten scaling in InitPan: prescaling
    to integer magnitude speeds up conversion in Numbers2.RealToStr.
    Set EPI.updatePeriod, EPI.updateCount very big to save time during
    offline analysis. (Still small if digitization mode).
  July 15-18, 1994 - adapt to new PanSpecs data format (virtual array),
    and to new DTPAN0 data formats (extra pointer layer). Now, instead of
    comparing each freq band limit to the bands for previous channels,
    we just compare the hashed values.
  November 30, 1994 - don't need to check DosAvail when use AllocateAuto.
  March 2-4, 1995 - change smoothConsZC from CARDINAL to REAL.
    Replace zcBands with zcBandsPtr, and dzBands with dzBandsPtr.
    Eliminate EPI.dbaseOutput, EPI.extendedOutput, and proc StartPanFile
    (which just made extended output).
    Add (and set) vars EpochBufferAdr, EPI.recLen.
  March 22-April 2, 1995 - Eliminate EPI.recLen. Initialize FFT-related vars:
    PAI.doPAA,doFFT, pointHandle, pointsFilled, pointsUnfilled, fftOutputPending.
    EPI.(many). and pFFTArray.
    Extract proc CheckForMatchingBands from proc SetupCutoffs.
  April 2-3, 1995 - Use new procs DTPanSpecs.BandCount, BandValue, BandOffset
    instead of old exported constants BandOffsetXXX.
  April 5-6, 1995 - divide fftScale by 100, so results are easier to read.
    Extract both CUL and POW scaling constants to new module PassVarDefs.
  May 8, 1996 - change EPI.secsPerEpoch & epochEndSecs to REAL.
  April 4, 1997 - permit CleanupInitProc to be called repeatedly without
    damage (so can be called by term proc in PanMain).
	September 18, 1998 - initialize new EPI.dcOffset from new CTI.calibOffset.
  June 5, 2008 - diagnostic tweak (added during debugging, but worth keeping):
    when /FFTDetails, show FractionOfLast even when no split (just to be sure!)

*)
IMPORT SYSTEM, MathLib0;
IMPORT VStorage, Hash, LowLevel, Numbers;
IMPORT Numbers2, PassError, OsInterface;
IMPORT DTPanDB, DTChannels, DTConfig, OvlTermProc, DTPAN0,DTPanSpecs,PassTypes,
  PassVarDefs;

IMPORT DiagLog;

CONST
  PI = 3.1415926535897932;

CONST UpdateInterval = 60.0; (* approx interval between disk dir updates. *)

TYPE
  OldBandEntry =
    RECORD OCO : RECORD                (* shorthand abbreviation *)
      bandHash1,
      bandHash2,
      bandHash3 : CARDINAL;          (* if the freq bands hashed here, and *)
      realSpec  : REAL;              (* this sample rate, both match, then *)
      savedValue : SYSTEM.ADDRESS;   (* this points to the resulting specs. *)
      oldChan    : CARDINAL;         (* and this was the channel of the spec *)
    END; END;

VAR
  (* The following arrays only exists during pan initialization. Used
      to keep a record of which frequency bands have already been set up,
      to avoid unneeded duplication. See procs SetupCutoffs, CalculateFFTBands.

      There may be two PA band specs (ZC and DZ) for each channel, but
      only one FFT band spec per channel.
  *)

  nOldPACombos: [0..PassTypes.MaxNumChans*2];
  oldPACombos : POINTER TO ARRAY [0..PassTypes.MaxNumChans*2-1] OF OldBandEntry;

  nOldFFTCombos: [0..PassTypes.MaxNumChans];
  oldFFTCombos : POINTER TO ARRAY [0..PassTypes.MaxNumChans-1] OF OldBandEntry;

  taperPowers  : ARRAY [0..PassTypes.MaxNumChans-1] OF REAL;

  maxRecLen : CARDINAL;
  maxFFTPoints : CARDINAL;




PROCEDURE InitPan( chan : PassTypes.ChannelRange) : BOOLEAN;
  (* initialize this channel for Analyzed output. *)
  (* Returns FALSE if insufficient resources to do and save analysis; *)
  (* in this case, CleanupInitPan will have been called before return. *)

  VAR
    panSpec : DTPanSpecs.PanSpecType;
    uVPerLSB : REAL;
    thisSamFreqCard : CARDINAL;
    thisSamFreq : REAL;
    CTI : DTChannels.ChannelTempInfoType;
    recLen : CARDINAL;
    nonzeroPointsInWindow : CARDINAL;  (* just used locally in FFT init. *)
    normalizationFactor   : REAL;      (* just used locally in FFT init. *)
    FFTDetails : BOOLEAN;


  PROCEDURE CheckForMatchingBands
            (     which                : DTPanSpecs.BandTypeEnum;
                  realMatchVal         : REAL;       (* in -value to check   *)
              VAR nOldCombos           : CARDINAL;   (* in/out- in match table*)
              VAR oldCombos            : ARRAY OF OldBandEntry; (* in/out- table *)
              VAR savedAddr            : SYSTEM.ADDRESS;    (* out (if true) *)
              VAR oldChan              : CARDINAL           (* out (if true) *)
            )                          : BOOLEAN;     (* out - match found? *)
    (* If this same band combo, with the same realMatchVal, has already been
      processed, returns TRUE< with the resulting address in savedAddr.
      Otherwise, returns FALSE, with new band combo and realMatchVal saved.

      The caller should process the bands and save the address of the
      result in oldCombos[nOldCombos-1].OCO.savedValue.
    *)
    VAR
      nBands              : CARDINAL;   (* n bands to check *)
      index1              : CARDINAL;   (* inx of 1st band  *)
      hash1, hash2, hash3 : CARDINAL;
      iOld : CARDINAL;       (* index in oldCombos *)

  BEGIN
    nBands := DTPanSpecs.BandCount(  panSpec, which);
    index1 := DTPanSpecs.BandOffset( panSpec, which);
    (* Add 1 to nBands because we must include the final band's upper limit.
      Note this actually means that checking samFreq is redundant because
      the upper limit is always samFreq/2. But we need to check window size
      for FFT, so leave it as is.
    *)
    Hash.ComputeAdr( SYSTEM.ADR(panSpec.PSP.allBands[index1]),
                     SYSTEM.SIZE(DTPanSpecs.APanBand) * (nBands+1),
                     hash1, hash2, hash3);

    FOR iOld := 1 TO nOldCombos DO
      WITH oldCombos[iOld-1] DO         (* shorthand OCO *)
        IF (realMatchVal = OCO.realSpec) AND
            (hash1 = OCO.bandHash1) AND
            (hash2 = OCO.bandHash2) AND
            (hash3 = OCO.bandHash3)
        THEN
          (* yes, both match, so saved value can be reused. *)
          savedAddr := OCO.savedValue;
          oldChan   := OCO.oldChan;
          RETURN TRUE;
        END;
      END;
    END;
    (* Not found; create new entry (except for OCO.savedValue, which user
      must fill in after creating new band result.
    *)
    WITH oldCombos[ nOldCombos] DO    (* shorthand OCO *)
      OCO.bandHash1 := hash1;
      OCO.bandHash2 := hash2;
      OCO.bandHash3 := hash3;
      OCO.realSpec  := realMatchVal;
    END;
    INC(nOldCombos);
    RETURN FALSE;
  END CheckForMatchingBands;


  PROCEDURE SetupCutoffs( which : DTPanSpecs.BandTypeEnum
                        )       : DTPAN0.PCutoffsType;     (* out - cutoffs *)
    (* Given a set of frequency bands limits (Hz), set up the corresponding *)
    (* array of cutoff wave periods (measured in sample intervals). *)
    (* Returns pointer to a newly created array of cutoff values, *)
    (* or re-uses a previously setup array if possible to do so. *)
    (* This re-use is made possible by gradually building, during this *)
    (* initialization process, a temporary array listing all the freq *)
    (* combinations that have been set up so far. *)

    (* Note that frequency bands in PanBandsType are indexed 1 to MaxBands. *)
    VAR
      nFreqBands : CARDINAL; (* n bands of this type in allBands. *)
      band : CARDINAL;       (* index in input array of freq bands *)
      iCut : CARDINAL;       (* index in output array of cutoff values *)
      pcut : DTPAN0.PCutoffsType;
      fLim : REAL;
      cLim : CARDINAL;
      oldChan : CARDINAL;
  BEGIN
    (* First see if any previously allocated cutoff arrays match this one; *)
    (* i.e. if both sample freqency and frequency band limits match. *)
    nFreqBands := DTPanSpecs.BandCount( panSpec, which);
    IF NOT CheckForMatchingBands( which, thisSamFreq,
                                  nOldPACombos, oldPACombos^, pcut, oldChan)
    THEN
      (* No, none of them matched; so add this one to the combo list. *)
      OvlTermProc.AllocateAuto( pcut, SYSTEM.SIZE(CARDINAL)*(nFreqBands*2 +1),
                                "PAN frequency band");

      WITH oldPACombos^[ nOldPACombos-1] DO      (* shorthand OCO *)
        OCO.savedValue:= SYSTEM.ADDRESS(pcut);
        OCO.oldChan   := chan;
      END;
      iCut := 0;
      FOR band := 2 TO nFreqBands DO
        fLim := thisSamFreq /
                (2.0 * DTPanSpecs.BandValue( panSpec, which, band));
        cLim := TRUNC(fLim);
        pcut^[ iCut] := cLim;     (* hi-order *)
        pcut^[ iCut+1] := TRUNC( 0.5 +
                          FLOAT(DTPAN0.TimeShiftMult) * (fLim - FLOAT(cLim)));
        INC(iCut, 2);
      END;
      pcut^[iCut]:= 0;       (* terminator - in old pgm, was -1 ???****)
      pcut^[iCut+1]:= 0;
      (* Diagnostic: Should never get to here; aborts range error if it does: *)
      pcut^[iCut+2]:= MAX(CARDINAL);
      IF iCut DIV 2 + 1 # nFreqBands THEN
        HALT;
      END;
    END;
    RETURN pcut;
  END SetupCutoffs;


  PROCEDURE Alpha( fcut, samFreq : REAL) : REAL;
    (* used in filter initialization *)
  BEGIN
    RETURN MathLib0.exp( -2.0 * PI * fcut / samFreq);
  END Alpha;

  PROCEDURE InitEpochSums( VAR p : DTPAN0.PEpochSumArray; nbands : CARDINAL);
    (* initialize pointer to array of epoch sums, and zeroize the array. *)
    VAR
      nbytes, i : CARDINAL;
  BEGIN
    nbytes := nbands * SYSTEM.SIZE(DTPAN0.EpochSums);
    OvlTermProc.AllocateAuto( p, nbytes, "epoch sums buffer");
    FOR i := 0 TO nbands-1 DO
      p^[i] := 0L;
    END;
  END InitEpochSums;

  (** The following procs are used in FFT initialization **)

  PROCEDURE ConvertRatioToCount( ratio : REAL) : CARDINAL;
    (* convert a proportion of FFT window to a sample count. *)
  BEGIN
    RETURN TRUNC( FLOAT(panSpec.PSP.FFT.pointsPerWin) * ratio + 0.5);
  END ConvertRatioToCount;


  PROCEDURE ConvertPercentToHalfCount( percent : REAL) : CARDINAL;
    (* how many points in half of percent% ? *)
  BEGIN
    RETURN ConvertRatioToCount( percent * 0.005);
  END ConvertPercentToHalfCount;


  PROCEDURE CalculateTaper
            ( VAR halfTaperPoints      : CARDINAL; (* in/out-will be tweaked *)
                  shape                : REAL;     (* in *)
              VAR taperHandle          : VStorage.MemHandle; (* out *)
              VAR taperPower           : REAL      (* out *)
            );
    (* Assumes that halfTaperPoints is non-zero. *)
    VAR
      oldChan : INTEGER;
      oldPanSpec  : DTPanSpecs.PanSpecType;
      oldChanAnal : BOOLEAN;
      pTaperArray : DTPAN0.TaperArrayPointer;
      ii : CARDINAL;
      tt, yy : REAL;
      shape1 : REAL;
      taperTotal : REAL;
      hann : BOOLEAN;
  BEGIN
    (* first and last taper points have gain 0 and 1, respectively,
      so don't need to be included in the taper array.
    *)
    taperPower := 0.0;
    taperTotal := 0.0;
    IF (halfTaperPoints <= 2) THEN
      halfTaperPoints := 0;
      RETURN;
    END;
    DEC(halfTaperPoints, 2);
    (* search earlier channels to see if this taper is already defined. *)
    FOR oldChan := PassTypes.MinChanNum TO INTEGER(chan)-1 DO
      WITH DTChannels.CHI.ChannelInfo[oldChan] DO      (* OCH *)
        oldChanAnal := OCH.inUse AND OCH.doAnalysis;
      END;
      IF oldChanAnal THEN
        WITH DTPAN0.PanChannelInfoPtrs[oldChan]^  DO (* shorthand PAI *)
        WITH DTPAN0.EpochInfoPtrs[oldChan]^ DO       (* shorthand EPI *)
          IF NOT PAI.DCsignal AND PAI.doFFT AND
              (EPI.halfTaperPoints = halfTaperPoints) AND
              DTPanSpecs.Get( oldChan, oldPanSpec) AND
              (oldPanSpec.PSP.FFT.shape = shape)
          THEN
            taperHandle := EPI.taperHandle;    (* re-use old taper info *)
            taperPower  := taperPowers[oldChan];
            DiagLog.MsgCardEOL( "Taper is same as chan ", oldChan);
            RETURN;
          END;
        END;
        END;
      END; (* if oldChanAnal *)
    END; (* for oldChan *)
    (* not found in earlier channel. Create new taper array. *)
    OvlTermProc.AllocateAutoHandle( taperHandle,
                                    SYSTEM.SIZE(REAL) * halfTaperPoints,
                                    "FFT taper array");
    pTaperArray := VStorage.LockMem( taperHandle);
    hann := shape = 0.0;
    shape1 := 1.0 - shape;
    FOR ii := 1 TO halfTaperPoints DO
      (* Note that the first and last points (0 and 1) of the taper
        are not included in the taper array. If ii were equal to 0
        or halfTaperPoints+1, respectively, yy should be 0 or 1.
      *)
      tt := FLOAT(ii) / FLOAT( halfTaperPoints+1);
      IF hann THEN
        yy := (1.0 - MathLib0.cos(tt * PI) ) * 0.5;
      ELSE
        yy := tt * tt * shape1 + tt * shape;
      END;
      pTaperArray^[ii-1] := yy;
      taperPower := taperPower + yy*yy;
      taperTotal := taperTotal + yy;
    END;
    DiagLog.MsgCardEOL("Points in half taper = ", halfTaperPoints);
    DiagLog.MsgRealEOL("First taper point = ", pTaperArray^[0], 10);
    DiagLog.MsgRealEOL("Mid taper point   = ",
                       ( pTaperArray^[ halfTaperPoints    DIV 2] +
                         pTaperArray^[(halfTaperPoints+1) DIV 2]
                       ) * 0.5,
                       10);
    DiagLog.MsgRealEOL("Last taper point  = ", yy, 10);
    DiagLog.MsgRealEOL("Mean taper value  = ", taperTotal / FLOAT(halfTaperPoints), 5);
    DiagLog.MsgRealEOL("Mean taper power  = ", taperPower / FLOAT(halfTaperPoints), 5);
    VStorage.UnLockMem( taperHandle);
  END CalculateTaper;


  PROCEDURE CalculateFFTBands;
    VAR
      size : CARDINAL;
      pBandDefs : POINTER TO DTPAN0.FFTBandDefArray;
      bandDef   : DTPAN0.FFTBandDef;
      band : CARDINAL;
      bandEnd, bandNorm : REAL;
      deltaFreq : REAL;
      windowCheck : REAL;
      tempHandle  : SYSTEM.ADDRESS;
      oldChan     : CARDINAL;

    PROCEDURE DiagReal( x : REAL);
      CONST
        Width = 9;
        Dec   = 4;
      VAR
        str : ARRAY [0..Width] OF CHAR;
    BEGIN
      Numbers2.RealToStr( x, Dec, Width, TRUE, str);
      DiagLog.Msg( str);
    END DiagReal;

  BEGIN
    WITH DTPAN0.PanChannelInfoPtrs[chan]^  DO    (* shorthand PAI *)
    WITH panSpec DO                              (* shorthand PSP *)
    WITH DTPAN0.EpochInfoPtrs[chan]^ DO          (* shorthand EPI *)
      EPI.nBandsFFT      := PSP.FFT.nBands;
      EPI.bandSplitting  := PSP.FFT.bandSplitting = DTPanSpecs.SplitBands;

      (** Allocate and clear band sum array **)

      size := PSP.FFT.nBands * SYSTEM.SIZE(DTPAN0.BandSumType);
      OvlTermProc.AllocateAutoHandle( EPI.bandSumHandle, size,
                                      "FFT band sums");
      LowLevel.Fill( VStorage.LockMem( EPI.bandSumHandle), size, 0C);
      VStorage.UnLockMem( EPI.bandSumHandle);

      (* See if a band def array has already been defined for this
        combination of band limits, window size, and splitting.
        (We account for splitting by negating window size if splitting.)
      *)

      IF EPI.bandSplitting THEN
        windowCheck := -PSP.FFT.windowSecs;
      ELSE
        windowCheck :=  PSP.FFT.windowSecs;
      END;

      IF CheckForMatchingBands( DTPanSpecs.FFT, windowCheck,
                                nOldFFTCombos, oldFFTCombos^,
                                tempHandle, oldChan)
      THEN
        DiagLog.MsgCardEOL( "FFT band specs are same as chan ", oldChan);
        EPI.bandDefHandle := VStorage.MemHandle( tempHandle);
        RETURN;
      END;

      (** Allocate and initialize band definition array **)

      size := PSP.FFT.nBands * SYSTEM.SIZE(DTPAN0.FFTBandDef);
      OvlTermProc.AllocateAutoHandle( EPI.bandDefHandle, size,
                                      "FFT band defs");
      WITH oldFFTCombos^[ nOldFFTCombos-1] DO      (* shorthand OCO *)
        OCO.savedValue:= SYSTEM.ADDRESS(EPI.bandDefHandle);
        OCO.oldChan   := chan;
      END;

      pBandDefs := VStorage.LockMem( EPI.bandDefHandle);
      deltaFreq := 1.0 / PSP.FFT.windowSecs;
      DiagLog.MsgEOL(" Band  EndFreq ExactFrq EndBin  %OfEndBin");
      FOR band := 1 TO PSP.FFT.nBands DO
        (* We look at the right boundary of each band; hence we skip the first
          input entry, the start of the first band, which is always 0.0.
        *)
        bandEnd  := DTPanSpecs.BandValue( panSpec, DTPanSpecs.FFT, band + 1);
        bandNorm := bandEnd / deltaFreq;
        (* bandNorm = 0.5, 1.5,... are the upper limits of FFT bins 0,1,...
          If splitting, lastIndex increases at this boundary.
          E.g: at bandNorm = 0.5, we want lastIndex to jump from 0 to 1,
            and fractionOfLast to drop from 1.0 to 0.0.
          If not splitting, lastIndex increases at mid-bin.
          E.g. if bandNorm = 1.0 (middle of second bin (#1)), we want
            lastIndex to increase to 1. (and fractionOfLast is always 1.0).

          (The first bin begins at bandNorm 0.0; the last bin ends at
          bandNorm = nFFTPoints/2. These two bins are half width.)
        *)
        IF EPI.bandSplitting THEN
          bandNorm := bandNorm + 0.49999999999999;
          bandDef.lastIndex := TRUNC(bandNorm);
          (**** fractionOfLast will be wrong if either the first or last FFT
           ***  bins is split, because the first and last FFT bins have
           ***  (normalized) width 0.5 not 1.0
          *)
          IF band = PSP.FFT.nBands THEN
            bandDef.fractionOfLast := 1.0;
          ELSE
            bandDef.fractionOfLast := bandNorm - FLOAT(bandDef.lastIndex);
          END; (* if band *)
        ELSE
          bandDef.lastIndex := TRUNC(bandNorm);
          bandDef.fractionOfLast := 1.0;
        END;
        pBandDefs^[band-1] := bandDef;

        DiagLog.Card( band);
        DiagReal(     bandEnd);
        IF EPI.bandSplitting OR (band = PSP.FFT.nBands) THEN
          DiagLog.Msg("         ");
        ELSE
          DiagReal(   (FLOAT(bandDef.lastIndex) + 0.5) * deltaFreq);
        END;
        DiagLog.Msg(  "   ");
        DiagLog.Card( bandDef.lastIndex);
        DiagLog.Msg(  "  ");
        DiagReal(     bandDef.fractionOfLast * 100.0);
        DiagLog.EOL;
      END;
      VStorage.UnLockMem( EPI.bandDefHandle);
    END; (* with DTPAN0.EpochInfoPtrs *)
    END; (* with panSpec *)
    END; (* with DTPAN0.PanChannelInfoPtrs *)
  END CalculateFFTBands;


BEGIN (* procedure InitPan *)
  IF NOT DTChannels.CHI.ChannelInfo[chan].OCH.inUse
      OR NOT DTPanSpecs.Get( chan, panSpec)
  THEN
    (**** A FALSE return would be better here, but PanMain and DTAnalysis
     ***  are not equipped to process it adequately yet (they should
     ***  terminate politely).
    *)
    PassError.FatalError1("Corrupted file PASSINP.DAT");
  END;
  DTChannels.GetChanTemp( chan, CTI);

  OvlTermProc.AllocateAuto( DTPAN0.PanChannelInfoPtrs[chan],
                            SYSTEM.SIZE( DTPAN0.PanChannelInfoPtrs[chan]^),
                            "pan info buffer");
  OvlTermProc.AllocateAuto( DTPAN0.EpochInfoPtrs[chan],
                            SYSTEM.SIZE( DTPAN0.EpochInfoPtrs[chan]^),
                            "epoch info buffer");


  WITH DTPAN0.PanChannelInfoPtrs[chan]^  DO      (* shorthand PAI *)
    thisSamFreqCard := DTChannels.CHI.ChannelInfo[chan].OCH.sampleFreq;
    thisSamFreq := FLOAT( thisSamFreqCard);
    WITH DTPAN0.EpochInfoPtrs[chan]^ DO        (* shorthand EPI *)
      EPI.outHandle := 0;
      WITH panSpec DO                         (* shorthand PSP *)
        PAI.DCsignal     := PSP.DCsignal;
        EPI.secsPerEpoch := PSP.epochLength;
      END;
      EPI.epochNumber := 1L;
      IF DTConfig.COI.AnalysisMode = DTConfig.Digitization THEN
        EPI.updatePeriod := TRUNC(UpdateInterval / EPI.secsPerEpoch);
        EPI.updateCount := chan MOD (EPI.updatePeriod + 1);
      ELSE
        (* not real time, so no need to update disk periodically, *)
        (* because no real problem if files lost. *)
        EPI.updatePeriod := MAX(CARDINAL);
        EPI.updateCount  := MAX(CARDINAL);
      END;
      EPI.epochEndSecs := EPI.secsPerEpoch;
      PAI.pointsPerEpoch :=
                    Numbers.R8ToL( EPI.secsPerEpoch * thisSamFreq + 0.5) ;
      PAI.countEpoch     := PAI.pointsPerEpoch;
      uVPerLSB := CTI.calibrateScale /
                  FLOAT( PassTypes.MaxRawSample - PassTypes.MinRawSample);

      (* Note: the reason why the following Scale factors have been
          increased by a PowerOfTen is that this is used in Numbers2.
          RealToStr to speed up conversion. *)
      IF PAI.DCsignal THEN
        EPI.minMaxScale := uVPerLSB * Numbers2.PowerOfTen(DTPAN0.DCdecim);
        EPI.avgScale := EPI.minMaxScale /
												Numbers2.FloatLongInt(PAI.pointsPerEpoch);
				EPI.dcOffset := EPI.minMaxScale *
											  ( CTI.calibOffset/uVPerLSB -
												  FLOAT(PassTypes.OffsetRawSample));
      ELSE
        (* for simplicity, compute all scaling factors even though we
          are not necessarily doing both PAA and FFT on this channel:
        *)
        EPI.blxScale := 1.0;
        EPI.timScale := 1.0/thisSamFreq
                        * Numbers2.PowerOfTen(DTPAN0.TIMdecim);
        EPI.culScale := uVPerLSB / PassVarDefs.CULscaleDown
                        * Numbers2.PowerOfTen(DTPAN0.CULdecim);
        EPI.iamScale := uVPerLSB /thisSamFreq
                        * Numbers2.PowerOfTen(DTPAN0.IAMdecim);
        EPI.fftScale := uVPerLSB * uVPerLSB / thisSamFreq
                        / PassVarDefs.POWscaleDown
                        * Numbers2.PowerOfTen(DTPAN0.FFTdecim);
          (* Note: below, we multiply fftScale by 2/fftPoints, and maybe
            by a taper-normalizing factor.
          *)
      END;
      IF NOT DTPanDB.OpenPanDB( chan, CTI.analFileName, EPI.outHandle, recLen)
      THEN
        HALT; (**** Never happens; return false is better, but PANMain and
               ***  DTAnalysis are not yet equipped to handle it right. *)
      END;
      IF maxRecLen < recLen THEN
        (**** Note: actually we don't fill buffer with both PAA and FFT
          ***  output simultaneously, so maxRecLen could sometimes be
          ***  smaller; but not a big allocation, so ok for now.
        *)
        maxRecLen := recLen;
      END;
    END; (* with DTPAN0.EpochInfoPtrs *)

    PAI.y := 0;
    PAI.max := MIN(PassTypes.SAMPLE);
    IF PAI.DCsignal THEN
      PAI.sumSamp := 0L;
      PAI.min := MAX(PassTypes.SAMPLE);
      RETURN TRUE;
    END;

    PAI.doPAA := panSpec.PSP.ZC.nBands # 0;

    IF PAI.doPAA THEN
      WITH panSpec DO          (* shorthand PSP *)
        PAI.nBandsMain := PSP.ZC.nBands;
        PAI.nBandsDerv := PSP.DZ.nBands;
        PAI.dTol := -INTEGER(TRUNC(
        (****)  0.5 + PSP.ZC.smoothCons / uVPerLSB ));
        PAI.waveTime := 0L;
        PAI.waveIAM := 0L;
        PAI.waveCUL := 0L;

        (*  FILTER INITIALIZATION
          Note that filterLow is the high-pass filter settting (e.g. 0.1 Hz),
          and that filterHigh is the low-pass filter setting (e.g. 30 Hz).
          hiPassY is set to the baseline of the signal input, based on
          the assumption that the preceding signal was all at baseline:
        *)
        PAI.hiPassY := PassTypes.OffsetRawSample * DTPAN0.FilterScaler;
        IF PSP.ZC.filterLow=0.0 THEN          (****)
          PAI.hiPassB := 0;
        ELSE
          PAI.hiPassB := MathLib0.entier(0.5 + 1.0 /
          (****) (1.0 - Alpha( PSP.ZC.filterLow * MathLib0.sqrt(3.0), thisSamFreq))
                );
        END;
        IF PSP.ZC.filterHigh=0.0 THEN           (****)
          PAI.loPassMul := 0;
          PAI.loPassDiv := 1;
        ELSE
          Numbers2.ApproximateRatio(
                Alpha( PSP.ZC.filterHigh / MathLib0.sqrt(3.0), thisSamFreq),
          (****)       PAI.loPassMul, PAI.loPassDiv);
        END;

        PAI.loPassY := 0;
        PAI.hiPassR := 0;

        PAI.yMaxOld := 0;
        PAI.startSw := 2;
        PAI.startSwDy := 2;
        PAI.dtOld   := 0;

        PAI.pCutMain:= SetupCutoffs( DTPanSpecs.Baseline);
        PAI.pCutDerv:= SetupCutoffs( DTPanSpecs.Deriv);
      END; (* with *)

      InitEpochSums( PAI.pSumBLX,      PAI.nBandsMain);
      InitEpochSums( PAI.pSumTime,     PAI.nBandsMain);
      InitEpochSums( PAI.pSumTimeLow,  PAI.nBandsMain);
      InitEpochSums( PAI.pSumIAM,      PAI.nBandsMain);
      InitEpochSums( PAI.pSumCUL,      PAI.nBandsMain);
      InitEpochSums( PAI.pSumDZX,      PAI.nBandsDerv);
      InitEpochSums( PAI.pSumDTime,    PAI.nBandsDerv);
      InitEpochSums( PAI.pSumDTimeLow, PAI.nBandsDerv);
      InitEpochSums( PAI.pSumDCL,      PAI.nBandsDerv);


      PAI.peakSw  := -1;
      PAI.dy      := 0;
      PAI.dyIn    := 0;
      PAI.dyOut   := 0;
      PAI.yMax    := 0;
      PAI.overTheTop := FALSE;
      PAI.slopePositive := TRUE;
      PAI.riseTime := 1L;
      PAI.fallTime := 0L;
      PAI.ddtOld   := 0;
    END; (* if panSpec.ZC.nBands *)

    (** FFT initialization. **)
    PAI.doFFT := panSpec.PSP.FFT.nBands # 0;

    IF PAI.doFFT THEN
      FFTDetails := OsInterface.CheckCommandLine("/FFTDETAILS");
      IF FFTDetails THEN
        DiagLog.MoreLog;
      END;
      DiagLog.EOL;
      DiagLog.MsgCardEOL("Processing FFT specs for channel ", chan);
      WITH panSpec DO                         (* shorthand PSP *)
      WITH DTPAN0.EpochInfoPtrs[chan]^ DO     (* shorthand EPI *)
        (* EPI.fftScale is init'd above, and modified later. *)
        EPI.fftPoints      := PSP.FFT.pointsPerWin;
        IF PSP.FFT.pointsPerWin > maxFFTPoints THEN
          maxFFTPoints := PSP.FFT.pointsPerWin;
        END;
        EPI.fftScale := EPI.fftScale * 2.0 / FLOAT(PSP.FFT.pointsPerWin);
        EPI.halfZeroPoints := ConvertPercentToHalfCount( PSP.FFT.percentZero);
        EPI.halfTaperPoints:= ConvertPercentToHalfCount( PSP.FFT.percentTaper);
        taperPowers[chan] := 0.0;
        IF EPI.halfTaperPoints # 0 THEN
          INC( EPI.halfZeroPoints); (* first taper point has gain zero. *)
          CalculateTaper( EPI.halfTaperPoints, PSP.FFT.shape,
                          EPI.taperHandle, taperPowers[chan]);
        END;
        (* We use winsPerEpoch, rather than overlapSecs, to calculate
          overlapPoints, to guarantee that it will be exactly synchronized
          with the overall epoch length.
        *)
        EPI.overlapPoints  := PSP.FFT.pointsPerWin -
              VAL( CARDINAL,
                   PAI.pointsPerEpoch DIV VAL(LONGINT, PSP.FFT.winsPerEpoch)
                 );
        (* Adjust overlapPoints to exclude points that are windowed to 0 gain;
          thus we will only actually be copying nonzero overlap points.
          But before we do this, we must ensure that the zero point count
          has not crept past the overlap count (especially because of the
          taper). If it did, nudge it back down. This also ensures that
          no data point is windowed all the way to zero.
        *)
        WHILE EPI.overlapPoints < EPI.halfZeroPoints * 2 DO
          DEC(EPI.halfZeroPoints);
        END;
        DEC( EPI.overlapPoints, EPI.halfZeroPoints * 2);

        CalculateFFTBands; (* sets EPI.nBandsFFT,bandDefHandle,bandSumHandle *)
        EPI.FFTsPerEpoch := PSP.FFT.winsPerEpoch;
        EPI.countFFTs := 0;

        nonzeroPointsInWindow := PSP.FFT.pointsPerWin - 2 * EPI.halfZeroPoints;
        DiagLog.MsgCardEOL( "Points per FFT         = ", PSP.FFT.pointsPerWin);
        DiagLog.MsgCardEOL( "Nonzero overlap points = ", EPI.overlapPoints);
        DiagLog.MsgCardEOL( "Zeroed  overlap points = ", 2*EPI.halfZeroPoints);

        IF PSP.FFT.normalizePower THEN
          (* This factor will result in a constant 1 input having an output
            power equal to the epoch length.
          *)
          normalizationFactor := Numbers2.FloatLongInt(PAI.pointsPerEpoch) /
                    FLOAT(PSP.FFT.winsPerEpoch) /
                    (2.0 * taperPowers[chan] +
                     FLOAT( nonzeroPointsInWindow - 2 * EPI.halfTaperPoints)
                    );
          EPI.fftScale := EPI.fftScale * normalizationFactor;
          DiagLog.MsgRealEOL( "Taper normalization    = ", normalizationFactor,
                              10);
        END;

        OvlTermProc.AllocateAutoHandle( PAI.pointHandle,
                    nonzeroPointsInWindow * SYSTEM.SIZE(PassTypes.SAMPLE),
                    "FFT point buffer");
        PAI.pointsFilled   := EPI.overlapPoints DIV 2;
        PAI.pointsUnfilled := nonzeroPointsInWindow - PAI.pointsFilled;

        IF PAI.pointsFilled  # 0 THEN
          (* Zero-fill (baseline value) initial overlap data for 1st FFT. *)
          LowLevel.FillWord( VStorage.LockMem( PAI.pointHandle),
                             PAI.pointsFilled, PassTypes.OffsetRawSample);
          VStorage.UnLockMem( PAI.pointHandle);
        END;
        PAI.fftOutputPending := FALSE;
      END; (* with DTPAN0.EpochInfoPtrs (EPI) *)
      END; (* with panSpec (PSP) *)
      IF FFTDetails THEN
        DiagLog.LessLog;
      END;
    END; (* if PAI.doFFT *)
  END; (* with DTPAN0.PanChannelInfo (PAI) *)
  RETURN TRUE;
END InitPan;


PROCEDURE CleanupInitPan;
  (* After Pan initialization has been done for all channels, dispose of
    storage which is no longer needed, and do final analyis-related
    allocations.
  *)
BEGIN
  IF oldPACombos = NIL  THEN
    RETURN;
  END;
  VStorage.DosDealloc( oldPACombos,  SYSTEM.SIZE(oldPACombos^));
  oldPACombos := NIL; (* redundant? *)
  VStorage.DosDealloc( oldFFTCombos, SYSTEM.SIZE(oldFFTCombos^));
  DTPanSpecs.DisposePanSpecs;
  DTPanDB.CleanupOpenPanDB;
  IF maxFFTPoints # 0 THEN
    OvlTermProc.AllocateAuto( DTPAN0.pFFTArray,
                            maxFFTPoints * SYSTEM.SIZE( DTPAN0.FFTElementType),
                            "FFT analysis buffer");
  END;
  IF maxRecLen # 0 THEN
    OvlTermProc.AllocateAuto( DTPAN0.EpochBufferAdr, maxRecLen,
                              "analysis output buffer");
  END;
END CleanupInitPan;

BEGIN  (* module DTPAN1 *)
  DTPAN0.InitPanProc        := InitPan;
  DTPAN0.CleanupInitPanProc := CleanupInitPan;
  nOldPACombos  := 0;
  nOldFFTCombos := 0;
  maxRecLen    := 0;
  maxFFTPoints := 0;
  VStorage.DosAlloc( oldPACombos,  SYSTEM.SIZE(oldPACombos^));
  VStorage.DosAlloc( oldFFTCombos, SYSTEM.SIZE(oldFFTCombos^));
END DTPAN1. (* implementation module *)
(* CRC = 58005;108 06 09 07 11 50 *)
