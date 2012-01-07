IMPLEMENTATION MODULE PDSMontage;
(*
Copyright (c) Delta Software, 1990-2005. All rights reserved.
System:     PASS PLUS (PassDigs overlay)
Last Edit:  October 25, 2005
Author:     Jonathan March
Language:   Logitech Modula-2/86

Description:
  This is an interface module between PDSLinks and ScopMontage.
  It sets up and verifies/generates the parameters necessary for the
  montages used in PassDigitization, and is thus part of the interface
  between PassDigs and PassDigi.

Revision History:
  September 21, 1990 - mbc.  Created.
  September 24, 1990 - mbc.  Code GenerateMontVars.
  September 26, 1990 - mbc.  Debugging.
  September 27, 1990 - mbc.  Add chanMap array, SetMontName.
  September 28, 1990 - mbc.  Add VerifyMontChannels.
  September 29, 1990 - mbc.  Get rid of ActualChannels array; use ChanInfo.
  October 8, 1990 - mbc.  ParseMontChanList -> ValidateAMontChanSpec.
  October 16, 1990 - mbc.  Add SetChan in ValidateAMontChanSpec.
  October 17, 1990 - mbc.  Restructuring to get memory allocation in the
    right place.
  October 19, 1990 - mbc.  Do away with ChanInMont, rowFromChan arrays.
    Remove SetMontName and SetMontDuration.  Bugs in ValidateAMontChanSpec.
  October 20, 1990 - mbc.  Change SizeMontLabels.  Remove global montCount
    - calling routine counts montages.  Handle 0 montages case.
  October 21, 1990 - include .OCH qualifier in DTChannels references.
  October 28, 1990 - mbc.  Remove montage counts from proc. parameter lists.
  November 1, 1990 - mbc.  Add "*" to channel spec. syntax.
  May 2, 1991 - before parsing channel spec string, change commas to blanks,
    so "1,3,5" will be allowed.
  June 13, 1991 - default drawBaseline to false.
  May 7, 1992 - accept a montage spec which lists channels which are not
    defined; just don't try to show these. (Changes in StoreChannel).
    Eviscerate ValidateMontChans; no longer relevant.
  November 11-15, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Simplify label generation: Eliminate unnecessary param to GenerateMontVars,
    and its type. Instead, get label info from new CTI (was CHT).
    uVPerDisplay from CTI now not OCH. Rename cSizeType to ChanSizeType, &
    simplify its use. Remove ValidateMontChans. Use more shorthand WITHs
    to simplify many repeated complex data references.
    Consolidate SizeMontLabels into GenerateMontVars.
    Remove InitChanArrays; not needed, & not called whenever appropriate anyway.
    Remove superfluous setting of ScopMontage.Dispose... as a term proc!
    Use VirtArrays to replace montChanInfo (mult elems) with MCI (one elem).
    Simplify (by 30%) state table processing in ValidateAMontChanSpec.
  April 9, 1993 - use RealScreenScaler instead of 100.0 to scale chans.
    Simplify proc SizeMontChans.
  April 19, 1993 - vars were removed from MontageChannel, not used now:
    MC.uVVertBar, uVPerTick, calibrateLabel.
  May 9, 1994 - add global var montLabWidth; used instead of DefaultLabelWidth
    to set ScopMontage...OM.labelWidth;
  August 18, 1994 - remove DiagLog calls.
  November 19, 1994 - process alarm control parameters.
    Eliminate montDuration (unnecessary; PDSLinks can set SCM.panelWidthSecs
    directly). Add param thresholdPercent to proc ValidateAMontChanSpec.
  May 22, 1996 - in ValidateAMontChanSpec, allow a montage to contain no
    existing channels (so the montage spec can be used flexibly.)
  May 25, 1996 - change MontBlankDefault from 20% to 10% of screen width.
  September 19-21, 1998 - set MC.centerDispSampleMULT (for DC especially).
		Add montInvert param to Validate, and save it in invertPolarity for all
		channels.
 September 28, 1998 - change interpretation of montInvert. Was Y/N, now is list
    of channels to invert.
  March 19-22, 2000 - adapt to changes in ScopMontage. Include filter variables,
    taken from channel info.
	October 25, 2005 - moved code which set MC.centerDispSampleMULT from
		PDSMontage.GenerateMontVars to DigScop1.SetChannelVariables, because it
		must be calculated after CTI.calibrateScale is known, which for some
		foreign files will not be until after GenerateMontVars is called by
		PDSLinks.

*)
IMPORT RTSMain;
(* PMI *)
IMPORT M2Strings, Numbers, StrEdit;
(* JM *)
IMPORT VirtArrays;
(* PASS *)
IMPORT PassTypes, DbaseDictionary, DTChannels, PassError, ScopMontage, PDSMode;

