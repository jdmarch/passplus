(*
Title:   FixSAS - Reformat a file of sleep data output by SAS PUT.
History: 5/28/86 - first draft
         5/30/86 - debugging.
Author:  jd march
System:  PANAL Conversion
Description:

Program reads a file of variable length records, output by SAS PUT
under CMS, and downloaded to PC DOS. Each record is expected to have
the same number of fields. There are three types of fields, each
terminated by space or EOL.
      1. Numeric: fixed point in character form.
         Any string beginning with one of "0123456789-" is assumed to
         be numeric.
      2. Missing numeric: a single period character.
      3. String. 
         Any consecutive string fields are considered to be one field,
         and will be concatenated on output. This is acceptable for the
         PANAL and VSF files in use. It is easier because SAS's output
         makes it impossible to distinguish between 2 short strings and
         one longer string with a space in the middle.
         It is assumed that the last field in the record is not string.
         Concretely, there are two string fields in these files; one
         is the study name, which is a single string, and the other is
         subject name, which will appear as from 1 to 12 (usually about
         3 to 6) consecutive space-delimited substrings. What FixSAS
         does is simply to remove all the spaces.

Each input record is broken into lines. Consequently EOL characters are
equivalent to space characters, except that the last field of each record
must be followed by an EOL.

The output is one long line per record. No numeric conversion is performed;
numeric strings are passed through to output.  Misssing numeric fields
are output as specified in parameter. All spaces are removed from string
fields before output.

The parameter "number of fields" should count each set of consecutive
string fields as one field, as they will be output in this way.

If a string field is completely empty (just a space) the program will not
detect it and the field count will be wrong.

Parameters can be entered on the command line, or if missing from the
command line, in response to the program's prompts:
     m2  fixsas  d:file123.dat  d:file123a.dat  456  -9999
     Utility converts SAS PUT data file.
     File name in> d:file123.dat
     File name out> d:file123a.dat
     Number of fields> 456
     Output value for missing numbers> -9999

Error terminations:
         Unexpected End Of File: wrong number of fields in input.
         Invalid control characters in input: file corrupted.
         Missing End of Line: wrong number of fields in input.
After each of these messages, the line and record count is output,
and the program terminates (because probably the alignment error is
not correctable.)
*)

MODULE FixSAS;

IMPORT Break;                          (* FOR DEBUGGING *)

FROM ASCII IMPORT
  cr;                                  (* carriage return *)
FROM CardinalIO IMPORT
  WriteCardinal;
FROM ErrorCode IMPORT                  (* Handles Return Codes to OS *)
  SetErrorCode,
  ExitToOS;
FROM FileSystem IMPORT
  Again;                               (* replaces char in buffer *)
FROM InOut IMPORT
  ReadString,
  WriteString,
  WriteLn,
  CloseInput,
  CloseOutput,
  Read,
  Write,
  EOL,
  termCH,                              (* terminating character *)
  in;                                  (* data input file *)
IMPORT Terminal;                       (* using WriteString & WriteLn *)

IMPORT Parameter;                      (* to read params from user *)

CONST
  MaxString = 100;                     (* Maximum string length *)
  DefaultExtension = "DAT";            (* for input, output files *)

TYPE
  STRING = ARRAY[0..MaxString] OF CHAR;
  ERRORLEVEL = (Normal, Error);        (* for passing to Op Sys *)

VAR
  Ch: CHAR;                            (* Holds input temporarily *)

  FieldsPerRecord,                     (* User input parameter *)
  FieldNumber,                         (* Indexes fields in this record *)
  LineNumber,                          (* Counts lines in input file *)
  RecordNumber  : CARDINAL;            (* Counts records in input/output *)

  DataString,                          (* Passed from input to output *)
  MissingOutputValue : STRING;         (* User parameter *)

  PreviousInputType,                   (* Categories of input data *)
  InputType : (None, Numeric, Missing, String);

  ProgramEndLevel : ERRORLEVEL;        (* Error Level to Op Sys *)


(* End program with message and vital statistics *)
PROCEDURE  EndWithMessage(Message : ARRAY OF CHAR; Level : ERRORLEVEL);
BEGIN   (* procedure *)
  CloseInput;
  CloseOutput;
  Terminal.WriteString(Message);       (* overwrite count msg on screen *)
  Terminal.WriteLn;
  Terminal.WriteString("Input Line Number ");
  WriteCardinal(LineNumber,0);
  Terminal.WriteLn;
  Terminal.WriteString("Record Number ");
  WriteCardinal(RecordNumber,0);
  Terminal.WriteLn;
  SetErrorCode(ORD(Level));            (* Set Error Level for Op Sys *)
  ExitToOS;                            (* exit to Operating System *)
