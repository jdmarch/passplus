IMPLEMENTATION MODULE XMSFrame;
(*
Copyright (c) Delta Software, 2007. All rights reserved.
System:     PASS PLUS
Last Edit:  September 7, 2007
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Page frame for accessing data stored in XMS.

Revision History:
  August 22, 2007 - new
  September 7, 2007 - new proc AddressOfFrame.
 *)
IMPORT SYSTEM;
IMPORT PassError;

CONST
  SEGDIV = 16; (* segment granularity in bytes *)

PROCEDURE AssertFramesContiguous(frame1, frame2 : SYSTEM.ADDRESS);

BEGIN
  IF (frame2.SEGMENT + frame2.OFFSET DIV SEGDIV #
       frame1.SEGMENT + frame1.OFFSET DIV SEGDIV + 800H) OR
     (frame1.OFFSET MOD SEGDIV # frame2.OFFSET MOD SEGDIV)
  THEN
    PassError.FatalError1("XMSFrame");
  END;
END AssertFramesContiguous;

PROCEDURE AddressOfFrame(frame1 : SYSTEM.ADDRESS) : SYSTEM.ADDRESS;
  (* with segment adjusted so offset is zero *)
  VAR
    retval : SYSTEM.ADDRESS;
BEGIN
  retval.OFFSET := 0;
  retval.SEGMENT := frame1.SEGMENT + (frame1.OFFSET + SEGDIV -1) DIV SEGDIV;
  RETURN retval;
END AddressOfFrame;

END XMSFrame.
(* CRC = 49373;107 09 07 16 51 16 *)
