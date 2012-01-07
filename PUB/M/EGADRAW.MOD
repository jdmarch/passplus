IMPLEMENTATION MODULE EGADRAW;
(*************************************************************************)
(*  Copyright 1987, Dr. Joseph Patlak                                    *)
(*                  Department of Physiology and Biophysics              *)
(*                  University of Vermont                                *)
(*                  Burlington, VT 05405                                 *)
(*                  (802) 656-2552                                       *)
(*                                                                       *)
(*    Permission is granted for the use of this material, in whole or in *)
(*  part, for any educational or non-profit purpose.  Those wishing to   *)
(*  use these programs for commercial purposes should contact the author *)
(*  for permission.                                                      *)
(*                                                                       *)
(*    This work was supported, in part, by grants from the American      *)
(*  Heart Association, and from the National Institutes of Health.       *)
(*  Dr. Patlak is an Established Investigator of the AHA.                *)
(*************************************************************************)
 
FROM MathLib0 IMPORT real,entier;
FROM SYSTEM IMPORT SWI,DOSCALL,AX,BX,CX,DX,SI,DI,ES,DS,
                   ADR,ADDRESS,GETREG,SETREG,CODE;
 
VAR chrset: ADDRESS;
 
(*********************************************************)
PROCEDURE DOSCOLOR(color: PaintColor): CARDINAL;
(*This procedure allows easy reordering of the color sequence in the TYPE
  PaintColor so that increasing ordinal values cause, for example a spectral
  progression of colors.  *)
 
BEGIN
  CASE color OF
        black: RETURN 0|
        blue:  RETURN 1|
        green: RETURN 2|
        cyan:  RETURN 3|
        red:   RETURN 4|
        magenta: RETURN 5|
        brown: RETURN 6|
        white: RETURN 7|
        gray:  RETURN 8|
        ltblue:  RETURN 9|
        ltgreen: RETURN 10|
        ltcyan:  RETURN 11|
        ltred:   RETURN 12|
        ltmagenta: RETURN 13|
        yellow:  RETURN 14|
        whitewhite: RETURN 15;
   END;
END DOSCOLOR;
 
 
(*********************************************************)
PROCEDURE dot(X,Y: CARDINAL);
VAR LOCx,LOCy,J,K,LOCpage: CARDINAL;
 
    BEGIN
      LOCx:=X; LOCy:=CARDINAL(height)-1-Y; LOCpage:=page*256;
      J:=DOSCOLOR(color);
      IF mode=invert THEN J:=J+128 END;
      J:=J+3072;
      SETREG(AX,J);
      SETREG(BX,LOCpage);
      SETREG(DX,LOCy);
      SETREG(CX,LOCx);
      SWI(16);
    END dot;
 
 
(******************************************************)
PROCEDURE gap(X,Y: CARDINAL);
VAR LOCx,LOCy,J,LOCpage: CARDINAL;
 
    BEGIN
      LOCx:=X; LOCy:=CARDINAL(height)-1-Y; LOCpage:=page*256;
      J:=DOSCOLOR(backgroundColor);
      IF mode=replace THEN
        J:=J+3072;
        SETREG(AX,J);
        SETREG(BX,LOCpage);
        SETREG(DX,LOCy);
        SETREG(CX,LOCx);
        SWI(16);
      END;
    END gap;
 
 
(******************************************************)
PROCEDURE circle(X0,Y0,R: INTEGER);
   CONST C1=400B;  C2=200B;  C3= 142B;
   VAR X,Y: INTEGER;
(* This routine is adapted from that given by N. Wirth on page 118 of
Programming in Modula-2, Third edition.  The Ratio C2/C3 is the aspect
ratio of the display screen, 1.31 on my Amdek 722 display*)
 
BEGIN
  R:=R*C2; X:=R; Y:=0; R:=R-1;
  REPEAT dot(X DIV C3 + X0, Y DIV C2 + Y0);
   X:= X - Y DIV C1; Y:= Y + X DIV C1;
  UNTIL (X>=R) & (Y<=0)
END circle;
 
 
(*********************************************************)
PROCEDURE line(n,d: INTEGER);
(*length, N,of diag element is delta (x or y); direction is degrees:=d*45*)
 
VAR dx,dy,x,y,len: INTEGER;
 
