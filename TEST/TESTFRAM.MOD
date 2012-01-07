MODULE TestFrame;
(*
System:     
Last Edit:  April 21, 1991 1:17 PM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Drives a test frame to build up Goto fields dynamically; see how it 
  behaves with more than one frame's worth of data.

Revision History:
  Created April 20, 1991 - mbc.

*)
IMPORT InitLogitech;
IMPORT DebugPMD;

IMPORT ControlUtils, DspFiles, Frames2, FramePainter, InputManager, M2Strings, 
       ScrnTypes, ScrnUtl2, StrConv;

CONST strHead = "Record Number ";

VAR
  testFile : ScrnTypes.DisplayFile;
  nextFrame : ScrnTypes.AFrameName;
  fieldIndex : CARDINAL;
  scrnElem : ScrnTypes.ImageElement;
  inputField : ScrnTypes.InputFieldRecord;
  strTail : ARRAY [0..2] OF CHAR;
  fieldText : ARRAY [0..80] OF CHAR;

BEGIN (* module TestFrame *) 
  (* VERY simple program cloned from PMI example *)
  IF DspFiles.OpenDisplayFile( testFile, "M:\PAN\testfram.dsp" ) THEN
    nextFrame := "TestFrame";
    DspFiles.ReadDisplayFrame( testFile, DspFiles.MainFrame, nextFrame );
    (* build a list of Goto fields *)
    FOR fieldIndex := 1 TO 40 DO
      StrConv.CardinalToStr( fieldIndex, 2, strTail );
      M2Strings.Concat( strHead, strTail, fieldText );
      (* fields will return their field number *)
      ControlUtils.AddMenuItem( DspFiles.MainFrame, 3, fieldIndex+3, 
        fieldText, 75, 0, strTail );
      Frames2.AddPromptToField( DspFiles.MainFrame, fieldIndex,
        "    Page through the list of output variables and freq. bands " );
    END; (* for fieldIndex *)
    FramePainter.ShowDisplayFrame( DspFiles.MainFrame, 0, 0, 0, 0 );
    Frames2.AddFrameToScreen( testFile, "BottomLine" );
    InputManager.ControlFrame( DspFiles.MainFrame, 1, "", FALSE, nextFrame );
    DspFiles.CloseDisplayFile( testFile );
  END; (* if OpenDisplayFile *)
END TestFrame. (* module *)
