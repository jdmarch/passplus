IMPLEMENTATION MODULE QuickMath;(*$S-*) (*$R-*) (*$T-*) (*$A+*)
(*
Copyright (c) Delta Software, 1987-1994. All rights reserved.
System:			Cardinal Math routine
Last Edit:  December 2, 1994 11:51 AM 
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	
  Quick approximations of log and square root of cardinal values.
  (Retired in working condition December 2, 1994, due to increasing
  speed of floating point hardware).

  For log : Yields approximation ( 80% exact, 20% off by 1 LSB) of
  f(x) = 5909 * ln(x+1). Note that f(0)=0 and f(65535) = 65533,
  so the cardinal range is preserved. However note also that
  f(32768) = 61437, and that f(256) = 32766. Obviously no exact
  inverse mapping is possible.

  Tests  March 7, 1987 show that of 64K Cardinal numbers, 51K map
  exactly, 4K map high by 1, and 9K map low by 1.

  For sqrt: Approximates f(x) = 256 * sqrt(x). f(0)=0
  f(65535) = 65535, f(32768) = 46341, f(16384) = 32768.
  Tests  March 8, 1987 show that 50K map exact, 3K high, 11K low by 1.

  Timing: About 4 times quicker than math chip (much less accurate,
  of course). 100 usec average time on LE MH 7.16 MHz. Must be a
  better way still...

  Note on table format:
  ---------------------
  The table is composed of 11 sections of 64 points each. The first
  2 sections hold the direct lookup value for x=0..127.
  The next section holds the lookup values for x=129..255 by 2
  The next section holds the lookup values for x=259..511 by 4
  The next section holds the lookup values for x=519..1023 by 8
  ...
  The last section holds the lookup values for x=32K+511...64K-1 by 512.
  This format of table is excellent for log and square root, where
  the slope is changing rapidly for low values, and not much for high
  values.

  A slight problem with the table values now is that it is composed of
  the end points of line segments. Because of the nature of the functions
  being approximated, the approximation will usually be low. It might
  be better to raise the lines a little so that undershoots and overshoots
  were better balanced.


Revision History:
   March 7, 1987 - QuickLog
   March 8, 1987 - QuickSqrt
   September 25, 1987 - cleanup per m2check.
   November 30, 1994 - dynamic, not static, table storage.
   December 2, 1994 - retiring this module; even with a 387, the time
    savings are marginal. Add notes explaining the algorithm.
*)
IMPORT SYSTEM, MathLib0;
IMPORT VStorage;
IMPORT Numbers2, OvlTermProc;

CONST
  NumberSections = 11;
  SectionLength  = 64;    (*   2**(17-NumberSections)  *)
  TableLength    = NumberSections * SectionLength;
TYPE
  TableType =  POINTER TO ARRAY [0..TableLength] OF CARDINAL;
  FunctionType = PROCEDURE( REAL) : REAL;
VAR
  LogTable, SqrtTable : TableType;

PROCEDURE TableLookup
          ( x                : CARDINAL;
            VAR Table        : TableType;
            Function         : FunctionType
          )                  : CARDINAL;
  CONST  
    TopHalf = 8000h;
    LargestInterval = TopHalf DIV SectionLength;
  VAR  
    Interval : CARDINAL;
    index    : CARDINAL;
    Section  : CARDINAL;
    xx, approx  : CARDINAL;

BEGIN
  IF Table = NIL THEN
    TableInit( Table, Function);
  END;
  Interval := LargestInterval;
  xx := x;
  FOR Section := NumberSections-1 TO 2 BY -1  DO
    IF xx >= TopHalf THEN
      index := Section*SectionLength + (xx - TopHalf) DIV LargestInterval;
      approx := Table^[index];  (* closest table entry below x *)
      RETURN approx +
             (*  linear interpolation between this and next table entry. *)
             Numbers2.MulDiv( x MOD Interval, Table^[index+1]-approx, Interval);
    END ; (* if xx *)
    xx := xx * 2;
    Interval := Interval DIV 2;
  END ;
  RETURN Table^[x];
END TableLookup;


PROCEDURE TableInit( VAR Table : TableType; Function : FunctionType);  
(* initialize the table *)
  VAR  
    scaler  : REAL;
    Interval : CARDINAL;
    index, xval, i : CARDINAL;
    Section : CARDINAL;
BEGIN
  (* initialize lookup table *)
  OvlTermProc.AllocateAuto( Table, SYSTEM.SIZE(Table^),
                            "QuickMath lookup table");
  scaler := 65535.0/Function(65535.0);
  xval := 0;
  index:= 0;
  Interval := 1;
  FOR Section := 1 TO NumberSections  DO
    IF Section >2 THEN
      Interval := Interval*2;
    END ;
    FOR i:= 1 TO SectionLength  DO
      Table^[index] := 
        TRUNC(0.5 + Function( FLOAT(xval)) * scaler );
      INC(index);
      (*$R-*)
      INC(xval, Interval);   (* will overflow to 0 on last iteration. *)
      (*$R=*)
    END ;
  END ; (* for Section *)
  (* f(65536), as top limit of table: *)
  Table^[index] := TRUNC( 0.5 + Function(65536.0) * scaler);
END TableInit;

PROCEDURE QuickLog( x : CARDINAL) : CARDINAL;
BEGIN
  RETURN TableLookup( x, LogTable, Log1);
END QuickLog;

PROCEDURE QuickSqrt( x : CARDINAL) : CARDINAL;
BEGIN
  RETURN TableLookup( x, SqrtTable, MathLib0.sqrt);
END QuickSqrt;

PROCEDURE Log1( x : REAL) : REAL;
BEGIN
  RETURN MathLib0.ln(x + 1.0);
END Log1;

BEGIN
  LogTable  := NIL;
  SqrtTable := NIL;
END  QuickMath.


(* CRC = 31717; 94 12 02 11 51 36 *)
