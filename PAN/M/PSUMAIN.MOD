IMPLEMENTATION MODULE PSUMain;
(*
Copyright (c) Delta Software, 1994-2008. All rights reserved.
System:     PASS PLUS
Last Edit:  July 29, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Permits user to create, edit, or select a summary specification.
  May be for visual scoring, cycle total, auto smooth, or other
  type of summary.

Revision History:
  April 24, 1994 - May 6, 1994  - new.
  July 14, 1994 - import ParmRecNameType from PassTypes now.
  February 16, 1995 - DiagLog now init'd in PassBegEnd, not here.
  July 29, 2008 - remove overlay references.
    remove redundant local CheckCommandLineStr (use proc from OsInterface)
*)
IMPORT RTSMain;
IMPORT ControlUtils, ScrnTypes, DspFiles, UserOps, EnvironUtils, StrEdit,
  M2Strings, PosUtils, DBIndxes, ModBase3, InputManager, FramePainter;
IMPORT OsInterface, DbaseDictionary, PassError, SavePMD,
  DbaseZoom, StrEdit2, DBMisc, DBMisc2;
IMPORT PassTypes, PassOptions, PDBSub, PDDParms, PCTParms, DTConfig, DTChannels;
IMPORT PSUMode, PSUVisual, PSUCycTot;

CONST
  PassDictFileName = "passdict";
  TopLevelFileName = "SUMMLINK";
  DBFEnviron       = "PASSDBFS";

  (* in display file: *)
  AuthorizationFieldName = "Authorization";
  ParmRecNameFieldName = "ParmRecName";
  VisualSetupFrameName = "PSUVisualSetup";
  CycleTotalFrameName  = "PSUCycleSetup";
  AutoSmoothFrameName  = "PSUSmoothSetup";

