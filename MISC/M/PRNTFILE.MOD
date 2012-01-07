MODULE PrntFile;
(*
System:     
Last Edit:  January 2, 1990 2:03 PM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Prints out a file (such as a .EDT file) in a form that allows interactive
  user replacement of control characters in the file.  This is useful when
  the file to be printed contains control characters that interfere with
  proper printing.  

  There are two parameters:
      1.  The name of the input file to be printed.
      2.  The name of the output file where the translation is written.

  Future Enhancements:
      1.  Allow several characters to replace one character.
      2.  Mechanism by which characters can be removed
      3.  Dump of translations used.
      4.  Capability to save/load translation table (.TBL)

Revision History:
  January 2, 1990 - mbc.  Created.

*)
IMPORT InitLogitech;

FROM SYSTEM IMPORT ADR;
FROM EnvironUtils IMPORT ParsedParam;
FROM FileIO IMPORT FileExists, OpenFile, EndReached, BlockRead, BlockWrite,
  CloseHandle, CreateFile;
FROM StrConv IMPORT CardinalToStr, StrToCardinal;
FROM StringIO IMPORT WriteStr, ReadStr, inp, outp, StdPrn, WriteEol,
                     PrintMessage;

TYPE
  codetable = ARRAY [0..255] OF CHAR;
  filespec = ARRAY [0..64] OF CHAR;
  indextype = [0..255];

VAR
  codes : codetable;         (* 0 entry means no replacement assigned *)
  buffer : CHAR;
  fileHandle, outHandle : CARDINAL;
  outStr : filespec;
  inStr : filespec;
  fileName, outFileName : filespec;
  codeToUse : CARDINAL;
  index : indextype;

PROCEDURE UsageIs;
BEGIN (* procedure UsageIs *)
  WriteEol( outp, "Usage is: prntfile inputfile outputfile" );
END UsageIs; (* procedure *)

BEGIN (* module PrntFile *)
  FOR index := 0 TO 255 DO
    codes[ index ] := VAL(CHAR, 0);
  END; (* for index *)
  IF (ParsedParam( 1, fileName ) AND (ParsedParam( 2, outFileName ))) THEN
    IF (FileExists( fileName )) THEN
      PrintMessage( OpenFile( fileHandle, fileName ));
      PrintMessage( CreateFile( outHandle, outFileName ));
      WHILE (NOT EndReached( fileHandle )) DO
        PrintMessage( BlockRead( fileHandle, ADR( buffer ), 1 ));
        IF ((ORD(buffer) >= 32) AND (ORD(buffer) < 128)) THEN
          PrintMessage( BlockWrite( outHandle, ADR( buffer ), 1 ));
        ELSE
          IF codes[ VAL( indextype, ORD(buffer)) ] = VAL(CHAR, 0) THEN
            (* have a control character for which there is no substitution *)
            CardinalToStr( ORD(buffer), 3, outStr );
            WriteStr( outp, "Control Code: " );
            WriteEol( outp, outStr );
            WriteStr( outp, "Replace With: " );
            ReadStr( inp, inStr );
            WriteEol( outp, "" );
            IF StrToCardinal( inStr, 0, codeToUse ) THEN
              codes[ VAL( indextype, ORD(buffer)) ] := VAL( CHAR, codeToUse );
            END; (* if StrToCardinal *)
          END; (* if codes *)
          PrintMessage( BlockWrite( outHandle, 
                        ADR( codes[ VAL( indextype, ORD(buffer) ) ] ), 1 ));
        END; (* if buffer>32 *)
      END; (* while NOT *)
      PrintMessage( CloseHandle( outHandle ));
      PrintMessage( CloseHandle( fileHandle ));
    ELSE
      (* no input file was found *)
      WriteEol( outp, "Error: input file cannot be opened." );
    END; (* if FileExists *)
  ELSE
    UsageIs;
  END; (* if FileExists *)
END PrntFile. (* module *)

(* CRC = 21292; 90 01 02 14 03 04 *)
