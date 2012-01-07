MODULE ParmFix;
(*
System:			Batch file utility
Last Edit:  September 11, 1990 2:30 PM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 3

Description:	
  For use in batch files. Sends its input to a DOS secondary
  command processor, except when the character "^" appears in
  its input; then it deletes the character preceding it.
  Can be used, for example, like this:
    for %f in (  *.sym ) do parmfix red %f^^^.def d
  which will, for example, when it finds the file PROG.SYM,
  execute the command RED PROG.DEF D.
  This is useful for twiddling known filenames or extensions, also
  for use with the next option.

  When the characters "~X" (tilda X) are encountered, where X is any
  character, will delete backwards until an X is found; will not delete
  the X (unless you follow with a ^). This is useful for deleting
  extensions or filenames from pathnames.

  When the characters "!X" (are encountered, where X is any
  character, will search back until it finds the X, then will delete
  it and everything before it (up to but not including a space).
  This is useful for deleting pathnames from filenames.

  Note: None of the options will delete spaces, since they process
  one command line parameter at a time.

Revision History:
  September 24, 1987 - first draft.
  September 11, 1990 - Add ~ and ! features

*)
(* Logitech: *)
FROM Strings IMPORT Delete, Length, Pos;
FROM ErrorCode IMPORT SetErrorCode;
FROM Exec IMPORT DosCommand;

(* Repertoire: *)
FROM StrEdit IMPORT Append, AssignStr;
FROM EnvironUtils IMPORT ParsedParam;

VAR
  commStr      : ARRAY [0..80] OF CHAR;
  parmStr,
  thisParm     : ARRAY [0..120] OF CHAR;
  parmNum      : CARDINAL;
  ch, match    : CHAR;
  len, posi    : CARDINAL;
  delcount     : CARDINAL;
  backcount    : CARDINAL;
  okDos : BOOLEAN;

BEGIN (* module	*) 
  IF ParsedParam( 1, commStr) THEN
    AssignStr(" ", parmStr);
    parmNum := 2;
    WHILE ParsedParam( parmNum, thisParm) DO
      INC( parmNum);
      len := Length( thisParm);
      posi := 0;
      WHILE posi < len DO
        ch := thisParm[posi];
        IF ch="^" THEN
          IF posi = 0 THEN
            delcount := 1;      (* only the ^ will be zapped. *)
          ELSE
            delcount := 2;      (* zap ^ and its predecessor. *)
          END; (* if posi *)
        ELSIF (ch="~") OR (ch="!") THEN
          INC(posi);      (* the ~ and its successor (if any) will be zapped *)
          IF posi = len THEN
            delcount := 1;       (* no following character. do nothing *)
          ELSE
            backcount := 2;
            (* get the match character from the next char. *)
            match := thisParm[posi];
            WHILE (posi>=backcount) AND (thisParm[posi-backcount] # match) DO
              INC(backcount);
            END; (* while posi>0 *)
            IF ch="!" THEN
              (* This was a !, so we want to delete up to the chars we passed *)
              Delete( thisParm, 0, posi+1-backcount);       (* may be 0 chars *)
              posi := backcount-1;
              delcount := 2;
            ELSE
              (* This was a ~, so we want to delete the chars we passed. *)
              delcount := backcount;
            END; (* if ch="!" *)
          END; (* if posi *)
        ELSE
          delcount := 0;
        END; (* if ch="^" *)
        INC(posi);
        IF delcount > 0 THEN
          DEC(posi, delcount);
          Delete( thisParm, posi, delcount);
          DEC(len, delcount);
        END; (* if delcount *)
      END; (* while posi *)
      Append( parmStr, thisParm);
      Append( parmStr, " ");
    END ; (* while ParsedParm *)
    DosCommand( commStr, parmStr, okDos);
    IF NOT okDos THEN
      SetErrorCode( 1);
    END ; (* if NOT *)
  END ; (* if ParsedParm *)
END  ParmFix. (* main module *)
(* CRC = 17649; 90 09 11 14 30 40 *)
