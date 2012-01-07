MODULE SpecSim;
(*
Copyright (c) Delta Software, 1993
System:     Kohl Spec software
Last Edit:  September 7, 1993 12:57 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Rough simulation of some commands of the Spectronic 301,
  for use in testing Spec1.MOD. (This program will run on
  a simulation computer connected to the Spec1 computer with
  a null modem cable.)

  Wait for serial input, respond "OK" to valid cmds, except to "SND" command,
  when first send a number. When "GTO" command, remember the number
  for use in making up appropriate SND response.

Revision History:
  September 6, 1993 = new
*)
IMPORT Terminal;
IMPORT Serial, SerTest;

TYPE 
  CommandStr = ARRAY [0..3] OF CHAR;

VAR
  input   : ARRAY [0..10] OF CHAR;
  absorb  : ARRAY [0..10] OF CHAR;
  Port    : CARDINAL;
  random  : CARDINAL;

PROCEDURE Command( cmd : CommandStr) : BOOLEAN;
  (* check if input line starts with these 3 chars. *)
  VAR
    i : CARDINAL;
BEGIN (* procedure Command *)
  FOR i := 0 TO 2 DO
    IF cmd[i] # input[i] THEN
      RETURN FALSE;
    END; (* if cmd *)
  END; (* for i *)
  RETURN TRUE;
END Command; (* procedure *)



BEGIN (* module SpecSim *) 
  Port := 1;
  random := 123;
  IF NOT Serial.InitPort( Port, Serial.B1200 + Serial.N81) THEN
    RETURN;
  END; (* if NOT *)
  Serial.ClearInput( Port);
  LOOP
    WHILE NOT SerTest.ReadyToRead() DO
      SerTest.EscapeCheck;
    END; (* while NOT *)
    SerTest.ReadLine( input);
    Terminal.WriteString(input); Terminal.WriteLn;
    IF Command("GTO") THEN
      IF input[4] = "5" THEN
        IF input[5] = "6" THEN
          absorb := "  0.10";
        ELSE
          absorb := "  0.30";
        END; (* if input *)
      ELSE
        IF input[5] = "4" THEN
          absorb := "  0.10";
        ELSE
          absorb := "  0.20";
        END; (* if input *)
      END; (* if input *)
    ELSIF Command("SND") THEN
      (* randomize last digit of absorbence value. *)
      random := (random * 221 + 1) MOD 256;
      absorb[5] := CHR( ORD("0") + random MOD 10);
      SerTest.WriteLine( absorb);
    END; (* if Command *)
    SerTest.WriteLine( "OK");
  END; (* loop  *)

END SpecSim. (* module *)
(* CRC = 44540; 93 09 07 00 57 32 *)

