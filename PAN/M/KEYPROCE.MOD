IMPLEMENTATION MODULE KeyProcess;
(*
Copyright (c) Delta Software, 1988-1997. All rights reserved.
System:     Repertoire 1.5 extension
Last Edit:  March 19, 1997 1:27 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  In basic form just provides a replacement Repertoire KeyHit procedure
  so that dos won't screw up some keys, and also provides a procedure
  KeyStruck so the user can check if a key was struck.

  In more sophisticated form, permits processing to continue in parallel
  while user input is being requested by Repertoire screen routines.

  The main process initializes by calling ReserveKeyProcessMem. Then
  it calls BeginKeyProcess to start a subsidiary process, referred to as
  the key process, which is the only one allowed to talk to the keyboard.
  The key process runs until it requests input, or until it steps aside
  by calling WaitForKeyCheck. When one of these happens, it is the main
  process's turn, until it calls KeyCheck. When this happens, the key
  process will continue, unless it is waiting for a keystroke that hasn't
  happened yet. And so forth.

  There are four booleans variables which are used here:

    1. KeyWasRead. This indicates that proc KeyStruck got a key from
    dos, but this has not yet been passed on via proc KeyHit. The key
    value is saved in lastKeyRead. KeyWasRead is set in KeyStruck, and
    reset in KeyHit after the key value is taken. (But if another key
    is pending, it is set again by an immediate call to KeyStruck.)

    2. InterruptWaiting. This indicates that a keyboard interrupt occurred,
    but KeyStruck has not yet been called. It is set in the ISR, and reset
    in KeyStruck.

    If neither KeyWasRead nor InterruptWaiting, there are no keystrokes
    pending. (Both these can also be reset in KeyStruck if the keyboard
    buffer is cleared to prevent typeahead.)

    3. WaitingForKeyCheck simply signals that the key process has called
    WaitForKeyCheck, and is waiting for a KeyCheck to resume its work.
    When called by the main process, KeyCheck checks this, and if it is on,
    tranfers back to the key process, which then turns it off and continues.

    4. ReadyForKeyCheck, which is exported (read only, please), does not
    logically need to exist. Its purpose is to assure the main process that
    if it were to call KeyCheck, the effort would not be a waste of cycles.
    It is only checked from the main process, so there are only a few
    places where we have to worry about setting/resetting it:
      a) It is turned on when a keyboard interrupt occurs.
      b) It is turned on when the key process calls WaitForKeyCheck,
         just before the transfer back to the main process.
         ("yes, I could continue if you would give me a chance").
      c) It is set appropriately just before KeyHit transfers back
         to the main process, depending on KeyWasRead and InterruptWaiting.
      d) It is turned off when the main process calls KeyCheck, which is
         typically just before a transfer to the key process, which may
         set it as described just above before returning to main process.



Revision History:
  April 25, 1988 - beginning first draft.
  May 11, 1988 - PMI's BigSet renamed to BigSets; added comments.
  July 1, 1988 - when the overlay that calls BeginKeyProcess
    terminates, the process will terminate, so release the workspace.
  July 1, 1989 - no longer need to export KeyHit2, because with Rep 1.5e,
    KbdInput.KeyHit is a procedure variable which we can set and reset.
  August 25, 1989 - replace Storage with VStorage.
    Move workspaceSize param from BeginKeyProcess to new ReserveKeyProcMem.
  November 22, 1989 - add simple key interrupt handler so that users don't
    have to go through a DOS call (implicit in KeyCheck) to see whether there
    is keyboard activity.
  November 30, 1989 - must reset ReadyForKeyCheck in KeyCheck. More comments.
  November 30, 1989 - add KeyProcessEndsItself.
  December 2, 1989 - KeyCheck turn off ReadyForKeyCheck even when
    not ConcurrentKeyBoard.
  March 11, 1990 - add KeyStruck.
  December 26, 1992 - use dos function 6 instead of 8 and B, because
    the latter hand over control-C processing to DOS.
    To do this, enhance KeyStruck and use it locally as well as externally.
    Add boolean InterruptWaiting for a small efficiency gain.
    Simplify KeyCheck and KeyHit2 substantially. Improve documentation.
    Qualify imports.
    Use RTSIntPROC.RemoveIntProc, not FreeIntPROC, which removes all
    handlers, not just the one!
  November 30, 1994 - use OvlTermProc instead of VStorage for
    workspace memory.
  February 12, 1995 - add PauseKeyProcess, ResumeKeyProcess.
  February 20, 1995 - fix old bug: In KeyHit2, when not TypeAheadLegal,
    must also set DL before calling dos.
  3/19/97 - bugs under NT 4.0, only when ConcurrentKeyboard is active:
    When numlock is on, it is applied to cursor keypad and all extended keys
    are repeated 4x, so RightArrow is read 6666.
    When numlock is turned off after entering VDM, then cursor keypad keys
    are repeated 2x (but not INS, nor function nor Alt-keys, nor numeric
    keypad cursor keys.)
    Temporary partial workaround : /NTKEY switch, to filter out alternate
    extended keys. (Not very useful; See note in code).


  *** Note: currently have no way of restarting within one overlay.
  *** However this should be relatively easy, now that KeyHit can be
  *** saved and restored. (NB PMI should export KeyHitType, but don't).

*)
IMPORT SYSTEM;
IMPORT RTSIntPROC, Devices, RTSMain;
IMPORT BigSets, LowLevel, KbdInput, OvlTermProc;
IMPORT OsInterface;

