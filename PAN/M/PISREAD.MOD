MODULE PisRead;
(*
System:     PASS PLUS auxiliary utility
Last Edit:  February 3, 1992 1:31 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Read PSDENT sleep scoring file, and create a database (1 record per epoch)
  of results.

  In the database, there are two fields representing sleep stage:
    STAGENUM uses PSDENT conventions, an integer from 0-9, sleep is 1-5.
    STAGECHAR uses a char from " 1234RAM".
    **** This is temporary, not yet systematized.

  **** Note that the cycling algorithms will be extracted from here later.

Revision History:
  January 27-29, 1992 - new
  February 3, 1992 - don't write epoch 0 out; at least for TDS, they start
    with epoch 1, even though PSDENT does start with epoch 1.
    **** Later, it should be an option whether to use epoch 0 or not.
*)
IMPORT InitLogitech, DebugPMD;
FROM SYSTEM IMPORT SIZE;
IMPORT DBCreat2;
IMPORT FileIO, StrConv, EnvironUtils, M2Strings, StringIO, VStorage,
  StrEdit;
IMPORT ModBase3, DBFields;
IMPORT SavePMD, DBMisc, StrEdit2;
IMPORT PassTypes, PassBegEnd, PassError;

CONST
  SpaceChar = " ";
  FieldDefString =
    "EPOCH N4, STAGENUM N1, STAGECHAR C1, CYCLE N1, POSITION C1, EVENT C1";
  EpochFieldNum = 1;
  StageNumFieldNum = 2;
  StageCharFieldNum = 3;
  CycleFieldNum = 4;
  PosFieldNum   = 5;
  EventFieldNum = 6;
  NumDBFields = 6;

  MaxInputLines = 500;
  MaxEpoch = 2500;

  (* Standard PSDENT codes: 1-4 represent stages 1-4. Also: *)
  StageREM = 5;
  StageMove = 6;
  StageWake = 9;
  SamePositionPSDENT = "Z";

  EpochsPerMinute = 2;

TYPE
  EpochData = 
    RECORD
      stage : CARDINAL;
      posit : CHAR;
      event : CHAR;
      cycle : CARDINAL;
    END; (* record  *)

  ChangeData =
    RECORD
      edat  : EpochData;
      epoch : CARDINAL;
      DUR, CNB, TNB, CRS, TRS : CARDINAL;
    END; (* record  *)

