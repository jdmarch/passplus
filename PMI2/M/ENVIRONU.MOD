IMPLEMENTATION MODULE EnvironUtils;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *

    December 1, 1992 - jdm - Use new PosUtils.EqualVal where needed.
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
  January 28, 1995 - jdm - change GetDate and GetTime to return only
    numeric, not string results. Add GetDateTimeStr which returns
    an ISO date and time string with an optional weekday.
    Note: uses Logitech module TimeDate for ISO formatting.
  May 9, 1996 - work around an OS2 bug that corrupts the PSP,
    hence the 7th char in the program params. Make a local copy
    of the command line.
  November 12, 2002 - until Win2K, the first char of the param string
    was a blank. Under Win2K, that's not true. Check before deleting.
 *)

IMPORT TimeDate;             (**** Logitech specific: JDM 1/95 *)

FROM ErrorManager IMPORT WARN;
FROM LowLevel IMPORT Address8086, Move, msdos, PeekByte, PeekWord, regpack,
      ScanEQ;
FROM M2Strings IMPORT CompareStr, Copy, Delete, Length, Pos, Insert, Assign;
FROM PosUtils IMPORT PatternScan, Positn, Present, EqualVal;
FROM StrEdit IMPORT Append, AssignStr, CAPstr, CrunchBlanks, SetLength;
FROM SYSTEM IMPORT ADR;
FROM VStorage IMPORT DosAvail;
IMPORT StrEdit;

