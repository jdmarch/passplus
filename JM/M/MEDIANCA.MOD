IMPLEMENTATION MODULE MedianCard;
(*
Copyright (c) Delta Software, 1993-1995. All rights reserved.
System:     General library
Last Edit:  January 17, 1995 7:39 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Find the median of an array of CARDINAL numbers.
  Uses worst-case linear (O(n)) algorithm, though it is not the speediest
  average case algorithm. 
  See Cormen et al "Introduction to Algorithms", 1990, p 189.
  This implementation improves on Cormen both in speed and memory use
  by not requiring any (significant) additional storage; instead of creating
  a new array of specific elements of the original one, it sorts these
  elements in place, separated by "interval".

Revision History:
  January 17, 1995 - New, adapted from MedianReal Revision 1.1 (Median2R).
    This is simpler than MedianReal rev 1.2 (Median3R), though a little
    slower on average.

*)
TYPE
  ELEM = CARDINAL;

CONST
  MaxSortNumber = 8;     (* In Select, up to this many elems, just sort. *)


PROCEDURE ISort( VAR AA : ARRAY OF ELEM; first, last, interval : CARDINAL);
  (* Insertion sort for small number of elements. *)
  VAR
    num : ELEM;
    j,k : CARDINAL;
BEGIN 
  j := first+interval;
  WHILE j <= last DO
    num := AA[j];
    k := j;
    WHILE (k > first) AND (num < AA[k-interval]) DO
      AA[k] := AA[k-interval];
      DEC(k, interval);
    END;
    AA[k] := num;
    INC(j, interval);
  END;
END ISort; 


PROCEDURE Partition( VAR AA : ARRAY OF ELEM; first, last, interval : CARDINAL;
                     knife : ELEM) : CARDINAL;
  (* Partitions AA[first..last] into elements smaller than or greater  *)
  (* than knife, and return the largest index of smaller values. *)
  (* Elements equal to knife may end up anywhere in either half. *)
  (* Assumes that knife is within the range of the array's elements. *)
  VAR
    i, j : CARDINAL;
    temp : ELEM;
BEGIN 
  i := first;
  j := last;
  LOOP
    (* inequalities are strict to ensure loops will end. *)
    WHILE AA[j] > knife DO DEC(j, interval); END;
    WHILE AA[i] < knife DO INC(i, interval); END;
    IF i < j THEN 
      temp := AA[j];
      AA[j] := AA[i];
      AA[i] := temp;
      DEC(j, interval);
      INC(i, interval);
    ELSE 
      RETURN j;
    END;
  END; (* loop  *)
END Partition; 



PROCEDURE Median( VAR arr : ARRAY OF ELEM; nelem : CARDINAL;
                  VAR result1, result2 : ELEM);
  VAR
    half : CARDINAL;


  PROCEDURE Select( VAR AA : ARRAY OF ELEM;
                    first, last, interval, orderInx : CARDINAL) : ELEM;
    (* Returns orderInx of the elements [first, first+interval,...,last].
       orderInx is indexed from 0 in increments of interval, so
       if interval is 5, then orderInx = 5 finds the next-to-smallest
       of the specified elements.
     *)
    VAR
      groupCount : CARDINAL;
      nxtInterval: CARDINAL;
      gFirst, gLast : CARDINAL;(* first and last index of each group of 5 *)
      medianMedian, result : ELEM;
      breakPoint : CARDINAL;

  BEGIN 
    IF last < first+MaxSortNumber * interval THEN
      ISort( AA, first, last, interval);
      RETURN AA[first+orderInx];
    END;

    nxtInterval := 5 * interval;
    groupCount := 0;
    gFirst := first;
    gLast := gFirst + 4*interval;
    REPEAT
      (* Sort the the group of 5 so its median's location is known.. *)
      ISort( AA, gFirst, gLast, interval);
      INC( groupCount);
      INC( gFirst, nxtInterval);
      INC( gLast, nxtInterval);
    UNTIL gLast > last;

    (* Now find the median of all these medians of groups of 5. *)
    (* This is the point where "interval" changes, because we are operating *)
    (* on the above medians in place, but they are themselves separated *)
    (* by nxtInterval. *)
    (* In this context, even groups have two medians; we use the larger. *)

    medianMedian := Select( AA, first+2*interval, gFirst-3*interval, nxtInterval,
                            groupCount DIV 2 * nxtInterval);

    breakPoint := Partition( AA, first, last, interval, medianMedian);

    IF orderInx + first <= breakPoint THEN
      result := Select( AA, first, breakPoint, interval, orderInx);
    ELSE
      result := Select( AA, breakPoint+interval, last, interval,
                        orderInx + first - (breakPoint + interval));
    END;

    RETURN result;
  END Select; 


BEGIN 
  half := nelem DIV 2;
  result2 := Select(arr, 0, nelem-1, 1, half);
  IF ODD(nelem) THEN
    result1 := result2;
  ELSIF nelem <= MaxSortNumber THEN
    (* the elements will have been sorted: *)
    result1 := arr[half-1];
  ELSE
    result1 := Select( arr, 0, nelem-1, 1, half-1);
  END;
END Median; 


END MedianCard. (* implementation module *)
(* CRC = 23711; 95 01 17 07 39 24 *)
