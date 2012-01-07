IMPLEMENTATION MODULE DTOutput;
(*
System:     PASS Digitization
Last Edit:  May 11, 1988 12:21 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Compress digitized data and write it to output device.

  These routines process a complete input buffer at one time;
  therefore they must be assumed to process partial output buffers
  on one call; there is an internal mechanism for saving the output
  state between calls.

  As presently defined, any output buffers which are partially full
  at the end of the run are lost; this is fine for very long runs;
  however for short runs, losing final data may not be acceptable *******

Revision History:
  May 4-5, 1988 - first draft *** still does nothing.
  May 10-11, 1988 - start to make it real.
    Note that some of these routines will probably need to be modified and
    extracted, so they can also be used by the analysis modules.
*)
FROM SYSTEM IMPORT ADDRESS, BYTE, TSIZE;
FROM Storage IMPORT Available, ALLOCATE;
FROM FileIO IMPORT BlockWrite, CreateFile;
FROM StringIO IMPORT NoError;

IMPORT FIFOBuffers;

FROM DTDMABuffers IMPORT BufferCount, BufferCount0, SplitBufs;
FROM DTChannels IMPORT
  MaxNumChans, ChannelRange, NumChannels, ChannelInfo;
FROM PassTypes IMPORT SAMPLE;


TYPE
  (*$A-*)
  OutputHeader =
    RECORD
      chanNum       : ChannelRange;  (* A/D channel number *)
      startingIndex : LONGINT;       (* index (0 base) of first sample. *)
      prevSample    : SAMPLE;        (* last sample of previous buffer *)
    END; (* record  *)
  OutputBuffer =
    RECORD
      header : OutputHeader;
      data : ARRAY [0..32000] OF BYTE;         (* actual length varies. *)
    END; (* record  *)
  OutBufPtr = POINTER TO OutputBuffer;
  (*$A=*)
  PAS = POINTER TO ARRAY [0..32000] OF SAMPLE;


VAR
  OutputInfo : ARRAY ChannelRange OF
    RECORD
      (* The following do not change after initialization: *)
      pOutBuf    : OutBufPtr; (* pointer to output buffer *)
      bufBytes   : CARDINAL; (* whole buffer size, bytes. *)
      dataBytes  : CARDINAL; (* num bytes of data available in buffer. *)
      outHandle  : CARDINAL; (* file to write output to. *)
      (* the following change after every input buffer. *)
      lastSample : SAMPLE;   (* last sample of previous buffer processed. *)
      nextIOut   : CARDINAL; (* index of next data in output buffer. *)
      inputCount : LONGINT;  (* count of data points processed. *)
    END; (* record  *)

  (* The following 2 counts are maintained, but not used yet: *)
  SplitBufferCount : BufferCount;
  OutputBlockCount : LONGINT;


PROCEDURE InitOutput
          ( filename         : ARRAY OF CHAR;
            bufsize          : CARDINAL;
            startingValue    : SAMPLE
          )                  : BOOLEAN;
  (* Opens output file, and initializes one output buffer per channel. *)
  (* This includes the header in the buffer, and the array OutputInfo. *)
  VAR
    channel : ChannelRange;
    handle  : CARDINAL;
BEGIN (* procedure InitOutput *)
  SplitBufferCount := BufferCount0;
  OutputBlockCount := VAL(LONGINT,0);
  IF CreateFile( handle, filename) # NoError THEN
    (***** BETTER ERROR HANDLE NEEDED HERE **** *)
    RETURN FALSE;
  END; (* if CreateFile *)
  FOR channel := 0 TO MaxNumChans-1 DO
    WITH ChannelInfo[channel] DO
      WITH OutputInfo[channel] DO
        nextIOut  := 0;
        inputCount:= VAL(LONGINT,0);
        IF inUse THEN
          bufBytes := bufsize;
          dataBytes:= bufsize - TSIZE(OutputHeader);
          IF NOT Available( bufBytes) THEN
            RETURN FALSE;    (*** could get more clever in future release. *)
          END; (* if NOT *)
          ALLOCATE( pOutBuf, bufBytes);
          lastSample := startingValue;
          outHandle := handle;
          WITH pOutBuf^.header DO
            chanNum       := channel;
            startingIndex := inputCount;
            prevSample    := lastSample;
          END; (* with pOutBuf.header *)
        ELSE
          bufBytes := 0;
          dataBytes:= 0;
          pOutBuf  := NIL;
          lastSample:= 0;
          outHandle := 0;
        END; (* if inUse *)
      END; (* with OutputInfo *)
    END; (* with ChannelInfo *)
  END; (* for channel *)
  RETURN TRUE;
END InitOutput; (* procedure *)



