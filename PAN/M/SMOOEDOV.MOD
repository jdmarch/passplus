MODULE SmooEdOverlay;
(*
Copyright (c) Delta Software, 1990-1995. All rights reserved.
System:     Smooth
Last Edit:  April 7, 1995 7:32 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Installs Editor as the VEditor, for use by SmooEditor.

Revision History:
  March 11, 1990 - new.
  November 28, 1990 - mbc.  Copy TheEditor assignment to Smooth2.mod.
  April 7, 1995 - assignment of Editor to VEditor is unnecessary;
    this is done in Editor.MOD
*)
IMPORT Editor;

END SmooEdOverlay. (* module *)
(* CRC = 27251; 95 04 07 07 32 52 *)
