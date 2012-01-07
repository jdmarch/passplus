IMPLEMENTATION MODULE DTDigIO1;
(*
Copyright (c) Delta Software, 1988-1997. All rights reserved.
System:     PASS Digitization
Last Edit:  September 20, 1997 9:31 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Compress digitized data and write it to output device, or
  read it back and decompress it.

  The output routines process a complete split buffer at one time;
  therefore they must be assumed to process partial output buffers
  on one call; there is an internal mechanism for saving the output
  state between calls.

  Rereading and decompression of data from digitization files may be
  done in real time, during digitization itself, to read data that is
  no longer in memory and is needed. It may also be done as a task
  in itself, for example during reanalysis of previously digitized data.

  Note: Much of the work of this module is in reading the output back
  later; since buffers don't hold a constant number of samples, it may
  take several tries before the right buffer is found, pointers positioned
  correctly, etc.

  Switch: /FASTEMS to read/write directly to/from EMS. Otherwise,
  always buffers reads and writes through DOS.

Revision History:
  May 4-5, 1988 - first draft, DTOutput.
  May 16, 1988 - rename DTDigIO, incorporate input/decompression.
  May 19-23, 1988 - add ReadData.
    temporarily add Checksums to validate decompressed data.
    also other diagnostic checks.
    Adding ability to get compressed data directly from output buffers.
    This requires updating sample count in output buffers at each call.
  May 24, 1988 - fix bugs: When return ReadData at same spot as before,
    need to reset sourceP. Need to reset bufStartPos with Ptr on each read.
  May 25, 1988 - add NSplitBuffersWritten; SplitAndOutput replaces TryToOutput
    Call SplitAndOutput from ReadBlock when NOT DMAHasFreeTime, or else
    return false from ReadData.
  July 7, 1988 - open (existing) file, not create new one (headers preexist).
    Consequently, change starting value of bufPtr.
  July 29, 1988 - explicitly initialize CheckSums.
  July 1, 1989 - turn optimization off in FindAndReadBlockForPos;
    expressions too complicated for it to handle.
  August 25, 1989 - replace Storage with VStorage
  August 26, 1989 - in ReadBlock, at call to SplitAndOutput, add
    call to CheckMonitor, to make monitor more responsive.
    **** This is, however, only a temporary solution to slow monitor response.
  September 4, 1989 - remove nested WITH, and clarify other WITH blocks.
  September 16-17, 1989 - extract (de)compression routines to DTCompress.

  October 3, 1989 - Reduce flexibility, increase clarity: remove option of
    several channels stored in same file.
  November 7-13, 1989 - much compression-related stuff moved to DTCompress.
    ReadData much simplified. Removed some old revision notes.
    DigIOInfo and SplitAndOutput simplified.
  November 23, 1989 - SplitAndOutput no longer returns boolean;
  February 11, 1990 - change "inUse" refs to "saveDigData", because it is
    now possible to have a channel digitized but not saved to disk.

  August 30, 1990 - change DTChannels references to include qualifier .CHI.
  October 21, 1990 - change DTChannels references to include qualifier .OCH.
  November 2, 1990 - use PDITermProc instead of RTSMain.
  December 2-3, 1990 - put output buffers into EMS, in coord w/ DTCompress.
    Use new CHT.digFileEndHead and TruncateFile, so old dig file can restart.
  February 6-12, 1991 - move SplitAndOutput and NSplitBuffersWritten to
    DTDMABuffers. Instead, export new procs OutputSplitBuf, InitDigFiles.
    This makes this module independent of FIFO or DMA buffer definitions.
    Remove duplicate call to ReadBlock from ReadBuffer.
  February 13, 1991 - continue separation; modify InitDigFiles.
    Rename CloseOutput to CloseDigFiles.
  February 14, 1991 - check OCH.doAnalysis, rather than kluge calibrateScale.
  February 15, 1991 - switch back to 1 buffer during reanalysis; will
    need to improve for multi-channel processing.
    Make the count param of ReadData return actual count.
    Call new TerminateBuffer to save all compressed samples at end of run.
  March 13-14, 1991 - fix known bug when reanalysis .dig header was different
    length than original .dig header. Use wantedNow, not doAnalysis.
    Replace PDITermProc with OvlTermProc.
  April 9, 1991 - access dig file in RW if digitizing, Read if reanalyzing.
  April 19-22, 1991 - commit (update) output files about every minute; also
    during init. Use new TimeAvailable to try to avoid pileups.
  May 2, 1991 - extract OutputSplitBuf to (internal) DTDMABuf.
  May 16, 1991 - new tempBuf to avoid writing to WORM direct from EMS.
  June 9, 1991 - rewrite to accomodate multi-channel dig read. Close
    dig files after analysis run. Permit bidirectional searches on reads
    (was just forwards.) Add proc NSamplesInFile.
  June 10, 1991 - lots of DiagLogs: commented out the Saves for now (slooow.)
    fix what I just broke: err in finding start of existing data.
  November 20, 1991 - in InitDigFiles, useChan set based on wantedNow only,
    not "digitizing": wantedNow will always be set now during digitization,
    so the original is now redundant, though not incorrect.
    Remove the (already commented out) DiagLog calls.
  December 30, 1991 - module renamed from DTDigIO to DTDigIO1. Procs here
    get assigned to procvars there. Variable TimeAvailable moved there.
  November 11-14, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use GetChanTemp CTI instead of CHT.
  December 16, 1992 - show channel number during initialization.
  July 14-15, 1994 - use NativeChanRange instead of ChannelRange, to avoid
    unnecessary storage allocation.
  November 15, 1994 - when multiReading=TRUE (i.e. AnalysisMode=ReadData),
    then don't require that all dig files be openable. Just warn user how
    many are not, and when that channel is read, return 0 bytes.
  January 15, 1995 - when multiReading, don't copy data between read buf
    and per channel bufs. (This copying is taking 10-20% of run time during
    visual scoring auto scrolling.) Instead, treat this chan's per-chan
    buffer as the read buffer.
    Fix truncation bug in SearchForPos (only happens with 61 hours of
    3-byte samples, or equivalent).
  February 9, 1995 - correct problem with 1/15/95 upgrade: it meant that
    fileio uses an EMS buffer, which sometimes fails. Buffer through
    dos buffer (as before) except when new /FASTEMS switch specified.
  February 14-17, 1995 - When reading dig file, keep track of
    DIO.badFileSection, so that even if some blocks in an input file are bad,
    others can still be read.
    (At present, marks one contiguous section as bad, and expands it as
    needed, even if that includes some ok blocks.)
    Also give asynch error msg (relative to key process) if input error.
    If there is an error writing output file, close it down, but do not
    terminate; instead, return type of error.
    ShowDosError now includes ": " implicitly.
  February 19, 1995 - put more integrity checks in ReadBlock.
    Fix bug: did not return false in ReadData when Decompress returned false.
  March 29, 1995 - increase LongestHeader from 8K to 16K (because of more
    freq bands and FFT).
  3/20/97 - guard against accidental overwriting of old dig file by writing
    to .TMP file (done in PDSMain.MOD); then here, we must delete the old
    and rename the temp.
  September 20, 1997 - fix bug in 3/97 change: when Testing, we are
    now unable to immediately repeat digitization because there is no temp file
    to rename. In this case, just use the digi file directly (the old code to
    locate the end of header is still in place.)
*)