VAR
  WaitingForKeyCheck, (* set by WaitForKeyCheck; unset when KeyCheck notices. *)
  InterruptWaiting,  (* set by ISR, only checked once, and is unset whenever
                        there's a keyboard read, even if it is a read of a
                        prior keystroke. *)
  ConcurrentKeyboard: BOOLEAN;
  KeyWasRead        : BOOLEAN;  (* key was read but not yet requested. *)
  lastKeyRead       : CARDINAL; (* holds last key that was read from dos. *)

  SaveKeyHit : PROCEDURE( KbdInput.KeyNumSet ): CARDINAL;(* save PMI's KeyHit.*)
  KeyProcess,
  MainProcess       : SYSTEM.PROCESS;
  workspace         : SYSTEM.ADDRESS;
  wsSize            : CARDINAL;
  origKeyVector     : SYSTEM.ADDRESS;
  origSpareVector   : SYSTEM.ADDRESS;

  (* The next two vars are used in Pause/ResumeKeyProcess: *)
  pauseLevel        : CARDINAL;
  saveConcurrentKeyboard : BOOLEAN;

  (* These vars are for the 3/97 fudge for the NT 4.0 dupe key bug. *)
  fudgeGuardNT : BOOLEAN;
  pendingNTDuplicate : BOOLEAN;
  pendingDuplicate : CARDINAL;

CONST
  keyVector   = 9;
  spareVector = 60H;         (**** NOTE this value should be configurable. *)

PROCEDURE KeyProcTermProc;
  (* Deallocates workspace, and resets keyboard interrupt vector. *)
BEGIN
  IF wsSize # 0 THEN
    wsSize := 0;
    (* restore keyboard and spare vectors to original condition. *)
    RTSIntPROC.RemoveIntPROC( keyVector);
    Devices.RestoreInterruptVector( spareVector, origSpareVector);
  END;
END KeyProcTermProc;


PROCEDURE KeyISR;
  (* Actual keyboard ISR. Is entered asynchronously. *)
  (* Just sets flags and then chains to old keyboard interrupt handler. *)
BEGIN
  ReadyForKeyCheck := TRUE;
  InterruptWaiting := TRUE;
  SYSTEM.CODE(55H); SYSTEM.SWI( spareVector ); SYSTEM.CODE(5DH);
END KeyISR;


(* These procs are to be called by the main process: *)

PROCEDURE ReserveKeyProcessMem(  workspaceSize : CARDINAL);
  (* Before actually starting the keyprocess, reserve its memory. *)
BEGIN
  IF wsSize # 0 THEN
    HALT;            (* can't reserve keyprocess mem twice in same overlay. *)
  END;
  OvlTermProc.AllocateAuto( workspace, workspaceSize, "key process");
  wsSize := workspaceSize;
  (* The following is just done here to match the restore in termproc. *)
  Devices.SaveInterruptVector( spareVector, origSpareVector);

  RTSMain.InstallTermProc( KeyProcTermProc);
END ReserveKeyProcessMem;


PROCEDURE BeginKeyProcess( kp : PROC);
  (* Start the keyprocess; will return after keyprocess has begun. *)
  (* Also chains routine KeyISR onto the keyboard interrupt chain. *)
BEGIN
  IF (wsSize=0) OR (KeyProcess # NIL) THEN
    HALT;           (* either no mem initialized or illegal restart *)
  END;
  IF OsInterface.CheckCommandLine("/NTKEY") THEN
    fudgeGuardNT := TRUE;
    pendingNTDuplicate := FALSE;
  END; (* if *)
  Devices.SaveInterruptVector( keyVector, origKeyVector);
  (* We will summon original kbd vector by sofware int to spareVector. *)
  Devices.RestoreInterruptVector( spareVector, origKeyVector);
  RTSIntPROC.SetIntPROC( KeyISR, keyVector);
  ConcurrentKeyboard := TRUE;
  SYSTEM.NEWPROCESS( kp, workspace, wsSize, KeyProcess); (* sets up proc address *)

  (* Now begin the proc, running it until it transfers via either *)
  (* a direct call to WaitForKeyCheck, or an indirect call to KeyHit2 *)
  (* (via any key consumer such as a screen manager.) *)
  SYSTEM.TRANSFER( MainProcess, KeyProcess);  (* run the proc until it *)
END BeginKeyProcess;


PROCEDURE EndKeyProcess;
BEGIN
  ConcurrentKeyboard := FALSE;
  WaitingForKeyCheck := FALSE;
  ReadyForKeyCheck   := FALSE;
  fudgeGuardNT := FALSE;
  pendingNTDuplicate := FALSE;
  KeyProcess := NIL;
  MainProcess:= NIL;
END EndKeyProcess;


PROCEDURE KeyProcessEndsItself;
  (* Key process calls this when it is done. This transfers control *)
  (* back to the main process, and never returns. *)
BEGIN
  IF ConcurrentKeyboard THEN
    ConcurrentKeyboard := FALSE;
    WaitingForKeyCheck := FALSE;
    ReadyForKeyCheck   := FALSE;
    SYSTEM.TRANSFER( KeyProcess, MainProcess);                    (** **)
    HALT;
  END;
END KeyProcessEndsItself;


PROCEDURE KeyStruck() : BOOLEAN;
  (* From the external user's point of view, this proc just checks whether
     a key has been struck and does nothing else. Actually, since the dos
     function which checks this also gets the key from the buffer, this
     proc may also perform a direct console read, function 6. This function
     bypasses DOS char filtering, thus permits Ctrl-C, Alt-R, Alt-W, Alt-Q
     to be read correctly. Sets lastKeyRead to the extended character value.
     (ascii value if exists, else 256 plus scan code.)
     If and only if this returns TRUE, then lastKeyRead will be defined.
  *)
  VAR
    rgstr : LowLevel.regpack;
  CONST
    ZeroFlag = 6;
BEGIN
  InterruptWaiting := FALSE;
  (* if key is already waiting, we are done. *)
  IF NOT KeyWasRead THEN
    lastKeyRead := 511;      (* hopefully, not in any KeyNumSet. *)
    rgstr.a.h := CHR(6);    (* function Direct Console I/O *)
    rgstr.d.l := CHR(0FFh); (* request input. *)
    LowLevel.msdos(rgstr);
    KeyWasRead := NOT (ZeroFlag IN rgstr.flags);
    IF KeyWasRead THEN
      IF rgstr.a.l = 0c THEN    (* extended character, so re-read. *)
        rgstr.a.h := CHR(6);
        rgstr.d.l := CHR(0FFh);
        LowLevel.msdos(rgstr);
        lastKeyRead := ORD(rgstr.a.l) + KbdInput.Extended;
        IF fudgeGuardNT THEN
          (**** This doesn't work very well. Actually only the cursor pad keys,
            and of these not the Insert key, need to be compensated here.
            So, e.g., if we press F1, we get out of synch as long as the
            user presses arrow keys etc. When a regular key is pressed (or
            F1 again to cancel the error by compounding it), then it
            works ok again.
            The only real solution for now is not to use this pad under NT.
            I still have no idea why the problem only happens when the kbd
            interrupt is trapped.
            *)
          IF NOT pendingNTDuplicate THEN
            pendingNTDuplicate := TRUE;
            pendingDuplicate := lastKeyRead;
          ELSE
            IF pendingDuplicate = lastKeyRead THEN
              lastKeyRead := 511; (* don't accept the (false, we hope) echo *)
            END;
            pendingNTDuplicate := FALSE;
          END; (* if not *)
        END; (* if fudgeGuardNT *)
      ELSE
        lastKeyRead := ORD(rgstr.a.l);
        pendingNTDuplicate := FALSE;
      END;
    END;
  END;
  RETURN KeyWasRead;
END KeyStruck;


PROCEDURE KeyCheck;
  (* Called by main process, often (but not necessarily) after it notes *)
  (* that ReadForKeyCheck is true. *)
  (* Permit KeyProcess to proceed if possible, until next key requested *)
  (* or next WaitForKeyCheck.  *)
BEGIN
  ReadyForKeyCheck := FALSE;  (* may be set again in key process. *)
  IF ConcurrentKeyboard AND (WaitingForKeyCheck OR KeyStruck() ) THEN
    (* Actual transfer here will be either to the end of WaitForKeyCheck, *)
    (* or to KeyHit2 to permit reading a key and using it.  *)
    SYSTEM.TRANSFER(MainProcess, KeyProcess);                       (** **)
  END;
END KeyCheck;


(* To be called by the key process: *)

PROCEDURE WaitForKeyCheck;
  (* Call from the key process during lengthy computations or disk access, *)
  (* to permit the main process to proceed until it calls Keycheck. *)
  (* Note: sets ReadyForKeyCheck TRUE, to signal the main process that *)
  (* the key process is waiting to proceed (which it will when the main *)
  (* process calls KeyCheck.) *)
BEGIN
  IF ConcurrentKeyboard THEN
    WaitingForKeyCheck := TRUE;
    ReadyForKeyCheck   := TRUE;                            (** **)
    SYSTEM.TRANSFER( KeyProcess, MainProcess);                    (** **)
    WaitingForKeyCheck := FALSE;
  END;
END WaitForKeyCheck;


PROCEDURE KeyHit2( LegalKeys: KbdInput.KeyNumSet ): CARDINAL;
  (* replaces PMI's KbdInput.DefaultKeyHit: *)
  (* KeyHit2 is called from the key process. When it is called, control *)
  (* is transferred to the main process until two things happen: *)
  (*   - a key is hit (so that ReadyForKeyCheck is set true, and *)
  (*   - KeyCheck is called by the main process. *)
  (* At this point, the key can be read, and KeyHit2 returns (if the key *)
  (* is in the current keyset.) *)
  VAR
    rgstr : LowLevel.regpack;
    dumBool : BOOLEAN;
BEGIN
  IF NOT KbdInput.TypeAheadLegal THEN
    KeyWasRead := FALSE;
    InterruptWaiting := FALSE; (* if gets turned on in next few lines, no
                                  problem. not really a critical section. *)
    rgstr.a.h := CHR(0Ch);  (* clear input buffer and perform subfunction *)
    rgstr.a.l := CHR(6);    (* sub-function Direct Console I/O *)
    rgstr.d.l := CHR(0FFh); (* request input. *)
    LowLevel.msdos(rgstr);
  END;
  REPEAT
    IF ConcurrentKeyboard THEN
      (**** critical section for ReadyForKeyCheck. *)
      ReadyForKeyCheck := KeyStruck();
      IF InterruptWaiting THEN
        ReadyForKeyCheck   := TRUE;
      END;
      SYSTEM.TRANSFER( KeyProcess, MainProcess);                  (** **)
      (* KeyCheck won't come back here unless character is available. *)
    END;
    dumBool := KeyStruck();
    KeyWasRead := FALSE;
  UNTIL BigSets.InSet( LegalKeys, lastKeyRead);
  RETURN lastKeyRead;
END KeyHit2;


PROCEDURE PauseKeyProcess;
  (* Temporarily turn the key process off, so key input can be read
    from either key process or main process (typically via KbdInput.KeyHit).
    After the key input, user should call ResumeKeyProcess.
    (This call pair is safe to use whether key process exists or not.)
    The call pair may be nested: Pause, Pause, Resume, Resume.
    Both KeyCheck and WaitForKeyCheck are no-ops when key process is paused.
  *)
BEGIN
  IF pauseLevel = 0 THEN
    saveConcurrentKeyboard := ConcurrentKeyboard;
    ConcurrentKeyboard := FALSE;
  END;
  INC(pauseLevel);
END PauseKeyProcess;


PROCEDURE ResumeKeyProcess;
  (* Undoes the effect of PauseKeyProcess. *)
BEGIN
  IF pauseLevel = 0 THEN HALT END;
  DEC(pauseLevel);
  IF pauseLevel = 0 THEN
    ConcurrentKeyboard := saveConcurrentKeyboard;
  END;
END ResumeKeyProcess;


BEGIN  (* module KeyProcess *)
  (* replace PMI's default key handler. *)
(*  SaveKeyHit := KbdInput.KeyHit;*)
  KbdInput.KeyHit := KeyHit2;
  EndKeyProcess;
  wsSize := 0;
  KeyWasRead := FALSE;
  pauseLevel := 0;
END KeyProcess. (* implementation module *)
(* CRC = 40071; 97 03 19 13 27 32 *)
