IMPLEMENTATION MODULE SmartScreen;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
  10 Jul 87:  At suggestion of Seth Pratt, changed SetCursorHeight
              so that it sets the cursor to its maximum size if
              the height requested is too big for the display;
              used to turn the cursor off in that case.
  28 Sep 87:  Incorporated Bill Ingles' modification of
              ScreenMode; removes safety check that prevented
              setting of modes above BW640. Allows setting of
              EGA's extended graphics modes.
  13 Nov 87:  Added AdrWriteAt for efficient writing of strings
              known only by address and size.
  12 Jan 88:  Moved WriteDMANoSnow to LowLevel.
   1 Feb 88:  Inserted code to inspect BIOS location for true
              MaxRow.
  January 22, 1991 - mbc.  Remove support for ANSI and ROM videomodes
      To save code space - ANSIWriteStr and SetANSIAttrib eliminated
  November 21, 1992 - remove all Mirror-related code. in in AdrWriteAt,
    requires a bit of work. Also replace code inadvertently omitted
    by mbc 1/91.
    Remove refs to NominalCol/Row and VideoMethod. (never used).
  December 14, 1994 - eliminate text attributes (except for TextAttrByte
    and the procs that set/use it; this holds color info).
  February 15, 1995 - when turn cursor off, also move it off screen
    (it doesn't actually always disappear). This is experimental; not
    sure if anyone actually needs it left where it was.
*)

