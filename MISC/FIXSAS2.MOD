(*
Title:   FixSAS2 - Reformat a file of sleep data output by SAS PUT.
History: 6/2/86 - adapted from FixSAS. Broken into 3 modules.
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

MODULE FixSAS2;

IMPORT Break;                          (* FOR DEBUGGING *)

FROM FixSAS2u IMPORT 
  GetParameters,
  NotifyUserOfProgress,
  NormalEndMessage;

FROM FixSAS2f IMPORT 
  BeginRecord,
  EndRecord,
  ProcessOneField;

VAR

  FieldsPerRecord,                     (* User input parameter *)
  FieldNumber : CARDINAL;              (* Indexes fields in this record *)


BEGIN (* main of FixSAS *)
  GetParameters(FieldsPerRecord);

  REPEAT  (* one loop for each record *)
    BeginRecord;
    FOR FieldNumber:=1 TO FieldsPerRecord DO
      ProcessOneField;
    END (* FOR loop of fields *);
    NotifyUserOfProgress;
  UNTIL EndRecord();                   (* process EOL; quit on EOF *)
  NormalEndMessage;
END FixSAS2.
