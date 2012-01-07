IMPLEMENTATION MODULE PassVSelect;
(*
Copyright (c) Delta Software, 1991-1997. All rights reserved.
System:     PASS
Last Edit:  September 22, 1998 4:57PM
Author:     Mike Carter, Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Contains procedures and structures used to process Pass output variable
  specifications.

  Variable specifications are accepted in pairs - frequency band ranges
  followed by variable lists.  The variables are separated into either
  baseLine or derivative types.  Variables are checked for validity of
  the abbreviations (3 characters); frequency band ranges must match bands
  in the pansummary database file.  Variable-band range combinations are
  decomposed and counted, then put into output structures and written to
  the mailbox.

Revision History:
  March 15, 1991 - mbc.  Created.
  March 18, 1991 - mbc.  Add error processing.
  March 23, 1991 - mbc.  Add storage allocation.
  March 25, 1991 - mbc.  Add count fields in pBandVars.
  March 27, 1991 - mbc.  AllocTempArray allocates a variable amount of storage.
    Use EMS memory when available for array storage.
  March 28-29, 1991 - mbc.  Add InitVarMemory.  DisposeTempArray in termproc.
  April 5, 1991 - mbc.  Add errMsg to ValidatePassOutputSpecs.
  April 10, 1991 - change wording of error msgs.
  April 10, 1991 - modify LookUpBand: low and high freq limits have different
    valid values, and a high limit refers to the previous array index.
    (Also merge mbc changes to eliminate SHORTCARD)
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  July 15, 1994 - adapt to new PanSpecs data format.
  March 2-4, 1995 - adapt to new DTPanSpecs: all band limits in one array now.
    Better error msg when band or var name is not recognized.
    Without touching the logic, greatly simplify the logic of mbc's state
    table by using StateSub instead of inline nested cases.
    Make commas be optional in var list and band list (spaces is ok now).
  April 2, 1995 - add processing of FFT variables.
  September 5, 1996 - improve error message after proc LookUpBand returns false.
    Also looked for alleged bug when no PAA was done, but seems ok.
  September 17, 1997 - use new procs in PassVars. Detect and consolidate
    repeated variable/band combinations.
    Remove variable list header field totalVarCount; not useful.
  September 18, 1997 - fix leak from 3/91 when invalid varname encountered.
    (Checked allocation using tempBandPtr instead of tempHandle, so Dispose did
     not always function on shutdown.)
  September 21-22, 1998 - support DC variables (without freq bands).
  September 22, 1998 - tweak error msg.
*)
(* LOGI *)
IMPORT SYSTEM, RTSMain;
(* PMI *)
IMPORT M2Strings, NumTypes, PosUtils, StrConv, StrEdit, VStorage;
(* JM *)
IMPORT StrEdit2;
(* PASS *)
FROM PassVars IMPORT VarClass;
IMPORT DbaseDictionary, PassTypes, DTPanSpecs, PassError, PassVars;

CONST
  SizeBandVars = ((SYSTEM.SIZE( PassVars.BandVariables ) + 1) DIV 2) * 2;
  CharsPerBandRangeSpec = 4;         (* D-D, *)
  MaxClasses = 4;        (* currently, derivative, baseline, FFT, DC *)
  Comma       = ",";
  Blank       = " ";
  Hyphen      = "-";
  BlankHyphen = " -";
  HyphenBlank = "- ";
  Period      = ".";
  Zero        = "0";
  Nine        = "9";
VAR
  tempBandPtr : PassVars.BandVariableArrayPtr;   (* holds vars from 1 chan *)
  tempHandle : VStorage.MemHandle;     (* access tempBandPtr through here *)
  tempBandVarCount : CARDINAL;         (* band range count in tempBandPtr *)
  setBaseLineTemp : PassVars.BaseLineSet;     (* holds vars for ranges *)
  setDerivTemp    : PassVars.DerivSet;        (* holds vars for ranges *)
  setFFTTemp      : PassVars.FFTSet;          (* holds vars for ranges *)
  setDCTemp       : PassVars.DCSet;           (* holds vars for ranges *)
  sizeNeeded : CARDINAL;               (* bytes of storage to get  - temp *)

PROCEDURE AllocTempArray;
  (* nVarEntries is the maximum number of variable entries possible *)
  (* make storage available for a certain number of band ranges *)
