IMPLEMENTATION MODULE DbaseDi2;
(*
System:     General-purpose - Modbase extension.
Last Edit:  April 9, 1991 10:29 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Contains setup routine for DbaseDictionary; similar to DbaseDi1,
  but for use when the dictionary structure has previously been read
  into the mailbox and need only be retrieved from there.

  This module should be imported into the main module of an overlay.
  Thus, when the overlay is initialized, this module will be also.
  At that time, it causes the procedure variable(s) in DbaseDi0 to be
  initialized to appropriate procedure(s).

  This must happen (i.e. this overlay must be loaded) before
  DbaseDictionary.OpenDictionary is called.

Revision History:
  April 8, 1991 - new
  April 9, 1991 - no error message when fail to open dict (caller's job)
*)
IMPORT DbaseDi0, DbaseDictionary, DictMail, PassError;
PROCEDURE OpenDictionary
          ( VAR dictHeadP    : DbaseDi0.DictionaryHeaderPtr;
                filename     : ARRAY OF CHAR;
                missAction   : DbaseDictionary.MissingAction;
                keyAuthLevel : DbaseDictionary.AuthorizeLevel;
                dbfEnviron   : ARRAY OF CHAR;
                subDict      : ARRAY OF CHAR
          )                  : BOOLEAN;
  (* Opens dictionary when it has previously been read into the *)
  (* mailbox. Most of the parameters are only for compatibility with *)
  (* DbaseDi1, but are not actually used. *)
  VAR
    dict : DbaseDictionary.DataDictionary;
BEGIN (* procedure OpenDictionary *)
  IF NOT DictMail.RestoreDict( dict, filename, dbfEnviron, subDict) THEN
    RETURN FALSE;
  END; (* if NOT *)
  dictHeadP := DbaseDi0.FromDictType( dict);
  RETURN TRUE;
END OpenDictionary; (* procedure *)

BEGIN  (* module DbaseDi2 *)
  DbaseDi0.OpenDictionaryProcVar := OpenDictionary;
END DbaseDi2. (* implementation module *)
(* CRC = 44035; 91 04 09 10 29 48 *)
