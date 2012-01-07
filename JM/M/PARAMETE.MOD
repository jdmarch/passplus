(*
Title   : Parameter.MOD - implementation
Copyright (c) Delta Software, 1993
LastEdit: September 8, 1993 7:59 PM 
History : 5/28/86 orginal
          5/30/86 String procedure corrected; still needs refining.
          6/28/86 YesNo added.
          November 6, 1987 - added Real.
          April 21, 1988 - added CardBetween, RealBetween;
            modified String to terminate when space (or ^char) is read,
            and not echo or include leading spaces, and have backspace.
          September 8, 1993 - use module Break2, and return unconditionally
            whenever break has happened.
            This is somewhat hasty and clumsy. It does not make sensible
            return values, so user must check BreakHasHappened.
Author  : JD March
System  : General-Purpose Library
*)

(* Handle program parameters:
   The read routines will first return any arguments from the command
   line. They will display the arguments after the prompts as if the
   user had typed the argument. This continues until the command line
   is exhausted; remaining parameters are entered by the user, terminated
   by <CR> or space.
*)

IMPLEMENTATION MODULE Parameter ;

IMPORT Break2;
FROM ASCII IMPORT esc;
FROM InOut IMPORT
  OpenInput,
  OpenOutput,
  EOL,
  termCH;
IMPORT InOut;
FROM Terminal IMPORT
  WriteString,
  WriteLn,
  Write,
  ReadString,
  Read;
FROM CardinalIO IMPORT ReadCardinal;
FROM RealInOut  IMPORT ReadReal;
IMPORT RealInOut;

VAR
  Ch     : CHAR;                     (* holds terminator *)
  
(* Prompt user for Input file name and open it. *)
PROCEDURE InputFile(Prompt, DefaultExtension : ARRAY OF CHAR);
BEGIN  (* InputFile *)
  REPEAT (* ask for input filename until valid response *)
     IF Break2.BreakHasHappened THEN RETURN END;
     WriteString(Prompt);
     OpenInput(DefaultExtension);
  UNTIL InOut.Done;
END InputFile (* procedure *);
  

(* Prompt user for Output file name and open it. *)
(***** Needs re-write. If file exists and overwrite is YES (from user),
   then old file is overwritten char by character, so can end up
   trailing after this file's data!
*)
PROCEDURE OutputFile(Prompt, DefaultExtension : ARRAY OF CHAR);
BEGIN  (* OutputFile *)
  REPEAT (* ask for output filename until valid response *)
     IF Break2.BreakHasHappened THEN RETURN END;
     WriteString(Prompt);
     OpenOutput(DefaultExtension);
  UNTIL InOut.Done;
END OutputFile (* procedure *);

(* Takes prompt message, returns Cardinal from user *)
(* Needs refining. Perhaps range check and ask again?? *)
PROCEDURE  Cardinal(Prompt : ARRAY OF CHAR; VAR Result : CARDINAL);
BEGIN (* procedure *)
  REPEAT                               (* read response until valid *)
    IF Break2.BreakHasHappened THEN RETURN END;
    WriteString(Prompt);               (* prompt user *)
    ReadCardinal(Result);              (* get response *)
    IF Break2.BreakHasHappened THEN RETURN END;
    WriteLn;
    Read(Ch);
  UNTIL (Ch # esc);
END Cardinal (* procedure *);

(* Takes prompt message, check range of Cardinal from user *)
PROCEDURE  CardBetween(Prompt : ARRAY OF CHAR; VAR Result : CARDINAL;
                       min, max : CARDINAL);
BEGIN (* procedure CardBetween *)
  REPEAT
    IF Break2.BreakHasHappened THEN RETURN END;
    Cardinal(Prompt, Result);
  UNTIL (Result >= min) AND (Result <= max);
END CardBetween; (* procedure *)
  

(* Takes prompt message, returns Real from user *)
PROCEDURE  Real(Prompt : ARRAY OF CHAR; VAR Result : REAL);
BEGIN (* procedure Real *)
  REPEAT                               (* read response until valid *)
    IF Break2.BreakHasHappened THEN RETURN END;
    WriteString(Prompt);               (* prompt user *)
    ReadReal(Result);                  (* get response *)
    IF Break2.BreakHasHappened THEN RETURN END;
    WriteLn;
  UNTIL ((termCH = " ") OR (termCH=EOL)) AND RealInOut.Done;
END Real; (* procedure  *)


(* Takes prompt message, check range of Cardinal from user *)
PROCEDURE  RealBetween(Prompt : ARRAY OF CHAR; VAR Result : REAL;
                       min, max : REAL);
  
BEGIN (* procedure RealBetween *)
  REPEAT
    IF Break2.BreakHasHappened THEN RETURN END;
    Result := 0.0;
    Real(Prompt, Result);
  UNTIL (Result >= min) AND (Result <= max);
END RealBetween; (* procedure *)


(* Takes prompt message, returns String from user *)
(* Terminates on space, Esc, or control char. Has destructive backspace. *)
PROCEDURE  String(Prompt : ARRAY OF CHAR; VAR Result : ARRAY OF CHAR);
  VAR
    h, i : CARDINAL;
  CONST
    bkspc = 10c;
BEGIN (* procedure *)
  IF Break2.BreakHasHappened THEN RETURN END;
  WriteString(Prompt);               (* prompt user *)
  i := 0;
  h := HIGH(Result);
  REPEAT
    Read(Ch);
    IF Break2.BreakHasHappened THEN RETURN END;
  UNTIL Ch # " ";
  WHILE (Ch > " ") OR (Ch=bkspc) DO
    IF Ch=bkspc THEN
      IF i > 0 THEN
        DEC(i);
        Write(bkspc);
        Write(" ");
        Write(bkspc);
      END; (* if i *)
    ELSIF i < h THEN
      Write(Ch);
      Result[i] := Ch;
      INC(i);
    END; (* if Ch *)
    Read(Ch);
    IF Break2.BreakHasHappened THEN RETURN END;
  END; (* while Ch *)
  Result[i] := 0c;
  WriteLn;
END String (* procedure *);


(* Takes prompt message, returns Boolean from user *)
PROCEDURE  YesNo(Prompt : ARRAY OF CHAR; VAR Result : BOOLEAN);
BEGIN (* procedure *)
  IF Break2.BreakHasHappened THEN RETURN END;
  WriteString(Prompt);                 (* prompt user *)
  REPEAT                               (* read response until valid *)
    IF Break2.BreakHasHappened THEN RETURN END;
    Read(Ch);                          (* get response *)
    Ch:=CAP(Ch);
  UNTIL (Ch="Y") OR (Ch="N");          (* Accept Y,y,N,n only *)
  IF Break2.BreakHasHappened THEN RETURN END;
  Write(Ch);
  WriteLn;
  Result:= Ch="Y";
END YesNo (* procedure *);

END  Parameter (* implementation module *).

(* CRC = 29257; 93 09 08 19 59 24 *)
