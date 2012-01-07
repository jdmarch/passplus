MODULE M2crc;
(*
System:     Utility program
Last Edit:  April 28, 1993 12:52 PM 
Author:     Mike Carter/(JDM spec)
Language:   Logitech Modula-2/86 Version 3

Description: 
  Calculate a CRC value for an ASCII text file.  End of the file has a CRC 
  in the form "(* CRC = xxxxx; 00 00 00 00 00 00 *)".  The last six digits
  are year, month, day, hour, min, sec of the file's DOS timestamp.

  Usage:  m2crc w filename             - compute CRC (or recompute) for 
                                         file.  Write CRC to file.
          m2crc r filename [doscommand] - compute CRC and compare to that
                                         stored in the file.
                                         Executes doscommand (parameters ok)
                                         if CRC does not check ok.
                                         (Only happens on normal error exit.)
          m2crc t filename [doscommand] - compute CRC and compare to that in
                                          file.  Make the date of the file
                                          match the date stored internally
                                          (preserves the file's date across 
                                          the transfer.)

  Returns DOS error code 1 if usage incorrect, file not found,
    CRC missing, CRC mismatch, etc.
  Returns DOS error code 0 only if file is processed/checked correctly.

Revision History:
  October 1-2, 1989 - first draft, tested.
  October 2, 1989 - jdm styling: 
  October 3, 1989 - mbc remove a few comments.
  October 4, 1989 - jdm add doscommand option.
  October 9, 1989 - mbc.  Add CRLF at EOF; Add date & time in CRC comment
  October 10, 1989 - mbc.  Default CRC is 00000.  Add "T" parameter.
  October 14, 1989 - mbc.  Changed usage message on invalid parameters.
  March 21, 1990 - mbc.  Allow files over 64K in length.
  March 31, 1990 - mbc.  Use adjustable buffer size to handle CRC's that
    cross over buffer boundaries (jm idea, shortens and simplifies code).
  September 3, 1990 - jdm. checking for memory corruption. Pgm seems to
    cause system freeze at times.
  April 28, 1993 - jdm. "R" option should not reset file's timestamp.

  To catch final ^Z, would need to explicitly check for it when reading
    the tail, and then back up the file pointer before appending a new
    CRC comment at EOF. Don't worry about it for now, though.

*)

FROM SYSTEM                  IMPORT ADR,SIZE;
FROM Exec                    IMPORT DosCommand;

IMPORT InitLogitech;
FROM CRC                     IMPORT CalcCRCChain;
FROM Drectory                IMPORT GetFileDateAndTime, SetFileDateAndTime;
FROM EnvironUtils            IMPORT ParsedParam;
FROM ErrorCode               IMPORT SetErrorCode;
FROM FileIO                  IMPORT OpenFile,BlockRead,BlockWrite,FileExists,
                              CloseHandle,FileLength,SetFilePtr,FileOffSet;
FROM NumTypes                IMPORT L0;
FROM PosUtils                IMPORT Pos;
FROM StrConv                 IMPORT CardinalToStr,StrToCardinal;
FROM StrEdit                 IMPORT CAPstr,OverWrite, Append, AssignStr;
FROM StringIO                IMPORT ErrorOutp,PrintMessage,WriteEol;
FROM VStorage                IMPORT DosAvail, DosAlloc;

FROM MemCheck                IMPORT AutoMemCheck;

CONST
  BufSize = 65534;
  CRCLen = 5;
  BackNumChars = 50;
  MinBufSize = BufSize - BackNumChars;        (* smaller buffer size *)
  DefaultCRCString = "(* CRC = 00000; 00 00 00 00 00 00 *)";  
                                           (* use to add if missing *)
  CRCLineLen  =36;                         (* = length of DefaultCRCString *)
  SearchCRCStr = "(* CRC = ";              (* look for this *)
  CRCPosInLine = 9;                        (* = length of SearchCRCStr. *)
  DateTimePosInLine = 15;                  (* put first field here *)
  dateTimeFieldWidth = 3;                  (* blank digit digit *)
  CR = 15C;                              (* code for a CR *)
  LF = 12C;                              (* code for LF *)

