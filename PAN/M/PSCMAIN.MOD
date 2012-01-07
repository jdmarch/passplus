IMPLEMENTATION MODULE PSCMain;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass/Smooth
Last Edit:  August 6, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Pass Smooth Convert main control: converts a PAN DBF file to
  a SMD (SHD?) file.
  Uses the mailbox (whatever was the last group Used) :
  does each channel in succession.

  Does not yet have much protection against being called in a meaningless
  or erroneous context. Now, just deletes a pre-existing SMD file; but it
  is possible that such a file would have useful information.

Revision History:
  May 20, 1991 - new
  June 5, 1991 - for now, have constant ranges, not dependent on epoch length
    or sample frequency, so that different channels can be smoothed together.
    (Later, when smooth is smarter, can have more sensitive ranges.)
    Increase these constant ranges, intending to expand in SMC file.
  December 29, 1991 - use smooFileName, not modified analFileName, for output.
  November 11-15, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use GetChanTemp CTI instead of CHT.
  December 27, 1992 - use simplified PassError.PleaseWait1,2.
  July 15, 1994 - adapt to new PanSpecs data format.
  February 1, 1995 - check Break2 to interrupt conversion.
  February 1, 1995 - include SavePMD.
  March 2, 1995 - remove check for dbase file type (no other type now).
  April 5-6, 1995 - adapt to new, more generic SmoConvert. New FieldRangeProc
    computes range (truncation value) for each field, rather than having this
    task split between this module and SmoConvert. Includes support for
    DC and FFT variables. Range for all variables is now dependent upon
    epoch length, calibration value, and/or frequency band (as appropriate)
    instead of being fixed based on variable type, as before.
    Use new PassVarDefs.CULscaleDown and POWscaleDown.
  March 26, 1996 - add internal proc Cleanup to avoid leak.
  April 27, 1996 - call SmooIdent.ForgetAllUserIdents instead of individual
    cleanup procs.
  May 8, 1996 - change PSP.epochLength to REAL;
  May 22, 1996 - don't pause for final err msg in batch mode; log the
    message in any case.
	September 18, 1998 - incorporate new CTI.calibOffset into DCMax.
  September 26, 1998 - eliminate DCFudge; make DCMax more realistic, for
    better resolution.
  July 30, 1999 - EMG curve lengths are getting truncated because they stay
    big at much faster frequencies than EEG. As a compensating mechanism,
    make the range be proportional to the first zero-cross frequency band
    limit.
  August 4, 1999 - extend this to POW as well, except using the first FFT
    frequency band limit.
   March 11, 2000 - fix old bug: at end of Convert, MoreLog is not matched by
    LessLog, resulting in massive error logging of all following procs (notably
    of FFT parameters).
  August 6, 2008 - For foreign file types EDF1, AURA, and TWIN, be sure
    that calibration scale has been adjusted if necessary before running
    smooth data conversion.

*)
(* I think the following should be imported even though not referenced here: *)
IMPORT SmooDb1;              (* in lieu of an overlay, if it fits. *)

IMPORT Drectory, M2Strings, StrEdit, StrConv, StringIO, PosUtils;
IMPORT StrEdit2, Break2, SavePMD, Numbers2, DiagLog;
IMPORT DTChannels, DTPanSpecs, PassTypes, SmoConvert, PassError, DTimeCode,
  PassVarDefs, PassBegEnd, DTConfig;
IMPORT SmooVariables, SmooArrays, SmooIdent;

FROM PassVarDefs IMPORT PrefixEnum;


CONST
  SecondsPerMinute = 60.0;
  MaxCardReal = 65535.0;
  (* Note: there are many in-line real constants in proc SetRangeFactors .*)

  (**** The following fudge factors should be user-configurable.
   ***  They are set, based on limited evidence, to try to have typical
   ***  values be about 1/20 of full range, so that when we do smooth
   ***  graphs with display g1*10, the data will be nice and mid-display.
  *)
  TIMFudge = 8.0;
  CULFudge = 2.0;
  IAMFudge = 1.0;
  BLXFudge = 4.0;
  POWFudge = 0.25;

