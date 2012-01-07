IMPLEMENTATION MODULE ScrnTypes;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
   25 Oct 87:  Changed all uses of SIZE to TSIZE
               because Logitech and Stony Brook differ
               on whether SIZE is part of the language.
    7 Nov 87:  Changed initialization of DisplayFile fields to
               true default values instead of nulls.

    The purpose of ScrnTypes is to allow other parts of
    Repertoire to refer to data types in the screen system
    without importing all screen system's code where it isn't
    necessary.  We do include initialization procedures here,
    however, to prevent programs that do not use the screen
    system from doing dangerous things with improperly
    initialized or uninitialized data types.

    December 13, 1994 - eliminate VWindows.AWindowHandle.
    December 14, 1994 - eliminate text attributes.

    
 *)

IMPORT ErrorNames;
IMPORT FrameManager;
IMPORT GenLists;
IMPORT LowLevel;
IMPORT MsColors;
IMPORT NdxTypes;
IMPORT SYSTEM;
IMPORT VStorage;
IMPORT VWindows;


  PROCEDURE InitDisplayFrame( VAR FrameRec : DisplayFrame );
        (* Initializes a DisplayFrame before first use.  *)
    VAR
      FrameSize: CARDINAL;
    BEGIN (* procedure InitDisplayFrame *)
      FrameSize := SYSTEM.TSIZE( DisplayFrameRec );
      IF VStorage.DosAvail( FrameSize ) THEN
        VStorage.DosAlloc( FrameRec, FrameSize );
      ELSE
        ErrorNames.WarningName( 'Mem' );
        RETURN;
      END;
      FrameManager.AddWindow( );
        (*Note that we don't call FrameActivated here because
          FrameManager only begins to care about a frame once
          part of it becomes visible.*)
      WITH FrameRec^ DO
        ThisFrame[0] := 0C;
        PushedFrame := NIL;
          (*initialize the frame stack to empty*)
        ClearFirst := TRUE;
        ClearAfter := FALSE;
        FrameChanged := FALSE;
        EntryBox := VWindows.DoubleBox;
        ExitBox := VWindows.SingleBox;
        Caption[0] := 0C;
          (*changed in 1.5a*)
        SelfSharedWithFile := FALSE;
          (*changed in 1.5b*)
        GenLists.NewList( self );
        GenLists.NilList( DataList );
        GenLists.NilList( PromptList );
        GenLists.NilList( HelpList );
        GenLists.NilList( EdFieldList );
        GenLists.NilList( FieldList );
        GenLists.NilList( ImageList );
        GenLists.NilList( LinkedFrames );

        (*Now we set up the odd structure of the self; see
          the manual for explanation.*)
        GenLists.ListInsert( '', GenLists.StrCode, self, 1 );
          (*Insert null at position of the HelpFrame.*)
        GenLists.ListInsert( '', GenLists.StrCode, self, 2 );
          (*Insert null at position of the ParentFrame.*)
        GenLists.ListInsert( '', GenLists.StrCode, self, 3 );
          (*Insert null at position of the NormalNextFrame.*)
        GenLists.ListInsert( '', GenLists.StrCode, self, 4 );
          (*Insert null at position of the DisplayFrameRec.*)
        GenLists.ListInsert( DataList, GenLists.ListCode, self, 5 );
        GenLists.ListInsert( PromptList, GenLists.ListCode, self, 6 );
        GenLists.ListInsert( HelpList, GenLists.ListCode, self, 7 );
        GenLists.ListInsert( EdFieldList, GenLists.ListCode, self, 8 );
        GenLists.ListInsert( FieldList, GenLists.ListCode, self, 9 );
        GenLists.ListInsert( ImageList, GenLists.ListCode, self, 10 );
        GenLists.ListInsert( LinkedFrames, GenLists.ListCode, self, 11 );

        HelpFrame[0] := 0C;
        (* initialize the screen fields area to empty *)
        startcol := 0;
        startrow := 0;
        endcol := VWindows.EndCol() - 1;
        endrow := VWindows.EndRow() - 1;
        RowsScrolled := 0;
        ColsScrolled := 0;
        CurrentField := 0;
        VirtualWidth := 0;
        VirtualHeight := 0;
        headline := 0;
        action := 'W';
          (*Wait for any key.*)
        parent[0] := 0C;
        normlnext[0] := 0C;
          (* Now, initialize defaults for colors & mono attributes: *)
        normfor := MsColors.lightred;
        normbak := MsColors.blue;
          (* Normal text *)
        bordfor := MsColors.lightcyan;
        bordbak := MsColors.blue;
          (* Border colors *)
        selfor := MsColors.lightmagenta;
        selbak := MsColors.blue;
          (* Selected text *)
        pbfor := MsColors.black;
        pbbak := MsColors.red;
          (* Pointer Bar Colors *)
        msgfor := MsColors.black;
        msgbak := MsColors.lightgrey;
          (* Message Box Colors *)
        promfor := MsColors.black;
        prombak := MsColors.cyan;
          (* Prompt Line Colors *)
        FromFile := NIL;
      END;
    END InitDisplayFrame;


  PROCEDURE InitField( VAR TheField: InputFieldRecord );
    BEGIN
      LowLevel.Fill( SYSTEM.ADR(TheField),
          SYSTEM.TSIZE(InputFieldRecord), 0C );
      TheField.typ := DispCode;
    END InitField;


END ScrnTypes.
(* CRC = 37187; 94 12 14 12 17 10 *)
