IMPLEMENTATION MODULE PickList;
(*
Copyright (c) Delta Software, 1995-1999. All rights reserved.
System:     Repertoire extension
Last Edit:  January 23, 1999 9:27PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Graphic mode pick lists

Revision History:
  April 18, 1996 - new.
  April 22, 1996 - add default param to ReadFilename.
  August 14, 1997 - extract most of proc ChooseFromPickList to new module
    TextPick.
  January 23-24, 1999 - fix Y2K sorting buglet in ComparePickLines: now sorts
    from 1980 to 2079.
    Also fix Y2K bug in SetFileTime: would have overflowed in year 2028.
*)
IMPORT SYSTEM;
IMPORT TimeDate;
IMPORT M2Strings, ListUtils, GenLists, StrConv, StrEdit, Drectory,
  StringIO, PosUtils, VWindows;
IMPORT ScrnTypes, DspFiles;
IMPORT DTMonText, PassTypes, PassError, Environ2, TextPick;

CONST
(* Specs for directory pick list: *)
  GenericDirFrame = "GenericFilePickBox";
  NameWidth = 12;
  SizeWidth = 10;
  TimeWidth = 17;
  SpacingWidth = 2;
  Spacing = "  ";
  LineWidth = NameWidth + SizeWidth + TimeWidth + 3 * SpacingWidth;
  TimeOffset = NameWidth + SizeWidth + 2 * SpacingWidth;

TYPE
  PickLineType = ARRAY [0..LineWidth] OF CHAR;

VAR
  (* used for global (static) storage during ReadFilename. *)
  filePickList : GenLists.GenList;

PROCEDURE ChooseFromPickList
          (     frame        : ScrnTypes.DisplayFrame; (* in^out *)
                frameName    : ScrnTypes.AFrameName;   (* in *)
                margin       : CARDINAL;               (* in - not incl box *)
                headStr1     : ARRAY OF CHAR;          (* in *)
                headStr2     : ARRAY OF CHAR;          (* in *)
                list         : GenLists.GenList;       (* in *)
            VAR result       : CARDINAL          (* out - position chosen *)
          )                  : BOOLEAN;          (* out - any selected? *)
  (* Frame must have been init'd, and list must be a list of strings.
    The user gets to pick one, whose position in list is returned,
    or false if none selected.
  *)
  CONST
    PickPrompt =
" Please select from the window above, or press Escape to cancel the command.";

BEGIN (* procedure ChooseFromPickList *)
  DTMonText.PromptMessage( PickPrompt);
  RETURN TextPick.ChooseFromPickList( frame, frameName, margin,
                                      headStr1, headStr2, list, result);
END ChooseFromPickList;


PROCEDURE SetFileTime
          ( VAR dirInfo : Drectory.FileInfoRec;  (* in *)
            VAR dateTime : TimeDate.Time         (* out *)
          );
  (**** SetFileTime lifted from PDDMulti.SetFileTimeAndSize. Should extract. *)
BEGIN
  dateTime.day := dirInfo.day +
                  32 * (dirInfo.month + 16 * (dirInfo.year MOD 100)); (* Y2K *)
  dateTime.minute   := dirInfo.minute + 60 * dirInfo.hour;
  dateTime.millisec := 1000 * dirInfo.second;
END SetFileTime;


PROCEDURE AddFileToPickList( info : Drectory.FileInfoRec) : BOOLEAN;
  VAR
    pickLine : PickLineType;
    tempStr  : ARRAY [0..TimeWidth] OF CHAR;
    time : TimeDate.Time;

  PROCEDURE Append;
  BEGIN
    StrEdit.Append( pickLine, tempStr);
    StrEdit.Append( pickLine, Spacing);
  END Append;

BEGIN
  M2Strings.Assign( info.name, pickLine);
  StrEdit.LeftJustify( pickLine, NameWidth+SpacingWidth);
  (**** See PDDMulti.AppendFileSize for comma insertion code. *)
  StrConv.LongIntegerToStr( info.size, SizeWidth, tempStr);
  Append;
  SetFileTime( info, time);
  TimeDate.TimeToString( time, tempStr);
  Append;
  GenLists.ListInsert( pickLine, GenLists.StrCode, filePickList, 1);
  RETURN TRUE;
