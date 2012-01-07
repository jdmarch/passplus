IMPLEMENTATION MODULE PassVars;
(*
Copyright (c) Delta Software, 1991-1997. All rights reserved.
System:     Pass
Last Edit:  September 21, 1998 7:46PM
Author:     Mike Carter/Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  PAN output specification variables and the procedures that allocate and
  dispose of their storage; plus saving and restoring from mailbox.

Revision History:
  March 16, 1991 - mbc.  Created.
  March 19, 1991 - mbc.  Add AllocPassVars, DeallocPassVars.
  March 25, 1991 - mbc.  New structures in pBandVars.
  March 27, 1991 - mbc.  MailboxName now a param to Save and Restore.
  April 4-9, 1991 - mbc.  Add GetShortVarLabel, GetLongVarLabel.
  April 28, 1991 - mbc.  Add Hz to var label for long labels.
  June 3, 1991 - mbc.  Save was only saving MaxChanNum instead of MaxNumChans
    channels - last one lost.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  July 15, 1994 - adapt to new PanSpecs data format. Also extract new
    proc MakeBandLabel from two procs which contain identical code.
  March 2, 1995 - adapt to new DTPanSpecs (all band limits in one array now).
  April 2, 1995 - Fix original design error: Remove Save and Restore
    mailbox name parameter, and don't export OutputVarsMailboxName,
    or bandBlockSizes.
    Add code for FFT variables.
    Use new proc DTPanSpecs.BandValue.
  July 27, 1996 - add FFT ratios AMP and APO; change ACL to CLH, AIA to IAH.
  September 17, 1997 - add type VarAbbrev, procs GetVarAbbrev, FindVarAbbrev,
    GetNextVariableInSet.
    Remove header field totalVarCount; not useful.
    Comment out proc GetLongVarLabel (not in use).
  September 21, 1998 - add DC variables.
		Change internal proc MakeBandLabel output to begin with space char,
		so that the outer label routine won't put it in (not wanted for DC).
*)
IMPORT SYSTEM, RTSMain;
IMPORT M2Strings, NumTypes, StrConv, StrEdit, VStorage, PosUtils;
IMPORT MailBox2, StrEdit2;
IMPORT PassTypes, DTPanSpecs, PassError;

CONST
  OutputVarsMailboxName = "PassVars";
  VarAbbrevSpacing = VarAbbrevLength + 1; (* including 1 space between abbrevs *)

VAR
  bandBlockSizes : ARRAY PassTypes.ChannelRange OF CARDINAL;
  (* keep track of how much space allocated for each channel *)

PROCEDURE AllocPassVars
          (     nVars   : CARDINAL;              (* number of vars in chan *)
                chanNum : PassTypes.ChannelRange     (* channel *)
          );
  (* Allocate memory for variable storage in one channel. *)
  VAR
    newSize : CARDINAL;      (* to compare with existing size *)

BEGIN
  (* Compute the amount of storage required *)
  (* round array element sizes up to the next highest even number *)
  newSize := SYSTEM.SIZE( VarHeaderType ) + nVars *
           ((SYSTEM.SIZE( BandVariables ) + 1) DIV 2) * 2;
  IF NOT VStorage.DosAvail( newSize ) THEN
    PassError.MemoryShortage
      ( " storage of output variables.", TRUE );       (* FATAL *)
  END; (* if NOT *)
  VStorage.DosAlloc( pBandVars.ptrArray[ chanNum ], newSize );
  bandBlockSizes[ chanNum ] := newSize;                (* need for dealloc *)
END AllocPassVars;


PROCEDURE InitPassVarStorage;
  (* Call this proc BEFORE AllocPassVars or you will wipe out pointers *)
  (* and cause memory LEAK. *)
  VAR
    indx : PassTypes.ChannelRange;
BEGIN
  FOR indx := 0 TO MAX(PassTypes.ChannelRange) DO
    pBandVars.ptrArray[ indx ] := NIL;
    bandBlockSizes[ indx ] := 0;
  END; (* for indx *)
END InitPassVarStorage;


PROCEDURE DisposePassVars;
  (* Release storage allocated by AllocPassVars *)
  (* Call once after mailbox write or overlay exit *)
  VAR
    indx : PassTypes.ChannelRange;