VAR
  (* These are set in proc Convert (for the current channel), and used
    in proc FieldRangeProc (which is called as a procvar from SmoConvert.)
  *)
  panSpec : DTPanSpecs.PanSpecType;
  TIMmax  : REAL;
  CULmax  : REAL;
  IAMmax1 : REAL;            (* For 1 Hz; scale down by freq. *)
  BLXmax1 : REAL;            (* for 1 Hz; scale up by freq. *)
  DCmax   : REAL;
  POWmax0 : REAL;            (* for 0 Hz *)
  POWmax1 : REAL;            (* for 1 Hz; scale down by freq. *)


PROCEDURE FieldRangeProc
          ( VAR fieldName    : ARRAY OF CHAR;
                nrecs        : LONGINT
          )                  : REAL;
  (* Given a field name in the input dbf, return the desired maximum
    range (truncation value) in the output SMD file.
    fieldName should already be trimmed and capitalized.
  *)
  VAR
    panPrefixes    : ARRAY [0..PassVarDefs.PrefixStrLen] OF CHAR;
    variablePrefix : ARRAY [0..PassVarDefs.PrefixLength-1] OF CHAR;
    whichVar : PassVarDefs.PrefixEnum;
    bandFreq  : REAL;

  PROCEDURE BandFreq
            ( whichBandType : DTPanSpecs.BandTypeEnum;
              offset        : CARDINAL      (* 0 for lolim, 1 for hilim *)
            )               : REAL;
    VAR
      bandnum : CARDINAL;
  BEGIN
    IF NOT StrConv.StrToCardinal( fieldName, PassVarDefs.PrefixLength, bandnum) OR
       (bandnum = 0) OR
       (bandnum > DTPanSpecs.BandCount( panSpec, whichBandType) )
    THEN
      RETURN 1.0;    (**** This is actually an error; take other action? *)
    END;
    RETURN DTPanSpecs.BandValue( panSpec, whichBandType, bandnum + offset);
  END BandFreq;

  PROCEDURE FloatNRec1() : REAL;
  BEGIN
    RETURN Numbers2.FloatLongInt( nrecs + 1L);
  END FloatNRec1;

BEGIN
  panPrefixes := PassVarDefs.VarPrefixes;
  M2Strings.Assign( fieldName, variablePrefix);
  whichVar := VAL( PassVarDefs.PrefixEnum,
                   PosUtils.Pos( variablePrefix, panPrefixes) DIV
                   (PassVarDefs.PrefixLength+1)
                 );
  CASE whichVar OF
      vCUL, vDCL : RETURN CULmax;
    | vTIM :
        IF PosUtils.EqualVal( fieldName, "TIMECODE") THEN
          IF DTimeCode.TCI.Decoding OR DTimeCode.TCI.Generating THEN
            RETURN  FLOAT(DTimeCode.TCI.StartTC) +
                      FloatNRec1() * panSpec.PSP.epochLength /
                      FLOAT(DTimeCode.TCI.Interval);
          ELSE
            RETURN MaxCardReal;
          END;
        ELSE
          RETURN TIMmax;
        END;
    | vDTM : RETURN TIMmax;
    | vMIN, vMAX, vAVG : RETURN DCmax;
    | vEPO : RETURN FloatNRec1();

    | vIAM :
        bandFreq := BandFreq( DTPanSpecs.Baseline, 0);
        IF bandFreq <= 1.0 THEN
          RETURN IAMmax1;
        ELSE
          RETURN IAMmax1 / bandFreq;
        END;
    | vBLX : RETURN BLXmax1 * BandFreq( DTPanSpecs.Baseline, 1);
    | vDZX : RETURN BLXmax1 * BandFreq( DTPanSpecs.Deriv,    1);
    | vPOW :
        bandFreq := BandFreq( DTPanSpecs.FFT, 0);
        IF bandFreq = 0.0 THEN
          RETURN POWmax0;
        ELSE
          RETURN POWmax1 / bandFreq;
        END;
    ELSE
      (* unknown field; treat as integer,
        though we could use its width.dec as guidance:
      *)
      RETURN MaxCardReal;
  END; (* case *)
END FieldRangeProc;


