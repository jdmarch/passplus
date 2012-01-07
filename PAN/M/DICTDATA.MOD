IMPLEMENTATION MODULE DictData;
(*
Copyright (c) Delta Software, 1988-2000. All rights reserved.
System:     Data dictionary subsystem
Last Edit:  March 11, 2000 8:58PM
Author:     Jonathan March
Language:   Logitech Modula-2

Description:
  Get and put data to/from the files accessed by the Data Dictionary.

Revision History:
  September 10-11, 1990 - extracted from DbaseDictionary procs:
      FindFIeldsInDict, DBFDataToList,DBFListToData,
      GetSubfileFieldHeadAndData, GetDBFP, GetDBFieldNum, GetFieldPosBySeq.
    New procs: ConvertAndValidateReal/Card.
    Add fieldNums param to FindFieldsInDict.
  September 18, 1990 - correct punctuation in error msg.
  February 18, 1991 - mbc.  Add param to FindFieldsInDict.
  February 20, 1991 - comment on FindFieldsInDict.
  April 7, 1991 - use new shorthands .FLD and .FIL.
  January 7, 1993 - fix bug in FindFieldsInDict when fields in set are not
    consecutive (bug not activated before).
  November 12, 1993 - PDBX now from DBMisc2 not DBMisc.
  March 11, 2000 - blank cardinal defaults to zero (relevant in case of DurAnal
   which is not defined, so is blank, in digi, and then validated in visual scoring.
*)
FROM DbaseDictionary IMPORT DataDictionary, FileSeqNum, FieldSeqNum,
  FileHeader, FieldHeader, FieldNameType, AnyFieldType, LimitType,
  DictDefined, NumberOfFields, NumberOfFiles, ErrorWarn,
  GetFieldHeader, GetFileHeadBySeq, GetFieldHeadBySeq;
FROM NumTypes IMPORT Real8;
IMPORT DBFields, GenLists, ListUtils, M2Strings, PosUtils, StrConv, StrEdit;
IMPORT DBMisc, DBMisc2, Numbers2, StrEdit2;
IMPORT PassError;

PROCEDURE GetDBFP
          (     dict         : DataDictionary;   (* in *)
                fileSeq      : FileSeqNum;       (* in - which file? *)
            VAR db           : DBMisc.PDBF;      (* out - dbase file. *)
            VAR ndx          : DBMisc2.PDBX       (* out - dbase index. *)
          );
  (* Given a file sequence number in the dictionary, *)
  (* return the dbase header pointer to be used in file ops, *)
  (* and the index file header pointer. *)
  VAR
    fileHead : FileHeader;
BEGIN (* procedure GetDBFP *)
  GetFileHeadBySeq( dict, fileSeq, fileHead);
  WITH fileHead DO
    db  := FIL.subFile;
    ndx := FIL.index;
  END; (* with fileHead *)
END GetDBFP; (* procedure *)


PROCEDURE GetFieldPosBySeq
          ( VAR fileHead     : FileHeader;       (* in - search here. *)
                fieldSeq     : CARDINAL;         (* in - field seq in file *)
            VAR pos          : CARDINAL          (* out *)
          );
  (* Given a file and a field seq num, return that field's pos in file. *)
  VAR
    fieldHead : FieldHeader;
BEGIN (* procedure GetFieldPosBySeq *)
  GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
  pos := fieldHead.FLD.fieldPos;
END GetFieldPosBySeq; (* procedure *)


PROCEDURE GetDBFieldNum
          (     dict         : DataDictionary;   (* in *)
                fileSeq      : FileSeqNum;       (* in - which file? *)
                fieldSeq     : FieldSeqNum       (* in - which field? *)
          )                  : CARDINAL;         (* out *)
  (* Return the dbase field number of the specified field. *)
  (* (same result as GetFieldPosBySeq, but different input) *)
  VAR
    fileHead : FileHeader;
    pos      : CARDINAL;
BEGIN (* procedure GetDBFieldNum *)
  GetFileHeadBySeq( dict, fileSeq, fileHead);
  GetFieldPosBySeq( fileHead, fieldSeq, pos);
  RETURN pos;
END GetDBFieldNum; (* procedure *)


PROCEDURE FindFieldsInDict
          (     dict         : DataDictionary;   (* in - search here *)
                fileSeq      : FileSeqNum;       (* in - which file? *)
                fieldNames   : ARRAY OF CHAR; (* space-delimited fieldnames *)
                fieldsToUse  : BITSET;           (* in - use these fields *)
            VAR fieldSeqs    : ARRAY OF FieldSeqNum; (* out *)
            VAR fieldNums    : ARRAY OF CARDINAL     (* out *)
          )                  : BOOLEAN;          (* out - success. *)
  (* Look this file up in the data dictionary. The field names parameter *)
  (* should contain names of all fields, separated by spaces. *)
  (* Only fields whose index (0+) is set in "fieldsToUse", are processed. *)
  (* Check that the specified  fields are all present in the dictionary *)
  (* for this file, and return their sequence numbers, and their field *)
  (* numbers in the actual dbase file; the indices in the output arrays *)
  (* will be the same as the relative positions in "fieldNames", i.e. the *)
  (* same as the bit positions that are set in "fieldsToUse. *)
  (* The number of fieldnames in "fieldNames" must be *)
  (* the same as the number of elements in fieldNums & fieldSeqs. *)
  (* Other elements of output arrays are zeroized. *)
  VAR
    fileHead  : FileHeader;
    fieldHead : FieldHeader;
    fieldIndx : CARDINAL;
    checkName : FieldNameType;
BEGIN (* procedure FindFieldsInDict *)
  GetFileHeadBySeq( dict, fileSeq, fileHead);
  StrEdit.CrunchBlanks( fieldNames);
  fieldIndx := 0;
  WHILE StrEdit2.ExtractToDelimiter( fieldNames, " ", checkName) DO
    IF (fieldIndx > HIGH(fieldSeqs)) OR (fieldIndx > HIGH(fieldNums)) THEN
      HALT;   (* program error; array parameter too small for fieldNames *)
    END;
    IF fieldIndx IN fieldsToUse THEN
      (* if the field is selected by the bitset, process it. *)
      IF NOT GetFieldHeader( fileHead, checkName, fieldHead) THEN
        ErrorWarn( "Damaged dictionary file", "",
          "Dictionary does not contain requested field",
          fileHead.FIL.fileName, checkName);
        RETURN FALSE;
      END; (* if NOT *)
      fieldSeqs[fieldIndx] := fieldHead.FLD.mySeqNum;
      GetFieldPosBySeq( fileHead, fieldHead.FLD.mySeqNum, fieldNums[fieldIndx]);
    ELSE
      fieldSeqs[fieldIndx] := 0;
      fieldNums[fieldIndx] := 0;
    END; (* if fieldIndx *)
    INC( fieldIndx );
  END; (* while StrEdit2.ExtractToDelimiter *)
  RETURN TRUE;
END FindFieldsInDict; (* procedure *)


PROCEDURE DBFDataToList
          ( VAR fileHead     : FileHeader;       (* in - file w/data *)
            VAR list         : GenLists.GenList  (* in^out - destination *)
          );
  (* put all cataloged fields from current record of this file, into a list *)
  (* of strings. If list is not defined, it will be initialized. If it *)
  (* already has data, it will be replaced by the new data. *)
  VAR
    oldLength : CARDINAL;
    nFields   : CARDINAL;
    fieldSeq  : FieldSeqNum;
    string    : AnyFieldType;
    pos       : CARDINAL;
BEGIN (* procedure DBFDataToList *)
  nFields := NumberOfFields( fileHead);
  IF GenLists.Initialized( list) THEN
    oldLength := GenLists.ListLength( list);
    (* if list is too long, truncate it. *)
    IF oldLength > nFields THEN
      GenLists.ListDelete( list, nFields+1, 9999);
    END; (* if oldLength *)
  ELSE
    GenLists.NewList( list);
    oldLength := 0;
  END; (* if GenLists.Initialized *)
  FOR fieldSeq := 1 TO nFields DO
    GetFieldPosBySeq( fileHead, fieldSeq, pos);
    DBMisc.GetRequiredField( fileHead.FIL.subFile, pos, string);
    IF fieldSeq <= oldLength THEN
      GenLists.ListReplace( string, GenLists.StrCode, list, fieldSeq);
    ELSE
      GenLists.ListInsert( string, GenLists.StrCode, list, fieldSeq);
    END; (* if fieldSeq *)
  END; (* for fieldSeq *)
END DBFDataToList; (* procedure *)


PROCEDURE DBFListToData
          (     list         : GenLists.GenList; (* in - source *)
            VAR fileHead     : FileHeader        (* in - file gets data *)
          );
  (* Assuming that the list holds one element for each cataloged field *)
  (* in this database, as a string element, put these data into the current *)
  (* record for this file. Does not actually write the record to the file. *)
  VAR
    nFields   : CARDINAL;
    fieldSeq  : FieldSeqNum;
    string    : AnyFieldType;
    pos       : CARDINAL;
BEGIN (* procedure DBFListToData *)
  nFields := NumberOfFields( fileHead);
  IF nFields # GenLists.ListLength(list) THEN
    HALT;                    (* programming error - list is wrong size. *)
  END; (* if nFields *)
  FOR fieldSeq := 1 TO nFields DO
    GetFieldPosBySeq( fileHead, fieldSeq, pos);
    ListUtils.GetStr( list, fieldSeq, string);
    DBFields.Replace( fileHead.FIL.subFile^, pos, string);
  END; (* for fieldSeq *)
END DBFListToData; (* procedure *)


PROCEDURE GetSubfileFieldHeadAndData
          (     dict         : DataDictionary;   (* in *)
                fileSeq      : FileSeqNum;       (* in - which file? *)
                fieldSeq     : FieldSeqNum;      (* in - which field? *)
            VAR fieldHead    : FieldHeader;      (* out - header for field *)
            VAR string       : ARRAY OF CHAR     (* out - field contents *)
          );
  (* Gets a field from the record currently in the subfile's buffer. *)
  (* Also gets its header. *)
  VAR
    fileHead  : FileHeader;
BEGIN (* procedure GetSubfileFieldHeadAndData *)
  IF NOT DictDefined(dict)   THEN
    HALT;
  END; (* if NOT *)
  GetFileHeadBySeq( dict, fileSeq, fileHead);
  GetFieldHeadBySeq( fileHead, fieldSeq, fieldHead);
  DBMisc.GetRequiredField( fileHead.FIL.subFile, fieldHead.FLD.fieldPos,string);
END GetSubfileFieldHeadAndData; (* procedure *)


PROCEDURE RangeErrorMsg
          ( VAR fieldHead    : FieldHeader;      (* in - field def info *)
            VAR fieldLocMsg  : ARRAY OF CHAR;    (* in - help user find it. *)
            VAR lowString    : ARRAY OF CHAR;    (* in - lowest allowed num *)
            VAR highString   : ARRAY OF CHAR     (* in - highest allowed num *)
          );
  (* local procedure for now. *)
  (* Error message is of the form: *)
  CONST
                  (* fieldname *)
    OutOfRange1 = " is too big or too small or corrupted, ";
                  (* fieldLocMsg *)
    OutOfRange2 = ". It should be between ";
                  (* lowString *)
    OutOfRange3 = " and ";
                  (* highString *)
  VAR
    msg1 : ARRAY [0..120] OF CHAR;          (* up to OutOfRange2. *)
BEGIN (* procedure RangeErrorMsg *)
  M2Strings.Concat( fieldHead.FLD.fieldDesc, OutOfRange1, msg1);
  StrEdit.Append( msg1, fieldLocMsg);
  StrEdit.Append( msg1, OutOfRange2);
  PassError.MessageBox4( msg1, lowString, OutOfRange3, highString);
END RangeErrorMsg; (* procedure *)


PROCEDURE ConvertAndValidateReal
          ( VAR stringIn     : ARRAY OF CHAR;    (* in - data for field *)
            VAR fieldHead    : FieldHeader;      (* in - field def info. *)
                fieldLocMsg  : ARRAY OF CHAR;    (* in - help user find it. *)
            VAR result       : Real8             (* out - field contents.   *)
          )                  : BOOLEAN;          (* out - field in range.   *)
  (* Given a string which came from a field defined in a DataDictionary,
    converts the string to a real, and checks that it is in range.
    Displays error message, and returns false if can't convert or not in range.
    fieldLocMsg should be "in chan xx", or "in group record", etc.
    so that together with the long field name, the user can locate the field
    from the error message.
  *)
  VAR
    lowString, highString  : AnyFieldType;
    lowLimit, highLimit : LimitType;

  PROCEDURE FloatLimit( VAR limit : LimitType);   (* in/out *)
    (* Note: only use on a local copy of the limit, since it changes type! *)
  BEGIN (* procedure FloatLimit *)
    limit.realLimit := Numbers2.FloatLongInt( limit.intLimit);
  END FloatLimit; (* procedure *)

  PROCEDURE MakeRealLimitIntoString
            (     limit      : LimitType;
              VAR string     : ARRAY OF CHAR);
  BEGIN (* procedure MakeRealLimitIntoString *)
    StrConv.RealToStr( limit.realLimit,
                       fieldHead.FLD.fieldDec, fieldHead.FLD.width, string);
  END MakeRealLimitIntoString; (* procedure *)


BEGIN (* procedure ConvertAndValidateReal *)
  result := 0.0;                       (* default for blank field *)
  lowLimit := fieldHead.FLD.lowLimit;
  highLimit := fieldHead.FLD.highLimit;
  IF fieldHead.FLD.fieldDec = 0 THEN
    FloatLimit( lowLimit);
    FloatLimit( highLimit);
  END; (* if fieldHead.width *)

  IF (   PosUtils.IsBlank( stringIn)
      OR StrConv.StrToReal( stringIn, 0, result))
    AND (result >= lowLimit.realLimit) AND (result <= highLimit.realLimit)
  THEN
    RETURN TRUE;
  ELSE
    MakeRealLimitIntoString( lowLimit, lowString);
    MakeRealLimitIntoString( highLimit, highString);
    RangeErrorMsg( fieldHead, fieldLocMsg, lowString, highString);
    RETURN FALSE;
  END; (* if PosUtils.IsBlank *)
END ConvertAndValidateReal; (* procedure *)


PROCEDURE ConvertAndValidateCard
          ( VAR stringIn     : ARRAY OF CHAR;    (* in - data for field *)
            VAR fieldHead    : FieldHeader;      (* in - field def info. *)
                fieldLocMsg  : ARRAY OF CHAR;    (* in - help user find it. *)
            VAR result       : CARDINAL          (* out - field contents.   *)
          )                  : BOOLEAN;          (* out - field in range.   *)
  (* Given a string which came from a field defined in a DataDictionary,
    converts the string to a cardinal, and checks that it is in range.
    Displays error message, and returns false if can't convert or not in range.
    fieldLocMsg should be "in chan xx.", or "in group record.", etc.
    so that together with the long field name, the user can locate the field
    from the error message.
  *)
  VAR
    lowString, highString  : AnyFieldType;
    lowCardLim, highCardLim : CARDINAL;

  PROCEDURE GetCardLimit( limit : LimitType) : CARDINAL;
    (* be sure that the limit is in cardinal range. *)
  BEGIN (* procedure GetCardLimit *)
    IF limit.intLimit < 0L THEN
      RETURN 0;
    END; (* if limit.intLimit *)
    IF limit.intLimit > VAL( LONGINT, MAX(CARDINAL)) THEN
      RETURN MAX(CARDINAL);
    END; (* if limit.intLimit *)
    RETURN VAL( CARDINAL, limit.intLimit);
  END GetCardLimit; (* procedure *)

BEGIN (* procedure ConvertAndValidateCard *)
  result := 0;                (* default for blank field *)
  IF fieldHead.FLD.fieldDec # 0 THEN
    HALT;                (* fieldtype should have been checked already *)
  END; (* if fieldHead.fieldDec *)
  lowCardLim  := GetCardLimit( fieldHead.FLD.lowLimit);
  highCardLim := GetCardLimit( fieldHead.FLD.highLimit);
  IF (PosUtils.IsBlank(stringIn) OR StrConv.StrToCardinal( stringIn, 0, result))
      AND ( result >= lowCardLim) AND ( result <= highCardLim)
  THEN
    RETURN TRUE;
  ELSE
    StrConv.CardinalToStr( lowCardLim,  5, lowString);
    StrConv.CardinalToStr( highCardLim, 5, highString);
    RangeErrorMsg( fieldHead, fieldLocMsg, lowString, highString);
    RETURN FALSE;
  END; (* if StrConv.StrToCardinal *)
END ConvertAndValidateCard; (* procedure *)

END DictData. (* implementation module *)
(* CRC = 36926;100 03 11 22 02 06 *)
