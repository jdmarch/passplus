IMPLEMENTATION MODULE Browser;
(*
Copyright (c) Delta Software, 1995-1996. All rights reserved.
System:     PASS PLUS
Last Edit:  May 9, 1996 7:21 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Simple full-screen text file browser.

Revision History:
  February 22, 1995 - new. 
  February 25, 1995 - re-export ListUtils.WhichPartOfFile so user doesn't
    need to import ListUtils.
  February 26, 1995 - plug small leak when file not readable.
  May 9, 1996 - yikes! forgot to set file mode.
*)
IMPORT SYSTEM;
IMPORT VEditor, StringIO, StrEdit, GenLists, ListUtils, ScrnTypes, Key,
  UserOps, M2Strings, ControlUtils, DspFiles, VWindows;
IMPORT PassError, Colors, Frames2, FileModes;


PROCEDURE BrowseKeyHandler( FrameRec : ScrnTypes.DisplayFrame; (* not used *)
                    VAR LastKey  : CARDINAL;         (* in/out *)
                    VAR NextFrame: ScrnTypes.AFrameName );     (* out *)
  (* This procedure is temporarily substituted for UserOps.TheKeyHandler
    to process non-editor keys while editing. If such a key is found,
    it is replaced by its position in standard keys, plus 1, and the
    editor is signalled to return to its caller.
  *)
BEGIN
  CASE LastKey OF
    Key.Escape,
    Key.F1:
      StrEdit.AssignStr( "X", NextFrame); (* Tell Editor to return to caller *)
    ELSE
      StrEdit.AssignStr( "", NextFrame);  (* Tell Editor to keep editing. *)
  END;
END BrowseKeyHandler;


PROCEDURE Browse
          ( filename         : ARRAY OF CHAR;
            helpFrameName    : ARRAY OF CHAR;
            whichSection     : WhichPartOfFile
          )                  : BOOLEAN;
  (* Lets user browse the specified file. 
    Shows error message and returns false if file not readable. 
    If whichSection=NeedEnd, begins with cursor on last line,
    else on first line. Also, if file is long, truncates beginning or
    end of file, respectively, unless whichSection = NeedAll.
    Displays specified help screen if help key is pressed.
  *)
  
  VAR
    textList        : GenLists.GenList;
    erms            : StringIO.ErrorMessage;
    bufEdControlRec : VEditor.AnEdControlRec;
    SaveHandler     : UserOps.AKeyHandler;
    thisFrame       : ScrnTypes.AFrameName;
    linesInFile, rowsPerScreen : CARDINAL;

BEGIN
  GenLists.NewList( textList);
  FileModes.SetMode( FileModes.ReadAccess + FileModes.ShareRW);
  erms := ListUtils.TextFileToList( filename, textList, whichSection);
  FileModes.RestoreMode;
  IF erms # StringIO.NoError THEN
    GenLists.DisposeList( textList);
    PassError.ShowDosError( "Can't read file ", filename, erms);
    RETURN FALSE;
  END;

  VEditor.InitEdRec( bufEdControlRec);
  INC( bufEdControlRec.Col1,2);
  INC( bufEdControlRec.Row1);
  DEC( bufEdControlRec.Col2);
  DEC( bufEdControlRec.Row2, 2);
  bufEdControlRec.EntryForeColor        := Colors.Black;
  bufEdControlRec.EntryBackColor        := Colors.LightGrey;
  bufEdControlRec.EntryPointerColor     := Colors.LightRed;
  
  bufEdControlRec.ReadOnly := TRUE;
  IF whichSection = ListUtils.NeedEnd THEN
    (* put cursor on last line of file *)
    rowsPerScreen := bufEdControlRec.Row2 + 1 - bufEdControlRec.Row1;
    linesInFile := GenLists.ListLength( textList);
    IF linesInFile > rowsPerScreen THEN
      bufEdControlRec.TextRow1 := linesInFile - rowsPerScreen + 1;
    END;
    bufEdControlRec.CursorRow := linesInFile + 1 - bufEdControlRec.TextRow1;
  END;
  SaveHandler := UserOps.TheKeyHandler;
  UserOps.TheKeyHandler := BrowseKeyHandler;
  LOOP
    VWindows.ClearScreen;
    Frames2.AddFrameToScreen( DspFiles.MainFrame^.FromFile,
                              "BrowseFileBot");
    VWindows.DrawBox( VWindows.SingleBox, 
                      bufEdControlRec.Col1 - 2, bufEdControlRec.Row1-1,
                      bufEdControlRec.Col2 + 1, bufEdControlRec.Row2+1);
    VEditor.TheEditor( textList, bufEdControlRec);
    CASE bufEdControlRec.EdLastKey OF
        Key.Escape :
        EXIT;
      | Key.F1:
          M2Strings.Assign( helpFrameName, thisFrame);
          ControlUtils.FrameSeqReturn( DspFiles.MainFrame, thisFrame);
      ELSE;
    END;
  END;
  UserOps.TheKeyHandler := SaveHandler;
  GenLists.DisposeList( textList);
  RETURN TRUE;
END Browse;


END Browser.
(* CRC = 18974; 96 05 09 07 21 22 *)