VAR
  ErrorHappened : BOOLEAN;             (* set to TRUE if ever an error. *)
  Operation, FileToCheck : ARRAY [0..80] OF CHAR;
  TailBuf : ARRAY [0..BackNumChars] OF CHAR;      (* Tail end of file *)
  InFile : CARDINAL;                   (* file handle for file to process *)
  EndOfFile : LONGINT;                 (* length of file in bytes *)
  PFileBuffer : POINTER TO ARRAY [0..BufSize] OF CHAR;  (* holds file *)
  fmonth, fday, fyear, fhour, fmin, fsec : CARDINAL;    (* time buffer *)
  dateTimeCRCStr : ARRAY [0..CRCLineLen] OF CHAR;       (* buf for d/t *)
  readFileOffset : LONGINT;            (* current offset into file for read *)
  sizeOfBlock : CARDINAL;              (* size of file chunk in buffer *)
  locCRCinFile : LONGINT;              (* start of CRC string in file *)
  locCRCbuf : CARDINAL;                (* start of CRC string in buffer *)


PROCEDURE Error( str : ARRAY OF CHAR);
BEGIN (* procedure Error *)
  WriteEol( ErrorOutp, str);
  ErrorHappened := TRUE;
END Error; (* procedure *)

 
PROCEDURE GetParams() : BOOLEAN;
  (* Get and check parameters from the command line *)
  (* Give usage message and return FALSE if erroneous or file not found. *)
BEGIN (* procedure GetParams *)
  IF ParsedParam( 1, Operation ) AND 
     ParsedParam( 2, FileToCheck )  THEN
    CAPstr( Operation );  CAPstr( FileToCheck );
    IF ((Operation[0] = "W") OR 
        (Operation[0] = "R") OR 
        (Operation[0] = "T")) THEN
      IF FileExists( FileToCheck ) THEN
        RETURN( TRUE );
      ELSE
        Error( "File not found.");
        RETURN FALSE;
      END; (* if FileExists *)
    END; (* if Operation *)
  END; (* if ParsedParam *)
  WriteEol( ErrorOutp, "Usage is:  M2CRC r filename [dos error command]" );
  WriteEol( ErrorOutp, "           M2CRC t filename [dos error command]" );
  Error( "-or-       M2CRC w filename" );
  RETURN( FALSE );
END GetParams; (* procedure *)

PROCEDURE BlankToZero
          ( VAR theStr       : ARRAY OF CHAR;    (* in/out - string to chng *)
                leadSpace    : CARDINAL          (* in - start here in str *)
                );
  VAR i : CARDINAL;
BEGIN (* procedure BlankToZero *)
  FOR i := leadSpace TO HIGH( theStr )  DO
    IF theStr[ i ] = ' ' THEN
      theStr[ i ] := '0';
    END; (* if theStr *)
  END; (* for i *)
END BlankToZero; (* procedure *)

PROCEDURE AssembleCRCStr();
  (* Puts together a dateTimeCRC string from date/time variables *)
  (* Changes dateTimeCRC *)
  VAR inPoint : CARDINAL;                        (* position in CRC to load *)

  PROCEDURE DateTimeConv( VAR dateTime : CARDINAL);      (* in - date or time  *)
    (* Convert a 2-digit date or time variable into a string *)
    VAR tempStr      : ARRAY [0..dateTimeFieldWidth] OF CHAR;         
                                                 (* converted card *)
  BEGIN (* procedure DateTimeConv *)
    CardinalToStr( dateTime, dateTimeFieldWidth, tempStr );
    BlankToZero( tempStr, 1 );                     (* save leading blank *)
    (* Put the converted number in the CRC string *)
    OverWrite( tempStr, dateTimeCRCStr, inPoint );
    INC( inPoint, dateTimeFieldWidth );            (* bump up load position *)
  END DateTimeConv; (* procedure *)

BEGIN (* procedure AssembleCRCStr *)
  AssignStr( DefaultCRCString, dateTimeCRCStr );    (* initialize *)
  inPoint := DateTimePosInLine;            (* Starting position in buffer *)
  DateTimeConv( fyear );
  DateTimeConv( fmonth );
  DateTimeConv( fday );
  DateTimeConv( fhour );
  DateTimeConv( fmin );
  DateTimeConv( fsec );
