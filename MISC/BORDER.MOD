MODULE Border;                                                              (* Quick way color borders *)

FROM Strings           IMPORT CompareStr, Length;
FROM SYSTEM            IMPORT ADR, ADDRESS, AX, BX, DX, GETREG, SETREG, CODE, SWI;

FROM ASMLib            IMPORT MoveBytes;
FROM Lib               IMPORT GetScreenAddress;
FROM Library           IMPORT LoadString, StoreString;



VAR
  Source,
  Destination,
  ScreenAdr                : ADDRESS;
  Segment                  : CARDINAL;
  String,
  Str60                    : ARRAY[0..59] OF CHAR;
  x, y, z, a               : CARDINAL;
  BorderColor              : CARDINAL;
  BackGroundColor,
  CharacterColor           : CHAR;
  Conv                     : CARDINAL;
  LineFound                : BOOLEAN;

PROCEDURE GetPSP( VAR Segment : CARDINAL );                                 (* Gets Address of where this program has been loaded in menory *)
BEGIN
  CODE(   55H         );
  SETREG( AX, 6200H   );
  SWI(    21H         );
  GETREG( BX, Segment );
  CODE(   5DH         );
END GetPSP;

PROCEDURE ColorBorder( BorderColor : CARDINAL );                            (* Sets border overscan color *)
BEGIN
   CODE(   55H       );
   SETREG( AX, 1001H );
   SETREG( BX, BorderColor );
   SWI(    10H       );
   CODE(   5DH       );
END ColorBorder;

PROCEDURE FindCursor( VAR X, Y : CARDINAL );
VAR
 a, b, Position    : CARDINAL;

BEGIN
  a := 3 * 256;
  b := 0;
  CODE(   55H          );
  SETREG( AX,     a    );
  SETREG( BX,     b    );
  SWI(    10H          );
  CODE(   5DH          );
  GETREG( DX, Position );
  X := Position MOD 256;
  Y := Position DIV 256;
END FindCursor;

PROCEDURE ConvertFromHex( Char : CHAR; VAR Num : CARDINAL );                (* Converts from ASCII HEX to numbers *)
BEGIN
  Num := 0;
  IF ( ORD( Char ) > 47 ) AND ( ORD( Char ) < 58 ) THEN                     (* If Numbers 0-9 *)
    Num :=  ORD( Char ) - 48;
  END;
  IF ( ORD( Char ) > 64 ) AND ( ORD( Char ) < 71 ) THEN                     (* If Characters A-F *)
    Num :=  ORD( Char ) - 64 + 9;
  END;
  IF ( ORD( Char ) > 96 ) AND ( ORD( Char ) < 107 ) THEN                    (* If Characters a-f *)
    Num :=  ORD( Char ) - 96 + 9;
  END;
END ConvertFromHex;

PROCEDURE DisplayMessage( Xaxis, Yaxis : CARDINAL; Message : ARRAY OF CHAR );
VAR
  Adr     : ADDRESS;
BEGIN
  Adr := ScreenAdr;
  INC( Adr , ( Yaxis * 80 + Xaxis ) * 2 );
  StoreString( ADR( Message ), Adr, Length( Message ) );
END DisplayMessage;

PROCEDURE FindEndOfLine( VAR Xaxis: CARDINAL; Yaxis : CARDINAL );
VAR
  Adr            : ADDRESS;
  ScreenString,
  BlankString    : ARRAY[0..5] OF CHAR;
  ScreenString1,
  BlankString1   : ARRAY[0..23] OF CHAR;
  z              : CARDINAL;

BEGIN
   LineFound := FALSE;
   Xaxis := 0;
   BlankString := 'BORDER';
   FOR z := 0 TO 5 DO
     ScreenString[ z ] := 0C;
   END;
   LOOP                                                                     (* First Find Program Name *)
     Adr := ScreenAdr;
     INC( Adr, ( Yaxis * 80 + Xaxis ) * 2 );
     LoadString(  Adr, ADR( ScreenString ) , 6 );
     FOR z := 0 TO 5 DO
       ScreenString[ z ] := CAP( ScreenString[ z ] );
     END;
     IF CompareStr( ScreenString, BlankString ) = 0 THEN
       IF Xaxis < 53 THEN INC( Xaxis, Length( BlankString ) ) END;
       LineFound := TRUE;
       EXIT
     END;
     IF Xaxis = 55 THEN EXIT END;
     INC( Xaxis );
   END;
   IF LineFound THEN
     BlankString1 := '                        ';
     LOOP                                                                   (* Next find displayable space *)
       Adr := ScreenAdr;
       INC( Adr, ( Yaxis * 80 + Xaxis ) * 2 );
       LoadString(  Adr, ADR( ScreenString1 ) , 24 );
       IF CompareStr( ScreenString1, BlankString1 ) = 0 THEN
         IF Xaxis < 53 THEN INC( Xaxis ) END;
         EXIT
       END;
       IF Xaxis = 55 THEN EXIT END;
       INC( Xaxis );
     END;
   END;
END FindEndOfLine;

BEGIN
   GetPSP( Segment );                                                       (* Find Command Line *)
   String         := '               ';
   Destination    := ADR( Str60 );
   Source.SEGMENT := Segment;
   Source.OFFSET  := 80H;
   z := 0;
   MoveBytes( Source, ADR( z ), 1 );
   Source.OFFSET  := 82H;
   BorderColor     := 1 * 256 ;                                             (* Default boarder color is blue *)
   GetScreenAddress( ScreenAdr );
   FindCursor( x, y );
   IF y < 1 THEN y := 1 END;
   DEC( y );
   FindEndOfLine( x, y );
   IF ( x < 50 ) AND ( LineFound ) THEN
     DisplayMessage( x, y, '(c) 1991 RL & Associates' );
   END;
   IF z > 1 THEN
     MoveBytes( Source, Destination, z -1 );                                (* Move Command Line *)
     a := 0;
     IF z > 1 THEN
       FOR a := 0 TO z - 2 DO
         String[ a ] := Str60[ a ];
       END;
       ConvertFromHex( String[ 0 ] , Conv );                                (* Convert First Character in command line to background color *)
       BorderColor     := Conv * 256;
     END;
   END;
   IF ScreenAdr.SEGMENT = 0B800H THEN
     ColorBorder( BorderColor );
   END;
END Border.