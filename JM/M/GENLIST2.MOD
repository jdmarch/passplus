IMPLEMENTATION MODULE GenList2;
(*
System:     Repertoire extensions
Last Edit:  December 3, 1992 4:16 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:  
  Additional GenList functions
  **** NOTE **** CYCLE LIST AND GetCheckElmntAdr will not work with
  GenList using EMS storage, as coded, unless element is allocated *********
  with UseEMS(FALSE);

Revision History:
   March 2, 1987 - GetCheckElmntAdr, CycleList
   March 4, 1987 - ScanDeleteList
   August 28, 1987 - warning about EMS storage.
   June 2, 1988 - Alphabetize, ReverseAlphabetize.
   June 17, 1988 - CopyOrReplaceList *** (wimpy implementation)
  December 3, 1992 - jdm - comment out procs not used in Pass Plus.
*)
FROM SYSTEM IMPORT
  ADDRESS;
IMPORT LowLevel;

FROM GenLists IMPORT
  GenList, ListLength, ElmtNow, GetElmtAdr, Initialized, DisposeList,
  ListDelete, CopyList;


PROCEDURE GetCheckElmtAdr( TheList : GenList; n, rightcode : CARDINAL)
                      : ADDRESS;
  (* get a pointer to the n-th item in the list, and check that the *)
  (* type code is correct. *)
  VAR
    result : ADDRESS;
    size, type : CARDINAL;
BEGIN (* procedure GetCheckElmtAdr *)
  GetElmtAdr( TheList, n, result, size, type);
  IF type # rightcode THEN
    HALT                     (* diagnostic *)
  END ; (* if type *)
  RETURN result
END GetCheckElmtAdr; (* procedure  *)


PROCEDURE CycleList( thelist : GenList; n : INTEGER; rightcode : CARDINAL)
                   : ADDRESS;
  (* change the current position of list by +/- n, and return *)
  (* pointer to new element. Aborts if type code is incorrect. *)
  (* Note - treats list as circular. *)
  VAR
    elemnum, numelems : CARDINAL;
BEGIN (* procedure CycleList *)
  numelems := ListLength( thelist);
  elemnum  := (ElmtNow( thelist) + CARDINAL( n + INTEGER(numelems))-1)
                MOD numelems
              + 1;
  RETURN GetCheckElmtAdr( thelist, elemnum, rightcode);
END CycleList; (* procedure  *)


(***
PROCEDURE ScanDeleteList( thelist : GenList; string : ARRAY OF CHAR)
                        : BOOLEAN;
  (* Scan the initial string in the data area of each list element. *)  
  (* When the desired string is found, delete that element. *)
  (* Return FALSE if not found, or string is empty *)
  VAR
    elemnum, dumcard : CARDINAL;
BEGIN (* procedure ScanDeleteList *)
  elemnum := ScanList( string, thelist, 1, MAX(CARDINAL), dumcard);
  IF elemnum # 0 THEN
    ListDelete( thelist, elemnum, 1);
    RETURN TRUE
  ELSE
    RETURN FALSE
  END ; (* if elemnum *)
END ScanDeleteList; (* procedure  *)
***)


PROCEDURE Alphabetize
          ( adr1: ADDRESS; size1: CARDINAL;
            adr2: ADDRESS; size2: CARDINAL 
          ): INTEGER;
  (* taken from PMI's manual, for use as a GenLists sort comparator. *)
VAR
  TmpAdr1, TmpAdr2: LowLevel.Address8086;
  CompLen, cnt: CARDINAL;
BEGIN
  TmpAdr1.a := adr1;
  TmpAdr2.a := adr2;
  CompLen := size1;
  IF CompLen > size2 THEN
    CompLen := size2;
  END;
  cnt := 0;
  WHILE cnt < CompLen DO
    IF TmpAdr1.b^ # TmpAdr2.b^ THEN
      IF TmpAdr1.b^ > TmpAdr2.b^ THEN
        RETURN 1;
      ELSE
        RETURN -1;
      END;
    ELSE
      INC( cnt );
      INC( TmpAdr1.off );
      INC( TmpAdr2.off );
    END;
  END;
  RETURN INTEGER(size1) - INTEGER(size2);
END Alphabetize;
 

PROCEDURE ReverseAlphabetize
          ( adr1: ADDRESS; size1: CARDINAL;
            adr2: ADDRESS; size2: CARDINAL 
          ): INTEGER;
BEGIN (* procedure ReverseAlphabetize *)
  RETURN Alphabetize( adr2, size2, adr1, size1);
END ReverseAlphabetize; (* procedure *)


PROCEDURE CopyOrReplaceList( inList : GenList; VAR outList : GenList);
  (* copy list unless outlist is already defined; then replace elements, *)
  (* deleting excess elements. *)
  (***** NOT FULLY IMPLEMENTED. SHOULD RE-USE SPACE WITHOUT REALLOCATION. *)
BEGIN (* procedure CopyOrReplaceList *)
  IF Initialized( outList) THEN
    DisposeList( outList);
  END; (* if Initialized *)
  CopyList( inList, outList);
END CopyOrReplaceList; (* procedure *)

END  GenList2. (* implementation module *)

(* CRC = 16470; 92 12 03 16 16 12 *)