END AssembleCRCStr; (* procedure *)

PROCEDURE DateTimeFromCRCLine() : BOOLEAN;
  (* Get the file date and time from the CRC line *)
  (* Used with "T" parameter to set file date and time after REGEN *)
  VAR dtIndex : CARDINAL;                        (* pos. in dateTimeCRCStr *)

  PROCEDURE ReadDateTime( VAR dateTime : CARDINAL ) : BOOLEAN;
    (* Convert string into CARDINAL for each date/time *)
  BEGIN (* procedure ReadDateTime *)
    IF StrToCardinal( dateTimeCRCStr, dtIndex, dateTime )  THEN
      INC( dtIndex, dateTimeFieldWidth );
      RETURN( TRUE );
    ELSE
      RETURN( FALSE );
    END; (* if StrToCardinal *)
  END ReadDateTime; (* procedure *)

BEGIN (* procedure DateTimeFromCRCLine *)
  dtIndex := DateTimePosInLine;
  IF ((ReadDateTime( fyear )) AND
      (ReadDateTime( fmonth )) AND
      (ReadDateTime( fday )) AND
      (ReadDateTime( fhour )) AND
      (ReadDateTime( fmin )) AND
      (ReadDateTime( fsec ))) THEN
    RETURN( TRUE );
  ELSE
    RETURN( FALSE );
  END; (* IF ReadDateTime *)
END DateTimeFromCRCLine; (* procedure *)

PROCEDURE FindCRCLine
          ( VAR whereintail  : CARDINAL    (* out - loc in tailbuf *)
          )                  : BOOLEAN;
  (* Search for CRC line in the file.  If not found, and operation is "W",
     then append a CRC string to the end of the file
     and reset file length, etc. *)
  (* Sets TailBuf and EndOfFile. *)
  (* Returns TRUE except if checking mode and no CRC found *)
  VAR i : CARDINAL;

  PROCEDURE ReadAndCheckTail;
    (* Read final chars of file into tail buffer,
       and search for CRC search string. *)
  BEGIN (* procedure ReadAndCheckTail *)
    (* Move to almost end of file: *)
    SetFilePtr( InFile, FromEnd, VAL(LONGINT, -BackNumChars) );
    (* Read last few characters into buffer to look for CRC *)
    PrintMessage( BlockRead( InFile, ADR( TailBuf ), BackNumChars ));
    whereintail := Pos( SearchCRCStr, TailBuf );
  END ReadAndCheckTail; (* procedure *)

  PROCEDURE AppendCRLF;
    VAR endStr : ARRAY [0..2] OF CHAR;   (* holds CRLF *)
    (* Append a CR, LF at end of the file - original w operation only *)
  BEGIN (* procedure AppendCRLF *)
    endStr[0] := CR;
    endStr[1] := LF;
    endStr[2] := 0C;
    (* Note that file is already positionned at the end *)
    PrintMessage(BlockWrite(InFile, ADR(endStr), 2));
  END AppendCRLF; (* procedure *)

