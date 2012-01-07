IMPLEMENTATION MODULE SmooIdent;
(*
Copyright (c) Delta Software, 1987-1996. All rights reserved.
System:			Smooth - time series smoothing
Last Edit:  May 2, 1996 3:25 PM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	
  Define the identifier list for use in Smooth.

Revision History:
  May 7-9, 1987 first draft.
  May 14, 1987 - remove dataPtr  (* out *) parameter from NewSmoothIdent.
  May 15, 1987 - NewSmoothIdent.name now open array for greater compatiblty.
  May 25, 1987 - flag references must be compatible with IdentFlags.
  May 26, 1987 - bug; in NewSmoothIdent, tested code=0, s.b. codeFound=0.
  June 2, 1987 - in NewSmoothIdent, recover ptrs after external eraseProc.
  September 24, 1987 - cleanup per M2CHECK.
  December 27, 1988 - import InitMem;
  March 15, 1990 - Isolate callers from IdentList: add SmooTypeCode,
    SmoothKeywordInit, SmoothLookupType, and opacify SmoothIdentList.
    Add PutLabel and GetLabel. Add DisposeLists for neater cleanup.
  May 17, 1991 - do not require that labels have same name as some identifier.
    Thus a label may be named, e.g. "VARNAME(FILEID)"
  December 14-15, 1992 - use PassError instead of SmooError, to ensure that
    this module will be initialized before its children, and hence will
    be terminated after them.
  December 9, 1994 - don't import InitMem (obsolete).
  February 16, 1995 - replace FatalError with HALT.
  March 29, 1996 - save labels in VStorage (EMS) not in DOS memory.
    Don't CrunchBlanks in labels.
  April 14, 1996 - Add proc ValidNameChar, and use it to validate
    identifier names.
  April 19-21, 1996 - SmoothLookupType now also returns "erased" and "strong" 
    flags. Add SmoothIdentForgetType, ForgetAllUserIdents, SetStrong.
    Change and EraseAllLabels to DisposeAllLabels and don't export it;
    formerly didn't actually erase the entries; now it does.
    Add StrongIdentifer flag.
  April 26, 1996 - fix bug: SmooIdentForgetType was not touching vars which
    were already erased.
  May 2, 1996 - use new constant MaxIdentLength to validate new ident.
*)
IMPORT SYSTEM, RTSMain;
IMPORT M2Strings, PosUtils, StrEdit, LowLevel, VStorage, Numbers;
IMPORT PassError;
FROM IdentLists IMPORT
  IdentList, IdentTypeCode, IdentFlags, IdentDispose,
  IdentNew, IdentInsert, IdentFind, IdentFindNext,
  IdentGet, IdentNewData, IdentNewFlags, IdentDelete;

IMPORT SmooGraphs, SmooTransforms, SmooFileDefs, SmooVariables;

CONST                        (* identifier flag values: *)
  ErasedIdentifier = 0;
  StrongIdentifier = 1;
  NoFlags          = IdentFlags{};

CONST
  LabelListCode    = 1;

TYPE
  LabelHeader = RECORD LBH: RECORD
      handle : VStorage.MemHandle;
      size : CARDINAL;
    END; END;
  LabelHeaderPtr = POINTER TO LabelHeader;

VAR
  SmoothIdentList : IdentList;
  SmoothLabelList : IdentList;


PROCEDURE SmoothKeywordInit
          (     name         : ARRAY OF CHAR;    (* in *)
                typecode     : SmooTypeCode      (* in *)
          );
  (* Creates a new Smooth keyword of specified type, with no *)
  (* associated data. This is used for setting up standard keywords, *)
  (* so no erase checking is done. Not for use in setting up user idents. *)
BEGIN 
  IdentInsert( SmoothIdentList, name, typecode, NoFlags, "");
END SmoothKeywordInit; 


PROCEDURE GetLast( size : CARDINAL; VAR dataPtr : SYSTEM.ADDRESS);  
  (* local procedure. gets pointer to data area of list element last *)
  (* accessed. Size must be specified as a check on data integrity. *)
BEGIN 
  IdentGet( SmoothIdentList, size, dataPtr);
  IF dataPtr = NIL THEN
    HALT;
  END;
END GetLast; 


