IMPLEMENTATION MODULE PDDBox;
(*
Copyright (c) Delta Software, 1993-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  March 19, 2000 3:24PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Control a measuring box whose purpose is to assist the user in measuring
  signals displayed on the screen.

  **** WARNING: non-portable use of BIOS absolute address, for speed:
    See clock info from Dettman, DOS Pgmrs Ref, 2nd Ed.
    See: Int 1Ah (p 504), and Appendix B (p 793)

Revision History:
  December 7-11, 1993 - new
  October 11, 1994 - add channelDelta param to proc RunBox. (So that
    user can change current channel while running box.) Implemented
    in proc InteractiveBox, ctrlpgup/dn.
  December 1, 1994 - add proc Init (can't init in module any more
    because VGAGraphics is not), based on existing proc InitBoxInfo.
    Also add (unnecessarily) ReleaseCursorHandle to termproc.
    Save foreground color, and restore after cursor operations.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
  May 26, 1996 - support Marking under box (remains until box is cancelled.)
  August 6, 1997 - add Ctrl-T to switch temporarily to Text mode (so Win95 user
    can switch to other window.) Uses new proc PDDMenus.TempTextMode.
  September 20, 1997 - Ctrl-W, not Ctrl-T.
  March 19, 2000 - Truncation flag now implemented as bit flag, not boolean.
*)
IMPORT RTSMain;
IMPORT KbdInput, Key;
IMPORT Colors, VGAGraphics, PassError, Numbers2;
IMPORT ScopMontage, DigScope, DigScop0, DTMonText, PDDMenus, PassColor;

TYPE
  TimeType = LONGINT;
  PTimeType = POINTER TO TimeType;

CONST
  BoxHelpFrame = "PDDBoxHelp";
  BIOSTimePtr = PTimeType(0:046CH);
  MaxNumBoxes = 2;
  MaxNumMarks = 20;

VAR
  boxInfo : ARRAY [1..MaxNumBoxes] OF
    RECORD BXI : RECORD
      secs  : REAL;          (* box width *)
      uVolts: CARDINAL;      (* box height *)
      xSecs : REAL;          (* position of left edge of box *)
      yUV   : REAL;          (* vertical position of middle of box. *)
    END; END;
  cursorHand1, cursorHand2, cursorHand3, cursorHand4 : CARDINAL;
  contrast : Colors.AColor;
  delayCount : INTEGER;
  PBIOSTime : PTimeType;
  initialized : BOOLEAN;
  marks : ARRAY [1..MaxNumMarks] OF
    RECORD BXM : RECORD
      x1, x2, y : CARDINAL;
    END; END;
  numMarks : CARDINAL;


PROCEDURE Beep;
BEGIN
  PassError.Beep;
END Beep;


PROCEDURE Init;
  (* must call once before any other calls. *)
  VAR
    box : CARDINAL;
BEGIN
  IF initialized THEN RETURN END;
  FOR box := 1 TO MaxNumBoxes DO
    WITH boxInfo[box] DO
      BXI.secs   := 0.5;
      BXI.uVolts := 75;
      BXI.xSecs  := 0.0;
      BXI.yUV    := 0.0;
    END; (* with *)
  END; (* for *)
  delayCount := 4;
  contrast := PassColor.MeasureBoxContrast;
  IF NOT VGAGraphics.NewCursorHandle( cursorHand1) OR
     NOT VGAGraphics.NewCursorHandle( cursorHand2) OR
     NOT VGAGraphics.NewCursorHandle( cursorHand3) OR
     NOT VGAGraphics.NewCursorHandle( cursorHand4)
  THEN
    HALT;
  END;
  numMarks := 0;
  RTSMain.InstallTermProc( TermProc);
  initialized := TRUE;
END Init;


PROCEDURE TermProc;
BEGIN
  VGAGraphics.ReleaseCursorHandle( cursorHand1);
  VGAGraphics.ReleaseCursorHandle( cursorHand2);
  VGAGraphics.ReleaseCursorHandle( cursorHand3);
  VGAGraphics.ReleaseCursorHandle( cursorHand4);
  initialized := FALSE;
END TermProc;


