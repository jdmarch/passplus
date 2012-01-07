(*
Title:   FixSAS2u - User interface module of FixSAS2
History: 6/2/86 - adapt from FixSAS
         6/3/86 - MissingOutputValue defined here, not in MAIN.
                   correct EndWithMessage - add DEC(LineNumber);
Author:  jd march
System:  PANAL Conversion
Description: experimenting with breakdown of FixSAS into submodules.
*)

IMPLEMENTATION MODULE FixSAS2u;

FROM FixSAS2f IMPORT 
  MissingOutputValue,
  LineNumber,
  RecordNumber;

FROM ASCII IMPORT 
  cr;                                  (* carriage return *)
FROM CardinalIO IMPORT
  WriteCardinal;
FROM ErrorCode IMPORT                  (* Handles Return Codes to OS *)
  SetErrorCode,
  ExitToOS;
FROM InOut IMPORT
  CloseInput,
  CloseOutput;
FROM Terminal IMPORT 
  ReadString,
  WriteString,
  Write,
  WriteLn;

IMPORT Parameter;                      (* to read params from user *)

CONST
  DefaultExtension = "DAT";            (* for input, output files *)

(* End program with message and vital statistics *)
PROCEDURE  EndWithMessage(Message : ARRAY OF CHAR;
                          Level : ERRORLEVEL);
BEGIN   (* procedure *)
  CloseInput;
  CloseOutput;
  WriteString(Message);                (* overwrite count msg on screen *)
  WriteLn;
  WriteString("Input Line Number ");
  WriteCardinal(LineNumber,0);
  WriteLn;
  WriteString("Record Number ");
  WriteCardinal(RecordNumber,0);
  WriteLn;
  SetErrorCode(ORD(Level));            (* Set Error Level for Op Sys *)
  ExitToOS;                            (* exit to Operating System *)
END EndWithMessage (* procedure *);

PROCEDURE GetParameters(VAR FieldsPerRecord : CARDINAL);
BEGIN   (* procedure *)
  (* Write a program header message on terminal *)
  WriteString("Utility converts SAS PUT data file.");
  WriteLn;
  Parameter.InputFile(  "File name ", DefaultExtension);
  Parameter.OutputFile( "File name ", DefaultExtension);
  Parameter.Cardinal(   "Number of Fields> ", FieldsPerRecord);
  Parameter.String(     "Output value for missing numbers> ",
                                         MissingOutputValue);
END GetParameters (* procedure *);

PROCEDURE NotifyUserOfProgress;
BEGIN   (* procedure *)
    IF RecordNumber MOD 100 = 0 THEN   (* notify user of progress *)
      WriteCardinal(RecordNumber,0);
      WriteString(" Records processed.");
      Write(cr);                       (* leave count on same line *)
    END   (* if *);
END NotifyUserOfProgress  (* procedure *);

PROCEDURE NormalEndMessage;
BEGIN   (* procedure *)
  DEC(LineNumber);                     (* don't consider EOF to be line *)
  EndWithMessage("Normal End of Input File.", Normal);
END NormalEndMessage (* procedure *);

END FixSAS2u.
