IMPLEMENTATION MODULE PDDMulti;
(*
Copyright (c) Delta Software, 1993-1999. All rights reserved.
System:     PASS PLUS
Last Edit:  January 24, 1999 4:24PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Permits multiple scoring files for one PASS digitization group.
  Multiple subjects may be in the same group, and there may be multiple
  scoring files for each subject.

  GenLists implementation. List of subjects, each of which contains
  a list of open files and a list of disk files.

  **** It would be desirable to have the file list include the comment from
  ***  first page so user could see it before loading the file. Not done yet.

Revision History:
  November 5-11, 1993 - new
  November 11-13, 1993 - add calls to CheckForPirate and Corruption.
    Text calls to DigScope are now to DTMonText. Add file size in pick list.
    Better error handling in proc Open.
  November 15, 1993 - protect pick list against getting too long (scrolling
    frame not yet supported).
  December 5, 1993 - try warble for save reminder, instead of beep.
  April 2, 1994 - import ShortFileName and ScoreCode from PassTypes.
    Use new ChannelTempInfoType.subjectSeqNum, and .scorePathName
  October 11, 1994 - add subjSeqNum output param to proc GetScoreFileInfo.
  December 8, 1994 - remove 11/15/93 change which protected pick list
    against getting too long (scrolling frame is now supported).
  December 13, 1994 - VWindows.CurrentWindow no longer exists.
  December 14, 1994 - remove text attribute parameter from proc
    CreateImageElement.
  December 23, 1994 - when there is room, move path name over filename
    position in header of file pick list.
  January 28, 1995 - use Logitech TimeDate for file date format & conversion.
  April 18, 1996 - extract ChooseFromPickList to new module PickList.
  January 24, 1999 - Y2K fixes: In proc SetFileTimeAndSize, take MOD of year
    to avoid overflow in year 2028 (we thereby lose century info).
    In proc DateSortProc, compensate for the loss of century info by
    assuming that the year sort order is 1980 to 2079.
*)
IMPORT SYSTEM, TimeDate;
IMPORT Drectory, GenLists, ListUtils, PosUtils, M2Strings, StrEdit, StringIO,
  StrConv, Numbers, LowLevel, Speaker,
  InputManager, ScrnTypes, ScrnUtl2, DspFiles, FramePainter, ControlUtils;
IMPORT OvlTermProc, PassError, StrEdit2, PickList;
IMPORT PassTypes, DTConfig, DTChannels, PDDScore, DTMonText, PassBegEnd;

CONST
  ScoreFileSuffix =     "S.DBF";
  ScoreFileWildcard = "??S.DBF";
  CommentFileSuffix =   "C.DBF";

  (* format of score filename is ggggAxxS. *)
  GroupNumberLength = 4;                                   (* gggg in example *)
  SubjSeqLength     = 1;                                   (* A in example *)
  CodePosInFilename = GroupNumberLength + SubjSeqLength;   (* pos of xx *)
  SubjSeq0CharOrd   = ORD("A") - 1;
  PickFromFileFrame = "PDDPickFromFile";
  PickFromOpenFrame = "PDDPickFromOpen";

  DateTimeLen       = 17;    (* module TimeDate format: yy-mm-dd hh:mm:ss *)
  ShortDateTimeLen  = 14;    (* with the seconds deleted *)

