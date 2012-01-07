IMPLEMENTATION MODULE PassBegEnd;
(*
Copyright (c) Delta Software, 1990-2008. All rights reserved.
System:     Pass Plus
Last Edit:  August 7, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Routines used at beginning and end of Pass top level (EXE) programs:
  namely Pass.EXE itself, and the standalone versions of various Pass
  overlays.
  Diagnostic command line switches (described in body):
    /NOXMS
    /XMSMAX nnnn  (default 4096).
    /XMSCACHEBLOCKS nnnn (default 288)
    /LEAK
    /MEMCHECK [nnnnn [/MEMDELAY nnnnn]]  (default 1,0)
    /MEMSTAT
    /EULER
    /LOG
    /IGNOREFILES
    /TYPEDELAY n (0..3) 0 is 250 ms, 3 is 1000 ms; default 3
    /TYPERATE n (0..31) 0 is 30 cps, 31 is 2 cps; default 8

Revision History:
  November 26, 1990 - mbc.  Created.  Code from RunDigs.
  November 27, 1990 - mbc.  Code added from Pass.
  November 29, 1990 - name changed from Standalone to PassBegEnd.
    Initialization routines consolidated; terminate on init error.
  March 14, 1991 - default meminterval to 1.
  March 18, 1991 - SetAuthLevelNormal at start.
  March 29, 1991 - close mailbox at end of run to keep leak check simple.
  April 2, 1991 - mbc.  Fix bug where mailbox wasn't being opened before
    PassOptions initialization, causing printer type to revert to default.
  April 5, 1991 - remove call to PassOptions.SetAuthLevelNormal; don't
    want this to be in the base.
  April 9, 1991 - open dsp file and mailbox as RO shared and RW not shared.
  May 10, 1992 - import Break2 and disable breaks.
  November 21, 1992 - remove Mirror check at beginning (Mirror not used now.)
  December 9, 1992 - check for switch /MEMSTAT (add proc MsgLong).
  December 26, 1992 - bring in the imports that are needed in every PASS
    top level program: InitLogitech, DebugPMD, Handles, KeyProcess.
    Break2.DisableBreak no longer needed or exported.
  March 8, 1993 - new switch EMSMAX
  November 10-11, 1993 - add CheckForPirate, and new switch EULER to disable.
    Add version to DEF; init here. Change to init version in module PassRegister.
  July 19, 1994 - update pirate date from 1/95 to 10/95.
  February 7, 1995 - update pirate date to 8/96. Make /EULER hard to find
    in executable. Increase default EMS from 2048K to 8192K
  February 16, 1995 - add PassInitProc, to log overlay name and time whenever
    a significant overlay is started, and to save the log file when it is
    ended.
  April 17, 1996 - update pirate date to 1/98. Specify PASS.DSP path
    explicitly, b/c FindFile no longer looks in program directory.
    Decrease default EMS from 8192 to 4096 (still not confident in this.)
  July 28, 1996 - new mailbox switch "PassIsRunning"; turn it off during
    normal termination. During startup, if it wasn't turned off, delete
    index files and re-initialize mailbox. Also delete ndx files if
    mailbox doesn't exist (maybe user deleted it after error).
  November 30, 1996 - switch /IGNOREFILES. Update pirate date to 1/99.
  March 7, 1997 - skip pirate check in proc CheckForPirate.
  August 12-13, 1997 - Export new proc BackupMailbox.
    On startup, when the mailbox is missing or bad, also try backup file (which
    will be created in passover). Open log file before mailbox, so we can log
    mailbox problems.
    Comment out proc InitPirateCheck and the call to it, since no longer used.
  September 10, 1997 - when use backup mailbox, make copy so it won't be
    lost if there's another crash. The disadvantage with this is that if
    it is corrupted already, we'll keep crashing. The advantage is that
    if the crash is not due to mailbox corruption, then less is lost.
  January 24, 1999 - don't import TimeDate or Random now that no piracy check.
  July 16, 1999 - delete PASSCONT.BAT to avoid endless loop if program crashes
    on startup.
  July 22, 1999 - export new OpenScreenFile, SuddenStop.
    Screen file is now Pass2.DSP. (Pass.DSP only used for registration).
  August 7, 1999 - SuddenStop should stop with Warning (no PMD) rather than Normal,
    which results in a double OsInterface.Cleanup, which produces a PMD.
  March 20, 2000 - remove "." from error msgs.
  September 2-19, 2007 - correct ancient misnomer and change units from pages to KB:
    rename EMS.RequiredPages to EMS.MaxKBAllowed
    Change switch names from EMS to XMS.
    Add switch /XMSDefaultCacheBlocks.
    Open log file before screen file.
    Start log file off until switch is checked.
  October 5, 2007 - change XMSDefaultCacheBlocks to 288.
  November 13, 2007 - update comment to reflect most recent change.
  July 9, 2008 - eliminating overlays to bypass apparent Windows security issues.
    **** TENTATIVE, may re-introduce danger of batch file looping ****
    *** Former overlays (e.g. RUNDIGS.EXE) are now run from passcont.bat,
    *** so do not delete passcont.bat on startup.
    Include in CommonInit, the following:
      CheckSwitches;
      PassRegister.Init;
      PassOptions.OptionsFromMailBox;
    Call BackupMailboxSub during shutdown.
  July 10, 2008 During CommonInit, call Restore for PGVMode, PSUMode, PDSMode
    (with overlays, one could be sure that these happened during module init,
    but now module init may precede the opening of the Mailbox.)
  July 25, 2008 - fix old bug: if backup mailbox was also bad, don't keep using it ad-infinitum.
  July 29, 2008 - support /TYPEDELAY and /TYPERATE, and default to 1 sec delay and 15 Hz rate (3,8)
  July 31, 2008 - export DeleteNdxFiles, new DontRequirePassDbfs
    In CommonInit, log all command line parameters (was in PassOver.MOD)
    **** TENTATIVE: remove PassInitProc
  August 2, 2008 - DiagLog2 is now part of DiagLog.
  August 7, 2008 - tweak log msg.

*)
(* the following IMPORTS are not necessarily referenced but should stay in *)
IMPORT InitLogitech;
IMPORT DebugPMD;
IMPORT Handles;
IMPORT KeyProcess;
IMPORT Break2;
IMPORT Typematic;

