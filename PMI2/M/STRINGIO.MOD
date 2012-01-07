IMPLEMENTATION MODULE StringIO;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *


    5 Sep 87:  Added tests for available memory before allocating
               new buffers in ReadStr.
   25 Oct 87:  Changed all uses of SIZE to TSIZE
               because Logitech and Stony Brook differ
               on whether SIZE is part of the language.
   11 Jan 88:  Replaced all calls to Storage with calls to
               VStorage to eliminate direct dependency on Storage
               module.
   24 Feb 88:  Incorporated Steve Turley's corrections to
               ReadStr's handling of redirection.
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  November 14, 1994 - add error codes for critical errors and for dos v3,4.
    Only include text for most common errors; otherwise, convert number.
  November 16, 1994 - replace calls to LowLevel.msdos with Critical.CallDos.
  February 15, 1995 - add NoRoomToWrite ErrorMessage.
  February 18, 1995 - add text for CantComplete; in practice, this error
    often occurs when disk is full.
  April 1, 1995 - add comment next to (commented out) ReadStr.
  July 29, 2008 - add text for error 53, NetNameNotFound
 *)

IMPORT ErrorManager;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT StrConv;
IMPORT StrEdit;
IMPORT SYSTEM;
IMPORT VStorage;

IMPORT Critical;

  VAR
    Aborting : BOOLEAN;

