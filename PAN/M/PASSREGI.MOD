IMPLEMENTATION MODULE PassRegister;
(*
Copyright (c) Delta Software, 1993-2000. All rights reserved.
System:     PASS PLUS
Last Edit:  March 11, 2000 7:18PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Reads, validates, and saves PASS version and registration data
  in screen file, and in module PassBegEnd.
  Displays registration/about screen.

Revision History:
  November 11-12, 1993 - new.
  November 15, 1993 - use FramePainter.ShowDisplayFrame and KbdInput.KeyHit
    instead of ControlFrame (gave wierd effect).
  September 9, 1994 - if /BATCH switch, show greeting screen briefly,
    then continue without keystroke.
  September 14, 1994 - don't show greeting screen if /RESTART is set.
  April 22, 1996 - also set PassBegEnd.batchMode.
  August 13, 1997 - add proc Display.
  July 22, 1999 - PASS2.DSP is now the display file, and is already open.
    Registration is now read from (old) PASS.DSP. Version number is taken
    from data list before displaying.
    Log version number.
   March 11, 2000 - log version number even when restart.
*)
IMPORT SYSTEM;
IMPORT DspFiles, ListUtils, ControlUtils, CRC, StrConv,
  GenLists, M2Strings, KbdInput, FramePainter, Speaker, ScrnTypes;
IMPORT OsInterface, DiagLog;
IMPORT PassBegEnd;

CONST
  (* The following define the frame in the display file, and the data list
    position in that frame, of the pass version number.
  *)
  RegistrationFrame = "GreetingScreen";
  VersionDataPos = 1;
  Reg1DataPos    = 2;
  Reg2DataPos    = 3;
  RegCRCDataPos  = 4;
  Register1FieldName = "Register1";    (* field in frame *)
  Register2FieldName = "Register2";
  VersionFieldName   = "Version";


PROCEDURE ReadRegFrame;
BEGIN
  DspFiles.ReadDisplayFrame( DspFiles.MainFrame^.FromFile, DspFiles.MainFrame,
                             RegistrationFrame);
END ReadRegFrame;


PROCEDURE ShowRegFrame( batch : BOOLEAN );
  (*  if batch is true, then pause briefly. Otherwise, wait for keystroke. *)
  VAR
    dumkey  : CARDINAL;
BEGIN
  ControlUtils.ChangeField( DspFiles.MainFrame, PassBegEnd.Version,
                            VersionFieldName, FALSE);
  ControlUtils.ChangeField( DspFiles.MainFrame, PassBegEnd.register1,
                            Register1FieldName, FALSE);
  ControlUtils.ChangeField( DspFiles.MainFrame, PassBegEnd.register2,
                            Register2FieldName, FALSE);
  FramePainter.ShowDisplayFrame( DspFiles.MainFrame, 0, 0, 0, 0 );
  IF batch THEN
    Speaker.Delay(50);
  ELSE
    dumkey := KbdInput.KeyHit( KbdInput.AnyKeyNum);
  END;
END ShowRegFrame;


PROCEDURE Init;
  (* Should be called during startup. Reads version, reads and checks
    registration, and shows registration screen.
  *)
  VAR
    dataList : GenLists.GenList;
    dumbool : BOOLEAN;

  PROCEDURE GetStr( n : CARDINAL; VAR str : ARRAY OF CHAR);
  BEGIN
    ListUtils.GetStr( dataList, n, str);
  END GetStr;

  PROCEDURE ReadRegFile;
    VAR
      newDispFile, oldDispFile : ScrnTypes.DisplayFile;
      crcStr   : ARRAY [0..5] OF CHAR;
      crc1, crc2 : CARDINAL;
    PROCEDURE StringCRC( VAR str : ARRAY OF CHAR);
    BEGIN
      crc1 := CRC.CalcCRCChain( crc1, SYSTEM.ADR( str), M2Strings.Length(str));
    END StringCRC;
  BEGIN (* procedure OpenOrCreateRegFile *)
    (* ScrnUtl2.PushFrame(DspFiles.MainFrame); *)
    newDispFile := DspFiles.MainFrame^.FromFile; (* save for later restoral *)
    PassBegEnd.OpenScreenFile( "PASS.DSP", oldDispFile);
    DspFiles.MainFrame^.FromFile := oldDispFile;
    ReadRegFrame;
    dataList := DspFiles.MainFrame^.DataList;
    GetStr( Reg1DataPos,    PassBegEnd.register1);
    GetStr( Reg2DataPos,    PassBegEnd.register2);
    GetStr( RegCRCDataPos,  crcStr);
    DspFiles.CloseDisplayFile( oldDispFile);
    DspFiles.MainFrame^.FromFile := newDispFile;  (* restore *)
    (* ScrnUtl2.PopFrame(DspFiles.MainFrame); *)

    crc1 := 1000;              (* arbitrary, but must match REGCRC.MOD (external util) *)
    StringCRC( PassBegEnd.register1);
    StringCRC( PassBegEnd.register2);
    crc2 := 0;
    dumbool := StrConv.StrToCardinal( crcStr, 0, crc2);
    IF crc1 # crc2 THEN
      PassBegEnd.SuddenStop( "PASS.DSP is corrupted");
    END;
    PassBegEnd.serial := crc1;
  END ReadRegFile;


BEGIN
  ReadRegFile;
  ReadRegFrame;
  dataList := DspFiles.MainFrame^.DataList;
  GetStr( VersionDataPos, PassBegEnd.Version);
  (* If not a restart, show the greeting screen. In batch mode, show it
     briefly; normally, wait for a keystroke.
  *)
  PassBegEnd.batchMode := OsInterface.CheckCommandLine( "/BATCH");
  DiagLog.MoreLog;
  DiagLog.Msg("Version ");
  DiagLog.MsgEOL(PassBegEnd.Version);
  DiagLog.Save;
  DiagLog.LessLog;
  IF NOT OsInterface.CheckCommandLine( "/RESTART") THEN
    ShowRegFrame( PassBegEnd.batchMode);
  END;
END Init;


PROCEDURE Display;
  (* Display the registration/version screen *)
BEGIN
  ReadRegFrame;
  ShowRegFrame( FALSE);
END Display;

END PassRegister. (* implementation module *)
(* CRC = 08526;100 03 11 20 18 30 *)
