IMPLEMENTATION MODULE Files2;
(*
System:     General library
Last Edit:  December 3, 1990 11:02 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Extension to Repertoire module FileIO.

Revision History:
  December 3, 1990 - new. proc TruncateFile.
*)
IMPORT SYSTEM;
IMPORT StringIO;

PROCEDURE TruncateFile( handle : CARDINAL) : StringIO.ErrorMessage;
  (* Truncates the file to its current position. *)
  VAR
    n, error : CARDINAL;
BEGIN (* procedure TruncateFile *)
  SYSTEM.DOSCALL( 40H, handle, 0, NIL, n, error);
  RETURN VAL(StringIO.ErrorMessage, error);
END TruncateFile; (* procedure *)

END Files2. (* implementation module *)
(* CRC = 09349; 90 12 03 23 02 10 *)
