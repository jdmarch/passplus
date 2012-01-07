IMPLEMENTATION MODULE PDDMarks;
(*
Copyright (c) Delta Software, 1993-1995. All rights reserved.
System:     PASS PLUS
Last Edit:  February 25, 1995 7:24 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Defines a set of marks which can be set, unset, and cycled among.
  Each mark is located at a chunk number in a sleep record.

Revision History:
  October 8, 1993 - extracted from PDDMain.
  November 2, 1993 - FindMark does not wrap around.
  February 25, 1995 - use new MailBox2.Get/PutFixed instead of Get/PutBlock.
*)
IMPORT PosUtils, M2Strings;
IMPORT PassTypes, DTConfig, PassError;
IMPORT MailBox2;

CONST
  MaxNumMarks = 20;
  SavedMarksMailName ="PDDMainMarks";

VAR  
  (*$A-*)     (* alignment off, so stored data will match *)
  markInfo :
    RECORD
      groupName     : ARRAY [0..5] OF CHAR; (* to match in DTConfig. *)
      numMarks      : CARDINAL;
      markedChunks  : ARRAY [1..MaxNumMarks] OF PassTypes.ChunkNumber;
    END;
  (*$A=*)


PROCEDURE RestoreMarkInfo;
  (* Retrieve mark info from mailbox.
     If not available, or for wrong group, initialize to no marks.
   *)
BEGIN 
  IF MailBox2.GetFixed( SavedMarksMailName, markInfo) AND
     PosUtils.Equal( markInfo.groupName, DTConfig.COI.GroupName) AND
     (markInfo.numMarks <= MaxNumMarks)
  THEN
    RETURN;                  (* recovered ok. *)
  END;
  M2Strings.Assign( DTConfig.COI.GroupName, markInfo.groupName);
  markInfo.numMarks := 0;
END RestoreMarkInfo; 


PROCEDURE SaveMarkInfo;
  (* If any marks are now defined, save the mark info to the mailbox.
     If not, leave the mailbox undisturbed.
  *)
BEGIN 
  IF markInfo.numMarks # 0 THEN
    MailBox2.PutFixed( SavedMarksMailName, markInfo);
  END;
END SaveMarkInfo; 



PROCEDURE LocateChunkInMarkList
          ( VAR thisChunk  : PassTypes.ChunkNumber;        (* in *)
            VAR whichMark    : CARDINAL                    (* out *)
          )                  : BOOLEAN;
   (* Local procedure.
      If thisChunk is marked, return TRUE, with whichMark indicating its
      position in the mark list. Otherwise, return FALSE, with whichMark
      indicating its position if inserted in mark list.
      Note that this does not insure that there is room to insert it. 
   *)
  VAR
    markedChunk : PassTypes.ChunkNumber;
BEGIN 
  WITH markInfo DO
    whichMark := 1;
    WHILE whichMark <= numMarks DO
      markedChunk := markedChunks[whichMark];
      IF thisChunk < markedChunk THEN
        RETURN FALSE;
      ELSIF thisChunk = markedChunk THEN
        RETURN TRUE;
      END;
      INC(whichMark);
    END;
    RETURN FALSE;
  END; (* with markInfo *)
END LocateChunkInMarkList; 



PROCEDURE MarkThisChunk( thisChunk : PassTypes.ChunkNumber);
  VAR
    i, markNum : CARDINAL;
BEGIN 
  IF NOT LocateChunkInMarkList( thisChunk, markNum) THEN
    WITH markInfo DO
      (* not in list already; try to insert. *)
      IF numMarks >= MaxNumMarks THEN
        (* List is full; can't insert. *)
        PassError.Beep;
      ELSE
        (* move old marked chunks up and insert current chunk number. *)
        FOR i := numMarks TO markNum BY -1 DO
          markedChunks[i+1] := markedChunks[i];
        END;
        markedChunks[markNum] := thisChunk;
        INC(numMarks);
      END; (* if markInfo.numMarks *)
    END; (* with markInfo *)
  END; (* if NOT *)
END MarkThisChunk; 



PROCEDURE UnmarkThisChunk( thisChunk : PassTypes.ChunkNumber);
  VAR
    i, markNum : CARDINAL;
BEGIN 
  IF LocateChunkInMarkList( thisChunk, markNum) THEN
    WITH markInfo DO
      FOR i := markNum TO numMarks-1 DO
        markedChunks[i] := markedChunks[i+1];
      END;
      DEC(numMarks);
    END;
  ELSE
    PassError.Beep;
  END;
END UnmarkThisChunk; 


PROCEDURE ThisChunkIsMarked
          ( VAR thisChunk  : PassTypes.ChunkNumber        (* in *)
          )                  : BOOLEAN;
   (* If thisChunk is marked, return TRUE *)
  VAR
    dum : CARDINAL;
BEGIN 
  RETURN LocateChunkInMarkList( thisChunk, dum);
END ThisChunkIsMarked; 


PROCEDURE FindMark
          (     thisChunk    : PassTypes.ChunkNumber; (* in - from where? *)
                direction    : ForwardOrBackward;     (* in *)
            VAR newChunk     : PassTypes.ChunkNumber  (* out - to where? *)
          )                  : BOOLEAN;               (* out - sucess/fail *)     
  (* Given current location (thisChunk), and direction to move, return the
     location (chunk number) of the next (prev) mark. 
     If no more marks are defined in that direction, return false.
  *)
  VAR
    markNum : CARDINAL;
    ok : BOOLEAN;

  PROCEDURE Try( tryMark : CARDINAL);
    (* If tryMark is an index of a valid mark, we'll use it. *)
  BEGIN
    IF (tryMark > 0) AND (tryMark <= markInfo.numMarks) THEN
      newChunk := markInfo.markedChunks[tryMark];
      ok := TRUE;
    END;
  END Try;

BEGIN 
  ok := FALSE;
  IF LocateChunkInMarkList( thisChunk, markNum) THEN
    (* this chunk is marked, so don't try it: *)
    IF direction = Forward THEN
      Try( markNum+1);
    ELSE
      Try( markNum-1);
    END;
  ELSE
    IF direction = Forward THEN
      Try( markNum);
    ELSE
      Try( markNum-1);
    END;
  END;
  RETURN ok;
END FindMark;


BEGIN  (* module PDDMarks *)
  markInfo.numMarks := 0;
END PDDMarks. (* implementation module *)
(* CRC = 09061; 95 02 25 07 24 42 *)

