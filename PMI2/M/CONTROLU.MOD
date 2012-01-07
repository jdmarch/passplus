IMPLEMENTATION MODULE ControlUtils;
(* line 448 etc, JDM Dec 1, 1988. Don't stop circular refs.
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
    December 1, 1992 - jdm - Use new PosUtils.EqualVal where needed.
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  December 13, 1994 - eliminate VWindows.AWindowHandle.
  December 14, 1994 - remove text attrib param from call to CreateImageElement.
 *)



IMPORT DspFiles;
IMPORT ErrorManager;
IMPORT ErrorNames;
IMPORT FramePainter;
IMPORT GenLists;
IMPORT InputManager;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT MsColors;
IMPORT NdxBones;
IMPORT Numbers;
IMPORT PosUtils;
IMPORT ScrnTypes;
IMPORT ScrnUtl1;
IMPORT ScrnUtl2;
IMPORT StrConv;
IMPORT StrEdit;
IMPORT SYSTEM;
IMPORT VWindows;


CONST
  AfterLastElmt = 65535;

  PROCEDURE NotFieldWarning( FieldName, FrameName: ARRAY OF CHAR );
    VAR
      dumstr1: ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr( ' is not a field in frame ', dumstr1 );
      M2Strings.Insert( FieldName, dumstr1, 0 );
      StrEdit.Append( dumstr1, FrameName );
      ErrorManager.WARN( dumstr1 );
    END NotFieldWarning;



  PROCEDURE AddStrField(VAR TheFrame : ScrnTypes.DisplayFrame;
      Col, Row : CARDINAL; text : ARRAY OF CHAR; width: CARDINAL );
    VAR
      ImageNum: CARDINAL;
      TmpRec: ScrnTypes.ImageElement;
      FieldRec: ScrnTypes.InputFieldRecord;
    BEGIN
      IF M2Strings.Length(text) # width THEN
        StrEdit.LeftJustify( text, width );
      END;
      IF NOT GenLists.Initialized( TheFrame^.FieldList ) THEN
        GenLists.NewList( TheFrame^.FieldList );
        ScrnUtl1.PutFrameLists( TheFrame );
          (*Make sure the new FieldList gets inserted into
            TheFrame's .self list. *)
      END;
      ScrnUtl2.CreateImageElement( TmpRec, Col, Row, TheFrame^.normfor,
          TheFrame^.normbak, GenLists.ListLength(TheFrame^.FieldList ) + 1,
          text );
      ScrnUtl2.AddImageElement( TheFrame, TmpRec, ImageNum );
      ScrnTypes.InitField( FieldRec );
      FieldRec.ImageNum := ImageNum;
      FieldRec.typ := ScrnTypes.StringCode;
      FieldRec.req := FALSE;
      ScrnUtl1.PutFieldRec( FieldRec, TheFrame, AfterLastElmt );
    END AddStrField;


  PROCEDURE AddMenuItem( VAR TheFrame : ScrnTypes.DisplayFrame;
      Col, Row : CARDINAL; text : ARRAY OF CHAR; width, MenuKey: CARDINAL;
      ReturnVal : ARRAY OF CHAR );
    VAR
      FieldRec: ScrnTypes.InputFieldRecord;
    BEGIN
      AddStrField( TheFrame, Col, Row, text, width );
      ScrnUtl1.GetFieldRec( TheFrame, ScrnUtl1.FieldListTotal(TheFrame),
          FieldRec );
      FieldRec.typ := ScrnTypes.GotoCode;
      FieldRec.MenuKey := MenuKey;
      M2Strings.Assign( ReturnVal, FieldRec.ReturnVal );
      ScrnUtl1.PutFieldRec( FieldRec, TheFrame,
          ScrnUtl1.FieldListTotal(TheFrame) );
    END AddMenuItem;



  PROCEDURE ChangeField(VAR TheFrame : ScrnTypes.DisplayFrame;
      TheStr : ARRAY OF CHAR; FieldName : ARRAY OF
      CHAR; PreserveLength: BOOLEAN);
    VAR
      padding: ARRAY [0..79] OF CHAR;
      OldLngth, NewLngth: CARDINAL;
      FieldPtr : ScrnTypes.InputFieldPtr;
      ImageRec: ScrnTypes.ImageElement;
    BEGIN
      IF NOT ScrnUtl1.FindField( TheFrame, FieldName,
          FieldPtr, ImageRec ) THEN
        NotFieldWarning( FieldName, TheFrame^.ThisFrame );
      END;
      FieldPtr^.ChangeMade := TRUE;
      IF PreserveLength THEN
        LowLevel.Fill( SYSTEM.ADR(padding), HIGH(padding) + 1, ' ' );
        OldLngth := M2Strings.Length( ImageRec.text );
        NewLngth := M2Strings.Length( TheStr );
        M2Strings.Assign(TheStr, ImageRec.text );
        IF OldLngth > NewLngth THEN
          StrEdit.SetLength( padding, OldLngth - NewLngth );
          StrEdit.Append( ImageRec.text, padding );
        ELSE
          StrEdit.SetLength( ImageRec.text, OldLngth );
        END;
      ELSE
        M2Strings.Assign(TheStr, ImageRec.text);
      END;
      ScrnUtl1.PutFieldImageRec( ImageRec, TheFrame, ImageRec.field );
    END ChangeField;



  PROCEDURE FrameExists( TheScreenFile: ScrnTypes.DisplayFile;
      FrameName: ARRAY OF CHAR ): BOOLEAN;
    VAR
      duml: LONGINT;
      dumc: CARDINAL;
    BEGIN
      StrEdit.CrunchBlanks( FrameName );
      RETURN NdxBones.FindRecord( TheScreenFile, FrameName, duml,
          dumc, dumc );
    END FrameExists;


  PROCEDURE FrameSequence( TheFrame: ScrnTypes.DisplayFrame;
      VAR StartFrame: ScrnTypes.AFrameName );
    BEGIN
      ScrnUtl2.PushFrame( TheFrame );
      FrameSeqReturn( TheFrame, StartFrame);
      ScrnUtl2.PopFrame( TheFrame );
      InputManager.ReconstructFrame( TheFrame );
    END FrameSequence;


  PROCEDURE FrameSeqReturn( TheFrame : ScrnTypes.DisplayFrame;
      VAR StartFrame : ScrnTypes.AFrameName );
    VAR
      CheckFrame: ScrnTypes.AFrameName;
      SavedHeight: CARDINAL;
    BEGIN
      IF NOT FrameExists( TheFrame^.FromFile, StartFrame ) THEN
        RETURN;
      END;
      SavedHeight := VWindows.GetCursorHeight( );
      VWindows.SetCursorHeight( 0 );
      CheckFrame := TheFrame^.ThisFrame;
      LOOP
        DspFiles.ReadFrame( TheFrame^.FromFile, TheFrame,
            StartFrame );
        FramePainter.ShowDisplayFrame( TheFrame, 0, 0, 0, 0 );
        InputManager.ControlFrame( TheFrame, 0, '', FALSE, StartFrame );
        IF PosUtils.EqualVal( StartFrame, ScrnTypes.ProgramExit ) THEN
          EXIT;
        END;
(*        IF PosUtils.Equal( StartFrame, CheckFrame ) THEN*)
(*          ErrorNames.WarningName('CircSeq');*)
(*          EXIT;*)
(*        END;*)
        IF NOT FrameExists( TheFrame^.FromFile, StartFrame ) THEN
          EXIT;
        END;
      END;
      VWindows.SetCursorHeight( SavedHeight );
    END FrameSeqReturn;


  PROCEDURE FrameSeq2( TheFile : ScrnTypes.DisplayFile;
      CheckFrame: ARRAY OF CHAR; VAR StartFrame : ARRAY OF CHAR );
    VAR
      NextFrame: ScrnTypes.AFrameName;
      TmpFrame: ScrnTypes.DisplayFrame;
    BEGIN
      IF NOT FrameExists( TheFile, StartFrame ) THEN
        RETURN;
      END;
      M2Strings.Assign( StartFrame, NextFrame );
      ScrnTypes.InitDisplayFrame( TmpFrame);
      LOOP
        DspFiles.ReadFrame( TheFile, TmpFrame, NextFrame );
        FramePainter.ShowDisplayFrame( TmpFrame, 0, 0, 0, 0 );
        InputManager.ControlFrame( TmpFrame, 0, '', FALSE, NextFrame );
        IF PosUtils.EqualVal( NextFrame, ScrnTypes.ProgramExit ) THEN
          EXIT;
        END;
        IF PosUtils.Equal( NextFrame, CheckFrame ) THEN
          ErrorNames.WarningName('CircSeq');
          EXIT;
        END;
        IF NOT FrameExists( TheFile, NextFrame ) THEN
          EXIT;
        END;
      END;
      M2Strings.Assign( NextFrame, StartFrame );
      ScrnUtl2.CloseDisplayFrame( TmpFrame );
    END FrameSeq2;



  PROCEDURE Input( TheFrame: ScrnTypes.DisplayFrame; VAR
      FrameName : ScrnTypes.AFrameName );
    BEGIN
      DspFiles.ReadFrame( TheFrame^.FromFile, TheFrame,
          FrameName );
      FramePainter.ShowDisplayFrame( TheFrame, 0, 0, 0, 0 );
      InputManager.ControlFrame( TheFrame, 1, '', FALSE, FrameName );
    END Input;


  PROCEDURE InputConst( TheFrame: ScrnTypes.DisplayFrame;
      FrameName : ARRAY OF CHAR );
    VAR
      TmpName: ScrnTypes.AFrameName;
    BEGIN
      M2Strings.Assign( FrameName, TmpName );
      DspFiles.ReadFrame( TheFrame^.FromFile, TheFrame,
          TmpName );
      FramePainter.ShowDisplayFrame( TheFrame, 0, 0, 0, 0 );
      InputManager.ControlFrame( TheFrame, 0, '', FALSE, TmpName );
    END InputConst;


  PROCEDURE ReadInput(VAR TheFrame : ScrnTypes.DisplayFrame; VAR TheStr :
        ARRAY OF CHAR; FieldName : ARRAY OF CHAR);
    VAR
      FieldPtr : ScrnTypes.InputFieldPtr;
      ImageRec: ScrnTypes.ImageElement;
    BEGIN
      IF NOT ScrnUtl1.FindField( TheFrame, FieldName, FieldPtr, ImageRec ) THEN
        NotFieldWarning( FieldName, TheFrame^.ThisFrame );
      END;
      M2Strings.Assign(ImageRec.text, TheStr);
    END ReadInput;


END ControlUtils.
(* CRC = 60180; 94 12 14 13 05 18 *)