(* IMPORT Random, TimeDate; *)
IMPORT DiagStorage, DspFiles, MailBox, MemCheck, OsInterface, ScrnTypes,
       ScrnUtl2, PassEMS, RTSMain, FileModes, StrConv, StringIO, EMS,
       StrEdit, DiagLog, PosUtils, Environ2, ErrorCode, VStorage,
       FileCount, EnvironUtils, Drectory, FileIO, M2Strings;
IMPORT PassTypes, PassError, PassRegister, PassOptions;
IMPORT PGVMode, PSUMode, PDSMode;

VAR
  ScreenFile: ScrnTypes.DisplayFile;
  forceHonest : BOOLEAN;
  pirateThreshold : CARDINAL;          (* 0 means no problem, 100 is fatal. *)
  logSwitch : BOOLEAN;
  ignoreFilesSwitch : BOOLEAN;
  requirePassDbfs : BOOLEAN;

CONST
  MailboxFilename   = "PASSINP.DAT";
  MailboxBackupName = "PASSINP.BAK";
  PassIsRunningSwitchName = "PassIsRunning";
  XMSDefaultCacheBlocks = 288;
  EMSDefaultKB = 4096;
  EMSMinimumBytes = 200L * 1024L;
  EMSMinMsg = "You need 200 KB of contiguous free XMS memory";
  MinFileCount = 60;
  FileCountMsg = "Your CONFIG.SYS must specify FILES=60 or higher";

  (*
  YearDanger = 99;
  MonthDanger= 1;
  DayDanger  = 26;

  c1 = ORD("/");
  c2 = ORD("E");
  c3 = ORD("U");
  c4 = ORD("L");
  c5 = ORD("E");
  c6 = ORD("R");
  (* Arbitrary constants which disguise "/EULER" in the executable files: *)
  xN1 = 10500;
  xN2 = 6986;
  xN3 = 32079;
  xN4 = 7891;
  xN5 = 52324;
  xN6 = 185;


PROCEDURE CombineAll( VAR str : ARRAY OF CHAR);
  (* Returns, in str, the string "/EULER" *)

  PROCEDURE Combine( n1, n2 : CARDINAL);
    VAR
      ch : CHAR;
  BEGIN
    ch := CHR(n1-n2);
    StrEdit.Append( str, ch);
  END Combine;

BEGIN
  str[0] := 0C;
  Combine( c1 + xN1, xN1);
  Combine( c2 + xN2, xN2);
  Combine( c3 + xN3, xN3);
  Combine( c4 + xN4, xN4);
  Combine( c5 + xN5, xN5);
  Combine( c6 + xN6, xN6);
END CombineAll;
*)


