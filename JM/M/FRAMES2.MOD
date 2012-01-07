IMPLEMENTATION MODULE Frames2;
(*
System:     Repertoire extensions
Last Edit:  December 14, 1994 1:01 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Procedures for handling Repertoire Display Frames

Revision History:
  April 27, 1988 - first draft
  May 12, 1988 - add FrameSequence2, FrameDataValue (** not tested **)
  June 17, 1988 - add RemoveFieldFromFrame (NOT IMPLEMENTED) ****
    add AddPromptToLastField.
  June 21, 1988 - GetImagePtrForField
  June 29, 1988 - ChangeFieldNum.
  July 8, 1988 - use PMI StrConv, not Logitech NumberConversions.
  January 14, 1990 - mbc.  Add parameter to AddPromptToLastField, change
    name to AddPromptToField.
  January 15, 1990 - mbc.  Add MoveFieldsInFrame.
  January 18, 1990 - mbc.  Add AdjFrameFields (from DbaseTable)
  January 23, 1990 - mbc.  AddFrameToScreen, FrameFieldReplace, InsertNewField;
  February 26, 1990 - import M2Strings instead of Strings.
  March 17, 1990 FrameSeqStartsHere, ExcludeMenuKeys, MenuWithExclusions.
  March 29, 1991 - AddFrameToScreen; make temp frame, not Push/Pop (speed);
    so remove displayFrame param.
  April 9, 1991 - add read-only access rights to FindAndOpenDisplayFile.
  December 1, 1992 - fix old bugs in AdjFrameFields & MoveFieldsInFrame:
    one can't safely update an ImageElement without unpacking and then
    repacking it. A bit slower, but safer.
    Remove proc GetImagePtrForField; identical to ScrnUtl1.GetFieldImagePtr.
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  December 13, 1994 - VWindows.CurrentWindow no longer exists.
  December 14, 1994 - remove text attribute-related code.

*)

FROM SYSTEM IMPORT ADR;

IMPORT  ControlUtils, DspFiles, FramePainter, InputManager, PosUtils,
        ScrnTypes, ScrnUtl1, ScrnUtl2;

FROM ControlUtils IMPORT ReadInput, ChangeField, FrameSequence;
FROM DspFiles     IMPORT MainFrame, OpenDisplayFile;
FROM GenLists     IMPORT StrCode, ListLength, GetElmtAdr, ListInsert;
IMPORT ListUtils;
FROM LowLevel     IMPORT Fill;
FROM PosUtils     IMPORT Equal;
FROM ScrnTypes    IMPORT DisplayFrame, AFrameName, DisplayFile,
  InputFieldPtr, ImageElement, InputFieldRecord, StringCode,
  FieldTypeCode;
FROM ScrnUtl1     IMPORT
  GetFieldPtr, FieldListTotal, PutFieldImageRec, FindFieldNum,
  GetFieldImageRec, EncodeImageRec;
FROM StrConv IMPORT
  StrToCardinal, CardinalToStr, LongIntegerToStr, StrToLongInteger;
FROM StrEdit      IMPORT
  CutLeadingChars, CrunchBlanks, CAPstr, SetLength, Append;
FROM StringIO     IMPORT NoError;
FROM M2Strings      IMPORT Length, Assign, CompareStr;
FROM StrEdit2 IMPORT ExtractToDelimiter;
IMPORT FileModes;


(***
PROCEDURE FindAndOpenDisplayFile
          ( VAR dispFile     : DisplayFile;
                fName        : ARRAY OF CHAR;
                environVar   : ARRAY OF CHAR
          )                  : BOOLEAN;
  (* Looks for this file in current directory & program load directory, *)
  (* then in the directories listed in the DOS environment variable. *)
  (* Opens file as a display file, read-only, will share read access. *)
  VAR
    fullName : ARRAY [0..100] OF CHAR;
    handle   : CARDINAL;
BEGIN (* procedure FindAndOpenDisplayFile *)
  Assign( fName, fullName);
  IF NoError = FileModes.FindWithMode( handle, fullName, environVar,
                                  FileModes.ReadAccess + FileModes.ShareRead)
  THEN
    RETURN OpenDisplayFile( dispFile, fullName);
  ELSE
    RETURN FALSE;
  END; (* if *)
END FindAndOpenDisplayFile; (* procedure *)
***)


