(*$T-*)
(*$R-*)
IMPLEMENTATION MODULE Break2; 
(*  Originally adapted from Logitech's Break module
    December 26, 1992 10:30 PM 
    jonathan march, Delta Software

  The main difference is that I provide the ability to detect whether
  Break was hit while Break Handling was Disabled. Thus Break can be
  disabled during critical sections (specifically, handling real-time
  interrupts) but it can still be detected later at a convenient time.

  December 26, 1992 - big simplification. Break is now permanently disabled,
    but always registered via exported boolean.

*)
IMPORT SYSTEM, RTSMain, RTSIntPROC;

CONST
  breakVector      = 01BH;     (* IBM-PC ROM-BIOS break interrupt number *)

PROCEDURE BreakISR;
BEGIN (* procedure BreakISR *)
  BreakHasHappened := TRUE;
END BreakISR; (* procedure *)


PROCEDURE RemoveISR;
BEGIN (* procedure RemoveISR *)
  RTSIntPROC.RemoveIntPROC( breakVector);
END RemoveISR; (* procedure *)


BEGIN
  BreakHasHappened := FALSE;    (* JDM *)
  RTSIntPROC.SetIntPROC( BreakISR, breakVector);
  RTSMain.InstallTermProc( RemoveISR);
END Break2.
(* CRC = 62499; 92 12 26 22 30 24 *)
