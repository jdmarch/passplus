IMPLEMENTATION MODULE SmoInterpolate;
(*
Copyright (c) Delta Software, 1994-1997. All rights reserved.
System:     PASS PLUS
Last Edit:  August 28, 1997 10:53 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Interpolates in a data array where data are missing.

Revision History:
  January 19, 1995 - new; extracted from SmooCalTransform.
  May 10, 1996 - add countMiss and tailMissing params
  August 26-28, 1997 - add skipData and skipMiss params.
*)
IMPORT SmooArrays;
IMPORT Numbers2;


PROCEDURE InterpCard( pDataIn, pMiss, pDataOut: SmooArrays.CardArrayPointer;
                      countData, skipData, countMiss, skipMiss  : CARDINAL;
                      tailMissing : BOOLEAN);
  (* For each zero element of pMiss^, copy the corresponding element of
    pDataIn^ to pDataOut^. For each non-zero element, assume that
    the corresponding element of pDataIn^ is missing; instead, use
    an interpolated value.

    If pMiss^ contains fewer elements than pDataIn^, then these elements
    will be considered missing IFF "tailMissing".

    One or the other (but not both) of skipData and skipMiss may be nonzero.

    If skipData is nonzero, then the correspondence between pMiss^ and pDataIn^
    is lagged as follows: pMiss^[1]  <--> pDataIn^[1+skipData].
    Then the first skipData points of pDataIn^ will be considered missing IFF
    "tailMissing" (because there is no corresponding point of pMiss^).

    If skipMiss is nonzero, then pMiss^[1+skipMiss]  <--> pDataIn^[1].
    (The first skipMiss points of pMiss^ will be ignored because there is
    no corresponding point of pData^.)

    **** Possible Aliased array argument:
    NOTE: pDataOut is permitted to be identical to either pDataIn or pMiss.
    In this case, the original contents will be replaced by the new contents.
    Of course, if skipData is nonzero, then pMiss mustn't alias to pDataOut.
  *)
  VAR
    index, index2, prevGoodIndex : CARDINAL;           (* indices *)
    newNum, goodNum, prevGoodNum : CARDINAL;           (* values *)
    nTop, nBot : CARDINAL;
    increasing : BOOLEAN;

  PROCEDURE Missing() : BOOLEAN;
    VAR
      indexMiss : CARDINAL;
  BEGIN
    (*  "index" is within pData. Ultimately, "indexMiss" is within pMiss.
      **** The code actually used is the unsigned equivalent of the simpler:
        indexMiss := index + skipMiss - skipData;
        if (indexMiss > 0) and (indexMiss <= countMiss) then
          return pMiss^[indexMiss] # 0;
        end
        return tailMissing
     *)
    indexMiss := index + skipMiss;
    (* note that if skipMiss is huge, and this overflows to negative, we'll
      still get the correct result (tailMissing). *)
    IF indexMiss > skipData THEN
      DEC(indexMiss, skipData);
      IF indexMiss <= countMiss THEN
        RETURN pMiss^[indexMiss] # 0;
      END;
    END;
    RETURN tailMissing;
  END Missing;

BEGIN
  prevGoodIndex := 0;
  prevGoodNum   := 0;          (* default value if all missing. *)
  FOR index := 1 TO countData DO
    IF NOT Missing() THEN
      goodNum   := pDataIn^[index];
      pDataOut^[index]  := goodNum;
      IF prevGoodIndex + 1 < index THEN
        (* fill in preceding missing values *)
        IF prevGoodIndex = 0 THEN
          (* no previous good value, so just fill in the first good value. *)
          FOR index2:= 1 TO index-1 DO
            pDataOut^[index2] := goodNum;
          END;
        ELSE
          (* linear interpolation between prev and new values. *)
          increasing := prevGoodNum <= goodNum;
          Numbers2.ApproximateRatio(
            ABS(FLOAT(prevGoodNum) - FLOAT(goodNum)) / FLOAT( index - prevGoodIndex),
            nTop, nBot);
          FOR index2:= prevGoodIndex+1 TO index-1 DO
            newNum := Numbers2.MulDiv( index2-prevGoodIndex, nTop, nBot);
            IF increasing THEN
              newNum := prevGoodNum + newNum;
            ELSE
              newNum := prevGoodNum - newNum;
            END;
            pDataOut^[index2] := newNum;
          END;
        END;
      END; (* if skippedMissing *)
      prevGoodNum   := goodNum;
      prevGoodIndex := index;
    END; (* if pMiss^ *)
  END; (* for index *)
  IF prevGoodIndex # countData THEN
    FOR index2:= prevGoodIndex+1 TO countData DO
      pDataOut^[index2] := prevGoodNum;
    END;
  END;
END InterpCard;


END SmoInterpolate.
(* CRC = 03511; 97 08 28 10 53 44 *)
