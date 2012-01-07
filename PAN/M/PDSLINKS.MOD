IMPLEMENTATION MODULE PDSLinks;
(*
Copyright (c) Delta Software, 1988-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 31, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Contains the table link routines and actual links for specific data
  fields.  Called by PassDigSetup to interface with DbaseTable routines
  and the montage setup routines.  See DigScope for montage definition.

  A "link" represents a series of field sequence numbers in the Data Dictionary
  that allow data values to be zoomed to rapidly if necessary.  The
  sequence numbers are initialized and then remain fixed for the duration
  of the setup phase.  There is one link value for each dictionary level
  that you have to go through to get to the data; there can be at most 6
  "zoom" levels. Thus the first link is a field seq in the channel file;
  if there is a second link, then the first link represented the field
  that zoomed to the second file, and the second link is the field seq
  number in the second file, etc. The last link represents the desired data.

  Here is the sequence of initialization of the configuration and channel
  information in DTConfig, DTChannels, and PDSMontage. Note that it all
  happens from within PassDigSetup.ValidateTable, and/or .AcceptChans.


  1) PDSLinks.ValidateARow is called for each channel in the table,
  whenever the table is validated/saved.

     a) On the first row only, InitBeforeFirstRow is called,
        clearing all channels.
        Also, the group record and the records that it links to (such
        as config and time code) are validated. This information is
        stored in DTConfig, but not completely validated yet
        (need channel info for that).

     b) For each channel in the table, PDSLinks.ValidateARow
        retrieves the data for that channel, validates it,
        and saves it in DTChannels.
        The validation uses the general data that were retrieved in (1a).

  2) PDSLinks.ValidateAfterChannels is called after all table rows have been
  validated as above.

     a) PDSConfig.InitDTConfig is called to complete the validation of the
        group info based on the accumulated information about all the
        channels.

     b) PDSLinks.GetMontageLinks counts any montages and makes sure they
        are filled in properly at a gross level; then
        PDSMontage.ValidateAMontChanSpec is called to parse
        any montage channel specs and make sure montage channels exist in
        the table.  The number of montages is counted here as well.

  2) If the above validation succeeded, and the table is being "Used",
  then SaveSetupInfoForUse saves all params to the Mailbox file after
  filling in the montage variables (PDSMontage.GenerateMontVars) and
  deallocating montage channel label array storage.


  Note: row numbers here are 1-based, which is what the Link routines in
  DBaseTables need.

**** Important: there is a lot of conditional code in here that skips links
***  that aren't used in particular setup modes.  Each skipped field is
***  present in 2-3 places in the code.  Some more reliable/general scheme
***  needs to be worked out to make this more maintainable.

Revision History:
  Removed comments from 1/9/90 through 12/30/91. Done 1/12/95.
  January 23, 1992 - in SaveSetupInfoForUse, don't save setup info when
    "digitizing" a foreign file (i.e. just entering file into databases.)
  February 6-7, 1992 - in ValidateAfterChannels, don't warn about no saved dig
    data if not digitizing. Also don't check dig path for smooth setup.
    **** Though note in future we'll want to zoom from smooth to raw data.
    Require some var selection for smooth Use.
  November 11-14, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use Get/PutChanTemp CTI instead of CHT. PDSMontage has been simplified,
    so eliminate old irrelevant calls and parameters,
    including ChannelLabelArrayType and channelLabelPtr.
    Eliminate module PDSChannels; too insubstantial, and awkward sequence.
    Remove proc FinishChannelWork.
  November 21, 1992 - only allow large channel numbers with foreign data files.
  December 24-29, 1992 - undo 11/21 change (handled in PDSMain); handle new
    PDSMode.SetupForn.
    Rearrange towards end of ValidateARow; ensure that
    digi file path exists if needed for anal or disp.
    Remove change of 1/23/92; no longer relevant with new SetupForn mode.
    Skip linking and retrieving of native fields if foreign file, using
    lovely set constant nativeOnlyEnumLinks.
    Add sourceLink, refLink (needed by BRQ foreign, no harm elsewhere?)
  November 7-8, 1993 - set new CTI.subjectID.
  December 4, 1993 - CrunchBlanks in ForeignFile, prevent errors such
    as leading blanks etc. Also check for embedded blanks when validating.
  April 2-4, 1994 - as a holding measure, set CTI.scorePathName := smooFileName.
    (should have its own place to specify). Set new CTI.subjectSeqNum.
    Set DTConfig.COI.DigiDateTime: this is very provisional. Still need to set it
    correctly, and also set new DTConfig.COI.AnalDateTime, DTConfig.COI.StudyCode, DTConfig.COI.CondCode.
  May 6-7, 1994 - no Variable selection now for disp or anal or forn.
    New global bools digiSetup, smoothSetup, varSpecsInUse, to make
    pgm more readable. Montage now includes label width.
    Group comments now saved in DTConfig, not ignored.
    CTI.scorePathName now comes from dictionary where it should.
    Get DTConfig.COI.StudyCode, ConditionCode from group record.
  May 9-12, 1994 - trying to have modes be more similar, as part of moving
    away from modes. Make montageNeeded be always true. Make varSpecsInUse
    only when smoothSetup, not when digiSetup. When smoothSetup, save
    digiPath now (but still don't validate it in case not available.
    Also global bool genVSetup, and check validity of path names even
    less often. (Fix brand new bug, was putting analfilepath in digfilename!)
    Require smooth and score paths be non-blank, as well as anal path.
  July 15,18, 1994 - adapt to new PanSpecs data format. Also prefill PanSpecs
    freq band list with zero so its contents will be completely determined.
  July 22, 1994 - after frequency band error is detected, stop validating,
    rather than checking all aspects of all bands every time.
    Remove superfluous code which was for checking var specs during
    digitization, no longer relevant.
  October 13, 1994 - process new Label field in subjects.dbf.
  November 16, 1994 - permit user to create nonexistent subdirectory,
    in proc GetEnumLinkedPath. Qualify imports. Also require that scoring
    path exist even in digi or anal setup (because we may go from there
    directly to scoring).
  November 19-21, 1994 - set ScopMontage.SCM.panelWidthSecs not PDSMontage.montDuration.
    Set new ScopMontage.SCM.alarmNoiseFreq, alarmNoiseDuration, alarmSleepDuration.
    Pass new thresholdPercent param to PDSMontage.Validate.
    Some simplification in proc GetMontageLinks.
  November 30, 1994 - use montage letter A-E instead of number 1-5 in
    error messages (like field descriptions).
  January 12, 1995 - study and condition code can now come either from
    channel record or group record (channel supercedes group), and is
    stored in DTChannel, not DTConfig.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 18, 1995 - get and save OCH.driveLetters from path names.
  March 2-4, 1995 - use new Hash.ComputeAdr instead of Hash.Compute.
    smoothCons are now REAL, not CARDINAL.
    Adapt to new band storage: both ZC and DZ in one array (PSP.allBands) now.
    Add zcSpecHash and dzSpecHash so that we don't repeatedly re-read and
    re-validate the same pan specs for each channel.
    eliminate outFormatLink.
    No longer an error if missing digi file path, unless it's to be reanalyzed.
    Consolidate error msgs with new Error1,2,3.
    Don't check all freq bands after they revert to zeros (to save time).
  March 15-April 1, 1995 - modify pan band links (now freq bands are in their
    own file). Add FFT band links, and other FFT links.
  April 2, 1995 - PassVars.Save no longer takes a parameter.
  May 8, 1996 - support and validate REAL (not integer) epoch length.
  May 22, 1996 - PDSMontage.ValidateAMontChanSpec now returns true (w/a
    flag) if a montage has no existing channels. Then, ignore it.
  July 27, 1996 - fix bug in GetEnumLinkedPath: MakeDir removes the trailing
    backslash, which the higher levels assume.
  3/10/97 - set CTI.analCode.
  9/17/97 - extract MaxSpecLinesPerChan from PassVars.DEF.
	September 17-21, 1998 - define and validate 3 new fields: DIGCHAN.CalOffset
 	  (F7.3), setting CTI.calibOffset; SIGNAL.CenterDisp (F8.3), setting
 		CTI.centerDisp; MONTAGE.Invert (C1), passed to PDSMontage.
  September 22, 1998 - accept blank freq band spec (in variable selection) for DC.
  September 25, 1998 - change calibScaleLink from Integer to Numeric (real).
  March 10, 2000 - read new fields CMDLINE1 & CMDLINE2 and save in new module CmdLinSup.
  March 19-22, 2000 - read new SIGNAL fields LOFILTER, HIFILTER, FILTERON.
	May 24, 2000 - don't check digi path for foreign files, and never crunchBlanks
		from pathnames (leading and trailing ones will be removed when it's normalized
		anyway.) Also don't crunch and don't reject internal blanks in foreign file name.
 		Reason: so Long File Names won't be corrupted.
  October 30, 2002 - permit substitution of %S,%T,%C in file paths, for subject,
    study, and condition codes, respectively.
	October 23-24, 2005 - support new CTI.foreignScaleDivisor and CTI.useForeignCalibScale
  July 30-31, 2008 - instead of CTI.useForeignCalibScale, use new
    CTI.calibscaleOriginal
    Permit substitution of %P in file paths, for environment variable PASSDATA.
    Explicitly qualify COI, CHI, and ScopMontage.SCM. Compiler is choking now on combination
    of qualified and unqualified imports. Why not earlier??
  August 5, 2008 - change usage of calibScaleOriginal so that other modules
    (notably RunSmoc) can tell whether calibrateScale has been set in the
    foreign file filter.
*)

(* Logi *)
IMPORT SYSTEM;
(* PMI: *)
IMPORT LowLevel, M2Strings, Numbers, PosUtils, StrEdit, StrConv, StringIO,
  ModBase3, EnvironUtils;

(* JDM: *)
IMPORT DbaseDictionary, DbaseTable, Hash, PassError, StrEdit2, Environ2,
  Numbers2, CmdLinSup;

(* PASS: *)
IMPORT
  DTChannels, DTConfig, DTPanSpecs, PDSTable, DTimeCode, PassVSelect, PassVars,
  PDSConfig, PDSMontage, ScopMontage, PDSMode, PassOptions,
  PDSTimeCode, PGVMode, PassTypes;

