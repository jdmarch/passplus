IMPLEMENTATION MODULE VGAGraphics;
(*
Copyright (c) Delta Software, 1993-2005. All rights reserved.
System:     System Enhancements Library
Last Edit:  October 23, 2005
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  XGA 1024 x 768 x 256 color graphics primitives.
	This mode is supported by most (all?) graphics cards, and by Windows.

		**** HorizBytes is no longer a valid surrogate for ScreenWidthChars ***
		*** this will require immediate changes in most (all?) client modules.

Revision History:
	November 7-14, 2003 - begin rewrite of original 800x600x16 VGAGraphics.
	Nov 7 - 12 - establish feasibility - approx 20 hours
 			(issues: Virtual PC debugging setup; M2 order of module initialization;
				check VESA BIOS info calls; install new video driver
	Nov 13 - 2 hours  (tidy ClearPixelRows)
	Nov 14 - 5 hours (ClearRectangle)
 	November 15, 2003 - 5 hours
 	November 16, 2003 - 4 hours
 	November 17, 2003 - 7 hours on DrawLine assembler.
 	November 18, 2003 - 6 hours, DrawLine assembler Xn and Xp are working.
 	December 7, 2003 - inspection 1 hr
 	December 19, 2003 - re-read, fix buglet (add +1 to xcount) - 1.5 hrs
 	December 20, 2003 - 2.5 hours reading, a few cleanups.
 	December 21, 2003 - 2 hrs, start YpLine assembler.
 	January 14, 2004 -  2 hrs, finished draft of Yp/Yn assem. READY TO TEST.
 	January 15, 2004 - c 5 hrs, hunting bug in Yp assembler.
 	January 16, 2004 - 6 hours, finding and fixing bug in Y_List assembler.
 	January 17, 2004 - 4 hours, streamlining assembler Setup procedure,
 		 so it no longer resembles Ferraro (much easier to understand now).
 	  Also remove unnecessary bank switching.
 	January 18, 2004 - 2 hrs finish comments on new assembler DrawLine.
 			7 hrs writing & testing Vertical scroll routines (very slow but tolerable),
 			 and beginning Save/RestorePixelRows.
 	January 19, 2004 - 0.5 hrs finish Save/RestorePixelRows.
	January 20, 2004 - 3.5 hrs trying unsuccwssfully to speed up VertScrollCols.
	January 21, 2004 - 1 hr speed up VertScrollCols (and Save/RestorePixelRows)
      by using doubleword move.
		2 hrs write and test InvertPixelRows (done).
	January 22, 2004 - 1.5 hrs InvertLine.
		4.5 hrs GetPixelRow
		1 hr decide to ignore GetByteCol for now (used only for ESC-P printing)
		1 hr change Save/Restore State to use VESA, so now text screen is ok after exit.
		1.5 hr begin proc SaveToBMP.
	January 23, 2004 3.5 hrs - finish SaveToBMP. Works perfectly, but wrong palette.
	January 24, 2004 - 2 hr - fix palette in SaveToBMP, fix bug in InvertPixelRows,
		clean up comments.
	January 26, 2004 - c 4 hours add proc CountNonBlankPixels,
 		move const HorizBytes from DEF to MOD.
	January 26, 2004 - remove proc SetModeNumber, and const XGAGraphicsMode.
	January 27-28, 2004 - if VBE reported mising, ask user to go to full screen.

		Total time to convert to XGA graphics : c 104 hours.

	February 12, 2004 - add detailed error logging in proc FatalError.
	February 13, 2004 - check more window attributes.
		Support reading from WinA (before, only supported WinB reads).
		Trivial except for VertScrollCols, which can read and write from separate
		banks.
	February 14, 2004 - support /VBEINFO switch to dump VBE mode info into log.
	March 1, 2004 - support double-sized characters in TextHoriz (preceded
		with the escape character DoubleSize). Only implemented for first 4 and last
		4 text rows (header and footer rows).
	March 1-2, 2004 - raise doublesize character so no upper-case letter (including Q)
		will overlap the row below (and therefore be cleared by the row below).
 March 26-29, 2004 - /VBESCAN to scan all mode numbers for appropriate mode.
	Rename proc FatalError to LogVESA...
 October 19, 2005 - switch /TEXTMODE to force a particular text mode, rather
	than reading the existing one. (Attempting to workaround crash by some
	ATI drivers when switch back to text mode.)
 October 21-23, 2005 - Change switching to text mode after leaving graphics mode:
		Default: Switch to initial mode but do not save/restore State Buffer.
		/TEXTMODE n >0 : switch to mode n; do not save/restore State Buffer.
			Most likely is mode 3, 80 x 25 x 16 colors.
			Warning: if n does not match initial mode, Repetoire routines	may crash.
		/TEXTMODE 0 : Switch to initial mode and save/restore State Buffer
      (as in previous versions).

Future:
	May need to implement refresh rate control.
		 See VESA BIOS EXTENSION (VBE) Core Functions Standard v. 3.0, 9/16/1998,
		 pp 6-8, 18-20, 40-43, 59,
*)
FROM SYSTEM IMPORT CODE,AX,BX,DX,CX,DS,ES,SI,DI,BP, SWI,
  OUTWORD, GETREG, SETREG, ADDRESS, ADR, SIZE, WORD, BYTE;

IMPORT VStorage, M2Strings, Numbers;
IMPORT PassTypes, Environ2, FileModes, StringIO, FileIO;  (* used in SaveToBMP. *)
IMPORT PassError, OvlTermProc, Colors, Font8x14;
IMPORT DiagLog, OsInterface;

TYPE
	BITSET8 = SET OF [0..7];

CONST
	DoubleSize = 1C; (************* should be exported. ***************** *)
  VideoSegment = 0A000H;
  MaxCursors = 16;
  NoCursor = 0C;
  HorizBytes = XPix;
	HorizWords = HorizBytes DIV 2;
	XGABitsPerPixel = 8;

VAR
	VideoArray [0A000H:0] : ARRAY [0..800H] OF
		RECORD
			CASE INTEGER OF
					0 : ch : CHAR;
			 	|	1 : bs : BITSET8;
			END;
		END;

CONST
	SupportedMode = 0105H;
	ModeWinSize = 64;    (* Pixel rows in video window *)
	ModeWinGranularity = 64;  (* pixel rows between banks. *)
	BanksPerAddressSpace = ModeWinSize DIV ModeWinGranularity;

CONST
  MAXCHAR = 377C;

TYPE
  FontPtr = POINTER TO ARRAY [0C..MAXCHAR] OF
                       ARRAY [0..CharHeight-1] OF CHAR;
	ProcHiLo =
		RECORD
			CASE INTEGER OF
			    0 : ptr : PROC;
			  | 1 : l,h : CARDINAL;
			END;
		END;

(* These buffers are used by Save/RestorePixelRows: *)
CONST
  SaveBufSize = CharHeight*HorizBytes;  (* Note must be <= 16 KB if EMS is used.*)

VAR
  saveBufHandle : VStorage.MemHandle;
  savedPixelRows :
    RECORD
      count, startY : CARDINAL;
    END;

  initialized : BOOLEAN;
  foreground : Colors.AColor;
  background : Colors.AColor;
	foregroundHiLo : CARDINAL;(* contains foreground color in hi and lo bytes. *)
	backgroundHiLo : CARDINAL;(* contains background color in hi and lo bytes. *)
	bankNowWinA : CARDINAL;
	bankNowWinB : CARDINAL;
	readWinB : BOOLEAN;(* use winB to read from video memory (else use WinA) *)

  (* save state of video before graphics mode. *)
	saveStateOption : BOOLEAN;    (* only save/restore display state details if TRUE *)
  displayStateOK   : BOOLEAN;
  displayStateAddr : ADDRESS;   (* Note; cannot be mapped into EMS. *)
  displayStateSize: CARDINAL;
  textVideoMode : CARDINAL;
  fontPtr : FontPtr;

  graphicsVideoMode : CARDINAL;
  graphicsModeOn : BOOLEAN;
  newCurve : BOOLEAN;        (* prevents segment being drawn from nowhere *)
  XPrev : Xcoord;
  YPrev : Ycoord;

  cursorInfo  : ARRAY [0..MaxCursors] OF
    RECORD  CIN : RECORD     (* shorthand CIN *)
      x1, x2 : Xcoord;
      y1, y2 : Ycoord;
      how    : Colors.AColor;
      free   : BOOLEAN;      (* is handle available? *)
    END; END;

	(* doubled-up bit patterns for TextHoriz, initialized in module init: *)
	doubledBits : RECORD
		CASE INTEGER OF
			  1 : ch : ARRAY [0..15] OF CHAR;
			| 2 : card : ARRAY [0..7] OF CARDINAL;
		END; (* case *)
		END; (* record; *)


	VESAinfoBlock : RECORD
      VESASignature   : ARRAY [0..3] OF CHAR; (* should be "VESA" *)
      VESAVersion     : CARDINAL;
      OEMStringPtr    : ADDRESS; (* points to OEM string *)
      Capabilities1,
			Capabilities2   : BITSET;
      VideoModePtr    : ADDRESS;
      TotalMemory     : CARDINAL; (* # of 64 KB memory blocks on board *)
      Reserved        : ARRAY [0..235] OF CHAR;
	END;

TYPE
	WindowAttributes = SET OF (WindowSupported, WindowReadable, WindowWriteable);
VAR
	ModeInfoBlock : RECORD
        ModeAttributes     : CARDINAL;  (*  mode attributes   *)
        WinAAttributes     : WindowAttributes;   (*  window A attributes   *)
        WinBAttributes     : WindowAttributes;   (*  window B attributes   *)
        WinGranularity     : CARDINAL;  (*  window granularity   *)
        WinSize            : CARDINAL;  (*  window size   *)
        WinASegment        : CARDINAL;  (*  window A start segment   *)
        WinBSegment        : CARDINAL;  (*  window B start segment   *)
        WinFuncPtr         : PROC;       (*  pointer to window function   *)
        BytesPerScanLine   : CARDINAL;  (*  bytes per scan line   *)
(* formerly optional information (now mandatory)   *)
        XResolution        : CARDINAL;  (*  horizontal resolution   *)
        YResolution        : CARDINAL;  (*  vertical resolution   *)
        XCharSize          : CHAR;   (*  character cell width   *)
        YCharSize          : CHAR;   (*  character cell height   *)
        NumberOfPlanes     : CHAR;   (*  number of memory planes   *)
        BitsPerPixel       : CHAR;   (*  bits per pixel   *)
        NumberOfBanks      : CHAR;   (*  number of banks   *)
        MemoryModel        : CHAR;   (*  memory model type   *)
        BankSize           : CHAR;   (*  bank size in kb   *)
        NumberOfImagePages : CHAR;   (*  number of images   *)
        Reserved1          : CARDINAL;  (* reserved for page function   *)
(* new Direct Color fields *)
        RedMaskSize        : CHAR;   (*  size of direct color red mask in bits   *)
        RedFieldPosition   : CHAR;   (*  bit position of LSB of red mask   *)
        GreenMaskSize      : CHAR;   (*  size of direct color green mask in bits   *)
        GreenFieldPosition : CHAR;   (*  bit position of LSB of green mask   *)
        BlueMaskSize       : CHAR;   (*  size of direct color blue mask in bits   *)
        BlueFieldPosition  : CHAR;   (*  bit position of LSB of blue mask   *)
        RsvdMaskSize       : CHAR;   (*  size of direct color reserved mask in bits   *)
        DirectColorModeInfo: CHAR;   (*  Direct Color mode attributes   *)
        Reserved2          : ARRAY [0..216] OF CHAR;
	END;


PROCEDURE SwapCard(VAR c1,c2 : CARDINAL);
	VAR
		temp : CARDINAL;
BEGIN
  temp := c1;
  c1   := c2;
  c2   := temp;
END SwapCard;

PROCEDURE VerifyVBEpresent( attemptCount : CARDINAL);
	(* inquire about VESA capabilities. Give user specified
	 number of chances to switch to full screen mode.
	*)
	VAR
		tempAddr : ADDRESS;
		status : WORD;
BEGIN
	tempAddr := ADR(VESAinfoBlock);
	WHILE attemptCount > 0 DO
		DEC(attemptCount);
  	SETREG(ES, tempAddr.SEGMENT);
  	SETREG(DI, tempAddr.OFFSET);
  	SETREG(AX, 4F00H);				(* VESA function 0 = return SVGA info *)
  	CODE(55H); SWI(10H); CODE(5DH);      (* Video BIOS interrupt. *)
  	GETREG(AX, status);
		IF ORD(status) = 004FH THEN
			RETURN (* success *)
		END;
		PassError.MessageBox1("First press Alt+Enter to switch to full-screen mode, then...");
	END; (*while *)
	LogVESAfatal("Not in full-screen mode, or VBE missing");
END VerifyVBEpresent;


PROCEDURE LogVESASubProc( str : ARRAY OF CHAR; mode: CARDINAL; fatal : BOOLEAN);
	(* if str is not empty, treats as fatal error with str message.
		 if mode is not zero, logs mode information.

	 February 12, 2004 - experimenting with refresh rate control.
		 See VESA BIOS EXTENSION (VBE) Core Functions Standard v. 3.0, 9/16/1998,
		 pp 6-8, 18-20, 40-43,

	  *)
	CONST
		ErrMsg1 = "VESA BIOS - ";

	PROCEDURE LogMsg2( str1, str2 : ARRAY OF CHAR );
	BEGIN
		DiagLog.Msg(str1);
		DiagLog.MsgEOL(str2);
	END LogMsg2;
BEGIN
	DiagLog.MoreLog;
  LogMsg2(ErrMsg1, str);
	DiagLog.MsgCardEOL("mode: ", mode);
	LogMsg2("sig: ", VESAinfoBlock.VESASignature);
	DiagLog.MsgCardEOL("ver: ", VESAinfoBlock.VESAVersion);
	DiagLog.MsgCardEOL("cap1: ", CARDINAL(VESAinfoBlock.Capabilities1));
	DiagLog.MsgCardEOL("cap2: ", CARDINAL(VESAinfoBlock.Capabilities2));
	DiagLog.MsgCardEOL("mem: ", VESAinfoBlock.TotalMemory);
	IF mode # 0 THEN
		DiagLog.MsgCardEOL("modeAtt: ", ModeInfoBlock.ModeAttributes);
		DiagLog.MsgCardEOL("AttrA: ", ORD(CHAR(ModeInfoBlock.WinAAttributes)));
		DiagLog.MsgCardEOL("AttrB: ", ORD(CHAR(ModeInfoBlock.WinBAttributes)));
		DiagLog.MsgCardEOL("granu: ", ModeInfoBlock.WinGranularity);
		DiagLog.MsgCardEOL("size: ", ModeInfoBlock.WinSize);
		DiagLog.MsgCardEOL("segA: ", ModeInfoBlock.WinASegment);
		DiagLog.MsgCardEOL("segB: ", ModeInfoBlock.WinBSegment);
		DiagLog.MsgCardEOL("bpsl: ", ModeInfoBlock.BytesPerScanLine);
		DiagLog.MsgCardEOL("xres: ", ModeInfoBlock.XResolution);
		DiagLog.MsgCardEOL("yres: ", ModeInfoBlock.YResolution);
		DiagLog.MsgCardEOL("xchsz: ", ORD(ModeInfoBlock.XCharSize));
		DiagLog.MsgCardEOL("ychsz: ", ORD(ModeInfoBlock.YCharSize));
		DiagLog.MsgCardEOL("nplan: ", ORD(ModeInfoBlock.NumberOfPlanes));
		DiagLog.MsgCardEOL("bppxl: ", ORD(ModeInfoBlock.BitsPerPixel));
		DiagLog.MsgCardEOL("nbank: ", ORD(ModeInfoBlock.NumberOfBanks));
		DiagLog.MsgCardEOL("memmod: ", ORD(ModeInfoBlock.MemoryModel));
		DiagLog.MsgCardEOL("banksz: ", ORD(ModeInfoBlock.BankSize));
		DiagLog.MsgCardEOL("nimgpg: ", ORD(ModeInfoBlock.NumberOfImagePages));
	END; (* if *)
	DiagLog.Save;
	IF fatal THEN
		PassError.FatalError3(ErrMsg1, str, ". See log file");
	END;
END LogVESASubProc;

PROCEDURE LogVESAfatal( str : ARRAY OF CHAR );
BEGIN
	LogVESASubProc( str, 0, TRUE);
END LogVESAfatal;

PROCEDURE Init;
  (* Call once (again is ignored) in each main overlay that uses graphics. *)
	VAR
		listAddr, tempAddr : ADDRESS;
		status : WORD;
		mode : WORD;
		vbeDefaultXGAmodeOnly, vbeInfoOnly, oldVESAversion : BOOLEAN;

	PROCEDURE LogVESAmodeFatal( str : ARRAY OF CHAR);
	BEGIN
		LogVESASubProc(str, ORD(mode), TRUE);
	END LogVESAmodeFatal;

	PROCEDURE LogVESAmodeConditional( str : ARRAY OF CHAR );
		(* Mismatch. Maybe log, maybe terminate. *)
	BEGIN
		IF vbeDefaultXGAmodeOnly OR vbeInfoOnly THEN
			LogVESASubProc( str, ORD(mode), vbeDefaultXGAmodeOnly);
		END;
	END LogVESAmodeConditional;

BEGIN
  IF initialized THEN
		RETURN
	END;
  SetBackground(Colors.BrightWhite);
  SetForeground(Colors.Black);
  graphicsModeOn := FALSE;
  displayStateSize := 0;
  (* Note: cannot use RTSMain.InstallTermProc here, because this may
    be called from a special initialization overlay, but we don't want
    TermProc to be called when that overlay ends.
  *)
  OvlTermProc.Install( TermProc);
  PassError.RegisterGraphicsOff( EnsureReadableText);
  AllocScreenBuf;            (* will be deallocd via OvlTermProc. *)
  savedPixelRows.count := 0;
  displayStateOK   := FALSE;
  StartNewCurve;
  InitCurs;
  initialized := TRUE;
	displayStateAddr := NIL;
	VerifyVBEpresent(3); (* fills VESAinfoBlock *)
	oldVESAversion := VESAinfoBlock.VESAVersion < 100H + 2; (* before VBE 1.2 *)
	vbeInfoOnly := OsInterface.CheckCommandLine("/VBEINFO");
	vbeDefaultXGAmodeOnly := NOT OsInterface.CheckCommandLine("/VBESCAN");

	(*
		Control text mode after leaving graphics mode:
		Default: Switch to initial mode but do not save/restore State Buffer.
		/TEXTMODE n >0 : switch to mode n; do not save/restore State Buffer.
			Most likely is mode 3, 80 x 25 x 16 colors.
			Warning: if n does not match initial mode, Repetoire routines	may crash.
		/TEXTMODE 0 : Switch to initial mode and save/restore State Buffer
      (as in previous versions).
	*)
  textVideoMode := 0;
	saveStateOption :=
		OsInterface.CheckCommandLineNum("/TEXTMODE", textVideoMode) AND
		(textVideoMode = 0);

	IF oldVESAversion AND NOT vbeDefaultXGAmodeOnly THEN
		DiagLog.MoreLog;
		DiagLog.MsgEOL("/VBESCAN not supported before VESA 1.2");
		vbeDefaultXGAmodeOnly := TRUE;
		DiagLog.LessLog;
	END;
	listAddr := VESAinfoBlock.VideoModePtr;
	LOOP
		(* test with each combination of switches:
		   none : run with mode 105h
		   /VBEINFO :  log mode 105h info, and terminate.
		   /VBESCAN : run with first XGA mode which matches all expected settings.
		   /VBESCAN /VBEINFO : log info for all XGA modes
		*)
		mode := listAddr^;
		INC(listAddr,2);
		IF ORD(mode)=0FFFFH THEN
			IF vbeDefaultXGAmodeOnly THEN
				LogVESAfatal("Mode 105h missing");
			ELSIF vbeInfoOnly THEN
				LogVESAfatal("XGA mode scan finished");
			ELSE
				LogVESAfatal("No XGA mode found");
			END;
		END;
		(* if scanning, then check every mode. Othewise, just check the standard mode. *)
		IF NOT vbeDefaultXGAmodeOnly OR (ORD(mode)=graphicsVideoMode) THEN
			tempAddr := ADR(ModeInfoBlock);
  		SETREG(ES, tempAddr.SEGMENT);
  		SETREG(DI, tempAddr.OFFSET);
			SETREG(CX, mode);
  		SETREG(AX, 4F01H);				(* VESA function 1 = return mode info *)
  		CODE(55H); SWI(10H); CODE(5DH);      (* Video BIOS interrupt. *)
  		GETREG(AX, status);
			IF ORD(status) # 004FH THEN
				LogVESAmodeFatal("mode information failure");
			END;
			WITH ModeInfoBlock DO
				IF NOT oldVESAversion AND
					  ( (XResolution # XPix) OR
					    (YResolution # YPix)
						)
				THEN
					(* not desired resolution. if scanning, continue to test next mode.
						If not scanning, then mode 105h is not correct.
					  *)
					IF vbeDefaultXGAmodeOnly THEN
						LogVESAmodeFatal( "wrong resolution/colors");
					END;
				ELSIF (ORD(BitsPerPixel) # XGABitsPerPixel)
					 OR (BytesPerScanLine # HorizBytes)
				THEN
				  LogVESAmodeConditional("unsupported resolution details");
				ELSIF (WinGranularity # ModeWinGranularity)
					OR (WinSize # ModeWinSize)
					OR (WinASegment # VideoSegment)
			  THEN
				  LogVESAmodeConditional("unexpected mode info");
				ELSIF NOT oldVESAversion AND (* optional before VBE 1.2 *)
					    ( (NumberOfPlanes # 1c) OR
							  (MemoryModel # 4c)
							)
				THEN
					LogVESAmodeConditional("unexpected planes/memory");
				ELSIF NOT ( (WindowSupported IN WinAAttributes)
						 AND (WindowWriteable IN WinAAttributes) )
				THEN
					LogVESAmodeConditional("no winA write");
				ELSE
					readWinB := (WindowSupported IN WinBAttributes)
								 AND (WindowReadable  IN WinBAttributes)
								 AND (WinBSegment = VideoSegment);
					IF NOT (readWinB OR (WindowReadable IN WinAAttributes)) THEN
						LogVESAmodeConditional("no readable window");
					ELSE
						(* passed all tests *)
						graphicsVideoMode := ORD(mode);
						IF vbeInfoOnly THEN
							LogVESAmodeConditional("XGA mode found");
						ELSE
							RETURN
						END;
					END;
				END; (* multiple tests of mode attributes *)
			END; (* with *)
		END; (* if NOT vbeDefaultXGAmodeOnly OR ... *)
	END; (* loop *)
END Init;


PROCEDURE SetBackground( color : Colors.AColor);
  (* Applies to all clear operations. *)
BEGIN
  background := color;
	backgroundHiLo := ORD(color) * 0101H;
END SetBackground;

PROCEDURE GetBackground() : Colors.AColor;
BEGIN
  RETURN background;
END GetBackground;


PROCEDURE SetForeground( color : Colors.AColor);
  (* Applies to all pixel, line, and text writes. *)
BEGIN
  foreground := color;
	foregroundHiLo := ORD(color) * 0101H;
END SetForeground;

PROCEDURE GetForeground() : Colors.AColor;
BEGIN
  RETURN foreground;
END GetForeground;


PROCEDURE SetMode( mode : CARDINAL; clear : BOOLEAN);
  (* local proc *)
  VAR
    clearbit : CARDINAL;
		status : CARDINAL;
BEGIN
  IF clear THEN
    clearbit := 0;
  ELSE
    clearbit := 8000H;
  END;
  SETREG( AX, 4F02H);  (* VESA function 2 = Set mode *)
	SETREG( BX, mode + clearbit);
  CODE(55H); SWI(10H); CODE(5DH);      (* Video BIOS interrupt. *)
	GETREG( AX, status);
	IF status # 004FH THEN (* 00 = success, 4F = supported. *)
		LogVESASubProc("Set mode failed.", mode, TRUE);
	END; (* if *)
END SetMode;


PROCEDURE SaveRestoreState(func : CARDINAL; VAR nBlocks : CARDINAL) : BOOLEAN;
  (* If func is 0, then there are no assumptions, and
     BX returns # of 64-byte blocks required. *)
  (* If func is 1, then displayState vars must be set; they point to a
     buffer which will be filled on return. *)
  (* If func is 2, then displayState vars must be set and point to a buffer,
     from which the VGA state will be restored. *)
  VAR
    addr : ADDRESS;
    status : CARDINAL;
BEGIN
  (* NOTE: the following cannot be in EMS, otherwise it crashes in function *)
  (* 2 when the buffer is re-mapped; seems that the BIOS needs to keep *)
  (* this data area valid?? *)
  addr := displayStateAddr;
  SETREG(ES, addr.SEGMENT);
  SETREG(BX, addr.OFFSET);
  SETREG(AX, 4F04H);                   (* VESA function 4, Save/Restore SVGA video state. *)
	SETREG(DX, func);
  SETREG(CX, 15);                       (* all states, please. *)
  CODE(55H); SWI(10H); CODE(5DH);      (* Video BIOS interrupt. *)
	GETREG(BX, nBlocks);
  GETREG(AX, status);
  RETURN status = 004FH; (* 00 = success, 4F = supported. *)
END SaveRestoreState;


PROCEDURE DisposeStateBuffer;
BEGIN
  IF displayStateSize # 0 THEN
    VStorage.DosDealloc( displayStateAddr, displayStateSize);
    displayStateSize := 0;
    displayStateOK := FALSE;
  END;
END DisposeStateBuffer;


PROCEDURE SaveDisplayState;
  (* only call from text mode, after saving text mode number. *)
	(* on my old 386 w/Cirrus VGA, used 16 blocks =  1024 bytes.
		 on my inspiron P3-500 w/ATI Rage Mobility P/M, uses 106 blocks = 6784 bytes.
	*)

  VAR
    nBlocks   : CARDINAL;
    newSize   : CARDINAL;
BEGIN
  displayStateOK := saveStateOption AND SaveRestoreState(0, nBlocks);
  IF displayStateOK THEN
    GETREG(BX, nBlocks);
    newSize := nBlocks *  64;
    IF newSize > displayStateSize THEN
      DisposeStateBuffer;
      IF NOT VStorage.DosAvail( newSize) THEN
        PassError.MemoryShortage( "VGA graphics display state buffer", TRUE);
      END;
      VStorage.DosAlloc( displayStateAddr, newSize);
      displayStateSize := newSize;
    END; (* if newSize *)
    displayStateOK := SaveRestoreState(1, nBlocks);
  END; (* if displayStateOK *)
END SaveDisplayState;


PROCEDURE RestoreDisplayState;
  (* Only call after restoring to text mode *)
  (* Allows for case when adapter doesn't support display state info. *)
  VAR
    dumNBlocks : CARDINAL;
    dumbool : BOOLEAN;
BEGIN
  IF displayStateOK THEN
     dumbool := SaveRestoreState(2, dumNBlocks);
  END;
END RestoreDisplayState;


PROCEDURE LoadFontPointer();
  (* local proc *)
  (* VAR
    ad : ADDRESS;  *)
BEGIN
  IF fontPtr = NIL THEN
    fontPtr := FontPtr(ADR(Font8x14.FontMatrix));
  END;
END LoadFontPointer;


PROCEDURE DisplayOn( on : BOOLEAN);
  (* Turn the display on or off. Must be used to turn on after mode change. *)
  (* Leaving off minimizes settling flashes. Also makes for faster access *)
  (* to display memory. *)
BEGIN
  IF on THEN
    SETREG(AX, 01200H);
  ELSE
    SETREG(AX, 01201H);
  END;
  SETREG(BX,36H);
  CODE(55H); SWI(10H); CODE(5DH);      (* Video BIOS interrupt. *)
END DisplayOn;


PROCEDURE GraphicsMode( clear : BOOLEAN);
  (* If in text mode, switch to graphics mode. Optionally, clears screen *)
  (* to black; user must make separate call to ClearScreen to set backgnd. *)
  (* Leaves the display off, to settle. *)
  (* User must call DisplayOn(TRUE) before anything can be seen. *)
  (* On first call, saves text mode and state. *)
BEGIN
  IF NOT graphicsModeOn THEN
    LoadFontPointer;
    (* save text mode setting first time only. *)
    IF textVideoMode = 0 THEN
      DisplayOn(FALSE);
      SETREG(AX, 4F03H);   (* VESA function 3, get video mode. *)
      CODE(55H); SWI(10H); CODE(5DH);      (* Video BIOS interrupt. *)
      GETREG(BX, textVideoMode);
      SaveDisplayState;
    END;
		VerifyVBEpresent(10);

    (**** Wish I knew a way to keep display off during the mode change, *)
    (***  to prevent the ugly flash. *)
    DisplayOn(FALSE);
    SetMode( graphicsVideoMode, clear);
    DisplayOn(FALSE);
    graphicsModeOn := TRUE;
		bankNowWinA := MAX(CARDINAL); (* to force bank set on first draw. *)
		bankNowWinB := MAX(CARDINAL);
  END; (* if NOT *)
END GraphicsMode;


PROCEDURE TextMode;
  (* Switch to the text mode that was in effect before GraphicsMode. *)
  (* Always clears the screen, and leaves the display off (to settle). *)
  (* User must call DisplayOn(TRUE) before anything can be seen. *)
BEGIN
  IF graphicsModeOn THEN
    (* Restore text video mode and clear screen. *)
    DisplayOn(FALSE);
    RestoreDisplayState;
    SetMode( textVideoMode, TRUE); (* Note this is necessary; RestoreDisplayState does not suffice. *)
    DisplayOn(FALSE);
    graphicsModeOn := FALSE;
  END;
END TextMode;


PROCEDURE ClearScreen;
  (* If in graphics mode, clear screen: set all to background color. *)
  (* This automatically includes a call to StartNewCurve. *)
BEGIN
  IF graphicsModeOn THEN
    ClearPixelRows( 0, Ymax);
    StartNewCurve;
  END;
END ClearScreen;


PROCEDURE SetBankWinA( bank : CARDINAL );
	(* Window A is used for writing to video memory (this assumption is checked in proc Init.)
	 	Compared to the BIOS call, this direct call to the window function saves
		 2 seconds for 1.2 million bank switches, i.e. 1.7 usec per switch, significant.
	  *)
BEGIN
	IF bank # bankNowWinA THEN
		bankNowWinA := bank;
  	SETREG(BX,0000H);  (* set window A  (window B would be =1)*)
  	SETREG(DX,bank);  (* to desired bank *)
		ModeInfoBlock.WinFuncPtr;
	END;
END SetBankWinA;

PROCEDURE SetBankWinB( bank : CARDINAL );
	(* Window A is used for writing to video memory (this assumption is checked in proc Init.)
	*)
BEGIN
	IF bank # bankNowWinB THEN
		bankNowWinB := bank;
  	SETREG(BX,1);  (* set window B *)
  	SETREG(DX,bank);  (* to desired bank *)
		ModeInfoBlock.WinFuncPtr;
	END;
END SetBankWinB;


PROCEDURE PreparePixelRow(
						startY : Ycoord;
						VAR bank : CARDINAL;    (* bank containing this row *)
						VAR rowRelativeToBank : CARDINAL;
						VAR videoOffset : CARDINAL  (* memory offset of start of this row in this bank *)
 					);
BEGIN
	bank := startY DIV ModeWinGranularity;
	rowRelativeToBank := startY - (bank*ModeWinGranularity);
	videoOffset := rowRelativeToBank * HorizBytes;
END PreparePixelRow;


PROCEDURE SetWriteWinToPixelRow( startY : CARDINAL; VAR videoOffset : CARDINAL );
	VAR
		rowRelativeToBank : CARDINAL;
		bank : CARDINAL;
BEGIN
	PreparePixelRow(startY, bank, rowRelativeToBank, videoOffset);
	SetBankWinA(bank);
END SetWriteWinToPixelRow;


PROCEDURE SetReadWinToPixelRow( startY : CARDINAL; VAR videoOffset : CARDINAL );
	VAR
		rowRelativeToBank : CARDINAL;
		bank : CARDINAL;
BEGIN
	PreparePixelRow(startY, bank, rowRelativeToBank, videoOffset);
	IF readWinB THEN
		SetBankWinB(bank);
	ELSE
		SetBankWinA(bank);
	END;
END SetReadWinToPixelRow;


PROCEDURE SetBothWinToPixelRow( startY : CARDINAL; VAR videoOffset : CARDINAL );
	VAR
		rowRelativeToBank : CARDINAL;
		bank : CARDINAL;
BEGIN
	PreparePixelRow(startY, bank, rowRelativeToBank, videoOffset);
	SetBankWinA(bank);
	IF readWinB THEN
		SetBankWinB(bank);
	END;
END SetBothWinToPixelRow;



PROCEDURE PreparePixelRows(
						startY, stopY : Ycoord;
						VAR bank : CARDINAL;    (* bank containing first row *)
						VAR videoOffset : CARDINAL;  (* memory offset of start of first row in this bank *)
						VAR rowsInBank : CARDINAL; (* number of desired rows in this bank *)
						VAR rowsRemaining : CARDINAL (* number of desired rows not in this bank *)
					);
	(* called before an operation affecting multiple pixel rows (Y values increasing) *)
	VAR
		rowRelativeToBank : CARDINAL;
BEGIN
	PreparePixelRow(startY, bank, rowRelativeToBank, videoOffset);
	rowsInBank := ModeWinSize - rowRelativeToBank;
	rowsRemaining := stopY - startY + 1;
	IF rowsRemaining <= rowsInBank THEN
		rowsInBank := rowsRemaining;
	END;
	DEC(rowsRemaining, rowsInBank);
END PreparePixelRows;


PROCEDURE NextBank( VAR bank, rowsInBank, rowsRemaining : CARDINAL  ) : BOOLEAN;
	(* called during an operation that was initialized by PreparePixelRows. *)
BEGIN
	IF rowsRemaining >= ModeWinSize THEN
		rowsInBank := ModeWinSize;
	ELSIF rowsRemaining > 0 THEN
		rowsInBank := rowsRemaining;
	ELSE
		RETURN FALSE;
	END;
	DEC(rowsRemaining, rowsInBank);
	INC(bank, BanksPerAddressSpace);
	RETURN TRUE;
END NextBank;


PROCEDURE ClearPixelRows
          (    startY        : Ycoord;        (* First pixel row to clear *)
               stopY         : Ycoord         (* Last pixel row to clear *)
          );
  (* Set the specified pixel rows (full width) to background color. *)
	(* Timing note: using 32-bit STOS instead of 16 cuts the time approx in half. *)
  VAR
		videoOffset : CARDINAL;  (* bytes from start of bank *)
    count  : CARDINAL; (* words, not bytes *)
		bank : CARDINAL;
		localHiLo : CARDINAL;
		rowsInBank, rowsRemaining  : CARDINAL;
BEGIN
	localHiLo := backgroundHiLo;
	PreparePixelRows(startY, stopY, bank, videoOffset, rowsInBank, rowsRemaining);
	REPEAT
		count := rowsInBank * (HorizWords DIV 2);
		SetBankWinA(bank);
  	SETREG(ES, VideoSegment);
  	SETREG(DI, videoOffset);
  	SETREG(CX, count);
  	SETREG(AX, localHiLo);
		CODE(066H, 0C1H, 0E0H, 010H);    (* SHL EAX, 16 *)
  	SETREG(AX, localHiLo);
    CODE( 0FCH);                    (* CLD *)
  	CODE( 0F3H,066H, 0ABH);       (* rep opsize32:stosw (i.e. stosd) *)

		videoOffset := 0;
	UNTIL NOT NextBank(bank, rowsInBank, rowsRemaining);
END ClearPixelRows;


PROCEDURE ClearRows
          (    startRow      : CARDINAL;         (* First row to clear *)
               nRows         : CARDINAL          (* Number of rows to clear *)
          );
  (* Set rows, from startRow to startRow+nrows+1, to background color. *)
  (* These are text-sized rows, not pixel rows. *)
BEGIN
  ClearPixelRows( startRow * CharHeight, (startRow+nRows) * CharHeight - 1);
END ClearRows;


PROCEDURE ClearRectangle
          (    startCol      : CARDINAL;         (* First column to clear *)
               stopCol       : CARDINAL;         (* Last column to clear *)
               startY        : Ycoord;           (* First pixel row to clear *)
               stopY         : Ycoord            (* Last pixel row to clear *)
          );
  (* Clears a block of graphics info from the screen.  Specified by columns
    (8 pixels wide) in the x-dimension.  Y limits can be any pixel values.
    All limits are INCLUSIVE - stopCol and stopY will both be cleared.
    Column and pixels both numbered from 0.

		IMPLEMENTATION NOTE: in VGAGraphics, I had another minor optimization, which
		would do no harm but does not seem necessary:
		 Include the "row" loop (2nd from inner) in the assembly code.

		Assumes that BytesPerCharColPerPixelRow is even, not odd.
	*)
  VAR
    bank, videoOffset : CARDINAL;
		rowsInBank, rowsRemaining  : CARDINAL;
    row, colCount : CARDINAL;     (* cols=bytes, rows = pixels. *)
		dwordsPerRow : CARDINAL;
		localHiLo : CARDINAL;
BEGIN (* procedure ClearRectangle *)
  colCount  := stopCol + 1 - startCol;
	IF colCount = ScreenWidthChars THEN (**** Is this really worth the time and space?? *)
		ClearPixelRows(startY, stopY);
		RETURN;
	END;
	dwordsPerRow := colCount * (BytesPerCharColPerPixRow DIV 4);
	PreparePixelRows(startY, stopY, bank, videoOffset, rowsInBank, rowsRemaining);
	localHiLo := backgroundHiLo;
	REPEAT
		SetBankWinA(bank);
		INC(videoOffset, startCol*BytesPerCharColPerPixRow);
		FOR row := 1 TO rowsInBank  DO (* could fold into assembler loop if desired. *)
  		SETREG(ES, VideoSegment);
  		SETREG(DI, videoOffset);
  		SETREG(CX, dwordsPerRow);
  		SETREG(AX, localHiLo);
			CODE(066H, 0C1H, 0E0H, 010H);    (* SHL EAX, 16 *)
  		SETREG(AX, localHiLo);
      CODE( 0FCH);                  (* CLD *)
  		CODE( 0F3H,066H, 0ABH);       (* rep opsize32:stosw (i.e. stosd) *)
			(*$R-*)
				INC(videoOffset, HorizBytes);
			(*$R=*)
		END; (* for *)
		videoOffset := 0;
	UNTIL NOT NextBank(bank, rowsInBank, rowsRemaining);
END ClearRectangle;


PROCEDURE VertScrollCols
          (    startCol      : CARDINAL;         (* First column *)
               stopCol       : CARDINAL;         (* Last column *)
               startY        : Ycoord;           (* First pixel row *)
               stopY         : Ycoord;           (* Last pixel row *)
               scrollPix     : INTEGER           (* # pixel rows to scroll *)
          );
  (* Scrolls a block of graphics info on the screen.  Specified by columns
    (8 pixels wide) in the x-dimension.  Y limits can be any pixel values.
    All limits are INCLUSIVE - stopCol and stopY will both be scrolled.
    Column and pixels both numbered from 0.
    scrollPix is the count of scrolling distance. If positive, scrolls up.
    If negative, scrolls down. If zero, has no effect.

	 IMPLEMENTATION NOTES:

		 1. Requires (as tested in proc Init) that WindowA be write, WindowB be read.

	 	2. Maybe could use BIOS routine, but unclear how it decides character width.

		3. In first draft, the inner loop used LowLevel.Move (which does a byte move),
	  but it was very	slow, especially (from testing) during video read. On my
	  Inspiron, that took	about 0.7 sec to scroll a full screen, of which 0.55 is
	  read, 0.15 write.
		When I switched to inline assembler using doubleword move, the time dropped
	  by a factor of slightly more than 4. Current timing to scroll a full screen:
	  0.15 sec (probably broken down as 0.12 sec to read, and 0.03 sec to write,
		which would be consistent with the 0.03 that it takes to clear the screen.)
  *)
  VAR
    rowCountPixels : CARDINAL;
		dwordsToMovePerRow : CARDINAL;
    firstClear, rowsToClear, rowsToCopy, sourceY, destinY : CARDINAL;
    startXPix : CARDINAL;
		incY : INTEGER;
		readOffset, writeOffset : CARDINAL;
		saveBuf : ARRAY [0..HorizBytes-1] OF BYTE;
		saveAddr : ADDRESS;
BEGIN
  IF scrollPix = 0 THEN
    RETURN;
  END;
  rowCountPixels  := stopY + 1 - startY;
  rowsToClear := ABS(scrollPix);
  IF rowCountPixels <= rowsToClear THEN
    ClearRectangle( startCol, stopCol, startY, stopY);
    RETURN;
  END;
  rowsToCopy := rowCountPixels - rowsToClear;
  dwordsToMovePerRow  := (stopCol + 1 - startCol) *
	                       (BytesPerCharColPerPixRow DIV 4);
	startXPix := startCol * BytesPerCharColPerPixRow;

  IF scrollPix > 0 THEN
    (* scroll up, so start with middle->top, ends with bottom->middle. *)
    destinY := startY;
    sourceY := startY + rowsToClear;
    firstClear := startY + rowsToCopy;
		incY := 1;
  ELSE
    (* scroll down, so start with middle->bottom, ends with top->middle. *)
    destinY := stopY;
    sourceY := stopY - rowsToClear;
    firstClear := startY;
		incY := -1;
  END;
	saveAddr := ADR(saveBuf);

	REPEAT
		SetReadWinToPixelRow( sourceY, readOffset);
		INC(readOffset, startXPix);
		(* we can copy within videomem if winB is readable, or if reading and writing in the same bank. *)
		IF readWinB OR ((sourceY DIV ModeWinGranularity) = (destinY DIV ModeWinGranularity))
	  THEN
			SetWriteWinToPixelRow(destinY, writeOffset);
			INC(writeOffset, startXPix);
			(* Note the doubleword move here makes a huge difference compared to byte move: *)
			SETREG(DS, VideoSegment); (* source *)
			SETREG(ES, VideoSegment); (* dest *)
			SETREG(SI, readOffset);   (* source *)
			SETREG(DI, writeOffset);  (* dest *)
			SETREG(CX, dwordsToMovePerRow);
  		CODE( 0FCH);                  (* CLD *)
  		CODE( 0F3H,066H, 0A5H);       (* rep opsize32:movsw (i.e. movsd) *)
		ELSE
			(**** Done in haste February 13, 2004, could be streamlined, but not high priority. *)
			SETREG(DS, VideoSegment);
			SETREG(ES, saveAddr.SEGMENT);
			SETREG(SI, readOffset);
			SETREG(DI, saveAddr.OFFSET);
			SETREG(CX, dwordsToMovePerRow);
  		CODE( 0FCH);                  (* CLD *)
  		CODE( 0F3H,066H, 0A5H);       (* rep opsize32:movsw (i.e. movsd) *)
			SetWriteWinToPixelRow(destinY, writeOffset);
			INC(writeOffset, startXPix);
			SETREG(DS, saveAddr.SEGMENT);
			SETREG(ES, VideoSegment);
			SETREG(SI, saveAddr.OFFSET);
			SETREG(DI, writeOffset);
			SETREG(CX, dwordsToMovePerRow);
  		CODE( 0FCH);                  (* CLD *)
  		CODE( 0F3H,066H, 0A5H);       (* rep opsize32:movsw (i.e. movsd) *)
		END; (* if *)
		sourceY := INTEGER(sourceY) + incY;
		destinY := INTEGER(destinY) + incY;
		DEC(rowsToCopy);
	UNTIL rowsToCopy = 0;

  ClearRectangle( startCol, stopCol, firstClear, firstClear + rowsToClear - 1);
END VertScrollCols;



PROCEDURE StartNewCurve;
  (* Called to indicate that the next DrawLineTo() will be the beginning *)
  (* of a new line segment, so will actually just cause a single point *)
  (* to be plotted, to prevent spurious segment drawing to the first *)
  (* point of a curve. *)
  (* The effect of this is undone when a point is displayed, via *)
  (* DrawLineTo or SetPoint; the next DrawLineTo will actually draw a line. *)
BEGIN
  newCurve := TRUE;
END StartNewCurve;


PROCEDURE SetPoint(x : Xcoord; y : Ycoord);
 (* Turn on this point, using the current foreground color. *)
	VAR
		videoOffset : CARDINAL;
BEGIN
  newCurve := FALSE;         (* indicate that a point has been shown. *)
  XPrev := x;
  YPrev := y;
  SetWriteWinToPixelRow(y, videoOffset);
	(*$T-*)
		VideoArray[videoOffset+x].ch := foreground;
	(*$T=*)
END SetPoint;


PROCEDURE VertLine( x : Xcoord; y1, y2 : Ycoord);
	(* Timing note for 100K calls:
		1 sec outer loops
		6 sec 1.2 million bank switches (direct function call)
		4 sec inner loop optimized (was only 5 sec unoptimized M2).
		6 sec writing to video memory.
	  *)
  VAR
		bank, videoOffset, rowsInBank, rowsRemaining : CARDINAL;
		localColor : CHAR;
BEGIN
  IF y1 > y2 THEN
		SwapCard(y1,y2);
  END;
	PreparePixelRows(y1, y2, bank, videoOffset, rowsInBank, rowsRemaining);
	INC(videoOffset, x);
	localColor := foreground;
	REPEAT
		SetBankWinA(bank);
  	SETREG(DS, VideoSegment);
  	SETREG(DI, videoOffset);
		SETREG(CX,rowsInBank);
		SETREG(BX,HorizBytes);
		SETREG(AX,localColor);
 		CODE(088H, 005H);					(* top: MOV DS:[DI],AL  *)
 		CODE(003H, 0FBH);					(* ADD DI,BX  *)
 		CODE(0E2H, 0FAH);					(* LOOP top  *)
		videoOffset := x;
	UNTIL NOT NextBank(bank, rowsInBank, rowsRemaining);
END VertLine;


PROCEDURE HorizLine( x1, x2 : Xcoord; y : Ycoord);
  VAR
    x,x1a,x2a : INTEGER;
    videoOffset  : CARDINAL;
		count : INTEGER;
		localForeground : CHAR;
		localHiLo : CARDINAL;

BEGIN (* procedure HorizLine *)
  IF x1 > x2 THEN
		SwapCard(x1,x2);
  END;
	x1a := ((x1+3) DIV 4) * 4;
	x2a := (x2 DIV 4) * 4;
  SetWriteWinToPixelRow(y, videoOffset);
	localForeground := foreground;
	(* individually write any pixels which can't be written as doublewords (4-pixel blocks). *)
  (*$T-*)
  (*$R-*)
	count := (x2a-x1a) DIV 4;
	IF count <= 0 THEN
		FOR x := x1 TO x2 DO
			VideoArray[videoOffset+CARDINAL(x)].ch := localForeground;
		END;
		RETURN
	END;
	FOR x := x1 TO x1a-1 DO
		VideoArray[videoOffset+CARDINAL(x)].ch := localForeground;
	END;
	FOR x := x2a TO x2 DO
		VideoArray[videoOffset+CARDINAL(x)].ch := localForeground;
	END;
	(* Now write all the 4-pixel blocks as doublewords *)
	localHiLo := foregroundHiLo;
	INC(videoOffset, CARDINAL(x1a));
  (*$T=*)
  (*$R=*)
  SETREG(ES, VideoSegment);
  SETREG(DI, videoOffset);
  SETREG(CX, count);
  SETREG(AX, localHiLo);
	CODE(066H, 0C1H, 0E0H, 010H);   (* SHL EAX, 16 *)
  SETREG(AX, localHiLo);
  CODE( 0FCH);                    (* CLD *)
  CODE( 0F3H,066H, 0ABH);       (* rep opsize32:stosw (i.e. stosd) *)
END HorizLine;


PROCEDURE DrawLineTo(X : Xcoord; Y : Ycoord);
  (* Draw line from last point set by SetPoint or by DrawLineTo, *)
  (* unless StartNewCurve was just invoked; then just draw the point. *)
  (**** Doesn't even draw the point right now if StartNewCurve. *)
BEGIN
  IF newCurve THEN
    XPrev := X;
    YPrev := Y;
    newCurve := FALSE;
  ELSE
    DrawLine( XPrev, YPrev, X, Y);
  END;
END DrawLineTo;


(* ========================================================================== *)

(* The following 5 routines (Setup, XpLine, etc, are used only in DrawLine. *)

PROCEDURE Setup( xx, yy : CARDINAL; dmajor,dminor : INTEGER);
  (* Prepare registers for calls to XpLine, XnLine, YpLine, or YnLine.
    dmajor is MAX(ABS(dx), ABS(dy)); dminor is MIN(...)
		xx,yy are the coordinates of the endpoint whose major coordinate
    is lower than the major coordinate of the other endpoint.
		Thus the major coordinate will be increasing, and the minor coordinate
		will be either increasing (XpLine, YpLine) or decreasing (XnLine, YnLine).
  *)
	VAR
		bank, videoOffset : CARDINAL;
		rowRelativeToBankDummy : CARDINAL;
		winfunc : ProcHiLo;
BEGIN
	winfunc.ptr := ModeInfoBlock.WinFuncPtr;
	PreparePixelRow(yy, bank, rowRelativeToBankDummy, videoOffset);
	SetBankWinA(bank);

	SETREG(AX, foreground);      (* color of line *)
	CODE(08EH, 0E0H);						 (* MOV FS,AX ; saving for AX in main loop *)

	SETREG(AX, dminor*2);        (* plus2Xdminor, positive increment value. *)
	CODE(08EH, 0E8H);						 (* MOV GS,AX ; saving for BX in main loop. *)

	SETREG(DI, videoOffset + CARDINAL(xx)); (* address of first pixel in video memory *)
	SETREG(SI, -dmajor);			   (* = initial value of test variable *)
	SETREG(DX, -dmajor * 2);     (* minus2Xdmajor, negative increment value *)
	SETREG(CX, dmajor + 1);      (* pixel count, includes both endpoints *)

	SETREG(ES, VideoSegment);       (* destroys AX *)
	SETREG(DS, bank);

	(* pass proc address to local variable winfunc in XpLine etc. *)
	SETREG(BX, winfunc.l);
	SETREG(AX, winfunc.h);
END Setup;

 (*	 Register use in XpLine etc:
	 "*" means used frequently
		AL  * color
		      (ax destroyed during call to winfuncproc, restored from FS)
		BX  * plus2Xdminor (fixed positive increment value)
		      (bx also zeroed before call to winfuncproc, restored from GS)
		CX  * main loop count (of major (x or y) coordinates)
		DX  * minus2Xdmajor = -dmajor*2 = fixed negative increment value
		      (DX also is video bank # during winfuncproc, restored from local var)
		BP    (leave untouched as stack frame pointer)
		SI  * dtest (changing trigger for minor axis (y or x) changes)
		DI  * offset of current pixel in video memory.
		DS    bank number (saving for DX to use calling winfuncproc)
		ES  * video segment (constant)
		FS    to restore AX after bank set call (and at start)
		GS    to restore BX after bank set call (and at start)

		AX and BX are also used initially to initialize winfunc.

	Here is the pseudo-code for the Bresenhan loops, in XpLine, XnLine.
	For YpLine and YnLine, reverse x and y.
	Note that Next Y includes a check for changing video bank,
	which in this video mode is trivial (just check for overflow in the offset address).

	dtest := -dmajor
	LOOP
		DrawPix;
		Next X
		IF DEC(count) = 0 THEN RETURN END;
		IF INC(dtest,2 * dminor) >= 0 THEN
			DEC(dtest, 2 * major)
			Next Y;   // Y changes positively in XpLine and negatively in XnLine.
		END
	END LOOP;

	The calculations with dtest can most easily be understood if it is transformed
	as follows:
	   dtest <- dtest / (2* dmajor) + 0.5
	Then the testing part of the loop would read as follows:

	dtest := 0
	LOOP
		Next X
		IF INC(dtest, dminor/dmajor) >= 0.5 THEN
			DEC(dtest, 1)
			Next Y

	For example, if dmajor = 8 and dminor = 5, then we are increasing the ideal y
	coordinate by	5/8 for each unit increment of x, hence increasing the actual
	y coordinate whenever dtest gets to 0.5.
	 	ideal y: dtest
	 	0:
	 	5/8: 5/8 yes -> -3/8
	 	10/8: 2/8 no
	 	15/8: 7/8 yes -> -1/8
	 	20/8: 4/8 yes -> -4/8 (note this is, correctly, a tossup, midway between 2 pixels.)
	 	25/8: 1/8 no
	 	30/8: 6/8 yes -> -2/8
	 	35/8: 3/8 no
	 	40/8: 8/8 yes END.

	FYI: I think that we could initialize dtest to -((dmajor + 1) DIV 2),
	and not multiply dmajor and dminor by 2,
	which would in some way be more intuitive, but would not improve efficiency
	The only reason to do this would be if I were working on a super-large screen.
 *)

(*$S-*)(* stack check uses BX, and is not necessary here because XpLine etc use
		     less stack space than Setup, which will have just run. *)

PROCEDURE XpLine;
	VAR
		minus2Xdmajor : INTEGER;
		winfunc : ProcHiLo;
BEGIN
		GETREG(AX, winfunc.h);
		GETREG(BX, winfunc.l);
		GETREG(DX, minus2Xdmajor);
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)

		CODE(0AAH); 			(* Labdraw:		  STOSB  ; move AL to [ES:DI] and increment DI *)
		CODE(49H);				(*			DEC CX *)
		CODE(74H, 1FH);		(*			JZ SHORT labend ; finished *)

		CODE(03H,0F3H);		(*			ADD SI,BX      ; INC(dtest,plus2Xdminor) *)
		CODE(78H,0F8H);		(*			JS labdraw     ; loop back if y will not be incremented.*)
		CODE(03h,0F2H);		(*			ADD SI,DX      ; INC(dtest,minus2Xdmajor)*)
		CODE(81H,0C7H,0,4); (*		ADD DI, 400H   ; INC(y) *)
		CODE(73H,0F0H);   (*			JNC labdraw    ; current bank still ok*)

 		CODE(8CH, 0DAH);	(* 			MOV DX, DS  ; restore saved bank number *)
		CODE(42H);				(*			INC DX      ; next bank number *)
		CODE(8EH,0DAH);   (*      MOV DS, DX  ; save DX *)
		CODE(33H,0DBH);   (*			XOR BX,BX   ; BX = 0 for WinFuncPtr *)
		winfunc.ptr;       (*      call winfunc to change banks *)
		(*			restore BX, AX, DX (destroyed by function call)*)
		SETREG(DX, minus2Xdmajor);(*     MOV DX, [minus2Xdmajor]*)
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)
 		CODE(0EBH, 0DDH);  (* 		JMP labdraw *)
END XpLine;             (* labend: *)


PROCEDURE XnLine;
	VAR
		minus2Xdmajor : INTEGER;
		winfunc : ProcHiLo;
BEGIN
		GETREG(AX, winfunc.h);
		GETREG(BX, winfunc.l);
		GETREG(DX, minus2Xdmajor);
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)

		CODE(0AAH); 			(* Labdraw:		  STOSB  ; move AL to [ES:DI] and increment DI *)
		CODE(49H);				(*			DEC CX *)
		CODE(74H, 1FH);		(*			JZ SHORT labend ; finished *)

		CODE(03H,0F3H);		(*			ADD SI,BX      ; INC(dtest,plus2Xdminor) *)
		CODE(78H,0F8H);		(*			JS labdraw     ; loop back if y will not be incremented.*)
		CODE(03h,0F2H);		(*			ADD SI,DX      ; INC(dtest,minus2Xdmajor) *)
		CODE(81H,0EFH,0,4); (*		SUB DI, 400H   ; INC(y) *********** different than Xp *)
		CODE(73H,0F0H);   (*			JNC labdraw    ; current bank still ok*)

 		CODE(8CH, 0DAH);	(* 			MOV DX, DS  ; restore saved bank number *)
		CODE(4AH);				(*			DEC DX      ; next bank number ************** different than Xp *)
		CODE(8EH,0DAH);   (*      MOV DS, DX  ; save DX *)
		CODE(33H,0DBH);   (*			XOR BX,BX   ; BX = 0 for WinFuncPtr *)
		winfunc.ptr;       (*      call winfunc to change banks *)
		(*			restore BX, AX, DX (destroyed by function call)*)
		SETREG(DX, minus2Xdmajor);
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)
 		CODE(0EBH, 0DDH);  (* 		JMP labdraw *)
END XnLine;             (* labend: *)


PROCEDURE YpLine;
	VAR
		minus2Xdmajor : INTEGER;
		winfunc : ProcHiLo;
BEGIN
		GETREG(AX, winfunc.h);
		GETREG(BX, winfunc.l);
		GETREG(DX, minus2Xdmajor);
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)

		CODE(26H,88H,05H); 			(* Labdraw:		  MOVB ES:[DI],AL *)
		CODE(49H);				(*			DEC CX *)
		CODE(74H, 22H);		(*			JZ SHORT labend ; finished *)

		CODE(81H,0C7H,0,4); (*		ADD DI, 400H   ; INC(y) *)
		CODE(72H,09H);   (*			JC SHORT labbankswitch    ; must switch banks *)

		CODE(03H,0F3H);		(*  labtestx:     ADD SI,BX      ; INC(dtest,plus2Xdminor) *)
											(*          optimized for almost-vertical lines, which are likely to be more common in dense time series. *)
		CODE(78H,0F0H);		(*			JS labdraw     ; loop back if x will not be incremented.*)
		CODE(03h,0F2H);		(*			ADD SI,DX      ; INC(dtest,minus2Xdmajor)*)
		CODE(47H);				(*			INC DI      ; next x *)
 		CODE(0EBH, 0EBH);  (* 		JMP labdraw *)

 		CODE(8CH, 0DAH);	(* labbankswitch:			MOV DX, DS  ; restore saved bank number *)
		CODE(42H);				(*			INC DX      ; next bank number *)
		CODE(8EH,0DAH);   (*      MOV DS, DX  ; save DX for next bank switch *)
		CODE(33H,0DBH);   (*			XOR BX,BX   ; BX = 0 for WinFuncPtr *)
		winfunc.ptr;       (*      call winfunc to change banks *)
		(*			restore BX, AX, DX (destroyed by function call)*)
		SETREG(DX, minus2Xdmajor);(*     MOV DX, [minus2Xdmajor]*)
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)
 		CODE(0EBH, 0E4H);  (* 		JMP labdtestx *)
END YpLine;             (* labend: *)


PROCEDURE YnLine;
	VAR
		minus2Xdmajor : INTEGER;
		winfunc : ProcHiLo;
BEGIN
		GETREG(AX, winfunc.h);
		GETREG(BX, winfunc.l);
		GETREG(DX, minus2Xdmajor);
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)

		CODE(26H,88H,05H); 			(* Labdraw:		  MOVB ES:[DI],AL *)
		CODE(49H);				(*			DEC CX *)
		CODE(74H, 22H);		(*			JZ SHORT labend ; finished *)

		CODE(81H,0C7H,0,4); (*		ADD DI, 400H   ; INC(y) *)
		CODE(72H,09H);   (*			JC SHORT labbankswitch    ; must switch banks *)

		CODE(03H,0F3H);		(*  labtestx:     ADD SI,BX      ; INC(dtest,plus2Xdminor) *)
											(*          optimized for almost-vertical lines, which are likely to be more common in dense time series. *)
		CODE(78H,0F0H);		(*			JS labdraw     ; loop back if x will not be incremented.*)
		CODE(03h,0F2H);		(*			ADD SI,DX      ; INC(dtest,minus2Xdmajor)*)
		CODE(4FH);				(*			DEC DI      ; next x  *********** ONLY DIFFERENCE FROM YpLine. *******)
 		CODE(0EBH, 0EBH);  (* 		JMP labdraw *)

 		CODE(8CH, 0DAH);	(* labbankswitch:			MOV DX, DS  ; restore saved bank number *)
		CODE(42H);				(*			INC DX      ; next bank number *)
		CODE(8EH,0DAH);   (*      MOV DS, DX  ; save DX for next bank switch *)
		CODE(33H,0DBH);   (*			XOR BX,BX   ; BX = 0 for WinFuncPtr *)
		winfunc.ptr;       (*      call winfunc to change banks *)
		(*			restore BX, AX, DX (destroyed by function call)*)
		SETREG(DX, minus2Xdmajor);(*     MOV DX, [minus2Xdmajor]*)
 		CODE(8CH, 0E0H);	(* 			MOV AX, FS *)
 		CODE(8CH, 0EBH);	(* 			MOV BX, GS *)
 		CODE(0EBH, 0E4H);  (* 		JMP labdtestx *)
END YnLine;             (* labend: *)

(*$S=*)

PROCEDURE DrawLine(x1 : Xcoord; y1 : Ycoord; x2 : Xcoord; y2 : Ycoord);
  (* Draw a line from  (x1,y1) to (x2,y2)
  	Taken from Ferraro, p 520 et seq, for original VGAGraphics, but for XGA graphics
		reworked entirely for efficiency and simplicity.
		(Interestingly, this now looks a lot like my original PC Bresenham routines
		in Hercules.MOD.)

	 Timing results November 18, 2003:
	  Optimized assembly routine is approx 8x faster than basic Bresenham in M2.
	  Speed c 120 nsec per pixel (0.09 sec per screen)
	  CF speed to clear screen is about 40 nsec per pixel (0.03 sec per screen)
	*)
	VAR
	  x, y, dx, dy, dxabs : INTEGER;
	  mid : CARDINAL;

	PROCEDURE DrawPix;
		(* used in special cases, not in main Bresenham subprocs. *)
		VAR
			videoOffset : CARDINAL;
	BEGIN
  	SetWriteWinToPixelRow(y, videoOffset);
		(*$T-*)
			VideoArray[videoOffset+CARDINAL(x)].ch := foreground;
		(*$T=*)
	END DrawPix;

BEGIN (* procedure DrawLine *)
  XPrev := x2;
  YPrev := y2;
  newCurve := FALSE;
  (* Ensure that y1<=y2, and dy=y2-y1 >= 0 *)
  dy := INTEGER(y2)-INTEGER(y1);
  IF dy < 0 THEN
    dy   := -dy;
		SwapCard(y1,y2);
		SwapCard(x1,x2);
  END;

  dx := INTEGER(x2)-INTEGER(x1);
  dxabs := ABS(dx);

  (* Handle special cases for speed: *)
	(* In VGAGraphics, we drew some horiz lines here so that
	 XORs would be done with latching. This is no longer relevant,
	 so we draw them all using HorizLine.
	  *)
  IF dxabs = 0 THEN
    VertLine(x1,y1,y2);
    RETURN;
	END;
  IF dy = 0 THEN
    HorizLine(x1,x2,y1);
    RETURN;
  END;
  IF dxabs = 1 THEN
    IF dy = 1 THEN
			x := x1; y := y1; DrawPix;
			x := x2; y := y2; DrawPix;
		ELSE
    	mid := (y1 + y2) DIV 2;
    	VertLine(x1,y1,mid);
    	VertLine(x2,mid+1,y2);
    END;
    RETURN;
  END;
  IF dy = 1 THEN
		(*********** Not crucial, but I should check this; does midpoint handling
		 *** work out exactly the same here as in this Bresenham implementation? *)
    mid := (x1 + x2) DIV 2;
    HorizLine(x1,mid, y1);
    HorizLine(mid+1,x2, y2);
    RETURN;
  END;

  (* Main Bresenham algorithm; Ferraro's "Quadrants" are actually octants,
	 numbered as follows (counter-clockwise from x axis): 0,4, 5,2, 3,7, 6,1*)
  IF dxabs >= dy THEN         (* Quad 0,1,2, or 3 *)
    IF dx < 0 THEN          (* Quad 0 or 1 *)
      Setup(x2, y2,dxabs,dy);
      XnLine;
    ELSE                     (* Quad 2 or 3 *)
      Setup( x1, y1,dxabs,dy);
      XpLine;
    END;
  ELSE                       (* Quad 4,5,6, or 7 *)
    Setup(x1, y1,dy,dxabs);
    IF dx < 0 THEN
      YnLine;
    ELSE
      YpLine;
    END;
  END;
	GETREG(DS, bankNowWinA);  (* from XpLine,XnLine,YpLine,YnLine. *)
END DrawLine;



PROCEDURE TextHoriz
          (    x   : Xcoord;           (* x pixel coordinate, left 1st char *)
               y   : Ycoord;           (* y pixel, bottom of 1st char *)
           VAR str : ARRAY OF CHAR     (* string to display *)
          );
  (* Displays horizontally, in graphics mode, the string starting at the *)
  (* pixel coordinates given.  Characters that will go off-screen are not *)
  (* displayed. Requires font pointer be already loaded (done when switch *)
  (* to graphics mode.) *)
  (* x,y is lower left corner of rectangle that receives text. *)

	(* The character DoubleSize acts as an escape character, indicating that the
	  character which follows will be displayed at twice the normal height and width.

	  Note March 1, 2004 - double-size characters implemented crudely: only
		 works if the entire double-height is contained within one video bank.
		 Practically, this means that they must be within the first 4 or last 4 text
		 rows on the screen, i.e. header or footer lines.
		 To circumvent this restriction, just check bank for each pixel row of
		 each double-size character.

		 Four sections of code added to support double size characters; the rest is
		 unchanged, so if I want to revert, I can do so easily.
	  *)

	 (**** November 15, 2003 - the following rounding restriction may not be
		*** required in XGA (Do any clients rely on that integer rounding?)
		*** but we are keeping it for now for consistency:

		*** For efficiency, assumes (and ensures) that x is at byte multiple,
		**  and that the chars are all being written on a uniform background.
		**  The latter assumption is to avoid having to latch each byte.
		*)

	(* NOTE November 15, 2003 - for XGA: do it one pixel row at a time. First
		 clear the row, then change the pixels in the text in that row.

		 So it would be more efficient to invert the font storage as well
		 (ARRAY charheight of ARRAY charset of CHAR).

	  *)

  VAR
    yStart  : INTEGER;       (* first pixel row. *)
    xOffset : CARDINAL;
    videoOffset  : CARDINAL;
    len, wordsPerRow : CARDINAL;
		pixRowInChar : CARDINAL;
    strIndex : CARDINAL;
		ch : CHAR;
		bitPattern : CARDINAL;
		holdingPattern : ARRAY [0..3] OF CARDINAL;
		actual8Pixels : ARRAY [0..3] OF CARDINAL;
		addr : ADDRESS;
		doubleSizeAdjustment : INTEGER;
		extraRowPending : BOOLEAN;
		extraColPending : BOOLEAN;

BEGIN (* procedure TextHoriz *)
  (* Check the boundary conditions.  x and y already type-constrained. *)
  xOffset := x DIV CharWidth * CharWidth;  (*** This rounding may be unnecesary with XGA *)
  len := Numbers.Min( (XPix - xOffset) DIV CharWidth, M2Strings.Length(str));
  IF len=0 THEN
    RETURN;
  END;
	wordsPerRow := len * (BytesPerCharColPerPixRow DIV 2);
  yStart := INTEGER(y) - (CharHeight-1);
  IF yStart < 0 THEN
    yStart := 0;
  END;
	holdingPattern[0] := backgroundHiLo;
	holdingPattern[1] := ORD(foreground) * 100H + ORD(background);
	holdingPattern[2] := ORD(background) * 100H + ORD(foreground);
	holdingPattern[3] := ORD(foreground) * 101H;
	addr := ADR(actual8Pixels);

 (*$T-*)
 (*$R-*)
 (*$S-*)
	(* Added March 1, 2004 for support of double-size characters *)
	extraRowPending := FALSE;
	extraColPending := FALSE;
	(* We map so that the baseline of double-size characters is the same as of single-sized,
		 and all upper-case letters and digits fit within this row and the one above:
	   pixel row 0 of a doublesize character maps to pixel rows -12 and -11 (
		 row 1 maps to rows -10 and -9
		 row 3 (the top row of upper-case letters) maps to rows -6 and -5
		 row 11 (baseline row) maps to 10 and 11
		 row 12 (descender of "Q") maps to 12 and 13, which is the very bottom of the box.
		 row 13 (descender of "gjpqy", maps to 14 and 15, which is the top area of the next row.
	 *)
	doubleSizeAdjustment := -12*HorizBytes;

	FOR pixRowInChar := 0 TO CharHeight-1  DO
		SetWriteWinToPixelRow(yStart, videoOffset);
		INC(yStart);
		INC(videoOffset, xOffset);

		(**** The following loop could be optimized, all assembler, all registers,
		 ***  but not a high priority.
		 ***  If we did it, it might be worth it to invert the font array so
		 ***  each raster pattern could be indexed directly by the character value.
			*)
		FOR strIndex := 0 TO len-1  DO
			(* Timing Note: For a test program with 100 reps of:
				  clearing the screen and writing 54 long lines of (avg) 110 chars.
					(i.e. this inner loop has 14 rasters * 600K reps.)
			 8 bit moves (no assembler) takes 16 seconds
			 16 bits moves (no assembler) takes 9 seconds.
			 32 bit moves (assembler, of necessity) takes 6 seconds.
			 Of this, 3 seconds is Clear, 3 seconds is TextHoriz,
			 300 nsec per this inner loop. Cycle time is 2 nsec.
				*)
			ch := str[strIndex];
			bitPattern := ORD(fontPtr^[ch, pixRowInChar]);

			(* Added March 1, 2004 for support of double-size characters *)
			IF extraColPending THEN
				(* second column of double-sized char *)
				extraColPending := FALSE;
				extraRowPending := TRUE;
				bitPattern := ORD(doubledBits.ch[bitPattern MOD 16]);
				INC(videoOffset, doubleSizeAdjustment);
			ELSIF ch = DoubleSize THEN
				(* first column of double-sized char *)
				extraColPending := TRUE;
				extraRowPending := TRUE;
				ch := str[strIndex+1];
				bitPattern := ORD(doubledBits.ch[ORD(fontPtr^[ch, pixRowInChar]) DIV 16]);
				INC(videoOffset, doubleSizeAdjustment);
			END; (* end of doublesize addition *)

			actual8Pixels[0] := holdingPattern[bitPattern DIV 64];
			actual8Pixels[1] := holdingPattern[bitPattern DIV 16 MOD 4];
			actual8Pixels[2] := holdingPattern[bitPattern DIV 4 MOD 4];
			actual8Pixels[3] := holdingPattern[bitPattern MOD 4];

  	  SETREG( DS, addr.SEGMENT);  (* pointer to actual8Pixels *)
  	  SETREG( SI, addr.OFFSET);
  	  SETREG( ES, VideoSegment);
  	  SETREG( DI, videoOffset);
  	  CODE( 0FCH);            (* cld *)
  	  CODE( 066H, 0A5H);      (*  OpSize32: MOVSw (i.e. movsd) *)
  	  CODE( 066H, 0A5H);      (*  OpSize32: MOVSw (i.e. movsd) *)

			(* Added March 1, 2004 for support of double-size characters *)
			IF extraRowPending THEN
				CODE(83H,0EEH,8);      (*		SUB SI, 8      ; same source data *)
				CODE(81H,0C7H,0F8H,3); (*		ADD DI, 3F8H   ; target is same pixel position in next row *)
  	  	CODE( 066H, 0A5H);      (*  OpSize32: MOVSw (i.e. movsd) *)
  	  	CODE( 066H, 0A5H);      (*  OpSize32: MOVSw (i.e. movsd) *)
				DEC(videoOffset, doubleSizeAdjustment);
				extraRowPending := FALSE;
			END; (* end of doublesize addition *)

			INC(videoOffset,8);
		END; (* for strIndex *)
	  (* Added March 1, 2004 for support of double-size characters *)
		INC(doubleSizeAdjustment, HorizBytes);(* +1 pixel row. So next pixel row maps to the next 2 pixel rows *)
	END; (* for pixelRowInChar *)
 (*$T=*)
 (*$R=*)
 (*$S=*)
END TextHoriz;


PROCEDURE AllocScreenBuf;
  CONST
    Erms = "VGA graphic save buffer";
BEGIN
  OvlTermProc.AllocateAutoHandle(saveBufHandle, SaveBufSize, Erms);
END AllocScreenBuf;


PROCEDURE CopyPixelRows( startY : Ycoord; rowCount : CARDINAL;
												 bufAddr : ADDRESS; bufSize : CARDINAL);
	(* local proc used in SavePixelRows and SaveToBMP *)
  VAR
		doubleWordCount : CARDINAL;
		videoOffset : CARDINAL;
BEGIN
	doubleWordCount := rowCount * (HorizBytes DIV 4);
  IF doubleWordCount > bufSize DIV 4 THEN
    HALT;                    (* program error; too many lines to save. *)
  END;
	SetReadWinToPixelRow( startY, videoOffset);
	SETREG(DS, VideoSegment);
	SETREG(ES, bufAddr.SEGMENT);
	SETREG(SI, videoOffset);
	SETREG(DI, bufAddr.OFFSET);
	SETREG(CX, doubleWordCount);
  CODE( 0FCH);                  (* CLD *)
  CODE( 0F3H,066H, 0A5H);       (* rep opsize32:movsw (i.e. movsd) *)
END CopyPixelRows;


PROCEDURE SavePixelRows
          (    startY        : Ycoord;        (* First pixel row to save *)
               stopY         : Ycoord         (* Last pixel row to save *)
          );
  (* Save the specified rows. No more than 14 rows may be specified (16K EMS limit) *)
  (* If rows are already saved, they will be restored before this is done. *)
  (* If SaveGraphicsScreen is active, this is an error.  *)
	(**** Only used in DTMonText.SavePromptLine, which is either top or bottom of
	 *** screen, so we can assume it's all in the same video bank. *)
BEGIN
  RestorePixelRows;          (* if any. *)
  savedPixelRows.startY := startY;
  savedPixelRows.count  := stopY - startY + 1;
  CopyPixelRows( startY, savedPixelRows.count, VStorage.LockMem( saveBufHandle), SaveBufSize);
  VStorage.UnLockMem( saveBufHandle);
END SavePixelRows;


PROCEDURE RestorePixelRows;
	(* Restore the rows previously saved with SavePixelRows *)
  VAR
    addr   : ADDRESS;
		videoOffset : CARDINAL;
		count : CARDINAL;
BEGIN
	count := savedPixelRows.count * (HorizBytes DIV 4);;
  IF count # 0 THEN
		SetWriteWinToPixelRow( savedPixelRows.startY, videoOffset);

    addr := VStorage.LockMem( saveBufHandle);
		SETREG(DS, addr.SEGMENT);
		SETREG(ES, VideoSegment);
		SETREG(SI, addr.OFFSET);
		SETREG(DI, videoOffset);
		SETREG(CX, count);
  	CODE( 0FCH);                  (* CLD *)
  	CODE( 0F3H,066H, 0A5H);       (* rep opsize32:movsw (i.e. movsd) *)
    VStorage.UnLockMem( saveBufHandle);

    savedPixelRows.count  := 0;
  END;
END RestorePixelRows;


PROCEDURE InvertPixelRows
          (    startY        : Ycoord;        (* First pixel row to invert *)
               stopY         : Ycoord;        (* Last pixel row to invert *)
               how           : Colors.AColor  (* which colors to invert. *)
          );
  (* Invert the specified pixel rows. This is a self-reversing operation. *)
  VAR
    videoOffset, count : CARDINAL;
		howhow : CARDINAL; (* holds 2 bytes of inversion color. *)
BEGIN
	howhow := ORD(how)*101H;
	WHILE startY <= stopY DO
		(* since the XOR reads and writes video memory, we must set both read and write windows *)
		SetBothWinToPixelRow( startY, videoOffset);
  	count := (HorizBytes DIV 4);

  	SETREG(DS, VideoSegment);
  	SETREG(DI, videoOffset);
  	SETREG(CX, count);
  	SETREG(AX, howhow);
  	SETREG(BX, howhow);
		CODE(066H, 0C1H, 0E0H, 16 );  (* opsize32:SHL EAX,16  ; color to high bytes of EAX. *)
		CODE(89H,0D8H);					      (* MOV AX,BX            ; color to low bytes of EAX *)

  	CODE(066H, 31H, 05H);         (* runloop: opsize32:XOR [DI],EAX *)
		CODE(83H, 0C7H, 4);           (*  ADD DI,4 *)
  	CODE(0E2H,0F8H);               (* LOOP runloop          *)

		INC(startY);
	END; (*while *)
END InvertPixelRows;



PROCEDURE InvertLine( x1 : Xcoord; y1 : Ycoord; x2 : Xcoord; y2 : Ycoord;
                      how : Colors.AColor);
  (* local proc used in DrawCursor, ClearCursor *)
	(* NOTE November 15, 2003 - we can assert that the line is either horiz or vertical
		 (because the cursor procs are only called for these).
		 so we don't have to insinuate XOR handling into DrawLine.
	 *)
	VAR
		bank, videoOffset, rowsInBank, rowsRemaining : CARDINAL;
BEGIN
	IF y1 = y2 THEN
		IF x2 < x1 THEN
			SwapCard(x1,x2);
		END;
		SetBothWinToPixelRow( y1, videoOffset);

		SETREG(DS, VideoSegment);
		SETREG(DI, videoOffset+x1);
		SETREG(CX, x2-x1+1);
		SETREG(AX, how);
  	CODE(30H, 05H);         (* runloop: XOR [DI],AL *)
		CODE(47H);				      (*   INC DI      ; next x *)
  	CODE(0E2H,0FBH);        (*   LOOP runloop          *)

	ELSIF x1 = x2 THEN
		IF y2 < y1 THEN
			SwapCard(y1,y2);
		END;
		PreparePixelRows(y1, y2, bank, videoOffset, rowsInBank, rowsRemaining);
		INC(videoOffset, x1);
		REPEAT
			SetBankWinA(bank);
			IF readWinB THEN
				SetBankWinB(bank);
			END;
  		SETREG(DS, VideoSegment);
  		SETREG(DI, videoOffset);
			SETREG(CX,rowsInBank);
			SETREG(BX,HorizBytes);
			SETREG(AX, how);
 			CODE(030H, 005H);					(* top: XOR [DI],AL  *)
 			CODE(003H, 0FBH);					(* ADD DI,BX  *)
 			CODE(0E2H, 0FAH);					(* LOOP top  *)
			videoOffset := x1;        (* on the first scan line of the next bank. *)
		UNTIL NOT NextBank(bank, rowsInBank, rowsRemaining);
	ELSE
		HALT; (* only horiz and vertical lines supported. *)
	END; (* if *)
END InvertLine;


PROCEDURE DrawCursor
          (   handle: CARDINAL;
              x1, x2 : Xcoord;
              y1, y2 : Ycoord;
              how    : Colors.AColor
          );
  (* Draws a color-inverted "cursor line" between the specified points, *)
  (* associating it with the specified handle (numbered from 0). *)
  (* "how" specifies which color bits are to be inverted. *)
  (* Automatically clears this cursor handle from its prev location if any. *)
  (* Note: if a cursor is written over, then ClearCursor won't work right. *)
  (* However multiple cursors may cross without problem. *)
  (* Each inverstion pattern has strengths and weaknesses. 7 may be best, *)
  (* surprisingly. Its weakest is dark blue. See paper chart. *)
BEGIN
  ClearCursor(handle);
  InvertLine( x1, y1, x2, y2, how);
  WITH cursorInfo[handle] DO  (* shorthand CIN *)
    CIN.x1 := x1;
    CIN.x2 := x2;
    CIN.y1 := y1;
    CIN.y2 := y2;
    CIN.how:= how;
  END;
END DrawCursor;


PROCEDURE ClearCursor( handle : CARDINAL);
BEGIN
  IF handle > MaxCursors THEN
    HALT;
  END;
  WITH cursorInfo[handle] DO  (* shorthand CIN *)
    IF CIN.free THEN HALT END;
    IF CIN.how # NoCursor THEN
      InvertLine( CIN.x1, CIN.y1, CIN.x2, CIN.y2, CIN.how);
      CIN.how := NoCursor;
    END;
  END; (* with *)
END ClearCursor;


PROCEDURE NewCursorHandle( VAR handle : CARDINAL) : BOOLEAN;
  (* return an unused cursor handle. Returns handle 0 with FALSE if none. *)
  VAR
    i : CARDINAL;
BEGIN
  FOR i := 0 TO MaxCursors DO
    WITH cursorInfo[i] DO
      IF CIN.free THEN
        CIN.free := FALSE;
        handle := i;
        RETURN TRUE;
      END;
    END; (* with *)
  END; (* for *)
  handle := 0;
  RETURN FALSE;
END NewCursorHandle;


PROCEDURE ReleaseCursorHandle( VAR handle : CARDINAL);
  (* Returns cursor handle for possible re-assignment. *)
BEGIN
  ClearCursor( handle);      (* ensures range and in use. *)
  cursorInfo[handle].CIN.free := TRUE;
  handle := MaxCursors+1;
END ReleaseCursorHandle;


PROCEDURE InitCurs;
  VAR
    i : CARDINAL;
BEGIN
  (* Initial each cursor handle to unallocated, no cursor. *)
  FOR i := 0 TO MaxCursors DO
    WITH cursorInfo[i] DO
      CIN.free:= TRUE;
      CIN.how := NoCursor;
    END;
  END;
END InitCurs;


PROCEDURE GetPixelRow( row : Ycoord; VAR pix : PixelRow);
  (* Get specified pixel row as monochrome: those bits are 1 which
   		are different than the current background color.
   		Used for printing color screen on black/white printer.
		 Each output byte respresents the 8 pixels of one scan line of one character.
		 The high bit is the leftmost of these 8 pixels.
	 *)
  VAR
    videoOffset : CARDINAL;
    addrOut   : ADDRESS;
		localBackground : CHAR;
BEGIN
	localBackground := background;
  addrOut := ADR(pix);
	SetReadWinToPixelRow( row, videoOffset);
  SETREG(DS, VideoSegment);
  SETREG(SI, videoOffset);
  SETREG(ES, addrOut.SEGMENT);
  SETREG(DI, addrOut.OFFSET);
	SETREG(BX, localBackground); (* BL is the background color, vs which each pixel is tested. *)
	SETREG(CX, ScreenWidthChars); (* outer loop count *)

  CODE(0FCH);       (*   CLD             *)
	CODE(0B7H,50H);		(*	lab8pix: MOV BH, 50H   ; BH controls the inner loops, see comment below. *)
  CODE(066H, 0ADH); (* lab4pix: opsize32:LODSW  *)
	CODE(38H, 0D8H);	(* lab2pix: CMP AL,BL  ; test the first byte of the word. *)
	CODE(0FH,95H,0C2H);(*	 SETNE DL  *)
(*CODE(90H,90h,90h);*)
  CODE(0D0H,0E6H);	(*	SHL DH,1 *)
  CODE(08H,0D6H);	  (*	OR  DH,DL *)
	CODE(38H, 0DCH);	(*	 CMP AH,BL         ; test the second byte of the word. *)
	CODE(0FH,95H,0C2H);(*	 SETNE DL  *)
(*CODE(90H,90h,90h);*)
  CODE(0D0H,0E6H);	(*	SHL DH,1 *)
  CODE(08H,0D6H);	  (*	OR  DH,DL *)
	CODE(066H, 0C1H, 0E8H, 010H); (* SHR EAX, 16  ; put the next 2 bytes into position to test. *)
	(* the inner loops are a little gimmicky. They are controlled by BH,
	 which starts each main loop as 50H, and goes to A0 (neg)-> 40 (pos)-> 80 (neg)-> 0 (zero).
	 We arrive here after each word (2 bytes) have been tested.
	 *)
	CODE(0D0H,0E7H);	(*	SHL BH,1     ; advance the inner loop control value.  *)
	CODE(78H,0E6H);		(*	JS lab2pix   ; jumps here to test the next word after 1st and 3rd iterations. *)
	CODE(75H,0E2H);		(*	JNZ lab4pix  ; jumps here (to get the next doubleword) after the 2nd iteration. *)
	CODE(88H,0F0H);		(*	 MOV AL,DH   ; all 8 bytes of this character have been processed, after the 4th iteration. *)
  CODE(0AAH);       (*   STOSB           *)
	CODE(0E2H,0DBH);	(*	 LOOP lab8pix  *)
END GetPixelRow;


PROCEDURE CountNonBlankPixels( y : Ycoord; startCol, stopCol : CARDINAL  ) : CARDINAL;
	(* count the number of pixels which differ from the background color,
	 on the specified horizontal scan line, between the specified text columns, inclusive.  *)
  VAR
    videoOffset : CARDINAL;
		localBackground : CHAR;
		dwordsPerRow : CARDINAL;
		result : CARDINAL;
BEGIN
	localBackground := background;
	SetReadWinToPixelRow( y, videoOffset);
	INC(videoOffset, startCol*BytesPerCharColPerPixRow);
	dwordsPerRow := (stopCol + 1 - startCol) * (BytesPerCharColPerPixRow DIV 4);

  SETREG(DS, VideoSegment);
  SETREG(SI, videoOffset);
	SETREG(DX, 0);
	SETREG(DI, 0);
	SETREG(BX, localBackground); (* BL is the background color, vs which each pixel is tested. *)
	SETREG(CX, dwordsPerRow); (* outer loop count *)

  CODE(0FCH);       (*   CLD             *)
	CODE(0B7H, 4);		(*	lab4pix: MOV BH,4 ; inner loop count *)
  CODE(066H, 0ADH); (*    opsize32:LODSW  ; get next 4 bytes from video buffer. *)
	CODE(38H, 0D8H);	(* lab1pix: CMP AL,BL  ; test the next byte. *)
	CODE(0FH,95H,0C2H);(*	 SETNE DL  *)
CODE(90H,90h);
  CODE(01H,0D7H);	  (*	ADD DI, DX *)
	CODE(066H, 0C1H, 0E8H, 8); (* SHR EAX, 8  ; next byte ready to test. *)
	CODE(0FEH,0CFH);	(*	DEC BH       ; .  *)
	CODE(75H,0EFH);		(*	JNE lab1pix   ; loop to test the next byte. *)
	CODE(0E2H,0E9H);		(*	LOOP lab4pix  ; loop to get the next doubleword *)
	GETREG(DI, result);
	RETURN result;
END CountNonBlankPixels;


PROCEDURE GetByteCol( col: Col0Num; VAR pix : ByteCol);
  (* Get specified column of bytes as monochrome: those bits are 1 which
  	are different than the current background color.
  	Intended for printing color screen on black/white printer.
	*)
	(*****************************************************************************
	 *** GetByteCol is only used in VGAPrint with ESC-P printers, so not
	 *** implemented yet in XGA (and maybe never again).
	 *** But is in the interface, so leave skeleton here for now.
	 *****************************************************************************
	 On these 24-pin printers, we print only Landscape, printing 3 screen char-columns
	 at a time (24 pixels, horiz on the screen, vert on the printer).
	 If I do implement it, consider changing the data representation.
  *)
	(***********************************************************************************
  VAR
    addr   : ADDRESS;
    videoOffset : CARDINAL;
    increment : CARDINAL;
	***********************************************************************************)
BEGIN
	(***********************************************************************************
  addr := ADR(pix);
  increment := HorizBytes-1;
  videoOffset := col;
  OUTWORD(GCREG, Write3Read1);         (* Comparison read mode *)
  OUTWORD(GCREG, ColorCompare + ORD(background) * 256);
  SETREG(DS, VideoSegment);
  SETREG(SI, videoOffset);
  SETREG(ES, addr.SEGMENT);
  SETREG(DI, addr.OFFSET);
  SETREG(DX, increment);
  SETREG(CX, SIZE(ByteCol));
  SETREG(BX, 0FFFFH);        (* used to invert each byte before saving. *)
  CODE(0FCH);       (* cld             *)
  CODE(0ACH);       (* runloop: LODSB  *)
  CODE(01H,0D6H);   (* ADD SI, DX *)
  CODE(030H,0D8H);  (* XOR AL,BL       *)
  CODE(0AAH);       (* STOSB           *)
  CODE(0E2H,0F8H);  (* LOOP runloop    *)
  OUTWORD(GCREG, Write3Read0);         (* restore normal read mode. *)
	***********************************************************************************)
END GetByteCol;


PROCEDURE SaveToBMP( VAR filename : ARRAY OF CHAR ) : BOOLEAN;
	(* Save screen to specified file in uncompressed BMP format.
	   Default file extension is BMP. *)
CONST
	NumColors = 256;
TYPE
	(* A Windows Bitmap BMP file consists of 3 headers, followed by the image,
	   one scan line at a time, STARTING AT THE BOTTOM OF THE SCREEN.
		 Here is the header format:
	 *)
	BMPFileHeader =
		RECORD
			fileSignature : ARRAY [0..1] OF CHAR; (* "== BM" *)
			fileSize  : LONGINT;
			dummy     : LONGINT;        (* 0,0 *)
			imageOffsetInFile : LONGINT;  (* relative to start of file. *)
		END;
	BMPInfoHeader =
		RECORD
			headerSize : LONGINT;  (* == 40 *)
			imageWidthPixels : LONGINT; (* 1024 *)
			imageHeightPixels : LONGINT; (* 768 *)
			numPlanes : CARDINAL; (* == 1 *)
			bitsPerPixel : CARDINAL; (* 8 *)
			compressionType : LONGINT; (* 0 *)
			imageSizeBytes : LONGINT; (* 768K *)
			xPixelsPerMeter : LONGINT; (* 0 *)
			yPixelsPerMeter : LONGINT; (* 0 *)
			numberColorsUsed : LONGINT; (* 256 *)
			numberColorsImportant : LONGINT; (* 16 *)
		END;
	BMPPalette256 =
		(* size of palette is variable, depends on value of numberColorsUsed. *)
		ARRAY [0..NumColors-1] OF
			RECORD
				CASE INTEGER OF
						1: long : LONGINT;
					| 2: B,G,R,X : CHAR;
				END;
			END;

	VAR
		imageSize : LONGINT;
		buffer :
			RECORD
				CASE INTEGER OF
						0 : header :
								 RECORD
										file : BMPFileHeader;
										info : BMPInfoHeader;
										palette : BMPPalette256;
								 END; (* record *)
					| 1 : scanLine : ARRAY [0..Xmax] OF CHAR;
					| 2 : filename2 : PassTypes.LongFileName;
				END; (* case *)
			END; (* record *)
		i : CARDINAL;
		y : CARDINAL;
		fileHandle : CARDINAL;

	PROCEDURE CloseFile;
		VAR
			dumerms : StringIO.ErrorMessage;
	BEGIN
		dumerms := FileIO.CloseHandle(fileHandle);
	END CloseFile;

	PROCEDURE Write( siz : CARDINAL ) : BOOLEAN;
	BEGIN
		IF FileIO.BlockWrite(fileHandle, ADR(buffer), siz) # StringIO.NoError THEN
			CloseFile;
			RETURN FALSE;
		END;
		RETURN TRUE;
	END Write;

	PROCEDURE SetRGB( index : CARDINAL; RR,GG,BB : CARDINAL );
	BEGIN
		WITH buffer.header.palette[index] DO
			R := CHR(RR);
			G := CHR(GG);
			B := CHR(BB);
		END;
	END SetRGB;

BEGIN
	M2Strings.Assign(filename, buffer.filename2);
	Environ2.DefaultExtension(buffer.filename2, "BMP");
	IF FileModes.CreateWithMode( fileHandle, buffer.filename2,
		                           FileModes.RWAccess + FileModes.ShareRW)
		 # StringIO.NoError
	THEN
		RETURN FALSE;
	END;
	imageSize := VAL(LONGINT, YPix) * VAL(LONGINT, XPix);
	WITH buffer.header DO
		WITH file DO
			fileSignature := "BM";
			imageOffsetInFile := VAL(LONGINT,SIZE(buffer));
			fileSize := imageOffsetInFile + imageSize;
			dummy := 0L;
		END;
		WITH info DO
			headerSize := VAL(LONGINT, SIZE(info));
			imageWidthPixels := VAL(LONGINT, XPix);
			imageHeightPixels := VAL(LONGINT, YPix);
			numPlanes := 1;
			bitsPerPixel := XGABitsPerPixel;
			compressionType := 0L;
			imageSizeBytes := imageSize;
			xPixelsPerMeter := 0L;
			yPixelsPerMeter := 0L;
			numberColorsUsed := VAL(LONGINT,NumColors);
			numberColorsImportant := 16L;
		END;
		FOR i := 0 TO NumColors-1 DO
			palette[i].long := 0L;  (* also .B, .G, .R, .X=0 *)
		END;
		SetRGB(  1, 0  , 0  , 170 );  (* blue *)
		SetRGB(  2, 0  , 170, 0   );	(* green *)
		SetRGB(  3, 0  , 170, 170 );	(* cyan *)

		SetRGB(  4, 170, 0  , 0   );	(* red *)
		SetRGB(  5, 170, 0  , 170 );	(* magenta *)
		SetRGB(  6, 170, 85 , 0   );	(* brown *)
		SetRGB(  7, 170, 170, 170 );	(* dark grey *)

		SetRGB(  8, 85 , 85 , 85  );	(* light grey *)
		SetRGB(  9, 85 , 85 , 255 );	(* light blue *)
		SetRGB( 10, 85 , 255, 85  );	(* light green *)
		SetRGB( 11, 85 , 255, 255 );	(* light cyan *)

		SetRGB( 12, 255, 85 , 85  );	(* light red *)
		SetRGB( 13, 255, 85 , 255 );	(* light magenta *)
		SetRGB( 14, 255, 255, 85  );	(* yellow *)
		SetRGB( 15, 255, 255, 255 );	(* bright white *)
	END; (* with *)
	IF NOT Write( SIZE(buffer.header)) THEN
		CloseFile;
		RETURN FALSE;
	END;
	InvertPixelRows(0,Ymax, Colors.BrightWhite);
	FOR y := Ymax TO 0 BY -1 DO
		InvertPixelRows(y,y, Colors.BrightWhite);
		CopyPixelRows(y,1, ADR(buffer.scanLine), SIZE(buffer.scanLine));

		IF NOT Write( SIZE(buffer.scanLine)) THEN
			IF y > 0 THEN
		  	InvertPixelRows(0,y-1, Colors.BrightWhite);
			END;
			CloseFile;
			RETURN FALSE;
		END;
	END;
	CloseFile;
	RETURN TRUE;
END SaveToBMP;


PROCEDURE EnsureReadableText;
BEGIN
  TextMode;
  DisplayOn( TRUE);
END EnsureReadableText;


PROCEDURE TermProc;
BEGIN
  TextMode;
  DisplayOn(TRUE);
  DisposeStateBuffer;
  initialized := FALSE;
END TermProc;


BEGIN  (* module VGAGraphics *)
  fontPtr    := NIL;
  graphicsVideoMode := SupportedMode; (* VESA *)
  initialized := FALSE;
	(* initilize doubled-up bit patterns for TextHoriz: *)
	doubledBits.card[0] := 00300H;  (* 1, 0 *)
	doubledBits.card[1] := 00F0CH;  (* 3, 2 *)
	doubledBits.card[2] := 03330H;  (* 5, 4 *)
	doubledBits.card[3] := 03F3CH;  (* 7, 6 *)
	doubledBits.card[4] := 0C3C0H;  (* 9, 8 *)
	doubledBits.card[5] := 0CFCCH;  (* B, A *)
	doubledBits.card[6] := 0F3F0H;  (* D, C *)
	doubledBits.card[7] := 0FFFCH;  (* F, E *)
END  VGAGraphics.
(* CRC = 57948;105 10 23 12 37 06 *)