PROCEDURE CompressWrite
          ( channel : ChannelRange;    (* in *)
            pIn     : PAS;             (* in *)
            nSamp   : CARDINAL);       (* in *)
  (* compress nSamp samples starting at pIn, which are from channel. *)
  (* Write the data to the output device. *)
  VAR
    (* The following are initialized from array OutputInfo, at the *)
    (* start of each use of CompressWrite. *)
    outBuf : OutBufPtr;
    iBufMax: CARDINAL;

    (* The following are initialized as above; also new values are put back *)
    (* into array OutputInfo at the end of CompressWrite, for next time. *)
    yp          : SAMPLE;
    iOut        : CARDINAL;
    pointCount  : LONGINT;

    iIn : CARDINAL;
    y   : SAMPLE;
    dy  :
      (* record variant to permit byte-by-byte output of dy. *)
      RECORD
        CASE BOOLEAN OF
          TRUE : int : INTEGER; |
          FALSE: lo, hi : BYTE;
        END; (* case BOOLEAN *)
      END; (* record  *)
    Escaping : [0..2];       (* used to keep escape combos in same buffer. *)

CONST
  LargestSmall = 127;
  EscapeValue  = 128;

  PROCEDURE StartBuf;
    (* For this channel, fill in the buffer header and start the data ptr. *)
    (* Note: header of the first buffer is filled in InitOutput, not here. *)
    (* In order that each output buffer be uncompressable independently, *)
    (* An escape sequence should not span 2 buffers. If one has been *)
    (* started at the end of the previous block, it must be restarted. *)
  BEGIN (* procedure StartBuf *)
    iOut := 0;
    WITH outBuf^.header DO
      chanNum := channel;
      startingIndex := pointCount + VAL( LONGINT, iIn +1);
      IF Escaping = 0 THEN
        (* normal handling; not in middle of an escape sequence. *)
        prevSample := y;
      ELSE
        (* we are in the middle of an escape sequence; need to back up. *)
        DEC(startingIndex);
        prevSample := yp;
        Output(EscapeValue); (* restart escape code that was incomplete. *)
        IF Escaping = 1 THEN
          Output( dy.lo);    (* restart low byte, was wasted. *)
        END; (* if Escaping *)
      END; (* if Escaping *)
    END; (* with pOutBuf^ *)
  END StartBuf; (* procedure *)


  PROCEDURE WriteBuf;
    (* write buffer just filled, to output device. *)
  BEGIN (* procedure WriteBuf *)
    WITH OutputInfo[ channel] DO
      IF BlockWrite( outHandle, pOutBuf, bufBytes) # NoError THEN
        HALT;                (****** NEED ERROR HANDLING HERE ***** *)
      END; (* if BlockWrite *)
    END; (* with OutputInfo *)
    INC( OutputBlockCount);
  END WriteBuf; (* procedure *)


  PROCEDURE Output( data : BYTE);
  BEGIN (* procedure Output *)
    outBuf^.data[iOut] := data;
    INC(iOut);
    IF iOut > iBufMax THEN
      WriteBuf;
      StartBuf;
    END; (* if iOut *)
  END Output; (* procedure *)

BEGIN (* procedure CompressWrite *)
  WITH OutputInfo[channel] DO
    (* get the status of this output channel from array OutputInfo: *)
    outBuf  := pOutBuf;
    iBufMax := dataBytes-1;

    yp      := lastSample;
    iOut    := nextIOut;
    pointCount := inputCount;

    (* compress and output all points in this input buffer: *)
    Escaping := 0;
    FOR iIn := 0 TO nSamp-1 DO
      y := pIn^[iIn];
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

    (* replace the updated values in array OutputInfo: *)
    lastSample := yp;
    nextIOut := iOut;
    INC( inputCount, nSamp);
  END; (* with OutputInfo *)
END CompressWrite; (* procedure *)


PROCEDURE TryToOutput() : BOOLEAN;
  (* If any SplitBuffers have not yet been compressed and output, do it. *)
  (* Note, usually leaves partially full output buffers. *)
  (* Returns TRUE if a buffer was processed. *)
  VAR
    pSplitBuf : ADDRESS;
    channel   : ChannelRange;
BEGIN (* procedure TryToOutput *)
  IF FIFOBuffers.GetBufferToFree( SplitBufs, pSplitBuf) THEN
    INC(SplitBufferCount);
    FOR channel := 0 TO MaxNumChans-1 DO
      WITH ChannelInfo[channel] DO
        IF inUse THEN
          CompressWrite( channel, pSplitBuf+splitBufOffset, nSamplesPerBuf);
        END; (* if inUse *)
      END; (* with ChannelInfo *)
    END; (* for channel *)
    FIFOBuffers.MakeBufferFree(SplitBufs);
    RETURN TRUE;
  ELSE
    RETURN FALSE;
  END; (* if GetBufferToFree *)
END TryToOutput; (* procedure *)

BEGIN  (* module DTOutput *)
  SplitBufferCount := MAX(BufferCount);    (* unreasonable value. *)
END DTOutput. (* implementation module *)


