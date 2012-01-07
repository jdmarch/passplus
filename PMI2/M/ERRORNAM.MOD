IMPLEMENTATION MODULE ErrorNames;
(*
  March 14, 1991 - Jonathan March (Repertoire replacement module)

  Complete replacement of Repertoire 1.5e module, for use in PASS PLUS.
  Use PassError instead of the Rprtoire.msg file.
  These are internal errors anyway, not very useful for the user to see.

  However the following messages maybe should be expanded on at
  some point.

BadStruc:  Something is wrong with the file format of the NdxFile.

FRead:  DOS signalled an error condition while the program was reading from a 
file.

Mem:  Insufficient memory to perform operation.

NdxDam:  The NdxFile has been damaged, and the code to rebuild it is not linked 
in.

NdxWrt:  There's been a DOS error in updating the index for an NdxFile.  You may
have run out of disk space.

NoRoom:  There isn't enough room on the disk drive you've chosen to perform the 
operation.

NotNdx:  It is very likely that you are trying to open or rebuild a file that is
not a Repertoire NdxFile.

RecDam:  Repertoire has found a record in an NdxFile that appears to be damaged.
If it's a .DSP file, try deleting and then recompiling the whole file.

StructCreate:  There's been an error in creating an NdxFile's Structure 
record--maybe a programmer error, or maybe a file access problem.

  November 16, 1992 - jdm. I have added some codes in GenLists and StringIO,
  several of which include variable suffixes, so would not work well
  with original ErrorNames module.
  Trap error "Mem" for special handling.

  December 1, 1992 - jdm - use new PosUtils.EqualVal when needed.
  


 *)
IMPORT PosUtils;
IMPORT PassError;

PROCEDURE WarningName( TheName: ARRAY OF CHAR );
BEGIN
  IF PosUtils.EqualVal( TheName, "Mem") THEN
    PassError.MemoryShortage( "internals", TRUE (* fatal *) );
  END; (* if PosUtils.Equal *)
  PassError.FatalError2("Internal error, code ", TheName);
END WarningName;

END ErrorNames.
(* CRC = 04674; 92 12 01 16 47 22 *)
