IMPLEMENTATION MODULE Printers;
(*
Copyright (c) Delta Software, 1990-1997. All rights reserved.
System:     General
Last Edit:  March 18, 1997 6:39 PM 
Author:     Jonathan March, Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Defines printer types for selection by user.  Each printer type produces
  different graphics output.

  There is a DEFAULT printer which is known only to this module.  This
  printer is selected whenever the PassOptions.printer value is 0 or
  out-of-range.

Revision History:
  December 12, 1990 - mbc.  Created.
  December 15, 1990 - mbc.  Add SetPrinter, CheckPrinterName;
  December 17, 1990 - mbc.  Allow room for DEFAULT printer.
  December 19, 1990 - mbc.  Remove verboten references to PassOptions.
  March 31, 1993 - use enum type consistently. Support new HP printer
    types, for new hi-res graphics.
  March 18, 1997 - add escP ("ESCP")
*)
(* PMI *)
IMPORT PosUtils, StrEdit;

CONST
  MaxPrinters = ORD(MAX(PrinterType));     (* number of printer choices *)
  DefaultPrinter = hp100;
VAR
  printerNames : ARRAY PrinterType OF PrinterName;

PROCEDURE SetPrinter
          (    printerIn : CARDINAL;
           VAR printerOut : CARDINAL 
          ) : BOOLEAN;
  (* given a printer number, checks to see if valid. *)
  (* returns TRUE and sets printer value if valid; *)
  (* otherwise, returns FALSE and sets default printer. *)
  (* The caller is responsible to make sure the printer gets MailBoxed. *)
BEGIN (* procedure SetPrinter *)
  IF printerIn > MaxPrinters THEN
    printerOut := ORD(DefaultPrinter);
    RETURN FALSE;
  END; (* if printerIn *)
  IF printerIn = ORD(DEFAULT) THEN
    printerIn := ORD(DefaultPrinter);
  END; (* if PrinterIn *)
  printerOut := printerIn;
  RETURN TRUE;
END SetPrinter; (* procedure *)


PROCEDURE CheckPrinterName
          (    printerName : ARRAY OF CHAR;      (* in - name of printer *)
           VAR printerNum  : CARDINAL            (* out - printer number *)
          ) : BOOLEAN;     
  (* Validates the input printerName from the screen file: *)
  (*    If a valid name, sets the default printer and returns TRUE *)
  (*    Otherwise, returns FALSE (typical if ESC hit), plus default printer *)
  (*    If you want the default printer, call with printerName=DEFAULT and *)
  (*    ignore the FALSE result. *)
  VAR
    printer : PrinterType;
BEGIN (* procedure CheckPrinterName *)
  FOR printer := MIN(PrinterType) TO MAX(PrinterType) DO
    IF PosUtils.Equal( printerNames[ printer ], printerName ) THEN
      printerNum := ORD(printer);
      RETURN( TRUE );  
    END; (* if PosUtils.Equal *)
  END; (* for printer *)
  (* couldn't find - return FALSE *)
  printerNum := ORD(DefaultPrinter );
  RETURN( FALSE );
END CheckPrinterName; (* procedure *)


PROCEDURE GetPrinterName
          (    printerNum : CARDINAL;           (* in - printer number *)
           VAR printerName : ARRAY OF CHAR      (* out - name of printer *)
          );
  (* returns the name of the current printer given a printer number. *)
  (* the printer number should have been previously checked by calling *)
  (* either SetPrinter or CheckPrinterName *)
BEGIN (* procedure GetPrinterName *)
  StrEdit.AssignStr( printerNames[ VAL(PrinterType, printerNum)],
                     printerName );
END GetPrinterName; (* procedure *)


PROCEDURE GetPrinter
          (    printerNum : CARDINAL;            (* in *)
           VAR printer    : PrinterType          (* out *)
          );
  (* returns the enumeration printer value converted from PassOptions *)
BEGIN (* procedure GetPrinter *)
  printer := VAL(PrinterType, printerNum);
END GetPrinter; (* procedure *)

          
BEGIN (* module Printers *)
  (* note: array elements should match printer type *)
  printerNames[ DEFAULT ] := "DEFAULT";
  printerNames[ hp100 ]   := "HP100";
  printerNames[ hp150 ]   := "HP150";
  printerNames[ hp300 ]   := "HP300";
  printerNames[ epsonFX ] := "EPSONFX";
  printerNames[ toshiba ] := "TOSHIBA";
  printerNames[ escP ] :=   "ESCP";
END Printers. (* implementation module *)
(* CRC = 64340; 97 03 18 18 39 44 *)
