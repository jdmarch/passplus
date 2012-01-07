MODULE Consist;
(*
System:     Exercise
Last Edit:  May 4, 1990 6:18 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Given a list of positive distances, determine whether there
  exists a list of points on the real line such that the distances
  are consistent.

Revision History:
  Time to plan: 10 min.
  Time to write: 1 hr, 10 min
  Time to debug: 1 hr
  Total time   : 2 hr, 20 min

  Bugs found:
    1. I/O was crude; too hasty (not bug, just penny-wise.)
    2. had nPoints indices in trialIndex, should be nPoints-1.
    3. Planned for trial index to indicate distances from first point,
       but was using as distances between consecutive points.
*)
IMPORT Terminal, RealConversions, ASCII, DebugPMD;
CONST
  MaxPoints= 20;
  MaxDists = 190;  (* = MaxPoints choose 2 *)
TYPE
  DistsArray = ARRAY [1..MaxDists] OF REAL;
  TrialDistIndex = ARRAY [1..MaxPoints] OF CARDINAL;
  TrialPoints = ARRAY [1..MaxPoints] OF REAL;

VAR
  dist : DistsArray;
  trialIndex : TrialDistIndex;

  nDist, nPoints : CARDINAL;

  PROCEDURE Out( msg : ARRAY OF CHAR);
  BEGIN (* procedure Out *)
    Terminal.WriteString(msg);
    Terminal.Write(ASCII.EOL);
  END Out; (* procedure *)


  PROCEDURE ReadDists;
    VAR
      ok : BOOLEAN;
      str : ARRAY [0..20] OF CHAR;
  BEGIN (* procedure ReadDists *)
    nDist := 0;
    Terminal.WriteString("Enter numbers. CR CR to end.");
    Terminal.Write(ASCII.EOL);
    REPEAT
      Terminal.ReadString( str);
      Out("");
      INC(nDist);
      RealConversions.StringToReal( str, dist[nDist], ok);
    UNTIL NOT ok OR (nDist = MaxDists);
    DEC(nDist);
    Out("Computing...");
  END ReadDists; (* procedure *)


  PROCEDURE ComputeNumPoints() : BOOLEAN;
    VAR nDist2 : CARDINAL;
  BEGIN (* procedure ComputeNumPoints *)
    nDist2  := nDist;
    nPoints := 0;
    REPEAT
      IF nDist2 <= nPoints THEN
        Out("Wrong Number of input distances.");
        RETURN FALSE;
      END; (* if nDist2 *)
      INC(nPoints);
      DEC(nDist2, nPoints);
    UNTIL nDist2 =0;
    INC(nPoints);
    RETURN TRUE;
  END ComputeNumPoints; (* procedure *)


  PROCEDURE SortDistances;
    (* Bubble sort *)
    VAR
      temp : REAL;
      i, j : CARDINAL;
  BEGIN (* procedure SortDistances *)
    FOR i := 1 TO nDist-1 DO
      FOR j := i TO nDist DO
        IF dist[i] > dist[j] THEN
          temp := dist[i];
          dist[i] := dist[j];
          dist[j] := temp;
        END; (* if dist *)
      END; (* for j *)
    END; (* for i *)
  END SortDistances; (* procedure *)

  PROCEDURE CheckConsistency() : BOOLEAN;
    (* Given a set of indices in trialIndex, corresponding to the distances
      between the first and each other point, see if the other distances
      are consistent. RETURNS whether consistent or not *)
    VAR
      distsLeft : DistsArray;
      p, leftPoint, rightPoint, id : CARDINAL;
      distance : REAL;
  BEGIN (* procedure CheckConsistency *)
    distsLeft := dist;
    FOR p := 1 TO nPoints-1 DO
      (* Can't re-use the base distances. *)
      distsLeft[trialIndex[p]] := -1.0;
    END; (* for p *)

    (* for each point, take the distance from it to each later point, *)
    (* except the point immediately to its right, *)
    (* and see if that distance is in the list. *)

    FOR leftPoint := 2 TO nPoints-1 DO
      FOR rightPoint := leftPoint + 1 TO nPoints DO
        distance := dist[trialIndex[rightPoint-1]]
                  - dist[trialIndex[ leftPoint-1]];
        (* ok, look for it. Just going to do brute search for now, *)
        (* could index or binary chop in fancier version. *)
        LOOP
          (* loop is to leave FOR *)
          FOR id := 1 TO nDist DO
            IF distsLeft[id] = distance THEN
              distsLeft[id] := -1.0;   (* don't permit re-use. *)
              EXIT;
            END; (* if distsLeft *)
          END; (* for id *)
          (* not found, so not consistent; return. *)
          RETURN FALSE;
        END; (* loop  *)
      END; (* for rightPoint *)
    END; (* for leftPoint *)
    (* Consistent! *)
    Out("Consistent!");
    RETURN TRUE;
  END CheckConsistency; (* procedure *)


  PROCEDURE TestStartingAt( level, index1 : CARDINAL) : BOOLEAN;
    VAR
      localIndex : CARDINAL;
  BEGIN (* procedure TestStartingAt *)
    IF level = nPoints THEN
      RETURN CheckConsistency();
    ELSE
      FOR localIndex := index1 TO nDist DO
        trialIndex[ level] := localIndex;
        IF TestStartingAt( level+1, localIndex+1) THEN
          RETURN TRUE;
        END; (* if TestStartingAt *)
      END; (* for localIndex *)
    END; (* if level *)
    RETURN FALSE;
  END TestStartingAt; (* procedure *)

BEGIN (* module Consist *) 
  ReadDists;
  IF NOT ComputeNumPoints() THEN
    RETURN;
  END; (* if NOT *)
  SortDistances;

  (* There are N=nPoints points, and ND=nDist distances. *)
  (* Pick each possible set of N-1 distances to be the distance from *)
  (* the first to second, 2nd to 3rd, etc, points, then see if the rest *)
  (* are consistent. *)

  IF NOT TestStartingAt(1,1) THEN
    Out("Not consistent!");
  END; (* if NOT *)
  
END Consist. (* module *)

