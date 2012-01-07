IMPLEMENTATION MODULE PassSGraph;
(*
Copyright (c) Delta Software, 2004-2004. All rights reserved.
System:     Pass Plus.
Last Edit:  January 26, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Save Pass graphic screen to file.

Revision History:
	January 26, 2004 - new; modeled somewhat on PassPGraph.
*)

IMPORT SYSTEM;
IMPORT TimeDate;
IMPORT Colors, VGAGraphics, KeyProcess;
IMPORT DTMonText, PassTypes;

PROCEDURE DefaultFilename( VAR filename : ARRAY OF CHAR  );
	(* YMDHMMSS, where Y,M,D, and H are single-char alphanumerics (hex+ notation) *)
	VAR
		timeNow : TimeDate.Time;
		year, month, day, hour, minute, second : CARDINAL;

	PROCEDURE Encode( index, num : CARDINAL );
		(* 0..9 -> "0".."9", and  10.. 35 -> "A".."Z" *)
		VAR
			ch : CARDINAL;
	BEGIN
		IF num < 10 THEN
			ch := ORD("0");
		ELSE
			ch := ORD("A") - 10;
		END;
		filename[index] := CHR(ch+num);
	END Encode;

	PROCEDURE Encode2( index, num : CARDINAL);
	BEGIN
		Encode(index, num DIV 10);
		Encode(index+1, num MOD 10);
	END Encode2;

BEGIN
	TimeDate.GetTime(timeNow);
	day := timeNow.day MOD 32;
	month := (timeNow.day DIV 32) MOD 16;
	year := timeNow.day DIV 512;
	minute := timeNow.minute MOD 60;
	hour := timeNow.minute DIV 60;
	second := timeNow.millisec DIV 1000;
	Encode(0, year MOD 20);
	Encode(1, month);
	Encode(2, day);
	Encode(3, hour);
	Encode2(4, minute);
	Encode2(6, second);
END DefaultFilename;


PROCEDURE Confirm(VAR filename : ARRAY OF CHAR) : BOOLEAN;
  (**** Better, Confirm should be exported and called from key process. *)
  VAR
    saveBack, saveFore : Colors.AColor;
    confirm : BOOLEAN;
BEGIN
  saveBack := VGAGraphics.GetBackground();
  saveFore := VGAGraphics.GetForeground();
  DTMonText.SavePromptLine;
  KeyProcess.PauseKeyProcess;
  confirm := DTMonText.ReadString(" Save graphics screen to bitmap file ", filename, 8);
  KeyProcess.ResumeKeyProcess;
  VGAGraphics.SetBackground(saveBack);
  VGAGraphics.SetForeground(saveFore);
  DTMonText.RestorePromptLine;
  RETURN confirm;
END Confirm;


PROCEDURE SaveScreen;
  (* save current screen  *)
	VAR
		filename : PassTypes.LongFileName;
BEGIN
	DefaultFilename(filename);
  IF Confirm(filename) AND VGAGraphics.SaveToBMP( filename) THEN
  END;
END SaveScreen;

END PassSGraph. (* implementation module *)
(* CRC = 15212;104 01 26 23 26 52 *)