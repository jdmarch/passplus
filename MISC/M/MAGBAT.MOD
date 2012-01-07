MODULE MagBat;
(*
System:     Utility
Last Edit:  September 7, 1990 10:32 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Command line format

    MAGBAT infilename outfilename n

  Create a (batch) outfile from a (Magellan 2.0 Mark) infile.
  The filenames should be full filenames.

  The input file consists of lines of text (normally filenames.)
  When a blank line (no characters including blanks) or EOF is found,
  the input file will not be read any more after this point.

  The output file is the same, except that now, it precedes each
  filename with the characters from "%1" to "%<n>", where n is the 3rd command line argument.

  It follows the filename with the characters "%<n+1>" to "%9"

  Example: if n is 3, and the first line of the input file is
    xxxx yyyy
  then the first line of the output file is
    %1 %2 %3 xxxx yyyy %4 %5 %6 %7 %8 %9

Revision History:
  September 6, 1990 - new
*)
IMPORT InitLogitech;
IMPORT Params, StringIO, M2Strings, StrEdit;

VAR
  inhandle, outhandle : CARDINAL;
  nBefore : CARDINAL;
  textBefore, textAfter : ARRAY [0..30] OF CHAR;
  dataLine  : ARRAY [0..200] OF CHAR;

PROCEDURE MakePercentList( VAR result : ARRAY OF CHAR; first, last : CARDINAL);
  (* creates a string like: " %3 %4 %5 " (for first=3, last=5). *)
  VAR
    i : CARDINAL;
    numChar : CHAR;
BEGIN (* procedure MakePercentList *)
  StrEdit.SetLength( result, 0);
  FOR i := first TO last DO
    StrEdit.Append( result, " %");
    numChar := VAL( CHAR, ORD("0") + i);
    StrEdit.Append( result, numChar);
  END; (* for i *)
  StrEdit.Append( result, " ");
END MakePercentList; (* procedure *)


BEGIN (* module MagBat *) 
  (* command line params: *)
  IF NOT Params.GetOldFile( 1, inhandle) THEN
    RETURN
  END; (* if NOT *)
  IF NOT Params.GetNewFile( 2, outhandle) THEN
    RETURN
  END; (* if NOT *)
  IF NOT Params.GetCard( 3, nBefore) THEN
    RETURN
  END; (* if NOT *)

  MakePercentList( textBefore, 1, nBefore);
  MakePercentList( textAfter, nBefore+1, 9);

  LOOP
    StringIO.ReadStr( inhandle, dataLine);
    IF M2Strings.Length(dataLine) = 0 THEN
      EXIT
    END; (* if M2Strings.Length *)
    M2Strings.Insert( textBefore, dataLine, 0);
    StrEdit.Append( dataLine, textAfter);
    StringIO.WriteEol( outhandle, dataLine);
  END; (* loop  *)

END MagBat. (* module *)

(* CRC = 58956; 90 09 07 10 32 10 *)
