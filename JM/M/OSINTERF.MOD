IMPLEMENTATION MODULE OsInterface;
(*
Copyright (c) Delta Software, 1986-2008. All rights reserved.
System:			Repertoire Extensions
Last Edit:  July 29, 2008
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:
  Operating System interface; miscellaneous extensions
  of Repertoire functions for use in Applications.

Revision History:
   November 2, 1986 - Cursor settings, DosShell.
   November 5, 1986 - Make ScreenCleanup give a message too.
                      Abort(msg).
   February 23, 1987 - change Windows to WindowPrims (Repetoire V 1.4)
                     - removed explicit reference to PASS program.
   March 6, 1987 - message box if Dos Shell fails.
                 - goto home after Clear Screen.
   June 27, 1988 - OverlayCall.
   December 1, 1988 - Compass now imported from VWindows.
   August 22, 1989 - SetupOverlayLayer, and change OverlayCall to use it.
   September 17, 1989 - CheckCommandLine; prettify source.
   October 22, 1989 - CheckCommandLineNum **** Still a bit klutzy.
   March 11, 1990 - new Install/RemoveResidentOverlay.
   August 29, 1990 - terminate Warning (no PMD) if overlay was done
    but failed; it will already have done a PMD>
   August 29, 1990 - new proc OverlayLevel
  March 20, 1991 - save and restore colors too on Setup and Cleanup.
  December 3, 1992 - use module PassError instead of Messages.
  May 9, 1996 - increase command line capacity from 100 to 128 chars.
  July 9, 1999 - eliminate proc abort. When overlay won't load, don't PMD,
    just terminate(warning) so pgm will quit and restart.
  March 10, 2000 - when searching command line, also check new CmdLinSup.
	 May 26, 2000 - add CheckCommandLineString, and make CheckCommandLineNum
		more robust (so only reads a number immediately following the found string.)
   July 29, 2008 - remove overlay-related procs.

*)
  (* Logitech *** *)
  FROM Exec         IMPORT DosShell;
  IMPORT RTSMain, ErrorCode;

  (* PMI: *)
  FROM EnvironUtils IMPORT GetProgParams;
  FROM M2Strings    IMPORT Pos, Length, Delete;
  FROM SmartScreen  IMPORT GotoXY, SetCursorHeight, ClearScreen;
  FROM StrConv      IMPORT StrToCardinal;
  FROM StringIO     IMPORT outp, WriteEol;
  FROM StrEdit      IMPORT CAPstr, AssignStr;
  IMPORT WindowPrims;
  IMPORT PassError, CmdLinSup, StrEdit2;


  PROCEDURE CallDosShell;
    (* enter and recover from DOS shell. *)
    VAR
      done : BOOLEAN;
  BEGIN (* procedure CallDosShell *)
    ScreenCleanup(
       'You are now running DOS. To return to the program, type "exit ды".');
    DosShell(done);
    IF NOT done THEN
      PassError.MessageBox1(
      "Sorry, can't run DOS. Probably not enough memory available.");
    END ; (* if NOT *)
    ScreenSetup;
  END CallDosShell; (* procedure  *)

  PROCEDURE ScreenSetup;
  (* Save DOS screen settings and setup for Repertoire *)
  BEGIN (* procedure ScreenSetup *)
    WindowPrims.PushColors;
    WindowPrims.PushCursorHeight;
    SetCursorHeight(0);
  END ScreenSetup; (* procedure  *)

  PROCEDURE ScreenCleanup( msg : ARRAY OF CHAR);
  (* Restore DOS screen settings. Message is put at top of cleared screen. *)
  BEGIN (* procedure ScreenCleanup *)
    WindowPrims.PopCursorHeight;
    WindowPrims.PopColors;
    ClearScreen;
    GotoXY( 1,1);
    WriteEol(outp, msg);
    WriteEol(outp, "");
  END ScreenCleanup; (* procedure  *)


  PROCEDURE CheckCommandLine( string : ARRAY OF CHAR) : BOOLEAN;
    (* check if string is contained in the (upper-cased) command line. *)
    VAR
      dummy : CHAR;
  BEGIN
    RETURN CheckCommandLineString( string, dummy);
  END CheckCommandLine;


  PROCEDURE CheckCommandLineNum
            (     string     : ARRAY OF CHAR;
                  VAR num    : CARDINAL
            )                : BOOLEAN;
    (* Check if string is contained in the (upper-cased) command line. *)
    (* If it is, and if there is a number in the following string, return it. *)
    (* If there is no number, return 0.  *)
    VAR
			numStr : ARRAY [0..5] OF CHAR;
  BEGIN
		IF NOT CheckCommandLineString(string, numStr) THEN
			RETURN FALSE;
		END;
		IF NOT StrToCardinal( numStr, 0, num) THEN
			num := 0;
		END;
	  RETURN TRUE;
  END CheckCommandLineNum;


	PROCEDURE CheckCommandLineString
            (     string     : ARRAY OF CHAR;
                  VAR nextStr: ARRAY OF CHAR (* returned value *)
            )                : BOOLEAN;
    (* Check if string is contained in the (upper-cased) command line.
    	If it is, and if there is a following string, return it (CAPitalized).
    	If there is no following string, return "". The following string should
			be enclosed in single or double quotes if it contains spaces, or if it
		 	begins with a quote or slash character. *)
    VAR
      progParams : ARRAY [0..128] OF CHAR;

    PROCEDURE ChkOne( VAR parms : ARRAY OF CHAR ) : BOOLEAN;
      VAR
        findLoc    : CARDINAL;
        dumbool : BOOLEAN;
    BEGIN
      CAPstr( parms);
      findLoc := Pos( string, parms);
      IF findLoc >= HIGH(parms) THEN
        (* string not found. *)
        RETURN FALSE;
      END;
      Delete(parms, 0, findLoc + Length(string));
      dumbool := StrEdit2.ExtractNextToken( parms, nextStr, TRUE);
      RETURN TRUE;
    END ChkOne;
  BEGIN
    GetProgParams( progParams);
		IF NOT ChkOne(progParams) THEN
      AssignStr( CmdLinSup.cmdLine2, progParams);
			IF NOT ChkOne(progParams) THEN
				RETURN FALSE;
			END;
		END;
		RETURN TRUE;
  END CheckCommandLineString;


BEGIN (* module	*)
  ScreenSetup;
END  OsInterface. (* implementation module *)
(* CRC = 39641;108 07 29 15 15 02 *)