BEGIN
  IF SYSTEM.ADDRESS(tempHandle) = NIL THEN
    IF NOT VStorage.AllocMem( tempHandle, sizeNeeded ) THEN
      PassError.MemoryShortage( " temporary storage of output variables", TRUE);
    END;
    tempBandVarCount := 0;
  END;
END AllocTempArray;


PROCEDURE DisposeTempArray;
  (* get rid of storage allocated by AllocTempArray *)
BEGIN
  IF SYSTEM.ADDRESS(tempHandle) # NIL THEN
    VStorage.DeallocMem( tempHandle, sizeNeeded );
    tempBandVarCount := 0;               (* possibly redundant *)
    VStorage.NilHandle(tempHandle);
  END;
END DisposeTempArray;


PROCEDURE InitVarMemory
          (    maxChars : CARDINAL            (* in - max chars for specs *)
          );
  (* Called once before repeated calls to ValidatePassOutputSpecs *)
  (* Makes sure that there is enough memory for temporary storage *)
  (* Causes final output structures to be initialized. *)
  VAR
    newSize : CARDINAL;      (* current amount of memory for temp storage *)
BEGIN
  (* allocate storage for temporary array if necessary *)
  (* also sets amount of temporary storage to dispose of later *)
  (* temporary storage only changes when dictionary changes; termproc is *)
  (* therefore relied on for disposal.  Storage for PassVars is another *)
  (* matter - it must be deallocated and reallocated for each entry. *)
  newSize := (maxChars DIV CharsPerBandRangeSpec) * MaxClasses *
                SizeBandVars;          (* should be constant; check anyway *)
  IF SYSTEM.ADDRESS(tempHandle) = NIL THEN
    (* memory needs to be allocated. *)
    sizeNeeded := newSize;
    AllocTempArray;
  ELSIF newSize # sizeNeeded THEN
    (* shouldn't ever happen, but not fatal. *)
    DisposeTempArray;
    sizeNeeded := newSize;
    AllocTempArray;
  END;
  (* in any event, release and re-initialize the pass var storage *)
  (* memory is not actually re-allocated until sizes are known after parse *)
  (**** later, postpone disposal until after new sizes computed, then *)
  (*** compare to old sizes before disposing.  Will reduce fragmentation. *)
  PassVars.DisposePassVars;
  PassVars.InitPassVarStorage;         (* re-initialize *)
END InitVarMemory;


PROCEDURE LoadBandArrays( chan : PassTypes.ChannelRange );
  (* Copy the ranges and variables accumulated in tempBandPtr into their *)
  (* final storage locations. *)
  VAR
    indx : CARDINAL;
BEGIN
  IF tempBandVarCount > 0 THEN
    (* First, allocate sufficient space. *)
    PassVars.AllocPassVars( tempBandVarCount, chan );
    (* set the header information *)
    PassVars.pBandVars.ptrArray[ chan ]^.varHeader.bandVarRecCount :=
      tempBandVarCount;
    (* make temporary storage array available *)
    tempBandPtr := VStorage.LockMem( tempHandle );
    FOR indx := 0 TO tempBandVarCount-1 DO
      PassVars.pBandVars.ptrArray[ chan ]^.bandVarArray[indx] :=
        tempBandPtr^[indx];
    END;
    (* and release handle just used *)
    VStorage.UnLockMem( tempHandle );
    tempBandVarCount := 0;
  END;
END LoadBandArrays;


PROCEDURE ValidatePassOutputSpecs
          (    chan    : PassTypes.ChannelRange;        (* in - channel *)
               bandLine : DbaseDictionary.AnyFieldType;  (* in - freq *)
               varLine : DbaseDictionary.AnyFieldType;   (* in - var list *)
               errMsg  : ARRAY OF CHAR                   (* in *)
          ) : BOOLEAN;
  (* called to initiate the checking process *)
  (* returns FALSE if there is a validation error *)
  VAR
    allOK : BOOLEAN;
    oneFreqRange : DbaseDictionary.AnyFieldType;
    baseLineVarFound   : BOOLEAN;      (* TRUE if baseline variables here *)
    derivativeVarFound : BOOLEAN;      (* TRUE if derivative variables *)
    fftVarFound        : BOOLEAN;      (* TRUE if FFT variables *)
    dcVarFound         : BOOLEAN;      (* TRUE if DC variables *)

  PROCEDURE ValidateAVariableList
            (    varLine : DbaseDictionary.AnyFieldType
            )            : BOOLEAN;
    CONST
      AbbrLength = 4;        (* including blank *)
    VAR
      oneVar : DbaseDictionary.AnyFieldType;
      whichVar : PassVars.OneVar;
  BEGIN
    baseLineVarFound   := FALSE;
    derivativeVarFound := FALSE;
    fftVarFound        := FALSE;
    dcVarFound         := FALSE;
    setBaseLineTemp := PassVars.BaseLineSet{};
    setDerivTemp    := PassVars.DerivSet{};
    setFFTTemp      := PassVars.FFTSet{};
    setDCTemp       := PassVars.DCSet{};
    StrEdit.ReplaceStr( Comma, Blank, varLine);      (* commas become blanks. *)
    StrEdit.CrunchBlanks( varLine);
    StrEdit.CAPstr( varLine );
    (* then isolate the individual variables and lookup *)
    WHILE StrEdit2.ExtractToDelimiter( varLine, Blank, oneVar ) DO
      IF PassVars.FindVarAbbrev(oneVar, whichVar) THEN
        CASE whichVar.class OF
            Baseline:
              INCL( setBaseLineTemp, whichVar.baseLineVar);
              baseLineVarFound := TRUE;
          | Derivative:
              INCL( setDerivTemp, whichVar.derivVar);
              derivativeVarFound := TRUE;
          | FFT:
              INCL( setFFTTemp, whichVar.fftVar);
              fftVarFound := TRUE;
          | DC:
              INCL( setDCTemp, whichVar.dcVar);
              dcVarFound := TRUE;
        END; (* case *)
      ELSE
        PassError.MessageBox4( "Invalid variable abbreviation, ", oneVar,
                               ", in variable selection ", errMsg );
        RETURN FALSE;
      END; (* if *)
    END; (* while StrEdit2.ExtractToDelimiter *)
    RETURN TRUE;
  END ValidateAVariableList;

  PROCEDURE ValidateFreqBands
            (    band : DbaseDictionary.AnyFieldType
            )         : BOOLEAN;
    (* parse a complete frequency band specification. *)

    PROCEDURE ValidateABandRange
              (     freqRange : DbaseDictionary.AnyFieldType
              )               : BOOLEAN;
      (* parse a range of frequency bands *)
      (* freqRange should have no blanks, etc. in it. *)
      (* returns TRUE if successful; FALSE if syntax error *)
      (* returns 2 cardinals corresponding to the Pass bands array cells *)
      (* for the ranges specified. *)
      TYPE
        StateTable = (Start, One, Two, Three, Four, Five, Error );
      CONST
        MaxRealLen = 20;
      VAR
        state : StateTable;
        indx : CARDINAL;
        lowReal, hiReal : REAL;        (* hold result *)
        realStr1 : ARRAY [0..MaxRealLen] OF CHAR;
        hyphenLoc : CARDINAL;          (* index of hyphen *)
        fftLowIndex, derivLowIndex, baseLineLowIndex : DTPanSpecs.BandsRange;
        fftHiIndex,  derivHiIndex,  baseLineHiIndex  : DTPanSpecs.BandsRange;
        lookupErmsg : ARRAY [0..40] OF CHAR;

      PROCEDURE LookUpBand
                (    bandValue : REAL;           (* in - band to find *)
                     offset    : CARDINAL;       (* in - 0 or 1 *)
                 VAR fftBandIndex      : DTPanSpecs.BandsRange;   (* out *)
                 VAR derivBandIndex    : DTPanSpecs.BandsRange;   (* out *)
                 VAR baseLineBandIndex : DTPanSpecs.BandsRange    (* out *)
                ) : BOOLEAN;
        (* returns FALSE if band not found in frequency band tables *)
        (* offset will be 0 if the band value is a lower limit, and is *)
        (* 1 if it is an upper limit. This is because the bands in *)
        (* DTPanSpecs are listed by their lower limits, so that, for *)
        (* example, the first band limit cannot be an upper limit. *)
        (* Likewise, the final band limit (for # bands + 1) cannot *)
        (* be a lower limit. *)
        VAR
          pPanSpec : DTPanSpecs.PanSpecPtrType;

        PROCEDURE FindBand
                  (     needed       : BOOLEAN;
                        which        : DTPanSpecs.BandTypeEnum;
                    VAR index        : CARDINAL; (* out if true *)
                        errStr       : ARRAY OF CHAR
                  )                  : BOOLEAN;
          VAR
            inx : CARDINAL;
        BEGIN
          IF NOT needed THEN
            RETURN TRUE;
          END;
          (* if analysis was not done, BandCount returns 0, so FOR loop is empty: *)
          FOR inx := 1 TO DTPanSpecs.BandCount( pPanSpec^, which) DO
            IF bandValue = DTPanSpecs.BandValue( pPanSpec^, which, inx + offset)
            THEN
              index := inx;
              RETURN TRUE;
            END;
          END;
          M2Strings.Assign( errStr, lookupErmsg);
          RETURN FALSE;
        END FindBand;

        PROCEDURE CheckDC() : BOOLEAN;
        BEGIN
          IF dcVarFound AND NOT pPanSpec^.PSP.DCsignal THEN
            lookupErmsg := " (this channel was not analyzed as DC) ";
            RETURN FALSE;
          END;
          RETURN TRUE;
        END CheckDC;

      BEGIN (* procedure LookUpBand *)
        (* note: can have derivative, baseLine, and fft bands at once *)
        lookupErmsg := " (this channel was not analyzed) ";
        RETURN
          DTPanSpecs.GetSpecPtr( chan, pPanSpec)
        AND
          FindBand( baseLineVarFound, DTPanSpecs.Baseline, baseLineBandIndex,
                    " (nonexistent zero-cross PAA band) ")
        AND
          FindBand( derivativeVarFound, DTPanSpecs.Deriv,  derivBandIndex,
                    " (nonexistent derivative PAA band) ")
        AND
          FindBand( fftVarFound,        DTPanSpecs.FFT,    fftBandIndex,
                    " (nonexistent FFT band) ")
        AND CheckDC();
      END LookUpBand;


    PROCEDURE StateSub( digState, perState, hypState : StateTable);
    BEGIN
      CASE freqRange[ indx ] OF
        Zero..Nine   : state := digState; |
        Period       : state := perState; |
        Hyphen       : state := hypState; hyphenLoc := indx;
        ELSE           state := Error;
      END;
    END StateSub;

    PROCEDURE ErrorMsg( str : ARRAY OF CHAR) : BOOLEAN;
    BEGIN
      PassError.MessageBox4("In variable selection, incorrect frequency band ",
                            freqRange, str, errMsg);
      RETURN FALSE;
    END ErrorMsg;


    PROCEDURE LocateVarInArray( class : PassVars.VarClass;
                                lo, hi : DTPanSpecs.BandsRange);
      (* See if this variable + band combo has been stored in the temp array
        yet. If not, but another variable in the same class has already
        been stored, then include this variable in the class set. Otherwise,
        append the new combo to the array. *)
      VAR
        ix : CARDINAL;
    BEGIN
      FOR ix := 0 TO tempBandVarCount DO
        WITH tempBandPtr^[ix] DO
          IF ix = tempBandVarCount THEN (* not found; add element to array *)
            INC(tempBandVarCount);
            vars.class := class;
            loBand := lo;
            hiBand := hi;
            CASE class OF
                Baseline:   vars.setBaseLine := setBaseLineTemp;
              | Derivative: vars.setDeriv    := setDerivTemp;
              | FFT:        vars.setFFT      := setFFTTemp;
              | DC:         vars.setDC       := setDCTemp;
            END; (* case *)
            RETURN;
          ELSIF (vars.class = class) AND (lo = loBand) AND (hi = hiBand) THEN
            (* Another variable in this class is already present; combine them. *)
            CASE class OF
                Baseline:
                  vars.setBaseLine := vars.setBaseLine + setBaseLineTemp;
              | Derivative:
                  vars.setDeriv := vars.setDeriv + setDerivTemp;
              | FFT:
                  vars.setFFT := vars.setFFT + setFFTTemp;
              | DC:
                  vars.setDC  := vars.setDC + setDCTemp;
            END; (* case *)
            RETURN;
          END; (* if *)
        END; (* with *)
      END; (* for *)
    END LocateVarInArray;


    BEGIN (* procedure ValidateABandRange *)
      state := Start;
      FOR indx := 0 TO M2Strings.Length( freqRange ) - 1 DO
        (* input characters drive the state table *)
        CASE state OF
            Start : StateSub( One,  Two,   Error);
          | One   : StateSub( One,  Two,   Three);
          | Two   : StateSub( Two,  Error, Three);
          | Three,
            Four  : StateSub( Four, Five,  Error);
          | Five  : StateSub( Five, Error, Error);
          | Error :
          ELSE HALT;
        END; (* case state *)
      END; (* for indx *)

      (*  may be useful to take out the reals before here *)
      IF (state = Four) OR (state = Five) THEN
        (* these are the acceptable final states *)
        (* get the real numbers involved *)
        M2Strings.Copy( freqRange, 0, hyphenLoc, realStr1  );
        IF StrConv.StrToReal( realStr1, 0, lowReal ) AND
           StrConv.StrToReal( freqRange, hyphenLoc+1, hiReal )
        THEN
          IF lowReal >= hiReal THEN
            RETURN ErrorMsg( " (not in ascending order) ");
          ELSIF LookUpBand( lowReal, 0, fftLowIndex, derivLowIndex,
                                                     baseLineLowIndex ) AND
                LookUpBand( hiReal,  1, fftHiIndex,  derivHiIndex,
                                                     baseLineHiIndex )
          THEN
            (* Load variables for this band range in temporary storage. *)
            tempBandPtr := VStorage.LockMem( tempHandle );
            IF baseLineVarFound THEN
              LocateVarInArray( Baseline, baseLineLowIndex, baseLineHiIndex);
            END;
            IF derivativeVarFound THEN
              LocateVarInArray( Derivative, derivLowIndex, derivHiIndex);
            END;
            IF fftVarFound THEN
              LocateVarInArray( FFT, fftLowIndex, fftHiIndex);
            END;
            IF dcVarFound THEN
              LocateVarInArray( DC, 1, 1);
            END; (* if *)
            VStorage.UnLockMem( tempHandle );
            RETURN TRUE;
          ELSE
            RETURN ErrorMsg( lookupErmsg);
          END; (* if lowReal *)
        END; (* if StrConv.StrToReal *)
      ELSE
        RETURN ErrorMsg( " (not a range format) ");
      END; (* if state *)
    END ValidateABandRange;

  BEGIN (* procedure ValidateFreqBands *)
    (* Reduce band list to standard format: one space between ranges,
      no spaces next to hyphen (which separates low range from high range).
    *)
    StrEdit.ReplaceStr( Comma, Blank, band);      (* commas become blanks. *)
    StrEdit.CrunchBlanks( band);
    StrEdit.ReplaceStr( BlankHyphen, Hyphen, band);
    StrEdit.ReplaceStr( HyphenBlank, Hyphen, band);
    IF PosUtils.IsBlank(band) THEN
      IF baseLineVarFound OR derivativeVarFound OR fftVarFound THEN
        PassError.MessageBox2(
          "No frequency bands were specified for variables ", varLine);
        RETURN FALSE;
      END;
      band := "0-1"; (* arbitrary freqs; will be ignored for DC variables. *)
    ELSIF dcVarFound THEN
      PassError.MessageBox1(
        "No frequency bands may be specified for DC analysis variables");
      RETURN FALSE;
    END; (* if *)
    (* Chomp off any frequency ranges that exist *)
    WHILE StrEdit2.ExtractToDelimiter( band, Blank, oneFreqRange ) DO
      IF NOT ValidateABandRange( oneFreqRange ) THEN
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;             (* made it through *)
  END ValidateFreqBands;

BEGIN (* procedure ValidatePassOutputSpecs *)
  (* process each pair of specifications in the database subfile *)
  allOK := TRUE;
  (* variable lines have to be parsed first, as results determine where *)
  (* frequency band ranges are stored and how they are stored. *)
  allOK := allOK AND ValidateAVariableList( varLine );
  IF allOK THEN
    allOK := allOK AND ValidateFreqBands( bandLine );
  END;
  RETURN allOK;
END ValidatePassOutputSpecs;


BEGIN  (* module PassVSelect *)
  VStorage.NilHandle(tempHandle); (* signal that storage needs to be allocated *)
  RTSMain.InstallTermProc( DisposeTempArray );
END PassVSelect.
(* CRC = 28228; 98 09 22 16 57 14 *)