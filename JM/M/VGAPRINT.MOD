IMPLEMENTATION MODULE VGAPrint;
(*
Copyright (c) Delta Software, 1993-2004. All rights reserved.
System:     General utility
Last Edit:  January 27, 2004
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  VGA Printing module.

Revision History:
  March 30-31, 1993 - new; patterned after HercPrint, but more efficient,
    and without Toshiba implementation yet, and only one HP.
    Tested hp100,150,300, and epsonFx. Just using emulation for toshiba.
  April 2, 1993 - use DOS call 40, write handle, instead of 5, print.
    Only makes small speed improvmement.
  April 3, 1993 - instead of using horiz cursor to mark print screen
    location, use InvertPixelRows to pull the inverting curtain aside.
  April 8, 1993 - use 17C, not 7C, for GetPixelRow: print any differences.
  April 14, 1993 - fix typo on 4/8; use InversionColor
  May 12-13, 1993 - short-term fix for control-Z filter bug. (DOS limitation).
    (in proc PrintBytes).
  June 8-9, 1993 - Did not completely fix control-Z filter bug 5/93:
    Bug still exists if ^Z occurs on last byte of print line.
  February 25, 1995 - use new module PrintIO instead of calling dos directly.
  February 27, 1995 - check for control-break after Print Data
  February 27, 1995 - but don't clear control-break, so user can process too.
  March 12-20, 1997 - support Epson Esc/P printer control language.
	January 25, 2004 - comment out support for Epson Esc P (not included in
		initial XGA support in VGAGraphics. Not sure if I'll put it back in later.
	January 27, 2004 - change margins and orientation for HP printers to match
		XGA dimensions.
*)
FROM SYSTEM IMPORT BYTE, WORD, ADR, SIZE, ADDRESS,
  SETREG, CODE, GETREG, AX,BX,CX,DX,ES,DS,SI,DI;
(* JM *)
IMPORT VGAGraphics, Printers, PrintIO, Break2, LowLevel, PosUtils;
FROM Printers IMPORT PrinterType;

(*
  Current implementation for 800 x 600 pixel display image only.

   HP is set to print 100 dpi vert & horiz -> 8" x 6" image.

   Epson is   120 dpi horizontal -> 6.7"
              72 dpi vertical -> 8.3"
              8-pin printer requires 8 pixel rows at a time.

   Toshiba would be: (but not implemented):
              180 dpi horizontal -> 4.44"
              so almost double it; every 4th pixel not doubled - > 7.8".
              180 dpi vertical(doubled) -> 6.6"
              24-pin printer (doubled) requires 12 pixel rows at a time.
              *** Not implemented; see HercPrint.MOD for method. **
      instead uses IBM/Epson emulation, see Epson for specs.

    Epson Esc/P (for use on Japanese HP printers especially:
        landscape mode, 90 dpi vert & horiz -> 8.9" x 6.7" image
        (actually uses 180 dpi vertical, with rows doubled)
        This is a 24-pin mode, which is actually easier to implement
        in landscape than in portrait.
*)

CONST
  PrintHandle = 4;           (* standard DOS constant. *)
  MaxRowsPerBlock = 8; (* need 12 for 24-pin printers, w/doubled rows. *)
  EscapeChar = 33C;
  ReturnChar = 15C;
  LineFeed   = 12C;
  FormFeed   = 14C;
  InversionColor  = 10C; (* just change brightness to show print progress. *)

TYPE
  RowPrinterType = SET OF PrinterType;
  BlockPrinterType = SET OF PrinterType;
  PixelArray = VGAGraphics.PixelRow;

CONST
  RowPrinters = RowPrinterType{ hp300,hp150, hp100};
  BlockPrinters = BlockPrinterType{ epsonFX, toshiba, escP };

VAR
  rowsPerBlock : CARDINAL;


PROCEDURE PrintChar( c : CHAR);
BEGIN
  PrintIO.Char( c);
END PrintChar;


PROCEDURE EscapeCh;
  (* print escape character. *)
BEGIN
  PrintChar( EscapeChar);
END EscapeCh;


PROCEDURE CReturn;
  (* print CR character. *)
BEGIN
  PrintChar( ReturnChar);
END CReturn;


PROCEDURE CRFF;
BEGIN
  PrintChar( ReturnChar);
  PrintChar( FormFeed);
END CRFF;

PROCEDURE CRLF;
BEGIN
  PrintChar( ReturnChar);
  PrintChar( LineFeed);
END CRLF;


PROCEDURE Escape( s : ARRAY OF CHAR);
BEGIN
  EscapeCh;
  PrintIO.String( s);
END Escape;



PROCEDURE PrintWord( b : WORD);
BEGIN
  PrintChar( CHR(CARDINAL(b)));
END PrintWord;


PROCEDURE PrintBytes( VAR arr : ARRAY OF CHAR; nChars : CARDINAL);
  (* Send an array of chars (based on count) to the printer. *)
  (* 5/12/93: temporary fix. The problem is that when the character
     control-Z is sent to the printer, the rest of the line is ignored.
     So for now, this character, which is 1AH, i.e. 0001 1010, is replaced
     by 0001 1110, i.e. 1EH. This just adds one more pixel to a row that
     is already pretty dense in pixels, so is barely perceptible. Note that
     there are no character bitmaps which are affected by this change.
   *)
    VAR
      p : ADDRESS;
      count : CARDINAL;
BEGIN
  p := ADR(arr);
  SETREG( ES, p.SEGMENT);
  SETREG( DI, p.OFFSET);
  SETREG( CX, nChars );

  CODE( 0FCH);            (* CLD *)

  CODE( 0B0H, 019H);      (* loop: MOV AL, 19H *)
  CODE( 040H);            (* INC AX; this is to ensure Z flag is false *)
                                      (* It leaves AL = 1AH. *)
  (* REPNE SCASB sequence is:
     while CX # 0 do
       DEC CX; temp := AL - ES:DI; set flags; INC DI;
       if ZF then break because match found;
     end while;
     Flags are left according to the byte (string) comparison (if any).
     (If CX was zero, then ZF will still be false from INC.)
  *)
  CODE( 0F2H, 0AEH);      (* REPNE SCASB *)
  CODE( 075H, 006H);      (* JNZ  print *)

  CODE( 04FH);            (* DEC DI *)
  CODE( 0B0H, 01EH);      (* MOV AL,1E *)
  CODE( 0AAH);            (* STOSB *)

  CODE( 0EBH, 0F3H);      (* JMP loop *)

  PrintIO.Block(ADR(arr), nChars);
END PrintBytes;


PROCEDURE PrintScreen( printer : CARDINAL );
  (* Print the screen on the given printer. *)
  VAR
    curPrinter : Printers.PrinterType;           (* printer to use *)
    pixelArrays : ARRAY [0..MaxRowsPerBlock-1] OF PixelArray;
    source, dest : ARRAY [0..7] OF CHAR;

  PROCEDURE OpenPrinter;
    (* For block printers, must set rowsPerBlock, which must divide *)
    (* number of rows on screen, Ymax+1. *)

		PROCEDURE StartGraphics;
		BEGIN
		  Escape("*r0f1A");   (* print along logical page; start graphics at current position *)
		END StartGraphics;

  BEGIN (* procedure OpenPrinter *)
    PrintIO.Reset;
    CASE curPrinter OF
       hp100 : (* XGA image centered on landscape page. *)
			  Escape("E");				 (* print existing page, reset all  *)
				Escape("&l1O");      (* landscape orientation *)
				Escape("&l0E");      (* top margin 0 *)
				Escape("9");         (* left margin 0. *)
				Escape("*t100R");    (* resolution *)
        Escape("&a120h270V"); (* set upper left corner of graphic image *)
				StartGraphics;
    | hp150 :
				Escape("9");         (* left margin 0. *)
				CReturn;
				Escape("*t150R");   (* resolution *)
        Escape("&a480H"); (* set left edge of graphic  *)
				StartGraphics;
    | hp300 :
				Escape("9");         (* left margin 0. *)
				CReturn;
				Escape("*t300R");   (* resolution *)
        Escape("&a1700H"); (* set left edge of graphic  *)
				StartGraphics;

		(*************************************************************************
    | epsonFX :
        Escape("@");         (* reset printer. *)
        rowsPerBlock := 8;

    | toshiba :
        Escape("_");PrintWord(1);       (* IBM/Epson emulation *)
        rowsPerBlock := 8;

    | escP :
        Escape("@");
        Escape("l"); PrintChar(7c); (* left margin *)
        Escape("3"); PrintChar(30c);(* line spacing = 24/180"  *)
        CReturn;
		*************************************************************************)

    END; (* case curPrinter *)
  END OpenPrinter;


  PROCEDURE ClosePrinter;
  BEGIN
    CASE curPrinter OF
      hp100, hp150, hp300 :
        Escape("*rB");         (* leave graphics mode *)
        Escape("9");   (* reset left margin. *)
(*        CRFF;*)
			  Escape("E");	(* print page and reset all  *)

		(*************************************************************************
    | epsonFX :
        CRFF;
    | toshiba :
        CRFF;
        Escape("_");PrintWord(0);      (* reset to native mode. *)
    | escP :
        CRFF;
        Escape("@");
		*************************************************************************)

    END; (* case curPrinter *)
  END ClosePrinter;


  PROCEDURE StartGraphicsRow( width : CARDINAL);
    (* give graphics initialization character for "width" pixel columns *)
    CONST
      Zero = ORD('0');

    PROCEDURE Epson120Cmd( width : CARDINAL);
    END Epson120Cmd;

  BEGIN
    CASE curPrinter  OF
      hp100, hp150, hp300 :
        (* width is number of bytes used in row = pixels in row / 8. *)
        Escape("*b");
        PrintWord( (width DIV 100) + Zero);        (* can be long *)
				width := width MOD 100;                    (* look at the rest *)
        PrintWord( (width DIV 10) + Zero);
        PrintWord( (width MOD 10) + Zero);
        PrintChar("W");

		(*************************************************************************
    | epsonFX, toshiba :
        CReturn;
        Escape("J"); PrintChar(30C); (* line feed 8/72" *)
        (* width is number of bytes used in (block)row = pixels in row. *)
        Escape("L"); (* low speed double density graphics = 120 dpi. *)
        PrintWord( width MOD 256);
        PrintWord( width DIV 256);     (* n bytes in this line. *)
		*************************************************************************)

    END; (* case curPrinter *)
  END StartGraphicsRow;


  PROCEDURE NonNullWidth( VAR pixelArray : PixelArray) : CARDINAL;
    (* returns the number of bytes before final sequence of null bytes. *)
    (* Returns at least 1, to simplify printer output. *)
    VAR
      addr : ADDRESS;
      count : CARDINAL;
  BEGIN
    addr := ADR(pixelArray);
    SETREG( ES, addr.SEGMENT);
    SETREG( DI, addr.OFFSET + (SIZE(PixelArray) - 1));
    SETREG( CX, SIZE(PixelArray));
    SETREG( AX, 0);
    CODE( 0FDH);             (* STD *)
    CODE( 0F3H, 0AEH);       (* REPE SCASB *)
    GETREG(CX, count);
    RETURN count+1;
  END NonNullWidth;


	(***********************************************************************
  PROCEDURE Transpose8x8;
    (* For 8-pixel-row block printers: *)
    (* One col of eight lines (bytes) -> eight cols (bytes) of one pixel. *)
    VAR
      sad, dad : ADDRESS;
  BEGIN
    sad := ADR(source);
    dad := ADR(dest);
    SETREG( DS, sad.SEGMENT); (* same segment for sad, dad. (non-portbl)****)
    SETREG( DI, dad.OFFSET);
    SETREG( SI, sad.OFFSET);
    SETREG( BX, 80H);        (* high bit of BL set; will rotate right. *)

    (* clear destination: *)
    SETREG( AX, 0);
    SETREG( CX, 8);
    CODE( 0F3H,0AAH);       (* REP STOSB *)

    CODE( 083H,0EFH,008H); (* loop1: SUB DI,8   ; back to start of dest. *)
    CODE( 0ACH);           (* LODSB      ; get next source. increments SI*)
    CODE( 0B1H,008H);      (* MOV CL,8   ; set count for destination. *)

    CODE( 0D0H,0E0H);      (* loop2: SHL AL,1 *)
    CODE( 073H,002H);      (* JNC nextbit     *)
    CODE( 000H,01DH);      (* ADD [DI],BL *)
    CODE( 047H);           (* nextbit: INC DI *)
    CODE( 0E2H,0F7H);      (* LOOP loop2 *)

    CODE( 0D0H,0EBH);      (* SHR BL,1    ; new mask *)
    CODE( 075H,0EDH);      (* JNZ loop1   ; drop when source exhausted. *)
  END Transpose8x8;
	***********************************************************************)


  PROCEDURE PrintData;
    VAR
      col, pixelRow : CARDINAL;
      temp, charCount : CARDINAL;   (* last non-null byte in row *)
      relativeRow : CARDINAL;
      dumbool : BOOLEAN;

    PROCEDURE ReadPixelRow( rowNum : CARDINAL; VAR pixArr : PixelArray);
    BEGIN
      VGAGraphics.InvertPixelRows( rowNum, rowNum, InversionColor);
      VGAGraphics.GetPixelRow( rowNum, pixArr);
    END ReadPixelRow;


  BEGIN (* procedure PrintData *)
    VGAGraphics.InvertPixelRows( 0, VGAGraphics.Ymax, InversionColor);
    IF curPrinter IN RowPrinters THEN
      (* Simplest technique; just do a row of pixels at a time. *)
      FOR pixelRow := 0 TO VGAGraphics.Ymax DO
        ReadPixelRow( pixelRow, pixelArrays[0]);
        charCount := NonNullWidth( pixelArrays[0]);
        StartGraphicsRow( charCount );
        PrintBytes( pixelArrays[0], charCount );
      END; (* for pixelRow *)

    ELSE

			(***********************************************************************
      (**** only implemented for 8-pin printer graphics. *)
      pixelRow := 0;
      WHILE pixelRow < VGAGraphics.Ymax DO
        (* Read screen data for one printhead pass. *)
        charCount := 1;
        FOR relativeRow := 0 TO rowsPerBlock-1 DO
          ReadPixelRow( pixelRow+relativeRow, pixelArrays[relativeRow]);
          temp := NonNullWidth( pixelArrays[relativeRow]);
          IF charCount < temp THEN
            charCount := temp;
          END; (* if charCount *)
        END; (* for relativeRow *)
        INC(pixelRow, rowsPerBlock);

        StartGraphicsRow( charCount * rowsPerBlock );
        FOR col := 0 TO charCount-1 DO
          FOR relativeRow := 0 TO rowsPerBlock-1 DO
            source[relativeRow] := pixelArrays[relativeRow, col];
          END; (* for relativeRow *)
          Transpose8x8;
          PrintBytes( dest, 8);
        END; (* for col *)

      END; (* while pixelRow *)
			***********************************************************************)

    END; (* if curPrinter *)
  END PrintData;

	(************************************************************
  PROCEDURE PrintLandscape;
    VAR
      byteCol1, byteCol2 : VGAGraphics.ByteCol;
      lookup : ARRAY [0c..377c] OF BITSET;
      col : VGAGraphics.Col0Num;
      handle, xcurs : CARDINAL;
      handleOK : BOOLEAN;

    PROCEDURE InitLookup;
      (* build lookup table to reverse and double the bits of a char.
         except the low nibble should map to the low byte, and high to high.
        *)
      VAR
        c : CHAR;
        bt, br : CARDINAL;
        result : BITSET;
      invertRow : CARDINAL;
    BEGIN (* procedure InitLookup *)
      FOR c := 0c TO 377c DO
        result := BITSET{};
        FOR bt := 0 TO 7 DO
          IF bt IN BITSET(ORD(c)) THEN
            br := (23 - 2*bt) MOD 16;
            (* 0->7 ... 3->1; 4->15 ... 7->9 *)
            INCL(result, br);
            INCL(result, br-1);
          END; (* if *)
        END; (* for *)
        lookup[c] := result;
      END; (* for *)
    END InitLookup;

    PROCEDURE PrintRow
              ( VAR hiBytes, loBytes : VGAGraphics.ByteCol;
                firstHalf : BOOLEAN);
      VAR
        row : VGAGraphics.Ycoord;
        printBuf :
          RECORD
            CASE CARDINAL OF
              0 : first3chars : ARRAY [0..2] OF CHAR; |
              1 : dumchar : CHAR; last3chars : ARRAY [0..2] OF CHAR; |
              2 : hiBits, loBits  : BITSET;
            END; (* case *)
          END;
    BEGIN
      Escape("*&");   (* mode 38 = 24-pin 90 x 180 dpi *)
      PrintChar( CHR(VGAGraphics.YPix MOD 256));  (* col cnt= vga pix rows) *)
      PrintChar( CHR(VGAGraphics.YPix DIV 256));
      FOR row := MIN(VGAGraphics.Ycoord) TO MAX(VGAGraphics.Ycoord) DO
        printBuf.hiBits := lookup[hiBytes[row]];
        printBuf.loBits := lookup[loBytes[row]];
        IF firstHalf THEN
          PrintBytes( printBuf.first3chars, 3);
        ELSE
          PrintBytes( printBuf.last3chars, 3);
        END; (* if *)
      END; (* for *)
      CRLF;
    END PrintRow;

    PROCEDURE MoveCursor;
      (* if we move it too often, it becomes invisible! *)
    BEGIN
      IF handleOK THEN
        VGAGraphics.DrawCursor( handle, xcurs, xcurs, 0, VGAGraphics.Ymax,
                                InversionColor);
        DEC(xcurs, VGAGraphics.BitsPerByte * 3);
      END; (* if *)
    END MoveCursor;

  BEGIN (* procedure PrintLandscape *)
    InitLookup;
    xcurs := VGAGraphics.Xmax-4;
    handleOK := VGAGraphics.NewCursorHandle( handle);
    FOR col := MAX(VGAGraphics.Col0Num) TO MIN(VGAGraphics.Col0Num)+2 BY -3 DO
      VGAGraphics.GetByteCol( col, byteCol1);
      VGAGraphics.GetByteCol( col-1, byteCol2);
      PrintRow( byteCol1, byteCol2, TRUE); (* 1.5 bytes/row (col1 and top of col2) *)
      VGAGraphics.GetByteCol( col-2, byteCol1);
      MoveCursor;
      PrintRow( byteCol2, byteCol1, FALSE); (* 1.5 bytes/row (bot of col2 & col3*)
    END; (* for *)
    IF handleOK THEN
      VGAGraphics.ReleaseCursorHandle( handle);
    END; (* if *)
    (* Final byte column **** this is specific to 800 pixel screen width
        because 800/8 mod 3 = 1 so there is 1 column remaining. *)
    VGAGraphics.GetByteCol( MIN(VGAGraphics.Col0Num), byteCol1);
    LowLevel.FillWord( ADR(byteCol2), SIZE(byteCol2) DIV 2, 0);
    PrintRow( byteCol1, byteCol2, TRUE);
  END PrintLandscape;
		********************************************************************)


BEGIN (* procedure PrintScreen *)
  Printers.GetPrinter( printer, curPrinter );
  OpenPrinter;
  IF curPrinter = escP THEN
(*    PrintLandscape;*)
  ELSE
    PrintData;
  END; (* if *)
  IF Break2.BreakHasHappened THEN
    PrintIO.Reset;
    ClosePrinter;
    Break2.BreakHasHappened := TRUE;   (* leave on for user to detect. *)
  ELSE
    ClosePrinter;
  END;
END PrintScreen;


END VGAPrint. (* implementation module *)
(* CRC = 56147;104 01 27 17 08 54 *)