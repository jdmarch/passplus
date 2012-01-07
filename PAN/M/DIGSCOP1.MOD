IMPLEMENTATION MODULE DigScop1;
(*
Copyright (c) Delta Software, 1990-2005. All rights reserved.
System:     Pass Plus
Last Edit:  October 25, 2005
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Overlaid module for initialization (and allocation) of montage data.
  Temporary switch: /MONTLABEL n, where n is 3 to 19.
	Switch /INVERT to invert all display polarities.

Revision History:
  Created from DigScope, November 16, 1990 - mbc.
  November 11-15, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Now get calibrateScale from GetChanTemp CTI instead of from OCH.
  December 1, 1992 - use new PosUtils.EqualVal when needed.
  April 9, 1993 - use DigScope.OscVertScaleReset instead of VertScale.
    Adjust positions and sizes of panels to leave a slight border at top
    and right, since using white screen now.
    Use more constants imported directly from DigScop0, rather than
    redefining them here; also have the names for Y and X ranges be clearer.
    Use ScopMontage.FullScreenScaler,RealScreenScaler instead of 100.
    Fix old bugs: left no gap above 1-channel montage, and confused units
    for MI.interPanelGap.
  April 11, 1993 - init Display one time only. Move LabelInfo here from
    DigScop0. (Only used here.)
    Use label coordinates = 0 to indicate no label, eliminating plotSubject etc.
  April 12-14, 1993 - initialize CH.gridSpacing to ORD(MC.drawBaseline).
    Use DigScop0.NoCursor, NoLabel, instead of direct constants.
    Move xLineStart to left by 1 char space (less blank after axis).
    Make double-width labels shorter by about 4 characters, and pack
    more into them when possible. This is just the beginning of simplifying
    label placement, which is horribly convoluted.
    Crunch blanks from labels (in particular, numeric ones).
  April 15, 1993 - initialize new CH.x/yFlagsLabel, hiFiltered, truncation,
    yBaseAdjust. Adapt to other changes in DigScop0.
  April 16-17, 1993 - Add range check for ScopMontage.panelWidthSecs.
    Change CH.uVPerDispOrig to uVPerDisp. (orig should be in .MC).
    Change maxScaleFactor to maxPercentGain, and use hex percent instead
    of decimal (so halving and doubling are reversible.)
  April 18, 1993 - use DigScope.NoChannel instead of DigScop0.NoCursor.
    Remove references to MC.calibrateLabel: always allow 3 chars; contents
    will be defined dynamically.
  April 21, 1993 ensure that mainPanelSize is even so that baseline will
     be at exact center of panel.
  July 23, 1993 - change module header comments only.
  August 27, 1993 - fix bug: when parameters are extreme, CH.yScaleFactorOrig
    could be zero; this led to a divide by zero in DigScope.ConvertSample.
    In general, improve scale factor computation and use.
  December 3-4, 1993 - introduce temporary /MONTLABEL nn switch, to permit
    user-specified label widths in montage. Adjust label indentation
    accordingly.
  July 25, 1994 - fix bug: now that user can specify label width in montage
    specification, we also need to check it, adjust margins, etc. just ast
    with /MONTLABEL. Also, remove redundant or verbose WITH statements.
  October 12, 1994 - Initialize new CH.subjSeqNum
  November 19, 1994 - prepend new record name SCM to panelWidthSecs.
  November 30, 1994 - use OvlTermProc for montage and channel structure
    allocation instead of VStorage.
  January 1, 1995 - eliminate MI.xPixelsInSection, MI.leftmostData.
  August 7, 1997 - when there's room, put flags label on its own line.
    (Done as a tag-on kludge, not as part of main label line positioning).
    In proc OscMontageInit, init new global DigScop0.GrayData to true.
  September 21, 1998 - cleanup some prolix "with" statements using
		new var thisMontInfoPtr.  Process new MC.invertPolarity and /INVERT switch.
  March 19, 2000 - Invertpolarity is now a bit in the flag set, not a boolean.
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
	January 26, 2004 - don't call obsolete module Displays; instead just
		VGAGraphics.Init.
	October 25, 2005 - moved code which set MC.centerDispSampleMULT from
		PDSMontage.GenerateMontVars to DigScop1.SetChannelVariables, because it
		must be calculated after CTI.calibrateScale is known, which for some
		foreign files will not be until after GenerateMontVars is called by
		PDSLinks.

 *)

(* Logi *)
IMPORT SYSTEM, RTSMain, MathLib0;
(* PMI *)
IMPORT VStorage, Numbers, PosUtils, StrEdit;
(* JM *)
IMPORT Numbers2, OsInterface, OvlTermProc, VGAGraphics;
(* Pass *)
IMPORT DigScope, DigScop0, DTChannels, PassError, PassTypes, ScopMontage,
  PassOptions, M2Strings;

FROM ScopMontage IMPORT MontChanRange, MinMontChan, MaxMontChan;

CONST
	SampleRange = PassTypes.MaxRawSample - PassTypes.MinRawSample;
  ExtraDouble = 8;  (* size of optional increase in label width. *)
