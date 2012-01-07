IMPLEMENTATION MODULE PassOver;
(*
Copyright (c) Delta Software, 1988-2008. All rights reserved.
System:      Period and Amplitude Sleep System
Last Edit:   August 7, 2008
Author:      Jonathan March
Language:    Logitech Modula-2/86 Version 3

Description:  Originally top level overlay control.
  Now (no overlays) just top level control for menus and batch file.

  Also controls the PASS batch file operation.
  C:\PASS\PASS.BAT contains (created by INSTALL.BAT, not here.)
    ECHO OFF
    CLS
    C:\PASS\PASS2.EXE %1 %2...
    IF EXIST PASSCONT.BAT PASSCONT.BAT %1 %2...

  PASSCONT.BAT is created when it's time to run another module.
    IF ERRORLEVEL 1 PAUSE  (only if /TEST is in effect)
    ECHO OFF   (unless /TEST is in effect.)
    CLS
    C:\PASS\progname.exe  or  CALL progname/batchfile
    PAUSE      (if /TEST option is in effect.)
    C:\PASS\PASS.BAT %1 %2.../RESTART
  Where "C:\PASS\" should be set up appropriately during installation.
  This depends on Pass itself never changing the current drive or directory.
  Also requires DOS 3.3 (for CALL command).

  Note on use of NextFrame.
    1. Program initialization (not restart): set to MainFrame.
    2. Restart: from mailbox.

Revision History:
  2/2/88 - extracted from PASS.MOD, main module.
  '88-'89 comments removed August 29, 1990.
  '90-'91 comments removed February 25, 1995
  January 23, 1992 - restore auto call to PASSSMOC, which now works ok.
  May 6, 1992 - start at GreetingScreen instead of Startup, so can share
    this screen with smooth2.
  May 9, 1992 - new CallBareCommand, similar to ExecDosCommand but no path.
    Exclude new "G" from dict tools menu when not danger auth.
  November 23, 1992 - read environ var PASSOVER, in new proc OverlayLayerSize.
  December 23, 1992 - translate calls to Genv into calls to revised Digs.
    New proc CallDigs to simplify code. New PDSMode.SetupForn.
  January 6, 1993 - modify ShowDisplayStatusWithMenu to handle foreign menu.
  April 5, 1993 - extract a few lines to new PassOptDialog.CheckOptions.
  November 11, 1993 - Remove GreetingScreen: instead call PassRegister.Init.
  November 16, 1993 - increase overlay size from 95 to 100KB (disp and digi
    are about 97).
  November 16, 1993 - prevent user with "digitization" in registered name
    from digitizing.
  December 16, 1993 - increase overlay size from 100KB to 110KB (disp is 101).
  April 4, 1994 - add /CYCLETOTAL switch to test PASSTOT
  May 4-9, 1994 - use new overlay PASSSUMP for visual scoring and cycle totals.
    Includes new setup screen with group and param record info on screen.
    So remove old method of starting or restarting DISP setup.
    (Later, will also use SUMP for auto smooth setup.)
  May 9, 1994 - in RunSummarySetupMenu, don't turn DTConfig switch off
    when we are in wrong genv mode: they all should work ok.
  July 14, 1994 - remove ParmRecNameType, not used now.
  September 9, 1994 - in ExecDosCommand, use new path placeholder \?\.
    This obviates the need for separate CallBareCommand.
  September 10, 1994 - fix bug; during parameter screen setup (visual scoring
    or cycle total), used group name should be usable even if it came from
    digi or anal setup. **** Is this correct? We'll see if it works...
  September 14, 1994 - only append /RESTART if it's not already on the
    command line. Always call PassRegister.Init, including after restart.
    Note we still have a sporadic bug, when DTConfig switch appears to
    be off even when it should be on. See note in proc InitializePass.
  December 1, 1994 - add call to OvlTermProc.Init, because VGAGraphics
    now uses it.
  December 13, 1994 - change DefaultKB from 110 KB to 100 KB (Disp is 98).
  December 24, 1994 - check dos error code, and exit program if it is
    nonzero (so that program will exit gracefully after memory error).
  January 3, 1995 - PackEMS before calling another overlay.
  February 21, 1995 - rename COI.DigiDateTime to COI.SleepDateTime.
  February 22, 1995 - add command to browse PASS.LOG.
  February 24-25, 1995 - extract portions of ShowDisplayStatusWithMenu.
    When Shell, save NextFrame in mailbox for better continuity.
    For CALLOVER and ExecDosCommand, get NextFrame from the frame.
    Add CallChangeGroup option for Calib and SMDTools menus.
  March 8, 1995 - add arrows to suggested menu choices when ready to
    digitize or analyze. Also make DisplayStatus be red then.
  April 7, 1995 - change DefaultKB from 100 KB to 105 KB (DigS is 104).
  April 17, 1996 - extract GetExePath to Environ2.
  May 9, 1996 - copy command line params to log file.
  May 30, 1996 - increase DefaultKB from 105 KB to 115 KB (Smoo is 113,
    increased digs, digi, disp to match). (Actually already was 115!)
  July 29, 1996 - after shelling, in passcont.bat, reset current drive
    and directory to ensure that we return to the same place we started.
  September 4, 1996 - display passdbfs contents in heading of dict maint menu.
  August 12-15, 1997 - insert call to new PassBegEnd.BackupMailbox after
    overlay completes, to improve robustness.
    Support Tools / Browse database with pick list of anal files
  August 22-23, 1997 - rearrange cycle total setup screen to be a sub-screen
    of visual scoring; eliminate the old 2nd level menu which now would
    have gone only to visual scoring.
  September 3, 1997 - increase DefaultKB from 115 to 116 KB (for smooth).
  July 8-9, 1999 - when DOS error code (from memory error) restart program
    gracefully. Only test DOS error code in test mode.
    Create a no-op PassCont.bat during overlay operation, so pass will restart
    if overlay fails.
  July 10, 1999 - fix bug yesterday: must erase PassCont.bat before quitting,
    or else pgm may restart unwelcomely.
  August 6-7, 1999 - on startup, copy dictionary file from program directory to
    passdbfs directory if newer. Then do automatic backup, update, recall.
  March 11-21, 2000 - make auto dictionary backup more robust; if it doesn't
    complete, delete working dictionary so it will try again next time.
    Include more maintenance events in log file.
    Increase default overlay size from 116k to 120k (because of display filtering)
	March 10, 2005 - if "analysis only" is in registration line, don't allow
		digitization or smoothing. (Allow scoring but eventually we'll restrict that).
  July 8-10, 2008 - eliminating overlays to bypass apparent Windows security issues.
    So this converted from overlay "PassOverlay" to regular module "PassOver"
  July 23-24, 2008 - cleaning up earlier work (e.g. use ChainTo instead of Overlay.)
    Passover now has responsibility for passing smooth auto param (SMC filename)
    to smooth2, which no longer needs to know anything about smooth auto mode.
  July 28, 2008 - must import Editor (is indirectly referenced.)
  July 30-31, 2008 - don't double the restart switch on the chained command in passcont.bat.
    Change handling of old dbf backup files:
      - do it here, not in batch file
      - rename them with date/time stamp, not shifting sequence 1-9.
    Use PassBegEnd.DeleteNdxFiles instead of doing it via shell command in EDT file.
    Move logging of program params (switches) from here to PassBegEnd.CommonInit.
  August 2, 2008 - DiagLog2 is now part of DiagLog.
  August 7, 2008 - tweak log msgs.
*)
  (* PMI: *)
IMPORT DspFiles, FileIO, PosUtils, M2Strings, ScrnTypes, StrEdit, StringIO,
  EnvironUtils, StrConv, GenLists, ListUtils, ControlUtils, Drectory, EMS,
  ScrnUtl1;
  (* JM: *)
IMPORT Frames2, MailBox, MailBox2, OsInterface, MemUtils, StrEdit2,
  OvlTermProc, Browser, DiagLog, Colors, Environ2, TextPick, FileModes;
  (* Pass: *)
IMPORT DTChannels, DTConfig,
       PassOptions, PassOptDialog, PDSMode, PGVMode,
       SmooPass, PassError, PassRegister, PDDParms, PCTParms, PSUMode,
       PassBegEnd, PassCalFiles, PassTypes;
 IMPORT Editor; (* needed for browsing log file & calib files - residual from overlaid versions *)

CONST
  PassContName = "PASSCONT.BAT";
  NextFrameMailboxName = "PassOverNextFrame";
  AnalBrowsePickFrame = "AnalBrowsePick";
  MainMenuName = "MainMenu";
  CallDictToolsMenu = "CallDictToolsMenu";
  DBFEnviron = "PASSDBFS";   (**** Copied from PDBMain.MOD. Bad structure. *)
  DictionaryName = "PASSDICT.DBF";
  DbfsBackupFilename = "DBFSBAK.ZIP"; (* also included (without extension) in PKZIP command string *)

VAR
  localNextFrame, thisFrame : ScrnTypes.AFrameName;
  passContBatHandle   : CARDINAL;
  testFlag     : BOOLEAN;
  restartFlag  : BOOLEAN;
	registerAnalysisOnly : BOOLEAN;
  staticMem    : ARRAY [0..1000] OF CHAR;
  dbfPath : PassTypes.LongFileName;
  workingDictFilename : PassTypes.LongFileName;

  (* The following vars were formerly in PassRun (when PP was overlaid): *)
  NextFrame   : ScrnTypes.AFrameName;  (* name saved for use by Passover. *)
  TimeToQuit  : BOOLEAN;               (* if should quit. *)


PROCEDURE LogMsg2( str1, str2 : ARRAY OF CHAR );
BEGIN
  DiagLog.Strong2(str1, str2);
END LogMsg2;

PROCEDURE LogMsg1( str : ARRAY OF CHAR );
BEGIN
  LogMsg2( str, "");
END LogMsg1;

PROCEDURE InitializePass;
  VAR
    dumbool : BOOLEAN;
BEGIN
  DeletePassContBat;
  (* PassRegister.Init; *)
  (* Now do one-time initialization on any modules that need it. *)

  (**** There seems to be some uninitialized variable in mailbox
   ***  processing. Inconsistently, when restartFlag is TRUE, so
   ***  the following are not performed, we get DTConfig flag becomes
   ***  false spontaneously. Don't know if this is because Version
   ***  validation fails, or switch is not found due to mailbox bug,
   ***  or what.
  *)
  NextFrame := MainMenuName;
  IF restartFlag THEN
    dumbool := MailBox2.GetFixed( NextFrameMailboxName, NextFrame);
  ELSE
    (* Reset MailBox messages or switches. *)
    PassOptDialog.CheckOptions; (* as of 2004, only checks/fixes printer type *)
    SmooPass.SetAutoCommandFilename("");
    (* note SetAuthLevelNormal stores printer & display values above. *)
    (* The following will check for authorization override via command line *)
    (* switches, set auth level accordingly, and save to mailbox. *)
    PassOptions.SetAuthLevelNormal;
  END;
END InitializePass;

PROCEDURE ErrChk( erms : StringIO.ErrorMessage; msg : ARRAY OF CHAR;
                  VAR name : ARRAY OF CHAR);
  VAR
    erstr : ARRAY [0..255] OF CHAR;
BEGIN
  IF erms # StringIO.NoError THEN
    StringIO.ErrorMsgToStr( erms, erstr);
    StrEdit2.Concat4( msg , name, " : ", erstr, erstr);
    LogMsg1( erstr);
    PassBegEnd.SuddenStop( erstr);
  END;
END ErrChk;


PROCEDURE CloseFile( VAR handle : CARDINAL; VAR name : ARRAY OF CHAR );
BEGIN
  ErrChk( FileIO.CloseHandle( handle), "Error closing ", name);
END CloseFile;

PROCEDURE CheckForNewDict;
  CONST
    DictMode = FileModes.ReadAccess + FileModes.ShareRead;
  VAR
    newDictFilename : PassTypes.LongFileName;
    newHandle, oldHandle : CARDINAL;
    compare : INTEGER;
    erstr : ARRAY [0..255] OF CHAR;


  PROCEDURE OpenDict( VAR handle : CARDINAL; VAR name : ARRAY OF CHAR );
  BEGIN
    ErrChk( FileModes.OpenWithMode( handle, name, DictMode), "Can't open ", name);
  END OpenDict;

BEGIN (* procedure CheckForNewDict *)
  IF PosUtils.IsBlank(dbfPath) THEN
    RETURN;(* so user can digitize off the network that contains the files. *)
  END;
  IF NOT FileExistsInPassDbfs("DIGGROUP.DBF") THEN
    LogMsg1("Missing DIGGROUP.DBF. Bad PASSDBFS?");
    StrEdit2.Concat4(
    "Environment variable PASSDBFS (",
    dbfPath,
    ") appears to be incorrect, because file DIGGROUP.DBF is missing from that directory. ",
    "PASS PLUS installation may be incorrect.",
    erstr);
    PassBegEnd.SuddenStop( erstr);
  END;
  Environ2.GetExePath( newDictFilename);
  StrEdit.Append( newDictFilename, DictionaryName);
  OpenDict( newHandle, newDictFilename);
  IF FileIO.FileExists( workingDictFilename) THEN
    OpenDict( oldHandle, workingDictFilename);
    compare := Environ2.CompareFileTimes( oldHandle, newHandle);
    CloseFile( oldHandle, workingDictFilename );
    IF compare >= 0 THEN
      CloseFile( newHandle, newDictFilename );
      RETURN; (* oldHandle (in passdbfs) is same or newer than newHandle (in prog dir) *)
    END;
  END; (* if *)
  PassError.MessageBox3(
    "New PASS PLUS data dictionary will now be copied to ", workingDictFilename,
    " (Automatic dictionary update, step 1 of 4)");
  LogMsg1("Copying new data dictionary.");
  ErrChk( Drectory.CopyFile( newHandle, workingDictFilename),
          "Error copying new dictionary to ", workingDictFilename);
  CloseFile( newHandle, newDictFilename );
  NextFrame := "*PreUpdateDict";
END CheckForNewDict;

PROCEDURE DeleteDictionary;
  (* we do this if the auto dictionary update procedure fails, so that it will
    be attempted again the next time PASS starts. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  erms := Drectory.DeleteFile(workingDictFilename);
END DeleteDictionary;


PROCEDURE CompareFrameName( name : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN PosUtils.Equal( thisFrame, name);
END CompareFrameName;


PROCEDURE FrameNameStartsWith( str : ARRAY OF CHAR) : BOOLEAN;
  (* See if NextFrame begins with str. If it does, delete str from it.*)
BEGIN
  IF PosUtils.Pos( str, thisFrame) = 0 THEN
    M2Strings.Delete( thisFrame, 0, M2Strings.Length(str));
    RETURN TRUE;
  END;
  RETURN FALSE
END FrameNameStartsWith;

PROCEDURE OpenPassContBat;
  (* Create file PASSCONT.BAT, empty *)
  (**** Would be safer if file were made read-only. *)
BEGIN
  StringIO.PrintMessage(FileIO.CreateFile( passContBatHandle, PassContName));
END OpenPassContBat;

PROCEDURE ClosePassContBat;
BEGIN
  StringIO.PrintMessage(FileIO.CloseHandle( passContBatHandle));
END ClosePassContBat;

PROCEDURE DeletePassContBat;
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  erms := Drectory.DeleteFile( PassContName);
END DeletePassContBat;


PROCEDURE WritePassContBat( str : ARRAY OF CHAR);
  (* write a single line to PASSCONT.BAT *)
BEGIN
  StringIO.WriteEol( passContBatHandle, str);
END WritePassContBat;

PROCEDURE CreatePassContBat( commandString : ARRAY OF CHAR; pause: BOOLEAN );
  VAR
    defaultDrive  : ARRAY [0..2] OF CHAR;
    currentPath   : PassTypes.LongFileName;
    restartString : ARRAY [0..250] OF CHAR;      (**** nonportable *)
BEGIN
  OpenPassContBat;
  IF testFlag THEN
    WritePassContBat( "IF ERRORLEVEL 1 PAUSE");
  END;
  IF NOT testFlag THEN
    WritePassContBat( "ECHO OFF")
  END;
  WritePassContBat( "CLS");
  WritePassContBat( commandString);

  (**** Save current drive and path so we return to same starting dir.
   ***  This can in theory be circumvented in smooth by "dos CD \" etc,
   ***  but this is fairly unlikely. To be bulletproof, should save
   ***  current dir in mailbox when starting up.  *)
  defaultDrive := "?:";
  defaultDrive[0] := Drectory.GetDefaultDrive();
  WritePassContBat( defaultDrive);
  IF Drectory.GetCurrentDir( defaultDrive[0], currentPath) # StringIO.NoError  THEN
    HALT;
  END;
  StrEdit2.Concat4( "CD ", defaultDrive, currentPath, "", restartString);
  WritePassContBat( restartString);

  IF testFlag OR pause THEN
    WritePassContBat( "PAUSE")
  END;
  Environ2.GetExePath( restartString);
  StrEdit.Append( restartString, "PASS.BAT %1 %2 %3 %4 %5 %6 %7 %8 %9");
  IF NOT restartFlag THEN
    StrEdit.Append( restartString, " /RESTART");
  END;
  WritePassContBat( restartString);
  ClosePassContBat;
END CreatePassContBat;

PROCEDURE Shell( commandString : ARRAY OF CHAR; pause : BOOLEAN);
  (* Simulates a shell execution of a dos command.
    Actually does it by writing a batch file, PASSCONT.BAT, and setting TimeToQuit.
    Also saves NextFrame in mailbox.
  *)
BEGIN
  DiagLog.MoreLog;
  DiagLog.Msg2EOL("Shell command: ", commandString);
  DiagLog.LessLog;
  CreatePassContBat(commandString, pause);
  TimeToQuit := TRUE;
  MailBox2.PutFixed( NextFrameMailboxName, NextFrame);
END Shell;


PROCEDURE ShellWithDirReplacement( command1, command2 : ARRAY OF CHAR; pause : BOOLEAN);
  (* If command contains "\?\", replace it with the pass pgm dir name. *)
  VAR
    exePath  : ARRAY [0..100] OF CHAR;
    commandLine : ARRAY [0..200] OF CHAR;
BEGIN
  M2Strings.Concat( command1, command2, commandLine);
  StrEdit.CutLeadingChars( " ", commandLine);
  Environ2.GetExePath( exePath);
  StrEdit.ReplaceStr( "\?\", exePath, commandLine);
  IF NOT PosUtils.Present(".EXE", commandLine) THEN
    M2Strings.Insert( "CALL ", commandLine, 0); (* don't want to chain to a batch file; need to return. *)
  END;
  Shell( commandLine, pause);
END ShellWithDirReplacement;


PROCEDURE GetFromDataList( pos : CARDINAL; VAR str : ARRAY OF CHAR) : BOOLEAN;
  VAR
    list : GenLists.GenList;
BEGIN
  list := DspFiles.MainFrame^.DataList;
  IF (pos = 0) OR (pos > GenLists.ListLength( list)) THEN
    RETURN FALSE;
  END;
  ListUtils.GetStr( list, pos, str);
  StrEdit.CrunchBlanks( str);
  RETURN TRUE;
END GetFromDataList;


PROCEDURE GetNextFrameFromDataList( pos : CARDINAL);
  VAR
    str : ARRAY [0..40] OF CHAR;
BEGIN
  IF GetFromDataList( pos, str) AND NOT PosUtils.IsBlank( str) THEN
    M2Strings.Assign(str, NextFrame);
  ELSE
    NextFrame := MainMenuName; (* no such entry in frame's data list *)
  END;
END GetNextFrameFromDataList;



PROCEDURE GetAndShellDosCommand;
  (* Frame "ExecDosCommandxx" causes dos command execution.
    Executes the command at data list spot xx: xx is positive integer.
    Any occurrences of the string "\?\" in the command are first replaced
    by the PASS program directory, including trailing backslash.
    Sets NextFrame, and (via Shell()) saves it in mailbox.
  *)
  VAR
    listSpot : CARDINAL;
    commandLine : ARRAY [0..100] OF CHAR;

BEGIN
  NextFrame := MainMenuName;
  IF StrConv.StrToCardinal( thisFrame, 0, listSpot) AND
     GetFromDataList( listSpot, commandLine)
  THEN
    GetNextFrameFromDataList( listSpot+1);
    ShellWithDirReplacement( commandLine, "", FALSE);
  END;
END GetAndShellDosCommand;


PROCEDURE ChainToWithParams( nxtPgmName, params, frame : ARRAY OF CHAR);
  (* Set the next program and frame name *)
  (* This will cause the passcont batch file to run the specified program, then return to *)
  (* Passover to begin the screen sequencing at the specified frame. *)
  (* Note: This frame name can be one which is not in the display file; *)
  (* in this case, Passover will use this for internal flow control. *)
  (* For clarity and to prevent accidental name conflict, such fake frame *)
  (* names should begin with an asterisk. *)
    VAR
      command : ARRAY [0..200] OF CHAR; (*** arbitrary length *)
BEGIN
  TimeToQuit := TRUE;
  IF frame[0] # 0C THEN
    M2Strings.Assign( frame, NextFrame);
  END;
  StrEdit2.Concat4('\?\', nxtPgmName, '.EXE ', params, command);
  IF NOT restartFlag THEN
    StrEdit.Append( command, " /RESTART");
  END;
  ShellWithDirReplacement( command, " %1 %2 %3 %4 %5 %6 %7 %8 %9", FALSE);
END ChainToWithParams;


PROCEDURE ChainTo( nxtPgmName, frame : ARRAY OF CHAR);
BEGIN
  ChainToWithParams(nxtPgmName, "", frame);
END ChainTo;


PROCEDURE ChainToForeign( nativePgm, foreignPrefix, frame : ARRAY OF CHAR);
  VAR
    foreignPgm : PassTypes.LongFileName;
BEGIN
  IF PosUtils.IsBlank(PassOptions.OPT.foreignFile) THEN
    ChainTo(nativePgm, frame);
  ELSE
    M2Strings.Concat( foreignPrefix, PassOptions.OPT.foreignFile, foreignPgm);
    ChainTo(foreignPgm, frame);
  END;
END ChainToForeign;


PROCEDURE FileExistsInPassDbfs( name : ARRAY OF CHAR ) : BOOLEAN;
  VAR
    filename : PassTypes.LongFileName;
BEGIN
  M2Strings.Concat( dbfPath, name, filename);
  RETURN FileIO.FileExists( filename);
END FileExistsInPassDbfs;

PROCEDURE BackupDbfs();
  (* to DBFSBAK.ZIP. Previous backup file is renamed to YYMMDDaa.ZIP, where
     YYMMDD is the file's date and aa is its time (AA-ZZ, in 2.13-minute intervals)
   *)
  VAR
    handle : CARDINAL;
    dateTime : (* from Environ2 *)
      RECORD
        CASE CARDINAL OF
          0 : long : LONGINT;    |
          1 : time : CARDINAL; (* bits hhhh hmmm mmms ssss where seconds are in 2-sec increments *)
              date : CARDINAL; (* bits yyyy yyym mmmd dddd where year is relative to 1980 *)
                               (*      8421 8421 8421 8421 *)
        END; (* case *)
      END; (* record  *)
    oldFileName, newFileName : PassTypes.LongFileName;
    azNum : CARDINAL;
  CONST
    YearDiv = 200H;
    MonthDiv = 20H;
    BaseYear = 1980;
    MaxTime = 23*800H + 59*20H + 29;
    BaseAZ = 26; (* base of the AZ time value *)
    MaxAZ = BaseAZ*BaseAZ-1; (* max 2-digit number, base A-Z *)
    TimeDivisor = MaxTime DIV MaxAZ + 1;

  PROCEDURE Str2( n : CARDINAL);
    VAR
      str : ARRAY [0..1] OF CHAR;
  BEGIN
    StrEdit2.CardinalToZeroStr( n, 2, str);
    StrEdit.Append( newFileName, str);
  END Str2;

  PROCEDURE StrAZ( n : CARDINAL);
    VAR
      ch : ARRAY [0..0] OF CHAR;
  BEGIN
    ch[0] := CHR(n + ORD("A"));
    StrEdit.Append( newFileName, ch);
  END StrAZ;

BEGIN  (* proc BackupDbfs *)
  IF DbfsBakExists() THEN
    newFileName := "";
    M2Strings.Concat( dbfPath, DbfsBackupFilename, oldFileName);
    ErrChk(FileModes.OpenWithMode(handle, oldFileName, FileModes.ReadAccess + FileModes.ShareRW),
           "Can't open ", oldFileName);
    WITH dateTime DO
      long := Environ2.LongFileTime(handle);
      CloseFile(handle, oldFileName);
      Str2((date DIV YearDiv + BaseYear) MOD 100); (* YY *)
      Str2((date MOD YearDiv) DIV MonthDiv);       (* MM *)
      Str2( date MOD MonthDiv);                    (* DD *)
      azNum := time DIV TimeDivisor;
    END;
    StrAZ( azNum DIV BaseAZ);
    StrAZ( azNum MOD BaseAZ);
    StrEdit2.Concat4(dbfPath, newFileName, ".ZIP", "", newFileName);
    IF NOT (StringIO.NoError = Drectory.RenameFile( oldFileName, newFileName)) THEN
      ErrChk(Drectory.DeleteFile( oldFileName), "Can't rename or delete ", oldFileName);
    END;
  END; (* if *)
  ShellWithDirReplacement( "\?\PKZIP.EXE -xtemp*.dbf -a %passdbfs%\DBFSBAK %passdbfs%\*.dbf", "", TRUE);
END BackupDbfs;


PROCEDURE DbfsBakExists() : BOOLEAN;
BEGIN
   RETURN FileExistsInPassDbfs(DbfsBackupFilename);
END DbfsBakExists;


PROCEDURE DBUpdateErrExists() : BOOLEAN;
  (* This file is left by "PASSDBU makesub" if it doesn't complete normally *)
BEGIN
   RETURN FileExistsInPassDbfs("DBUPDATE.ERR");
END DBUpdateErrExists;


PROCEDURE ReadFrame( frameName  : ScrnTypes.AFrameName);
BEGIN
  DspFiles.ReadFrame( DspFiles.MainFrame^.FromFile, DspFiles.MainFrame,
                      frameName);
END ReadFrame;


PROCEDURE ChangeField( contents, fieldName : ARRAY OF CHAR);
BEGIN
  ControlUtils.ChangeField( DspFiles.MainFrame, contents, fieldName, TRUE);
END ChangeField;


PROCEDURE ChangeFieldForeground
          ( FieldName    : ARRAY OF CHAR;
            foreground   : Colors.AColor
          );
  VAR
    FieldPtr : ScrnTypes.InputFieldPtr;
    ImageRec : ScrnTypes.ImageElement;
BEGIN
  IF NOT ScrnUtl1.FindField( DspFiles.MainFrame, FieldName,
                             FieldPtr, ImageRec )
  THEN
    HALT;
  END;
  ImageRec.foreg := foreground;
  ScrnUtl1.PutFieldImageRec( ImageRec, DspFiles.MainFrame, ImageRec.field );
END ChangeFieldForeground;


PROCEDURE RunFrameWithExclusions( exclusions : ARRAY OF CHAR );
BEGIN
  Frames2.ExcludeMenuKeys( DspFiles.MainFrame, exclusions);
  Frames2.FrameSeqStartsHere( DspFiles.MainFrame, localNextFrame);
END RunFrameWithExclusions;


PROCEDURE ShowDisplayStatusWithMenu;
  VAR
    modeString : ARRAY [0..60] OF CHAR;
    exclusions : ARRAY [0..5] OF CHAR;
BEGIN
  IF PosUtils.IsBlank(PassOptions.OPT.foreignFile) THEN
    ReadFrame( "RecordingMenu");
  ELSE
    ReadFrame( "FornRecordMenu");
  END;
  IF DTConfig.Restore() AND (DTConfig.COI.AnalysisMode # DTConfig.ReadData) THEN
    IF DTConfig.COI.Testing THEN
      modeString := "Ready to TEST ";
    ELSE
      modeString := "Ready for ";
    END;
    IF DTConfig.COI.AnalysisMode = DTConfig.Digitization THEN
      StrEdit.Append(modeString, "digitization of group ");
      ChangeField( "ออ", "DISPARROW");
      exclusions := "A";
    ELSIF DTConfig.COI.AnalysisMode = DTConfig.Analysis THEN
      StrEdit.Append(modeString, "reanalysis of group ");
      ChangeField( "ออ", "ANALARROW");
      exclusions := "D";
    ELSE
      exclusions := "AD";
      modeString := "Error in setup of group ";
    END;
    StrEdit.Append( modeString, DTConfig.COI.GroupName);
    ChangeField( modeString, "DISPSTATUS");
    ChangeFieldForeground( "DISPSTATUS", Colors.Red);
  ELSE
    exclusions := "AD";
  END; (* if DTConfig.Restore *)
  (* prevent excluded user from digitizing. *)
  IF PosUtils.Present("digitization", PassBegEnd.register1) OR registerAnalysisOnly
	THEN
    StrEdit.Append( exclusions, "D");
  END;
  RunFrameWithExclusions( exclusions);
END ShowDisplayStatusWithMenu;

PROCEDURE ShowDictToolsMenu;
  VAR
    exclusions : ARRAY [0..4] OF CHAR;
BEGIN
  IF PassOptions.OPT.userAuthorizeLevel = PassOptions.Danger THEN
    exclusions := "";
  ELSE
    exclusions := "EUKG";
  END;
  ReadFrame( "DictToolsMenu");
  ChangeField( dbfPath, "DICTPATH");
  RunFrameWithExclusions( exclusions);
END ShowDictToolsMenu;


PROCEDURE CallDigs( whichMode : PDSMode.DigsModeType; frameAfter : ARRAY OF CHAR);
BEGIN
  PDSMode.digsMode := whichMode;
  PDSMode.SaveDigsMode;
  ChainTo( "RUNDIGS", frameAfter);
END CallDigs;


PROCEDURE TryDigiOrAnal
          ( nxtPgmName     : ARRAY OF CHAR;     (* pgm to call if ok. *)
            notSetupFrame  : ARRAY OF CHAR;    (* error frame if not setup *)
            modeNeeded     : DTConfig.AnalysisModeType (* mode required. *)
          );
  (* Used to call a module which requires that the channel table *)
  (* has been setup. *)
BEGIN
  IF DTConfig.Restore() AND (DTConfig.COI.AnalysisMode = modeNeeded) THEN
    ChainToForeign( nxtPgmName, "FORA", "*AfterDigiOrAnal");  (* FORA used with Anal, n/a if Digi *)
    RETURN
  END;
  M2Strings.Assign( notSetupFrame, localNextFrame);
END TryDigiOrAnal;

PROCEDURE RunSmoothAutoIfSMC;
  VAR
    params : ARRAY [0..511] OF CHAR;
  CONST
    Quote = '"';
BEGIN
  IF SmooPass.GetAutoCommandFilename(params) THEN
    M2Strings.Insert(Quote, params, 0);
    IF PassBegEnd.batchMode THEN
      StrEdit.Append(params, Quote);
    ELSE
      StrEdit.Append(params, '" /BATCH');
    END;
    ChainToWithParams( "SMOOTH2", params, "SmoothAuto");
  END;
END RunSmoothAutoIfSMC;


PROCEDURE SetGroupNameField() : BOOLEAN;
  (* Assumes that a frame has already been read, which contains a field
    named "GROUPNAME".
    If no group is now in use, fill in " (none) " and return false.
  *)
  VAR
    groupLabel  : ARRAY [0..60] OF CHAR;
    digiDate    : ARRAY [0..7]  OF CHAR;
    found : BOOLEAN;
BEGIN
  found := DTConfig.Restore();
  IF found THEN
    M2Strings.Assign( DTConfig.COI.SleepDateTime, digiDate); (**** truncates *)
    StrEdit2.Concat4( DTConfig.COI.GroupName, ": ", digiDate, ", ",
                    groupLabel);
    StrEdit.Append( groupLabel, DTConfig.COI.Comment1);
  ELSE
    groupLabel := "(none)";
  END;
  ChangeField( groupLabel,   "GROUPNAME");
  RETURN found;
END SetGroupNameField;


PROCEDURE RunSummarySetupMenu( summaryMode : PSUMode.SummaryModeEnum);
  (* Display currently selected group name, and the currently selected
    parameter record for PSUMode.mode. Permits user to change either one
    of these or (if both exist), go to do the summary.
  *)
  CONST
    NotUsable = "UBT";         (* choices which are excluded from menu. *)
    ExcludeWhenNoGroup = "UPT";
    Usable    = "";
    LongestExclusion = 3; (* longest # chars above. *)
  VAR
    exclusions  : ARRAY [0..LongestExclusion] OF CHAR;

  PROCEDURE SetParmField(
              parmOK : BOOLEAN;
              fieldName : ARRAY OF CHAR;
              parmName, comment : ARRAY OF CHAR);
    VAR
      parmRecLabel: ARRAY [0..60] OF CHAR;
  BEGIN
    IF parmOK THEN
      StrEdit2.Concat4( parmName, ": ", comment, "", parmRecLabel);
      exclusions := Usable;
    ELSE
      exclusions := NotUsable;
      parmRecLabel := "(none)";
    END;
    ChangeField( parmRecLabel, fieldName);
  END SetParmField;

  PROCEDURE SetVisualParmFieldAndGroup;
  BEGIN
    SetParmField( PDDParms.Restore(), "VISUALPARMNAME",
                  PDDParms.CYP.parmName, PDDParms.CYP.comment);
    IF NOT SetGroupNameField() THEN
      exclusions := ExcludeWhenNoGroup;
    END;
  END SetVisualParmFieldAndGroup;

  PROCEDURE SetCycTotParmField;
  BEGIN
    SetParmField( PCTParms.Restore(), "TOTALPARMNAME",
                  PCTParms.CTS.parmName, PCTParms.CTS.comment);
  END SetCycTotParmField;

BEGIN
  localNextFrame := "";
  PSUMode.mode := summaryMode;
  PSUMode.Save;
  CASE summaryMode OF
    | PSUMode.VisualScore :
        ReadFrame( "VisualSetupMenu");
        SetVisualParmFieldAndGroup;
    | PSUMode.CycleTotal  :
        (* we can't be here unless group & visual params are set. If that
          were to change, then we'd need to do more work with exclusions here.
        *)
        ReadFrame( "CycTotSetupMenu");
        SetVisualParmFieldAndGroup;
        SetCycTotParmField;
  END;
  NextFrame := thisFrame;  (* so we'll return to same menu after set param *)
  RunFrameWithExclusions( exclusions);
END RunSummarySetupMenu;


PROCEDURE RunAGroupMenu
          ( framename        : ScrnTypes.AFrameName;
            exclusions       : ARRAY OF CHAR
          );
BEGIN
  NextFrame := thisFrame;
  ReadFrame( framename);
  IF SetGroupNameField() THEN
    StrEdit.AssignStr("", exclusions);
  END;
  RunFrameWithExclusions( exclusions);
END RunAGroupMenu;


PROCEDURE BrowseAnal;
  CONST
    Margin = 3;
    Header1 = "";
    Header2 = "Channel  Subject     Signal      File path";
            (* 12345....1234567890..1234567890.. *)
    ChanWidth = 5;
    ChanBlank = "    ";
    SubjWidth = 10;
    SubjBlank = "  ";
    SigWidth = 10;
    SigBlank = "  ";
  VAR
    menuList : GenLists.GenList;
    chanCount : CARDINAL;
    chan : PassTypes.ChannelRange;
    chanArray : ARRAY PassTypes.ChannelCount OF PassTypes.ChannelRange;
    CHT  : DTChannels.ChannelTempInfoType;
    menuEntry : ARRAY [0..80] OF CHAR;
    result : CARDINAL;

  PROCEDURE Append2( VAR str1 : ARRAY OF CHAR; width1 : CARDINAL;
                     str2 : ARRAY OF CHAR );
  BEGIN
    StrEdit.LeftJustify( str1, width1);
    StrEdit.Append( menuEntry, str1);
    StrEdit.Append( menuEntry, str2);
  END Append2;

BEGIN (* procedure BrowseAnal; *)
  localNextFrame := "CallAnalBrowseMenu"; (* default: back to browse menu *)
  IF NOT DTChannels.Restore() THEN
    RETURN;
  END;
  GenLists.NewList( menuList);
  chanCount := 0;
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO     (* shorthand OCH *)
      IF OCH.inUse AND OCH.doAnalysis THEN
        INC(chanCount);
        chanArray[chanCount] := chan;
        DTChannels.GetChanTemp( chan, CHT);
        StrConv.CardinalToStr( chan, ChanWidth, menuEntry);
        StrEdit.Append( menuEntry, ChanBlank);
        Append2( CHT.subjectLabel, SubjWidth, SubjBlank);
        Append2( CHT.signalLabel, SigWidth, SigBlank);
        StrEdit.Append(menuEntry, CHT.analFileName);
        GenLists.ListInsert( menuEntry, GenLists.StrCode, menuList,
                             chanCount);
      END;
    END;
  END; (* for *)

  IF TextPick.ChooseFromPickList( DspFiles.MainFrame, AnalBrowsePickFrame,
                                  Margin, Header1, Header2, menuList, result)
  THEN
    DTChannels.GetChanTemp( chanArray[result], CHT);
    IF FileIO.FileExists( CHT.analFileName) THEN
      ShellWithDirReplacement( "\?\PASSDBU BROWDICT ", CHT.analFileName, FALSE);
    ELSE
      PassError.Beep;
      PassError.MessageBox2(  "Could not find specified analysis database ",
                              CHT.analFileName);
    END; (* if *)
    localNextFrame := "CallAnalBrowse"; (* stay with the pick list *)
  END;
  GenLists.DisposeList( menuList);
  DTChannels.DisposeChanTemp;
END BrowseAnal;


PROCEDURE CheckFrameNameForNextAction;
  (* may set localNextFrame  *)
  (* This proc decides, based on contents of localNextFrame, *)
  VAR
    dumbool : BOOLEAN;
    erstr : ARRAY [0..400] OF CHAR;
BEGIN
    (* Frame "CHAINTO_xxxxxxxx" causes module xxxxxxxx to be run *)
  IF FrameNameStartsWith( "CHAINTO_") THEN
    (* 'chainto_' suffix has now been deleted. *)
    GetNextFrameFromDataList(1);
    ChainTo( thisFrame, "");

    (* Frame "ExecDosCommandxx" causes dos command execution. *)
    (* Executes the command at data list spot xx: xx is positive integer. *)
  ELSIF FrameNameStartsWith( "ExecDosCommand") THEN
    GetAndShellDosCommand();

  ELSIF CompareFrameName("CallDOS") THEN
    NextFrame := MainMenuName;
    Shell("%COMSPEC%", FALSE);

  ELSIF CompareFrameName("SubOptionsMenu") THEN
    PassOptDialog.ChooseSubOptions;
  ELSIF CompareFrameName( CallDictToolsMenu) THEN
    ShowDictToolsMenu;
  ELSIF CompareFrameName( "CallBackupDbfs") THEN
    NextFrame := CallDictToolsMenu;
    BackupDbfs;
  ELSIF CompareFrameName( "CallDeleteNdxFiles") THEN
    NextFrame := CallDictToolsMenu;
    PassBegEnd.DeleteNdxFiles;

  ELSIF CompareFrameName( "*PreUpdateDict") THEN
    localNextFrame := "*UpdateDict";
    IF DbfsBakExists() AND DBUpdateErrExists() THEN
       PassError.MessageBox2(
       "Skipping step 2 of 4 (backup of PASS databases), because they were ",
       "backed up before the recent 'Update databases' command, which failed");
    ELSE
      NextFrame := localNextFrame;
      PassError.MessageBox2(
        "Dictionary and PASS databases will now be backed up. ",
        "(Automatic dictionary update, step 2 of 4)");
      BackupDbfs;
    END;
  ELSIF CompareFrameName( "*UpdateDict") THEN
    IF DbfsBakExists() THEN
      NextFrame := "*PostUpdateDict";
      PassError.MessageBox2(
        "PASS databases will now be updated. ",
        "(Automatic dictionary update, step 3 of 4)");
      ShellWithDirReplacement( "\?\PASSDBU makesub noback", "", TRUE);
    ELSE
      DeleteDictionary; (* so this procedure will try again next time. *)
      LogMsg1("Automatic database backup failed.");
      M2Strings.Concat(
        "Database backup was not successful, perhaps because of an error in PASS PLUS ",
        "installation. Please ensure that PKZIP.EXE is in Pass Plus program directory",
        erstr);
      PassBegEnd.SuddenStop( erstr);
    END; (* if *)
  ELSIF CompareFrameName( "*PostUpdateDict") THEN
    IF DBUpdateErrExists() THEN
      DeleteDictionary; (* so this procedure will try again next time. *)
      LogMsg1("Automatic database update failed.");
      StrEdit2.Concat4(
        "Database update failed. Your identification and configuration databases (in ",
        dbfPath,
        ") may be damaged. If restarting PASS PLUS does not fix this problem, ",
        "try again after restoring from a backup copy of these databases",
        erstr);
      PassBegEnd.SuddenStop( erstr);
    END;
    PassError.MessageBox2(
      "Dictionary will now be recalled. ",
      "(Automatic dictionary update, step 4 of 4)");
    ChainTo("RUNDICB", MainMenuName);

  ELSIF CompareFrameName("BrowsePassLog") THEN
    DiagLog.MoreLog;
    DiagLog.Save;
    DiagLog.LessLog;
    dumbool := Browser.Browse( "PASS.LOG", "BrowsePassLogHelp",
                               Browser.NeedEnd);
    localNextFrame:= MainMenuName;

  ELSIF CompareFrameName("PreRecordMenu") THEN
    ShowDisplayStatusWithMenu;

  ELSIF CompareFrameName("CallDigSetup") THEN
    CallDigs( PDSMode.SetupDigi, "*AfterSetup");
  ELSIF CompareFrameName("CallAnalSetup") THEN
    CallDigs( PDSMode.SetupAnal, "*AfterSetup");

  ELSIF CompareFrameName("CallFornSetup") THEN
    CallDigs( PDSMode.SetupForn, "*AfterSetup");

    (* After PassDigs for Digi or anal, we will be sent here: *)

  ELSIF CompareFrameName("*AfterSetup") THEN
    IF PassOptions.OPT.userAuthorizeLevel # PassOptions.Maintenance THEN
      PassOptions.SetAuthLevelNormal;
    END;
    localNextFrame:= "PreRecordMenu";

  ELSIF CompareFrameName("CallDigitization") THEN
    ;(* TryDigiOrAnal( "RUNDIGI", "DigitizeNotSetUp", DTConfig.Digitization ); *)

  ELSIF CompareFrameName("CallAnalysis") THEN
    TryDigiOrAnal( "RUNANAL", "AnalyzeNotSetUp", DTConfig.Analysis );

  (* After RUNANAL or RUNDIGI, we will be sent here. *)
  ELSIF CompareFrameName("*AfterDigiOrAnal") THEN
    IF DTConfig.Restore() AND (DTConfig.COI.AnalysisMode = DTConfig.ReadData)
    THEN
      (* If setup is now set to ReadData, that means that a real run was
        completed (Use, not Test), so we now do an automatic smooth convert.
      *)
      ChainTo("RUNSMOC", "PreRecordMenu");
    ELSE
      (* otherwise it either failed or was just Test. *)
      localNextFrame:= "PreRecordMenu";
    END;

  ELSIF CompareFrameName("Oscilloscope") THEN
    localNextFrame:= "PreRecordMenu";
  ELSIF CompareFrameName("Smooth") AND NOT registerAnalysisOnly THEN
    ChainTo( "SMOOTH2", MainMenuName);

  ELSIF CompareFrameName("SmoothAuto") AND NOT registerAnalysisOnly THEN
    ChainTo( "RUNSMOOS", "*AfterSmoothSetup"); (* get auto smooth params *)
  (* After PassSmoSetup runs, we will be sent here: *)
  ELSIF CompareFrameName("*AfterSmoothSetup") THEN
    (* Are we to run genv to set up the group, channel, and var info? *)
    (* Or is it time to actually start smooth with the current specs? *)
    (* If neither, then it will be back to the main menu. *)
    IF PGVMode.genVMode = PGVMode.SetSmoothVars THEN
      CallDigs( PDSMode.SetupGenV, "SmoothAuto" );
    ELSE
      RunSmoothAutoIfSMC;
    END;
    (* else returns to main menu *)

  ELSIF CompareFrameName("CallVisualSetup") THEN
    RunSummarySetupMenu( PSUMode.VisualScore);
  ELSIF CompareFrameName("CallCycTotSetup") THEN
    RunSummarySetupMenu( PSUMode.CycleTotal);
  ELSIF CompareFrameName("CallVisualScoring") THEN
    ChainToForeign("RUNDISP", "FORD", "")

  ELSIF CompareFrameName("CallBrowseTots") THEN
    localNextFrame := "CallCycTotSetup";
    ShellWithDirReplacement( "\?\PASSDBU BROWDICT ", PCTParms.CTS.outputFileName, FALSE);

  ELSIF CompareFrameName("CallChangeGroup") THEN
    IF PGVMode.genVMode # PGVMode.SetupDisp THEN
      PGVMode.genVMode := PGVMode.SetupDisp;
      PGVMode.SaveGenVMode;
    END;
    CallDigs( PDSMode.SetupGenV, "");
  ELSIF CompareFrameName("CallSummParms") THEN
    ChainTo( "RUNSUMP", "");

  ELSIF CompareFrameName("CallCalibMenu") THEN
    RunAGroupMenu("CalibMenu", "CRP");
  ELSIF CompareFrameName("CallCalibCreate") THEN
    (* COI and NextFrame will have been set in RunCalibMenu. *)
    ShellWithDirReplacement( "\?\PASSDBU CAL ", DTConfig.COI.GroupName, FALSE);
  ELSIF CompareFrameName("CallCalibRead") THEN
    PassCalFiles.Read;
    localNextFrame := "CallCalibMenu";
  ELSIF CompareFrameName("CallCalibPrint") THEN
    PassCalFiles.Print;
    localNextFrame := "CallCalibMenu";

  ELSIF CompareFrameName("CallSMDToolsMenu") THEN
    RunAGroupMenu("SMDToolsMenu", "C");

  ELSIF CompareFrameName("CallAnalBrowseMenu") THEN
    RunAGroupMenu("AnalBrowseMenu", "B");
  ELSIF CompareFrameName("CallAnalBrowse") THEN
    BrowseAnal;

  ELSIF CompareFrameName("CallAboutPASS") THEN
    PassRegister.Display;
  ELSIF CompareFrameName("CallQuit") THEN
    DeletePassContBat; (* so that pgm won't restart immediately! *)
    TimeToQuit := TRUE;
  END;
END CheckFrameNameForNextAction;

PROCEDURE Top;
BEGIN
  OvlTermProc.Init( staticMem, 5, 5, 5);
  EnvironUtils.ReadEnvironment( DBFEnviron, dbfPath);
  Environ2.NormalizePath( dbfPath);
  M2Strings.Concat( dbfPath, DictionaryName, workingDictFilename);
  testFlag := OsInterface.CheckCommandLine( "/TEST");
  restartFlag := OsInterface.CheckCommandLine( "/RESTART");
  registerAnalysisOnly := PosUtils.Present("analysis only", PassBegEnd.register1);
  DiagLog.MoreLog;
  DiagLog.Msg2EOL("PASSDBFS= ", dbfPath);
  DiagLog.LessLog;
  InitializePass;        (* sets NextFrame. *)
  CheckForNewDict;
  localNextFrame := NextFrame; (* saved from prev Passover call. *)
  TimeToQuit := FALSE;
  REPEAT
    thisFrame := localNextFrame;
    (* Mindlessly follow the display file as long as possible: *)
    ControlUtils.FrameSeqReturn( DspFiles.MainFrame, thisFrame);
    (* thisFrame not found in the display file, so need to apply smarts: *)
    localNextFrame := MainMenuName;        (* default for next frame. *)
    CheckFrameNameForNextAction;         (* may change localNextFrame. *)
    (* we'll either go on w/disp file, or quit pass (perhaps continuing via PASSCONT.BAT) *)
  UNTIL TimeToQuit;
END Top;

END  PassOver.
(* CRC = 31874;108 08 07 22 28 00 *)