PROCEDURE AskBoxWidth( VAR sec : REAL) : BOOLEAN;
BEGIN
  RETURN DTMonText.ReadReal("New measuring box width (seconds): ", sec, 5, 2)
END AskBoxWidth;


PROCEDURE AskBoxHeight( VAR uV : CARDINAL) : BOOLEAN;
BEGIN
  RETURN DTMonText.ReadCardinal("New measuring box height (microVolts): ",
                                uV, 4)
END AskBoxHeight;


PROCEDURE AskBoxSize( whichBox : CARDINAL);
  (* ask user to specify box size. *)
  VAR
    sec : REAL;
    uV  : CARDINAL;

  PROCEDURE ValidateHeight() : BOOLEAN;
  BEGIN
    IF NOT BoxHeightInRange( uV) THEN
      Beep;
      RETURN FALSE;
    END;
    RETURN TRUE;
  END ValidateHeight;

  PROCEDURE ValidateWidth() : BOOLEAN;
  BEGIN
    IF NOT BoxWidthInRange( sec) THEN
      Beep;
      RETURN FALSE;
    END;
    RETURN TRUE;
  END ValidateWidth;

BEGIN
  GetBoxSize( whichBox, sec, uV);
  REPEAT
    IF NOT AskBoxWidth( sec) THEN
      RETURN;     (* cancel *)
    END;
  UNTIL ValidateWidth();
  boxInfo[whichBox].BXI.secs := sec;

  REPEAT
    IF NOT AskBoxHeight( uV) THEN
      RETURN;   (* cancel *)
    END;
  UNTIL ValidateHeight();
  boxInfo[whichBox].BXI.uVolts := uV;
END AskBoxSize;


PROCEDURE GetBoxSize
          (     whichBox     : CARDINAL;
            VAR seconds      : REAL;
            VAR microvolts   : CARDINAL
          );
BEGIN
  WITH boxInfo[whichBox] DO
    seconds     := BXI.secs;
    microvolts  := BXI.uVolts;
  END;
END GetBoxSize;


PROCEDURE BoxWidthInRange( seconds : REAL) : BOOLEAN;
BEGIN
  RETURN (seconds >= 0.01) AND (seconds <= 60.0);
END BoxWidthInRange;


PROCEDURE BoxHeightInRange( microvolts : CARDINAL) : BOOLEAN;
BEGIN
  RETURN (microvolts > 0) AND (microvolts <= 10000)
END BoxHeightInRange;


PROCEDURE SetBoxSize
          ( whichBox         : CARDINAL;
            seconds          : REAL;
            microvolts       : CARDINAL
          )                  : BOOLEAN;          (* valid input? *)
  (* Set the size of measuring box "whichBox". *)
  (* If either is out of range, neither is retained. *)
BEGIN
  IF NOT ( BoxWidthInRange( seconds) AND BoxHeightInRange( microvolts)) THEN
    RETURN FALSE;
  END;
  WITH boxInfo[whichBox] DO
    BXI.secs   := seconds;
    BXI.uVolts := microvolts;
  END;
  RETURN TRUE;
END SetBoxSize;


PROCEDURE RunBox
          ( whichBox         : CARDINAL;
            whichChan        : ScopMontage.MontChanCount;
            VAR channelDelta : INTEGER           (* out *)
          )                  : BOOLEAN;
  (* interactively display "whichBox" in the specified channel of the
     current montage, until cancelled.
     Returns TRUE if all done, FALSE if needs to be re-called.
     In the latter case, channelDelta may be 0, in which case the
     screen just needs to be redrawn before re-calling. Or it may be
     +1, or -1, indicating a change of current channel number to be
     performed before return, but no screen redraw necessary.
  *)
  CONST
    InteractivePrompt =
