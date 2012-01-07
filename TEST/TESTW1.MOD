MODULE Testw1;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  September 14, 1994 7:33 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Write test patterns; read each block after writing.

Revision History:
  September 14, 1994 - new
*)
IMPORT InitLogitech;
FROM SYSTEM IMPORT ADDRESS, ADR;
IMPORT FileIO, LowLevel, StringIO, StrConv;

CONST
  BufSize = 2048;
  ZeroCount = 16;
  FFCount = BufSize-ZeroCount;
VAR
  buffer : ARRAY [0..BufSize-1] OF CHAR;
  ii : CARDINAL;
  filePtr : LONGINT;
  erms : StringIO.ErrorMessage;
  digHandle : CARDINAL;
  BufAdr, BufAdr2 : ADDRESS;
  numstr : ARRAY [0..10] OF CHAR;


BEGIN (* module Testw1 *) 
  BufAdr  := ADR(buffer);
  BufAdr2 := BufAdr + ZeroCount;
  erms := FileIO.CreateFile( digHandle, "TESTW1.OUT");
  filePtr := 0L;
  FOR ii := 1 TO 1000 DO
    LowLevel.Fill( BufAdr, ZeroCount, 0C);      
    LowLevel.Fill( BufAdr2 , FFCount, 377C);      

    erms := FileIO.BlockWrite( digHandle, BufAdr, BufSize);

    FileIO.SetFilePtr( digHandle, FileIO.FromStart, filePtr);
    erms := FileIO.BlockRead( digHandle, BufAdr, BufSize);
    IF LowLevel.ScanNE( ZeroCount, 0C, BufAdr) < ZeroCount THEN
      StringIO.WriteStr( StringIO.outp, "bad zero ");
      StrConv.LongIntegerToStr( filePtr, 5, numstr);
      StringIO.WriteEol( StringIO.outp, numstr);
      HALT;
    END;
    IF LowLevel.ScanNE( FFCount, 377C, BufAdr2) < FFCount THEN
      StringIO.WriteStr( StringIO.outp, "bad FF");
      StrConv.LongIntegerToStr( filePtr, 5, numstr);
      StringIO.WriteEol( StringIO.outp, numstr);
      HALT;
    END;
    INC(filePtr, BufSize);
  END;

END Testw1.
(* CRC = 99999; 99 99 99 99 99 99 *)