(***
PROCEDURE FrameDataValue
          (    frame         : DisplayFrame;     (* frame to search *)
               key           : ARRAY OF CHAR;    (* key to look for *)
           VAR result        : CARDINAL          (* out - data value *)
          )                  : BOOLEAN;          (* out - key found? *)
  (* In data area of the specified frame, look for a string of the form: *)
  (*  key = 9999.    If found, return the unsigned number. *)
  (* Key case is not significant; neither are leading, trailing, or *)
  (* double spaces. *)
  VAR
    datum : CARDINAL;
    testString, testKey : ARRAY [0..40] OF CHAR;
BEGIN (* procedure FrameDataValue *)
  CrunchBlanks( key);
  CAPstr( key);
  FOR datum := 1 TO ListLength( frame^.DataList) DO
    ListUtils.GetStr( frame^.DataList, datum, testString);
    IF ExtractToDelimiter( testString, "=", testKey) THEN
      CrunchBlanks( testKey);
      CAPstr( testKey);
      IF CompareStr( testKey, key)=0 THEN
        CrunchBlanks( testString);
        RETURN StrToCardinal( testString, 0, result);
      END; (* if Compare *)
    END; (* if ExtractToDelimiter *)
  END; (* for datum *)
  RETURN FALSE;
END FrameDataValue; (* procedure *)
***)


