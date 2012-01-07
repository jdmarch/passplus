IMPLEMENTATION MODULE DTCompress;
(*
Copyright (c) Delta Software, 1989-1995. All rights reserved.
System:     PASS
Last Edit:  February 16, 1995 8:12 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Compress or decompress digitized samples.

Revision History:
  September 15-16, 1989 - extracted from DTDigIO: simple compression only.
  November 7, 1989 - new ChanProcType, and param to InitCompress, so that
    this module won't be directly dependent on DTDigIO, and can be tested
    more easily.
  November 8-12, 1989 - add startingValue parameter, and initialize first
    buffer header in InitCompress (was prev done in DTDigIO.InitOutput,
    but since all other buf heads are init here, this is more consistent.)
    Add readBufProc param to InitCompress, change Decompress to read bufs.
  December 2, 1990 - change output buffer and proc to use mem handle, not addr
  February 11, 1991 - change Decompress so that its source is always
    given explicitly. (So it can be used during Digitization or for
    later rereading, as during reanalysis.) New proc InitDecompress.
  February 15, 1991 - have ReadProcType and Decompress return boolean.
    Add proc TerminateBuffer.
  April 9, 1991 - optimize and remove checks on inner loops.
  June 9, 1991 - call to WriteBuffer now returns bool.
  June 10-11, 1991 - add shorthand qualifiers, decompress comments.
  November 11, 1992 - ChannelRange etc from PassTypes not DTChannels now.
  July 14, 1994 - use NativeChanRange instead of ChanRange, to avoid
    unnecessary storage allocation.
  January 15, 1995 - assembly routine for DecompressChunk. Also change
    the final parm of this proc from skipping to its opposite, doOutput.
  February 14-16, 1995 - Decompress will no longer abort if input is damaged;
    instead, will display and log error message, , return false, and continue.
    Remove some old diagnostic code (w/variable startSamIndex2) from
    output proc StartBuf.
    Compress will no longer abort if write error; instead, rely on DTDigIO1
    to inform the user as appropriate. 
    Proc Compress now returns bool success, and fileError.
    WriteProcType also returns ErrorMessage type.

*)
FROM SYSTEM IMPORT SETREG, GETREG, CODE, DS, ES, SI, DI, BX, CX, DX,
  BYTE, ADR, ADDRESS;
IMPORT LowLevel, Numbers, VStorage, StrConv, StringIO;
IMPORT PassTypes, PassError;
FROM PassTypes  IMPORT 
  SAMPLE, SampleCount, SampleCount0, PSamples, MinRawSample, MaxRawSample;
IMPORT DTDigFile;


CONST                        (* constants for simple compression *)
  LargestSmall = 127;
  EscapeValue  = 128;

TYPE
  DYTYPE =
    (* record variant to permit byte-by-byte output  or input of dy. *)
    RECORD
      CASE BOOLEAN OF
        TRUE : int : INTEGER; |
        FALSE: lo, hi : BYTE;
      END; (* case BOOLEAN *)
    END; (* record  *)

