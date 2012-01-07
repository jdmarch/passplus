(******************************************************************************)
(*                                                                            *)
(*       MODULA-2    Library                                                  *)
(*                                                                            *)
(*              LOGITECH SA,   CH-1111 Romanel    (Switzerland)               *)
(*              LOGITECH Inc,  Fremont, CA 94555  (USA)                       *)
(*                                                                            *)
(*       Module  :  Strings                           			      *)
(*       Provides primitives for string manipulation     		      *)
(*                                                                            *)
(*       Release :    3.0 - July 87                                           *)
(*                                                                            *)
(*       Copyright (C)  1987 Logitech, All rights reserved                    *)
(*                                                                            *)
(*       Permission is hereby granted to registered users to use or abstract  *)
(*       the following program in the implementation of customized versions.  *)
(*       This permission does not include the right to redistribute the       *)
(*       source code of this program.                                         *)
(*                                                                            *)
(******************************************************************************)
(*$T-*)
(*$R-*)
IMPLEMENTATION MODULE Strings;

FROM SYSTEM IMPORT      CODE, SETREG, AX, BX, CX, DX;

CONST

        EOS     =       0C;

        AL      =       AX;

        CLD     =       0FCH;
        STD     =       0FDH;
        REP     =       0F2H;
        REPNE   =       0F2H;
        REPE    =       0F3H;
        LDS     =       0C5H;
        LES     =       0C4H;
        MOV     =       089H;
        MOVM    =       08BH;
        MOVI    =       0C6H;
        MOVtoBX =       0BBH;
        MOVtoAX =       0B8H;
        CMP     =       03BH;
        CMPIW   =       081H;
        ADD     =        03H;
        SUB     =       02BH;
        RET     =       0CAH;
        SEGES   =       026H;
        PUSHES  =        06H;
        PUSHDS  =       01EH;
        PUSHDX  =       052H;
        POPDX   =       05AH;
        POPBP   =       05DH;
        POPES   =        07H;
        POPDS   =       01FH;
        INCCX   =       041H;
        DECSI   =       04EH;
        DECDI   =       04FH;
        JMP     =       0EBH;
        JNB     =       073H;
        JE      =       074H;
        JNZ     =       075H;
        JNA     =       076H;
        JA      =       077H;
        JG      =       07FH;
        JCXZ    =       0E3H;
        CMPS    =       0A6H;
        MOVS    =       0A4H;
        SCAS    =       0AEH;
        andBP   =       07EH;
        toDI    =       05H;
        AXviaBP =       046H;
        BXviaBP =       05EH;
        SIviaBP =       076H;
        DIviaBP =       07EH;
        AXtoCX  =       0C1H;   (* corresponds to CX,AX *)
        CXtoBX  =       0CBH;   (* corresponds to BX,CX *)
        DXtoCX  =       0D1H;
        DItoAX  =       0C7H;
        DItoBX  =       0FBH;
        DItoSI  =       0FEH;
        SItoDI  =       0F7H;
        BPtoSP  =       0ECH;
        CXandBP =       04EH;
        CXandAX =       0C1H;   (* corresponds to AX,CX *)
        CXandDX =       0D1H;
        BXandAX =       0C3H;   (* corresponds to AX,BX *)
        BPfromBX=       05EH;
        BPfromAX=       046H;
        BPfromCX=       04EH;


PROCEDURE ConstAssign (source          : ARRAY OF CHAR;
                       VAR destination : ARRAY OF CHAR);
BEGIN
  SETREG (CX,Length(source));
  SETREG (AX,HIGH(destination)+1); (* MOV AX,(BP)+10 ; INC AX *)
  CODE (CLD);                   (* CLD     ;mas 20-Jul-87  *)
  CODE (CMP,CXandAX);           (* CMP AX,CX *)
  CODE (JA,2);                  (* JA  2 *)
  CODE (MOV,AXtoCX);            (* MOV CX,AX *)
  CODE (MOV,CXtoBX);            (* MOV BX,CX *)
  CODE (LES,DIviaBP,6);         (* LES DI,(BP)+6 *)
  CODE (JCXZ,5);                (* JCXZ 5 *)
  CODE (LDS,SIviaBP,12);        (* LDS SI,(BP)+12 *)
  CODE (REP,MOVS);              (* REP MOVS *)
  CODE (CMP,BXandAX);           (* CMP AX,BX *)
  CODE (JNA,4);                 (* JNA 4 *)
  CODE (SEGES,MOVI,toDI,0);     (* MOV ES:(DI),00H *)
