(*
Title   : rub1
LastEdit: 6/29/86
Author  : JD March
System  : games
Summary : Rubik cube: looks at effect on bottom corners and one top
corner, of transform sequences involving repeated side-bottom-side-bottom
transforms, where the two "sides" are each other inverses. Object is
to find short sequences which leave all corners in place but rotate
them in various ways, to replace current 16 (sometimes 32) twist rules
for so doing.
*)
MODULE rub1 ;
IMPORT Break;
FROM InOut  IMPORT ReadCard,WriteString,WriteLn;
IMPORT Parameter;                      (* for user input *)
FROM Rub1a IMPORT SIDE, ROTATION,
                  Twist, Untwist,
                  NumberOfTwists,
                  PrintHistory,PrintBottomTwists, CheckCornersMatch,
                  CornerCount, TwistCount;

VAR                                    (* input parameters *)
  MaximumTwists    : TwistCount;
  ZeroDisplayCount : CornerCount;
  ReversedBottom   : BOOLEAN;

PROCEDURE NextLevel( ThisSide: SIDE);  (* side to twist *)
  VAR
    NextSide : SIDE;                   (* next side to twist *)    
    UP,DOWN,                           (* rotation reltiv to right front*)
    NestedRotation,                    (* rotation between side twists *)
    EndRotation    : ROTATION;         (* rotation after side twists *)
    ActualRotation : BOOLEAN;          (* Is EndRotation non-null? *)
BEGIN   (* procedure *)
  IF ThisSide=FRONT THEN
    DOWN:=RightRotation;
    UP:=LeftRotation;
  ELSE (* ThisSide=RIGHT *)
    DOWN:=LeftRotation;
    UP:=RightRotation;
  END   (* if ThisSide *);

  Twist(ThisSide,DOWN);
  FOR NestedRotation:= LeftRotation TO RightRotation DO
    Twist(BOTTOM,NestedRotation);      (* nested within side twists *)
    Twist(ThisSide, UP);               (* reverse the side twist *)

    FOR EndRotation:= NoRotation TO RightRotation DO
      ActualRotation:=EndRotation#NoRotation;
      IF ActualRotation THEN
        Twist(BOTTOM,EndRotation);
      END   (* if *);
      PrintIfMatch;
      IF LevelLimitReached() THEN

        FOR NextSide:=FRONT TO RIGHT DO
          (* Avoid redundant repetition of last twist: *)
          IF (ActualRotation) OR (ThisSide#NextSide) THEN
            NextLevel(NextSide);
          END   (* if *);
        END   (* for NextSide *);

      END   (* if Depth *);
      IF ActualRotation THEN
        Untwist;
      END   (* if *);
    END   (* for EndRotation *);

    Untwist;
    Untwist;
  END   (* for NestedRotation *);
  Untwist;
END NextLevel (* procedure *);

PROCEDURE LevelLimitReached() : BOOLEAN;
  BEGIN   (* procedure *)
    RETURN NumberOfTwists < (MaximumTwists-3);
  END LevelLimitReached  (* procedure *);


PROCEDURE PrintIfMatch();
  VAR 
    NumberUntwistedCorners : CornerCount;
    Match                  : BOOLEAN;
  BEGIN   (* procedure *)
    CheckCornersMatch(ReversedBottom, 
                      Match, NumberUntwistedCorners);
    IF Match AND (ZeroDisplayCount=NumberUntwistedCorners)
      THEN
        PrintHistory;
        PrintBottomTwists;
    END   (* if *); 
  END PrintIfMatch  (* procedure *);


BEGIN   (* body of module *)
  Parameter.Cardinal("Maximum Number of Levels = ",
                     MaximumTwists);
  Parameter.Cardinal("Display results with how many zeros (0-4)? ",
                     ZeroDisplayCount);
  Parameter.YesNo("Display Reversed Bottom instead of normal? ",
                     ReversedBottom);
  NextLevel( RIGHT);                   (* side to twist first *)
END rub1  (* module *).
