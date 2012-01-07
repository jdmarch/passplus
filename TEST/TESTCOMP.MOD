MODULE TestComp;
(*
System:     Pass testing
Last Edit:  November 13, 1989 8:36 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Test DTCompress.

Revision History:
  November 7-8, 1989 - new; possible now that compression isolated.
  November 13, 1989 - test difficult sequences of decompression.
*)
IMPORT InitLogitech, DebugPMD;
FROM SYSTEM IMPORT BYTE, SIZE, ADR;
FROM Storage IMPORT ALLOCATE;

FROM DTChannels IMPORT ChannelRange;
FROM PassTypes IMPORT SAMPLE, SampleArray, PSamples, MaxRawSample,
  OffsetRawSample, SampleCount;
FROM DTDigFile IMPORT DigIOBufPtr, DigBufferHeader;
FROM DTCompress IMPORT InitCompress, Compress, Decompress;
FROM MathLib0   IMPORT sin;
FROM LowLevel   IMPORT Move;
FROM Numbers    IMPORT Min;

CONST
  outBytesPerBuf = 100;
  OutBufSize = outBytesPerBuf + SIZE(DigBufferHeader);
  nbufs   = 80;
  inSize  = 50;
  chan    = 0;
  inBufsPerOut = 2;          (* approx; round up. *)

VAR
  bufs : ARRAY [0..nbufs] OF DigIOBufPtr;  (* #0 is buf, 1+ are fake disk *)
  rdbuf : DigIOBufPtr;
  nBufsWritten, nBufsRead : CARDINAL;

  inbuf, debuf : ARRAY [1..inSize] OF SAMPLE;

PROCEDURE FakeSamples( n : CARDINAL);
  (* Fill inbuf pseudorandomly (but determined by n). *)
  VAR
    x, y : REAL;
    i    : CARDINAL;
    delta: INTEGER;
    samp : INTEGER;
BEGIN (* procedure FakeSamples *)
  x := FLOAT(n);
  samp := 2048;
  FOR i := 1 TO inSize DO
    y := ABS(sin(x * 10.0 + 0.123456789)) * 1000.0;
    x := y - FLOAT(TRUNC(y));
    delta := INTEGER(TRUNC(x * FLOAT(300)))-150;
    (* mask into range 0-4095 *)
    samp := INTEGER(BITSET(samp + delta) * BITSET(4095));
    inbuf[i] := samp;
  END; (* for i *)
END FakeSamples; (* procedure *)


PROCEDURE WriteProc( c : ChannelRange);
  (* pretends to write output buffer to disk; actually just saves it. *)
BEGIN (* procedure WriteProc *)
  IF nBufsWritten >= nbufs THEN
    HALT;
  END; (* if nBufsWritten *)
  INC(nBufsWritten);
  Move( bufs[0], bufs[nBufsWritten], OutBufSize);
END WriteProc; (* procedure *)

PROCEDURE ReadProc( c : ChannelRange);
BEGIN (* procedure ReadProc *)
  IF nBufsRead >= nBufsWritten THEN
    HALT;                    (* no more to be read *)
  END; (* if nBufsRead *)
  INC(nBufsRead);
  Move( bufs[nBufsRead], rdbuf, OutBufSize);
END ReadProc; (* procedure *)


PROCEDURE CompressBuf( n : CARDINAL);
  (* fills inbuf, compresses into outbuf, writing filled outbuf to bufs. *)
BEGIN (* procedure CompressBuf *)
  FakeSamples( n);
  Compress( chan, PSamples(ADR(inbuf)), inSize);
END CompressBuf; (* procedure *)


PROCEDURE DecompressBuf( n : CARDINAL);
  (* reads from array of output bufs, decompresses & compares to input buf *)
  VAR
    sampIndex  : SampleCount;
    inOutBuf   : BOOLEAN;    (* do we start in the output buffer? *)
    i          : CARDINAL;
BEGIN (* procedure DecompressBuf *)
  sampIndex := VAL(LONGINT, n-1) * VAL(LONGINT,inSize);
  inOutBuf := sampIndex >= bufs[0]^.header.startSamIndex;
  FakeSamples( n);
  Decompress( chan, inOutBuf, sampIndex, inSize, PSamples(ADR(debuf)));
  FOR i := 1 TO inSize DO
    IF inbuf[i] # debuf[i] THEN
      HALT;
    END; (* if inbuf *)
  END; (* for i *)
END DecompressBuf; (* procedure *)


PROCEDURE TestIt;
  VAR
    i,j : CARDINAL;
BEGIN (* procedure TestIt *)
  FOR i := 0 TO nbufs DO
    ALLOCATE(bufs[i], OutBufSize);
  END; (* for i *)
  ALLOCATE( rdbuf, OutBufSize);
  InitCompress(chan, bufs[0], rdbuf, outBytesPerBuf, OffsetRawSample,
               WriteProc, ReadProc);
  nBufsWritten := 0;
  (* Note: to force next simulated read from block N, set nBufsRead to N-1. *)
  nBufsRead := 0;

  FOR i := 1 TO 21 DO
    CompressBuf(i);
    IF (nBufsWritten = 1) AND (nBufsRead = 0) THEN
      ReadProc(0);
    END; (* if nBufsWritten *)
    DecompressBuf(i);
  END; (* for i *)

  nBufsRead := 0;
  ReadProc(0);
  FOR i := 1 TO 21 DO
    DecompressBuf(i);
  END; (* for i *)

  FOR i := 1 TO 19 DO
    j := i * 5 MOD 19 + 1;      (* input buffer # to decompress. *)
    nBufsRead := j DIV inBufsPerOut;   (* approximate output buffer pos. *)
    IF nBufsRead > 5 THEN
      DEC(nBufsRead, 5);
    ELSE
      nBufsRead := 0;
    END;
    ReadProc(0);
    DecompressBuf(j);
  END; (* for i *)
END TestIt; (* procedure *)

BEGIN (* module TestComp *) 
  TestIt;
END TestComp. (* module *)
(* CRC = 52889; 89 11 13 20 35 58 *)
