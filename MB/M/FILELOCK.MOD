(*Start of JPI directives
(*$D DATA*)
(*$M RepLvl1*)
  End of JPI directives*)

IMPLEMENTATION MODULE FileLocks ;
(*
Title:  FileLocks   
LastEdit: 4/24/89 
Author:   John McMonagle  
Copyright 1989 John McMonagle All rights reserved.
*)
  IMPORT StrEdit;
  IMPORT LowLevel;
  IMPORT SYSTEM;
  IMPORT StringIO;
  IMPORT ByteFiddler;
  FROM StringIO IMPORT ErrorMessage;

  PROCEDURE CreateNewFile(VAR FileHandle : CARDINAL;
      fname : ARRAY OF CHAR;Atr:Attribute): ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      filen : ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr(fname, filen);
      FileHandle := 0;
      WITH rgstr DO
        a.h := CHR(05BH);
        (*create a file*)
        a.l := 0C;
        b.x := 0;
        c.x := ORD(Atr);
        d.x := LowLevel.ofs(SYSTEM.ADR(filen));
        ds := LowLevel.seg(SYSTEM.ADR(filen));
        LowLevel.msdos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        ELSE
          FileHandle := a.x;
        END;
      END;
      RETURN StringIO.NoError;
    END CreateNewFile;
      
  PROCEDURE Open(VAR FileHandle : CARDINAL; fname
      : ARRAY OF CHAR;Inherit:Inheritence;
      mode:Mode;
      access:Access) : ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;
      filen : ARRAY [0..79] OF CHAR;
    BEGIN
      StrEdit.AssignStr(fname, filen);
      FileHandle := 0;
      WITH rgstr DO
        a.h := 075C;
        (*Function 61 (3DH)--open a file*)
        a.l := CHR(ORD(Inherit)*128+ORD(mode)*8+ORD(access));
        (*for reading and writing*)
        b.x := 0;
        c.x := 0;
        d.x := LowLevel.ofs(SYSTEM.ADR(filen));
        ds := LowLevel.seg(SYSTEM.ADR(filen));
        LowLevel.msdos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN (StringIO.MessageType(a.l));
        ELSE
          FileHandle := a.x;
        END;
      END;
      RETURN StringIO.NoError;
    END Open;
      
  PROCEDURE Lock(FileHandle : CARDINAL; OffSet,size: LONGINT) : ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;

    BEGIN
      rgstr.a.l := 0C;
       (*Zero in a.l means Lock.*)
      WITH rgstr DO
        a.h := CHR(5CH);
        (*command to control access*)
        b.x := FileHandle;
        c.x := ByteFiddler.HighCard( OffSet );
        d.x := ByteFiddler.LowCard( OffSet );
        si := ByteFiddler.HighCard( size );
        di := ByteFiddler.LowCard( size );
        LowLevel.msdos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN StringIO.MessageType(a.l);
        END;
      END;
      RETURN StringIO.NoError;
    END Lock;


      
  PROCEDURE UnLock(FileHandle : CARDINAL;OffSet,size: LONGINT) : ErrorMessage;
    VAR
      rgstr : LowLevel.regpack;

    BEGIN
      rgstr.a.l := 1C;
       (*one in a.l means UnLock.*)
      WITH rgstr DO
        a.h := CHR(5CH);
        (*command to control access*)
        b.x := FileHandle;
        c.x := ByteFiddler.HighCard( OffSet );
        d.x := ByteFiddler.LowCard( OffSet );
        si := ByteFiddler.HighCard( size );
        di := ByteFiddler.LowCard( size );
        LowLevel.msdos( rgstr);
        IF LowLevel.FlaggedError(flags) THEN
          RETURN StringIO.MessageType(a.l);
        END;
      END;
      RETURN StringIO.NoError;
    END UnLock;
      


END FileLocks.
