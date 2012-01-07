MODULE RunSmooSetup;
(*
Copyright (c) Delta Software, 1991-2008. All rights reserved.
System:     Pass Plus
Last Edit:  July 26, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Prepares for session of smooth program.
  Run under the control of Pass2 (module PassOver).
  If channels or variables are changed, causes PassOver to run
  PassGenV, which then returns.
  On successful "Use" command, creates an SMC file, saves its name in
  module SmooPass, and exits.

Revision History:
  April 16, 1991 - mbc.  New version of module to support interactive
    specification of smooth plots to be obtained.
  April 19, 1991 - mbc.  Change calls used for screen manipulation; put
    results from PGVMain onto screen (group and channels).
  April 23, 1991 - mbc.  Numerous small additions and fixes.
  April 25-8, 1991 - mbc.  Display of channels and variables (View option).
  May 12, 1991 - mbc.  Add graph list construction.
  May 13, 1991 - mbc.  Chop out old unused code after M2CHECK was run.
  May 23, 1991 - mbc.  Remove transform loops and store transforms as
    graphList elements.  (Adds to storage requirement, but easier to code).
  May 24, 1991 - mbc.  Change duration from constant to variable.
  May 26, 1991 - mbc.  Add chanToFile map; change output order; comment
    label for .SMC file.
  May 27, 1991 - mbc.  M2Check; clear screen on use; blank lines in .SMC
  May 28-29, 1991 - mbc.  Many small fixes.  Spec chars in ValidateDispSpecs.
  May 30, 1991 - mbc.  Stop graphs being produced for all bands in a range.
    Transform in graph statments is supposed to be the number, not label.
  May 31, 1991 - mbc.  Fix display breaks by frequency problem.
  June 2, 1991 - tidy Rep calls (more to do yet.) Eliminate PGVSetupOKSwitch.
    Convert all file numbers to 2-digit, e.g. f01 not f1, for consistency
    with new 2-digit parameter numbers. (Not essential, but cleaner.)
    Correct channel list in screen (numbers too big by 1.)
  June 3, 1991 - mbc.  Use groupChosen to prevent crash if no channels to
    smooth.
  June 4, 1991 - mbc.  ElementsDiffer was returning TRUE for null specs.
  June 5, 1991 - change MaxWindowsPerDisplay from 6 to 4, to work around
    XYGraphs bug that makes 5 & 6 window alignment bad (and to a lesser
    extent, 3 windows too, but that's tolerable.)
    Add multiplier *5 to all display commands.
  June 6-7, 1991 - mbc.  Change output parameters - add group and pathXX
    definitions; change file statements.

  December 29, 1991 - use smooFileName, not analFileName, in proc ExtractPath.
  February 9, 1992 - use SmooSpec, not local copy, to parse smooth.
    Use NumTransforms instead of constant 3.
  May 8, 1992 - do not overwrite .SMC file (except default) without checking.
    Use internal procs to write out lines. Simplify WriteSMCFiles, rename to
    WriteSMCFilesAndVars. Write footer comment as last line of SMC file.
  November 11-14, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Therefore need new proc ChanSetIsEmpty.
    Use GetChanTemp CTI instead of CHT.
  December 16, 1993 change MaxWindowsPerDisplay from 4 to 10 (VGA graphics
    works correctly for panel size).
  July 15, 1994 - adapt to new PanSpecs data format.
  December 22, 1994 - ClearScreen now from VWindows.
  March 2-5, 1995 - adapt to changes in DTPanSpecs (one band array per chan now).
    Replace 2D array bandRangeExists with smaller 2D chanSetIndices, and
    chanSetArray (i.e. use one level of indirection to save space).
    Also use ComboIndex to save another factor of 2 (is this too tricky?)
    Add PleaseWait messsages during validation and SMC file creation.
  March 5, 1995 - move vars chanSetIndices and chanSetArray out of proc
    MakeStringsForOneVar (where they take up huge stack space) and into
    static mem. Cleaner would be to use the heap, but there's enough static.
  April 2, 1995 - support FFT variables.
  April 5, 1995 - change *5 multiplier to *10
  July 27, 1996 - add space before *10 multiplier (required now).
    WriteSMCGraphs was crashing if no vars. Doesn't make sense, but at
    least don't crash it.
  September 11, 1997 - use nonzero start time when appropriate.
    Also do a little more clean up of unreadable code. Introduce procs
    WriteStrCard, WriteZeroCard to remove some of the verbosity.
    New type BreakEnum to avoid in-line constants.
    New proc CompareElements (and subordinate procvars) to consolidate
    comparisons of elements.
    When possible (consecutive), put multiple transforms on one graph line.
    Fix bug: frequency bands are not necessarily the same for each channel,
    so use file-qualified variable labels whenever there is a conflict.
    (Actually some code was here already but was incorrect (wrong F number
    and wrong punctuation) and only labeled some of the conflicts, not all.)
    Also use band keyword to simplify variable definitions.
  September 13-15, 1997 - Use new @SetRangeMedian to auto-adjust ranges.
    New screen field so user can customize these ranges (default 10).
    Use @param to set defaults for parameters.
    Add start time parameter.
    Use cloud mode when transform is final sort for all windows in a graph.
    Default break fields to NC/VF/T.
  September 16-17, 1997 - add ratio variables. Use new utility procs
    from PassVars.
  September 19-22, 1997 - No need for % before RangeADev, since it's numeric.
    Support origin for frequency variables. Use := (replace) for parameters,
    rather than "=".
    Don't need file close statements.
    Define numeric StartTime for clarity, and use it in TIME command.
    Compute EndTime and use it in TIME command.
    Use @interval rather than variable EpochLength in ratio variables.
    Don't crash if can't access output SMC file.
    Don't write parameters to param list (except for SMC filename); instead,
    just rely on default values in SMC file: less confusing for user.
    Penwidth 3 3 (default is 3 2). Stay on trace 1, to avoid confusion.
  September 22, 1998 - support DC variables.
  September 26, 1998 - set graph origin for DC variables.
  July 23, 1999 - set defaultCloudMode only if Transform is the lowest sort
    level.
  July 23-26, 2008 - use SmooPass more simply: just to save the fullname of the
    SMC file being created.
    Rename from PassSmoSetup to RunSmooSetup (standalone, not overlay).
    Explicitly qualify all imports from PassVars - compiler was choking on
    them when I used IMPORT (module). But why didn't it choke on these before?!

    **** Note: there are still many constants of unclear purpose here,
    ***  and lots of repetitive code.
*)

(* LOGI *)
IMPORT SYSTEM;
(* PMI *)
IMPORT PassBegEnd; (* needs to be at top *)
IMPORT ControlUtils, Drectory, DspFiles, FileIO, FramePainter, GenLists,
  InputManager, M2Strings, Numbers, PosUtils, ScrnTypes, StrConv, StrEdit,
  StringIO, VWindows, ScrnUtl1;

(* JDM *)
IMPORT Environ2, StrEdit2, Numbers2;

(* PASS *)
IMPORT PassVars;
IMPORT DTChannels, DTConfig, DTPanSpecs, Frames2, Frames3, MailBox3,
       PGVMode, PassError, PassTypes, SmooPass, SmooSpec;

CONST
  MaxBandStrLen = 4; (* e.g. 0204 *)
TYPE
  TransformType = ARRAY [0..14] OF CHAR;
  DispSpecType = ARRAY [0..4] OF CHAR;
  ComFileType = ARRAY [0..8] OF CHAR;
  GraphInfo =
    RECORD
      (* The first 7 items are used to sort the list of these records *)
      (* Corresponding to grouping letters N C V F(2 fields) T *)
      subject : DTChannels.SubjectLabelType;
      chan    : PassTypes.ChannelRange;
      varSpec : PassVars.OneVar;
      loBand, hiBand : REAL;
      transformN : CARDINAL;                 (* 0..3 *)
      varAbbrev : PassVars.VarAbbrev;        (* "BLX" *)
      bandVarName,      (* "BLX01","BLX0103", "AVG01" *)
      only        : ARRAY [0..PassVars.VarAbbrevLength + MaxBandStrLen] OF CHAR;
      freqType, origin : BOOLEAN;
      varLabel : PassVars.ShortVarLabelType;  (* "ZeroCross 1-2 Hz" *)
    END;


CONST
  (* direct substitutions into SMC file from the following: *)
  RangeSuffix = "R";     (* suffix for variable names after range adjustment *)
  DispSuffix  = "";      (* after each graph name in display command. *)

  (* Some frame and field names needed are here; the rest are *)
  (* in the module initialization. *)
  AllBlanks = "                               ";
  (* 2 digits plus space per chan, minus 1 digit for chans 0-9. *)
  ChanListLen = PassTypes.MaxNumChans * 3 - 10;
  DispSpecInitStr = "NCVFT";
  MaxSortAbbrev = 5;             (* = SIZE(DispSpecInitStr) *)
  NumTransforms = 3;         (* max number user can specify. *)
  SMCParmNum        = 1;     (* this is element 1 in GenList *)

CONST (* screen variable names *)
  TN1 = "TranName1";
  TN2 = "TranName2";
  TN3 = "TranName3";
  TR1 = "TranReduce1";
  TR2 = "TranReduce2";
  TR3 = "TranReduce3";
  TS1 = "TranSmooth1";
  TS2 = "TranSmooth2";
  TS3 = "TranSmooth3";
  DBrk = "DisplayBrk";
  WBrk = "WindowBrk";
  WSort= "WindowSort";
  RMult= "RangeMultiple";
  CFile = "CommandFile";

TYPE
  BreakEnum = (BreakDisp, BreakWin, BreakSeq);

VAR
  (* These are the basic input from the user. Previous values are *)
  (* initially retrieved from the ParamList, then the user may modify *)
  (* them and save them back to the ParmList. *)
  nextFrame : ScrnTypes.AFrameName;
  currentPath : PassTypes.LongFileName;         (* always ends in "\" *)
  saveScreen : Frames3.KeepScreenType;
  chanList : ARRAY [0..ChanListLen] OF CHAR;
  transNames : ARRAY [1..NumTransforms] OF TransformType;
  transReducs : ARRAY [1..NumTransforms] OF TransformType;
  transSmooths : ARRAY [1..NumTransforms] OF TransformType;
  dispSpecs : ARRAY BreakEnum OF DispSpecType; (* 1=Disp brk;2=Win brk;3=seq *)
  rangeMultipleString : ARRAY [0..10] OF CHAR;
  comFileName : ComFileType;
  actualFileName : ARRAY [0..12] OF CHAR;
  chanCount : CARDINAL;
  transCount : CARDINAL;               (* number of transforms *)
  graphList : GenLists.GenList;        (* list of graph elements *)
  graphElem : GraphInfo;               (* one graph list element *)
  order : ARRAY [0..MaxSortAbbrev] OF CHAR;
  chanToFileMap : ARRAY PassTypes.ChannelRange OF CARDINAL;
  fileToChanMap : ARRAY [1..PassTypes.MaxNumChans] OF CARDINAL;
  groupChosen : BOOLEAN;
  groupNameZeroed : DTConfig.GroupNameType;
  numParams : CARDINAL; (* not counting param 0, the SMC filename. *)

(* The following 3 types and 2 arrays were extracted from proc
  MakeStringsForOneVar because they were too greedy on the stack.
  **** The vars whould really be taken off the heap (accessed via a pointer),
  *** but since we're not short of static space in this program, we'll leave
  *** them this way for now. (If we did do it, move the pointers back into
  *** MakeStringsForOneVar.)
*)
TYPE
  ChanSet = SET OF PassTypes.ChannelRange;
  ChanSetIndexRange = [0C..MAX(CHAR)];
  ComboRange = [1..DTPanSpecs.MaxBands * (DTPanSpecs.MaxBands+1) DIV 2];
VAR
  (* The index for the following is computed with proc ComboIndex *)
  chanSetIndices : ARRAY ComboRange OF ChanSetIndexRange;
  chanSetArray,
  chanSetLabelArray : ARRAY ChanSetIndexRange OF ChanSet;


PROCEDURE ComboIndex( loBand, hiBand : INTEGER) : ComboRange;
  (* Transforms the pair (loBand,hiBand) into one index to be used
    in the combo arrays. This is done in such a way that there is
    a 1-1 correspondence between valid (lo,hi) pairs, and the
    consecutive indices in a combo array.
  *)
  (* eg:
      lo  hi  hi(hi-1)/2   result
      1   1   0            1

      1   2   1            2
      2   2   1            3

      1   3   3            4
      2   3   3            5
      3   3   3            6

      1   4   6            7
      2   4   6            8
      3   4   6            9
      4   4   6            10

      1   5   10           11
  *)
BEGIN
  RETURN hiBand * (hiBand-1) DIV 2 + loBand;
END ComboIndex;


PROCEDURE CompareFrameName( name : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN PosUtils.Equal(nextFrame, name);
END CompareFrameName;


PROCEDURE GetCurrentPath( VAR path : ARRAY OF CHAR);
  (* Get DOS current drive and path, fully expanded. *)
  (* Will have a backslash on the end. *)
  VAR
    drive : CHAR;
    erms  : StringIO.ErrorMessage;
BEGIN
  drive := Drectory.GetDefaultDrive();
  erms  := Drectory.GetCurrentDir( drive, path); (* gotta be ok! *)
  M2Strings.Insert( drive, path, 0);
  M2Strings.Insert( ":",   path, 1);
  Environ2.NormalizePath( path );
END GetCurrentPath;

PROCEDURE ReadAFrame( name : ARRAY OF CHAR);
BEGIN
  DspFiles.ReadFrame( DspFiles.MainFrame^.FromFile, DspFiles.MainFrame, name);
END ReadAFrame;


PROCEDURE ShowVarNames;
  (* procedure to list the group, channels, bands, and variables on screen *)
  CONST
    PSSVarListName = "PSSVarList";
    PSSVarListBottomName = "PSSVarListBottom";
  VAR
(*    tempFrame : ScrnTypes.DisplayFrame;*)
    chanIndex : PassTypes.ChannelRange;
    anyFound : BOOLEAN;
    localNextFrame : ScrnTypes.AFrameName;
    fieldIndex : CARDINAL;             (* keep track of fields in frame *)
    indent : CARDINAL;                 (* current screen column *)

  PROCEDURE ListVarsForOneChan( chan : PassTypes.ChannelRange );
    (* for the given channel, list the channel number.  Then, indent *)
    (* and list the frequency band - variable combinations. *)
    VAR
      chanStr : ARRAY [0..2] OF CHAR;            (* channel as string *)
      fieldText : ARRAY [0..75] OF CHAR;         (* line composed here *)
      varElemIndex : CARDINAL;

    PROCEDURE ListOneVarElem( varElem : PassVars.BandVariables );
      (* for one variable element, list all variables and the band range *)
      VAR
        varToList : PassVars.OneVar;             (* broken-out variable *)
        varSetIndex : CARDINAL;
        varLabel : PassVars.ShortVarLabelType;

      PROCEDURE AddVarLabelToScreen;
      BEGIN
        PassVars.GetShortVarLabel( chan, varElem.loBand, varElem.hiBand,
                    varToList, varLabel );
        (* assemble and display the variable label *)
        ControlUtils.AddMenuItem( DspFiles.MainFrame, indent, fieldIndex+3,
          varLabel, PassVars.ShortVarLabelMax, 0, "" );
        Frames2.AddPromptToField( DspFiles.MainFrame, fieldIndex,
          "    Page through the list of output variables and freq. bands " );
        INC( fieldIndex );                 (* on to the next field *)
      END AddVarLabelToScreen;

    BEGIN (* procedure ListOneVarElem *)
      varSetIndex := 0;
      WHILE PassVars.GetNextVariableInSet( varElem.vars, FALSE, varSetIndex,
                                           varToList)
      DO
        AddVarLabelToScreen;
      END;
    END ListOneVarElem;

  BEGIN (* procedure ListVarsForOneChan *)
    (* write out the channel number on one line *)
    indent := 3;
    StrConv.CardinalToStr( chan, 2, chanStr );
    M2Strings.Concat( "Channel ", chanStr, fieldText );
    ControlUtils.AddMenuItem( DspFiles.MainFrame, indent, fieldIndex+3,
      fieldText, PassVars.ShortVarLabelMax, 0, "" );
    Frames2.AddPromptToField( DspFiles.MainFrame, fieldIndex,
      "    Page through the list of output variables and freq. bands " );
    INC( fieldIndex );                 (* on to the next field *)
    (* and get all the variable elements from the variable array *)
    INC( indent, 2 );
    WITH PassVars.pBandVars.ptrArray[chan]^ DO
      FOR varElemIndex := 0 TO varHeader.bandVarRecCount - 1 DO
        ListOneVarElem( bandVarArray[varElemIndex ] );
      END;
    END; (* with *)
  END ListVarsForOneChan;

BEGIN (* procedure ShowVarNames *)
  ReadAFrame( PSSVarListName);
  (* loop through the data strucure restored from the mailbox *)
  (* only process channels that have actual data. *)
  fieldIndex := 1;
  anyFound := FALSE;         (* special message if no vars present *)
  FOR chanIndex := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    IF PassVars.pBandVars.ptrArray[ chanIndex ] # NIL THEN
      anyFound := TRUE;
      ListVarsForOneChan( chanIndex );
    END;
  END;

  (* show results of the channel by channel list *)
  FramePainter.ShowDisplayFrame( DspFiles.MainFrame, 0, 0, 0, 0 );
  Frames2.AddFrameToScreen(DspFiles.MainFrame^.FromFile,PSSVarListBottomName);
  InputManager.ControlFrame( DspFiles.MainFrame, 1, "", FALSE,localNextFrame);
END ShowVarNames;


PROCEDURE MakeListOfChannels;
  (* assemble the channel list for display.  Called after mailbox read *)
  (* no error return - should not fail. *)
  (* sets globals chanToFileMap, groupChoosen, fileToChanMap *)
  VAR
    chanIndex : CARDINAL;
    oneChan : ARRAY [0..2] OF CHAR;              (* holds one channel *)
BEGIN
  chanList := "";
  chanCount := 0;
  FOR chanIndex := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    IF PassVars.pBandVars.ptrArray[ chanIndex ] # NIL THEN
      (* there were variables specified for this channel *)
      StrConv.CardinalToStr( chanIndex, 2 + ORD(chanIndex > 9), oneChan );
      (* tack the new channel onto the end *)
      StrEdit.Append( chanList, oneChan);
      INC( chanCount );
      (* save which channel is which file number *)
      chanToFileMap[ chanIndex ] := chanCount;
      fileToChanMap[ chanCount ] := chanIndex;   (* undefined past chanCount *)
    ELSE
      chanToFileMap[ chanIndex ] := 0;           (* no channel *)
    END;
  END;
  IF M2Strings.Length( chanList ) = 0 THEN
    chanList := "NO CHANNELS WITH VARIABLES";
    groupChosen := FALSE;              (* must have channels to proceed *)
  END;
END MakeListOfChannels;


PROCEDURE GetSetupFromScreen;
  (* retrieve the screen variables prior to validation. *)

  PROCEDURE GetUserScreenField
            (VAR result    : ARRAY OF CHAR;      (* out *)
                 fieldName : ARRAY OF CHAR       (* in *)
            );
    (* call ReadInput for the current frame *)
    VAR
      FieldPtr : ScrnTypes.InputFieldPtr;
      ImageRec: ScrnTypes.ImageElement;
  BEGIN
    IF ScrnUtl1.FindField( DspFiles.MainFrame, fieldName, FieldPtr, ImageRec )
    THEN
      M2Strings.Assign(ImageRec.text, result);
    ELSE
      result[0] := 0C;
    END;
  END GetUserScreenField;

BEGIN
  GetUserScreenField( transNames[ 1 ], TN1 );
  GetUserScreenField( transNames[ 2 ], TN2 );
  GetUserScreenField( transNames[ 3 ], TN3 );
  GetUserScreenField( transReducs[ 1 ], TR1 );
  GetUserScreenField( transReducs[ 2 ], TR2 );
  GetUserScreenField( transReducs[ 3 ], TR3 );
  GetUserScreenField( transSmooths[ 1 ], TS1 );
  GetUserScreenField( transSmooths[ 2 ], TS2 );
  GetUserScreenField( transSmooths[ 3 ], TS3 );
  GetUserScreenField( dispSpecs[ BreakDisp ], DBrk );
  GetUserScreenField( dispSpecs[ BreakWin ], WBrk );
  GetUserScreenField( dispSpecs[ BreakSeq ], WSort );
  GetUserScreenField( rangeMultipleString, RMult );
  GetUserScreenField( comFileName, CFile );
END GetSetupFromScreen;

PROCEDURE ThisPathIsDiff
          (     fileIndex : CARDINAL;
            VAR thisPath : PassTypes.LongFileName      (* in/out *)
          )              : BOOLEAN;
  (* split path (and drive?) from a file spec
     Call with previous value.
     Returns true and new value if it's different than previous one.
    **** Note that if the paths repeat, but not consecutively, then
    *** they are counted as new. This is not very efficient.
  *)
  VAR
    drive : CHAR;
    fname : PassTypes.LongFileName;
    CTI : DTChannels.ChannelTempInfoType;
    path : PassTypes.LongFileName;
BEGIN
  DTChannels.GetChanTemp( fileToChanMap[ fileIndex ], CTI);
  Drectory.GetDrivePathAndName( CTI.smooFileName, drive, path, fname );
    (* note; smooFileName does not include extension. *)
  M2Strings.Insert( drive, path, 0);
  M2Strings.Insert( ":",   path, 1);
  Environ2.NormalizePath( path );
  IF NOT PosUtils.Equal( path, thisPath ) THEN
    thisPath := path;
    RETURN TRUE;
  END;
  RETURN FALSE;
END ThisPathIsDiff;


PROCEDURE ValidateAllSpecs() : BOOLEAN;
  (* validates the entire screen - returns FALSE if any errors. *)
  PROCEDURE ValidateReductions() : BOOLEAN;
    (* check values given for reductions; have already been read in *)
    VAR
      reducIndex : CARDINAL;
      reducCount : CARDINAL;
      reducStr : ARRAY [0..1] OF CHAR;           (* for outputting errors *)
      reducN1, reducN2 : CARDINAL;               (* reduction values *)
      reducCopy : TransformType;
      reducPart : TransformType;

    PROCEDURE GetReductionNum( VAR reducN : CARDINAL ) : BOOLEAN;
      (* look for a reduction number - must have all digits *)
      VAR
        digIndex : CARDINAL;
        dumBool : BOOLEAN;
    BEGIN
      FOR digIndex := 0 TO M2Strings.Length( reducPart )-1 DO
        IF NOT PosUtils.IsNumericChar( reducPart[ digIndex ] ) THEN
          RETURN FALSE;
        END;
      END;
      dumBool := StrConv.StrToCardinal( reducPart, 0, reducN );
      RETURN TRUE;
    END GetReductionNum;

  BEGIN
    (* form of reductions is n1 n2, where n1 and n2 both even or odd. *)
    (* these fields may be blank *)
    FOR reducIndex := 1 TO NumTransforms DO
      StrConv.CardinalToStr( reducIndex, 1, reducStr );    (* for errors *)
      StrEdit.CrunchBlanks( transReducs[ reducIndex ] );
      IF NOT PosUtils.IsBlank( transReducs[ reducIndex ] )  THEN
        (* reduction string is non-blank, so must be processed. *)
        (* only 2 allowed - no more, no less. *)
        reducCount := 0;
        (* preserve the reduction specs *)
        reducCopy := transReducs[ reducIndex ];
        WHILE StrEdit2.ExtractToDelimiter( reducCopy, " ", reducPart )
        DO
          INC( reducCount );
          IF reducCount > 2 THEN
            PassError.MessageBox2( "Too many items in reduction ", reducStr );
            RETURN FALSE;
          ELSIF NOT GetReductionNum( reducN2 ) THEN
            PassError.MessageBox2(
            "Badly formed reduction specification in reduction ", reducStr );
            RETURN FALSE;
          ELSIF (reducCount = 2) AND ((reducN1 MOD 2) # (reducN2 MOD 2)) THEN
            PassError.MessageBox2(
        "Reduction values must be either both even or both odd in reduction ",
              reducStr );
            RETURN FALSE;
          END;
          reducN1 := reducN2;
        END; (* while StrEdit2.ExtractToDelimiter *)
      END; (* if M2Strings.Length *)
    END; (* for reducIndex *)
    RETURN TRUE;
  END ValidateReductions;


  PROCEDURE ValidateSmooths() : BOOLEAN;
    (* validate the specs entered for smooths *)

    VAR
      smooString  : ARRAY [0..80] OF CHAR;
      smoothIndex : CARDINAL;
      (* holds internal coding of current smoothing specifications: *)
      nSmooths : CARDINAL;
      smoothSpecs : SmooSpec.SmoothSpecArray;

  BEGIN
    FOR smoothIndex := 1 TO NumTransforms DO
      (* put the smooth spec string into more generic form *)
      M2Strings.Assign( transSmooths[ smoothIndex], smooString);
      IF NOT PosUtils.IsBlank( smooString) AND
         NOT SmooSpec.Parse( smooString, nSmooths, smoothSpecs )
      THEN
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END ValidateSmooths;


  PROCEDURE ValidateTransformNames() : BOOLEAN;
    (* counts the transforms and makes sure that the are all named *)
    VAR
      transIndex : CARDINAL;
      transStr : ARRAY [0..3] OF CHAR;
  BEGIN
    transCount := 0;
    FOR transIndex := 1 TO NumTransforms  DO
      StrConv.CardinalToStr( transIndex, 1, transStr );
      (* if there is a name, there must be a smooth or reduction *)
      (* if no name, then no smooth and no reduction *)
      IF NOT PosUtils.IsBlank( transNames[ transIndex ] ) THEN
        IF PosUtils.IsBlank(transReducs[ transIndex ]) AND
           PosUtils.IsBlank(transSmooths[ transIndex ])
        THEN
          PassError.MessageBox3( "Transform ", transStr,
             " has a name but no Smooth or Reduction" );
          RETURN FALSE;
        END;
        (* found a valid transform *)
        INC( transCount );
      ELSIF (NOT PosUtils.IsBlank(transReducs[ transIndex ])) OR
            (NOT PosUtils.IsBlank(transSmooths[ transIndex ])) THEN
        PassError.MessageBox3( "Transform ", transStr,
          " has a Smooth or Reduction but no name" );
        RETURN FALSE;
      END; (* if NOT *)
    END; (* for transIndex *)
    RETURN TRUE;
  END ValidateTransformNames;

  PROCEDURE ValidateDispBreaks() : BOOLEAN;
    (* validate (and store) display breaks. *)
    (* values may only appear once.  Valid values are N,C,V,F,T *)
    CONST
      Blank = ' ';
    VAR
      dispSpecArray : ARRAY [1..MaxSortAbbrev] OF BOOLEAN;
      dispIndex : BreakEnum;
      specIndex : [1..MaxSortAbbrev];
      len, charIndex : CARDINAL;
      foundCount : CARDINAL;
      dispSpecStr : ARRAY [0..MaxSortAbbrev] OF CHAR;

  BEGIN
    dispSpecStr := DispSpecInitStr;
    FOR specIndex := 1 TO MaxSortAbbrev DO
      dispSpecArray[ specIndex ] := FALSE;
    END;
    FOR dispIndex := MIN(BreakEnum) TO MAX(BreakEnum) DO
      (* put the display break string into more generic form *)
      StrEdit.DeleteChar( Blank, dispSpecs[ dispIndex ] );
      StrEdit.CAPstr( dispSpecs[ dispIndex ] );
      (* no sense testing user entry if nothing there *)
      len := M2Strings.Length( dispSpecs[ dispIndex ] );
      IF len > 0 THEN
        foundCount := 0;
        FOR specIndex := 1 TO MaxSortAbbrev DO
          (* for each possible spec abbreviation letter, *)
          FOR charIndex := 0 TO len-1 DO
            (* check each user entered character *)
            IF dispSpecStr[ specIndex-1 ] = dispSpecs[dispIndex][charIndex]
            THEN
              (* have a valid spec letter *)
              IF dispSpecArray[ specIndex ] THEN
                  PassError.MessageBox1(
                    "Duplicate letter in display break specs");
                RETURN FALSE;
              ELSE
                dispSpecArray[ specIndex ] := TRUE;            (* mark found *)
                INC( foundCount);
              END;
            END;
          END; (* for charIndex *)
        END; (* for specIndex *)

        IF foundCount # len THEN
          PassError.MessageBox1("Invalid character in display break spec");
          RETURN FALSE;
        END;
      END; (* if M2Strings.Length *)
    END; (* for dispIndex *)
    (* now, append any break specs not found to the last spec, in order *)
    FOR specIndex := 1 TO MaxSortAbbrev DO
      IF NOT dispSpecArray[ specIndex ] THEN
        StrEdit.Append( dispSpecs[BreakSeq], dispSpecStr[ specIndex-1 ] );
      END;
    END;
    RETURN TRUE;
  END ValidateDispBreaks;

  PROCEDURE ValidateRangeMult() : BOOLEAN;
    VAR
      x : REAL;
  BEGIN
    StrEdit.CrunchBlanks( rangeMultipleString);
    IF Numbers2.IsNumeric(rangeMultipleString) AND
       StrConv.StrToReal( rangeMultipleString, 0, x) AND
       (x >= 1.0) AND (x <= 1000.0)
    THEN
      RETURN TRUE;
    END;
    PassError.MessageBox1(
      "Display range control must be between 1 and 1000 (default is 10)");
    RETURN FALSE;
  END ValidateRangeMult;


BEGIN (* procedure ValidateAllSpecs *)
  GetSetupFromScreen;                  (* load character arrays *)
  RETURN (ValidateReductions()     AND
          ValidateSmooths()        AND
          ValidateTransformNames() AND
          ValidateDispBreaks()     AND
          ValidateRangeMult()
         );
END ValidateAllSpecs;


TYPE
  ElemCompareProc = PROCEDURE( VAR GraphInfo, VAR GraphInfo) : INTEGER;

PROCEDURE CompareSubjects( VAR elem1, elem2 : GraphInfo  ) : INTEGER;
BEGIN
  RETURN M2Strings.CompareStr( elem1.subject, elem2.subject);
END CompareSubjects;

PROCEDURE CompareCard( c1, c2 : CARDINAL ) : INTEGER;
BEGIN
  IF c1 < c2 THEN
    RETURN -1;
  ELSIF c1 > c2 THEN
    RETURN 1;
  END;
  RETURN 0;
END CompareCard;

PROCEDURE CompareVariables( VAR elem1, elem2 : GraphInfo  ) : INTEGER;
  PROCEDURE VarOrd( VAR elem : GraphInfo ) : CARDINAL;
  BEGIN
    RETURN ORD(elem.varSpec.class) *
           (ORD(MAX(PassVars.BaseLineVars)) + ORD(MAX(PassVars.DerivVars)))
           + ORD(elem.varSpec.baseLineVar); (**** assumes that all classes
                                              *** use the same memory. *)
  END VarOrd;
BEGIN
  RETURN CompareCard( VarOrd(elem1), VarOrd(elem2));
END CompareVariables;


PROCEDURE CompareChannels( VAR elem1, elem2 : GraphInfo  ) : INTEGER;
BEGIN
  RETURN CompareCard( elem1.chan, elem2.chan);
END CompareChannels;

PROCEDURE CompareTransforms( VAR elem1, elem2 : GraphInfo  ) : INTEGER;
BEGIN
  RETURN CompareCard( elem1.transformN, elem2.transformN);
END CompareTransforms;

PROCEDURE CompareBands( VAR elem1, elem2 : GraphInfo  ) : INTEGER;
BEGIN
  IF elem1.loBand < elem2.loBand THEN
    RETURN -1;
  ELSIF elem1.loBand > elem2.loBand THEN
    RETURN 1;
  ELSIF elem1.hiBand < elem2.hiBand THEN
    RETURN -1;
  ELSIF elem1.hiBand > elem2.hiBand THEN
    RETURN 1;
  END;
  RETURN 0
END CompareBands;


PROCEDURE CompareElements( ch : CHAR; VAR elem1, elem2 : GraphInfo  ) : INTEGER;
  VAR
    compProc : ElemCompareProc;
BEGIN (* procedure CompareElements *)
  CASE ch OF
    'N' : compProc := CompareSubjects; |
    'C' : compProc := CompareChannels; |
    'F' : compProc := CompareBands; |
    'V' : compProc := CompareVariables; |
    'T' : compProc := CompareTransforms;
  END;
  RETURN compProc(elem1, elem2);
END CompareElements;


PROCEDURE ListOrder
          (     elem1 : SYSTEM.ADDRESS;       (* in - first to sort *)
                size1 : CARDINAL;             (* in - ignored *)
                elem2 : SYSTEM.ADDRESS;       (* in - second to sort *)
                size2 : CARDINAL              (* in - ignored *)
          ) : INTEGER;
  (* sorts the graph list according to user instructions *)
  (* returns 1 if elem1 comes after elem2 *)
  (* returns -1 if elem1 before elem2.  0 should not occur *)
  (* sequence (within window) variables are sorted first, *)
  (* then window (within display), then display. *)
  TYPE
    GraphInfoPtr = POINTER TO GraphInfo;
  VAR
    sortIndex : CARDINAL;
    elem1Ptr, elem2Ptr : GraphInfoPtr;
    result : INTEGER;
BEGIN
  (**** coercion to access fields in record *)
  elem1Ptr := GraphInfoPtr( elem1 );
  elem2Ptr := GraphInfoPtr( elem2 );
  (* where the breaks occur between display, window, and sequence  *)
  (* are not important at this stage - just the order of the letters *)
  FOR sortIndex := 0 TO (MaxSortAbbrev-1) DO
    (* left-most letters are dominant in the sort *)
    result := CompareElements( order[ sortIndex ], elem1Ptr^, elem2Ptr^);
    IF result # 0 THEN
      RETURN result;
    END;
  END;
  (* if you reach this point, the two records were identical.  *)
  (* this is an error condition, but has no serious consequences *)
  RETURN 0;
END ListOrder;


PROCEDURE WriteOutSMCFile() : BOOLEAN;
  (* generate the .SMC file with user-specified or default name *)
  (* ValidateAllSpecs should have been called first. *)
  VAR
    smcHandle : CARDINAL;            (* use to reference the smc file *)

  PROCEDURE OpenSMCFile() : BOOLEAN;
    (* open the output file *)
    CONST
      ComFileDefault = "TEMP.SMC";
      ComFileSuffix = ".SMC";
    VAR
      errMsg : StringIO.ErrorMessage;
  BEGIN
    (* see if there's anything in the comFileName *)
    IF PosUtils.IsBlank( comFileName ) THEN
      actualFileName := ComFileDefault;
    ELSE
      (* note - no error checking here on bad characters in name per jm. *)
      StrEdit.CrunchBlanks( comFileName);
      M2Strings.Concat( comFileName, ComFileSuffix, actualFileName );
      IF FileIO.FileExists( actualFileName)
        AND NOT PassError.AskYesNo( actualFileName,
           " already exists. Overwrite it with the new smooth command file?")
      THEN
        RETURN FALSE;
      END;
    END;
    (* open file; any existing file with same name is a goner *)
    errMsg := FileIO.CreateFile( smcHandle, actualFileName );
    IF errMsg # StringIO.NoError THEN
      PassError.ShowDosError("Cannot create file ", actualFileName, errMsg );
      RETURN FALSE;
    END;
    RETURN TRUE;
  END OpenSMCFile;


  PROCEDURE CloseSMCFile;
    (* shut down the output file file - this call is for symmetry only *)
  BEGIN
    StringIO.PrintMessage( FileIO.CloseHandle( smcHandle ));
  END CloseSMCFile;


  PROCEDURE WriteString( s : ARRAY OF CHAR);
  BEGIN
    StringIO.WriteStr( smcHandle, s);
  END WriteString;

  PROCEDURE WriteString4( s1, s2, s3, s4 : ARRAY OF CHAR );
    VAR
      str : ARRAY [0..120] OF CHAR;
  BEGIN
    StrEdit2.Concat4( s1, s2, s3, s4, str);
    StringIO.WriteStr( smcHandle, str);
  END WriteString4;

  PROCEDURE WriteString2( s1, s2: ARRAY OF CHAR );
    VAR
      str : ARRAY [0..80] OF CHAR;
  BEGIN
    M2Strings.Concat( s1, s2, str);
    StringIO.WriteStr( smcHandle, str);
  END WriteString2;

  PROCEDURE WriteLine( s : ARRAY OF CHAR);
  BEGIN
    StringIO.WriteEol( smcHandle, s);
  END WriteLine;

  PROCEDURE WriteBlankLine;
  BEGIN
    StringIO.WriteEol( smcHandle, "");
  END WriteBlankLine;

  PROCEDURE WriteStrCard( str : ARRAY OF CHAR; num : CARDINAL);
    VAR
      numStr : ARRAY [0..2] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( num, 1, numStr);
    WriteString2( str, numStr);
  END WriteStrCard;

  PROCEDURE WriteZeroCard( str : ARRAY OF CHAR; num : CARDINAL);
    VAR
      numStr : ARRAY [0..2] OF CHAR;
  BEGIN
    StrEdit2.CardinalToZeroStr( num, 2, numStr );
    WriteString2( str, numStr);
  END WriteZeroCard;

  PROCEDURE TrimmedReal( x : REAL; ndec : CARDINAL; VAR numStr : ARRAY OF CHAR );
    CONST
      MaxWidth = 17;
  BEGIN
    Numbers2.RealToStr( x, ndec, MaxWidth, TRUE, numStr);
    StrEdit.CutLeadingChars( " ", numStr);
    StrEdit.CutTrailingChars( "0", numStr);
    StrEdit.CutTrailingChars( ".", numStr);
    IF numStr[0] = 0C THEN
      StrEdit.AssignStr("0", numStr);
    END;
  END TrimmedReal;

  PROCEDURE WriteStrReal( str : ARRAY OF CHAR; x : REAL; ndec : CARDINAL);
    VAR
      numStr : ARRAY [0..17] OF CHAR;
  BEGIN
    TrimmedReal( x, ndec, numStr);
    WriteString2( str, numStr);
  END WriteStrReal;


  PROCEDURE SetParameter
            ( name      : ARRAY OF CHAR;
              suffixNum : INTEGER; (* negative if no numeric suffix *)
              default   : ARRAY OF CHAR
            );
    (* parameters will automatically be numbered in the order of definition. *)
  BEGIN
    INC(numParams);
    WriteString( name);
    IF suffixNum >= 0 THEN
      WriteStrCard("", suffixNum);
    END;
    WriteStrCard(" := @param(", numParams);
    WriteString4(', "',     default,      '", "")',       '');
    WriteBlankLine;
  END SetParameter;


  PROCEDURE WriteSMCFilesAndVars;
    (* writes out .smc file variable records *)
    (* chanCount must be 1 or more for this to work *)
    VAR
      fileIndex : CARDINAL;
      pathCount : CARDINAL;
      numStr : ARRAY [0..20] OF CHAR;
      thisPath : PassTypes.LongFileName;
      channo : PassTypes.ChannelRange;
      CTI : DTChannels.ChannelTempInfoType;
      psp : DTPanSpecs.PanSpecPtrType;

  BEGIN
    (* First comes the group number.
       Leading blanks must be zeroes to match file names *)
    M2Strings.Assign( DTConfig.COI.GroupName, groupNameZeroed );
    StrEdit.ReplaceStr( " ", "0", groupNameZeroed );
    SetParameter( "group", -1, groupNameZeroed);

    (* Now the analysis start time (in minutes): *)
    TrimmedReal( Numbers2.FloatLongInt( DTConfig.COI.StartAnalSecs) / 60.0,
                 5, numStr);
    SetParameter( "startTimeString", -1, numStr);

    (* Now, the file paths (when they differ from their predecessors): *)
    pathCount := 0;
    thisPath := " * * "; (* invalid so won't match. *)
    FOR fileIndex := 1 TO chanCount DO
      IF ThisPathIsDiff( fileIndex, thisPath ) THEN
        INC( pathCount );
        SetParameter( "path", pathCount, thisPath);
      END;
    END;

    WriteString2( "RangeADev := ", rangeMultipleString);
    WriteBlankLine;
    WriteLine( "StartTime := %StartTimeString");
    WriteBlankLine;

    WriteString("erase");
    FOR fileIndex := 1 TO chanCount DO
      WriteStrCard( " f", fileIndex);
    END;
    WriteBlankLine;

    (* each channel is a file. *)
    (* these are the fN = file %(path1)%(group)00.SMD lines *)
    pathCount := 0;
    thisPath := " * * "; (* invalid path *)
    FOR fileIndex := 1 TO chanCount DO
      IF ThisPathIsDiff( fileIndex, thisPath ) THEN
        INC( pathCount );
      END;
      WriteStrCard( "f", fileIndex);
      WriteStrCard( " = file %(path", pathCount);
      WriteZeroCard( ")%(group)", fileToChanMap[ fileIndex ]);
      WriteString( ".SMD start startTime");
      WriteBlankLine;
    END; (* for fileIndex *)

    (* these are the file labels *)
    FOR fileIndex := 1 TO chanCount DO
      channo := fileToChanMap[fileIndex];
      DTChannels.GetChanTemp( channo, CTI);
      WriteStrCard( "label f", fileIndex);
      WriteZeroCard( " = %(group)", channo);
      WriteString2( " ", CTI.signalLabel);
      WriteBlankLine;
    END;
    WriteBlankLine;

    WriteSMCVars;

    FOR fileIndex := 1 TO chanCount DO
      WriteStrCard( "read f", fileIndex);
      WriteBlankLine;
    END;
  END WriteSMCFilesAndVars;


  PROCEDURE WriteSMCVars;
    (* generate variable names - write to .smc file *)
    (* the variable abreviations are followed by a 2-digit bandwidth *)
    (* the bandwidths are the frequency array indexes *)
    (* variables being summed over multiple freq ranges are expressed as *)
    (* the sum of the constituent ranges. *)
    (* Also, loads the graphElem record for the graphList *)
    VAR
      directRequest : BOOLEAN;
      bandStr : ARRAY [0..MaxBandStrLen] OF CHAR;
      varSet : PassVars.WhichVars;
      varSetIndex : CARDINAL;

    PROCEDURE MakeStringsForOneVar;
      (* For one variable, generate all of the field definitions for all
        bands and band ranges for that variable.
        Also generates variable labels and saves data for graphs. *)
      CONST
        NoChanSetIndex = 0C;
        (* number of pairs of different bands: *)
      VAR
        chanIndex : CARDINAL;
        numChanSets    : ChanSetIndexRange;
        labelChans : ChanSet;

        bandIndex  : CARDINAL;
        bandIndex2 : CARDINAL;
        bandVarIndex : CARDINAL;
        localVarInfoPtr : PassVars.VariableInfoPtr;
        varLabel : PassVars.ShortVarLabelType;
        chanSetIndex : ChanSetIndexRange;
        comboIndex   : CARDINAL;
        varsOneBand : PassVars.BandVariables;


      PROCEDURE MakeFullVarName;
        (* initializes graphElem.bandVarName  and bandStr *)
        VAR
          bandStr2 : ARRAY [0..2] OF CHAR;
      BEGIN
        StrEdit2.CardinalToZeroStr( bandIndex, 2, bandStr );
        IF bandIndex # bandIndex2 THEN
          StrEdit2.CardinalToZeroStr( bandIndex2, 2, bandStr2 );
          StrEdit.Append(bandStr, bandStr2);
        END;
        M2Strings.Concat( graphElem.varAbbrev, bandStr, graphElem.bandVarName);
      END MakeFullVarName;


      PROCEDURE GetTestBand
                (     chan      : PassTypes.ChannelRange;     (* in *)
                      bandIndex : DTPanSpecs.BandLimRange;     (* in *)
                  VAR band      : DTPanSpecs.APanBand );       (* out *)
        (* depending on varClass being Derivative or Baseline or FFT, *)
        (* returns the band value for the given channel and bandindex *)
        VAR
          pPanSpec : DTPanSpecs.PanSpecPtrType;

        PROCEDURE GetBandValue( which : DTPanSpecs.BandTypeEnum);
        BEGIN
          IF bandIndex <= 1 + DTPanSpecs.BandCount( pPanSpec^, which) THEN
            band := DTPanSpecs.BandValue( pPanSpec^, which, bandIndex);
          END;
        END GetBandValue;

      BEGIN
        band := 0.0;
        IF NOT DTPanSpecs.GetSpecPtr( chan, pPanSpec) THEN
          RETURN;
        END;
        CASE graphElem.varSpec.class OF
            PassVars.Baseline:    GetBandValue( DTPanSpecs.Baseline);
          | PassVars.Derivative:  GetBandValue( DTPanSpecs.Deriv);
          | PassVars.FFT:         GetBandValue( DTPanSpecs.FFT);
        END;
      END GetTestBand;


      PROCEDURE MakeLabelsForVarBand( chansThisVar : ChanSet);
        (* contructs label statements for a variable - band combo *)
        (* Loads many of the fields in graphElem *)
        CONST
          DummyCode = 0;
        VAR
          firstChan : BOOLEAN;
          transIndex : CARDINAL;
          chanIndex : CARDINAL;
          CTI : DTChannels.ChannelTempInfoType;
          bandsDifferForChannels : BOOLEAN;

        PROCEDURE CheckIfBandsDiffer() : BOOLEAN;
          (* returns true if any two channels use this frequency band
             differently from each other. In this case, we will explicitly
            label each of them (later).
          *)
          VAR
            chanIndex1, chanIndex2 : CARDINAL;
            testBandLo1, testBandHi1 : DTPanSpecs.APanBand;
            testBandLo2, testBandHi2 : DTPanSpecs.APanBand;
        BEGIN
          FOR chanIndex1 := PassTypes.MinChanNum TO PassTypes.MaxChanNum-1 DO
            IF chanIndex1 IN chansThisVar THEN
              GetTestBand( chanIndex1, bandIndex,    testBandLo1 );
              GetTestBand( chanIndex1, bandIndex2+1, testBandHi1 );
              FOR chanIndex2 := chanIndex1+1 TO PassTypes.MaxChanNum DO
                IF (chanIndex2 IN chansThisVar) THEN
                  GetTestBand( chanIndex2, bandIndex,    testBandLo2 );
                  GetTestBand( chanIndex2, bandIndex2+1, testBandHi2 );
                  IF (testBandLo1 # testBandLo2) OR
                     (testBandHi1 # testBandHi2)
                  THEN
                    RETURN TRUE;
                  END;
                END;
              END;
            END;
          END; (* for *)
          RETURN FALSE;
        END CheckIfBandsDiffer;

      BEGIN (* procedure MakeLabelsForVarBand *)
        bandsDifferForChannels := CheckIfBandsDiffer();
        firstChan := TRUE;
        (* go through the channels to see if any conflict *)
        FOR chanIndex := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
          IF chanIndex IN chansThisVar THEN
            (* the first range always has no channel # appended to label *)
            PassVars.GetShortVarLabel( chanIndex, bandIndex, bandIndex2,
                                       graphElem.varSpec, varLabel );
            graphElem.varLabel := varLabel;
            graphElem.chan := chanIndex;
            DTChannels.GetChanTemp( chanIndex, CTI);
            graphElem.subject := CTI.subjectLabel;
            GetTestBand( chanIndex, bandIndex, graphElem.loBand);
            (* remember that high bandindex is one lower than actual *)
            GetTestBand( chanIndex, bandIndex2+1, graphElem.hiBand );
            FOR transIndex := 0 TO transCount DO
              (* graph elements loaded; create new graphList entry *)
              (* always have at least the transform "none" *)
              graphElem.transformN := transIndex;
              GenLists.ListInsert( graphElem, DummyCode,
                                   graphList, MAX(CARDINAL)) ;
            END;
            IF bandsDifferForChannels OR firstChan THEN
              firstChan := FALSE;
              WriteString4("label ", graphElem.bandVarName, RangeSuffix, "");
              IF bandsDifferForChannels THEN
                WriteStrCard( ".F", chanToFileMap[ chanIndex]);
              END;
              WriteString2( " = ", varLabel);
              WriteBlankLine;
            END; (* if NOT firstChan *)
          END; (* if chanIndex *)
        END; (* for chanIndex *)
      END MakeLabelsForVarBand;

    PROCEDURE VarsNeedVar
              ( someVars  : PassVars.WhichVars;
                VAR inSet : BOOLEAN   (* aVar is in someVars *)
              )           : BOOLEAN;  (* aVar is in, or needed by someVars *)
      (* If graphElem.varSpec is in the set someVars, return true and inSet true.
        If it is not in, but is needed by a ratio variable in the set, return
        true but inSet false.
        Otherwise return both false.
      *)
      CONST
        RatiosUseBLX = PassVars.BaseLineSet{ PassVars.IAH, PassVars.FRQ, PassVars.CLH, PassVars.SHP};
        RatiosUseTIM = PassVars.BaseLineSet{ PassVars.ASA, PassVars.FRQ, PassVars.SLP, PassVars.SHP, PassVars.ZSA};
        RatiosUseIAM = PassVars.BaseLineSet{ PassVars.ASA, PassVars.IAH, PassVars.SHP, PassVars.ZSA};
        RatiosUseCUL = PassVars.BaseLineSet{ PassVars.SLP, PassVars.CLH, PassVars.SHP};
        RatiosUseDZX = PassVars.DerivSet{ PassVars.DFQ, PassVars.DAC, PassVars.DAS, PassVars.DIA, PassVars.DSA};
        RatiosUseDTM = PassVars.DerivSet{ PassVars.DFQ, PassVars.DSL, PassVars.DIA, PassVars.DSA};
        RatiosUseDCL = PassVars.DerivSet{ PassVars.DAC, PassVars.DSL, PassVars.DAS, PassVars.DIA, PassVars.DSA};
        RatiosUsePOW = PassVars.FFTSet{PassVars.AMP, PassVars.APW};
      VAR
        bRatioSet : PassVars.BaseLineSet;
        dRatioSet : PassVars.DerivSet;
        fRatioSet : PassVars.FFTSet;
    BEGIN
      inSet := FALSE;
      IF someVars.class = graphElem.varSpec.class THEN
        CASE graphElem.varSpec.class OF
            PassVars.Baseline  :
              IF graphElem.varSpec.baseLineVar IN someVars.setBaseLine THEN
                inSet := TRUE;
                RETURN TRUE;
              ELSE
                CASE graphElem.varSpec.baseLineVar OF
                  PassVars.BLX : bRatioSet := RatiosUseBLX; |
                  PassVars.TIM : bRatioSet := RatiosUseTIM; |
                  PassVars.IAM : bRatioSet := RatiosUseIAM; |
                  PassVars.CUL : bRatioSet := RatiosUseCUL;
                  ELSE RETURN FALSE;
                END;
                RETURN bRatioSet * someVars.setBaseLine # PassVars.BaseLineSet{};
              END;

          | PassVars.Derivative:
              IF graphElem.varSpec.derivVar IN someVars.setDeriv THEN
                inSet := TRUE;
                RETURN TRUE;
              ELSE
                CASE graphElem.varSpec.derivVar OF
                  PassVars.DZX : dRatioSet := RatiosUseDZX; |
                  PassVars.DTM : dRatioSet := RatiosUseDTM; |
                  PassVars.DCL : dRatioSet := RatiosUseDCL; |
                  ELSE RETURN FALSE;
                END;
                RETURN dRatioSet * someVars.setDeriv # PassVars.DerivSet{};
              END;

          | PassVars.FFT:
              IF graphElem.varSpec.fftVar IN someVars.setFFT THEN
                inSet := TRUE;
                RETURN TRUE;
              ELSE
                CASE graphElem.varSpec.fftVar OF
                  PassVars.POW : fRatioSet := RatiosUsePOW;
                  ELSE RETURN FALSE;
                END;
                RETURN fRatioSet * someVars.setFFT # PassVars.FFTSet{};
              END;
          | PassVars.DC:
              IF graphElem.varSpec.dcVar IN someVars.setDC THEN
                inSet := TRUE;
                RETURN TRUE;
              ELSE
                RETURN FALSE;
              END;
        END; (* case *)
      END; (* if *)
      RETURN FALSE;
    END VarsNeedVar;

    PROCEDURE WriteVarDefinition;
      (* IAM03 = field IAM03
        or
        IAM0204 = band IAM 2 digits 2 to 4
        or
        ASA0204 = @interpolate( IAM0204 / TIM0204, ~ tim0204, 1)
      *)
      PROCEDURE BasicVar;
      BEGIN (* procedure BasicVar *)
        IF bandIndex = bandIndex2 THEN
          WriteString2( " = field ", graphElem.bandVarName);
        ELSE
          WriteString2( " = band ", graphElem.varAbbrev);
          WriteStrCard( " 2 digits ", bandIndex);
          WriteStrCard( " to ", bandIndex2);
        END;
      END BasicVar;

      PROCEDURE BandReplace( VAR formula, result : ARRAY OF CHAR);
      BEGIN
        M2Strings.Assign( formula, result);
        StrEdit.ReplaceStr( "_", bandStr, result);
      END BandReplace;

      PROCEDURE ReplaceAndWrite( formula : ARRAY OF CHAR );
        VAR
          result : ARRAY [0..100] OF CHAR;
      BEGIN
        BandReplace( formula, result);
        WriteString( result);
      END ReplaceAndWrite;

      PROCEDURE Ratio( formula, bottom : ARRAY OF CHAR );
        VAR
          result : ARRAY [0..100] OF CHAR;
          len    : CARDINAL;

        PROCEDURE Continue;
        BEGIN
          WriteLine(" \\");
          WriteString("          ");
        END Continue;
      BEGIN
        M2Strings.Concat(bottom, bandStr, graphElem.only); (* e.g. ONLY TIM0204
                                                         in graph definition *)
        BandReplace( formula, result);
        WriteString( " = @interpolate( "  );
        len := M2Strings.Length(result);
        IF len > 40 THEN
          Continue;
        END;
        WriteString2( result, ", "  );
        IF len > 50 THEN
          Continue;
        END;
        WriteString4("~", graphElem.only, ", 1)", "");
      END Ratio;

    BEGIN (* WriteVarDefinition *)
      WriteString( graphElem.bandVarName);
      graphElem.only := "";
      graphElem.freqType := FALSE;
      graphElem.origin   := FALSE;
      CASE graphElem.varSpec.class OF
          PassVars.Baseline  :
            CASE graphElem.varSpec.baseLineVar OF
                PassVars.ASA: Ratio( "IAM_ / TIM_",                            "TIM");
              | PassVars.IAH: Ratio( "IAM_ / BLX_",                            "BLX");
              | PassVars.CLH: Ratio( "CUL_ / BLX_ *1000",                      "BLX");
              | PassVars.SLP: Ratio( "CUL_ / TIM_ *1000",                      "TIM");
              | PassVars.FRQ: Ratio( "BLX_ / TIM_ /2",                         "TIM");
                     graphElem.freqType := TRUE;
              | PassVars.SHP: Ratio( "(CUL_/BLX_) * (TIM_/IAM_) *1000",        "IAM");
              | PassVars.ZSA: Ratio( "IAM_ / @sqrt(TIM_) * (PI/@sqrt(8*60*@interval(TIM_)))",
                                                                      "TIM");
              ELSE
                BasicVar;
              END;

        | PassVars.Derivative :
            CASE graphElem.varSpec.derivVar OF
                PassVars.DFQ: Ratio( "DZX_ / DTM_ /2",                         "DTM");
                     graphElem.freqType := TRUE;
              | PassVars.DSL: Ratio( "DCL_ / DTM_ *1000",                      "DTM");
              | PassVars.DAC: Ratio( "DCL_ / DZX_ *1000",                      "DZX");
              | PassVars.DAS: Ratio( "DCL_ / DZX_ *(1000/PI)",                 "DZX");
              | PassVars.DIA: Ratio(
              (* need setrangemedian here to keep resolution tolerable. *)
              "@setrangemedian(DCL_/DZX_,RangeADev) *DTM_*(1000/PI)",
                                                                      "DZX");
              | PassVars.DSA: Ratio(
                      "(DCL_/DZX_)*@sqrt(DTM_)*(1000/@sqrt(8*60*@interval(DTM_)))",
                                                                      "DZX");
              ELSE
                BasicVar;
              END;
        | PassVars.FFT :
            CASE graphElem.varSpec.fftVar OF
                PassVars.APW: ReplaceAndWrite( " = POW_ * (100/60/@interval(POW_))"  );
              | PassVars.AMP: ReplaceAndWrite(
                      " = @sqrt( POW_ * (100/60/@interval(POW_)) )"  );
              ELSE
                BasicVar;
              END;
        | PassVars.DC :
            (*  MAX01 = field MAX
                MAX01_origin = @min(MAX01) * 0.98
             (should not be as high as 0.99 because of limitation in
             XYGraphs; will not show Y labels if range/hiRange <= 0.01 ) *)
            WriteString2( " = field ", graphElem.varAbbrev);
            WriteBlankLine;
            graphElem.origin := TRUE;
            WriteString4( graphElem.bandVarName, "_origin = @min(",
                          graphElem.bandVarName, ") * 0.98" )
      END;
      WriteBlankLine;
    END WriteVarDefinition;

    BEGIN (* procedure MakeStringsForOneVar *)
      PassVars.GetVarAbbrev( graphElem.varSpec, graphElem.varAbbrev);
      FOR bandIndex := 1 TO MAX(ComboRange) DO
        chanSetIndices[ bandIndex] := NoChanSetIndex;
      END;
      numChanSets := 0C;

      FOR chanIndex := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
        (* copy the pointer for convenience and efficiency *)
        localVarInfoPtr := PassVars.pBandVars.ptrArray[ chanIndex ];
        IF localVarInfoPtr # NIL THEN
          (* here's a channel with some variables *)
          FOR bandVarIndex := 0 TO localVarInfoPtr^.varHeader.bandVarRecCount-1
          DO                   (* look at each element in the channels *)
            varsOneBand := localVarInfoPtr^.bandVarArray[ bandVarIndex ];
            IF VarsNeedVar( varsOneBand.vars, directRequest) THEN
              comboIndex   := ComboIndex(varsOneBand.loBand, varsOneBand.hiBand);
              chanSetIndex := chanSetIndices[comboIndex];
              IF chanSetIndex = NoChanSetIndex THEN
                IF numChanSets # MAX(ChanSetIndexRange) THEN
                  INC(numChanSets);
                  chanSetIndex := numChanSets;
                  chanSetArray[ numChanSets] := ChanSet{};
                  chanSetLabelArray[numChanSets] := ChanSet{};
                  chanSetIndices[comboIndex] := chanSetIndex;
                END;
              END;
              INCL( chanSetArray[ chanSetIndex], chanIndex );
              IF directRequest THEN
                INCL( chanSetLabelArray[chanSetIndex], chanIndex );
              END;
            END; (* if *)
          END; (* for bandVarIndex *)
        END; (* if localVarInfoPtr *)
      END; (* for chanIndex *)

      FOR bandIndex := MIN( DTPanSpecs.BandsRange ) TO
                       MAX( DTPanSpecs.BandsRange )
      DO
        FOR bandIndex2 := bandIndex TO MAX( DTPanSpecs.BandsRange ) DO
          (* we process the diagonal  here too (change 9/97) *)
          chanSetIndex := chanSetIndices[ ComboIndex(bandIndex, bandIndex2)];
          IF chanSetIndex # NoChanSetIndex THEN
            MakeFullVarName;
            WriteVarDefinition;
            labelChans := chanSetLabelArray[chanSetIndex];
            IF labelChans # ChanSet{} THEN
              (* IAM03R = @setrangemedian( IAM03, 6) *)
              WriteString4( graphElem.bandVarName, RangeSuffix,
                            " = @setrangemedian( ", graphElem.bandVarName);
              WriteString( ", RangeADev)");
              WriteBlankLine;
              (* IAM03R.F1 = label ... *)
              MakeLabelsForVarBand( labelChans);
            END;
            WriteBlankLine;
          END;
        END; (* for bandIndex2 *)
      END; (* for bandIndex *)
    END MakeStringsForOneVar;

  BEGIN (* procedure WriteSMCVars *)
    WriteLine( 'InvisibleChar == "ÿ"  ; Ascii 255');
    WriteLine( 'PI == 3.1415926536');
    WriteLine( 'label *(only) = %InvisibleChar');
    WriteBlankLine;
    (* loop through all variables checking whether or not they are used. *)
    varSet.class := MIN(PassVars.VarClass);
    LOOP
      varSetIndex := 0;
      WHILE PassVars.GetNextVariableInSet( varSet, TRUE, varSetIndex,
                                           graphElem.varSpec)
      DO
        MakeStringsForOneVar;
      END;
      IF varSet.class = MAX(PassVars.VarClass) THEN
        EXIT;
      END;
      INC(varSet.class);
    END; (* loop *)
  END WriteSMCVars;

  PROCEDURE WriteSMCTransforms;
    (* generate transforms and transform labels as well as time lines *)
    VAR
      transIndex : CARDINAL;
      startMin : CARDINAL;
      transFound : BOOLEAN;
      transOutStr : ARRAY [0..80] OF CHAR;
      transStr : ARRAY [0..2] OF CHAR;
      localTransCount : CARDINAL;             (* used for label generation *)
      dummyCode : CARDINAL;            (* don't care what returns *)

    PROCEDURE SetTransStem;
      (* create transformation output stem *)
    BEGIN
      transFound := TRUE;
      INC( localTransCount );
      StrConv.CardinalToStr( localTransCount, 1, transStr );
      StrEdit2.Concat4( "trans", transStr, " = transform", "", transOutStr );
    END SetTransStem;

    PROCEDURE WriteVarBand;
    BEGIN
      WriteString( graphElem.bandVarName);
      WriteStrCard( ".F", chanToFileMap[ graphElem.chan]);
    END WriteVarBand;

  BEGIN
    GenLists.GetElmt( graphList, 1, graphElem, dummyCode );
    WriteString( "EndTime := StartTime + @interval(");
    WriteVarBand;
    WriteString( ") * @count( ");
    WriteVarBand;
    WriteLine( ")");
    WriteLine( "time StartTime to EndTime by 30");
    WriteLine( "vertical numbering some width 5" );
    WriteLine( "penwidth 3 3");
    WriteBlankLine;
    (* put out the transforms *)
    localTransCount := 0;
    FOR transIndex := 1 TO NumTransforms DO
      transFound := FALSE;
      (* for each transform, may or may not have label, reduction, smooth *)
      IF NOT PosUtils.IsBlank( transReducs[ transIndex ] ) THEN
        SetTransStem;
        StrEdit2.Concat4( transOutStr, " reduce ", transReducs[ transIndex ], "",
          transOutStr );
      END;
      IF NOT PosUtils.IsBlank( transSmooths[ transIndex ] ) THEN
        IF NOT transFound THEN
          SetTransStem;
        END;
        StrEdit2.Concat4( transOutStr, " smooth ", transSmooths[ transIndex ], "",
          transOutStr );
      END;
      IF transFound THEN
        (* there was at least either a reduction or a smooth, so output *)
        WriteLine( transOutStr );
        IF NOT PosUtils.IsBlank( transNames[ transIndex ] ) THEN
          WriteString4( "label trans", transStr, " = ", transNames[transIndex]);
        END;
        WriteBlankLine;
      END;
    END; (* for transIndex *)
    WriteBlankLine;
  END WriteSMCTransforms;

  PROCEDURE WriteSMCGraphs;
    (* create list of graphs, sort them, and output *)
    CONST
      MaxWindowsPerDisplay = 10;
    VAR
      nWindows : CARDINAL;
      listPos : CARDINAL;              (* where you are in the output list *)
      winPos : CARDINAL;
      listLen : CARDINAL;
      winIndex : CARDINAL;
      prevElem : GraphInfo;          (* what to compare against *)
      dummyCode : CARDINAL;            (* don't care what returns *)
      atTop : BOOLEAN;                 (* TRUE if just starting displays *)
      firstWin : BOOLEAN;              (* TRUE on first window of display *)
      sameGraphLine : BOOLEAN;
      defaultCloudMode : BOOLEAN;       (* true if at least one transform. *)
      cloudMode : ARRAY [1..MaxWindowsPerDisplay] OF BOOLEAN;
      cloudCount : CARDINAL;
      buildingGraphLine : BOOLEAN;


    PROCEDURE ElementsDiffer
              (    which : BreakEnum;
                   elem1 : GraphInfo;
                   elem2 : GraphInfo
              ) : BOOLEAN;
      (* are the two elements different according to the specs? *)
      VAR
        specIndex : CARDINAL;
        specs : DispSpecType;
    BEGIN
      specs := dispSpecs[which];
      FOR specIndex := 1 TO M2Strings.Length( specs ) DO
        IF CompareElements( specs[specIndex-1], elem1, elem2) # 0 THEN
          RETURN TRUE;
        END;
      END;
      RETURN FALSE;
    END ElementsDiffer;

    PROCEDURE LookAheadForWindows;
      (* Sets nWindows, which is needed for the "erase g1 g2...." line.  *)
      (* need to calculate the number of windows for the next display.
        this is very tricky, as it depends on when combinations specified
        in dispSpecs change. *)
      VAR
        nextSpot : CARDINAL;
        lastElem : GraphInfo;
        thisElem : GraphInfo;
    BEGIN
      nextSpot := listPos;             (* remember where to return to *)
      nWindows := 1;
      GenLists.GetElmt( graphList, nextSpot, lastElem, dummyCode );
      LOOP      (* don't know when to stop yet! *)
        INC( nextSpot );
        IF nextSpot > listLen THEN       (* don't go past end of list *)
          EXIT;
        END;
        GenLists.GetElmt( graphList, nextSpot, thisElem, dummyCode );
        (* check display break - if it changes, you're done *)
        IF ElementsDiffer( BreakDisp, lastElem, thisElem) THEN
          EXIT;
        END;
        (* now, check and see if it differs from previous element *)
        IF ElementsDiffer( BreakWin, lastElem, thisElem) THEN
          (* here's where the window break is *)
          INC( nWindows );
        END;
        lastElem := thisElem;
      END; (* loop  *)
      (* number of windows per display is limited *)
      nWindows := Numbers.Min( MaxWindowsPerDisplay, nWindows );
    END LookAheadForWindows;

    PROCEDURE FinishPreviousGraphLine;
      (* Note: these depend on the fact that we only put one var and one
        file on a single graphic def line (else we might have conflicts) *)
    BEGIN
      IF buildingGraphLine THEN
        buildingGraphLine := FALSE;
        IF prevElem.only[0] # 0C THEN
          WriteString2(" only ", prevElem.only);
        END;
        IF prevElem.freqType AND (prevElem.loBand > 0.0) THEN
          WriteStrReal(" origin ", prevElem.loBand, 3);
        ELSIF prevElem.origin THEN
          WriteString2(" origin ", prevElem.bandVarName);
          WriteStrCard( "_origin.f", chanToFileMap[ prevElem.chan ]);
        END;
      END;
      WriteBlankLine;
    END FinishPreviousGraphLine;

    PROCEDURE WriteDisplayLine;
      (* close off the previous display: "display g1 g2... *)
      VAR
        winIndex : CARDINAL;
        firstCloud : BOOLEAN;
    BEGIN
      FinishPreviousGraphLine;
      WriteString( "display" );
      firstCloud := TRUE;
      FOR winIndex := 1 TO nWindows DO
        WriteStrCard( " g", winIndex);
        WriteString( DispSuffix);
        IF cloudCount = 1 THEN
          IF cloudMode[winIndex] THEN
            WriteString( ' "@c"'); (* cloud this window *)
          END;
        ELSIF cloudCount = nWindows THEN
          IF winIndex = nWindows THEN
            WriteString( ' "c@c"'); (* coordinate and cloud all windows *)
          END;
        ELSIF cloudCount # 0 THEN
          (* specify cloud or uncoordinate for each window: *)
          (* We omit the closing double quote (it comes next): *)
          IF cloudMode[winIndex] THEN
            WriteString( ' "@c'); (* cloud this window. *)
          ELSE
            WriteString( ' "u'); (* uncoordinated non-cloud window *)
          END;
          IF winIndex=nWindows THEN
            WriteString( 'c"');  (* coordinate all clouded windows. *)
          ELSE
            WriteString( '"');   (* just close the quote *)
          END;
        END;
      END;
      WriteBlankLine;
      WriteBlankLine;
    END WriteDisplayLine;

  BEGIN (* procedure WriteSMCGraphs *)
    (* load the order array from the DispSpecs arrays *)
    (* note: the issue of default values has not been addressed *)
    StrEdit2.Concat4( dispSpecs[BreakDisp], dispSpecs[BreakWin],
                      dispSpecs[BreakSeq], "", order );
    GenLists.SortList( graphList, ListOrder );
    (* now, write out the graph specifications *)
    (* the list elements are in order; that doesn't tell when to break them *)
    listLen := GenLists.ListLength( graphList );
    defaultCloudMode := (transCount > 0) AND (order[MaxSortAbbrev-1] = "T");

    atTop := TRUE;
    buildingGraphLine := FALSE;
    winIndex := 1;
    (* go through all graph list elements *)
    FOR listPos := 1 TO listLen DO
      sameGraphLine := FALSE;
      GenLists.GetElmt( graphList, listPos, graphElem, dummyCode );
      IF atTop
        OR ( ElementsDiffer( BreakWin, prevElem, graphElem) AND
             (winIndex >= MaxWindowsPerDisplay) )
        OR ElementsDiffer( BreakDisp, prevElem, graphElem)
      THEN
        (* new display *)
        IF NOT atTop THEN
          WriteDisplayLine;
        END;
        atTop := FALSE;              (* only enter once this way *)
        LookAheadForWindows;               (* sets nWindows *)

        (* put out the "erase g1 g2 ... " line - starts a display *)
        WriteString("erase");
        FOR winIndex := 1 TO nWindows DO
          WriteStrCard( " g", winIndex);
        END;
        winIndex := 1;
        firstWin := TRUE;
        cloudMode[1] := defaultCloudMode;
        cloudCount := ORD(defaultCloudMode);
        winPos := listPos;        (* remember this location *)
      ELSIF ElementsDiffer( BreakWin, prevElem, graphElem) THEN
        (* window string is different for each window *)
        INC( winIndex );
        cloudMode[winIndex] := defaultCloudMode;
        INC(cloudCount, ORD(defaultCloudMode));
      ELSE
        sameGraphLine :=
          (CompareBands(    prevElem, graphElem) = 0) AND
          (CompareVariables(prevElem, graphElem) = 0) AND
          (CompareChannels( prevElem, graphElem) = 0) AND
          (CompareSubjects( prevElem, graphElem) = 0);
        (* cloud mode logic: if we're in the same window, but are generating
          a new graph definition line which does not begin with transform 0,
          then the transforms are not the final sort, so don't use cloud.
        *)
        IF NOT sameGraphLine AND (graphElem.transformN # 0) AND
           cloudMode[winIndex]
        THEN
          cloudMode[winIndex] := FALSE;
          DEC(cloudCount);
        END;
      END;
      IF NOT sameGraphLine THEN
        FinishPreviousGraphLine;
        buildingGraphLine := TRUE;
        WriteStrCard( "g", winIndex );
        WriteString4( " = graph ", graphElem.bandVarName, RangeSuffix, " from ");
        WriteStrCard( "f", chanToFileMap[ graphElem.chan ]);
        WriteString( " with" );
      END;
      IF graphElem.transformN = 0 THEN
        WriteString( " none" );
      ELSE
        WriteStrCard( " trans", graphElem.transformN );
      END;

      prevElem := graphElem;
    END; (* for listPos *)
    (**** at the very end - what if NO displays? *)
    WriteDisplayLine;
  END WriteSMCGraphs;

  PROCEDURE DumpGraphList;
    (* debugging only  - writes the graph list to a file, after sort *)
    VAR
      listIndex, typeCode, graphHandle : CARDINAL;
      indexStr, chanStr, transStr : ARRAY [0..3] OF CHAR;
      realStr : ARRAY [0..10] OF CHAR;
  BEGIN
    (********************  for debugging
    (* open the output file *)
    StringIO.PrintMessage(FileIO.CreateFile( graphHandle, "graphlst.txt" ));
    (* traverse the list in order *)
    StringIO.WriteEol( graphHandle, "" );
    StringIO.WriteEol( graphHandle,
      "index: subject, channel, transform, variable, bands, varname, varLabel" );
    FOR listIndex := 1 TO GenLists.ListLength( graphList ) DO
      GenLists.GetElmt( graphList, listIndex, graphElem, typeCode );
      (* write out the elements *)
      StrConv.CardinalToStr( listIndex, 3, indexStr );
      StringIO.WriteStr( graphHandle, indexStr );
      StringIO.WriteStr( graphHandle, ": " );
      StringIO.WriteStr( graphHandle, graphElem.subject );
      StringIO.WriteStr( graphHandle, "," );
      StrConv.CardinalToStr( graphElem.chan, 2, chanStr );
      StringIO.WriteStr( graphHandle, chanStr );
      StringIO.WriteStr( graphHandle, "," );
      StrConv.CardinalToStr( graphElem.transformN, 2, transStr );
      StringIO.WriteStr( graphHandle, transStr );
      StringIO.WriteStr( graphHandle, ", " );
      StringIO.WriteStr( graphHandle, graphElem.varAbbrev );
      StringIO.WriteStr( graphHandle, "," );
      StrConv.RealToStr( graphElem.loBand, 2, 7, realStr );
      StringIO.WriteStr( graphHandle, realStr );
      StringIO.WriteStr( graphHandle, "," );
      StrConv.RealToStr( graphElem.hiBand, 2, 7, realStr );
      StringIO.WriteStr( graphHandle, realStr );
      StringIO.WriteStr( graphHandle, ", " );
      StringIO.WriteStr( graphHandle, graphElem.bandVarName );
      StringIO.WriteStr( graphHandle, ", " );
      StringIO.WriteEol( graphHandle, graphElem.varLabel );
    END;
    StringIO.PrintMessage(FileIO.CloseHandle( graphHandle ));
   for debugging ****************)
  END DumpGraphList;


  PROCEDURE WriteSMCHeader;
    (* output the comment line at the top *)
  BEGIN
    WriteString(
      "comment  Smooth command file. Created automatically for group ");
    WriteLine( DTConfig.COI.GroupName);
    WriteBlankLine;
  END WriteSMCHeader;

  VAR
    fileOut : PassTypes.LongFileName;

BEGIN (* procedure WriteOutSMCFile *)
  IF NOT OpenSMCFile() THEN
    RETURN FALSE;                      (* allow return to menu *)
  END;
  GenLists.NewList( graphList );
  numParams := 0;
  (* the following output parts of the .SMC file in order *)
  WriteSMCHeader;
  WriteSMCFilesAndVars;  (* by far the most substantial *)
  WriteSMCTransforms;
  WriteSMCGraphs;
  DumpGraphList;
  GenLists.DisposeList( graphList );
  WriteLine("comment End of smooth command file.");
  CloseSMCFile;
  M2Strings.Concat( currentPath, actualFileName, fileOut );
  SmooPass.SetAutoCommandFilename(fileOut);
  RETURN TRUE;
END WriteOutSMCFile;


PROCEDURE ChangeFrameField( VAR contents : ARRAY OF CHAR; fname : ARRAY OF CHAR );
BEGIN
  ControlUtils.ChangeField( DspFiles.MainFrame, contents, fname, TRUE );
END ChangeFrameField;

PROCEDURE SetGroupNameInFrame( name : ARRAY OF CHAR);
BEGIN
  ChangeFrameField( name, "GroupName");
END SetGroupNameInFrame;

PROCEDURE SetChannelListInFrame( text : ARRAY OF CHAR);
BEGIN
  ChangeFrameField( text, "ChannelList");
END SetChannelListInFrame;


PROCEDURE ReadAndRestorePSSTable;
  (* Even through the table was visible, it has been replaced in MainFrame
    by the menu. Now we need its contents again (which are in the mailbox). *)
BEGIN
  ReadAFrame( "PSSTable");
  MailBox3.RestoreFrameFields( DspFiles.MainFrame);
END ReadAndRestorePSSTable;


PROCEDURE CheckScreenAndSaveInMailbox;
BEGIN
  GetSetupFromScreen;
  IF PosUtils.IsBlank( dispSpecs[ BreakDisp ]) AND
    PosUtils.IsBlank( dispSpecs[ BreakWin ]) AND
    PosUtils.IsBlank( dispSpecs[ BreakSeq ])
  THEN (* set default break specs: *)
    dispSpecs[ BreakDisp ] := "nc";
    dispSpecs[ BreakWin ]  := "vf";
    dispSpecs[ BreakSeq ]  := "t";
    ChangeFrameField( dispSpecs[ BreakDisp ], DBrk);
    ChangeFrameField( dispSpecs[ BreakWin ], WBrk);
    ChangeFrameField( dispSpecs[ BreakSeq ], WSort);
  END;
  IF PosUtils.IsBlank( rangeMultipleString) THEN
    rangeMultipleString := "10";
    ChangeFrameField( rangeMultipleString, RMult);
  END;
  (* remember the changes made above *)
  MailBox3.SaveFrameFields( DspFiles.MainFrame );
  FramePainter.ShowDisplayFrame( DspFiles.MainFrame, 0, 0, 0, 0 );
END CheckScreenAndSaveInMailbox;

PROCEDURE Control;
BEGIN
  PGVMode.genVMode := PGVMode.NoAction; (* to pass back to PassOver *)
  PGVMode.SaveGenVMode;
  SmooPass.SetAutoCommandFilename("");
  IF NOT Frames3.InitKeepScreen( saveScreen ) THEN
    PassError.MemoryShortage( " screen buffer.", TRUE );        (* fatal *)
  END;

  (* find out where you are - used to provide full pathname for .SMC file *)
  GetCurrentPath( currentPath );
  (* get default values from the previous run, if any *)
  ReadAndRestorePSSTable;

  (* If PGV was last mail user, get group and channel info.  *)
  (* Else wipe out group and channel information from screen. *)
  groupChosen := DTConfig.Restore() AND
              (DTConfig.COI.AnalysisMode = DTConfig.ReadData) AND
              DTPanSpecs.Restore() AND
              DTChannels.Restore() AND
              PassVars.Restore();
  IF NOT groupChosen THEN
    SetGroupNameInFrame( AllBlanks);
    SetChannelListInFrame( AllBlanks);
  ELSE
    SetGroupNameInFrame( DTConfig.COI.GroupName);
    MakeListOfChannels;
    SetChannelListInFrame( chanList);
  END;
  CheckScreenAndSaveInMailbox;

  LOOP
    (* put up the menu *)
    ReadAFrame( "PSSMainMenu");
    InputManager.ControlFrame( DspFiles.MainFrame, 0, "", FALSE, nextFrame );
    IF CompareFrameName( "PSSChoose") THEN
      PGVMode.genVMode := PGVMode.SetSmoothVars;
      PGVMode.SaveGenVMode;
      EXIT;
    ELSIF CompareFrameName( "PSSTable" ) THEN
      (* this is the Edit option from the main menu *)
      ReadAndRestorePSSTable;
      FramePainter.ShowDisplayFrame( DspFiles.MainFrame, 0, 0, 0, 0 );
      InputManager.ControlFrame( DspFiles.MainFrame, 0, "", FALSE, nextFrame);
      IF DspFiles.MainFrame^.FrameChanged THEN
        DspFiles.MainFrame^.FrameChanged := FALSE;
        CheckScreenAndSaveInMailbox;
      END;
    ELSIF CompareFrameName("PSSVarNames") THEN
      (* show a screen with the group, each channel, bands, and variables *)
      IF groupChosen THEN
        Frames3.SaveKeepScreen( saveScreen );
        ShowVarNames;
        Frames3.RestoreKeepScreen( saveScreen );
      END;
    ELSIF CompareFrameName("PSSUse") THEN
      Frames3.SaveKeepScreen( saveScreen );
      ReadAndRestorePSSTable;
      IF NOT groupChosen THEN
        PassError.MessageBox1(
          "You must choose group and channels before Use" );
      ELSE
        PassError.PleaseWait1("Checking specifications");
        IF ValidateAllSpecs() THEN (* reads specs from screen, then validates *)
          PassError.PleaseWait1("Writing smooth command file");
          IF WriteOutSMCFile() THEN          (* prepare for graphs *)
            VWindows.ClearScreen;
            EXIT;                (* Automatic smooth chosen. *)
          END;
        ELSE
          PassError.MessageBox1(
            "Error in specifications. You must Edit before you can Use them" );
        END;
      END; (* if NOT *)
      Frames3.RestoreKeepScreen( saveScreen );
    ELSIF CompareFrameName("PSSQuit") THEN
      (* go back to Pass main menu *)
      EXIT;
    ELSE ;
    END; (* if CompareFrameName *)
  END; (* loop  *)
  (* clean up allocated screen buffer *)
  Frames3.DisposeKeepScreen( saveScreen );
END Control;

BEGIN (* module RunSmooSetup *)
  PassBegEnd.CommonInit;
  Control;
  PassBegEnd.ShutDownAtEnd;
END RunSmooSetup. (* module *)
(* CRC = 43394;108 07 26 21 51 18 *)