(***

  NOTE: If we restore ReadStr, we must undo today's (April 1, 1995)
  changes to FileIO, which assume that BufLstBase = NIL (because only
  ReadStr uses this variable).

  PROCEDURE ReadStr(FileHandle : CARDINAL; VAR TheStr : ARRAY OF CHAR);
    VAR
      BufPtr : BufferPtr;
      StrLong : ARRAY [0..BufSize] OF CHAR;

    PROCEDURE load(VAR BufPtr : BufferPtr);
      VAR
        rgstr : LowLevel.regpack;
        eofpos : CARDINAL;
      BEGIN
        BufPtr^.ndx := BufPtr^.ndx - BufPtr^.size;
        WITH rgstr DO
          b.x := FileHandle;
          c.x := BufSize;
            (*CX gets the number of bytes to be transferred.*)
          ds := LowLevel.seg(SYSTEM.ADR(BufPtr^.buf));
          d.x := LowLevel.ofs(SYSTEM.ADR(BufPtr^.buf));
          a.h := CHR(3FH);
            (*Read from a file or device command.*)
          Critical.CallDos( rgstr);
          IF LowLevel.FlaggedError(flags) THEN
            PrintMessage(MessageType(a.l));
          END;
          BufPtr^.size := a.x;
            (*AX contains the number of bytes actually transferred.
            If the value is zero, the program has tried to read from
            the end of file.  Less than BufSize bytes
            transferred does not necessarily mean end of file,
            since the read could have been from the keyboard.*)
        END;
        eofpos := LowLevel.ScanEQ( BufPtr^.size, 32C, SYSTEM.ADR(BufPtr^.buf));
        IF eofpos < BufPtr^.size THEN
          BufPtr^.buf[eofpos] := CHR(13);
          BufPtr^.size := eofpos;
        END;
        BufPtr^.eof := (BufPtr^.size=0) OR ((BufPtr^.size=1) AND (
            BufPtr^.buf[0]=CHR(10)));
      END load;

    PROCEDURE MakeBuffFor(FileHandle : CARDINAL);
      VAR
        OldPtr, TmpPtr : BufferPtr;
      BEGIN
        IF BufLstBase=NIL THEN
          (*If there are no file buffers in the BufLst at all (i.e,
          if BufLstBase is NIL), the next few lines will create the
          first buffer and put its address in BufLstBase.*)
          IF NOT VStorage.DosAvail( SYSTEM.TSIZE(FileBuff) ) THEN
            ErrorManager.WARN( 'Too little memory' );
          ELSE
            VStorage.DosAlloc(TmpPtr, SYSTEM.TSIZE(FileBuff) );
          END;
          BufLstBase := TmpPtr;
          TmpPtr^.ndx := BufSize;
          TmpPtr^.next := NIL;
          TmpPtr^.prev := NIL;
          TmpPtr^.handle := FileHandle;
          TmpPtr^.size := BufSize;
        ELSE
          TmpPtr := BufLstBase;
          WHILE (TmpPtr^.handle#FileHandle) AND (TmpPtr^.next#NIL) DO
            TmpPtr := TmpPtr^.next;
          END;
              (*This checks to see whether a buffer for this file is
              already in the BufLst.  If not, the if-then construct
              immediately below will create one and add it to the BufLst.*)
          IF TmpPtr^.handle#FileHandle THEN
            OldPtr := TmpPtr;
            IF NOT VStorage.DosAvail( SYSTEM.TSIZE(FileBuff) ) THEN
              ErrorManager.WARN( 'Too little memory' );
            ELSE
              VStorage.DosAlloc(TmpPtr, SYSTEM.TSIZE(FileBuff) );
            END;
            OldPtr^.next := TmpPtr;
            TmpPtr^.prev := OldPtr;
            TmpPtr^.ndx := BufSize;
            TmpPtr^.next := NIL;
            TmpPtr^.handle := FileHandle;
            TmpPtr^.size := BufSize;
          END;
        END;
        BufPtr := TmpPtr;
      END MakeBuffFor;

    PROCEDURE MoveLine(VAR BufPtr : BufferPtr; VAR TheLine : ARRAY OF CHAR);
            (*Takes one line from the buffer and puts it in TheLine.*)
      VAR
        endstr : CARDINAL;
        tmpstr : ARRAY [0..BufSize] OF CHAR;
      BEGIN
        M2Strings.Copy(BufPtr^.buf, BufPtr^.ndx,
            BufPtr^.size - BufPtr^.ndx, TheLine);
        endstr := M2Strings.Pos(15C,TheLine);
        IF endstr>HIGH(TheLine) THEN
            (*no CR in rest of current buffer*)
          BufPtr^.ndx := BufPtr^.size;
          load(BufPtr);
          IF NOT BufPtr^.eof THEN
            (*there was no eof in the last load.*)
            endstr := M2Strings.Pos(15C,BufPtr^.buf);
            IF endstr >= BufPtr^.size THEN
              (*no CR in new buffer either*)
              IF BufPtr^.size<BufSize THEN
                (*This must be an end of file.  In the case of
                  keyboard input, there should have been a CrLf if
                  the line didn't end with ^Z.  In the case of a
                  file, we should have read in an entire buffer if
                  one was available.*)
                endstr := BufPtr^.size;
                BufPtr^.eof := TRUE;
              ELSE
                ErrorManager.WARN('Line too long in ReadStr');
              END;
              (*IF BufPtr^.size < BufSize*)
            END;
            M2Strings.Copy(BufPtr^.buf, 0, endstr, tmpstr);
            StrEdit.Append(TheLine, tmpstr);
            BufPtr^.ndx := endstr+2;
            (*jumps over following LF*)
          END
        ELSE
          (*CR is in current buffer*)
          StrEdit.SetLength( TheLine, endstr);
          BufPtr^.ndx := BufPtr^.ndx+endstr+2;
          (*+2 jumps over following LF*)
        END;
      END MoveLine;

    BEGIN
      (*ReadStr*)
      StrEdit.SetLength( TheStr, 0);
      MakeBuffFor( FileHandle);
      IF (BufPtr^.ndx >= BufPtr^.size) THEN
        load(BufPtr);
      END;
      MoveLine(BufPtr, StrLong);
      M2Strings.Assign(StrLong, TheStr);
    END ReadStr;
***)


  PROCEDURE WriteStr(FileHandle : CARDINAL; TheStr : ARRAY OF CHAR);
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        b.x := FileHandle;
        c.x := M2Strings.Length(TheStr);
          (*Before 16 Dec 86 we were just putting the Length in
            c.l, which caused range overflows when we tried to
            write strings longer than 255 characters.*)
        ds := LowLevel.seg(SYSTEM.ADR(TheStr));
        d.x := LowLevel.ofs(SYSTEM.ADR(TheStr));
        a.h := CHR(40H);
        (*Write to a file or device command*)
      END;
      Critical.CallDos( rgstr);
      IF LowLevel.FlaggedError(rgstr.flags) AND (NOT Aborting) THEN
        Aborting := TRUE;
        WriteStr( ErrorOutp, 'Error in WriteStr.');
        HALT;
      END;
      IF (rgstr.a.x<rgstr.c.x) AND (NOT Aborting) THEN
        Aborting := TRUE;
        (*if fewer than c.x bytes were actually written*)
        WriteStr( ErrorOutp, 'No room to write.');
        HALT;
      END;
    END WriteStr;


  PROCEDURE WriteEol(FileHandle : CARDINAL; TheStr : ARRAY OF CHAR);
    VAR
      TmpStr : ARRAY [0..255] OF CHAR;
      bufstr : ARRAY [0..2] OF CHAR;
    BEGIN
      IF M2Strings.Length(TheStr)<=254 THEN
        M2Strings.Concat(TheStr, CrLf, TmpStr);
        WriteStr(FileHandle, TmpStr);
      ELSE
        WriteStr(FileHandle, TheStr);
        WriteStr(FileHandle, CrLf);
      END;
    END WriteEol;

  PROCEDURE MessageType(FunctionResult : CHAR) : ErrorMessage;
    VAR
      converter :
        RECORD
        CASE : BOOLEAN OF
          TRUE :
          num : CHAR;
        | FALSE :
          msg : ErrorMessage;
        END;
        END;
    BEGIN
      converter.num := FunctionResult;
      RETURN (converter.msg);
    END MessageType;


  PROCEDURE ErrorMsgToStr( TheMessage: ErrorMessage; VAR TheStr:
      ARRAY OF CHAR);

      PROCEDURE AssignTheStr( errStr : ARRAY OF CHAR);
      BEGIN
        M2Strings.Assign( errStr, TheStr);
      END AssignTheStr;

    BEGIN
      CASE TheMessage OF
        NoError :            AssignTheStr( '' );
      | FileNotFound :       AssignTheStr( 'File not found' );
      | PathNotFound :       AssignTheStr( 'Path not found' );
      | NoHandlesLeft :      AssignTheStr( 'No handles left' );
      | AccessDenied :       AssignTheStr( 'Access denied' );
      | TooLittleMemory :    AssignTheStr( 'Insufficient memory' );
      | BadEnvironment :     AssignTheStr( 'Invalid environment' );
      | InvalidDrive :       AssignTheStr( 'Invalid drive' );
      | WriteProtect :       AssignTheStr( 'Write protected');
      | UnknownDisk :        AssignTheStr( 'Unknown disk');
      | DriveNotReady :      AssignTheStr( 'Drive not ready');
      | CRCError :           AssignTheStr( 'CRC error');
      | SeekError :          AssignTheStr( 'Seek error');
      | SectorNotFound :     AssignTheStr( 'Sector not found');
      | WriteFault :         AssignTheStr( 'Write fault');
      | ReadFault :          AssignTheStr( 'Read fault');
      | GeneralFailure :     AssignTheStr( 'General failure');
      | ShareViolation :     AssignTheStr( 'Share violation');
      | LockViolation :      AssignTheStr( 'Locking violation');
      | BadDiskChange :      AssignTheStr( 'Invalid disk change');
      | CantComplete:        AssignTheStr( 'No room to complete write' );
      | CantMakeDir :        AssignTheStr( 'Cannot make directory entry');
      | CriticalFail :       AssignTheStr( 'Critical error');
      | NetNameNotFound:     AssignTheStr( 'Network path not found');

      | PartialRead :        AssignTheStr( 'Partial read' );
      | EndOfFile :          AssignTheStr( 'End of file' );
      | NoRoomToWrite:       AssignTheStr( 'No room to write' );
      ELSE
        StrConv.CardinalToStr( ORD(TheMessage), 1, TheStr);
        M2Strings.Insert( "DOS Error ", TheStr, 0);
      END;
    END ErrorMsgToStr;

  PROCEDURE PrintMessage(FunctionResult : ErrorMessage);
    VAR
      TmpStr: ARRAY [0..79] OF CHAR;
    BEGIN
      ErrorMsgToStr( FunctionResult, TmpStr );
      CASE FunctionResult OF
        NoError : (*do nothing*)
      | PartialRead, EndOfFile:
        WriteStr( ErrorOutp, TmpStr );
      ELSE
        ErrorManager.WARN( TmpStr );
      END;
    END PrintMessage;


  BEGIN
    Aborting := FALSE;
    BufLstBase := NIL;
    CrLf[0] := 15C;
    CrLf[1] := 12C;
  END StringIO.
(* CRC = 05136;108 07 29 14 41 22 *)
