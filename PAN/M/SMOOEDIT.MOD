IMPLEMENTATION MODULE SmooEditor;
(*
Copyright (c) Delta Software, 1987-2008. All rights reserved.
System:			All-night data smoother
Last Edit:  August 3, 2008
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	Implements a circular list of editable buffers.

Revision History:
 February 20-22, 1987 from Smooth1.mod
 February 23, 1987 debugging - force >=1 line in buffer.
 March 2, 1987 - use GenList2.CycleList in NextBuffer.
   March 5, 1987 - revised as SmooEditor. remove LineProcedureType, et al.
   March 6, 1987 - filename param -> filestring
      file record element -> filename.
      better control over new filename entry.
      new header field : used; to help control when saving is needed.
   August 28, 1987 - insert UseEMS references in OpenNewBuffer.
   October 3, 1987 - use AFunctProc instead of EdFunctProcType; modify
     call to ScrnEdit to include dumDispFrame.
   April 3, 1988 - modify call to InitDispFrame to include CurrentWindow.
   April 4, 1988 - in EditBuffer, key checking is now via AKeyHandler, not
    AFunctProc (Repertoire 1.5)
   December 1, 1988 - Compass is now imported from VWindows.
   December 21, 1988 - JPI conversion.
  March 11, 1990 - use M2Strings and VStorage. New DisposeBufferList.
    Termination proc to dispose of display frame on exit.
    Use PMI Virtual Editor to facilitate overlaying actual editor.
  March 12, 1990 - don't accept Editor exit unless keyhandler wanted exit.
  November 4, 1990 - remove unnecessary AssignStr call.
  November 28, 1990 - mbc.  Move overlay installation to SmoMain.
  April 7, 1991 - don't color buffer file name in border.
  May 3, 1991 - replace Messages w/PassError.
  May 6, 1992 - turn off word wrapping; have GetBufferLine handle long lines.
  November 21-22, 1992 - use SmartScreen.MaxCol, MaxRow, not 80 & 25!
  December 3, 1992 - use PosUtils.EqualVal, not CompareStr;
  April 7, 1993 - replace SmooError with PassError.
  December 9, 1994 - replace SmartScreen and WindowPrims calls
    with VWindows calls (so can use GraphText when desired.)
    Qualify imports.
    Move module init code into proc InitBufferLists, because it should
    not run until new screen mode is set (changing screen size).
    Use OvlTermProc instead of RTSMain.
  December 10-14, 1994 - no reason to have frame for editor. Set editor
    colors and (local) box colors to black on white. Set cursor to red.
    Specify box left and right margins explicitly.
    VWindows.CurrentWindow no longer exists.
    WindowPrims no longer used.
  December 14-15, 1994 - add firstRedraw param to EditBuffer.
    In CenterLine, only center buffer if line is (almost) off the screen;
    to prevent unnecessary redraws. Add proc RedrawEditBuffer.
  December 16, 1994 - new internal proc CheckAndAdjustFilename for
    better validation, and to bring default extension into this module.
  December 17-18, 1994 - colors now from PassColor.DEF not from VGAGraphics.
    If ReadBuffer fails and buffer is empty, kill the buffer.
    Put asterisk before filename if file has been modified.
    Add return value for RenameBuffer, ReadBuffer, and SaveBuffer.
    Check for duplicate files in RenameBuffer not SaveBuffer, so can
    eliminate FileNameChecked.
    Remove proc RedrawEditBuffer; instead, add param stayToEdit to EditBuffer.
  January 17-18, 1995 - add Registration line. Put asterisk after, not before
    filename when change.
  January 21-27, 1995 - Fix bug: when ReadBuffer, if buffer is already empty, it
    actually has one line, which adds onto end of file just opened.
    Add procs FindString, CurrentCol, CursorToCol.
    Add TextCol1 to editor control record and buffer header, to keep track
    of horiz scrolling between calls.
  February 6, 1995 - fix 26-byte leak in ReadBuffer when unsuccessful read.
  February 17, 1995 - ShowDosError now includes ": " implicitly.
  February 22, 1995 - TextFileToList now has whichPart parameter.
  December 14, 1995 - change wording of messages: "buffer" s.b. "file" now.
    Add proc GetBufferName for use in SaveAs, and use new local proc
    FilenameMissing. In RenameBuffer, check if name is actually the same;
    if it is, just return quietly. In ReadBuffer, don't rename a buffer which
    already has something in it, even if it is still unnamed.
    Add proc BufferWasUsed for use in Open.
  March 17, 1996 - add proc GetBufferHandle. When new buffer is opened,
    insert it after current, not at end of list as before. When buffer is
    killed, go to previous one, not next one as before. (So that when it
    is closed, we will be where we were before it was opened.)
  April 12-16, 1996 - add proc GotoHandle. First handle should be 1, not 0,
    for better diagnostics (i.e. 0 handle is invalid.) Add proc GotoBufferName.
    RenameBuffer now checks for conflict with existing buffer name.
    Change char array params to VAR, both for feedback and for performance.
    Proc ReadBuffer now searches current and program directories.
  April 18, 1996 - add Print
  May 9, 1996 - use PassEMS instead of EMS to toggle EMS off/(on).
	January 25, 2004 - replace VGAGraphics.HorizBytes by
 		VGAGraphics.ScreenWidthChars, as part of conversion from SVGA to XGA.
  August 2-3, 2008 - GoToHandle abort on failure instead of returning false.
    Read SMC files Read Only if normal (Read/Write) open fails.
*)
IMPORT SYSTEM;
IMPORT M2Strings, StrConv, ListUtils, UserOps,
    FileIO, GenLists, Numbers, PosUtils, StringIO, VEditor,
    VStorage, VWindows, StrEdit, Drectory, EnvironUtils;