FROM SYSTEM IMPORT ADR, SIZE;
IMPORT FileIO, VStorage, StringIO, LowLevel, Numbers, StrConv, StrEdit,Drectory;
IMPORT Files2, FileModes, Numbers2, OsInterface, StrEdit2, Environ2;
IMPORT DTChannels, DTConfig, DTCheckSums, DTCompress, OvlTermProc, PassError,
  DTDigFile, PassTypes, DTDigIO;

CONST
  DiskUpdateInterval = 60;   (* approx seconds between disk dir updates. *)
  DigFileExtension = ".DIG";  (* same as in PDSMain.MOD *)

TYPE
  FilePointer = LONGINT;
  BlockPosition =
    (* A pair which describes the physical (byte) and logical (sample) *)
    (* coordinates of the beginning of a block in the dig file. *)
    RECORD
      sampNum : PassTypes.SampleCount;
      filePos : FilePointer;
    END; (* record  *)

VAR
  bufBytes   : CARDINAL;               (* whole buffer size, bytes. *)
  fileBlockSize : FilePointer;         (* = bufBytes, different type *)
  dataBytes  : CARDINAL; (* num bytes of data available in buffer. *)

  (* The following two bools are based on DTConfig.COI.AnalysisMode. *)
  digitizing : BOOLEAN;  (* if actually digitizing, so writing dig files. *)
  multiReading : BOOLEAN; (* not digitizing: reading all dig files at once. *)

  (* The following are used to protect against bad EMS IO: *)
  forbidEMSIO : BOOLEAN; (* default TRUE, to avoid unbuffered EMS IO *)
  readViaTempBuf: BOOLEAN; (* = multiReading AND forbidEMSIO *)

  (* Used to avoid unbuffered IO directly to/from EMS.
    Shouldn't be necessary, but is for Corel, 5/91 (still tru 2/95).
    This is used when forbidEMSIO (which is the default), for writing
    during digitization, and during multiReading (for visual scoring)
    It is irrelevant during reanalysis, when there is only one read buffer,
    which is not in EMS.
  *)
  tempBufP    : DTDigFile.DigIOBufPtr;

  DigIOInfo : ARRAY PassTypes.NativeChanRange OF
    RECORD  DIO : RECORD             (* this extra qualifer used as shorthand. *)
      (* The following do not change after initialization: *)
      digHandle  : CARDINAL;   (* digitization file. Open if not 0. *)
        (* The per-channel dig buffer is used for output during digitization
            (also for occasional pseudo-input, not actually disk reads.)
            It does not exist in reanalysis, and it is used to store the
            last buffer read during redisplay.
        *)
      digBufExists : BOOLEAN;          (* if false, memDigBuf undefined. *)
      memDigBuf  : VStorage.MemHandle; (* per-channel digitization buffer *)
      firstBlock : BlockPosition;

        (* During digitization, this is updated on each write. *)
        (* In all read modes, is just set at the beginning of the run. *)
      pastLastBlock : BlockPosition;

      (* Init in InitDigFiles; used and reset in the input routines: *)
      (* These are set when reading a dig block; they describe two *)
      (* consecutive blocks in the file, though all the information *)
      (* is derived from reading the first block only. *)
      readBlock : BlockPosition;
      afterReadBlock : BlockPosition;

      (* normally not used, but can bracket a range of the file that
        must be skipped:
      *)
      badFileSection :
        RECORD
          low, high : FilePointer;
        END; (* record  *)

      (* used to keep track of periodic updates of disk directory. *)
      updatePeriod  : CARDINAL;        (* update dir every  ?  buffers *)
      updateCount : CARDINAL;          (* counts down from updatePeriod. *)
    END; END; (* record  *)

  (* The following are used only in ReadData() etc. *)
  readBufP : DTDigFile.DigIOBufPtr; (* 1 buf for rereading realtime dig data.*)
  chanInReadBuf : CARDINAL;  (* data for which channel is now in read buf? *)
  digBufP  : DTDigFile.DigIOBufPtr;  (* locked ptr to dig buf. *)

  (* kept global for diagnostics only: *)
  fileError : StringIO.ErrorMessage;
  (* The following count is maintained, but not used yet: *)
  OutputBlockCount : LONGINT;