END ConstAssign;
        
PROCEDURE Assign (VAR source      : ARRAY OF CHAR;
                  VAR destination : ARRAY OF CHAR);
BEGIN
  SETREG (CX,Length(source));
  SETREG (AX,HIGH(destination)+1); (* MOV AX,(BP)+10 ; INC AX *)
  CODE (CLD);                   (* CLD     ;mas 20-Jul-87  *)
  CODE (CMP,CXandAX);           (* CMP AX,CX *)
  CODE (JA,2);                  (* JA  2 *)
  CODE (MOV,AXtoCX);            (* MOV CX,AX *)
  CODE (MOV,CXtoBX);            (* MOV BX,CX *)
  CODE (LES,DIviaBP,6);         (* LES DI,(BP)+6 *)
  CODE (JCXZ,5);                (* JCXZ 5 *)
  CODE (LDS,SIviaBP,12);        (* LDS SI,(BP)+12 *)
  CODE (REP,MOVS);              (* REP MOVS *)
  CODE (CMP,BXandAX);           (* CMP AX,BX *)
  CODE (JNA,4);                 (* JNA 4 *)
  CODE (SEGES,MOVI,toDI,0);     (* MOV ES:(DI),00H *)
END Assign;
        

PROCEDURE Insert (     substr   : ARRAY OF CHAR;
                   VAR str      : ARRAY OF CHAR;
                       inx      : CARDINAL);
VAR
  x,y,z : CARDINAL;
BEGIN
  y:= Length(substr);
  IF y <> 0 THEN
    x:=Length(str);     (* len of destination *)
    IF inx > x THEN
      inx:=x            (* adjust 'inx' to len of 'str' *)
    END;                                
    IF x+y <= HIGH(str) THEN
      str[x+y]:=EOS     (* set EOS at end of sum of strings *)
    END;
    IF y > HIGH(str)+1-inx THEN
      y:=HIGH(str)+1-inx; (* adjust y to remaining len *)
    END;
    IF x > HIGH(str)+1-y  THEN
      z:=HIGH(str)+1-inx-y;
    ELSE
      z:=x-inx;
    END;
    x:=inx+z;

 (*     x = first char in str to be moved                       *)
 (*     y = number of chars to insert                           *)
 (*     z = number of chars after insertion point to move       *)

   SETREG (CX,z);                       (* MOV CX,(BP)-2        *)
                        (* no of chars to move down             *)
   CODE (CLD);                          (* CLD  ;mas 17-Jul-87  *)

   CODE (JCXZ,18);                      (* JCXZ 18              *)

   CODE (LDS,SIviaBP,8);                (* LDS SI,(BP)+8        *)
                        (* addr of 'str'                        *)

   CODE (ADD,SIviaBP,0FAH,DECSI);       (* ADD SI,(BP)-6, DEC SI*)
                        (* SI:=SI + x - 1 = first char to move  *)

   CODE (PUSHDS);                       (* PUSH DS *)
   CODE (POPES);                        (* POP ES *)
   CODE (MOV,SItoDI);                   (* MOV DI,SI *)

   CODE (ADD,DIviaBP,0FCH);             (* ADD DI,(BP)-4        *)
                        (* ES : DI = destination addr moved chars      *)
                        (* source + y = destination             *)

   CODE (STD,REP,MOVS,CLD);             (* STD ; REP MOVS ; CLD *)
                        (* "open" space to insert               *)

   SETREG (CX,y);                       (* MOV CX,(BP)-4 *)
                        (* no of chars to insert                *)

   CODE (JCXZ,11);                      (* JCXZ 11 *)

   CODE (LDS,SIviaBP,14);               (* LDS SI,(BP)+14       *)
                        (* addr of 'substr'                     *)

   CODE (LES,DIviaBP,8);                (* LES DI,(BP)+8        *)
                        (* DI = offset of 'str'                 *)

   CODE (ADD,DIviaBP,6);                (* ADD DI,(BP)+6        *)
                        (* add 'inx' to destination offset      *)

   CODE (REP,MOVS);                     (* REP MOVS *)
  END;
END Insert;


PROCEDURE Delete (VAR str       : ARRAY OF CHAR;
                      inx       : CARDINAL;
                      len       : CARDINAL);
