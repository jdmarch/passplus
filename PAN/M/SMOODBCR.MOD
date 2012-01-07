IMPLEMENTATION MODULE SmooDBCreate;
(*
Copyright (c) Delta Software, 1995-1996. All rights reserved.
System:     PASS PLUS
Last Edit:  March 25, 1996 6:08 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Create DBF database file
  **** Non re-entrant global data; could use handle to make re-entrant.

Revision History:
  March 3, 1996 - new.
  March 15, 1996 - fix comment.
  March 19, 1996 - dispose of field list after Create, and add proc Cancel.
    Don't allow creation of pre-existing file.
  March 25, 1996 - require writeEnable to create.
*)
IMPORT FileIO;
IMPORT DBCreat2, DBMisc, PassError;
IMPORT SmooFileDefs, SmooVariables;

VAR
  fieldList : DBCreat2.FieldList;
  fileID2   : SmooFileDefs.FileDef;

PROCEDURE BadFieldCount() : BOOLEAN;
BEGIN
  PassError.MessageBox1( "None or too many database fields specified");
  RETURN FALSE;
END BadFieldCount;


PROCEDURE InitCreate( fileID : SmooFileDefs.FileDef; maxFields : CARDINAL
                    ) : BOOLEAN;
  (* Given a smooth file ID already defined (but no file opened), initialize 
    the field list for the dbf. That field list must eventually be disposed
    of by one of the following: 
     - failed call to AddField.
     - call to Create (which always returns with field list disposed).
     - call to Cancel.
  *)
  CONST
    Erms1 = "Can't create a database file which ";
  VAR
    fileInfo : SmooFileDefs.FileDefInfo;
BEGIN
  SmooFileDefs.GetFileDefInfo( fileID, fileInfo);
  IF fileInfo.type # "D" THEN
    PassError.MessageBox2( Erms1, "is not a .DBF database file");
    RETURN FALSE;
  END;
  IF NOT fileInfo.writeable THEN
    PassError.MessageBox2( Erms1, " was not defined with WRITE permission");
    RETURN FALSE;
  END;
  IF FileIO.FileExists( fileInfo.filename) THEN
    PassError.MessageBox2( Erms1, "already exists");
    RETURN FALSE;
  END;

  fileID2 := fileID;
  RETURN 
    DBCreat2.InitFieldList( fieldList, maxFields) OR
    BadFieldCount();
END InitCreate;


PROCEDURE Cancel;
  (* Dispose of the field list created in InitCreate. Call if client is not
    going to call Create after all.
    An extra call to Cancel is ok; it checks against redundant disposal.
  *)
BEGIN
  DBCreat2.RemoveFieldList( fieldList);
END Cancel;


PROCEDURE AddField
          ( varID            : SmooVariables.Variable;
            width, decimals  : CARDINAL
          )                  : BOOLEAN;
  (* Add a field to the field list. Name and type are taken from variable. 
    Disposes of field list before returning false.
  *)
  VAR
    varInfo : SmooVariables.VariableInfo;
    fieldType : CHAR;

  PROCEDURE FieldErr( str : ARRAY OF CHAR) : BOOLEAN;
  BEGIN
  END FieldErr;

BEGIN
  SmooVariables.GetVariableInfo( varID, varInfo);
  CASE varInfo.kind OF
      SmooVariables.NumberField:
        fieldType := "N";
    | SmooVariables.CharField:
        fieldType := "C";
    ELSE
        PassError.MessageBox2( varInfo.name, " is not a field identifier");
        RETURN FALSE;
  END;
  IF NOT DBCreat2.AddField( fieldList, varInfo.FieldName, fieldType, 
                            width, decimals)
  THEN
    PassError.MessageBox2( varInfo.name, " has an invalid specification");
    RETURN FALSE;
  END;
  RETURN TRUE;
END AddField;


PROCEDURE Create() : BOOLEAN;
    (* Given the file ID and field list already specified, create the 
      db file with zero records. Always disposes of field list.
      **** Create() closes the new dbf. Is this what we want?
    *)
  VAR
    fileInfo : SmooFileDefs.FileDefInfo;
    dbp : DBMisc.PDBF;
BEGIN
  SmooFileDefs.GetFileDefInfo( fileID2, fileInfo);
  IF NOT DBCreat2.CreateFile( fileInfo.filename, fieldList, dbp) THEN
    RETURN BadFieldCount();
  END;
  Cancel;
  DBMisc.DisposeDBFile( dbp);
  RETURN TRUE;
END Create;

BEGIN
  fileID2 := SmooFileDefs.NoFileDef;
END SmooDBCreate.
(* CRC = 54833; 96 03 25 06 08 18 *)