VAR
  InRTD: BOOLEAN;
  commandLine : ARRAY [0..127] OF CHAR; (**** JDM workaround May 9, 1996 *)

  PROCEDURE CutFirstParam(VAR TheStr : ARRAY OF CHAR);
  (* use when running under Logitech's run-time debugger *)
    VAR
      spot : CARDINAL;
    BEGIN
      CrunchBlanks(TheStr);
      spot := Pos(' ',TheStr);
      IF spot<=HIGH(TheStr) THEN
        Delete(TheStr, 0, spot+1);
      ELSE
        SetLength(TheStr, 0);
      END;
    END CutFirstParam;


  PROCEDURE GetProgParams1(VAR ParamStr : ARRAY OF CHAR);
    VAR
      StrAdr : Address8086;
      StrPtr : POINTER TO ARRAY [0..127] OF CHAR;
      leng : CARDINAL;
  BEGIN
      StrAdr.seg := GetPSP();
      StrAdr.off := 80H;
      StrPtr := StrAdr.a;
      Assign(StrPtr^, ParamStr);
      leng := ORD(ParamStr[0]);
      IF leng>0 THEN
        Delete(ParamStr, 0, 1);  (* JDM 11/2002 *)
        SetLength(ParamStr, leng); (* JDM 11/2002 *)
        StrEdit.CutLeadingChars(" ", ParamStr);  (* JDM 11/2002 *)
        IF InRTD THEN
          CutFirstParam( ParamStr);
        END;
      ELSE
        SetLength(ParamStr, 0);
      END;
  END GetProgParams1;


  PROCEDURE GetProgParams(VAR ParamStr : ARRAY OF CHAR);
    BEGIN
      Assign( commandLine, ParamStr);
    END GetProgParams;


  PROCEDURE ParsedParam( ParamNum: CARDINAL; VAR Result: ARRAY
      OF CHAR ): BOOLEAN;
    VAR
      ParamCnt, BlankSpot1, BlankSpot2: CARDINAL;
      FullLine: ARRAY [0..255] OF CHAR;
    BEGIN
      GetProgParams( FullLine );
      CrunchBlanks( FullLine );
      Append( FullLine, ' ' );
      IF Length( FullLine ) > 1 THEN
        IF (ParamNum = 0) THEN
          WARN('Zero passed to ParsedParam');
        END;
        ParamCnt := 0;
        BlankSpot1 := 0;
        BlankSpot2 := 0;
        WHILE (ParamCnt < ParamNum) AND
        (BlankSpot2 <= HIGH(FullLine) ) DO
          BlankSpot2 := Positn( ' ', FullLine, BlankSpot2 );
          INC( ParamCnt );
          IF ParamCnt < ParamNum THEN
            BlankSpot1 := BlankSpot2;
            INC( BlankSpot2 );
          END;
        END;
        IF BlankSpot2 > HIGH(FullLine) THEN
          RETURN(FALSE);
        ELSE
          IF BlankSpot1 # 0 THEN
            INC(BlankSpot1);
          END;
          Copy( FullLine, BlankSpot1,
            BlankSpot2 - BlankSpot1, Result );
          RETURN(TRUE);
        END;
      ELSE
        RETURN(FALSE);
      END;
    END ParsedParam;


  PROCEDURE GetDosVersion(VAR major, minor : CARDINAL);
    VAR
      rgstr : regpack;
    BEGIN
      rgstr.a.h := 60C;
      msdos( rgstr);
      major := ORD(rgstr.a.l);
      minor := ORD(rgstr.a.h);
      IF major=0 THEN
        major := 1;
        minor := 0;
      END;
    END GetDosVersion;

(*$IFDEF LogitechVersion

You can use the following versions of GetPSP if you're not
worried about making your object modules useable outside your
compiler's RTS.

  PROCEDURE GetPSP() : CARDINAL;
    VAR
      variant: Address8086;
    BEGIN
      variant.a := RTSMain.PSPAddress;
      RETURN variant.seg;
    END GetPSP;
  $ENDIF*)

(*$IFDEF StonyBrookVersion
  PROCEDURE GetPSP() : CARDINAL;
    BEGIN
      RETURN PSP.SEGMENT;
    END GetPSP;
  $ENDIF*)

  PROCEDURE GetPSP() : CARDINAL;
    VAR
      rgstr : regpack;
      DosVersion, Subvers, PSPseg : CARDINAL;
    BEGIN
      GetDosVersion(DosVersion, Subvers);
      IF DosVersion >= 3 THEN
        rgstr.a.h := 142C;
        msdos( rgstr);
        RETURN (rgstr.b.x);
      ELSE
        WARN("Program requires DOS 3.0 or higher");
      END;
    END GetPSP;


  PROCEDURE EnvironmentSeg(): CARDINAL;
    BEGIN
      RETURN PeekWord( GetPSP(), 2CH );
    END EnvironmentSeg;


(*$IFDEF StonyBrookVersion
  PROCEDURE ReadEnvironment(name : ARRAY OF CHAR; VAR parameter :
      ARRAY OF CHAR);
    BEGIN
      IF NOT GetSymbol(name, parameter) THEN
        SetLength(parameter, 0);
      END;
    END ReadEnvironment;
  $ELSE*)

  PROCEDURE ReadEnvironment(name : ARRAY OF CHAR; VAR parameter :
      ARRAY OF CHAR);
    VAR
      bufch : CHAR;
      tmpcopy : ARRAY [0..255] OF CHAR;
        (*expanded from [0..80] on 11 Nov 86*)
      found : BOOLEAN;
      EnvSeg, EnvNdx, cnt, EqSpot : CARDINAL;
    BEGIN
      EnvSeg := EnvironmentSeg();
      (*Get segment address of the environment from PSP.*)
      found := FALSE;
      SetLength(parameter, 0);
      EnvNdx := Length(name);
      CAPstr( name );
      EnvNdx := 0;
      REPEAT
        SetLength(tmpcopy, 0);
        bufch := PeekByte(EnvSeg,EnvNdx);
        WHILE bufch<>0C DO
          bufch := CAP(bufch);
          Append(tmpcopy, bufch);
          INC(EnvNdx);
          bufch := PeekByte(EnvSeg,EnvNdx);
        END;
        IF Pos(name,tmpcopy)=0 THEN
          EqSpot := Pos('=',tmpcopy);
          IF (EqSpot<HIGH(tmpcopy)) AND (EqSpot <= (Length(name)+1)) THEN
            (* Added second condition 26 Oct 88 to prevent
               ReadEnvironment from returning the value for, say,
               M2OBJLIB when what you wanted was the value for M2OBJ. *)
            Copy(tmpcopy, EqSpot+1, Length(tmpcopy)-1-EqSpot, parameter);
            found := TRUE;
          END;
        END;
        INC(EnvNdx);
        IF PeekByte(EnvSeg,EnvNdx)=0C THEN
          found := TRUE;
        END;
      UNTIL found;
      WHILE Pos(' ',parameter)=0 DO
        Delete(parameter, 0, 1);
      END;
    END ReadEnvironment;


  PROCEDURE GetExeName( VAR ExeName: ARRAY OF CHAR );
    (*Assumes that the directory and exe name is stored just
      after the environment variables in the environment segment.
      This is apparently an undocumented feature of DOS, so we
      don't advise relying on it too heavily.*)
    VAR
      distance: CARDINAL;
      TmpAdr: Address8086;
      DoubleNull: ARRAY [0..1] OF CHAR;
    BEGIN
      DoubleNull[0] := 0C;
      DoubleNull[1] := 0C;
      TmpAdr.seg := EnvironmentSeg();
      TmpAdr.off := 0;
      distance := PatternScan( ADR(DoubleNull), 2, TmpAdr.a, 32767 );
      INC( TmpAdr.off, distance + 2 );
      distance := ScanEQ( 256, 0C, TmpAdr.a );
        (*Skip whatever it is that comes immediately after the
          environment variables.*)
      INC( TmpAdr.off, distance + 1 );
      distance := ScanEQ( 256, 0C, TmpAdr.a );
      IF distance < 256 THEN
        Move( TmpAdr.a, ADR(ExeName), distance );
        SetLength( ExeName, distance );
      ELSE
        ExeName[0] := 0C;
      END;
    END GetExeName;


  PROCEDURE DosDate( VAR month, day, year, dayOfWeek : CARDINAL);
    VAR
      rgstr : regpack;
  BEGIN
    WITH rgstr DO
      a.h := CHR(2AH);     (*DOS "get date" function number*)
      msdos( rgstr);
      month := ORD(d.h);
      day := ORD(d.l);
      year := c.x;
      dayOfWeek := ORD(a.l);
    END;
  END DosDate;


  PROCEDURE GetDate(VAR month, day, year : CARDINAL);
    VAR
      dayOfWeek : CARDINAL;
  BEGIN
    DosDate(month, day, year, dayOfWeek);
  END GetDate;


  PROCEDURE GetDateTimeStr( weekday : BOOLEAN; VAR dateTimeStr : ARRAY OF CHAR);
    VAR
      month, day, year, dayOfWeek : CARDINAL;
      timeDate : TimeDate.Time;
      dayStr   : ARRAY [0..10] OF CHAR;
  BEGIN
    DosDate( month, day, year, dayOfWeek);
    TimeDate.GetTime( timeDate);
    IF timeDate.day MOD 32 # day THEN
      (* midnight struck between the previous two calls! *)
      dayOfWeek := (dayOfWeek + 1) MOD 7;
    END;
    TimeDate.TimeToString( timeDate, dateTimeStr);
    IF weekday THEN
      CASE dayOfWeek OF
          0 : AssignStr('Sun',     dayStr);
        | 1 : AssignStr('Mon',     dayStr);
        | 2 : AssignStr('Tues',    dayStr);
        | 3 : AssignStr('Wednes',  dayStr);
        | 4 : AssignStr('Thurs',   dayStr);
        | 5 : AssignStr('Fri',     dayStr);
        | 6 : AssignStr('Satur',   dayStr);
      END;
      Append( dayStr, "day ");
      Insert( dayStr, dateTimeStr, 0);
    END; (* if weekday *)
  END GetDateTimeStr;


(***
  PROCEDURE SetDate(month, day, year : CARDINAL): BOOLEAN;
    VAR
      rgstr : regpack;
    BEGIN
      WITH rgstr DO
        a.h := 53C;
          (*Set date function number*)
        IF year<1900 THEN
          year := year+1900;
        END;
        IF (year>=1980) AND (year<=2099) THEN
          c.x := year;
        ELSE
          RETURN FALSE;
        END;
        IF month IN {1..12} THEN
          d.h := CHR(month);
        ELSE
          RETURN FALSE;
        END;
        IF (day>=1) AND (day<=31) THEN
          d.l := CHR(day);
        ELSE
          RETURN FALSE;
        END;
        msdos( rgstr);
        RETURN TRUE;
      END;
    END SetDate;
***)

  PROCEDURE GetTime(VAR hours, minutes, seconds, hundredths : CARDINAL);
    VAR
      rgstr : regpack;
    BEGIN
      WITH rgstr DO
        a.h := CHR(2CH);
        msdos( rgstr);
        hours := ORD(c.h);
        minutes := ORD(c.l);
        seconds := ORD(d.h);
        hundredths := ORD(d.l);
      END;
    END GetTime;

(***
  PROCEDURE SetTime(hours, minutes, seconds, hundredths : CARDINAL);
    VAR
      rgstr : regpack;
    BEGIN
      WITH rgstr DO
        a.h := CHR(2DH);
        c.h := CHR(hours);
        c.l := CHR(minutes);
        d.h := CHR(seconds);
        d.l := CHR(hundredths);
      END;
      msdos( rgstr);
    END SetTime;
***)

  PROCEDURE MemAvail(within: CARDINAL) : CARDINAL;
    VAR
      lasttry, lowtry, try : CARDINAL;
    BEGIN
      lasttry := 65535;
      try := 65535;
      lowtry := 0;
      LOOP
        WHILE (NOT DosAvail(try)) AND (try>16) DO
          lasttry := try;
          try := lowtry + (try-lowtry) DIV 2;
        END;
        IF ((lasttry-try) > within) AND (try>16) THEN
          lowtry := try;
          try := try + (lasttry-try) DIV 2;
        ELSE
          EXIT;
        END;
      END;
      IF try<=16 THEN
        RETURN 0;
      ELSE
        RETURN try;
      END;
    END MemAvail;

  PROCEDURE ProgNameIsRtd(): BOOLEAN;
    (*Makes it easier to debug programs that use the DOS command
      line under Logitech's Run Time Debugger.*)
    VAR
      ProgName : ARRAY [0..79] OF CHAR;
    BEGIN
      GetExeName( ProgName );
      IF Present( 'RTD.EXE', ProgName ) THEN
        RETURN TRUE;
      END;
      RETURN FALSE;
    END ProgNameIsRtd;

VAR
  value: ARRAY [0..15] OF CHAR;

BEGIN
  InRTD := FALSE;
  ReadEnvironment( 'RTD', value );
  IF EqualVal(value, 'Y') OR ProgNameIsRtd() THEN
    InRTD := TRUE;
  END;
  GetProgParams1( commandLine);        (**** JDM May 9, 1996 workaround *)
END EnvironUtils.
(* CRC = 59267;102 11 12 16 40 58 *)
