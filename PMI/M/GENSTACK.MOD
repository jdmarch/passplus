(*Start of JPI directives :
(*$D DATA*)
(*$M ListSys*)
  End of JPI directives*)

IMPLEMENTATION MODULE GenStacks;
(*
 *  REPERTOIRE
 *  Release 1.5
 *  By Charles Bradford and Cole Brecheen
 *  (c) Copyright 1985, 1986, 1987, 1988 PMI
 *  Portland, Oregon
 *  All rights reserved
 *  (503) 777-8844
 *
 *)


IMPORT ErrorManager;
IMPORT VStorage;
IMPORT SYSTEM;

CONST
  StackError = 'Misuse of stack: pop in wrong order or omission of NewStack';

TYPE
  StackPtr = POINTER TO StackElem;
  HandleAndPtr =
    RECORD
      CASE : BOOLEAN OF
        TRUE: han: VStorage.MemHandle;
      | FALSE: ptr: StackPtr;
      END;
    END;
      (*This is dangerous, but it helps us walk through stacks
        in Logitech's RTD.*)

  StackElem =
    RECORD
      prv : HandleAndPtr;
      CASE typ : CHAR OF
        'B' : ByteVal: SYSTEM.BYTE;
      | 'W' : WordVal: SYSTEM.WORD;
      | 'A' : AddressVal: SYSTEM.ADDRESS;
      END;
    END;


VAR
  NullH: AStack;


  PROCEDURE NewNode( VAR TheStack: AStack );
    VAR
      TmpStackPtr : AStack;
      TmpPtr : StackPtr;
    BEGIN
      IF NOT VStorage.AllocMem( TmpStackPtr, SYSTEM.TSIZE(StackElem) ) THEN
        ErrorManager.WARN( 'Out of memory' );
        RETURN;
      END;
      TmpPtr := VStorage.LockMem( TmpStackPtr );
      TmpPtr^.prv.han := TheStack;
      TheStack := TmpStackPtr;
      VStorage.UnLockMem( TmpStackPtr );
    END NewNode;


  PROCEDURE DisposeNode( VAR TheStack: AStack );
    VAR
      TmpStackPtr : AStack;
      TmpPtr : StackPtr;
    BEGIN
      TmpPtr := VStorage.LockMem( TheStack );
      TmpStackPtr := TmpPtr^.prv.han;
      VStorage.UnLockMem( TheStack );
      VStorage.DeallocMem( TheStack, SYSTEM.TSIZE(StackElem) );
      TheStack := TmpStackPtr;
    END DisposeNode;


  PROCEDURE PushByte( VAR TheStack: AStack; TheByte: SYSTEM.BYTE);
    VAR
      TmpPtr : StackPtr;
    BEGIN
      NewNode( TheStack );
      TmpPtr := VStorage.LockMem( TheStack );
      TmpPtr^.typ := 'B';
      TmpPtr^.ByteVal := TheByte;
      VStorage.UnLockMem( TheStack );
    END PushByte;

  PROCEDURE PushWord( VAR TheStack: AStack; TheWord: SYSTEM.WORD);
    VAR
      TmpPtr : StackPtr;
    BEGIN
      NewNode( TheStack );
      TmpPtr := VStorage.LockMem( TheStack );
      TmpPtr^.typ := 'W';
      TmpPtr^.WordVal := TheWord;
      VStorage.UnLockMem( TheStack );
    END PushWord;

  PROCEDURE PushAddress( VAR TheStack: AStack; TheAddress: SYSTEM.ADDRESS );
    VAR
      TmpPtr : StackPtr;
    BEGIN
      NewNode( TheStack );
      TmpPtr := VStorage.LockMem( TheStack );
      TmpPtr^.typ := 'A';
      TmpPtr^.AddressVal := TheAddress;
      VStorage.UnLockMem( TheStack );
    END PushAddress;

  PROCEDURE PopByte( VAR TheStack: AStack ): SYSTEM.BYTE;
    VAR
      TmpPtr : StackPtr;
      TmpByte : SYSTEM.BYTE;
    BEGIN
      TmpPtr := VStorage.LockMem( TheStack );
      IF TmpPtr^.typ # 'B' THEN
        ErrorManager.WARN( StackError );
      END;
      TmpByte := TmpPtr^.ByteVal;
      VStorage.UnLockMem( TheStack );
      DisposeNode( TheStack );
      RETURN TmpByte;
    END PopByte;

  PROCEDURE PopWord( VAR TheStack: AStack ): SYSTEM.WORD;
    VAR
      TmpPtr : StackPtr;
      TmpWord : SYSTEM.WORD;
    BEGIN
      TmpPtr := VStorage.LockMem( TheStack );
      IF TmpPtr^.typ # 'W' THEN
        ErrorManager.WARN( StackError );
      END;
      TmpWord := TmpPtr^.WordVal;
      VStorage.UnLockMem( TheStack );
      DisposeNode( TheStack );
      RETURN TmpWord;
    END PopWord;

  PROCEDURE PopAddress( VAR TheStack: AStack ): SYSTEM.ADDRESS;
    VAR
      TmpPtr : StackPtr;
      TmpAddress : SYSTEM.ADDRESS;
    BEGIN
      TmpPtr := VStorage.LockMem( TheStack );
      IF TmpPtr^.typ # 'A' THEN
        ErrorManager.WARN( StackError );
      END;
      TmpAddress := TmpPtr^.AddressVal;
      VStorage.UnLockMem( TheStack );
      DisposeNode( TheStack );
      RETURN TmpAddress;
    END PopAddress;

  PROCEDURE NewStack( VAR TheStack: AStack );
    BEGIN
      VStorage.NilHandle( MainStack );
    END NewStack;

BEGIN
  VStorage.NilHandle( MainStack );
  VStorage.NilHandle( NullH );
END GenStacks.
