MODULE LeakMap;
(*
System:     Leakfinder
Last Edit:  August 20, 1989 10:14 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Merges Logitech MAP file information into the leak table made by
  LeakFinder. The second file output by LeakFinder (as revised 8/20/89
  by jdm) is a table of memory leaks. If this has been sorted by
  overlay name and relative code address, then the resulting file
  can be input into this program. This program opens each MAP file
  as its overlay is referred to, and precedes each group of memory
  leaks with the appropriate line from the .MAP file.

Revision History:
  August 20, 1989 - first draft.
*)
IMPORT
  InitLogitech,
  EnvironUtils,
  FileIO,
  M2Strings,
  StrEdit,
  StringIO;

CONST
  AdrStrLen   = 9;
  OlayNameLen = 8;
  MapHeading  = " Address ";
  LeakLineLen = 75;
  MapLineLen  = 48;

(**)

VAR
  LeakLine :
    RECORD
      CASE BOOLEAN OF
        TRUE :
          first   : ARRAY [ 1..7]           OF CHAR;
          name    : ARRAY [ 1..OlayNameLen] OF CHAR;
          fill    : ARRAY [ 1..2]           OF CHAR;
          addr    : ARRAY [ 1..AdrStrLen]   OF CHAR;
          last    : ARRAY [27..LeakLineLen] OF CHAR;
      | FALSE :
          oneLine : ARRAY [ 1..LeakLineLen] OF CHAR  
      END; (* case BOOLEAN *)
    END; (* record  *)

  MapLine, PrevMapLine :
    RECORD
      CASE BOOLEAN OF
        TRUE :
          first   : CHAR;
          addr    : ARRAY [ 1..AdrStrLen]  OF CHAR;
          last    : ARRAY [14..MapLineLen] OF CHAR;
      | FALSE :
          oneLine : ARRAY [ 1..MapLineLen] OF CHAR  
      END; (* case BOOLEAN *)
    END; (* record  *)

  leakHandle, mapHandle, outHandle : CARDINAL;
  olayName : ARRAY [0..OlayNameLen] OF CHAR;
  mapOpen  : BOOLEAN;

PROCEDURE Init;
BEGIN (* procedure Init *)
  olayName := '';
  mapOpen  := FALSE;
END Init; (* procedure *)


PROCEDURE GetParm( n : CARDINAL; VAR s : ARRAY OF CHAR);
BEGIN (* procedure GetParm *)
  IF NOT EnvironUtils.ParsedParam(n, s) THEN
    StringIO.WriteStr( StringIO.ErrorOutp, "USAGE: Leakmap  infile  outfile");
    HALT;
  END; (* if NOT *)
END GetParm; (* procedure *)

(**)

PROCEDURE OpenLeakFile;
  VAR
    filename : ARRAY [0..80] OF CHAR;
BEGIN (* procedure OpenLeakFile *)
  GetParm(1, filename);
  StringIO.PrintMessage(FileIO.OpenFile( leakHandle, filename));
END OpenLeakFile; (* procedure *)

PROCEDURE OpenOutFile;
  VAR
    filename : ARRAY [0..80] OF CHAR;
BEGIN (* procedure OpenOutFile *)
  GetParm(2, filename);
  StringIO.PrintMessage(FileIO.CreateFile( outHandle, filename));
END OpenOutFile; (* procedure *)


PROCEDURE OpenMapFile;
  (* Closes prev map file if any. *)
  (* If can't open map file, sets mapOpen FALSE. *)
  (* Reads through file until it comes to the start of the list of *)
  (* symbols in address order. *)
  VAR
    mapFilename : ARRAY [0..20] OF CHAR;
    i : CARDINAL;
BEGIN (* procedure OpenMapFile *)
  IF mapOpen THEN
    CloseMapFile;
  END; (* if mapOpen *)
  M2Strings.Assign(olayName, mapFilename);
  StrEdit.CrunchBlanks( mapFilename);
  StrEdit.Append(mapFilename, ".MAP");
  mapOpen := FileIO.OpenFile( mapHandle, mapFilename) = StringIO.NoError;
  IF mapOpen THEN
    (* find second heading " Address "; this is for "Publics by Value" *)
    FOR i := 1 TO 2 DO
      REPEAT
        IF NOT ReadLine(mapHandle, MapLine.oneLine) THEN
          CloseMapFile;
          RETURN;
        END; (* if NOT *)
      UNTIL M2Strings.CompareStr( MapHeading, MapLine.addr) = 0;
    END; (* for i *)
  END; (* if mapOpen *)
END OpenMapFile; (* procedure *)


PROCEDURE CloseMapFile;
BEGIN (* procedure CloseMapFile *)
  StringIO.PrintMessage( FileIO.CloseHandle(mapHandle));
  mapOpen := FALSE;
END CloseMapFile; (* procedure *)

(**)

PROCEDURE ReadLine( handle : CARDINAL; VAR line : ARRAY OF CHAR) : BOOLEAN;
BEGIN (* procedure ReadLine *)
  StringIO.ReadStr( handle, line);
  RETURN NOT FileIO.EndReached( handle);
END ReadLine; (* procedure *)


PROCEDURE WriteLine( s : ARRAY OF CHAR);
BEGIN (* procedure WriteLine *)
  StringIO.WriteEol( outHandle, s);
END WriteLine; (* procedure *)


PROCEDURE LeakAheadOfMap() : BOOLEAN;
BEGIN (* procedure LeakAheadOfMap *)
  RETURN M2Strings.CompareStr( LeakLine.addr, MapLine.addr) >= 0;
END LeakAheadOfMap; (* procedure *)


BEGIN (* module LeakMap *) 
  Init;
  OpenLeakFile;
  OpenOutFile;
  WHILE ReadLine( leakHandle, LeakLine.oneLine) DO
    (* check if overlay has changed. *)
    IF M2Strings.CompareStr( LeakLine.name, olayName) # 0 THEN
      M2Strings.Assign( LeakLine.name, olayName);
      OpenMapFile;
    END; (* if M2Strings.Compare *)

    (* Check if we are out of the range of the prev map line written out. *)
    IF mapOpen AND LeakAheadOfMap() THEN
      (* Yes, so read map lines until we pass the leak line again. *)
      REPEAT
        PrevMapLine := MapLine;
      UNTIL NOT ReadLine(mapHandle, MapLine.oneLine) OR NOT LeakAheadOfMap();
      WriteLine( PrevMapLine.oneLine);
    END; (* if mapOpen *)

    WriteLine( LeakLine.oneLine);
  END; (* while ReadLine *)

END LeakMap. (* module *)

