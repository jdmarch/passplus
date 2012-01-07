IMPLEMENTATION MODULE DiagLog;
(*
Copyright (c) Delta Software, 1989-2008. All rights reserved.
System:     General development tool
Last Edit:  August 7, 2008
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Provides a place to send messages about program functioning without
  interfering with the user interface. Messages are put in a text file.

Revision History:
  November 14, 1989 - drafted
  February 6, 1990 - make longer long integer output for readability.
  March 14, 1991 - add EOL, MsgLongEOL; change LongInt to Long.
    Put delimiting line between runs.
  April 9, 1991 - set access rights to log file.
  November 27, 1994 - new proc IsLogOn.
  November 28, 1994 - remove unnecessary comments. Fix buglet in TermProc.
  November 30, 1994 - need to turn on log before outputting header to it!
  January 28, 1995 - use new EnvironUtils.GetDateTimeStr.
  February 16, 1995 - replace procs LogOff, LogOn, and IsLogOn with
    new MoreLog and LessLog. Add procs MsgTimeEOL, Real, MsgRealEOL.
    Qualify imports.
  August 2, 2008 - insert from transitional module Diaglog2, these procs:
    Hex,MsgHex,MsgHexEOL,Addr,MsgAddr,MsgAddrEOL,MsgCard,CardEOL,Strong2.
  August 7, 2008 - add Msg2EOL
*)
IMPORT SYSTEM;
IMPORT RTSMain;
IMPORT EnvironUtils, FileIO, StrConv, StringIO, Numbers;
IMPORT FileModes, Numbers2;
IMPORT Conversions; (* wasteful, but ok for now *)
IMPORT PassError;

VAR
  handle : CARDINAL;
  logOn, logOpen : BOOLEAN;
  logDepth : CARDINAL;

PROCEDURE Init( filename : ARRAY OF CHAR);
  (* Opens the output log. Log will be closed on program termination.
    Note: if log is not initialized, other commands have no impact.
    Sets logging depth to 1 (on).

    Implementation: writes overlay name and date/time to log.
  *)
  VAR
    access : FileModes.FileMode;
BEGIN
  access := FileModes.RWAccess + FileModes.ShareRead;
  logOpen := TRUE;
  logOn   := TRUE;
  logDepth := 1;
  IF FileIO.FileExists( filename) THEN
    StringIO.PrintMessage( FileModes.OpenWithMode( handle, filename, access));
    FileIO.SetFilePtr( handle, FileIO.FromEnd, 0L);
    EOL;
  ELSE
    StringIO.PrintMessage( FileModes.CreateWithMode( handle, filename, access));
  END;
  RTSMain.InstallTermProc(TermProc);
  MsgEOL("###############################");
  MsgTimeEOL(RTSMain.overlayList^.overlayName);
END Init;


PROCEDURE MoreLog;
  (* Increase logging depth. If log was off (depth 0), turns it on. *)
BEGIN
  INC( logDepth);
  logOn := logOpen;
END MoreLog;


PROCEDURE LessLog;
  (* Decrease logging depth. If log was on, at depth 1, turns it off
    (but does not close the file).
  *)
BEGIN
  IF logDepth # 0 THEN
    DEC(logDepth);
  END;
  IF logDepth = 0 THEN
    logOn := FALSE;
  END;
END LessLog;


PROCEDURE Msg( s : ARRAY OF CHAR);
  (* Write the string to the log. *)
BEGIN
  IF logOn THEN
    StringIO.WriteStr( handle, s);
  END;
END Msg;


PROCEDURE MsgEOL( s : ARRAY OF CHAR);
  (* Write the string followed by EOL. *)
BEGIN
  IF logOn THEN
    StringIO.WriteEol( handle, s);
  END;
END MsgEOL;


PROCEDURE MsgTimeEOL( s : ARRAY OF CHAR);
  (* Write the string, followed by space, then date and time. *)
  VAR
    dateTimeStr : ARRAY [0..30] OF CHAR;
BEGIN
  EnvironUtils.GetDateTimeStr( TRUE, dateTimeStr);
  Msg( s);
  Msg(" ");
  MsgEOL(dateTimeStr);
END MsgTimeEOL;


PROCEDURE EOL;
BEGIN
  MsgEOL("");
END EOL;


