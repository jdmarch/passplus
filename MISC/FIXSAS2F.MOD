(*
Title:   FixSAS2f - File I/O module of FixSAS2
History: 6/2/86, adapted from FixSAS
         6/3/86, experimenting with module structure.
Author:  jd march
System:  PANAL Conversion
Description: 
This module contains the procedure ProcessIO, which transfers data from
input file to output file with processing; also the modules BeginRecord
and EndRecord which are auxiliary to ProcessIO.
*)

IMPLEMENTATION MODULE FixSAS2f;

FROM FixSAS2u IMPORT 
  ERRORLEVEL,                          (* TYPE of return to OS *)
  EndWithMessage;                      (* Termination routine *)

FROM FileSystem IMPORT
  Again;                               (* replaces char in buffer *)
FROM InOut IMPORT
  ReadString,
  WriteString,
  WriteLn,
  Read,
  Write,
  EOL,
  termCH,                              (* terminating character *)
  in;                                  (* data input file *)

VAR
  Ch: CHAR;                            (* Holds input temporarily *)

  DataString : STRING;                 (* Passed from input to output *)

  PreviousInputType,                   (* Categories of input data *)
  InputType : (None, Numeric, Missing, String);

PROCEDURE ProcessOneField ;
BEGIN   (* procedure *)
  (* The following loop is only repeated for consecutive strings;
     these are considered to be one field; the loop ensures that
     this procedure will only return once per field.
  *)
  LOOP
    ReadString(DataString);            (* read input data *)
    IF in.eof THEN                     (* Test for EOF (error) *)
      EndWithMessage(
        "Unexpected End Of File: wrong number of fields in input.",
        Error);
    END (* IF EOF *);
    IF DataString[0]=0c THEN           (* test for empty string *)
      EndWithMessage(
        "Invalid control characters in input: file corrupted.", Error);
    END   (* if *);

    (* skip spaces and EOLs, counting lines. If any EOLs skipped, *)
    (* then termCH will be set to EOL.                            *)
    Ch:=termCH;                        (* terminator of string *)
    LOOP                               (* until non-space, non-EOL *)
      IF Ch=EOL THEN
        termCH:=EOL;                   (* for checking at EOR *)
        INC(LineNumber);
      ELSIF Ch # " " THEN          
        EXIT;                          (* have found non-space-or-EOL *)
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
    (* If this is a string following another string, concatenate them
       (no space preceding this) and stay in LOOP to get next string.
    *)
    IF (PreviousInputType=String) AND (InputType=String) THEN
      WriteString(DataString);
    ELSE (* normal field, not a continuation of a string field *)
      (* No leading space needed before first output field: *)
      IF PreviousInputType # None  THEN
        Write(" ");
      END; (* IF *)
      IF InputType=Missing THEN
        WriteString(MissingOutputValue);
      ELSE                         (* Pass input data to output *)
        WriteString(DataString);
      END   (* IF missing*);
      RETURN;                          (* no LOOP if not consec strings *)
    END   (* IF consecutive string*);
  END (* LOOP for consecutive string processing *)
END ProcessOneField  (* procedure *);

PROCEDURE BeginRecord;
BEGIN   (* procedure *)
  INC(RecordNumber);
  InputType:=None;
END BeginRecord (* procedure *);

(* check for input EOL, write output EOL; returns TRUE on input EOF *)
PROCEDURE EndRecord() : BOOLEAN;
BEGIN   (* procedure *)
  WriteLn;
  IF termCH # EOL THEN               (* EOL must follow last field *)
    EndWithMessage(
      "Missing End of Line: wrong number of fields in input.", Error);
  END   (* if *);
  RETURN  in.eof;
END EndRecord (* procedure *);

BEGIN (* module initialization *)
  RecordNumber:=0;
  LineNumber:=1;
END FixSAS2f.