BEGIN
  FOR indx := 0 TO MAX(PassTypes.ChannelRange) DO
    IF bandBlockSizes[ indx ] # 0 THEN
      VStorage.DosDealloc( pBandVars.ptrArray[indx], bandBlockSizes[ indx ] );
      bandBlockSizes[ indx ] := 0;
    END; (* if bandBlockSizes *)
  END; (* for indx *)
END DisposePassVars;


PROCEDURE Save;
  (* Save the output variable information in the Mailbox. *)
BEGIN
  MailBox2.PutManyBlocks( OutputVarsMailboxName, PassTypes.MaxNumChans,
                          pBandVars.addrEquiv, bandBlockSizes );
  DisposePassVars;          (* storage no longer needed after mailbox put *)
END Save;


PROCEDURE Restore() : BOOLEAN;
  (* Restore the output variable information from the Mailbox, if possible. *)
  VAR
    indx : PassTypes.ChannelRange;
    nChans : CARDINAL;                 (* number of channels prev. written *)
BEGIN
  (* trouble if any sizes or pointers are non-NIL/zero: *)
  (* they are about to be overwritten! *)
  FOR indx := 0 TO MAX(PassTypes.ChannelRange) DO
    IF (bandBlockSizes[ indx ] # 0) OR (pBandVars.ptrArray[indx] # NIL) THEN
      HALT;     (* internal inconsistency - these should have been cleared *)
    END; (* if bandBlockSizes *)
  END; (* for indx *)
  RETURN MailBox2.GetManyBlocks( OutputVarsMailboxName, nChans,
                                 pBandVars.addrEquiv, bandBlockSizes );
END Restore;

PROCEDURE FormatFreq
          (    theReal : NumTypes.Real8;         (* in - freq band *)
               decPlaces : CARDINAL;             (* in - number of decimal places *)
           VAR outStr  : ARRAY OF CHAR           (* out - formatted string *)
          );
  (* Convert a real into a special format for use in variable labeling *)
  (* theReal is presumed to be valid *)
  (* OutStr basically contains as few characters as possible to represent *)
  (* theReal.  Trailing 0's are eliminated. *)
  CONST
    MaxWidth = 15;                     (* give some flexibility; xx.xx norm *)
    Blank = ' ';
  VAR
    tempStr : ARRAY [0..MaxWidth] OF CHAR;
    strIndx : CARDINAL;
BEGIN
  StrConv.RealToStr( theReal, decPlaces, MaxWidth, tempStr );
  StrEdit.CrunchBlanks( tempStr );
  strIndx := M2Strings.Length( tempStr );
  WHILE (strIndx > 0) AND (tempStr[ strIndx-1 ] = '0') DO
    tempStr[ strIndx-1 ] := Blank;
    DEC( strIndx );
  END; (* while strIndx *)
  (* if on a decimal point, get rid of it as well. *)
  IF (strIndx > 0) AND (tempStr[ strIndx-1 ] = '.') THEN
    tempStr[ strIndx-1 ] := Blank;
  END; (* while strIndx *)
  StrEdit.CrunchBlanks( tempStr );
  (* all done - assume it will fit. OK given that this is not widely used. *)
  M2Strings.Assign( tempStr, outStr );
END FormatFreq;




PROCEDURE MakeBandLabel
          (    chan : PassTypes.ChannelRange;      (* in - channel *)
               loBand : DTPanSpecs.BandsRange;     (* in - lower band index *)
               hiBand : DTPanSpecs.BandsRange;     (* in - upper band index *)
               whichVar : OneVar;                  (* in - which variable *)
           VAR bandLabel : LongVarLabelType        (* out - result str *)
          );
  (* Create a label of the form " 1-2.567", describing the freq band. *)
  CONST
    MaxBandStrLen = 7;       (* largest these can be *)
    BandDecimals = 3;        (* max. decimals for freq bands *)
  VAR
    bandType  : DTPanSpecs.BandTypeEnum;
    loBandFreq, hiBandFreq : REAL;
    loBandStr, hiBandStr : ARRAY [0..MaxBandStrLen] OF CHAR;
    pPanSpec : DTPanSpecs.PanSpecPtrType;
BEGIN
  (* look up the band values - need to know whether dz or zc *)
  IF NOT DTPanSpecs.GetSpecPtr( chan, pPanSpec) THEN
    bandLabel := "ERROR";
    RETURN;
  END;
  CASE whichVar.class OF
      Baseline   : bandType := DTPanSpecs.Baseline;
    | Derivative : bandType := DTPanSpecs.Deriv;
    | FFT        : bandType := DTPanSpecs.FFT;
		| DC         : bandLabel[0] := 0C; RETURN;
  END;
  loBandFreq := DTPanSpecs.BandValue( pPanSpec^, bandType, loBand);
  hiBandFreq := DTPanSpecs.BandValue( pPanSpec^, bandType, hiBand + 1);
  (* convert the bands into strings *)
  FormatFreq( loBandFreq, BandDecimals, loBandStr );
  FormatFreq( hiBandFreq, BandDecimals, hiBandStr );
  StrEdit2.Concat4( " ", loBandStr, "-", hiBandStr, bandLabel );
END MakeBandLabel;


PROCEDURE FindVarAbbrev
          (     abbrev    : ARRAY OF CHAR;            (* in*)
            VAR whichVar  : OneVar                    (* out if found*)
           )              : BOOLEAN;                  (* out - found? *)
  (* searches for this abbreviation. If found, returns its coordinates.
    Assumes that abbrev has no blanks, and has been capitalized.
  *)
  VAR
    index : CARDINAL;

  PROCEDURE Check( abbrevs : ARRAY OF CHAR ) : BOOLEAN;
  BEGIN
    IF PosUtils.PresentPos( abbrev, abbrevs, index) THEN
      index := index DIV VarAbbrevSpacing; (* including blank *)
      RETURN TRUE;
    END;
    RETURN FALSE;
  END Check;

BEGIN
  IF M2Strings.Length(abbrev) # VarAbbrevLength THEN
    RETURN FALSE;
  END;
  IF Check( BaseLineAbbr) THEN
    whichVar.class := Baseline;
    whichVar.baseLineVar := VAL( BaseLineVars, index);
  ELSIF Check( DerivAbbr) THEN
    whichVar.class := Derivative;
    whichVar.derivVar := VAL( DerivVars, index);
  ELSIF Check( FFTAbbr) THEN
    whichVar.class := FFT;
    whichVar.fftVar := VAL( FFTVars, index);
  ELSIF Check( DCAbbr) THEN
    whichVar.class := DC;
    whichVar.dcVar := VAL( DCVars, index);
  ELSE
    RETURN FALSE;
  END;
  RETURN TRUE;
END FindVarAbbrev;


PROCEDURE GetVarAbbrev
          (    whichVar : OneVar;                 (* in - which variable *)
           VAR abbrev : VarAbbrev                 (* out *)
          );
  (* generates a (3-character) variable abbreviation. *)
  PROCEDURE Get( str : ARRAY OF CHAR; abIndex : CARDINAL  );
  BEGIN
    M2Strings.Copy( str, abIndex * VarAbbrevSpacing, VarAbbrevLength,
                    abbrev);
  END Get;
BEGIN
  CASE whichVar.class OF
    Baseline :    Get( BaseLineAbbr, ORD(whichVar.baseLineVar));
  | Derivative :  Get( DerivAbbr, ORD(whichVar.derivVar));
  | FFT :         Get( FFTAbbr, ORD(whichVar.fftVar));
	| DC  :         Get( DCAbbr, ORD(whichVar.dcVar));
  END;

END GetVarAbbrev;


PROCEDURE GetShortVarLabel
          (    chan : PassTypes.ChannelRange;     (* in - channel *)
               loBand : DTPanSpecs.BandsRange;     (* in - lower band index *)
               hiBand : DTPanSpecs.BandsRange;     (* in - upper band index *)
               whichVar : OneVar;                  (* in - which variable *)
           VAR varLabel : ShortVarLabelType        (* out - result str *)
          );
  (* generates a short variable label for the given PAN output variable *)
  (* chan is used to look up the band values *)
  (* loBand and HiBand are indexes into the band arrays *)
  VAR
    varAbbr    : VarAbbrev;
    bandLabel  : LongVarLabelType;
BEGIN
  MakeBandLabel( chan, loBand, hiBand, whichVar, bandLabel);
  GetVarAbbrev( whichVar, varAbbr);
  M2Strings.Concat( varAbbr, bandLabel, varLabel );
END GetShortVarLabel;

(**** GetLongVarLabel not in use
PROCEDURE GetLongVarLabel
          (    chan : PassTypes.ChannelRange;     (* in - channel *)
               loBand : DTPanSpecs.BandsRange;     (* in - lower band index *)
               hiBand : DTPanSpecs.BandsRange;     (* in - upper band index *)
               whichVar : OneVar;                  (* in - which variable *)
           VAR varLabel : LongVarLabelType         (* out - result str *)
          );
  (* generates a long variable label for the given PAN output variable *)
  VAR
    localLabel : LongVarLabelType;               (* for efficiency *)
    bandLabel  : LongVarLabelType;
BEGIN
  MakeBandLabel( chan, loBand, hiBand, whichVar, bandLabel);
  CASE whichVar.class OF
    Baseline :
      CASE whichVar.baseLineVar OF
        BLX : localLabel := "Baseline Crossings";
      | TIM : localLabel := "Time in Band";
      | IAM : localLabel := "Integrated Amp";
      | CUL : localLabel := "Curve Length";
      | ASA : localLabel := "Avg Sample Amp";
      | IAH : localLabel := "Avg IAM/Halfwave";
      | CLH : localLabel := "Avg CUL/Halfwave";
      | SLP : localLabel := "Slope = CUL/TIM";
      | FRQ : localLabel := "Avg Frequency";
      | SHP : localLabel := "Shape = CUL*TIM/IAM/BLX";
      | ZPO : localLabel := "Zero-cross power estimate";
      END;
  | Derivative :
      CASE whichVar.derivVar OF
        DZX : localLabel := "Deriv Zero Count";
      | DTM : localLabel := "Deriv Time In Band";
      | DCL : localLabel := "Deriv Curve Length";
      | DAC : localLabel := "Deriv Avg curvelength";
      | DAC : localLabel := "Deriv Avg Sample Amp";
      | DSL : localLabel := "Deriv Slope = DCL/DTM";
      | DFQ : localLabel := "Deriv Avg Frequency";
      | DIA : localLabel := "Deriv Integrated Amp";
      | DPO : localLabel := "Deriv power estimate";
      END;
  | FFT :
      CASE whichVar.fftVar OF
        POW : localLabel := "Spectral Power";
      | AMP : localLabel := "Spectral Amp";
      | APO : localLabel := "Avg Power";
      END;
  | DC :
      CASE whichVar.dcVar OF
        AVG : localLabel := "Average";
      | MIN : localLabel := "Minimum";
      | MAX : localLabel := "Maximum";
      END;
			M2Strings.Assign(localLabel, varLabel);
			RETURN;
  END;
  StrEdit2.Concat4( localLabel, bandLabel, " Hz", "", varLabel );
END GetLongVarLabel;
**** GetLongVarLabel not in use *)


PROCEDURE GetNextVariableInSet
          (     varSet : WhichVars;   (* in *)
                allVars : BOOLEAN;    (* in *)
            VAR index : CARDINAL;     (* in/out - set to 0 before first call  *)
            VAR oneVar : OneVar       (* out *)
          )           : BOOLEAN;
  (* Called repeatedly, returns all variables in varSet (or all variables
    in the class of varSet, if allVars is true. *)
  VAR
    found : BOOLEAN;
BEGIN
  REPEAT
    CASE varSet.class OF
      Baseline :
        IF index > ORD(MAX(BaseLineVars)) THEN
          RETURN FALSE
        END;
        oneVar.baseLineVar := VAL(BaseLineVars, index);
        found := allVars OR (oneVar.baseLineVar IN varSet.setBaseLine);
    | Derivative :
        IF index > ORD(MAX(DerivVars)) THEN
          RETURN FALSE
        END;
        oneVar.derivVar := VAL(DerivVars, index);
        found := allVars OR (oneVar.derivVar IN varSet.setDeriv);
    | FFT :
        IF index > ORD(MAX(FFTVars)) THEN
          RETURN FALSE
        END;
        oneVar.fftVar := VAL(FFTVars, index);
        found := allVars OR (oneVar.fftVar IN varSet.setFFT);
    | DC :
        IF index > ORD(MAX(DCVars)) THEN
          RETURN FALSE
        END;
        oneVar.dcVar := VAL(DCVars, index);
        found := allVars OR (oneVar.dcVar IN varSet.setDC);
    END;
    INC(index);
  UNTIL found;
  oneVar.class := varSet.class;
  RETURN TRUE;
END GetNextVariableInSet;

BEGIN  (* module PassVars *)
  RTSMain.InstallTermProc( DisposePassVars );
  InitPassVarStorage;
END PassVars. (* implementation module *)
(* CRC = 64709; 98 09 21 19 56 26 *)