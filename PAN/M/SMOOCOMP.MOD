IMPLEMENTATION MODULE SmooComParam;
(*
System:     Smooth
Last Edit:  January 17, 1991 8:02 PM 
Author:     Mike Carter
Language:   Logitech Modula-2/86 Version 3

Description: 
  Interface module to support parameter use from within Smooth command files.
  Calls are passed on to procs. from other modules.

Revision History:
  July 23, 1990 - mbc.  Created.
  January 16, 1991 - mbc.  Handle case of blank but otherwise defined
    parameter.
  **** NOTE: Label field in identlist is being abused here for expediency.
*)
(* Pass *)
FROM SmooIdent IMPORT PutLabel, GetLabel, NewSmoothIdent, ParamIDCode;


PROCEDURE PutParam
          (    paramName     : ARRAY OF CHAR;    (* name of parameter *)
               paramValue    : ARRAY OF CHAR     (* value to store *)
          ) : BOOLEAN;
  (* Looks up the paramName and replaces existing value with paramValue. *)
  (* Returns TRUE if the operation was successful. *)
BEGIN (* procedure PutParam *)
  RETURN( PutLabel( paramName, paramValue ));
END PutParam; (* procedure *)


PROCEDURE GetParam
          (    paramName     : ARRAY OF CHAR;    (* name of parameter *)
           VAR paramValue    : ARRAY OF CHAR     (* value retrieved *)
          ) : BOOLEAN;
  (* Looks up the paramName and obtains existing value. *)
  (* Returns TRUE if the operation was successful. *)
  (* If parameter was not defined (or blank), return NULL for paramValue *)
BEGIN (* procedure GetParam *)
  IF GetLabel( paramName, paramValue ) THEN
    RETURN( TRUE );
  ELSE
    paramValue[0] := 0c;     (* cheap way to set param to NULL *)
    RETURN( FALSE );
  END; (* if GetLabel *)
END GetParam; (* procedure *)


PROCEDURE NewSmoothParam( paramName : ARRAY OF CHAR ) : BOOLEAN; 
  (* Create a smooth command file parameter with the given paramName. *)
  (* Makes things easier for higher levels. *)
BEGIN (* procedure NewSmoothParam *)
  RETURN( NewSmoothIdent( paramName, ParamIDCode, "", NullErase ));
END NewSmoothParam; (* procedure *)


PROCEDURE NullErase( dummyName : ARRAY OF CHAR );
  (* do-nothing proc to satisfy requirements of NewSmoothIdent. *)
BEGIN (* procedure NullErase *)
END NullErase; (* procedure *)


BEGIN  (* module SmooComParam *)
END SmooComParam. (* implementation module *)

(* CRC = 55228; 91 01 17 20 02 04 *)