CONST
  REALTOL = 1.0E-15;
  MaxSpecLinesPerChan = 6;   (* Max. # of freq - var name pairs in VARSELC.DBF *)
TYPE
  (* Define an enumeration type which will be used as an index into an *)
  (* array of TableLinks, effectively naming each element of that array. *)
  LinkEnum = (
    (** these are for channel-related data: *)
      studyCLink,     conditionCLink,

      sampFreqLink,   sampRangeLink,  calibScaleLink, uVPerDispLink,
			calibOffsetLink, centerDispLink,
      digPathLink,    analPathLink,  smooPathLink, scorePathLink,
      subjectIDLink,

      subjectLink,    subjectLabelLink,
      signalLink,     sourceLink,    refLink,
      loFilterLink,   hiFilterLink,  filterOnLink,
			foreignScaleLink,

    (* Analysis specs *)
      analCodeLink,     epochLenLink,
      filterLowZCLink,  filterHighZCLink, smoothConsZCLink,
      filterLowDZLink,  filterHighDZLink, smoothConsDZLink,
      panCodeLinkZC,    panCodeLinkDZ,

      fftCodeLink,      fftShapeLink,
      fftPcent0Link,    fftPcentTaperLink,  fftPcent100Link,
      fftDurWindowLink, fftDurOverlapLink,  fftSplitSpecLink,
      fftNormalizeLink,

      panSummaryLink,

    (** these are for group-related data: *)
      (* first, the time-code specification links: *)

      tcCodeLink,       tcOldNewLink,    tcFormatLink,
      tcStartLink,      tcIntervalLink,  tcNumBitsLink,
      tcPulseWidthLink, tcExtraIntLink,  tcExtraWidthLink,
      tcNonPulseLink,   tcZeroPulseLink, tcOnePulseLink,

    (* Other montage-related links are created on the fly, later. *)
      montDurLink, montLabWidthLink, montInvertLink,
      montAlarmFreqLink, montAlarmDurLink, montAlarmSleepLink,

      groupNameLink,   startTimeLink,            (* not 'N' types *)
      comment1Link,    comment2Link,
      cmdLine1Link,    cmdLine2Link,    (* command line supplemental parameters *)

      studyGLink,       conditionGLink,
      analDurationLink,                          (* in analysis only *)
      foreignKindLink,    foreignFileLink,   (* 'C' types *)

    (* the following are the "configuration links"; the first and the last *)
    (* of these are identified in the TYPE immediately below, which *)
    (* must be kept updated. This is used in ProcessConfigLinks, far below. *)
    (* However note that the first few are not in config file. *)
    (* Also note that all of these are cardinal fields. *)
      speedupLink,        durationLink,

      fileBufSizLink,     dmaBufsPerSecLink,  dmaBufTotLink,
      fifoBufsPerSecLink, fifoBufTotLink,
      baseAddrLink,   intDeviceLink,  dmaChan1Link,   dmaChan2Link
  );
  LinkEnumSet = SET OF LinkEnum;

CONST
  (* Some linked fields are not available in foreign file access modes: *)
  nativeOnlyEnumLinks = LinkEnumSet {
      sampRangeLink,
      tcCodeLink,       tcOldNewLink,    tcFormatLink,
      tcStartLink,      tcIntervalLink,  tcNumBitsLink,
      tcPulseWidthLink, tcExtraIntLink,  tcExtraWidthLink,
      tcNonPulseLink,   tcZeroPulseLink, tcOnePulseLink,
      speedupLink,
      baseAddrLink,   intDeviceLink,  dmaChan1Link,   dmaChan2Link
    };

TYPE
  ConfigRange = [speedupLink..dmaChan2Link];

CONST
  FirstConfigLink = MIN(ConfigRange);
  LastConfigLink  = MAX(ConfigRange);

VAR
  (* table link arrays *)
  lotsaLinks     : ARRAY LinkEnum  OF DbaseTable.TableLink;
  zcBandLinks,
  dzBandLinks,
  fftBandLinks   : ARRAY DTPanSpecs.BandsRange OF DbaseTable.TableLink;
  montChanLinks,
  montNameLinks,
  alarmThreshLinks : ARRAY [1..ScopMontage.MaxMontNum] OF DbaseTable.TableLink;
  passVarLinks,
  passFreqLinks  : ARRAY [1..MaxSpecLinesPerChan] OF
                   DbaseTable.TableLink;

  lastZcBandLink,
  lastDzBandLink,
  lastFFTBandLink : CARDINAL; (* which of BandLinks subscripts are defined? *)
  lastMontChanLink,
  lastMontNameLink,
  lastAlarmThreshLink,
  lastPassVarLink,
  lastPassFreqLink : CARDINAL;         (* part of link array used *)

  channelTable   : DbaseTable.DictionaryTable; (* local copy of passed param *)


  (* the following are the defaults when not specified for a channel: *)
  GroupStudyCode : DTChannels.StudyCodeType;
  GroupCondCode  : DTChannels.CondCodeType;

  (* Used to store the unique hash for each subj num string *)
  subjHash : ARRAY [1..PassTypes.MaxNumChans] OF CARDINAL;

  (* Used to store the unique hash for each pathname *)
  pathHash : ARRAY [1..PassTypes.MaxNumChans*4] OF CARDINAL;
  nDistinctPaths : CARDINAL; (* count of unique pathname hashes. *)

  (* Used to store the unique hash for each pan spec record name *)
  zcSpecHash,  zcSpecChans,
  dzSpecHash,  dzSpecChans,
  fftSpecHash, fftSpecChans : ARRAY [1..PassTypes.MaxNumChans] OF CARDINAL;
  nDistinctZC,
  nDistinctDZ,
  nDistinctFFT : CARDINAL; (* counts of unique hashes. *)

  nChansWithNoDigFile : CARDINAL;

  (* store some time code info betwen lookup and validation. *)
  zeroLevelTC, oneLevelTC, noneLevelTC : REAL;

  (* The following are global to simplify various Get Link calls. *)
  errMsg  : ARRAY [0..16] OF CHAR;   (* identifies the location of an err:
                                       typical contents: "in channel 5" *)
  linkRow : CARDINAL;
  firstNonBlank : BOOLEAN;             (* TRUE if there are output vars *)
  montageNeeded : BOOLEAN;   (* true in digi setup and genv/disp setup. *)
  digiSetup     : BOOLEAN;   (* when digsMode = SetupDigi *)
  smoothSetup   : BOOLEAN;   (* just here for shorhand (genv and genv=smoo) *)
  genVSetup     : BOOLEAN;   (* genv *)
  varSpecsInUse : BOOLEAN;   (* is this a mode that uses var specs? *)
  variableSelected : BOOLEAN; (* at least one genv var specified. *)
  nativeMode       : BOOLEAN; (* user option not set to foreign dig files. *)
  chanSeq    : PassTypes.ChannelCount; (* # channels validated so far. *)
  cmdLineSup1, cmdLineSup2 : DbaseDictionary.AnyFieldType;
  passDataEnvironVar : PassTypes.LongFileName;


PROCEDURE RealIsNotInteger( x : REAL) : BOOLEAN;
BEGIN
  RETURN FLOAT(TRUNC(x)) # x;
END RealIsNotInteger;


PROCEDURE Error3( s1, s2, s3 : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  PassError.MessageBox4( s1, s2, s3, errMsg);
  RETURN FALSE;
END Error3;


PROCEDURE Error2( s1, s2 : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN Error3( s1, s2, "");
END Error2;


PROCEDURE Error1( s1 : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN Error3( s1, "", "");
END Error1;


PROCEDURE InitLinks( channelTablePassed : DbaseTable.DictionaryTable );
  (* Initialization of table links. *)
  (* For each field which we will need to access via the channel table, *)
  (* build a TableLink for it, which will be used to get the data from *)
  (* the appropriate file. *)
  (* Also save the channelTable var, to be used in later table lookups. *)
  (* Sets global boolean montageNeeded. *)

  PROCEDURE MakeOptionalLink
            (     path       : ARRAY OF CHAR;    (* in - fieldnames to link *)
                fieldType    : CHAR;             (* in *)
              VAR link       : DbaseTable.TableLink  (* out *)
            )                : BOOLEAN;          (* out - created ok. *)
    (* The calls to MakeTableLink use the crude implementation; *)
    (* i.e. the full path must be given; the dictionary is not searched *)
    (* for the link. *)
  BEGIN
    RETURN DbaseTable.MakeTableLink( channelTable, path, fieldType, link);
  END MakeOptionalLink;


  PROCEDURE MakeOptionalCharEnumLink
            ( path       : ARRAY OF CHAR;    (* in - fieldnames to link *)
              linkEnum   : LinkEnum
            );
    VAR
      dumBool : BOOLEAN;
  BEGIN
    dumBool := MakeOptionalLink( path, "C", lotsaLinks[linkEnum]);
  END MakeOptionalCharEnumLink;


  PROCEDURE MakeRequiredEnumLink
            (     path       : ARRAY OF CHAR;    (* in - fieldnames to link *)
                fieldType    : CHAR;             (* in *)
                  linkNum    : LinkEnum          (* in^out in lotsaLinks. *)
            );
    (* If required link is not found, displays error message aborts pgm. *)

    (* Note: most fields that PASS knows about are required. That means *)
    (* that they must be in the dictionary. It does not mean that the user *)
    (* must fill them in; that is specified in the dictionary. *)
  BEGIN
    IF (NOT nativeMode) AND (linkNum IN nativeOnlyEnumLinks) THEN
      RETURN
    END;
    IF NOT MakeOptionalLink( path, fieldType, lotsaLinks[linkNum]) THEN
      PassError.FatalError2(
        "Dictionary has been altered; can't link to field ", path);
    END;
  END MakeRequiredEnumLink;


  PROCEDURE MakeOneOfSeveralOptionalLinks
            (     paths      : ARRAY OF CHAR;    (* in - alternate fieldpaths *)
                  linkNum    : LinkEnum          (* in^out in lotsaLinks. *)
            );
    (* input param "paths" contains delimited alternate paths.*)
    (* It keeps trying to make a link until one suceeds or none are left. *)
    (* Accepts any field type. *)
    VAR
      onePath : ARRAY [0..40] OF CHAR;
  BEGIN
    REPEAT
    UNTIL NOT StrEdit2.ExtractToDelimiter( paths, "\", onePath)
       OR MakeOptionalLink( onePath, " ", lotsaLinks[linkNum]);
  END MakeOneOfSeveralOptionalLinks;


  PROCEDURE MakeLinkWithCombinedPath
            (   startOfPath, endOfPath : ARRAY OF CHAR;  (* in *)
                fieldType              : CHAR;           (* in *)
                linkNum                : LinkEnum); (* in^out in lotsaLinks. *)
    VAR
      onePath : ARRAY [0..40] OF CHAR;
  BEGIN
    M2Strings.Concat( startOfPath, endOfPath, onePath);
    MakeRequiredEnumLink( onePath, fieldType, linkNum);
  END MakeLinkWithCombinedPath;


  PROCEDURE MakeTimeCodeLink( endOfPath : ARRAY OF CHAR; linkNum : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "groupnum tccode ", endOfPath, "I", linkNum);
  END MakeTimeCodeLink;


  PROCEDURE MakeConfigNumLink( endOfPath : ARRAY OF CHAR; linkNum : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "groupnum digconfig ", endOfPath, "I", linkNum);
  END MakeConfigNumLink;


  PROCEDURE MakeAnalysisLink( endOfPath : ARRAY OF CHAR; linkNum : LinkEnum );
  BEGIN
    MakeLinkWithCombinedPath( "analcode ", endOfPath, "C", linkNum );
  END MakeAnalysisLink;


  PROCEDURE MakeAnalLink( endOfPath : ARRAY OF CHAR; fieldType : CHAR;
                         linkNum : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "analcode ", endOfPath, fieldType, linkNum );
  END MakeAnalLink;


  PROCEDURE MakeFFTLink( endOfPath : ARRAY OF CHAR; fieldType : CHAR;
                         linkNum : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "analcode fftcode ", endOfPath, fieldType,
                              linkNum );
  END MakeFFTLink;



  PROCEDURE MakeGroupNumLink( endOfPath : ARRAY OF CHAR; linkNum : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "groupnum ", endOfPath, "I", linkNum);
  END MakeGroupNumLink;


  PROCEDURE MakeGroupCharLink( endOfPath : ARRAY OF CHAR; linkChar : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "groupnum ", endOfPath, "C", linkChar);
  END MakeGroupCharLink;


  PROCEDURE MakeMontNumLink( endOfPath : ARRAY OF CHAR; linkNum : LinkEnum);
  BEGIN
    MakeLinkWithCombinedPath( "groupnum montcode ", endOfPath, "I", linkNum);
  END MakeMontNumLink;


  PROCEDURE MakeArrayOfLinks
            (    stemStr : ARRAY OF CHAR;        (* link path; digits after *)
             VAR linkArray : ARRAY OF DbaseTable.TableLink;       (* links *)
                 linkType : CHAR;                (* N, I, C etc. *)
                 errorStr : ARRAY OF CHAR;       (* error message string *)
             VAR nFound : CARDINAL               (* out - links used *)
            );
    VAR
      indx : CARDINAL;
      zoomPath : ARRAY [0..50] OF CHAR;          (* room for 5 zooms *)
      suffix : ARRAY [0..2] OF CHAR;
      ok : BOOLEAN;
  BEGIN
    nFound := 0;
    ok := TRUE;
    FOR indx := 0 TO HIGH(linkArray) DO
      StrEdit2.CardinalToZeroStr( indx+1, 2, suffix );
      (* make up the complete zoom path *)
      M2Strings.Concat( stemStr, suffix, zoomPath);
      ok := ok AND MakeOptionalLink( zoomPath, linkType, linkArray[ indx] );
      IF ok THEN
        nFound := indx+1;
      END; (* if ok *)
    END; (* for indx *)
    IF ( nFound = 0 ) THEN
      PassError.FatalError2( "Dictionary has been altered; can't link to ",
                              errorStr );
    END; (* if nFound *)
  END MakeArrayOfLinks;


  PROCEDURE PreInitLinks( VAR links : ARRAY OF DbaseTable.TableLink);
    (* This is so that any links which are not later set up with *)
    (* MakeTableLink will be properly disposable by CleanupLists. *)
    VAR
      i : CARDINAL;
      dumBool : BOOLEAN;
  BEGIN
    FOR i := 0 TO HIGH(links) DO
      dumBool := DbaseTable.MakeTableLink( channelTable, "", " ", links[ i] );
    END; (* for i *)
  END PreInitLinks;

  PROCEDURE MakeForeignLinks;
  BEGIN
    MakeRequiredEnumLink( "groupnum fornkind", "C", foreignKindLink);
    IF NOT nativeMode THEN
      MakeRequiredEnumLink( "groupnum fornfile", "C", foreignFileLink);
  		MakeRequiredEnumLink( "signal fornscale", "I", foreignScaleLink);
    END;
  END MakeForeignLinks;


BEGIN (* procedure InitLinks *)
  EnvironUtils.ReadEnvironment( "PASSDATA", passDataEnvironVar);
  IF PosUtils.IsBlank(passDataEnvironVar) THEN
    StrEdit.AssignStr( " === %P in path but PASSDATA not defined! === ",
                       passDataEnvironVar)
  END;
  nativeMode := PosUtils.IsBlank(PassOptions.OPT.foreignFile);

  digiSetup     := PDSMode.digsMode = PDSMode.SetupDigi;

  genVSetup     := PDSMode.digsMode = PDSMode.SetupGenV;

  smoothSetup   := genVSetup AND (PGVMode.genVMode = PGVMode.SetSmoothVars);

  montageNeeded := TRUE;
  varSpecsInUse := smoothSetup;


  (**** Note that montageNeeded is also used later to turn on "wantedNow"   *)
  (***  for all defined channels; if it is redefined more narrowly, another *)
  (***  mechanism must be found to do this during digitization setup.       *)

  channelTable := channelTablePassed;
  PreInitLinks( lotsaLinks);
  PreInitLinks( zcBandLinks);
  PreInitLinks( dzBandLinks);
  PreInitLinks( fftBandLinks);
  PreInitLinks( passVarLinks );
  PreInitLinks( passFreqLinks );
  PreInitLinks( montChanLinks );
  PreInitLinks( montNameLinks );
  PreInitLinks( alarmThreshLinks );

  MakeForeignLinks;

  MakeOptionalCharEnumLink("studycode", studyCLink);
  MakeOptionalCharEnumLink("condcode",  conditionCLink);

  MakeRequiredEnumLink( "signal samplefreq", "I", sampFreqLink);
  MakeRequiredEnumLink( "signal samplerang", "I", sampRangeLink);
	MakeRequiredEnumLink( "signal centerdisp", "N", centerDispLink);
  MakeRequiredEnumLink( "signal lofilter",   "N", loFilterLink);
  MakeRequiredEnumLink( "signal hifilter",   "N", hiFilterLink);
  MakeRequiredEnumLink( "signal filteron",   "C", filterOnLink);
  MakeRequiredEnumLink( "calibscale",        "N", calibScaleLink);
	MakeRequiredEnumLink( "caloffset",         "N", calibOffsetLink);
  IF montageNeeded THEN
    MakeRequiredEnumLink( "uvperdisp",         "I", uVPerDispLink);
  END;
  MakeRequiredEnumLink( "datapath digpath",  "C", digPathLink);
  MakeRequiredEnumLink( "datapath analpath", "C", analPathLink);
  MakeRequiredEnumLink( "datapath smoopath", "C", smooPathLink);
  MakeRequiredEnumLink( "datapath scorepath","C", scorePathLink);

  (* Used to distinguish & count unique subjects; also goes in DTChannels: *)
  MakeOneOfSeveralOptionalLinks( "subjnum", subjectIDLink);

  (* If name is not available, use number for ID string. *)
  (* If electrode name is not available, use signal code. *)
  MakeOneOfSeveralOptionalLinks( "subjnum lastname\subjnum", subjectLink);
  MakeOneOfSeveralOptionalLinks( "subjnum label", subjectLabelLink);
  MakeOneOfSeveralOptionalLinks( "electrode\signal",         signalLink);
  (* Perhaps these should be optional:? *)
  MakeRequiredEnumLink( "signal source", "C", sourceLink);
  MakeRequiredEnumLink( "signal reference", "C", refLink);

  (* make analysis specification links *)

  (* pan specification variables *)
  MakeAnalLink( "",           "C", analCodeLink );
  MakeAnalLink( "epochlengt", "N", epochLenLink );
  MakeAnalLink( "zcspecs",    "C", panCodeLinkZC );
  MakeAnalLink( "dzspecs",    "C", panCodeLinkDZ );
  MakeAnalLink( "zcspecs filterlow",  "N", filterLowZCLink );
  MakeAnalLink( "zcspecs filterhigh", "N", filterHighZCLink);
  MakeAnalLink( "zcspecs smoothcons", "N", smoothConsZCLink);
  MakeAnalLink( "dzspecs filterlow",  "N", filterLowDZLink );
  MakeAnalLink( "dzspecs filterhigh", "N", filterHighDZLink);
  MakeAnalLink( "dzspecs smoothcons", "N", smoothConsDZLink);

  MakeFFTLink( "",  "C", fftCodeLink);
  MakeFFTLink( "shape",      "N", fftShapeLink);
  MakeFFTLink( "pcentzero",  "N", fftPcent0Link);
  MakeFFTLink( "pcenttaper", "N", fftPcentTaperLink);
  MakeFFTLink( "pcentfull",  "N", fftPcent100Link);
  MakeFFTLink( "durwindow",  "N", fftDurWindowLink);
  MakeFFTLink( "duroverlap", "N", fftDurOverlapLink);
  MakeFFTLink( "splitspec",  "C", fftSplitSpecLink);
  MakeFFTLink( "normalize",  "C", fftNormalizeLink);


  MakeRequiredEnumLink( "groupnum tccode",            "C", tcCodeLink   );
  MakeRequiredEnumLink( "groupnum tccode tcOldOrNew", "C", tcOldNewLink );
  MakeRequiredEnumLink( "groupnum tccode tcFormat",   "C", tcFormatLink );
  MakeRequiredEnumLink( "groupnum tccode tcPulseWid", "N", tcPulseWidthLink );
  MakeRequiredEnumLink( "groupnum tccode tcNonPulse", "N", tcNonPulseLink );
  MakeRequiredEnumLink( "groupnum tccode tcZeroPuls", "N", tcZeroPulseLink );
  MakeRequiredEnumLink( "groupnum tccode tcOnePulse", "N", tcOnePulseLink );
  MakeGroupNumLink(    "tcstart",     tcStartLink      );
  MakeTimeCodeLink( "tcinterval",  tcIntervalLink   );
  MakeTimeCodeLink( "tcnumbits",   tcNumBitsLink    );
  MakeTimeCodeLink( "tcExtraInt",  tcExtraIntLink   );
  MakeTimeCodeLink( "tcExtraWid",  tcExtraWidthLink );

  IF montageNeeded THEN
    MakeMontNumLink( "montdur",    montDurLink);
    MakeMontNumLink( "labelwidth", montLabWidthLink);
    MakeMontNumLink( "alarmfreq",  montAlarmFreqLink);
    MakeMontNumLink( "alarmdur",   montAlarmDurLink);
    MakeMontNumLink( "alarmsleep", montAlarmSleepLink);
		MakeRequiredEnumLink( "groupnum montcode invert", 'C', montInvertLink);

    MakeArrayOfLinks(     "groupnum montcode montchan", montChanLinks,
                             'C', "montage channel fields", lastMontChanLink );
    MakeArrayOfLinks(     "groupnum montcode montname", montNameLinks,
                             'C', "montage name fields", lastMontNameLink );
    MakeArrayOfLinks(     "groupnum montcode althresh", alarmThreshLinks,
                             'I', "montage alarm threshold fields", lastAlarmThreshLink );
  END; (* if montageNeeded *)

  MakeGroupCharLink( "groupnum",  groupNameLink);
  MakeGroupCharLink( "comments1", comment1Link);
  MakeGroupCharLink( "comments2", comment2Link);
  MakeGroupCharLink( "cmdline1",  cmdLine1Link);
  MakeGroupCharLink( "cmdline2",  cmdLine2Link);
  MakeGroupCharLink( "studycode", studyGLink);
  MakeGroupCharLink( "condcode",  conditionGLink);

  MakeGroupNumLink( "speedup",    speedupLink);
  MakeGroupNumLink( "duration",   durationLink);

  IF NOT digiSetup THEN
    MakeGroupNumLink( "duranal",    analDurationLink);
    MakeLinkWithCombinedPath( "groupnum ", "starttime", "N", startTimeLink );
  END;

  MakeConfigNumLink("dmabufreq",  dmaBufsPerSecLink);
  MakeConfigNumLink("fifobufreq", fifoBufsPerSecLink);
  MakeConfigNumLink("dmabuftot",  dmaBufTotLink);
  MakeConfigNumLink("fifobuftot", fifoBufTotLink);

  MakeConfigNumLink("filebufsiz", fileBufSizLink);
  MakeConfigNumLink("baseaddr",   baseAddrLink);
  MakeConfigNumLink("intdevice",  intDeviceLink);
  MakeConfigNumLink("dmachan1",   dmaChan1Link);
  MakeConfigNumLink("dmachan2",   dmaChan2Link);

  MakeArrayOfLinks( "analcode zcspecs bandcode band", zcBandLinks,
                    'N', "zero crossing PAN band fields", lastZcBandLink );

  MakeArrayOfLinks( "analcode dzspecs bandcode band", dzBandLinks,
                    'N', "derivative PAN band fields", lastDzBandLink );

  MakeArrayOfLinks( "analcode fftcode bandcode band", fftBandLinks,
                    'N', "FFT freq band fields", lastFFTBandLink );

  IF varSpecsInUse THEN
    MakeArrayOfLinks( "pansummary variabls", passVarLinks,
                    'C', "output variable fields", lastPassVarLink );
    MakeArrayOfLinks( "pansummary freqband", passFreqLinks,
                    'C', "output frequency band fields", lastPassFreqLink );
    MakeRequiredEnumLink( "pansummary", 'C', panSummaryLink );
    IF lastPassVarLink # lastPassFreqLink THEN
      PassError.FatalError1(
      "In pandisp, number of variable and frequency specs must match" );
    END;
  END;

END InitLinks;


PROCEDURE CleanupLists;
  (* dispose of lists used in table processing. *)

  PROCEDURE DisposeLinks( VAR links : ARRAY OF DbaseTable.TableLink);
    VAR
      i : CARDINAL;
  BEGIN
    FOR i := 0 TO HIGH(links) DO
      DbaseTable.DisposeTableLink( links[ i]);
    END; (* for i *)
  END DisposeLinks;

BEGIN (* procedure CleanupLists *)
  DisposeLinks( lotsaLinks);
  DisposeLinks( zcBandLinks);
  DisposeLinks( dzBandLinks);
  DisposeLinks( fftBandLinks);
  DisposeLinks( passVarLinks );
  DisposeLinks( passFreqLinks );
  DisposeLinks( montChanLinks );
  DisposeLinks( montNameLinks );
  DisposeLinks( alarmThreshLinks);
  DbaseTable.DisposeTable( channelTable);
  PDSTable.DisposeTableLists;
END CleanupLists;


(* The following GetEnum.. procs assume that globals linkRow and errMsg *)
(* have been set to the row through which the link is made, and an *)
(* error string which will identify the location of the error if any. *)

PROCEDURE GetEnumLinkedString
          (     linkNum    : LinkEnum;        (* in - ref to field. *)
            VAR result     : ARRAY OF CHAR    (* out *)
          )                : BOOLEAN;         (* found. *)
  (* NOTE: the dict field type cannot be numeric, or pgm will fail. *)
BEGIN
  IF (NOT nativeMode) AND (linkNum IN nativeOnlyEnumLinks) THEN
    StrEdit.AssignStr("", result);
    RETURN TRUE;
  END; (* if nativeMode *)
  RETURN DbaseTable.GetAndValidateLinkedData
          ( channelTable, linkRow, lotsaLinks[linkNum], errMsg, result);
END GetEnumLinkedString;


PROCEDURE GetEnumLinkedCard
          (     linkNum    : LinkEnum;        (* in - ref to field. *)
            VAR result     : CARDINAL         (* out *)
          )                : BOOLEAN;         (* found & in range. *)
BEGIN
  IF (NOT nativeMode) AND (linkNum IN nativeOnlyEnumLinks) THEN
    result := 0;
    RETURN TRUE;
  END; (* if nativeMode *)
  RETURN DbaseTable.GetAndValidateLinkedData
          ( channelTable, linkRow, lotsaLinks[linkNum], errMsg, result);
END GetEnumLinkedCard;


PROCEDURE GetOptionalEnumLinkedString
          (     linkNum    : LinkEnum;        (* in - ref to field. *)
            VAR result     : ARRAY OF CHAR    (* out *)
          )                : BOOLEAN;         (* found. *)
  VAR
    fieldHead : DbaseDictionary.FieldHeader;     (* not used *)
  (* The dict field type can be of any type, or the link may not exist. *)
  (* Does NOT use errMsg, because not an error if no link. *)
BEGIN
  RETURN DbaseTable.GetLinkedData( channelTable, linkRow,
                    lotsaLinks[linkNum], fieldHead, result);
END GetOptionalEnumLinkedString;


PROCEDURE GetLinkedReal
          (     link       : DbaseTable.TableLink;   (* in - ref to field. *)
            VAR result     : REAL                   (* out *)
          )                : BOOLEAN;                (* found & in range. *)
  (* Note: treats blank as zero real string. *)
BEGIN
  RETURN DbaseTable.GetAndValidateLinkedData
          ( channelTable, linkRow, link, errMsg, result);
END GetLinkedReal;


PROCEDURE GetLinkedCard
          (     link       : DbaseTable.TableLink;   (* in - ref to field. *)
            VAR result     : CARDINAL                (* out *)
          )                : BOOLEAN;                (* found & in range. *)
  (* Note: treats blank as zero cardinal. *)
BEGIN
  RETURN DbaseTable.GetAndValidateLinkedData
          ( channelTable, linkRow, link, errMsg, result);
END GetLinkedCard;


PROCEDURE GetLinkedString
          (     link       : DbaseTable.TableLink;    (* in - ref to field. *)
            VAR result     : ARRAY OF CHAR    (* out *)
          )                : BOOLEAN;         (* found & in range. *)
  (* retrieve string from link *)
  VAR
    fieldHead : DbaseDictionary.FieldHeader;     (* not used *)
BEGIN
  RETURN DbaseTable.GetLinkedData( channelTable, linkRow,
                    link, fieldHead, result);
END GetLinkedString;


PROCEDURE GetEnumLinkedReal
          (     linkNum    : LinkEnum;        (* in - ref to field. *)
            VAR result     : REAL            (* out *)
          )                : BOOLEAN;         (* found & in range. *)
BEGIN
  IF (NOT nativeMode) AND (linkNum IN nativeOnlyEnumLinks) THEN
    result := 0.0;
    RETURN TRUE;
  END; (* if nativeMode *)
  RETURN GetLinkedReal( lotsaLinks[ linkNum], result);
END GetEnumLinkedReal;




PROCEDURE ValidateARow
          (     chan         : PassTypes.ChannelRange;
                rowNum       : CARDINAL          (* row in table, 1-based *)
          )                  : BOOLEAN;
  (* Get linked data values for calling routine (for a particular row). *)
  (* Set these values into DTChannels variables for this channel. *)
  (* Returns false if validation error on any data. *)

  (* Assumes that the rows are being presented in row sequence, since *)
  (* it does initialization on row 1 and post-op on final row. *)
  (* On first row, get linked data values, set into DTConfig variables.*)
  (* After last row, does final validation of cumulative sample rate. *)

  VAR
    chanStr    : ARRAY [0..2] OF CHAR; (* used in making errMsg. *)
    analCodeIsBlank : BOOLEAN;
    CTI : DTChannels.ChannelTempInfoType;
    dumcard : CARDINAL;
    dumbool : BOOLEAN;
    nyquistFreq : REAL;


  PROCEDURE InitBeforeFirstRow() : BOOLEAN;
    VAR
      chan : PassTypes.ChannelRange;
  BEGIN
    chanSeq    := 0;
    DTPanSpecs.InitPanSpecs;
    nChansWithNoDigFile := 0;
    nDistinctPaths := 0;
    nDistinctZC := 0;
    nDistinctDZ := 0;
    nDistinctFFT := 0;
    variableSelected := FALSE;

    WITH DTChannels.CHI DO
      FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
        WITH ChannelInfo[chan] DO
          OCH.inUse := FALSE;        (* pre-initialize info *)
          OCH.saveDigData := FALSE;
          OCH.doAnalysis  := FALSE;
          OCH.wantedNow   := FALSE;
        END; (* with ChannelInfo *)
        ChanNums[ chan] := 0;
      END; (* for chan *)
    END; (* with DTChannels.CHI *)

    IF   NOT GetGroupLinks() OR
         NOT GetTimeCodeSpecs()
    THEN
      RETURN FALSE;
    END; (* if NOT *)
    firstNonBlank := TRUE;            (* Used to allocate output var mem *)
    RETURN TRUE;
  END InitBeforeFirstRow;


  PROCEDURE CheckForNewString
            ( VAR string     : ARRAY OF CHAR;        (* in - str to test *)
              VAR hashArray  : ARRAY OF CARDINAL;    (* in/out - hashes. *)
              VAR nDistinct  : CARDINAL;             (* in/out *)
              VAR indexOfThis: CARDINAL              (* out: same as which? *)
            )                : BOOLEAN;              (* new string? *)
    (* Returns FALSE if this is the same as a previous occurence; if so,
       indexOfThis tells which occurence. If it is new, then nDistinct will
       be incremented and indexOfThis will be set equal to it.
    *)
    VAR
      h1, h2, h3, hTot : CARDINAL;
      index, i         : CARDINAL;
  BEGIN
    Hash.ComputeAdr( SYSTEM.ADR(string), M2Strings.Length(string), h1, h2, h3);
      (*$R-*)
    hTot := h1 + h2 + h3;  (* simplified hash; no overflow check *)
      (*$R=*)
    FOR index := 1 TO nDistinct DO
      IF hTot = hashArray[index] THEN
        indexOfThis := index;
        RETURN FALSE;
      END;
    END;
    INC( nDistinct);
    hashArray[ nDistinct] := hTot;
    indexOfThis := nDistinct;
    RETURN TRUE;
  END CheckForNewString;


   PROCEDURE GetEnumLinkedPath
            (     linkNum    : LinkEnum;        (* in - ref to field. *)
                  checkPath  : BOOLEAN;         (* in - whether to lookup *)
                  pathDescrip: ARRAY OF CHAR;   (* in - describe in err msg. *)
              VAR result     : ARRAY OF CHAR;   (* out *)
              VAR driveLetter: CHAR             (* out *)
            )                : BOOLEAN;         (* found & is ok path *)
    CONST
      DriveLetterPos = 0;
      ColonPos       = 1;
      FirstPathPos   = 2;
      MinimumFullPathLength = 4;       (* D:\X *)
      ColonChar      = ":";
      BackslashChar  = "\";
			SpaceChar = " ";
    VAR
      testName : ARRAY [0..100] OF CHAR;
      dumIndex : CARDINAL;
      msgStr   : ARRAY [0..200] OF CHAR;
      erms     : StringIO.ErrorMessage;
  BEGIN (* proc GetEnumLinkedPath *)
    IF NOT GetEnumLinkedString( linkNum, result) THEN
      RETURN FALSE;
    END;
    IF PosUtils.IsBlank(result) THEN
      StrEdit.SetLength( result, 0);
      driveLetter := " ";
    ELSE
      StrEdit.CAPstr( result);
      StrEdit.ReplaceStr("%S", CTI.subjectID, result);
      StrEdit.ReplaceStr("%T", CTI.studyCode, result);
      StrEdit.ReplaceStr("%C", CTI.condCode, result);
      StrEdit.ReplaceStr("%P", passDataEnvironVar, result);
      StrEdit.CAPstr( result);
      Environ2.NormalizePath( result); (* ensures ends in colon or backslash *)
      driveLetter := result[DriveLetterPos];
      IF checkPath THEN
        IF CheckForNewString( result, pathHash, nDistinctPaths, dumIndex) THEN
          StrEdit2.Concat4( result, pathDescrip, " file path, specified ",
                            errMsg, msgStr);
          IF result[ColonPos] # ColonChar THEN
            PassError.MessageBox2( msgStr,
              ", does not explicitly specify the drive letter. It must");
            RETURN FALSE;
          END;
          M2Strings.Concat(result, "PASS!!!!.TMP", testName);
          IF NOT Environ2.ValidFilename( testName, erms) THEN
            IF erms = StringIO.PathNotFound THEN
              IF (M2Strings.Length(result) < MinimumFullPathLength) OR
                 (result[FirstPathPos] # BackslashChar)
              THEN
                PassError.MessageBox3( msgStr,
                 ", does not exist and is not specified completely (example ",
                 "D:\XXX\YYYY). Therefore PASS will not try to create it");
              ELSIF PassError.AskYesNo( msgStr,
                       ", does not exist. Do you want PASS to try to create it?")
              THEN
                IF Environ2.MakeDir( result, erms) THEN
                  (**** Kludge: MakeDir zapped the "\", so put it back: *)
                  StrEdit.Append( result, BackslashChar);
                  RETURN TRUE;
                END;
                PassError.ShowDosError( "Cannot create directory ", msgStr,
                                        erms);
              END;
            ELSE
              PassError.ShowDosError( "Cannot access directory ", msgStr,
                                      erms);
            END; (* if erms *)
            RETURN FALSE;
          END;
        END;
      END; (* if checkPath *)
    END; (* if PosUtils.IsBlank *)
    RETURN TRUE;
  END GetEnumLinkedPath;


  PROCEDURE GetEnumLinkedChoiceString2
            (     linkNum    : LinkEnum;        (* in - ref to field. *)
                  choice1,
                  choice2    : ARRAY OF CHAR;   (* input must match either *)
              VAR matches1   : BOOLEAN          (* out - 1st string matched *)
            )                : BOOLEAN;         (* out - found, matches one *)
    (* note: choice1,2 should be upper case, no blanks. *)
    (* Gets string from link, returns TRUE if it matches either choice. *)
    (* Sets matches1 depending on which one it matches. *)
    VAR
      string : DbaseDictionary.AnyFieldType;
      msg1   : ARRAY [0..100] OF CHAR;
  BEGIN
    IF NOT GetEnumLinkedString( linkNum, string) THEN
      RETURN FALSE;
    END; (* if NOT *)
    StrEdit.CrunchBlanks( string);
    StrEdit.CAPstr( string);
    matches1 := PosUtils.Equal( choice1, string);
    IF matches1 OR PosUtils.Equal( choice2, string) THEN
      RETURN TRUE;
    ELSE
      StrEdit2.Concat4( string, " is not a valid entry. Must be ", choice1,
                        " or ", msg1);
      RETURN Error3( msg1, choice2, ", ");
    END;
  END GetEnumLinkedChoiceString2;


  PROCEDURE MessageAboutStudyAndCondition() : BOOLEAN;
  BEGIN
    RETURN Error2(
      "If either Study Code or Condition Code is specified (not blank), ",
      "then both must be specified. Error is in ");
  END MessageAboutStudyAndCondition;



  PROCEDURE GetGroupLinks() : BOOLEAN;
    (* Done only before first row is processed. *)
    (* Retrieves the group and configuration information, *)
    (* including hardware and buffer information. *)
  (**** Very inefficient to access each config param separately. *)
    VAR
      iConfig : ConfigRange;
      configN : ARRAY ConfigRange OF CARDINAL;
      startTimeMinutes : REAL;
      dumBool : BOOLEAN;
      blankFornFile : BOOLEAN;
  BEGIN
    (** Note: DTConfig.COI.DigiDateTime and DTConfig.COI.AnalDateTime are set in PDSMain. *)
    IF NOT (
        GetEnumLinkedString( groupNameLink, DTConfig.COI.GroupName ) AND
        GetEnumLinkedString( comment1Link,  DTConfig.COI.Comment1  ) AND
        GetEnumLinkedString( comment2Link,  DTConfig.COI.Comment2  ) AND
        GetEnumLinkedString( studyGLink,     GroupStudyCode ) AND
        GetEnumLinkedString( conditionGLink, GroupCondCode  )
           )
    THEN
      RETURN FALSE;
    END;
    IF NOT (
        GetEnumLinkedString( cmdLine1Link,  cmdLineSup1  ) AND
        GetEnumLinkedString( cmdLine2Link,  cmdLineSup2  )
           )
    THEN
      RETURN FALSE;
    END;
    StrEdit.CrunchBlanks(cmdLineSup1);
    StrEdit.CrunchBlanks(cmdLineSup2);

    IF PosUtils.IsBlank( GroupStudyCode) # PosUtils.IsBlank( GroupCondCode) THEN
      RETURN MessageAboutStudyAndCondition();
    END;

    FOR iConfig := FirstConfigLink TO LastConfigLink DO
      IF NOT GetEnumLinkedCard( iConfig, configN[ iConfig]) THEN
        RETURN FALSE;
      END;
    END;

    IF digiSetup THEN
      DTConfig.COI.StartAnalSecs := 0L;
      DTConfig.COI.AnalDuration  := 0;          (* to trigger default, below. *)
    ELSE
      (* handle Real variable - not a config type *)
      IF (NOT GetEnumLinkedReal( startTimeLink, startTimeMinutes )) THEN
        RETURN FALSE;
      END;
      (* convert minutes into seconds *)
      DTConfig.COI.StartAnalSecs := Numbers.R8ToL( startTimeMinutes * 60. );
      (**** should validate AnalDuration against <= durationLink *)
      dumBool := GetEnumLinkedCard( analDurationLink, DTConfig.COI.AnalDuration );
    END;
    IF DTConfig.COI.AnalDuration = 0 THEN
      DTConfig.COI.AnalDuration := configN[ durationLink];        (* default *)
    END;

    (* Set values into some DTConfig.COI.xxx variables. *)
    (* Other DTConfig.COI variables are later computed in PDSLinks.InitDTConfig. *)

    DTConfig.COI.NumChannels            := PDSTable.nRowsInTable;

    (* The following will be accumulated with later calls to ValidateARow, *)
    (* channel by channel. *)
    DTConfig.COI.FIFOBufSize    := 0;
    DTConfig.COI.NumSubjectsInGroup := 0;  (* inc'd in CheckForDistinctSubject *)

    DTConfig.COI.DigDuration    := configN[ durationLink];

    DTConfig.COI.BaseAddress    := configN[ baseAddrLink];
    DTConfig.COI.DTDevice       := configN[ intDeviceLink];
    DTConfig.COI.DMA1           := configN[ dmaChan1Link];
    DTConfig.COI.DMA2           := configN[ dmaChan2Link];

    DTConfig.COI.DigFileBufSize := configN[ fileBufSizLink];
    IF nativeMode THEN
      DTConfig.COI.SpeedupFactor  := configN[ speedupLink];
    ELSE
      DTConfig.COI.SpeedupFactor := 1;
    END;

    DTConfig.COI.TotDMABufSeconds := configN[ dmaBufTotLink];
    DTConfig.COI.TotFIFOBufSeconds := configN[ fifoBufTotLink];
    DTConfig.COI.NDMABufsPerSec   := configN[ dmaBufsPerSecLink];
    DTConfig.COI.NFIFOBufsPerSec  := configN[ fifoBufsPerSecLink];

    CASE PDSMode.digsMode OF
        PDSMode.SetupDigi :
          DTConfig.COI.AnalysisMode := DTConfig.Digitization;
      | PDSMode.SetupAnal,
        PDSMode.SetupForn :
          DTConfig.COI.AnalysisMode := DTConfig.Analysis;
      | PDSMode.SetupGenV :
          DTConfig.COI.AnalysisMode := DTConfig.ReadData;
      ELSE
        PassError.MessageBox1("PASSINP.DAT file corrupted");
        RETURN FALSE;
    END;

    DTConfig.COI.ForeignFile := "";
    IF NOT GetEnumLinkedString( foreignKindLink, DTConfig.COI.ForeignKind) OR
       NOT (nativeMode OR
            GetEnumLinkedString( foreignFileLink, DTConfig.COI.ForeignFile))
    THEN
      RETURN FALSE;
    END;
    IF NOT nativeMode THEN
			(* don't CrunchBlanks because a LFN could be damaged. *)
      StrEdit.CutLeadingChars(" ", DTConfig.COI.ForeignFile);
      StrEdit.CutTrailingChars(" ", DTConfig.COI.ForeignFile);
      blankFornFile := PosUtils.IsBlank(DTConfig.COI.ForeignFile);
      IF PosUtils.IsBlank(DTConfig.COI.ForeignKind) THEN
        IF NOT blankFornFile THEN
          PassError.MessageBox2(
          "This is not a foreign group; you are accessing it with high ",
          "authorization and should not have filled in Foreign File Name");
          RETURN FALSE;
        END; (* if NOT *)
      ELSIF blankFornFile THEN
        PassError.MessageBox2("To process foreign file data, you must have ",
          "a valid Foreign File Name in the group record");
        RETURN FALSE;
      END; (* if PosUtils.IsBlank *)
    END; (* if *)
    RETURN TRUE;
  END GetGroupLinks;

  PROCEDURE GetTimeCodeSpecs() : BOOLEAN;
    (*  Lookup and save specs. Not required. Only called for first channel. *)
    VAR
      tcCode : ARRAY [0..10] OF CHAR;
  BEGIN
    IF NOT GetEnumLinkedString( tcCodeLink, tcCode) OR
       PosUtils.IsBlank(tcCode)  (* if foreign, this will trap. *)
    THEN
      DTimeCode.TCI.Decoding := FALSE;
      DTimeCode.TCI.Generating := FALSE;
      DTimeCode.TCI.StartTC := 0;          (* default starting time code. *)
      DTimeCode.TCI.CurrentTC := 0;
      RETURN TRUE;
    END; (* if NOT *)

    IF NOT
      (GetEnumLinkedChoiceString2( tcOldNewLink, "OLD", "NEW",
                                   DTimeCode.TCI.Decoding)
      AND
       GetEnumLinkedChoiceString2( tcFormatLink, "BCD", "BIN",
                                   DTimeCode.TCI.BCD))
    THEN
      RETURN FALSE;
    END; (* if NOT *)
    DTimeCode.TCI.Generating := NOT DTimeCode.TCI.Decoding;
    (* Since tcCode existed, all the other fields are required. *)
    IF NOT (GetEnumLinkedCard( tcStartLink, DTimeCode.TCI.StartTC   )
        AND GetEnumLinkedCard( tcIntervalLink, DTimeCode.TCI.Interval  )
        AND GetEnumLinkedCard( tcNumBitsLink,  DTimeCode.TCI.NumBits   )
        )
    THEN
      RETURN FALSE;
    END;
    IF NOT(GetEnumLinkedReal( tcPulseWidthLink, DTimeCode.TCI.PulseWidth)
       AND GetEnumLinkedCard( tcExtraIntLink,   DTimeCode.TCI.ExtraWhen )
       AND GetEnumLinkedCard( tcExtraWidthLink, DTimeCode.TCI.ExtraSpace)
          )
    THEN
      RETURN FALSE;
    END; (* if NOT *)

    IF NOT (GetEnumLinkedReal( tcZeroPulseLink, zeroLevelTC)
       AND  GetEnumLinkedReal( tcOnePulseLink,  oneLevelTC)
       AND  GetEnumLinkedReal( tcNonPulseLink,  noneLevelTC)
       )
    THEN
      RETURN FALSE;
    END; (* if NOT *)

    (**** FOR now, just default time code channels (in & out) to 0 *)
    DTimeCode.TCI.DAChanOut := 0;
    DTimeCode.TCI.ADChanIn := 0;

    RETURN TRUE;
  END GetTimeCodeSpecs;



  PROCEDURE ValidateAnalSpecs() : BOOLEAN;
    (* if returns TRUE, then analCodeIsBlank will be accurate on exit. *)

    VAR
      analCode, panCodeZC, panCodeDZ, fftCode : DbaseDictionary.AnyFieldType;
      blankZC, blankDZ, blankFFT : BOOLEAN;
      panSpec : DTPanSpecs.PanSpecType;
      prevPanSpecPtr : DTPanSpecs.PanSpecPtrType;
      description : ARRAY [0..15] OF CHAR;
      samFreq : CARDINAL;

      (* The following two keep track of array allBands: *)
      firstBandIndex, newBandCount : CARDINAL;

    PROCEDURE ErrTooManyBands() : BOOLEAN;
    BEGIN
      RETURN Error1(
"There are too many zero-cross plus derivative plus FFT frequency bands combined, ");
    END ErrTooManyBands;


    PROCEDURE TestFreqBands
              ( VAR bandLinks : ARRAY OF DbaseTable.TableLink; (* in *)
                    nLinks    : CARDINAL;      (* in - # links defined *)
                VAR count     : CARDINAL       (* out - # of freq bands. *)
              )               : BOOLEAN;       (* out - bands are ok? *)
      (* Test the frequency band limits to see if they follow these rules:
          1) First value must be zero.
          2) Zero or EOList terminates the list.
          3) non-zero values after terminating zero are not permitted.
        Output value "count" is only valid if there are no errors found.
        Stop checking if data corrupted, or after first repeatable error.

        NOTE: there is an implicit upper limit to the last frequency band.
        This limit is half the sample rate. This limit cannot be explicitly
        specified, but is added to the output band limit array.
      *)

      VAR
        thisBand, prevBand : DTPanSpecs.APanBand;
        freqIndex : CARDINAL;

      PROCEDURE BandErr( str1, str2 : ARRAY OF CHAR) : BOOLEAN;
      BEGIN
        RETURN Error3( str1, description, str2);
      END BandErr;

    BEGIN
      count := 1;
      thisBand := 0.0;

      panSpec.PSP.allBands[firstBandIndex] := 0.0;
      freqIndex := 0;
      WHILE (freqIndex < nLinks) AND (freqIndex < count + 2) DO
        (* purpose of the second comparison on previous line:
           If we've had several zero bands at the end, don't try the user's
           patience by checking all the rest; takes a long time!
         *)
        INC(freqIndex);
        prevBand := thisBand;
        (* note that bandLinks is open array, so use index-1: *)
        IF NOT GetLinkedReal( bandLinks[ freqIndex-1], thisBand) THEN
          RETURN FALSE;
        END;
        IF freqIndex =1 THEN
          IF panSpec.PSP.allBands[firstBandIndex] # 0.0 THEN
            RETURN BandErr( "First ", " frequency band is not 0, ");
          END;
        ELSIF thisBand > 0.0 THEN
          INC(count);
          IF thisBand <= prevBand THEN
            RETURN BandErr( "The ", " frequency bands are out of order, ");
          END;
          IF (freqIndex > 2) AND (prevBand = 0.0) THEN
            RETURN BandErr( "Terminating 0. for ",
                    " frequency band is followed by non-zero value, ");
          END;
          IF firstBandIndex + count > HIGH(panSpec.PSP.allBands) THEN
            (* we have to leave one band free at the end for "upper limit". *)
            RETURN ErrTooManyBands();
          END;
          panSpec.PSP.allBands[ firstBandIndex + count - 1] := thisBand;
        END; (* if freqIndex *)
      END; (* while *)
      newBandCount := count;
      RETURN TRUE;
    END TestFreqBands;


    PROCEDURE CheckUpperLimit() : BOOLEAN;
      (* Checks the start of the last freq band, sets the end of that
        band to the Nyquist frequency.
        Also advances "firstBandIndex".
      *)
      VAR
        nyquistIndex : CARDINAL;
    BEGIN
      nyquistIndex := firstBandIndex + newBandCount;
      IF panSpec.PSP.allBands[ nyquistIndex-1] >= nyquistFreq THEN
        RETURN Error3( "A ", description,
" freq band limit is incorrect; it must be less than half the sample rate, ");
      END;
      panSpec.PSP.allBands[ nyquistIndex] := nyquistFreq;
      firstBandIndex := nyquistIndex + 1;
      RETURN TRUE;
    END CheckUpperLimit;


    PROCEDURE GetPrevPanSpecPtr( prevChan : CARDINAL);
    BEGIN
      IF NOT DTPanSpecs.GetSpecPtr( prevChan, prevPanSpecPtr) THEN
        HALT;                (* logic error; we just saved it! *)
      END;
    END GetPrevPanSpecPtr;


    PROCEDURE CopyBands( which : DTPanSpecs.BandTypeEnum) : BOOLEAN;
      (* Returns false (after erms) if not enough room to copy. *)
      VAR
        indexIn  : CARDINAL;
    BEGIN
      newBandCount := DTPanSpecs.BandCount( prevPanSpecPtr^, which);
      IF firstBandIndex + newBandCount > DTPanSpecs.MaxBands THEN
        RETURN ErrTooManyBands();
      END;
      indexIn := DTPanSpecs.BandOffset( prevPanSpecPtr^, which);
      LowLevel.Move(
          SYSTEM.ADR( prevPanSpecPtr^.PSP.allBands[ indexIn]),
          SYSTEM.ADR( panSpec.PSP.allBands[ firstBandIndex]),
          newBandCount * SYSTEM.SIZE(DTPanSpecs.APanBand)
          );
      RETURN TRUE;
    END CopyBands;


    PROCEDURE CheckForNewSpec
            ( VAR string     : ARRAY OF CHAR;        (* in - str to test *)
              VAR hashArray  : ARRAY OF CARDINAL;    (* in/out - hashes. *)
              VAR nDistinct  : CARDINAL;             (* in/out *)
              VAR indexArray : ARRAY OF CARDINAL     (* in/out *)
            )                : BOOLEAN;              (* new string? *)
      VAR
        prevIndex : CARDINAL;
    BEGIN
      IF CheckForNewString( string, hashArray, nDistinct, prevIndex) THEN
        indexArray[prevIndex] := chan;
        RETURN TRUE;
      END;
      GetPrevPanSpecPtr( indexArray[prevIndex]);
      RETURN FALSE;
    END CheckForNewSpec;


    PROCEDURE ValidatePanSpecs() : BOOLEAN;
    BEGIN
      IF blankZC # blankDZ THEN
        RETURN Error2(
          "If either zero crossing or derivative PAN specs are given, ",
          "then both must be. Error ");
      END;
      IF blankZC THEN
        firstBandIndex := 3;
        RETURN TRUE;
      END;
      firstBandIndex := 1;
      description := "zero crossing";
      WITH panSpec  DO           (* shorthand PSP *)
        (* If we've already read this pan specs record, don't have to re-read. *)
        IF CheckForNewSpec( panCodeZC, zcSpecHash, nDistinctZC, zcSpecChans)
        THEN
          IF NOT GetEnumLinkedReal( smoothConsZCLink, PSP.ZC.smoothCons) OR
            NOT GetEnumLinkedReal( filterLowZCLink,  PSP.ZC.filterLow)  OR
            NOT GetEnumLinkedReal( filterHighZCLink, PSP.ZC.filterHigh) OR
            NOT TestFreqBands( zcBandLinks, lastZcBandLink, PSP.ZC.nBands)
          THEN
            RETURN FALSE;
          END;
        ELSE
          PSP.ZC := prevPanSpecPtr^.PSP.ZC;
          IF NOT CopyBands( DTPanSpecs.Baseline) THEN
            RETURN FALSE;
          END;
        END;
        IF NOT CheckUpperLimit() THEN
          RETURN FALSE;
        END;

        description := "derivative";
        (* If we've already read this pan specs record, don't have to re-read. *)
        IF CheckForNewSpec( panCodeDZ, dzSpecHash, nDistinctDZ, dzSpecChans)
        THEN
          IF NOT GetEnumLinkedReal( smoothConsDZLink, PSP.DZ.smoothCons) OR
            NOT GetEnumLinkedReal( filterLowDZLink,  PSP.DZ.filterLow)  OR
            NOT GetEnumLinkedReal( filterHighDZLink, PSP.DZ.filterHigh) OR
            NOT TestFreqBands( dzBandLinks, lastDzBandLink, PSP.DZ.nBands )
          THEN
            RETURN FALSE;
          END;
        ELSE
          PSP.DZ := prevPanSpecPtr^.PSP.DZ;
          IF NOT CopyBands( DTPanSpecs.Deriv) THEN
            RETURN FALSE;
          END;
        END;
        IF NOT CheckUpperLimit() THEN
          RETURN FALSE;
        END;

        IF (PSP.DZ.filterLow  # PSP.ZC.filterLow) OR
          (PSP.DZ.filterHigh # PSP.ZC.filterHigh) OR
          (PSP.DZ.smoothCons # PSP.ZC.smoothCons)
        THEN
          RETURN Error3(
            "There is a temporary restriction: the derivative and zero ",
            "crossing PAN specs must have the same filter cutoff points ",
            "and smoothing constants. Error ");
        END;
      END; (* with panSpec *)
      RETURN TRUE;
    END ValidatePanSpecs;


    PROCEDURE ValidateFFTSpecs() : BOOLEAN;
      VAR
        subEpochLength : REAL;
        tolerance : REAL;
        percentFull : REAL;
        n1, n2 : CARDINAL;
        overlapRatio : REAL;
        splitSpecString : ARRAY [0..6] OF CHAR;  (* = exact, approx, or split *)
        normalizeChar : CHAR;

      PROCEDURE FFTError( str : ARRAY OF CHAR) : BOOLEAN;
      BEGIN
        RETURN Error2( str, ". Error in FFT specification ");
      END FFTError;


      PROCEDURE SplitStringEquals( str : ARRAY OF CHAR) : BOOLEAN;
      BEGIN
        RETURN PosUtils.EqualVal( splitSpecString, str);
      END SplitStringEquals;


      PROCEDURE ValidateFFTBands() : BOOLEAN;
        (* Check the frequency band limits.
          The frequency bin width is 1/windowDuration, with the first
          bin centered (not beginning) at zero, and the last bin centered
          at the nyquist frequency (so the first and last bins are actually
          narrower, in the 0-nyquist range, than the other bands.)
          Examples:
          With 4-sec windows, bands are
            0-.125, .125-.375, .375-.625, .625-.875, .875-1.125, etc..
          With 20-sec windows, bands are
            0-.025, .025-.075, .075-.125, etc...
        *)
        CONST
          (**** These should be derived from dictionary!!: *)
          BandDecimals  = 3;                     (***)
          LastDecimalPlace = 1.0E-3;             (***)
          BandNumWidth  = BandDecimals + 5;      (***)
          BandTolerance = 0.51 * LastDecimalPlace; (***)
        VAR
          band, iFFT : CARDINAL;
          bandEnd, bandNorm, deltaFreq : REAL;
          lastIndex, prevLastIndex : INTEGER;

        PROCEDURE BandError( str : ARRAY OF CHAR) : BOOLEAN;
          VAR
            numStr : ARRAY [0..20] OF CHAR;
            msg : ARRAY [0..100] OF CHAR;
        BEGIN
          Numbers2.RealToStr( bandEnd, BandDecimals, BandNumWidth, TRUE, numStr);
          M2Strings.Concat( numStr, str, msg);
          RETURN FFTError( msg);
        END BandError;

        PROCEDURE BandErrorTooClose() : BOOLEAN;
        BEGIN
          RETURN BandError( " Hz is too close to previous freqency band limit");
        END BandErrorTooClose;


      BEGIN (* procedure ValidateFFTBands *)
        WITH panSpec  DO           (* shorthand PSP *)
          deltaFreq := 1.0 / PSP.FFT.windowSecs;
          iFFT := DTPanSpecs.BandOffset( panSpec, DTPanSpecs.FFT);
          prevLastIndex := -1;
          FOR band := 1 TO PSP.FFT.nBands-1 DO
            (* We'll check the last band limit (Nyquist) later. *)
            bandEnd := PSP.allBands[iFFT + band];
            bandNorm := bandEnd / deltaFreq;
            IF bandNorm < 0.5 THEN
              (**** not allowed to split the first bin. *)
              RETURN BandErrorTooClose();
            END;
            IF PSP.FFT.bandSplitting = DTPanSpecs.SplitBands THEN
              (* (bandNorm = N + 0.5 would be an exact band boundary;
                anything larger means that a sliver of the next bin is used.)
              *)
              lastIndex := TRUNC(bandNorm + 0.4999999999999);
            ELSE
              (* We don't split the bands; either they are specified exactly,
                or they are rounded to the nearest band boundary.
                To be exact, bandNorm must be equal to N + 0.5.
                If not exact, everything from N to N + 0.999 gets treated the
                same as the exact value N + 0.5 (i.e. rounded to the nearest
                band limit).
              *)
              lastIndex := TRUNC(bandNorm);
              IF (PSP.FFT.bandSplitting = DTPanSpecs.ExactBands) AND
                (ABS(bandNorm-FLOAT(lastIndex) - 0.5) * deltaFreq  > BandTolerance)
              THEN
                RETURN BandError(
                  " Hz is not an exact frequency bin limit for this FFT specification");
              END;
            END;
            IF lastIndex = prevLastIndex THEN
              RETURN BandErrorTooClose();
            END;
            prevLastIndex := lastIndex;
          END; (* for band *)
          (* now check that last band is not too narrow. *)
          IF bandNorm > FLOAT(PSP.FFT.pointsPerWin DIV 2) - 0.5 THEN
            RETURN BandError(" Hz band limit is too high");
          END;
        END; (* with panSpec*)
        RETURN TRUE;
      END ValidateFFTBands;


    BEGIN (* procedure ValidateFFTSpecs *)
      IF blankFFT THEN
        RETURN TRUE;
      END;
      description := "FFT";
      WITH panSpec.PSP  DO           (* shorthand FFT *)
        (* If we've already read this fft specs record, don't have to re-read. *)
        IF CheckForNewSpec( fftCode, fftSpecHash, nDistinctFFT, fftSpecChans)
        THEN
          IF NOT (
              GetEnumLinkedReal( fftShapeLink,      FFT.shape) AND
              GetEnumLinkedReal( fftPcent0Link,     FFT.percentZero)  AND
              GetEnumLinkedReal( fftPcentTaperLink, FFT.percentTaper)  AND
              GetEnumLinkedReal( fftPcent100Link,   percentFull)  AND
              GetEnumLinkedReal( fftDurWindowLink,  FFT.windowSecs)  AND
              GetEnumLinkedReal( fftDurOverlapLink, FFT.overlapSecs) AND
              GetEnumLinkedString(fftSplitSpecLink, splitSpecString) AND
              GetEnumLinkedString(fftNormalizeLink, normalizeChar)
            )
          THEN
            RETURN FALSE;
          END;
          IF (FFT.shape # 0.0) AND ((FFT.shape < 1.0) OR (FFT.shape > 2.0)) THEN
            RETURN FFTError( "Shape must be between 1.0 and 2.0, or else 0.0");
          END;
          IF ABS(FFT.percentZero + FFT.percentTaper + percentFull - 100.0)  >
             REALTOL * 100.0
          THEN
            RETURN FFTError(
"The three % fields (amplitude=0, taper, and amplitude=1) must add up to 100%");
          END;
          overlapRatio := FFT.overlapSecs / FFT.windowSecs;
          IF overlapRatio < FFT.percentZero / 100.0 THEN
            (* This requirement is reasonable, and it simplifies the copying
              of overlapping points between windows (means we don't have
              to handle the case of zero-gain points overlapping.)
            *)
            RETURN FFTError(
           "Zero amplitude % (converted to seconds) must be less than overlap");
          END;
          IF overlapRatio >= 0.666 THEN
            (* This requirement ensures that each FFT is done before the
              following epoch has finished, which would make output
              file processing more difficult in DTPAN.
            *)
            RETURN FFTError( "Overlap must be less than 2/3 of window");
          END;
          (* Note: even though overlapSecs is not directly used in DTPAN1,
            is is kept in panSpecs so it will be available here, to copy
            into another channel's spec.
          *)

          StrEdit.CAPstr( splitSpecString);
          StrEdit.CrunchBlanks( splitSpecString);
          IF    SplitStringEquals( "EXACT") THEN
            FFT.bandSplitting := DTPanSpecs.ExactBands;
          ELSIF SplitStringEquals( "APPROX") THEN
            FFT.bandSplitting := DTPanSpecs.ApproxBands;
          ELSIF SplitStringEquals( "SPLIT") THEN
            FFT.bandSplitting := DTPanSpecs.SplitBands;
          ELSE
            RETURN FFTError(
              "Band handling spec must be 'exact', 'approx', or 'split'");
          END;

          FFT.normalizePower := CAP(normalizeChar) = "Y";
          IF NOT FFT.normalizePower AND (CAP(normalizeChar) # "N") THEN
            RETURN FFTError( "Normalize Power must be 'Y' or 'N'");
          END;

          IF NOT TestFreqBands( fftBandLinks, lastFFTBandLink, FFT.nBands)
          THEN
            RETURN FALSE;
          END;
        ELSE
          FFT := prevPanSpecPtr^.PSP.FFT;
          IF NOT CopyBands( DTPanSpecs.FFT ) THEN
            RETURN FALSE;
          END;
        END;
        IF NOT CheckUpperLimit() THEN
          RETURN FALSE;
        END;

        n1 := TRUNC( FFT.windowSecs * nyquistFreq + 0.5);
        FFT.pointsPerWin := n1 * 2;
        WHILE NOT ODD(n1) DO
          n1 := n1 DIV 2;
        END;
        IF n1 # 1 THEN
          RETURN FFTError(
          "The number of samples in Total window seconds must be a power of 2");
        END;
        IF FFT.pointsPerWin > 4096 THEN
          RETURN FFTError(
          "Number of samples in Total window seconds can't be greater than 4096");
        END;

        (**** I think the following check could be done more cleanly: *)
        subEpochLength := FFT.windowSecs - FFT.overlapSecs;
            (* we showed that this is positive when we checked overlapRatio *)
        tolerance := 1.0/nyquistFreq;
        n1 := TRUNC((epochLength - tolerance) /subEpochLength);
        n2 := TRUNC((epochLength + tolerance) /subEpochLength);
        IF (n2 # n1 + 1) OR
           ( Numbers.R8ToL(epochLength * FLOAT(samFreq) + 0.5) MOD
             VAL(LONGINT,n2) # 0L )
        THEN
          RETURN FFTError(
          "Epoch length must be an exact multiple of (Total window minus Overlap)");
        END;
        FFT.winsPerEpoch := n2;
      END;
      RETURN ValidateFFTBands();
    END ValidateFFTSpecs;


    PROCEDURE CheckDBFieldCount() : BOOLEAN;
      VAR
        prevIndex : CARDINAL;
    BEGIN
      IF ModBase3.MaxField <
         DTPanSpecs.VarsInPanHeader +
         panSpec.PSP.ZC.nBands * DTPanSpecs.VarsPerZCBand +
         panSpec.PSP.DZ.nBands * DTPanSpecs.VarsPerDZBand +
         panSpec.PSP.FFT.nBands* DTPanSpecs.VarsPerFFTBand
      THEN
        RETURN ErrTooManyBands();
      END;
      RETURN TRUE;
    END CheckDBFieldCount;

    PROCEDURE CalibScaleErr( analType, polarityNeeded : ARRAY OF CHAR ) : BOOLEAN;
      VAR
        errmsg : ARRAY [0..100] OF CHAR;
    BEGIN
      StrEdit2.Concat4(
        "Every channel that has a ", analType,
        " analysis specification must also have a ", polarityNeeded, errmsg);
      RETURN Error2(errmsg,  " calibration value (Full Scale uVolts). Error ");
    END CalibScaleErr;


  BEGIN (* procedure ValidateAnalSpecs *)
    IF NOT GetEnumLinkedString( analCodeLink, analCode ) THEN
      RETURN FALSE;
    END;
    M2Strings.Assign(analCode, CTI.analCode);   (* CTI.analCode is shorter *)

    analCodeIsBlank := PosUtils.IsBlank( analCode);
    IF analCodeIsBlank THEN
      RETURN TRUE;           (* no analysis, so no error. *)
    END;

    WITH DTChannels.CHI.ChannelInfo[chan] DO
      (* The following were set false when channel info was init'd. *)
      OCH.doAnalysis := TRUE;
      OCH.wantedNow  := TRUE;
    END;

    (* An analysis has been requested. There are 3 types of analysis:
      If Pan codes (both baseline and deriv) are specified,
      then a PAN analysis is done.
      If (together w/PAN, or separately) FFT is specified, then it is done.
      If neither is specified, then a DC analysis is done.
    *)

    WITH panSpec  DO           (* shorthand PSP *)
      IF NOT GetEnumLinkedString( panCodeLinkZC, panCodeZC ) OR
         NOT GetEnumLinkedString( panCodeLinkDZ, panCodeDZ ) OR
         NOT GetEnumLinkedString( fftCodeLink,   fftCode   ) OR
         NOT GetEnumLinkedReal(   epochLenLink,  PSP.epochLength)
      THEN
        RETURN FALSE;          (* file corruption? *)
      END;

      PSP.ZC.nBands := 0;
      PSP.DZ.nBands := 0;
      PSP.FFT.nBands:= 0;

      blankZC := PosUtils.IsBlank( panCodeZC );
      blankDZ := PosUtils.IsBlank( panCodeDZ );
      blankFFT:= PosUtils.IsBlank( fftCode);

      samFreq := DTChannels.CHI.ChannelInfo[chan].OCH.sampleFreq;

      (* If epoch length is not an integer, it must divide 1 second
        and be an integer number of samples. We know it's not zero
        b/c of GetEnumLinkedReal range checking.
      *)
      IF RealIsNotInteger( PSP.epochLength) THEN
        IF RealIsNotInteger( 1.0/PSP.epochLength) THEN
          RETURN Error1(
          "Either (epoch length) or 1/(epoch length) must be an integer. Error ");
        END;
        IF RealIsNotInteger( FLOAT(samFreq) * PSP.epochLength) THEN
          RETURN Error1(
          "Epoch length times sample frequency must be an integer. Error ");
        END;
      END;

      (* later, we may want to support negative calib for DC signals. *)
      IF CTI.calibrateScale <= 0.0 THEN
        RETURN CalibScaleErr("PAA, FFT, or DC", "positive");
      END;

      (* No pan or FFT specs at all, implies DC signal analysis *)
      PSP.DCsignal := blankZC AND blankDZ AND blankFFT;
      IF NOT PSP.DCsignal THEN
				IF CTI.calibOffset # 0.0 THEN
					RETURN Error2(
					  "DC offset (calib) must be blank or zero whenever ",
						" PAA or FFT analysis is specified. Error ");
				END;
        IF NOT( ValidatePanSpecs() AND
								ValidateFFTSpecs() AND
								CheckDBFieldCount() )
				THEN
					RETURN FALSE;
				END;
			END; (* IF PSP.DCsignal *)
    END; (* with panSpec *)
    DTPanSpecs.Put( chan, panSpec);
    RETURN TRUE;
  END ValidateAnalSpecs;


  PROCEDURE GetAndCheckVarSpecs() : BOOLEAN;
    (* Retrieve & validate the variable specs (for Genv, or for Digs output)*)
    (* Note: in PassDigs, the var specs are nested within analysis code. *)
    (* However, in PassGenv, var specs are at the channel level. *)
    VAR
      varSpecLine, freqSpecLine, result : DbaseDictionary.AnyFieldType;
      indx : CARDINAL;
      fieldHead : DbaseDictionary.FieldHeader;     (* find width *)
      allBlanks : BOOLEAN;

  BEGIN
    IF NOT varSpecsInUse THEN
      RETURN TRUE;
    END;

    (* In PassDigs, these are linked through AnalCode, so if that is *)
    (* blank then there is no activity here. *)
    IF digiSetup AND analCodeIsBlank THEN
      RETURN TRUE;
    END;

    (* all linked through pansummary - if blank, nothing to do. *)
    IF NOT GetEnumLinkedString( panSummaryLink, result ) THEN
      RETURN FALSE;
    END;
    IF PosUtils.IsBlank( result ) THEN
      RETURN TRUE;           (* no output summary record present *)
    END;

    (* Get sample field head to determine width of freq field for later use *)
    IF NOT DbaseTable.GetLinkedData( channelTable, linkRow,
                                    passFreqLinks[1], fieldHead, result)
    THEN
      RETURN Error1(
         "The record which PAN Summary code should zoom to, does not exist ");
    END;
    allBlanks := TRUE;

    (* for one pair of spec lines at a time, get database values and *)
    (* process them.  Errors are reported at the lower level. *)
    FOR indx := 1 TO lastPassFreqLink DO
      IF GetLinkedString( passFreqLinks[ indx ], freqSpecLine ) AND
         GetLinkedString( passVarLinks[ indx ], varSpecLine )
      THEN
        (* don't process if both var and freq lines are blank *)
        IF PosUtils.IsBlank( varSpecLine ) THEN
          IF NOT PosUtils.IsBlank( freqSpecLine ) THEN
            RETURN Error2(
            "In the variable selection screen, you listed frequency bands ",
            "without matching variables. Error ");
          END;
        ELSE
          allBlanks := FALSE;
          IF firstNonBlank THEN
            firstNonBlank := FALSE;              (* only do this once *)
            PassVSelect.InitVarMemory( fieldHead.FLD.width * lastPassFreqLink);
          END; (* if firstNonBlank *)
          IF NOT PassVSelect.ValidatePassOutputSpecs( chan, freqSpecLine,
                                                      varSpecLine, errMsg )
          THEN
            RETURN FALSE;
          END;
        END; (* if NOT *)
      ELSE
        RETURN FALSE;
      END; (* if GetLinkedString *)
    END; (* for indx *)
    IF NOT allBlanks THEN
      (* go ahead and save parsed specifications into data structures *)
      PassVSelect.LoadBandArrays( chan );
      variableSelected := TRUE;
    END; (* if NOT *)
    RETURN TRUE;
  END GetAndCheckVarSpecs;




  PROCEDURE CheckForDistinctSubject() : BOOLEAN;
    (* If this subject was not in a prev channel, increase the subj count.
      Note that the subjectNum field is not necessarily numeric.
      Return FALSE if subject ID not retrievable.
    *)
    VAR
      dumbool   : BOOLEAN;
  BEGIN
    IF NOT GetOptionalEnumLinkedString( subjectIDLink, CTI.subjectID) THEN
      RETURN Error1( "Missing subject identification ");
    END;
    StrEdit.CrunchBlanks(CTI.subjectID);
    dumbool := CheckForNewString( CTI.subjectID, subjHash,
                                  DTConfig.COI.NumSubjectsInGroup,
                                  CTI.subjectSeqNum);
    RETURN TRUE;
  END CheckForDistinctSubject;


  PROCEDURE GetStudyAndCondCodes() : BOOLEAN;
    VAR
      bothFieldsAreSame : BOOLEAN;

    PROCEDURE GetLinkOrDefault
              (     linkEnum : LinkEnum;         (* in *)
                VAR default  : ARRAY OF CHAR;    (* in *)
                VAR result   : ARRAY OF CHAR;    (* out *)
                    name     : ARRAY OF CHAR     (* in *)
              )              : BOOLEAN;
    BEGIN
      IF NOT GetOptionalEnumLinkedString( linkEnum, result) OR
         PosUtils.IsBlank( result)
      THEN
        bothFieldsAreSame := NOT bothFieldsAreSame;
        M2Strings.Assign( default, result);
        IF PosUtils.IsBlank(result) THEN
          RETURN Error2( name,
                        " is missing from both channel and group records, ");
        END;
      END;
      RETURN TRUE;
    END GetLinkOrDefault;

  BEGIN
    bothFieldsAreSame := TRUE;
    IF NOT GetLinkOrDefault( studyCLink, GroupStudyCode, CTI.studyCode,
                             "Study code")
    OR NOT GetLinkOrDefault( conditionCLink, GroupCondCode, CTI.condCode,
                             "Condition code")
    THEN
      RETURN FALSE;
    END;
    StrEdit.CrunchBlanks(CTI.studyCode);
    StrEdit.CrunchBlanks(CTI.condCode);
    IF NOT bothFieldsAreSame THEN
      RETURN MessageAboutStudyAndCondition();
    END;
    RETURN TRUE;
  END GetStudyAndCondCodes;



BEGIN (* procedure ValidateARow *)
  linkRow := rowNum;         (* used by GetEnumLinkString/Card. *)
  (* Create string for use in error messages: "in channel nn" *)

  errMsg := "in group record";
  IF (rowNum = 1) AND NOT InitBeforeFirstRow() THEN
    RETURN FALSE;
  END; (* if rowNum *)
  StrConv.CardinalToStr( chan, 2, chanStr);    (* used in error messages *)
  M2Strings.Concat( "in channel ", chanStr, errMsg);

  IF NOT GetStudyAndCondCodes() THEN
    RETURN FALSE;
  END;

  WITH DTChannels.CHI.ChannelInfo[chan] DO  (* shorthand is OCH *)

    IF NOT ( GetEnumLinkedCard( sampFreqLink,  OCH.sampleFreq) AND
             GetEnumLinkedReal( calibScaleLink, CTI.calibrateScale) AND
						 GetEnumLinkedReal( calibOffsetLink, CTI.calibOffset) AND
						 GetEnumLinkedReal( centerDispLink, CTI.centerDisp) AND
             GetEnumLinkedCard( sampRangeLink, OCH.rangePTPmV)
           )
    THEN
      RETURN FALSE;
    END;
    CTI.calibScaleOriginal := 0.0;
    IF NOT ( GetEnumLinkedReal( loFilterLink,  CTI.loFilterLimit) AND
             GetEnumLinkedReal( hiFilterLink, CTI.hiFilterLimit) AND
             GetEnumLinkedString( filterOnLink, CTI.filterOn)
           )
    THEN
      RETURN FALSE;
    END;
    nyquistFreq := FLOAT( OCH.sampleFreq) * 0.5; (* also used in ValidateAnalSpecs *)
    IF    NOT ScopMontage.ValidateLoFilterLimit(CTI.loFilterLimit, chan, dumcard)
       OR NOT ScopMontage.ValidateHiFilterLimit(CTI.hiFilterLimit, chan, dumcard)
    THEN
      RETURN Error2(
      "The low and high freq display filter cutoffs, in signal specification, must not ",
      "exceed 2.5% and 50%, respectively, of the sampling rate. Error ");
    END;

    StrEdit.CAPstr(CTI.filterOn);
    IF NOT PosUtils.Present( CTI.filterOn, " NLHB") THEN
      RETURN Error2(
      "The default Filter Toggle, in signal specification, must be ",
      "blank, N, L, H, or B");
    END;

    IF (DTConfig.COI.NFIFOBufsPerSec =0) OR (OCH.sampleFreq MOD DTConfig.COI.NFIFOBufsPerSec #0)
    THEN
      RETURN Error2(
"Number FIFO Bufs Per Second (in database DIGCONFG) must divide exactly into ",
"(be a divisor of) AD Converter Sample Frequency of each channel. Error ");
    END;

    IF NOT CheckForDistinctSubject() THEN
      RETURN FALSE;
    END;

    (* In checking file paths, the motto is: if in doubt, don't check it,
       because we don't want to force someone to have a path they don't need,
       and that might be on a non-available device:
			 We don't check digPath for foreign files because they might include a LFN
			 which is not supported here, and the path is assumed to pre-exist (i.e.
			 does not need creating.)
    *)
    IF NOT ( GetEnumLinkedPath( digPathLink, nativeMode AND NOT genVSetup, " digitized",
                                CTI.digFileName, OCH.driveLetters.dig)
             AND
             GetEnumLinkedPath( analPathLink, NOT genVSetup, " analysis",
                                CTI.analFileName, OCH.driveLetters.anal)
             AND
             GetEnumLinkedPath( smooPathLink, NOT genVSetup, " smooth",
                                CTI.smooFileName, OCH.driveLetters.smoo)
           )
    THEN
      RETURN FALSE;
    END;
    IF NOT   GetEnumLinkedPath( scorePathLink, TRUE, " scoring",
                                CTI.scorePathName, OCH.driveLetters.score)
    THEN
      RETURN FALSE;
    END;
    OCH.saveDigData := NOT PosUtils.IsBlank(CTI.digFileName);
    IF PosUtils.IsBlank( CTI.analFileName) OR
       PosUtils.IsBlank( CTI.smooFileName) OR
       PosUtils.IsBlank( CTI.scorePathName)
    THEN
      RETURN Error1(
      "The analysis, smooth, and scoring file paths must each be non-blank. Error ");
    END;

    IF montageNeeded  THEN
      (**** In redisplay mode, all digitized channels are wanted. *)
      (***  (later, should have it be only the ones in some montage. *)
      (*** Also in digitization, all digitized channels are wanted. *)
      OCH.wantedNow := TRUE;
      IF NOT GetEnumLinkedCard( uVPerDispLink, CTI.uVPerDisplay) THEN
        RETURN FALSE;
      END; (* if NOT *)
    END; (* if montageNeeded *)

    IF NOT ValidateAnalSpecs() OR NOT GetAndCheckVarSpecs() THEN
      RETURN FALSE;
    END;

    (* set the channel as being "inUse", since it passed all tests thus far. *)
    OCH.inUse := TRUE;
    IF NOT OCH.saveDigData THEN
      INC( nChansWithNoDigFile);
      IF OCH.wantedNow AND (DTConfig.COI.AnalysisMode = DTConfig.Analysis) THEN
        RETURN Error1(
"You requested reanalysis of digitized data but no digitization file path ");
      END;
    END;
  END; (* with DTChannels.CHI.ChannelInfo *)


  dumbool := GetOptionalEnumLinkedString( subjectLabelLink, CTI.subjectLabel );
  IF PosUtils.IsBlank( CTI.subjectLabel) THEN
    dumbool := GetOptionalEnumLinkedString( subjectLink, CTI.subjectLabel );
  END;
  dumbool := GetOptionalEnumLinkedString( signalLink, CTI.signalLabel );
  IF NOT GetEnumLinkedString( sourceLink, CTI.source) OR
     NOT GetEnumLinkedString( refLink, CTI.ref)
  THEN
    RETURN FALSE;
  END;
  StrEdit.CrunchBlanks( CTI.subjectLabel );
  StrEdit.CrunchBlanks( CTI.signalLabel );
  StrEdit.CrunchBlanks( CTI.source );
  StrEdit.CrunchBlanks( CTI.ref );

	CTI.foreignScaleDivisor := 0;
  IF NOT (nativeMode OR GetEnumLinkedCard( foreignScaleLink, CTI.foreignScaleDivisor))
  THEN
		(* if field is blank then will return zero, to be interpreted as default
       scaling by foreign filter *)
		RETURN FALSE;
	END;

  DTChannels.PutChanTemp( chan, CTI);

  (* update array of channel numbers in use. *)
  DTChannels.CHI.ChanNums[chanSeq] := chan;
  INC(chanSeq);
  RETURN TRUE;
END ValidateARow;


PROCEDURE ValidateAfterChannels() : BOOLEAN;
  (* returns TRUE if post-channel tests are OK *)

  PROCEDURE GetMontageLinks() : BOOLEAN;
    (* Called once. If montageNeeded, loads montage-related variables. *)
    VAR
      montIndx : CARDINAL;
      foundBlank : BOOLEAN;            (* TRUE if blank montage spec found *)
      noiseSecs, sleepSecs : CARDINAL;
      emptyMont : BOOLEAN;
			montInvert : DbaseDictionary.AnyFieldType;

    PROCEDURE GetLinksForOneMontage( montIndx : CARDINAL) : BOOLEAN;
      VAR
        montChanSpec : DbaseDictionary.AnyFieldType;
        montName : DbaseDictionary.AnyFieldType;
        montLetter : CHAR;    (* identifies the montage *)
        percentThresh : CARDINAL;
        blankSpec : BOOLEAN;
    BEGIN
      IF NOT GetLinkedString( montNameLinks[montIndx], montName) THEN
        PassError.MessageBox1( "Database corrupted: missing montage name");
        RETURN FALSE;
      END;
      (* more name processing *)
      IF PosUtils.IsBlank( montName) THEN
        foundBlank := TRUE; (* blank string - can have no non-blanks after. *)
      ELSIF foundBlank THEN
        PassError.MessageBox3(
"A montage definition in the Montage data base is preceded by a blank ",
"montage definition.  Montage definitions must start with montage A and be ",
"continuous, with no intervening blank definitions" );
        RETURN FALSE;
      ELSE
        (* non-blank montage name *)
        INC( ScopMontage.nMontages );      (* one more montage - starts 0 *)
      END;

      (* prepare string for error messages *)
      montLetter := CHR( ORD("A") - 1 + ScopMontage.nMontages);
      M2Strings.Concat( "in montage ", montLetter, errMsg);

      IF NOT GetLinkedString( montChanLinks[montIndx], montChanSpec) THEN
        RETURN Error1( "Database corrupted: missing montage channels ");
      END;
      StrEdit.CrunchBlanks( montChanSpec);
      blankSpec := PosUtils.IsBlank( montChanSpec);
      IF foundBlank THEN
        (* description must be blank as well. *)
        IF NOT blankSpec THEN
          RETURN Error2(
            "Non-blank montage channel specification found in an ",
            "otherwise empty montage description ");
        END;
      (* non-blank montage, so this must be non-blank as well. *)
      ELSIF blankSpec THEN
        RETURN Error1(
         "Blank montage channel specification found in montage description ");
      END;

      (* made it through all that, so either blank or valid channel *)
      IF NOT foundBlank THEN
        (* non-blank string encountered *)
        IF NOT GetLinkedCard( alarmThreshLinks[montIndx], percentThresh) THEN
          RETURN FALSE;
        END;

        IF NOT PDSMontage.ValidateAMontChanSpec( ScopMontage.nMontages,
                           montName, percentThresh, montChanSpec, montInvert,
													 emptyMont)
        THEN
          (* lower-level proc will announce its own errors *)
          RETURN FALSE;
        END;
        IF emptyMont THEN
          DEC( ScopMontage.nMontages );
        END;
      END; (* if NOT *)
      RETURN TRUE;
    END GetLinksForOneMontage;

  BEGIN (* procedure GetMontageLinks *)
    linkRow := 1;
    IF NOT montageNeeded THEN
      RETURN TRUE;
    END; (* if NOT *)
    errMsg := "in group record";

    IF NOT (
      GetEnumLinkedCard( montDurLink,        ScopMontage.SCM.panelWidthSecs        ) AND
      GetEnumLinkedCard( montLabWidthLink,   PDSMontage.montLabelWidth ) AND
      GetEnumLinkedCard( montAlarmFreqLink,  ScopMontage.SCM.alarmNoiseFreq        ) AND
      GetEnumLinkedCard( montAlarmDurLink,   noiseSecs                 ) AND
      GetEnumLinkedCard( montAlarmSleepLink, sleepSecs                 ) AND
			GetEnumLinkedString( montInvertLink,   montInvert)
      )
    THEN
      RETURN FALSE;
    END;
    (* convert alarm durations in seconds to durations in FIFO bufs. *)
    ScopMontage.SCM.alarmNoiseDuration := noiseSecs * DTConfig.COI.NFIFOBufsPerSec;
    ScopMontage.SCM.alarmSleepDuration := sleepSecs * DTConfig.COI.NFIFOBufsPerSec;

    foundBlank := FALSE;
    ScopMontage.nMontages := 0;

    FOR montIndx := 1 TO lastMontNameLink DO
      IF NOT GetLinksForOneMontage( montIndx) THEN
        RETURN FALSE;
      END;
    END;

    (* for now, at least one montage is required *)
    IF ScopMontage.nMontages = 0 THEN
      PassError.MessageBox1(
"No montage found: there must be at least one display montage in the group" );
      RETURN FALSE;
    END; (* if ScopMontage.nMontages *)
    (* so congratulations, you made it! *)
    RETURN TRUE;
  END GetMontageLinks;

BEGIN (* procedure ValidateAfterChannels *)
  IF digiSetup AND (nChansWithNoDigFile > 0) AND
     NOT PassError.AskYesNo(
    "Warning: For some channel(s), no digitized data will be saved to disk ",
    "because no digitized file path was specified. Is this ok? ")
  THEN
    RETURN FALSE;
  END;
  IF smoothSetup AND NOT variableSelected THEN
    PassError.MessageBox2(
    "You have not selected any variables to be used for this group. To do ",
    "this, make one or more entries in the column 'Variable Select Code'");
    RETURN FALSE;
  END;

  RETURN PDSConfig.InitDTConfig() AND GetMontageLinks() AND
         PDSTimeCode.Validate( zeroLevelTC, oneLevelTC, noneLevelTC);
END ValidateAfterChannels;




PROCEDURE SaveSetupInfoForUse;
  (* Save the digitization setup parameters to the MailBox for use. *)
BEGIN
  (* final montage prep *)
  IF montageNeeded THEN
    PDSMontage.GenerateMontVars;
  END; (* if montageNeeded *)
  (* get rid of temporary storage used during Pass Output Variable parsing *)
  PassVSelect.DisposeTempArray;

  DTConfig.TurnSwitch( FALSE); (* so will be off if failure partway through. *)
  (* Digitization of a foreign file has been blocked. Otherwise: *)
  DTChannels.Save;
  DTPanSpecs.Save;
  DTimeCode.Save;
  PassVars.Save;
  IF montageNeeded THEN
    ScopMontage.Save;
  END; (* if montageNeeded *)
  M2Strings.Concat(cmdLineSup1, cmdLineSup2, CmdLinSup.cmdLine2);
  DTConfig.Save;
END SaveSetupInfoForUse;

END PDSLinks. (* Implementation Module *)
(* CRC = 15215;108 08 05 21 51 32 *)
