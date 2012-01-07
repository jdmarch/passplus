(*$S+*) (* b/c of all the long strings being passed by value. *)
IMPLEMENTATION MODULE PassError;
(*
Copyright (c) Delta Software, 1988-1999. All rights reserved.
System:     PASS.
Last Edit:  July 9, 1999 10:03PM
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Error Handling routines.

Revision History:
  June 2, 1988 - first draft
  July 1, 1989 - Rep 1.5e change: Compass is now from VWindows.
  August 25-6, 1989 - add MemoryShortage, with fatal switch.
  January 23, 1990 - mbc.  AddFrameMsg, RemoveFrameMsg, AskYesNo from Messages.
    NOTE: AskYesNo remains in Messages as well for more general use.
  February 14, 1990 - mbc.  AskYesNo accepts ESC as being a "NO" response.
  September 10, 1990 - add MessageBox4, FatalError4.
  March 14, 1991 - change FatalError not to use MessageBox. Use FatalError1
    as ErrorManager.WARN.  Modify MemoryShortage to reflect this, also it
    should terminate Normal since error message has already been given.
  March 29, 1991 - AddFrameMsg change to match change in AddFrameToScreen.
  April 8, 1991 - remove filename param from AddFrameMsg,
    Compass param from AskYesNo.
  May 2-3, 1991 - add ShowDosError, PleaseWait, StopWaitingPlease from
    Messages. In PleaseWait, make save screen optional.
  December 12, 1992 - add warning noise to FatalError4.
    Add DisplayCountMsg, DisplayCount, Beep. Provide default row for PleaseWait.
    Add bool WaitSaved, and check it in MessageBox4.
  December 26, 1992 - change PleaseWait to use box, not straight line,
    and to ignore most of its arguments.
  December 27, 1992 - remove Add/RemoveFrameMsg. Qualify imports.
    Add RegisterGraphicsOff. Simplify PleaseWait, now it's PleaseWait1 and 2.
  April 2, 1993 - move KeyNumSets EmptySet and YorNorESC to interface.
  November 11, 1993 - add proc Corruption for use in stopping piracy.
  November 16, 1994 - initialize Critical.retryQueryProcVar.
  November 16, 1994 - add Beep to TextModeQueryProc.
  December 1, 1994 - use OvlTermProc instead of RTSMain. Necessary because
    this may be called from an initialization sub-overlay.
  December 13, 1994 - make completely functional in graphics mode
    Replace calls to SmartScreen and WindowPrims by VWindows.
    Remove most calls to TurnGraphicsOff.
  February 12, 1995 - rename TextModeQueryProc to CriticalQueryProc,
    and have it PauseKeyProcess so that it can be called from a KeyProcess
    or a non-keyprocess.
  February 14, 1995 - use PauseKeyProcess in all calls to MsgBox (except
    when no keystroke response is requested), because they also may be
    used from a non-keyprocess in case of error.
  February 15, 1995 - also set TypeAheadLegal false in the MsgBox calls.
    Consolidate this and PauseKeyProcess in new local proc AsynchMessageBox.
  February 16, 1995 - add proc LogNextMessage.
  February 17, 1995 - make ShowDosError include ": " before dos err string.
  April 12, 1996 - force stack check on in this module, b/c of the
    danger of overflow passing long strings by VALUE.
  May 6, 1996 - change "hit" to "press"
  May 8, 1996 - MemoryShortage: if /TEST, give PMD. If Aborting, go quietly.
  July 9, 1999 - MemorySHortage: terminate with Warning so pgm will return to
    DOS and restart with clean heap. Also fix bug that generated PMD inappropriately.

*)
IMPORT SYSTEM, ErrorCode, RTSMain;
IMPORT ErrorManager, M2Strings, StringIO, VWindows,
  Speaker, StrConv, BigSets, KbdInput, StrEdit;
IMPORT StrEdit2, Critical, OvlTermProc, KeyProcess, DiagLog, OsInterface;

CONST
  WaitLeft    = 1;
  WaitRight   = 80;
  WaitRows  = 1;         (* not including box *)
  CountBlanks = "      ";    (* fit a cardinal w/ leading space. *)
  CountStringLen = 6;        (* length(CountBlanks) *)

