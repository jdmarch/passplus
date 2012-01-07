IMPLEMENTATION MODULE DTStrings;
(*
System:     PASS
Last Edit:  November 12, 1992 7:18 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Provide efficient indexed storage of strings, including saving
  all strings to mailbox.

Revision History:
  November 10, 1992 - new
  November 12, 1992 - use MailBox2.
*)
(* PMI *)
IMPORT GenLists, ListUtils, StrEdit;
(* Logi *)
IMPORT RTSMain;
(* JM *)
IMPORT MailBox2;

CONST
  DeleteCode = 0;
  StringsMailName="DTStrings";

VAR
  slist : GenLists.GenList;
  lastNum : CARDINAL;

PROCEDURE InitAll;
  (* Can also be used to remove all strings and re-initialize. *)
BEGIN (* procedure InitAll *)
  DisposeAll;
  GenLists.NewList( slist);
END InitAll; (* procedure *)


PROCEDURE DisposeAll;
  (* Dispose of all strings and storage. *)
BEGIN (* procedure DisposeAll *)
  GenLists.DisposeList( slist);
  lastNum := 0;
END DisposeAll; (* procedure *)


PROCEDURE Put( VAR s : ARRAY OF CHAR) : StringIndex;
  (* Put a string into storage, and provide an index for finding it later. *)
  (* The index is guaranteed to be good until string is Deleted. *)
BEGIN (* procedure Put *)
  INC(lastNum);
  GenLists.ListInsert( s, GenLists.StrCode, slist, lastNum);
  RETURN lastNum;
END Put; (* procedure *)


PROCEDURE Delete( inx : StringIndex);
  (* Delete a string from storage; may make index available for re-use. *)
BEGIN (* procedure Delete *)
  IF inx < lastNum THEN
    (* We don't want to mess up the indices of subsequent strings. *)
    GenLists.ListReplace( "", DeleteCode, slist, inx);
  ELSIF inx = lastNum THEN
    REPEAT
      GenLists.ListDelete( slist, lastNum, 1);
      DEC(lastNum);
    UNTIL (lastNum=0) OR (ListUtils.TypeCheck( slist, lastNum) # DeleteCode);
  END; (* if inx *)
END Delete; (* procedure *)


PROCEDURE Get( inx : StringIndex; VAR s : ARRAY OF CHAR) : BOOLEAN;
  (* Get the requested string. *)
  (* Returns TRUE with empty string if inx = NoString. *)
  (* Returns FALSE with empty string if index is not in use. *)
  (* Truncates result to fit in target if necessary. *)
  VAR
    typeCode : CARDINAL;
BEGIN (* procedure Get *)
  IF inx=NoString THEN
    StrEdit.SetLength( s, 0);
    RETURN TRUE;
  END; (* if inx=NoString *)
  IF (inx > 0) AND (inx <= lastNum) THEN
    GenLists.GetElmt( slist, inx, s, typeCode);
    IF typeCode = GenLists.StrCode THEN
      RETURN TRUE;
    END; (* if typeCode *)
  END; (* if inx *)
  StrEdit.SetLength( s, 0);
  RETURN FALSE;
END Get; (* procedure *)

PROCEDURE Replace( inx : StringIndex; VAR s : ARRAY OF CHAR);
  (* Replaces an existing string with a different value. *)
  (* Aborts if index is out of range or equals NoString. *)
BEGIN (* procedure Replace *)
  IF (inx <= 0) OR (inx > lastNum) THEN          (* includes NoString *)
    HALT;
  END; (* if inx *)
  GenLists.ListReplace( s, GenLists.StrCode, slist, inx);
END Replace; (* procedure *)



PROCEDURE Save;
  (* Save all strings in the Mailbox, and empties mailbox. *)
BEGIN (* procedure Save *)
  MailBox2.PutList( StringsMailName, slist);
  lastNum := 0;
END Save; (* procedure *)


PROCEDURE Restore() : BOOLEAN;
  (* Restore all strings from the Mailbox, if possible. *)
BEGIN (* procedure Restore *)
  IF MailBox2.GetList( StringsMailName, slist) THEN
    lastNum := GenLists.ListLength( slist);
    RETURN TRUE;
  ELSE
    lastNum := 0;
    RETURN FALSE;
  END; (* if MailBox2.GetList *)
END Restore; (* procedure *)


BEGIN  (* module DTStrings *)
  GenLists.NilList( slist);  
  RTSMain.InstallTermProc( DisposeAll);
END DTStrings. (* implementation module *)
(* CRC = 31022; 92 11 12 19 18 12 *)