PROCEDURE CheckMemCheck;
  (* If command line option "/MEMCHECK [meminterval [/DELAY memdelay]]" *)
  (* is present, enable automatic checking of allocation and *)
  (* deallocation of dos memory.  The first "memdelay" (de)allocations *)
  (* will not be checked; thereafter, every "meminterval" ones will *)
  (* be checked. *)
  VAR
    memdelay, meminterval : CARDINAL;
BEGIN (* procedure CheckMemCheck *)
  IF OsInterface.CheckCommandLineNum( "/MEMCHECK", meminterval) THEN
    IF NOT OsInterface.CheckCommandLineNum( "/MEMDELAY", memdelay) THEN
      memdelay := 0;
    END; (* if NOT *)
    IF meminterval = 0 THEN
      meminterval := 1;
    END; (* if meminterval *)
    MemCheck.AutoMemCheck( memdelay, meminterval);
  END; (* if CheckCommandLineNum *)
END CheckMemCheck; (* procedure *)


PROCEDURE MsgLong( str : ARRAY OF CHAR; lint : LONGINT);
  (* used by VStorage (via procs in InitLogitech) and EMS to output *)
  (* memory stats if /MEMSTAT switch is on. *)
  CONST
    LongLength = 11;         (* with possible minus sign *)
  VAR
    lintStr : ARRAY [0..LongLength] OF CHAR;
BEGIN (* procedure MsgLong *)
  StringIO.WriteStr( StringIO.outp, str);
  StrConv.LongIntegerToStr( lint, LongLength, lintStr);
  StringIO.WriteEol( StringIO.outp, lintStr);
END MsgLong; (* procedure *)


