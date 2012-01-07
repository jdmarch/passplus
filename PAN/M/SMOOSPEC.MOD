IMPLEMENTATION MODULE SmooSpec;
(*
System:     Smooth
Last Edit:  February 9, 1992 5:01 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Define and parse smoothing specifications.

Revision History:
  February 8, 1992 - extracted from SmooCalTransform.MOD
*)
(* PMI: *)
IMPORT StrEdit, M2Strings;
(* JDM: *)
IMPORT PassError;

PROCEDURE Parse
          (     string       : ARRAY OF CHAR;              (* in *)
            VAR numSteps     : CARDINAL;                   (* out *)
            VAR codedResult  : SmoothSpecArray             (* out *)
          )                  : BOOLEAN;                    (* valid? *)
  (* If string is valid, produces a coded array which has numSteps defined. *)
  
  (* parse a smoothing specification and create smooth commands. Example: *)
  (* "M53 4253H T2"  where M53 is median 3 of 5 surrounding, (can also say *)
  (* "(5,3) for this. H is Hanning, T2 Twicing. Spaces are not significant. *)
  VAR
    length : CARDINAL;
    ch     : CHAR;
    FirstEvenSmooth : BOOLEAN; (* alternate the time shift for even smooths *)
    string2 : ARRAY [0..80] OF CHAR;   (* copy of string *)


  PROCEDURE Error( erms : ARRAY OF CHAR);
  BEGIN (* procedure Error *)
    PassError.MessageBox4( "Error in smooth specification ", string, ". ",
                           erms);
  END Error; (* procedure *)


  PROCEDURE NextChar() : CHAR;
    (* consumes and returns one character. *)
  BEGIN (* procedure NextChar *)
    ch := string2[0];
    M2Strings.Delete(string2, 0, 1);
    DEC(length);
    RETURN ch;
  END NextChar; (* procedure  *)


  PROCEDURE Digit( VAR n : CARDINAL) : BOOLEAN;
    (* consumes one character and returns numeric value if digit. *)
  BEGIN (* procedure Digit *)
    IF (length = 0) OR (NextChar() < "0") OR (ch > "9") THEN
      RETURN FALSE;
    END; (* if length *)
    n := ORD(ch) - ORD("0");
    RETURN TRUE;
  END Digit; (* procedure  *)


  PROCEDURE GetInteger( VAR n : CARDINAL) : BOOLEAN;
    (* false if no digits found at all, or number too large. *)
    (* if true, consumes all digits and terminator (which is left in ch). *)
    CONST LargestInteger = MaxSort;
    VAR
      foundDigit : BOOLEAN;
      dig : CARDINAL;
  BEGIN (* procedure GetInteger *)
    n := 0;
    foundDigit := FALSE;
    WHILE Digit( dig) DO
      (* Note: this is not an exact check; that is done elsewhere. *)
      (* This is just to prevent overflow: *)
      IF n >  LargestInteger DIV 10 THEN
        RETURN FALSE;
      END; (* if n *)
      n := 10*n + dig;
      foundDigit := TRUE;
    END; (* while Digit *)
    RETURN foundDigit;
  END GetInteger; (* procedure *)


  PROCEDURE CheckSmooth() : BOOLEAN;
    (* when parsing smooth, verify that width & focus are compatible, *)
    (* and set the operation depending on the parity of width. *)
  BEGIN (* procedure CheckSmooth *)
    WITH codedResult[numSteps] DO
      IF width > MaxSort THEN
        Error(MaxSortMessage);
        RETURN FALSE;
      END; (* if width *)
      IF focus > width THEN
        Error( "Width must not be less than focus");
        RETURN FALSE;
      END; (* if focus *)
      IF focus = 0 THEN
        Error( "Focus must be greater than zero");
        RETURN FALSE;
      END; (* if focus *)
      IF ODD(width-focus) THEN
        Error("Both width and focus must be odd, or both even");
        RETURN FALSE;
      END; (* if ODD *)
      IF width MOD 2 = 1 THEN
        operation := SmoothOdd;
      ELSIF FirstEvenSmooth THEN
        operation := SmoothEven1;
      ELSE
        operation := SmoothEven2;
      END ; (* if width *)
      FirstEvenSmooth := NOT FirstEvenSmooth;
    END; (* with codedResult *)
    RETURN TRUE;
  END CheckSmooth; (* procedure  *)


BEGIN (* procedure Parse *)
  FirstEvenSmooth := TRUE;
  StrEdit.CrunchBlanks( string);       (* for esthetics. *)
  StrEdit.CAPstr( string);
  M2Strings.Assign( string, string2);
  StrEdit.DeleteChar(" ", string2);  (* may leave a lone space char. *)
  numSteps := 0;

  IF string2[0] # " " THEN
    length := M2Strings.Length(string2);
    WHILE length > 0 DO
      INC(numSteps);
      IF numSteps > MaxSmooths THEN
        Error("Too many steps specified");
        RETURN FALSE;
      END ; (* if numSteps *)
      WITH codedResult[numSteps] DO
        CASE NextChar()  OF
            "M" :            (* OLD STYLE (SHORT) MEDIAN SPEC *)
              IF NOT ( Digit( width) AND Digit( focus))
              THEN
                Error( 'Invalid Mwf median window specification');
                RETURN FALSE;
              END ; (* if NOT *)
              IF NOT CheckSmooth() THEN
                RETURN FALSE;
              END ; (* if NOT *)
          | "(" :            (* NEW STYLE GENERAL MEDIAN SPEC *)
              IF NOT ( GetInteger(width) AND (ch =  ","  ) AND
                       GetInteger(focus) AND (ch =  ")"  )  )
              THEN
                Error( 'Invalid (www,fff) median window specification');
                RETURN FALSE
              END; (* if NOT *)
              IF NOT CheckSmooth() THEN
                RETURN FALSE;
              END ; (* if NOT *)
          | "H" :
              operation := Hanning;
          | "2".."9" :
              width := ORD(ch) - ORD("0");        (* convert digit to num *)
              focus := 2 - (width MOD 2);         (* same parity as width *)
              IF NOT CheckSmooth() THEN
                RETURN FALSE;
              END ; (* if NOT *)
          | "T" :
              operation := Reroughing;
              IF NOT (Digit( reroughCount) AND (reroughCount >= 2)) THEN
                Error( "Invalid  Tn; n must be 2 to 9");
                RETURN FALSE;
              END ; (* if NOT *)
          ELSE
              Error( "Unrecognized or out of sequence character");
              RETURN FALSE;
        END ; (* case NextChar *)
      END ; (* with codedResult *)
    END ; (* while length *)
  END ; (* if string2 *)
  RETURN TRUE;
END Parse; (* procedure *)

END SmooSpec. (* implementation module *)
(* CRC = 52411; 92 02 09 17 01 54 *)
