IMPLEMENTATION MODULE SavePMD;
(*
Copyright (c) Delta Software, 1991-2007. All rights reserved.
System:     General purpose
Last Edit:  September 16, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  If a program fails with a run-time error and writes a .PMD,
  the PMD may at times be lost, because the termination procs
  cause additional runtime errors, so that new PMD's are written
  which replace the first, most useful one.

  This module attempts to save that PMD file before it is lost.

Revision History:
  February 15, 1991 - new
  March 14, 1991 - rather than renaming to .PMS, rename to .PMn.
  December 4, 1993 - call EMSUnLockAll in term proc, so that other
    term procs can run without running into locks that were in effect
    at time of aborting.
  January 16, 1995 - when terminating abnormally, make a funny noise.
  September 16, 2007 - make more robust by calling EMSUnLockAll after,
    not before, renaming PMD, so that if it fails we still have a PMD
    to look at.
*)
IMPORT RTSMain, Drectory, M2Strings, StrEdit, StringIO, EMS, Speaker;

PROCEDURE RenamePMD;
  (* Local procedure. This is the termination proc used below.
    Performs:   RENAME   overlay.PMD   overlay.PMn, n=0..9  (first avail)
    Also calls EMSUnLockAll.
  *)
  VAR
    filename1, filename2 : ARRAY [0..12] OF CHAR;
    last, n : CARDINAL;
BEGIN (* procedure RenamePMD *)
  IF (RTSMain.overlayList^.prev^.overlayStatus # RTSMain.Normal) OR
     (RTSMain.activProcess^.progStatus # RTSMain.Normal)
  THEN
    Speaker.TimedNoise( 2000, 60);
    FOR n := 1 TO 3 DO
      Speaker.TimedNoise( 100, 40);
    END;
  END;
  (* Get the name of the current overlay. *)
  M2Strings.Copy( RTSMain.overlayList^.prev^.overlayName, 0, 8, filename1);
  M2Strings.Assign( filename1, filename2);
  StrEdit.Append( filename1, ".PMD");
  filename2 := filename1;
  last := M2Strings.Length( filename2) - 1;
  filename2[ last] := "0";
  FOR n := 0 TO 9 DO
    IF StringIO.NoError = Drectory.RenameFile( filename1, filename2) THEN
      EMS.EMSUnLockAll;
      RETURN;
    END; (* if StringIO.NoError *)
    INC( filename2[last]);
  END; (* for n *)
  EMS.EMSUnLockAll;
END RenamePMD; (* procedure *)

PROCEDURE Install;
  (* This should be called after all termination procs have been *)
  (* installed. It installs one more termination proc, whose job *)
  (* is to rename the PMD for the current overlay, to *.PMS. *)
  (* Since term procs are run in LIFO order, that term proc will *)
  (* be run before any of the others. *)
BEGIN (* procedure Install *)
  RTSMain.InstallTermProc( RenamePMD);
END Install; (* procedure *)

END SavePMD. (* implementation module *)
(* CRC = 29701;107 09 18 11 17 48 *)
