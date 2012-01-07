MODULE isempty;
(*
System:     Utility
Last Edit:  October 9, 1989 10:19 AM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Short program - to be used with MSDOS command files. 
  Returns errorlevel = 0 if file is not empty.
          errorlevel = 1 if file empty.
          errorlevel = 2 if file doesn't exist.

Revision History:
  October 9, 1989 - mbc.  Written and tested.
*)
FROM SYSTEM                  IMPORT ADDRESS,ADR;

IMPORT InitLogitech;
FROM EnvironUtils            IMPORT ParsedParam;
FROM ErrorCode               IMPORT SetErrorCode;
FROM FileIO                  IMPORT OpenFile,BlockRead,BlockWrite,FileExists,
                              CloseHandle,FileLength,SetFilePtr,FileOffSet;
FROM NumTypes                IMPORT L0;
FROM StringIO                IMPORT ErrorOutp,PrintMessage,WriteStr,WriteEol;

VAR
  ErrorHappened : BOOLEAN;             (* set to TRUE if ever an error. *)
  FileToCheck : ARRAY [0..80] OF CHAR;
  InFile : CARDINAL;         (* file handle for file to process *)
  EndOfFile : LONGINT;       (* length of file in bytes *)
  LevelToSet : CARDINAL;     (* DOS error level to set on exit *)

PROCEDURE Error( errno : CARDINAL );
BEGIN (* procedure Error *)
  ErrorHappened := TRUE;
  LevelToSet := errno;
END Error; (* procedure *)

PROCEDURE GetParams() : BOOLEAN;
  (* Get and check parameters from the command line *)
  (* Give usage message and return FALSE if erroneous or file not found. *)
BEGIN (* procedure GetParams *)
  IF ParsedParam( 1, FileToCheck ) THEN
    IF FileExists( FileToCheck ) THEN
      RETURN( TRUE );
    ELSE
      Error( 2 );
      RETURN FALSE;
    END; (* if FileExists *)
  END; (* if ParsedParam *)
  Error( 3 );
  RETURN( FALSE );
END GetParams; (* procedure *)



BEGIN (* module isempty *) 
  ErrorHappened := FALSE;
  SetErrorCode(2);           (* in case program aborts in middle somewhere. *)
  IF GetParams() THEN
    PrintMessage(OpenFile( InFile, FileToCheck ));
    EndOfFile := FileLength( InFile );
    PrintMessage(CloseHandle( InFile ));
  END; (* if GetParams *)
  IF ErrorHappened THEN
    SetErrorCode( LevelToSet );
  ELSE
    IF EndOfFile = L0 THEN
      SetErrorCode( 1 );
    ELSE
      SetErrorCode( 0 );
    END; (* if EndOfFile *)
  END; (* if ErrorHappened *)
END isempty. (* module *)

(* CRC = 11703 *)
