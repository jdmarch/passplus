MODULE PanModel;
(*
System:     PAN algorithm analysis
Last Edit:  November 8, 1987 8:27 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Purpose is to describe the distribution, through simulation,
  of the calculated location of the peak of a curve during PAN's
  derivative zero analysis.

Revision History:
  October 29-31, 1987 - beginning.
  November 5, 1987 - change output format; try parabola & no noise,
    for comparison to MCAD output.
    - don't give result when algorithm fails (don't use MaxError).
    - more points on curve.
  November 6, 1987 - fix bug in parabola - didn't use "amplitude".
    - make settings be input parameters, not constants.
  November 8, 1987 - fix bug; when extreme (worthless) values are so
    extreme as to cause overflow (in InterpolatePeak).
*)
IMPORT DebugPMD;
IMPORT MathLib0;
IMPORT RamFont;
IMPORT Parameter;
IMPORT InOut, SimpleTerm;
FROM Random IMPORT RandomReal;
FROM Random2 IMPORT RandomNormal;
FROM MathLib0 IMPORT cos, real, entier;
FROM RTSMain IMPORT InstallTermProc;  
FROM RamFont IMPORT GraphicsMode;
FROM SimpleTerm IMPORT KeyPressed, Read;
FROM RealConversions IMPORT RealToString;

