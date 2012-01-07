IMPLEMENTATION MODULE TextOut;
(*
System:     General purpose
Last Edit:  November 16, 1991 10:43 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Rudimentary text file output routines.

Revision History:
  November 16, 1991 - extracted from SmooPeaks
*)
(* Repertoire *)
IMPORT FileIO, StrConv, StringIO;

(* jm library *)
IMPORT FileModes, PassError;

CONST
  MaxCardDigits = 5;         (* 65535 *)
  MaxWidth = 30;             (* for fixed point output *)

VAR
  handle : CARDINAL;
  realWidth, realDec : CARDINAL;


PROCEDURE SetFixedFormat( width, dec : CARDINAL) : BOOLEAN;
  (* Set the format for fixed point real output. *)
BEGIN (* procedure SetFixedFormat *)
  IF (width > MaxWidth) OR (width <= 1) OR (dec+2 > width) THEN
    PassError.MessageBox1(
        "Width or number of decimal digits is too large or small");
    RETURN FALSE;
  END; (* if NOT *)
  realWidth := width;
  realDec   := dec;
  RETURN TRUE;
END SetFixedFormat; (* procedure *)

  

PROCEDURE OpenFile( VAR filename : ARRAY OF CHAR) : BOOLEAN;
  (* Opens for appending. Displays message box if unsuccessful. *)
  VAR
    msg : StringIO.ErrorMessage;

  PROCEDURE FileMessageMatches( msgDesired : StringIO.ErrorMessage) : BOOLEAN;
    (* If msg does not match msgDesired, display error message
       in a box and return FALSE. Else, return TRUE. *)
    VAR
      errString : ARRAY [0..80] OF CHAR;
  BEGIN (* procedure FileMessageMatches *)
    IF msg = msgDesired THEN
      RETURN TRUE;
    END; (* if msg *)
    StringIO.ErrorMsgToStr( msg, errString);
    PassError.MessageBox4( "Can't open file ", filename, " for output: ",
                           errString);
    RETURN FALSE;
  END FileMessageMatches; (* procedure *)


BEGIN (* procedure OpenFile *)
  msg := FileModes.FindWithMode( handle, filename, " ",
                   FileModes.RWAccess + FileModes.ShareRead);
  IF msg = StringIO.NoError THEN
    (* Set file pointer to end of old file, so text will be appended to it. *)
    FileIO.SetFilePtr( handle, FileIO.FromEnd, 0L);
  ELSE
    IF NOT FileMessageMatches( StringIO.FileNotFound) THEN
      RETURN FALSE;
    END; (* if FileMessageDoesNotMatch *)
    msg := FileModes.CreateWithMode( handle, filename,
                                   FileModes.RWAccess + FileModes.ShareRead);
    IF NOT FileMessageMatches( StringIO.NoError) THEN
      RETURN FALSE;
    END; (* if FileMessageDoesNotMatch *)
  END; (* if msg *)
  RETURN TRUE;
END OpenFile; (* procedure *)


PROCEDURE CloseFile;
  VAR
    msg : StringIO.ErrorMessage;
BEGIN (* procedure CloseFile *)
  msg := FileIO.CloseHandle( handle);
  handle := MAX(CARDINAL);
END CloseFile; (* procedure *)

  

PROCEDURE StringOut( s : ARRAY OF CHAR);
BEGIN (* procedure StringOut *)
  StringIO.WriteStr( handle, s);
END StringOut; (* procedure *)



PROCEDURE NewLine;
BEGIN (* procedure NewLine *)
  StringIO.WriteEol( handle, '');
END NewLine; (* procedure *)



PROCEDURE FloatOut( x : REAL);         
  (* Uses the format established by call to SetFixedFormat. *)
  VAR
    str : ARRAY [0..MaxWidth] OF CHAR;
BEGIN (* procedure FloatOut *)
  StrConv.RealToStr( x, realDec, realWidth, str);
  StringOut( str);
END FloatOut; (* procedure *)



PROCEDURE CardOut( c : CARDINAL);
  VAR
    str : ARRAY [0..MaxCardDigits+1] OF CHAR;
BEGIN (* procedure CardOut *)
  StrConv.CardinalToStr( c, MaxCardDigits+1, str);
  StringOut( str);
END CardOut; (* procedure *)



BEGIN  (* module TextOut *)
  handle := MAX(CARDINAL);
  realWidth := 12;
  realDec   := 5;
END TextOut. (* implementation module *)
(* CRC = 13437; 91 11 16 10 43 08 *)