TYPE
  SubjectInfo =
    RECORD
      (* the following don't change after initialization: *)
      selfPosInList : CARDINAL;        (* elem # in subject list. *)
      firstChannel  : PassTypes.ChannelRange;
      subjectLabel  : DTChannels.SubjectLabelType;
      subjectID     : DTChannels.SubjectIDType;
      filePath      : PassTypes.LongFileName; (* includes backslash *)
      subjSeqChar   : CHAR;             (* used as part of file name. *)
      fileList      : GenLists.GenList; (* files on disk *)
      openList      : GenLists.GenList; (* files open *)
      (* the following changes once only: *)
      dirWasRead    : BOOLEAN;          (* has fileList been set up? *)
      (* The following can change only when this subject is current: *)
      currRecNum    : CARDINAL;         (* element # in openList, 0 if none. *)
    END;

  RecordInfo =
    (* for each open score file (in openList; also has entry in fileList). *)
    RECORD
      sNight        : PDDScore.ScoredNight;
      scoreCode     : PassTypes.ScoreCode;
    END; (* record  *)

  FileInfo =
    (* for each score file which exists for a subject (in fileList). *)
    RECORD
      scoreCode : PassTypes.ScoreCode;
      dateTime  : TimeDate.Time;
      size      : LONGINT;
      open      : BOOLEAN;    (* in openList too? *)
    END; (* record  *)

VAR
  choiceFrame    : ScrnTypes.DisplayFrame;       (* used for pick lists. *)
  groupNumStr    : ARRAY [0..5] OF CHAR;
  subjectList    : GenLists.GenList;
  currentSubject : SubjectInfo;
  (* The only time that there is no current record is if there are
    no files open for the current subject. If some file is open, then some
    record must be current (i.e. currentSubject.currRecNum # 0).
  *)
  currentRecord  : RecordInfo;


(* ---------------------- utility procedures ------------------------------*)

PROCEDURE Beep;
BEGIN
  PassError.Beep;
END Beep;

PROCEDURE CopyAndFill( VAR inStr, outStr : ARRAY OF CHAR);
  (* copy from inStr to outStr, and fill outStr with blanks (no 0C at end). *)
  CONST
    Blank = " ";
  VAR
    i : CARDINAL;
BEGIN
  M2Strings.Assign( inStr, outStr);
  FOR i := M2Strings.Length( outStr) TO HIGH(outStr) DO
    outStr[i] := Blank;
  END;
END CopyAndFill;


(* ------------- end of utility procedures ------------------------------*)


(* -------------------- list access procedures ---------------------------*)

PROCEDURE NoCurrentRecord;
  (* probably redundant, but keeping things clean. *)
BEGIN
  PDDScore.SetNightNIL( currentRecord.sNight);
  currentRecord.scoreCode := "";
  currentSubject.currRecNum := 0;
END NoCurrentRecord;


PROCEDURE IsARecordCurrent() : BOOLEAN;
BEGIN
  RETURN currentSubject.currRecNum # 0;
END IsARecordCurrent;



PROCEDURE NumberOfSubjects() : CARDINAL;
BEGIN
  RETURN GenLists.ListLength( subjectList);
END NumberOfSubjects;


PROCEDURE NumberOfRecordsOpenForSubject( VAR subjInfo :SubjectInfo) : CARDINAL;
BEGIN
  RETURN GenLists.ListLength( subjInfo.openList);
END NumberOfRecordsOpenForSubject;


PROCEDURE NumberOfRecordsOpenForCurrentSubject() : CARDINAL;
BEGIN
  RETURN NumberOfRecordsOpenForSubject( currentSubject);
END NumberOfRecordsOpenForCurrentSubject;


PROCEDURE NumberOfFilesForCurrentSubject() : CARDINAL;
BEGIN
  RETURN GenLists.ListLength( currentSubject.fileList);
END NumberOfFilesForCurrentSubject;


PROCEDURE GetSubjectInfoFromList( n : CARDINAL; VAR info : SubjectInfo);
  VAR
    dumType : CARDINAL;
BEGIN
  GenLists.GetElmt( subjectList, n, info, dumType);
END GetSubjectInfoFromList;


PROCEDURE GetNewCurrentSubjectFromList( n : CARDINAL);
BEGIN
  GetSubjectInfoFromList( n, currentSubject);
END GetNewCurrentSubjectFromList;


PROCEDURE ReplaceSubjectInfoInList( VAR info : SubjectInfo);
  (* knows its position in the list from selfPosInList. *)
BEGIN
  GenLists.ListReplace( info, 0, subjectList, info.selfPosInList);
END ReplaceSubjectInfoInList;


PROCEDURE ReplaceCurrentSubjectInList;
BEGIN
  ReplaceSubjectInfoInList( currentSubject);
END ReplaceCurrentSubjectInList;



PROCEDURE GetRecordInfoFromList
          ( VAR subjInfo     : SubjectInfo;      (* in *)
                n            : CARDINAL;         (* in *)
            VAR recInfo      : RecordInfo        (* out *)
          );
  VAR
    dumType : CARDINAL;
BEGIN
  GenLists.GetElmt( subjInfo.openList, n, recInfo, dumType);
END GetRecordInfoFromList;


PROCEDURE GetNewCurrentRecordFromList( n : CARDINAL);
  (* Sets currRecNum accordingly, and saves subject info back to list *)
BEGIN
  IF n = 0 THEN
    NoCurrentRecord;
  ELSE
    GetRecordInfoFromList( currentSubject, n, currentRecord);
    currentSubject.currRecNum := n;
  END;
  ReplaceCurrentSubjectInList;
END GetNewCurrentRecordFromList;


PROCEDURE CreateNewRecordAndMakeCurrent( VAR info : RecordInfo);
  (* also updates currRecNum, and saves subject info back to list. *)
BEGIN
  GenLists.ListInsert( info, 0, currentSubject.openList, 1);
  currentRecord  := info;
  currentSubject.currRecNum := 1;
  ReplaceCurrentSubjectInList;
END CreateNewRecordAndMakeCurrent;


PROCEDURE ReplaceRecordInfoInList( n : CARDINAL; VAR info : RecordInfo);
  (* Caller should sort list if date/time has changed. *)
BEGIN
  GenLists.ListReplace( info, 0, currentSubject.openList, n);
END ReplaceRecordInfoInList;


PROCEDURE DeleteRecordFromList( n : CARDINAL);
BEGIN
  GenLists.ListDelete( currentSubject.openList, n, 1);
END DeleteRecordFromList;


PROCEDURE InsertFileInfoInList( VAR info : FileInfo);
  (* inserts at head of list. Caller should sort list after all inserted. *)
BEGIN
  GenLists.ListInsert( info, 0, currentSubject.fileList, 1);
END InsertFileInfoInList;


PROCEDURE ReplaceFileInfoInList( n : CARDINAL; VAR info : FileInfo);
  (* Caller should sort list if date/time has changed. *)
BEGIN
  GenLists.ListReplace( info, 0, currentSubject.fileList, n);
END ReplaceFileInfoInList;


PROCEDURE GetFileInfoFromList( n : CARDINAL; VAR info : FileInfo);
  VAR
    dumType : CARDINAL;
BEGIN
  GenLists.GetElmt( currentSubject.fileList, n, info, dumType);
END GetFileInfoFromList;


PROCEDURE FindRecordMatchingCode
          (     scoreCode    : PassTypes.ScoreCode;
            VAR recSeq       : CARDINAL
          )                  : BOOLEAN;
  (* For the current subject, find the open record which matches scoreCode. *)
  VAR
    i     : CARDINAL;
    pInfo : POINTER TO RecordInfo;
    dumSiz, dumTyp : CARDINAL;
BEGIN
  FOR i := 1 TO NumberOfRecordsOpenForCurrentSubject() DO
    GenLists.GetElmtAdr( currentSubject.openList, i,  pInfo, dumSiz, dumTyp);
    IF PosUtils.Equal( pInfo^.scoreCode, scoreCode) THEN
      recSeq := i;
      RETURN TRUE;
    END;
  END; (* for *)
  RETURN FALSE;
END FindRecordMatchingCode;


PROCEDURE FindFileMatchingCode
          (     scoreCode    : PassTypes.ScoreCode;
            VAR fileSeq      : CARDINAL
          )                  : BOOLEAN;
  (* For the current subject, find the file which matches scoreCode. *)
  VAR
    i     : CARDINAL;
    pInfo : POINTER TO FileInfo;
    dumSiz, dumTyp : CARDINAL;
BEGIN
  FOR i := 1 TO NumberOfFilesForCurrentSubject() DO
    GenLists.GetElmtAdr( currentSubject.fileList, i,  pInfo, dumSiz, dumTyp);
    IF PosUtils.Equal( pInfo^.scoreCode, scoreCode) THEN
      fileSeq := i;
      RETURN TRUE;
    END;
  END; (* for *)
  RETURN FALSE;
END FindFileMatchingCode;


PROCEDURE MarkCurrentFileAsNotOpen;
  VAR
    dumbool   : BOOLEAN;
    fileSeq   : CARDINAL;
    fileInfo  : FileInfo;
BEGIN
  dumbool := FindFileMatchingCode( currentRecord.scoreCode, fileSeq);
  IF NOT dumbool THEN HALT END;
  GetFileInfoFromList( fileSeq, fileInfo);
  IF NOT fileInfo.open THEN HALT END;
  fileInfo.open := FALSE;
  ReplaceFileInfoInList( fileSeq, fileInfo);
END MarkCurrentFileAsNotOpen;


PROCEDURE ConstructScoreFilename
          ( subjSeqChar : CHAR;
            scoreCode : PassTypes.ScoreCode;
            VAR scoreName : ARRAY OF CHAR);
  (* Of the form ggggAxxS.DBF *)
BEGIN
  StrEdit2.Concat4( groupNumStr, subjSeqChar,  scoreCode,
                    ScoreFileSuffix, scoreName);
END ConstructScoreFilename;


PROCEDURE ConstructFullFilenames( scoreCode : PassTypes.ScoreCode;
                              VAR scoreName, commentName : ARRAY OF CHAR);
  (* Of the form d:\path\ggggAxxS.DBF and d:\path\gggAxxC.DBF *)
BEGIN
  StrEdit2.Concat4( currentSubject.filePath, groupNumStr,
                    currentSubject.subjSeqChar,  scoreCode,
                    scoreName);
  M2Strings.Assign( scoreName, commentName);
  StrEdit.Append( scoreName, ScoreFileSuffix);
  StrEdit.Append( commentName, CommentFileSuffix);
END ConstructFullFilenames;


PROCEDURE DateSortProc( a1 : SYSTEM.ADDRESS; sz1 : CARDINAL;
                    a2 : SYSTEM.ADDRESS; sz2 : CARDINAL) : INTEGER;
  (* used in proc SortFileList as a Comparator procedure.
    Yields a descending date sort (returns -1 if a1^ > a2^, etc.)
  *)
  TYPE
    PFI = POINTER TO FileInfo;
  VAR
    p1, p2 : PFI;
    y1, y2 : CARDINAL;
BEGIN (* procedure DateSortProc *)
  p1 := PFI(a1);
  p2 := PFI(a2);
  (*  Y2K FIX - assume year sort order is 1980 - 2079. *)
  y1 := p1^.dateTime.day DIV 512;
  y2 := p2^.dateTime.day DIV 512;
  IF y1 <> y2 THEN
    IF y1 < 80 THEN
      INC(y1, 100);
    END;
    IF y2 < 80 THEN
      INC(y2, 100);
    END;
    IF y1 > y2 THEN
      RETURN -1
    END;
    RETURN 1;
  ELSE
    RETURN TimeDate.CompareTime(p2^.dateTime, p1^.dateTime)
  END; (* if *)
END DateSortProc; (* procedure *)


PROCEDURE SortFileList;
  (* Sorts by date/time, newest first. *)
BEGIN
  GenLists.ShellSortList( currentSubject.fileList, DateSortProc);
END SortFileList;


PROCEDURE ScoreCodeCharOK( ch : CHAR) : BOOLEAN;
BEGIN
  RETURN
    PosUtils.IsAlphaChar(   ch) OR
    PosUtils.IsNumericChar( ch);
END ScoreCodeCharOK;



(* ------------- end of list access procedures ---------------------------*)


(* ------------------- high level procedures ---------------------------*)

PROCEDURE Init() : BOOLEAN;
  (* sets to a subject (usually first), with no scoring file open. *)
  VAR
    chan      : PassTypes.ChannelRange;
    subjInfo  : SubjectInfo;
    subjCount : CARDINAL;
    prevSubjSeqNum : CARDINAL;
    tempInfo  : DTChannels.ChannelTempInfoType;
BEGIN
  ScrnTypes.InitDisplayFrame( choiceFrame);
  M2Strings.Copy( DTConfig.COI.GroupName, 0, GroupNumberLength, groupNumStr);
  StrEdit.ReplaceStr( " ", "0", groupNumStr);
  GenLists.NewList( subjectList);
  subjCount := 0;
  prevSubjSeqNum := 0;
  subjInfo.subjectID := "";         (* to trigger comparison below *)
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    WITH DTChannels.CHI.ChannelInfo[chan] DO     (* OCH *)
      IF OCH.wantedNow THEN
      (**** Skipping chans could mean that subj 2 might be encountered before
       ***  subj 1. But not if each subject is forced to be all or nothing.
      *)
        DTChannels.GetChanTemp( chan, tempInfo);
        (* is this the first channel for this subject? *)
        IF tempInfo.subjectSeqNum > prevSubjSeqNum THEN
          prevSubjSeqNum := tempInfo.subjectSeqNum;
          INC(subjCount);
          subjInfo.selfPosInList:= subjCount;
          subjInfo.firstChannel := chan;
          CopyAndFill( tempInfo.subjectLabel, subjInfo.subjectLabel);
          CopyAndFill( tempInfo.subjectID,    subjInfo.subjectID);
          subjInfo.filePath := tempInfo.scorePathName;
          subjInfo.subjSeqChar  := CHR(SubjSeq0CharOrd + prevSubjSeqNum);
          GenLists.NewList( subjInfo.fileList);
          GenLists.NewList( subjInfo.openList);
          subjInfo.dirWasRead   := FALSE;
          subjInfo.currRecNum   := 0;
          GenLists.ListInsert( subjInfo, 0, subjectList, subjCount);
        END; (* if NOT *)
      END; (* if och *)
    END; (* with *)
  END;
  (**** If we allowed montages of only some channels, then the following
   ***  error check would not be appropriate: *)
  IF subjCount # DTConfig.COI.NumSubjectsInGroup  THEN (*** Appropriate?? *)
    PassError.MessageBox1(
      "Corrupted mailbox file: number of distinct subjects is wrong");
    DisposeAll;
    Beep;
    RETURN FALSE;
  END; (* if subjCount *)
  GetNewCurrentSubjectFromList( 1);
  NoCurrentRecord;
  OvlTermProc.Install( DisposeAll);
  RETURN TRUE;
END Init;


PROCEDURE DisposeAll;
  VAR
    sn, fn : CARDINAL;
BEGIN
  ScrnUtl2.CloseDisplayFrame( choiceFrame);
  FOR sn := 1 TO NumberOfSubjects() DO
    GetNewCurrentSubjectFromList( sn);
    FOR fn := 1 TO NumberOfRecordsOpenForCurrentSubject() DO
      GetNewCurrentRecordFromList( fn);
      PDDScore.CloseNight( currentRecord.sNight)
    END; (* for fn *)
    GenLists.DisposeList( currentSubject.openList);
    GenLists.DisposeList( currentSubject.fileList);
  END; (* for sn *)
  GenLists.DisposeList( subjectList);
END DisposeAll;


PROCEDURE GetScoreFileInfo
          ( VAR scoredRec    : PDDScore.ScoredNight;       (* out *)
            VAR subjectLabel : DTChannels.SubjectLabelType;(* out *)
            VAR subjSeqNum   : CARDINAL;                   (* out (1+) *)
            VAR scoreCode    : PassTypes.ScoreCode;        (* out *)
            VAR scoreFileName: ARRAY OF CHAR               (* out *)
          )                  : BOOLEAN;                    (* out - any? *)
  (* returns identification info for current scoring file if any.
     subjectLabel & subjSeqNum are always defined even if no score file open.
  *)
BEGIN
  subjectLabel  := currentSubject.subjectLabel;
  subjSeqNum    := ORD(currentSubject.subjSeqChar) - SubjSeq0CharOrd;
  IF NOT IsARecordCurrent() THEN
    RETURN FALSE;
  END;
  scoredRec     := currentRecord.sNight;
  scoreCode     := currentRecord.scoreCode;
  ConstructScoreFilename( currentSubject.subjSeqChar, scoreCode, scoreFileName);
  RETURN TRUE;
END GetScoreFileInfo;


PROCEDURE SetFileTimeAndSize
          ( VAR dirInfo : Drectory.FileInfoRec;  (* in *)
            VAR fileInfo: FileInfo               (* in/out *)
          );
BEGIN
  (**** The following is based on the data format in module TimeDate. *)
  fileInfo.dateTime.day := dirInfo.day +
                   32 * (dirInfo.month + 16 * (dirInfo.year MOD 100)); (* Y2K *)
  fileInfo.dateTime.minute   := dirInfo.minute + 60 * dirInfo.hour;
  fileInfo.dateTime.millisec := 1000 * dirInfo.second;
  fileInfo.size   := dirInfo.size;
END SetFileTimeAndSize;


PROCEDURE AddDirFileToList( VAR dirInfo : Drectory.FileInfoRec);
  (* After adding file(s), sort the list. *)
  VAR
    fileInfo : FileInfo;
BEGIN
  (* extract scoreCode from (naked) filename. *)
  M2Strings.Copy(    dirInfo.name, CodePosInFilename,
                     PassTypes.ScoreCodeLen, fileInfo.scoreCode);
  fileInfo.open   := FALSE;
  SetFileTimeAndSize( dirInfo, fileInfo);
  InsertFileInfoInList( fileInfo);
END AddDirFileToList;


PROCEDURE ReadFileInfoFromDir
          ( scoreCode : PassTypes.ScoreCode;
            VAR fileInfo : FileInfo);
  VAR
    dirInfo  : Drectory.FileInfoRec;
    filename, filename2 : PassTypes.LongFileName;
BEGIN
  ConstructFullFilenames( scoreCode, filename, filename2);
  IF Drectory.FindFirstFile( filename, dirInfo) # StringIO.NoError THEN
    HALT;                    (* where did the file go? *)
  END;
  SetFileTimeAndSize( dirInfo, fileInfo);
END ReadFileInfoFromDir;


PROCEDURE AddNewFileToList( scoreCode : PassTypes.ScoreCode);
  (* ok if file already exists (it's overwritten), but it should not be open. *)
  VAR
    fileSeq  : CARDINAL;
    info     : FileInfo;
BEGIN
  ReadFileInfoFromDir( scoreCode, info);
  info.scoreCode := scoreCode;
  info.open      := TRUE;
  IF FindFileMatchingCode( scoreCode, fileSeq) THEN
    ReplaceFileInfoInList( fileSeq, info);
    SortFileList;
  ELSE
    InsertFileInfoInList( info);       (* newest, so no sort needed. *)
  END;
END AddNewFileToList;


PROCEDURE UpdateCurrentFileDirInfo;
  VAR
    fileSeq : CARDINAL;
    dumbool : BOOLEAN;
    info    : FileInfo;
BEGIN
  dumbool := FindFileMatchingCode( currentRecord.scoreCode, fileSeq);
  IF NOT dumbool THEN HALT END;
  GetFileInfoFromList( fileSeq, info);
  IF NOT info.open THEN HALT END;
  ReadFileInfoFromDir( currentRecord.scoreCode, info);
  ReplaceFileInfoInList( fileSeq, info);
  SortFileList;
END UpdateCurrentFileDirInfo;


PROCEDURE CreateFileListForSubject;
  (* only does work once for each subject; after this, the list is maintained
    dynamically.
  *)
  VAR
    wildcardName : PassTypes.LongFileName;
    dirFileInfo  : Drectory.FileInfoRec;
BEGIN
  IF currentSubject.dirWasRead THEN
    RETURN;
  END;
  DTMonText.PromptMessage( "  Checking disk. Please wait...");
  StrEdit2.Concat4( currentSubject.filePath,     groupNumStr,
                    currentSubject.subjSeqChar, ScoreFileWildcard,
                    wildcardName);
  IF Drectory.FindFirstFile( wildcardName, dirFileInfo) = StringIO.NoError THEN
    REPEAT
      IF dirFileInfo.attribute *
         Drectory.ModeSet{Drectory.HiddenFile, Drectory.SystemFile,
                          Drectory.VolumeLabelFile, Drectory.SubdirectoryFile}
         = Drectory.ModeSet{}
      THEN
        AddDirFileToList( dirFileInfo);
      END;
    UNTIL Drectory.FindNextFile( dirFileInfo) # StringIO.NoError;
    SortFileList;
  END; (* if Drectory.FindFirstFile *)
  currentSubject.dirWasRead := TRUE;
  ReplaceCurrentSubjectInList;
END CreateFileListForSubject;


PROCEDURE CreateFilePickList( VAR list : GenLists.GenList);
  (* From the information in the file list for the current subject,
    create a pick list: a genlist containing strings for display to
    the user, where each string identifies a scoring file.
  *)
  VAR
    i : CARDINAL;
    info : FileInfo;
    str : ARRAY [0..80] OF CHAR;
    filename : PassTypes.ShortFileName;
    dateTimeStr : ARRAY [0..DateTimeLen] OF CHAR;

  PROCEDURE Append( str2 : ARRAY OF CHAR);
  BEGIN
    StrEdit.Append( str, str2);
  END Append;

  PROCEDURE AppendFileSize( size : LONGINT);
    (* at present adds 9 characters to output string: 1,234,567 *)
    CONST
      Thou = 1000L;
      Mill = Thou * Thou;
      MaxDigits = 7;
      MaxCommas = 2;
      MaxChars = MaxDigits + MaxCommas;
      CommaSpacing = 3;
      Comma  = ",";
      Blank  = " ";
      Blank2 = "  ";
    VAR
      numStr : ARRAY [0..MaxChars] OF CHAR;
  BEGIN
    StrConv.LongIntegerToStr( size, MaxDigits, numStr);
    IF size >= Thou THEN
      M2Strings.Insert(   Comma, numStr, MaxDigits - CommaSpacing);
      IF size >= Mill THEN
        M2Strings.Insert( Comma, numStr, MaxDigits - 2*CommaSpacing);
      ELSE
        M2Strings.Insert( Blank, numStr, 0);
      END
    ELSE
      M2Strings.Insert( Blank2, numStr, 0);
    END;
    Append( numStr);
  END AppendFileSize;


BEGIN
  GenLists.NewList( list);
  FOR i := 1 TO NumberOfFilesForCurrentSubject() DO
    GetFileInfoFromList( i, info);
    ConstructScoreFilename( currentSubject.subjSeqChar, info.scoreCode,
                            filename);
    StrEdit2.Concat4( "    ", info.scoreCode, "     ", filename, str);
    IF info.open THEN
      Append( "  Yes  ");
    ELSE
      Append( "   -   ");
    END;
    TimeDate.TimeToString( info.dateTime, dateTimeStr);
    M2Strings.Delete( dateTimeStr, ShortDateTimeLen,
                      DateTimeLen - ShortDateTimeLen);
    Append( dateTimeStr);
    AppendFileSize( info.size); (* millions are VERY unlikely, so no space. *)
    Append( " ");
    GenLists.ListInsert( str, GenLists.StrCode, list, i);
  END; (* for i *)
END CreateFilePickList;


PROCEDURE OpenScoreFile() : BOOLEAN;
  (* Asks user to select from all score files for current subject.
    If file selected is already open, just switches to it.
    Otherwise, opens the file as a new scored record, and switches to it
    but does not close the currently opened score file.
    Returns false if no change.
  *)
  CONST
    Margin = 8;
    PickFromFileHead =
  (*=======================================================*)
   "Score code   Filename   Open?   Last saved       Size";
  (*    XX     0123AXXS.DBF  Yes  95-01-28 23:59__234,567 *)
  (*1234  12345            123 123                         1 *)
  (*=======================================================*)
  (*123456789-123456789-123456789-123456789-123456789-123*)
    SizeOfPickHead = 53;
    BlanksBeforeFilename = 13;

  WrongFileStructureMsg =
"Either the scoring or comment databases has the wrong structure. Press Escape";

  VAR
    fileSeq     : CARDINAL;
    newFileInfo : FileInfo;

  PROCEDURE PickFromFileList() : BOOLEAN;
    VAR
      pickList : GenLists.GenList;
      picked   : BOOLEAN;
      filePathHeader : ARRAY [0..SizeOfPickHead-1] OF CHAR;
  BEGIN
    CreateFileListForSubject;
    CreateFilePickList( pickList);
    M2Strings.Assign(currentSubject.filePath, filePathHeader);
    IF M2Strings.Length( filePathHeader) <
       (SizeOfPickHead - BlanksBeforeFilename)
    THEN
      StrEdit.InsertTimes( " ", filePathHeader, 0, BlanksBeforeFilename);
    END;
    picked := PickList.ChooseFromPickList(
                  choiceFrame, PickFromFileFrame, Margin,
                  filePathHeader, PickFromFileHead, pickList, fileSeq);
    GenLists.DisposeList( pickList);
    RETURN picked;
  END PickFromFileList;


  PROCEDURE SwitchToOpenFile() : BOOLEAN;
    (* Returns false if no change. *)
    VAR
      recSeq  : CARDINAL;
      dumbool : BOOLEAN;
  BEGIN
    (* since a file is open, we are guaranteed that currentRecord is defined. *)
    IF NOT IsARecordCurrent() THEN HALT END;
    IF PosUtils.Equal( newFileInfo.scoreCode, currentRecord.scoreCode) THEN
      RETURN FALSE;          (* no change. *)
    END;
    dumbool := FindRecordMatchingCode( newFileInfo.scoreCode, recSeq);
    IF NOT dumbool THEN HALT END; (* since file is open, there must be record *)
    GetNewCurrentRecordFromList( recSeq);
    RETURN TRUE;
  END SwitchToOpenFile;


  PROCEDURE OpenFileFromDisk() : BOOLEAN;
    VAR
      filename, filename2 : PassTypes.LongFileName;
      createIfBad : BOOLEAN;
      dumStr : CHAR;
      newRecInfo  : RecordInfo;
      dumbool : BOOLEAN;

    PROCEDURE TryAgain( whichStr : ARRAY OF CHAR) : BOOLEAN;
      VAR
        str : ARRAY [0..100] OF CHAR;
    BEGIN
      createIfBad := TRUE;
      M2Strings.Concat( whichStr,
                " is missing or damaged. Recreate it as a new file", str);
      Beep;
      RETURN DTMonText.YesOrNo( str);
    END TryAgain; (* procedure *)

  BEGIN (* procedure OpenFileFromDisk *)
    (* This file is not open. Open it. *)
    ConstructFullFilenames( newFileInfo.scoreCode, filename, filename2);
    createIfBad := FALSE;
    LOOP
      DTMonText.PromptMessage("  Opening and reading scoring file. Please wait...");
      CASE PDDScore.Open( newRecInfo.sNight, filename, filename2, createIfBad)
      OF
          PDDScore.OpenOK:
            EXIT;
        | PDDScore.NoScoreFile:
            IF NOT TryAgain( "Scoring database") THEN RETURN FALSE END;
        | PDDScore.NoCommentFile:
            IF NOT TryAgain( "Comment database") THEN RETURN FALSE END;
        | PDDScore.WrongFileStructure:
            dumStr := " ";
            Beep;
            dumbool := DTMonText.ReadString( WrongFileStructureMsg, dumStr, 1);
            RETURN FALSE;
        | PDDScore.NoMemory: (**** Not implemented. *)
            Beep;
            RETURN FALSE;
      END;
    END; (* loop  *)
    newRecInfo.scoreCode := newFileInfo.scoreCode;
    CreateNewRecordAndMakeCurrent( newRecInfo);

    newFileInfo.open := TRUE;
    IF createIfBad THEN
      ReadFileInfoFromDir( newFileInfo.scoreCode, newFileInfo);
    END;
    ReplaceFileInfoInList( fileSeq, newFileInfo);
    SortFileList;
    RETURN TRUE;
  END OpenFileFromDisk; (* procedure *)

BEGIN (* procedure OpenScoreFile *)
  IF NOT PickFromFileList() THEN
    RETURN FALSE;
  END;
  GetFileInfoFromList( fileSeq, newFileInfo);
  IF newFileInfo.open THEN
    RETURN SwitchToOpenFile();
  END;
  RETURN OpenFileFromDisk();
END OpenScoreFile;


PROCEDURE Save;
  (* Saves the current record, and update the date/time info in fileInfo. *)
BEGIN
  DTMonText.PromptMessage( "  Saving scoring file. Please wait...");
  IF PassBegEnd.CheckForPirate() THEN PassError.Corruption; END;
  PDDScore.Save(  currentRecord.sNight);
  UpdateCurrentFileDirInfo;
END Save;


PROCEDURE AskWithNumChanges( n : CARDINAL; str : ARRAY OF CHAR) : BOOLEAN;
  (* string can be up to 53 chars long. *)
  VAR
    promptStr : ARRAY [0..80] OF CHAR;

  PROCEDURE Append(str : ARRAY OF CHAR);
  BEGIN
    StrEdit.Append( promptStr, str);
  END Append;

BEGIN
  StrConv.CardinalToStr( n, 1, promptStr);       (* up to 5 chars *)
  IF n = 1 THEN
    Append( " page is");
  ELSE
    Append( " pages are");                       (* 10 chars *)
  END;
  Append( " unsaved in ");                       (* 12 chars *)
  Append( str);
  RETURN DTMonText.YesOrNo( promptStr);           (* 18 chars *)
END AskWithNumChanges;             (* total here = 45 char: room for 53. *)


PROCEDURE IsSaveDesired() : BOOLEAN;
  (* Ask the user whether to save. If irrelevant or answer no, return false. *)
  VAR
    nChanged : CARDINAL;
BEGIN
  IF NOT IsARecordCurrent() THEN
    RETURN FALSE;
  END;
  nChanged := PDDScore.NumberChangedPages( currentRecord.sNight);
  IF nChanged = 0 THEN
    RETURN FALSE;
  END;
  Speaker.Noise( Speaker.Warble, Speaker.Low, Speaker.Short);
  RETURN AskWithNumChanges( nChanged, "this record. Do you want to save now");
                                      (* 36 chars *)
END IsSaveDesired; (* procedure *)


PROCEDURE GetNewScoreCode( VAR scoreCode : PassTypes.ScoreCode) : BOOLEAN;
  (* Returns false if user cancelled, else returns a code which is not
    presently open, and if it is already a file, is ok to destroy.
  *)
  CONST
    InitialPrompt =
"Enter a two-character Score Code to identify the new scoring file within this subject night: ";
    BadEntry =
"Enter a Score Code containing exactly two characters (A-Z, or 0-9), or press Escape to cancel: ";
    OpenedPrompt =
" already exists and is open. Enter a different Score Code or press Escape to cancel: ";
    FileExistsPrompt =
" already exists. Type DESTROY to destroy the existing file, or press Enter to try again: ";
    ConfirmDestroy = "DESTROY";
  VAR
    prompt : ARRAY [0..100] OF CHAR;
    fileSeq : CARDINAL;
    fileInfo : FileInfo;
    readStr  : ARRAY [0..7] OF CHAR;
BEGIN
  prompt := InitialPrompt;
  scoreCode := "";
  LOOP
    IF NOT DTMonText.ReadString( prompt, scoreCode, PassTypes.ScoreCodeLen)
    THEN
      EXIT;          (* user pressed escape. *)
    ELSE
      StrEdit.CAPstr( scoreCode);
      IF NOT (ScoreCodeCharOK( scoreCode[0]) AND ScoreCodeCharOK( scoreCode[1]))
      THEN
        Beep;
        prompt := BadEntry;
      ELSIF NOT FindFileMatchingCode( scoreCode, fileSeq) THEN
        RETURN TRUE;       (* good code, does not exist already. *)
      ELSE
        (* this file already exists. Is it open now? *)
        Beep;
        GetFileInfoFromList( fileSeq, fileInfo);
        IF fileInfo.open THEN
          (* can't use this score code; just try again. *)
          M2Strings.Concat( scoreCode, OpenedPrompt, prompt);
        ELSE
          (* File exists, but is not open *)
          M2Strings.Concat( scoreCode, FileExistsPrompt, prompt);
          readStr := "";
          IF NOT DTMonText.ReadString( prompt, readStr, 0) THEN
            EXIT;   (* user pressed escape *)
          ELSE
            StrEdit.CAPstr( readStr);
            StrEdit.CrunchBlanks( readStr);
            IF PosUtils.EqualVal( readStr, ConfirmDestroy) THEN
              RETURN TRUE;   (* ok to overwrite it. *)
            END; (* if PosUtils.EqualVal *)
          END; (* if NOT *)
          prompt := InitialPrompt;
        END; (* if fileInfo.open *)
      END; (* if NOT *)
    END; (* if NOT *)
  END; (* loop *)
  RETURN FALSE;
END GetNewScoreCode;


PROCEDURE SaveAs() : BOOLEAN;
  (* Asks user to pick a new name for the current scored record.
    If successful, the old file is no longer open, though it is
    still on the disk. Returns false if no change.
  *)
  VAR
    nChanged  : CARDINAL;
    scoreCode : PassTypes.ScoreCode;
    filename, filename2 : PassTypes.LongFileName;
BEGIN
  IF NOT IsARecordCurrent() THEN
    Beep;
    RETURN FALSE;
  END;
  nChanged := PDDScore.NumberChangedPages( currentRecord.sNight);
  IF nChanged # 0 THEN
    Beep;
    IF NOT AskWithNumChanges( nChanged,
                             "the existing file. OK to proceed with save As")
    THEN
      RETURN FALSE;
    END;
  END;
  IF NOT GetNewScoreCode( scoreCode) THEN
    RETURN FALSE;
  END;
  ConstructFullFilenames( scoreCode, filename, filename2);
  DTMonText.PromptMessage( "  Saving as new scoring file. Please wait...");
  IF NOT PDDScore.SaveAs( currentRecord.sNight, filename, filename2) THEN
    Beep;
    RETURN FALSE;
  END;
  AddNewFileToList( scoreCode);      (* may replace existing record. *)

  MarkCurrentFileAsNotOpen;  (* based on currentRecord.scoreCode *)

  (* update the score code in the current record *)
  currentRecord.scoreCode := scoreCode;
  ReplaceRecordInfoInList( currentSubject.currRecNum, currentRecord);
  (* there is no change needed in subject info. *)
  RETURN TRUE;
END SaveAs;


PROCEDURE NewScoreFile() : BOOLEAN;
  (* Opens a new scored record and asks user to name it as a new scored
    file. (as in SaveAs). Returns false if no change.
  *)
  VAR
    newRecord : RecordInfo;
    filename, filename2 : PassTypes.LongFileName;
BEGIN
  CreateFileListForSubject;
  IF NOT GetNewScoreCode( newRecord.scoreCode) THEN
    RETURN FALSE;
  END;
  ConstructFullFilenames( newRecord.scoreCode, filename, filename2);
  IF NOT PDDScore.NewNight( newRecord.sNight, filename, filename2) THEN
    Beep;
    RETURN FALSE;            (* never happens, at present. *)
  END;
  AddNewFileToList( newRecord.scoreCode);      (* may replace existing record. *)

  CreateNewRecordAndMakeCurrent( newRecord);
  RETURN TRUE;
END NewScoreFile;


PROCEDURE CloseScoreFile() : BOOLEAN;
  (* Closes the current scoring file. If there are other open score files
    for this subject, switches to one of them.
    Otherwise, switches to no open file for this subject.
    Returns false if no file was open or command cancelled.

    Implementation: switches to next open file, or cycle back to first.
  *)
  CONST
    ConfirmPrompt =
"All unsaved pages will be lost when this scoring record is closed. Are you sure";
  VAR
    nRecs   : CARDINAL;
BEGIN
  IF NOT IsARecordCurrent() THEN
    Beep;
    RETURN FALSE;
  END;
  IF (PDDScore.NumberChangedPages( currentRecord.sNight) # 0) AND
     NOT DTMonText.YesOrNo( ConfirmPrompt)
  THEN
    RETURN FALSE;
  END;
  PDDScore.CloseNight( currentRecord.sNight);

  MarkCurrentFileAsNotOpen;
  DeleteRecordFromList( currentSubject.currRecNum);

  (* now set a new current record if possible *)
  nRecs := NumberOfRecordsOpenForCurrentSubject();
  IF currentSubject.currRecNum > nRecs THEN
    (* we closed the last record, so cycle back to the start if possible. *)
    IF nRecs = 0 THEN
      NoCurrentRecord;
      ReplaceCurrentSubjectInList;
      RETURN TRUE;           (* closed ok, but nothing to replace it yet. *)
    END; (* if nRecs *)
    currentSubject.currRecNum := 1;
  END;
  GetNewCurrentRecordFromList( currentSubject.currRecNum);
  RETURN TRUE;
END CloseScoreFile;


PROCEDURE ChangeScoreFile() : BOOLEAN;
  (* Asks user to select which open score file is to be current for
    this subject. Returns true if a new score file is selected.

    **** Implementation: for now, just rotates to next score record.
  *)
  VAR
    nRecs : CARDINAL;
    newRec : CARDINAL;
BEGIN
  nRecs := NumberOfRecordsOpenForCurrentSubject();
  IF nRecs <= 1 THEN
    Beep;
    RETURN FALSE;
  END;
  IF NOT IsARecordCurrent() THEN HALT END;
  IF currentSubject.currRecNum < nRecs THEN
    newRec := currentSubject.currRecNum + 1;
  ELSE
    newRec := 1;             (* cycle from end of list back to start *)
  END;
  GetNewCurrentRecordFromList( newRec);
  RETURN TRUE;
END ChangeScoreFile;


PROCEDURE ChangeSubject() : BOOLEAN;
  (* Asks user to select which subject (within the group) is to be scored
    next. Returns true if a new subject is selected. The same score file
    (if any) will be visible as when the subject was last selected.
  *)
  VAR
    nSubjects  : CARDINAL;
    newSubject : CARDINAL;
BEGIN
  nSubjects := NumberOfSubjects();
  IF nSubjects = 1 THEN
    Beep;
    RETURN FALSE;
  END;
  IF currentSubject.selfPosInList < nSubjects THEN
    newSubject := currentSubject.selfPosInList + 1;
  ELSE
    newSubject := 1;         (* cycle from end of list back to start. *)
  END;
  GetNewCurrentSubjectFromList( newSubject);
  GetNewCurrentRecordFromList( currentSubject.currRecNum);
  RETURN TRUE;
END ChangeSubject;


PROCEDURE PickFromOpenScoreFiles() : BOOLEAN;
  (* Asks user to select from all open score files for all subjects.
    Also permits user to "Save" or "Close" any open file.
    Returns true if user selects a different one.
  *)
  CONST
    Margin = 11;
  (*================================================== *)
    PickFromOpenHead1 =
   "               Score                Last  Unsaved";
    PickFromOpenHead2 =
   " Subject       Code     Filename    Page   Pages";
  (* 123456789012   XX    0123AXXS.DBF _XXXX  __XXX    *)
  (*1            123  1234            1     12     12 *)
  (*================================================== *)
    NSBeforeSubj = 1;
    NSBeforeCode = 3;
    NSBeforeFile = 4;
    NSBeforeLast = 1;
    NSBeforeUnsaved = 2;
    NSAtEnd         = 2;

  VAR
    iSub, iRec  : CARDINAL;
    pickList    : GenLists.GenList;
    nPicks      : CARDINAL;
    subjectInfo : SubjectInfo;
    recordInfo  : RecordInfo;
    pickSeq     : CARDINAL;

  PROCEDURE AddRecordToPickList;
    CONST
      Digits = 5;
    VAR
      str1 : ARRAY [0..80] OF CHAR;
      filename : PassTypes.ShortFileName;

    PROCEDURE AppendSpaces( nSpaces : CARDINAL);
    BEGIN
      StrEdit.InsertTimes( " ", str1, M2Strings.Length( str1), nSpaces);
    END AppendSpaces;

    PROCEDURE Append( nSpaces : CARDINAL; VAR str : ARRAY OF CHAR);
    BEGIN
      AppendSpaces( nSpaces);
      StrEdit.Append( str1, str);
    END Append;

    PROCEDURE AppendCard( nSpaces, n : CARDINAL);
      VAR
        numstr : ARRAY [0..Digits] OF CHAR;
    BEGIN
      StrConv.CardinalToStr( n, Digits, numstr);
      IF n = 0 THEN
        numstr[Digits-1] := "-";
      END;
      Append( nSpaces, numstr);
    END AppendCard;

  BEGIN
    ConstructScoreFilename( subjectInfo.subjSeqChar, recordInfo.scoreCode,
                            filename);
    str1 := "";
    Append( NSBeforeSubj, subjectInfo.subjectLabel);
    Append( NSBeforeCode, recordInfo.scoreCode);
    Append( NSBeforeFile, filename);
    AppendCard(NSBeforeLast, PDDScore.GetNumPages( recordInfo.sNight));
    AppendCard(NSBeforeUnsaved, PDDScore.NumberChangedPages(recordInfo.sNight));
    AppendSpaces( NSAtEnd);
    INC( nPicks);
    GenLists.ListInsert( str1, GenLists.StrCode, pickList, nPicks);
  END AddRecordToPickList;

BEGIN (* procedure PickFromOpenScoreFiles *)
  GenLists.NewList( pickList);
  nPicks := 0;
  FOR iSub := 1 TO NumberOfSubjects() DO
    GetSubjectInfoFromList( iSub, subjectInfo);
    FOR iRec := 1 TO NumberOfRecordsOpenForSubject( subjectInfo) DO
      GetRecordInfoFromList( subjectInfo, iRec, recordInfo);
      AddRecordToPickList;
    END; (* for iRec *)
  END; (* for iSub *)
  IF (nPicks = 0) OR
      NOT PickList.ChooseFromPickList(
                choiceFrame, PickFromOpenFrame, Margin,
                PickFromOpenHead1, PickFromOpenHead2, pickList, pickSeq)
  THEN
    GenLists.DisposeList( pickList);
    RETURN FALSE;
  END;
  GenLists.DisposeList( pickList);

  (* Now repeat the same double loop through all the subjects/records,
    but this time we'll make them current as we go, and look for the
    sequence number that was picked.
  *)
  nPicks := 0;
  FOR iSub := 1 TO NumberOfSubjects() DO
    GetNewCurrentSubjectFromList( iSub);
    FOR iRec := 1 TO NumberOfRecordsOpenForCurrentSubject() DO
      INC(nPicks);
      IF nPicks = pickSeq THEN
        GetNewCurrentRecordFromList( iRec);
        RETURN TRUE;
      END; (* if nPicks *)
    END; (* for iRec *)
  END; (* for iSub *)
  HALT;                      (* we should have found it! *)
END PickFromOpenScoreFiles;


PROCEDURE ConfirmSaveAllFiles;
  (* For each open file, asks the user whether to save it. *)
  VAR
    iSub, iRec  : CARDINAL;
    currSubject, currRecord : CARDINAL;       (* save, then restore *)
    nChanged    : CARDINAL;
    filename    : PassTypes.ShortFileName;
    prompt      : ARRAY [0..52] OF CHAR;
BEGIN (* procedure ConfirmSaveAllFiles *)
  currSubject := currentSubject.selfPosInList;
  currRecord  := currentSubject.currRecNum;
  FOR iSub := 1 TO NumberOfSubjects() DO
    GetNewCurrentSubjectFromList( iSub);
    FOR iRec := 1 TO NumberOfRecordsOpenForCurrentSubject() DO
      GetNewCurrentRecordFromList( iRec);
      nChanged := PDDScore.NumberChangedPages( currentRecord.sNight);
      (* Do not ask about current record, because that should already
         have been asked:
      *)
      IF (nChanged # 0) AND
         ( (currSubject # currentSubject.selfPosInList) OR (currRecord # iRec) )

      THEN
        ConstructScoreFilename( currentSubject.subjSeqChar,
                                currentRecord.scoreCode, filename);
        StrEdit2.Concat4( "file ", filename, ". Do you want to save now", "",
                          prompt);
        IF AskWithNumChanges( nChanged, prompt) THEN
          Save;
        END;
      END; (* if nChanged *)
    END; (* for iRec *)
  END; (* for iSub *)
  (* restore current subject and record. *)
  GetNewCurrentSubjectFromList( currSubject);
  GetNewCurrentRecordFromList( currRecord);
END ConfirmSaveAllFiles;

END PDDMulti. (* implementation module *)
(* CRC = 39215; 99 01 24 16 24 56 *)