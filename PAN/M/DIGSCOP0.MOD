IMPLEMENTATION MODULE DigScop0;
(*
Copyright (c) Delta Software, 1990-2000. All rights reserved.
System:     Pass Plus
Last Edit:  March 19, 2000 1:40PM
Author:     Jonathan march
Language:   Logitech Modula-2

Description:
  Interface module between PassDigi and DigScop1.  Purpose is to allow
  overlaying of DigScop1 for montage initialization.

Revision History:
  November 16, 1990 - Created from DigScope
  March 19, 2000 - added proc SetFlagTo.


*)
PROCEDURE SetFlagTo
          ( VAR montChanFlags : MontChanFlagSet;
                which         : MontChanFlagEnum;
                how           : BOOLEAN
          );
  (* set the specified flag on or off  *)
BEGIN
  IF how THEN
    INCL(montChanFlags, which);
  ELSE
    EXCL(montChanFlags, which);
  END; (* if *)
END SetFlagTo;

BEGIN  (* module DigScop0 *)
  (* DigScopeInitProcVar will contain the proc to call for initialization *)
  (* of DigScope structures and variables.  Initially NIL *)
  DigScopeInitProcVar := DigScopeInitProcType( NIL );
END DigScop0. (* implementation module *)


(* CRC = 57704;100 03 19 14 42 40 *)
