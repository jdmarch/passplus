IMPLEMENTATION MODULE RecKeySets;
(*
System:     Modbase extension
Last Edit:  January 26, 1990 2:47 PM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description: 
  Maintain an ordered set of record keys.

Revision History:
  June 17, 1988 - extract from DbaseDict (GenList implementation.)
  July 6, 1988 - avoid memory leaks by disposing of old RecKey when make New.
  July 8, 1988 - cancel 7/6 change: causes pointer errors.
    *** later, perhaps implement as an array of pointers to strings - faster;
  January 17, 1990 - mbc.  Add RecKeyInitialized.
*)
FROM GenLists  IMPORT
  GenList, NewList, DisposeList, ListInsert, StrCode, Initialized;
FROM ListUtils IMPORT GetStr;

TYPE
  RecKeySet = GenList;


PROCEDURE NewRecKeySet
          ( VAR key          : RecKeySet;                  (* out *)
                numOfKeys    : CARDINAL                    (* in *)
          );
  (* set up a record key, but do not put the key values in yet. *)
  (* eventually, numOfKeys could be used for dynamic allocation *)
BEGIN (* procedure NewRecKeySet *)
  NewList( key);
END NewRecKeySet; (* procedure *)


PROCEDURE RecKeyInitialized( VAR key : RecKeySet ) : BOOLEAN;
  (* returns TRUE if the key set has been initialized *)
  (* makes this function available to higher-level routines *)
BEGIN (* procedure RecKeyInitialized *)
  RETURN( Initialized( key ));
END RecKeyInitialized; (* procedure *)


PROCEDURE DisposeRecKeySet( VAR key : RecKeySet);
  (* dispose of the storage associated with the record key. *)
BEGIN (* procedure DisposeRecKeySet *)
  IF Initialized( key) THEN
    DisposeList( key);
  END; (* if Initialized *)
END DisposeRecKeySet; (* procedure *)

PROCEDURE AddToRecKeySet
          (     key          : RecKeySet;          (* in^out *)
                keySeq       : KeySeqRange;      (* in *)
                keyVal       : ARRAY OF CHAR     (* in *)
          );
  (* continue constructing the specified key by adding the specified key *)
  (* value at the specified position. Must be called in order of keySeq. *)
BEGIN (* procedure AddToRecKeySet *)
  ListInsert( keyVal, StrCode, key, keySeq);
END AddToRecKeySet; (* procedure *)


PROCEDURE GetFromRecKeySet
          (     key          : RecKeySet;          (* in *)
                keySeq       : KeySeqRange;      (* in *)
            VAR keyVal       : ARRAY OF CHAR     (* out *)
          );
  (* get the key value which is in the specified position. *)
  
BEGIN (* procedure GetFromRecKeySet *)
  GetStr( key, keySeq, keyVal);
END GetFromRecKeySet; (* procedure *)

BEGIN  (* module RecKeySets *)
END RecKeySets. (* implementation module *)

(* CRC = 57143; 90 01 26 14 46 54 *)