PROCEDURE FileError( chan : CARDINAL; erms : StringIO.ErrorMessage) : BOOLEAN;
  (* "Error in digitization file for channel 0: xxxxx *)
  (* We can't get the filenames using GetChanTemp because we've already
    disposed of this information during initialization.
  *)
  VAR
    chanStr : ARRAY [0..5] OF CHAR;
BEGIN
  IF (erms = StringIO.NoError) OR (erms = StringIO.PartialRead) THEN
    RETURN FALSE;
  END;
  StrConv.CardinalToStr( chan, 1, chanStr);
  StrEdit.Append( chanStr, ": ");
  PassError.Beep;
  PassError.LogNextMessage;
  PassError.ShowDosError( "Error reading digitization file for channel ",
                          chanStr, erms);
  fileError := erms;
  RETURN TRUE;
END FileError;



PROCEDURE InitDigFiles() : BOOLEAN;
  (* Opens digitization files, and initializes one buffer per dig channel. *)
  (* This includes the header in the buffer, and the array DigIOInfo. *)
  (* RETURNS FALSE if can't open a file; terminates if can't get mem. *)

  (* Note that this may be called during digitization setup, in which  *)
  (* case it is opening digitization output files. In this case, it *)
  (* also initializes one read buffer to be shared by all channels, *)
  (* for use when (while output is still going one) one needs to go *)
  (* back and read from an output file. *)

  (* This routine will also be called during the setup for reanalysis *)
  (* or other re-review of previously digitized data, in which case it *)
  (* is opening digitization input files. *)
  VAR
    channel : PassTypes.NativeChanRange;
    access  : FileModes.FileMode;
    useChan : BOOLEAN;
    CTI     : DTChannels.ChannelTempInfoType;
    countOfDigFilesNotOpened : CARDINAL; (* only relevant when ReadData. *)
    tempFileName : PassTypes.LongFileName;

  PROCEDURE OpenDigOutputFile( headerLength : CARDINAL) : BOOLEAN;
  BEGIN
    WITH DigIOInfo[ channel] DO
      (* We reposition the dig file to an explicit location (i.e.
          not just to EOF) so that in case of program restart, data
          will be placed after header, not after old data. *)
      DIO.firstBlock.sampNum := 0L;
      DIO.firstBlock.filePos := VAL(FilePointer, headerLength);
      DIO.readBlock      := DIO.firstBlock;
      DIO.afterReadBlock := DIO.firstBlock;
      DIO.pastLastBlock  := DIO.firstBlock;
      DIO.badFileSection.low := MAX(FilePointer);
      DIO.badFileSection.high:= -1L;

      FileIO.SetFilePtr( DIO.digHandle, FileIO.FromStart,
                         DIO.firstBlock.filePos);
      IF Files2.TruncateFile( DIO.digHandle) # StringIO.NoError THEN
        RETURN FALSE;          (* file system error?? *)
      END;
      FileIO.UpdateDisk( DIO.digHandle);
      (* set so output files are updated in directory regularly. *)
      DIO.updatePeriod := (DiskUpdateInterval DIV 10) *
        DTChannels.CHI.ChannelInfo[channel].OCH.sampleFreq DIV dataBytes * 10;
      (* spread out the time of first update: avoid clumping: *)
      DIO.updateCount := channel MOD (DIO.updatePeriod + 1);
        (* the starting sample value is taken to be OffsetRawSample: *)
      DTCompress.InitCompress( channel, DIO.memDigBuf, dataBytes,
                PassTypes.OffsetRawSample, WriteBuffer );
    END; (* with DigIOInfo *)
    RETURN TRUE;
  END OpenDigOutputFile;


  PROCEDURE OpenDigInputFile() : BOOLEAN;          (* found ok. *)
    (* Look for the end of the header of the dig file. This must be
        done explicitly during reanalysis because DTChannels...digFileHeadEnd
        will refer to the header for the reanalysis, and what we need
        is the header for the original digitization, which is different.
        The technique used is to look for a control-Z at the end of
        each block. It will first be present at the end of the header.
        Then confirm that final and first data blocks are well-formed;
        In DIO, sets all 4 BlockPositions, with readBlock set to the
        first block in the file.
    *)
    CONST
      EOF = 32C;               (* Control-Z, used to end the header text. *)
      LongestHeader = 16L*1024L;(* somewhat arbitrary, as long as big enough *)
    VAR
      tinybuf : CHAR;
      ok      : BOOLEAN;

  BEGIN
    WITH DigIOInfo[ channel] DO
      DIO.firstBlock.sampNum := 0L;
      DIO.firstBlock.filePos := fileBlockSize - 1L; (* at end of first block *)

      LOOP                   (* loop just here to make a block to exit from. *)
        REPEAT
          FileIO.SetFilePtr( DIO.digHandle, FileIO.FromStart,
                             DIO.firstBlock.filePos);
          tinybuf := 0C;
          IF FileError( channel,
                        FileIO.BlockRead( DIO.digHandle, ADR(tinybuf), 1) )
          THEN
            RETURN FALSE;
          END;
          IF tinybuf = EOF THEN
            INC( DIO.firstBlock.filePos);  (* set to start of data. *)
            EXIT;            (* ok, found start of data. *)
          END;
          INC( DIO.firstBlock.filePos, bufBytes);
        UNTIL (DIO.firstBlock.filePos >= LongestHeader);
        RETURN FALSE;
      END; (* loop  *)

      (* firstBlock has been set. Now check and set pastLastBlock.
         Then set readBlock back to the first block in the file,
         i.e. same as firstBlock, and afterReadBlock to after that.
         (further check on file validity, though can add a delay.)
      *)

      DIO.afterReadBlock.filePos := FileIO.FileLength( DIO.digHandle);
      IF DIO.afterReadBlock.filePos MOD fileBlockSize # 0L THEN
        RETURN FALSE;
      END;
      DIO.readBlock.filePos := DIO.afterReadBlock.filePos - fileBlockSize;

      DIO.badFileSection.low := MAX(FilePointer);
      DIO.badFileSection.high:= -1L;

      IF multiReading THEN
        readBufP := VStorage.LockMem(DIO.memDigBuf);
      END;

      (* Temporarily set last sampNum high so we can read last block
        without error.
      *)
      DIO.pastLastBlock.sampNum  := MAX( PassTypes.SampleCount);
      ok := ReadBlock( channel);
      IF ok THEN
        DIO.pastLastBlock := DIO.afterReadBlock;
        DIO.readBlock := DIO.firstBlock;
        ok := ReadBlock( channel);
      END;
      IF multiReading THEN
        VStorage.UnLockMem( DIO.memDigBuf);
        readBufP := NIL;     (* for diagnostics only *)
      END;
    END; (* with  *)
    RETURN ok;
  END OpenDigInputFile;


  PROCEDURE DigFileCountWarning;
    VAR
      strNum : ARRAY [0..3] OF CHAR;
  BEGIN
    IF countOfDigFilesNotOpened # 0 THEN
      StrConv.CardinalToStr( countOfDigFilesNotOpened, 1, strNum);
      PassError.MessageBox3( "Warning: the digitization files for ", strNum,
        " channels could not be opened")
    END;
  END DigFileCountWarning;

BEGIN (* procedure InitDigFiles *)
  countOfDigFilesNotOpened := 0;
  DTDigIO.TimeAvailable := TRUE;(* will always be true, except in digi mode. *)
  digitizing := DTConfig.COI.AnalysisMode = DTConfig.Digitization;
  multiReading := DTConfig.COI.AnalysisMode = DTConfig.ReadData;
  forbidEMSIO := NOT OsInterface.CheckCommandLine("/FASTEMS");
  readViaTempBuf:= multiReading AND forbidEMSIO;

  (* All buffers are the same size; typically 2K, but user-defined. *)
  bufBytes := DTConfig.COI.DigFileBufSize;
  fileBlockSize := VAL( FilePointer, bufBytes);
  dataBytes:= bufBytes - SIZE(DTDigFile.DigBufferHeader);

  (* In digi mode, the per-channel buffers are for output.
    In reanalysis mode they are not used.
    In ReadData mode (visual scoring), they are used for input.
    readBufP is used for input in digi and reanalysis modes.
    In redisplay mode, it is an alias for the various per-chan buffers.
  *)
  IF multiReading THEN
    (* for visual scoring, there is one read buf per channel, though
      by default (forbidEMSIO), the data is buffered to it through tempBufP.
    *)
    readBufP := NIL;         (* will rotate among the per-chan bufs. *)
  ELSE
    (* for digitzation and reanalysis, there is just one read buf *)
    OvlTermProc.AllocateAuto( readBufP, bufBytes, "dig read buffer");
  END;

  (* tempBufP is a buffer to avoid bugs in QEMM or Corel (?) which make
    reading/writing from/to WORM w/Corel, from EMS, buggy.
  *)
  IF (digitizing OR multiReading) AND forbidEMSIO THEN
    OvlTermProc.AllocateAuto( tempBufP,  bufBytes, "dig write buffer");
  ELSE
    tempBufP := NIL;
  END;

  IF digitizing THEN
    DTCheckSums.InitCheckSums;
  END;
  OutputBlockCount := 0L;
  chanInReadBuf := MAX(CARDINAL);
  FOR channel := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH DigIOInfo[channel] DO
      DIO.digBufExists := FALSE;
      DIO.digHandle := 0;
      DIO.pastLastBlock.sampNum := 0L;
    END;
  END;
  OvlTermProc.Install( CloseDigFiles);

  IF digitizing THEN
    access := FileModes.RWAccess + FileModes.ShareNone;
  ELSE
    access := FileModes.ReadAccess + FileModes.ShareRead;
  END;

  PassError.DisplayCountMsg( "Opening digitized data file for channel","","");
  FOR channel := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH DigIOInfo[channel] DO                      (* shorthand is DIO *)
      WITH DTChannels.CHI.ChannelInfo[channel] DO   (* shorthand is OCH *)
        useChan := OCH.saveDigData AND OCH.wantedNow;
      END;
      IF useChan THEN
        PassError.DisplayCount( channel);
        DTChannels.GetChanTemp( channel, CTI);
        tempFileName := CTI.digFileName;
        Environ2.RemoveExtension(CTI.digFileName);
        StrEdit.Append(CTI.digFileName, DigFileExtension);
        IF digitizing AND
          (* if Testing, then it's ok to re-use the existing digi file. *)
          (NOT DTConfig.COI.Testing OR FileIO.FileExists( tempFileName) )
        THEN
          fileError := Drectory.DeleteFile( CTI.digFileName);
          IF (fileError # StringIO.NoError) AND
             (fileError # StringIO.FileNotFound)
          THEN
            PassError.ShowDosError(
              "Cannot delete old version of digitization file ",
              CTI.digFileName, fileError);
            RETURN FALSE;
          END; (* if *)
          fileError := Drectory.RenameFile( tempFileName, CTI.digFileName);
          IF fileError # StringIO.NoError THEN
            PassError.ShowDosError("Cannot rename temporary digitization file ",
                                    tempFileName, fileError);
            RETURN FALSE;
          END; (* if *)
        END; (* if *)
        fileError := FileModes.OpenWithMode( DIO.digHandle, CTI.digFileName,
                                             access);
        IF fileError  # StringIO.NoError THEN
          DIO.digHandle := 0;
          IF multiReading THEN
            (* It's ok if some dig files can't be opened. *)
            INC( countOfDigFilesNotOpened);
          ELSE
            PassError.ShowDosError( "Cannot open digitization file ",
                                    CTI.digFileName, fileError);
            RETURN FALSE;
          END;
        ELSE
          (* digi file opened ok. *)

          IF digitizing OR multiReading THEN
            (* in reanalysis mode, we only read one channel at *)
            (* a time, so the read buffer suffices. *)
            IF NOT VStorage.AllocMem( DIO.memDigBuf, bufBytes) THEN
              PassError.MemoryShortage( "dig file buffers in EMS", TRUE);
            END;
            DIO.digBufExists:= TRUE;
          END;

          IF digitizing THEN
            IF NOT OpenDigOutputFile( CTI.digFileHeadEnd) THEN
              PassError.MessageBox2("Can't process damaged digitization file ",
                                       CTI.digFileName);
              RETURN FALSE;
            END;
          ELSIF NOT OpenDigInputFile() THEN
            PassError.MessageBox3("The existing digitization file, ",
                                  CTI.digFileName,
              ", has been damaged, or else you changed the dig buffer size");
            RETURN FALSE;
          END;

          DTCompress.InitDecompress( channel, dataBytes, ReadBuffer);

        END; (* if fileError *)
      END; (* if useChan *)
    END; (* with DigIOInfo *)
  END; (* for channel *)
  DigFileCountWarning;
  PassError.StopWaitingPlease;
  RETURN TRUE;
END InitDigFiles;


PROCEDURE CloseDigFiles;
  (* Close digitization files. Also done automatically on overlay termination*)
  VAR
    channel : PassTypes.NativeChanRange;
BEGIN
  FOR channel := PassTypes.MinChanNum TO PassTypes.MaxNativeChanNum DO
    WITH DigIOInfo[channel] DO
      IF DIO.digBufExists THEN
        IF digitizing AND (DIO.digHandle # 0) THEN
          DTCompress.TerminateBuffer( channel);
        END;
        VStorage.DeallocMem( DIO.memDigBuf, bufBytes);
        DIO.digBufExists := FALSE;
      END;
      IF DIO.digHandle # 0 THEN
        fileError := FileIO.CloseHandle( DIO.digHandle);
        DIO.digHandle := 0;
      END;
    END; (* with DigIOInfo *)
  END; (* for channel *)
END CloseDigFiles;


PROCEDURE WriteBuffer
          ( chan             : PassTypes.NativeChanRange;
            bufPtr           : DTDigFile.DigIOBufPtr;
            VAR fileErr      : StringIO.ErrorMessage
          )                  : BOOLEAN;
  (* Write the buffer for this channel.  Updates DIO.pastLastBlock.
    The address is given explicitly, since it will be locked in from EMS.
    This is local proc, passed as procvar to DTCompress & used there only.
    If write error, returns false and sets fileErr.
    If channel output was previously disabled, returns false but
    does NOT change fileErr.
  *)
  VAR
    IOPtr : DTDigFile.DigIOBufPtr;
    erms2 : StringIO.ErrorMessage;
BEGIN
  WITH DigIOInfo[ chan] DO
    IF DIO.digHandle = 0 THEN
      RETURN FALSE;          (* file was previously turned closed. *)
    END;
    IF forbidEMSIO THEN
      (* Avoid writing directly from a buffer in EMS; Corel fails then (5/91). *)
      LowLevel.Move( bufPtr, tempBufP, bufBytes);
      IOPtr := tempBufP;
    ELSE
      IOPtr := bufPtr;
    END;
    fileErr := FileIO.BlockWrite( DIO.digHandle, IOPtr, bufBytes);
    IF fileErr # StringIO.NoError THEN
      fileError := fileErr;
      erms2 := FileIO.CloseHandle( DIO.digHandle);
      DIO.digHandle := 0;
      RETURN FALSE;
    END;
    INC( OutputBlockCount);
    INC( DIO.pastLastBlock.sampNum, bufPtr^.header.numSamples);
    INC( DIO.pastLastBlock.filePos, bufBytes);
    (* To make staggered updates of dig output files in directory: *)
    IF DIO.updateCount # 0 THEN
      DEC(DIO.updateCount);
    ELSIF DTDigIO.TimeAvailable THEN
      FileIO.UpdateDisk( DIO.digHandle);
      DIO.updateCount := DIO.updatePeriod;
    END;
  END; (* with DigIOInfo *)
  RETURN TRUE;
END WriteBuffer;


PROCEDURE NSamplesInFile( chan : PassTypes.ChannelRange)
                    : PassTypes.SampleCount;
  (* Before reading a pre-existing dig files, tells you how big the file *)
  (* actually is. (Not required, but useful.) *)
BEGIN
  RETURN DigIOInfo[chan].DIO.pastLastBlock.sampNum;
END NSamplesInFile;


PROCEDURE MarkReadBlockBad( chan : PassTypes.NativeChanRange);
  (* At present, a range of blocks may be considered bad. Any additional bad
    blocks that are detected, simply extend this range (even if there
    are actually some good blocks within this range, they can't be accessed.)
  *)
BEGIN
  WITH DigIOInfo[chan] DO
    IF DIO.readBlock.filePos > DIO.badFileSection.high THEN
      DIO.badFileSection.high := DIO.readBlock.filePos;
    END;
    IF DIO.readBlock.filePos < DIO.badFileSection.low THEN
      DIO.badFileSection.low := DIO.readBlock.filePos;
    END;
  END;
END MarkReadBlockBad;


PROCEDURE PointerIsBetween( low, ptr, high : FilePointer) : BOOLEAN;
BEGIN
  RETURN (low <= ptr) AND (ptr <= high);
END PointerIsBetween;


PROCEDURE ReadBlock( chan : PassTypes.NativeChanRange) : BOOLEAN;
  (* Read into read buffer, this channel's block at offset readBlock.filePos.
    Sets readBlock, afterReadBlock.
    Return false if read unsucessful or data not in correct format.

    Effective January 15, 1995, readBufP (which points to the input buffer)
    is not always the same; when multiReading, it will actually point to
    the per-channel buffer for this channel.
  *)
  VAR
    IOPtr : DTDigFile.DigIOBufPtr;

  PROCEDURE Error;
    VAR
      chanStr : ARRAY [0..3] OF CHAR;
  BEGIN
    MarkReadBlockBad( chan);
    StrConv.CardinalToStr( chan, 1, chanStr);
    PassError.Beep;
    PassError.LogNextMessage;
    PassError.MessageBox2( "Damaged digitization file for channel ", chanStr);
  END Error;

BEGIN
  WITH DigIOInfo[chan] DO
    chanInReadBuf := chan;
    IF PointerIsBetween( DIO.badFileSection.low, DIO.readBlock.filePos,
                         DIO.badFileSection.high)
    THEN
      RETURN FALSE;
    END;

    FileIO.SetFilePtr( DIO.digHandle, FileIO.FromStart, DIO.readBlock.filePos);
                                                   (* often redundant *)
    IF readViaTempBuf THEN
      IOPtr := tempBufP;
    ELSE
      IOPtr := readBufP;
    END;
    IF FileError (chan, FileIO.BlockRead( DIO.digHandle, IOPtr, bufBytes)) THEN
      MarkReadBlockBad( chan);
      RETURN FALSE;
    END;
    IF readViaTempBuf THEN
      LowLevel.Move( IOPtr, readBufP, bufBytes);
    END;
    WITH readBufP^ DO
      (* Get and validate info from the block's header. *)
      IF (header.chanNum # chan)         OR
         (header.numSamples = 0)         OR
         (header.numSamples > dataBytes) OR
         (header.prevSample > PassTypes.MaxRawSample)
      THEN
        Error;
        RETURN FALSE;
      END;
      IF (DIO.readBlock.filePos = DIO.afterReadBlock.filePos) THEN
        IF header.startSamIndex  # DIO.afterReadBlock.sampNum THEN
          (**** We'd also like to validate header.prevSample here, but
           ***  there's no easy way to know what it should be; also it
           ***  will usually be validated in DTCompress, except in the
           ***  rare case when a new request happens to begin on a block.
          *)
          Error;
          RETURN FALSE;
        END;
      ELSE
        IF (header.startSamIndex < 0L)  OR
           (header.startSamIndex > DIO.pastLastBlock.sampNum)
        THEN
          Error;
          RETURN FALSE;
        END;
      END;
      DIO.readBlock.sampNum  := header.startSamIndex;
      DIO.afterReadBlock := DIO.readBlock;
      INC( DIO.afterReadBlock.sampNum, header.numSamples);
      INC( DIO.afterReadBlock.filePos, bufBytes);
    END;
  END; (* with DigIOInfo *)
  RETURN TRUE;
END ReadBlock;


PROCEDURE ReadBuffer
          (     chan         : PassTypes.NativeChanRange;
            VAR pIn          : DTDigFile.DigIOBufPtr
          )                  : BOOLEAN;
  (* Read the next block for this channel; only called from DTCompress.
    Caller is responsible to ensure that the requested data exists.
    When reading an old digitization file, pIn is not changed, since it
    will continue to point to the standard read buffer.
    When reading during digitization, may do the same, but will return the
    output buffer ptr if appropriate (i.e. if that block is next.)
  *)
BEGIN
  WITH DigIOInfo[chan] DO
    (* afterReadBlock points to the next block, which we want. *)
    IF DIO.afterReadBlock.filePos >= DIO.pastLastBlock.filePos THEN
      (* A request to read after EOF is only valid in digi mode, because *)
      (* we have data in the output buffer which has not yet been written. *)
      IF NOT digitizing THEN
        RETURN FALSE;
      END;
      (* Now we can use the output buffer directly. It is still locked. *)
      (* We'd better not have already been using it! *)
      IF pIn = digBufP THEN
        HALT;                (* diagnostic only. *)
      END;
      pIn := digBufP;
      RETURN TRUE;
    END;

    DIO.readBlock := DIO.afterReadBlock;
    RETURN ReadBlock( chan);
  END; (* with *)
END ReadBuffer;


PROCEDURE ReadData
          (   chan           : PassTypes.ChannelRange;(* channel to read. *)
              sampPos        : PassTypes.SampleCount;  (* samp # in file (0+)*)
          VAR count          : CARDINAL;          (* num samples to read. *)
              dest           : PassTypes.PSamples (* output pointer. *)
          )                  : BOOLEAN;           (* data read ok. *)
  (* Read and decompress samples from the digitization file. *)
  (* If ReadData returns false, then count will be smaller upon return, *)
  (* indicating the actual # samples that were obtained. *)

  (* If digitizing, then there is only one input buffer, not one for each
    channel; the idea is that we usually should not get behind, and if we do,
    we will catch up one channel at a time.

    If reanalyzing, there is also only one input buffer, because we reanalyze
    one complete channel before doing the next.

    In multiReading mode (e.g. visual scoring) then there is one input
    buffer per channel. However if forbidEMSIO, then there is also a
    separate temp buffer in DOS memory which buffers between the device
    and the per channel buffers.

    Uses and updates : readBlock, afterReadBlock in DigIOInfo.
    NON-RE-ENTRANT because of use of global data, in particular those
    globals which are not saved per channel.
 *)

  VAR
    pIn            : DTDigFile.DigIOBufPtr;  (* buffer to decompress *)
    ok             : BOOLEAN;

  PROCEDURE SearchForPos() : BOOLEAN;
    (* Given 3 known points in the file: start, end, and most recently *)
    (* read block (which may = start or end). Interpolate repeatedly *)
    (* until the requested sample position is located. *)
    (* Assumes that a buffer has already been read into the read buf. *)
    (* returns false if a read fails. *)
    (**** Note: SearchForPos will return false if any point in the
     ***  search falls into badFileSection. A more robust algorithm would
     ***  try adjusting the search limits, and only return false if the
     ***  desired point itself was actually in badFileSection.
    *)
    VAR
      low, high : BlockPosition;
  BEGIN
    WITH DigIOInfo[ chan] DO
      low  := DIO.firstBlock;
      high := DIO.pastLastBlock;
      LOOP
        IF sampPos < DIO.readBlock.sampNum THEN
          high := DIO.readBlock;
        ELSIF sampPos >= DIO.afterReadBlock.sampNum THEN
          low := DIO.afterReadBlock;
        ELSE
          (* If the data is not actually present, re-read it. *)
          (* This could only be true on the first loop. *)
          RETURN (chan = chanInReadBuf) OR ReadBlock( chan);
        END;
        (* Linear interpolation between low and high, rounded down *)
        (* to the start of the block in which the result occurs: *)
        DIO.readBlock.filePos := low.filePos +
              fileBlockSize *
              Numbers.R8ToL(
                    Numbers2.FloatLongInt( high.filePos - low.filePos) *
                    Numbers2.FloatLongInt( sampPos      - low.sampNum ) /
                    Numbers2.FloatLongInt( high.sampNum - low.sampNum ) /
                    FLOAT( bufBytes)
                );
        IF NOT ReadBlock( chan) THEN
          RETURN FALSE;
        END;
      END; (* loop  *)
    END; (* with DigIOInfo *)
  END SearchForPos;




BEGIN (* procedure ReadData *)
  WITH DigIOInfo[ chan] DO
    IF DIO.digBufExists THEN
      digBufP := VStorage.LockMem( DIO.memDigBuf);
    ELSIF digitizing THEN
      HALT;                  (* program logic error *)
    ELSIF multiReading THEN
      (* ok if ReadData and channel is not available. *)
      count := 0;
      RETURN FALSE;
    END;
    IF multiReading THEN
      readBufP := digBufP;
      chanInReadBuf := chan;
    END;

    (* In dig mode, see if we need to use a block from disk, or if output
        buf still contains the data that we need. (Note, even if we don't
        start with the output buffer, Decompress will use it if/when
        needed, via a call to ReadBuffer. *)
    ok := TRUE;
    IF digitizing AND  (sampPos >= digBufP^.header.startSamIndex) THEN
      pIn := digBufP;
    ELSE
      pIn := readBufP;
      IF NOT SearchForPos() THEN
        count := 0;          (* tell caller that nothing was read. *)
        ok := FALSE;
      END;
    END;
    IF ok AND NOT DTCompress.Decompress( chan, pIn, sampPos, count, dest)
    THEN
      MarkReadBlockBad( chan);         (* may be redundant. *)
      ok := FALSE;
    END;
    IF DIO.digBufExists THEN
      VStorage.UnLockMem( DIO.memDigBuf);
      IF digitizing THEN
        (* restore eof ptr: *)
        FileIO.SetFilePtr( DIO.digHandle, FileIO.FromEnd, 0L);
      END;
    END;
    IF multiReading THEN
      readBufP := NIL;       (* for diagnostics only. *)
    END;
    RETURN ok;
  END; (* with DigIOInfo *)
END ReadData;


BEGIN (* module DTDigIO1 *)
  DTDigIO.InitDigFiles   := InitDigFiles;
  DTDigIO.NSamplesInFile := NSamplesInFile;
  DTDigIO.ReadData       := ReadData;
  DTDigIO.CloseDigFiles  := CloseDigFiles;
END DTDigIO1. (* implementation module *)
(* CRC = 19403; 97 09 20 21 31 28 *)
