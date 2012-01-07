IMPLEMENTATION MODULE TestBeep;
(*
System:     
Last Edit:  December 12, 1992 12:13 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  For debugging

Revision History:
  November 30, 1992 - new
  December 12, 1992 - halt program if any shift key is pressed after Beeps.
*)
IMPORT SYSTEM;
IMPORT Speaker;
CONST
  ShiftStates = 0040H:0017H;

PROCEDURE Beeps( n : CARDINAL);
  VAR
    i : CARDINAL;
    a : SYSTEM.ADDRESS;
BEGIN (* procedure Beeps *)
  FOR i := 1 TO n DO
    Speaker.Noise( Speaker.Beep, Speaker.Low, Speaker.Short);
    Speaker.Delay( 40);
  END; (* for i *)
  Speaker.Delay( 150);
  (* Halt program if shift key is pressed. *)
  a := ShiftStates;
  IF {0,1,2,3} * BITSET(a^) # {} THEN
    Speaker.Noise( Speaker.Warble, Speaker.High, Speaker.Long);
    HALT;
  END; (* if {0,1,2,3,4} *)
END Beeps; (* procedure *)


END TestBeep. (* implementation module *)
(* CRC = 44908; 92 12 12 12 13 22 *)
