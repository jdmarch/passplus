IMPLEMENTATION MODULE FileIO;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *

  10 Jul 87:  Incorporated Gregor Kley's bug fix for
              CreateUniqueFile; bug caused incorrect reporting
              of the name of the new file.
  16 Sep 87:  Incorporated Roland Scheidegger's bug fix for
              CloseHandle; prevents loss of BufLst through
              closing of first file opened while subsequently
              opened files are still in use.
  11 Jan 88:  Replaced DISPOSE with DosDealloc to eliminate
              direct dependence on Storage module.

  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  November 14, 1994 - Support simple critical error handling, by
    using new module Critical and new proc FailAllCriticalErrors.
    Replace all msdos calls with calls to new CallDos, which includes
    critical error checking.
  November 16, 1994 - proc FailAllCriticalErros goes to Critical.DEF.
    So does new localproc CallDos.
    So now we are back to what FileIO looked like a week ago, except that
    LowLevel.msdos calls are replaced by Critical.CallDos calls.
  February 15, 1995 - jdm - replace ErrorManager call by new return value
    StringIO.NoRoomToWrite.
  April 1, 1995 - modify UpdateDisk to use dos function 68H (Flush buffer).
    Also eliminate the sections dealing with variable BufLstBase, which
    is only set in StringIO.ReadStr, which has not been used for several
    years.
  April 16, 1996 - in FindFile, ignore the path argument
    **** This path argument should be eliminated when time permits.
  April 17, 1996 - in FindFile, don't check program directory.
    (reduces proc to equivalent to OpenFile).
*)
IMPORT SYSTEM;
IMPORT ByteFiddler, Drectory, EnvironUtils, LowLevel, M2Strings,
  Numbers, NumTypes, StrEdit, StringIO, VStorage;
IMPORT Critical;


  PROCEDURE OpenFile(VAR FileHandle : CARDINAL; fname : ARRAY OF CHAR) :
      StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      filen : ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr(fname, filen);
      FileHandle := 0;
      WITH rgstr DO
        a.h := 075C;
        (*Function 61 (3DH)--open a file*)
        a.l := DefaultFileMode;
        (*for reading and writing*)
        b.x := 0;
        c.x := 0;
        d.x := LowLevel.ofs(SYSTEM.ADR(filen));
        ds := LowLevel.seg(SYSTEM.ADR(filen));
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        ELSE
          FileHandle := a.x;
        END;
      END;
      RETURN StringIO.NoError;
    END OpenFile;

  PROCEDURE FindFile(VAR FileHandle : CARDINAL; VAR fname: ARRAY
      OF CHAR; EnvironVariable : ARRAY OF CHAR) : StringIO.ErrorMessage;
    BEGIN
      RETURN OpenFile(FileHandle,fname);
    END FindFile;