CONST
  MaxChansInMontage = PassTypes.MaxNumChans;
  MontBlankDefault = 10;             (* % of screen to blank *)
TYPE
  ChanSizeType = (Normal, Small, Big);
  (* hold montage information until all channels have been verified *)
  HoldOneMontageData =
    RECORD
      montName : DbaseDictionary.AnyFieldType;
      montNoiseThresh : CARDINAL;
      montChanCount : CARDINAL;        (* how many channels in montage *)
      montChanSizes : ARRAY PassTypes.ChannelRange OF
        RECORD
          MCS : RECORD     (* shorthand *)
            chanNumber : CARDINAL;
            chanSize : ChanSizeType;
            invert   : BOOLEAN;
          END; (* record  *)
        END; (* record  *)
    END; (* record  *)

VAR
  holdMontageInfo : VirtArrays.VirtualArray;

PROCEDURE Dispose;
  (* Internal term proc to run down virtual array. *)
BEGIN (* procedure Dispose *)
  VirtArrays.Dispose( holdMontageInfo);
END Dispose; (* procedure *)



PROCEDURE ValidateAMontChanSpec
          (    montSeq       : ScopMontage.MontageRange; (* montage # *)
               montName      : ARRAY OF CHAR;            (* name of montage *)
               thresholdPercent : CARDINAL;              (* for artifact alarm. *)
               chanSpec      : ARRAY OF CHAR;            (* chans in montage *)
           VAR montInvert    : ARRAY OF CHAR;            (* in - invert which? *)
           VAR empty         : BOOLEAN                   (* if has no chans *)
          ) : BOOLEAN;
  (* Convert the list of channels with size designators in chanSpec into
    a list of channels and percentage of the screen in the montage
    occupied by each channel.  Returns FALSE if the specs are bad.
    Called once for each montage specification.

    The specifications are saved, then used (for all montages) when
    proc GenerateMontVars is called later.

    Conventions:
        Channels are separated by blanks in the list.
        Each channel may optionally be followed by a B or an S.  The B
          stands for Big channel;  the S for Small.  A big channel is 1.5
          times higher than a normal channel (no letter suffix); a small
          channel is .5 times the height of a normal channel

    montInvert - lists the channels to invert, like "1,2 5-8 12"

  *)
  (*
      The parsing algorithm used here is based on a six-state table:
        Start - where each channel or range spec. begins
        FirstChan - after a digit is detected, you look for a channel
        RangeExpected - if a hyphen is found, look for second channel
        NeedBlank - (after a size letter), require a blank.
        SecondChan - a FirstChan and hypen have been received - complete
          the second channel in a range
        ExitOnly - an Asterisk was detected and nothing else can be in
          the channel description for this montage.
      Errors are non-fatal and are passed up to the calling proc. after
        being announced to the user.
  *)
  CONST
    Blank = ' ';
    Hyphen = '-';
    Asterisk = '*';
  TYPE
    ChannelSet = SET OF PassTypes.ChannelRange;
    StateType = (Start,FirstChan,NeedBlank,RangeExpected,SecondChan,ExitOnly);
  VAR
    MCI : HoldOneMontageData;          (* holds an entry from virtual array. *)
    chanCount : PassTypes.ChannelCount; (* how many channels in cList? *)
    invertSet : ChannelSet;

  PROCEDURE ParseChanList( VAR specString : ARRAY OF CHAR;
                           erms1, erms2 : ARRAY OF CHAR;
                           invertList : BOOLEAN ) : BOOLEAN;
    VAR
      error : BOOLEAN;            (* global, used to abort for loop. *)
      state : StateType;          (* controls which state you're in *)
      startChan : CARDINAL;       (* first channel in range; only chan *)
      stopChan : CARDINAL;        (* last channel in range *)
      charIndx : CARDINAL;        (* index into chan array *)
      thisChar : CHAR;            (* current char in channel spec. *)
      convertedNum : CARDINAL;    (* converted from CHAR to CARD. *)

    PROCEDURE ChanListErr( erms : ARRAY OF CHAR );
    BEGIN
      PassError.MessageBox4(erms, " in list of channels ", erms1, erms2);
      error := TRUE;
    END ChanListErr;

    PROCEDURE ErrorInChanDescription();
      (* put out an error message for the user *)
      (* Always returns FALSE, so client can return immediately. *)
      (**** these ermsgs could be made more specific; could include more data. *)
    BEGIN
      ChanListErr("Unexpected character");
    END ErrorInChanDescription;
  

    PROCEDURE StoreChannelRange( channelSize : ChanSizeType);
      (* save a range of channels  in the global array for later *)
      (* chan is a CARDINAL because range errors are trapped by code below. *)
      (* Only saves channels which are in use and can be displayed. *)
      VAR
        chan : CARDINAL;
        available : BOOLEAN;
    BEGIN (* procedure StoreChannelRange *)
      IF startChan > stopChan THEN
        ChanListErr("Out of sequence channel range");
        RETURN;
      END;
      IF invertList AND (channelSize # Normal) THEN
        ChanListErr("B and S are not permitted");
        RETURN;
      END;
      FOR chan := startChan TO stopChan DO
        WITH DTChannels.CHI.ChannelInfo[chan] DO   (* OCH *)
          available := OCH.inUse AND
            (OCH.saveDigData OR (PDSMode.digsMode = PDSMode.SetupDigi));
          (* during digi, can look at data even if it's not being saved. *)
        END; (* with  *)
        IF available THEN
          IF invertList THEN
            INCL(invertSet, chan);
          ELSE
            IF chanCount >= MaxChansInMontage THEN
              ChanListErr("Too many channels specified");
              RETURN;
            END;
            WITH MCI.montChanSizes[ chanCount ] DO
              MCS.chanNumber := chan;
              MCS.chanSize := channelSize;
              MCS.invert := chan IN invertSet;
            END; (* with *)
            INC( chanCount );
          END; (* if invertList*)
        END; (* if available *)
      END; (* for chan *)
    END StoreChannelRange; (* procedure *)


    PROCEDURE ConvertDigit( prevDigits : CARDINAL) : BOOLEAN;
      (* if thisChar is not digit, returns false. Else converts it and *)
      (* returns true. If conversion is too large, sets error flag. *)
      (* prevDigits is the converted previous digits, if any *)
      VAR
        digval : INTEGER;
    BEGIN
      digval := INTEGER(ORD(thisChar)) - INTEGER(ORD("0"));
      IF (digval < 0) OR (digval > 9) THEN
        RETURN FALSE;
      END;
      convertedNum := prevDigits * 10 + CARDINAL(digval);
      IF convertedNum > PassTypes.MaxChanNum THEN
        ChanListErr("Channel number is too large");
      END;
      RETURN TRUE;
    END ConvertDigit; (* procedure *)
  

    PROCEDURE Require( c : CHAR);
    BEGIN (* procedure Require *)
      IF thisChar # c THEN
        ErrorInChanDescription;
      END; (* if thisChar *)
    END Require; (* procedure *)


    PROCEDURE RequireBlank;
    BEGIN (* procedure RequireBlank *)
      Require( Blank);
    END RequireBlank; (* procedure *)

  BEGIN (* procedure ParseChanList *)
    chanCount := 0;
    (* prepare string for parsing *)
    StrEdit.ReplaceStr( ",", " ", specString); (* commas become blanks. *)
    StrEdit.CrunchBlanks( specString );    (* so no leading or double blanks. *)
    IF invertList AND (M2Strings.Length(specString) = 0) THEN
      RETURN TRUE;
    END;
    StrEdit.CAPstr( specString);
    StrEdit.Append( specString, " " );     (* must terminate with a blank *)
    state := Start;                      (* starting state *)
    error := FALSE;
    FOR charIndx := 0 TO M2Strings.Length(specString)-1 DO
      thisChar := specString[ charIndx];
      CASE state  OF
        Start :
          (* We come here at start and after a midstring blank. *)
          IF ConvertDigit(0) THEN
            state := FirstChan;
          ELSE
            Require( Asterisk);
            startChan := PassTypes.MinChanNum;
            stopChan  := PassTypes.MaxChanNum;
            StoreChannelRange( Normal);
            state := ExitOnly;
          END; (* if ConvertDigit *)
  
      | FirstChan, SecondChan :
          (* Here, allow hyphen, up to one more digit, or size letter B or S *)
          IF NOT ConvertDigit( convertedNum) THEN
            stopChan :=  convertedNum;
            IF state = FirstChan THEN
              startChan := stopChan;
            END;
            IF (state = FirstChan) AND (thisChar = Hyphen) THEN
              state := RangeExpected;
            ELSIF thisChar = 'B' THEN
              StoreChannelRange( Big);
              state := NeedBlank;
            ELSIF thisChar = 'S' THEN
              StoreChannelRange( Small);
              state := NeedBlank;
            ELSE
              StoreChannelRange( Normal);
              RequireBlank;
              state := Start;
            END; (* if thisChar *)
          END; (* if NOT *)

      | RangeExpected :                  (* got a hyphen *)
          IF ConvertDigit(0) THEN
            state := SecondChan;
          ELSE
            ErrorInChanDescription;
          END; (* if ConvertDigit *)

      | NeedBlank :
          RequireBlank;
          state := Start;

      | ExitOnly:
          RequireBlank;     (* stay in this state until out *)

      END; (* case state *)
      IF error THEN
        RETURN FALSE;
      END; (* if error *)
    END; (* for charIndx *)
    RETURN TRUE;
  END ParseChanList;


BEGIN (* procedure ValidateAMontChanSpec *)
  StrEdit.CrunchBlanks(montName);
  invertSet := ChannelSet{};
  IF NOT ParseChanList(montInvert, "to invert in montage", "", TRUE) OR
     NOT ParseChanList(chanSpec, "in montage ", montName, FALSE)
  THEN
    RETURN FALSE;
  END;

  IF (thresholdPercent = 0) OR (thresholdPercent > 200) THEN
    PassError.MessageBox1(
     "Montage artifact detection threshold percent must be between 1 and 200");
    RETURN FALSE;
  END;
  empty := chanCount = 0;
  IF empty THEN
    RETURN TRUE; (* channel list doesn't intersect chans in use. *)
  END;
  (* if you got this far, the chanSpec was parsed OK. *)
  (* load montage variables that were passed in *)
  MCI.montNoiseThresh := thresholdPercent;
  StrEdit.AssignStr( montName, MCI.montName );
  MCI.montChanCount := chanCount;
  VirtArrays.Put( holdMontageInfo, montSeq, MCI);
  RETURN TRUE;
END ValidateAMontChanSpec; (* procedure *)


PROCEDURE GenerateMontVars;
  (* Procedure to generate the variables for the montages
    Called once for ALL montages, after validation of each montage.
  *)
  (* Allocates storage for montage arrays. *)
  VAR
    chanIndx : PassTypes.ChannelRange;
    chan : PassTypes.ChannelRange;
    montSeq : ScopMontage.MontageRange;
    CTI : DTChannels.ChannelTempInfoType;
    specPtr : ScopMontage.OscMontPtr;
    largestLabel : CARDINAL;           (* length of the largest label *)
    MCI : HoldOneMontageData;          (* holds an entry from virtual array. *)


  PROCEDURE SizeMontChans;
    (* compute the sizes of the montage channels in the montSeq'th montage *)
    CONST
      DefaultGapSpace = 0.10;             (* 10 percent gap default *)
    VAR
      chanIndx : PassTypes.ChannelRange;
      totalAvail : REAL;
      totalRequested : REAL;            (* how much space if life perfect... *)
      adjustFraction : REAL;            (* total / requested *)


    PROCEDURE RelativeSize( chanIndx : PassTypes.ChannelRange) : REAL;
    BEGIN (* procedure RelativeSize *)
      CASE MCI.montChanSizes[chanIndx].MCS.chanSize OF
        Normal : RETURN 1.0; |
        Small  : RETURN 0.5; |
        Big    : RETURN 1.5;
      END; (* case MCI.montChanSizes *)
    END RelativeSize; (* procedure *)


  BEGIN (* procedure SizeMontChans *)
    IF MCI.montChanCount > 0 THEN
      totalAvail := ScopMontage.RealScreenScaler * (1.0 - DefaultGapSpace);
      totalRequested := 0.0;
      FOR chanIndx := 0 TO MCI.montChanCount-1 DO
        totalRequested := totalRequested + RelativeSize( chanIndx);
      END; (* for chanIndx *)
      (* now, know how much space is requested - make actual assignments *)
      adjustFraction := totalAvail / totalRequested;
      FOR chanIndx := 0 TO MCI.montChanCount-1 DO
        specPtr^.chanData[ chanIndx ].MC.channelDispHeight :=
          TRUNC( adjustFraction * RelativeSize( chanIndx))
      END; (* for chanIndx *)
    END; (* if montChanInfo *)
  END SizeMontChans; (* procedure *)


  PROCEDURE MakeMontLabels;
    (* make up the subjectLabel, signalLabel, and calibrate(tick) labels *)

    PROCEDURE CheckLength ( VAR s : ARRAY OF CHAR);
    BEGIN (* procedure CheckLength *)
      largestLabel := Numbers.Max( M2Strings.Length(s), largestLabel );
    END CheckLength; (* procedure *)

  BEGIN (* procedure MakeMontLabels *)
    WITH specPtr^.chanData[ chanIndx ] DO     (* MC *)
(*      StrConv.CardinalToStr( MC.uVPerTick, 4, MC.calibrateLabel );*)
      M2Strings.Assign( CTI.subjectLabel, MC.subjectLabel);
      M2Strings.Assign( CTI.signalLabel,  MC.signalLabel);
      CheckLength( MC.subjectLabel );
      CheckLength( MC.signalLabel );
(*      CheckLength( MC.calibrateLabel );*)
    END; (* with specPtr^.chanData *)
  END MakeMontLabels; (* procedure *)


BEGIN (* procedure GenerateMontVars *)
  IF ScopMontage.nMontages = 0 THEN
    RETURN;                  (* not an error, just no work to do here. *)
  END; (* if ScopMontage.nMontages *)
  FOR montSeq := 1 TO ScopMontage.nMontages DO
    IF NOT VirtArrays.Get(holdMontageInfo, montSeq, MCI) THEN
      HALT;                  (* logic error *)
    END; (* if NOT *)
    (* Allocate the storage for the montage channels *)
    ScopMontage.AllocMontageSpecs( montSeq, MCI.montChanCount );
    (* and start filling in the fields for channels *)
    specPtr := ScopMontage.montageSpecs.montPtrArray[ montSeq];
    SizeMontChans;
    largestLabel := 0;
    WITH specPtr^ DO      (* OM & chanData *)
      FOR chanIndx := 0 TO MCI.montChanCount-1 DO
        WITH chanData[ chanIndx ] DO (* MC *)
          MC.montChanSpecFlags := ScopMontage.MontChanSpecSet{};
          WITH MCI.montChanSizes[ chanIndx ] DO (* shorcut MCS*)
            IF MCS.invert THEN
              INCL( MC.montChanSpecFlags, ScopMontage.mcsInvertPolarity);
            END;
            chan := MCS.chanNumber;
          END; (* with *)
          DTChannels.GetChanTemp( chan, CTI);
          MC.channelNumber := chan;
          MC.order := chanIndx+1;
          (** HERE are defaults that affect montage appearance *)
          (* procs in DigScope may change these *)
          MC.uVPerDisp := CTI.uVPerDisplay;
					(* October 25, 2005 - moved code which set MC.centerDispSampleMULT
							from here to DigScop1.SetChannelVariables, see change log. *)

          (* filter settings have already been validated. Assign defaults if none. *)
          WITH DTChannels.CHI.ChannelInfo[chan] DO (* OCH *)
            IF CTI.loFilterLimit = 0.0 THEN
              CTI.loFilterLimit := ScopMontage.LoFilterAbsDefault;
            END;
            IF CTI.hiFilterLimit = 0.0 THEN
              CTI.hiFilterLimit :=  (* default *)
                FLOAT(OCH.sampleFreq) * ScopMontage.HiFilterRelativeDefault;
            END;
          END; (* with *)
          IF NOT ScopMontage.ValidateLoFilterLimit( CTI.loFilterLimit, chan,
                                                    MC.loFilter1000)
          THEN
            MC.loFilter1000 := 0; (* if default 0.1 is too high (slow sample rate) *)
          END;
          IF NOT ScopMontage.ValidateHiFilterLimit( CTI.hiFilterLimit, chan,
                                                    MC.hiFilter10)
          THEN
            MC.hiFilter10 := 0; (* can't happen ****. *)
          END;
          IF (CTI.filterOn = "L") OR (CTI.filterOn = "B") THEN
            INCL(MC.montChanSpecFlags, ScopMontage.mcsLoFilter);
          END;
          IF (CTI.filterOn = "H") OR (CTI.filterOn = "B") THEN
            INCL(MC.montChanSpecFlags, ScopMontage.mcsHiFilter);
          END;
        END; (* with chanData *)
        MakeMontLabels;
      END; (* for chanIndx *)
      (* and fill in some montage variables *)

      OM.labelWidth := montLabelWidth;

      StrEdit.AssignStr( MCI.montName, OM.montageName );
      OM.noisePercentThreshold := MCI.montNoiseThresh;
      OM.nChans := MCI.montChanCount;
      OM.blankPercent := MontBlankDefault;
    END; (* with specPtr^ *)
    VirtArrays.Put(holdMontageInfo, montSeq, MCI);
  END; (* for montSeq *)
END GenerateMontVars; (* procedure *)


BEGIN (* implementation module *)
  VirtArrays.New( holdMontageInfo, ScopMontage.MaxMontNum);
  RTSMain.InstallTermProc( Dispose);
END PDSMontage. (* module *)
(* CRC = 06548;105 10 25 13 49 34 *)