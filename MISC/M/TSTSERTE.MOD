MODULE TstSerTerm;
(*
Copyright (c) Delta Software, 1993
System:     General library
Last Edit:  September 6, 1993 7:13 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test serial port access using IBM PC ROM BIOS int 14H.

  Character-based send/receive. Prints all chars received; prints
  and sends all chars typed.

  Not the most resilient possible.

Revision History:
  September 6, 1993 - new
*)
IMPORT Terminal;
IMPORT SerTest;

CONST
  LineFeed = 12C;
  CRet = 15C;
  Escape = 33C;

VAR
  Port    : CARDINAL;
  ch      : CHAR;

PROCEDURE Print( ch : CHAR);
BEGIN (* procedure Print *)
  Terminal.Write( ch);
  IF ch=CRet THEN
    Terminal.Write( LineFeed);
  END; (* if ch=CRet *)
END Print; (* procedure *)


BEGIN (* module TstSerTerm *) 
  SerTest.Start( Port);
  WHILE Terminal.KeyPressed() DO
    Terminal.Read(ch);       (* flush keyboard buffer. *)
  END; (* while  *)
  LOOP
    IF SerTest.ReadyToRead() THEN
      SerTest.ReadChar( ch);
      Print( ch);
    ELSIF Terminal.KeyPressed() THEN
      Terminal.Read(ch);
      IF ch = Escape THEN
        RETURN;
      END; (* if ch *)
      Print( ch);
      SerTest.WriteChar( ch);
    END; (* if SerTest.ReadyToRead *)
  END; (* loop  *)

END TstSerTerm. (* module *)
(* CRC = 14477; 93 09 06 22 59 04 *)

