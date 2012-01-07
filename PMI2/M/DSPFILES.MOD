IMPLEMENTATION MODULE DspFiles;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844

 Portions (c) Copyright Delta Software, 1992-1993.
 
 November 21-23, 1992 -jm - for crude support of 43, 50, etc line screens,
  modify ReMapRow and UnPackFrame, so that the first or last line of a frame,
  if it is 23, 24, or 25, is changed relative to screen length.
  This is necessary because
  my screen compiler enhancements add blank lines as needed to fill out
  a 25-line screen, so I can't use PMI's built-in screen-size args.
  Also modify GetFrameFromList to bump up the last line of an input
  screen so it will stay beneath the prompt line on tall screens.

    December 1, 1992 - jdm - Use new PosUtils.EqualVal where needed.
    November 13, 1993 - JDM - modify proc AdjustRow to allow for 
      explicitly tall frames (at present, only used in new graphics mode).
    December 9, 1994 - JDM - to allow greater flexibility in graphics
      modes replace old SmartScreen.MaxRow by new var MaxRow, initialized
      to VWindows.EndRow() on each call of GetFrameFromList.
    December 13, 1994 - eliminate VWindows.AWindowHandle and Editor fields.
    December 14, 1994 - remove attribute handling in UnPackFrame
 *
 *)