PROCEDURE Card( c : CARDINAL);
  VAR
    str : ARRAY [0..5] OF CHAR;
BEGIN
  StrConv.CardinalToStr( c, 5, str);
  Msg(str);
END Card;


PROCEDURE MsgCardEOL( s : ARRAY OF CHAR; c : CARDINAL);
BEGIN
  Msg(s);
  Card(c);
  EOL;
END MsgCardEOL;


PROCEDURE Long( l : LONGINT);
  VAR
    str : ARRAY [0..12] OF CHAR;
BEGIN
  StrConv.LongIntegerToStr( l, 12, str);
  Msg(str);
END Long;


PROCEDURE MsgLongEOL( s : ARRAY OF CHAR; l : LONGINT);
  VAR
    str : ARRAY [0..12] OF CHAR;
BEGIN
  Msg(s);
  Long( l);
  EOL;
END MsgLongEOL;


PROCEDURE Real( r : REAL; dec : CARDINAL);
  CONST
    Width = 20;
  VAR
    str : ARRAY [0..Width] OF CHAR;
BEGIN
  dec := Numbers.Min(dec, Width-2);
  Numbers2.RealToStr( r, dec, Width, TRUE, str);
  Msg( str);
END Real;


PROCEDURE MsgRealEOL( s : ARRAY OF CHAR; r : REAL; dec : CARDINAL);
BEGIN
  Msg(s);
  Real( r, dec);
  EOL;
END MsgRealEOL;


PROCEDURE Save;
  (* Be sure that log changes have been saved in the disk file, not just
     in buffers. Useful when program is about to freeze the machine.
     (IF systemFrozen THEN UpdateDisk(on previous operation).
  *)
BEGIN
  IF logOn THEN
    FileIO.UpdateDisk(handle);
  END;
END Save;


PROCEDURE TermProc;
BEGIN
  IF logOpen THEN
    logOn := TRUE;
    MsgTimeEOL("End of log.");
    StringIO.PrintMessage( FileIO.CloseHandle(handle));
    logOn := FALSE;
    logOpen := FALSE;
  END;
END TermProc;



PROCEDURE Hex( n : CARDINAL );
  VAR
    hexstr : ARRAY[0..3] OF CHAR;
BEGIN
  Conversions.ConvertHex(n, 4, hexstr);
  Msg(hexstr);
END Hex;

PROCEDURE MsgHex( msg : ARRAY OF CHAR; n : CARDINAL );
BEGIN
  Msg(msg);
  Hex(n);
END MsgHex;

PROCEDURE MsgHexEOL( msg : ARRAY OF CHAR; n : CARDINAL );
BEGIN
  MsgHex( msg, n);
  EOL;
END MsgHexEOL;

PROCEDURE Addr( addr : SYSTEM.ADDRESS );
BEGIN
  Hex(addr.SEGMENT);
  Msg(":");
  Hex(addr.OFFSET);
END Addr;

PROCEDURE MsgAddr( msg : ARRAY OF CHAR; addr : SYSTEM.ADDRESS );
BEGIN
  Msg(msg);
  Addr(addr);
END MsgAddr;

PROCEDURE MsgAddrEOL( msg : ARRAY OF CHAR; addr : SYSTEM.ADDRESS );
BEGIN
  MsgAddr(msg, addr);
  EOL
END MsgAddrEOL;

PROCEDURE MsgCard( msg : ARRAY OF CHAR;  n : CARDINAL);
BEGIN
  Msg(msg);
  Card(n);
END MsgCard;

PROCEDURE CardEOL( n : CARDINAL );
BEGIN
  Card(n);
  EOL;
END CardEOL;

PROCEDURE Msg2EOL( msg1, msg2 : ARRAY OF CHAR );
BEGIN
  Msg(msg1);
  MsgEOL(msg2);
END Msg2EOL;


PROCEDURE Strong2( msg1, msg2 : ARRAY OF CHAR );
BEGIN
  MoreLog;
  EOL;
  Msg2EOL(msg1, msg2);
  LessLog;
  Save;
END Strong2;


BEGIN  (* module DiagLog *)
  logOn  := FALSE;
  logOpen:= FALSE;
  logDepth := 0;
END DiagLog. (* implementation module *)
(* CRC = 10922;108 08 07 11 09 16 *)
