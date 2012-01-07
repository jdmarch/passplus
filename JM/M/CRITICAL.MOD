IMPLEMENTATION MODULE Critical;
(*
Copyright (c) Delta Software, 1994-1997. All rights reserved.
System:     JDM Repertoire extesions
Last Edit:  September 11, 1997 10:26 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Critical error handler. Intercepts and fails all critical errors,
  and saves the error information for later retrieval.

Revision History:
  November 12-15, 1994 - new
  November 16, 1994 - don't export procs Clear and ErrorHappened.
    Include from FileIO, and export, proc CallDos.
    Add retryQueryProc, NoQueryProc, and ChangeQueryUntilTerm.
  September 11, 1997 - fix old bug in CriticalISR: PushA does not save DS!!
    (was calling occasional crash under NT).
*)
FROM SYSTEM IMPORT ADDRESS, GETREG, CODE, SETREG, AX, DI;
IMPORT RTSMain;
IMPORT StrEdit2, StringIO, LowLevel;


VAR
  CriticalErrorVector[0:90H]: ADDRESS;

  (* these store the status of the last critical error: *)
  critError   : BOOLEAN;
  lastDiskError   : BOOLEAN;
  lastDriveLetter : CHAR;
  lastErrorCode   : CARDINAL;

  (* this says whether callers of CallDos want critical error retries. *)

  saveQueryProc : RetryQueryProc;
  saveSet       : BOOLEAN;


PROCEDURE ChangeQueryUntilTerm( pv : RetryQueryProc);
  (* set retryQueryProcVar; it will be reset when current overlay terminates. *)
BEGIN
  IF saveSet THEN HALT END;
  saveQueryProc := retryQueryProcVar;
  saveSet := TRUE;
  RTSMain.InstallTermProc( ResetSavedQueryProc);
  retryQueryProcVar := pv;
END ChangeQueryUntilTerm;


PROCEDURE ResetSavedQueryProc;
BEGIN
  IF NOT saveSet THEN HALT END;
  retryQueryProcVar := saveQueryProc;
  saveSet := FALSE;
END ResetSavedQueryProc;


(*$S-*)(*$T-*)(*$R-*)
(* NOTE: This proc must NEVER be compiled with any error checking. *)
PROCEDURE CriticalISR;
  VAR
    (*$A-*)
    AXreg, DIreg :
      RECORD
        CASE CARDINAL OF
            0 : card  : CARDINAL;
          | 1 : bits  : BITSET;
          | 2 : low, high: CHAR;
        END;
      END; (* record  *)
    (*$A=*)

  CONST
    NotDiskErrorBit = 15;
    ReturnFail  = 3;
    Iret   = 0CFH;
    STI    = 0FBH;
    Leave  = 0C9H;
    PushA  = 060H;
    PopA   = 061H;
    PushDS = 01EH;
    PopDS  = 01FH;
BEGIN
  CODE( STI);                (* interrupts on again. *)
  CODE( PushA);              (* save all non-segment registers on stack *)
  CODE( PushDS);             (* DS will be changed to access global vars  *)

  GETREG( AX, AXreg.card);
  GETREG( DI, DIreg.card);
  critError := TRUE;
  lastDiskError := NOT (NotDiskErrorBit IN AXreg.bits);
  lastDriveLetter := CHR( ORD(AXreg.low) + ORD("A") );
  lastErrorCode := ORD(DIreg.low);

  CODE( PopDS);
  CODE( PopA);
  SETREG( AX, ReturnFail);
  CODE( Leave);
  CODE( Iret);
END CriticalISR;
(*$S=*)(*$T=*)(*$R=*)


PROCEDURE ClearError;
  (* Local. Call before a dos operation, then check ErrorHappened afterwards. *)
BEGIN
  critError := FALSE;
END ClearError;


PROCEDURE ErrorHappened
          ( VAR errorCode    : StringIO.ErrorMessage;
            VAR diskErr      : BOOLEAN;
            VAR driveLetter  : CHAR
          )                  : BOOLEAN;
  (* Local. Say whether a critical error has occurred since last ClearError,
     and set errorCode accordingly.
     If error, then say whether it was a disk error, and if so,
     what drive the error was on.
  *)
  CONST
    FirstCritErr = StringIO.WriteProtect;
    LastCritErr  = StringIO.GeneralFailure;
BEGIN
  IF critError THEN
    diskErr := lastDiskError;
    IF lastErrorCode > ORD(LastCritErr) - ORD(FirstCritErr) THEN
      errorCode := StringIO.CriticalFail;
    ELSE
      errorCode   := VAL( StringIO.ErrorMessage,
                          ORD(FirstCritErr) +  lastErrorCode
                        );
    END;
  ELSE
    diskErr   := FALSE;
    errorCode := StringIO.NoError;
  END;
  IF diskErr THEN
    driveLetter := lastDriveLetter;
  ELSE
    driveLetter := " ";
  END;
  RETURN critError;
END ErrorHappened;



PROCEDURE CallDos( VAR regs : LowLevel.regpack);
  (* This is used to replace calls to PMI's LowLevel.msdos, when they
    might result in a critical error. If FailAllCriticalErrors is set
    to false, then will ask user whether to retry some critical errors.
  *)
  VAR
    saveregs : LowLevel.regpack;
    errorCode    : StringIO.ErrorMessage;
    diskErr      : BOOLEAN;
    driveLetter  : CHAR;
    errorStr     : ARRAY [0..120] OF CHAR;
BEGIN
  LOOP
    saveregs := regs;
    ClearError;
    LowLevel.msdos(regs);
    IF NOT ErrorHappened( errorCode, diskErr, driveLetter) THEN
      EXIT;
    END;
    regs.a.l := CHR(ORD(errorCode));   (* error code in case we don't retry. *)
    IF NOT ( diskErr AND
             ( (errorCode = StringIO.WriteProtect) OR
               (errorCode = StringIO.DriveNotReady)
           ) )
    THEN
      EXIT;
    END;
    StringIO.ErrorMsgToStr( errorCode, errorStr);
    StrEdit2.Concat4(errorStr, " error on drive ", driveLetter, 
          ":. Do you want to try again after correcting this?", errorStr);
    IF NOT retryQueryProcVar( errorStr) THEN
      EXIT;
    END;
    regs := saveregs;        (* prepare to try again. *)
  END; (* loop  *)
END CallDos;


PROCEDURE NoQuery( VAR str : ARRAY OF CHAR) : BOOLEAN;
  (* Just returns FALSE. *)
  (* Normally, only used as a parm to ChangeQueryQueryUntilTerm *)
BEGIN
  RETURN FALSE;
END NoQuery;


BEGIN
  retryQueryProcVar := NoQuery;
  saveSet := FALSE;
  CriticalErrorVector := ADDRESS(CriticalISR);
  critError := FALSE;
END Critical.
(* CRC = 07042; 97 09 11 10 26 50 *)