VAR
  handleIn : CARDINAL;
  pdb : DBMisc.PDBF;
  inData : POINTER TO ARRAY [0..MaxInputLines] OF ChangeData;
  inputCount : CARDINAL;
  lastEpoch  : CARDINAL;
  epochArray : POINTER TO ARRAY [0..MaxEpoch] OF EpochData;
  epArrayBytes : CARDINAL;


  PROCEDURE InitFiles() : BOOLEAN;
    (* Returns true if input and output files opened ok. *)
    (* If returns false, pdb^ will not be allocated. *)
    VAR
      fileIn, fileOut : PassTypes.LongFileName;
      fieldList    : DBCreat2.FieldList;

  BEGIN (* procedure InitFiles *)
    IF EnvironUtils.ParsedParam( 1, fileIn) AND
      EnvironUtils.ParsedParam( 2, fileOut) AND
      (FileIO.OpenFile( handleIn, fileIn) = StringIO.NoError) AND
      DBCreat2.InitFieldList( fieldList, NumDBFields ) AND
      DBCreat2.AddFields( fieldList, FieldDefString)
    THEN
      VStorage.DosAlloc( pdb, SIZE(pdb^));
      IF DBCreat2.CreateFile( fileOut, fieldList, pdb) THEN
        DBCreat2.RemoveFieldList( fieldList);
        RETURN TRUE;
      END; (* if DBCreat2.CreateFile *)
      VStorage.DosDealloc( pdb, SIZE(pdb^));
    END; (* if EnvironUtils.ParsedParam *)
    RETURN FALSE;
  END InitFiles; (* procedure *)

  PROCEDURE SkipInputHeader;
    VAR
      i : CARDINAL;
      dumStr : ARRAY [0..80] OF CHAR;
  BEGIN (* procedure SkipInputHeader *)
    FOR i := 1 TO 21 DO
      StringIO.ReadStr( handleIn, dumStr);
    END; (* for i *)
  END SkipInputHeader; (* procedure *)



  PROCEDURE ReadInputFile;
    (* changes position "Z" to same as prev position. *)
    VAR  
      inputLine, lineCopy : ARRAY [0..80] OF CHAR;
      ok        : BOOLEAN;
      dum1, dum2 : CARDINAL;
      prevPosit  : CHAR;


    PROCEDURE ExtractChar( VAR ch : CHAR);
      (* returns blank if string empty. *)
    BEGIN (* procedure ExtractChar *)
      StrEdit.CutLeadingChars( SpaceChar, inputLine);
      ch := inputLine[0];
      IF ch = 0C THEN
        ch := SpaceChar;
      ELSE
        M2Strings.Delete( inputLine, 0, 1);
      END; (* if ch *)
    END ExtractChar; (* procedure *)

    PROCEDURE ExtractCard( VAR num : CARDINAL);
      VAR
        numStr : ARRAY [0..20] OF CHAR;
    BEGIN (* procedure ExtractCard *)
      StrEdit.CutLeadingChars( SpaceChar, inputLine);
      IF NOT (StrEdit2.ExtractToDelimiter( inputLine, SpaceChar, numStr) AND
             StrConv.StrToCardinal( numStr, 0, num))
      THEN
        ok := FALSE;
      END; (* if NOT *)
    END ExtractCard; (* procedure *)

  BEGIN (* procedure ReadInputFile *)
    ok := TRUE;
    VStorage.DosAlloc(inData, SIZE(inData^));
    inputCount := 0;
    prevPosit  := SpaceChar;
    REPEAT
      IF inputCount >= MaxInputLines THEN
        PassError.FatalError1("Input file too long");
      END; (* if inputCount *)
      StringIO.ReadStr( handleIn, inputLine);
      lineCopy := inputLine;
      WITH inData^[inputCount] DO
        ExtractCard( dum1);
        ExtractCard( epoch);
        ExtractCard( edat.stage);
        ExtractCard( dum1);
        ExtractCard( dum2);
        ExtractChar( edat.posit);
        ExtractChar( edat.event);
        IF NOT ok OR (epoch > MaxEpoch) OR
           ( (inputCount > 0) AND (epoch <= lastEpoch) )
        THEN
          PassError.FatalError2("Invalid line in input file: ", lineCopy);
        END; (* if NOT *)
        IF edat.posit = SamePositionPSDENT THEN
          edat.posit := prevPosit;
        END; (* if edat.posit *)
        prevPosit := edat.posit;
        lastEpoch := epoch;
      END; (* with InData *)
      INC( inputCount);
    UNTIL FileIO.EndReached( handleIn);
  END ReadInputFile; (* procedure *)


  PROCEDURE CalculateCycles;
    (*  
        The following procedure was formalized by JD March 12/85 based on
        interviews with I Feinberg. 
        
        An episode of NREM which is not interrupted by REM is called a NREM
        burst. A NREM burst of 15 minutes or more is called a long NREM burst.

        Episodes of REM which are not interrupted by long NREM bursts are
        called REM superbursts. The sum of the duration of each page of REM
        in the superburst is called the length of the REM superburst.

        A new REM period begins with either the first REM superburst of
        the night, or with the beginning of a REM superburst of length 5
        minutes or more.

        A new NREM period begins with either the first NREM burst of the
        night, or with the beginning of the first long NREM burst following
        the beginning of a new REM period.

        Missing data, where the stage is unknown interrupts but does not
        in itself terminate a burst.

        Artifacts and Body Movements : "scored for long bursts,
        i.e. remains on until turned off."  (What does this mean??!!)

        The final period of the night, whether REM or NREM, is considered
        to be incomplete. The period preceding it is considered to be
        complete if and only if the length of the final period is at least
        5 minutes. Note that these criteria are not currently incorporated
        into the code, as they do not affect the cycle numbers.
        

        Here are notes about variations on this procedure introduced by WJ Chern
        in 85-86 at the request of I Feinberg.
        **** These variations have not yet been incorporated into the present
        ***  code.

        Stage 1 which is bounded by waking on both sides is not scored
        as NREM sleep. (Questionable. WJC comments indicates that this
        should just apply at beginning and end of night, but code applies
        throughout night. IF indicates (1/92) that this is a judgement call.
        Not implemented in present code.

        Sleep onset is said to occur after 5 continuous minutes of sleep
        (not including stage 1 which is followed by awake, see prev para.
        However sleep (except 1 as above) before onset is included in
        the first cycle totals etc.]

        Don't count (in what sense??) NREM or REM which occurs before
        sleep onset. (?? But see previous note.)

    *)
    CONST
      LongNREMBurstMinutes = 15;
      NormalREMthresholdMinutes = 5;

    VAR
      nn, last : CARDINAL;
      prev, next : CARDINAL;
      nextCNB, nextCRS, prevNPN, prevRPN, prevCYC, prevTRS : CARDINAL;
      REMthreshold : CARDINAL;
      longNREMBurstLength : CARDINAL;      (* 15 minutes *)
      normalREMthreshold  : CARDINAL;      (* 5 minutes *)

  BEGIN (* procedure CalculateCycles *)
    longNREMBurstLength := EpochsPerMinute * LongNREMBurstMinutes;
    normalREMthreshold  := EpochsPerMinute * NormalREMthresholdMinutes;
    last := inputCount-1;

    (* DUR = duration of scoring of current page, up to next scored page. *)
    next := lastEpoch;
    FOR nn := last TO 0 BY -1 DO
      WITH inData^[nn] DO
        DUR := next - epoch;
        next := epoch;
      END; (* with inData^ *)
    END; (* for nn *)

    (* CNB = cumulative NREM burst duration: from start of burst through *)
    (* this page and up to the next marked page. *)
    prev := 0;
    FOR nn := 0 TO last DO
      WITH inData^[nn] DO
        CASE edat.stage OF
            1,2,3,4 :
              CNB := prev + DUR;
          | StageREM :
              CNB := 0;
          ELSE
              CNB := prev;
        END; (* case edat.stage *)
        prev := CNB;
      END; (* with inData^ *)
    END; (* for nn *)

    (* TNB = total NREM burst duration of the burst that this page is part of *)
    nextCNB := 0;
    FOR nn := last TO 0 BY -1 DO
      WITH inData^[nn] DO
        IF CNB = 0 THEN
          TNB := 0;
        ELSIF nextCNB = 0 THEN
          TNB := CNB;
        ELSE
          TNB := next;
        END; (* if CNB *)
        next := TNB;
        nextCNB := CNB;
      END; (* with inData^ *)
    END; (* for nn *)

    (* CRS = Cumulative REM superburst length, from start of superburst *)
    (* through this page, and up to the next marked page. *)
    prev := 0;
    FOR nn := 0 TO last DO
      WITH inData^[nn] DO
        IF TNB >= longNREMBurstLength THEN
          CRS := 0;
        ELSIF edat.stage = StageREM THEN
          CRS := prev + DUR;
        ELSE
          CRS := prev;
        END; (* if TNB *)
        prev := CRS;
      END; (* with inData^ *)
    END; (* for nn *)

    (* TRS = Total REM superburst length of superburst that this page is in *)
    nextCRS := 0;
    FOR nn := last TO 0 BY -1 DO
      WITH inData^[nn] DO
        IF CRS = 0 THEN
          TRS := 0;
        ELSIF nextCRS = 0 THEN
          TRS := CRS;
        ELSE
          TRS := next;
        END; (* if CRS *)
        next := TRS;
        nextCRS := CRS;
      END; (* with inData^ *)
    END; (* for nn *)

    (* RPN = REM period number. *)
    (* NPN = NREM period number. *)
    (* cycle = cycle number. *)
    prevNPN := 1;
    prevRPN := 0;
    prevCYC := 0;
    prevTRS := 0;
    REMthreshold := 1;
    FOR nn := 0 TO last DO
      WITH inData^[nn] DO
        IF (prevTRS = 0) AND (TRS >= REMthreshold) THEN
          INC(prevRPN);
          REMthreshold := normalREMthreshold;
        END; (* if prevTRS *)

        IF (prevTRS > 0) AND (TRS = 0) AND (prevRPN = prevNPN) THEN
          INC(prevNPN);
        END; (* if prevTRS *)
        prevTRS := TRS;

        CASE edat.stage OF
            1,2,3,4 :
              edat.cycle := prevNPN;
          | StageREM :
              edat.cycle := prevRPN;
          ELSE
              edat.cycle := prevCYC;
        END; (* case edat.stage *)
        prevCYC := edat.cycle;

      END; (* with inData^ *)
    END; (* for nn *)

  END CalculateCycles; (* procedure *)


  PROCEDURE ConstructEpochArray;
    (* Takes inData, which has one element for each epoch explicitly scored, *)
    (* and produces epochArray, one element for each epoch. *)
    (* Stage score and cycle number and position are carried between epochs; *)
    (* events are not. *)
    VAR
      inIndex, fillEpNum, thisEpNum : CARDINAL;
      prevData, thisData : EpochData;
      epIndex : [-1..MaxEpoch];
  BEGIN (* procedure ConstructEpochArray *)
    epArrayBytes := (SIZE(EpochData) + 1) DIV 2 * 2 * (lastEpoch + 1);
    VStorage.DosAlloc( epochArray, epArrayBytes);
    fillEpNum := 0;          (* first epoch to (maybe) fill in. *)
    WITH prevData DO         (* data to fill in if needed. *)
      stage := 0;
      posit := SpaceChar;
      event := SpaceChar;
      cycle := 0;
    END; (* with prevData *)
    FOR inIndex := 0 TO inputCount-1  DO
      WITH inData^[inIndex] DO
        thisEpNum := epoch;
        thisData  := edat;
      END; (* with inData^ *)
      epochArray^[thisEpNum] := thisData;
      FOR epIndex := fillEpNum TO INTEGER(thisEpNum)-1 DO
        epochArray^[epIndex] := prevData;
      END; (* for epIndex *)
      prevData := thisData;
      prevData.event := SpaceChar; (* don't carry events between epochs. *)
      fillEpNum := thisEpNum+1;
    END; (* for inIndex *)
    VStorage.DosDealloc( inData, SIZE(inData^));
  END ConstructEpochArray; (* procedure *)


  PROCEDURE WriteOutputFile;
    VAR    
      ep : CARDINAL; stageChar : CHAR;
  BEGIN (* procedure WriteOutputFile *)
    FOR ep := 1 TO lastEpoch DO
      (* Note this is very inefficient, since each record is written twice. *)
      ModBase3.AppendBlank(pdb^);
      WITH epochArray^[ep] DO
        CASE stage OF
            1,2,3,4          : stageChar := CHR( ORD("0") + stage);
          | StageREM         : stageChar := "R";
          | StageMove        : stageChar := "M";
          | StageWake        : stageChar := "A";
          ELSE                 stageChar := SpaceChar;
        END; (* case stage *)
        DBMisc.PutDBCardinal( pdb, EpochFieldNum, ep );
        DBMisc.PutDBCardinal( pdb, StageNumFieldNum, stage );
        DBMisc.PutDBCardinal( pdb, CycleFieldNum, cycle );
        DBFields.Replace( pdb^, StageCharFieldNum, stageChar);
        DBFields.Replace( pdb^, PosFieldNum, posit);
        DBFields.Replace( pdb^, EventFieldNum, event);
      END; (* with epochArray^ *)
      ModBase3.WriteDBRec( pdb^);
    END; (* for ep *)
    ModBase3.CloseDBF( pdb^);
  END WriteOutputFile; (* procedure *)


BEGIN (* module PisRead *) 
  PassBegEnd.CheckSwitches;
  PassBegEnd.CommonInit;
  SavePMD.Install;
  IF InitFiles() THEN
    SkipInputHeader;
    ReadInputFile;
    CalculateCycles;
    ConstructEpochArray;
    WriteOutputFile;
    VStorage.DosDealloc( pdb, SIZE(pdb^));
  END; (* if InitFiles *)
  PassBegEnd.ShutDownAtEnd;
END PisRead. (* module *)
(* CRC = 60392; 92 02 03 13 31 46 *)
