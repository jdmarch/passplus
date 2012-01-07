IMPLEMENTATION MODULE SerTest;
(*
Copyright (c) Delta Software, 1993
System:     PASS PLUS
Last Edit:  September 6, 1993 11:38 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Routines for testing serial port module Serial.MOD.

Revision History:
  September 5, 1993 - new
  September 6, 1993 - add ReadChar, ReadyToRead, WriteChar, EscapeCheck,
    SetPort.
    Make ReadyToRead check for escape key to terminate test program.
*)
IMPORT Terminal, CardinalIO, ErrorCode, Serial;

CONST
  Escape   = 33C;

VAR
  Port : INTEGER;
  flush: BOOLEAN;
  Baud : CARDINAL;


PROCEDURE Params;
  VAR
    ch : CHAR;
    baud : INTEGER;
    str : ARRAY [0..5] OF CHAR;
BEGIN (* procedure Params *)
  (* use Terminal instead of Parameter or InOut to avoid any linked REALs *)
  Terminal.WriteString( "Com port (1-4): ");
  REPEAT
    Terminal.Read( ch);
    Port := ORD(ch) - ORD("0");
  UNTIL (Port >= 1) AND (Port <= 4);
  Terminal.Write( ch);
  Terminal.WriteLn;

  Terminal.WriteString( "Baud rate: 3,1,2, or 9: ");
  LOOP
    Terminal.Read( ch);
    CASE ch OF
        "3" : str := "300";  Baud := Serial.B300;  EXIT;
      | "1" : str := "1200"; Baud := Serial.B1200; EXIT;
      | "2" : str := "2400"; Baud := Serial.B2400; EXIT;
      | "9" : str := "9600"; Baud := Serial.B9600; EXIT;
      ELSE ;
    END; (* case ch *)
  END; (* loop  *)
  Terminal.WriteString( str);
  Terminal.WriteLn;

  Terminal.WriteString( "Flush serial input? ");
  REPEAT
    Terminal.Read( ch);
    ch    := CAP(ch);
    flush := ch="Y"
  UNTIL flush OR (ch="N");
  Terminal.Write( ch);
  Terminal.WriteLn;
END Params; (* procedure *)


PROCEDURE Start( VAR port : CARDINAL);
  (* Asks user/command line for com port and other params.
     Inits modem, returns port number. *)
  VAR
    flush : BOOLEAN;
BEGIN (* procedure Start *)
  Params;
  port := Port;
  Check("Init", Serial.InitPort( port, Baud + Serial.N81));
  IF flush THEN
    Serial.ClearInput( port);
  END; (* if flush *)
END Start; (* procedure *)


PROCEDURE SetPort( port : CARDINAL);
  (* sets port used in other commands. Not needed if you called Start. *)
BEGIN (* procedure SetPort *)
  Port := port;
END SetPort; (* procedure *)


PROCEDURE WriteBits( bits : BITSET);
  (* internal. *)
  VAR
    i : CARDINAL;
BEGIN (* procedure WriteBits *)
  Terminal.WriteLn;
  FOR i := 15 TO 0 BY -1 DO
    CardinalIO.WriteCardinal(i MOD 8, 3);
  END; (* for i *)
  Terminal.WriteLn;
  FOR i := 15 TO 0 BY -1 DO
    CardinalIO.WriteCardinal(ORD(i IN bits), 3);
  END; (* for i *)
END WriteBits; (* procedure *)


PROCEDURE Check( str : ARRAY OF CHAR; ok : BOOLEAN);
  (* if NOT ok, output str as error msg, also SerialStatus for port, *)
  (* and terminate program. *)
BEGIN (* procedure Check *)
  IF NOT ok THEN
    Terminal.WriteLn;
    Terminal.WriteString( str);
    Terminal.WriteString(" **** ERROR **** ");
    WriteBits( Serial.SerialStatus[Port]);
    Terminal.WriteLn;
    ErrorCode.ExitToOS;
  END; (* if NOT *)
END Check; (* procedure *)


PROCEDURE ConfirmEmpty;
  (* if input not empty, abort. *)
BEGIN (* procedure ConfirmEmpty *)
  Check( "Not empty. ", NOT Serial.ReadyToRead( Port));
END ConfirmEmpty; (* procedure *)


PROCEDURE WriteLine( str : ARRAY OF CHAR);
  (* terminate if fails. *)
BEGIN (* procedure WriteLine *)
    Check("WriteLine", Serial.WriteLine( Port, str));
END WriteLine; (* procedure *)


PROCEDURE ReadLine( VAR str : ARRAY OF CHAR);
  (* terminate if fails. *)
BEGIN (* procedure ReadLine *)
  Check( "ReadLine", Serial.ReadLine( Port, str) );
END ReadLine; (* procedure *)


PROCEDURE WaitBriefly() : BOOLEAN;
  (* returns true if char available. *)
BEGIN (* procedure WaitBriefly *)
  RETURN Serial.WaitBrieflyForChar( Port, 500);
END WaitBriefly; (* procedure *)


PROCEDURE ReadyToRead() : BOOLEAN;
  (* returns true if char available now. *)
  VAR
    ch : CHAR;
BEGIN (* procedure ReadyToRead *)
  IF Serial.ReadyToRead( Port) THEN
    RETURN TRUE;
  END; (* if Serial.ReadyToRead *)
  RETURN FALSE;
END ReadyToRead; (* procedure *)


PROCEDURE ReadChar( VAR ch : CHAR);
  (* terminate if fails *)
BEGIN (* procedure ReadChar *)
  Check( "ReadChar", Serial.ReadChar( Port, ch));
END ReadChar; (* procedure *)


PROCEDURE WriteChar( ch : CHAR);
  (* terminate if fails *)
BEGIN (* procedure WriteChar *)
  Check( "Write Char", Serial.WriteChar( Port, ch));
END WriteChar; (* procedure *)


PROCEDURE EscapeCheck;
  (* Consumes key if any. If Escape, ends program. *)
  VAR
    ch : CHAR;
BEGIN (* procedure EscapeCheck *)
  IF Terminal.KeyPressed() THEN
    Terminal.Read(ch);
    IF ch = Escape THEN
      ErrorCode.ExitToOS;
    END; (* if ch *)
  END; (* if Terminal.KeyPressed *)
END EscapeCheck; (* procedure *)




  
BEGIN (* module *)
  Port := 1;
END SerTest. (* implementation module *)
(* CRC = 34620; 93 09 06 23 38 56 *)