"~To move box, type Home/End, Ctrl-Left/Right, or hold down arrow. ~Color ~Size ~Delay ~Mark.";
    KeyC = ORD("C");
    KeyD = ORD("D");
    KeyM = ORD("M");
    KeyS = ORD("S");
    CtrlBase = ORD("A") - 1;
    KeyCtrlW = ORD("W")-CtrlBase;
  TYPE
    InteractiveStatusEnum = (BoxDone, BoxComeBack, BoxResize);
  VAR
    interactiveStatus : InteractiveStatusEnum;
    yPixMin, yPixMax, yPixZeroV : CARDINAL;
    xPixMin, xPixMax : CARDINAL;
    scaleUVtoPix, scaleSecsToPix : REAL;
    realWidth       : REAL;
    boxPixHeight, boxPixWidth : CARDINAL;
    xPix, yPix : INTEGER;          (* coords of upper left corner of box. *)
    normalForeground : Colors.AColor;
    markNum : CARDINAL;


  PROCEDURE SetNormalForeground;
    (* Because drawing or erasing a cursor changes the foreground color. *)
  BEGIN
    VGAGraphics.SetForeground( normalForeground);
  END SetNormalForeground;


  PROCEDURE BoxPrompt;
  BEGIN
    VGAGraphics.SetBackground( PassColor.LowerMenuBg);
    DTMonText.WritePromptWithEmphasis( InteractivePrompt);
  END BoxPrompt;


  PROCEDURE ValidateBoxHeight(uVolts : CARDINAL) : BOOLEAN;
    (* Validate uVolts in context of current channel.
      Also computes height-related variables local to proc RunBox.
    *)
    VAR
      whichMont : ScopMontage.MontageRange;
      yPixRange : CARDINAL;
      realPixHeight : REAL;          (* size of box *)
  BEGIN
    whichMont := DigScope.ReportCurrentMontage();
    (* Compute and validate the y-dimension of the box *)
    WITH DigScop0.allMont[whichMont]^.MI.chanSpecs[whichChan]^ DO  (* CH *)
      IF DigScop0.mcfTruncation IN CH.montChanFlags THEN
        yPixMin:= CH.yPanelStart;
        yPixMax:= CH.yPanelBottom;
      ELSE
        yPixMin:= DigScop0.YPanelsMin;
        yPixMax:= DigScop0.YPanelsMax;
      END;
      yPixRange := yPixMax - yPixMin;
      yPixZeroV := CH.yBaseLine;
      scaleUVtoPix := FLOAT( CH.yPanelBottom - CH.yPanelStart ) /
                  FLOAT(CH.uVPerDisp);
    END; (* with *)
    realPixHeight := FLOAT(uVolts) * scaleUVtoPix + 0.5;
    IF realPixHeight >= FLOAT(yPixRange + 1) THEN
      RETURN FALSE;            (* box won't fit in channel now. *)
    END;
    boxPixHeight := TRUNC(realPixHeight);
    IF boxPixHeight = 0 THEN
      boxPixHeight := 1;
    END;
    RETURN TRUE;
  END ValidateBoxHeight;


  PROCEDURE ValidateBoxWidth( secs : REAL) : BOOLEAN;
    (* Validates secs in context of current montage.
      Also computes width-related variables local to proc RunBox.
    *)
    VAR
      whichMont : ScopMontage.MontageRange;
      xPixRange : CARDINAL;
  BEGIN
    whichMont := DigScope.ReportCurrentMontage();
    WITH DigScop0.allMont[whichMont]^ DO     (* MI *)
      (* Compute and validate the x-dimension of the box *)
      xPixMin   := MI.xGraphStart;
      xPixRange := MI.xGraphSize;
      xPixMax   := xPixMin + xPixRange;
      realWidth := FLOAT(DigScope.ReportCurrentWidth());
      IF realWidth < secs THEN
        RETURN FALSE;              (* box won't fit in screen width now. *)
      END; (* if *)
      scaleSecsToPix := FLOAT(xPixRange) / realWidth;
      boxPixWidth   := TRUNC(secs * scaleSecsToPix + 0.5);
      IF boxPixWidth > xPixRange THEN
        HALT;                (* should have been caught by previous compare. *)
      END;
      IF boxPixWidth = 0 THEN
        boxPixWidth := 1;
      END;
    END; (* with *)
    RETURN TRUE;
  END ValidateBoxWidth;


  PROCEDURE ComputeStartingPixelLocs;
    VAR
      yPixReal : REAL;
  BEGIN
    WITH boxInfo[whichBox] DO   (* shorthand BXI *)
      (* Compute the starting x pixel location of the box. If it is off the
          screen, try to be helpful by assuming that screen width was decreased
          and then the user paged forward until reaching the same location.
      *)
      WHILE BXI.xSecs >= realWidth DO
        BXI.xSecs := BXI.xSecs - realWidth;
      END;
      xPix := TRUNC(BXI.xSecs * scaleSecsToPix + 0.5) + xPixMin;

      (* Compute starting y location of box. It is conceivable that this
        could overflow if done directly, so take care.
      *)
      yPixReal := FLOAT(yPixZeroV) - BXI.yUV * scaleUVtoPix / 2.0;
      IF yPixReal < FLOAT(yPixMin) THEN
        yPix := yPixMin;
      ELSIF yPixReal > FLOAT(yPixMax) THEN
        yPix := yPixMax;
      ELSE
        yPix := TRUNC(yPixReal + 0.5);
      END;
    END; (* with boxInfo *)
  END ComputeStartingPixelLocs;


  PROCEDURE ClearBox;
  BEGIN
    VGAGraphics.ClearCursor( cursorHand1);
    VGAGraphics.ClearCursor( cursorHand2);
    VGAGraphics.ClearCursor( cursorHand3);
    VGAGraphics.ClearCursor( cursorHand4);
    SetNormalForeground;     (* because ClearCursor changes this. *)
  END ClearBox;


  PROCEDURE SaveFinalLocation;
    (* Called just before leaving RunBox, so next time we can return
      to the same location.
    *)
  BEGIN
    WITH boxInfo[whichBox] DO   (* shorthand BXI *)
      BXI.xSecs := FLOAT(CARDINAL(xPix) - xPixMin) / scaleSecsToPix;
      BXI.yUV   := (FLOAT( yPixZeroV) - FLOAT(CARDINAL(yPix))) /
                   scaleUVtoPix * 2.0;
    END; (* with *)
  END SaveFinalLocation;


  PROCEDURE DrawMark( whichMark : CARDINAL);
    VAR
      yinc : CARDINAL;
  BEGIN
    VGAGraphics.SetForeground( CHR(ORD(Colors.BrightWhite) - ORD(contrast)));
    WITH marks[whichMark] DO   (* BXM *)
      FOR yinc := 1 TO 3 DO
        VGAGraphics.HorizLine( BXM.x1, BXM.x2, BXM.y + yinc);
      END;
    END;
    SetNormalForeground;
  END DrawMark;


  PROCEDURE InteractiveBox() : InteractiveStatusEnum;
    (* Return true if done, false if box size should be changed. *)
    VAR
      keynum, prevKeynum : CARDINAL;
      xJumpSize : INTEGER;
      yJumpSize : INTEGER;
      keyTime, prevTime   : TimeType;
      speedTime : INTEGER;

    PROCEDURE CycleContrast;
      (* cycles among 3 5 6 7 11..17 octal (skips 0,1,2,4,8) *)
    BEGIN
      CASE contrast OF
          3C, 7C : INC(contrast, 2);
        | 17C: contrast := 3C;
        ELSE INC(contrast);
      END;
    END CycleContrast;

    PROCEDURE Horiz( handle : CARDINAL; y : CARDINAL);
    BEGIN
      VGAGraphics.DrawCursor( handle, xPix, CARDINAL(xPix)+boxPixWidth, y, y,
                              contrast);
    END Horiz;

    PROCEDURE Vert( handle : CARDINAL; x : CARDINAL);
    BEGIN
      IF boxPixHeight > 1 THEN
        VGAGraphics.DrawCursor( handle, x, x, yPix+1,
                                CARDINAL(yPix) + boxPixHeight-1, contrast);
      END; (* if boxPixHeight *)
    END Vert;


    PROCEDURE ControlLeftRight( direction : INTEGER);
    BEGIN
      xJumpSize := 100;
      INC( xPix, xJumpSize * direction);
      speedTime := 0;
    END ControlLeftRight;


    PROCEDURE ChangeDelay;
      VAR
        newDelay : CARDINAL;
    BEGIN
      LOOP;
        newDelay := delayCount;
        IF NOT DTMonText.ReadCardinal(
             "Enter delay, from 1 (fast) to 10 (slow): " , newDelay, 2)
        THEN
          RETURN;
        END;
        IF (newDelay = 0) OR (newDelay > 10) THEN
          Beep;
        ELSE
          EXIT;
        END;
      END;
      delayCount := newDelay;
    END ChangeDelay;


    PROCEDURE Accelerator
              ( VAR jumpSize  : INTEGER;   (* in/out (gets adjusted) *)
                VAR pix       : INTEGER;   (* in/out (gets incremented) *)
                    direction : INTEGER    (* in *)
              );
      VAR
        maxJump : INTEGER;
    BEGIN
      IF speedTime <= delayCount THEN            (* example for delayCount 4 *)
        jumpSize := 1;                           (* 1,1,1,1, *)
      ELSIF jumpSize <= delayCount THEN
        INC( jumpSize, ORD(ODD(speedTime)));     (* 2,2,3,3,4,4 *)
      ELSIF jumpSize <= delayCount * 2 THEN
        INC(jumpSize);                           (* 4,5,6,7,8,9 *)
      ELSE
        INC(jumpSize,2);                         (* 11,13, etc. *)
      END;
      maxJump := 30 - delayCount*2;
      IF jumpSize > maxJump THEN
        jumpSize := maxJump;
      END;
      INC(pix, jumpSize * direction);
    END Accelerator;


    PROCEDURE LeftRight( direction : INTEGER);
    BEGIN
      Accelerator( xJumpSize, xPix, direction);
    END LeftRight;


    PROCEDURE UpDown( direction : INTEGER);
    BEGIN
      Accelerator( yJumpSize, yPix, direction);
    END UpDown;


    PROCEDURE MakeMark;
    BEGIN
      IF numMarks = MaxNumMarks THEN
        Beep;
      ELSE
        INC(numMarks);
        WITH marks[numMarks] DO         (* BXM *)
          BXM.x1 := xPix;
          BXM.x2 := CARDINAL(xPix) + boxPixWidth-1;
          BXM.y  := CARDINAL(yPix) + boxPixHeight;
        END;
        DrawMark( numMarks);
      END;
    END MakeMark;


  BEGIN (* procedure InteractiveBox *)
    BoxPrompt;
    xJumpSize := 1;
    yJumpSize := 1;
    speedTime := 0;
    prevTime := PBIOSTime^;
    prevKeynum := 0;
    LOOP
      (* Keep box within bounds. *)
      IF xPix < INTEGER(xPixMin) THEN
        xPix := xPixMin;
      ELSIF xPix > INTEGER(xPixMax - boxPixWidth) THEN
        xPix := xPixMax - boxPixWidth;
      END;
      IF yPix < INTEGER(yPixMin) THEN
        yPix := yPixMin;
      ELSIF yPix > INTEGER(yPixMax - boxPixHeight) THEN
        yPix := yPixMax - boxPixHeight;
      END;
      (* Draw box *)
      Horiz( cursorHand1, yPix);
      Horiz( cursorHand2, CARDINAL(yPix) + boxPixHeight);
      Vert(  cursorHand3, xPix);
      Vert(  cursorHand4, CARDINAL(xPix) + boxPixWidth);
      SetNormalForeground;     (* because DrawCursor changes this. *)
      keynum := KbdInput.CAPkey(KbdInput.KeyHit( KbdInput.AnyKeyNum)) ;
      keyTime := PBIOSTime^;
      IF (keynum # prevKeynum) OR (keyTime - prevTime >= 4L) THEN
        speedTime := 0;
      ELSIF speedTime < 200 THEN
        INC(speedTime)
      END;
      prevTime:= keyTime;
      prevKeynum := keynum;
      CASE keynum OF
          Key.Escape    : ClearBox; RETURN BoxDone;
        | Key.F1        : ClearBox; PDDMenus.CallHelp( BoxHelpFrame);
                          channelDelta := 0; RETURN BoxComeBack;
        | KeyCtrlW      : ClearBox; PDDMenus.TempTextMode;
                          channelDelta := 0; RETURN BoxComeBack;
        | Key.Left      : LeftRight( -1);
        | Key.Right     : LeftRight(  1);
        | Key.CtrlLeft  : ControlLeftRight( -1);
        | Key.CtrlRight : ControlLeftRight(  1);
        | Key.Up        : UpDown( -1);
        | Key.Down      : UpDown(  1);
        | Key.Home      : xPix := xPixMin;
        | Key.End       : xPix := xPixMax;
        | KeyC          : CycleContrast;
        | KeyD          : ChangeDelay; BoxPrompt;
        | KeyS          : RETURN BoxResize;
        | KeyM          : MakeMark;
        | Key.CtrlPgUp  : channelDelta := -1; RETURN BoxComeBack;
        | Key.CtrlPgDn  : channelDelta :=  1; RETURN BoxComeBack;
        ELSE;
      END; (* case *)
    END; (* loop  *)
  END InteractiveBox;


  PROCEDURE AskBoxSizeToFit() : BOOLEAN;
    (* ask user to specify box size to fit in current panel. *)
    (**** This procedure is almost identical to the global AskBoxSize,
     ***  but consolidating them is a bit tricky because of the additional
     ***  validation procedures here. The most obvious way to consolidate
     ***  would require making ValidateBoxHeight/Width (and vars) global.
    *)
    VAR
      sec : REAL;
      uV  : CARDINAL;

    PROCEDURE ValidateHeight() : BOOLEAN;
    BEGIN
      IF NOT (BoxHeightInRange( uV) AND ValidateBoxHeight( uV)) THEN
        Beep;
        RETURN FALSE;
      END;
      RETURN TRUE;
    END ValidateHeight;

    PROCEDURE ValidateWidth() : BOOLEAN;
    BEGIN
      IF NOT (BoxWidthInRange( sec) AND ValidateBoxWidth( sec)) THEN
        Beep;
        RETURN FALSE;
      END;
      RETURN TRUE;
    END ValidateWidth;

  BEGIN
    GetBoxSize( whichBox, sec, uV);
    REPEAT
      IF NOT AskBoxWidth( sec) THEN
        RETURN FALSE;     (* cancel *)
      END;
    UNTIL ValidateWidth();
    boxInfo[whichBox].BXI.secs := sec;

    REPEAT
      IF NOT AskBoxHeight( uV) THEN
        RETURN FALSE;   (* cancel *)
      END;
    UNTIL ValidateHeight();
    boxInfo[whichBox].BXI.uVolts := uV;

    RETURN TRUE;
  END AskBoxSizeToFit;


  PROCEDURE PrepareToCancelBox;
  BEGIN
    IF numMarks # 0 THEN
      numMarks := 0;         (* so we'll start marking fresh next time. *)
      channelDelta := 0;     (* signal to clear screen after return. *)
    ELSE
      channelDelta := 1;     (* don't clear screen after return. *)
    END;
  END PrepareToCancelBox;


BEGIN (* procedure RunBox *)
  normalForeground := VGAGraphics.GetForeground();
  WITH boxInfo[whichBox]  DO (* BXI *)
    IF NOT (ValidateBoxWidth( BXI.secs) AND ValidateBoxHeight( BXI.uVolts)) THEN
      IF NOT AskBoxSizeToFit() THEN
        PrepareToCancelBox;
        RETURN TRUE;         (* cancelled: all done. *)
      END;
    END;
  END; (* with *)
  FOR markNum := 1 TO numMarks DO
    DrawMark(markNum);
  END;
  LOOP
    ComputeStartingPixelLocs;
    (* InteractiveBox only returns if the box run is done, if the screen
       needs redrawing, if channel change, or if the box size needs changing.
    *)
    interactiveStatus := InteractiveBox();
    SetNormalForeground;
    SaveFinalLocation;
    CASE interactiveStatus OF
        BoxDone     :
          PrepareToCancelBox;
          RETURN TRUE;
      | BoxComeBack :  RETURN FALSE;
      | BoxResize   :  IF NOT AskBoxSizeToFit() THEN
                         ClearBox;
                       END;
    END; (* case nextAction *)
  END; (* loop  *)
END RunBox;


BEGIN  (* module PDDBox *)
  PBIOSTime := BIOSTimePtr;
  initialized := FALSE;
END PDDBox. (* implementation module *)
(* CRC = 52750;100 03 19 16 24 46 *)