PROCEDURE FrameSequence2( StartFrame : AFrameName);
  (* Just like Repertoire's FrameSequence, except permits constant *)
  (* argument, does not return a result, and assumes MainFrame. *)
BEGIN (* procedure FrameSequence2 *)
  FrameSequence( MainFrame, StartFrame);
END FrameSequence2; (* procedure *)


PROCEDURE GetCardinalField
  (* retrieve as a cardinal number, the contents of a field in a frame *)
          (   frame : DisplayFrame;
              field : ARRAY OF CHAR
          )         : CARDINAL;
  VAR
    result : CARDINAL;
    numstr : ARRAY [0..10] OF CHAR;
BEGIN (* procedure GetCardinalField *)
  ReadInput(frame, numstr, field);
  CrunchBlanks( numstr);
  IF NOT StrToCardinal( numstr, 0, result) THEN
    HALT;
  END; (* if NOT *)
  RETURN result;
END GetCardinalField; (* procedure *)


PROCEDURE SetCardinalField
  (* set the contents of a field in a frame, from an intput cardinal. *)
          (   frame : DisplayFrame;
              field : ARRAY OF CHAR;
              num   : CARDINAL);

  VAR
    numstr : ARRAY [0..5] OF CHAR;
BEGIN (* procedure SetCardinalField *)
  CardinalToStr(num, 5, numstr);
  CutLeadingChars(" ", numstr);
  ChangeField( frame, numstr, field, TRUE);
END SetCardinalField; (* procedure *)


PROCEDURE GetLongIntField
  (* retrieve as a long integer, the contents of a field in a frame *)
          (   frame : DisplayFrame;
              field : ARRAY OF CHAR
          )         : LONGINT;
  VAR
    result : LONGINT;
    numstr : ARRAY [0..15] OF CHAR;
BEGIN (* procedure GetLongIntField *)
  ReadInput(frame, numstr, field);
  CrunchBlanks( numstr);
  IF NOT StrToLongInteger( numstr, 0, result) THEN
    HALT;                  (* input manager should have validated *)
  END; (* if NOT *)
  RETURN result;
END GetLongIntField; (* procedure *)


PROCEDURE SetLongIntField
  (* set the contents of a field in a frame, from an intput long integer. *)
          (   frame : DisplayFrame;
              field : ARRAY OF CHAR;
              num   : LONGINT);
  VAR
    numstr : ARRAY [0..11] OF CHAR;
BEGIN (* procedure SetLongIntField *)
  LongIntegerToStr(num, 11, numstr);
  CutLeadingChars(" ", numstr);
  ChangeField( frame, numstr, field, TRUE);
END SetLongIntField; (* procedure *)


PROCEDURE AddPromptToField
          (   frame : DisplayFrame;
              fieldSeq : CARDINAL;               (* in - which field to use *)
              prompt: ARRAY OF CHAR);
  (* set a field-specific prompt for the specified field of this frame. *)
  VAR
    len, size, type, pnum : CARDINAL;
    pprompt : POINTER TO ARRAY [0..80] OF CHAR;
    pfield  : InputFieldPtr;
BEGIN (* procedure AddPromptToField *)
  WITH frame^ DO
    len := ListLength( PromptList);
    pnum := 0;
    LOOP
      INC(pnum);
      IF pnum > len THEN
        ListInsert( prompt, StrCode, PromptList, pnum);
        EXIT;
      END; (* if pnum *)
      GetElmtAdr( PromptList, pnum, pprompt, size, type);
      IF Equal( prompt, pprompt^) THEN
        EXIT;
      END; (* if Equal *)
    END; (* loop  *)
    GetFieldPtr( frame, fieldSeq, pfield);
    pfield^.PromptNum := pnum;
  END; (* with frame^ *)
END AddPromptToField; (* procedure *)



PROCEDURE AdjFrameFields
          (    frame         : DisplayFrame;     (* in - frame to adjust *)
               firstFieldNum : CARDINAL;         (* in - first seq deleted *)
               howMany       : CARDINAL;         (* in - # fields deleted *)
               direction     : DirectionType     (* in - move up or down *)
          );
  (* Adjusts frame fields after they have been relocated within the frame. *)
  (* MUST be called immediately after procs that delete or add rows of data *)
  (* to the frame directly. *)
  (* MoveRowsUp after a deletion, MoveRowsDown after addition of rows. *)
  (* The relocation will have set the correct positions of the fields in *)
  (* the frame, but the internal field and image list links to one another *)
  (* will have to be adjusted.   *)
  (* The results of this procedure are correct field and image lists. *)
  (* If last fields in frame were deleted, no adjustment necessary *)
  VAR
    listLength, listSeq : CARDINAL;
    imageRec : ImageElement;
    fieldPtr : InputFieldPtr;
BEGIN (* procedure AdjFrameFields *)
  listLength := FieldListTotal( frame );
  IF listLength <= firstFieldNum THEN
    RETURN;
  ELSE
    FOR listSeq := firstFieldNum TO listLength DO
      GetFieldPtr( frame, listSeq, fieldPtr );
      (* fix up ImageNum *)
      IF direction = MoveRowsUp THEN
        DEC( fieldPtr^.ImageNum, howMany );
      ELSE
        INC( fieldPtr^.ImageNum, howMany );
      END; (* if direction *)

      GetFieldImageRec( frame, listSeq, imageRec );
      IF direction = MoveRowsUp THEN
        DEC( imageRec.field, howMany );
      ELSE
        INC( imageRec.field, howMany );
      END; (* if direction *)
      PutFieldImageRec( imageRec, frame, listSeq );

    END; (* for listSEq *)
    MoveFieldsInFrame( frame, firstFieldNum, 1, direction );
  END; (* if listLength *)
END AdjFrameFields; (* procedure *)


PROCEDURE MoveFieldsInFrame
          (    frame         : DisplayFrame;     (* in^out - frame to use *)
               firstFieldNum : CARDINAL;         (* in - start with this *)
               nRows         : CARDINAL;         (* in - # rows to shift *)
               direction     : DirectionType     (* in - move up or down *)
          );
  (* shift the bottom part of the frame by nRows *)
  VAR
    listLength, listSeq : CARDINAL;
    imageRec : ImageElement;
BEGIN (* procedure MoveFieldsInFrame *)
  listLength := FieldListTotal( frame );
  IF listLength < firstFieldNum THEN
    RETURN;
  ELSIF nRows>0 THEN
    FOR listSeq := firstFieldNum TO listLength DO
      GetFieldImageRec( frame, listSeq, imageRec );
      IF direction = MoveRowsUp  THEN
        DEC( imageRec.row, nRows );
      ELSE
        INC( imageRec.row, nRows );
      END; (* if direction *)
      PutFieldImageRec( imageRec, frame, listSeq );
    END; (* for listSeq *)
    IF direction = MoveRowsUp THEN
      DEC( frame^.VirtualHeight, nRows );
    ELSE
      INC( frame^.VirtualHeight, nRows );
    END; (* if direction *)
(* the lines below are commented out for now per jm; newCol will have *)
(* to be added back as a parameter to get them to work again. *)
(*  ELSIF newCol>0 THEN*)
    (* Adjust one field's column *)
(*    GetFieldImagePtr( frame, firstFieldNum, imagePtr );    *)
(*    imagePtr^.col := newCol;*)
  END; (* if listLength *)
END MoveFieldsInFrame; (* procedure *)



PROCEDURE ChangeFieldNum
          (     TheFrame     : DisplayFrame;
                fieldNum     : CARDINAL;
                TheStr       : ARRAY OF CHAR; 
                PreserveLength: BOOLEAN);
  (* Change the contents of the specified field. like ScrnUtl1.ChangeField. *)
  VAR
    padding: ARRAY [0..79] OF CHAR;
    OldLngth, NewLngth: CARDINAL;
    FieldPtr : InputFieldPtr;
    ImageRec : ImageElement;
BEGIN (* procedure ChangeFieldNum *)
  IF NOT FindFieldNum( TheFrame, fieldNum, FieldPtr, ImageRec ) THEN
    RETURN;
  END;
  IF PreserveLength THEN
    Fill( ADR(padding), HIGH(padding) + 1, ' ' );
    OldLngth := Length( ImageRec.text );
    NewLngth := Length( TheStr );
    Assign(TheStr, ImageRec.text );
    IF OldLngth > NewLngth THEN
      SetLength( padding, OldLngth - NewLngth );
      Append( ImageRec.text, padding );
    ELSE
      SetLength( ImageRec.text, OldLngth );
    END;
  ELSE
    Assign(TheStr, ImageRec.text);
  END;
  PutFieldImageRec( ImageRec, TheFrame, ImageRec.field );
END ChangeFieldNum; (* procedure *)


PROCEDURE AddFrameToScreen
          (   dispFile     : DisplayFile;      (* in - .dsp file w/frame *)
              frameName    : AFrameName );     (* in - frame to read *)
(* This procedure adds (overlays) a frame onto the current screen *)
(* A call to ReconstructFrame afterwards will clear the overlaid message *)
(* Not a general frame display routine - use for overlaid message frames *)
(* Probably very slow, but flexible and does not alter the frame variable *)
  VAR
    tempFrame    : ScrnTypes.DisplayFrame;
BEGIN (* procedure AddFrameToScreen *)
  ScrnTypes.InitDisplayFrame( tempFrame);
  DspFiles.ReadFrameFast( dispFile, tempFrame, frameName );
  FramePainter.ShowDisplayFrame( tempFrame, 0, 0, 0, 0 );
  ScrnUtl2.CloseDisplayFrame( tempFrame);
END AddFrameToScreen; (* procedure *)


PROCEDURE FrameFieldReplace
          (    frame         : DisplayFrame;     (* in/out - frame to change *)
               frameFieldNum : CARDINAL;         (* in - spot to make change *)
               string        : ARRAY OF CHAR     (* in - string to insert *)
          );
  (* replaces the contents of a field in the frame at the given FIELD spot *)
  (* (not image spot) *)
  VAR
    imageRec  : ImageElement;
BEGIN (* procedure FrameFieldReplace *)
  GetFieldImageRec( frame, frameFieldNum, imageRec );
  Assign( string, imageRec.text );
  PutFieldImageRec( imageRec, frame, frameFieldNum );
END FrameFieldReplace; (* procedure *)


PROCEDURE InsertNewField
          (    frame          : DisplayFrame;     (* in/out - frame to use *)
               col            : CARDINAL;         (* in - col. to insert in *)
               row            : CARDINAL;         (* in - row to insert in *)
               startFieldSpot : CARDINAL;         (* in - location of field *)
               startImageSpot : CARDINAL;         (* in - field in ImageList *)
               offset         : CARDINAL;         (* in - distance from start spots *)
               string         : ARRAY OF CHAR     (* in - value for field *)
          );
  (* puts a blank field into a given position of the frame.  To use, must *)
  (* be followed by a call to a routine such as AddFieldToFrame to fill in *)
  (* the rest of the field attributes and a call to AdjFrameFields to restore *)
  (* the integrity of the frame field and image lists, which are corrupted *)
  (* by this proc. *)
  VAR
    newElem : ImageElement;
    newField : InputFieldRecord;
BEGIN (* procedure InsertNewField *)
    ScrnUtl2.CreateImageElement( newElem, col, row, frame^.normfor, 
                        frame^.normbak, startFieldSpot + offset, string );
    EncodeImageRec( newElem );         
    ListInsert( newElem, StrCode, frame^.ImageList, startImageSpot );
    WITH newField DO
      fnam := "";            (* unnamed field *)
      ImageNum := startImageSpot + offset;                              
      PromptNum := 0;
      ChangeMade := FALSE;
      req := FALSE;
      HelpFrame := "";
      typ := StringCode;
    END; (* with newField *)
    ListInsert( newField, FieldTypeCode, frame^.FieldList, 
                startFieldSpot );
END InsertNewField; (* procedure *)


PROCEDURE FrameSeqStartsHere
          ( VAR frame        : DisplayFrame;     (* in/out - frame to use *)
            VAR finalFrame   : AFrameName        (* out - returned value *)
          );
  (* Assuming that a frame has already been loaded into the frame, *)
  (* control it, including following it to other frames as in *)
  (* FrameSeqReturn. Note if the sequence of frames returns to this *)
  (* frame, it will be loaded fresh from the file. *)
BEGIN (* procedure FrameSeqStartsHere *)
  LOOP
    FramePainter.ShowDisplayFrame( frame, 0, 0, 0, 0 );
    InputManager.ControlFrame( frame, 0, '', FALSE, finalFrame );
    IF NOT ControlUtils.FrameExists( frame^.FromFile, finalFrame ) THEN
      RETURN;
    END;
    DspFiles.ReadFrame( frame^.FromFile, frame, finalFrame );
  END;
END FrameSeqStartsHere; (* procedure *)


PROCEDURE ExcludeMenuKeys
          ( VAR frame        : DisplayFrame;     (* in/out - frame to use *)
                excludeChars : ARRAY OF CHAR     (* in - keys to exclude *)
          );
  (* Assuming that a menu has already been loaded into the frame, *)
  (* disable any options whose selection keys are in excludeKeys. *)
  (* These are case sensitive. *)
  VAR
    fnum : CARDINAL;
    fptr : ScrnTypes.InputFieldPtr;
    c    : CHAR;
BEGIN (* procedure ExcludeMenuKeys *)
  FOR fnum := InputManager.FirstInputField( frame) 
           TO InputManager.LastInputField( frame) DO
    ScrnUtl1.GetFieldPtr( frame, fnum, fptr);
    WITH fptr^ DO
      IF (typ = ScrnTypes.GotoCode) AND (MenuKey <= ORD(MAX(CHAR))) THEN
        (* Logitech restriction: can't use converted char as argument: *)
        c := VAL(CHAR,MenuKey);        
        IF PosUtils.Present(c, excludeChars) THEN
          typ := ScrnTypes.DispCode;     (* disable menu choice *)
        END; (* if PosUtils.Present *)
      END; (* if typ *)
    END; (* with fptr^ *)
  END; (* for fnum *)
END ExcludeMenuKeys; (* procedure *)


PROCEDURE MenuWithExclusions
          ( VAR frame        : DisplayFrame;     (* in/out - frame to use *)
            VAR frameName    : AFrameName;       (* in/out - start/end *)
                excludeChars : ARRAY OF CHAR     (* in - keys to exclude *)
          );
  (* Load the frame whose name is in frameName. Then exclude those *)
  (* options whose selection characters are in excludeChars. Then *)
  (* sequence the menu and the frames which it leads to. Return the *)
  (* name of the final frame name which was returned by the screen *)
  (* which is still loaded in the frame. *)
BEGIN (* procedure MenuWithExclusions *)
  DspFiles.ReadFrame( frame^.FromFile, frame, frameName);
  ExcludeMenuKeys( frame, excludeChars);
  FrameSeqStartsHere( frame, frameName);
END MenuWithExclusions; (* procedure *)


END Frames2. (* implementation module *)
(* CRC = 48465; 94 12 14 13 01 50 *)
