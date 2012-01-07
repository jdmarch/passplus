MODULE Spec1;
(*
Copyright (c) Delta Software, 1993, all rights reserved.
System:     Milton Roy spectrophotometer control software
Last Edit:  September 16, 1993 6:22 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 

  For use in Danny Kohl's laboratory, Washington University Biology Dept.

  Drives a Milton Roy Spectronic 301 spectrophotometer via serial port.
  Records results on screen graph in real time, and in a text file
  for further analysis (by importing into a spreadsheet or database).

  Basic operation:

    (All time intervals, wavelengths, and other parameters are specifiable
    by the user during startup. They are given specific values in this
    discussion only for illustration.)

    Measure absorbance at wavelength lambdaLo (deoxygenated) for dwell
    interval (e.g. 30 sec) minus initial settling time (e.g. 10 sec), then
    at wavelength lambdaHi (oxygenated) for the same duration. 
    
    Use the difference in absorbance to compute [O2] (concentration, nM),
    and graph this. Alternate repeatedly between these two wavelengths, 
    computing [O2] once for each pair of absorbance measurements.

    Immediately after the first [O2] computation, and thereafter every
    Met interval (e.g. 10 minutes), measure the "Met Shoulder Absorbance"
    at LambdaMet, and its baseline at LambdaBase wavelengths (each for 
    the same dwell minus settling interval). Graph this difference too,
    on the same graph (at a different scale, of course).

    Also write these measurements and computations to a text file, one
    line per [O2] computation (with period met information to the right
    of the O2 data).

    The program can be run by simply typing its name at the DOS command
    line. It then asks the user for each of the variable parameters, in
    order. Alternatively, the first few parameters can be placed (in
    order) on the DOS command line after the program name, and then the
    user will only be asked to enter the remaining parameters. Thus the
    program will normally be run from a batch file which contains the first
    (less changeable) parameters so that the user never has to enter them.

 For more details, see document SPEC1.TXT.


Revision History:
  August 29, 1993 - pseudocode version after meeting with Danny.
  August 30-31, 1993 - initial M2 code with simulated serial port access.
  September 1, 1993 - Make met timing precise, add second met measurement
    and use its difference, make lambdas and KD specifiable, make colors
    specifiable.
  September 2, 1993 - Fix dwell timing to allow for extra met wavelength.
  September 4, 1993 - Do median computation during the pause after wavelength
    change. Allow retries if meter initialization fails. Add grid lines.
    Add crude randomized simulation mode for testing. 
  September 6, 1993 - add serial port access.
  September 7, 1993 - Speed up simulation by x10. Implement left/right keys
    to change time displayed, and Q key to show quartiles of each measure.
    Retry serial port if error.
  September 8, 1993 - tidy up appearance of param input and graphs. Permit
    program to continue after repeated serial errors after asking user.
    Include sample counts in output file. Enlarge program description.
  September 9, 1993 - use Control-R for SND command, ok per Larry Locke at
    Milton Roy. However he says Control-U and Control-X are mysterious,
    so don't use.
  September 10, 1993 - now make it work with the machine! Control-X is in
    fact essential (see proc ClearAllResponses). Also, the GOTO command
    needs 1-3 seconds before it returns an "OK". Other than that, looks
    good! 
  September 11, 1993 - Change KD to KPrime. Add dynamic vertical scaling.
    Make shift size = graph width /3 rather than asking.
    Make default file extension of .DAT.
    Allow retries on write timeout (can happen if cable removed).
    2-second minimum settling time. Only permit keystrokes when settling,
    so rewrite heading (prompt) every dwell interval.
    Restore cursor (removed by OsInterface init code).
  September 13, 1993 - spec on [O2] range was wrong, must be much higher.
    Make it go from about KD/600 to KD * 50.
    Add time and delta A sample to output file.
    Change Y scale factor to 1.5 (was 2.0).
  September 16, 1993 - use tab as delimiter in output file, and make some
    output fields (time, Y, O2) have non-default number of decimal places.
*)
IMPORT InitLogitech, Break2;
IMPORT SYSTEM, Delay, ErrorCode, RTSMain, Random, Terminal, TimeDate;
IMPORT EnvironUtils, FileIO, KbdInput, Key, M2Strings, Numbers,
  PosUtils, SmartScreen, StrConv, StrEdit, StringIO, VStorage;
IMPORT ArrayPtrs, DiagLog, Environ2, KeyProcess, Numbers2, OsInterface,
  Parameter, PassError, Serial, VGAGraphics, XYGraphs;

TYPE
  STRING = ARRAY [0..30] OF CHAR;      (* in and out of instrument *)
  DispPtr = ArrayPtrs.CardArrayPtr;
  GraphModeType = (O2andMet, O2Quartiles, MetQuartiles);


