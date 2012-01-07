IMPLEMENTATION MODULE Timing;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844

  December 14, 1994 -JDM; take the guts out of ShowUsage.
  January 28, 1995 - use new fewer args to EnvironUtils.GetTime.
 *
 *)


IMPORT EnvironUtils;

  VAR
    hours, minutes, seconds, hunds : CARDINAL;

  PROCEDURE BeginTimer();
    BEGIN
      EnvironUtils.GetTime(hours, minutes, seconds, hunds);
    END BeginTimer;

  PROCEDURE ReadTimer(VAR hout, mout, sout, hunout : CARDINAL);
    VAR
      hused, mused, sused, hunused : INTEGER;
    BEGIN
      EnvironUtils.GetTime(hout, mout, sout, hunout);
      hunused := INTEGER(hunout)-INTEGER(hunds);
      sused := INTEGER(sout)-INTEGER(seconds);
      mused := INTEGER(mout)-INTEGER(minutes);
      hused := INTEGER(hout)-INTEGER(hours);
      IF hunused<0 THEN
        INC( hunused, 100);
        DEC( sused);
      END;
      IF sused<0 THEN
        INC( sused, 60);
        DEC( mused);
      END;
      IF mused<0 THEN
        INC( mused, 60);
        DEC( hused);
      END;
      IF hused<0 THEN
        (* accounts for use through midnight; but does not
           handle use for longer than 24 hours *)
        INC( hused, 24);
      END;
      hunout := hunused;
      sout := sused;
      hout := hused;
      mout := mused;
    END ReadTimer;

  PROCEDURE ShowUsage(name : ARRAY OF CHAR);
    BEGIN
      HALT;
    END ShowUsage;

  BEGIN
    BeginTimer();
  END Timing.
(* CRC = 30307; 95 01 28 08 22 40 *)
