IMPLEMENTATION MODULE MailBox;
(*
System:     Repertoire extension
Last Edit:  October 31, 1990 7:18 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Provides a method for named messages to be passed within a program,
  or, depending on the implementation, between programs.

  In particular, can be used by a module which is not always present
  in memory to keep data for itself available between invocations.
  The data may be stored on the program heap, EMS, or disk, depending
  on the implementation.

  A message has a name (a character string of any length), which is
  used to identify it uniquely. Typically, this would be the name of the
  calling module, possibly with a qualifying suffix. The name must be
  known to both the sender and receiver of the message.

  The contents of a message is a GenList. Each element of the GenList
  can be a string, a record (block of data) or another GenList.

  The element generally should not include a pointer to other data.
  If it does, the pointer will just be treated as a constant, and the
  other data will not be saved or retrieved by this module.

  There are also simple named boolean messages called Switches; a
  Switch is either on or off, and can be set or tested. A switch and
  a message may not have the same name.

  Implementation restriction: 20 char maximum mailbox name.

Revision History:
  August 26, 1990 - Initial version for fixed DOS memory only.
  August 26-8, 1990 - Upgrade to use GenList instead, for greater flexibility.
  August 29, 1990 - add Switch routines. Remove TermProc. Caller must close.
  September 18, 1990 - to conserve mem, change how Put and Get handle lists:
    now make clients copy list if needed, rather than doing it for them.
  October 31, 1990 - work around oddity in NdxFiles module that will not
    put a record with fewer elements than was there before. In MessageToFile.
*)
FROM SYSTEM IMPORT SIZE, BYTE;
IMPORT GenLists, M2Strings, NdxBones, NdxFiles, NdxTypes;
IMPORT ErrorNames;

VAR
  MailFile      : NdxTypes.NdxFileType;
  FileOpen      : BOOLEAN;   (* whether the mailbox file is open. *)
  NameSpecified : BOOLEAN;   (* whether a Lookup has occurred (found or not) *)
  MailNameNow   : NdxTypes.RecNameStr; (* last name passed to Lookup. *)
                                       (* Only valid if NameSpecified. *)


PROCEDURE Open( filename : ARRAY OF CHAR);
  (* Open the Mailbox file, or create it if it does not exist. *)
BEGIN (* procedure Open *)
  IF FileOpen THEN
    Close;
  END; (* if FileOpen *)
  IF NOT NdxBones.OpenNdxFile( MailFile, filename) THEN
    NdxFiles.CreateNdxFile( MailFile, filename, '');
  END; (* if NOT *)
  NdxFiles.SafetyOn( MailFile);
  FileOpen := TRUE;
END Open; (* procedure *)


PROCEDURE Close;
  (* Close the Mailbox file if it is open *)
BEGIN (* procedure Close *)
  IF FileOpen THEN
    NdxFiles.CloseNdxFile( MailFile);
    FileOpen := FALSE;
    NameSpecified := FALSE;
  END; (* if FileOpen *)
END Close; (* procedure *)


PROCEDURE IsOpen() : BOOLEAN;
  (* Say whether Mailbox file is now open *)
BEGIN (* procedure IsOpen *)
  RETURN FileOpen;
END IsOpen; (* procedure *)


PROCEDURE MessageToFile
          (     name         : ARRAY OF CHAR;    (* name of record *)
                type         : CARDINAL;         (* type code of data *)
                data         : ARRAY OF BYTE     (* data to be saved *)
          );
  (* Local procedure; writes a named record to the mail file *)
  (* Higher level routines are responsible to check that file is open. *)

  PROCEDURE PutRecordInMailFile() : BOOLEAN;
  BEGIN (* procedure PutRecordInMailFile *)
    RETURN NdxFiles.PutField( MailFile, name, "RECORD", type, data);
  END PutRecordInMailFile; (* procedure *)