VAR
  StartingAmplitude : REAL; (* in AD LSBs *)
  nAmps             : CARDINAL;
  StartingSampleFreq: REAL; (* this times wave Freq = sampleFreq. *)
  nFreqs            : CARDINAL;
  NoiseRMS          : REAL;(* noise size in AD LSB's *)
  DisplayWidth      : REAL;
  realCosine        : BOOLEAN;

CONST
  AmplitudeIncrease = 2.0;
  SampFreqIncrease = 2.0;
  FirstPoint = -3;           (* points to test for actual (noisy) peak. *)
  LastPoint  =  6;
  PI = 3.14159265358979323846;
VAR
  amplitude, sampleFreq, dt : REAL;
  ampIndex, freqIndex, tryCount : CARDINAL;
  nTries : CARDINAL;

PROCEDURE RealOut( s : ARRAY OF CHAR; num : REAL; nDec : CARDINAL);
  VAR
    temp : ARRAY [0..20] OF CHAR;
    ok   : BOOLEAN;
BEGIN (* procedure RealOut *)
  RealToString( num, nDec, 9, temp, ok);
  SimpleTerm.WriteLn;
  SimpleTerm.WriteString(s);
  SimpleTerm.WriteString(temp);
  InOut.WriteString(temp);
END RealOut; (* procedure  *)

PROCEDURE Message( s : ARRAY OF CHAR);
  (* to terminal, string preceded and followed by EOL *)
BEGIN (* procedure Message *)
  SimpleTerm.WriteLn;
  SimpleTerm.WriteString( s);
  SimpleTerm.WriteLn;
END Message; (* procedure  *)



PROCEDURE InterpolatedPeak( VAR result : REAL) : BOOLEAN;
  (* for one trial configuration, see how far off the estimated *)
  (* peak time is from the ideal one. *)

  PROCEDURE WaveFunction( t : REAL) : REAL;
    (* function must be symmetric about 0, concave downward, with *)
    (* maximum value of 1 (at t=0.0). *)
  BEGIN (* procedure WaveFunction *)
    IF realCosine THEN
      RETURN cos(t);
    ELSE
      RETURN 1.0 - 0.5*t*t;    (* parabolic approximation *)
    END ; (* if realCosine *)
  END WaveFunction; (* procedure  *)
  PROCEDURE NoiseFunction() : REAL;
    (* random noise to be added to each sample before truncating. *)
  BEGIN (* procedure NoiseFunction *)
    RETURN RandomNormal() * NoiseRMS;
  END NoiseFunction; (* procedure  *)

  VAR
    additionalAmplitude : REAL;
    t0 : REAL;
    iInterp : REAL;
    i, iMax  : INTEGER;
    y  : ARRAY [ FirstPoint..LastPoint] OF INTEGER;
    badData : ARRAY [ FirstPoint-1..LastPoint+1] OF BOOLEAN;
    sample, max : INTEGER;
    dy, dyp     : CARDINAL;
    ytemp       : REAL;
BEGIN (* procedure InterpolatedPeak *)
  badData[FirstPoint-1] := TRUE;
  badData[LastPoint+1] := TRUE;
  (* the following randomization factors are needed: *)
  (* exact amplitude (to randomize peak height relative to sample size), *)
  (* sample time relative to peak, *)
  (* noise on each sample. *)
  iMax := FirstPoint;
  max := MIN(INTEGER);
  additionalAmplitude := RandomReal();
  t0 := -dt * RandomReal();  (* -dt < t0 <= 0 *)
  FOR i := FirstPoint TO LastPoint  DO
    (* Note: in general, only i := -1 TO 1 is needed, but it is easier, *)
    (* though inefficient, to compute all y's for all iterations. *)
    ytemp := WaveFunction( t0 + real(i) * dt);
    IF ytemp > -1.0 THEN
      badData[i] := FALSE;
      sample := entier( ytemp*amplitude + additionalAmplitude +
                        NoiseFunction());
      y[i] := sample;
      IF sample >= max THEN
        max := sample;
        iMax := i;
      END ; (* if sample *)
    ELSE
      badData[i] := TRUE;
    END ; (* if ytemp *)
  END ; (* for i *)
  IF badData[iMax-1] OR badData[iMax+1] THEN
    (* if the peak was at one end or the other of the interval, *)
    (* we cannot do a 3-point interpolation. *)
    RETURN FALSE;
  ELSE
    dyp := max - y[iMax-1];  (* >=0 *)
    dy  := max - y[iMax+1];  (* >0  (actually is -dy ) *)
    (* Interpolate the time at which dy would be zero. Note that dyp is *)
    (* centered before iMax, and dy is centered after iMax. *)
    (* So when dyp = 0,  iInterp = iMax - .5  *)
    (*    when dy  = 0,  iInterp = iMax + .5  *)
    (*    when dy = dyp, iInterp = iMax       *)
    iInterp := real(iMax) - 0.5 + FLOAT(dyp) / FLOAT( dy + dyp);
    result := t0 + dt * iInterp;
    RETURN TRUE;
  END ; (* if NOT *)
END InterpolatedPeak; (* procedure  *)

MODULE Distribution;
  (* Assumptions: displayable limits of distribution are centered at zero. *)
  (* Each bin of the distribution gets one horizontal pixel in display. *)
  (* Each count in each bin gets one vertical pixel in display. *)
  (* Screen is dedicated to graphics mode while distribution accumulating. *)
  (* Afterwards, statistical summaries are crudely output to screen. *)
  (* Not re-entrant - uses static variables for accumulation.  *)
  FROM MathLib0 IMPORT sqrt, entier;
  IMPORT RealOut;
  FROM RamFont IMPORT
  	Xmax, Ymax, GraphicsMode, SetPoint;

  EXPORT
    InitializeDistribution, AccumulateDistribution, SummarizeDistribution,
    mean, sdev, skew, kurt, maxVal, minVal;
    
  CONST
    lastBin = Xmax DIV 2;
    firstBin = -lastBin;
  VAR
    n, sum, sum2, sum3, sum4 : REAL;
    maxVal, minVal, mean, sdev, var, skew, kurt, hold, hold2 : REAL;
    posLimit : REAL;         (* maximum positive value of distribution *)
    binCount : ARRAY [firstBin..lastBin] OF CARDINAL;
    bin : INTEGER;
    count : CARDINAL;

  PROCEDURE InitializeDistribution( width : REAL);
    (* limit is the width of the displayable part of the distribution. *)
  BEGIN (* procedure InitializeDistribution *)
    posLimit := width / 2.0;
    GraphicsMode( TRUE, TRUE);
    FOR bin := firstBin TO lastBin  DO
      binCount[bin] := 0;
    END ; (* for bin *)
    n := 0.0; sum := 0.0; sum2 := 0.0; sum3 := 0.0; sum4 := 0.0;
    minVal := 999.9E9;
    maxVal := -minVal;
  END InitializeDistribution; (* procedure  *)


  PROCEDURE AccumulateDistribution( x : REAL);
    (* sum "x" into the distribution, displaying it and computing *)
    (* the totals to be used in finding moments of the distribution. *)
  BEGIN (* procedure AccumulateDistribution *)
    n   := n + 1.0;
    IF x>maxVal THEN
      maxVal := x;
    END ; (* if x *)
    IF x<minVal THEN
      minVal := x;
    END ; (* if x *)
    sum := sum + x;
    hold := x*x;
    sum2 := sum2 + hold;
    hold := hold * x;
    sum3 := sum3 + hold;
    hold := hold * x;
    sum4 := sum4 + hold;
(*    RealOut("Error: ", x, 10); RETURN; (* ************ TESTING *)*)
    bin := entier( x * FLOAT(lastBin) / posLimit);
    IF bin > lastBin THEN
      bin := lastBin;
    ELSIF bin < firstBin THEN
      bin := firstBin;
    END ; (* if bin *)
    INC (binCount[bin]);
    count := binCount[bin];
    IF count <= Ymax THEN
      SetPoint( bin - firstBin, Ymax - count);
    END ; (* if count *)
  END AccumulateDistribution; (* procedure  *)

  PROCEDURE SummarizeDistribution();
    (* cancel the display, and output the moments of the distribution. *)
  BEGIN (* procedure SummarizeDistribution *)
    GraphicsMode( FALSE, TRUE);
    (* The following calculations may be subject to rounding errors, *)
    (* if the mean is not zero. ******** *)
    mean := sum /n;
    hold := sum * mean;
    var  := (sum2 - hold)/ (n-1.0);
    sdev := sqrt(var);
    hold := hold * mean;
    hold2 := 3.0 * sum2 * mean;
    skew := (sum3 - hold2 + 2.0 * hold) / (n * sdev * var);
    hold := hold * mean;
    hold2 := 2.0 * hold2 * mean;
    kurt := (sum4 - 4.0 * mean * sum3 + hold2 - 3.0 * hold) / (n*var*var) -
            3.0;
    RealOut( "N    : ", n,     0);
    RealOut( "Mean : ", mean, 5);
    RealOut( "Sdev : ", sdev, 5); 
    RealOut( "Min  : ", minVal, 5);
    RealOut( "Max  : ", maxVal, 5);
    RealOut( "Skew : ", skew, 5);
    RealOut( "Kurt : ", kurt, 5);
  END SummarizeDistribution; (* procedure  *)

END Distribution; (* module  *)

PROCEDURE GraphicsOff();
  (* termination procedure *)
BEGIN (* procedure GraphicsOff *)
  GraphicsMode( FALSE, TRUE);
END GraphicsOff; (* procedure  *)

VAR
  pause : BOOLEAN;
PROCEDURE WaitForKeyPressed();
  VAR
    dumBool : BOOLEAN;
    dumChar : CHAR;
BEGIN (* procedure WaitForKeyPressed *)
  IF NOT pause THEN
    RETURN;
  END ; (* if NOT *)
  dumBool := KeyPressed();
  Read( dumChar);
END WaitForKeyPressed; (* procedure  *)
VAR
  result : REAL;
BEGIN (* module *) 
  Message("The first 2 parameters change the nature of the analysis:");
  Parameter.Real(    "Noise Width (RMS/LSBs) : ", NoiseRMS);
  Parameter.YesNo(   "Use actual cosine wave?  ", realCosine);

  Message("The next 5 parameters determine what waves to analyze how much:");
  Parameter.Real(    "Starting Amp (LSBs)    : ", StartingAmplitude);
  Parameter.Cardinal("Number of Amps         : ", nAmps);
  Parameter.Real(    "Starting Samp/WaveFreq : ", StartingSampleFreq);
  Parameter.Cardinal("Number of Frequencies  : ", nFreqs);
  Parameter.Cardinal("N random tries / setup : ", nTries);

  Message("The final 3 parameters determine the type of output:");
  Parameter.Real(    "Display Width (radians): ", DisplayWidth);
  Parameter.YesNo(   "Pause between displays?  ", pause);
  Parameter.OutputFile("Output summary file  : ","OUT");
  SimpleTerm.WriteLn;

  (* Crucial info to output file: *)
  IF realCosine THEN
    InOut.WriteString("Cosine wave, noise RMS (LSB) = ");
  ELSE
    InOut.WriteString("Parabola approximation, noise RMS (LSB) = ");
  END ; (* if realCosine *)
  RealOut("Noise: ", NoiseRMS, 5);
  InOut.WriteLn;

  InOut.WriteString(
  "    n      mean     sdev      min      max     skew     kurt      amp     sf/wf   k(rad)"
  );
  InOut.WriteLn;

  InstallTermProc( GraphicsOff);
  amplitude := StartingAmplitude / AmplitudeIncrease;

  FOR ampIndex := 1 TO nAmps DO
    amplitude := amplitude * AmplitudeIncrease;
    sampleFreq := StartingSampleFreq / SampFreqIncrease;
    FOR freqIndex := 1 TO nFreqs DO
      LOOP
        sampleFreq := sampleFreq * SampFreqIncrease;
        dt := 2.0 * PI / sampleFreq; (* units = radians *)
        InitializeDistribution( DisplayWidth );
        FOR tryCount := 1 TO nTries  DO
          IF InterpolatedPeak(result) THEN
            AccumulateDistribution(result);
          ELSE
            EXIT;            (* exceeded limits of algorithm. *)
          END ; (* if InterpolatedPeak *)
        END ; (* for tryCount *)
        WaitForKeyPressed;
        SummarizeDistribution;
        RealOut("Peak Amplitude (LSB)  : ", amplitude, 0);
        RealOut("SampFreq/WavFreq      : ", sampleFreq, 0);
        RealOut("k (radians)           : ", PI/sampleFreq, 5);
        InOut.WriteLn;
        SimpleTerm.WriteLn;
        WaitForKeyPressed;
        EXIT;
      END ; (* loop  *)
    END ; (* for freqIndex *)
  END ; (* for ampIndex *)
InOut.CloseOutput;
END  PanModel. (* module *)