BEGIN
  d:=d MOD 8;
  CASE d OF
    0: dx:=1; dy:=0|
    1: dx:=1; dy:=1|
    2: dx:=0; dy:=1|
    3: dx:=-1; dy:=1|
    4: dx:=-1; dy:=0|
    5: dx:=-1; dy:=-1|
    6: dx:=0; dy:=-1|
    7: dx:=1; dy:=-1
  END;
 
  IF dx=0  THEN         (*vertical line*)
      y:=0;
      WHILE y<n DO
          y:=y+1;
          Py:=Py+dy;
          IF Py<0 THEN Py:=0 END;
          IF Py>height-1 THEN Py:=height-1 END;
          dot(Px,Py);
        END
 
  ELSIF dy=0 THEN       (*horizontal line*)
         x:=0;
         WHILE x<n DO
            x:=x+1;
            Px:=Px+dx;
            IF Px<0 THEN Px:=0 END;
            IF Px>width-1 THEN Px:=width-1 END;
            dot(Px,Py);
           END;
 
  ELSE             (* must be diagonal if not V or H *)
        x:=0;
        WHILE x<n DO
           x:=x+1;
           Px:=Px+dx;
           Py:=Py+dy;
           IF Px<0 THEN Px:=Px+width-1 END;
           IF Py<0 THEN Py:=Py+height-1 END;
           dot(Px,Py);
          END;
   END;
  END line;
 
 
(**********************************)
PROCEDURE area(c: CARDINAL; x,y,w,h: INTEGER);
VAR PAGE,COLOR,function: CARDINAL;
 
(*Many thanks to John T. Cockerham for his suggestion to use the EGA's
set/reset registers for writing colors to the screen.  For his
original discussion see "Pixel Alignment of EGA Fonts", PC Tech Journal,
Jan.87*)
 
