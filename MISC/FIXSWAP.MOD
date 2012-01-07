MODULE FixSwap;
(*
System:     
Last Edit:  May 26, 1991 10:09 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Fix PW.SWP, PW swap file, so it is sort of an ascii file.

Revision History:
  May 26, 1991  - new
*)
FROM SYSTEM IMPORT ADR;
IMPORT InitLogitech, DebugPMD, FileIO, StringIO;
CONST NN = 511;
VAR
  handle1, handle2 : CARDINAL;
  i      : CARDINAL;
  buffer : ARRAY [0..NN] OF CHAR;
  err    : StringIO.ErrorMessage;

BEGIN (* module FixSwap *) 
  StringIO.PrintMessage(FileIO.OpenFile( handle1, "PW.SWP"));
  StringIO.PrintMessage(FileIO.CreateFile( handle2, "SWAP.TXT"));
  WHILE NOT FileIO.EndReached( handle1) DO
    err := FileIO.BlockRead( handle1, ADR(buffer), NN+1);
    FOR i := 0 TO NN DO
      IF buffer[i] = CHR(8AH) THEN
        buffer[i] := 15C;    (* CR *)
      END; (* if buffer *)
    END; (* for i *)
    StringIO.PrintMessage(FileIO.BlockWrite( handle2, ADR(buffer), NN+1));
  END; (* while NOT *)
END FixSwap. (* module *)

