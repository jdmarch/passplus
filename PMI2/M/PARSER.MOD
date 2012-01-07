(*Start of JPI directives :
(*$D DATA*)
(*$M ListSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE Parser;
(* March 27, 1991  - jdm. Remove carat and bar (^|) from delimiter list so
 * that they can be used as color marks in screen compiler.
 * This would be a problem if the parser in StrLogic were in use,
 * since these are used as operators there.
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)


IMPORT GenLists;
IMPORT M2Strings;
IMPORT PosUtils;
IMPORT StrEdit;


VAR
  LineLngth: CARDINAL;

  PROCEDURE GetNextWord( InList: GenLists.GenList; VAR CurrentLine,
      CurrentIndex: CARDINAL; VAR NextWord: ARRAY OF CHAR;
      VAR Terminator: CHAR);
    (* To make this start at the beginning of the first line,
       you have to pass 0 to both CurrentLine and CurrentIndex.
       Algorithm is:
       starting from position CurrentIndex in line CurrentLine:
       skip over any blanks
       if at end of line, get a new line
       NextWord := text up to next delimiter
       If delimiter found = "(", skip any comments
       skip over any blanks
       leave index on next character
       that next character will normally not be a delimiter;
       weird conditions:
        if next char is a delimiter other than a blank,
          a null nextword will be returned next time
        if get last word on a line, index is left at the end of line
     *)
    VAR
      NextDelim, TypeCode: CARDINAL;
      dumstr: ARRAY [0..191] OF CHAR;
      QuoteChar: CHAR;

    BEGIN
      StrEdit.SetLength( NextWord, 0 );
      LineLngth := M2Strings.Length( TheLine );
      LOOP
        LOOP
          IF CurrentIndex >= LineLngth THEN
            (* we are at a line end *)
            CurrentIndex := 0;
            IF CurrentLine < GenLists.ListLength( InList) THEN
              INC( CurrentLine);
              GenLists.GetElmt( InList, CurrentLine, TheLine, TypeCode);
                (*read next line*)
              LineLngth := M2Strings.Length( TheLine );
            ELSE
              Terminator := EOF;
                (* we are at file end *)
              RETURN;
            END;
          ELSIF (TheLine[CurrentIndex] = ' ') THEN
            (* skip over blanks *)
            INC( CurrentIndex );
          ELSE
            EXIT;
              (* We are on a non-blank *)
          END;
        END;
        LastIndex := CurrentIndex;
        NextDelim := CurrentIndex;
        IF ((TheLine[NextDelim] = '"') OR (TheLine[NextDelim] = "'"))
            AND PosUtils.Present( TheLine[NextDelim], delimiters) THEN
          (*Looks like beginning of a string literal.  Find end of it.*)
          INC( CurrentIndex );
            (*Prevents copying opening quote into NextWord.*)
          QuoteChar := TheLine[NextDelim];
          REPEAT
              (* skip until come to next delimiter *)
            INC( NextDelim);
          UNTIL (NextDelim >= LineLngth) OR
                (TheLine[NextDelim] = QuoteChar);
        ELSE
          WHILE (NextDelim < LineLngth) AND
                (NOT PosUtils.Present( TheLine[NextDelim], delimiters)) DO
              (* skip until come to next delimiter *)
            INC( NextDelim);
          END;
        END;
        M2Strings.Copy( TheLine, CurrentIndex, NextDelim - CurrentIndex,
            NextWord );
        CurrentIndex := NextDelim;
        IF (CurrentIndex + 1) > LineLngth THEN
          IF CurrentLine < GenLists.ListLength(InList) THEN
            (*check to see if at list end*)
            GenLists.GetElmt( InList, CurrentLine+1, dumstr, TypeCode);
              (*get the next line: don't use TheLine, don't
                change currentline*)
            IF PosUtils.IsNextPattern( StartComment, dumstr, 0 ) THEN
              CurrentIndex := M2Strings.Pos( '(', dumstr );
              INC( CurrentLine );
              M2Strings.Assign( dumstr, TheLine );
            END;
          END;
        END;
        (* if we ended on "(", skip comments *)
        IF PosUtils.IsNextPattern( StartComment, TheLine, CurrentIndex ) THEN
          CurrentIndex := PosUtils.Positn( StartComment, TheLine,
              CurrentIndex );
          SkipComments( InList, CurrentIndex, CurrentLine);
            (* CurrentIndex points to char after ")" closing the comment *)
          IF M2Strings.Length( NextWord) > 0 THEN
            EXIT;
              (* if we got a word before we hit the comment, use it *)
          END;
        ELSE
          EXIT;
        END;
      END;
      WHILE (CurrentIndex < LineLngth ) AND
         (TheLine[ CurrentIndex] = ' ') DO
        INC( CurrentIndex);
          (* skip over blanks *)
      END;
      IF (CurrentIndex < LineLngth ) AND
        (* if on a delimiter *)
         (PosUtils.Present( TheLine[ CurrentIndex], delimiters)) THEN
        Terminator := TheLine[ CurrentIndex];
          (* return delimiter after word *)
        INC( CurrentIndex);
          (* skip over delimiter before exit *)
      ELSIF CurrentIndex >= LineLngth THEN
        (* if at end of line *)
        Terminator := EOL;
      ELSE
        (* we were terminated by a blank between words *)
        Terminator := ' ';
      END;
    END GetNextWord;


  PROCEDURE SkipComments(VAR InList: GenLists.GenList;
      VAR index, line: CARDINAL);
    (* Handles nested comments
       index passed in points to first char of a StartComment
       index passed out points to the char after EndComment *)
    VAR
      StartCmtIndex, EndCmtIndex, TypeCode,
          NestingLevel: CARDINAL;
    BEGIN
      NestingLevel := 1;
      IF index # PosUtils.Positn( StartComment, TheLine, index) THEN
        (*We weren't on a StartComment.*)
        RETURN;
      END;
      INC( index, 2 );
        (* get index past the opening comment *)
      LOOP
        StartCmtIndex := PosUtils.Positn( StartComment, TheLine, index);
          (* look for any starts of comments *)
        EndCmtIndex := PosUtils.Positn( EndComment, TheLine, index);
          (* look for any ends of comments *)
        IF (StartCmtIndex < EndCmtIndex) AND
          (* starting comment found first *)
           (StartCmtIndex <= HIGH(TheLine)) THEN
          index := StartCmtIndex + 2;
          INC( NestingLevel);
        ELSIF (EndCmtIndex <= HIGH(TheLine)) THEN
          (* ending comment found *)
          index := EndCmtIndex + 2;
          IF NestingLevel = 1 THEN
            RETURN;
          ELSE
            DEC( NestingLevel);
          END;
        ELSE
          (* no comment delimiters in line *)
          (* read next line of list *)
          IF line < GenLists.ListLength( InList) THEN
            index := 0;
            INC( line);
            GenLists.GetElmt( InList, line, TheLine, TypeCode);
            LineLngth := M2Strings.Length( TheLine );
          ELSE
            (* at end of list *)
            index := LineLngth + 1;
            RETURN;
          END;
        END;
      END;
    END SkipComments;


BEGIN
(*StrEdit.AssignStr( ' ;:(){}[]-=",.^+*/|#', delimiters );*)
  StrEdit.AssignStr( ' ;:(){}[]-=",.+*/|#', delimiters );
  StrEdit.Append( delimiters, "'");
  StrEdit.Append( delimiters, EOL);
  StrEdit.Append( delimiters, EOF);
  StrEdit.SetLength( TheLine, 0 );
  StartComment := '(*';
  EndComment := '*)';
END Parser.
(* CRC = 07281; 91 03 27 12 57 24 *)