VAR
  CompressInfo : ARRAY PassTypes.NativeChanRange OF
    RECORD COM :  (* shorthand qualifier. *)
    RECORD      
      (* the following do not change after initialization: *)
      memOutBuf   : VStorage.MemHandle;(* output buffer & header *)
      dataBytes   : CARDINAL;          (* # data bytes in output buffer. *)
      WriteBuffer : WriteProcType;  (* how to write the filled buffer. *)

      (* the following change at the end of each call to Compress. *)
      lastSampOut   : SAMPLE;          (* last sample compressed. *)
      iNextByteOut  : CARDINAL;        (* index of next byte in out buf *)
      countSampsOut : SampleCount;     (* count of samples compressed. *)
    END; (* record  *)
    END; (* record  *)

  DecompressInfo : ARRAY PassTypes.NativeChanRange OF
    RECORD DCO :  (* shorthand qualifier. *)
    RECORD      
      (* the following do not change after initialization: *)
      dataBytes   : CARDINAL;          (* # data bytes in output buffer. *)
      ReadBuffer  : ReadProcType;      (* how to reread the next buffer. *)

      (* Set and used in Decompress: *)
      bufStartSampIndex : SampleCount;  (* start pos of input buf. *)
      iNextByteRead: CARDINAL; (* index of next data in input buffer. *)
      lastSampleIn : SAMPLE; (* last sample decompressed, before nextReadPos *)
      sampsPassed: CARDINAL; (* # samples decompressed from input buffer. *)
    END; (* record  *)
    END; (* record  *)


PROCEDURE InitCompress
          (     chan         : PassTypes.NativeChanRange;(* in - which channel *)
                memOut       : VStorage.MemHandle;(* in- ^ to output buffer.*)
                nDataBytes   : CARDINAL;         (* in - # data bytes in buf *)
                startingValue: SAMPLE;           (* in - implicit prev sampl *)
                writeBufProc : WriteProcType     (* in - proc to write buf. *)
          );
  (* Identify a digitization channel with an output buffer (+header), *)
  (* Initializes the output buffer header. *)
  (* Starting value is the assumed value of the sample before the first. *)
  (* The writeBufProc is to be called each time the output buffer is full *)
  (* and must be written. *)
  VAR
    pOut : DTDigFile.DigIOBufPtr;
BEGIN (* procedure InitCompress *)
  WITH CompressInfo[chan] DO
    pOut := VStorage.LockMem( memOut);
    WITH pOut^ DO
      header.chanNum       := chan;
      header.startSamIndex := SampleCount0;
      header.numSamples    := 0;
      header.prevSample    := startingValue;
    END; (* with pOut *)
    VStorage.UnLockMem( memOut);
    COM.lastSampOut := startingValue;
    COM.memOutBuf   := memOut;
    COM.dataBytes   := nDataBytes;
    COM.WriteBuffer := writeBufProc;
    COM.iNextByteOut:= 0;
    COM.countSampsOut    := SampleCount0;
  END; (* with CompressInfo *)
END InitCompress; (* procedure *)


PROCEDURE InitDecompress
          (     chan         : PassTypes.NativeChanRange;(* in - which channel *)
                nDataBytes   : CARDINAL;         (* in - # data bytes in buf *)
                readBufProc  : ReadProcType      (* in - proc to read nxt buf. *)
          );
  (* Decompression, unlike compression, does not always use the same *)
  (* I/O buffer. Sometimes the data may be decompressed after reading it *)
  (* from disk, and sometimes directly from the output buffer which has *)
  (* not yet been written to disk. *)

BEGIN (* procedure InitDecompress *)
  WITH DecompressInfo[chan] DO
    DCO.dataBytes   := nDataBytes;
    DCO.ReadBuffer  := readBufProc;
    DCO.bufStartSampIndex := MAX(SampleCount);   (* forces 1st time init  *)
  END; (* with DecompressInfo *)
END InitDecompress; (* procedure *)


PROCEDURE Compress
          (     channel      : PassTypes.NativeChanRange;     (* in *)
                pIn          : PSamples;  (* in - samples to compress *)
                nSamp        : CARDINAL;  (* in -  # samples to compress *)
                fileError    : StringIO.ErrorMessage  (* out *)
          )                  : BOOLEAN;   (* out - false if write error. *)
  (* Compresses the requested number of samples into the output buffer. *)
  (* If output buffer fills, writes it, resets it, and continues. *)
  (* Side effect: updates the buffer header for this channel, *)
  (* whether or not it is written. *)
  VAR
    (* The following are initialized from array DigIOInfo, at the *)
    (* start of each use of Compress. *)
    outBuf : DTDigFile.DigIOBufPtr;
    iBufMax: CARDINAL;

    (* The following are initialized as above; also new values are put back *)
    (* into array DigIOInfo at the end of Compress, for next time. *)
    yp          : SAMPLE;
    iOut        : CARDINAL;
    pointCount  : SampleCount;

    iIn : CARDINAL;
    y   : SAMPLE;
    dy  : DYTYPE;
    Escaping : [0..2];       (* used to keep escape combos in same buffer. *)
    outputOK : BOOLEAN;


  PROCEDURE StartBuf;
    (* For this channel, fill in the buffer header and start the data ptr. *)
    (* Note: header of the first buffer is filled in InitCompress, not here. *)
    (* In order that each output buffer be decompressable independently, *)
    (* An escape sequence should not span 2 buffers. If one has been *)
    (* started at the end of the previous block, it must be restarted. *)
  BEGIN (* procedure StartBuf *)
    iOut := 0;
    WITH outBuf^ DO
      header.chanNum := channel;
      INC( header.startSamIndex, header.numSamples);
      header.numSamples := 0;
      IF Escaping = 0 THEN
        (* normal handling; not in middle of an escape sequence. *)
        header.prevSample := y;
      ELSE
        (* we are in the middle of an escape sequence; need to back up. *)
        header.prevSample := yp;
        Output(EscapeValue); (* restart escape code that was incomplete. *)
        IF Escaping = 1 THEN
          Output( dy.lo);    (* restart low byte, was wasted. *)
        END; (* if Escaping *)
      END; (* if Escaping *)
    END; (* with outBuf^ *)
  END StartBuf; (* procedure *)


  VAR
    inSampsAlreadyCounted : CARDINAL;  (* from this input buffer. *)

  (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)
  PROCEDURE Output( data : BYTE);
    VAR
      newCount : CARDINAL;
      dumbool  : BOOLEAN;
  BEGIN
    outBuf^.data[iOut] := data;
    INC(iOut);
    IF iOut > iBufMax THEN
      (* Calculate, and put into header: number of samples in buffer. *)
      newCount := iIn - inSampsAlreadyCounted;
      IF Escaping = 0 THEN
        INC(newCount);
      END;
      INC( inSampsAlreadyCounted, newCount);
      INC( outBuf^.header.numSamples, newCount);
      outputOK := 
        CompressInfo[channel].COM.WriteBuffer( channel, outBuf, fileError);
      (* even if there was a write error, we still go through the motions
        for a while, although WriteBuffer will just return false each time.
        (It will not change fileError after the first false return.)
      *)
      StartBuf;
    END;
  END Output;
  (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)


BEGIN (* procedure Compress *)
  inSampsAlreadyCounted := 0;
  outputOK := TRUE;
  fileError := StringIO.NoError;
  WITH CompressInfo[channel] DO
    (* get the status of this output channel from array CompressInfo: *)
    outBuf  := VStorage.LockMem( COM.memOutBuf);
    iBufMax := COM.dataBytes-1;

    yp      := COM.lastSampOut;
    iOut    := COM.iNextByteOut;
    pointCount := COM.countSampsOut  ;

    (* compress and output all points in this input buffer: *)
    Escaping := 0;
    (*$F-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)
    FOR iIn := 0 TO nSamp-1 DO
      y := pIn^[iIn];
      IF (y < MinRawSample) OR (y > MaxRawSample) THEN HALT END;
      dy.int:= y-yp;
      IF ABS(dy.int) <= LargestSmall THEN
        Output( dy.lo);      (* value fits in 1 byte *)
      ELSE                   (* value requires 2 bytes: *)
        Escaping := 2;
        Output( EscapeValue);
        DEC(Escaping);
        Output( dy.lo);
        DEC(Escaping);
        Output( dy.hi);
      END; (* if ABS *)
      yp:= y;
    END; (* for iIn *)
    (*$F=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)

    (* replace the updated values in array DigIOInfo: *)
    COM.lastSampOut  := yp;
    COM.iNextByteOut := iOut;
    INC( COM.countSampsOut  , nSamp);
    (* update the sample count in the buffer header. *)
    INC( outBuf^.header.numSamples, nSamp-inSampsAlreadyCounted);
    VStorage.UnLockMem( COM.memOutBuf);
  END; (* with DigIOInfo *)
  RETURN outputOK;
END Compress;



PROCEDURE TerminateBuffer( channel : PassTypes.NativeChanRange);
  (* Ensure that any partly filled buffer is properly terminated *)
  (* and written to disk. Does not actually close the file. *)
  VAR
    outBuf : DTDigFile.DigIOBufPtr;
    iOut   : CARDINAL;
    dumBool : BOOLEAN;
    erms    : StringIO.ErrorMessage;
BEGIN (* procedure TerminateBuffer *)
  WITH CompressInfo[channel] DO
    iOut := COM.iNextByteOut;
    IF iOut > 0 THEN
      outBuf  := VStorage.LockMem( COM.memOutBuf);
      (* zero-fill the buffer; not essential, but for clarity! *)
      LowLevel.Fill( ADR( outBuf^.data[iOut]), COM.dataBytes - iOut, 0C);
      dumBool := COM.WriteBuffer( channel, outBuf, erms);
      VStorage.UnLockMem( COM.memOutBuf);
    END;
  END; (* with CompressInfo *)
END TerminateBuffer; (* procedure *)



PROCEDURE Decompress
          (     channel      : PassTypes.NativeChanRange;     (* in *)
                pIn          : DTDigFile.DigIOBufPtr;(* in-compressed buffer *)
                firstSamIndex: SampleCount;      (* in - 1st samp # to use *)
            VAR nSamp        : CARDINAL;         (* in/out - # samples *)
                pOut         : PSamples          (* in^out - sample buf *)
          )                  : BOOLEAN;          (* out - all samps got? *)
  (* Starting with sample number firstIndex (relative to start of dig file)
     decompress nSamp samples from the specified compressed data buffer.
     Put decompressed samples into pOut^. If a later input buffer is needed
     (either because firstIndex isn't even in the current buffer or because
     not enough samples were in the buffer, then the next buffer will be read,
     using the readBufProc specified in InitDecompress. The read proc will
     return a pointer to a compressed data buffer which is not necessarily the
     same buffer as pIn^.
     If Decompress returns false, then nSamp will be smaller upon return,
     indicating the actual # samples that were obtained.
     At present, after a false return, user shouldn't call this chan again.
    This is because DecompressInfo will not be set correctly. This may be
     easily fixable, if a good reason develops to permit recalling.
   *)
  VAR
    readByteIndex   : CARDINAL;
    outSamIndex     : CARDINAL;
    yp              : SAMPLE;
    sampsRemaining  : CARDINAL;
    sampsAheadInBuf : CARDINAL;
    sampsInChunk    : CARDINAL;
    nSamSkip        : CARDINAL;

  PROCEDURE DamagedInputMsg;
    VAR
      chanStr : ARRAY [0..3] OF CHAR;
  BEGIN
    StrConv.CardinalToStr( channel, 1, chanStr);
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.MessageBox3("Warning: Digitized data file for channel ", 
                    chanStr, " has been damaged");
  END DamagedInputMsg;


  PROCEDURE ValidateBlock() : BOOLEAN;
  BEGIN
    WITH pIn^.header DO
      IF (chanNum # channel) OR (prevSample > MaxRawSample) THEN
        DamagedInputMsg;
        RETURN FALSE;
      END;
      RETURN TRUE;
    END;
  END ValidateBlock;


  PROCEDURE ReadNextBlock() : BOOLEAN;
    (* Gets the next block. Returns FALSE if it was not available. *)
  BEGIN
    IF NOT DecompressInfo[channel].DCO.ReadBuffer( channel, pIn ) OR
       NOT ValidateBlock()
    THEN
      RETURN FALSE;
    END;
    readByteIndex   := 0;
    sampsAheadInBuf := pIn^.header.numSamples;
    RETURN TRUE;
  END ReadNextBlock;


  PROCEDURE DecompressChunk
            (     chunkSize    : CARDINAL;       (* in - # samples to dec. *)
                  doOutput     : BOOLEAN         (* in - output?  (else, skip) *)
            );
    (* Decompress the next chunkSize samples from Read buffer, put into
      pOut^,  unless NOT doOutput, in which case throws them away.
      The caller is responsible to ensure that the number of samples
      requested is actually available in the intput (compressed) buffer.
      Uses pIn, pOut.
      Uses and updates yp. Uses and updates readByteIndex.
      Uses but does not update outSamIndex.
    *)
    VAR
      locPin, locPout : ADDRESS;
      nextInputOffset : CARDINAL;
  BEGIN (* procedure DecompressChunk *)
    (* From DECOMPR.ASM. Register usage:
        DS:SI, ES:DI are the input/output buffer pointers, respectively.
        DX = yp (previous sample value)
        CX = number of samples to decompress
        BX = 0 if not doOutput
        AX also used.
      On exit,
        DX = last sample value.
        SI = offset of next input byte.
    *)
    (*$F-*)(*$A-*)(*$R-*)(*$T-*)(*$S-*)(*$O+*)
    locPin  := ADR( pIn^.data[readByteIndex]);
    IF doOutput THEN
      locPout := ADR( pOut^[outSamIndex]);
      SETREG( ES, locPout.SEGMENT);
      SETREG( DI, locPout.OFFSET);
    END;
    SETREG( DS, locPin.SEGMENT);
    SETREG( SI, locPin.OFFSET);
    SETREG( DX, yp);
    SETREG( BX, ORD(doOutput));
    SETREG( CX, chunkSize);

    CODE( 0FCH);                   (*        CLD                 *)
                                   (* toploop:                   *)
    CODE( 0ACH);                   (*        LODSB               *)
    CODE( 098H);                   (*        CBW                 *)
    CODE( 03CH,080H);              (*        CMP AL, 128         *)
    CODE( 075H,001H);              (*        JNE SHORT gotDY     *)
    CODE( 0ADH);                   (*        LODSW               *)
                                   (* gotDY:                     *)
    CODE( 003H,0D0H);              (*        ADD DX, AX          *)
    CODE( 085H,0DBH);              (*        TEST BX, BX         *)
    CODE( 074H,003H);              (*        JZ SHORT chkLoop    *)
    CODE( 08BH,0C2H);              (*        MOV AX, DX          *)
    CODE( 0ABH);                   (*        STOSW               *)
                                   (* chkLoop:                   *)
    CODE( 0E2H,0EEH);              (*        LOOP toploop        *)

    GETREG( DX, yp);
    GETREG( SI, nextInputOffset);
    INC( readByteIndex, nextInputOffset - locPin.OFFSET);
    (*$F=*)(*$A=*)(*$R=*)(*$T=*)(*$S=*)(*$O=*)
  END DecompressChunk; (* procedure *)



BEGIN (* procedure Decompress *)
  IF NOT ValidateBlock() THEN
    nSamp := 0;
    RETURN FALSE;
  END;

  (**** This should never happen if caller is well coded. *)
  (***  So put an if and a halt here instead. *)
  WHILE
    firstSamIndex >= 
      pIn^.header.startSamIndex + VAL(SampleCount, pIn^.header.numSamples)
  DO
    (* we are in the wrong block; read ahead to get correct block. *)
    IF NOT ReadNextBlock() THEN
      nSamp := 0;
      RETURN FALSE;          (* no data decompressed. *)
    END; (* if NOT *)
  END; (* while firstSamIndex *)

  nSamSkip := VAL(CARDINAL, firstSamIndex - pIn^.header.startSamIndex);

  WITH pIn^ DO
    WITH DecompressInfo[channel] DO
    (* see if we can avoid some decompression by starting in mid-buffer. *)
      IF (DCO.bufStartSampIndex = header.startSamIndex) AND 
         (DCO.sampsPassed <= nSamSkip)
      THEN
        (* We have decompressed part of this buffer recently. *)
        (* Remember where we were last time... *)
        readByteIndex   := DCO.iNextByteRead;
        yp              := DCO.lastSampleIn;
        sampsAheadInBuf := header.numSamples - DCO.sampsPassed;
        DEC(nSamSkip, DCO.sampsPassed);
      ELSE
        readByteIndex   := 0;
        yp              := header.prevSample;
        sampsAheadInBuf := header.numSamples;
      END; (* if prevBufStartPos=header.startSamIndex *)
    END; (* with DecompressInfo *)
  END; (* with pIn^ *)

  (* we are now in the correct buffer. Skip until beginning of goal. *)
  outSamIndex := 0;
  IF nSamSkip > 0 THEN
    (* skip the unneeded early samples in the buf. *)
    DecompressChunk( nSamSkip, FALSE);
    DEC( sampsAheadInBuf, nSamSkip);
  END; (* if nSamSkip *)

  sampsRemaining := nSamp;
  WHILE sampsRemaining > 0 DO
    IF sampsAheadInBuf = 0 THEN
      IF NOT ReadNextBlock() THEN
        DEC( nSamp, sampsRemaining);
        RETURN FALSE;
      END;
      IF yp # pIn^.header.prevSample THEN
        DEC( nSamp, sampsRemaining);
        DamagedInputMsg;
        RETURN FALSE;
      END;
    END; (* if sampsAheadInBuf *)
    sampsInChunk := Numbers.Min( sampsRemaining, sampsAheadInBuf);
    DecompressChunk( sampsInChunk, TRUE);
    INC( outSamIndex, sampsInChunk);
    DEC( sampsAheadInBuf, sampsInChunk);
    DEC( sampsRemaining, sampsInChunk);
    INC( firstSamIndex, sampsInChunk);
  END; (* while sampsRemaining *)

  WITH DecompressInfo[channel] DO
    DCO.bufStartSampIndex  := pIn^.header.startSamIndex;
    DCO.lastSampleIn := yp;
    DCO.iNextByteRead:= readByteIndex;
    DCO.sampsPassed  := pIn^.header.numSamples - sampsAheadInBuf;
      (* Note: we save sampsPassed, not sampsAhead, because numSamples *)
      (* may increase before next visit, if we are in the output buffer. *)
  END; (* with DecompressInfo *)
  RETURN TRUE;
END Decompress; (* procedure *)


PROCEDURE PreInitialization;
  VAR  
    ch : PassTypes.NativeChanRange;
BEGIN (* procedure PreInitialization *)
  FOR ch := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH CompressInfo[ch] DO
      VStorage.NilHandle( COM.memOutBuf);
    END; (* with CompressInfo *)
  END; (* for ch *)
END PreInitialization; (* procedure *)


BEGIN  (* module DTCompress *)
  PreInitialization;
END DTCompress. (* implementation module *)
(* CRC = 44490; 95 02 16 20 12 30 *)
