IMPLEMENTATION MODULE SmoMain;
(*
Copyright (c) Delta Software, 1987-2008. All rights reserved.
System:     All-night data smoother
Last Edit:  July 23, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:

The Smooth program operates in command mode, using a simple grammar
consisting of an initial keyword command followed by arguments. These
commands are entered into one or more named buffers, which are edited.

Revision History:
  Remove comments Feb 18, 1987 - December 2, 1990
  May 6, 1992 - use SmooEditor.EditLineType instead of const MAXLINE.
    Use GreetingScreen instead of SmoothGreeting.
  May 10, 1992 - process and announce Break key after each command line.
    Move cursor to after block or line executed.
  December 29, 1992 - use simpler new Break2 interface (one var, no procs).
  July 30, 1993 - clear screen after menu command is chosen,
    so that menu is already gone when graph is done (before, it appeared for
    a second or more afterwards, which is confusing.)
    Also PleaseWait when quitting smooth.
  November 11, 1993 - take out GreetingScreen sequence: is handled now
    from PassRegister.Init, which is called from Smooth2.MOD.
  March 24-25, 1994 - because SmooDisp no longer calls EndGraphicsMode,
    we do it here when appropriate. Reset BreakHasHappened at start of
    each editor/menu loop to avoid a break being detected repeatedly.
  November 30, 1994 - include DiagLog and OvlTermProc (which is now
    used in QuickMath).
  December 9-14, 1994 - (Note re 11/30 change: OvlTermProc used in
    VGAGraphics too, even though QuickMath is no longer in use.)
    Jump straight into graphics mode from the start.
    This means that all calls to EndGraphicsMode are now inappropriate.
    The only other call is in SmooCommand, for DosCommand processing.
    Also replace SmartScreen.ClearScreen with VGAGraphics.ClearScreen.
    Remove InitMem (InitLogitech is imported by PassBegEnd (from Smooth2).)
    Use GraphText now we are running in all graphics mode.
    Change EdKeyHandler to just return "X" instead of specific string.
    Improve graphics-mode functioning; new variable screenIsDirty,
    new dirtyScreen param to ExecuteCommand.
  December 15-18, 1994 - extract parameter read and substitute code to
    new module SmoSubst.
    Make menu top level (over Editor); formerly, editor was top level.
    This involves inverting relationship of (new) RunMenu and RunEditor.
    Extract Execution commands to new module SmoExecute.
    Extract DefaultExtension to SmooEdit.
    Extract menus and editor control to SmoMenu1.
    Colors all in lower level modules now.
  February 4, 1995 - load new SMOFOROV.OVL.
  February 16, 1995 - DiagLog now init'd in PassBegEnd, not here.
  April 7, 1995 - link DB and PR overlays, to fill up this overlay layer.
    Also remove unnecessary assigment of Editor to VEditor (Editor does it).
  March 16, 1996 - add termprocs for Graph, Var, and Array,
    for better control over order. Prevent term proc from running twice.
  April 20-22, 1996 - use new SmooIdent.ForgetAllUserIdents, SmoSubst.TermProc.
    Now use /BATCH switch (PassBegEnd.batchMode) to determine whether to
    auto execute, rather than the presence of parameters. If no file is
    auto-loaded, load WORKING.SMC.
  May 12, 1996 - overlay DB, PR, and ED again (b/c pgm is so large now).
  July 15, 1999 - stand-alone version (Smooth2.exe) won't link (and has not
     linked for almost 2 years!), so overlay SMOFO2OV, equivalent to
     SMOFOROV in overlaid version.
  July 22-23, 2008 - eliminating all overlays:
    1. Eliminate overlay logic.
    2. Don't load SMOFO2OV in "non-overlaid" version
       (not needed, because Smooth2 can be linked under DOSBOX).
    3. Remove all references to SmooPass (now if auto mode,
       PASSOVER will put xxx.SMC /BATCH on the command line),
       so Smooth pgm doesn't need to know about Auto mode at all.
*)

IMPORT UserOps;
IMPORT OsInterface, SavePMD, PassError, OvlTermProc,
  GraphText, DTMonText;
IMPORT SmooEditor, SmooDraw, SmoSubst, SmoExecute,
  SmoMenu1, PassTypes,
  PassBegEnd;

VAR
  staticMem : ARRAY [1..1000] OF CHAR;
  bufferList : SmooEditor.BuffersOpaque;
  termProcRan : BOOLEAN;

PROCEDURE SmoothTermProc;
BEGIN
  IF NOT termProcRan THEN
    SmooDraw.EndGraphicsMode;
    (*** not needed in non-overlaid version at least under DOS:
      SmooEditor.DisposeBufferList( bufferList );
      SmooIdent.ForgetAllUserIdents;   (* must be before RunDownArrays. *)
      SmooArrays.RunDownArrays;        (* must be before Peaks, Ident. *)
      SmoSubst.Dispose;
    ***)
    termProcRan := TRUE;
  END;
END SmoothTermProc;


PROCEDURE SmoothControl( dummyParm : BOOLEAN );
  VAR
    fileName   : PassTypes.LongFileName;
    fileSpecified : BOOLEAN;

BEGIN (* procedure SmoothControl *)
  OvlTermProc.Init( staticMem, 10, 20, 10);
  SmoSubst.Init( FALSE); (* param no longer used *)

  (* We need to set up GraphText before editor is initialized, because
    user may invoke help during auto-execute, or there may be error msgs.
  *)
  DTMonText.SetPromptLineNum( -1);
  GraphText.SetRestoreRequestProc( SmoMenu1.NotifyScreenIsDirty);

  UserOps.InsertMode := TRUE;

  bufferList := SmooEditor.BuffersOpaque(NIL);   (* so termproc will work *)
  termProcRan := FALSE;
  OvlTermProc.Install( SmoothTermProc);

  SmooDraw.BeginGraphicsMode;
  SmooEditor.InitBufferList(bufferList);  (* we must already be in Graphics
                                             mode so screen is dimensioned. *)
  SmoExecute.Init( bufferList, SmoMenu1.NotifyScreenIsDirty);
  SavePMD.Install;

  (* Check command line (or auto params) for autoload file. File may
    be specified on standalone command line, or via PassAuto.
    It may be omitted on standalone, and it's always omitted via Pass Manual;
    in these cases, we load the working command file instead.
  *)
  fileSpecified := SmoSubst.GetParameter( 0, fileName);
  IF NOT fileSpecified THEN
    fileName := "WORKING";
  END;
  IF NOT (
      SmooEditor.ReadBuffer( bufferList, fileName) AND
      fileSpecified AND PassBegEnd.batchMode  AND
      SmoExecute.ExecuteAll()
      )
  THEN
    (* File not loadable, or is just working file,
       or not batch mode, or execution error:
    *)
    SmoMenu1.RunMenus( bufferList);
  END;
  SmoothTermProc;
  PassError.PleaseWait1( "Cleaning up after SMOOTH" );
END SmoothControl;

END  SmoMain. (* implementation module *)
(* CRC = 49386;108 07 23 17 12 14 *)
