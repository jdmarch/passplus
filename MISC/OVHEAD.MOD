MODULE OvHead;
(*
System:     
Last Edit:  4/28/91
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Read and report on the header in a LT M2 .OVL file.

  Note: uses module WriteOut, which uses Logitech's InOut.

Revision History:
  4/22/91 - new
  November 30, 1994 - report memory requirements in bytes not just paras.
    Only give full info if /LONG switch
  December 1, 1994 - make default output just one line, with decimal KBs.
*)
FROM SYSTEM IMPORT ADR, SIZE;
IMPORT InOut;
IMPORT FileIO, StringIO, Params, DebugPMD, InitLogitech, WriteOut,
  NumberConversion, StrEdit, PosUtils;

CONST
  BufLen = 200;
VAR
  buffer : ARRAY [0..BufLen] OF CHAR;  (*  for reading .MAP file *)
  filename, parm2 : ARRAY [0..50] OF CHAR;
  handle : CARDINAL;
  longForm : BOOLEAN;
  header :
    RECORD
      sig, lenBytes, lenBlocks, reloc, headSize, minMem, maxMem,
      stackDisp, stackSP, checksum, entryOff, entryBase, relocOffset, olayNum
      : CARDINAL;
    END;
  codeSize, adjustedMem : CARDINAL;
  actualFileLen, fileLengthField : LONGINT;
  hexString : ARRAY [0..4] OF CHAR;
  dumbool : BOOLEAN;


  PROCEDURE NewLine;
  BEGIN
    StringIO.WriteEol( StringIO.outp, "");
  END NewLine;


  PROCEDURE KB( pages : CARDINAL) : CARDINAL;
  BEGIN
    RETURN (pages+63) DIV 64;
  END KB;

  

BEGIN (* module *) 
  IF Params.GetOldFile( 1, handle) THEN
    dumbool := Params.GetString( 1, filename);
    StrEdit.CAPstr( filename);
    StringIO.PrintMessage(FileIO.BlockRead( handle, ADR(header), SIZE(header)));
    longForm := Params.GetString( 2, parm2);
    IF longForm THEN
      StrEdit.CAPstr( parm2);
      longForm := PosUtils.EqualVal( parm2, "/LONG");
    END;
    WITH header DO
      fileLengthField := VAL(LONGINT, lenBytes) + VAL(LONGINT, lenBlocks)*512L;
      actualFileLen   := FileIO.FileLength(handle);
      codeSize := VAL(CARDINAL, (fileLengthField + 15L) DIV 16L) -32 - headSize;
      adjustedMem := minMem + codeSize + 8;
      StringIO.PrintMessage(FileIO.CloseHandle( handle));

      IF longForm THEN
        NewLine;
        WriteOut.WriteS2E( "-------------------------------------", "");
        WriteOut.WriteS2E( "Program ", filename);
        WriteOut.WriteS2E( "-------------------------------------", "");
        WriteOut.WriteSCE( "sig (should be 23373):", sig                      ,6);
        WriteOut.WriteSLE( "file length field    :", fileLengthField          ,6);
        WriteOut.WriteSLE( "actual file length   :", actualFileLen, 6);
        WriteOut.WriteSCE( "reloc                :", reloc                    ,6);
        WriteOut.WriteSCE( "header size          :", headSize                 ,6);
        WriteOut.WriteSCE( "minimum Mem (?)      :", minMem                   ,6);
        WriteOut.WriteSCE( "maximum Mem (unused) :", maxMem                   ,6);
        WriteOut.WriteSCE( "stackDisp            :", stackDisp                ,6);
        WriteOut.WriteSCE( "stackSP              :", stackSP                  ,6);
        WriteOut.WriteSCE( "checksum             :", checksum                 ,6);
        WriteOut.WriteSCE( "entry Offset         :", entryOff                 ,6);
        WriteOut.WriteSCE( "entry Base           :", entryBase                ,6);
        WriteOut.WriteSCE( "reloc Offset         :", relocOffset              ,6);
        WriteOut.WriteSCE( "olayNum              :", olayNum                  ,6);

        WriteOut.WriteSCE( "codesize (paras)      :", codeSize                ,6);
        NumberConversion.NumToString( codeSize   , 16, hexString, 4);
        WriteOut.WriteS3E( "                       (", hexString, "H)");
        WriteOut.WriteSCE( "         (KB)         :",  KB(codeSize)           ,6);

        WriteOut.WriteSCE( "adjusted minMem (par) :", adjustedMem             ,6);
        NumberConversion.NumToString( adjustedMem, 16, hexString, 4);
        WriteOut.WriteS3E( "                       (", hexString, "H)");
        WriteOut.WriteSCE( "         (KB)         :", KB(adjustedMem)         ,6);

        StrEdit.ReplaceStr(".OVL", ".MAP", filename);
        IF FileIO.OpenFile( handle, filename) = StringIO.NoError THEN
          NewLine;
          WriteOut.WriteS2E( "Last few lines of MAP file:", "");
          NewLine;
          FileIO.SetFilePtr( handle, FileIO.FromEnd, -VAL(LONGINT, BufLen));
          StringIO.PrintMessage( FileIO.BlockRead( handle, ADR( buffer), BufLen));
          StringIO.PrintMessage( FileIO.BlockWrite( StringIO.outp, ADR(buffer), BufLen));
          NewLine;
        END;
      ELSE
        StrEdit.LeftJustify( filename, 15);
        InOut.WriteString( filename);
        InOut.WriteCard( KB(adjustedMem), 4);
        InOut.WriteCard( KB(codeSize), 4);
        InOut.WriteCard( KB(adjustedMem - codeSize), 4);
        NewLine;
      END; (* if *)
    END; (* with *)
  END;
END OvHead. (* module *)