VAR
  ErrorString : ARRAY [0..255] OF CHAR;
  Aborting   : BOOLEAN;
  logNextMsg : BOOLEAN;
  TurnGraphicsOff : PROC;                     (* see RegisterGraphicsOff *)
  NullChar : CHAR;

  (* the following variables retain the info about the saved portion *)
  (* of the screen. This makes DisplayCountMsg not re-entrant until *)
  (* after StopWaitingPlease. *)
  WaitSaved : BOOLEAN;
  SaveWaitFirstrow : CARDINAL;
  CountRow, CountCol : CARDINAL; (* used in DisplayCountMsg, DisplayCount *)


PROCEDURE WriteAt( x, y : CARDINAL; VAR str : ARRAY OF CHAR);
BEGIN
  VWindows.DrawStr( x, y, SYSTEM.ADR(str), M2Strings.Length( str));
END WriteAt;


PROCEDURE Concat4Var( VAR s1, s2, s3, s4, dest : ARRAY OF CHAR);
  (**** Concat4Var should be in StrEdit2, but for now this may prevent
   ***  some stack overflow. Note that Append's 2nd param is by value,
   ***  so this is not perfect.
  *)
BEGIN
  M2Strings.Assign( s1, dest);
  StrEdit.Append( dest, s2);
  StrEdit.Append( dest, s3);
  StrEdit.Append( dest, s4);
END Concat4Var;


PROCEDURE FatalError1( s : ARRAY OF CHAR);
BEGIN
  FatalError4Var(s, NullChar, NullChar, NullChar);
END FatalError1;

PROCEDURE FatalError2( s1, s2 : ARRAY OF CHAR);
BEGIN
  FatalError4Var(s1, s2, NullChar, NullChar);
END FatalError2;

PROCEDURE FatalError3( s1, s2, s3 : ARRAY OF CHAR);
BEGIN
  FatalError4Var(s1, s2, s3, NullChar);
END FatalError3;

PROCEDURE FatalError4( s1, s2, s3, s4 : ARRAY OF CHAR);
BEGIN
  FatalError4Var(s1, s2, s3, s4);
END FatalError4;


PROCEDURE FatalError4Var( VAR s1, s2, s3, s4 : ARRAY OF CHAR);
  CONST
    (* Write this message on rows 17-20; PMD message on 21-22; DOS prompt 25 *)
    ROW = 17;
  VAR
    i : CARDINAL;
BEGIN
  IF NOT Aborting THEN
    Speaker.TimedNoise( 2000, 60);
    FOR i := 1 TO 3 DO
      Speaker.TimedNoise( 100, 40);
    END;
    Aborting := TRUE;
    TurnGraphicsOff;
    Concat4Var( s1, s2, s3, s4, ErrorString);
    VWindows.ClearPart( 1, ROW, VWindows.EndCol(), VWindows.EndRow());
    VWindows.GotoXY( 1, ROW);
    StringIO.WriteEol( StringIO.ErrorOutp,
        "***** PROGRAM ABORTED *****");
    StringIO.WriteEol( StringIO.ErrorOutp, ErrorString);
  END;
  (* The following generates pmd and a dos error code of 1: *)
  RTSMain.Terminate( RTSMain.Stopped);
END FatalError4Var;


PROCEDURE LogNextMessage;
  (* If a log file is open, copy the next message to it. *)
  (* Implementation:
      applies to MessageBox, ShowDosError, AskYesNo, MemoryShortage.
  *)
BEGIN
  logNextMsg := TRUE;
END LogNextMessage;


PROCEDURE LogThisMsg( VAR str : ARRAY OF CHAR);
BEGIN
  IF logNextMsg THEN
    DiagLog.MoreLog;
    DiagLog.MsgEOL( str);
    DiagLog.LessLog;
    logNextMsg := FALSE;
  END;
END LogThisMsg;