BEGIN
  SETREG (CX,Length(str));      (* CX := no of chars in 'str'   *)

  CODE (CLD);                   (* CLD        ;mas 20-Jul-87    *)

  CODE (CMPIW,andBP,6,0,0);     (* CMP (BP)+6,00H               *)
                        (* test if 'len' = 0                    *)

  CODE (JE,29);                 (* JE 29 *)

  CODE (SUB,BPfromCX,8);        (* SUB CX,(BP)+8                *)
                        (* CX = no of chars after deletion pt.  *)

  CODE (JNA,24);                (* JNA 24                       *)
                        (* string too short, RETURN             *)

  CODE (LES,DIviaBP,10);        (* LES DI,(BP)+10               *)
  CODE (ADD,DIviaBP,8);         (* ADD DI,(BP)+8                *)
                        (* ES : DI = first char to delete       *)

  CODE (SUB,BPfromCX,6);        (* SUB CX,(BP)+6                *)
                        (* CX = no of chars to move to the left *)

  CODE (JNA,9);                 (* JNA 9                        *)
                        (* are there any chars to move ?        *)

  CODE (MOV,DItoSI);            (* MOV SI,DI *)
  CODE (PUSHES);                (* PUSH ES *)
  CODE (POPDS);                 (* POP DS *)

  CODE (ADD,SIviaBP,6);         (* ADD SI,(BP)+6                *)
                        (* DS : SI first char to move           *)

  CODE (REP,MOVS);              (* REP MOVS *)
  CODE (SEGES,MOVI,toDI,0);     (* MOV ES:(DI),00H *)
END Delete;                     


PROCEDURE Pos   (substr : ARRAY OF CHAR;
                 str    : ARRAY OF CHAR) : CARDINAL;
VAR
   i, lsub, ls:CARDINAL;
BEGIN
  lsub := Length(substr);
  ls := Length(str);
  IF  (lsub <> 0)  THEN
    i := 0;
    WHILE i + lsub <= ls DO
      SETREG (CX,lsub);         (* MOV CX,(BP)-4                *)
                        (* CX (counter) = len of 'substr'       *)
      CODE (CLD);               (* CLD          ; mas 20-Jul-87 *)

      CODE (LDS,SIviaBP,6);     (* LDS SI,(BP)+6                *)
                        (* DS : SI = ADR(str)                   *)

      CODE (LES,DIviaBP,12);    (* LES DI,(BP)+12               *)
                        (* ES : DI = ADR(substr)                *)

      CODE (ADD,SIviaBP,0FAH);  (* ADD SI,(BP)-6                *)
                        (* DS : SI = ADR(str[i])                *)

      CODE (REPE,CMPS);         (* REPE CMPS                    *)
                        (* compare 'substr' start at 'str[i]'   *)

      CODE (JNZ,9);             (* JNZ 9                        *)
                        (* jump to INC(i), another WHILE        *)

      CODE (MOVM,AXviaBP,0FAH); (* MOV AX,(BP)-6       AR,870707*)
                        (* current i is RETURN value > AX       *)

      CODE (MOV,BPtoSP);        (* MOV SP,BP                    *)
                        (* simulate M2 FAR RETURN               *)
      CODE (POPBP);             (* POP BP *)
                        (* simulate M2 FAR RETURN               *)
      CODE (RET,12,0);          (* RET 000CH *)
                        (* simulate M2 FAR RETURN               *)

      INC(i);
    END;
  END;
  RETURN HIGH(str)+1            
END Pos;


PROCEDURE  Copy (    str        : ARRAY OF CHAR;
                     inx        : CARDINAL;
                     len        : CARDINAL;
                 VAR result     : ARRAY OF CHAR);
VAR
  x : CARDINAL;