PROCEDURE SuddenStop( msg : ARRAY OF CHAR);
BEGIN
  PassError.MessageBox1(msg);
  OsInterface.ScreenCleanup( msg);
  ErrorCode.SetErrorCode( 1);
  RTSMain.Terminate( RTSMain.Warning); (* no PMD but won't go through normal shutdown. *)
END SuddenStop;


PROCEDURE CheckSwitches;
  (* Detect and take action on permitted command line switches *)
  VAR
    emsMax : CARDINAL;       (* maximum KB of EMS to grab. *)
    xmsCacheBlocks : CARDINAL;
    typedelay, typerate : CARDINAL;
    dummy : BOOLEAN;
BEGIN (* procedure CheckSwitches *)
  typedelay := 3; (* 1000 msec *)
  typerate := 8;  (* 15 Hz *)
  dummy := OsInterface.CheckCommandLineNum( "/TYPEDELAY", typedelay);
  dummy := OsInterface.CheckCommandLineNum( "/TYPERATE", typerate);
  RTSMain.InstallTermProc(Typematic.Reset);
  Typematic.Set(typedelay,typerate);

  (* Command line switches can disable EMS use for entire program, *)
  (* or limit the amount used by the program: *)
  (* /NOXMS forces /XMSMAX 0; otherwise, /XMSMAX nnnn specifies the *)
  (* number of KB of XMS allowed to be used. Truncates to 16KB units. *)
  IF OsInterface.CheckCommandLine("/NOXMS") THEN
    emsMax := 0;
  ELSIF NOT OsInterface.CheckCommandLineNum( "/XMSMAX", emsMax) THEN
    emsMax := EMSDefaultKB;
  END;
  IF NOT OsInterface.CheckCommandLineNum( "/XMSCACHEBLOCKS", xmsCacheBlocks) THEN
    xmsCacheBlocks := XMSDefaultCacheBlocks;
  END;
  IF emsMax = 0 THEN
    PassEMS.SetEMS( FALSE);
  ELSE
    PassEMS.SetEMS( TRUE);
    EMS.MaxKBAllowed := emsMax;
    EMS.MaxCacheBlocks := xmsCacheBlocks;
    IF VStorage.AvailMem() < EMSMinimumBytes THEN
      SuddenStop( EMSMinMsg);
    END;
  END;

  IF OsInterface.CheckCommandLine("/LEAK") THEN    (***** FOR DEBUGGING *)
    DiagStorage.InitDiag;
    DiagStorage.StartLog;
  END;

  IF OsInterface.CheckCommandLine("/MEMSTAT") THEN
    InitLogitech.LongMessage := MsgLong;
  END;

  logSwitch := OsInterface.CheckCommandLine("/LOG");
  ignoreFilesSwitch := OsInterface.CheckCommandLine("/IGNOREFILES");

  CheckMemCheck;
END CheckSwitches; (* procedure *)

(*
PROCEDURE InitPirateCheck;
  (* Starting with a threshold of 0 (i.e. safe) on or before the specified
    date, begin to increase the threshold, until, after the specified
    number of years (approximately), the threshold is up to the (totally
    unsafe) level of 100.
    **** Assumes DOS internal date format, as used in Logitech library.
  *)
  CONST
    DangerDate = YearDanger * 512 + MonthDanger * 32 + DayDanger;
    BorderLineYears = 1;
    Divisor = BorderLineYears * 512 DIV 100;
  VAR
    timeDate : TimeDate.Time;
    checkstr : ARRAY [0..6] OF CHAR;
BEGIN
  CombineAll( checkstr);
  forceHonest := OsInterface.CheckCommandLine(checkstr);
  IF NOT forceHonest THEN
    TimeDate.GetTime( timeDate);
    IF timeDate.day < DangerDate THEN
      forceHonest     := TRUE;
      pirateThreshold := 0;
    ELSE
      pirateThreshold := (timeDate.day - DangerDate) DIV Divisor;
    END;
  END; (* if NOT *)
END InitPirateCheck;
*)

(***********************************
PROCEDURE PassInitProc;
  (* each time a first-level overlay (other than PassOver) is loaded,
    make an entry in the log. When that overlay terminates,
    save the log.
  *)
  VAR
    ovlName : RTSMain.OverlayName;
BEGIN
  IF RTSMain.overlayList^.next = RTSMain.overlayList^.prev THEN
    ovlName := RTSMain.overlayList^.next^.overlayName;
    IF NOT PosUtils.EqualVal( ovlName, "PassOverlay") THEN
      DiagLog.MoreLog;
      DiagLog.MsgTimeEOL(ovlName);
      DiagLog.Save;
      DiagLog.LessLog;
      RTSMain.InstallTermProc( DiagLog.Save);
    END;
  END;
END PassInitProc;
**********************************)


PROCEDURE DeleteFile( filename : ARRAY OF CHAR);
  VAR
    erms : StringIO.ErrorMessage;
BEGIN
  erms := Drectory.DeleteFile( filename);
END DeleteFile;


PROCEDURE DeleteNdxFiles;
  VAR
    dbfPath  : PassTypes.LongFileName;
    filename : PassTypes.LongFileName;
    fileInfo : Drectory.FileInfoRec;
BEGIN
  EnvironUtils.ReadEnvironment( "PASSDBFS", dbfPath);
  IF PosUtils.IsBlank(dbfPath) THEN
    IF requirePassDbfs THEN
      SuddenStop("Environment variable PASSDBFS is not defined.");
    ELSE
      RETURN;
    END;
  END;
  Environ2.NormalizePath( dbfPath);
  M2Strings.Concat(dbfPath, "*.NDX", filename);
  IF Drectory.FindFirstFile( filename, fileInfo) = StringIO.NoError THEN
    REPEAT
      M2Strings.Concat(dbfPath, fileInfo.name, filename);
      DeleteFile(filename);
    UNTIL Drectory.FindNextFile( fileInfo) # StringIO.NoError;
  END;
END DeleteNdxFiles;


PROCEDURE OpenMailbox;
BEGIN
  FileModes.SetMode( FileModes.RWAccess + FileModes.ShareNone);
  MailBox.Open( MailboxFilename);
  FileModes.RestoreMode;
END OpenMailbox;

PROCEDURE OpenScreenFile( shortName : ARRAY OF CHAR;
                          VAR dspFile : ScrnTypes.DisplayFile);
  (* Must be in same directory as EXE.  Halts pgm if unsuccessful. *)
  VAR
    fullName : PassTypes.LongFileName;
BEGIN
  Environ2.GetExePath( fullName);
  StrEdit.Append( fullName, shortName);
  FileModes.SetMode( FileModes.ReadAccess + FileModes.ShareRead);
  IF NOT DspFiles.OpenDisplayFile(dspFile, fullName) THEN
    StrEdit.Append(fullName, " is missing or corrupted");
    SuddenStop(fullName);
  END;
  FileModes.RestoreMode;
END OpenScreenFile;

PROCEDURE DontRequirePassDbfs;
  (* If this is called before CommonInit, then CommonInit won't fail
     if environment variable PassDbfs is not defined. It would be
     cleaner to add a param to CommonInit, but that would require
     modifying many source files.
   *)
BEGIN
  requirePassDbfs := FALSE;
END DontRequirePassDbfs;


PROCEDURE CommonInit;
  (* Initialization that is required by all PASS top-level programs. *)
  VAR
    mailboxBad, tryingBackup : BOOLEAN;
    progParams : ARRAY [0..200] OF CHAR;
BEGIN
  CheckSwitches;
  (**** DeleteFile("PASSCONT.BAT"); TENTATIVELY REMOVED - SEE REVISION NOTES July 9, 2008 *)
  IF NOT ignoreFilesSwitch AND (FileCount.FilesEquals() < MinFileCount) THEN
    SuddenStop(FileCountMsg);
  END;
  (* open screen file, log file, and mailbox. *)
  DiagLog.Init("PASS.LOG");
  IF NOT logSwitch THEN
    DiagLog.LessLog;
  END;
  EnvironUtils.GetProgParams( progParams);
  DiagLog.MoreLog;
  DiagLog.Msg2EOL("PARAMS= ", progParams);
  DiagLog.LessLog;
  OpenScreenFile( "PASS2.DSP", ScreenFile);
  mailboxBad := NOT FileIO.FileExists( MailboxFilename);
  tryingBackup := FALSE;
  LOOP
    IF mailboxBad THEN
      DeleteNdxFiles;
      PassError.LogNextMessage;
      IF Drectory.RenameFile( MailboxBackupName, MailboxFilename) =
         StringIO.NoError
      THEN
        tryingBackup := TRUE;
        BackupMailboxSub;
        PassError.MessageBox2(
          "Attempting to use automatic backup copy of configuration file, ",
          MailboxBackupName );
      ELSE
        PassError.MessageBox2( "Creating new empty configuration file, ",
          MailboxFilename );
      END;
    END; (* if *)
    OpenMailbox;
    mailboxBad := MailBox.SwitchIsOn( PassIsRunningSwitchName );
    IF mailboxBad THEN
      IF tryingBackup THEN
        DeleteFile(MailboxBackupName);
      ELSE
        PassError.LogNextMessage;
        PassError.MessageBox2(
          "Previous PASS ended abnormally. Deleting configuration file, ",
          MailboxFilename );
      END;
      MailBox.Close;
      DeleteFile( MailboxFilename);
    ELSE
      EXIT;
    END;
  END;
  MailBox.TurnSwitch( PassIsRunningSwitchName, TRUE);
(*  InitPirateCheck;*)
  PassRegister.Init;
  PassOptions.OptionsFromMailBox;
  PGVMode.RestoreGenVMode;
  PSUMode.Restore;
  PDSMode.RestoreDigsMode;
  (********* RTSMain.InstallInitProc( PassInitProc); ***************)
END CommonInit;


PROCEDURE BackupMailboxSub;
  (* internal proc; assumes mailbox is closed. *)
  VAR
    handle : CARDINAL;
    erms : StringIO.ErrorMessage;
BEGIN
  IF FileIO.OpenFile( handle, MailboxFilename) # StringIO.NoError THEN HALT END;
  erms := Drectory.CopyFile( handle, MailboxBackupName);
  erms := FileIO.CloseHandle( handle);
END BackupMailboxSub;



PROCEDURE BackupMailbox;
  (* Can be called before potentially crashable operation, so that
     when program is restarted, options will be recoverable.
    **** Assumes that we are still in the starting directory, which is
    ***  almost a valid assumption (see proc Shell in Passover.MOD; the
    ***  user can invalidate this with smooth command "DOS CD \" etc.)
  *)
BEGIN
  MailBox.TurnSwitch( PassIsRunningSwitchName, FALSE);
  MailBox.Close;
  BackupMailboxSub;
  OpenMailbox;
  MailBox.TurnSwitch( PassIsRunningSwitchName, TRUE);
END BackupMailbox;


PROCEDURE ShutDownAtEnd;
  (* Termination required by all PASS top-level programs. *)
  (* Call just before exiting. *)
  (* Note: installed termprocs will execute after this. *)
BEGIN (* procedure ShutDownAtEnd *)
  (* Note: it is not strictly necessary to close the following, but *)
  (* it helps, when tracing memory leaks, to have as much memory disposed *)
  (* of as possible. *)
  MailBox.TurnSwitch( PassIsRunningSwitchName, FALSE);
  MailBox.Close;
  BackupMailboxSub;  (* mailbox must already be closed *)
  DspFiles.CloseDisplayFile( ScreenFile );
  ScrnUtl2.CloseDisplayFrame( DspFiles.MainFrame );
  OsInterface.ScreenCleanup(
  "Thank you for using PASS. Please send your comments to Delta Software.");
END ShutDownAtEnd; (* procedure *)


PROCEDURE CheckForPirate() : BOOLEAN;
  (* If program is relatively new, always returns false. As program
    gets older, probability of returning true increases. Can be called
    repeatedly in program. The purpose of this pseudo-random behavior
    is to make it harder for pirate to trace the place in the program
    that is producing undesirable behavior.
  *)
BEGIN
  RETURN FALSE;
  (*
  RETURN NOT forceHonest AND (Random.RandomCard( 100) < pirateThreshold);
  *)
END CheckForPirate;

BEGIN
  logSwitch := FALSE;
  requirePassDbfs := TRUE;
END PassBegEnd. (* implementation module *)
(* CRC = 27787;108 08 07 22 27 18 *)