TYPE
  Xcoord = DigScop0.Xcoord;
  Ycoord = DigScop0.Ycoord;
  LabelBufferType = (Top, Bottom, Middle, Small);

  LabelInfoType =
    RECORD
      LI :                             (* to use inside WITH *)
        RECORD
          firstSubject : BOOLEAN;      (* TRUE if prev. subject different *)
                                       (* also means this is a "lead" chan *)
          nLabelRowsReq : CARDINAL;    (* Number of rows "requested" *)
          nLabelRowsDem : CARDINAL;    (* Number of rows "demanded" *)
          availRows : CARDINAL;        (* # rows available in this channel. *)
          yLabelMax : Ycoord;          (* y-maximum for labels *)
          yLabelMin : Ycoord;          (* y-minimum for labels *)
          numCollisions : CARDINAL;    (* who does yLabel Min, Max collide? *)
          conflictChan1 : CARDINAL;    (* first conflicting channel *)
          conflictChan2 : CARDINAL;    (* second conflicting channel *)
          labelBuffer : LabelBufferType; (* relative position of panel *)
        END; (* record  *)
    END; (* record  *)

CONST
  MinLabelWidth = DigScop0.FlagsWidth + 1;       (* 4 *)
  MaxLabelWidth = 20;
  IndentSubject = 0;
  IndentSignalDefault  = 2;
  IndentCalibDefault = 2;

VAR
  oneTimeInitDone : BOOLEAN;
  forceLabelWidth : CARDINAL;          (* zero if none. *)
  doubleLabelWidth    : BOOLEAN;              (* label area expanded ? *)
  labelInfo  : ARRAY MontChanRange OF POINTER TO LabelInfoType;
  indentSignal, indentCalib : CARDINAL;
	runTimeInvert : BOOLEAN;

PROCEDURE OneTimeInit;
  (* internal. *)
  VAR
    dumbool : BOOLEAN;
BEGIN
	VGAGraphics.Init;
  indentSignal   := IndentSignalDefault;
  indentCalib := IndentCalibDefault;
  IF NOT OsInterface.CheckCommandLineNum( "/MONTLABEL", forceLabelWidth) THEN
    forceLabelWidth := 0;
  END;
	runTimeInvert := OsInterface.CheckCommandLine("/INVERT");
END OneTimeInit;



PROCEDURE OscAllocInitMont( whichMont : ScopMontage.MontageRange ) : BOOLEAN;
  (* Allocate the storage required by the montage specified *)
  (* Returns FALSE if insufficient memory to allocate the montage. *)
  (* Also changes pre-set labelWidth if /MONTLABEL switch was ok. *)
  VAR
    chanIndx : MontChanRange;
    nChanPerMont : CARDINAL; (* local copy of global for efficiency *)
    labelWidth   : CARDINAL;
BEGIN (* procedure OscAllocInitMont *)
  IF NOT oneTimeInitDone THEN
    OneTimeInit;
    oneTimeInitDone := TRUE;
  END; (* if NOT *)
  WITH ScopMontage.montageSpecs.montPtrArray[ whichMont ]^ DO   (* with OM *)
    IF forceLabelWidth = 0 THEN
      labelWidth := OM.labelWidth;
    ELSE
      labelWidth := forceLabelWidth;
    END;
    INC(labelWidth); (* because user can't see one unused char space. *)
    labelWidth   :=Numbers.Between( MinLabelWidth, labelWidth, MaxLabelWidth);
    indentSignal :=Numbers.Min( IndentSignalDefault, labelWidth -MinLabelWidth);
    indentCalib  :=Numbers.Min( IndentCalibDefault, labelWidth - MinLabelWidth);
    OM.labelWidth := labelWidth;

    OvlTermProc.AllocateAuto( DigScop0.allMont[whichMont],
                              SYSTEM.SIZE( DigScop0.MontageInfo ),
                              "montage info");
    nChanPerMont := OM.nChans;

    FOR chanIndx := 0 TO nChanPerMont-1 DO
      OvlTermProc.AllocateAuto(
                    DigScop0.allMont[whichMont]^.MI.chanSpecs[chanIndx],
                    SYSTEM.SIZE( DigScop0.ChanRec ),
                    "montage channel info"
                    );
    END;
    (* NIL out the remaining channel pointers *)
    FOR chanIndx := nChanPerMont TO MaxMontChan DO
      DigScop0.allMont[ whichMont ]^.MI.chanSpecs[ chanIndx ] := NIL;
    END;
    DigScop0.allMont[ whichMont ]^.MI.montagePtr := NIL;
  END; (* with montageSpecs.montArrayPtr *)
  (* initialize the montage *)
  OscMontageInit( whichMont );
  RETURN  TRUE;
END OscAllocInitMont; (* procedure *)


PROCEDURE CenterVertLabel
          (     whichMontage : ScopMontage.MontageRange;
                chanIndx     : MontChanRange );
  (* from the current nLabelRowsReq, center the label(s) for the chan. *)
  VAR
    labelHeight     : CARDINAL;         (* total size of "requested" labels *)
    labelHalfHeight : CARDINAL;

BEGIN (* procedure CenterVertLabel *)
  WITH DigScop0.allMont[ whichMontage ]^ DO       (* starts with MI *)
    WITH MI.chanSpecs[ chanIndx]^ DO              (* starts with CH *)
      WITH labelInfo[ chanIndx ]^ DO     (* starts with LI *)
        (* initial minimum and maximum based on "requested" lines. *)
        labelHeight := LI.nLabelRowsReq * DigScop0.CharHeight;
        labelHalfHeight := (labelHeight + 1) DIV 2;
        IF CH.yBaseLine < labelHalfHeight + DigScop0.LabelBufferSize THEN
          LI.yLabelMin := 0;
          LI.labelBuffer := Top;              (* used later in fine adj. *)
          LI.yLabelMax := labelHeight + DigScop0.LabelBufferSize;
        ELSE
          LI.yLabelMin := CH.yBaseLine - labelHalfHeight -
                          DigScop0.LabelBufferSize;
          (* Adjust - if one line avail, no buffer space *)
          IF LI.availRows <= 1 THEN
            INC( LI.yLabelMin, DigScop0.LabelBufferSize );
            LI.labelBuffer := Small;
          END; (* if availRows *)
          IF LI.yLabelMin > DigScop0.YPanelsMax - labelHeight -
                            2 * DigScop0.LabelBufferSize
          THEN
            LI.yLabelMax := DigScop0.YPanelsMax;
            LI.labelBuffer := Bottom;
            (* have to adjust min in this case - not enough room *)
            LI.yLabelMin := DigScop0.YPanelsMax - labelHeight -
                            DigScop0.LabelBufferSize;
          ELSE
            LI.yLabelMax := CH.yBaseLine + labelHalfHeight +
                            DigScop0.LabelBufferSize;
            LI.labelBuffer := Middle;
            (* Adjust - if one line avail, no buffer space *)
            IF LI.availRows <= 1 THEN
              LI.labelBuffer := Small;
              DEC( LI.yLabelMax, DigScop0.LabelBufferSize );
            END; (* if availRows *)
          END; (* if CH.yBaseLine *)
        END; (* if CH.yBaseLine *)
      END; (* with labelinfo *)
    END; (* with MI.chanSpecs *)
  END; (* with allMont *)
END CenterVertLabel; (* procedure *)


PROCEDURE OscMontageInit( thisMont : ScopMontage.MontageRange );
  (* Initialize the montage.  Includes channels, data ranges, initial *)
  (* amplitude scale factor, labels, time axis intervals, etc. *)
  (* From this input, sets up information needed to plot the montage *)
  (* efficiently.  Does not allocate storage for the montage structures. *)
  (* The montage is assigned a number and its pointer saved. *)
  VAR
		thisMontInfoPtr : DigScop0.MontageInfoPtr;
    fractionAbove   : ARRAY MontChanRange OF REAL;(* frac. screen above panel*)
    whichDigChan    : PassTypes.ChannelRange;
    chanIndx        : MontChanRange;
    fractionAssigned: REAL;
    spaceUsed       : CARDINAL;         (* % vertical space used by panels *)
    lastSubject     : ScopMontage.PanelLabelType;  (* records prev. subject *)
    chanOrder       : ARRAY MontChanRange OF CARDINAL; (* ordered chans. *)
    panelSizeOrder  : ARRAY MontChanRange OF CARDINAL; (* by size *)
    nChannels       : CARDINAL;         (* local copy of OM.nChans *)
    maxChanIndx     : MontChanRange;        (* nChannels-1 for efficiency *)

  PROCEDURE InsertSmallToLarge;
    (* Fill the panelSizeOrder array with channel numbers starting with the *)
    (* smallest panel size first. *)
    VAR
      chanIndex     : MontChanRange;  (* position in montage of chan to be placed *)
      nextEmptySpot : CARDINAL;   (* index in array panelSizeOrder. *)
      iDest         : CARDINAL;   (* index for placement in panelSizeOrder *)
      iFill         : CARDINAL;   (* index for making hole in panelSizeOrder *)
      thisSize      : CARDINAL;

    PROCEDURE PanelSize(chan : MontChanRange) : Ycoord;
    BEGIN (* procedure PanelSize *)
      WITH thisMontInfoPtr^.MI.chanSpecs[ chan]^ DO
        RETURN CH.yPanelBottom - CH.yPanelStart;
      END; (* with DigScop0.allMont *)
    END PanelSize; (* procedure *)

  BEGIN (* procedure InsertSmallToLarge *)
    WITH thisMontInfoPtr^ DO       (* starts with MI *)
      WITH MI.montagePtr^ DO                    (* starting with OM. *)
        nextEmptySpot := 0;
        (* It is likely that small channels will occur later in the montage, *)
        (*   so start at the end to try to avoid extra sorting time. *)
        FOR chanIndex := maxChanIndx TO 0 BY -1 DO
          iDest := nextEmptySpot;
          (* look for the place in the array where this channel would fit. *)
            (*$R- *)
          thisSize := PanelSize( chanIndex);
          WHILE (iDest > 0) AND
                (thisSize < PanelSize(panelSizeOrder[iDest-1] ))
            (* the previous position is still bigger than the new one. *)
            (*$R= *)
          DO
            DEC(iDest);
          END; (* while iDest *)
          (* move down to make room, if needed *)
          FOR iFill := nextEmptySpot TO iDest+1 BY -1 DO
            panelSizeOrder[iFill] := panelSizeOrder[iFill-1];
          END; (* for iFill *)
          (* and store in the proper place *)
          panelSizeOrder[ iDest ] := chanIndex;
          INC(nextEmptySpot);
        END; (* for chanIndex *)
      END; (* with MI.montagePtr *)
    END; (* with allMont *)
  END InsertSmallToLarge; (* procedure *)

  PROCEDURE LabelAdjust() : BOOLEAN;
    (* returns TRUE if all conflicts resolved in the following cases: *)
    (*    1.  There were no conflicts. *)
    (*    2.  Calibrate labels have been dropped out in this order: *)
    (*        A.  Conflicting channel is a "lead" channel with a subject *)
    (*            label. *)
    (*        B.  Channels that conflict with two neighbors. *)
    (*            Smallest channels removed first. *)
    VAR
      allDone : BOOLEAN;     (* if TRUE, no more collisions. *)
      whichChan : MontChanRange;
      chanIndx : MontChanRange;

    PROCEDURE SetCollisions() : BOOLEAN;
      (* returns TRUE if no collisions *)
      VAR
        allOk : BOOLEAN;       (* TRUE if all "demands" for label space met *)
        thisChan : MontChanRange;
        chanIndx : MontChanRange;
    BEGIN (* procedure SetCollisions *)
      allOk := TRUE;
      WITH thisMontInfoPtr^ DO               (* starts with MI *)
        FOR chanIndx:= 0 TO maxChanIndx DO
          thisChan := chanOrder[ chanIndx];
          WITH labelInfo[ thisChan ]^ DO       (* starts with LI *)
            (* initialize to no conflicts *)
            LI.conflictChan1 := nChannels;        (* out of normal range *)
            LI.conflictChan2 := nChannels;
            LI.numCollisions := 0;
            (* if a channel's label can live within its own space, its *)
            (* collision count is not incremented when others collide. *)
            (* check for collision with previous channel *)
            IF (chanIndx > 0) AND (LI.yLabelMin <=
              labelInfo[chanOrder[chanIndx-1]]^.LI.yLabelMax)
            THEN
              INC( LI.numCollisions );
              allOk := FALSE;              (* more to be done later *)
              (* saves time to store now *)
              LI.conflictChan1 := chanOrder[ chanIndx-1 ];
            END; (* if chanIndx*)

            (* check for collision with next channel *)
            IF (chanIndx < maxChanIndx) AND (LI.yLabelMax >=
                labelInfo[chanOrder[chanIndx+1]]^.LI.yLabelMin)
            THEN
              INC( LI.numCollisions );
              allOk := FALSE;              (* more to be done later *)
              (* saves time to store now *)
              IF LI.numCollisions < 2 THEN
                LI.conflictChan1 := chanOrder[ chanIndx+1 ];
              ELSE
                LI.conflictChan2 := chanOrder[ chanIndx+1 ];
              END; (* if numCollisions *)
            END; (* if chanIndx*)
          END; (* with labelInfo *)
        END; (* for chanIndx*)
        (* now know which channels have collisions, if any. *)
        RETURN allOk ;
      END; (* with allMont *)
    END SetCollisions; (* procedure *)


    PROCEDURE ShrinkThisChannel
              (     chanToShrink : MontChanRange
              ) : BOOLEAN;
      (* Shrink the channel.  Re-adjust variables as necessary *)
      (* Returns TRUE if there are no more collisions after shrinking *)

    BEGIN (* procedure ShrinkThisChannel *)
      WITH labelInfo[ chanToShrink ]^  DO        (* starts with LI *)
        (* refuse to shrink if goes below demand level *)
        IF LI.nLabelRowsReq > LI.nLabelRowsDem THEN
          DEC( LI.nLabelRowsReq );
          (* re-center the labels after adjusting nLabelRowsReq *)
          CenterVertLabel( thisMont, chanToShrink );
          IF LI.nLabelRowsReq < LI.availRows  THEN
            (* you start removing actual space when requested left falls *)
            (* within the actual space range.   *)
            DEC( LI.availRows );
          END; (* if nLabelRowsReq *)
          RETURN( SetCollisions() );
        ELSE
          RETURN( FALSE );
        END; (* if nLabelRowsReq *)
      END; (* with labelInfo *)
    END ShrinkThisChannel; (* procedure *)


    PROCEDURE AdjustAvailRows() : BOOLEAN;
      (* After all collisions removed, update available rows to reflect *)
      (* the new situation. *)
      VAR
        chanIndx : MontChanRange;
        availPixels : Ycoord;
        allOK : BOOLEAN;
    BEGIN (* procedure AdjustAvailRows *)
      allOK := TRUE;
      FOR chanIndx:= 0 TO maxChanIndx DO
        WITH labelInfo[ chanIndx ]^ DO           (* starts with LI *)
          IF LI.numCollisions = 0 THEN
            availPixels := LI.yLabelMax - LI.yLabelMin + 1; (* endpoint incl. *)
            CASE LI.labelBuffer OF
              Top, Bottom : DEC(availPixels, DigScop0.LabelBufferSize ); |
              Middle : DEC(availPixels, 2 * DigScop0.LabelBufferSize ); |
              Small : ;
            END; (* case labelBuffer *)
            LI.availRows := availPixels DIV DigScop0.CharHeight;
            IF LI.availRows < LI.nLabelRowsDem THEN
              allOK := FALSE;          (* still not enough room *)
            END; (* if availRows *)
          ELSE
            allOK := FALSE;            (* still have collisions *)
          END; (* if numCollisions *)
        END; (* with labelInfo *)
      END; (* for chanIndx:= *)
      RETURN( allOK );
    END AdjustAvailRows; (* procedure *)


  BEGIN (* procedure LabelAdjust *)
    allDone := FALSE;

    IF SetCollisions() THEN
      RETURN( AdjustAvailRows() );      (* no shrinking necessary *)
    END; (* if SetCollisions *)

    (* first, look at conflicts with "lead" channels *)
    FOR chanIndx:= 0 TO maxChanIndx DO
      WITH labelInfo[ chanIndx]^ DO              (* starts with LI *)
        (* following is broken up due to compiler restrictions only! *)
        IF (LI.numCollisions > 0) THEN
          IF (labelInfo[ LI.conflictChan1 ]^.LI.firstSubject OR
             ((LI.numCollisions > 1) AND
             labelInfo[ LI.conflictChan2 ]^.LI.firstSubject))
          THEN
            IF ShrinkThisChannel( chanIndx ) THEN
              RETURN( AdjustAvailRows() );
            END; (* if ShrinkThisChannel *)
          END; (* if labelInfo *)
        END; (* if numCollisions *)
      END; (* with labelInfo *)
    END; (* for chanIndx*)

    (* For smallest panels first, shrink those with 2 conflicting neighbors. *)
    FOR chanIndx:= 0 TO maxChanIndx DO
      whichChan := panelSizeOrder[ chanIndx];
      WITH labelInfo[ whichChan ]^ DO            (* starts with LI *)
        IF (LI.numCollisions > 1) AND
           ShrinkThisChannel( whichChan )
        THEN
          RETURN( AdjustAvailRows() );
        END; (* if numCollisions *)
      END; (* with labelInfo *)
    END; (* for chanIndx*)

    (* Next, adjust those with one conflict, smallest first *)
    FOR chanIndx:= 0 TO maxChanIndx DO
      whichChan := panelSizeOrder[ chanIndx];
      WITH labelInfo[ whichChan ]^ DO            (* starts with LI *)
        IF (LI.numCollisions > 0) AND
           ShrinkThisChannel( whichChan )
        THEN
          RETURN( AdjustAvailRows() );
        END; (* if numCollisions *)
      END; (* with labelInfo *)
    END; (* for chanIndx*)

    (* signal if all efforts to find space failed. *)
    RETURN( AdjustAvailRows() );
  END LabelAdjust; (* procedure *)

  PROCEDURE TrimLabels;
    (* truncate any labels that exceed the space alloted. *)
    (* an extra space is forced to provide spacing between labels and *)
    (* either other labels or the vertical bars. *)
    VAR
      chanIndx : MontChanRange;

    PROCEDURE TrimOneLabel( VAR label : ARRAY OF CHAR; indent : CARDINAL );
      (* remove all blanks from label.  *)
      (* Then make sure label doesn't exceed labelWidth-n *)
      VAR
        max : CARDINAL;
    BEGIN (* procedure TrimOneLabel *)
      max := thisMontInfoPtr^.MI.montagePtr^.OM.labelWidth - indent - 1;
      StrEdit.CrunchBlanks( label);
      IF M2Strings.Length(label) > max THEN
        StrEdit.SetLength( label, max);
      END;
    END TrimOneLabel; (* procedure *)

  BEGIN (* procedure TrimLabels *)
    WITH thisMontInfoPtr^.MI.montagePtr^ DO (* starts OM or chanData *)
      FOR chanIndx:= 0 TO maxChanIndx DO
        WITH chanData[ chanIndx] DO           (* starts with MC *)
          TrimOneLabel( MC.subjectLabel, IndentSubject );
          TrimOneLabel( MC.signalLabel,  indentSignal);
        END;
      END;
    END;
  END TrimLabels; (* procedure *)

  PROCEDURE AllocLabelInfo;
    (* get memory for labelInfo structure based on the number of channels *)
    (* in the montage.  Hard fail if not enough memory available. *)
    VAR
      chanIndx : MontChanRange;
  BEGIN (* procedure AllocLabelInfo *)
    FOR chanIndx:= 0 TO maxChanIndx DO
      (* Don't re-do if already allocated *)
      IF labelInfo[ chanIndx ] = NIL THEN
        IF NOT VStorage.DosAvail( SYSTEM.SIZE(LabelInfoType)) THEN
          PassError.MemoryShortage
                ( " initialization of montage labelInfo", TRUE ); (* FATAL *)
        ELSE
          VStorage.DosAlloc( labelInfo[ chanIndx ],
                             SYSTEM.SIZE( LabelInfoType ));
        END; (* if NOT *)
      END; (* if labelInfo *)
    END; (* for chanIndx:= *)
  END AllocLabelInfo; (* procedure *)

  PROCEDURE InitSpacing;
    (* computes separation and sizing for panels in the montage *)
    VAR
      chanIndx, targetChan : MontChanRange;
      interPanel : REAL; (* gap ratio between chans. *)

    PROCEDURE InitLabelInfo;
      (* first part of vertical label  *)
    BEGIN (* procedure InitLabelInfo *)
      WITH thisMontInfoPtr^.MI.montagePtr^.chanData[ chanIndx] DO                               (* shorthand MC *)
        (* label-related setup *)
        WITH labelInfo[ chanIndx ]^ DO                  (* starts with LI *)
          (* if this subject differs from previous, must display *)
          IF PosUtils.Equal( lastSubject, MC.subjectLabel ) THEN
            LI.firstSubject := FALSE;
            LI.nLabelRowsReq := 0;
            LI.nLabelRowsDem := 0;
          ELSE
            LI.firstSubject := TRUE;
            LI.nLabelRowsReq := 1;
            LI.nLabelRowsDem := 1;
          END; (* if PosUtils.Equal *)
          (* save this subject label to compare with next channel *)
          lastSubject := MC.subjectLabel;
          (* signal label is important *)
          IF NOT PosUtils.EqualVal( MC.signalLabel, "" ) THEN
            INC( LI.nLabelRowsReq );
            (**** option as to how to treat signal labels *)
            IF DigScop0.SignalLabelsDem THEN
              INC( LI.nLabelRowsDem );
            END; (* if SignalLabelsDem *)
          END; (* if NOT *)
          (* calibrate label less important *)
          INC( LI.nLabelRowsReq );
        END; (* with labelInfo *)
      END; (* with *)
    END InitLabelInfo; (* procedure *)

  BEGIN (* procedure InitSpacing *)
    WITH thisMontInfoPtr^ DO               (* starts with MI. *)
      WITH MI.montagePtr^ DO  (* OM *)
        (* How much space is left for between channels? *)
        spaceUsed := 0;
        FOR chanIndx:= 0 TO maxChanIndx DO
          INC( spaceUsed, chanData[ chanIndx].MC.channelDispHeight );
        END; (* for chanIndx*)
        (* will crash here if percentages weren't checked earlier! *)
        interPanel := FLOAT((ScopMontage.FullScreenScaler - spaceUsed)) /
                      FLOAT(nChannels) / ScopMontage.RealScreenScaler;
        MI.interPanelGap := TRUNC( FLOAT(DigScop0.YPanelsSize) * interPanel +
                                   0.5);

        (* what follows is a searching algorithm which "sorts" the channels *)
        (* by their order field to set the vertical positioning of the panels *)
        (* Preliminary information for label positioning is also gathered. *)
        (**** (JDM) Why should the order field ever be different than the *)
        (***  index position??? There is no need for a distinction. *)
        (***  It just makes an extra layer of indexing, here and perhaps *)
        (***  in real time operation. *)
        (***  I think it may have to do with how the labels are fit in; *)
        (***  that is described as fitting the smallest panels first. *)
        fractionAssigned := interPanel / 2.0;
        lastSubject := "";

        FOR chanIndx := 0 TO maxChanIndx DO
          chanOrder[ chanData[ chanIndx ].MC.order-1 ] := chanIndx;
        END; (* for chanIndx *)
        FOR targetChan := 0 TO maxChanIndx DO
          chanIndx := chanOrder[ targetChan ];
          IF chanIndx >= nChannels THEN
            HALT;                        (* order field is corrupted *)
          END; (* if chanIndx *)
          (* have matched nth panel *)
          InitLabelInfo;
          fractionAbove[ targetChan ] := fractionAssigned;
          fractionAssigned := fractionAssigned + interPanel +
                             FLOAT(chanData[ chanIndx].MC.channelDispHeight) /
                             ScopMontage.RealScreenScaler;
        END; (* for targetChan *)
      END; (* with thisOMP^ *)
    END; (* with allMont *)
  END InitSpacing; (* procedure *)


  PROCEDURE SetMontageVariables;
    (* compute montage-related variables that are channel-independent *)
  BEGIN (* procedure SetMontageVariables *)
    WITH thisMontInfoPtr^ DO               (* starts with MI. *)
      WITH MI.montagePtr^ DO                            (* starts with OM *)
        IF doubleLabelWidth THEN
          (* JDM: lowered the following; used to be + 2 "for blanks":  *)
          INC(OM.labelWidth, ExtraDouble);
        END; (* if NOT *)
        (* x-axes values are not channel-specific *)

        MI.xLineStart := OM.labelWidth * DigScop0.CharWidth;
        (* Clearing starts on the CharWidth interval preceding xGraphStart: *)
        MI.xGraphStart := MI.xLineStart + DigScop0.CharWidth;
        (* note that size includes xGraphStart pixel, but never Xmax. *)
        MI.xGraphSize := DigScop0.XPanelsMax - MI.xGraphStart;
        (* the last column is always the physical right of the screen *)
        MI.lastCol := DigScop0.ScreenWidthChars - 1;
        (* remember section is expressed in percent. *)
        MI.blankWidthInBytes := OM.blankPercent *
                        (MI.xGraphSize DIV DigScop0.CharWidth) DIV 100;
        MI.activeChan := DigScope.NoChannel;
        MI.firstTickCol := (MI.xLineStart - (DigScop0.CharWidth DIV 2)) DIV
                            DigScop0.CharWidth;

      END; (* with MI.montagePtr^ *)
    END; (* with allMont *)
    IF ScopMontage.SCM.panelWidthSecs > DigScop0.maxPanelSeconds THEN
      ScopMontage.SCM.panelWidthSecs := DigScop0.maxPanelSeconds;
    END;
  END SetMontageVariables;

  PROCEDURE SetChannelVariables;
    (* initialize the channels within the montage *)
    CONST
      MaxScaleFactor = MAX(INTEGER);
      Gain100Percent = 0100H;    (* used for gain scaling only; see DigScope.*)
    VAR
      CTI : DTChannels.ChannelTempInfoType;
      mainPanelSize : CARDINAL;
      tempMult : REAL;
      targetYScale : REAL;
			floatCenter : REAL;
  BEGIN (* procedure SetChannelVariables *)
    WITH thisMontInfoPtr^ DO               (* starts with MI. *)
      WITH MI.montagePtr^ DO  												  (* starts wtih OM *)
        FOR chanIndx:= 0 TO maxChanIndx DO
          WITH MI.chanSpecs[ chanIndx]^ DO             (* starts with CH *)
            WITH chanData[ chanIndx] DO               (* starts with MC *)
							IF runTimeInvert THEN
                (* toggle invert polarity flag. *)
                MC.montChanSpecFlags := MC.montChanSpecFlags / ScopMontage.MontChanSpecSet{ScopMontage.mcsInvertPolarity};
							END;
              whichDigChan := MC.channelNumber;
              DigScop0.maxPanelSeconds :=
                Numbers.Min(
                   DigScop0.maxPanelSeconds,
                   MAX(CARDINAL) DIV
                     DTChannels.CHI.ChannelInfo[ whichDigChan].OCH.sampleFreq
                   );
              (** Here, we compute the locations and sizes of panels *)
              CH.yPanelStart := DigScop0.YPanelsMin + TRUNC(
                fractionAbove[MC.order-1] * FLOAT(DigScop0.YPanelsSize));
              (* ensure that mainPanelSize is even so that baseline will *)
              (* be at exact center of panel. *)
              mainPanelSize := TRUNC( FLOAT(MC.channelDispHeight) /
                                  ScopMontage.RealScreenScaler *
                                  FLOAT(DigScop0.YPanelsSize)) DIV 2 * 2;
              CH.yPanelBottom := CH.yPanelStart + mainPanelSize;
              CH.yBaseLine := CH.yPanelStart + mainPanelSize DIV 2;

              DTChannels.GetChanTemp( whichDigChan, CTI);

							(* October 25, 2005 Moved the following computation of
								MC.centerDispSampleMULT from PDSMontage.GenerateMontVars to
								here, see change log. *)
							floatCenter := 0.5 + FLOAT(ScopMontage.YMULT * SampleRange) *
								  (CTI.centerDisp - CTI.calibOffset) / CTI.calibrateScale;
							IF ABS(floatCenter) < FLOAT(MAX(INTEGER)) THEN
								MC.centerDispSampleMULT := MathLib0.entier(floatCenter);
							ELSIF floatCenter > 0.0 THEN
								MC.centerDispSampleMULT := MAX(INTEGER);
							ELSE
								MC.centerDispSampleMULT := -MAX(INTEGER);
							END;

              (* Compute yScaleFactor = LSB databits per pixel, times YMULT *)
              CH.subjSeqNum := CTI.subjectSeqNum;          (* 1,2,3,... *)
              tempMult :=
                FLOAT(PassTypes.MaxRawSample * DigScop0.YMULT) /
                FLOAT(mainPanelSize) / CTI.calibrateScale;
              targetYScale := tempMult * FLOAT( MC.uVPerDisp);

              IF targetYScale >= FLOAT(MaxScaleFactor) THEN
                CH.yScaleFactorOrig := MaxScaleFactor;
              ELSE
                CH.yScaleFactorOrig :=
                  Numbers.Max(1, TRUNC(targetYScale + 0.5));
              END; (* if targetYScale *)

              (* Adjust uVPerDisp based on this integer scaling factor: *)
              MC.uVPerDisp :=
                TRUNC( FLOAT( CH.yScaleFactorOrig) / tempMult + 0.5 );

              (* put an upper limit on the scalefactor for this channel. *)
              (* yScaleFactor is always kept within range by this: *)
              CH.maxPercentGain := Numbers2.MulDiv(
                    MaxScaleFactor, Gain100Percent, CH.yScaleFactorOrig );

              (* preliminary label computations *)
              (* not made a separate proc because it needs too many WITHs *)
              WITH labelInfo[ chanIndx]^  DO              (* starts with LI *)
                LI.availRows := (mainPanelSize + MI.interPanelGap -
                  (2 * DigScop0.LabelBufferSize)) DIV DigScop0.CharHeight;
                CenterVertLabel( thisMont, chanIndx );
                (* re-compute availRows after labelBuffer determined. *)
                CASE LI.labelBuffer OF
                  Small:
                    LI.availRows := (mainPanelSize + MI.interPanelGap) DIV
                                     DigScop0.CharHeight; |
                  Middle: |
                  Top,Bottom:
                    LI.availRows := (mainPanelSize + MI.interPanelGap -
                      DigScop0.LabelBufferSize) DIV DigScop0.CharHeight;
                END; (* case labelBuffer *)
              END; (* with labelInfo *)

            END; (* with *)
          END; (* with chanSpecs *)
        END; (* for chanIndx*)
      END; (* with *)
    END; (* with allMont *)
  END SetChannelVariables; (* procedure *)


  PROCEDURE LocatePanelLabels;
    (* Figure out where each of the panel labels (subject, signal, and *)
    (* calibration) go, then save in channel structure. *)
    VAR
      chanIndx : MontChanRange;
      yLabelLoc : Ycoord;
      xLabelLoc : Xcoord;
      linesDone : CARDINAL;
      avail     : CARDINAL;
      xLimit    : CARDINAL;
      dumTickLab: DigScop0.TickLabel;

    PROCEDURE PlaceLabel
              (     indent   : CARDINAL;         (* in *)
                VAR str      : ARRAY OF CHAR;    (* in *)
                VAR X        : Xcoord;           (* out *)
                VAR Y        : Ycoord            (* out *)
              );
      (* If there is another line available, place the string at the *)
      (* start of the next line (plus specified indent). Otherwise place *)
      (* it on current line if there is room. Otherwise cancel it. *)
      (* Leave xLabelLoc, yLabelLoc pointing to next spot on this line. *)
    BEGIN (* procedure PlaceLabel *)
      IF linesDone < avail THEN
        (* use a new row: *)
        IF linesDone # 0 THEN
          INC(yLabelLoc, DigScop0.CharHeight);
        END; (* if linesDone *)
        INC(linesDone);
        xLabelLoc := indent * DigScop0.CharWidth;
      END; (* if linesDone *)
      Y := yLabelLoc;
      X := xLabelLoc;
      INC( xLabelLoc, (M2Strings.Length(str) + 1) * DigScop0.CharWidth);
      IF xLabelLoc > xLimit THEN
        Y := DigScop0.NoLabel;
      END; (* if xLabelLoc *)
    END PlaceLabel; (* procedure *)

  BEGIN (* procedure LocatePanelLabels *)
    WITH thisMontInfoPtr^ DO              (* starts with MI *)
      xLimit := MI.montagePtr^.OM.labelWidth * DigScop0.CharWidth;
      FOR chanIndx := 0 TO maxChanIndx DO
        WITH labelInfo[ chanIndx ]^ DO           (* starts with LI *)
        WITH MI.chanSpecs[ chanIndx ]^ DO       (* starts with CH *)
        WITH MI.montagePtr^.chanData[chanIndx] DO  (* shorthand MC *)
          CH.ySubjLabel   := DigScop0.NoLabel;
          CH.ySignalLabel := DigScop0.NoLabel;
          CH.yCalibLabel  := DigScop0.NoLabel;

          IF LI.availRows > 0 THEN
            IF doubleLabelWidth AND (LI.nLabelRowsReq > 1) AND
                (NOT( LI.firstSubject AND (LI.availRows = 2)))
            THEN
              (* We only need one row here; decrease rows requested by 1 *)
              DEC( LI.nLabelRowsReq );
              (* adjust position *)
              CenterVertLabel( thisMont, chanIndx );
            END; (* if *)

            yLabelLoc := LI.yLabelMin + DigScop0.CharHeight;

            IF (LI.labelBuffer = Bottom) OR (LI.labelBuffer = Middle) THEN
              INC( yLabelLoc, DigScop0.LabelBufferSize );
            END; (* if LI.labelBuffer *)

            avail     := LI.nLabelRowsReq;
            linesDone := 0;

            IF LI.firstSubject  THEN
              PlaceLabel( IndentSubject, MC.subjectLabel, CH.xSubjLabel,
                          CH.ySubjLabel);
            END;
            PlaceLabel( indentSignal, MC.signalLabel, CH.xSignalLabel,
                        CH.ySignalLabel);
            dumTickLab := "000";
            PlaceLabel( indentCalib, dumTickLab, CH.xCalibLabel,
                        CH.yCalibLabel);
            (**** The following is a kludge to move the flags label to its
             *** own line if there is room without adjusting the main labels.
             *** Much better would be to include the flags label line in the
             *** initial calculations of the number of label lines required.
            *)
            IF yLabelLoc + DigScop0.CharHeight <= CH.yPanelBottom THEN
              INC( yLabelLoc, DigScop0.CharHeight);
            END;
            CH.yFlagsLabel := yLabelLoc;
          ELSE
            CH.yFlagsLabel := CH.yPanelBottom;
          END; (* if availRows *)
          CH.xFlagsLabel := xLimit -
                            (1+DigScop0.FlagsWidth) * DigScop0.CharWidth;
        END; (* with ScopMontage.montageSpecs.montPtrArray *)
        END; (* with MI.chanSpecs *)
        END; (* with LabelInfo *)
      END; (* for chanIndx *)
    END; (* with allMont *)
  END LocatePanelLabels; (* procedure *)


BEGIN (* procedure OscMontageInit *)
  IF thisMont > ScopMontage.MaxMontNum THEN HALT END;
	thisMontInfoPtr := DigScop0.allMont[ thisMont ];
  WITH thisMontInfoPtr^ DO               (* starts with MI. *)
    MI.montagePtr := ScopMontage.montageSpecs.montPtrArray[ thisMont ];
    IF MI.montagePtr = NIL THEN HALT END;
    (* set some local variables for efficiency *)
    nChannels := MI.montagePtr^.OM.nChans;
  END; (* with *)
  maxChanIndx := nChannels-1;

  AllocLabelInfo;
  TrimLabels;
  InitSpacing;
  SetChannelVariables;

  InsertSmallToLarge;           (* sort the channels by size of panel *)
  doubleLabelWidth := NOT LabelAdjust();
  SetMontageVariables;
  LocatePanelLabels;
  DigScope.OscSetCurMont( thisMont); (* sets current montage *)
  DigScope.ResetMontage( FALSE);
  DigScop0.GrayData := TRUE;
END OscMontageInit; (* procedure *)


PROCEDURE InitLabels;
  VAR
    chanIndx : MontChanRange;
BEGIN (* procedure InitLabels *)
  FOR chanIndx:= MinMontChan TO MaxMontChan DO
    labelInfo[ chanIndx ] := NIL
  END;
END InitLabels; (* procedure *)


PROCEDURE DisposeLabels;
  VAR
    chanIndx : MontChanRange;
BEGIN (* procedure DisposeLabels *)
  FOR chanIndx:= MinMontChan TO MaxMontChan DO
    IF labelInfo[ chanIndx] # NIL THEN
      VStorage.DosDealloc( labelInfo[ chanIndx], SYSTEM.SIZE(LabelInfoType));
    END;
  END;
END DisposeLabels; (* procedure *)


BEGIN (* implementation module DigScop1 *)
  DigScop0.DigScopeInitProcVar := OscAllocInitMont;
  oneTimeInitDone := FALSE;
  InitLabels;
  RTSMain.InstallTermProc( DisposeLabels);
END DigScop1. (* implementation module *)
(* CRC = 03734;105 10 25 17 02 44 *)