BEGIN (* procedure FindCRCLine *)
  EndOfFile := FileLength( InFile );
  IF EndOfFile < VAL(LONGINT, BackNumChars) THEN
    Error( "*** M2CRC : file is too small to process." );
    RETURN( FALSE );
  END; (* if EndOfFile *)
  ReadAndCheckTail;
  IF ( whereintail > HIGH( TailBuf )) THEN
    (* No CRC string at end of file. If check mode, this is bad news indeed *)
    IF ((Operation[0] = "R") OR
        (Operation[0] = "T")) THEN
      Error( "*** M2CRC : CRC not found in file." );
      RETURN( FALSE );
    END; (* if Operation *)
    (* perform the string insertion at end of file *)
    SetFilePtr( InFile, FromEnd, L0 );
    (* Load file date and time into CRC line buffer *)
    AssembleCRCStr();         
    PrintMessage( BlockWrite( InFile, ADR(dateTimeCRCStr), CRCLineLen ));
    AppendCRLF;
    EndOfFile := FileLength( InFile );
    ReadAndCheckTail;
  ELSE (* Fill in dateTimeCRCStr - found a CRC *)
    IF Operation[0] = "W"  THEN
      AssembleCRCStr;
    ELSE  (* Operation "T" or "R" - don't re-create time, date *)
      (* Note - not really strings at this point - be careful *)
      FOR i := 0 TO HIGH( dateTimeCRCStr )-1  DO
        dateTimeCRCStr[ i ] := TailBuf[ i + whereintail ];
      END; (* for i *)
      dateTimeCRCStr[ CRCLineLen ] := 0C;
    END; (* if Operation *)
  END; (* if whereintail *)
  INC( whereintail, CRCPosInLine );
  (* save CRC location in file, since it needs to be overwritten in buffer *)
  (* for computation of CRC for comparison to proceed. *)
  locCRCinFile := EndOfFile - VAL(LONGINT, BackNumChars) 
                            + VAL(LONGINT, whereintail );
  RETURN( TRUE );
END FindCRCLine; (* procedure *)

PROCEDURE LoadFileIntoBuffer;
  (* Reads chunks of the file into the buffer. *)
BEGIN (* procedure LoadFileIntoBuffer *)
  SetFilePtr( InFile, FromStart, readFileOffset );       
  PrintMessage( BlockRead( InFile, PFileBuffer, sizeOfBlock ));
END LoadFileIntoBuffer; (* procedure *)

PROCEDURE SetCRC
          ( VAR buffer       : ARRAY OF CHAR;    (* in/out - buffer to chng *)
                offset       : CARDINAL;         (* in - offset in buffer *)
                CRCValue     : CARDINAL          (* in - value to set in buf *)
                );
  (* Convert the CRC to string and place string in buffer at specified *)
  (* offset. Note: Does not modify the file. *)
  (* Now CRC is guaranteed to be entirely within the buffer *)
  VAR
    CRCstr : ARRAY [0..CRCLen] OF CHAR;

BEGIN (* procedure SetCRC *)
  CardinalToStr( CRCValue, CRCLen, CRCstr );
  BlankToZero( CRCstr, 0 );                                (* form 00000 *)
  (* First, put CRC in the buffer with CRC, Date, and Time *)
  OverWrite( CRCstr, dateTimeCRCStr, CRCPosInLine );
  (* Now, replace the CRC in the buffer. *)
  IF Operation[0] = "W" THEN                     (* need new time/date *)
    OverWrite( dateTimeCRCStr, buffer, offset-CRCPosInLine );
  ELSE
    OverWrite( CRCstr, buffer, offset );
  END; (* if Operation *)
END SetCRC; (* procedure *)

PROCEDURE GenCRC;
  (* Generate the CRC value for the file *)
  VAR
    LocationCRC : CARDINAL;    (* location of CRC in TailBuf *)
    ThisCRC : CARDINAL;        (* CRC for the file after computation *)
    OldCRC : CARDINAL;         (* CRC read from file *)
BEGIN (* procedure GenCRC *)
  IF NOT DosAvail( BufSize ) THEN
    Error( "No memory available: 64K Bytes requested." );
  ELSE
    DosAlloc( PFileBuffer, BufSize );
    readFileOffset := L0;
    ThisCRC := 0;
    IF FindCRCLine( LocationCRC ) THEN
      (* loop through the file in chunks, subject to 64K limit *)
      WHILE readFileOffset < EndOfFile DO
        (* Establish the buffer size to use for the next read *)
        IF EndOfFile-readFileOffset > VAL(LONGINT, BufSize) THEN
          (* There is more than one large block in the file. *)
          IF (locCRCinFile - readFileOffset - VAL(LONGINT, CRCPosInLine))
              < VAL(LONGINT, BufSize) THEN
            (* and the CRC crosses the block boundary *)
            sizeOfBlock := MinBufSize;
          ELSE
            (* CRC is in some later block. *)
            sizeOfBlock := BufSize;
          END; (* if locCRCinFile *)
        ELSE
          (* what's left fits within one block. *)
          sizeOfBlock := VAL(CARDINAL, EndOfFile-readFileOffset);
        END; (* if endoffile *)
        LoadFileIntoBuffer; 
        (* check to see if any part of the CRC was found in current buffer *)
        IF locCRCinFile-readFileOffset < VAL(LONGINT, sizeOfBlock) THEN
          (* CRC is in this buffer. *)
          locCRCbuf := VAL(CARDINAL, locCRCinFile-readFileOffset);
          SetCRC( PFileBuffer^, locCRCbuf, 0 );
        END; (* if locCRCinFile *)
        (* CRC string must always be the same (0) when CRC is computed: *)
        ThisCRC := CalcCRCChain( ThisCRC, PFileBuffer, 
                                 sizeOfBlock );
        readFileOffset := readFileOffset + VAL(LONGINT, sizeOfBlock);
      END; (* while *)
      IF Operation[0]="W" THEN
        SetCRC( TailBuf, LocationCRC, ThisCRC );    
        (* now, write out to file *)
        SetFilePtr( InFile, FromEnd, VAL(LONGINT, -BackNumChars) );
        PrintMessage( BlockWrite( InFile, ADR( TailBuf ), BackNumChars ));

      ELSE  (* Operation is "R" or "T" *)
        (* Compare the two CRC values *)
        IF StrToCardinal( TailBuf, LocationCRC, OldCRC ) THEN
          IF (ThisCRC = OldCRC) THEN
            WriteEol( ErrorOutp, "M2CRC: CRC Compares OK." );
            IF Operation[0] = "T" THEN
              IF DateTimeFromCRCLine() THEN
                WriteEol( ErrorOutp, 
                "M2CRC: File date changed to match CRC line." );
              ELSE
                Error( "*** M2CRC - Invalid date on CRC line" );
              END; (* if DateTimeFromCRCLine *)
            END; (* if Operation *)
          ELSE
            Error( "**** M2CRC : CRC Mismatch - Corrupted File?");
          END; (* if ThisCRC *)
        ELSE
          Error( "**** M2CRC : Badly formed CRC.");
        END; (* if StrToCardinal *)
      END; (* if Operation *)
    END; (* if FindCRCLine *)
  END; (* if not DosAvail *)
END GenCRC; (* procedure *)

PROCEDURE ExecuteDosCommand;
  CONST
    NumFixedParms = 2;
  VAR
    commStr      : ARRAY [0..80] OF CHAR;
    parmStr,
    nextParm     : ARRAY [0..120] OF CHAR;
    parmNum      : CARDINAL;
    okDos        : BOOLEAN;
BEGIN (* procedure ExecuteDosCommand *)
  IF ParsedParam( NumFixedParms+1, commStr) THEN
    AssignStr(" ", parmStr);
    parmNum := NumFixedParms+2;
    WHILE ParsedParam( parmNum, nextParm) DO
      INC( parmNum);
      Append( parmStr, nextParm);
      Append( parmStr, " ");
    END ; (* while ParsedParm *)
    DosCommand( commStr, parmStr, okDos);
  END ; (* if ParsedParm *)
END ExecuteDosCommand; (* procedure *)

BEGIN (* module M2crc *) 
  (* code for the main program starts here *)
  AutoMemCheck( 0, 1);       (**** TESTING *)
  ErrorHappened := FALSE;
  SetErrorCode(1);           (* in case program aborts in middle somewhere. *)
  IF GetParams() THEN
    PrintMessage(OpenFile( InFile, FileToCheck ));
    GetFileDateAndTime( InFile, fmonth, fday, fyear, fhour, fmin, fsec );
    GenCRC;
    (* Restore the original Date and Time *)
    IF Operation[0] # "R" THEN
      (* If "T", this reset is the purpose. If "W", just keeping as it was. *)
      (* If "R", leave it alone. *)
      SetFileDateAndTime( InFile, fmonth, fday, fyear, fhour, fmin, fsec );
    END; (* if Operation *)
    PrintMessage(CloseHandle( InFile ));
  END; (* if GetParams *)
  IF ErrorHappened THEN
    ExecuteDosCommand;
  ELSE
    SetErrorCode(0);
  END; (* if ErrorHappened *)
END M2crc. (* module *)
(* CRC = 30170; 93 04 28 12 52 24 *)