PROCEDURE Convert( overlaid : BOOLEAN);
  CONST
    NewExtension = ".SMD";
  VAR
    fileIn, fileOut : PassTypes.LongFileName;
    chan    : CARDINAL;
    dumErr  : StringIO.ErrorMessage;
    goodChans, badChans : CARDINAL;
    msg     : ARRAY [0..200] OF CHAR;
    CTI     : DTChannels.ChannelTempInfoType;
    interval : REAL;
    needsScaleCheck : BOOLEAN;

  PROCEDURE SetRangeFactors;
    PROCEDURE NormFreq( which : DTPanSpecs.BandTypeEnum ) : REAL;
      (**** 7/30-8/5/99: For EMG,  here's an ad-hoc correction factor, used in
      *** CUL, DCL, and power measures. Originally, we made assumptions about
      *** the behavior of a 1 Hz signal, and scaled ranges proportionally. But
      *** those assumptions will not hold for fast signals, e.g. EMG. So we
      *** assume that the users set reasonable band limits. We use the top
      *** of the bottom band, times 3, as our normalizing freq. So for EEG with
      *** a 0.3 bottom band limit, this would be 0.9 Hz (compared to 1 in the
      *** original model). For EMG with a 10 Hz first band limit, the
      *** normalizing freq would be 30 Hz (giving a range 30 times greater than
      *** permitted by the original assumptions.
      *** But normFreq is never more than half the Nyquist frequency. *)
      VAR
        count : CARDINAL;
        maxNorm : REAL;
        retVal : REAL;
    BEGIN (* procedure NormFreq *)
      count := DTPanSpecs.BandCount( panSpec, which);
      IF count = 0 THEN
        RETURN 1.0; (* arbitrary; shouldn't be used. *)
      END;
      (* return no more than half the nyquist freq *)
      maxNorm := DTPanSpecs.BandValue( panSpec, which, count + 1) * 0.5;
      retVal := DTPanSpecs.BandValue( panSpec, which, 2) * 3.0;
      IF retVal > maxNorm THEN
        retVal := maxNorm;
      END;
      RETURN retVal;
    END NormFreq;

    VAR
      epLen  : REAL;
      POWmax : REAL;
  BEGIN
    epLen := panSpec.PSP.epochLength;

    TIMmax := epLen * TIMFudge;

    (* Curve length values tend to be of the same order of magnitude
      for all frequency bands because the per-wave values decrease
      as the number of waves increase. We assume (conservatively)
      that a 1 Hz wave may occupy full scale for an entire epoch,
      i.e. that we may accumulate 2 * full scale per second.
    *)

    CULmax := (2.0 * CULFudge / PassVarDefs.CULscaleDown) *
              CTI.calibrateScale * epLen * NormFreq(DTPanSpecs.Baseline);

    (* Integrated amplitude tends to decrease more than proportionally
     to frequency. We permit it to be at full value at 1 Hz or slower,
     but for faster frequencies, FieldRangeProc will decrease the range.
    *)
    IAMmax1 := IAMFudge * 0.5 * CTI.calibrateScale * epLen;


    (* BLX for 1 Hz; for faster frequencies, increase proportionally.
      A factor of 2 is because it counts half-waves.
    *)
    BLXmax1 := epLen * (2.0 * BLXFudge);

    (* This is the actual maximum DC value (the minimum could be negative,
       or large positive, but for now we can't deal with this:     *)
    DCmax  := CTI.calibrateScale * 0.5 + CTI.calibOffset;

    (* Spectral power is the trickiest, because its units are uV^2*sec,
      so it has the most variation between low and high frequency bands,
      and also the most proportional variation within each frequency band.
      Here is the theoretical maximum power (by Parsevel's theorem) per epoch:
      Results are divided by 100 in both input and output databases to
      make the numbers more readable.
    *)
    POWmax := CTI.calibrateScale * CTI.calibrateScale /
              (PassVarDefs.POWscaleDown * 4.0) * epLen;

    (* But this is so large that we can lose signficance (see example below).
      I think dividing it by another 4 is ok, because any signal which is
      that far off the baseline (halfway to truncation) is already bonkers.
    *)
    POWmax0 := POWmax * POWFudge;   (* to increase sensitivity of DC changes. *)

    (* For 1 Hz, we'll assume a sine wave of half-maximum voltage, i.e.
      1/4 of maximum power.
      The average power of a sine wave is half its peak power.
      **** 8/4/99 - Actually we'll assume this behavior at normFreq, rather than
      *** at 1 Hz specifically; this gives EMG more of a chance.
    *)
    POWmax1 := POWmax * (POWFudge/ 2.0) * NormFreq(DTPanSpecs.FFT);

    (* For faster frequencies, we'll reduce the range by a factor of f.
      Note: for consistency with other amplitude measures, we would
      expect to reduce it by a factor of f^2 (power contains voltage^2.)
      When I looked at some real data, it looked like a factor of f^1.5
      would be useful; this is also appealing because it is a compromise
      between f and f^2.

      But I'm worried that this will be too low, cause too many truncation
      detections during cycle totals, with consequent puzzled/concerned users.
      Better to lose some resolution, which is probably not even significant.
    *)

    (* Here is an example of all of the above, assuming:
        calScale = 600
        epLen    = 20

            Epoch   Epoch
            Power   Power    Voltage
      Freq  Range   Resol    Resol
      (Hz)  uVýS/   uVýS     uV
            1000

      0    1800      27       1.2       (based on POWmax)
      0     450       7        .6       (based on POWmax0)
      1     230       3.4      .4

      30    7.70       .12     .08      (if reduce by factor of f)
      30    1.40       .02     .03      (if reduce by factor of f^1.5)

      50    4.60       .07     .06      (if reduce by factor of f)
      50     .64       .01     .02      (if reduce by factor of f^1.5)
    *)
  END SetRangeFactors;

  PROCEDURE Cleanup;
    (* From SmoMain.SmoothTermProcs. *)
  BEGIN
    SmooIdent.ForgetAllUserIdents;   (* must be before RunDownArrays. *)
    SmooArrays.RunDownArrays;        (* must be before Peaks, Ident. *)
  END Cleanup;


  PROCEDURE Erms( s1, s2, s3 : ARRAY OF CHAR);
    VAR
      numStr  : ARRAY [0..2] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( goodChans, 2, numStr);
    M2Strings.Concat(numStr, s1, msg);
    IF badChans > 0 THEN
      StrConv.CardinalToStr( badChans, 2, numStr);
      StrEdit2.Concat4( msg, ". ", numStr, s2, msg);
    END;
    IF Break2.BreakHasHappened THEN
      Break2.BreakHasHappened := FALSE;
      StrEdit.Append( msg, s3);
    END;
  END Erms;


BEGIN (* procedure Convert *)
  (* Check that Digitization setup was completed; restore the setup specs. *)
  IF NOT ( DTChannels.Restore()  AND
           DTPanSpecs.Restore()  AND
           DTimeCode.Restore()   AND
           DTConfig.Restore()
         )
  THEN
    Cleanup;
    RETURN;
  END;
  SavePMD.Install;
  PassError.PleaseWait1(
        "Adapting analyzed data files for use in smoothing and statistics");
  goodChans := 0;
  badChans := 0;
  Break2.BreakHasHappened := FALSE;
  needsScaleCheck := PosUtils.Present( DTConfig.COI.ForeignKind, "EDF1 AURA TWIN ");
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO      (* shorthand OCH *)
      IF OCH.inUse AND OCH.doAnalysis AND
         NOT Break2.BreakHasHappened AND
         DTPanSpecs.Get( chan, panSpec)
      THEN
        interval := panSpec.PSP.epochLength / SecondsPerMinute;
        DTChannels.GetChanTemp( chan, CTI);
        IF needsScaleCheck AND (CTI.calibScaleOriginal = 0.0) THEN
          PassError.MessageBox1(
"Sorry, you must run signal analysis or visual scoring immediately before creating SMD files");
          Cleanup;
          RETURN
        END; (* if *)
        SetRangeFactors;
        fileIn  := CTI.analFileName;           (* includes extension *)
        fileOut := CTI.smooFileName;           (* no extension yet *)
        StrEdit.Append( fileOut, NewExtension);
        dumErr := Drectory.DeleteFile( fileOut); (* delete if exists *)
        IF SmoConvert.DbaseToShort( fileIn, fileOut, interval, FieldRangeProc)
        THEN
          INC(goodChans);
        ELSE
          INC(badChans);
        END;
      END; (* if OCH.inUse *)
    END; (* with DTChannel.CHI.ChannelInfo *)
  END; (* for chan *)
  Erms( " files converted", " not converted", ". User interrupted");
  DiagLog.MoreLog;
  DiagLog.MsgEOL( msg);
  DiagLog.LessLog;
  IF NOT PassBegEnd.batchMode THEN
    Erms( " DBF file(s) (1 per channel) adapted for smoothing",
          " file(s) could not be converted",
          ". Conversion was interrupted by user keystrokes");
    PassError.MessageBox1( msg);
  END;
  Cleanup;
END Convert;

END PSCMain.
(* CRC = 27009;108 08 06 07 44 24 *)
