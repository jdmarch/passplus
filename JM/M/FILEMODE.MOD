IMPLEMENTATION MODULE FileModes;
(*
Copyright (c) Delta Software, 1991-2000. All rights reserved.
System:     Repertoire extension
Last Edit:  May 26, 2000  7:37AM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Define and set DOS file access and sharing modes.

Revision History:
  April 9, 1991 - new
	May 26, 2000 - add OpenWithModeLFN for Long File Name support.
*)
IMPORT FileIO, StringIO, StrEdit, LowLevel;
FROM SYSTEM IMPORT SWI, CODE, AX, BX, CX, DX, DS, SI, SETREG, GETREG,
	ADDRESS, ADR;


VAR
  saveMode : CHAR;

PROCEDURE SetMode( mode : FileMode);
  (* Saves the present file mode, and sets it as requested; *)
  (* call before file is opened *)
BEGIN (* procedure SetMode *)
  saveMode := FileIO.DefaultFileMode;
  FileIO.DefaultFileMode := CHR(mode);
END SetMode; (* procedure *)


PROCEDURE RestoreMode;
  (* Restore file mode to state before previous SetMode; may be called *)
  (* after file is opened. *)
BEGIN (* procedure RestoreMode *)
  FileIO.DefaultFileMode := saveMode;
END RestoreMode; (* procedure *)


PROCEDURE OpenWithMode
          ( VAR handle       : CARDINAL;
                name         : ARRAY OF CHAR;
                mode         : FileMode
          )                  : StringIO.ErrorMessage;
  (* Same as FileIO.OpenFile, but with mode added. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN (* procedure OpenWithMode *)
  SetMode( mode);
  erms := FileIO.OpenFile( handle, name);
  RestoreMode;
  RETURN erms;
END OpenWithMode; (* procedure *)


PROCEDURE OpenWithModeLFN
          ( VAR handle       : CARDINAL;
                name         : ARRAY OF CHAR;
                mode         : FileMode
          )                  : StringIO.ErrorMessage;
  (* Supports Long File Names under DOS 6 or higher; reverts to OpenWithMode
	 under DOS 5. *)
	(*  For function specs, and "Down Level Systems" support, see:
			http://msdn.microsoft.com/library/psdk/win95/95func_2i3s.htm
			http://msdn.microsoft.com/library/psdk/win95/lfn_912r.htm
			(these pages also saved locally as "LFN Support....").
	*)
	CONST
		CarryFlag = 8; (* bit 0 of AH is bit 8 of AX *)
		NoCriticalError = 2000H;
  VAR
    filen : ARRAY [0..256] OF CHAR;
		addr  : ADDRESS;
		AReturn : LowLevel.DataRegister;
		flags : BITSET;
		localMode : CARDINAL;
BEGIN
	localMode := CARDINAL(BITSET(mode) + BITSET(NoCriticalError));
  handle := 0;
  StrEdit.AssignStr(name, filen); (* ensure zero termination *)
	addr := ADR(filen);
	SETREG(DS, addr.SEGMENT);
	SETREG(SI, addr.OFFSET);
	SETREG(DX, 1);  (* file open, no create, no truncate *)
	SETREG(CX, 0);  (* attributes not used (file pre-exists) *)
	SETREG(BX, localMode); (* NB "No Critical Error" is set *)
	SETREG(AX, 716CH);  (* Create or open file using LFN *)
	CODE( 0F9H ); (* STC - Set Carry Flag - will remain set if function not supported. *)
	CODE( 55H); SWI(21H); CODE(5DH); (* push bp; int 21; pop bp *)
	GETREG(AX, AReturn.x);
	CODE( 9FH ); (* LAHF = Load AH from Flags *)
	GETREG( AX, flags);
	IF CarryFlag IN flags THEN
		IF AReturn.x = 7100H THEN
			(* old DOS is running; this function not supported, use old DOS call. *)
			RETURN OpenWithMode(handle, name, mode);
		END;
		(* function is supported, but open failed: *)
    RETURN StringIO.MessageType(AReturn.l);
	END;
  handle := AReturn.x;
  RETURN StringIO.NoError;
END OpenWithModeLFN; (* procedure *)



PROCEDURE CreateWithMode
          ( VAR handle       : CARDINAL;
                name         : ARRAY OF CHAR;
                mode         : FileMode
          )                  : StringIO.ErrorMessage;
  (* Same as FileIO.CreateFile, but with mode added. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN (* procedure CreateWithMode *)
  SetMode( mode);
  erms := FileIO.CreateFile( handle, name);
  RestoreMode;
  RETURN erms;
END CreateWithMode; (* procedure *)


PROCEDURE FindWithMode
          ( VAR handle       : CARDINAL;
            VAR name         : ARRAY OF CHAR;
                environ      : ARRAY OF CHAR;
                mode         : FileMode
          )                  : StringIO.ErrorMessage;
  (* Same as FileIO.FindFile, but with mode added. *)
  VAR
    erms : StringIO.ErrorMessage;
BEGIN (* procedure FindWithMode *)
  SetMode( mode);
  erms := FileIO.FindFile( handle, name, environ);
  RestoreMode;
  RETURN erms;
END FindWithMode; (* procedure *)

END FileModes. (* implementation module *)
(* CRC = 12267;100 05 26 07 50 20 *)