IMPORT GenList2, PassError, GraphText, DTMonText, Environ2, Colors,
  VGAGraphics, PrintIO, StrEdit2, PassEMS, FileModes;
IMPORT PassColor, PassTypes, PassReg2;


CONST
  BufferCode = 6295; (* Arbitrary: identifies a buffer record type *)
  (* the following are the locations of the box around the edit screen *)
  (* The box is drawn separately, not by ScrnEdit *)
  EditorBoxTop = 1;
  EditorBoxLeft = 1;
  EditorBoxRight = 84;
  MaxRegStrLen = VGAGraphics.ScreenWidthChars - 1;
  RegRow = -2;

  DriveSepChar = ":";
  PathSepChar  = "\";

  DefaultCommandFileExtension = "SMC";

  NOFILENAME = "<no filename>";       (* for display at top of screen *)


TYPE
  CursorPosition =       (* position of cursor in edited text *)
    RECORD
      TextRow1  : CARDINAL; (* top row on screen *)
      TextCol1  : CARDINAL; (* first text col on screen. *)
      (* relative to window, within limits of box: *)
      CursorCol, CursorRow : CARDINAL;
    END;

  BufferHeaderType =
    RECORD BFH : RECORD    (* shorthand *)
      text : GenLists.GenList;
      POS : CursorPosition;
      handle          : BufferHandle;
      filename        : PassTypes.LongFileName;
      changed         : BOOLEAN;       (* can only be true if used is true *)
      used            : BOOLEAN;
    END; END;

  BufferHeaderPtr = POINTER TO BufferHeaderType;

  BListHeader =
    RECORD BLH : RECORD      (* shorthand *)
      list : GenLists.GenList;
      (* the following is a redundant pointer; don't use it for *)
      (* list management, just for access to the current record *)
      current : BufferHeaderPtr;
    END; END;

  BuffersOpaque = POINTER TO BListHeader;

VAR
  EditorBoxBot : CARDINAL;
  RowsPerScreen : CARDINAL;
  ColsPerScreen : CARDINAL;
  frameInitialized : BOOLEAN;
  RegStr : ARRAY [0..MaxRegStrLen] OF CHAR;
  bufEdControlRec : VEditor.AnEdControlRec;
  nextHandle : BufferHandle;

  LeftMargin : CARDINAL;
  LineWidth  : CARDINAL;
  TopMargin  : CARDINAL;
  LinesPerPage : CARDINAL;

  (**** Test code:
  PROCEDURE LogBuf(Buffers : BuffersOpaque; msg : ARRAY OF CHAR);
  BEGIN
    DiagLog.MoreLog;
    DiagLog.MsgEOL(msg);
    WITH Buffers^ DO
      DiagLog.MsgCardEOL("current buffer number = ", GenLists.ElmtNow(BLH.list));
      WITH BLH.current^ DO
        DiagLog.Msg("filename= ");
        DiagLog.MsgEOL(BFH.filename);
        DiagLog.MsgCardEOL("handle= ", BFH.handle);
        DiagLog.MsgCardEOL("used= ", ORD(BFH.used));
      END; (* with *)
    END; (* with *)
    DiagLog.LessLog;
    DiagLog.Save;
  END LogBuf;
  *****)


  PROCEDURE InitBufEdRec;
    (* set the editor parameters up once and for all. *)
  BEGIN
    VEditor.InitEdRec( bufEdControlRec);
    bufEdControlRec.Col1        := EditorBoxLeft  +2;
    bufEdControlRec.Row1        := EditorBoxTop   +1;
    bufEdControlRec.Col2        := EditorBoxRight -2;
    bufEdControlRec.Row2        := EditorBoxBot   -1;
    bufEdControlRec.TextRow1    := 0;  (* will be set in EditBuffer. *)
    bufEdControlRec.TextCol1    := 0;  (* will be set in EditBuffer. *)
    bufEdControlRec.EntryForeColor     := PassColor.EditText;
    bufEdControlRec.EntryBackColor     := PassColor.EditBg;
    bufEdControlRec.EntryPointerColor  := PassColor.EditActiveLine;
    bufEdControlRec.ExitForeColor      := PassColor.EditText;
    bufEdControlRec.ExitBackColor      := PassColor.EditBg;
    bufEdControlRec.ExitPointerColor   := PassColor.EditInactiveLine;
    PassReg2.GetRegString( RegStr, MaxRegStrLen);
  END InitBufEdRec;


  PROCEDURE InitializeBufferHeader(VAR BufferHeader : BufferHeaderType);
  (* internal procedure *)
  BEGIN
    WITH BufferHeader DO
      GenLists.NewList(BFH.text);
      GenLists.ListInsert("", GenLists.StrCode, BFH.text, 1);
        (* contains one empty line *)
      BFH.POS.TextRow1 := 1;
      BFH.POS.TextCol1 := 1;
      BFH.POS.CursorCol :=1;
      BFH.POS.CursorRow :=1;
      BFH.filename:= NOFILENAME;
      BFH.changed := FALSE;
      BFH.used := FALSE;
      BFH.handle := nextHandle;
      INC( nextHandle);
    END;
  END InitializeBufferHeader;


  PROCEDURE GetBufferHandle(Buffers : BuffersOpaque) : BufferHandle;
    (* Return the unique handle of the current buffer in this list *)
  BEGIN
    RETURN Buffers^.BLH.current^.BFH.handle;
  END GetBufferHandle;


  PROCEDURE OpenNewBuffer(Buffers : BuffersOpaque);
    (* Inserts new buffer after current buffer in list *)
    VAR
      BufferHeader : BufferHeaderType;
  BEGIN
    (* NOTE - because procedure NextBuffer returns a pointer to a *)
    (* buffer header, the buffer headers must be stored in DOS memory, *)
    (* not in EMS memory. *)
    InitializeBufferHeader(BufferHeader);
    PassEMS.EMSoff;
    WITH Buffers^ DO
      GenLists.ListInsert( BufferHeader, BufferCode, BLH.list,
                           GenLists.ElmtNow(BLH.list)+1);

    END;
    PassEMS.RestoreEMS;
    NextBuffer(Buffers, 0); (* set current pointer to this buffer *)
  END OpenNewBuffer;


  PROCEDURE InitBufferList(VAR Buffers : BuffersOpaque);
  BEGIN
    IF NOT frameInitialized THEN
      frameInitialized := TRUE;
      EditorBoxBot   := VWindows.EndRow() - 2;
      InitBufEdRec;
      RowsPerScreen := bufEdControlRec.Row2 + 1 - bufEdControlRec.Row1;
      ColsPerScreen := bufEdControlRec.Col2 + 1 - bufEdControlRec.Col1;
    END;
    VStorage.DosAlloc(Buffers, SYSTEM.SIZE(Buffers^));
    GenLists.NewList(Buffers^.BLH.list);
    OpenNewBuffer(Buffers);
  END InitBufferList;


  PROCEDURE NextBuffer(Buffers : BuffersOpaque; increment : INTEGER);
    (**** WARNING - ASSUMES buffer headers are stored in DOS memory, *)
    (***  not EMS, or else current will be invalid. *)
  BEGIN
    WITH Buffers^ DO
      BLH.current := GenList2.CycleList( BLH.list, increment, BufferCode);
    END;
    bufEdControlRec.TextRow1 := 0;  (* will be set in EditBuffer. *)
    bufEdControlRec.TextCol1 := 0;  (* will be set in EditBuffer. *)
  END NextBuffer;


  PROCEDURE GotoBufferName
            (     Buffers    : BuffersOpaque;    (* in *)
              VAR filestring : ARRAY OF CHAR     (* in/out *)
            )                : BOOLEAN;          (* found? *)
    (* If there is already a buffer with the same drive and path (even if
      these were not specified now or earlier), then goes to it.
      Otherwise, if no drive or path are specified now, and there is a
      buffer with the same filename, goes to the first such buffer (in
      a circle, starting with the current buffer).
      Otherwise returns false.

      **** A little inefficient that this calls CheckAndAdjustFilename,
      ***  then ReadBuffer or RenameBuffer call it again.
    *)
    VAR
      cycleCount : CARDINAL;
      possibleHit : CARDINAL;
      drive1, drive2 : CHAR;
      path1, path2 : PassTypes.LongFileName;
      file1, file2 : PassTypes.ShortFileName;
      noPathSpecified : BOOLEAN;

  BEGIN
    IF NOT CheckAndAdjustFilename( filestring, FALSE) THEN
      RETURN FALSE;
    END;
    Drectory.GetDrivePathAndName( filestring, drive1, path1, file1);
    noPathSpecified := M2Strings.Length( file1) =
                       M2Strings.Length( filestring);
    possibleHit := 0;
    WITH Buffers^ DO
      FOR cycleCount := 1 TO GenLists.ListLength( BLH.list) DO
        Drectory.GetDrivePathAndName( BLH.current^.BFH.filename,
                                      drive2, path2, file2);
        IF PosUtils.Equal(file1, file2) THEN
          IF (drive1 = drive2) AND PosUtils.Equal(path1, path2) THEN
            RETURN TRUE;
          END;
          IF noPathSpecified THEN
            IF possibleHit = 0 THEN
              possibleHit := cycleCount;
            END;
          END;
        END; (* if PosUtils.Equal *)
        NextBuffer( Buffers, 1);
      END; (* for cycleCount *)
      IF possibleHit # 0 THEN
        NextBuffer( Buffers, possibleHit-1);
        RETURN TRUE;
      END;
    END; (* with *)
    RETURN FALSE;
  END GotoBufferName;


  PROCEDURE GotoHandle
            ( Buffers        : BuffersOpaque;         (* in/out *)
              handle         : BufferHandle           (* in *)
            );
    (* aborts if no such handle for this buffer. *)
    VAR
      cycleCount : CARDINAL;
  BEGIN
    WITH Buffers^ DO
      FOR cycleCount := 1 TO GenLists.ListLength( BLH.list) DO
        IF BLH.current^.BFH.handle = handle THEN
          RETURN;
        END;
        NextBuffer( Buffers, 1);
      END; (* for *)
      HALT;
    END; (* with *)
  END GotoHandle;


  PROCEDURE DisposeBufferList( VAR Buffers : BuffersOpaque);  (* in/out *)
    (* Dispose of storage associated with this buffer list. *)
    VAR
      i : CARDINAL;
      current : BufferHeaderPtr;
  BEGIN
    IF Buffers # NIL THEN
      WITH Buffers^ DO
        FOR i := 1 TO GenLists.ListLength( BLH.list) DO
          current := GenList2.GetCheckElmtAdr( BLH.list, i, BufferCode);
          GenLists.DisposeList( current^.BFH.text);
        END;
        GenLists.DisposeList( BLH.list);
      END;
      VStorage.DosDealloc(Buffers, SYSTEM.SIZE(Buffers^));
    END; (* if Buffers *)
  END DisposeBufferList;


  PROCEDURE OkToKillCurrent(Buffers : BuffersOpaque) : BOOLEAN;
    (* internal *)
  BEGIN
    RETURN (NOT Buffers^.BLH.current^.BFH.changed OR
            PassError.AskYesNo(
                      "Editing changes in this file have not been saved. ",
                      "Abandon these changes?")
           )
  END OkToKillCurrent;


  PROCEDURE OkToClearBuffers(Buffers : BuffersOpaque) : BOOLEAN;
    VAR
      cycleCount : CARDINAL;
      nchanged  : CARDINAL;
      strNchanged : ARRAY [0..3] OF CHAR;
  BEGIN
    nchanged := 0;
    WITH Buffers^ DO
      FOR cycleCount := 1 TO GenLists.ListLength( BLH.list) DO
        IF BLH.current^.BFH.changed THEN
          INC( nchanged);
        END;
        NextBuffer( Buffers, 1);
      END;
    END;
    IF nchanged > 0 THEN
      StrConv.CardinalToStr( nchanged, 3, strNchanged);
      RETURN PassError.AskYesNo( strNchanged,
               " files have unsaved editing changes. OK to abandon them?");
    END;
    RETURN TRUE
  END OkToClearBuffers;


  PROCEDURE KillBuffer(Buffers : BuffersOpaque);
    (* and position to previous (not next) buffer. *)
  BEGIN
    IF OkToKillCurrent(Buffers) THEN
      WITH Buffers^ DO
        GenLists.DisposeList(BLH.current^.BFH.text);
        IF GenLists.ListLength( BLH.list) = 1 THEN
          (* can't completely remove only buffer, so reset it *)
          InitializeBufferHeader(BLH.current^);
        ELSE
          GenLists.ListDelete( BLH.list, GenLists.ElmtNow( BLH.list), 1);
          NextBuffer( Buffers, -1);
        END;
      END;
    END ; (* if OktoKillCurrent *)
  END KillBuffer;


  PROCEDURE CheckAndAdjustFilename
            ( VAR fname      : ARRAY OF CHAR;
                  validate   : BOOLEAN
            )                : BOOLEAN;
    VAR
      dosErr : StringIO.ErrorMessage;
  BEGIN
    IF M2Strings.Length( fname) = 0 THEN
      RETURN FALSE;
    END;
    StrEdit.CAPstr( fname);
    StrEdit.CrunchBlanks( fname);
    Environ2.DefaultExtension( fname, DefaultCommandFileExtension);
    IF validate THEN
      IF NOT Environ2.ValidFilename( fname, dosErr) THEN
          PassError.ShowDosError( fname, " is not a valid filename", dosErr);
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END CheckAndAdjustFilename;


  PROCEDURE FilenameMissing( Buffers : BuffersOpaque) : BOOLEAN;
  BEGIN
    RETURN PosUtils.EqualVal( Buffers^.BLH.current^.BFH.filename, NOFILENAME);
  END FilenameMissing;


  PROCEDURE GetBufferName( Buffers  : BuffersOpaque;       (* in *)
                          VAR filestring : ARRAY OF CHAR   (* out*)
                        ) : BOOLEAN;                       (* any name? *)
    (* returns false and empty filestring if no name yet. *)
  BEGIN
    IF FilenameMissing( Buffers) THEN
      StrEdit.AssignStr( "", filestring);
      RETURN FALSE;
    END;
    M2Strings.Assign( Buffers^.BLH.current^.BFH.filename, filestring);
    RETURN TRUE;
  END GetBufferName;



  PROCEDURE RenameBuffer( Buffers  : BuffersOpaque;        (* in/out *)
                          VAR filestring : ARRAY OF CHAR   (* in/out *)
                        ) : BOOLEAN;                       (* ok? *)
    VAR
      bufNum, bufNum2 : INTEGER;
  BEGIN
    IF NOT CheckAndAdjustFilename( filestring, TRUE) THEN
      RETURN FALSE;
    END;
    WITH Buffers^ DO
      IF PosUtils.EqualVal( BLH.current^.BFH.filename, filestring) THEN
        RETURN TRUE;         (* no change. *)
      END;
      bufNum := GenLists.ElmtNow( BLH.list);
      IF GotoBufferName( Buffers, filestring) THEN
        bufNum2 := GenLists.ElmtNow( BLH.list);
        IF bufNum # bufNum2 THEN
          PassError.MessageBox2( BLH.current^.BFH.filename,
                                 " is already open");
          NextBuffer( Buffers, bufNum - bufNum2);
          RETURN FALSE;
        END;
      END; (* if GotoBufferName *)
      WITH BLH.current^ DO
        IF FileIO.FileExists( filestring) AND
          NOT PassError.AskYesNo( filestring,
                " already exists. Do you want to overwrite it")
        THEN
          RETURN FALSE;
        END;
        M2Strings.Assign(filestring, BFH.filename);
        IF BFH.used  THEN
          BFH.changed := TRUE;
        END;
      END;
    END;
    RETURN TRUE;
  END RenameBuffer;


  PROCEDURE ReadBuffer( Buffers  : BuffersOpaque;          (* in/out *)
                        VAR filestring : ARRAY OF CHAR     (* in/out *)
                        ) : BOOLEAN;                       (* ok? *)
    (* For now, adds new text preceding current line
      this should work even for empty existing buffer, but may
      be counter-intuitive.

      File search strategy:
      A. If a path is specified, use it.
      B. If no path is specified, look first in current directory,
        then in program directory.

      Opens Read/Write if possible, else Read Only.

      If read fails and (new) buffer is closed, does not guarantee
      which buffer is current after returning.

    *)
    VAR
      TempText : GenLists.GenList;
      DosErrorMsg : StringIO. ErrorMessage;
      ok, firstTry : BOOLEAN;
      filestring2 : PassTypes.LongFileName;

    PROCEDURE ReadFile();
    BEGIN;
      DosErrorMsg := ListUtils.TextFileToList( filestring2, TempText, ListUtils.NeedAll);
    END ReadFile;

  BEGIN (* proc ReadBuffer *)
    ok := FALSE;
    IF CheckAndAdjustFilename( filestring, TRUE) THEN
      GenLists.NewList(TempText);
      M2Strings.Assign( filestring, filestring2);
      firstTry := TRUE;
      LOOP
        (* Lets us ask for the file explicitly by directory.
         Note: an early problem, with FindFile (via TextFileToList) looking
         in program directory prematurely, was resolved in 1996 when FindFile
         was made equivalent to OpenFile.
        *)
        IF FileIO.FileExists( filestring2) THEN
          ReadFile;
          IF DosErrorMsg # StringIO.NoError THEN
            FileModes.SetMode(FileModes.ReadAccess+FileModes.ShareRead);
            ReadFile;
            FileModes.RestoreMode;
          END;
        ELSE
          DosErrorMsg := StringIO.FileNotFound;
        END;
        IF DosErrorMsg = StringIO.NoError THEN
          (* found and read the file. *)
          WITH Buffers^.BLH.current^ DO
            IF BFH.used THEN
              BFH.changed := TRUE;
              GenLists.JoinLists( TempText, BFH.text,
                                  BFH.POS.TextRow1 + BFH.POS.CursorRow - 1);
            ELSE
              (* buffer was empty. *)
              BFH.used := TRUE;
              GenLists.DisposeList( BFH.text);
              BFH.text := TempText;
              M2Strings.Assign(filestring2, BFH.filename);
              M2Strings.Assign(filestring2, filestring);
            END;
            ok := TRUE;
          END;
          EXIT;
        (* didn't find it: do we get another try? *)
        ELSIF firstTry AND
          (DosErrorMsg = StringIO.FileNotFound) AND
          NOT (PosUtils.Present( DriveSepChar, filestring2) OR
              PosUtils.Present( PathSepChar, filestring2))
        THEN
          (* Just a filename was specified, and it wasn't found in the
            current directory, so let's try the program directory:
          *)
          firstTry := FALSE;
          Environ2.GetExePath( filestring2);
          StrEdit.Append( filestring2, filestring);
        ELSE
          (* nope, no more tries allowed: *)
          GenLists.DisposeList( TempText);
          IF NOT firstTry THEN
            (* this was the only first try ermsg that gave us a 2nd try: *)
            DosErrorMsg := StringIO.FileNotFound;
          END;
          PassError.ShowDosError("Cannot read file ", filestring, DosErrorMsg);
          EXIT;
        END;
      END; (* loop  *)
    END;
    (* If we read unsuccessfully into an empty buffer, kill the buffer. *)
    WITH Buffers^.BLH.current^ DO
      IF NOT BFH.used THEN
        KillBuffer( Buffers); (* Note: not defined which buffer is now current. *)
      END;
    END;
    RETURN ok;
  END ReadBuffer;


  PROCEDURE SaveBuffer(Buffers : BuffersOpaque           (* in/out *)
                      ) : BOOLEAN;                       (* ok? *)
    VAR
      DosErrorMsg : StringIO. ErrorMessage;
  BEGIN
    WITH Buffers^.BLH.current^ DO
      IF NOT BFH.used THEN
        PassError.MessageBox1(
          "This edit file is empty; there is nothing to save");
      ELSIF  NOT BFH.changed THEN
        PassError.MessageBox1(
                 "This file has not been changed since it was last saved");
      ELSIF FilenameMissing( Buffers) THEN
        PassError.MessageBox1(
"This file has no name. Please use the File/saveAs command to give it one");
      ELSE
        DosErrorMsg := ListUtils.TextListToFile(BFH.text, BFH.filename);
        IF DosErrorMsg = StringIO.NoError THEN
          BFH.changed := FALSE;
          RETURN TRUE;
        END;
        PassError.ShowDosError( "Cannot write file ", BFH.filename,
                                DosErrorMsg);
      END;
    END;
    RETURN FALSE;
  END SaveBuffer;


  PROCEDURE BufferWasUsed(Buffers : BuffersOpaque           (* in *)
                         ) : BOOLEAN;                       (* answer *)
  BEGIN
    RETURN Buffers^.BLH.current^.BFH.used;
  END BufferWasUsed;


  PROCEDURE BufferLength( Buffers : BuffersOpaque)       (* in  *)
                       : CARDINAL;                       (* out *)
    (* return the number of lines in the current buffer. *)
  BEGIN
    RETURN  GenLists.ListLength( Buffers^.BLH.current^.BFH.text)
  END BufferLength;


  PROCEDURE CurrentLine( Buffers : BuffersOpaque)        (* in  *)
                       : CARDINAL;                       (* out *)
    (* return the current line number in the current buffer. *)
  BEGIN
    WITH Buffers^.BLH.current^ DO
      RETURN  BFH.POS.TextRow1 + BFH.POS.CursorRow -1;
    END;
  END CurrentLine;


  PROCEDURE CurrentCol( Buffers : BuffersOpaque)        (* in  *)
                       : CARDINAL;                       (* out *)
    (* return the current column number in the current buffer. *)
  BEGIN
    WITH Buffers^.BLH.current^ DO
      RETURN  BFH.POS.TextCol1 + BFH.POS.CursorCol -1;
    END;
  END CurrentCol;


  PROCEDURE GetBufferLine( Buffers : BuffersOpaque;       (* in *)
                           n  : CARDINAL;                 (* in *)
                           VAR contents : EditLineType);  (* out *)
    (* return the contents of line n of the current buffer. *)
    VAR
      typecode, size : CARDINAL;
      linePointer : POINTER TO EditLineType;
  BEGIN
    WITH Buffers^.BLH.current^ DO
      GenLists.GetElmtAdr( BFH.text, n, linePointer, size, typecode);
      IF size > MAXLINE THEN
        (* there will be no null terminator.  *)
        M2Strings.Assign( linePointer^, contents);
      ELSE
        (* because the string pointed to may not have null terminator. *)
        ListUtils.GetStr( BFH.text, n, contents);
      END;
    END; (* with Buffers^.current^ *)
  END GetBufferLine;


  PROCEDURE CenterLine( Buffers : BuffersOpaque;       (* in/out *)
                        line    : CARDINAL);           (* in *)
  (* Ensure that the cursor will be on the specified line number of the
    buffer, (so this line must be visible).
    If the screen needs to be scrolled, put the specified line
    in the center of the screen.
  *)
  BEGIN
    WITH Buffers^.BLH.current^ DO
      (* ensure line is in range *)
      line := Numbers.Min(line, GenLists.ListLength(BFH.text));
      (* Bottom line on screen is not ok; not enough context. *)
      IF NOT Numbers.CardIsBetween( BFH.POS.TextRow1, line,
                                    BFH.POS.TextRow1 + RowsPerScreen - 2 )
      THEN
        BFH.POS.TextRow1 :=
          Numbers.IntMax(1, INTEGER(line) - INTEGER(RowsPerScreen DIV 2) + 1);
      END;
      BFH.POS.CursorRow := line - BFH.POS.TextRow1 + 1;
      BFH.POS.CursorCol := 1;
    END;
  END CenterLine;


  PROCEDURE CursorToCol( Buffers : BuffersOpaque;  (* in/out *)
                         col     : CARDINAL);      (* in *)
  (* Ensure that the cursor will be on the specified column of text
    If the screen needs to be scrolled horizontally, just scroll enough
    to make the column visible, no more.
  *)
    VAR
      lastVisibleCol : CARDINAL;
  BEGIN
    WITH Buffers^.BLH.current^ DO
      col := Numbers.Min( col, MAXLINE);
      IF col < BFH.POS.TextCol1 THEN
        BFH.POS.TextCol1 := col;
      ELSE
        lastVisibleCol := BFH.POS.TextCol1 + ColsPerScreen - 1;
        IF col > lastVisibleCol THEN
          BFH.POS.TextCol1 := col + 1 - ColsPerScreen;
        END;
      END;
      BFH.POS.CursorCol := col + 1 - BFH.POS.TextCol1;
    END;
  END CursorToCol;



  PROCEDURE EditBuffer(Buffers : BuffersOpaque;          (* in^out *)
                       EdKeyHandler : UserOps.AKeyHandler; (* in *)
                       mustRedraw : BOOLEAN;             (* in *)
                       stayToEdit : BOOLEAN              (* in *)
                      ): EditResult;                     (* out *)
  (* call the editor for the specified buffer. At a minimum, the
    current line pointer will be updated. If "mustRedraw" (or the
    first line has changed), will redraw the screen. If "stayToEdit",
    then will actually let the user edit, checking keys with EdKeyHandler
    and returning result when done.
  *)
    VAR
      SaveHandler   : UserOps.AKeyHandler;
      saveCursor : Colors.AColor;

    PROCEDURE RedrawBox( changed : BOOLEAN; VAR filename : ARRAY OF CHAR);
      VAR
        len : CARDINAL;
        str : PassTypes.LongFileName;
    BEGIN
      VWindows.SetForeColor( PassColor.EditBox);
      VWindows.SetBackColor( PassColor.EditBg);
      VWindows.DrawBox( VWindows.SingleBox,
                EditorBoxLeft, EditorBoxTop, EditorBoxRight, EditorBoxBot);
      (* write centered filename at top of box *)
      M2Strings.Concat( " ", filename, str);
      IF changed THEN
        StrEdit.Append( str, "* ");
      ELSE
        StrEdit.Append( str, " ");
      END;
      len := M2Strings.Length( str);
      VWindows.DrawStr( (EditorBoxLeft + EditorBoxRight - len) DIV 2,
                    EditorBoxTop, SYSTEM.ADR(str), len);
    END RedrawBox;

  BEGIN
    (* save existing key handler before changing it. *)
    SaveHandler := UserOps.TheKeyHandler;
    UserOps.TheKeyHandler := EdKeyHandler;
    bufEdControlRec.DisplayAndReturn := NOT stayToEdit;
    WITH Buffers^.BLH.current^ DO
      IF mustRedraw THEN
        RedrawBox( BFH.changed, BFH.filename);
        DTMonText.DrawExtraLine( RegRow, RegStr);
      END;
      (* If we have just switched buffers, then bufEdControlRec.TextRow1
        and TextCol1 will be invalid, but we'll be redrawing anyway.
      *)
      IF (bufEdControlRec.TextRow1 # BFH.POS.TextRow1) OR
         (bufEdControlRec.TextCol1 # BFH.POS.TextCol1)
      THEN
        mustRedraw := TRUE;
      END;
      bufEdControlRec.CursorCol := BFH.POS.CursorCol;
      bufEdControlRec.CursorRow := BFH.POS.CursorRow;
      bufEdControlRec.TextRow1  := BFH.POS.TextRow1;
      bufEdControlRec.TextCol1  := BFH.POS.TextCol1;
      bufEdControlRec.RedrawOnEntry := mustRedraw;

      saveCursor := GraphText.GetCursorColor();
      GraphText.SetCursorColor( PassColor.EditCursor);
      VEditor.TheEditor( BFH.text, bufEdControlRec);
      GraphText.SetCursorColor( saveCursor);
      GraphText.ClearCursor;

      IF bufEdControlRec.ChangeMade THEN
        IF NOT BFH.changed THEN
          BFH.changed := TRUE;
          RedrawBox( TRUE, BFH.filename);
        END;
        BFH.used    := TRUE;
      END;

      BFH.POS.CursorCol := bufEdControlRec.CursorCol;
      BFH.POS.CursorRow := bufEdControlRec.CursorRow;
      BFH.POS.TextRow1  := bufEdControlRec.TextRow1 ;
      BFH.POS.TextCol1  := bufEdControlRec.TextCol1 ;
    END ; (* with Buffers *)
    (* restore original key handler. *)
    UserOps.TheKeyHandler := SaveHandler;

    RETURN bufEdControlRec.EdLastKey;
  END EditBuffer;


  PROCEDURE FindString( Buffers : BuffersOpaque;       (* in/out *)
                        VAR string  : ARRAY OF CHAR    (* in *)
                      )             : BOOLEAN;         (* found? *)
    (* Search for the specified string in the buffer, starting at
      the current position plus one char. If found, change the current
      position to the found string and return true. If not found, leave
      current position unchanged, and return false.
    *)
    VAR
      lineNum, lastLine : CARDINAL;
      colPos : CARDINAL;
      lineText : EditLineType;
  BEGIN
    StrEdit.CAPstr( string);
    lineNum  := CurrentLine( Buffers);
    lastLine := BufferLength( Buffers);
    colPos := CurrentCol( Buffers);
    WHILE lineNum <= lastLine DO
      GetBufferLine( Buffers, lineNum, lineText);
      StrEdit.CAPstr( lineText);
      colPos := PosUtils.Positn( string, lineText, colPos);
      IF colPos <= HIGH(lineText) THEN
        CenterLine( Buffers, lineNum);
        CursorToCol( Buffers, colPos + M2Strings.Length(string));
        CursorToCol( Buffers, colPos + 1);
        RETURN TRUE;
      END;
      INC(lineNum);
      colPos := 0;
    END;
    RETURN FALSE;
  END FindString;


  PROCEDURE CheckTextPrintSettings() : BOOLEAN;
  BEGIN
    LOOP
      IF NOT (
        DTMonText.ReadCardinal( "Left margin (spaces): ", LeftMargin, 2) AND
        DTMonText.ReadCardinal( "Chars/line total: ", LineWidth, 3)
        )
      THEN
        RETURN FALSE;
      END;
      IF (LineWidth > LeftMargin + 20) AND (LineWidth <= MAXLINE) THEN
        EXIT;
      END;
      PassError.Beep;
    END; (* loop  *)
    LOOP
      IF NOT (
        DTMonText.ReadCardinal( "Top margin (lines): ", TopMargin, 2) AND
        DTMonText.ReadCardinal( "Lines/page total: ",  LinesPerPage, 2)
        )
      THEN
        RETURN FALSE;
      END;
      IF (LinesPerPage > TopMargin + 10) THEN
        EXIT;
      END;
      PassError.Beep;
    END; (* loop  *)
    RETURN TRUE;
  END CheckTextPrintSettings;


  PROCEDURE Print( Buffers : BuffersOpaque) : BOOLEAN;
    (* Prints the current buffer; returns false if printer error. *)
    CONST
      PageNumWidth = 3;      (* including a space *)
    VAR
      lineCount, page : CARDINAL;
      header, lineText : EditLineType;

    PROCEDURE PrintLine;
      VAR
        saveLine : EditLineType;
    BEGIN
      IF lineCount = LinesPerPage THEN
        saveLine := lineText;
        IF page # 0 THEN
          PrintIO.NewPage;
        END;
        Header;
        lineText := saveLine;
      END;
      PrintIO.StringEOL( lineText);
      INC(lineCount);
    END PrintLine;

    PROCEDURE Header;
      VAR
        numStr : ARRAY [0..PageNumWidth] OF CHAR;

      PROCEDURE BlankLines( n : CARDINAL);
      BEGIN
        lineText := "";
        WHILE n > 0 DO
          PrintLine;
          DEC(n);
        END;
      END BlankLines;

    BEGIN
      lineCount := 0;
      INC(page);
      StrConv.CardinalToStr( page, 1, numStr);
      BlankLines( TopMargin);
      M2Strings.Concat(header, numStr, lineText);
      PrintLine;
      BlankLines(2);
    END Header;

    PROCEDURE PrintAllLines;
      VAR
        lineNum, extraMargin, p1  : CARDINAL;
        saveChar : CHAR;
    BEGIN
      FOR lineNum := 1 TO BufferLength(Buffers) DO
        GetBufferLine( Buffers, lineNum, lineText);
        extraMargin := 0;
        LOOP
          StrEdit.InsertTimes( " ", lineText, 0, LeftMargin + extraMargin);
          IF M2Strings.Length( lineText) > LineWidth THEN
            p1 := PosUtils.BreakPoint( lineText, LineWidth, " -,.;:") + 1;
            IF p1 < LineWidth DIV 2 THEN
              p1 := LineWidth;
            END;
            saveChar := lineText[p1];
            lineText[p1] := 0C;
            PrintLine;
            lineText[ p1] := saveChar;
            M2Strings.Delete(lineText, 0, p1);
            extraMargin := 10;
          ELSE
            PrintLine;
            EXIT;
          END;
        END;
      END;
    END PrintAllLines;


  BEGIN
    IF NOT CheckTextPrintSettings() THEN
      RETURN FALSE;
    END;
    PrintIO.Reset;
    PassError.PleaseWait1( "Printing. Press Control-Break to stop");
    (* init header: *)
    EnvironUtils.GetDateTimeStr( TRUE, lineText);
    StrEdit2.Concat4( lineText, "  ", Buffers^.BLH.current^.BFH.filename,
                      "  p.", header);
    StrEdit.Center( header, LineWidth - 2 * PageNumWidth);
    StrEdit.CutTrailingChars(" ", header);
    page := 0;
    lineCount := LinesPerPage;
    Header;
    PrintAllLines;
    PrintIO.NewPage;
    RETURN NOT PrintIO.Failed();
  END Print;


BEGIN
  frameInitialized := FALSE;
  nextHandle := 1;
  LeftMargin := 3;
  LineWidth  := 80;
  TopMargin  := 1;
  LinesPerPage := 60;
END  SmooEditor.
(* CRC = 57869;108 08 03 18 20 52 *)
