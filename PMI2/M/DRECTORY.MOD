IMPLEMENTATION MODULE Drectory;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
   23 Jul 87:  added ModeSetCaster to deal with change in size of
               sets in Logitech's version 3.0.
   26 Jul 87:  corrected bugs in RenameFile and FreeDiskSpace
               reported by Marc Scheuner and Gregor Kley.
   16 Aug 87:  converted to inline LONGINTs
   16 Sep 87:  added GetDrivePathAndName; changed normal
               representation of drive letters to upper case so
               as to take advantage of CAP function.
   19 Oct 87:  corrected bug in FreeDiskSpace's conversion of drive
               letter to drive number; crept in during changes on
               26 Jul 87
    2 Nov 87:  added Russel Osterland's code to initialize high
               byte in SetFileMode, because Logitech's v3
               implements small sets in a single byte; prevents
               uninitialized stuff from being passed to DOS in
               the high byte.
   17 Nov 87:  Made all procedures that pass strings to DOS
               functions first assign to local strings so as to
               guarantee null terminators.
   10 Jan 88:  Corrected bug in VolumeLabel that crept in during
               September changes.

  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  November 7, 1993 - add back procs FindNextFile, FindFiles, MkDir
    (and therefore also SaveDTA, RestoreDTA).
  November 16, 1994 - replace calls to LowLevel.msdos with Critical.CallDos.
  April 17, 1996 - add internal proc DriveCode to simplify processing of
    default drives; also don't use 'Z' for default drive code, since that
    makes the real drive Z: inaccessible. 
    In GetDrivePathAndName, fill out the complete path even if the specified
    path doesn't begin with a backslash.

 *)


IMPORT ByteFiddler;
IMPORT EnvironUtils;
IMPORT ErrorManager;
IMPORT FileIO;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT Numbers;
IMPORT NumTypes;
IMPORT PosUtils;
IMPORT StrConv;
IMPORT StrEdit;
IMPORT StringIO;
IMPORT SYSTEM;
IMPORT VStorage;

IMPORT Critical;

  CONST
    blank = ' ';
    null = '';
    byte1 = 0;
    OrdA = 65;
    DefaultDriveChar = VAL(CHAR, ORD("A")-1);    (* = '@'; originally 'Z' *)
      (* affects the operation of proc DriveCode. *)

  TYPE
    ModeSetCaster =
      RECORD
        CASE : BOOLEAN OF
          TRUE :
          a : ModeSet;
        | FALSE :
          b : BITSET;
        END;
      END;

    DTAptr = POINTER TO ARRAY [0..127] OF CHAR;
    DTARecPtr = POINTER TO DTARec;
    DTARec =
      RECORD
        dta: DTAptr;
        prv: DTARecPtr;
      END;

  VAR
    DTAStackTop: DTARecPtr;
    BaseDTA : DTARec;


(*==================== Utility Procedures =====================*)

(***
  PROCEDURE LastByte( FileHandle: CARDINAL ): CHAR;
    VAR
      bufch: CHAR;
    BEGIN
      FileIO.SetFilePtr(FileHandle, FileIO.FromEnd, Numbers.Li( -1) );
      StringIO.PrintMessage(FileIO.BlockRead( FileHandle,
          SYSTEM.ADR(bufch), 1 ));
      RETURN bufch;
    END LastByte;
***)


  PROCEDURE LoadDTAinfo(VAR fname: ARRAY OF CHAR; VAR attribute:
      ModeSet; VAR month, day, year, hour, minute, second:
      CARDINAL; VAR size: LONGINT );
        (*Pulls information about files from an area of memory
        called the Disk Transfer Address (DTA).  Used in both
        FindFirstFile and FindNextFile, below.*)

    TYPE
      DirEntryType =
        RECORD
          Reserved: ARRAY [0..21] OF CHAR;
            (*The last byte of the reserved area of the DTA is
              actually the attribute byte.  We don't give it a
              separate field because it would cause alignment
              problems; M2SDS wants an even number of bytes for
              every field in a record.*)
          time, date: CARDINAL;
          size: LONGINT;
          name: ARRAY [0..13] OF CHAR;
        END;
    VAR
      DirEntry: DirEntryType;
      rgstr : LowLevel.regpack;

    BEGIN
    (*LoadDTAinfo*)
      rgstr.a.h := CHR(2FH);
        (*get Disk Transfer Address*)
      LowLevel.msdos(rgstr);
        (*ES:BX now contains the DTA*)
      LowLevel.Move( LowLevel.Ptr( rgstr.es, rgstr.b.x),
          SYSTEM.ADR(DirEntry), SYSTEM.TSIZE(DirEntryType));
      attribute := ModeSet{};
      LowLevel.Move( SYSTEM.ADR(DirEntry.Reserved[ 21 ]),
          SYSTEM.ADR(attribute), 1 );
      ByteFiddler.CardinalToTime( DirEntry.time, hour, minute, second );
      ByteFiddler.CardinalToDate( DirEntry.date, month, day, year );
      size := DirEntry.size;
      StrEdit.AssignStr( DirEntry.name, fname );
    END LoadDTAinfo;