(* Note: all the message routines below except AskYesNo will append *)
(* a period and a HitAnyKey message to the user's messages. *)

PROCEDURE MessageBox1( s : ARRAY OF CHAR);
BEGIN
  MessageBox4Var(s, NullChar, NullChar, NullChar);
END MessageBox1;

PROCEDURE MessageBox2( s1, s2 : ARRAY OF CHAR);
BEGIN
  MessageBox4Var(s1, s2, NullChar, NullChar);
END MessageBox2;

PROCEDURE MessageBox3( s1, s2, s3 : ARRAY OF CHAR);
BEGIN
  MessageBox4Var(s1, s2, s3, NullChar);
END MessageBox3;


PROCEDURE AsynchMessageBox
          ( VAR str : ARRAY OF CHAR;
            VAR keyNumSet : KbdInput.KeyNumSet;
            VAR keyhit : CARDINAL
          );
  (* used for messages that are (in some sense) aynchronous, that is
    they pop up from deep within a process, even possibly not the
    key process.
  *)
  VAR
    saveTypeAhead : BOOLEAN;
BEGIN
  KeyProcess.PauseKeyProcess;
  saveTypeAhead := KbdInput.TypeAheadLegal;
  KbdInput.TypeAheadLegal := FALSE;
  VWindows.MsgBox( str, keyNumSet, keyhit);
  KbdInput.TypeAheadLegal := saveTypeAhead;
  KeyProcess.ResumeKeyProcess;
END AsynchMessageBox;


PROCEDURE MessageBox4( s1, s2, s3, s4 : ARRAY OF CHAR);
BEGIN
  MessageBox4Var(s1, s2, s3, s4);
END MessageBox4;


PROCEDURE MessageBox4Var( VAR s1, s2, s3, s4 : ARRAY OF CHAR);
  VAR
    keyhit : CARDINAL;
BEGIN
  IF WaitSaved THEN
    StopWaitingPlease;
  END;
  Concat4Var( s1, s2, s3, s4, ErrorString);
  LogThisMsg( ErrorString);
  StrEdit.Append( ErrorString, ". Press any key to continue.");
  AsynchMessageBox( ErrorString, KbdInput.AnyKeyNum, keyhit);
END MessageBox4Var;


PROCEDURE MemoryShortage( s : ARRAY OF CHAR; fatal : BOOLEAN);
  (* Gives message. May return if not fatal, depending on user response. *)
  (* If fails (fatal or user says to stop) will terminate "warning", *)
  (* so that pgm will return to DOS and restart with clean slate. *)
  (* But does set DOS error code in case batch file is checking for failure.*)
BEGIN
  IF NOT Aborting THEN
    MessageBox3( "Not enough memory available for ", s, "");
    IF NOT fatal AND
      AskYesNo( "Do you wish to continue anyway with restricted memory?","")
    THEN
      RETURN
    END;
    Aborting := TRUE;
    IF OsInterface.CheckCommandLine("/TEST") THEN
      RTSMain.Terminate( RTSMain.Stopped); (* generate PMD and DOS errorcode 1*)
    END;
  END;
  ErrorCode.SetErrorCode( 1);
  RTSMain.Terminate( RTSMain.Warning); (* terminates pgm w/no PMD *)
END MemoryShortage;


PROCEDURE AskYesNo( Str1, Str2 : ARRAY OF CHAR) : BOOLEAN;
(* Display concatenation of Str1 and Str2 in a message box, *)
(* require a response of Y or N, and return result. *)
  VAR
    TempStr1 : ARRAY [0..255] OF CHAR;
    tempkey : CARDINAL;
BEGIN
  M2Strings.Concat( Str1, Str2, TempStr1);
  LogThisMsg( TempStr1);
  M2Strings.Concat( TempStr1, " (Respond by pressing Y or N key.)", TempStr1);
  AsynchMessageBox( TempStr1, YorNorESC, tempkey);
  RETURN (tempkey = ORD("y")) OR (tempkey = ORD("Y"))
END AskYesNo;


PROCEDURE ShowDosError( Str1, Str2 : ARRAY OF CHAR;
                        MsgCode : StringIO.ErrorMessage);
  (* Display, in a message box, the concatenation of  *)
  (* 2 parameter strings, ": ", and the message string for this ErrorMessage *)
  VAR
    MsgString : ARRAY [0..255] OF CHAR;
    colon : ARRAY [0..1] OF CHAR;
BEGIN
  colon := ": ";
  StringIO.ErrorMsgToStr( MsgCode, MsgString);
  MessageBox4Var( Str1, Str2, colon, MsgString);
END ShowDosError;


PROCEDURE PleaseWait1( s1 : ARRAY OF CHAR);
BEGIN
  PleaseWait2( s1, "");
END PleaseWait1;


PROCEDURE PleaseWait2( s1, s2 : ARRAY OF CHAR);
  (* Displays a box containing s1 and s2, followed by ". Please wait..." *)
  (* Does not save screen nor wait for keystroke. *)
  VAR
    dumCard2 : CARDINAL;
BEGIN
  StrEdit2.Concat4( s1, s2, ". Please wait...", "", ErrorString);
  VWindows.MsgBox( ErrorString, EmptySet, dumCard2);
END PleaseWait2;


PROCEDURE WaitSub( firstrow : CARDINAL; string : ARRAY OF CHAR;
                   save : BOOLEAN; VAR thisRow, nextCol : CARDINAL);
  (* internal; returns thisRow, nextCol. *)
  (* At present, only used in DisplayCountMsg, but is more general. *)
  VAR
    len : CARDINAL;
    startCol, lastRow : CARDINAL;
BEGIN
  IF firstrow = 0 THEN
    firstrow := VWindows.EndRow() -1 -WaitRows;
  END;
  lastRow := firstrow + WaitRows +1;
  IF save THEN
    IF WaitSaved THEN
      HALT;
    END;
    WaitSaved := TRUE;
    SaveWaitFirstrow := firstrow;
    VWindows.ScreenSave(               WaitLeft, firstrow, WaitRight, lastRow);
  END;
  VWindows.ClearPart(                  WaitLeft, firstrow, WaitRight, lastRow);
  VWindows.DrawBox(VWindows.SingleBox, WaitLeft, firstrow, WaitRight, lastRow);
  len := M2Strings.Length( string);
  startCol := (WaitRight+WaitLeft-len) DIV 2;
  thisRow := firstrow + 1;
  WriteAt( startCol, thisRow, string);
  nextCol := startCol + len;
END WaitSub;


PROCEDURE DisplayCountMsg( s1, s2, s3 : ARRAY OF CHAR);
  (* Short message will be followed by calls to DisplayCount. *)
  VAR
    waitMsg : ARRAY [0..WaitRight-WaitLeft-2] OF CHAR;
BEGIN
  StrEdit2.Concat4( s1, s2, s3, CountBlanks, waitMsg);
  WaitSub( 0, waitMsg, TRUE, CountRow, CountCol);
  DEC(CountCol, CountStringLen);
END DisplayCountMsg;


PROCEDURE DisplayCount( num : CARDINAL);
  (* called repeatedly, shows this number following the preceding msg. *)
  (* When all done, you must call StopWaitingPlease to restore and dispose. *)
  VAR
    countStr : ARRAY [0..CountStringLen] OF CHAR;
BEGIN
  StrConv.CardinalToStr( num, CountStringLen, countStr);
  WriteAt( CountCol, CountRow, countStr);
END DisplayCount;


PROCEDURE StopWaitingPlease();
  (* Restore the part of the screen that was saved for DisplayCountMsg. *)
BEGIN
  IF WaitSaved THEN
    VWindows.ScreenRestore;
    WaitSaved := FALSE;
  END;
END StopWaitingPlease;


PROCEDURE Beep;
  (* wake up user. *)
BEGIN
  Speaker.Noise( Speaker.Beep, Speaker.Normal, Speaker.Short);
END Beep;


PROCEDURE EmptyProc;
BEGIN
END EmptyProc;


PROCEDURE SetDefaultGraphicsProc;
BEGIN
  TurnGraphicsOff := EmptyProc;
END SetDefaultGraphicsProc;


PROCEDURE RegisterGraphicsOff( graphOffProc : PROC);
  (* Register a proc to be called before any text is sent to screen, *)
  (* to turn graphics off if needed. This should work in either text or *)
  (* graphics mode, and will be removed when current overlay terminates. *)
  (* Default is no action. *)
BEGIN
  OvlTermProc.Install( SetDefaultGraphicsProc);
  TurnGraphicsOff := graphOffProc;
END RegisterGraphicsOff;


PROCEDURE Corruption;
  (* Stop the program in its tracks. Only called when piracy is detected. *)
BEGIN
  FatalError1(
  "*** Serious System Error. You must contact Delta Software immediately. ***");
END Corruption;


PROCEDURE CriticalQueryProc( VAR str : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  Beep;
  RETURN AskYesNo( str, "");
END CriticalQueryProc;


BEGIN (* implementation module PassError *)
  Aborting := FALSE;
  WaitSaved := FALSE;
  logNextMsg := FALSE;
  SetDefaultGraphicsProc;
  ErrorManager.WARN := FatalError1;
  NullChar := 0C;

  (* set up keynumset to use with AskYesNo *)
  BigSets.InitSet( EmptySet);
  YorNorESC := EmptySet;
  YorNorESC := KbdInput.YorN;
  BigSets.AppendSet( YorNorESC, "{27}" );
  Critical.retryQueryProcVar := CriticalQueryProc;
END PassError. (* implementation module *)
(* CRC = 37949; 99 07 09 22 03 30 *)