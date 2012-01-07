IMPLEMENTATION MODULE SmooExport;
(*
Copyright (c) Delta Software, 1991-1997. All rights reserved.
System:     Pass Plus
Last Edit:  September 2, 1997 7:29 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Export smoothed data to an external file.

Revision History:
  November 15, 1991 - new; modelled on parts of SmooPeaks.
  January 28, 1995 - use new PassReport for header. Don't require that
    graph was displayed before exporting (i.e. call FetchGraph).
    Display PleaseWait message while exporting. Output "OMIT" when true.
    Don't require that result be smoothed; if it isn't, no residuals.
    (no residuals).
  February 2-3, 1995 - use new proc Get3ArrayPointers.
  February 4, 1995 - don't need PleaseWait message now b/c SmoExecute
    keeps status line updated w/current command.
  February 4, 1995 - Range of data is now found in ArrayInfo not VarInfo.
    Control-break keystroke can interrupt output.
  May 10-11, 1996 - adapt to new more complex boolData in SmooGraphs.
  September 2, 1997 - adapt to new startTime attribute of data arrays,
    using new params to SmooGraphs.InterpretBool.
*)
IMPORT Numbers2, PassError, TextOut, Break2;

IMPORT SmooGraphs, SmooLabel, SmooArrays, SmooVariables, PassReport;

CONST
  MaxCardFloat = 65535.0;    (**** Non-portable; array point conversion. *)

PROCEDURE ExportSmoothedData
          ( VAR graphname    : ARRAY OF CHAR;    (* in *)
            VAR filename     : ARRAY OF CHAR;    (* in *)
                width, dec   : CARDINAL          (* in - digits per number *)
          )                  : BOOLEAN;          (* out - success/failure *)
  (* Writes a text file containing the transformed data and residuals
     (2 columns) for each trace in the specified graph.
     If data aren't smoothed, there is no residuals column.
     If data aren't transformed, the raw data are exported.

     If there are multiple traces in the graph, each is appended
     to the file in turn (not usually convenient for external analysis.)
  *)

  VAR
    graph : SmooGraphs.Graph;
    nTraces, traceNum : CARDINAL;
    traceInfo    : SmooGraphs.TraceInfo;
    sourceDataInfo : SmooArrays.ArrayInfo;
    resultDataInfo : SmooArrays.ArrayInfo;
    boolArrayInfo  : SmooArrays.ArrayInfo;
    multiplier : REAL;
    point      : CARDINAL;
    residualsExist : BOOLEAN;
    resultPtr : SmooArrays.ArrayDataPointer;
    residualPtr : SmooArrays.ArrayDataPointer;
    boolDataPtr : SmooArrays.ArrayDataPointer;
    omitBool   : BOOLEAN;
    dataPoint1 : CARDINAL;   (* first usable index *)
    boolPoint1 : CARDINAL;   (* first DATA index with bool *)
    boolPointN : CARDINAL;   (* last DATA index with bool *)
    lagBool    : INTEGER;    (* DATA index at bool^[0] *)


  PROCEDURE WriteTextHeading;
    VAR
      idString : ARRAY [0..80] OF CHAR;
  BEGIN (* procedure WriteTextHeading *)
    SmooLabel.ComposeLabel( idString, SmooLabel.CleanLabel, graph, traceNum,
                            FALSE,FALSE,FALSE);
    TextOut.StringOut( idString); TextOut.NewLine;
    IF residualsExist THEN
      TextOut.StringOut("Smoothed   Residuals");
    ELSE
      TextOut.StringOut("Unsmoothed");
    END;
    TextOut.NewLine;
  END WriteTextHeading; (* procedure *)


  PROCEDURE Out( r : REAL);
  BEGIN
    TextOut.FloatOut( r * multiplier + resultDataInfo.LoRange);
    (**** When used for residuals, assumes scaling is same as for source *)
  END Out;


  PROCEDURE Omission() : BOOLEAN;
  BEGIN
    RETURN (point >= boolPoint1) AND (point <= boolPointN ) AND
      ((boolDataPtr.pcards^[VAL(CARDINAL,VAL(INTEGER,point)-lagBool)] # 0)
        = omitBool);
  END Omission;


BEGIN (* procedure ExportSmoothedData *)
  IF NOT SmooGraphs.FindGraph( graphname, graph) THEN
    PassError.MessageBox2( graphname, " is not the name of a graph");
    RETURN FALSE;
  END;

  nTraces := SmooGraphs.NumberTracesInGraph( graph);
  IF nTraces = 0 THEN
    PassError.MessageBox2( graphname, " has no traces");
    RETURN FALSE;
  END;
  IF NOT SmooGraphs.FetchGraph( graph) THEN
    PassError.MessageBox2( graphname, " is not complete, so can't be exported");
    RETURN FALSE;
  END;

  (* Look up and open the file *)
  IF NOT TextOut.SetFixedFormat( width, dec) OR
     NOT TextOut.OpenFile( filename)
  THEN
    RETURN FALSE;
  END;

  PassReport.FullHeading( 0, "   Smooth: export graph points");

  (* look up each trace in turn, seeing if peak is defined for it. *)
  FOR traceNum := 1 TO nTraces DO
    IF NOT Break2.BreakHasHappened THEN
      SmooGraphs.GetTraceInfo( graph, traceNum, traceInfo);
      residualsExist := NOT
          SmooArrays.ArraysEqual( traceInfo.residuals, SmooArrays.NoDataArray);
      WriteTextHeading;

      SmooArrays.GetArrayInfo( traceInfo.result, resultDataInfo);
      multiplier := ( resultDataInfo.HiRange-resultDataInfo.LoRange) /
                    MaxCardFloat;

      SmooGraphs.InterpretBool( traceInfo, resultDataInfo, boolArrayInfo,
                        omitBool, dataPoint1, boolPoint1, boolPointN, lagBool);
      SmooArrays.Get3ArrayPointers(
        traceInfo.result,  traceInfo.residuals,  traceInfo.boolReduced,
        resultPtr,         residualPtr,          boolDataPtr,
        0);

      LOOP  (* to provide a breakout of FOR loop *)
        (**** 9/97 Note that we don't export points at the end of
          *** the data array if they are missing because the bool array is not
          *** present there. This is inconsistent with past practice of showing
          *** all omitted points. However we continue to show omitted points
          *** at the beginning, to prevent confusion about time coordinates.
        *)
        FOR point := 1 TO resultDataInfo.nelems DO
          IF Break2.BreakHasHappened THEN
            TextOut.StringOut( "**** Output interrupted by user ****");
            TextOut.NewLine;
            EXIT;
          END;
          Out( FLOAT( resultPtr.pcards^[point]) );
          IF residualsExist THEN
            Out( Numbers2.FloatLongInt( VAL( LONGINT,
                                             residualPtr.pints^[point])));
          END;
          IF (point < dataPoint1) OR Omission() THEN
            TextOut.StringOut(" OMIT");
          END;
          TextOut.NewLine;
        END;
        EXIT;
      END; (* loop  *)
      SmooArrays.ReleaseArrayData( traceInfo.result,       FALSE);
      SmooArrays.ReleaseArrayData( traceInfo.residuals,    FALSE);
      SmooArrays.ReleaseArrayData( traceInfo.boolReduced,  FALSE);
    END; (* if not *)
  END; (* for traceNum *)
  TextOut.CloseFile;
  RETURN TRUE;
END ExportSmoothedData; (* procedure *)

END SmooExport. (* implementation module *)
(* CRC = 37449; 97 09 02 19 29 28 *)
