IMPLEMENTATION MODULE DTPanDB;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     PASS
Last Edit:  March 16, 1995 3:00 PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Assists with Pan output to Dbase files: one file per channel.
  The file contains one record for each epoch.

  This module opens and closes the file, but does not do the actual
  data output during the run; this is done by DTPan.
  This separation is to facilitate overlaying the dbase routines.

	/ShareRW switch opens the file in ShareRW rather than ShareRead.

Revision History:
  February 25, 1990 - first draft (in haste: witness the bugs in March!)
  February 27, 1990 - db field name should be epochnum (not nums).
  March 16, 1990 - import PanSpecs from new DTPanSpecs, not DTChannels.
  March 22, 1990 - fix 2 bugs: positions of IAM and CUL were interchanged.
    Was counting main bands using deriv count: result = corrupted .DBF.
    Also should delete .DBF file before creating it, if it exists.
  December 4, 1990 - directly update file header at end (not via Modbase).
    Close Modbase file after opening, to free up Modbase structures.
    Remove ClosePanDB to DTPAN, so this can be overlaid with init.
  February 15, 1991 - zero-pad field names when creating file.
  April 9, 1991 - open dbase files in RW, share read mode.
  May 21, 1991 - also init DC dbase file. import field widths, rather
    than having them be parameters.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  April 28, 1993 - fix sharing/networking bug. DOS file creation functions
    do not permit specification of sharing modes, so always lock out
    other users. Only way to share appears to be close and reopen.
  July 15, 1994 - adapt to new PanSpecs data format.
  March 2-4, 1995 - have field array and db array in EMS, not DOS memory
    (needed because we are upping max fields from 128 to 255).
    Adapt to change in BuildDBF (follow it by call to ModBase3.SetDBBuffer.)
    Adapt to change in PSP (sub-records DZ and ZC).
    Add recLen output param to proc OpenPanDB.
    Check fieldNum vs MaxField. Remove final terminating (all 0s) call to
    DefineNumField; not needed because the field array is zero filled at
    start.
  March 16, 1995 - add FFT power fields POW01...
	September 15, 1998 - add /ShareRW switch

*)
(* This TSIZE only needed because of Logitech bug; SIZE should work fine: *)
FROM SYSTEM IMPORT SIZE, TSIZE;

(* PMI *)
IMPORT Drectory, FileIO, LowLevel, M2Strings, StrEdit, StringIO, VStorage;
IMPORT ModBase3, DBCreate;

(* JDM *)
IMPORT StrEdit2, FileModes, PassError, OsInterface;

(* PASS *)
IMPORT PassTypes,DTPanSpecs, DTPAN0;

CONST
  NumHeaderFields = 2;       (* epoch number, time code *)
  NBandVars       = 7;       (* blx, tim, iam, cul, dzx, dtm, dcl *)

VAR
  fieldArrayHandle, dbfHandle, nilHandle :
            VStorage.MemHandle; (* used for all channels *)

PROCEDURE OpenPanDB
          (     chan         : PassTypes.ChannelRange; (* in - which chan? *)
                filename     : ARRAY OF CHAR;    (* in - full path and filename *)
            VAR handle       : CARDINAL;         (* out - db file handle *)
            VAR recLen       : CARDINAL          (* out - bytes per db rec *)
          )                  : BOOLEAN;          (* out - opened ok. *)
  (* Open the output file, positioning the file pointer after the dbase *)
  (* file header. *)
  (* Note: The caller should then write the data records using  *)
  (* regular file I/O routines. Each record should begin with a space char *)
  (* ("record not deleted"), followed by the data fields in order, *)
  (* with no field or record separators. *)

  (* Makes all fields of same type have same fieldwidth, regardless *)
  (* of frequency band; this not the most efficient for space use. *)

  VAR
    pFieldArray : POINTER TO ModBase3.DBFieldArray;
    pDBFile     : POINTER TO ModBase3.DBFile;
    fieldNum  : CARDINAL;              (* number of fields defined *)
    bandN     : CARDINAL;              (* band counter *)
    erms      : StringIO.ErrorMessage;
    pPanSpec  : DTPanSpecs.PanSpecPtrType;
    error     : BOOLEAN;
		thisFileMode  : FileModes.FileMode;

  PROCEDURE DefineNumField( name1 : ARRAY OF CHAR; name2 : CARDINAL;
                            width, decimals : CARDINAL);
    (* Make the next entry in the field descriptor table. *)
    (* name1 must be upper case. name2 must be between 0 and 99. *)
    (* If it is zero, it is ignored. Else, it is converted to a 2-digit *)
    (* number and appended to name1, resulting in a fieldname. *)
    CONST
      FieldNameLength = 10;
      NumWidth = 2;
    VAR
      fullname : ARRAY [0..FieldNameLength-1] OF CHAR;
      strnum   : ARRAY [0..NumWidth] OF CHAR;
      i : CARDINAL;
  BEGIN
    IF fieldNum >= ModBase3.MaxField THEN
      HALT; (* setup logic error or pan specs corrupted. *)
    END;
    INC(fieldNum);
    WITH pFieldArray^[fieldNum] DO
      M2Strings.Assign(name1, fullname);
      IF name2 # 0 THEN
        (* Append a zero-packed number to the name. *)
        StrEdit2.CardinalToZeroStr( name2, NumWidth, strnum);
        StrEdit.Append( fullname, strnum);
      END;
      (* now fill in the field descriptor table entry *)
      (* Ensure that fieldname is right-padded with zero bytes, *)
      (* so that the dbase file can be scanned and compared more easily. *)
      M2Strings.Assign( fullname, name);
      FOR i := M2Strings.Length(fullname) TO FieldNameLength-1 DO
        name[i] := 0C;
      END;
      size := width;
      decplaces := decimals;
      fldtype := "N";
    END;
  END DefineNumField;