VAR
  passDictionary : DbaseDictionary.DataDictionary;
  dictionaryOpen : BOOLEAN;
  dispFile     : ScrnTypes.DisplayFile; (* init'd from frame record param. *)
  dispFrame    : ScrnTypes.DisplayFrame;  (* used for all displays. *)
  parmRecName  : PassTypes.ParmRecNameType;(* holds name of selected parmRec. *)
  saveKeyHandler  : UserOps.AKeyHandler;

  parmNameAccepted : BOOLEAN; (* set false initially, true in KeyHandler. *)
  topFrameName     : ScrnTypes.AFrameName;
  topFileSeq       : CARDINAL; (* file number in dictionary of dummy top. *)
  topFileZoomFieldSeq : CARDINAL; (* which field in topFileSeq is zooming? *)
  parmNameFieldLength : CARDINAL; (* what is the length of this zoom field? *)

  parmFilePDBF : DBMisc.PDBF;
  parmFilePDBX : DBMisc2.PDBX;


PROCEDURE CheckAutoParm() : BOOLEAN;
  VAR
    autoParmName : BOOLEAN;
BEGIN
  autoParmName := OsInterface.CheckCommandLineString( "/USEPARM", parmRecName );
  StrEdit.CAPstr( parmRecName);
  IF autoParmName THEN
    (* turn off any previous parameter settting (in case this new one
       is not validated)
    *)
    CASE PSUMode.mode OF
        PSUMode.VisualScore :
          PDDParms.CYP.validParms := FALSE;
          PDDParms.Save;
      | PSUMode.CycleTotal  :
          PCTParms.CTS.validParms := FALSE;
          PCTParms.Save;
      | PSUMode.AutoSmooth  :
          HALT;
    END;
  END;
  RETURN autoParmName;
END CheckAutoParm;



PROCEDURE OpenDict( overlaid : BOOLEAN) : BOOLEAN;
  (* Returns false if can't open or if no mode is set.  - overlaid is vestigial, not used. *)
  (**** This proc has much code in common with proc PDSMain.OpenPassDict. *)
  VAR
    subDictionary : PDBSub.SubDict;
    subDictCodes  : PDBSub.CodeString;
    topFileHead   : DbaseDictionary.FileHeader;
    zoomFieldName : DbaseDictionary.FieldNameType;
    topFileZoomFieldHead : DbaseDictionary.FieldHeader;
    parmFileHead  : DbaseDictionary.FileHeader;

  PROCEDURE InitForThisMode
            ( name           : ARRAY OF CHAR;
              subDictVal     : PDBSub.SubDict;
              zoomFieldParm  : DbaseDictionary.FieldNameType
            );
  BEGIN
    subDictionary := subDictVal;
    zoomFieldName := zoomFieldParm;
  END InitForThisMode;

BEGIN (* procedure OpenDict *)
  PSUMode.Restore;
  CASE PSUMode.mode OF
      PSUMode.VisualScore :
        InitForThisMode( "PSUVIS.OVL",  PDBSub.VisualParms, "VISUAL");
    | PSUMode.CycleTotal :
        InitForThisMode( "PSUCYCT.OVL", PDBSub.CycTotParms, "CYCTOT");
    | PSUMode.AutoSmooth :
        HALT;
        InitForThisMode( "PSUSMOS.OVL", PDBSub.AutoSmoothParms, "AUTOSMOO");
    ELSE
      RETURN FALSE;
  END;
  PDBSub.GetCodes( subDictionary, subDictCodes);
  dictionaryOpen :=
    DbaseDictionary.OpenDictionary( passDictionary, PassDictFileName,
                         DbaseDictionary.createMissingFiles,
                         PassOptions.Danger+1, DBFEnviron, subDictCodes );
  IF NOT dictionaryOpen THEN
    PassError.MessageBox2(
    "Data dictionary or database missing or changed. Please ",
    "choose Tools menu, then Dictionary Maintenance, then Recall Dictionary");
    RETURN FALSE;
  END;
  IF NOT DbaseDictionary.GetFileHeader( passDictionary, TopLevelFileName,
                                        topFileHead)
  OR NOT DbaseDictionary.GetFieldHeader( topFileHead, zoomFieldName,
                                         topFileZoomFieldHead)
  THEN
    PassError.MessageBox4(
      "Data dictionary corrupted; missing file ", TopLevelFileName,
      " or field ", zoomFieldName);
    RETURN FALSE;
  END;
  topFileSeq := topFileHead.FIL.mySeqNum;
  topFileZoomFieldSeq := topFileZoomFieldHead.FLD.mySeqNum;
  parmNameFieldLength := topFileZoomFieldHead.FLD.width;
  IF topFileZoomFieldHead.FLD.nFieldsToZoom # 1 THEN
    PassError.MessageBox4(
      "Data dictionary corrupted: non-zoomable field ", zoomFieldName,
      " in file ", TopLevelFileName);
    RETURN FALSE;
  END;
  DbaseDictionary.GetFileHeadBySeq(
        passDictionary, topFileZoomFieldHead.FLD.zoomFileSeq, parmFileHead);
  parmFilePDBF := parmFileHead.FIL.subFile;
  parmFilePDBX := parmFileHead.FIL.index;
  DbaseDictionary.SetAuthorizationLevel( passDictionary,
                                         PassOptions.OPT.userAuthorizeLevel);
  RETURN TRUE;
END OpenDict;


PROCEDURE PSUTermProc;
BEGIN
  IF dictionaryOpen THEN
    DbaseDictionary.CloseDictionary( passDictionary);
    dictionaryOpen := FALSE;
  END;
END PSUTermProc;


PROCEDURE ReadOldParmsFromMailbox;
BEGIN
  parmRecName := "";
  CASE PSUMode.mode OF
      PSUMode.VisualScore :
        IF PDDParms.Restore() THEN
          M2Strings.Assign( PDDParms.CYP.parmName, parmRecName);
        END;
    | PSUMode.CycleTotal  :
        IF PCTParms.Restore() THEN
          M2Strings.Assign( PCTParms.CTS.parmName, parmRecName);
        END;
    | PSUMode.AutoSmooth  :
        HALT;
  END;
  StrEdit.CAPstr( parmRecName);
END ReadOldParmsFromMailbox;



PROCEDURE InitDispFrame;
  (**** much of proc InitDispFrame is copied from PDSMain. *)

  PROCEDURE ReadFrame( frame : ScrnTypes.AFrameName);
  BEGIN
    topFrameName := frame;
    DspFiles.ReadDisplayFrame( dispFile, dispFrame, frame);
  END ReadFrame;

  PROCEDURE ShowAuthLevel;
    VAR
      authName : ARRAY [0..12] OF CHAR;
  BEGIN
    CASE PassOptions.OPT.userAuthorizeLevel OF
      PassOptions.Danger      : authName := "Auth=DANGER!"  ; |
      PassOptions.Maintenance : authName := "Maintenance"   ; |
      PassOptions.Normal      : authName := ""              ; |
      PassOptions.Browse      : authName := "Browse Only"   ;
    ELSE HALT;
    END;
    ControlUtils.ChangeField( dispFrame, authName, AuthorizationFieldName,
                              FALSE);
  END ShowAuthLevel;

BEGIN (* procedure InitDispFrame *)
  dispFrame:= DspFiles.MainFrame;
  dispFile := dispFrame^.FromFile;
  (* Read and initialize summary parameter setup top level display frame. *)
  CASE PSUMode.mode OF
      PSUMode.VisualScore : ReadFrame( VisualSetupFrameName);
    | PSUMode.CycleTotal  : ReadFrame( CycleTotalFrameName);
    | PSUMode.AutoSmooth  : ReadFrame( AutoSmoothFrameName);
  END;
  ShowAuthLevel;
END InitDispFrame;


PROCEDURE ReadParmRec() : BOOLEAN;
  VAR
    foundRec : BOOLEAN;
    recNum   : LONGINT;
    tempRecName : ARRAY [0..80] OF CHAR;
BEGIN
  M2Strings.Assign( parmRecName, tempRecName);
  StrEdit.LeftJustify( tempRecName, parmNameFieldLength);
  DBIndxes.FindPositionCh( parmFilePDBX, tempRecName, foundRec );
  IF NOT foundRec THEN
    PassError.MessageBox3(
      "There is no parameter record named ", parmRecName,
      ". To create it, press F3 (Zoom).");
    RETURN FALSE;
  END;
  recNum := DBIndxes.CurrentRec( parmFilePDBX );
  ModBase3.ReadDBRec( parmFilePDBF^, recNum);
  RETURN TRUE;
END ReadParmRec;


PROCEDURE ValidateParmRec() : BOOLEAN;
  (* Assumes that the parameter db record has been read. Moves it into
    the appropriate module, validates it, and saves it in the
    mailbox (whether of not it is ok: if not ok, mailbox will indicate so.)
  *)
  VAR
    ok : BOOLEAN;
BEGIN
  IF NOT ReadParmRec() THEN
    RETURN FALSE;
  END;
  CASE PSUMode.mode OF
      PSUMode.VisualScore :
        ok :=  PSUVisual.ReadParmsFromRec( parmFilePDBF);
        M2Strings.Assign( parmRecName, PDDParms.CYP.parmName);
        PDDParms.Save;
    | PSUMode.CycleTotal  :
        ok :=  PSUCycTot.ReadParmsFromRec( parmFilePDBF);
        M2Strings.Assign( parmRecName, PCTParms.CTS.parmName);
        PCTParms.Save;
    | PSUMode.AutoSmooth  : HALT;
  END;
  RETURN ok;
END ValidateParmRec;


PROCEDURE KeyHandler
          (     frame     : ScrnTypes.DisplayFrame;
            VAR LastKey   : CARDINAL;
            VAR NextFrame : ScrnTypes.AFrameName
          );
  (* Key handler used by proc ControlIntput.
     Modelled directly on DbaseTable.TableKeyHandler.
  *)
BEGIN
  IF (frame = dispFrame) AND PosUtils.Equal(frame^.ThisFrame, topFrameName) THEN
    IF LastKey = UserOps.SubmitKey THEN
      parmNameAccepted := TRUE;
    ELSIF LastKey = DbaseZoom.ZoomKeystroke THEN
      LastKey := 0;
      DbaseZoom.ZoomOnFrameField( frame, passDictionary, topFileSeq,
        topFileZoomFieldSeq);
      RETURN;
    ELSIF LastKey = DbaseZoom.ChoicesKeystroke THEN
      LastKey   := 0;
      DbaseZoom.ChoicesForFrameField( frame, passDictionary, topFileSeq,
        topFileZoomFieldSeq);
      RETURN;
    END;
  END;
  (* key not handled here: pass back to previous key handler: *)
  saveKeyHandler( frame, LastKey, NextFrame);
END KeyHandler;


PROCEDURE ControlInput;
  (* Fill in previous parameter name if any.
     Then control, loosely based on DbaseTable.ControlTable
     User can Zoom, Choice, Accept, or Cancel.
  *)
  VAR
    nextFrame : ScrnTypes.AFrameName;
BEGIN (* procedure ControlInput *)
  ControlUtils.ChangeField( dispFrame, parmRecName, ParmRecNameFieldName,
                            TRUE);
  FramePainter.ShowDisplayFrame( dispFrame,0,0,0,0);

  (* Temporary change to key handler, so zoom will work: *)
  saveKeyHandler := UserOps.TheKeyHandler;
  UserOps.TheKeyHandler  := KeyHandler;
  REPEAT
    parmNameAccepted := FALSE; (* KeyHandler via ControlFrame may set true. *)
    InputManager.ControlFrame( dispFrame, 0 , "", FALSE, nextFrame);
    ControlUtils.ReadInput( dispFrame, parmRecName, ParmRecNameFieldName);
    StrEdit.CrunchBlanks( parmRecName);
    StrEdit.CAPstr( parmRecName);
  UNTIL NOT parmNameAccepted OR ValidateParmRec();
  UserOps.TheKeyHandler  := saveKeyHandler;
END ControlInput;


PROCEDURE SpecSetup( overlaid : BOOLEAN);
  (* Specification setup. overlaid is vestigial, not used. *)

BEGIN (* procedure SpecSetup *)
  PassError.PleaseWait1("Checking parameter databases");
  IF NOT (DTConfig.Restore() AND DTChannels.Restore()) THEN
    PassError.MessageBox1("Please select a group first");
    RETURN;
  END;
  dictionaryOpen := FALSE;
  RTSMain.InstallTermProc( PSUTermProc);
  SavePMD.Install;           (* call after all term procs are installed. *)
  IF NOT OpenDict( FALSE ) THEN
    DTConfig.TurnSwitch( FALSE);
    RETURN;
  END;
  IF CheckAutoParm() THEN
    IF ValidateParmRec() THEN
    END;
  ELSE
    ReadOldParmsFromMailbox;
    InitDispFrame;
    ControlInput;
  END;
  PassError.PleaseWait1("Finished with summary setup. Cleaning up");
END SpecSetup;


END PSUMain.
(* CRC = 26686;108 07 29 15 00 50 *)
