MODULE LeakFinder;
(**** Logitech version by jmcmonagle, revisions by jmarch

Revision list:

  August 19, 1989 jdm, edited to include decent formatting.
  Substantive changes are:
  1) to include output code addresses relative to the segment
  of the appropriate overlay, so that it matches the .map file addresses.
  2) to keep and output a frequency table of different alloc sizes.
  3) The output is considered to fall into 4 sections:
      - unmatched memory header
      - unmatched memory table
      - allocation frequency header
      - allocation frequency table 
     All output, by default, goes to standard output (screen), but the user
     can specify up to 4 filenames on the command line. Thus, by specifying
     one output filename, all the output will go to that file (the same as
     redirection would have done), or, by specifying 4 output file names,
     each section goes to a different file, thus making it easy to sort the
     two tables and then concatenate with their respective headers.
  August 22, 1989 - 
    - Try to dispose of nodes when they are matched; otherwise we run out
      of memory for a large tree! This is all in proc Insert.
    - bug correction, line 284, should be (codeAddr.SEGMENT >= etc, not >.
  August 23, 1989 
    - import Log types from LeakTypes.
    - add Indirection level to output.
    - add OLNum to sort record to ID overlays better, and change
      Memory case and Trav to process it.
    - break up into procedures so that variables that don't need to be  
      global, aren't, for clarity.
  August 25, 1989 - warn if dealloc size is not same as alloc size.
    (in Insert). Also extract WriteRec from Trav, to use in this warning.
*)

IMPORT DebugPMD;
IMPORT Break;
IMPORT M2Strings;
IMPORT StrEdit;
IMPORT Conversions;
IMPORT VStorage;
IMPORT SYSTEM;
IMPORT Storage;
IMPORT FileIO;
IMPORT StringIO;
IMPORT EnvironUtils;
IMPORT LowLevel;
FROM Storage IMPORT ALLOCATE,DEALLOCATE;
FROM LeakTypes IMPORT RecVar, LogType, ShortCard;

TYPE
  Ptr=POINTER TO SortRecord;
  SortRecord=
    RECORD
      Hi,Low  : Ptr;
      Rec     : LogType;
      Matched : BOOLEAN;   
      Count   : CARDINAL;  
      OLNum   : ShortCard;
    END;

