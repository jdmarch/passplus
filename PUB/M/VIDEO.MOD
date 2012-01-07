IMPLEMENTATION MODULE Video;

    (* IBM Video Routines.  (c) 1986 Andrew Layman,
                            All Rights Reserved.
    *)


FROM SYSTEM IMPORT WORD, CODE, ADDRESS, GETREG, SETREG, SWI;

FROM System IMPORT RegAX, RegBX, RegCX, RegDX, RegES;



   (* Don't change these, or the CODE stuff may stop working. *)

(*$S-*)  (* No stack check. *)
(*$R-*)  (* No range check. *)
(*$T-*)  (* No pointer? check. *)


    (* WARNING -- These routines all assume that VideoAddress.OFFSET = 0. *)



CONST
    BIOSSetCursorType        =  0100H;
    BIOSSetCursorPosition    =  0200H;
    BIOSGetCursorPosition    =  0300H;
    BIOSVideoInterrupt       =  10H;

CONST
    maxrow = 24;             (* Rows are 0 through 24. *)
    maxcol = 79;             (* Columns are 0 through 79. *)

VAR
    Reprogrammed6845 : BOOLEAN;
    CurrentCursorType : CARDINAL;







PROCEDURE GetImageLineFast(x:CARDINAL; y:CARDINAL; Count:CARDINAL;
                           Line : ADDRESS);
VAR
    m, yx, i, len : CARDINAL;
BEGIN
    len := Count;
    IF (len = 0) THEN RETURN; END;

    yx := ((80*y) + x) * 2;                       (*  Offset on screen. *)


        (* AX <- Screen segment, DX <- I/O Port. *)

    SETREG(RegAX, VideoAddress.SEGMENT );
    SETREG(RegDX, VideoPort );

        (* Push the DS Register for safety. *)

    CODE( 01EH );            (* PUSH DS                               *)

        (*  ES:DI -----points to------> Line.
            DS:SI -----points to------> Screen.  *)

    CODE( 8BH, 4EH, 0FEH,    (* MOV  CX, [BP-2]   Length              *)
          8BH, 76H, 0FAH,    (* MOV  SI, [BP-6]   Screen offset       *)
          8BH, 7EH, 06H,     (* MOV  DI, [BP+6]   Dest   offset       *)
          8BH, 5EH, 08H,     (* MOV  BX, [BP+8]   Dest   segment      *)
          8EH, 0C3H,         (* MOV  ES, BX                           *)
          8EH, 0D8H );       (* MOV  DS, AX       Source segment      *)

        (*  Copy from screen to Line during retrace intervals.
            Because we are doing word moves, and the IBM CGA board
            doesn't give the retrace warning early enough, there
            may be some snow on the left edge of the screen on
            some driven screens.  If this bothers you,
            change the word moves to byte moves, here, and in all
            the other "fast" routines. *)

    CODE( 0FCH,              (* CLD               Clear direction.    *)
          0ECH,              (* IN AL, DX         Check video status  *)
          0D0H, 0C8H,        (* ROR AL, 1                             *)
          72H, 0FBH,         (* JB -4                                 *)
          0FAH,              (* CLI               Interrupts off      *)
          0ECH,              (* IN AL, DX         Check video status  *)
          0D0H, 0C8H,        (* ROR AL, 1          wait until retrace *)
          73H, 0FBH,         (* JNB -4             starts.            *)
          0ADH,              (* LODSW             Load word.          *)
          0ABH,              (* STOSW             Store word.         *)
          0FBH,              (* STI               Interrupts on.      *)
          0E2H, 0F0H );      (* LOOP -16          Loop back for next. *)

    CODE (1FH );             (* POP  DS                               *)

END GetImageLineFast;






PROCEDURE PutImageLineFast(x:CARDINAL; y:CARDINAL; Count:CARDINAL;
                           Line : ADDRESS);
VAR
    m, yx, i, len : CARDINAL;
BEGIN
    len := Count;
    IF (len = 0) THEN RETURN; END;

    yx := ((80*y) + x) * 2;                       (*  Offset on screen. *)


        (* AX <- Screen segment, DX <- I/O Port. *)

    SETREG(RegAX, VideoAddress.SEGMENT );
    SETREG(RegDX, VideoPort );

        (* Push the DS Register for safety. *)

    CODE( 01EH );            (* PUSH DS                               *)

        (*  ES:DI -----points to------> Screen.
            DS:SI -----points to------> Line.    *)

    CODE( 8BH, 4EH, 0FEH,    (* MOV  CX, [BP-2]   Length              *)
          8BH, 7EH, 0FAH,    (* MOV  DI, [BP-6]   Screen offset       *)
          8BH, 76H, 06H,     (* MOV  SI, [BP+6]   Dest   offset       *)
          8BH, 5EH, 08H,     (* MOV  BX, [BP+8]   Dest   segment      *)
          8EH, 0DBH,         (* MOV  DS, BX                           *)
          8EH, 0C0H );       (* MOV  ES, AX       Source segment      *)

        (*  Copy from Line to screen during retrace intervals. *)

    CODE( 0FCH,              (* CLD               Clear direction.    *)
          0ECH,              (* IN AL, DX         Check video status  *)
          0D0H, 0C8H,        (* ROR AL, 1                             *)
          72H, 0FBH,         (* JB -4                                 *)
          0FAH,              (* CLI               Interrupts off      *)
          0ECH,              (* IN AL, DX         Check video status  *)
          0D0H, 0C8H,        (* ROR AL, 1          wait until retrace *)
          73H, 0FBH,         (* JNB -4             starts.            *)
          0ADH,              (* LODSW             Load word.          *)
          0ABH,              (* STOSW             Store word.         *)
          0FBH,              (* STI               Interrupts on.      *)
          0E2H, 0F0H );      (* LOOP -16          Loop back for next. *)

    CODE (1FH );             (* POP  DS                               *)

END PutImageLineFast;








    (* PutStringWithAttribute -- Display the string on the screen with the
                                 absolute attribute indicated by "a".  This
                                 is specific to IBM PC type computers, and 
                                 avoids use of the vidctrl array. *)


PROCEDURE PutStringWithAttributeFast  ( VAR s : ARRAY OF CHAR;
                                            x : CARDINAL;
                                            y : CARDINAL;
                                            a : BITSET );
VAR
    m, yx, i, len : CARDINAL;
BEGIN
    len := ORD(s[0]);
    IF (len = 0) THEN RETURN
    ELSIF (len > HIGH(s)) OR (x > maxcol) OR (y > maxrow) THEN HALT
    END;

    m := maxcol + 1 - x;
    IF (len > m) THEN len := m; END;              (*  Maximum length   *)
    yx := ((80*y) + x) * 2;                       (*  Offset on screen. *)
    m := CARDINAL(a);                             (*  Video Attribute. *)



        (* ES <- Screen segment, DX <- I/O Port. *)

    SETREG(RegES, VideoAddress.SEGMENT );
    SETREG(RegDX, VideoPort );

        (*  Push DS.
            SI <-- Offset for source.
            Push Source segment.
        *)


    CODE( 01EH );            (* PUSH DS                               *)

    CODE( 8AH, 66H, 0F8H,    (* MOV  AH, [BP-8]   Video Attr.         *)
          8BH, 4EH, 0FEH,    (* MOV  CX, [BP-2]   Length              *)
          8BH, 7EH, 0FAH,    (* MOV  DI, [BP-6]   Screen offset       *)
          8BH, 76H, 0CH,     (* MOV  SI, [BP+0C]  Source offset       *)
          46H,               (* INC  SI             (Skip count)      *)
          8BH, 5EH, 0EH,     (* MOV  BX, [BP+0E]  Source segment      *)
          8EH, 0DBH      );  (* MOV  DS, BX                           *)

    CODE( 0FCH,              (* CLD               Clear direction.    *)
          0ECH,              (* IN AL, DX         Check video status  *)
          0D0H, 0C8H,        (* ROR AL, 1                             *)
          72H, 0FBH,         (* JB -4                                 *)
          0FAH,              (* CLI               Interrupts off      *)
          0ECH,              (* IN AL, DX         Check video status  *)
          0D0H, 0C8H,        (* ROR AL, 1          wait until retrace *)
          73H, 0FBH,         (* JNB -4             starts.            *)
          0ACH,              (* LODSB             Load character.     *)
          0ABH,              (* STOSW             Store it.           *)
          0FBH,              (* STI               Interrupts on.      *)
          0E2H, 0F0H );      (* LOOP -16          Loop back for next. *)

    CODE (1FH );             (* POP  DS                               *)

END PutStringWithAttributeFast;










    (* PutStringWithAttribute -- Display the string on the screen with the
                                 absolute attribute indicated by "a".  This
                                 is specific to IBM PC type computers, and 
                                 avoids use of the vidctrl array. *)


PROCEDURE PutStringWithAttributeClean ( VAR s : ARRAY OF CHAR;
                                            x : CARDINAL;
                                            y : CARDINAL;
                                            a : BITSET );
VAR
    m, yx, i, len : CARDINAL;
BEGIN
    len := ORD(s[0]);
    IF (len = 0) THEN RETURN
    ELSIF (len > HIGH(s)) OR (x > maxcol) OR (y > maxrow) THEN HALT
    END;

    m := maxcol + 1 - x;
    IF (len > m) THEN len := m; END;              (*  Maximum length   *)

    yx := ((y*0100H) + x);                        (*  (y,x) position. *)

        (* Write the characters. *)

    i := 1;
    WHILE (i <= len) DO

            (* Set cursor position. *)

        SETREG(RegDX,yx);           (* Row, Column *)
        SETREG(RegBX,0);            (* Page        *)
        SETREG(RegAX,0200H);        (* SetCursorPosition *)
        SWI(BIOSVideoInterrupt);    (* Call the ROM BIOS *)

            (* Write a character. *)

        m := 0900H  + ORD(s[i]);       (* Function 9 (write), char *)
        SETREG(RegCX,1);
        SETREG(RegBX,a);               (* Page 0, attribute *)
        SETREG(RegAX,m);
        SWI(BIOSVideoInterrupt);

        INC(i);
        INC(yx);
    END;

END PutStringWithAttributeClean;





PROCEDURE GetImageLineClean(x:CARDINAL; y:CARDINAL; Count:CARDINAL;
                            Line : ADDRESS);
VAR
    m, yx, i, len, AttrChar : CARDINAL;
    TargetArray : POINTER TO ARRAY [0..79] OF CARDINAL;
BEGIN
    len := Count;
    IF (len = 0) THEN RETURN; END;

    yx := ((y*0100H) + x);                        (*  (y,x) position. *)


    TargetArray := Line;

    i := 0;
    WHILE (i < len) DO

            (* Set cursor position. *)

        SETREG(RegDX,yx);           (* Row, Column *)
        SETREG(RegBX,0);            (* Page        *)
        SETREG(RegAX,0200H);        (* SetCursorPosition *)
        SWI(BIOSVideoInterrupt);    (* Call the ROM BIOS *)

            (* Read a character. *)

        SETREG(RegBX,0);               (* Page 0 *)
        SETREG(RegAX,0800H);           (* Function 8, (write) *)
        SWI(BIOSVideoInterrupt);
        GETREG(RegAX,AttrChar);

        TargetArray^[i] := AttrChar;

        INC(i);
        INC(yx);
    END;

END GetImageLineClean;








PROCEDURE PutImageLineClean(x:CARDINAL; y:CARDINAL; Count:CARDINAL;
                            Line : ADDRESS);
VAR
    m, yx, i, len, AttrChar, Attr, Char : CARDINAL;
    TargetArray : POINTER TO ARRAY [0..79] OF CARDINAL;
BEGIN
    len := Count;
    IF (len = 0) THEN RETURN; END;

    yx := ((y*0100H) + x);                        (*  (y,x) position. *)

    TargetArray := Line;

    i := 0;
    WHILE (i < len) DO

            (* Set cursor position. *)

        SETREG(RegDX,yx);           (* Row, Column *)
        SETREG(RegBX,0);            (* Page 0      *)
        SETREG(RegAX,0200H);        (* SetCursorPosition *)
        SWI(BIOSVideoInterrupt);    (* Call the ROM BIOS *)

            (* Write an attribute and character. *)

        AttrChar := TargetArray^[i];
        Attr     := AttrChar DIV 100H;
        Char     := AttrChar MOD 100H;

        m := 0900H  + Char;            (* Function 9 (write), char *)
        SETREG(RegCX,1);               (* Count of chars to write. *)
        SETREG(RegBX,Attr);            (* Page 0, attribute *)
        SETREG(RegAX,m);               (* Function 9 (write), char *)
        SWI(BIOSVideoInterrupt);

        INC(i);
        INC(yx);
    END;

END PutImageLineClean;







    (*  MakeTone  -- Make a noise on the speaker. *)

PROCEDURE MakeTone  ( Pitch, Duration : CARDINAL );
BEGIN
    SETREG(RegDX, Pitch);
    SETREG(RegBX, Duration);
    CODE( 0E4H, 061H,        (*  IN  AL, 61H  ;Input Control from speaker port. *)
          050H,              (*  PUSH AX      ;Save on stack                    *)
                             (*TONEMORE:                                        *)
          024H, 0FCH,        (*  AND AL, 0FCH ;Turn off bits 0 and 1.           *)
          0E6H, 061H,        (*  OUT 61H, AL  ;Speaker off pulse.               *)
          08BH, 0CAH,        (*  MOV CX,  DX  ;Time for tone half cycle         *)
                             (*TONE1:                                           *)
          0E2H, 0FEH,        (*  LOOP TONE1   ;Kill time                        *)
          00CH, 002H,        (*  OR  AL, 2    ;Turn on bit 1.                   *)
          0E6H, 061H,        (*  OUT 61H, AL  ;Speaker on pulse.                *)
          08BH, 0CAH,        (*  MOV CX,  DX  ;Time for tone half cycle         *)
                             (*TONE2:                                           *)
          0E2H, 0FEH,        (*  LOOP TONE2   ;Kill time                        *)
          04BH,              (*  DEC BX       ;Count down the duration.         *)
          075H, 0EDH,        (*  JNZ TONEMORE ;If BX <> 0, keep cycling         *)
          058H,              (*  POP AX       ;Restore speaker/KB port value.   *)
          0E6H, 061H );      (*  OUT 61H, AL  ;Send value out.                  *)
END MakeTone;







    (*  StopBlinking  --   Alter the setting of the Motorola 6845 video
                           controller so that the high order bit of the
                           video attribute byte controls the intensity
                           of the background instead of blinking.  This
                           only works on the color controller card. *)


PROCEDURE StopBlinking;
BEGIN
    Reprogrammed6845 := TRUE;
    CODE ( 1EH,            (* PUSH DS         Save Data Segment       *)
           0B8H, 40H, 00,  (* MOV AX,  0040   Get BIOS Data Segment   *)
           08EH, 0D8H,     (* MOV DS,  AX                             *)
           8BH, 3EH,10H, 0,(* MOV  DI, EQUIP FLAG  Read DIP switches  *)
           81H,0E7H,30H, 0,(* AND  DI, 30H         Isolate CRT        *)
           83H, 0FFH, 30H, (* CMP  DI, 30H         Skip if Mono Card  *)
           74H, 0CH,       (* JE   +12                                *)
           0A0H, 65H, 00H, (* MOV AL, [65]    Load the video attr.byte*)
           24H,  0DFH,     (* AND AL, DF      Remove blink bit        *)
           0BAH, 0D8H, 3,  (* MOV DX, 3D8     Output port address     *)
           0EEH,           (* OUT DX, AL      Output the new vid.attr.*)
           0A2H, 65H, 00H, (* MOV [65], AL    Save vid. attr. byte    *)
           1FH   );        (* POP DS          Restore data segment    *)
END StopBlinking;










PROCEDURE GetCursorType ( VAR CursorType : CARDINAL );
BEGIN
    CursorType := CurrentCursorType;
END GetCursorType;










PROCEDURE SetCursorType ( CursorType : CARDINAL );
BEGIN
    CASE CursorType OF
        0:   (* Off *)
                    SETREG(RegCX, 1406H );     (* Scan lines 20 - 6 *)
                    SETREG(RegAX, WORD(BIOSSetCursorType) );
                    SWI( BIOSVideoInterrupt );
      | 1:   (* Underline *)
                            (*  Turn cursor so that it shows as an underline. *)
                            (*  This code looks into the memory used by the IBM ROM
                                BIOS to determine the type of video interface card that
                                is installed.  The correct cursor scan lines depend on
                                the type of card.  See the IBM Technical Reference
                                Manual, interrupt 10.  Incidently, early model PCs
                                have an error in the BIOS that prevents us from merely
                                reading the original scan line values from location
                                40:60--it isn't always there!
                            *)
                    CODE( 01EH,              (* PUSH DS                               *)
                          0B8H, 40H, 00H,    (* MOV  AX, DATA                         *)
                          8EH, 0D8H,         (* MOV  DS, AX                           *)
                          0B8H, 07H, 06H,    (* MOV  AX, COLOR CURSOR                 *)
                          8BH, 3EH, 10H, 00H,(* MOV  DI, EQUIP FLAG                   *)
                          81H, 0E7H, 30H, 0H,(* AND  DI, 30H                          *)
                          83H, 0FFH, 30H,    (* CMP  DI, 30H                          *)
                          75H, 03H,          (* JNE  +3                               *)
                          0B8H, 0CH, 0BH,    (* MOV  AX, B & W CURSOR                 *)
                          1FH,               (* POP  DS                               *)
                          8BH, 0C8H,         (* MOV  CX, AX                           *)
                          0B8H, 00H, 01H );  (* MOV  AX, SET CURSOR TYPE              *)
                    SWI( BIOSVideoInterrupt );
      | 2:  (* Block *)
                            (*  Turn cursor so that it shows as a block. *)
                            (*  This code looks into the memory used by the IBM ROM
                                BIOS to determine the type of video interface card that
                                is installed.  The correct cursor scan lines depend on
                                the type of card.  See the IBM Technical Reference
                                Manual, interrupt 10.
                            *)
                    CODE( 01EH,              (* PUSH DS                               *)
                          0B8H, 40H, 00H,    (* MOV  AX, DATA                         *)
                          8EH, 0D8H,         (* MOV  DS, AX                           *)
                          0B8H, 05H, 01H,    (* MOV  AX, COLOR CURSOR                 *)
                          8BH, 3EH, 10H, 00H,(* MOV  DI, EQUIP FLAG                   *)
                          81H, 0E7H, 30H, 0H,(* AND  DI, 30H                          *)
                          83H, 0FFH, 30H,    (* CMP  DI, 30H                          *)
                          75H, 03H,          (* JNE  +3                               *)
                          0B8H, 09H, 02H,    (* MOV  AX, B & W CURSOR                 *)
                          1FH,               (* POP  DS                               *)
                          8BH, 0C8H,         (* MOV  CX, AX                           *)
                          0B8H, 00H, 01H );  (* MOV  AX, SET CURSOR TYPE              *)
                    SWI( BIOSVideoInterrupt );
        ELSE HALT;
    END;

        (* Record it. *)

    CurrentCursorType := CursorType;

        (* If the 6845 is supposed to be non-blinking, make sure that
           it still is non-blinking.  Sometimes DOS or other memory-
           resident programs reset it. *)

    IF (Reprogrammed6845) THEN
        StopBlinking;
    END;

END SetCursorType;










PROCEDURE GetCursorLocation ( VAR X, Y : CARDINAL );
VAR
    CursorYX : CARDINAL;
BEGIN
    SETREG(RegBX, WORD(0)     );
    SETREG(RegAX, WORD(BIOSGetCursorPosition) );
    SWI( BIOSVideoInterrupt );
    GETREG(RegDX,CursorYX);
    X := CursorYX MOD 100H;
    Y := CursorYX DIV 100H;
END GetCursorLocation;






PROCEDURE SetCursorLocation ( X, Y : CARDINAL );
VAR
    CursorYX : WORD;
BEGIN
    CursorYX :=  WORD( ( Y * 100H ) + X );
    SETREG(RegDX, CursorYX    );
    SETREG(RegBX, WORD(0)     );
    SETREG(RegAX, WORD(BIOSSetCursorPosition) );
    SWI( BIOSVideoInterrupt );
    (* SetCursorType(CurrentCursorType); *)
END SetCursorLocation;






PROCEDURE InitializeVideoHardware(     Blink : BOOLEAN;
                                       Clean : BOOLEAN  );
VAR
    ES, DX        : CARDINAL;
BEGIN
        (* Turn off any of our video tricks. *)

    TerminateVideoHardware;

        (* ES <- Screen segment, DX <- I/O Port. *)
    CODE( 01EH,              (* PUSH DS                               *)
          0B8H, 40H, 00H,    (* MOV  AX, DATA                         *)
          8EH, 0D8H,         (* MOV  DS, AX                           *)
          0B8H, 00H, 0B8H,   (* MOV  AX, COLOR CARD ADDRESS           *)
          8BH, 3EH, 10H, 00H,(* MOV  DI, EQUIP FLAG                   *)
          81H, 0E7H, 30H, 0H,(* AND  DI, 30H                          *)
          83H, 0FFH, 30H,    (* CMP  DI, 30H                          *)
          75H, 03H,          (* JNE  +3                               *)
          0B8H, 00H, 0B0H,   (* MOV  AX, B & W CARD ADDRESS           *)
          08BH, 16H, 63H, 0H,(* MOV  DX, ADDR_6845                    *)
          83H, 0C2H, 06H,    (* ADD  DX, 6                            *)
          1FH,               (* POP  DS                               *)
          8EH, 0C0H  );      (* MOV  ES, AX                           *)
    GETREG(RegES,ES);
    GETREG(RegDX,DX);
    VideoAddress.SEGMENT := ES;
    VideoAddress.OFFSET  := 0;
    VideoPort            := DX;

    IF (Clean) THEN
        PutStringWithAttribute := PutStringWithAttributeClean;
        GetImageLine := GetImageLineClean;
        PutImageLine := PutImageLineClean;
    ELSE
        PutStringWithAttribute := PutStringWithAttributeFast;
        GetImageLine := GetImageLineFast;
        PutImageLine := PutImageLineFast;
        IF (NOT Blink) THEN
            StopBlinking;
        END;
    END;

    SetCursorType(CurrentCursorType);
    SetCursorLocation(0,0);

END InitializeVideoHardware;







PROCEDURE TerminateVideoHardware;
BEGIN
    SetCursorType(1);   (* Turn the cursor back on. *)

    IF (NOT Reprogrammed6845) THEN
        RETURN;
    END;

        (*  Enable the blink function of the 6845 controller chip. *)
    CODE ( 1EH,            (* PUSH DS         Save Data Segment       *)
           0B8H, 40H, 00,  (* MOV AX,  0040   Get BIOS Data Segment   *)
           08EH, 0D8H,     (* MOV DS,  AX                             *)
           8BH, 3EH,10H, 0,(* MOV  DI, EQUIP FLAG  Read DIP switches  *)
           81H,0E7H,30H, 0,(* AND  DI, 30H         Isolate CRT        *)
           83H, 0FFH, 30H, (* CMP  DI, 30H         Skip if Mono Card  *)
           74H, 0CH,       (* JE   +12                                *)
           0A0H, 65H, 00H, (* MOV AL, [65]    Load the video attr.byte*)
           0CH,  020H,     (* OR  AL, 20      Set blink bit           *)
           0BAH, 0D8H, 3,  (* MOV DX, 3D8     Output port address     *)
           0EEH,           (* OUT DX, AL      Output the new vid.attr.*)
           0A2H, 65H, 00H, (* MOV [65], AL    Save vid. attr. byte    *)
           1FH   );        (* POP DS          Restore data segment    *)

    Reprogrammed6845 := FALSE;

END TerminateVideoHardware;




BEGIN
    Reprogrammed6845 := FALSE;
    CurrentCursorType := 1; (* Underline *)
    InitializeVideoHardware(TRUE,TRUE);
END Video.
              