END EndWithMessage (* procedure *);

BEGIN (* main of FixSAS *)
  (* Write a program header message on terminal *)
  Terminal.WriteString("Utility converts SAS PUT data file.");
  Terminal.WriteLn;
  Parameter.InputFile(  "File name ", DefaultExtension);
  Parameter.OutputFile( "File name ", DefaultExtension);
  Parameter.Cardinal(   "Number of Fields> ", FieldsPerRecord);
  Parameter.String(     "Output value for missing numbers> ",
                                         MissingOutputValue);
  (* All parameters have now been read *)


  LineNumber:=1;                       (* counts lines in input file *)
  RecordNumber:=0;                     (* counts records in input/output *)
  REPEAT  (* one loop for each record *)
    INC(RecordNumber);                 (* keep record count *)
    InputType := None;                 (* before first field in record *)
    FOR FieldNumber:=1 TO FieldsPerRecord DO
      (* The following loop is only repeated for consecutive strings,
         to prevent the field number being incremented then.
      *)
      LOOP
        ReadString(DataString);  (* read input data *)
        IF in.eof THEN                 (* Test for EOF (error) *)
          EndWithMessage(
            "Unexpected End Of File: wrong number of fields in input.",
            Error);
        END (* IF EOF *);
        IF DataString[0]=0c THEN       (* test for empty string *)
          EndWithMessage(
            "Invalid control characters in input: file corrupted.", Error);
        END   (* if *);

        (* skip spaces and EOLs, counting lines. If any EOLs skipped, *)
        (* then termCH will be set to EOL.                            *)
        Ch:=termCH;                    (* terminator of string *)
        LOOP                           (* until non-space, non-EOL *)
          IF Ch=EOL THEN
            termCH:=EOL;               (* for checking at EOR *)
            INC(LineNumber);
          ELSIF Ch # " " THEN          
            EXIT;
          END   (* if *);
          Read(Ch);
        END (* loop *);
        Again(in);                     (* retain the non-space/EOL char *)
        
        (* Find out what kind of field has been read *)
        PreviousInputType:=InputType;  (* Keep type of previous field *)
        CASE DataString[0] OF
          "0".."9", "-" :
            InputType:= Numeric; |
          "." :
            InputType:= Missing;
        ELSE
            InputType:= String;
        END  (* case *);

        (* Process according to field type. *)
        (* If this is a string following another string, concatenate
           them (no space preceding this) and do not exit from LOOP,
           so field number will not be incremented.
        *)
        IF (PreviousInputType=String) AND (InputType=String) THEN
          WriteString(DataString);
        ELSE (* normal field, not a continuation of a string field *)
          (* No leading space needed before first output field: *)
          IF FieldNumber>1  THEN
            Write(" ");
          END; (* IF *)
          IF InputType=Missing THEN
            WriteString(MissingOutputValue);
          ELSE                         (* Pass input data to output *)
            WriteString(DataString);
          END   (* IF missing*);
          EXIT;                        (* from loop consecutive strings *)
        END   (* IF consecutive string*);
      END (* LOOP for consecutive string processing *)
    END (* FOR loop of fields *);

    WriteLn;                           (* terminate output record *)
    IF RecordNumber MOD 100 = 0 THEN   (* notify user of progress *)
      WriteCardinal(RecordNumber,0);
      Terminal.WriteString(" Records processed.");
      Terminal.Write(cr);              (* leave count on same line *)
    END   (* if *);
    IF termCH # EOL THEN               (* EOL must follow last field *)
      EndWithMessage(
        "Missing End of Line: wrong number of fields in input.", Error);
    END   (* if *);
    Read(Ch);                          (* test if EOF is next *)
    Again(in);                         (* Save the  character just read *)
  UNTIL in.eof;                        (* quit when input EOF *)

  (* Adjust line number; e.g. on a 1-line file, EOF comes on "line 2",
     but we want the message to the user to say "line 1" for clarity.
  *)
  DEC(LineNumber);
  EndWithMessage("Normal end of input file.",Normal);
END FixSAS.
