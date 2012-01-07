MODULE SpecSim;
(*
Copyright (c) Delta Software, 1993
System:     Kohl Spec software
Last Edit:  September 9, 1993 10:09 AM 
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
  September 6, 1993 - new
  September 8, 1993 - make more robust to survive unplugging cable (as
    part of testing SPEC1.
  September 9, 1993 - accept control-R as a "SND" command.
*)
IMPORT Terminal;
IMPORT Serial, SerTest;

TYPE 
  CommandStr = ARRAY [0..3] OF CHAR;

CONST
  ControlR = 22C;

VAR
  input   : ARRAY [0..10] OF CHAR;
  ch      : CHAR;
  absorb  : ARRAY [0..10] OF CHAR;
  Port    : CARDINAL;
  random  : CARDINAL;

PROCEDURE Command( cmd : CommandStr) : BOOLEAN;
  (* check if input line starts with these 3 chars. *)
  (* first char of line is in "ch", the rest is in "input". *)
BEGIN (* procedure Command *)
  IF (cmd[0] # ch ) OR
     (cmd[1] # input[0]) OR
     (cmd[2] # input[1])
  THEN
    RETURN FALSE
  END; (* if ch *)
  RETURN TRUE;
END Command; (* procedure *)


PROCEDURE ReturnAbsorbance() : BOOLEAN;
BEGIN (* procedure ReturnAbsorbance *)
  (* randomize last digit of absorbence value. *)
  random := (random * 221 + 1) MOD 256;
  absorb[4] := CHR( ORD("0") + random MOD 10);
  IF NOT Serial.WriteLine(  Port, absorb) THEN
    Terminal.WriteString("Write error. Restarting");
    Terminal.WriteLn;
    RETURN FALSE
  END; (* if NOT *)
  RETURN TRUE;
END ReturnAbsorbance; (* procedure *)


PROCEDURE ReadWaveLength;
  VAR
    hun, ten : CHAR;
BEGIN (* procedure ReadWaveLength *)
  hun := input[3];
  ten := input[4];
  IF hun = "5" THEN
    IF ten= "6" THEN
      absorb := "0.100";
    ELSE
      absorb := "0.300";
    END; (* if input *)
  ELSE
    IF ten = "4" THEN
      absorb := "0.100";
    ELSE
      absorb := "0.200";
    END; (* if input *)
  END; (* if input *)
END ReadWaveLength; (* procedure *)


PROCEDURE WriteStringEOL( str : ARRAY OF CHAR);
BEGIN (* procedure WriteStringEOL *)
  Terminal.WriteString( str);
  Terminal.WriteLn;
END WriteStringEOL; (* procedure *)


BEGIN (* module SpecSim *) 
  Port := 1;
  random := 123;
  absorb := "9.999";
  IF NOT Serial.InitPort( Port, Serial.B1200 + Serial.N81) THEN
    RETURN;
  END; (* if NOT *)
  LOOP
    Serial.ClearInput( Port);
    LOOP
      WHILE NOT SerTest.ReadyToRead() DO
        SerTest.EscapeCheck;
      END; (* while NOT *)
      IF NOT Serial.ReadChar(  Port, ch) THEN
        WriteStringEOL("Read error. Restarting");
        EXIT;
      END; (* if NOT *)
      Terminal.Write(ch);
      IF ch = ControlR THEN
        IF NOT ReturnAbsorbance() THEN
          EXIT;
        END; (* if NOT *)
      ELSE
        WHILE NOT SerTest.ReadyToRead() DO
          SerTest.EscapeCheck;
        END; (* while NOT *)
        IF NOT Serial.ReadLine(  Port, input) THEN
          WriteStringEOL("Read error. Restarting");
          EXIT;
        END; (* if NOT *)
        WriteStringEOL(input);
        IF Command("GTO") THEN
          ReadWaveLength;
        ELSIF Command("SND") THEN
          IF NOT ReturnAbsorbance() THEN
            EXIT;
          END; (* if NOT *)
        END; (* if Command *)
      END; (* if ch *)
      IF NOT Serial.WriteLine(  Port, "OK") THEN
        WriteStringEOL( "Write error. Restarting");
        EXIT;
      END; (* if NOT *)
    END; (* loop  *)
  END; (* loop  *)
END SpecSim. (* module *)
(* CRC = 44540; 93 09 07 00 57 32 *)