BEGIN
  x:= Length(str);
  IF  (inx < x)  THEN
    IF  ((inx + len) > x)  THEN
      len:= x-inx;
    END;
    IF  (len > (HIGH(result)+1))  THEN
      len:= HIGH(result)+1;
    END; 
    SETREG (CX,len);            (* MOV CX,(BP)+12               *)
                        (* no of chars to copy                  *)

    CODE (CLD);                 (* CLD        ; mas 20-Jul-87   *)

    CODE (LES,DIviaBP,6);       (* LES DI,(BP)+6                *)
                        (* ES : DI = ADR(result)                *)

    CODE (JCXZ,8);              (* JCXZ 8                       *)
                        (* nothing to copy                      *)

    CODE (LDS,SIviaBP,16);      (* LDS SI,(BP)+16               *)
                        (* DS : SI = ADR(str)                   *)

    CODE (ADD,SIviaBP,14);      (* ADD SI,(BP)+14               *)
                        (* DS : SI = ADR(str[inx])              *)

    CODE (REP,MOVS);            (* REP MOVS                     *)
                        (* do the copy                          *)

    SETREG (CX,len);            (* MOV CX,(BP)+12               *)
                        (* load len again                       *)

    CODE (CMP,CXandBP,10);      (* CMP CX,(BP)+10               *)
                        (* EOS to write, or result full ?       *)

    CODE (JA,4);                (* JA 4                         *)
                        (* skip writing of EOS                  *)

    CODE (SEGES,MOVI,toDI,0)    (* MOV ES:(DI),00H              *)
                        (* write EOS into result                *)

  ELSE  (* 'inx' points after end of string *)
    CODE (LES,DIviaBP,6);       (* LES DI,(BP)+6                *)
                        (* ES : DI = ADR(result)                *)

    CODE (SEGES,MOVI,toDI,0);   (* MOV ES:(DI),00H              *)
                        (* write EOS into result                *)

  END;
END Copy; 


PROCEDURE Concat (    s1        : ARRAY OF CHAR;
                      s2        : ARRAY OF CHAR;
                  VAR result    : ARRAY OF CHAR);
BEGIN
  Assign(s1,result);
  Insert(s2,result,Length(s1))
END Concat;


PROCEDURE Length (VAR str       : ARRAY OF CHAR) : CARDINAL;
BEGIN
  SETREG (CX,HIGH(str)+1);      (* MOV CX,(BP)+10 ; ADD CX,0001H *)     
  SETREG (AL,EOS);              (* MOV AL,00H *)        
  CODE (CLD);                   (* CLD            ; mas 20-Jul-87 *)
  CODE (LES,DIviaBP,6);         (* LES DI,(BP)+6 *)
  CODE (REPNE,SCAS);            (* REPNE SCAS *)
  CODE (JNZ,1);			(* JNE 1          ; IF not found NUL, skip*)
  CODE (DECDI);                 (* DEC DI         ; else DEC DI *)
  CODE (MOVM,DItoAX);           (* MOV AX,DI      AR,870707 *)
  CODE (SUB,BPfromAX,6);        (* SUB AX,(BP)+6  AR,870707 *)     
  CODE (MOV,BPtoSP);            (* MOV SP,BP *)
  CODE (POPBP);                 (* POP BP *)
  CODE (RET,6,0);               (* RET 0006H *)
END Length;

PROCEDURE CompareStr (s1, s2 : ARRAY OF CHAR) : INTEGER;
BEGIN
  SETREG (DX,Length(s2));
  CODE (PUSHDX);                (* PUSH DX *)
  SETREG (CX,Length(s1));
  CODE (POPDX);                 (* POP DX *)    
  CODE (CLD);                   (* CLD          ; mas 20-Jul-87 *)
  CODE (MOVtoAX,0,0);           (* MOV AX,0000H   AR,870707 *)  
  CODE (CMP,CXandDX);           (* CMP DX,CX *)
  CODE (JE,12);                 (* JE 12 *)
  CODE (JA,5);                  (* JA 5 *)
  CODE (MOVtoAX,0FFH,0FFH);     (* MOV AX,FFFFH   AR,870707 *)
  CODE (JMP,5);                 (* JMP 5 *)
  CODE (MOV,DXtoCX);            (* MOV CX,DX *)
  CODE (MOVtoAX,1,0);           (* MOV AX,0001H   AR,870707 *)
  CODE (INCCX);                 (* INC CX *)
  CODE (LES,DIviaBP,6);         (* LES DI,(BP)+6 *)
  CODE (LDS,SIviaBP,12);        (* LDS SI,(BP)+12 *)
  CODE (REPE,CMPS);             (* REPE CMPS *)
  CODE (JCXZ,10);               (* JCXZ 10 *)

(*  CODE (JG,5);                  (* JG 5 *)    bug 861124.2CH  *)
  CODE (JA,5);                  (* JA 5 *)   (* alg June 24, 87 *)

  CODE (MOVtoAX,0FFH,0FFH);     (* MOV AX,FFFFH   AR,870707 *)
  CODE (JMP,3);                 (* JMP 3 *)
  CODE (MOVtoAX,1,0);           (* MOV AX,0001H   AR,870707 *)
  CODE (MOV,BPtoSP);            (* MOV SP,BP *)
  CODE (POPBP);                 (* POP BP *)
  CODE (RET,12,0);              (* RET 000CH *)
END CompareStr;


END Strings.
