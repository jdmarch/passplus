IMPLEMENTATION MODULE PassEMS;
(*
System:     PASS
Last Edit:  October 22, 1989 9:13 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Keep track of whether EMS is allowed to be used.

  Note: not affected by whether or not EMS is actually available.
  Note: If PMI exported EMSInUse directly or indirectly, this could
  be done more smoothly.

Revision History:
  October 22, 1989 - new
*)
FROM EMS          IMPORT UseEMS;
VAR
  EMSwanted : BOOLEAN;


PROCEDURE SetEMS( whether : BOOLEAN);
  (* Indicate whether EMS is generally to be used if available. *)
BEGIN (* procedure SetEMS *)
  EMSwanted := whether;
  UseEMS( whether);
END SetEMS; (* procedure *)


PROCEDURE EMSoff;
  (* Disable new EMS memory allocation until RestoreEMS. *)
BEGIN (* procedure EMSoff *)
  UseEMS(FALSE);
END EMSoff; (* procedure *)


PROCEDURE RestoreEMS;
  (* Restores EMS status to status from SetEMS. *)
BEGIN (* procedure RestoreEMS *)
  UseEMS( EMSwanted);
END RestoreEMS; (* procedure *)


BEGIN  (* module PassEMS *)
  EMSwanted := TRUE;
END PassEMS. (* implementation module *)


(* CRC = 14757; 89 10 22 21 13 02 *)
