 (*
Title   : Rub1a.MOD
LastEdit: 6/29/86
Author  : JD March
System  : Rubik Cube Primitives
*)
IMPLEMENTATION MODULE Rub1a ;
IMPORT Strings,InOut;

TYPE
  Corner = (LeftFront,RightFront,RightBack,LeftBack,TopRightFront,Hold);
CONST
  FirstCorner = LeftFront;
  LastCorner  = Hold;
TYPE
  CornerTwist = (NoCornerTwist,RightCornerTwist,LeftCornerTwist);
  CornerState = RECORD
                  contents : Corner;
                  twist    : CornerTwist;
                END (* record *);
  CubeState =   ARRAY [FirstCorner..LastCorner] OF CornerState;
  SaveTwist =   RECORD
                  side   : SIDE;
                  twist  : ROTATION;
                  result : CubeState;
                END   (* record *);
  TwistList =   ARRAY TwistCount OF SaveTwist;

VAR
  CubeNow      : CubeState;            (* current state of cube *)
  TwistHistory : TwistList;            (* lists current twist history *)
  CornerPosition: Corner;               (* temporary counter *)

PROCEDURE Twist(side  : SIDE;
                twist : ROTATION);

  PROCEDURE ExchangeCorners(LF, RF, RB, LB, TRF, H : Corner);
    BEGIN   (* procedure *)
      WITH TwistHistory[NumberOfTwists] DO
        result[LF]:=CubeNow[LeftFront];
        result[RF]:=CubeNow[RightFront];
        result[RB]:=CubeNow[RightBack];
        result[LB]:=CubeNow[LeftBack];
        result[TRF]:=CubeNow[TopRightFront];
        result[H]:=CubeNow[Hold];
      END (* with *);
    END ExchangeCorners  (* procedure *);

  PROCEDURE  TwistCorners(LeftTwist, RightTwist : Corner);
  (* Two corners are twisted to the left and right respectively; note
     that twists are relative to the top or bottom surface color being
     on either the top or bottom. *)
    BEGIN   (* procedure *)
      WITH TwistHistory[NumberOfTwists] DO
        WITH result[LeftTwist] DO
          twist:=VAL(CornerTwist,
                     (ORD(twist)+ORD(LeftCornerTwist)) MOD 3);
        END (* with *);
        WITH result[RightTwist] DO
          twist:=VAL(CornerTwist,
                     (ORD(twist)+ORD(RightCornerTwist)) MOD 3);
        END (* with *);
      END (* with *);
    END TwistCorners  (* procedure *);

  BEGIN   (* procedure Twist body *)
    INC(NumberOfTwists);
    TwistHistory[NumberOfTwists].side:=side;
    TwistHistory[NumberOfTwists].twist:=twist;
    CASE side OF
      BOTTOM: CASE twist OF
                LeftRotation:  ExchangeCorners(
                                 LeftBack,      LeftFront,
                                 RightFront,    RightBack,
                                 TopRightFront, Hold); |
                HalfRotation:  ExchangeCorners(
                                 RightBack,     LeftBack,
                                 LeftFront,     RightFront,
                                 TopRightFront, Hold); |
                RightRotation: ExchangeCorners(
                                 RightFront,    RightBack,
                                 LeftBack,      LeftFront,
                                 TopRightFront, Hold);
              END  (* case twist for side=BOTTOM *); |
      FRONT:  CASE twist OF
                LeftRotation:  ExchangeCorners(
                                 RightFront,    TopRightFront,
                                 RightBack,     LeftBack,
                                 Hold,          LeftFront);
                               TwistCorners(RightFront,TopRightFront); |
                RightRotation: ExchangeCorners(
                                 Hold,          LeftFront,
                                 RightBack,     LeftBack,
                                 RightFront,    TopRightFront);
                               TwistCorners(RightFront,LeftFront);
              END  (* case twist for side=FRONT *); |
      RIGHT:  CASE twist OF
                RightRotation: ExchangeCorners(
                                 LeftFront,     TopRightFront,
                                 RightFront,    LeftBack,
                                 Hold,          RightBack);
                               TwistCorners(TopRightFront, RightFront); |
                LeftRotation:  ExchangeCorners(
                                 LeftFront,     RightBack,
                                 Hold,          LeftBack,
                                 RightFront,    TopRightFront);
                               TwistCorners(RightBack, RightFront);
              END  (* case twist for side=RIGHT *);
    END  (* case side *);
    CubeNow:=TwistHistory[NumberOfTwists].result;
  END Twist  (* procedure *);

PROCEDURE Untwist();
  BEGIN   (* procedure *)
    DEC(NumberOfTwists);
    CubeNow:=TwistHistory[NumberOfTwists].result;
  END Untwist  (* procedure *);


