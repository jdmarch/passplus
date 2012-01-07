(*$R-*)
IMPLEMENTATION MODULE SmooCalTransform;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoothing
Last Edit:  September 5, 1997 12:21 PM
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2
Description:
  Perform transformations on arrays of data.

Revision History:
     April 3-10, 1987 - first draft.
     May 7, 1987 - make CalcTransform create the output arrays itself.
     May 15, 1987 - CalcTransform output arrays have variable = NoVariable.
     May 26, 1987 - ParseSmooth had undefined return.
     May 29-30, 1987 - CalcTransform array allocation corrected.
      replace ArrayInfo.nelems with arrayBytes.
    May 31, 1987 - CheckSmooth had undefined return.
      Reduce decreased instead of increasing interval.
      MedianMean did not include first point in lowSum, highSum,
      and had a MOD where DIV should be.
      CalculateSmooth took smooth specs as open array, so index off by 1.
      ParseSmooth.CheckSmooth needed VAR parameter!
      Add an enumeration smoothType.Undefined to help avoid initializ errors.
      Reroughing did not use pointers correctly.
    June 1, 1987 - remove stray Allocate command from CalculateResiduals.
      Cleanup: make body of CalcTransforms do all allocations, rather
      than letting some of the subprocs do their own.
      Simplify and clarify power value validation.
    June 2, 1987 - check to remove residual wraparound during reroughing.
    June 3, 1987 - use CardPlusInt to remove overflow in reroughing.
    June 4, 1987 - can't FLOAT a negative integer! - ValidatePower.
    July 15, 1987 - using new SmooArrays procs for EMS.
    July 21, 1987 - include ReleaseArrayData: was missing.
    August 4, 1987 - line 76 shorten boolean for compiler v 2.99e
    August 21, 1987 - change order of declare smoothSpecs, to avoid bug
      in compiler 2.99e.
    August 31, 1987 - conversion to LONGINT in MedianMean.
    September 1, 1987 - remove error checking (line 1), and optimize.
      Correct MedianMean bubble sort - it didn't work (for shame!).
      Change bubble sorts to QuickSorts.
      In CalculateSmooth, maintain a sliding sorted window rather than
      resorting each point.
      Move sort directly into CalculateReduction; use MedianMean only
      for end point smoothing.
    September 24, 1987 - clean up per m2check: (make tempArrayPtr in
      CalculateSmooth rather than using forward tempPointer.)
    September 25, 1987 - disable range checking in inner loop of
      ReRoughing case in CalculateSmooth (line 500). (Legitimate overflow).
      New routine: EvenEndPoint in CalculateSmooth, corrects for possible
      overflow.
    December 21, 1988 - JPI conversion. REAL --> Real8. 3 FORWARD decls.
    December 24, 1988 - $R --> $O. ** This is LT/JPI incompatibility.
    January 11, 1989 - JPI doesn't have entier; can't replace it with
      VAL(integer) for negatives, so in CalTrans, must do explicit sign test.
    June 27, 1989 - trying to solve new subrange error at line 698 by
      disabling subrange checking; used to be covered by $O.

    February 16, 1990 - mbc.  Back-convert for LOGITECH.  FORWARDS commented
      out, VAL( INTEGER, float exp ) --> entier( float exp )
      or TRUNC( float exp ) if positive only.
    March 20, 1990 Back-convert range checking options to Logitech.
    May 5, 1991 - mbc.  Fix small bug in Digit (within ParseSmooth)
    November 20-21, 1991 - add internal procs De/AllocateCardArray.
      Add missing value step between power and reduction.
    December 6, 1991 - add new format for wide smooth windows: "(www:fff)".
      Eliminate use of module SmooError; use PassError instead.
    February 9, 1992 - extract smooth parse to new module SmooSpec.
    March 21, 1994 - in proc CheckForMissingData, check boolean array
      instead of character array.
    March 22, 1994 - revise to take missing data info from traceInfo,
      not module SmooMissing (which no longer exists).
      Add missingData param to proc CalcTransform.
    December 2, 1994 - remove power and scale transforms (handled better
      by new formulas.
  January 19-22, 1995 - reverse 3/94 changes; remove missing data param.
    The reason is that missing data interpolation is now done in
    SmooFormula, not here. The missing clause on the graph command
    just controls display now.
    Check if reduceWidth=0 to see if a transform was erased.
    Move procs CalculateReduction, MedianMean, CalculateSmooth, and
    CalculateResiduals out of CalcTransform (make them top-level).
    Export proc CalculateReduction.
    Qualify imports.
  February 2, 1995 - adapt to new GetArrayPointer params.
  February 4, 1995 - Include LoRange & HiRange (implicitly, by RECORD copy)
    in outDataInfo. Calculate ranges for residuals too, though still unused.
    Save one or two dos allocations: in call to GetArrayPointer( inData..),
    use Lock instead of NoLock. Release this array as soon as we are through
    with it. Also copy Reduction results to EMS before smoothing. These
    have the effect of lowering the memory load at some cost in time.
  March 31, 1996 - tidy comments. Adapt to minor change in SmooArrays
    interface (info.saveStatus not info.saved).
  May 2, 1996 - Don't prohibit parity mismatch between reduce width & focus;
    instead, adjust focus upward if mismatch (makes it easier to specify
    median with focus = 1.
  September 4-5, 1997 - Add new proc PresizeReduction to pre-compute output
    array descriptors. Simplify params to CalculateReduction.

    **** Note: Range checking is disabled for the whole module at present.
    *** This was for JPI, or maybe for safety. But it could probably be
    *** changed back to the limited sections as marked.
    **** Not yet implemented: decent endpoint handling.
*)
IMPORT SYSTEM;
IMPORT LowLevel, Numbers, NumTypes, VStorage;
IMPORT PassError, Numbers2;
IMPORT SmooArrays, SmooVariables, SmooTransforms, SmooSpec;

CONST
  MaxCard     = MAX(CARDINAL);
  CardHalfMax = (MaxCard DIV 2) + 1;
  NUMSIZE     = SYSTEM.SIZE(CARDINAL);

TYPE
  SortArrayType = ARRAY [0..SmooSpec.MaxSort] OF CARDINAL;

VAR
  (* points to internal coding of current smoothing specifications: *)
  pSmoothSpecs : POINTER TO SmooSpec.SmoothSpecArray;


PROCEDURE AllocSmooSpecArray;
BEGIN
  VStorage.DosAlloc( pSmoothSpecs, SYSTEM.SIZE( pSmoothSpecs^));
END AllocSmooSpecArray;


PROCEDURE DeallocSmooSpecArray;
BEGIN
  VStorage.DosDealloc( pSmoothSpecs, SYSTEM.SIZE( pSmoothSpecs^));
END DeallocSmooSpecArray;



PROCEDURE AllocateCardArray
          ( size : CARDINAL;
            VAR cardPtr : SmooArrays.CardArrayPointer);
  VAR
    tempPtr : SmooArrays.ArrayDataPointer;
BEGIN
  SmooArrays.AllocateArray( size, tempPtr);
  cardPtr := tempPtr.pcards
END AllocateCardArray;


PROCEDURE DeallocateCardArray
          ( size : CARDINAL;
            cardPtr : SmooArrays.CardArrayPointer);
  VAR
    tempPtr : SmooArrays.ArrayDataPointer;
BEGIN
  tempPtr.pcards := cardPtr;
  SmooArrays.DeallocateArray( size, tempPtr);
END DeallocateCardArray;


PROCEDURE ValidateTransform( transInfo : SmooTransforms.TransformInfo) (* in *)
                           : BOOLEAN;     (* out - success/failure *)
  (* tests transInfo to see if it is a valid transformation specificaton. *)
  (* Note - this has the irrelevant side effect of setting up smoothSpecs *)
  VAR
    ok : BOOLEAN;
    nSmooths : CARDINAL;
BEGIN
  WITH transInfo DO
    IF reduceWidth > SmooSpec.MaxSort THEN
      PassError.MessageBox1( SmooSpec.MaxSortMessage);
    END;
    IF (reduceFocus = 0) OR (reduceFocus > reduceWidth) THEN
      PassError.MessageBox1
        ("Reduce focus must be between 1 and reduce width, inclusive.");
      RETURN FALSE;
    END;
    AllocSmooSpecArray;
    ok := SmooSpec.Parse( smooth, nSmooths, pSmoothSpecs^);
    DeallocSmooSpecArray;
  END ; (* with transInfo *)
  RETURN ok;
END ValidateTransform;

PROCEDURE PresizeReduction
          (     width, focus           : CARDINAL;
            VAR infoIn                 : SmooArrays.ArrayInfo; (* in *)
            VAR infoOut                : SmooArrays.ArrayInfo; (* in/out *)
            VAR firstWidth             : CARDINAL         (* out *)
          );
  (* Compute the output sizes and start time for the specified reduction,
    so that the user will know the descriptors of the output array in advance.
    Reduction takes the mean of the middle "focus" elements of each "width"
    elements, and  creates a reduced array.

    Input:
      count is the input array element count.
      width & focus are the reduction spec.
      infoIn.nelems, startTime, and interval will be used.
    Output:
      infoOut.nelems, startTime, and interval will be set. startTime will
      always be a multiple of interval.
      firstWidth will always be between 1 and width; it's the number of
        input points that compose the first output point (can be less than
        width so that the output array start time will be properly aligned).

    If at least half of an input (small) interval is included in a properly
    normalized output (large) interval, then that output interval will be
    included.

    Example, if width = 5, then values of relativeStartIn from 2.5 to 6.5 will
    yield values of relativeStartOut and firstWidth, as follows:

    rSIn:    [2.5 ... 3.49)  [3.5 ... 4.49)  [4.5 ... 5.49)  [5.5 ... 6.49)
    x:       [.6  ...  .79)  [.8  ... .99)  [1.0  ... 1.19)  [1.2 ... 1.39)
    rSOut:         0               0               1               1
    (x-o)*w  [3.0 ...  3.99) [4.0 ... 4.99) [0.0  ... 0.99)  [1.0 ... 1.99)
    fWid:          2               1               5               4
  *)
  VAR
    x : REAL;
    rWidth, relativeStartIn, relativeStartOut : REAL;
BEGIN
  IF (width > SmooSpec.MaxSort) OR (width = 0) THEN
    HALT;                  (* internal error; corrupted since validation. *)
  END;
  rWidth := FLOAT(width);
  relativeStartIn := infoIn.startTime / infoIn.interval;
  x := (relativeStartIn + 0.5) / rWidth; (* first approx of relativeStartOut *)
  relativeStartOut := Numbers2.FloatLongInt(Numbers.R8ToL( x )); (* floor(x) *)
  firstWidth := width - TRUNC( (x - relativeStartOut) * rWidth);
  infoOut.interval := infoIn.interval * rWidth;
  infoOut.startTime := relativeStartOut * infoOut.interval;
  infoOut.nelems := (infoIn.nelems + width - firstWidth - 1) DIV width + 1;
  infoOut.arrayBytes := NUMSIZE * infoOut.nelems;
END PresizeReduction;


PROCEDURE CalculateReduction
          (     oldPtr                 : SmooArrays.CardArrayPointer;
                width, focus           : CARDINAL;
            VAR infoIn                 : SmooArrays.ArrayInfo; (* in *)
            VAR infoOut                : SmooArrays.ArrayInfo; (* in*)
                firstWidth             : CARDINAL;
                createOutArray         : BOOLEAN;
            VAR outPtr                 : SmooArrays.CardArrayPointer (* in/out *)
          );
  (* To be called with the results of a prior call to PresizeReduction.
    If  createOutArray, creates the reduced array, returns its pointer.
    Otherwise, uses existing array, pointed to by outPtr.
    Assumes width is between 1 and MaxSort inclusive.
  *)
  VAR
    SortArray : SortArrayType;
    newNum, oldNum : CARDINAL;
    indexIn, indexSorted, indexLoop : CARDINAL;
    leftFocus, rightFocus : CARDINAL;
    sum  : LONGINT;
    startChunk, outIndex  : CARDINAL;
    justMean : BOOLEAN;
BEGIN
  IF createOutArray THEN
    AllocateCardArray( infoOut.arrayBytes, outPtr);
  END;
  IF focus >= width THEN
    focus := width;        (* for adjustment only, not for output. *)
  ELSIF ODD(width-focus) THEN
    INC(focus);
  END;
  IF infoOut.nelems= 1 THEN
    startChunk := 1;
  ELSE
    leftFocus := (width-focus) DIV 2 + 1; (* index of left focus point *)
    rightFocus := width+1-leftFocus;
    justMean := width = focus;
    (* the first and last output points may be based on fewer input points,
      so they are calculated separately. *)
    outPtr^[1] := MedianMean( oldPtr, 1, firstWidth, focus, SortArray);
    startChunk := firstWidth + 1;
    SortArray[0] := 0;
    FOR outIndex := 2 TO infoOut.nelems-1  DO
      indexIn := startChunk;
      IF justMean THEN
        (* no sort needed. *)
        FOR indexSorted := 1 TO width DO
          SortArray[indexSorted] := oldPtr^[indexIn];
          INC(indexIn);
        END;
      ELSE
        (**** insertion sort; only good for small widths; else should Quicksort
        ***  Another alternative would be to only sort the smallest and largest
        ***  elements, which would be much faster for relatively large focus.
        *)
        FOR indexSorted := 1 TO width  DO
          newNum := oldPtr^[indexIn];
          INC(indexIn);
          indexLoop := indexSorted;
          LOOP
            oldNum := SortArray[indexLoop-1];
            IF oldNum<=newNum THEN
              SortArray[indexLoop]:=newNum;
              EXIT;
            END;
            SortArray[indexLoop]:=oldNum;
            DEC(indexLoop);
          END ; (* loop  *)
        END ; (* for indexSorted *)
      END; (* if justMean *)

      IF focus=1 THEN
        outPtr^[outIndex] := SortArray[leftFocus];
      ELSE
        sum := VAL(LONGINT,focus DIV 2); (* for rounding *)
        FOR indexSorted := leftFocus TO rightFocus  DO
          INC( sum, SortArray[indexSorted]);
        END;
        outPtr^[outIndex] := Numbers2.LongDivCard( sum, focus);
      END;
      INC(startChunk, width);
    END ; (* for outIndex *)
  END; (* if infoOut.nelems=1 *)
  (* now do the final segment, probably odd sized. *)
  outPtr^[infoOut.nelems] :=
      MedianMean( oldPtr, startChunk, infoIn.nelems-startChunk+1, focus,
                  SortArray);
END CalculateReduction;



PROCEDURE MedianMean
          (     ptr                            : SmooArrays.CardArrayPointer;
                indexIn, width, focus          : CARDINAL;
            VAR SortArray                      : SortArrayType
          )                                    : CARDINAL;
  (* in the Array pointed to by ptr, starting at [indexIn], take *)
  (* the "width" elements, find the middle "focus" elements, and return *)
  (* their mean. Leaves the elements sorted in SortArray[1..width] *)
  (* This procedure is only used for tag ends, not main smoothing. *)
  VAR
    newNum, oldNum : CARDINAL;
    indexSorted, indexLoop : CARDINAL;
    leftFocus, rightFocus : CARDINAL;
    sum  : LONGINT;
BEGIN
  IF width > SmooSpec.MaxSort THEN
    HALT;                  (* internal error; width not pre-validated. *)
  END;
  IF focus > width THEN
    focus := width;        (* for adjustment only, not for output. *)
  ELSIF ODD(width-focus) THEN
    DEC(focus);
    IF focus=0 THEN
      focus :=2;        (* for adjustment only, not for output. *)
    END;
  END;
  leftFocus := (width-focus) DIV 2 + 1; (* index of left focus point *)
  rightFocus := width+1-leftFocus;
  SortArray[0] := 0;
  FOR indexSorted := 1 TO width  DO
    newNum := ptr^[indexIn];
    INC(indexIn);
    indexLoop := indexSorted;
    LOOP
      oldNum := SortArray[indexLoop-1];
      IF oldNum<=newNum THEN
        SortArray[indexLoop]:=newNum;
        EXIT;
      END;
      SortArray[indexLoop]:=oldNum;
      DEC(indexLoop);
    END ; (* loop  *)
  END ; (* for indexSorted *)

  sum := VAL(LONGINT,0);
  FOR indexSorted := leftFocus TO rightFocus  DO
    sum := sum + VAL(LONGINT, SortArray[indexSorted]);
  END;
  RETURN Numbers2.LongDivCard( sum, focus);
END MedianMean;




PROCEDURE CalculateSmooth
          (     ptr          : SmooArrays.CardArrayPointer;(* in - data *)
                size         : CARDINAL;                   (* in - # data *)
            VAR smooth       : SmooSpec.SmoothSpecArray;   (* in - methods *)
                nSmooths     : CARDINAL;                   (* in - #methods*)
            VAR tempPtr      : SmooArrays.CardArrayPointer;(* in/out - work *)
            VAR outPtr       : SmooArrays.CardArrayPointer (* in/out - data *)
          );
  (* Smooth the input array using the method specified *)
  (* Puts output data in existing output array, (not = to input array.) *)
  (* or in existing tempPtr^ array. Sets outPtr to whichever holds *)
  (* output, sets tempPtr to the other, so caller can deallocate. *)

  (**** We'd like to export CalculateSmooth, but careful about pointers!
   ***  Actually we'd also like to export a sub-procedure which just
   ***  calcs one step of a smooth, but need to be especially careful there.
  *)
  VAR
    SortArray     : SortArrayType;
    inPtr         : SmooArrays.CardArrayPointer; (* input for smooth step *)
    rufsmoPtr     : SmooArrays.CardArrayPointer; (* temp smooth of rough. *)
    s,count,
    nEnd,        (* # points needing special treatment at each end. *)
    w,           (* width of each successive end segment *)
    f,           (* focus of each end segment *)
    p1,          (* result index in beginning end segment *)
    p2,          (* result index in tailing end segment *)
    result,      (* holds a smoothed result, so it can be reused. *)
    indexAdd, indexZap,    (* in input array, next point to add/remove *)
    addNum, zapNum,        (* input point to be added/removed from sort. *)
    indexSorted,           (* in SortArray, next point to look at. *)
    testNum,               (* number being looked at from SortArray. *)
    leftFocus, rightFocus, (* limits for calculating mean in SortArray. *)
    temp                   (* used in swap of 2 variables. *)
        : CARDINAL;
    sum : LONGINT;         (* sum for the mean. *)

  PROCEDURE EvenEndPoint( iEnd, iNear : CARDINAL);
    (* For an even smooth, smooth an end point by using an extrapolated *)
    (* point past it; for example, to guess at the value 1/2 points past *)
    (* the end. **** IS THIS WISE?? OR WOULD IT BE BETTER TO USE *)
    (* SMOOTHED VALUES FOR EXTRAPOLATION? THIS IS ONLY A START. *)
    VAR
      end, near : CARDINAL;
  BEGIN
    end := inPtr^[iEnd];
    near:= inPtr^[iNear];
    IF near < end THEN
      outPtr^[iEnd] := Numbers2.CardPlusInt( end, INTEGER( (end-near) DIV 2));
    ELSE
      outPtr^[iEnd] := Numbers2.CardPlusInt( end,-INTEGER( (near-end) DIV 2));
    END;
  END EvenEndPoint;

BEGIN (* procedure CalculateSmooth *)
  (* At the start of each step of the smooth,
      outPtr and tmpPtr point to the two available output arrays.
      outPtr points to the one that is completely free, and tmpPtr
      points to the one that will be free at the end of the step,
      but is not used during the step, and may contain input data now.
      On the first pass,
        inPtr points to the input data, which will not be changed
        unless tempPtr = ptr, which is ok if the caller does not
        need inPtr preserved.
      On subsequent steps,
        inPtr and tempPtr both point to the input data for this step,
          which came from the previous step.
      At the end of each step, outPtr points to the results of the step,
        and tempPtr points to a free array.
  *)

  inPtr := ptr;
  FOR s := 1 TO nSmooths  DO
    IF s > 1 THEN
      inPtr := outPtr;       (* input is the results of previous step *)
      outPtr:= tempPtr;      (* use free array for this step's output. *)
      tempPtr:= inPtr;       (* keep the pointer value for next step. *)
    END;
    WITH smooth[s] DO
      CASE operation  OF
          SmooSpec.Hanning:
            FOR p1 := 2 TO size-1  DO
              (*  z2 = (x1 + 2x2 + x3)/4, without danger of overflow. *)
              outPtr^[p1] := (inPtr^[p1] +1) DIV 2 +
                             (
                             ( (inPtr^[p1-1] +1) DIV 2) +
                             ( (inPtr^[p1+1] +1) DIV 2) + 1
                             ) DIV 2;
            END;
            outPtr^[1]    := inPtr^[1];
            outPtr^[size] := inPtr^[size];

        | SmooSpec.Reroughing:
            (* repeat the whole last set of smooths on the rough, and *)
            (* add it back into the smooth. Once is called "twicing". *)
            (* Get temporary storage, for the recursive smoothing call: *)
            AllocateCardArray( NUMSIZE*size, rufsmoPtr);
            FOR count := 2 TO reroughCount  DO
              (* calculate the rough into outPtr^, offset to be cardinal. *)
              CalculateResiduals( ptr, inPtr, size, TRUE,
                             SmooArrays.IntArrayPointer(outPtr)); (**** COERCE *)
              (* smooth the rough into rufsmoPtr, destroying the rough: *)
              (* This is an example of a call to CalculateSmooth in *)
              (* which inPtr = tempPtr, and gets destroyed in the smooth. *)
              CalculateSmooth( outPtr, size, smooth, s-1,
                             outPtr, rufsmoPtr);
              (* add the smoothed rough back into the step's input. *)
              (* It is ok to do this because inPtr cannot be the original *)
              (* ptr, because reroughing cannot be the first smooth. *)
              FOR p1 := 1 TO size  DO
                (*$R-*)
                inPtr^[p1] := Numbers2.CardPlusInt( inPtr^[p1],
                             INTEGER( rufsmoPtr^[p1] - CardHalfMax) );
                (*$R=*)
              END;
            END ; (* for count *)
            (* we no longer need the temporary data array. *)
            DeallocateCardArray( NUMSIZE*size, rufsmoPtr);
            tempPtr := outPtr; (* free array (was destroyed by smooth). *)
            outPtr := inPtr; (* the results of the reroughing step. *)

        | SmooSpec.SmoothOdd, SmooSpec.SmoothEven1, SmooSpec.SmoothEven2:
            (* how many points need smaller window at each end? *)
            (* examples: width = 2, first point can be smoothed. *)
            (*    width = 3, first point must be handled separately. *)
            (* And no more than size points can be handled separately. *)
            (** September 1, 1987  - change in endpoint algorithm: *)
            (*  Min(width-1 .... etc changed to Min(width+1 ... etc, *)
            (* so that SortArray will be completely set up for the next *)
            (* stage. In other words, we now do one full width average *)
            (* at each endpoint (size permitting). *)
            IF operation = SmooSpec.SmoothOdd THEN
              nEnd := Numbers.Min(width+1, size + 1) DIV 2;
              w := 1;      (* width of initial small window. *)
              p1:= 1;       (* small window at head = the first point. *)
              p2:= size;    (* small window at tail = the last point. *)
            ELSE
              nEnd:= Numbers.Min(width+1, size) DIV 2;
              w := 2;       (* width of initial small window. *)
              (* to which point does the result of the first smooth go? *)
              (* On the first even smooth, it goes to the first point, *)
              (* resulting in a 1/2 point shift in the time location *)
              (* of the smoothed data. So on the second even smooth, *)
              (* put the results in the second point, shifting the *)
              (* smoothed data back to its correct location. *)
              IF operation = SmooSpec.SmoothEven1 THEN
                p1:=1;
                p2:=size - 1;
                EvenEndPoint( size, size-1);
              ELSE
                p1:=2;
                p2:=size;
                EvenEndPoint( 1, 2);
              END;
            END ; (* if operation *)
            f := w;        (* first focus is always first width (1 or 2) *)
            FOR count:= 1 TO nEnd  DO
              (* result may be reused after last endpoint. *)
              outPtr^[p2] := MedianMean( inPtr, size+1-w, w, f, SortArray);
              (* final call to MedianMean leaves "width" points sorted. *)
              result      := MedianMean( inPtr, 1, w, f, SortArray);
              outPtr^[p1] := result;
              INC(p1);
              DEC(p2);
              INC(w,2);
              (* for these short end segments, we try to have *)
              (* w-f = width-focus, as soon as possible with positive f. *)
              IF f+width < focus+w THEN
                INC(f,2);
              END;
            END ; (* for count *)
            (* just a check on the algorithm: *)
            IF (p1 <= p2) AND ((width#w-2) OR (focus#f-2)) THEN
              HALT;        (* internal error; algorithm bad? *)
            END;
            indexAdd := width+1; (* source of added points if any *)
            indexZap := 1; (* source of zapped points *)

            (* indices in SortArray for summing the focus: *)
            leftFocus := (width-focus) DIV 2 + 1;
            rightFocus := width+1-leftFocus;
            (* SortArray already has "width" points sorted in it. *)
            FOR p1 := p1 TO p2 DO
              addNum := inPtr^[indexAdd];
              INC(indexAdd);
              zapNum := inPtr^[indexZap];
              INC(indexZap);
              (* insert the new data point, and remove the old one, *)
              (* from the sorted list. *)
              IF addNum#zapNum THEN
                IF addNum<zapNum THEN
                  indexSorted := 0;
                  REPEAT
                    INC(indexSorted);
                    testNum := SortArray[indexSorted];
                  UNTIL addNum<=testNum; (* exists, because addNum<zapNum *)
                  SortArray[indexSorted] := addNum;
                  WHILE testNum < zapNum DO
                    INC(indexSorted);
                    temp := SortArray[indexSorted];
                    SortArray[indexSorted] := testNum;
                    testNum := temp;
                  END;
                ELSE       (* addNum>zapNum *)
                  indexSorted := width+1;
                  REPEAT
                    DEC(indexSorted);
                    testNum := SortArray[indexSorted];
                  UNTIL addNum>=testNum; (* exists, because addNum>zapNum *)
                  SortArray[indexSorted] := addNum;
                  WHILE testNum > zapNum DO
                    DEC(indexSorted);
                    temp := SortArray[indexSorted];
                    SortArray[indexSorted] := testNum;
                    testNum := temp;
                  END;
                END ; (* if addNum *)
                IF focus=1 THEN
                  result := SortArray[leftFocus];
                ELSE
                  sum := VAL(LONGINT, 0);
                  FOR indexSorted := leftFocus TO rightFocus  DO
                    sum := sum + VAL(LONGINT, SortArray[indexSorted]);
                  END;
                  result := Numbers2.LongDivCard( sum, focus);
                END;
              END ; (* if addNum *)
              outPtr^[p1] := result;
            END ; (* for p1 *)
      END ; (* case operation *)
    END ; (* with smooth *)
  END ; (* for s *)
  (* We leave, with the results in outPtr^, and tempPtr^ free. *)
  RETURN;
END CalculateSmooth;


PROCEDURE CalculateResiduals( pRaw, pSmoothed : SmooArrays.CardArrayPointer;
                             size : CARDINAL;
                             offsetResult : BOOLEAN;
                             outPtr : SmooArrays.IntArrayPointer);
  (* the residuals are the differences of Raw data minus Smoothed data. *)
  (* Puts them in pre-existing array (may be = to raw data array.) *)
  (* If "offsetResult", then results are offset so that they fit *)
  (* in a Cardinal range, i.e. 0 residual is midrange cardinal. *)
  (* In this case, outPtr should be a coerced CardArrayPointer. *)
  CONST
    MAXINT = 7FFFH;
    OFFSET = 8000H;
  VAR
    i, raw, smooth : CARDINAL;
    resid     : INTEGER;
    offset    : CARDINAL;
BEGIN
  IF offsetResult THEN
    offset := OFFSET;
  ELSE
    offset := 0;
  END;
  FOR i := 1 TO size  DO
    raw    := pRaw^[i];
    smooth := pSmoothed^[i];
    (*$R-*)
    ;
    resid := raw - smooth;
    ;
    (*$R=*)
    IF raw >= smooth THEN
      IF resid < 0 THEN
        resid := MAXINT;
      END;
    ELSIF resid >0 THEN
      resid := -MAXINT;
    END;
    (*$R-*)
    outPtr^[i] :=  resid + INTEGER(offset);
    (*$R=*)
  END ; (* for i *)
END CalculateResiduals;


PROCEDURE CalcTransform
          (     inData       : SmooArrays.DataArray;       (* in *)
                tran         : SmooTransforms.Transform;   (* in *)
            VAR outData      : SmooArrays.DataArray;       (* out *)
            VAR outRough     : SmooArrays.DataArray        (* out *)
          )                  : BOOLEAN;    (* out - success/failure *)
  (* creates outData and outRough containing the transformation
    of inData using tran.
  *)

  VAR
    nSmooths        : CARDINAL;
    rawDataPtr      : SmooArrays.ArrayDataPointer;
    tempResidPtr    : SmooArrays.ArrayDataPointer;
    preSmoothedPtr  : SmooArrays.ArrayDataPointer;
    smoothedPtr     : SmooArrays.ArrayDataPointer;
    residPtr        : SmooArrays.ArrayDataPointer;
    tranInfo        : SmooTransforms.TransformInfo;
    inDataInfo      : SmooArrays.ArrayInfo;
    outDataInfo     : SmooArrays.ArrayInfo;
    firstWidth      : CARDINAL;
    nullReduction, smoothSpecified : BOOLEAN;


  PROCEDURE EnlistResults( ptr : SmooArrays.ArrayDataPointer);
    (* Enlist ptr in outData *)
  BEGIN
    (* now set up Array structures *)
    outDataInfo.varID  := SmooVariables.NoVariable;(* result is unnamed var *)
    outDataInfo.saveStatus  := SmooArrays.SSVar;
    SmooArrays.EnlistArray( ptr, outDataInfo, outData);
  END EnlistResults;


  PROCEDURE EnlistResiduals( ptr : SmooArrays.ArrayDataPointer);
    (* Assumes that outDataInfo is already set up. *)
  BEGIN
    outDataInfo.HiRange :=   outDataInfo.HiRange * 0.5;
    outDataInfo.LoRange := - outDataInfo.HiRange;
    SmooArrays.EnlistArray( ptr, outDataInfo, outRough);
  END EnlistResiduals;



  (* Note: Most array allocation is handled here; the calculation procs
    above use the allocated arrays passed to them, with the exception that
    CalculateSmooth may recursively allocate a working array, which it
    will then deallocate (it may actually deallocate the temp array it
    was given and return the new one in its place; it may also exchange
    its temp and output pointers; see it.)

    The input to CalculateSmooth will always be in locked EMS; either the
    source data, or the result of Reduction (which will be copied to
    locked EMS after the source array is unlocked.)
  *)

BEGIN (* procedure CalcTransform *)
  outRough := SmooArrays.NoDataArray;  (* default *)
  IF SmooTransforms.TransformsEqual( tran, SmooTransforms.NoTransform) THEN
    outData  := inData;
    RETURN TRUE;
  END;
  SmooTransforms.GetTransformInfo( tran, tranInfo);
  IF tranInfo.reduceWidth = 0 THEN
    PassError.MessageBox3( "Transform ", tranInfo.name, " was erased");
    RETURN FALSE;
  END;
  SmooArrays.GetArrayInfo(    inData, inDataInfo);
  outDataInfo := inDataInfo; (* all fields are the same unless changed. *)
  SmooArrays.GetArrayPointer( inData, rawDataPtr, SmooArrays.Lock);
  AllocSmooSpecArray;
  IF NOT SmooSpec.Parse( tranInfo.smooth, nSmooths, pSmoothSpecs^) THEN
    HALT; (* internal error; was already parsed ok in ValidateTransform *)
  END;

  residPtr.pcards := NIL;
  nullReduction   := tranInfo.reduceWidth < 2;
  smoothSpecified := nSmooths # 0;

  IF nullReduction THEN
    preSmoothedPtr := rawDataPtr;
    IF NOT smoothSpecified THEN
      (* null transformation; just copy data. *)
      AllocateCardArray( outDataInfo.arrayBytes, smoothedPtr.pcards);
      LowLevel.Move( preSmoothedPtr.pcards, smoothedPtr.pcards,
                     outDataInfo.arrayBytes);
    END;
  ELSE
    PresizeReduction( tranInfo.reduceWidth,  tranInfo.reduceFocus,
                      inDataInfo, outDataInfo, firstWidth
                    );
    CalculateReduction( rawDataPtr.pcards,
                        tranInfo.reduceWidth,  tranInfo.reduceFocus,
                        inDataInfo, outDataInfo, firstWidth,
                        TRUE, preSmoothedPtr.pcards
                      );
    (* Release the source data, and move the reduced data to locked EMS.
      If it turns out that there is no smooth, this will actually be
      the final result. Otherwise, it will be replaced (later) by
      the final smoothed result.
    *)
    SmooArrays.ReleaseArrayData( inData, FALSE);
    EnlistResults( preSmoothedPtr);     (* sets outData *)
    IF smoothSpecified THEN
      SmooArrays.GetArrayPointer( outData, preSmoothedPtr, SmooArrays.Lock);
    END;
  END; (* if tranInfo.reduceWidth *)

  (* At this point:
       CASE
    red?  smo?  locked
    ----  ----  ------
     no    no   inData       smoothedPtr^ is result (copy).
                             We still need to unlock and Enlist.

     no   yes   inData       preSmoothedPtr is to the lock, to be smoothed.
                             After smooth, we'll need to unlock and Enlist
                             (Also to enlist resids).

     yes   no   none         we are done except for smooth spec cleanup.

     yes  yes   outData      preSmoothedPtr is to the lock, to be smoothed.
                =reduced     After smooth, we'll need to copy data & unlock
                             (Also to enlist resids).
  *)

  IF smoothSpecified THEN
    AllocateCardArray( outDataInfo.arrayBytes, smoothedPtr.pcards);
    AllocateCardArray( outDataInfo.arrayBytes, tempResidPtr.pcards);(* will Enlist at end *)
    CalculateSmooth( preSmoothedPtr.pcards, outDataInfo.nelems, pSmoothSpecs^,
                     nSmooths, tempResidPtr.pcards, smoothedPtr.pcards);
    CalculateResiduals( preSmoothedPtr.pcards, smoothedPtr.pcards,
                        outDataInfo.nelems, FALSE, tempResidPtr.pints);
  END;

  DeallocSmooSpecArray;
  IF nullReduction THEN
    SmooArrays.ReleaseArrayData( inData, FALSE);
    EnlistResults( smoothedPtr);
  ELSIF smoothSpecified THEN
    (* reduction results were already enlisted, so copy the data there. *)
    LowLevel.Move( smoothedPtr.pcards, preSmoothedPtr.pcards,
                   outDataInfo.arrayBytes);
    DeallocateCardArray( outDataInfo.arrayBytes, smoothedPtr.pcards);
    SmooArrays.ReleaseArrayData( outData, TRUE);
  END;
  IF smoothSpecified THEN
    EnlistResiduals( tempResidPtr); (* couldn't do this til EMS unlocked. *)
  END;
  RETURN TRUE;
END CalcTransform;

END  SmooCalTransform. (* implementation module *)
(* CRC = 07163; 97 09 05 12 21 12 *)