(*================== Exported Procedures ==================*)

(***
  PROCEDURE AddBlockToFile(FileName : ARRAY OF CHAR;
      FileHandle : CARDINAL; BlockAdr: SYSTEM.ADDRESS;
      BlockSize: CARDINAL );
    VAR
      AlreadyOpen : BOOLEAN;
      EofChar: CHAR;
    BEGIN
      EofChar := CHR(26);
      IF (M2Strings.Length(FileName)=0) OR (FileHandle>4) THEN
        AlreadyOpen := TRUE;
      ELSE
        AlreadyOpen := FALSE;
        StringIO.PrintMessage(FileIO.OpenFile(FileHandle,FileName));
      END;
      IF LastByte( FileHandle ) = CHR(26) THEN
        FileIO.SetFilePtr(FileHandle, FileIO.FromEnd, Numbers.Li( -1) );
          (*Back up to write over the eof.*)
        StringIO.PrintMessage(FileIO.BlockWrite( FileHandle, BlockAdr, BlockSize ));
        StringIO.PrintMessage(FileIO.BlockWrite( FileHandle, SYSTEM.ADR(EofChar), 1 ));
          (*Write a new eof.*)
      ELSE
        FileIO.SetFilePtr(FileHandle, FileIO.FromEnd, NumTypes.L0 );
          (*Don't back up to write over the eof.*)
        StringIO.PrintMessage(FileIO.BlockWrite( FileHandle, BlockAdr, BlockSize ));
      END;
      IF AlreadyOpen THEN
        FileIO.UpdateDisk( FileHandle )
      ELSE
        StringIO.PrintMessage(FileIO.CloseHandle(FileHandle));
          (*Updates the file's directory entry.*)
      END;
    END AddBlockToFile;
***)


(***
  PROCEDURE AddToFile(FileName : ARRAY OF CHAR; FileHandle : CARDINAL;
      message : ARRAY OF CHAR);
    BEGIN
      (*AddToFile*)
      AddBlockToFile( FileName, FileHandle, SYSTEM.ADR(message),
          M2Strings.Length(message) );
    END AddToFile;
***)


(***
  PROCEDURE ChDir(DirName : ARRAY OF CHAR) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      LocalStr: ARRAY [0..79] OF CHAR;
    BEGIN
      M2Strings.Assign( DirName, LocalStr );
      WITH rgstr DO
        a.h := 073C;
        (*Change the current directory*)
        ds := LowLevel.seg(SYSTEM.ADR(LocalStr));
        d.x := LowLevel.ofs(SYSTEM.ADR(LocalStr));
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN (StringIO.NoError);
    END ChDir;
***)


  PROCEDURE CopyFile(OldHandle : CARDINAL; NewFileName : ARRAY OF CHAR) :
      StringIO.ErrorMessage;
    TYPE
      memptr =
        RECORD
          addr : LowLevel.Address8086;
          size : CARDINAL;
        END;
    VAR
      TheDrive : CHAR;
      MemoryPtr : memptr;
      NewHandle : CARDINAL;
      SavedMessage : StringIO.ErrorMessage;
      FreeBytes, FileSize, BytesToBeFreed, BytesToRead : LONGINT;

    PROCEDURE ReadOldFile(VAR MemoryPtr : memptr);
      VAR
        BytesAvailable : CARDINAL;
        rgstr : LowLevel.regpack;
      BEGIN
      (*ReadOldFile*)
        IF BytesToRead <= Numbers.Lc( 0 ) THEN
          MemoryPtr.addr.x := NIL;
          RETURN;
        END;
        BytesAvailable := EnvironUtils.MemAvail( 10000);
        WITH MemoryPtr DO
          IF BytesToRead > Numbers.Lc( BytesAvailable ) THEN
            size := BytesAvailable;
          ELSE
            size := Numbers.C( BytesToRead );
          END;
          VStorage.DosAlloc(addr.a, size);
          rgstr.c.x := size;
        (*CX gets number of bytes to read.*)
          rgstr.a.h := CHR(3FH);
          (*DOS Read From file Code*)
          rgstr.b.x := OldHandle;
          rgstr.d.x := addr.off;
          rgstr.ds := addr.seg;
        END;
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(rgstr.flags) THEN
          StringIO.PrintMessage(StringIO.MessageType(rgstr.a.l));
        ELSE
          BytesToRead := BytesToRead - Numbers.Lc( MemoryPtr.size );
            (* Can't use DEC here because JPI doesn't allow LONGINTs
               to be decremented by CARDINAL values. *)
        END;
      END ReadOldFile;

    PROCEDURE WriteNewFile(MemoryPtr : memptr);
      VAR
        rgstr : LowLevel.regpack;
      BEGIN
      (*WriteNewFile*)
        IF MemoryPtr.addr.x=NIL THEN
          RETURN;
        END;
        rgstr.b.x := NewHandle;
        rgstr.c.x := MemoryPtr.size;
        rgstr.ds := MemoryPtr.addr.seg;
        rgstr.d.x := MemoryPtr.addr.off;
        rgstr.a.h := CHR(40H);
        (*Write to a file or device.*)
        Critical.CallDos(rgstr);
        IF rgstr.a.x<rgstr.c.x THEN
        (*if fewer than c.x bytes were actually written*)
          SavedMessage := FileIO.CloseHandle(NewHandle);
          StringIO.WriteEol(StringIO.outp, '');
          StringIO.WriteStr(StringIO.outp, 'No room.');
          HALT();
        END;
        VStorage.DosDealloc(MemoryPtr.addr.x, MemoryPtr.size);
      END WriteNewFile;

    PROCEDURE SetDateAndTime();
      VAR
        month, day, year, hours, minutes, seconds : CARDINAL;
      BEGIN
        GetFileDateAndTime(OldHandle, month, day, year, hours, minutes,
            seconds);
        SetFileDateAndTime(NewHandle, month, day, year, hours, minutes,
            seconds);
      END SetDateAndTime;

    BEGIN
    (*CopyFile*)
      BytesToBeFreed := Numbers.Lc( 0 );
      FileSize := FileIO.FileLength(OldHandle);
      BytesToRead := FileSize;
      IF M2Strings.Pos(':',NewFileName)=(1+byte1) THEN
        TheDrive := NewFileName[0+byte1];
      ELSE
        TheDrive := DefaultDriveChar;
      END;
      SavedMessage := FreeDiskSpace(TheDrive,FreeBytes);
      IF SavedMessage # StringIO.NoError THEN
        RETURN SavedMessage;
      END;
      SavedMessage := FileIO.OpenFile(NewHandle,NewFileName);
      IF SavedMessage = StringIO.NoError THEN
        BytesToBeFreed := FileIO.FileLength(NewHandle);
        SavedMessage := FileIO.CloseHandle(NewHandle);
      ELSE
        IF SavedMessage # StringIO.FileNotFound THEN
          RETURN SavedMessage;
        END;
      END;
      IF FileSize > (FreeBytes + BytesToBeFreed) THEN
        SavedMessage := StringIO.AccessDenied;
      (*This will have to stand for 'Not enough room.'*)
        RETURN SavedMessage;
      END;
      SavedMessage := FileIO.CreateFile(NewHandle,NewFileName);
      IF SavedMessage # StringIO.NoError THEN
        RETURN SavedMessage;
      END;
      REPEAT
        ReadOldFile(MemoryPtr);
        WriteNewFile(MemoryPtr);
      UNTIL BytesToRead <= Numbers.Lc( 0 );
      SetDateAndTime();
      RETURN FileIO.CloseHandle(NewHandle);
    END CopyFile;


  PROCEDURE DeleteFile(FileName : ARRAY OF CHAR) : StringIO.ErrorMessage;
    VAR
      LocalStr: ARRAY [0..79] OF CHAR;
      rgstr : LowLevel.regpack;
    BEGIN
      M2Strings.Assign( FileName, LocalStr );
        (*We assign to the local string to guarantee that it ends
          with a null byte.*)
      WITH rgstr DO
        ds := LowLevel.seg(SYSTEM.ADR(LocalStr));
        d.x := LowLevel.ofs(SYSTEM.ADR(LocalStr));
        a.h := 101C;
          (*Delete a file from a specified directory.*)
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN (StringIO.NoError);
    END DeleteFile;


  PROCEDURE FindFirstFile(FileName : ARRAY OF CHAR; VAR FileInfo
      : FileInfoRec ) : StringIO.ErrorMessage;
    VAR
      TmpSet : BITSET;
      rgstr : LowLevel.regpack;
      TmpStr : ARRAY [0..80] OF CHAR;
    BEGIN
      (*FindFirstFile*)
      StrEdit.AssignStr(FileName, TmpStr);
      WITH rgstr DO
        d.x := LowLevel.ofs(SYSTEM.ADR(TmpStr));
        ds := LowLevel.seg(SYSTEM.ADR(TmpStr));
        TmpSet := {0,1,2,4};
          (*We set four attribute bits:  read-only file, hidden
            file, system file, and sub-directory.  This allows us
            to find any of these files, plus normal files.*)
        c.x := CARDINAL(TmpSet);
        a.h := CHR(4EH);
          (*find first matching file*)
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN StringIO.MessageType(a.l);
        ELSE
          WITH FileInfo DO
            LoadDTAinfo( name, attribute, month, day, year, hour,
                minute, second, size );
          END;
        END;
      END;
      RETURN StringIO.NoError;
    END FindFirstFile;


  PROCEDURE FindNextFile(VAR FileInfo : FileInfoRec) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      rgstr.a.h := CHR(4FH);
      rgstr.a.l := 0C;
        (*find next matching file*)
      rgstr.flags := BITSET(0);
      Critical.CallDos(rgstr);
      IF LowLevel.FlaggedError(rgstr.flags) THEN
        RETURN StringIO.MessageType(rgstr.a.l);
      ELSE
        WITH FileInfo DO
          LoadDTAinfo( name, attribute, month, day, year, hour,
              minute, second, size );
        END;
      END;
      RETURN StringIO.NoError;
    END FindNextFile;


    PROCEDURE DriveCode( DriveLetter : CHAR) : CHAR;
      (**** DefaultDriveChar maps to zero, which DOS interprets to mean
        *** the default drive. Otherwise, A->1, B->2, etc. 
      *)
    BEGIN
      DriveLetter := CAP(DriveLetter);
      IF (DriveLetter < DefaultDriveChar) OR (DriveLetter>'Z') THEN
        ErrorManager.WARN('Invalid drive specification');
      END;
      RETURN CHR(ORD(DriveLetter)- ORD(DefaultDriveChar));
    END DriveCode;


  PROCEDURE FreeDiskSpace(DriveLetter : CHAR; VAR FreeBytes : LONGINT) :
      StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      FreeBytes := Numbers.Lc( 0 );
      WITH rgstr DO
        d.l := DriveCode( DriveLetter);
        a.h := CHR(36H);
        Critical.CallDos(rgstr);
        IF a.x=0FFFFH THEN
          RETURN StringIO.InvalidDrive;
        (*AX returns 0FFFFH if the drive number was invalid.
        Otherwise, BX contains the number of available clusters,
        CX contains the total number of bytes per sector, and AX
        contains the number of sectors per cluster.*)
        ELSE
          FreeBytes := Numbers.Lc( b.x ) * Numbers.Lc( (a.x * c.x) );
        END;
      END;
      RETURN StringIO.NoError;
    END FreeDiskSpace;


  PROCEDURE GetCurrentDir(TheDrive : CHAR; VAR ThePath : ARRAY OF CHAR) :
      StringIO.ErrorMessage;
    VAR
      cnt : CARDINAL;
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        a.h := CHR(47H);
        d.l := DriveCode( TheDrive);
        ds := LowLevel.seg(SYSTEM.ADR(ThePath));
        si := LowLevel.ofs(SYSTEM.ADR(ThePath))+1+byte1;
      END;
      Critical.CallDos(rgstr);
      ThePath[0+byte1] := '\';
      IF LowLevel.FlaggedError(rgstr.flags) THEN
        RETURN StringIO.MessageType(rgstr.a.l);
      ELSE
        RETURN StringIO.NoError;
      END;
    END GetCurrentDir;


  PROCEDURE GetDefaultDrive() : CHAR;
     (*Returns the current default drive as an Upper case letter.*)
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      rgstr.a.h := CHR(25);
        (*DOS "current disk" function number*)
      LowLevel.msdos(rgstr);
      RETURN (CHR(ORD(rgstr.a.l)+OrdA));
    END GetDefaultDrive;


(***
  PROCEDURE GetDiskInfo( TheDrive: CHAR; VAR BytesPerSector,
      SectorsPerCluster, ClustersOnDisk: CARDINAL; VAR
      KindOfDisk: DiskTypes );
    VAR
      rgstr : LowLevel.regpack;
      FatIDByte: CHAR;
    BEGIN
      BytesPerSector := 0;
      SectorsPerCluster := 0;
      ClustersOnDisk := 0;
      KindOfDisk := unknown;
      rgstr.a.h := CHR(28);
      rgstr.d.l :=  DriveCode( TheDrive);
      Critical.CallDos(rgstr);
        (*For reasons we don't understand, this function
          generates a lot of spurious error messages, so we don't
          check for them.  As long as you're certain the drive
          number you pass is valid, however, it will work.*)
      BytesPerSector := rgstr.c.x;
      SectorsPerCluster := ORD(rgstr.a.l);
      ClustersOnDisk := rgstr.d.x;
      FatIDByte := LowLevel.PeekByte( rgstr.ds, rgstr.b.x );
      CASE ORD(FatIDByte) OF
        0FFH, 0FDH : KindOfDisk := DSFloppy;
      | 0FEH, 0FCH : KindOfDisk := SSFloppy;
      | 0F9H : KindOfDisk := HCFloppy;
      | 0F8H : KindOfDisk := HardDisk;
      ELSE
        KindOfDisk := unknown;
      END;
    END GetDiskInfo;
***)


  PROCEDURE GetDrivePathAndName( FileSpec: ARRAY OF CHAR; VAR
      DriveLetter: CHAR; VAR PathName, FileName : ARRAY OF CHAR);
    VAR
      TmpStr : ARRAY [0..79] OF CHAR;
      spot: CARDINAL;

      PROCEDURE EnsurePathEnds( VAR str : ARRAY OF CHAR);
      BEGIN
        IF str[ M2Strings.Length(str) - 1 ] # '\' THEN
          StrEdit.Append( str, '\' );
        END;
      END EnsurePathEnds;

    BEGIN (* GetDrivePathAndName *)
      StrEdit.AssignStr( null, PathName );
      StrEdit.AssignStr( null, FileName );
      DriveLetter := DefaultDriveChar;
      spot := 0;
      WHILE spot+1 <= M2Strings.Length(FileSpec) DO
        IF FileSpec[spot] = ':' THEN
          DriveLetter := FileSpec[ spot - 1 ];
          M2Strings.Delete(FileSpec, 0, 1 + spot);
          spot := 0;
        ELSIF (FileSpec[spot]='\') OR (FileSpec[spot]='/') THEN
          M2Strings.Copy(FileSpec, 0, spot + 1, TmpStr);
          StrEdit.Append(PathName, TmpStr);
          M2Strings.Delete(FileSpec, 0, 1 + spot);
          spot := 0;
        ELSE
          INC(spot);
        END;
      END;
      IF DriveLetter = DefaultDriveChar THEN
        DriveLetter := GetDefaultDrive();
      END;
      IF PathName[0] # "\" THEN
        (* path starts at current directory (possibly that's all): *)
        IF GetCurrentDir( DriveLetter, TmpStr) # StringIO.NoError THEN
          HALT;
        END;
        EnsurePathEnds( TmpStr);
        M2Strings.Insert(TmpStr, PathName, 0);
        EnsurePathEnds( PathName);
      END;
      IF (M2Strings.Length(FileSpec) > 0) AND (NOT (PosUtils.Present('*',
          FileSpec))) AND (NOT (PosUtils.Present('?', FileSpec))) THEN
        StrEdit.AssignStr( FileSpec, FileName );
      END;
    END GetDrivePathAndName;


  PROCEDURE GetFileDateAndTime(FileHandle : CARDINAL; VAR month,
      day, year, hours, minutes, seconds : CARDINAL);
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      (*GetFileDateAndTime*)
      WITH rgstr DO
        a.h := CHR(57H);
        a.l := 0C;
        b.x := FileHandle;
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          StringIO.PrintMessage(StringIO.MessageType(a.l));
        ELSE
          ByteFiddler.CardinalToDate(d.x, month, day, year);
          ByteFiddler.CardinalToTime(c.x, hours, minutes, seconds);
        END;
      END;
    END GetFileDateAndTime;


(***
  PROCEDURE GetFileMode(FileName : ARRAY OF CHAR; VAR TheSet : ModeSet) :
      StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      TmpSet: ModeSetCaster;
      LocalStr: ARRAY [0..79] OF CHAR;
    BEGIN
      TmpSet.a := ModeSet{};
      M2Strings.Assign( FileName, LocalStr );
      WITH rgstr DO
        a.h := 103C;
      (*Change file mode command (CHMOD).*)
        a.l := 0C;
      (*Indicates that we want the file's present mode.*)
        ds := LowLevel.seg(SYSTEM.ADR(LocalStr));
        d.x := LowLevel.ofs(SYSTEM.ADR(LocalStr));
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          TheSet := TmpSet.a;
          RETURN (StringIO.MessageType(a.l));
        ELSE
          TmpSet.b := BITSET(c.x);
          TheSet := TmpSet.a;
          RETURN (StringIO.NoError);
        END;
      END;
    END GetFileMode;
***)


  PROCEDURE MkDir(DirName : ARRAY OF CHAR) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      LocalStr: ARRAY [0..79] OF CHAR;
    BEGIN
      M2Strings.Assign( DirName, LocalStr );
      WITH rgstr DO
        a.h := 071C;
        (*Create a sub-directory.*)
        ds := LowLevel.seg(SYSTEM.ADR(LocalStr));
        d.x := LowLevel.ofs(SYSTEM.ADR(LocalStr));
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN (StringIO.NoError);
    END MkDir;


  PROCEDURE RenameFile(OldFileName, NewFileName : ARRAY OF CHAR) :
      StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      dumstr : ARRAY [0..5] OF CHAR;
      LocalStr1, LocalStr2: ARRAY [0..79] OF CHAR;
    BEGIN
      M2Strings.Assign( OldFileName, LocalStr1 );
      M2Strings.Assign( NewFileName, LocalStr2 );
      IF M2Strings.Pos(':',LocalStr2)=(1+byte1) THEN
        M2Strings.Delete(LocalStr2, 0+byte1, 2);
      END;
      IF M2Strings.Pos(':',LocalStr1)=(1+byte1) THEN
        M2Strings.Copy(LocalStr1, 0, 2, dumstr);
          (* 26 July 87:  changed from 1, 2 at suggestion of Marc
             Scheuner and Gregor Kley. *)
        M2Strings.Insert(dumstr, LocalStr2, 0+byte1);
      END;
      WITH rgstr DO
        ds := LowLevel.seg(SYSTEM.ADR(LocalStr1));
        d.x := LowLevel.ofs(SYSTEM.ADR(LocalStr1));
        es := LowLevel.seg(SYSTEM.ADR(LocalStr2));
        di := LowLevel.ofs(SYSTEM.ADR(LocalStr2));
        a.h := 126C;
                  (*Rename a file.*)
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN (StringIO.NoError);
    END RenameFile;


(***
  PROCEDURE RmDir(DirName : ARRAY OF CHAR) : StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      LocalStr: ARRAY [0..79] OF CHAR;
    BEGIN
      M2Strings.Assign( DirName, LocalStr );
      WITH rgstr DO
        a.h := 072C;
        (*Remove a directory entry*)
        ds := LowLevel.seg(SYSTEM.ADR(LocalStr));
        d.x := LowLevel.ofs(SYSTEM.ADR(LocalStr));
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN (StringIO.NoError);
    END RmDir;
***)


  PROCEDURE RestoreDTA();
    VAR
      TmpDTARecPtr : DTARecPtr;
      rgstr : LowLevel.regpack;
    BEGIN
      (*RestoreDTA*)
      IF DTAStackTop^.prv = NIL THEN
        ErrorManager.WARN("RestoreDTA's exceed SaveDTA's");
      END;
      TmpDTARecPtr := DTAStackTop;
      DTAStackTop := TmpDTARecPtr^.prv;
      VStorage.DosDealloc(TmpDTARecPtr^.dta, 128 );
      VStorage.DosDealloc(TmpDTARecPtr, SYSTEM.TSIZE(DTARec) );
      rgstr.ds := LowLevel.seg( DTAStackTop^.dta );
      rgstr.d.x := LowLevel.ofs( DTAStackTop^.dta );
      rgstr.a.h := CHR(1AH);
      LowLevel.msdos(rgstr);
    END RestoreDTA;

  PROCEDURE SaveDTA();
    VAR
      rgstr : LowLevel.regpack;
      TmpDTARecPtr : DTARecPtr;
    BEGIN
      (*SaveDTA*)
      VStorage.DosAlloc( TmpDTARecPtr, SYSTEM.TSIZE(DTARec) );
      TmpDTARecPtr^.prv := DTAStackTop;
      DTAStackTop := TmpDTARecPtr;
      WITH rgstr DO
        VStorage.DosAlloc(TmpDTARecPtr^.dta, 128);
        IF TmpDTARecPtr^.prv # NIL THEN
          LowLevel.Move( TmpDTARecPtr^.prv^.dta, TmpDTARecPtr^.dta, 128 );
        END;
        ds := LowLevel.seg(TmpDTARecPtr^.dta);
        d.x := LowLevel.ofs(TmpDTARecPtr^.dta);
        a.h := CHR(1AH);
      END;
      LowLevel.msdos(rgstr);
    END SaveDTA;


(***
  PROCEDURE SetDefaultDrive(DriveLetter : CHAR);
    (*Needs to return an ErrorMessage so that you can
      determine how many drives there are in the system.*)
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      DriveLetter := CAP(DriveLetter);
      IF (DriveLetter<'A') OR (DriveLetter>'Z') THEN
        StringIO.PrintMessage(StringIO.InvalidDrive);
      END;
      rgstr.a.h := 016C;
      rgstr.d.l := CHR(ORD(DriveLetter)-OrdA);
      Critical.CallDos(rgstr);
    END SetDefaultDrive;
***)


  PROCEDURE SetFileDateAndTime(FileHandle, month, day, year, hours,
      minutes, seconds : CARDINAL);
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      (*SetFileDateAndTime*)
      WITH rgstr DO
        a.h := CHR(57H);
        a.l := 1C;
        b.x := FileHandle;
        d.x := ByteFiddler.DateToCardinal(month,day,year);
        c.x := ByteFiddler.TimeToCardinal(hours,minutes,seconds);
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          StringIO.PrintMessage(StringIO.MessageType(a.l));
        END;
      END;
    END SetFileDateAndTime;


(***
  PROCEDURE SetFileMode(FileName : ARRAY OF CHAR; TheSet : ModeSet) :
      StringIO.ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      TmpSet: ModeSetCaster;
      LocalStr: ARRAY [0..79] OF CHAR;
    BEGIN
      TmpSet.a := TheSet;
      M2Strings.Assign( FileName, LocalStr );
      WITH rgstr DO
        a.h := 103C;
     (*Change file mode command (CHMOD).*)
        a.l := 1C;
     (*Indicates that we want to change the mode rather than
     find out what it presently is.*)
        ds := LowLevel.seg(SYSTEM.ADR( LocalStr ));
        d.x := LowLevel.ofs(SYSTEM.ADR( LocalStr ));
        c.x := CARDINAL( TmpSet.b );
        IF SYSTEM.TSIZE(ModeSet) < SYSTEM.TSIZE(BITSET) THEN
          (*Added 2 Nov 87 to zero out the high byte of the mode
            set under Logitech's compiler, which implements small
            sets in a single byte.*)
          c.h := 00C;
        END;
        Critical.CallDos(rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        END;
      END;
      RETURN (StringIO.NoError);
    END SetFileMode;
***)


  PROCEDURE TruncateFile( TheHandle: CARDINAL );
    BEGIN
      StringIO.WriteStr( TheHandle, '' );
      FileIO.UpdateDisk( TheHandle );
    END TruncateFile;


(***
  PROCEDURE ValidFile( fname: ARRAY OF CHAR ): BOOLEAN;
    VAR
      TmpHandle: CARDINAL;
    BEGIN
      IF FileIO.FileExists( fname ) THEN
        RETURN TRUE;
      END;
      IF FileIO.CreateFile( TmpHandle, fname ) = StringIO.NoError THEN
        IF DeleteFile( fname ) = StringIO.NoError THEN
          RETURN TRUE;
        ELSE
          RETURN FALSE;
        END
      ELSE
        RETURN FALSE;
      END;
    END ValidFile;
***)


(***
  PROCEDURE VolumeLabel(TheDrive : CHAR; VAR TheLabel : ARRAY OF CHAR);
    (*Returns the label of the disk in TheDrive.*)
    VAR
      rgstr : LowLevel.regpack;
      XFCB : ARRAY [-7..33] OF CHAR;
      bufstr : ARRAY [0..80] OF CHAR;
      cnt : CARDINAL;
      nextchar : CHAR;
    BEGIN
      (*VolumeLabel*)
      StrEdit.AssignStr(null, bufstr);
      StrEdit.AssignStr(null, TheLabel);
      LowLevel.Fill(SYSTEM.ADR(XFCB[1]), 11, '?');
        (*We fill XFCB with question marks because function 11H
        does not take any other kind of wildcard.*)
      XFCB[-7] := CHR(0FFH);
          (*indicates an extended FCB*)
      XFCB[-1] := CHR(8);
          (*attribute set to volume label*)
      XFCB[0] := :=  DriveCode( TheDrive);
      WITH rgstr DO
        ds := LowLevel.seg(SYSTEM.ADR(XFCB));
        d.x := LowLevel.ofs(SYSTEM.ADR(XFCB));
        a.h := CHR(11H);
          (*Search for first entry.*)
        Critical.CallDos(rgstr);
        IF a.l=CHR(0FFH) THEN
          StrEdit.AssignStr('unlabelled vol', TheLabel);
        ELSE
          a.h := CHR(2FH);
            (*get Disk Transfer Address*)
          Critical.CallDos(rgstr);
          (*ES:BX now contains the DTA*)
          FOR cnt := 8 TO 18 DO
            nextchar := LowLevel.PeekByte(es,b.x+cnt);
            StrEdit.Append(TheLabel, nextchar);
        (*We do this because information from the search gets
        transferred into the DTA, not the extended file control
        block whose address we passed going into function 11H.*)
          END;
          StrEdit.CutTrailingChars(' ', TheLabel);
        END;
      END;
    END VolumeLabel;
***)


  PROCEDURE FindFiles(FileName : ARRAY OF CHAR; FileProc :
      FileInfoProc) : StringIO.ErrorMessage;
    VAR
      info : FileInfoRec;
      result : StringIO.ErrorMessage;
    BEGIN
      SaveDTA();
      result := FindFirstFile(FileName, info);
      IF result=StringIO.NoError THEN
        LOOP
          IF NOT FileProc(info) THEN
            EXIT;
          END;
          result := FindNextFile(info);
          IF result#StringIO.NoError THEN
            IF result = StringIO.NoMoreFiles THEN
              result := StringIO.NoError;
            END;
            EXIT;
          END;
        END;
      END;
      RestoreDTA();
      RETURN result;
    END FindFiles;

VAR
  rgstr: LowLevel.regpack;
BEGIN
  BaseDTA.prv := NIL;
  rgstr.a.h := CHR(2FH);
  rgstr.a.l := 0C;
  LowLevel.msdos(rgstr);
  BaseDTA.dta := LowLevel.Ptr( rgstr.es, rgstr.b.x );
  DTAStackTop := SYSTEM.ADR(BaseDTA);
    (*Now we turn around and _set_ the DTA to what DOS just told us
      it already is.  This is necessary for some reason to make the
      thing work with JPI -- probably because the address DOS returns
      doesn't mesh in some sense with the normalized addresses that
      JPI uses.*)
  rgstr.ds := LowLevel.seg( DTAStackTop^.dta );
  rgstr.d.x := LowLevel.ofs( DTAStackTop^.dta );
  rgstr.a.h := CHR(1AH);
  LowLevel.msdos(rgstr);
END Drectory.
(* CRC = 00131; 96 04 17 09 49 36 *)
