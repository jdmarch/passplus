MODULE TstScor;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  August 6, 1993 7:38 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  rough initial test of PDDScore.

Revision History:
  August 6, 1993 - new

*)
IMPORT InitLogitech;
IMPORT DebugPMD;
IMPORT EMS;
IMPORT PDDScore, PDDPageContents;
IMPORT TestBeep;

CONST
  FNAM = "E:\TEMP\TSCORE.DBF";
  NPAG = 1500;


VAR  
  sn1   : PDDScore.ScoredNight;
  pn    : PDDScore.PageNumber;
  page  : PDDScore.ScoredPage;
  pc1   : PDDPageContents.PageContents;

PROCEDURE SP( page : CARDINAL) : CHAR;
BEGIN (* procedure SP *)
  RETURN CHR( ORD("A")+ page MOD 20);
END SP; (* procedure *)


BEGIN (* module TstScor *) 

  TestBeep.Beeps(1);

  PDDScore.NewPage( page);
  IF NOT PDDScore.NewNight( sn1, NPAG, FNAM) THEN
    HALT;
  END; (* if NOT *)
  FOR pn := 1 TO NPAG DO
    PDDScore.GetPage( sn1, pn, page);
    PDDPageContents.Get( page, pc1);
    pc1.PC.stage := SP(pn);
    PDDPageContents.Put( pc1, page);
    PDDScore.PutPage( sn1, pn, page);
    IF PDDScore.AllSaved(sn1) THEN
      HALT;
    END; (* if PDDScore.AllSaved *)
    IF pn MOD 10 = 0 THEN
      PDDScore.Save( sn1);
      IF NOT PDDScore.AllSaved(sn1) THEN
        HALT;
      END;
    END; (* if pn *)
  END; (* for pn *)
  PDDScore.CloseNight( sn1);
  PDDScore.DisposePage( page);

  TestBeep.Beeps(2);  (* 40 sec - write/read/write each record + safety *)

  PDDScore.NewPage( page);
  IF NOT PDDScore.Open( sn1, FNAM) THEN
    HALT;
  END; (* if NOT *)

  TestBeep.Beeps(3);         (* 7 sec - read each record once *)

  FOR pn := 1 TO NPAG DO
    PDDScore.GetPage( sn1, pn, page);
    PDDPageContents.Get( page, pc1);
    IF pc1.PC.stage # SP(pn) THEN
      HALT;
    END; (* if pc1.stage *)
    IF NOT PDDScore.AllSaved(sn1) THEN
      HALT;
    END; (* if PDDScore.AllSaved *)
  END; (* for pn *)

  FOR pn := NPAG TO 1 BY -1 DO
    PDDScore.GetPage( sn1, pn, page);
    PDDPageContents.Get( page, pc1);
    INC(pc1.PC.stage);
    PDDPageContents.Put( pc1, page);
    PDDScore.PutPage( sn1, pn, page);
  END; (* for pn *)

  TestBeep.Beeps(4);         (* 3 sec (no disk activity) *)

  PDDScore.Save( sn1);
  PDDScore.CloseNight( sn1);
  PDDScore.DisposePage( page);

  TestBeep.Beeps(1);         (* 18 sec - read/write each *)

  PDDScore.NewPage( page);
  IF NOT PDDScore.Open( sn1, FNAM) THEN
    HALT;
  END; (* if NOT *)

  TestBeep.Beeps(2);         (* 6 sec - read each *)

  FOR pn := NPAG TO 1 BY -1 DO
    PDDScore.GetPage( sn1, pn, page);
    PDDPageContents.Get( page, pc1);

    DEC(pc1.PC.stage);
    IF pc1.PC.stage # SP(pn) THEN
      HALT;
    END; (* if pc1.stage *)
  END; (* for pn *)

  PDDScore.CloseNight( sn1);
  PDDScore.DisposePage( page);

  TestBeep.Beeps(3);         (* 3 sec - no disk. *)

END TstScor. (* module *)
(* CRC = 33688; 93 08 06 19 38 12 *)