IMPORT ErrorManager;
IMPORT LowLevel;
IMPORT M2Strings;
IMPORT Numbers;
IMPORT SYSTEM;

  CONST
    GrafBdAddr = 0B800H;
    (*segment address OF color/graphics memory*)
    MonoBdAddr = 0B000H;
    (*segment address OF memory on mono board*)
    blink = 16;
  VAR
    TextAttrByte: CHAR;      (** Do not delete; used in color also. *)


  PROCEDURE EndCol(): CARDINAL;
    BEGIN
      (*We assume that, if the VideoMethod isn't ANSI, the
        machine is IBM compatible enough to let us look
        directly at the relevant BIOS location.*)
      MaxCol := ORD(LowLevel.PeekByte( 0, 044AH));
      RETURN MaxCol;
    END EndCol;


  PROCEDURE EndRow(): CARDINAL;
    BEGIN
      (*We assume that, if the VideoMethod isn't ANSI, the
        machine is IBM compatible enough to let us look
        directly at the relevant BIOS location.*)
      ScreenModeNow := RealVideoMode();
      RETURN MaxRow;
    END EndRow;


  PROCEDURE LocalGotoXY( column, row : CARDINAL);
    (* 0-based, not range-checked. *)
    VAR
      rgstr : LowLevel.regpack;
  BEGIN
    WITH rgstr DO
      a.h := 2C;
        (*set-cursor-position function*)
      b.h := 0C;
        (*specifies display page*)
      d.h := CHR(row);
      d.l := CHR(column);
      LowLevel.VideoInterrupt( rgstr);
    END;
  END LocalGotoXY;




  PROCEDURE GotoXY(column, row : CARDINAL);
    (*puts cursor at column X, row Y *)
    BEGIN
      IF row>MaxRow THEN
        row := MaxRow - 1;
      ELSIF row>0 THEN
        DEC(row);
      END;
      IF column>MaxCol THEN
        column := MaxCol - 1;
      ELSIF column>0 THEN
        DEC(column);
      END;
      LocalGotoXY( column, row);
    END GotoXY;


  PROCEDURE MakeAttrByte();
    BEGIN
      TextAttrByte := CHR(ORD(ForeGround) + ORD(BackGround)*16);
    END MakeAttrByte;



  PROCEDURE TextColor(fg, bg : Colors);
    BEGIN
      ForeGround := fg;
      BackGround := bg;
      MakeAttrByte();
    END TextColor;

  PROCEDURE ReverseColors();
    (* Switches fore and back ground colors, like reverse video *)
    VAR
      SwitchColor : Colors;
    BEGIN
      SwitchColor := ForeGround;
      ForeGround := BackGround;
      BackGround := SwitchColor;
      MakeAttrByte();
    END ReverseColors;

  PROCEDURE SetAttribOrColor(forec, backc: Colors);
    BEGIN
      IF (forec<>ForeGround) OR (backc<>BackGround) THEN
        TextColor( forec, backc);
      END;
    END SetAttribOrColor;


  PROCEDURE ScreenMode(TheMode : ScreenModeType);
    VAR
      rgstr : LowLevel.regpack;
      UsingColor : BOOLEAN;
    BEGIN
      IF TheMode#ScreenModeNow THEN
          (*At suggestion of Bill Ingles, removed this test
            28 Sep 87 to allow setting of EGA modes.*)
        rgstr.a.h := 0C;
        rgstr.a.l := CHR(ORD(TheMode));
        LowLevel.VideoInterrupt( rgstr);
        ScreenModeNow := TheMode;
        UsingColor := NOT 
          ( (TheMode = BW40x25) OR 
            (TheMode = BW80x25) OR 
            (TheMode = BW320)   OR
            (TheMode = BW640)   OR
            (TheMode = Mono)    OR 
            (TheMode = EGAMono)
          );
        IF NOT UsingColor THEN
          ErrorManager.WARN('Monochrome screen mode is not permitted');
        END;
      END;
    END ScreenMode;


  PROCEDURE RealVideoMode() : ScreenModeType;
    VAR
      rgstr : LowLevel.regpack;
      answer : ScreenModeType;
    BEGIN
      WITH rgstr DO
        (*Learned this technique for finding number of rows on
          the screen from Charles Petzold's article in the 16 Sep 86
          PC Magazine.*)
        d.l := CHR(24);
          (*We default d.l to the 24th row.*)
        b.h := 0C;
        a.x := 1130H;
        LowLevel.VideoInterrupt( rgstr);
        INC(d.l);
          (*Adjust to Repertoire's system of numbering from 1
            instead of 0.*)
        MaxRow := ORD(d.l);
        a.h := 17C;
          (*function that reads current video mode*)
        LowLevel.VideoInterrupt( rgstr);
          (*performs an Interrupt 10H *)
        IF ORD(a.l) <= 16 THEN
          answer := ScreenModeType(a.l);
        ELSE
          ErrorManager.WARN('Unrecognized Screen Mode');
        END;
        MaxCol := ORD(a.h);
        RETURN (answer);
      END;
    END RealVideoMode;


  PROCEDURE WriteAt(ColNum, RowNum : CARDINAL; TheStr : ARRAY OF CHAR);
    BEGIN
      AdrWriteAt( ColNum, RowNum, SYSTEM.ADR(TheStr), M2Strings.Length(TheStr) );
    END WriteAt;


  PROCEDURE AdrWriteAt(ColNum, RowNum  : CARDINAL;
                      TheAdr           : SYSTEM.ADDRESS;
                      TheSize          : CARDINAL );
      (* jdm rewrote November 21, 1992, without Mirror  *)
    VAR
      cnt : CARDINAL;
      ScrnPtr, StrPtr : LowLevel.Address8086;
      SourcAddr : SYSTEM.ADDRESS;
    BEGIN
      IF TheSize = 0 THEN
        RETURN;
      END;
      ColNum := Numbers.Between( 1, ColNum, MaxCol );
      RowNum := Numbers.Between( 1, RowNum, MaxRow );
      TheSize := Numbers.Min( TheSize, (MaxCol - ColNum) + 1 );

      ScrnPtr.seg := VidPtr.seg;
      ScrnPtr.off := 2 * (ColNum-1+(RowNum-1)*MaxCol);
      SourcAddr := ScrnPtr.a;
      LowLevel.Fill( SourcAddr, 2 * TheSize, TextAttrByte);
        (* fill buffer with attribute character *)
      StrPtr.a := TheAdr;
      FOR cnt := 1 TO TheSize DO
          (* write the string characters to the video buffer *)
        ScrnPtr.b^ := StrPtr.b^;
        INC( ScrnPtr.off, 2 );
        INC( StrPtr.off, 1 );
      END;
    END AdrWriteAt;


  PROCEDURE SetCursorHeight(lines : CARDINAL);
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      WITH rgstr DO
        a.h := 1C;
          (*set-cursor-type function*)
        IF ScreenModeNow = Mono THEN
          c.l := 15C;
            (*monochrome bd's cursor has 13 lines, maximum*)
        ELSE
          c.l := 7C;
            (*color bd's has 7*)
        END;
        IF lines=0 THEN
          LocalGotoXY( 0, MaxRow);         (* just past visible row. *)
          c.h := 40C;
            (*turns off cursor*)
        ELSIF ((lines>7) AND (ScreenModeNow # Mono)) OR
              ((lines>13) AND (ScreenModeNow = Mono)) THEN
          c.h := 00C;
            (* Changed from CHR(lines) 10 July 87 at suggestion
               of Seth Pratt; sets cursor to maximum legal
               size if lines is too big. *)
        ELSE
          c.h := CHR(ORD(c.l)-lines+1);
        END;
      END;
      LowLevel.VideoInterrupt( rgstr);
    END SetCursorHeight;




  PROCEDURE ClearPart(col1, row1, col2, row2 : CARDINAL);
    (* streamlined (DMA/ROM only; without Mirror.)  jdm November 21, 1992  *)
    VAR
      rgstr : LowLevel.regpack;
    BEGIN
      row2 := Numbers.Min( row2, MaxRow );
      col2 := Numbers.Min( col2, MaxCol );
      col1 := Numbers.Between( 1, col1, col2 );
      row1 := Numbers.Between( 1, row1, row2 );
      (* width of window to clear *)
      WITH rgstr DO
        a.h := 6C;  (* scroll active page up function *)
        a.l := 0C;  (* means blank entire window *)
        c.h := CHR(row1-1);
        c.l := CHR(col1-1);
        d.h := CHR(row2-1);
        d.l := CHR(col2-1);
        b.h := TextAttrByte;
      END;
      LowLevel.VideoInterrupt( rgstr);
    END ClearPart;


  PROCEDURE ClearScreen();
  (*Clears the screen and sends the cursor to the top left corner.*)
    BEGIN
      ClearPart(1, 1, MaxCol, MaxRow);
    END ClearScreen;

  PROCEDURE SetVideoVars();
    BEGIN
      ScreenModeNow := RealVideoMode();
      IF ScreenModeNow = Mono THEN
        VidPtr.seg := MonoBdAddr;
      ELSE
        VidPtr.seg := GrafBdAddr;
      END;
      VidPtr.off := 0;
      MoveDMA := LowLevel.Move;
    END SetVideoVars;



  BEGIN
    (*Module SmartScreen*)
    ForeGround := lightgrey;
    BackGround := black;
    MakeAttrByte();
    SetVideoVars();
  END SmartScreen.
(* CRC = 48139; 95 02 15 21 08 36 *)
