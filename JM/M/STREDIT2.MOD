IMPLEMENTATION MODULE StrEdit2;
(*
Copyright (c) Delta Software, 1986-2000. All rights reserved.
System:			Repertoire Extensions
Last Edit:  May 26, 2000 7:17PM
Author:			Jonathan March
Language:		Logitech Modula-2

Description:	String editing functions

Revision History:
  November 5, 1986 - ExtractToDelimiter
  March 4, 1987 - make target empty on FALSE return.
  May 3, 1987  - add IsAlpha, IsNumeric, IsAlphaNumeric
  June 5, 1988 - CountChar. Remove IsAlpha, IsNumeric (now in PosUtils).
  June 21, 1988 - EqualCAP.
  February 26, 1990 - CardinalToZeroStr. Replace Strings with M2Strings.
  September 18, 1990 - Concat4.
  April 12, 1996 - force stack check on in Concat4, b/c of the
    danger of overflow passing long strings by VALUE. (Also save a
    little stack by using Assign/Append instead of Concat.)
	May 26, 2000 - ExtractNextToken (from SmoSubst.MOD).
*)
  FROM M2Strings IMPORT Delete, Pos,Copy, Length, Assign;
  FROM StrConv  IMPORT CardinalToStr;
  FROM StrEdit  IMPORT SetLength, CAPstr, ReplaceStr, Append, CutLeadingChars;
  FROM PosUtils IMPORT IsAlphaChar, IsNumericChar, Positn, Equal;

  PROCEDURE ExtractToDelimiter( VAR source : ARRAY OF CHAR;
                                delim : ARRAY OF CHAR;
                                VAR target : ARRAY OF CHAR)
                              : BOOLEAN;
  (* takes the portion of SOURCE that precedes DELIM (all of SOURCE if *)
  (* not found), puts it in TARGET, and deletes it and the delimiter from *)
  (* SOURCE *)
    VAR
      DelimPos : CARDINAL;
  BEGIN (* procedure ExtractToDelimiter *)
    IF Length(source) = 0 THEN
      SetLength( target, 0);
      RETURN FALSE
    END ; (* if Length *)
    DelimPos := Pos( delim, source);
    Copy(   source, 0, DelimPos, target);
    Delete( source, 0, DelimPos);        (* delete up to delimiter *)
    Delete( source, 0, Length(delim));   (* delete delimiter if any *)
    RETURN TRUE
  END ExtractToDelimiter; (* procedure  *)


	PROCEDURE ExtractNextToken( VAR source, target : ARRAY OF CHAR;
                              switchCheck : BOOLEAN ) : BOOLEAN;
		(* trims leading blanks, then extracts the next token. If the trimmed source
		 	begins with a single or double quote, then the token extends to the next
		 	occurence of the matching quote char (the enclosing quotes are removed).
		 	If the trimmed source begins with a switch character, and switchCheck is
		 	true, then the token is empty. Otherwise, the token is terminated by the
		  next space.
			The token will always be successfully terminated by end of the string.
			The token and quotes, if any, are removed from the source string.
      Returns false only if the token is missing (an empty quote pair
      returns true with an empty target result).
		*)
    CONST
      BlankChar  = " ";
      SwitchChar = "/";          (* begins general Pass Plus switches. *)
      SingleQuote = "'";
      DoubleQuote = '"';
    VAR
      terminator : CHAR;
	BEGIN
    target[0] := 0C;
    CutLeadingChars( BlankChar, source);
    terminator := BlankChar;
    CASE source[0] OF
        0C : RETURN FALSE;
      | SwitchChar :
          IF switchCheck THEN
            RETURN FALSE;
          END;
      | SingleQuote, DoubleQuote :
          terminator := source[0];
          Delete( source, 0, 1);
      ELSE ;
    END;
    IF NOT ExtractToDelimiter( source, terminator, target) THEN
      (* source is empty, so was either blank or just one quote char. *)
      RETURN FALSE;
    END;
    RETURN TRUE;
	END ExtractNextToken;


  PROCEDURE IsAlphaNumeric( c : CHAR) : BOOLEAN;
  BEGIN (* procedure IsAlphaNumeric *)
    RETURN IsAlphaChar(c) OR IsNumericChar(c);
  END IsAlphaNumeric; (* procedure  *)


  PROCEDURE CountChar( c : CHAR; VAR str : ARRAY OF CHAR) : CARDINAL;
    (* how many times does character occur in string? *)
    VAR
      p, count, pastEnd : CARDINAL;
  BEGIN (* procedure CountChar *)
    count := 0;
    p := 0;
    pastEnd := HIGH(str) + 1;
    REPEAT
      p := Positn( c, str, p) + 1;
      INC(count);
    UNTIL p >= pastEnd;
    IF p # pastEnd THEN
      DEC(count);
    END; (* if p=pastEnd *)
    RETURN count;
  END CountChar; (* procedure *)


  PROCEDURE EqualCAP( str1, str2 : ARRAY OF CHAR) : BOOLEAN;
    (* case-insensitive test of string equality. *)
  BEGIN (* procedure EqualCAP *)
    CAPstr( str1);
    CAPstr( str2);
    RETURN Equal( str1, str2);
  END EqualCAP; (* procedure *)


  PROCEDURE CardinalToZeroStr( num, width : CARDINAL;
            VAR str : ARRAY OF CHAR);
    (* Convert Cardinal to string with leftmost zero characters *)
  BEGIN (* procedure CardinalToZeroStr *)
    CardinalToStr( num, width, str);
    ReplaceStr(" ", "0", str);
  END CardinalToZeroStr; (* procedure *)

  (*$S+*) (* fpr long strings passed by value. *)
  PROCEDURE Concat4( s1, s2, s3, s4 : ARRAY OF CHAR; VAR dest : ARRAY OF CHAR);
    (* Concatenate 4 strings, put result in dest. *)
  BEGIN (* procedure Concat4 *)
    Assign( s1,  dest);
    Append( dest, s2);
    Append( dest, s3);
    Append( dest, s4);
  END Concat4; (* procedure *)
  (*$S=*)

END  StrEdit2. (* implementation module *)
(* CRC = 22348;100 05 26 19 17 12 *)