END AddFileToPickList;


PROCEDURE ComparePickLines
          ( ad1 : SYSTEM.ADDRESS; sz1 : CARDINAL;
            ad2 : SYSTEM.ADDRESS; sz2 : CARDINAL
          )     : INTEGER;
  TYPE
    PTime = POINTER TO ARRAY [0..TimeWidth-1] OF CHAR;
  VAR
    p1, p2 : PTime;
    c1, c2 : CHAR;
BEGIN
  p1 := PTime( ad1 + TimeOffset);      (**** COERCION *)
  p2 := PTime( ad2 + TimeOffset);      (**** COERCION *)
  c1 := p1^[0];
  c2 := p2^[0];
  IF c1 <> c2 THEN
    (* Perform Y2k adjustment; valid from 1980 through 2079. *)
    IF c1 < "8" THEN
      INC(c1, 10);
    END;
    IF c2 < "8" THEN
      INC(c2, 10);
    END;
    RETURN M2Strings.CompareStr( c2, c1);
  ELSE
    RETURN M2Strings.CompareStr( p2^, p1^);
  END; (* if *)
END ComparePickLines;


PROCEDURE ReadFilename
          (     prompt       : ARRAY OF CHAR;   (* in *)
                default      : ARRAY OF CHAR;   (* in - when filename blank *)
            VAR filename     : ARRAY OF CHAR    (* in/out *)
          )                  : BOOLEAN;         (* out - user entered *)
  (* Display the prompt and the current value of filename.
   Allows user to edit the string and press Enter.
   Then if contains wildcard character, displays list of matching files,
   for user to select one (in which case, puts it back in the edit line
   for user to select or modify).
   Default should be a wildcard, though this is not checked. When the
   user presses enter on a blank filename, this default is substituted.
   Returns TRUE (and filename) if user entered (or selected) a filename.
  *)
  VAR
    erms : StringIO.ErrorMessage;
    length, resultPos : CARDINAL;
    filePicked : PickLineType;

  PROCEDURE RunPickList() : BOOLEAN;
    VAR
      ok : BOOLEAN;
  BEGIN
    IF (Drectory.FindFiles( filename, AddFileToPickList) = StringIO.NoError)
        AND (GenLists.ListLength( filePickList) > 0)
    THEN
      GenLists.ShellSortList( filePickList, ComparePickLines);
      VWindows.ClearScreen;
      ok := ChooseFromPickList( DspFiles.MainFrame, GenericDirFrame,
                                SpacingWidth, filename, "", filePickList,
                                resultPos);
      VWindows.ClearScreen;
      RETURN ok;
    END;
    RETURN FALSE;
  END RunPickList;


BEGIN
  LOOP
    IF NOT DTMonText.ReadString( prompt, filename, PassTypes.LongFileNameLen)
    THEN
      RETURN FALSE;
    END;
    StrEdit.CrunchBlanks( filename);
    length := M2Strings.Length( filename);
    IF length = 0 THEN
      M2Strings.Assign( default, filename);
    END;
    IF (length = 0) OR (PosUtils.BreakPoint( filename, length, "*?") < length)
    THEN
      (* includes wildcards, so try pick list *)
      GenLists.NewList( filePickList);
      IF RunPickList() THEN
        Environ2.RemoveFilenameFromPath( filename);
        ListUtils.GetStr( filePickList, resultPos, filePicked);
        StrEdit.SetLength( filePicked, NameWidth);
        StrEdit.CutTrailingChars( " ", filePicked);
        StrEdit.Append(filename, filePicked);
      ELSE
        PassError.Beep;
      END;
      GenLists.DisposeList( filePickList);
    ELSIF Environ2.ValidFilename( filename, erms) THEN
      RETURN TRUE;
    ELSE
      PassError.Beep;
    END;
  END;
END ReadFilename;

END PickList.
(* CRC = 22846; 99 01 24 15 59 50 *)