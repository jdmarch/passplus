MODULE TestTot;
(*
Copyright (c) Delta Software, 1994. All rights reserved.
System:     PASS PLUS
Last Edit:  November 18, 1994 3:09 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  

Revision History:

*)
IMPORT DebugPMD;
FROM SYSTEM IMPORT ADDRESS,ADR, SETREG, GETREG, CODE, AX, DX, CX, DS, SI;
IMPORT Random;

CONST
  Count = 500;

PROCEDURE TotDifs( bufAddr : ADDRESS; count : CARDINAL) : LONGINT;
  (* Note: uses 386 32-bit registers. See SumBuf.ASM for source. *)
BEGIN
  SETREG( DS, bufAddr.SEGMENT);    (* invariant *)
  SETREG( SI, bufAddr.OFFSET);
  SETREG( CX, count);

  CODE( 066H,033H,0DBH);             (* XOR EBX,EBX                       *)
  CODE( 066H,033H,0D2H);             (* XOR EDX,EDX                       *)
  CODE( 0ADH);                       (* LODSW; first sample to AX         *)
  CODE( 049H);                       (* DEC CX                            *)
  
  CODE( 08BH,0D8H);                  (* toploop: MOV BX, AX ; prev sample *)
  CODE( 0ADH);                       (* LODSW  ; next sample to AX        *)
  CODE( 02BH,0D8H);                  (* SUB BX, AX                        *)

  CODE( 079H,002H);                  (* JNS SHORT absval                  *)
  CODE( 0F7H,0DBH);                  (* NEG BX                            *)

  CODE( 066H,003H,0D3H);             (* absval: ADD EDX, EBX              *)
  CODE( 0E2H,0F2H);                  (* LOOP toploop                      *)
  CODE( 08BH,0C2H);                  (* MOV AX,DX    ; low word in AX     *)
  CODE( 066H,0C1H,0EAH,010H);        (* SHR EDX,16   ; high word in DX    *)

  CODE( 0C9H);                       (* LEAVE                             *)
  CODE( 0C2H,006H,000H);             (* RET 6                             *)
  RETURN 0L;
END TotDifs;

VAR
  i, samp, prev : CARDINAL;
  buf : ARRAY [0..Count] OF CARDINAL;
  tot1, tot2 : LONGINT;

BEGIN (* module temp *) 
  tot1 := 0L;
  FOR i := 0 TO Count DO
    samp := Random.RandomCard( 4095);
    buf[i] := samp;
    IF i # 0 THEN
      INC(tot1, ABS(INTEGER(prev) - INTEGER(samp)));
    END;
    prev := samp;
  END;

  tot2 := TotDifs( ADR(buf), Count+1);
  IF tot1 # tot2 THEN
    HALT;
  END;
END TestTot.
(* CRC = 99999; 99 99 99 99 99 99 *)