BEGIN (* procedure OpenPanDB *)
  (* Set up the Modbase field definition array. *)
  (* First zeroize it, so names won't retain garbage after the terminating *)
  (* zero byte, and so CreateDB won't trundle through processing fieldnames *)
  (* left over from previous invocation. *)

  pFieldArray := VStorage.LockMem( fieldArrayHandle);

  LowLevel.Fill( pFieldArray, SIZE(ModBase3.DBFieldArray), 0C);

  error := FALSE;
  fieldNum := 0;
  DefineNumField( "EPOCHNUM", 0, DTPAN0.EPNUMwidth, 0);
  DefineNumField( "TIMECODE", 0, DTPAN0.TIMCODwidth, DTPAN0.TIMCODdecim );
  IF NOT DTPanSpecs.GetSpecPtr( chan, pPanSpec) THEN HALT END;
  WITH pPanSpec^ DO            (* shorthand PSP *)
    IF PSP.DCsignal THEN
      DefineNumField("AVG", 0, DTPAN0.DCwidth, DTPAN0.DCdecim);
      DefineNumField("MIN", 0, DTPAN0.DCwidth, DTPAN0.DCdecim);
      DefineNumField("MAX", 0, DTPAN0.DCwidth, DTPAN0.DCdecim);
    ELSE
      FOR bandN := 1 TO PSP.ZC.nBands DO
        DefineNumField("BLX", bandN, DTPAN0.BLXwidth, 0);
        DefineNumField("TIM", bandN, DTPAN0.TIMwidth, DTPAN0.TIMdecim);
        DefineNumField("CUL", bandN, DTPAN0.CULwidth, DTPAN0.CULdecim);
        DefineNumField("IAM", bandN, DTPAN0.IAMwidth, DTPAN0.IAMdecim);
      END;
      FOR bandN := 1 TO PSP.DZ.nBands DO
        DefineNumField("DZX", bandN, DTPAN0.BLXwidth, 0);
        DefineNumField("DTM", bandN, DTPAN0.TIMwidth, DTPAN0.TIMdecim);
        DefineNumField("DCL", bandN, DTPAN0.CULwidth, DTPAN0.CULdecim);
      END;
      FOR bandN := 1 TO PSP.FFT.nBands DO
        DefineNumField("POW", bandN, DTPAN0.FFTwidth, DTPAN0.FFTdecim);
      END;
    END;
  END;

  (* Be sure the file does not exist before creating it; *)
  (* if file exists, Modbase seems to use the old file header. *)
  erms := Drectory.DeleteFile( filename);

  pDBFile := VStorage.LockMem( dbfHandle);
  DBCreate.BuildDBF( filename, pFieldArray^, fieldNum-1, pDBFile^);
  VStorage.UnLockMem( fieldArrayHandle); (** MUST do before SetDBBuffer. *)
  ModBase3.SetDBBuffer(pDBFile^, 1);   (* 3/95 must always follow BuildDBF *)
  (* Set the file's record count very big, to aid in data recovery *)
  (* in case file is not closed properly at end of run. Then close DBF. *)
  pDBFile^.numofrecords := MAX(LONGINT);
  recLen := pDBFile^.length;
  ModBase3.CloseDBF( pDBFile^);
  VStorage.UnLockMem( dbfHandle);

  (* Apparently there is no way to create a file with read sharing, *)
  (* so we need to reopen, though it's quicker just to dupe handle. *)
	IF OsInterface.CheckCommandLine("/SHARERW") THEN
		thisFileMode := FileModes.RWAccess + FileModes.ShareRW;
	ELSE
		thisFileMode := FileModes.RWAccess + FileModes.ShareRead;
	END;
  erms := FileModes.OpenWithMode( handle, filename, thisFileMode);
  FileIO.SetFilePtr( handle, FileIO.FromEnd, 0L);
  RETURN TRUE;
END OpenPanDB;


PROCEDURE InitPanDB;
  (* Allocate the field descriptor list. *)
BEGIN
  VStorage.NilHandle(nilHandle);
  fieldArrayHandle := nilHandle;
  dbfHandle        := nilHandle;
  IF NOT VStorage.AllocMem( fieldArrayHandle, SIZE( ModBase3.DBFieldArray)) OR
     NOT VStorage.AllocMem( dbfHandle,        SIZE( ModBase3.DBFile))
  THEN
    PassError.MemoryShortage("PAN database creation", TRUE);
  END;
END InitPanDB;


PROCEDURE CleanupOpenPanDB;
  (* Call after opening files for all channels. *)
  (* Dispose of field descriptor list and file header. *)
BEGIN
  IF fieldArrayHandle # nilHandle THEN
    VStorage.DeallocMem( fieldArrayHandle, SIZE( ModBase3.DBFieldArray));
  END;
  IF dbfHandle # nilHandle THEN
    VStorage.DeallocMem( dbfHandle,        SIZE( ModBase3.DBFile));
  END;
END CleanupOpenPanDB;


BEGIN  (* module DTPanDB *)
  InitPanDB;
END DTPanDB. (* implementation module *)
(* CRC = 64769; 98 09 15 16 58 06 *)