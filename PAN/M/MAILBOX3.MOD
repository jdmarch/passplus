IMPLEMENTATION MODULE MailBox3;
(*
System:     Repertoire supplement
Last Edit:  March 25, 1991 11:45 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Extension of module MailBox. (Maybe merge into MailBox2 later?)

Revision History:
  March 24-25, 1991 - new
*)
IMPORT DspFiles, GenLists, InputManager, ListUtils, PosUtils,
  ScrnTypes, ScrnUtl1;
IMPORT Frames2, MailBox;

(* The purpose of the next 2 procedures is to save user entries to *)
(* a display frame so that they can be used as the defaults next time. *)

PROCEDURE SaveFrameFields( frame : ScrnTypes.DisplayFrame);
  (* Write a message to the mailbox; the message name is the same *)
  (* as the name of the current frame; the message contains the contents *)
  (* of all the named display fields in the display frame. The internals *)
  (* of the message are private, for use only by RestoreFrameFields. *)
  (* Implementation: The message is a genlist of strings, in the following *)
  (* order: fieldname1, contents1, ..., fieldnameN, contentsN,*)
  VAR
    fieldRec: ScrnTypes.InputFieldRecord;
    fieldText : ARRAY [0..255] OF CHAR;
    lastField, iFrame, iList : CARDINAL;
    msgList : GenLists.GenList;
    msgExists : BOOLEAN;
BEGIN (* procedure SaveFrameFields *)
  iList := 0;
  (* The following code was based on PrtFrame.PrintFrameData. *)
  lastField := ScrnUtl1.FieldListTotal( frame );
  FOR iFrame := 1 TO lastField DO
    ScrnUtl1.GetFieldRec( frame, iFrame, fieldRec );
    IF fieldRec.fnam[0] # 0C THEN
      CASE fieldRec.typ OF
        ScrnTypes.DispCode, ScrnTypes.StringCode,
        ScrnTypes.IntCode, ScrnTypes.RealCode  :
          IF iList = 0 THEN
            GenLists.NewList( msgList);
          END; (* if iList *)
          INC(iList,2);
          ScrnUtl1.GetFieldText( frame, iFrame, fieldText );
          GenLists.ListInsert( fieldRec.fnam, GenLists.StrCode, msgList,
                               iList-1);
          GenLists.ListInsert( fieldText, GenLists.StrCode, msgList, iList);
        ELSE ; (* do nothing *)
      END; (* case fieldRec.typ *)
    END; (* if fieldRec.fnam *)
  END; (* for iFrame *)
  msgExists := MailBox.Lookup( frame^.ThisFrame);
  IF iList # 0 THEN
    MailBox.Put( msgList);   (* note, list is absorbed by Put. *)
  ELSIF msgExists THEN
    MailBox.Delete;
  END; (* if iList *)
  MailBox.Release;
END SaveFrameFields; (* procedure *)


PROCEDURE RestoreFrameFields( frame : ScrnTypes.DisplayFrame);
  (* Try to read a message from the mailbox; the message name is the same *)
  (* as the name of the current frame. No action if message not found. *)
  (* If found, then any named display fields included in the message, *)
  (* which are also in the display frame, will be copied into the display *)
  (* frame. Mismatches are not an error; they are simply ignored. *)
  VAR
    fieldRec: ScrnTypes.InputFieldRecord;
    fieldText : ARRAY [0..255] OF CHAR;
    listLen, lastField, iFrame, iList : CARDINAL;
    msgList : GenLists.GenList;
BEGIN (* procedure RestoreFrameFields *)
  IF MailBox.Lookup( frame^.ThisFrame) THEN
    MailBox.Get( msgList);   (* NB: Mailbox owns list: don't modify it *)
    listLen := GenLists.ListLength( msgList);
    (* The following code was based on PrtFrame.PrintFrameData. *)
    lastField := ScrnUtl1.FieldListTotal( frame );
    FOR iFrame := 1 TO lastField DO
      ScrnUtl1.GetFieldRec( frame, iFrame, fieldRec );
      IF fieldRec.fnam[0] # 0C THEN
        CASE fieldRec.typ OF
          ScrnTypes.DispCode, ScrnTypes.StringCode,
          ScrnTypes.IntCode, ScrnTypes.RealCode  :
            (* see if there is an entry for this field in the msgList *)
            iList := 1;
            LOOP
              IF iList >= listLen THEN
                EXIT;
              END; (* if iList *)
              ListUtils.GetStr( msgList, iList, fieldText);
              IF PosUtils.Equal( fieldText, fieldRec.fnam) THEN
                ListUtils.GetStr( msgList, iList+1, fieldText);
                Frames2.FrameFieldReplace( frame, iFrame, fieldText);
                EXIT;
              END; (* if PosUtils.Equal *)
              INC(iList,2);
            END; (* loop  *)
          ELSE ; (* do nothing *)
        END; (* case fieldRec.typ *)
      END; (* if fieldRec.fnam *)
    END; (* for iFrame *)
  END; (* if MailBox.Lookup *)
  MailBox.Release;
END RestoreFrameFields; (* procedure *)


PROCEDURE ReadFrameWithDefaults( VAR nextFrame : ScrnTypes.AFrameName);
  (* Assumes MainFrame is active. Reads the specified frame, then *)
  (* calls RestoreFrameFields and presents to user for input. *)
BEGIN (* procedure ReadFrameWithDefaults *)
  DspFiles.ReadFrame( DspFiles.MainFrame^.FromFile, DspFiles.MainFrame,
                      nextFrame);
  RestoreFrameFields( DspFiles.MainFrame);
  InputManager.ControlFrame( DspFiles.MainFrame, 1, "", TRUE, nextFrame );
END ReadFrameWithDefaults; (* procedure *)

END MailBox3. (* implementation module *)
(* CRC = 51045; 91 03 25 11 45 54 *)