BEGIN (* procedure MessageToFile *)
  (* Note: if PutField is given a list, it will absorb it; the list will *)
  (* no longer be available to the caller. *)
  IF name[0] = 0C THEN
    HALT;                    (* record name error by calling module. *)
  END; (* if name *)
  IF NOT PutRecordInMailFile() THEN
    (* Because the name is not length 0, and the fieldname is 'RECORD', *)
    (* an error return only happens (and lord knows why) when the existing *)
    (* list of this name has more elements than the list being written *)
    (* now, plus one! Makes no sense at all, but we have to delete *)
    (* the old record first to avoid this NdxFiles error. *)
    IF NOT NdxFiles.DeleteRecord( MailFile, name) THEN
      HALT;                  (* shouldn't be able to happen? *)
    END; (* if NOT *)
    IF NOT PutRecordInMailFile() THEN
      HALT;                  (* we should have just bypassed this error! *)
    END; (* if NOT *)
  END; (* if NOT *)
  IF NOT NdxFiles.WriteRecord( MailFile, name) THEN
    ErrorNames.WarningName( "RecDam"); (* damaged record in Ndx file? *)
    HALT;
  END; (* if NOT *)
END MessageToFile; (* procedure *)


PROCEDURE SwitchIsOn( name : ARRAY OF CHAR) : BOOLEAN;
  (* Test the switch to see if it is on (TRUE) or off (FALSE). *)
  (* Note: also used locally, in proc Lookup. *)
BEGIN (* procedure SwitchIsOn *)
  IF NOT FileOpen THEN
    HALT;
  END; (* if NOT *)
  RETURN NdxFiles.RecordExists( MailFile, name);
END SwitchIsOn; (* procedure *)



PROCEDURE TurnSwitch( name : ARRAY OF CHAR; turnOn : BOOLEAN);
  (* Turn on (TRUE) or off (FALSE) the named switch. *)
  (* Note: a switch which has never been set is off by definition. *)
  VAR
    dumbool : BOOLEAN;
BEGIN (* procedure TurnSwitch *)
  IF SwitchIsOn(name) # turnOn THEN
    (* we need to toggle the switch; which way? *)
    IF turnOn THEN
      MessageToFile( name, 0, 0C);
    ELSE
      dumbool := NdxFiles.DeleteRecord( MailFile, name);
    END; (* if turnOn *)
  END; (* if switchNow *)
END TurnSwitch; (* procedure *)



PROCEDURE Lookup( name : ARRAY OF CHAR) : BOOLEAN;
  (* See if there is a message with this name (even an empty msg.) *)
  (* All the other procedures which follow will assume the same name as *)
  (* in the last lookup. Procedure Release must be called before Lookup *)
  (* can be called again. *)
BEGIN (* procedure Lookup *)
  IF NameSpecified THEN
    HALT;                    (* programming error. *)
  END; (* if NameSpecified *)
  M2Strings.Assign( name, MailNameNow);
  NameSpecified := TRUE;
  RETURN SwitchIsOn( name);
END Lookup; (* procedure *)


PROCEDURE Put( msg : GenLists.GenList);
  (* Put (send/save) the message under the name of the last Lookup. *)
  (* If there is already such a message, it will be replaced. *)
  (* NOTE: The sender's copy of the message list will be absorbed, and *)
  (* must not be referenced again by the calling module (not even Dispose.) *)
  (* If you will need this list again, you must CopyList before Put. *)
BEGIN (* procedure Put *)
  IF NOT NameSpecified THEN
    HALT;                    (* programming error *)
  END; (* if NOT *)
  MessageToFile( MailNameNow, GenLists.ListCode, msg);
END Put; (* procedure *)


PROCEDURE Get( VAR msg : GenLists.GenList);
  (* Get the message whose name was last looked up. Should be done following *)
  (* a call to lookup. Program fails if there is no message of that name. *)
  (* The message will still be available for later Gets. *)
  (* The output message list may be read or copied by the calling module *)
  (* until Release is called, after which the data may not be valid. *)
  (* NOTE: this output list may not be modified or Disposed. Disposal will *)
  (* be handled by Mailbox. If you want to modify the list or keep it *)
  (* for longer, you must CopyList after Get. *)
  VAR
    dumType : CARDINAL;
BEGIN (* procedure Get *)
  IF NOT NameSpecified THEN
    HALT;                    (* programming error *)
  END; (* if NOT *)
  IF NOT NdxFiles.GetField( MailFile, MailNameNow, "RECORD", dumType, msg)
  THEN 
    HALT                     (* programming error; record does not exist. *)
  END; (* if NOT *)
END Get; (* procedure *)


PROCEDURE Delete;
  (* Dispose of the message that was last looked up. *)
  (* (Next time you look up that message, it will not be there.) *)
  VAR
    dumbool : BOOLEAN;
BEGIN (* procedure Delete *)
  IF NOT NameSpecified THEN
    HALT;                    (* programming error *)
  END; (* if NOT *)
  dumbool := NdxFiles.DeleteRecord( MailFile, MailNameNow);
END Delete; (* procedure *)


PROCEDURE Release;
  (* Indicate that all desired actions have now been performed with *)
  (* the message whose name was last looked up. Release must be called *)
  (* before another name can be looked up. This protects the module *)
  (* against concurrent programming in which two clients are both  *)
  (* using the MailBox at once, and getting their messages confused. *)
BEGIN (* procedure Release *)
  NameSpecified := FALSE;
END Release; (* procedure *)
  

BEGIN  (* module MailBox *)
  FileOpen := FALSE;
  NameSpecified := FALSE;
END MailBox. (* implementation module *)
(* CRC = 25274; 90 10 31 19 18 28 *)

