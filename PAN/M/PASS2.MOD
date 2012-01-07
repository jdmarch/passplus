MODULE Pass2;
(*
Copyright (c) Delta Software, 1986-2008. All rights reserved.
System:     Period and Amplitude Sleep System
Last Edit:  July 8, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:  Main module.
  Diagnostic command line switches (described in body):
    /NOEMS
    /LEAK
    /MEMCHECK [nnnnn [/MEMDELAY nnnnn]]

Revision History:
   October 23, 1986 - rough skeleton
   October 28,30, 1986 - working.
   November 2, 1986 - parts moved to PassKeyHandler & OsInterface
   November 5, 1986 - closing message.
   1/27/88 - DisplayFile now from module ScrnTypes.
   2/2/88 - extracted variable pieces to PassOverlay.MOD
   April 10, 1988 - small changes for Logitech 1.5 (InitLogitech).
   June 21, 1988 - add Handles.
   June 27, 1988 - use OverlayCall.
   July 29, 1988 - add dtanalysis, dtdigio, drawtimeSeries: for Code Sifter.
   August 7, 1989 - remove dtanalysis, dtdigio, drawtimeSeries: for size
     Now import KeyProcess explicitly: no longer imported by KbdInput.
    August 20, 1989 - import DiagStorage for mem leakage testing.
    August 24, 1989 - try closing MainFrame at end to clarify tiny leakage.
    August 26, 1989 - force pmi's MirrorBuffer to be allocated in DOS
      memory as workaround of pmi bug.
    September 17, 1989 - use new OSInterface.CheckCommandLine to check /LEAK.
    October 22, 1989 - command line option /MEMCHECK. Use new PassEMS module.
    August 29, 1990 - call RunPass instead of PassOverlay directly.
    August 30, 1990 - import Numbers2, Frames2 to pull them out of olays.
    November 27, 1990 - mbc.  Convert to use Standalone.
    November 29, 1990 - change Standalone to PassBegEnd.
    March 14, 1991 - import SavePMD, MailBox2;
    March 29, 1991 - don't import Windows2; not used anywhere!
    April 23, 1991 - PASS.MOD renamed to PASS2.MOD
    November 30, 1994 - import DiagLog, OvlTermProc, Environ2, VGAGraphics.
    December 18, 1994 - import DTMonText (includes GraphText, VGAGraphics).
    July 8, 2008 - eliminating overlays to bypass apparent Windows security issues.
      (Call PassOver directly instead of via PassRun, and don't import modules
      which were just here to reduce size of overlays.)
    July 9, 2008 - consolidate multiple startup calls into call to CommonInit.

   *)
(* the following IMPORTS are not explicitly referenced but should stay in *)
IMPORT InitLogitech;
IMPORT DebugPMD;
IMPORT Handles;
IMPORT KeyProcess;

IMPORT PassBegEnd;
IMPORT PassOver;

BEGIN (* module  *)
  PassBegEnd.CommonInit;
  PassOver.Top;
  PassBegEnd.ShutDownAtEnd;
END  Pass2. (* implementation module *)
(* CRC = 07928;108 07 09 21 17 28 *)