FROM NdxTypes IMPORT NdxRecord;
FROM ScrnTypes IMPORT DisplayFrameRec;
  (*We have to import these separately because of a bug in Stony
    Brook M2; TSIZE doesn't take qualified identifiers.*)

IMPORT ErrorManager;
IMPORT ErrorNames;
IMPORT FileIO;
IMPORT GenLists;
IMPORT M2Strings;
IMPORT MsColors;
IMPORT NdxBones;
IMPORT PosUtils;
IMPORT ScrnTypes;
IMPORT ScrnUtl1;
IMPORT StrEdit;
IMPORT StringIO;
IMPORT SYSTEM;
IMPORT VStorage;
IMPORT VWindows;

CONST
  (* Screen positions are numbered from 1. *)
  NormalMaxRow=25;           (* SmartScreen. *)
  (* But frame coordinates are measured from 0! *)
  FirstRowToAdjust = 23;

VAR
  MaxRow : CARDINAL;         (* set on entry to GetFrameFromList. *)
  MaxCol : CARDINAL;


  PROCEDURE ReMapCol( TheFrame: ScrnTypes.DisplayFrame;
      DspFileCol: CARDINAL ): CARDINAL;
    VAR
      diff: CARDINAL;
    BEGIN
      IF DspFileCol > MaxCol THEN
        IF DspFileCol <= 128 THEN
          RETURN MaxCol;
        ELSIF DspFileCol <= 256 THEN
          diff := 256 - DspFileCol;
          IF diff <= MaxCol THEN
            RETURN MaxCol - diff;
          END;
        END;
        ErrorNames.WarningName( 'InvCrd' );
      END;
      RETURN DspFileCol;
    END ReMapCol;

  PROCEDURE AdjustRow( TheFrame: ScrnTypes.DisplayFrame;
                       VAR row : CARDINAL);
    (* jdm November 21, 1992 - a bit kludgy; idea is to make sure *)
    (* that frames that are on the bottom of a 25-line screen are *)
    (* also on the bottom of taller screens. *)
    (* We don't adjust a frame which is explicitly tall *)
  BEGIN (* procedure AdjustRow *)
    IF (row >= FirstRowToAdjust) AND (row <= NormalMaxRow) THEN
      INC(row, MaxRow - NormalMaxRow);
    END; (* if row *)
  END AdjustRow; (* procedure *)



  PROCEDURE ReMapRow( TheFrame: ScrnTypes.DisplayFrame;
      DspFileRow: CARDINAL ): CARDINAL;
    VAR
      diff: CARDINAL;
    BEGIN
      IF DspFileRow > VWindows.EndRow() THEN
        IF DspFileRow <= 128 THEN
          RETURN VWindows.EndRow();
        ELSIF DspFileRow <= 256 THEN
          diff := 256 - DspFileRow;
          IF diff <= VWindows.EndRow() THEN
            RETURN MaxRow - diff;
          END;
        END;
        ErrorNames.WarningName( 'InvCrd' );
      END;
      AdjustRow( TheFrame, DspFileRow);          (* jdm *)
      RETURN DspFileRow;
    END ReMapRow;



  PROCEDURE OpenDisplayFile(VAR TheDspFile : ScrnTypes.DisplayFile;
      fname : ARRAY OF CHAR): BOOLEAN;
    VAR
      tmpstr: ScrnTypes.AFrameName;
      RightVersion : BOOLEAN;
      TypeCode: CARDINAL;
    BEGIN (*OpenDisplayFile*)
      IF (MainFrame = NIL) THEN
        ScrnTypes.InitDisplayFrame( MainFrame);
      END;
        (* find and open the file if it exists *)
      IF NOT NdxBones.OpenNdxFile( TheDspFile, fname ) THEN
        RETURN FALSE;
      END;
      IF NdxBones.InitBuffer( TheDspFile, 'RepVers' ) THEN
        GenLists.GetElmt( TheDspFile^.ListBuf, 1, tmpstr, TypeCode );
        IF PosUtils.EqualVal( tmpstr, '1.5c' ) THEN
          RightVersion := TRUE;
        ELSE
          RightVersion := FALSE;
        END;
      ELSE
        RightVersion := FALSE;
      END;
      IF NOT RightVersion THEN
        ErrorNames.WarningName( 'RecompileDsp' );
      END;
      IF (MainFrame^.FromFile = NIL) THEN
        MainFrame^.FromFile := TheDspFile;
      END;
      RETURN TRUE;
    END OpenDisplayFile;


  PROCEDURE CloseDisplayFile(VAR TheDspFile : ScrnTypes.DisplayFile);
    BEGIN
      IF TheDspFile # NIL THEN
        WITH TheDspFile^ DO
          (*Note that we don't call CloseNdxFile here because it
            pulls in code that updates the file's ndx if it's been
            changed.  Since we don't write to NdxFile's in the
            basic screen system, we can avoid linking all that code
            in by doing a few extra deallocations here.*)
          GenLists.DisposeList( ListBuf);
          GenLists.DisposeList( StructLst);
          GenLists.DisposeList( Ndx );
          GenLists.DisposeList( AltKeys );
            (*Note that we don't dispose of the FileBufPtr because
              it should always have been absorbed into the ListBuf.*)
          IF handle # 0 THEN
            (*handle may be 0 if the NdxFile record was initialized
              but never passed to OpenNdxFile.*)
            StringIO.PrintMessage( FileIO.CloseHandle( handle) );
          END;
        END;
        VStorage.DosDealloc( TheDspFile, SYSTEM.TSIZE(NdxRecord) );
      END;
    END CloseDisplayFile;


  PROCEDURE UnPackFrame( PackedRec: ScrnTypes.PackedFrame; VAR FrameRec:
      ScrnTypes.DisplayFrame);
    BEGIN
      WITH FrameRec^ DO
(*
        PushedFrame := NIL;
  DO NOT set PushedFrame to NIL because we have to preserve
  FrameRec's linked to any frames that may be pushed underneath
  it.
*)
        CurrentField := 1;
        RowsScrolled := 0;
        ColsScrolled := 0;
        FrameChanged := FALSE;
        ClearFirst := PackedRec^.ClearFirst;
        ClearAfter := PackedRec^.ClearAfter;
        EntryBox := PackedRec^.EntryBox;
        ExitBox := PackedRec^.ExitBox;
        M2Strings.Assign( PackedRec^.Caption, Caption );
        VirtualWidth := PackedRec^.VirtualWidth;
        VirtualHeight := PackedRec^.VirtualHeight;
        headline := PackedRec^.headline;
        startcol := PackedRec^.startcol;
        endcol := ReMapCol( FrameRec, PackedRec^.endcol );
        startrow := PackedRec^.startrow;
        AdjustRow( FrameRec, startrow);          (* jdm *)
        endrow := ReMapRow( FrameRec, PackedRec^.endrow );
        action := PackedRec^.action;
        pbfor := PackedRec^.pbfor;
        pbbak := PackedRec^.pbbak;
        selfor := PackedRec^.selfor;
        selbak := PackedRec^.selbak;
        normfor := PackedRec^.normfor;
        normbak := PackedRec^.normbak;
        bordfor := PackedRec^.bordfor;
        bordbak := PackedRec^.bordbak;
        msgfor := PackedRec^.msgfor;
        msgbak := PackedRec^.msgbak;
        promfor := PackedRec^.promfor;
        prombak := PackedRec^.prombak;
      END;
    END UnPackFrame;


  PROCEDURE GetFrameFromList( TheList: GenLists.GenList;
      VAR FrameRec: ScrnTypes.DisplayFrame );
    VAR
      TypeCode, size: CARDINAL;
      PackedRec: ScrnTypes.PackedFrame;
      imagenum : CARDINAL;
      image : ScrnTypes.ImageElement;
      origLastRow, newLastRow : CARDINAL;
    BEGIN
      MaxRow := VWindows.EndRow();
      MaxCol := VWindows.EndCol();
      FrameRec^.self := TheList;
      GenLists.GetElmt( FrameRec^.self, 1, FrameRec^.HelpFrame, TypeCode );
      GenLists.GetElmt( FrameRec^.self, 2, FrameRec^.parent, TypeCode );
      GenLists.GetElmt( FrameRec^.self, 3, FrameRec^.normlnext, TypeCode );
      GenLists.GetElmtAdr( FrameRec^.self, 4, PackedRec, size, TypeCode );
      UnPackFrame( PackedRec, FrameRec);
      ScrnUtl1.GetFrameLists( FrameRec );
      (* jdm November 22, 1992 : *)
      (* this is even more kludgey than UnpackRow; this says that if we *)
      (* have a full-screen input frame, that the last line should really *)
      (* be on the last line of the physical screen. The justification for *)
      (* this is that repertoire automatically puts the prompt line *)
      (* on the next-to-last line of the physical screen, so this was *)
      (* intended to be just below it. *)
      WITH FrameRec^ DO
        IF (endrow > NormalMaxRow) AND           (* tall display *)
           (endrow = MaxRow-1) AND   (* full screen *)
           (startrow < FirstRowToAdjust) AND     (* frame not already moved *)
           (GenLists.ListLength(FieldList) # 0)  (* so prompt line exists *)
        THEN
          origLastRow := NormalMaxRow - startrow;
          newLastRow  := MaxRow - startrow;
          imagenum := GenLists.ListLength(ImageList);
          LOOP  
            IF imagenum = 0 THEN
              EXIT
            END; (* if imagenum *)
            ScrnUtl1.GetImageRec( FrameRec, imagenum, image);
            IF (image.row # origLastRow) THEN
              EXIT
            END; (* if image.row *)
            image.row := newLastRow; (* move image to new bottom of screen. *)
            (* There's no PutImageRec, so imitate ScrnUtl1.PutFieldImageRec: *)
            ScrnUtl1.EncodeImageRec( image );
            GenLists.ListReplace( image, GenLists.StrCode, ImageList, imagenum);
            DEC(imagenum);
          END; (* loop  *)
        END; (* if startrow *)
      END; (* with FrameRec^ *)
    END GetFrameFromList;



  PROCEDURE ReadFrame(VAR TheDspFile: ScrnTypes.DisplayFile;
      VAR FrameRec: ScrnTypes.DisplayFrame; FrameName: ARRAY OF
      CHAR );

    (* Reads screen FrameName from TheDspFile, into frame record
       FrameRec.  Differs from ReadFrameFast in that it
       disconnects FrameRec's lists from TheDspFile, so they will not
       be disposed of the next time something is read from
       TheDspFile.  They will be disposed of the next time we call
       ReadFrame, or when the frame is closed.  Safer, but a
       little slower, than ReadFrameFast.*)
    VAR
      TmpMsg: ARRAY [0..79] OF CHAR;

    BEGIN
      (* ReadFrame *)
      StrEdit.SetLength( TheDspFile^.BufRecName, 0 );
      IF NOT NdxBones.InitBuffer( TheDspFile, FrameName ) THEN
        StrEdit.AssignStr( 'Unable to load frame ', TmpMsg );
        StrEdit.Append( TmpMsg, FrameName );
        StrEdit.Append( TmpMsg, ' from file ' );
        StrEdit.Append( TmpMsg, TheDspFile^.name );
        ErrorManager.WARN( TmpMsg );
      END;
      M2Strings.Assign( FrameName, FrameRec^.ThisFrame );
      IF NOT FrameRec^.SelfSharedWithFile THEN
        GenLists.DisposeList( FrameRec^.self );
      ELSE
        GenLists.NilList( FrameRec^.self );
          (* Useless, but it gives us something to look for in
             the RTD. *)
      END;
      GenLists.CopyList( TheDspFile^.ListBuf, FrameRec^.self );
      GetFrameFromList( FrameRec^.self, FrameRec );
      FrameRec^.FromFile := TheDspFile;
      FrameRec^.SelfSharedWithFile := FALSE;
    END ReadFrame;


  PROCEDURE ReadDisplayFrame(VAR TheDspFile: ScrnTypes.DisplayFile;
      VAR FrameRec: ScrnTypes.DisplayFrame; FrameName: ARRAY OF
      CHAR );
    BEGIN
      ReadFrame( TheDspFile, FrameRec, FrameName );
    END ReadDisplayFrame;


  PROCEDURE ReadFrameFast(VAR TheDspFile: ScrnTypes.DisplayFile;
      VAR FrameRec: ScrnTypes.DisplayFrame; FrameName: ARRAY OF
      CHAR );

    (* Reads screen FrameName from TheDspFile, into frame record
       FrameRec.*)
    VAR
      TmpMsg: ARRAY [0..79] OF CHAR;

    BEGIN
      (* ReadFrameFast *)
      StrEdit.SetLength( TheDspFile^.BufRecName, 0 );
        (*Makes sure repeated reads of same frame dispose of old
          frame each time.*)
      IF NOT NdxBones.InitBuffer( TheDspFile, FrameName ) THEN
        StrEdit.AssignStr( 'Unable to load frame ', TmpMsg );
        StrEdit.Append( TmpMsg, FrameName );
        StrEdit.Append( TmpMsg, ' from file ' );
        StrEdit.Append( TmpMsg, TheDspFile^.name );
        ErrorManager.WARN( TmpMsg );
      END;
      M2Strings.Assign( FrameName, FrameRec^.ThisFrame );
      IF NOT FrameRec^.SelfSharedWithFile THEN
        GenLists.DisposeList( FrameRec^.self );
      END;
      GetFrameFromList( TheDspFile^.ListBuf, FrameRec );
      FrameRec^.FromFile := TheDspFile;
      FrameRec^.SelfSharedWithFile := TRUE;
    END ReadFrameFast;


  BEGIN
    MainFrame := NIL;
  END DspFiles.
(* CRC = 55231; 94 12 14 13 06 06 *)