MODULE CheckAndOutput;
  FROM InOut IMPORT WriteLn, Write;
  FROM Strings IMPORT Concat;
  IMPORT CornerCount,TwistCount;                      (* range TYPE *)
  IMPORT Corner,CornerTwist,ROTATION,SIDE;            (* TYPE *)
  IMPORT CubeNow, NumberOfTwists,TwistHistory;        (* VAR *)
  EXPORT CheckCornersMatch,PrintBottomTwists,PrintHistory;  (* PROCEDs *)
  CONST
    CornerCodeInit  = "0+-";             (* used in output of corners *)
    SideCodeInit = "FRB";                (* front, right, bottom *)
    RotationCodeInit = "0L2R";           (* none, left, half, right *)
  VAR
    CornerCode   : ARRAY [NoCornerTwist..LeftCornerTwist] OF CHAR;
    SideCode     : ARRAY [FRONT..BOTTOM] OF CHAR;
    RotationCode : ARRAY [NoRotation..RightRotation] OF CHAR;
    CornerPosition : Corner;          (* temporary counter *)

  (* insists that top corner be untwisted; bottom corners must
     either be in position (if NOT ReverseWanted), or Reversed. *)
  PROCEDURE CheckCornersMatch(ReverseWanted : BOOLEAN;
                              VAR AllCornersMatch : BOOLEAN;
                              VAR NumberUntwistedCorners : CornerCount);
    PROCEDURE CheckCorner(CornerPosition,DesiredContents : Corner) :
                         BOOLEAN ;
       BEGIN   (* procedure *)
          IF CubeNow[CornerPosition].contents # DesiredContents THEN
            RETURN FALSE        (* no, a corner does not match *)
          ELSIF CubeNow[CornerPosition].twist = NoCornerTwist THEN
            INC(NumberUntwistedCorners);
          END;
          RETURN TRUE
       END CheckCorner  (* procedure *);
    BEGIN  (* procedure body *)
      AllCornersMatch:=FALSE;
      NumberUntwistedCorners:=0;
      IF NOT CheckCorner(LeftFront,LeftFront) THEN RETURN END;
      IF NOT CheckCorner(RightBack,RightBack) THEN RETURN END;
      IF NOT ReverseWanted THEN
        IF NOT CheckCorner(LeftBack,LeftBack) THEN RETURN END;
        IF NOT CheckCorner(RightFront,RightFront) THEN RETURN END;
      ELSE
        IF NOT CheckCorner(LeftBack,RightFront) THEN RETURN END;
        IF NOT CheckCorner(RightFront,LeftBack) THEN RETURN END;
      END (* if *);
      (* All corners match; now verify that top right is untwisted *)
      IF CubeNow[TopRightFront].twist=NoCornerTwist THEN
        AllCornersMatch:=TRUE;
      END;
    END  CheckCornersMatch  (* procedure *);

  PROCEDURE PrintHistory() ;
    VAR
      TwistCounter : TwistCount;
    BEGIN   (* procedure *)
      FOR TwistCounter:=1 TO NumberOfTwists DO
        WITH TwistHistory[TwistCounter] DO
          Write(SideCode[side]);
          Write(RotationCode[twist]);
          Write(" ");
        END (* with *);
      END   (* for *);
      WriteLn;
    END PrintHistory  (* procedure *);

  PROCEDURE PrintBottomTwists() ;
    BEGIN   (* procedure *)
      Write(" ");Write(CornerCode[CubeNow[LeftFront].twist]);
                 Write(CornerCode[CubeNow[RightFront].twist]);
      WriteLn;
      Write(" ");Write(CornerCode[CubeNow[LeftBack].twist]);
                 Write(CornerCode[CubeNow[RightBack].twist]);
      WriteLn; WriteLn
    END PrintBottomTwists (* procedure *);
  BEGIN (* module CheckAndOutput initialization *)
    (* Initialize Codes to be used in printout of twists, corners *)
    Concat(SideCodeInit,"",SideCode);
    Concat(RotationCodeInit,"",RotationCode);
    Concat(CornerCodeInit,"",CornerCode);
  END CheckAndOutput (* module *);

BEGIN    (* module initialization *)
  NumberOfTwists:=0;
  (* Initialize cube to undisturbed state: *)
  FOR CornerPosition:= FirstCorner TO LastCorner DO
    CubeNow[CornerPosition].contents:=CornerPosition;
    CubeNow[CornerPosition].twist:=NoCornerTwist;
  END   (* for *);
  TwistHistory[0].result:=CubeNow;
END  Rub1a (* implementation module *).
