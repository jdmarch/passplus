IMPLEMENTATION MODULE SmooLabel;
(*
Copyright (c) Delta Software, 1987-1997. All rights reserved.
System:     Smooth - time series smoother
Last Edit:  September 17, 1997 9:14 AM 
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 2

Description:
  Compose a string containing label information for one graph.

Revision History:
  April 2, 1987 - fragments from old SmooDisp
  May 19, 1987 - first full draft
  May 27, 1987 - upper/lower case of HELD SCAT RESID were reversed.
  May 31, 1987 - include filename, more spaces, leave out dummy graph name.
  June 10, 1987 - add LabelFormat, format parameter.
  June 13, 1987 - full length label, to blank preceding contents.
    leave out night # - appears to be useless now.
  December 20, 1988 - add peak-trough criterion to label.
  March 16, 1990 - Use new file label if available. Otherwise, if subj #
    or condition are missing, keep filename in clean format.
  March 20, 1990 - fix spacing on file label. Add var label
  May 17, 1991 - permit same var to have different labels in different
    files. Label name for such a label is "VARID(FILEID)".
  May 26, 1991 - user UserLabelType; increase allowed length of these labels.
    Though note that if all are max length, they won't fit at all.
  June 4, 1991 - if user file label, omit filename. If use filename, omit path.
    If no transform, omit label.
  August 20, 1991 - fileInfo no longer has explicit Subj, Cond, Night.
  December 1, 1992 - use new PosUtils.EqualVal when needed.
  March 23, 1994 - add "Omit:varname" to labels when appropriate.
  March 24, 1994 - change format of qualified labels from VAR(FILE)
    to VAR.FILE, using new constants SmooQualify.QualLeft, QualRight.
    Permit omission label, named VARID(OMIT), and mark label VARID(MARK).
  January 22, 1995 - in MakeOrUseMissingLabel, check new bool traceInfo.useMiss.
  March 20, 1996 - fileInfo.label no longer exists.
  May 2-3, 1996 - Support label for an entire graph (panel); if found,
    don't compose label for individual trace. Adapt to small change
    in SmooQualify. Now support "ONLY" as well as "OMIT".
  September 17. 1997 - support *(omit), *(only), *(mark) default labels,
    also v.f(only), etc.

  **** Quite a bit of repeated code developing here, needs consolidation.
*)
(* Repertoire modules *)
IMPORT Drectory, PosUtils, StrEdit, StrConv, M2Strings;

(* JDM *)
IMPORT StrEdit2;

(* Smooth modules *)
IMPORT SmooIdent, SmooPeaks, SmooTransforms, SmooVariables, SmooGraphs,
  SmooFileDefs, SmooQualify;

CONST
  DefaultVariableString = "*"; (* for use in label *(only) etc.. *)

TYPE UserLabelType = ARRAY [0..40] OF CHAR;     (* from SmooIdent.MOD *)


