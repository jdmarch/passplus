MODULE TestPrintHerc;
(*
System:     Testing
Last Edit:  December 6, 1990 10:12 AM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Short test program to exercise the HercPrint module.

Revision History:
  December 3, 1990 - mbc.  Created.

*)
IMPORT InitLogitech;
IMPORT DebugPMD;

IMPORT SYSTEM;
IMPORT Hercules;
IMPORT HercPrint;
FROM HercPrint IMPORT PrinterType;

CONST
  GraphicsBufSize = MAX(INTEGER);
  (* prints vertical banding, almost like bar code *)
  Pattern1 = 033H;
  Pattern2 = 0CCH;

VAR
  testBuf : ARRAY [0..GraphicsBufSize] OF SYSTEM.BYTE;
  bufAdr : SYSTEM.ADDRESS;
  bufIndx : CARDINAL;

BEGIN (* module TestPrintHerc *) 
  (* initialize test pattern *)
  FOR bufIndx := 0 TO GraphicsBufSize DO
    IF (bufIndx MOD 2) = 0 THEN
      testBuf[ bufIndx ] := SYSTEM.BYTE(Pattern1);
    ELSE
      testBuf[ bufIndx ] := SYSTEM.BYTE(Pattern2);
    END; (* if bufIndx *)
  END; (* for bufIndx *)
  HercPrint.PrintHercBuffer( SYSTEM.ADR(testBuf), hpLaserII150dpi );
END TestPrintHerc. (* module *)

(* CRC = 43959; 90 12 06 00 20 16 *)