PROCEDURE SmoothLookupType( name : ARRAY OF CHAR;
                            VAR erased, strong : BOOLEAN
                          ) : SmooTypeCode;
  (* Given an identifier, return its typecode, and whether it's "erased".*)
  (* Type 0 returned if not found. *)
  VAR
    typeCode  : SmooTypeCode;
    flags     : IdentFlags;
BEGIN
  flags := IdentFlags{};
  IdentFind( SmoothIdentList, name, typeCode, flags);
  erased := ErasedIdentifier IN flags;
  strong := StrongIdentifier IN flags;
  RETURN typeCode;
END SmoothLookupType; 



PROCEDURE SmoothFind( name : ARRAY OF CHAR;                 (* in *)
                      code : IdentTypeCode;                 (* in *)
                      size : CARDINAL;                      (* in *)
                      VAR dataPtr : SYSTEM.ADDRESS)         (* out *)
                    : BOOLEAN;          (* out - success/failure *)
  (* Looks up identifier by name. Returns true only if the name is of an *)
  (* existing identifier of the specified type, which has not been erased. *)
  (* Result, in dataPtr, points to data area for that identifier. *)
  (* The size of the data area must be = size. *)
  VAR
    codeFound : IdentTypeCode;
    flags     : IdentFlags;
BEGIN 
  IdentFind( SmoothIdentList, name, codeFound, flags);
  IF (codeFound # code) OR (ErasedIdentifier IN flags) THEN
    RETURN FALSE;
  END ; (* if codeFound *)
  GetLast( size, dataPtr);
  RETURN TRUE;
END SmoothFind; 


PROCEDURE SmoothFindNext( VAR fromStart : BOOLEAN;              (* in/out *)
                          code : IdentTypeCode;                 (* in *)
                          size : CARDINAL;                      (* in *)
                          VAR dataPtr : SYSTEM.ADDRESS)         (* out *)
                        : BOOLEAN;          (* out - success/failure *)
  (* Looks up next identifier of specified type code. Returns true if found *)
  (* an identifier of that type, which has not been erased. *)
  (* Result, in dataPtr, points to data area for that identifier. *)
  (* The size of the data area must be = size. *)
  (* If FromStart, starts search for next identifier at start *)
  (* of list; else resumes search after last one found. Always sets *)
  (* FromStart to FALSE. *)
  VAR
    flags : IdentFlags;
    name  : IdentType;
BEGIN 
  REPEAT
    IF NOT IdentFindNext( SmoothIdentList, code, fromStart, flags, name) THEN
      fromStart := FALSE;
      RETURN FALSE;
    END ; (* if NOT *)
    fromStart := FALSE;
  UNTIL NOT (ErasedIdentifier IN flags);
  GetLast( size, dataPtr);
  RETURN TRUE;
END SmoothFindNext; 


PROCEDURE NewSmoothIdent( name : ARRAY OF CHAR;             (* in *)
                          code : IdentTypeCode;             (* in *)
                          nameOfClass : ARRAY OF CHAR;      (* in *)
                          newData  : ARRAY OF SYSTEM.BYTE;  (* in *)
                          eraseProc : NameProc)             (* in *)
                        : BOOLEAN;               (* out - success/failure *)
  (* The design of the smooth identifier list is that an identifier can *)
  (* be re-defined only if the redefinition will not change its type. *)
  (* If it is already defined, and is of the correct type, then  *)
  (* eraseProc will be called to do any necessary disposal on the  *)
  (* previous definition. If it is not defined, it is defined and the *)
  (* data is moved into place. If it is defined as a different type, *)
  (* or if the name is invalid, then the operation fails. *)
  VAR
    codeFound : IdentTypeCode;
    flags     : IdentFlags;
    dataPtr   : SYSTEM.ADDRESS;

  PROCEDURE ValidateName() : BOOLEAN;
    VAR
      i : CARDINAL;
      ch : CHAR;
  BEGIN
    FOR i := 0 TO HIGH(name) DO
      ch := name[i];
      IF ch = 0C THEN
        RETURN TRUE;
      END;
      IF i >= MaxIdentLength THEN
        PassError.MessageBox2(name, " is too long to be an identifier");
        RETURN FALSE;
      END;
      IF NOT ValidNameChar(ch) THEN
        PassError.MessageBox2(name, 
          " is not a valid name; only letters, digits, and '_' are allowed");
        RETURN FALSE;
      END;
    END;
    RETURN TRUE;
  END ValidateName;

BEGIN 
  IF NOT ValidateName() THEN
    RETURN FALSE;
  END;
  IdentFind( SmoothIdentList, name, codeFound, flags);
  IF codeFound = 0 THEN
    (* This identifier does not yet exist. Create it as new identifier. *)
    IdentInsert( SmoothIdentList, name, code, NoFlags, newData);
    RETURN TRUE;             (* new definition made successfully. *)
  ELSE
    (* Identifier does exist. Is it of the correct type? *)
    IF codeFound=code  THEN
      (* Existing identifier is of correct type. *)
      IF NOT (ErasedIdentifier IN flags) THEN
        (* Identifier is in active use. Dispose of its associated data. *)
        eraseProc( name);
        (* return to position in list, in case eraseProc messed it up. *)
        IdentFind(SmoothIdentList, name, codeFound, flags);
      END ; (* if NOT *)
      (* Existing identifier is of correct type, and not in active use. *)
      IdentGet( SmoothIdentList, HIGH( newData) + 1, dataPtr);
      (* replace old data with new *)
      IdentNewData( SmoothIdentList, NoFlags, newData);
      RETURN TRUE;
    ELSE
      PassError.MessageBox3(name, " cannot be redefined to be a ", 
                            nameOfClass);
      RETURN FALSE;
    END ; (* if codeFound *)
  END ; (* if codeFound *)
END NewSmoothIdent; 


PROCEDURE SmoothIdentErase();
  (* Mark the identifier just accessed, as erased; this means that it
    cannot be accessed, its associated data is undefined, and it cannot be
    re-defined as an identifier of any type other than its original type. 
    (Turns off "strong" flag too.)
  *)
BEGIN 
  IdentNewFlags( SmoothIdentList, IdentFlags{ErasedIdentifier});
END SmoothIdentErase; 


PROCEDURE SetStrong( VAR name : ARRAY OF CHAR);
  (* Mark this identifier as "strong". This mark will be retained until
    the identifier is erased or forgotten. It will be returned by 
    SmoothLookupType.
  *)
  VAR
    codeFound : IdentTypeCode;
    flags     : IdentFlags;
BEGIN
  IdentFind( SmoothIdentList, name, codeFound, flags);
  IF (codeFound = 0) OR (ErasedIdentifier IN flags) THEN HALT END;
  INCL(flags, StrongIdentifier);
  IdentNewFlags( SmoothIdentList, flags);
END SetStrong;


PROCEDURE SmoothIdentForgetType
          ( code : SmooTypeCode;                 (* in *)
            size : CARDINAL;                     (* in *)
            eraseProc : AddrProc                 (* in *)
          );
  (* Completely erase each ident of the specified type (whose data areas
    must be of the specified size). Before erasing it, calls eraseProc
    with it, to give caller a chance to clean up.
    (OK if eraseProc accesses other idents).
  *)
  VAR
    (* dataPtr2 is only for assertion to check this proc's logic. *)
    dataPtr1, dataPtr2   : SYSTEM.ADDRESS;
    foundAgain : BOOLEAN;
    flags : IdentFlags;

  PROCEDURE FindFirst( VAR dataPtr : SYSTEM.ADDRESS) : BOOLEAN;
    VAR
      name : IdentType;
  BEGIN
    IF IdentFindNext( SmoothIdentList, code, TRUE, flags, name) THEN
      GetLast( size, dataPtr);
      RETURN TRUE;
    END;
    RETURN FALSE;
  END FindFirst;

BEGIN 
  WHILE FindFirst( dataPtr1)  DO
    IF NOT (ErasedIdentifier IN flags) THEN
      eraseProc( dataPtr1);
      (* We call FindFirst again in case eraseProc accessed some other ID *)
      foundAgain := FindFirst( dataPtr2);
      IF NOT foundAgain OR (dataPtr2 # dataPtr1) THEN HALT END;
    END;
    IdentDelete( SmoothIdentList);
  END;
END SmoothIdentForgetType;


PROCEDURE EraseThisLabel( VAR pLabel : LabelHeaderPtr);
  (* Erase the label just found, but not its header; 
    returns ptr to the header
  *)
BEGIN
  IdentGet( SmoothLabelList, SYSTEM.SIZE(LabelHeader), pLabel);
  WITH pLabel^ DO
    VStorage.DeallocMem( LBH.handle, LBH.size);
  END;
END EraseThisLabel;


PROCEDURE PutLabel
          (     name         : ARRAY OF CHAR;    (* in *)
                label        : ARRAY OF CHAR     (* in *)
          )                  : BOOLEAN;          (* out - success? *)
  (*
    Associates the label with "name", which may be an identifier or 
    may be some other string, such as VARNAME(FILEID)  
    A blank label is the  same as no label (erases existing label if any).
   *)
  VAR
    flags     : IdentFlags;
    labelCode : IdentTypeCode;
    pLabel    : LabelHeaderPtr;
    labelHead : LabelHeader;
BEGIN 
  IdentFind( SmoothLabelList, name, labelCode, flags);
  IF PosUtils.IsBlank( label) THEN
    (* remove old label if any *)
    IF labelCode # 0 THEN
      EraseThisLabel(pLabel);
      IdentDelete( SmoothLabelList);
    END;
  ELSE
    WITH labelHead DO
      LBH.size := M2Strings.Length( label);
      IF NOT VStorage.AllocMem( LBH.handle, LBH.size) THEN
        PassError.MemoryShortage( "smooth label", FALSE);   (* not fatal *)
        RETURN FALSE;
      END;
      LowLevel.Move( SYSTEM.ADR(label), VStorage.LockMem( LBH.handle), 
                     LBH.size);
      VStorage.UnLockMem( LBH.handle);
    END;
    IF labelCode = 0 THEN
      (* no label for this ident yet; make one: *)
      IdentInsert( SmoothLabelList, name, LabelListCode, NoFlags, labelHead);
    ELSE
      EraseThisLabel(pLabel);
      pLabel^ := labelHead;
    END; (* if labelCode *)
  END; (* if PosUtils.IsBlank *)
  RETURN TRUE;
END PutLabel; 


PROCEDURE GetLabel
          (     name         : ARRAY OF CHAR;    (* in *)
            VAR label        : ARRAY OF CHAR     (* out *)
          )                  : BOOLEAN;          (* label exists. *)
  (* Returns the label associated with the identifier. Returns false if *)
  (* the label does not exist. (It will necessarily not exist if the *)
  (* identifier does not, or if it was blank on last Put.) *)
  VAR
    code : IdentTypeCode;
    flags: IdentFlags;
    pLabel : POINTER TO LabelHeader;
    size   : CARDINAL;
BEGIN 
  IdentFind( SmoothLabelList, name, code, flags);
  IF code=0 THEN
    RETURN FALSE;
  END;
  IdentGet( SmoothLabelList, SYSTEM.SIZE(pLabel^), pLabel);
  WITH pLabel^ DO
    size := Numbers.Min( HIGH(label), LBH.size);
    LowLevel.Move( VStorage.LockMem( LBH.handle), SYSTEM.ADR(label), size);
    label[size] := 0C;
    VStorage.UnLockMem( LBH.handle);
  END;
  RETURN TRUE;
END GetLabel; 


PROCEDURE DisposeAllLabels;
  VAR
    flags     : IdentFlags;
    name      : IdentType;
    pLabel    : LabelHeaderPtr;
  CONST
    FromStart = TRUE;
BEGIN
  WHILE IdentFindNext( SmoothLabelList, LabelListCode, FromStart, flags, name)
  DO
    EraseThisLabel( pLabel);
    IdentDelete( SmoothLabelList);
  END;
END DisposeAllLabels;


PROCEDURE ForgetAllUserIdents;
BEGIN
  DisposeAllLabels;
  (**** Hopefully, these Forget calls are in an efficient order; not sure: *)
  SmooGraphs.ForgetAllGraphs;
  SmooFileDefs.ForgetAllFileDefs;
  SmooVariables.ForgetAllVars;
  SmooTransforms.ForgetAllTransforms;
END ForgetAllUserIdents;



PROCEDURE DisposeLists;
  (* local (termproc) only, at this time. *)
BEGIN 
  DisposeAllLabels;
  IdentDispose( SmoothIdentList);
  IdentDispose( SmoothLabelList);
END DisposeLists; 


PROCEDURE ValidNameChar( c : CHAR) : BOOLEAN;
  (* Is this a character which is valid in an identifier name? *)
BEGIN
  CASE c OF
    "0".."9",
    "a".."z",
    "A".."Z",
    "_" :
    RETURN TRUE;
  ELSE
    RETURN FALSE
  END;
END ValidNameChar;


BEGIN (* module	*) 
  IdentNew( SmoothIdentList);
  IdentNew( SmoothLabelList);
  RTSMain.InstallTermProc( DisposeLists);
END  SmooIdent. (* implementation module *)
(* CRC = 13737; 96 05 02 15 25 40 *)
