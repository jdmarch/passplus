IMPLEMENTATION MODULE TextPick;
(*
Copyright (c) Delta Software, 1995-1997. All rights reserved.
System:     Repertoire extension
Last Edit:  August 15, 1997 9:21 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Text mode pick list

Revision History:
  August 14-15, 1977 - new, from PickList.

*)
IMPORT M2Strings, ListUtils, Numbers, GenLists, StrConv, UserOps;
IMPORT ScrnTypes, ScrnUtl2, DspFiles, FramePainter, InputManager, ControlUtils;

PROCEDURE ChooseFromPickList
          (     frame        : ScrnTypes.DisplayFrame; (* in^out *)
                frameName    : ScrnTypes.AFrameName;   (* in *)
                margin       : CARDINAL;               (* in - not incl box *)
                headStr1     : ARRAY OF CHAR;          (* in *)
                headStr2     : ARRAY OF CHAR;          (* in *)
                list         : GenLists.GenList;       (* in *)
            VAR result       : CARDINAL          (* out - position chosen *)
          )                  : BOOLEAN;          (* out - any selected? *)
  (* Frame must have been init'd, and list must be a list of strings.
    The user gets to pick one, whose position in list is returned,
    or false if none selected.
  *)
  VAR
    i : CARDINAL;
    str : ARRAY [0..80] OF CHAR;
    numStr : ScrnTypes.AFrameName;
    head, maxWidth : CARDINAL;
    savePrompting : BOOLEAN;

  PROCEDURE WidthToFit( VAR string : ARRAY OF CHAR) : CARDINAL;
  BEGIN
    RETURN Numbers.Min(maxWidth,M2Strings.Length(string));
  END WidthToFit;

  PROCEDURE WriteToFrame( row: CARDINAL; text: ARRAY OF CHAR );
    (* cribbed from ScrnUtl2, but use border color instead of normal
      color.
    *)
    VAR
      imageNum: CARDINAL;
      tmpRec: ScrnTypes.ImageElement;
    BEGIN
      WITH frame^ DO
        ScrnUtl2.CreateImageElement( tmpRec, margin, row,
                                     bordfor, bordbak, 0, text );
      END;
      ScrnUtl2.AddImageElement( frame, tmpRec, imageNum );
    END WriteToFrame;

BEGIN (* procedure ChooseFromPickList *)
  DspFiles.ReadDisplayFrame( DspFiles.MainFrame^.FromFile, frame, frameName);
  (* Turns out that the field width must be specifed exactly, or
    AddMenuItem will left justify the string.
  *)
  WITH frame^ DO
    INC(headline, 2);        (* for headStr1 and headStr2. *)
    head := headline;
    maxWidth := endcol - startcol + 1 - margin;
    IF EntryBox[0] # 0C THEN
      DEC(maxWidth, 2);
      INC( margin);
    END;
  END; (* with frame^ *)
  INC(margin);
  WriteToFrame( head-1, headStr1);
  WriteToFrame( head,   headStr2);
  FOR i := 1 TO GenLists.ListLength( list) DO
    ListUtils.GetStr( list, i, str);
    StrConv.CardinalToStr( i ,5, numStr);
    ControlUtils.AddMenuItem( frame, margin, i+head, str,
                              WidthToFit( str), 0, numStr);
  END;
  savePrompting := UserOps.DoPrompting;
  UserOps.DoPrompting := FALSE;
  FramePainter.ShowDisplayFrame( frame, 0,0,0,0);
  InputManager.ControlFrame( frame, 0, '', FALSE, numStr);
  UserOps.DoPrompting := savePrompting;
  RETURN StrConv.StrToCardinal( numStr, 0, result) AND (result # 0);
END ChooseFromPickList;


END TextPick.
(* CRC = 46723; 97 08 15 09 21 20 *)