(**** This and later deletions April 16-17, 1996 so no other directories
***   will be searched.

    VAR
      SavedMessage : StringIO.ErrorMessage;
      PathName, ProgName, prefix, PathStr : ARRAY [0..80] OF CHAR;
      DriveLetter: CHAR;
    
    PROCEDURE SplitFirstDir(VAR str1, str2 : ARRAY OF CHAR);
      VAR
        lngth1, ndx : CARDINAL;
      BEGIN
        StrEdit.CutLeadingChars(' ', str1);
        lngth1 := M2Strings.Length(str1);
        ndx := M2Strings.Pos(';',str1);
        IF (lngth1=0) OR (ndx=0) THEN
          IF ndx=0 THEN
            M2Strings.Delete(str1, 0, 1);
          (*If str1 starts with a semicolon, get rid of it so it
            won't mess us up next time.*)
          END;
          StrEdit.SetLength(str2, 0);
          RETURN;
        END;
        IF ndx>HIGH(str1) THEN
          ndx := HIGH(str1)-1;
        (*We always want ndx to point to the last real character
          of the first directory name in str1.  If there's only
          one directory name in str1--i.e., if there's no
          semicolon in str1--ndx should point to the last
          character of str1.  If there is a semicolon in str1,
          ndx should point to the character immediately preceding
          it.*)
        ELSE
          DEC(ndx);
        END;
        M2Strings.Copy(str1, 0, ndx+1, str2);
        StrEdit.CutTrailingChars(' ', str2);
        IF (str2[M2Strings.Length(str2)-1]#'\') THEN
          StrEdit.Append(str2, '\');
        END;
        M2Strings.Delete(str1, 0, ndx+1);
      END SplitFirstDir;
    

    PROCEDURE DirRemoved(VAR FileName : ARRAY OF CHAR) : BOOLEAN;
      VAR
        SlashSpot, ColonSpot : CARDINAL;
        tmp : BOOLEAN;
      BEGIN
        tmp := FALSE;
        SlashSpot := M2Strings.Pos('\',FileName);
        WHILE SlashSpot<=HIGH(FileName) DO
          tmp := TRUE;
          M2Strings.Delete(FileName, 0, SlashSpot+1);
          SlashSpot := M2Strings.Pos('\',FileName);
        END;
        ColonSpot := M2Strings.Pos(':',FileName);
        IF ColonSpot<=HIGH(FileName) THEN
          M2Strings.Delete(FileName, 0, ColonSpot+1);
          tmp := FALSE;
        END;
        RETURN (tmp);
      END DirRemoved;

    BEGIN
      SavedMessage := OpenFile(FileHandle,fname);
        (*First we look for the file in any directory specified in
          fname.  If no directory is specified in fname, we'll be
          looking in the current directory of the current drive at
          this step.*)
      IF SavedMessage # StringIO.NoError THEN
        (*First check the directory in which the program is
          stored.*)
        EnvironUtils.GetExeName(PathStr);
        Drectory.GetDrivePathAndName( PathStr, DriveLetter,
            PathName, ProgName );
        M2Strings.Insert( ':', PathName, 0 );
        M2Strings.Insert( DriveLetter, PathName, 0 );
        IF DirRemoved(fname) THEN
          (*We do this to strip the old prefix out of fname.*)
        END;
        StrEdit.Append( PathName, fname );
        SavedMessage := OpenFile(FileHandle, PathName);
        IF (SavedMessage = StringIO.NoError) THEN
          M2Strings.Assign( PathName, fname );
        ELSE
          (* We do this to make sure we search the current
             directory before moving on to a path search.*)
          SavedMessage := OpenFile(FileHandle,fname);
        END;
        EnvironUtils.ReadEnvironment(EnvironVariable, PathStr);
      END;
      WHILE (SavedMessage#StringIO.NoError) AND (M2Strings.Length(PathStr)>0) DO
        SplitFirstDir(PathStr, prefix);
        M2Strings.Insert(prefix, fname, 0);
        SavedMessage := OpenFile(FileHandle,fname);
        IF SavedMessage = StringIO.NoError THEN
          RETURN (SavedMessage);
        ELSE
          IF DirRemoved(fname) THEN
          (*We do this to strip the old prefix out of fname.*)
          END;
        END;
      END;
      RETURN (SavedMessage);
    END FindFile;
****)

  PROCEDURE CreateFile(VAR FileHandle : CARDINAL; fname :
    ARRAY OF CHAR) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      filen : ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr(fname, filen);
      FileHandle := 0;
      WITH rgstr DO
        a.h := 074C;
        (*create a file*)
        a.l := 0C;
        b.x := 0;
        c.x := ORD(DefaultFileAttribute);
        d.x := LowLevel.ofs(SYSTEM.ADR(filen));
        ds := LowLevel.seg(SYSTEM.ADR(filen));
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        ELSE
          FileHandle := a.x;
        END;
      END;
      RETURN StringIO.NoError;
    END CreateFile;

(***
  PROCEDURE CreateUniqueFile(VAR FileHandle : CARDINAL; VAR fname :
    ARRAY OF CHAR) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      filen, TryName : ARRAY [0..79] OF CHAR;
      MajorVersion, MinorVersion, dumc: CARDINAL;
    BEGIN
      StrEdit.AssignStr(fname, filen);
      EnvironUtils.GetDosVersion( MajorVersion, MinorVersion );
      IF MajorVersion < 3 THEN
        REPEAT
          EnvironUtils.GetTime( dumc, dumc, dumc, dumc, TryName );
          StrEdit.DeleteChar(':', TryName );
          StrEdit.DeleteChar(' ', TryName );
          StrEdit.Append( TryName, '13852940' );
          StrEdit.SetLength( TryName, 12);
          TryName[8] := '.';
          M2Strings.Insert( fname, TryName, 0 );
        UNTIL NOT FileExists( TryName );
        StrEdit.AssignStr( TryName, filen );
        StrEdit.AssignStr( TryName, fname );
          (* added 10 July 87 *)
        RETURN CreateFile( FileHandle, fname );
          (* changed from filen 10 July 87 *)
      END;
      FileHandle := 0;
      WITH rgstr DO
        a.h := 132C;
        (*create "temporary" file*)
        a.l := 0C;
        b.x := 0;
        c.x := ORD(DefaultFileAttribute);
        d.x := LowLevel.ofs(SYSTEM.ADR(filen));
        ds := LowLevel.seg(SYSTEM.ADR(filen));
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        ELSE
          FileHandle := a.x;
          StrEdit.AssignStr(filen, fname);
        END;
      END;
      RETURN StringIO.NoError;
    END CreateUniqueFile;
***)

  PROCEDURE CloseHandle(FileHandle : CARDINAL) : StringIO.ErrorMessage;
    VAR
      TmpPtr : StringIO.BufferPtr;
      rgstr : LowLevel.regpack;
      answer : StringIO.ErrorMessage;
    BEGIN
      WITH rgstr DO
        a.h := 076C;
        (*close a FileHandle*)
        b.x := FileHandle;
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          answer := StringIO.MessageType(a.l);
        ELSE
          answer := StringIO.NoError;
        END;
      END;
      IF StringIO.BufLstBase=NIL THEN
        RETURN (answer);
      END;
      HALT;

    (***** April 1, 1995 JDM
     (*From here down we are releasing any memory that ReadStr
     may have allocated to FileHandle for buffering purposes.*)

      TmpPtr := StringIO.BufLstBase;
      IF (TmpPtr^.next=NIL) AND (TmpPtr^.handle=FileHandle) THEN
        StringIO.BufLstBase := NIL;
        (*added 6/6/85*)
      ELSE
        WHILE (TmpPtr^.next#NIL) AND (TmpPtr^.handle#FileHandle) DO
          TmpPtr := TmpPtr^.next;
        END;
      END;
      IF TmpPtr^.handle=FileHandle THEN
        IF TmpPtr = StringIO.BufLstBase THEN
          (* Added this test 16 Sep 87 at suggestion of Roland
             Scheidegger. It prevents us from losing the BufLst by
             closing the first file opened while subsequently
             opened files are still in use.*)
          StringIO.BufLstBase := StringIO.BufLstBase^.next;
        END;
        IF TmpPtr^.prev#NIL THEN
          TmpPtr^.prev^.next := TmpPtr^.next;
        END;
        IF TmpPtr^.next#NIL THEN
          TmpPtr^.next^.prev := TmpPtr^.prev;
        END;
        VStorage.DosDealloc( TmpPtr, SYSTEM.TSIZE(StringIO.FileBuff) );
          (* We can't use SIZE(TmpPtr^) here because Logitech
             still requires SIZE to be imported from SYSTEM--
             everybody else makes it part of the language. *)
      END;
      RETURN (answer);

    ***)
    END CloseHandle;

  PROCEDURE GetFilePtr(FileHandle : CARDINAL) : LONGINT;
     (*Returns the current DOS position in the file identified by
     FileHandle.*)
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        a.l := 1C;
        (*move pointer to current location plus offset*)
        a.h := 102C;
        b.x := FileHandle;
        c.x := 0;
        (*most significant part of the offset*)
        d.x := 0;
        (*least significant part of the offset*)
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          StringIO.PrintMessage( StringIO.MessageType(a.l));
        END;
        RETURN Numbers.Lc( d.x) * (Numbers.Lc(
            MAX(CARDINAL)) + NumTypes.L1) + Numbers.Lc( a.x);
      END;
    END GetFilePtr;

  PROCEDURE FileLengthWithMove(FileHandle : CARDINAL) : LONGINT;
   (*Returns the number of bytes in the file identified by
     FileHandle and leaves pointer at the file end.*)
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        a.l := 2C;
        (* Move pointer to end of file*)
        a.h := 102C;
        b.x := FileHandle;
        c.x := 0;
        d.x := 0;
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          StringIO.PrintMessage(StringIO.MessageType(a.l));
        END;
        RETURN Numbers.Lc( d.x)*(Numbers.Lc(
            MAX(CARDINAL)) + NumTypes.L1) + Numbers.Lc( a.x);
        (* our current location = the file length *)
      END;
    END FileLengthWithMove;

  PROCEDURE FileLength(FileHandle : CARDINAL) : LONGINT;
     (*Returns the number of bytes in the file identified by
     FileHandle.*)
    VAR
      answer, oldpos : LONGINT;
    BEGIN
     (* First, save current position so we can restore the pointer
        to its original location at the end.*)
      oldpos := GetFilePtr(FileHandle);
      (* now check file size with move to file end *)
      answer := FileLengthWithMove(FileHandle);
     (* now, restore the file pointer to where it was *)
      SetFilePtr(FileHandle, FromStart, oldpos);
      RETURN (answer);
    END FileLength;

(***
  PROCEDURE EndReached(FileHandle : CARDINAL) : BOOLEAN;
    VAR
      curpos : LONGINT;
      TmpPtr : StringIO.BufferPtr;
      rgstr : LowLevel.regpack;
      OldSeg, OldOfs : CARDINAL;
      answer : BOOLEAN;
    BEGIN
      (* first, look for file in buffer list for ReadStr *)
      TmpPtr := StringIO.BufLstBase;
      IF TmpPtr#NIL THEN
        WHILE (TmpPtr^.handle#FileHandle) AND (TmpPtr^.next#NIL) DO
          TmpPtr := TmpPtr^.next;
        END;
      END;
      IF (TmpPtr=NIL) OR (TmpPtr^.handle#FileHandle) THEN
        (* If not in buffer list, check actual file pointer position *)
        (* First, find current position *)
        curpos := GetFilePtr(FileHandle);
        (* compare current position to file size *)
        answer := curpos >= FileLengthWithMove(FileHandle);
        (* restore the file pointer to where it was *)
        SetFilePtr(FileHandle, FromStart, curpos);
        RETURN (answer);
      END;
      (* if file is in our buffer list, return our eof flag *)
      RETURN (TmpPtr^.eof);
    END EndReached;
***)

  PROCEDURE FileExists(fname : ARRAY OF CHAR) : BOOLEAN;
    VAR
      resultofgfm : StringIO.ErrorMessage;
      rgstr : LowLevel.regpack;
      filen : ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr(fname, filen);
      WITH rgstr DO
        a.h := 103C;
        (*Change file mode command (CHMOD).*)
        a.l := 0C;
        (*Indicates that we want the file's present mode.*)
        ds := LowLevel.seg(SYSTEM.ADR(filen));
        d.x := LowLevel.ofs(SYSTEM.ADR(filen));
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          resultofgfm := StringIO.MessageType(a.l);
          IF (resultofgfm = StringIO.FileNotFound) OR (resultofgfm=
              StringIO.PathNotFound) THEN
            RETURN (FALSE);
          END;
        END;
        RETURN (TRUE);
      END;
    END FileExists;

  PROCEDURE SetFilePtr(FileHandle : CARDINAL; Origin : FileOffSet;
      OffSet : LONGINT);
    VAR
      TmpPtr : StringIO.BufferPtr;
      rgstr : LowLevel.regpack;

    BEGIN
      (* what if file length is zero??*)
      rgstr.a.l := 0C;
       (*Zero in a.l means that pointer moves to offset bytes
       from the beginnning of the file.*)
      CASE Origin OF
        FromStart :
      | FromEnd :
        OffSet := OffSet + FileLengthWithMove(FileHandle);
      | FromCurrent :
        (*what if offset negative??*)
        rgstr.a.l := 1C;
      END;
      WITH rgstr DO
        a.h := 102C;
        (*command to move file read/write pointer*)
        b.x := FileHandle;
        c.x := ByteFiddler.HighCard( OffSet );
        d.x := ByteFiddler.LowCard( OffSet );
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          StringIO.PrintMessage(StringIO.MessageType(a.l));
        END;
      END;
     (*From here down we're flushing any buffer that
     corresponds with this filehandle.*)
      IF StringIO.BufLstBase # NIL THEN
        HALT;

        (**** April 1, 1995 JDM
        TmpPtr := StringIO.BufLstBase;
        WHILE (TmpPtr^.next<>NIL) AND (TmpPtr^.handle<>FileHandle) DO
          TmpPtr := TmpPtr^.next;
        END;
        IF TmpPtr^.handle=FileHandle THEN
          (* We're relying here on knowledge of a
             quirky loop condition in StringIO.ReadStr.
             It uses ndx >= size to trigger a new file
             read with ndx := ndx - size.  Not good,
             but works. *)
          TmpPtr^.ndx := StringIO.BufSize;
          TmpPtr^.size := StringIO.BufSize;
            (* Added size := BufSize 23 Aug 88 to make
               sure ndx goes to 0 in ReadStr if last
               read happened to be up against end of
               file. *)
        END;
        ****)
      END;
    END SetFilePtr;


(***
  PROCEDURE SetFile( name : ARRAY OF CHAR; VAR handl : CARDINAL);
    VAR
      TmpName: ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr( name, TmpName );
      IF FindFile( handl, TmpName, "path") <> StringIO.NoError THEN
        IF CreateFile( handl, TmpName) <> StringIO.NoError THEN
          ErrorManager.WARN( "Cannot Create Output File");
        END;
      ELSE
        SetFilePtr( handl, FromEnd, NumTypes.L0);
      END;
    END SetFile;
***)


  PROCEDURE BlockRead(FileHandle : CARDINAL; ptr : SYSTEM.ADDRESS; size :
      CARDINAL) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        b.x := FileHandle;
        c.x := size;
        a.h := 77C;
        (*Read from a file or device.*)
        d.x := LowLevel.ofs(ptr);
        ds := LowLevel.seg(ptr);
        Critical.CallDos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        ELSIF a.x<c.x THEN
          IF a.x=0 THEN
            RETURN (StringIO.EndOfFile);
          ELSE
            RETURN (StringIO.PartialRead);
          END;
        ELSE
          RETURN StringIO.NoError;
        END;
      END;
    END BlockRead;

  PROCEDURE BlockWrite(FileHandle : CARDINAL; ptr : SYSTEM.ADDRESS; size :
      CARDINAL) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        b.x := FileHandle;
        c.x := size;
        a.h := 100C;
        (*Write to a file or device.*)
        d.x := LowLevel.ofs(ptr);
        ds := LowLevel.seg(ptr);
        Critical.CallDos( rgstr);
        IF a.x<c.x THEN
          (*if fewer than c.x bytes were actually written*)
          RETURN StringIO.NoRoomToWrite;
        END;
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN StringIO.NoError;
    END BlockWrite;

  PROCEDURE NewHandleCopy( OldHandle: CARDINAL;
        VAR NewHandle: CARDINAL ): StringIO.ErrorMessage;
    (*Duplicates an open file handle and returns a new handle
      number that refers to the same file or device.  Useful for
      updating files without closing them.*)
  VAR
    rgstr: LowLevel.regpack;
  BEGIN
    WITH rgstr DO
      b.x := OldHandle;
      a.h := 105C;
        (*Function 69 (45H)--Duplicate File Handle*)
      Critical.CallDos( rgstr);
      IF LowLevel.FlaggedError(flags) THEN
        RETURN (StringIO.MessageType(a.l));
        (*This function should only be able to return
          NoHandlesLeft and BadHandle.*)
      ELSE
        NewHandle := a.x;
      END;
    END;
    RETURN StringIO.NoError;
  END NewHandleCopy;

(***
  PROCEDURE ForceHandleCopy( OldHandle, NewHandle: CARDINAL):
        StringIO.ErrorMessage;
    (*Similar to NewHandleCopy, but makes an existing handle
      (NewHandle) refer to another one (OldHandle).  Closes
      NewHandle first, and then reopens it as a copy of
      OldHandle.  Useful for dynamic I/O redirection.*)
  VAR
    rgstr: LowLevel.regpack;
  BEGIN
    WITH rgstr DO
      b.x := OldHandle;
      c.x := NewHandle;
      a.h := 106C;
        (*Function 70 (46H)--Force Handle Duplication*)
      Critical.CallDos( rgstr);
      IF LowLevel.FlaggedError(flags) THEN
        RETURN (StringIO.MessageType(a.l));
        (*This function should only be able to return
          BadHandle.*)
      END;
    END;
    RETURN StringIO.NoError;
  END ForceHandleCopy;
***)

  PROCEDURE UpdateDisk( FileHandle: CARDINAL );
    (*Writes a file's current buffers to the disk and writes its
      current length and time to the directory without requiring
      it to be closed.*)
    (* modified April 1, 1995 JDM to use function 68H. *)
  VAR
    rgstr: LowLevel.regpack;
  BEGIN
    WITH rgstr DO
      b.x := FileHandle;
      a.x := 6800H;   (* function 68H, Flush buffer (DOS 3 & higher) *)
      Critical.CallDos( rgstr);
    END;
  END UpdateDisk;

PROCEDURE FillFile( FileHandle: CARDINAL; NumberOfBytes:
    CARDINAL; TheByte: CHAR ): StringIO.ErrorMessage;
  VAR
    TmpAdr: SYSTEM.ADDRESS;
    SavedMessage: StringIO.ErrorMessage;
  BEGIN
    IF NOT VStorage.DosAvail( NumberOfBytes ) THEN
      RETURN StringIO.TooLittleMemory;
    END;
    VStorage.DosAlloc( TmpAdr, NumberOfBytes );
    LowLevel.Fill( TmpAdr, NumberOfBytes, TheByte );
    SavedMessage := BlockWrite( FileHandle, TmpAdr,
        NumberOfBytes );
    VStorage.DosDealloc( TmpAdr, NumberOfBytes );
    RETURN SavedMessage;
  END FillFile;


BEGIN
  DefaultFileAttribute := 0C;
    (*Normal--not system, hidden, or ReadOnly.*)
  DefaultFileMode := 2C;
    (*Read/Write*)
END FileIO.
(* CRC = 43990; 96 04 17 09 02 26 *)