CONST
  MaxNumOverlays = 50;   (* max # of overlay loadings, including repeats. *)
  MaxSizeToTabulate = 1024;

VAR
  paramNum            : CARDINAL;    (* command line parameter counter *)
  handleIn, handleOut : CARDINAL;
  root                : Ptr;

  (* the following variables will be placed inside a SortRecord *)
  (* once proc Insert has created one. *)
  count       : CARDINAL;
  overlayNum  : CARDINAL;
  rec         : LogType;

  (* used for correct matching of overlay with memory record: *)
  numOverlays : [0..MaxNumOverlays];  (* cumulative total, not just active. *)
  overlayList : ARRAY [1..MaxNumOverlays] OF
    RECORD
      Name    : ARRAY [0..10] OF CHAR;
      Seg     : CARDINAL;
      parent  : CARDINAL;  (* index in this array of parent overlay. *)
    END; (* record  *)

  (* For keeping track of cumulative # allocs by size: *)
  memTab : ARRAY [0..MaxSizeToTabulate+1] OF
    (* One array element for each small allocation size. *)
    (* The last array element is a catch-all for all large sizes. *)
    RECORD
      nAllocs     : CARDINAL;          (* count each allocation *)
      numActive   : CARDINAL;          (* # allocations active now. *)
      hiTideMark  : CARDINAL;          (* max value of numActive *)
      totActive   : LONGINT;           (* used to find average of numActive *)
    END; (* record  *)
  bigAllocTot     : LONGINT;    (* keep track of average size of big chunks *)


(******* DEFINE THE SUCCESSIVE OUTPUT FILES ***** *)

PROCEDURE NextOutFile;
  (* If there is another filename on the command line, then *)
  (* it becomes the next output file. This is used to split the output *)
  (* into sections to make the sortable sections easier to get at. *)
  VAR
    filename : ARRAY [0..80] OF CHAR;
BEGIN (* procedure NextOutFile *)
  INC( paramNum);
  IF EnvironUtils.ParsedParam( paramNum, filename) THEN
    StringIO.PrintMessage(FileIO.CreateFile( handleOut, filename));
  END; (* if ParsedParam *)
END NextOutFile; (* procedure *)


(******* GENERAL OUTPUT AND UTILITY ***** *)


PROCEDURE WriteString( s : ARRAY OF CHAR);
BEGIN (* procedure WriteString *)
  StringIO.WriteStr( handleOut, s);
END WriteString; (* procedure *)


PROCEDURE Line( s : ARRAY OF CHAR);
BEGIN (* procedure Line *)
  StringIO.WriteEol( handleOut, s);
END Line; (* procedure *)


PROCEDURE WriteCard( card, width : CARDINAL);
  VAR string : ARRAY [0..20] OF CHAR;
BEGIN (* procedure WriteCard *)
  Conversions.ConvertCardinal(card,width,string);
  StringIO.WriteStr( handleOut,string);
END WriteCard; (* procedure *)


PROCEDURE WriteAddress( TheAddr: SYSTEM.ADDRESS);
  VAR
    string : ARRAY [0..6] OF CHAR;
BEGIN
  WriteString( "  ");
  Conversions.ConvertHex( TheAddr.SEGMENT,4,string);
  StrEdit.Append( string, ':' );
  WriteString( string);
  Conversions.ConvertHex(TheAddr.OFFSET,4,string);
  WriteString( string);
END WriteAddress;


PROCEDURE LongDivCard( L : LONGINT; C : CARDINAL) : CARDINAL;
  (* returns long integer (assumed positive) divided by cardinal, rounded. *)
BEGIN (* procedure LongDivCard *)
  RETURN VAL(CARDINAL, (L + VAL(LONGINT, C DIV 2)) DIV VAL(LONGINT,C));
END LongDivCard; (* procedure  *)


(******* PROCESS THE 3 KINDS OF INPUT RECORD ***** *)
(* Namely Psp, Overlay, and Memory records. *)

PROCEDURE ProcessOverlayRecord;
  VAR
    parentNum   : CARDINAL;
    str,string  :ARRAY[0..80] OF CHAR;
BEGIN (* procedure ProcessOverlayRecord *)
  (* pad overlay name to 8 chars, for use later in table output. *)
  M2Strings.Assign(rec.Name, string);
  StrEdit.LeftJustify( string, 8);

  (* Find this overlay's 'parent'. This is the last overlay that *)
  (* was loaded whose starting segment was less than this *)
  (* overlay's starting segment. Actually, such an overlay may *)
  (* not be the actual parent, but even if it isn't, the chain *)
  (* will lead back to the parent, so it will work out ok. *)
  (* We actually don't even need to do this to identify memory *)
  (* calls later on: at that point, we could just work back *)
  (* through the overlay list one at at time, and it would *)
  (* work, but this way will be faster for complex runs. *)
  parentNum := numOverlays;
  WHILE (parentNum > 1) AND
        (rec.Seg <= overlayList[parentNum].Seg ) DO
    DEC(parentNum);
  END; (* while parentNum *)

  (* save overlay info in list if there is room, for later use. *)
  IF numOverlays < MaxNumOverlays THEN
    INC(numOverlays);
    overlayList[numOverlays].parent := parentNum;
    overlayList[numOverlays].Seg    := rec.Seg;
    M2Strings.Assign( string,  overlayList[numOverlays].Name);
  END; (* if numOverlays *)

  StrEdit.Append(string," segment = ");  
  Conversions.ConvertHex(rec.Seg,4,str);
  StrEdit.Append(string, str);
  StrEdit.Append(string, ",  size = ");
  Conversions.ConvertHex(rec.size,4,str);
  StrEdit.Append(string,str);
  IF parentNum > 0 THEN
    StrEdit.Append( string, ", parent = ");
    StrEdit.Append( string, overlayList[parentNum].Name);
  END; (* if parentNum *)
  Line(string);    
END ProcessOverlayRecord; (* procedure *)


PROCEDURE ProcessPspRecord;
  VAR
    str,string  :ARRAY[0..80] OF CHAR;
BEGIN (* procedure ProcessPspRecord *)
  Conversions.ConvertHex(rec.PSP,6,string);
  M2Strings.Concat('PSP = ',string,string);  
  StrEdit.Append(string,' Stack seg= ');
  Conversions.ConvertHex(rec.Stack,6,str);
  StrEdit.Append(string,str);
  Line(string);    
END ProcessPspRecord; (* procedure *)
 

PROCEDURE ProcessMemoryRecord;
BEGIN (* procedure ProcessMemoryRecord *)
  INC(count);
  IF count MOD 100 = 0 THEN
    StringIO.WriteStr( StringIO.outp, ".");
  END; (* if count *)

  (* determine which overlay this (de)allocate was called from: *)
  overlayNum := numOverlays;
  WHILE (overlayNum > 1) AND
        (rec.Return.SEGMENT < overlayList[overlayNum].Seg ) DO
    overlayNum := overlayList[overlayNum].parent;
  END; (* while overlayNum *)

  Insert(root);
  MemTab;
END ProcessMemoryRecord; (* procedure *)


(******* INSERT A MEMORY RECORD INTO A BINARY TREE ******)

PROCEDURE Insert(VAR Position:Ptr);
  (*  RECURSIVE *)
  VAR
    temp : Ptr;
  BEGIN
    IF Position=NIL THEN
      NEW(Position);
      Position^.Matched:=FALSE;
      Position^.Rec:=rec;
      Position^.Hi:=NIL;
      Position^.Low:=NIL;
      Position^.Count:=count;
      Position^.OLNum := VAL(ShortCard, overlayNum);
    ELSE
      IF rec.LocationOfObj=Position^.Rec.LocationOfObj THEN
        IF NOT Position^.Matched AND NOT rec.Allocate AND
           (Position^.Rec.Size # rec.Size)
        THEN
          WriteString("** WARNING ** Deallocation size different from");
          Line(" Allocation size");
          WriteRec(Position);
          Position^.Rec:=rec;
          Position^.Count:=count;
          Position^.OLNum := VAL(ShortCard, overlayNum);
          WriteRec(Position);
        ELSE
          Position^.Rec:=rec;
          Position^.Count:=count;
          Position^.OLNum := VAL(ShortCard, overlayNum);
        END; (* if NOT *)
        Position^.Matched:= NOT Position^.Matched;
      ELSIF LONGINT(rec.LocationOfObj)>LONGINT(Position^.Rec.LocationOfObj)
      THEN
        Insert(Position^.Hi);
      ELSE
        Insert(Position^.Low);
      END; (* if rec.LocationOfObj *)
      (* The following check for a match at this level is deliberately *)
      (* done not just after a match is found at this level, *)
      (* but also after an insert at a lower level. *)
      (* The reason is that if an insert at a lower level returns a NIL *)
      (* from a deletion, and if the node at this level is already Matched,*)
      (* but earlier could not be deleted easily, then it can *)
      (* be deleted now. *)
      IF Position^.Matched THEN
        (* When a node is matched, we try to dispose of it. *)
        (* This is possible if either child node is missing. *)
        IF Position^.Hi=NIL THEN
          IF Position^.Low=NIL THEN
            DISPOSE( Position);
          ELSE
            temp := Position^.Low;
            DISPOSE( Position);
            Position := temp;
          END;
        ELSIF Position^.Low=NIL THEN
          temp := Position^.Hi;
          DISPOSE( Position);
          Position := temp;
        END;
      END;
    END;
  END Insert;


(******* OUTPUT THE CONTENTS OF THE BINARY TREE OF UNMATCHED MEMORY ******)

PROCEDURE LeakHeader;
BEGIN (* procedure LeakHeader *)
  Line('No matching DEALLOCATEs found for these ALLOCATEs (or vice versa):');
  Line('');
  Line('(De-)            Address                            Address of (De-)');
  Line('Alloc            matching  #   Absolute   Pointer   Allocated  Alloc');
  Line('Count  Overlay   MAP file  I   Address    Address     Block     Size');
  Line('-----  --------  --------- -  ---------  ---------  ---------  -----');
END LeakHeader; (* procedure *)


PROCEDURE WriteRec( p : Ptr);
  VAR
    codeAddr : SYSTEM.ADDRESS;
    iLevel   : CARDINAL;
BEGIN (* procedure WriteRec *)
  WriteCard( p^.Count,5);
  WriteString("  ");

  (* Look up the overlay which this memory access fell into *)
  (* Write overlay name, and adjust calling address. *)
  codeAddr := p^.Rec.Return;
  WITH overlayList[ ORD(p^.OLNum)] DO
    DEC(codeAddr.SEGMENT, Seg);
    WriteString(  Name);
  END; (* with overlayList *)
  WriteAddress( codeAddr);

  iLevel := ORD(p^.Rec.IndirectionLevel);
  IF iLevel = 0 THEN
    WriteString("  ");
  ELSE
    WriteCard( iLevel, 2);
  END; (* if iLevel *)

  WriteAddress( p^.Rec.Return);

  WriteAddress( p^.Rec.LocationOfPtr);
  WriteAddress( p^.Rec.LocationOfObj);

  WriteCard(p^.Rec.Size,7);
  IF p^.Rec.Allocate THEN
    Line( '  Alloc' );
  ELSE
    Line( '  Dealloc' );
  END;
END WriteRec; (* procedure *)


PROCEDURE Trav(p:Ptr );
  (*  RECURSIVE *)
  BEGIN
    IF p=NIL THEN
      RETURN;
    END;
    IF p^.Low#NIL THEN
      Trav(p^.Low);
    END;
    IF NOT p^.Matched THEN
      WriteRec(p);
    END;
    IF p^.Hi#NIL THEN
      Trav(p^.Hi);
    END;
  END Trav;


(******* PROCESS RUNNING TOTALS OF MEMORY ACCESSES BY SIZE ***** *)

PROCEDURE InitMemTab;
  (* zeroize all fields in memTab *)
BEGIN (* procedure InitMemTab *)
  LowLevel.FillWord( SYSTEM.ADR(memTab), SYSTEM.SIZE(memTab) DIV 2, 0);
  bigAllocTot  := 0L;
END InitMemTab; (* procedure *)


PROCEDURE MemTab;
  (* keep track of the most frequently used small memory sizes *)
  VAR
    iTab : CARDINAL;
BEGIN (* procedure MemTab *)
  iTab := rec.Size;
  IF iTab > MaxSizeToTabulate THEN
    iTab := MaxSizeToTabulate+1;
    IF rec.Allocate THEN
      INC( bigAllocTot, rec.size);
    END; (* if rec.Allocate *)
  END; (* if iTab *)
  WITH memTab[iTab] DO
    IF rec.Allocate THEN
      INC( nAllocs);
      INC( numActive);
      IF numActive > hiTideMark THEN
        hiTideMark := numActive;
      END; (* if numActive *)
    ELSIF numActive = 0 THEN  (* ignore unmatched deallocation *)
      RETURN;
    ELSE
      DEC(numActive);
    END; (* if rec.Allocate *)
    INC( totActive, numActive);
  END; (* with memTab *)
END MemTab; (* procedure *)


PROCEDURE MemTabHeader;
BEGIN (* procedure MemTabHeader *)
  Line('');
  Line('Summary of storage use by block size. Note that these do not');
  Line('include unmatched deallocations.');
  Line('');
  Line('Alloc           Num    Final    Avg     Max  ');
  Line('Byte    Num     De-    Active  Active  Active');
  Line('Size   Allocs  allocs  Allocs  Allocs  Allocs');
  Line('-----  ------  ------  ------  ------  ------');
END MemTabHeader; (* procedure *)


PROCEDURE SummarizeMemTab;
  VAR
    iTab, n, avgActive : CARDINAL;
BEGIN (* procedure SummarizeMemTab *)
  FOR iTab := 0 TO MaxSizeToTabulate + 1 DO
    WITH memTab[iTab] DO
      IF nAllocs > 0 THEN
        IF iTab < MaxSizeToTabulate + 1 THEN
          WriteCard( iTab, 5);
        ELSE
          WriteCard( LongDivCard( bigAllocTot, nAllocs), 5);
        END; (* if iTab *)
        WriteCard( nAllocs, 8);
        WriteCard( nAllocs - numActive, 8);
        WriteCard( numActive, 8);
        n := 2*nAllocs - numActive;
        avgActive := LongDivCard( totActive, n);
        WriteCard( avgActive, 8);
        WriteCard( hiTideMark, 8);
        IF iTab < MaxSizeToTabulate + 1 THEN
          Line('');
        ELSE
          Line( ' (average of large Alloc sizes)'); 
        END; (* if iTab *)
      END; (* if totAllocs *)
    END; (* with memTab *)
  END; (* for iTab *)
END SummarizeMemTab; (* procedure *)


BEGIN (* program *)
  count:=0;
  root:=NIL;
  numOverlays := 0;
  paramNum    := 0;
  InitMemTab;
  handleOut := StringIO.outp;
  StringIO.PrintMessage(FileIO.OpenFile(handleIn,'Storage.LOG'));
  NextOutFile;
  Line('');
  REPEAT
    StringIO.PrintMessage(
        FileIO.BlockRead( handleIn, SYSTEM.ADR(rec), SYSTEM.TSIZE(LogType)));
    CASE rec.v OF
      Psp:
        ProcessPspRecord;
      |Memory:
        ProcessMemoryRecord;
      |Overlay:
        ProcessOverlayRecord;
    END (* case *);
  UNTIL FileIO.EndReached(handleIn) ;

  LeakHeader;
  NextOutFile;
  Trav(root);

  NextOutFile;
  MemTabHeader;
  NextOutFile;
  SummarizeMemTab;
END LeakFinder.