PROCEDURE ComposeLabel
          ( VAR label        : ARRAY OF CHAR;     (* out *)
                format       : LabelFormatType;   (* in *)
                graf         : SmooGraphs.Graph;  (* in *)
                traceNum     : CARDINAL;          (* in *)
                held         : BOOLEAN;           (* in *)
                scattered    : BOOLEAN;           (* in *)
                residuals    : BOOLEAN            (* in *)
          );
  (* compose a string containing label info for the graph. *)
  (* Full format:
       filename.ext  S:nnnn  C:c  V:var  T:trans  hold scat resid P:nnn
     Clean format:
       Subj:nnn  Cond:c  Var:xxx  Transform:xxx Residuals Peak: nnn
  *)
  VAR
    traceInfo : SmooGraphs.TraceInfo;
    varInfo   : SmooVariables.VariableInfo;
    fileInfo  : SmooFileDefs.FileDefInfo;
    tranInfo  : SmooTransforms.TransformInfo;
    peakString : ARRAY [0..20] OF CHAR;
    peaksMarked : BOOLEAN;
    peakSize  : REAL;
    grafName  : SmooIdent.IdentType;

  PROCEDURE AppendString( inString : ARRAY OF CHAR);
    (* append string to label *)
  BEGIN
    StrEdit.Append( label, inString);
  END AppendString;

  PROCEDURE GetAndAppend( labelName : ARRAY OF CHAR ) : BOOLEAN;
    VAR
      userLabel : UserLabelType;
  BEGIN
    IF SmooIdent.GetLabel( labelName, userLabel) THEN
      AppendString( userLabel);
      RETURN TRUE;
    END;
    RETURN FALSE;
  END GetAndAppend;

  PROCEDURE MakeOrUseFileLabel;
    (* if there is a file label, use it *)
    VAR
      userLabel : UserLabelType;
      dumDrive : CHAR;
      dumPath  : UserLabelType;
  BEGIN
    IF NOT GetAndAppend( fileInfo.name) THEN
      (* parse simple filename out from path info. *)
      Drectory.GetDrivePathAndName( fileInfo.filename, dumDrive, dumPath,
        userLabel);
      AppendString( userLabel);
    END;
  END MakeOrUseFileLabel;


  PROCEDURE MakeOrUseVarLabel( varSpacing, varLeader : ARRAY OF CHAR);
    VAR
      qualifiedName : UserLabelType;
  BEGIN
    AppendString( varSpacing );
    StrEdit2.Concat4( varInfo.name,  SmooQualify.FileDelim,
                      fileInfo.name, "", qualifiedName);
    IF NOT ( GetAndAppend( qualifiedName) OR
             GetAndAppend( varInfo.name))
    THEN
      AppendString( varLeader);
      AppendString( varInfo.name);
    END;
  END MakeOrUseVarLabel;


  PROCEDURE MakeOrUseTranLabel( tranSpacing, tranLeader : ARRAY OF CHAR);
    VAR
      userLabel : UserLabelType;
  BEGIN
    IF SmooIdent.GetLabel( tranInfo.name, userLabel) THEN
      AppendString( tranSpacing );
      AppendString( userLabel);
    ELSIF NOT PosUtils.EqualVal( tranInfo.name, "none") THEN
      AppendString( tranSpacing );
      AppendString( tranLeader); AppendString( tranInfo.name);
    END;
  END MakeOrUseTranLabel;


  PROCEDURE QualVarLabel( exactVar : SmooQualify.ExactVariable;
                          qualifier : ARRAY OF CHAR;
                          VAR spacing, leader : ARRAY OF CHAR);
    VAR
      varInfo : SmooVariables.VariableInfo;
      fileInfo : SmooFileDefs.FileDefInfo;
      qualifiedName, userLabel : UserLabelType;
  BEGIN
    IF exactVar.variID # SmooVariables.NoVariable THEN
      AppendString( spacing );
      SmooVariables.GetVariableInfo( exactVar.variID, varInfo);
      SmooFileDefs.GetFileDefInfo(  exactVar.fileID, fileInfo);
      StrEdit2.Concat4( varInfo.name,  SmooQualify.FileDelim,
                        fileInfo.name, qualifier, qualifiedName);
      IF NOT GetAndAppend( qualifiedName) THEN
        M2Strings.Concat( varInfo.name, qualifier, qualifiedName);
        IF NOT GetAndAppend( qualifiedName) THEN
          M2Strings.Concat( DefaultVariableString, qualifier, qualifiedName);
          IF NOT GetAndAppend( qualifiedName) THEN
            AppendString( leader);
            AppendString( varInfo.name);
          END;
        END;
      END;
    END;
  END QualVarLabel;


  PROCEDURE MakeOrUseBoolLabel
            ( boolSpacing, omitLeader, onlyLeader : ARRAY OF CHAR);

    PROCEDURE BoolSub( suffix, leader : ARRAY OF CHAR);
    BEGIN
      QualVarLabel( traceInfo.boolData.var, suffix, boolSpacing, leader);
    END BoolSub;

  BEGIN
    CASE traceInfo.useBool  OF
      SmooGraphs.OmitBool, SmooGraphs.OmitBoolPlus:
        BoolSub( "(OMIT)", omitLeader);
    | SmooGraphs.OnlyBool, SmooGraphs.OnlyBoolPlus:
        BoolSub( "(ONLY)", onlyLeader);
    ELSE
    END;
  END MakeOrUseBoolLabel;


  PROCEDURE MakeOrUseMarkLabel( markSpacing, markLeader : ARRAY OF CHAR);
  BEGIN
    QualVarLabel( traceInfo.markData.var, "(MARK)", markSpacing, markLeader);
  END MakeOrUseMarkLabel;


  PROCEDURE PickALabel( bool : BOOLEAN; yesLab, noLab : ARRAY OF CHAR);
  BEGIN
    IF bool THEN
      AppendString( yesLab);
    ELSE
      AppendString( noLab);
    END; (* if bool *)
  END PickALabel;


BEGIN (* procedure ComposeLabel *)
  StrEdit.SetLength( label, 0);
  SmooGraphs.GetGraphName( graf, grafName);
  IF SmooIdent.GetLabel( grafName, label) THEN
    RETURN;
  END;
  SmooGraphs.GetTraceInfo( graf, traceNum, traceInfo);
  WITH traceInfo DO
    SmooVariables.GetVariableInfo( variID, varInfo);
    SmooFileDefs.GetFileDefInfo(  fileID, fileInfo);
    SmooTransforms.GetTransformInfo( trans, tranInfo);
    peaksMarked := SmooPeaks.GetPeakInfoForVariable( variID, peakSize);
  END ; (* with traceInfo *)

  IF peaksMarked THEN
    StrConv.RealToStr( peakSize, 5, 15, peakString);
    StrEdit.CutLeadingChars( " ", peakString);
    StrEdit.CutTrailingChars( "0", peakString);
  END; (* if peaksMarked *)
  MakeOrUseFileLabel;

  CASE format  OF
      FullLabel :
        MakeOrUseVarLabel(" ",  "V:" );
        MakeOrUseTranLabel(" ", "T:");

        PickALabel( held,      "  HOLD",  "  hold");
        PickALabel( scattered, "  SCAT",  "  scat");
        PickALabel( residuals, "  RESID", "  resid");

        IF peaksMarked THEN
          AppendString( "  P:"); AppendString( peakString);
        END; (* if peaksMarked *)
        MakeOrUseBoolLabel("  ", "O:", "Y:");
        MakeOrUseMarkLabel(   "  ", "M:");

    | CleanLabel:
        MakeOrUseVarLabel(  "    ", "Var:" );
        MakeOrUseTranLabel( "    ", "Transform:");
        IF residuals THEN
          AppendString( "  Residuals");
        END ; (* if residuals *)
        IF peaksMarked THEN
          AppendString( "   Peaks:"); AppendString( peakString);
        END; (* if peaksMarked *)
        MakeOrUseBoolLabel("    ", "Omit:", "Only:");
        MakeOrUseMarkLabel(   "    ", "Mark:");

  END ; (* case format *)
  (** removed May 2, 1996; XY.. should clear entire line ok:
  AppendString("                                                         ");
  **)
END ComposeLabel;

END  SmooLabel. (* implementation module *)
(* CRC = 10630; 97 09 17 09 14 54 *)