CONST
  (* Number of times (per command or part of command) to try to get the
     spectrophotometer to respond over the serial port before stopping and
     complaining to the user. *)
  SerialAttempts = 10;

  OutputNumWidth   = 7;    (* format of numbers in output file *)
  OutputNumDecimal = 3;

  (* Provide a few constraints on user parameter entry: *)
  NDescriptionLines = 4;  (* # lines for user input to describe experiment *)
  MaxRunHours = 24;
  MinDwellSec = 5;
  MaxDwellSec = 120;

  (* In each met cycle, there are 2 dwell intervals which are not part of
     the normal [O2] computation. These are the dwells for the 2 met
     wavelengths. This should only be changed when the structure of the
     program is changed so that proc Measure is called more or fewer times:
  *)
  NExtraDwells = 2;          

  (* constants to determine maximum number samples per dwell: *)
  InstrumentBitRate = 1200;       (* fixed for Spect 301 *)
  BitsPerChar = 10;
  InstrumentCharRate = InstrumentBitRate DIV BitsPerChar;  (* 120 *)
  MinCharsPerSample = 13;          (* SND/1.234/OK/ *)
  MaxSampleRate = (InstrumentCharRate+MinCharsPerSample DIV 2) DIV 
                  MinCharsPerSample;                       (* 12 *)
  MaxSamplesPerDwell = MaxSampleRate * MaxDwellSec; (* c 1440 now *)

  (* DOS return codes *)
  NormalFinish = 0;
  NeverStarted = 1;
  FailedInAction = 2;

  (* Multiplying by this, converts individual absorbances to INTEGER.
     The maximum input value is 2.5, so fits fine. *)
  SampleMult = 10000.0;  

  (* How are the display arrays scaled? *)
  LargestO2OverKPrime = 50.0;
  LargestMetDif = 4.0;

  DisplayDataMax = 32768.0;    (* Don't change: reflects XYGraphs design *)

VAR
  (* program params; see descriptions in ReadParams: *)
  vgaMode : CARDINAL;
  background, colorGrid, colorO2, colorMet : CARDINAL;
  serialPort : CARDINAL;
  KPrime : REAL;
  lambdaLo, lambdaHi, lambdaMet, lambdaBase : CARDINAL;
  largestO2     : REAL;        (* proportional to KPrime. *)
  O2DisplayMult : REAL;        (* inversely proportional to largestO2. *)
  MetDisplayMult: REAL;        (* inversely proportional to LargestMetDif. *)
  dwellIntSec : CARDINAL;
  dwellIntMSec: CARDINAL;    (* adjusted dwell interval in millisec *)
  pairTimeMinutes : REAL;    (* exact time of 2 adjusted dwell intervals. *)
  metIntMinutes : CARDINAL;
  ignoreSec      : CARDINAL;
  ignoreTimeMSec : CARDINAL;
  sampleTimeMSec : CARDINAL;
  O2graphMax     : REAL;     (* max nM displayed on [O2] graph; can vary *)
  metGraphMax    : REAL;     (* max A displayed on Met Dif graph; can vary. *)
  xSizeHours     : REAL;   (* graph width in hours. *)
  xShiftHours    : REAL;   (* after conversion from minutes. *)
  deltaRed, deltaOxy : REAL;
  outHandle : CARDINAL;      (* handle of output file. *)
  description : ARRAY [1..NDescriptionLines], [0..79] OF CHAR;

  rowsPerMet : CARDINAL;         (* number of O2 points per Met point. *)
  meterStatus : (meterError, meterInit, meterRunning);
  simulate : BOOLEAN;            (* to simulate meter for testing pgm. *)
  simulationLambda : CARDINAL;

VAR
  (* Data arrays just store the pixel value for display. After output to *)
  (* file, we no longer need the computed O2 and absorbance values. *)
  (* For each measure, there is one array for central value, and one for *)
  (* 1st and last quartile values. *)
  maxNumO2 : CARDINAL;
  O2dispP, O2disp25P, O2disp75P   : DispPtr;
  O2row : CARDINAL;

  maxNumMets : CARDINAL;
  metDispP, metDisp25P, metDisp75P   : DispPtr;
  metRow : CARDINAL;


(* -------------------------
    Get program parameters.
   -------------------------
*)

PROCEDURE GetCard( str : ARRAY OF CHAR; VAR nn : CARDINAL; min, max : CARDINAL);
BEGIN (* procedure GetCard *)
  Parameter.CardBetween( str, nn, min, max);
  CheckParamBreak;
END GetCard; (* procedure *)


PROCEDURE GetReal( str : ARRAY OF CHAR; VAR nn : REAL; min, max : REAL);
BEGIN (* procedure GetReal *)
  Parameter.RealBetween( str, nn, min, max);
  CheckParamBreak;
END GetReal; (* procedure *)


PROCEDURE ReadParms;
  VAR
    filename : ARRAY [0..100] OF CHAR;
    xShiftMinCard : CARDINAL;
    i : CARDINAL;
BEGIN (* procedure ReadParms *)
  outHandle := 0;
  SmartScreen.SetCursorHeight(2);
  WriteEOLTerm( 
"   ÚÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄ¿");
  WriteEOLTerm( 
"   ³  Spectronic 301 control program version 1.0. Copyright (c) 1993.  ³");
  WriteEOLTerm( 
"   ³        Delta Software (314) 863-1759. All rights reserved.        ³");
  WriteEOLTerm( 

"   ³    Licensed to Danny Kohl's laboratory, Washington University.    ³");
(*  WriteEOLTerm( *)
(*"   ³           Press the Control-C key to quit during setup.           ³");*)
  WriteEOLTerm( 
"   ÀÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÄÙ");

  (* -------------------------------------------------------------------- *)
  TermEOL;
  GetCard( "Serial port number (1-4)    : ", serialPort, 1, 4);
  WriteTermEOL( 
  "Enter decimal mode number for your Super-VGA graphics, 800x600, 16 color.");
  REPEAT
    GetCard( 
      "If unknown, try 106 and 41, then 22, 83, 84, 88, 91, 98, 112, 121 : ",
      vgaMode, 22, 127);
  UNTIL VGAGraphics.SetModeNumber( CHR(vgaMode));

  (* -------------------------------------------------------------------- *)
  GetCard( "Background color    (0-15) : ", background, 0, 15);
  GetCard( "Color of gridlines  (0-15) : ", colorGrid, 0, 15);
  GetCard( "Color of [O2] graph (0-15) : ", colorO2, 0, 15);
  GetCard( "Color of Met  graph (0-15) : ", colorMet, 0, 15);

  (* -------------------------------------------------------------------- *)
  GetReal( "K' (1.0 to 10000.0)          : ", KPrime, 1.0, 10000.0);
  GetCard( "LambdaLo (deox) (325-900 nm) : ", lambdaLo, 325, 900);
  GetCard( "LambdaHi (ox)   (325-900 nm) : ", lambdaHi, 325, 900);
  GetCard( "LambdaMet       (325-900 nm) : ", lambdaMet, 325, 900);
  GetCard( "LambdaMetBase   (325-900 nm) : ", lambdaBase, 325,900);

  largestO2 := LargestO2OverKPrime * KPrime;
  O2DisplayMult  := DisplayDataMax / largestO2; (* scales nM to display. *)
  MetDisplayMult := DisplayDataMax / LargestMetDif; (* scales A to display *)


  (* -------------------------------------------------------------------- *)
  GetCard( "Approx dwell interval (seconds): ",
                         dwellIntSec, MinDwellSec, MaxDwellSec);

  GetCard( "Met shoulder interval (minutes): ", metIntMinutes,
                                     (dwellIntSec * 3 + 59) DIV 60, 60);
  (* Compute the closest (rounding to nearest integer) number of O2 rows 
    per Met, taking into consideration the number of extra dwell intervals
    which are not used for O2 row computation. (Originally this was 1 when
    there was 1 met dwell per met cycle. Now it is 2, because there are 2
    met dwells per met cycle (at lambdaMet and lambdaBase).
    The "-1" is for rounding:
  *)
  rowsPerMet := (metIntMinutes * 60 - (NExtraDwells-1) * dwellIntSec) DIV
                (2 * dwellIntSec);

  (* Then compute the exact dwell duration in millisec to keep the  *)
  (* met interval exact (typically within 1 part in 10^5, overall): *)
  dwellIntMSec := 
    Numbers2.MulDiv( metIntMinutes,  60 * 1000, 2 * rowsPerMet + NExtraDwells);
  pairTimeMinutes := FLOAT(dwellIntMSec) * (2.0 / 60.0 / 1000.0);

  GetCard( "Settle time in dwell (seconds) : ", ignoreSec, 
                         2, dwellIntMSec DIV 1200 );
  ignoreTimeMSec := ignoreSec * 1000;
  sampleTimeMSec := dwellIntMSec - ignoreTimeMSec;

  (* -------------------------------------------------------------------- *)
  GetReal( "[O2] graph starting height (nM)  : ",O2graphMax, 5.0, largestO2);
  GetReal( "Delta Met graph height (.1-.3 A) : ",metGraphMax, 0.1,0.3);
  GetReal( "Graph width (hours)              : ", xSizeHours, 
                          FLOAT(2*metIntMinutes)/60.0, 20.0);

(*  GetReal( "Approx graph shift (hours)       : ",*)
(*                         xShiftHours, xSizeHours / 10.0, xSizeHours);*)
  xShiftHours := xSizeHours / 3.0;
  (* ensure that this is a multiple of met shoulder interval, so that *)
  (* met graphs can always be aligned correctly at start of screen. *)
  (* xShiftMinCard is guaranteed greater than 2*metIntMinutes, so it's ok. *)
  xShiftMinCard := TRUNC( xShiftHours * 60.0 + 0.5);
  DEC( xShiftMinCard, xShiftMinCard MOD metIntMinutes);
  xShiftHours := FLOAT( xShiftMinCard) / 60.0;

  (* -------------------------------------------------------------------- *)
  REPEAT
    GetReal( "deltaRed (-2.0 to 0.0)             : ",deltaRed,-2.0,0.0);
    GetReal( "deltaOxy (0.0 to 2.0)              : ",deltaOxy, 0.0,2.0);
  UNTIL deltaRed < deltaOxy;

  REPEAT
    Parameter.String( "Output file (default extension is .DAT) : ", filename);
    CheckParamBreak;
    Environ2.DefaultExtension( filename, "DAT");
  UNTIL OpenOutputFile( filename);

  WriteTermEOL( 
"Describe this experiment (up to 4 lines). Press ENTER key after each line:");
  FOR i := 1 TO NDescriptionLines DO
    description[i] := "";
  END;
  FOR i := 1 TO NDescriptionLines DO
    ReadTerm( description[i]);
    CheckParamBreak;
    IF PosUtils.IsBlank( description[i]) THEN RETURN; END;
  END;
END ReadParms; (* procedure *)



(* 
   -----------------------------------------------
        Procedures which write to output file
   -----------------------------------------------
*)

PROCEDURE OpenOutputFile( filename : ARRAY OF CHAR) : BOOLEAN;
BEGIN (* procedure OpenOutputFile *)
  IF FileIO.FileExists( filename) THEN
    IF FileIO.OpenFile( outHandle, filename) = StringIO.NoError THEN
      FileIO.SetFilePtr( outHandle, FileIO.FromEnd, 0L);
      RETURN TRUE;
    END; (* if FileIO.OpenFile *)
  ELSE
    IF FileIO.CreateFile( outHandle, filename) = StringIO.NoError THEN
      RETURN TRUE;
    END; (* if FileIO.CreateFile *)
  END; (* if FileIO.FileExists *)
  Beep;
  WriteEOLTerm("  ***** Invalid filename or disk error ***** ");
  TermEOL;
  RETURN FALSE;
END OpenOutputFile; (* procedure *)


PROCEDURE SaveOutputFile;
BEGIN (* procedure SaveOutputFile *)
  IF outHandle # 0 THEN
    FileIO.UpdateDisk( outHandle);
  END; (* if outHandle *)
END SaveOutputFile; (* procedure *)



PROCEDURE WriteString( str : ARRAY OF CHAR);
BEGIN StringIO.WriteStr( outHandle,  str);
END WriteString;


PROCEDURE WriteStringTab( str : ARRAY OF CHAR);
  VAR
    str2 : ARRAY [0..40] OF CHAR;
BEGIN (* procedure WriteStringTab *)
  M2Strings.Assign( str, str2);
  StrEdit.Append( str2, 11C);
  StringIO.WriteStr( outHandle,  str2);
END WriteStringTab; (* procedure *)


PROCEDURE WriteLn;
BEGIN StringIO.WriteEol( outHandle, "");
END WriteLn;


PROCEDURE WriteStrLn( str : ARRAY OF CHAR);
BEGIN WriteString( str); WriteLn;
END WriteStrLn;


PROCEDURE WriteCard( n : CARDINAL);
  VAR
    numstr : ARRAY [0..5] OF CHAR;
BEGIN
  StrConv.CardinalToStr( n, 5, numstr);
  WriteStringTab( numstr);
END WriteCard;


PROCEDURE WriteSCardLn( str : ARRAY OF CHAR; n : CARDINAL);
BEGIN
  WriteStringTab( str);
  WriteCard( n);
  WriteLn;
END WriteSCardLn;


PROCEDURE WriteRealNDec( x : REAL; ndec : CARDINAL);
  (* allows specification of (max) number of decimal places *)
  VAR
    numstr : STRING;
BEGIN
  Numbers2.RealToStr( x, ndec, OutputNumWidth, TRUE, numstr);
  WriteStringTab( numstr);
END WriteRealNDec; (* procedure *)


PROCEDURE WriteReal( x : REAL);
  (* uses defalt n of decimal places. *)
BEGIN
  WriteRealNDec( x, OutputNumDecimal);
END WriteReal;


PROCEDURE WriteSRealLn( str : ARRAY OF CHAR; x : REAL);
BEGIN
  WriteStringTab( str);
  WriteReal( x);
  WriteLn;
END WriteSRealLn;



PROCEDURE WriteDateTime;
  CONST
    LastColon = 8;           (* location of hundredths colon in time *)
  VAR
    month, day, year, hr, min, sec, hun : CARDINAL;
    weekday : ARRAY [0..9] OF CHAR;
    date    : ARRAY [0..8] OF CHAR;
    time    : ARRAY [0..12] OF CHAR;
BEGIN (* procedure WriteDateTime *)
  EnvironUtils.GetDate( month, day, year, weekday, date );
  EnvironUtils.GetTime( hr, min, sec, hun, time );
  (* remove the hundredths of secs *)
  M2Strings.Delete( time, LastColon, 3 );
  StrEdit.Append( time, "m" );         (* what PMI left out *)
  WriteString( "     " );
  WriteString( weekday);
  WriteString(  ", ");
  WriteString(  date);
  WriteString(  ", ");
  WriteStrLn(  time);
END WriteDateTime; (* procedure *)


PROCEDURE InitOutputFile;
  VAR
    i : CARDINAL;
BEGIN (* procedure InitOutputFile *)
  WriteLn;                   (* just in case appending to existing file *)
  WriteStrLn( "O2 concentration results at Kohl lab, Washington University.");
  WriteDateTime;
  FOR i := 1 TO NDescriptionLines DO
    (* Deliberately write any blank lines so lines per heading is constant. *)
    WriteStrLn( description[i]);
  END; (* for i *)
  WriteLn;
  WriteSRealLn( "K'                     = ", KPrime);
  WriteSCardLn( "LambdaLo (deox)        =",  lambdaLo);
  WriteSCardLn( "LambdaHi (ox)          =",  lambdaHi);
  WriteSCardLn( "LambdaMet              =",  lambdaMet);
  WriteSCardLn( "LambdaMetBase          =",  lambdaBase);
  WriteSRealLn( "Dwell interval (secs)  = ", FLOAT(dwellIntMSec) /1000.0);
  WriteSCardLn( "Met interval (min)     =",  metIntMinutes);
  WriteSCardLn( "Settling interval(sec) =",  ignoreSec);
  WriteSRealLn( "deltaRed               = ", deltaRed);
  WriteSRealLn( "deltaOxy               = ", deltaOxy);
  WriteLn;

  (* Headings for columns of numbers: *)
  (* Each label should be OutputNumWidth characters wide. *)
  WriteStringTab( " T(Min)");
  WriteStringTab( "  AbsLo"); 
  WriteStringTab( "  AbsHi"); 
  WriteStringTab( "DelASam");
  WriteStringTab( " MinN");
  WriteStringTab( "   Y   ");
  WriteStringTab( "  [O2] ");
  WriteStringTab( " AbsMet");
  WriteStringTab( "MetBase");
  WriteStringTab( "DeltMet");
  WriteLn;
END InitOutputFile; (* procedure *)


(* 
   -----------------------------------------------
     Terminal and Error Procedures
   -----------------------------------------------
*)
PROCEDURE CheckParamBreak;
  (* If break or control-c has been pressed end the program (during init). *)
  (* This procedure is necessary because Logitech's break handler is flaky *)
  (* when used together with DebugPMD module. *)
BEGIN (* procedure CheckParamBreak *)
(*  IF FALSE THEN                      (* only use w/o PMD *)  *)
  IF Break2.BreakHasHappened THEN (* only use w/PMD. *)
    TermEOL;
    ErrorCode.SetErrorCode( NeverStarted);
    ErrorCode.ExitToOS;
  END;
END CheckParamBreak; (* procedure *)


PROCEDURE TermEOL;
BEGIN Terminal.WriteLn;
END TermEOL;

PROCEDURE WriteTerm( str : ARRAY OF CHAR);
BEGIN Terminal.WriteString( str);
END WriteTerm;

PROCEDURE WriteEOLTerm( str : ARRAY OF CHAR);
BEGIN TermEOL; WriteTerm( str);
END WriteEOLTerm;

PROCEDURE WriteTermEOL( str : ARRAY OF CHAR);
BEGIN WriteTerm( str); TermEOL;
END WriteTermEOL;

PROCEDURE ReadTerm( VAR str : ARRAY OF CHAR);
BEGIN Terminal.ReadString( str); TermEOL;
END ReadTerm;


PROCEDURE Beep;
BEGIN PassError.Beep;
END Beep;



PROCEDURE OptionalTermination( command, response : ARRAY OF CHAR);
  (* Called to offer the user the chance to exit the program or
     continue. If "command" is not blank, then it and "response" will
     be used to construct an error message for instrument failure.
     This routine is typically called after the calling routine has 
     already tried to resend "command" repeatedly. 
     It is also used to confirm the user's termination request.
   *)
   VAR
    errorCode : CARDINAL;
    ch : CHAR;
BEGIN (* procedure OptionalTermination *)
  SaveOutputFile;
  XYGraphs.XYEndGraphicsMode;          (* no effect if not graphics. *)
  IF NOT PosUtils.IsBlank(command) THEN
    Beep;Beep;
    WriteEOLTerm( "***** Command to spectrophotometer was unsuccessful:  "); 
    WriteTerm( command);
    WriteEOLTerm( "It responded: ");
    WriteTermEOL( response);
    WriteTermEOL( "Please check cables and spectrophotometer.");
    errorCode := FailedInAction;
  ELSE
    errorCode := NormalFinish;
  END; (* if NOT *)

  (* show msg, wait for keystroke. If escape, terminate, otherwise continue. *)
  (* clear keyboard buffer to avoid inadvertent startup: *)
  WHILE Terminal.KeyPressed() DO Terminal.Read( ch); END;
  WriteTerm( 
      "Press Escape key to end program or any other key to continue.");
  Terminal.Read(ch);
  IF ch = CHR(Key.Escape) THEN
    WriteTermEOL("... Ending.");
    TermEOL;
    ErrorCode.SetErrorCode(errorCode);
    ErrorCode.ExitToOS;
  END;
  WriteTermEOL("... Continuing.");
  IF meterStatus = meterRunning THEN
    XYGraphs.XYBeginGraphicsMode;
    DrawEntireGraph;
  ELSIF errorCode # NormalFinish THEN
    (* we want to restart init, not simply continue. *)
    meterStatus := meterError;
  END;
END OptionalTermination; (* procedure *)



PROCEDURE CheckKeyboard( acceptCommand : BOOLEAN);
  (* If Escape was pressed, terminate program (after user confirms). *)
  (* Otherwise, only accept a command if we are idle. *)
  CONST
    KeyQ = ORD("Q");
    Keyq = ORD("q");
  VAR
    keynum : CARDINAL;
BEGIN (* procedure CheckKeyboard *)
  IF KeyProcess.KeyStruck() THEN
    keynum := KbdInput.KeyHit( KbdInput.AnyKeyNum);
    IF keynum = Key.Escape THEN
      OptionalTermination( "", "");
    ELSIF NOT acceptCommand THEN
      Beep;
    ELSE
      CASE keynum OF
          KeyQ, Keyq :
            (* cycle among the possible values of graphmode. *)
            graphMode := VAL(GraphModeType, 
                                       ( ORD(graphMode)          + 1) MOD 
                                       ( ORD(MAX(GraphModeType)) + 1)
                             );
            DrawEntireGraph;
        | Key.Left :
            ShiftGraphBy( -xShiftHours);

        | Key.Right :
            ShiftGraphBy( xShiftHours);
        | Key.Up :
            ScaleRange( 1.5);
        | Key.Down :
            ScaleRange( 1.0/1.5);
        ELSE;
      END; (* case keynum *)
    END; (* if keynum *)
  END;
END CheckKeyboard; (* procedure *)


(* 
   -----------------------------------------------
     Procedures which keep track of elapsed time 
   -----------------------------------------------
*)
VAR
  (* Timing control variables. *)
  baseMinutes : CARDINAL;    (* increases by 24 hrs * 60 minutes at midnight *)
  prevDay     : CARDINAL;    (* what was the day on the prev time call? *)
  nextTime    : LONGINT; (* when is next time (mSec) to switch wavelength? *)


PROCEDURE InitTime;
  (* Call before using GetTimeNow. Sets initial value of nextTime. *)
  VAR
    timeNow : TimeDate.Time;
BEGIN (* procedure InitTime *)
  TimeDate.GetTime( timeNow);
  baseMinutes := 0;
  prevDay     := timeNow.day;
  nextTime := GetTimeNow();
END InitTime; (* procedure *)


PROCEDURE GetTimeNow() : LONGINT;
  (* returns the number of milliseconds since 00:00 on first day of run. *)
  CONST
    MillisecPerMinute = 60L * 1000L;
    MinutePerDay = 24 * 60;
  VAR
    timeNow : TimeDate.Time;
    result  : LONGINT;
BEGIN (* procedure GetTimeNow *)
  TimeDate.GetTime( timeNow);
  IF timeNow.day # prevDay THEN
    INC( baseMinutes, MinutePerDay);
    prevDay := timeNow.day;
  END; (* if timeNow.day *)
  result := VAL(LONGINT, baseMinutes + timeNow.minute) * MillisecPerMinute + 
            VAL(LONGINT, timeNow.millisec);
  RETURN result;
END GetTimeNow; (* procedure *)


PROCEDURE NextTimeReached() : BOOLEAN;
BEGIN RETURN GetTimeNow() >= nextTime;
END NextTimeReached;

PROCEDURE IncreaseNextTime( mSec : CARDINAL);
  (* specify # mSec since last "next time" reached, until next one.*)
  (* when simulating, run at 10x real time. *)
BEGIN 
  IF simulate THEN
    mSec := (mSec + 5) DIV 10;
  END;
  INC( nextTime, mSec);
END IncreaseNextTime;


(* 
   -----------------------------------------------
     Graphic Procedures
   -----------------------------------------------
*)
VAR
  (* Graph descriptions. *)
  xTickIntHours : REAL;    (* hours between tick marks *)
  O2IntHours : REAL;       (* hours between [O2] estimates. *)
  metIntHours  : REAL;     (* hours between met readings. *)
  trueXStart : REAL;   (* time (hours) of start of graph if not backed up. *)
  xStartNow  : REAL;   (* actual time (hours) of start of graph now. *)
  rowForNextShift: CARDINAL; (* graph will shift when O2row reaches this. *)
  rowsPerShift   : CARDINAL; (* amount to increment rowForNextShift by. *)
  graphMode      : GraphModeType;
  graphIsCurrent : BOOLEAN;


PROCEDURE AllocGraphMem;
  VAR
    size : CARDINAL;
BEGIN (* procedure AllocGraphMem *)
  maxNumMets   := MaxRunHours * 60 DIV metIntMinutes + 1;
  maxNumO2 := maxNumMets  * rowsPerMet;

  size := maxNumO2 * SYSTEM.SIZE(CARDINAL);
  VStorage.DosAlloc( O2dispP, size);
  VStorage.DosAlloc( O2disp25P, size);
  VStorage.DosAlloc( O2disp75P, size);

  size := maxNumMets * SYSTEM.SIZE(CARDINAL);
  VStorage.DosAlloc( metDispP, size);
  VStorage.DosAlloc( metDisp25P, size);
  VStorage.DosAlloc( metDisp75P, size);

  O2row := 0;                (* will begin at 1 after incrementing. *)
  metRow := 0;

END AllocGraphMem; (* procedure *)


PROCEDURE InitGraph;
BEGIN (* procedure InitGraph *)
  AllocGraphMem;
  IF xSizeHours > 10.0 THEN
    xTickIntHours := 1.0;
  ELSIF xSizeHours > 4.0 THEN
    xTickIntHours := 0.5;
  ELSIF xSizeHours > 1.0 THEN
    xTickIntHours := 0.1;
  ELSE
    xTickIntHours := 0.05;
  END; (* if xSizeHours *)

  (* To keep the graph accurate over a long time, we compute the average *)
  (* interval between O2 points, including the intervening Met points. *)
  (* Thus O2IntHours is not the exact interval between individual points. *)

  metIntHours := FLOAT(metIntMinutes) / 60.0;
  O2IntHours  := metIntHours / FLOAT( rowsPerMet);
  rowForNextShift := TRUNC( xSizeHours  / O2IntHours );
  rowsPerShift    := TRUNC( xShiftHours / O2IntHours);

  XYGraphs.XYSetNumberWindows(1, 0);
  VGAGraphics.SetBackground( CHR(background));
  XYGraphs.XYDescribeGrid( 0, colorGrid, colorGrid);
  RTSMain.InstallTermProc( XYGraphs.XYEndGraphicsMode);
  XYGraphs.XYBeginGraphicsMode;
  XYGraphs.XYSetYNumericFormat( 5, XYGraphs.VeryMany);

  trueXStart := 0.0;
  xStartNow  := 0.0;
  graphIsCurrent := TRUE;
  graphMode  := O2andMet;
  DrawEntireGraph;
END InitGraph; (* procedure *)


PROCEDURE DisplayPrompt( str : ARRAY OF CHAR);
  VAR
    topLabel: ARRAY [0..100] OF CHAR;
BEGIN (* procedure DisplayPrompt *)
  CASE graphMode OF
      O2andMet : 
        topLabel := "[O2] and ëMet";
    | O2Quartiles :
        topLabel := "[O2]";
    | MetQuartiles:
        topLabel := "ëMet";
  END; (* case graphMode *)
  StrEdit.Append( topLabel, str);
  XYGraphs.XYDrawLabel(0, topLabel, "   ");
END DisplayPrompt; (* procedure *)


PROCEDURE DisplayUserPrompt;
  CONST UserPrompt = 
". Escape = exit.  Left/right = shift back/forth. Up/down = scale. Q = quartiles. ";
BEGIN (* procedure DisplayUserPrompt *)
  DisplayPrompt( UserPrompt);
END DisplayUserPrompt; (* procedure *)


PROCEDURE DisplayWaitPrompt;
  CONST WaitPrompt = 
". Escape = exit.                       Please wait. Collecting data...           ";
BEGIN (* procedure DisplayUserWaitPrompt *)
  DisplayPrompt( WaitPrompt);
END DisplayWaitPrompt; (* procedure *)


PROCEDURE NormalColor;
BEGIN (* procedure NormalColor *)
  XYGraphs.XYSetColor( 15-background);
END NormalColor; (* procedure *)



PROCEDURE DrawEntireGraph;
  VAR
    graphHeight : REAL;
BEGIN (* procedure DrawEntireGraph *)
  XYGraphs.XYSetDrawXRange( xStartNow, xStartNow + xSizeHours, xTickIntHours);
  XYGraphs.XYClearWindow( 0);
  NormalColor;
  XYGraphs.XYDrawAxes( 0);
  XYGraphs.XYDrawXLegend;
  IF graphMode = MetQuartiles THEN
    graphHeight := metGraphMax;
  ELSE
    graphHeight := O2graphMax;
  END; (* if graphMode *)

  DisplayUserPrompt;
  XYGraphs.XYDrawYNumericLabels( 0, 0.0, graphHeight);

  DrawO2Graphs(  FALSE);
  DrawMetGraphs( FALSE);
END DrawEntireGraph; (* procedure *)


PROCEDURE DrawO2Graphs( onlyIfCurrent : BOOLEAN);
BEGIN (* procedure DrawO2Graphs *)
  IF onlyIfCurrent AND NOT graphIsCurrent THEN
    RETURN;
  END; (* if onlyIfCurrent *)
  IF graphMode # MetQuartiles THEN
    XYGraphs.XYSetColor( colorO2);
    DrawOneO2Graph( O2dispP);
    IF graphMode = O2Quartiles THEN
      DrawOneO2Graph( O2disp25P);
      DrawOneO2Graph( O2disp75P);
    END;
    NormalColor;
  END;
END DrawO2Graphs; (* procedure *)


PROCEDURE DrawMetGraphs( onlyIfCurrent : BOOLEAN);
BEGIN (* procedure DrawMetGraphs *)
  IF onlyIfCurrent AND NOT graphIsCurrent THEN
    RETURN;
  END; (* if onlyIfCurrent *)
  IF graphMode # O2Quartiles THEN
    XYGraphs.XYSetColor( colorMet);
    DrawOneMetGraph( metDispP);
    IF graphMode = MetQuartiles THEN
      DrawOneMetGraph( metDisp25P);
      DrawOneMetGraph( metDisp75P);
    END;
    NormalColor;
  END;
END DrawMetGraphs; (* procedure *)


PROCEDURE DrawOneO2Graph( dispP : DispPtr);
BEGIN (* procedure DrawOneO2Graph *)
  XYGraphs.XYDrawTrace( 0, O2IntHours, O2row, dispP, FALSE, FALSE, 
                        largestO2 / O2graphMax)
END DrawOneO2Graph; (* procedure *)


PROCEDURE DrawOneMetGraph( dispP : DispPtr);
BEGIN (* procedure DrawMetGraph *)
  XYGraphs.XYDrawTrace( 0, metIntHours, metRow, dispP, FALSE,FALSE, 
                        LargestMetDif / metGraphMax)
END DrawOneMetGraph; (* procedure *)


PROCEDURE ShiftGraphBy( hoursToShift : REAL);
  (* change "xStartNow by the amount (+/-) indicated, if possible, and *)
  (* if that actually makes a change, redraw the graph. *)
  CONST
    TOL = 0.01;
  VAR
    newStart : REAL;
BEGIN (* procedure ShiftGraphBy *)
  newStart := xStartNow + hoursToShift;
  IF newStart < TOL THEN
    newStart := 0.0;
  ELSIF newStart > trueXStart - TOL THEN
    newStart := trueXStart;
  END;
  IF newStart = xStartNow THEN
    PassError.Beep;          (* can't go anywhere. *)
  ELSE
    xStartNow := newStart;
    graphIsCurrent := xStartNow = trueXStart;
    DrawEntireGraph;
  END;
END ShiftGraphBy; (* procedure *)


PROCEDURE ShiftGraphsIfNeeded;
BEGIN (* procedure ShiftGraphsIfNeeded *)
  IF O2row > rowForNextShift THEN      (***** was >= but I think > is ok *)
    INC( rowForNextShift, rowsPerShift);
    trueXStart := trueXStart + xShiftHours;
    (* if graph is not current (i.e. is shifted) don't disrupt right now.) *)
    IF graphIsCurrent THEN
      ShiftGraphBy( xShiftHours);
    END;
  END; (* if O2row *)
END ShiftGraphsIfNeeded; (* procedure *)


PROCEDURE ScaleRange( mult : REAL);
  (* Dynamically change the range of the current graph by factor of mult. *)
BEGIN (* procedure ScaleRange *)
  IF graphMode = MetQuartiles THEN
    IF(mult < 1.0) OR (metGraphMax < LargestMetDif) THEN
      metGraphMax := metGraphMax * mult;
    END; (* if metGraphMax *)
  ELSE
    IF (mult < 1.0) OR (O2graphMax < largestO2) THEN
      O2graphMax := O2graphMax * mult;
    END; (* if mult *)
  END; (* if graphMode *)
  DrawEntireGraph;
END ScaleRange; (* procedure *)



(* -----------------------------------------------
     Spectophotometer Control Procedures
   -----------------------------------------------
*)

PROCEDURE InitSimulation;
BEGIN (* procedure InitSimulation *)
  Random.RandomInit( 1234);
  simulate := OsInterface.CheckCommandLine("/SIMULATE");
  IF simulate THEN
    DiagLog.Init("SPECSIM.LOG");
  END; (* if simulate *)
END InitSimulation; (* procedure *)


PROCEDURE Send( command : ARRAY OF CHAR);
  (* Send either a full command (followed by Return) or a single character *)
  (* control character command (no Return after it). *)
  (* If fails on write, don't bother automatic retry; need user intervention. *)
  VAR
    str : ARRAY [0..1] OF CHAR;
    full : BOOLEAN;          (* 3-letter command? (else one cntrl char). *)
    erCount : CARDINAL;
BEGIN (* procedure Send *)
  full := HIGH(command) # 0;
  IF simulate THEN
    IF full THEN
      DiagLog.MsgEOL( command);
    ELSE
      str[0] := "^"; str[1] := CHR(ORD("A")+ORD(command[0]));
      DiagLog.Msg( str);
    END; (* if full *)
    Delay.Delay(10);         (* millisec. *)
  ELSE
    LOOP
      FOR erCount := 1 TO SerialAttempts DO
        IF full THEN
          IF Serial.WriteLine( serialPort, command) THEN
            RETURN;
          END; (* if Serial.WriteLine *)
        ELSE
          IF Serial.WriteChar( serialPort, command[0]) THEN
            RETURN
          END; (* if Serial.WriteChar *)
        END; (* if full *)
        Serial.ClearInput( serialPort);
        Beep;
      END; (* for erCount *)
      OptionalTermination( command, "Timeout");
    END; (* loop  *)
  END; (* if simulate *)
END Send; (* procedure *)


PROCEDURE Get( VAR response : ARRAY OF CHAR; waitMSec : CARDINAL);
  (* Waits up to the specified amount of time to get a line from instrument. *)
  (* Not called during simulate. *)
BEGIN (* procedure Get *)
  IF NOT Serial.WaitBrieflyForChar( serialPort, waitMSec) THEN
    StrEdit.AssignStr( "(not responding)", response);
  ELSIF NOT Serial.ReadLine( serialPort, response) THEN
    StrEdit.AssignStr(  "(serial read error)", response);
  END; (* if NOT *)
END Get; (* procedure *)


PROCEDURE ClearAllResponses;
  CONST
    ControlX = 30C;
BEGIN (* procedure ClearAllResponses *)
  IF NOT simulate THEN
    Send( ControlX);         (* clear instrument's output buffers. *)
    Serial.ClearInput( serialPort);
  END; (* if NOT *)
END ClearAllResponses; (* procedure *)


PROCEDURE SendOK( command : ARRAY OF CHAR; wait : CARDINAL);
  (* Send a command to the spectrophotometer; requires an "OK" back. *)
  VAR
    response : STRING;
    erCount : CARDINAL;
BEGIN (* procedure SendOK *)
  IF meterStatus = meterError THEN
    (* no point in trying until error is fixed. *)
    RETURN;
  END; (* if meterStatus *)
  LOOP
    FOR erCount := 1 TO SerialAttempts DO
      Send( command);
      IF simulate THEN
        RETURN;
      END; (* if simulate *)
      Get( response, wait);
      IF PosUtils.EqualVal( response, "OK") THEN
        RETURN;
      END;
      ClearAllResponses;
      Beep;
    END; (* for erCount *)
    OptionalTermination( command, response);
  END; (* loop  *)
END SendOK; (* procedure *)

PROCEDURE SendOKNormal( command : ARRAY OF CHAR);
  (* send a command which will get a quick response. *)
  CONST
    WaitTime = 1000;         (* msec *)
BEGIN (* procedure SendOKNormal *)
  SendOK( command, WaitTime);
END SendOKNormal; (* procedure *)



PROCEDURE GetString( command      : ARRAY OF CHAR; 
                     VAR response : ARRAY OF CHAR;
                     wait         : CARDINAL
                   );
  (* Send a string, and receive reply, followed by "OK". *)
  (* At present, only called from GetData, so not called if simulate. *)
  VAR
    OKresponse : STRING;
    erCount : CARDINAL;
BEGIN (* procedure GetString *)
  LOOP
    FOR erCount := 1 TO SerialAttempts DO
      Send( command);
      Get( response, wait);
      IF NOT PosUtils.EqualVal( response, "ER") THEN
        Get( OKresponse, wait);
        IF PosUtils.EqualVal( OKresponse, "OK") THEN
          RETURN;
        END; (* if PosUtils.EqualVal *)
        M2Strings.Assign( OKresponse, response);   (* for error msg below. *)
      END; (* if PosUtils.EqualVal *)
      ClearAllResponses;
      Beep;
    END; (* for erCount *)
    OptionalTermination( command, response);
  END; (* loop  *)
END GetString; (* procedure *)


PROCEDURE GetSimulatedData() : REAL;
  VAR
    num : REAL;
BEGIN (* procedure GetSimulatedData *)
  (* Simulation factors assume lambda in range 560-640.
      RandomReal is from 0 to 1.
      Use the predictions below to check program's graphing and computing.
  *)
  IF simulationLambda < 600 THEN
    num := FLOAT(simulationLambda - 550) / 40.0; 
    (* For 560, 580, yields 1/4 or 3/4. Randomized yields dif of -1/4 to 3/4,
        Assuming delOxy = 2, delRed = -2, yields Y of 7/16 to (9/16) to 11/16,
        yields unscaled [O2] of .778 to (1.285) to 2.2.
        With KPrime = 15 these become 11.7 to (19.3) to 33.
    *)
  ELSE
    num := FLOAT(640 - simulationLambda) / 40.0;
    (* For 640, 627, yields 0 or .32. Randomized yields dif of 0 to .32,
        average .16
    *)
  END; (* if simulationLambda *)
  num := num * Random.RandomReal();    (* can just use 0.5 to test. *)
  RETURN num;
END GetSimulatedData; (* procedure *)


PROCEDURE GetData() : REAL;
  CONST
    ControlR = 22C;          (* one-char equivalent of "SND" *)
    MaxWaitTime = 1000;       (* msec. *)
  VAR
    response : STRING;
    num : REAL;
    erCount : CARDINAL;
BEGIN (* procedure GetData *)
  IF simulate THEN
    RETURN GetSimulatedData();
  END; (* if simulate *)
  LOOP
    FOR erCount := 1 TO SerialAttempts DO
      GetString( "SND", response, MaxWaitTime);
      IF StrConv.StrToReal( response, 0, num) THEN
        RETURN num;
      END; (* if StrConv.StrToReal *)
      ClearAllResponses;
      Beep;
    END; (* for erCount *)
    OptionalTermination( "SND", response);
  END; (* loop  *)
END GetData; (* procedure *)


PROCEDURE Goto( lambda : CARDINAL);
  CONST
    WaitTime = 3000;    (* msec: 2100 msec was max wait observed here. *)
  VAR
    command : STRING;
BEGIN (* procedure Goto *)
  StrConv.CardinalToStr( lambda, 4, command);
  simulationLambda := lambda;
  M2Strings.Insert("GTO", command, 0);
  SendOK( command, WaitTime);
  SendOKNormal( "FLF");      (* Flush data filter to speed settling. *)
END Goto; (* procedure *)


PROCEDURE SetInstrument( lambda : CARDINAL);
  (* The individual commands will be retried if error, but if the retrying
     fails, then OptionalTermination is called. If the user wants to continue,
     meterStatus will be set to meterError; this will cause the rest
     of initialization to be skipped, and then the whole intialization
     sequence to be repeated.
  *)
BEGIN (* procedure SetInstrument *)
  REPEAT
    meterStatus := meterInit;
    WriteTermEOL( "Prepare spectrophotometer.");
    OptionalTermination( "","");
    IF simulate OR Serial.InitPort( serialPort, Serial.B1200+Serial.N81) THEN
      Send( "ECH 0");           (* echo off *)
      ClearAllResponses;        (* can't predict yet what response will be. *)
      SendOKNormal( "CCM 1");   (* command completion mode responds "OK" *)
      SendOKNormal( "TRM 0");   (* terminator: CR, no LF. *)
      SendOKNormal( "ABS");     (* absorbance data mode. *)
      SendOKNormal( "HIL 9999");(* no effective high limit. *)
      SendOKNormal( "LOL -999");(* no effective low limit. *)
      SendOKNormal( "SIG 2");   (* maximum signal averaging. *)
      SendOKNormal( "FMT 0");   (* send unlabelled absorbance only *)
      Goto( lambda);            (* set the starting wavelength. *)
    ELSE
      OptionalTermination("Initialization", "(serial port not responding)");
    END;
  UNTIL meterStatus # meterError;
  meterStatus := meterRunning;
END SetInstrument; (* procedure *)


(* 
   -----------------------------------------------
     Statistics
   -----------------------------------------------
*)
PROCEDURE ShellSort( VAR AA : ARRAY OF INTEGER; NN : CARDINAL);
  (* from Sedgewick, with indices adjusted for 0-based array. *)
  (* On 20 MHz 386 w/287, sorting time is:
    N=1000 -> T=0.7 sec. N = 10000 -> T=2.6 sec. ( = 42 * N^1.2 uSec)

    Out of every minute dwell, we expect at most 450 points, so 
    it will take less than 0.1 sec to find each median.
    Even a ten-minute dwell at that rate would have <5000 points, so
    should need only a second to compute the median.
     *)
  VAR
    num : INTEGER;
    ii, jj, nextj, hh : CARDINAL;
BEGIN (* procedure ShellSort *)
  hh := 1;
  REPEAT
    hh := 3*hh + 1;
  UNTIL hh > NN ;
  REPEAT
    hh := hh DIV 3;
    FOR ii := hh TO NN-1 DO
      num := AA[ii];
      jj := ii;
      LOOP
        nextj := jj-hh;
        IF AA [nextj] <= num  THEN
          EXIT;
        END; (* if AA *)
        AA[jj] := AA[nextj];
        jj := nextj;
        IF jj < hh THEN
          EXIT
        END; (* if jj *)
      END; (* loop  *)
      AA[jj] := num;
    END; (* for ii *)
  UNTIL hh = 1;
END ShellSort; (* procedure *)


PROCEDURE Median( VAR arr : ARRAY OF INTEGER; nelem : CARDINAL;
                  VAR Q1, Q2, Q3 : INTEGER);
  (* Finds and returns the approximate first, second, and last quartiles. 
    After sorting the array, we find them as follows:
    (here [0] represents first point, etc.

    nelem     median         Q1

    1         [0]            [0]
    2         avg[0,1]       [0]
    3         [1]            avg[0,1]
    4         avg[1,2]       [1]
    5         [2]            [1]
    6         avg[2,3]       [1]
    7         [3]            avg[1,2]
    etc.
  *)
  VAR
    top, half, quarter, quarterUp : CARDINAL;

  PROCEDURE AvgPoints( index1, index2 : CARDINAL) : INTEGER;
    (* return the average of arr[index] and arr[index2] *)
    VAR
      n,m : INTEGER;
  BEGIN (* procedure AvgPoints *)
    n := arr[index1];
    IF index1 # index2 THEN
      m := arr[index2];
      (* avoid overflow while averaging: *)
      IF ODD(n) AND ODD(m) THEN
        INC(n,2);            (* to round up. *)
      END; (* if ODD *)
      n := n DIV 2 + m DIV 2;
    END; (* if index1 *)
    RETURN n;
  END AvgPoints; (* procedure *)

BEGIN (* procedure Median *)
  ShellSort( arr, nelem);
  top     := nelem - 1;
  half    := nelem DIV 2;
  quarter := half  DIV 2;
  quarterUp := (nelem + 1) DIV 4;      (* = quarter, unless nelem = 3, mod 4 *)
  Q2 := AvgPoints( half, top - half );
  Q1 := AvgPoints( quarter, quarterUp);
  Q3 := AvgPoints( top - quarter, top - quarterUp);
END Median; (* procedure *)


(* 
   -----------------------------------------------
     Measure one dwell interval.
   -----------------------------------------------
*)
PROCEDURE Convert( xx : REAL) : INTEGER;
  (* Convert (real) absorbance to intermediate integer scale. *)
  (* See proc Measure for description. *)
  VAR
    yy : REAL;
BEGIN (* procedure Convert *)
  yy := xx * SampleMult + 0.5;
  IF yy >= 0.0 THEN
    RETURN TRUNC(yy);
  ELSE
    RETURN -INTEGER(TRUNC(-yy));
  END;
END Convert; (* procedure *)


PROCEDURE Reconvert( ii : INTEGER) : REAL;
  (* convert back from intermediate integer scale back to real. *)
BEGIN (* procedure Reconvert *)
  IF ii >= 0 THEN
    RETURN FLOAT(ii) / SampleMult;
  ELSE
    RETURN -FLOAT(-ii) / SampleMult;
  END;
END Reconvert; (* procedure *)


PROCEDURE Measure( nextLambda : CARDINAL; VAR count : CARDINAL;
                   VAR x25, x50, x75 : REAL);
  (* Assumes spectrophotometer has previously been set to desired wavelength.
     Waits until "ignore data" delay is over (avoid transitional data).
     Repeatedly reads absorbance until dwell interval has been reached. 
     Switches spectrophotometer to the next wavelength, specified by nextLambda.
     Finds the median (x50) of the repeated measures, and returns it along
     with the 1st and 3rd quartile values, and the count of points sampled
     in the dwell interval.

     Note: the samples are saved and sorted (median extracted) as scaled
     integers ( * 10000) to save space and time.
     The procs Convert and Reconvert switch between these representations.
  *)
  VAR
    samples : ARRAY [0..MaxSamplesPerDwell] OF INTEGER;
    i25, i50, i75 : INTEGER;

BEGIN (* procedure Measure *)
  (* wait until ignore time is reached. *)
  DisplayUserPrompt;
  IncreaseNextTime( ignoreTimeMSec);
  WHILE NOT NextTimeReached() DO 
    CheckKeyboard( TRUE);
  END;
  DisplayWaitPrompt;

  count := 0;
  IncreaseNextTime( sampleTimeMSec);   (* = dwell time minus ignore time *)
  REPEAT
    CheckKeyboard( FALSE);
    samples[count] := Convert( GetData());
    INC(count);
  UNTIL NextTimeReached();
  Goto( nextLambda);             (* set spectrophotometer to next wavelength. *)

  Median( samples, count, i25, i50, i75);
  x25 := Reconvert( i25);
  x50 := Reconvert( i50);
  x75 := Reconvert( i75);
END Measure; (* procedure *)


(*
   -----------------------------------------------
     Main program control
   -----------------------------------------------
*)
PROCEDURE ConvertRealToCard( x : REAL) : CARDINAL;
BEGIN (* procedure ConvertRealToCard *)
  x := x + 0.5;
  IF x < 0.0                     THEN RETURN 0;
  ELSIF x > FLOAT(MAX(CARDINAL)) THEN RETURN MAX(CARDINAL);
  ELSE                                RETURN TRUNC(x);
  END; (* if x *)
END ConvertRealToCard; (* procedure *)


PROCEDURE MeasureO2( O2isNext : BOOLEAN);
  (* O2isNext is normally true. It is false when the next dwell is for Met. *)
  VAR
    ALow, AHigh, ALow25, ALow75, AHigh25, AHigh75, 
    ADelta, Y, O2, O25, O75 : REAL;
    countLow, countHigh, lambdaNext : CARDINAL;

  PROCEDURE SavePoint( pDisp : DispPtr; value : REAL);
    (* save point in display array. *)
  BEGIN (* procedure SavePoint *)
    pDisp^[O2row] := ConvertRealToCard( value * O2DisplayMult);
  END SavePoint; (* procedure *)

BEGIN (* procedure MeasureO2 *)
  (* note first param of Measure is freq of NEXT (not current) wavelength. *)
  Measure( lambdaHi,   countLow, ALow25, ALow, ALow75);   
  IF O2isNext THEN
    lambdaNext := lambdaLo;
  ELSE
    lambdaNext := lambdaMet;
  END; (* if O2isNext *)
  Measure( lambdaNext,   countHigh, AHigh25, AHigh, AHigh75);

  (* We avoid incrementing O2 until after Measure is done, because graphing
     may be done within Measure (via keyboard commands) so row # would be
     wrong then. *)
  INC(O2row);

  ADelta := AHigh - ALow;
  O25:= ComputeO2( (AHigh25 - ALow75 + ADelta) / 2.0, Y );
  O75:= ComputeO2( (ADelta + AHigh75 - ALow25) / 2.0, Y );
  O2 := ComputeO2( ADelta, Y);

  WriteLn; WriteRealNDec( FLOAT(O2row + metRow - 1) * pairTimeMinutes, 2);
  WriteReal( ALow); WriteReal( AHigh); WriteReal( ADelta);
  WriteCard( Numbers.Min(countHigh, countLow));
  WriteRealNDec(  Y, 4); WriteRealNDec( O2,1);
  SaveOutputFile;

  SavePoint( O2dispP,   O2);
  SavePoint( O2disp25P, O25);
  SavePoint( O2disp75P, O75);
END MeasureO2; (* procedure *)


PROCEDURE ComputeO2( deltaAbs : REAL; VAR Y : REAL) : REAL;
  (* from the present delta Absorbance, and the fixed values of deltaRed,
     deltaOxy, and KPrime, compute [O2] 
     Also returns intermediate Y value. 
   *)
  VAR
    denom : REAL;
BEGIN (* procedure ComputeO2 *)
  Y  := (deltaAbs - deltaRed)  / (deltaOxy - deltaRed);
  denom := 1.0 - Y;
  IF denom = 0.0 THEN
    RETURN 9999.9999
  ELSE
    RETURN KPrime * Y / denom;
  END; (* if denom *)
END ComputeO2; (* procedure *)



PROCEDURE MeasureMet;
  VAR
    AMet, AMet25, AMet75, ABase, ABase25, ABase75, AMetDif : REAL;
    countMet, countBase : CARDINAL;

  PROCEDURE SavePoint( pDisp : DispPtr; value : REAL);
    (* save point in display array. *)
  BEGIN (* procedure SavePoint *)
    pDisp^[metRow] := ConvertRealToCard( value * MetDisplayMult);
  END SavePoint; (* procedure *)

BEGIN (* procedure MeasureMet *)
  Measure( lambdaBase,   countMet,  AMet25,  AMet,  AMet75);
  Measure( lambdaLo,     countBase, ABase25, ABase, ABase75);
  INC( metRow);              (* do this after all Measure is done. *)
  AMetDif := AMet - ABase;

  WriteReal( AMet);
  WriteReal( ABase);
  WriteReal( AMetDif); 
  SaveOutputFile;

  SavePoint( metDispP,   AMetDif);
  SavePoint( metDisp25P, AMet25 - ABase75);
  SavePoint( metDisp75P, AMet75 - ABase25);
END MeasureMet; (* procedure *)



PROCEDURE MetLoops;
  (* Top level processing after initialization. *)
  (* returns if no more memory available for storing data. *)
  (* (Normal, user keystroke termination is from proc CheckKeyboard.) *)
  VAR
    rowsUntilMet : CARDINAL;     (* n O2 rows remaining before Met dwell. *)
BEGIN (* procedure MetLoops *)
  rowsUntilMet := 1;                (* first time, do Met right away. *)
  LOOP
    WHILE rowsUntilMet > 0 DO
      DEC(rowsUntilMet);
      ShiftGraphsIfNeeded;
      MeasureO2( rowsUntilMet # 0);
      DrawO2Graphs( TRUE);
      IF O2row >= maxNumO2 THEN
        SaveOutputFile;
        RETURN;
      END;
    END; (* while *)
    MeasureMet;
    DrawMetGraphs( TRUE);
    rowsUntilMet := rowsPerMet;       (* thereafter, only occasionally. *)
  END; (* loop  *)
END MetLoops; (* procedure *)


BEGIN (* module Spec1 *) 
  InitSimulation;
  ReadParms;
  InitOutputFile;
  SetInstrument( lambdaLo);
  InitGraph;
  InitTime;
  MetLoops;
END Spec1. (* module *)
(* CRC = 08191; 93 09 16 18 22 30 *)