BEGIN
  CASE mode OF
     invert: function:=24|
     replace: function:=0|
     add: function:=16|
     erase: function:=8;
  END;
 
  SETREG(BX,function);
  CODE(                 (*  SET DATA ROTATE REGISTER FOR FUNCTION *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,003H,         (*  MOV     AL,03    *)
     088H,0DCH,         (*  MOV     AH,BL    *)
     0EFH);             (*  OUT     DX,AX    *)
 
   CODE(
     0BAH,0C4H,003H,
     0B8H,002H,00FH,
     0EFH);            (* SET MAP MASK TO ALLOW ALL MAPS *)
 
 
  COLOR:=DOSCOLOR(color);
  SETREG(BX,COLOR);
  CODE(                 (* SET/RESET REG-->COLOR, THEN ENABLE ALL  *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,000H,         (*  MOV     AL,00    *)
     088H,0DCH,         (*  MOV     AH,BL    *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,001H,00FH,    (*  MOV     AX,0F01  *)
     0EFH);             (*  OUT     DX,AX    *)
 
 
 
  PAGE:=page;
  SETREG(AX,x); SETREG(DX,w); SETREG(CX,y); SETREG(SI,h); SETREG(BX,c);
  SETREG(DI,PAGE);
   CODE(
  053H,052H,056H,0BAH,000H,000H,0BBH,080H,002H,0F7H,0F3H,052H,
  08BH,0C1H,0BBH,05EH,001H,0BAH,000H,000H,0F7H,0F3H,04BH,0F7H,
  0DAH,003H,0D3H,058H,0BBH,000H,000H,083H,0FFH,000H,074H,003H,
  0BBH,000H,008H,081H,0C3H,000H,0A0H,08EH,0C3H,0B3H,008H,0F6H,
  0F3H,08BH,0C8H,08BH,0C2H,0BBH,050H,000H,0F7H,0E3H,0B7H,000H,
  08AH,0D9H,003H,0C3H,08BH,0F8H,08AH,0CDH,05EH,05AH,05BH,08AH,
  0E3H,052H,050H,051H,057H,0F6H,0D9H,080H,0C1H,008H,0B5H,000H,
  051H,0B0H,000H,0D2H,0C8H,03BH,0D1H,072H,042H,0D0H,0C4H,0D0H,
  0D0H,0E2H,0FAH,0E8H,05BH,000H,0E8H,065H,000H,059H,02BH,0D1H,
  074H,045H,072H,012H,088H,0E0H,0E8H,04CH,000H,047H,083H,0EAH,
  008H,072H,007H,0E8H,050H,000H,074H,033H,0EBH,0F3H,083H,0C2H,
  008H,08AH,0CAH,0B5H,000H,0B0H,000H,090H,0D2H,0C0H,0D2H,0C4H,
  0D0H,0CCH,0D0H,0D8H,0E2H,0FAH,0E8H,028H,000H,0E8H,032H,000H,
  0EBH,015H,090H,059H,0D0H,0C4H,0D0H,0D0H,0FEH,0C9H,04AH,075H,
  0F7H,0D0H,0C0H,0E2H,0FCH,0E8H,011H,000H,0E8H,01BH,000H,05FH,
  059H,058H,05AH,04EH,074H,01BH,083H,0EFH,050H,0D0H,0C4H,0EBH,
  088H,052H,050H,086H,0C4H,0BAH,0CEH,003H,0B0H,008H,0EFH,058H,
  05AH,0C3H,026H,08AH,005H,026H,088H,005H,0C3H,090H);
 
(* The routine coded above results from the assembly and linkage of the
    following .ASM file
 
QUICK_AREA PROC NEAR
AREAFILL:  PUSH    BX
           PUSH    DX
           PUSH    SI
           MOV     DX,0000         ;X/640   MOD--> DX
           MOV     BX,0280
           DIV     BX
           PUSH    DX              ;SAVE IT AWAY
           MOV     AX,CX           ;Y/350   MOD -->DX
           MOV     BX,015DH        ;
           MOV     DX,0000
           DIV     BX
           DEC     BX
           NEG     DX              ;349-DX --> DX
           ADD     DX,BX           ;(y OFFSET FROM TOP)
           POP     AX              ;AX NOW HAS X OFFSET
           MOV     BX,0000
           CMP     DI,+00          ;DI HAS PAGE
           JZ      PAGE0
           MOV     BX,0800         ;A000 FOR PAGE 0
PAGE0:     ADD     BX,0A000         ;A800 FOR PAGE 1
           MOV     ES,BX           ;SEGMENT FOR BUFFER
           MOV     BL,08
           DIV     BL              ;X DIV 8 GIVES BYTE OF ROW
           MOV     CX,AX           ;BIT VAL --> CH; BYTE-->CL
           MOV     AX,DX           ;AX NOW HAS Y
           MOV     BX,0050         ;Y*50 GIVES OFFSET INTO BUF
           MUL     BX              ;OFFSET-->AX
           MOV     BH,00           ;BYTE VAL-->BX
           MOV     BL,CL           ;
           ADD     AX,BX           ;OFFSET + BYTE--->FINAL ADDR.
           MOV     DI,AX           ;ADDR ---->DI
           MOV     CL,CH           ;BIT VAL --> CL
           POP     SI              ;SI:=HEIGHT
           POP     DX              ;DX:=WIDTH
           POP     BX              ;BX:=COLOR/PATTERN;
           MOV     AH,BL           ;PATTERN -->AH
 
                ;PRIME LOOP TO DO ONE ROW
 
DOROW:     PUSH    DX              
           PUSH    AX
           PUSH    CX
           PUSH    DI
           NEG     CL              ;BIT VAL FROM OTHER DIRECTION
           ADD     CL,08
           MOV     CH,00
           PUSH    CX              ;SAVE IT
           MOV     AL,0            ;START WITH BLANKS
           CMP     DX,CX           ;IS WIDTH < 8-BIT VAL
           JB      ALSOLAST            ;NO: GO ON.
ROTATE1:   ROL     AH,1            ;OTHERWISE ROTATE BACK
           RCL     AL,1            ;ROTATE PATTERN INTO IT
           LOOP    ROTATE1
           CALL MASKSET
           CALL WRITEVAL
           POP     CX              ;RECOVER # ROTATED
           SUB     DX,CX           ;SUBTRACT IT FROM WIDTH TOTAL
           JZ      ENDROW          ;IF ZERO THEN DONE
 
                      ;MAIN LOOP--EACH BYTE FILLED WITH 8 BITS OF PATTERN
 
MAINFILL:  MOV AL,AH
           CALL MASKSET
MAINL:     INC     DI              ;NEXT BYTE
           SUB     DX,+08          ;NEXT WIDTH
           JB      LASTONE         ;IF <0 THEN LAST ONE
           CALL WRITEVAL
           JZ      ENDROW          ;IF DX=0 THEN DONE
           JMP     MAINL           ;ELSE LOOP BACK FOR ANOTHER BYTE
 
                    ; ROUTINE FOR LAST BYTE IN SERIES
 
LASTONE:   ADD     DX,+08          ;GET BACK # BITS REMAINING
           MOV     CL,DL           ;INTO CL
           MOV     CH,00           ;WITH 0 ABOVE IN CH
           MOV     AL,0
           ROL     AH,CL           ;ROTATE PATTERN
ROTATE2:   ROR     AH,1            ;BACK ONE BIT FOR PATTERN
           RCR     AL,1            ;ROTATE ONE BIT INTO DATA
           LOOP    ROTATE2         ;LOOP UNTIL DONE
           CALL MASKSET
           CALL WRITEVAL
           JMP     ENDROW          ;DONE
 
                 ; ROUTINE IF FIRST BYTE IS LAST BYTE
 
ALSOLAST:  POP     CX              ;RECOVER BIT VAL
ALLP:      ROL     AH,1            ;ROTATE PATTERN BACK
           RCL     AL,1            ;ROTATE IT INTO DATA
           DEC     CL              ;COUNT DOWN BIT COUNT
           DEC     DX              ;KEEP COUNT OF WIDTH
           JNZ     ALLP            ;IF WIDTH = 0 THEN DONE
ROTATE3:   ROL     AL,1            ;ROTATE BACK
           LOOP    ROTATE3         ;FOR REMAINING BIT COUNTS
           CALL MASKSET
           CALL WRITEVAL
ENDROW:    POP     DI              ;RECOVER START BUF LOC
           POP     CX              ;   "      "   BIT LOC
           POP     AX              ;   "      "   PATTERN
           POP     DX              ;   "      "   WIDTH
           DEC     SI              ;DECREMENT HEIGHT
           JZ      ALLDONE         ;IF ZERO THEN DONE
           SUB     DI,+50          ;DI-50 GIVES VAL AT NEW ROW
           ROL     AH,1            ;ROTATE PATTERN ONE BIT
>           JMP     DOROW           ;BACK TO REPEAT
MASKSET:   PUSH DX
           PUSH AX
           XCHG AL,AH
           MOV DX,3CEH
           MOV AL,8
           OUT DX,AX
           POP AX
           POP DX
           RET
WRITEVAL:  MOV AL,ES:[DI]         ;WRITEVAL ROUTINE ASSUMING
           MOV ES:[DI],AL         ;THAT MAP MASK AND MODE SET
           RET
ALLDONE:   NOP
 
QUICK_AREA ENDP      *)
 
 
 
  CODE(                 (* SET/RESET REG-->0, THEN DISABLE ALL  *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,000H,         (*  MOV     AL,00    *)
     088H,000H,         (*  MOV     AH,BL    *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,001H,000H,    (*  MOV     AX,1     *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,008H,0FFH,    (*  MOV     AX,8FF   *)
     0EFH);             (*  OUT     DX,AX   BIT MASK REMOVED  *)
END area;
 
 
 
(*********************************************************)
PROCEDURE clear;
VAR I: CARDINAL;
    colr: PaintColor;
    mod: PaintMode;
BEGIN
  colr:=color;
  color:=backgroundColor;
  mod:=mode;
  mode:=replace;
  area(255,0,0,width,height);
  mode:=mod;
  color:=colr;
END clear;
 
 
 
 
(*********************************************************)
PROCEDURE Write(ch: CHAR);
 
VAR CurLetter: ADDRESS;
    I,J: CARDINAL;
    X,Y,K,L: INTEGER;
 
BEGIN
 IF (CharHeight=1) AND (CharWidth=1) AND NOT Sideways THEN
   Rite(ch);
 ELSE
   CurLetter:=chrset+(14*ORD(ch)+13);
   X:=Px;  Y:=Py;
   FOR I:= 1 TO 14 DO
    FOR K:= 1 TO CharHeight DO
     FOR J:= 7 TO 0 BY -1 DO
      FOR L:=1 TO CharWidth DO
       IF J IN BITSET(CurLetter^) THEN
         dot(X,Y) ELSE gap(X,Y) END;
       IF Sideways THEN
         IF Up THEN INC(Y) ELSE DEC(Y) END;
        ELSE INC(X) END;
      END;
     END;
     IF Sideways THEN
       IF Up THEN
         Y:=Y-8*CharWidth;
         DEC(X);
       ELSE
         Y:=Y+8*CharWidth;
         INC(X);
       END;
     ELSE
       X:=X-8*CharWidth;
       INC(Y);
     END;
    END;
    DEC(CurLetter,1);
   END;
   IF Sideways THEN
     IF Up THEN Py:=Py+8*CharWidth ELSE Py:=Py-8*CharWidth END;
    ELSE Px:=Px+8*CharWidth END;
 END;
END Write;
 
 
 
(*********************************************************)
PROCEDURE Rite(ch: CHAR);
VAR PAGE,function,COLOR,BYTE1,BIT,SEG,OFS: CARDINAL;
    Y:INTEGER;
 
BEGIN
  Y:=height-1-Py;
  BYTE1:=(50H * Y) + (Px DIV 8);
  BIT:=8-(Px MOD 8);
  SEG:=chrset.SEGMENT;
  OFS:=chrset.OFFSET+ORD(ch)*14+13;
 
  CASE mode OF
     invert: function:=24|
     replace: function:=0|
     add: function:=16|
     erase: function:=8;
  END;
 
  SETREG(BX,function);
  CODE(                 (*  SET DATA ROTATE REGISTER FOR FUNCTION *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,003H,         (*  MOV     AL,03    *)
     088H,0DCH,         (*  MOV     AH,BL    *)
     0EFH);             (*  OUT     DX,AX    *)
 
   CODE(
     0BAH,0C4H,003H,
     0B8H,002H,00FH,
     0EFH);            (* SET MAP MASK TO ALLOW ALL MAPS *)
 
  IF mode=replace THEN  (*paint on 8x14 of background color*)
     COLOR:=DOSCOLOR(backgroundColor);
     SETREG(BX,COLOR);
     CODE(                 (* SET/RESET REG-->COLOR, THEN ENABLE ALL  *)
        0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
        0B0H,000H,         (*  MOV     AL,00    *)
        088H,0DCH,         (*  MOV     AH,BL    *)
        0EFH,              (*  OUT     DX,AX    *)
        0B8H,001H,00FH,    (*  MOV     AX,0F01  *)
        0EFH);             (*  OUT     DX,AX    *)
 
 
     IF page=1 THEN PAGE:=0A800H ELSE PAGE:=0A000H END;
     SETREG(ES,PAGE);
     SETREG(DI,BYTE1);
     SETREG(CX,BIT );
     CODE(
         0BBH,00EH,000H,    (*MOV     BX,000E   *)
         0B8H,0FFH,000H,    (*MOV     AX,00FF   *)
         0D3H,0C0H,         (*ROL     AX,CL     *)
         0E8H,017H,000H,    (*CALL    0122      *)
         080H,0F9H,008H,    (*CMP     CL,8      *)
         074H,009H,         (*JZ      119       *)
         086H,0E0H,         (*XCHG    AL,AH     *)
         047H,              (*INC     DI        *)
         0E8H,00CH,000H,    (*CALL    0122      *)
         086H,0E0H,         (*XCHG    AL,AH     *)
         04FH,              (*DEC     DI        *)
         083H,0EFH,050H,    (*SUB     DI,+50    *)
         04BH,              (*DEC     BX        *)
         075H,0E9H,         (*JNZ     0108      *)
         0EBH,012H,         (*JMP     0133      *)
         090H,              (*NOP               *)
         052H,              (*PUSH    DX        *)
         050H,              (*PUSH    AX        *)
         0BAH,0CEH,003H,    (*MOV     DX,03CE   *)
         0B0H,008H,         (*MOV     AL,08     *)
         0EFH,              (*OUT     DX,AX     *)
         026H,              (*ES:               *)
         08AH,005H,         (*MOV     AL,[DI]   *)
         026H,              (*ES:               *)
         088H,005H,         (*MOV     [DI],AL   *)
         058H,              (*POP     AX        *)
         05AH,              (*POP     DX        *)
         0C3H,              (*RET               *)
         090H);             (*NOP               *)
  END;
 
 
  COLOR:=DOSCOLOR(color);
  SETREG(BX,COLOR);
  CODE(                 (* SET/RESET REG-->COLOR, THEN ENABLE ALL  *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,000H,         (*  MOV     AL,00    *)
     088H,0DCH,         (*  MOV     AH,BL    *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,001H,00FH,    (*  MOV     AX,0F01  *)
     0EFH);             (*  OUT     DX,AX    *)
 
 
  IF page=1 THEN PAGE:=0A800H ELSE PAGE:=0A000H END;
  SETREG(ES,PAGE);
  SETREG(DS,SEG);
  SETREG(SI,OFS);
  SETREG(DI,BYTE1);
  SETREG(CX,BIT );
  CODE(
         0BBH,00EH,000H,      (*MOV     BX,000E    *)
         0B4H,000H,           (*MOV     AH,00      *)
         08AH,004H,           (*MOV     AL,[SI]    *)
         0D3H,0C0H,           (*ROL     AX,CL      *)
         0E8H,018H,000H,      (*CALL    0124       *)
         080H,0F9H,008H,      (*CMP     CL,8       *)
         074H,009H,           (*JZ      11A        *)
         086H,0E0H,           (*XCHG    AL,AH      *)
         047H,                (*INC     DI         *)
         0E8H,00DH,000H,      (*CALL    0124       *)
         086H,0E0H,           (*XCHG    AL,AH      *)
         04FH,                (*DEC     DI         *)
         083H,0EFH,050H,      (*SUB     DI,+50     *)
         04EH,                (*DEC     SI         *)
         04BH,                (*DEC     BX         *)
         075H,0E2H,           (*JNZ     0103       *)
         0EBH,012H,           (*JMP     0135       *)
         090H,                (*NOP                *)
         052H,                (*PUSH    DX         *)
         050H,                (*PUSH    AX         *)
         0BAH,0CEH,003H,      (*MOV     DX,03CE    *)
         0B0H,008H,           (*MOV     AL,08      *)
         0EFH,                (*OUT     DX,AX      *)
         026H,                (*ES:                *)
         08AH,005H,           (*MOV     AL,[DI]    *)
         026H,                (*ES:                *)
         088H,005H,           (*MOV     [DI],AL    *)
         058H,                (*POP     AX         *)
         05AH,                (*POP     DX         *)
         0C3H,                (*RET                *)
         090H);               (*NOP                *)
 
  CODE(                 (* SET/RESET REG-->0, THEN DISABLE ALL  *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,000H,         (*  MOV     AL,00    *)
     088H,000H,         (*  MOV     AH,BL    *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,001H,000H,    (*  MOV     AX,1     *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,008H,0FFH,    (*  MOV     AX,8FF   *)
     0EFH);             (*  OUT     DX,AX   BIT MASK REMOVED  *)
 
     Px:=Px+8;
 
END Rite;
 
 
 
 
(*********************************************************)
PROCEDURE WriteString(s: ARRAY OF CHAR);
VAR i: CARDINAL;
 
BEGIN
 IF (CharHeight=1) AND (CharWidth=1) AND NOT Sideways THEN
  i:=0;
  WHILE (i<=HIGH(s)) AND (ORD(s[i])#0) DO
    Rite(s[i]);
    INC(i);
  END
 ELSE
   i:=0;
   WHILE (i<=HIGH(s)) AND (ORD(s[i])#0) DO
    Write(s[i]);
    INC(i);
   END
 END;
END WriteString;
 
 
 
 
 
(*********************************************************)
PROCEDURE STEPX(Xmax,Ymax,len,rem,dir,step: INTEGER);
VAR remsum,addlen: INTEGER;
 
BEGIN
  addlen:=len+1;
  remsum:=0;
  WHILE Px # Xmax DO
    remsum:=remsum+rem;
    IF remsum >= 10000 THEN
       line(addlen,dir);
       remsum:=remsum - 10000;
       Px := Px + step
    ELSE
       line(len,dir);
       Px := Px + step
    END;
  END;
  len:=ABS(Py-Ymax);
  line(len,dir);
END STEPX;
 
 
 
 
(*********************************************************)
PROCEDURE STEPY(Xmax,Ymax,len,rem,dir,step: INTEGER);
VAR remsum,addlen: INTEGER;
 
BEGIN
  addlen:=len+1;
  remsum:=0;
  WHILE Py # Ymax DO
    remsum:=remsum+rem;
    IF remsum >= 10000 THEN
       line(addlen,dir);
       remsum:=remsum - 10000;
       Py := Py + step
    ELSE
       line(len,dir);
       Py := Py + step
    END;
  END;
  len:=ABS(Px-Xmax);
  line(len,dir);
END STEPY;
 
 
(****************************************************************)
PROCEDURE AnyLine(X1,Y1,X2,Y2: INTEGER);
VAR dx,dy,step: INTEGER;
    len,rem,dir: INTEGER;
 
BEGIN
  Px := X1;  Py := Y1;
  dx := X2-X1; dy := Y2-Y1;
  IF dx = 0 THEN
    IF dy=0 THEN RETURN ELSIF dy<0 THEN dir:=6 ELSE dir:=2 END;
    len:=ABS(dy);
    line(len,dir);
    RETURN
  END;
 
  IF dy = 0 THEN
    IF dx<0 THEN dir:=4 ELSE dir:=0 END;
    len:=ABS(dx);
    line(len,dir);
    RETURN
  END;
 
  IF ABS(dx) > ABS(dy) THEN
     IF dx<0 THEN dir:=4 ELSE dir:=0 END;
     IF dy<0 THEN step:=-1 ELSE step:=1 END;
     len := ABS(dx DIV dy);    rem := ABS(dx MOD dy);
     IF rem # 0 THEN rem := (10000 DIV ABS(dy)) * rem END;
     STEPY(X2,Y2,len,rem,dir,step)
 
  ELSIF ABS(dx) < ABS(dy) THEN
     IF dy<0 THEN dir:=6 ELSE dir:=2 END;
     IF dx<0 THEN step:=-1 ELSE step:=1 END;
     len := ABS(dy DIV dx);   rem := ABS(dy MOD dx);
     IF rem # 0 THEN rem := (10000 DIV ABS(dx)) * rem END;
     STEPX(X2,Y2,len,rem,dir,step)
 
  ELSE
     IF dx>0 THEN
        IF dy>0 THEN dir:=1 ELSE dir:=7 END;
     ELSE
        IF dy>0 THEN dir:=3 ELSE dir:=5 END;
     END;
     line(ABS(dx),dir)
  END
END AnyLine;
 
 
 
 
 
(*********************************************************)
PROCEDURE DispBuf(VAR Buf: BUFFER; GainFact: CARDINAL);
VAR DATADDR: ADDRESS;
    OFS,SEG,BYTE1,REGA: CARDINAL;
    Y,I: INTEGER;
    BIT1: BITSET;
    FIRST: REAL;
    PAGE,COLOR,function: CARDINAL;
 
BEGIN
(*$R-*)
  DATADDR:=ADR(Buf);
  OFS:=DATADDR.OFFSET;
  SEG:=DATADDR.SEGMENT;
  FIRST:=real(Buf[1])-2048.0;
  FOR I:=1 TO GainFact DO FIRST:=FIRST * 2.0 END;
  FIRST := FIRST/256.0;
  Y:=height-1-Py-entier(FIRST+0.5);
  BYTE1:=(50H * Y) + (Px DIV 8);
  BIT1:={}; INCL(BIT1,7 - (Px MOD 8));
  REGA:=GainFact*256 + CARDINAL(BIT1);
(*$R+*)
  CASE mode OF
     invert: function:=24|
     replace: function:=0|
     add: function:=16|
     erase: function:=8;
  END;
 
  SETREG(BX,function);
  CODE(                 (*  SET DATA ROTATE REGISTER FOR FUNCTION *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,003H,         (*  MOV     AL,03    *)
     088H,0DCH,         (*  MOV     AH,BL    *)
     0EFH);             (*  OUT     DX,AX    *)
 
   CODE(
     0BAH,0C4H,003H,
     0B8H,002H,00FH,
     0EFH);            (* SET MAP MASK TO ALLOW ALL MAPS *)
 
 
  COLOR:=DOSCOLOR(color);
  SETREG(BX,COLOR);
  CODE(                 (* SET/RESET REG-->COLOR, THEN ENABLE ALL  *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,000H,         (*  MOV     AL,00    *)
     088H,0DCH,         (*  MOV     AH,BL    *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,001H,00FH,    (*  MOV     AX,0F01  *)
     0EFH);             (*  OUT     DX,AX    *)
 
 
  IF page=1 THEN PAGE:=0A800H ELSE PAGE:=0A000H END;
  SETREG(ES,PAGE);
  SETREG(DS,SEG);
  SETREG(SI,OFS);
  SETREG(DI,BYTE1);
  SETREG(AX,REGA);
  CODE(
     08BH,014H,08AH,0CCH,081H,0EAH,000H,008H,0D3H,0E2H,080H,0C6H,
     080H,090H,083H,0C6H,002H,0B9H,0FFH,000H,051H,08BH,01CH,08AH,
     0CCH,081H,0EBH,000H,008H,0D3H,0E3H,080H,0C7H,080H,090H,02AH,
     0F7H,08AH,0CEH,08AH,0F7H,073H,013H,0F6H,0D9H,0FEH,0C1H,0E8H,
     02BH,000H,0E8H,035H,000H,0FEH,0C9H,074H,016H,083H,0EFH,050H,
     0EBH,0F1H,0FEH,0C1H,0E8H,01AH,000H,0E8H,024H,000H,0FEH,0C9H,
     074H,005H,083H,0C7H,050H,0EBH,0F1H,0D0H,0C8H,073H,001H,047H,
     083H,0C6H,002H,059H,0E2H,0BAH,0EBH,017H,090H,052H,050H,086H,
     0C4H,0BAH,0CEH,003H,0B0H,008H,0EFH,058H,05AH,0C3H,050H,026H,
     08AH,005H,026H,088H,005H,058H,0C3H,090H);
 
 
(* The routine coded above results from the assembly and linkage of the
    following .ASM file
 
QUICK_BUF  PROC NEAR
START:     MOV DX,[SI]
           MOV CL,AH
           SUB DX,800H
           SHL DX,CL
           ADD DH,80H
           ADD SI,2
           MOV CX,0FFH
MAIN:      PUSH CX
           MOV BX,[SI]
           MOV CL,AH
           SUB BX,800H
           SHL BX,CL
           ADD BH,80H
           SUB DH,BH
           MOV CL,DH
           MOV DH,BH
           JNB DOWN
           NEG CL
           INC CL
XEC1:      CALL MASKSET
           CALL WRITEVAL
           DEC CL
           JZ OUT
           SUB DI,50H
           JMP XEC1
DOWN:      INC CL
XEC2:      CALL MASKSET
           CALL WRITEVAL
           DEC CL
           JZ OUT
           ADD DI,50H
           JMP XEC2
OUT:       ROR AL,1
           JNC OVER1
           INC DI
OVER1:     ADD SI,2
           POP CX
           LOOP MAIN
           JMP ALLDONE
MASKSET:   PUSH DX
           PUSH AX
           XCHG AL,AH
           MOV DX,3CEH
           MOV AL,8
           OUT DX,AX
           POP AX
           POP DX
           RET
WRITEVAL:  MOV AL,ES:[DI]         ;WRITEVAL ROUTINE ASSUMING
           MOV ES:[DI],AL         ;THAT MAP MASK AND MODE SET
           RET
ALLDONE:   NOP
 
QUICK_BUF ENDP  *)
 
 
  CODE(                 (* SET/RESET REG-->0, THEN DISABLE ALL  *)
     0BAH,0CEH,003H,    (*  MOV     DX,03CE  *)
     0B0H,000H,         (*  MOV     AL,00    *)
     088H,000H,         (*  MOV     AH,BL    *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,001H,000H,    (*  MOV     AX,1     *)
     0EFH,              (*  OUT     DX,AX    *)
     0B8H,008H,0FFH,    (*  MOV     AX,8FF   *)
     0EFH);             (*  OUT     DX,AX   BIT MASK REMOVED  *)
 
END DispBuf;
 
 
 
 
 
(*********************************************************)
PROCEDURE HiRes;
BEGIN
  SETREG(AX,90H);
  SWI(16);
END HiRes;
 
 
 
 
 
(*********************************************************)
PROCEDURE Alpha;
BEGIN
  SETREG(AX,3);
  SWI(16);
END Alpha;
 
 
 
 
 
(*********************************************************)
PROCEDURE FontInfo(VAR addr: ADDRESS);
VAR ofs,seg: CARDINAL;
BEGIN
  CODE(
        0B8H,030H,011H,      (*MOV     AX,1130  *)
        0B7H,002H,           (*MOV     BH,02    *)
        055H,                (*PUSH    BP       *)
        0CDH,010H,           (*INT     10       *)
        089H,0EBH,           (*MOV     BX,BP    *)
        05DH);               (*POP     BP       *)
   GETREG(BX,ofs);
   GETREG(ES,seg);
   addr.OFFSET:=ofs;
   addr.SEGMENT:=seg;
END FontInfo;
 
 
(*********************************************************)
PROCEDURE DisplayPage(PageNo: CARDINAL);
VAR Page: CARDINAL;
BEGIN
  page:=PageNo MOD 2;
  Page:=(PageNo MOD 2) + 1280;
  SETREG(AX,Page);
  SWI(16);
END DisplayPage;
 
 
 
(*********************************************************)
(*********************************************************)
(*********************************************************)
BEGIN
  width:=640; height:=350;
  Px:=0; Py:=0;
  Sideways:=FALSE; Up:=TRUE;
  CharWidth:=1; CharHeight:=1;
  mode:=replace;
  color:=ltblue;
  backgroundColor:=blue;
  page:=0;
  FontInfo(chrset)
END EGADRAW.

