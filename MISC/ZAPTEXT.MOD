MODULE ZapText;
(*
System:     
Last Edit:  January 28, 1991 7:31 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Remove specified string from each line in input file,
  writing resulting lines to output file.
  Ends with EOF or line with no chars on it (not even spaces.)

  Usage: zaptext infile outfile " string to zap "  (strips outer quotes)
    or : zaptext infile outfile string "to" zap  (leaves quotes)
    or : zaptext infile outfile ""string" to zap" (strips outer quotes)

Revision History:
  January 28, 1991  - new.
*)
IMPORT InitLogitech;
IMPORT Params, StringIO, M2Strings, StrEdit, StrEdit2, EnvironUtils;


VAR
  inhandle, outhandle, len : CARDINAL;
  dataLine  : ARRAY [0..200] OF CHAR;
  paramline, dumstring : ARRAY [0..200] OF CHAR;
  dumbool : BOOLEAN;


BEGIN (* module ZapText *) 
  (* command line params: *)
  IF NOT Params.GetOldFile( 1, inhandle) THEN
    RETURN
  END; (* if NOT *)
  IF NOT Params.GetNewFile( 2, outhandle) THEN
    RETURN
  END; (* if NOT *)
  EnvironUtils.GetProgParams( paramline);

  (* remove 1st 2 params (filenames) and the blanks around them. *)
  StrEdit.CutLeadingChars( " ",  paramline);
  dumbool := StrEdit2.ExtractToDelimiter( paramline, " ", dumstring);
  StrEdit.CutLeadingChars( " ",  paramline);
  dumbool := StrEdit2.ExtractToDelimiter( paramline, " ", dumstring);
  StrEdit.CutLeadingChars( " ",  paramline);
  IF  paramline[0] = '"' THEN
    len := M2Strings.Length(paramline);
    IF paramline[len-1] = '"' THEN
      paramline[len-1] := 0C;
    END; (* if paramline *)
    M2Strings.Delete( paramline, 0, 1);
  END; (* if paramline *)

  StringIO.WriteStr( StringIO.outp, '"');
  StringIO.WriteStr( StringIO.outp, paramline);
  StringIO.WriteEol( StringIO.outp, '"');

  LOOP
    StringIO.ReadStr( inhandle, dataLine);
    (***** How do we explicitly test for EOF?? *)
    IF M2Strings.Length(dataLine) = 0 THEN
      EXIT
    END; (* if M2Strings.Length *)
    StrEdit.ReplaceStr( paramline, "", dataLine);
    StringIO.WriteEol( outhandle, dataLine);
  END; (* loop  *)


END ZapText. (* module *)

