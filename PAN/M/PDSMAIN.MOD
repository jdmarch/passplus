IMPLEMENTATION MODULE PDSMain;
(*
Copyright (c) Delta Software, 1988-2008. All rights reserved.
System:     PASS
Last Edit:  July 29, 2008
Author:     Jonathan March
Language:   Logitech Modula-2/86 Version 3

Description:
  Permits a non-overlaid version of PassDigSetup.

  Controls the entry and/or lookup of digitization setup parameters.
  Most of these parameters are held in external database files,
  controlled by a central database dictionary.

  The common location (drive and path) of the database files and their
  indicies should be specified with the DOS environment variable
  "PASSDBFS".

  The dictionary is opened, and all of the files which it lists are
  opened, and checked for consistency. The user can select or modify
  a group of channels, which were/will be digitized together. Then
  the channel info for all channels in this group is read from a channel
  file. The info is put into a table for the user to modify, save, edit,
  etc. This can include zooming on certain fields, for example zooming on
  subject number to see subject name. The identification databases can
  be updated this way. An old group of channels can be used as the model
  for a new group.

  Required data, such as sample rate, are validated and
  used. Other (ID) info is just kept, and put into the output file header,
  but not processed other than validating against the file it zooms to.

  When channels are added to a group, the default channel number used is
  the last channel used or the next highest free channel.
  When channels are deleted from a group, the default channel number is the
  highest channel in use.

  **** Another level of abstraction is needed, to define easier access to
  linked fields in the table without all the sturm und drang.

  **** Unresolved questions:

    - when I zoom, do I gain access only to the record directly
    zoomed to, or to all records like it? The latter makes fewer keystrokes
    possible, but could also be more confusing and harder to implement.

    - at what point do I begin to validate entry? Don't want to go
    crazy with error msgs on fields that haven't yet changed, but want to
    give user feedback ASAP. I guess as soon as the cursor passes through
    a field, it should be validated? And then when a record is submitted,
    it is validated as a whole. So far, just doing minimal validation.

    -  how to specify fields for, e.g., labelling of the signal
    display during digitization. Probably field name.

Revision History:
  AS PASSDIGS MAIN OVERLAY:
  May 30-31, 1988 - first draft - replaces PassMontage.
  '88-'89 (much) - comments removed August 29, 1990.
  November 14, 1993 - removed all comments through 1990.

  January 30, 1991 - mbc.  Make groups named instead of numbered.  Support
    for the PassOptions.digsEntry variable (re-analysis).
  February 1, 1991 - mbc.  Add procs and control for re-analysis option.
  February 3, 1991 - mbc.  Dup. and invalid group name checks.
  February 5-7, 1991 - mbc.  Eliminate non-"A" groups for SetupDigi mode.
  February 8, 1991 - change some frame names. In general, Re-Anal -> AnalSetup.
  February 10, 1991 - mbc.  Change "PleaseWait"-type messages.  Add param to
    OpenDictionary call - implement subdictionaries.
  February 13, 1991 - mbc.  Work-around for problem with ModBase GoBottom and
    with ModBase change to variable-length record buffers instead of fixed.
  February 14, 1991 - change WriteOutFileHeaders for reanalysis setup mode.
  February 16, 1991 - mbc.  Re-analysis setup uses "AR" for setcodes.
  February 17, 1991 - mbc.  Initialization of group startTime and durAnal.
  February 20, 1991 - tidy definition of GroupDigiFieldSet, etc.
  March 17, 1991 - add Test option for digitization setup.
  March 24, 1991 - add call to SavePMD.Install.
  March 27, 1991 - have channel info output file .CHI. Qualify PMI imports.
  March 29-31, 1991 - try to speed up table/menu display by removing unneeded
    Push/PopFrame, using separate tableFrame and menuFrame.
    Only RefreshTable when necessary; save screen image instead often.
    Add the same menu exclusions for Test as for Use.
  April 4, 1991 - mbc.  SubDictionary codes changed.
  April 5, 1991 - change names and qualifiers for changed PassOptions,
    new PDSMode.
  April 5, 1991 - mbc.  Change error handling if DumpRowToFile fails.

  April 7, 1991 - use new .FLD shortcut.
  April 8, 1991 - eliminate SubDictionaryType;
  April 8, 1991 - adjust to fewer params in AskYesNo, AddFrameMsg.
    Add please wait message when terminating normally.
    Graceful exit if dictionary not opened successfully.
  April 9, 1991 - use appropriate file access modes when opening files.
  April 15, 1991 - change re-analysis sub dictionary codes.
  June 7, 1991 - add dictionary code "M" for digitization. (montage-related).
  June 13, 1991 - bottom line of table not showing. Fix in MakeTableImage.
  August 16, 1991 - improve message when dictionary needs to be recalled.
  August 26, 1991 - qualify imports from PDSTable. New internal proc
    EnsureNoChansInFile, to fix (?) bugs: (1) corrupt chans in pattern group
    of Make, (2) attempt to write to nonexistent record number in chan file.
  December 30, 1991 - assemble smooFileName too (but no extension.)
    **** Check COI.ForeignKind, but we do not yet validate this or ForeignFile.
    Fix menu auth levels:
      normal: disable edit used group (already couldn't save.)
      maint : enable saving used group (already could edit.)
  February 6, 1992 - fix bug from 12/30: writing CHI files to smd path.
  May 8, 1992 - change error message when Dictionary not opened ok.
  November 11-16, 1992 - ChannelRange etc from PassTypes not DTChannels now.
    Use Get/PutChanTemp CTI instead of CHT.
    Remove obsolete call to PDSLinks.FinishChannelWork.
    Remove misleading call to PDSTable.SetTableIDs
    Use DiagLog;
  November 21, 1992 - always MakeTableImage after editing, because if
    it has been scrolled, image will have changed even if fields have not.
  November 23, 1992 - For SavePMD, need to install term proc earlier,
    so introduce flag readyForTermProc.
  December 1, 1992 - use new PosUtils.EqualVal when needed.
  December 12, 1992 - while waiting for save, use, test, display channel #s.
    Display wait msg when switching to/from browse.
  December 23, 1992 - integrate PGVMain into this module; almost perfect subset.
    Initialize groupWasUsed; not sure if this had caused problems.
    Automatically begin Load command on startup. Qualify imports.
    Redo proc TableMenu, to use a state table, no different in effect,
    hopefully clearer and easier to maintain. (Also consolidates the
    TableMenu procs for all three Dig modes, though this could have
    been done while keeping the old method.)
  December 24-25, 1992 - use new module PDBSub instead of constants
    which duplicate those in DicBuild. Support foreign files, in a single
    setup mode which can make a new group or a new anal group.
    Streamline AddChannel lots. Prohibit Add if no group loaded; instead,
    use Make to create a new group from air (which wasn't allowed before),
    but only in Maintenance mode.
    Also have Add and Delete check whether possible before asking chan num.
  December 25-27, 1992 - change proc NewGroup to copy channel records
    directly from database; thus invisible fields are preserved.
    See proc CopyChannelRecords. Diddle with PleaseWait (no more AddFrameMsg).
    Now DbaseTable signals when to abandon table changes after an Edit.
    Use simplified PassError.PleaseWait1,2.

  December 28-30, 1992 - additional subdictionaries for foreign files.
    Filter group list by foreign kind, unless in maint mode.
    Permit maint mode Load to see all groups (not just A), even in Digi, also
    to see all foreign kinds; but don't permit Reset, Test, Use, Add, Delete.
    Force foreign kind when make new group: ask user if this is a change
    from what is now in table.
    Extract many db access calls into common procs e.g. ReadGroupRec.
    Call ResetFrameChanged whenever table frame is re-filled (bug fix).
  January 5-8, 1993 - simplify some IF-ELSIF-RETURNs for clarity, and bypass
    an (unlikely) compiler bug.
    Use sets instead of strings for exclusion conditions in TableMenu.
    Exclude Make anal group if wrong foreign kind.
    Don't use NewGroupBottom frame name.
    Fix new bug: must always bypass foreign dig filename processing, not
    just in SetupForn mode.
  January 8-10, 1993 - change PassGenVarsAuthLevel from 1 to 2 (Normal), and
    don't SetTreatAsNew during GenV mode. (fixes old old bug, in which
    GenV couldn't change montage, etc, with auth level 1. This bug had been
    masked by another bug, which was recently fixed, namely that treatAsNew
    was not initialized for most files, so was almost always taken as true,
    thus making it possible to edit them despite this bug.)
    Insert PleaseWait at beginning of initialization.
  March 7, 1993 - fix bug from 12/92: CopyChannelRecords (in NewGroup) does
    not clear channel table before re-adding channels. Result was that
    COI.NumChannels is wrong. Also double check NumChannels during validation.
  October 6, 1993 - init CTI.digFileHeadEnd in proc ProcessFileNames to 0, so
    that when it is not used (it's only used in digitization), it will be
    clearly not-set, avoid confusion.
  November 10-11, 1993 - have figured out how to use Drectory.CopyFile in
    proc ProcessFileNames. (Must reset file pointer first). Avoids an
    extra open/close cycle for each channel during digi setup.
  November 11-13, 1993 - add calls to CheckForPirate and Corruption.
    Put version and registration info at top of CHI (and DIG) files.
    Import DB index stuff from new DBMisc2, not DBMisc.
  November 14, 1993 - adapt to new params of DbaseChoices.ChoiceFromDBFile.
    Display new PreGroupChoiceFrameName before choice.
  April 5, 1994 - new switch /USEGROUP to load and use a specified group
    without table display or menu.
  April 24, 1994 - when dictionary damaged, unload overlay before giving
    error msg.
  May 7-12, 1994 - Use DTConfig.DateTimeType. Support new fields
    DTConfig.COI.DigiDateTime and AnalDateTime. Also new field now in
    diggroup.dbf: DIGIDATIME, which keeps digitization date even for
    reanalysis or foreign files. This new field will automatically be
    set equal DATETIME when an existing non-foreign A group is loaded
    with a blank DIGIDATIME field.
    New global vars modeIsDigi and modeIsGenV to make more readable.
    Replace PDBSub.Disp and FornDisp with .Anal and .FornAnal.
    In Load, a tilda in the selection field results in only the most
    recent 20 groups being available from choice.
  July 15, 1994 - adapt to new PanSpecs data format.
  September 8, 1994 - fix bug: field DigiDateTime is not being blanked
    for new groups.
  September 14, 1994 - fix buglet from 7/94 in main proc: thisGroupName
    was blanked after settting it from command line, should be before!
  November 17, 1994 - Now need another StopWaitingPlease in ValidateTable
    (because PDSLinks may return FALSE without a MessageBox having been
    displayed, if user said "no, don't create directory".)
    Don't ever put a non-A group as load default in digi mode. (ok if user
    forces one to be loaded, because menu-exclusions kick in).
    Warn user when inappropriate group (wrong foreign or non-A) is loaded.
    Postpone wait message "Loading group..." msg, because group name
    is not always available where we were doing it before.
    Put Please wait message while purging a group.
  December 13, 1994 - VWindows.CurrentWindow no longer exists.
  January 28, 1995 - extract registration output to new PassReport.
  February 11, 1995 - if testing, set COI.DigiDateTime to "(testing)",
    rather than blank, so it's clear why it's blank.
  February 16, 1995 - DiagLog now init'd in PassBegEnd, not here.
  February 21, 1995 - rename COI.DigiDateTime to COI.SleepDateTime.
  March 2, 1995 - remove references to non-dbase anal output files.
  March 8, 1995 - fix bug: when no digi file, does not close .CHI file.
  March 31, 1995 - for re-analysis, don't write CHI file for chans not anal'd.
    (they are being written now because wantedNow is always true).
  May 8, 1996 - after validation error, go into Edit automatically.
  3/20/97 - guard against accidental overwriting of old dig file by writing
    to .TMP file (then DTDigIO1 must delete the old and rename this one.)
  July 7-8, 1999 - support on-the fly changes in user authorization level.
    Clarify  and contrast"OK to quit" messages.
  August 21, 2002 - validate sleep time if present. Set COI.ClockTimeSecs.
  November 13-14, 2007 - in proc ListThisRec (which filters groups), don't
    select any group if dos memory is running low.
    Enhance filtering when creating list of groups for Load
      tilde (~) means list newest 100 groups (was 20).
      Y99 means load all groups with sleep year 99.
      Y means load all groups with sleep date in the past year.
      * means load all groups (as DOS memory permits).
      default is Y (was load all).
  November 18, 2007 - having incorporated (and mostly made irrelevant) dos
    memory check into DbaseChoice, eliminate it here.
  November 20, 2007 - use "All" for Purge filter now that DbaseChoices
    has been enhanced to support showing all groups easily.
  November 21, 2007 - simplify Load options now that it is so fast;
    eliminate * and have the default (Enter or F2) be "all". Have "Y"
    mean "this year"
  June 10-13, 2008 - new options to auto-create new anal group based on this one.
    required: /FROMGROUP 1111A  (existing group number; letter will be incremented.)
    optional: /ANALCODE xxxxx (if omitted, no change other than group number)
    optional: /CHANS "signalcode1,signalcode2..." (if omitted, applies to all channels)
    Replace local proc CheckCommandLineString with one from OsInterface.
  July 29, 2008 - remove overlay references

*)
IMPORT SYSTEM;
(* Logitech: *)
IMPORT TimeDate, RTSMain, Strings;

(* PMI: *)
IMPORT ControlUtils, DBFields, DBIndxes, Drectory, DspFiles, EnvironUtils,
  FileIO, InputManager, LowLevel, ModBase3, M2Strings, PosUtils, Numbers,
  ScrnTypes, ScrnUtl2, StrConv, StrEdit, StringIO, VStorage, UserOps;

(* JDM: *)
IMPORT DbaseChoices, DbaseDictionary, DictData, DbaseTable, DBMisc, DBMisc2,
  DBOps1, DbaseZoom;
IMPORT Frames2, RecKeySets, OsInterface, SavePMD, StrEdit2, Frames3,
  FileModes, VirtArrays;

(* PASS: *)
IMPORT PGVMode, PDSMode, PassOptions, PassError, PDBSub, PassBegEnd, PassReport;
IMPORT PassTypes, DTChannels, DTConfig, PDSLinks, PDSTable, PassAuthorization;

CONST
  GroupFileRecLen = 300; (**** Change if group DB record length gets big *)
  MaxNativeChanNum = 15;

  (* Environment variable name used to find .DBF, .DBX files *)
  DBFEnviron = "PASSDBFS";

  (* names of dbase files: *)
  PassDictFileName = "passdict";
  DigGroupFileName = "diggroup";
  DigChanFileName  = "digchan";

  FileExtensionLength = 4;       (* includes the period. *)
  DigFileExtension  = ".DIG";       (**** BELONGS ELSEWHERE! ok, where? *)
  TmpFileExtension  = ".TMP";
  AnalDBFExtension =  ".DBF";       (**** BELONGS ELSEWHERE! *)
  AnalInfoExtension=  ".CHI";

  (* names of frames (and fields within them) in display file: *)
  (* Note length limits: frame=20 (19 due to PMI bug); field=16 *)
  ChooseGroupFrameName  = "ChooseGroup";  (* for menu of group names *)
  PurgeGroupFrameName   = "RemoveGroup";
  EditBottomFrameName   = "EditBottom";

  AuthorizationFieldName = "Authorization";
  PreChannelMenuFrameName  = "PreChannelMenu";
  PreGroupChoiceFrameName  = "PreGroupChoice";

  ViewDataBottomName    = "ViewDataBottom";

  LoadGroupFrameName    = "PDSLoadGroupName";
  GroupNameField        = "GroupName";

  (* frame names particular to each mode (or several): *)
  ChannelTableFrameName = "ChannelTable";
  ChannelMenuFrameName  = "ChannelMenu";
  ChannelTableReAnalName = "ChannelTableAnalSet";
  ReAnalMenuFrameName   = "AnalSetupMenu";

  ChannelTableFornName  = "ChannelTableFornSet";
  FornMenuFrameName     = "FornSetupMenu";

  PGVChannelTableFrameName = "PGVChannelTable";
  PGVChannelMenuFrameName  = "PGVChannelMenu";

  (* frame names returned from the table menu: *)
  ClearTableCommand = "ClearTable";
  LoadGroupCommand  = "LoadGroup";
  BrowseCommand     = "Browse";
  NewGroupCommand   = "NewGroup";
  NewAnalGroupCommand="NewAnalGroup";
  EditChansCommand  = "EditChans";
  AddChannelCommand = "AddChannel";
  DelChannelCommand = "DelChannel";
  SaveChansCommand  = "SaveChans";
  AcceptChansCommand= "AcceptChans";
  TestChansCommand  = "TestChans";
  CancelCommand     = "CancelTable";
  PurgeGroupCommand= "DelGroup";
  ViewDataCommand   = "ViewData";
  ResetUsedGroupCommand = "ResetUsedGroup";
  ChangeAuthLevelCommand = "ChangeAuthLevel";

  (* frame names for defaults *)
  AddWhichChanName = "AddWhichChan";
  DelWhichChanName = "DelWhichChan";
  (* field name for sub-menu choices. *)
  ChanNumFrameField = "CHANNUM";
  (* contents of group date/time field when group has not been used yet. *)
  DatePendingString = "PENDING";
  DateStringLength   = 8;

  (* size of the group name *)
  GroupNameSize = 5;
  GroupNumPartLen = 4;                (* 4 digits in group name *)

  DurationLength = 4;                  (* length of the duration field *)

  PassGenVarsAuthLevel = PassOptions.Normal;(* auth level when Genv mode. *)

CONST
  (* the field names in the following 2 strings must correspond to the *)
  (* field enumerations which follow immediately: *)
  groupFieldString =
"groupnum datetime digidatime numchannls numsubjcts duration starttime duranal fornkind";
  chanFieldString = "groupnum adchannel signal analcode";

TYPE
  (* Note that if either of the following enumerations grows to have more *)
  (* than 16 members, then conversion of its set type to BITSET will fail. *)
  RequiredFieldsInGroupFile = (G_GroupName, G_DateTime, G_SleepDateTime,
                               G_NumChans, G_NumSubj,
                               G_Duration, G_StartTime, G_DurAnal, G_FornKind);
  RequiredFieldsInChanFile  = (C_GroupName, C_AdChan, C_Signal, C_AnalCode);

  GroupFieldSetType   = SET OF RequiredFieldsInGroupFile;
  ChannelFieldSetType = SET OF RequiredFieldsInChanFile;

CONST
  (* Which fields, just defined, will be used in digi or anal setup mode? *)
  GroupDigiFieldSet = GroupFieldSetType
    {G_GroupName, G_DateTime, G_SleepDateTime, G_NumChans, G_NumSubj,
     G_Duration, G_FornKind};
  GroupAnalFieldSet = GroupDigiFieldSet +
                      GroupFieldSetType{ G_StartTime, G_DurAnal};
  ChannelFieldSet = ChannelFieldSetType {C_GroupName, C_AdChan, C_Signal, C_AnalCode};


TYPE
  GroupFileFieldRange =
      [MIN(RequiredFieldsInGroupFile)..MAX(RequiredFieldsInGroupFile)];
                                                 (* D=digit L=letter *)
  ChanFileFieldRange  =
      [MIN(RequiredFieldsInChanFile)..MAX(RequiredFieldsInChanFile)];
  DateTimeStringType = DTConfig.DateTimeType;

VAR
  passDictionary : DbaseDictionary.DataDictionary;
  channelTable   : DbaseTable.DictionaryTable;
  tableImage     : Frames3.KeepScreenType;
  staticPool     : ARRAY [0..16] OF CHAR;        (* no room for lots. *)

  fieldSeqInGroupFile: ARRAY GroupFileFieldRange OF DbaseDictionary.FieldSeqNum;
  fieldSeqInChanFile : ARRAY ChanFileFieldRange OF DbaseDictionary.FieldSeqNum;
  fieldNumInGroupFile : ARRAY GroupFileFieldRange OF CARDINAL;
  fieldNumInChanFile  : ARRAY  ChanFileFieldRange OF CARDINAL;
  groupFieldSet : GroupFieldSetType;             (* current field set *)

  digChanDB, digGroupDB   : DBMisc.PDBF;
  digChanDBX, digGroupDBX : DBMisc2.PDBX;
  nFields       : CARDINAL;      (* # of fields per record in table. *)
  chanFileHead  : DbaseDictionary.FileHeader;(* init'd when dict is opened. *)
  groupFileHead : DbaseDictionary.FileHeader;(* init'd when dict is opened. *)
  dispFile      : ScrnTypes.DisplayFile; (* init'd from frame record param. *)
  tableFrame    : ScrnTypes.DisplayFrame;  (* used for table & its zooms. *)
  menuFrame     : ScrnTypes.DisplayFrame;  (* used for menu & its dialogs *)

  autoGroupName,
  autoNewAnal   : BOOLEAN;   (* usually false; true for auto processing of existing group *)
  modeIsDigi    : BOOLEAN;   (* true when PDSMode = SetupDigi *)
  modeIsGenV    : BOOLEAN;   (* true when PDSMode = SetupGenV *)

  (* THE FOLLOWING VARIABLES ARE ALWAYS CHANGING, REFLECTING THE CURRENT *)
  (* STATUS AT ANY GIVEN MOMENT. *)
  recentChan   : CARDINAL;   (* Helps find default chan num in Add/Delete. *)
  thisGroupName  : DTConfig.GroupNameType;   (* group name in table now. *)
  groupInTable   : BOOLEAN;            (* true - group in table, other. F. *)
      (* The following 3 vars are only defined if groupInTable = TRUE:  *)
  groupIsDigi       : BOOLEAN;   (* the group is Digi type (suffix "A") *)
  thisGroupRecNum   : LONGINT;   (* record # of group in dbf. *)
  groupWasUsed      : BOOLEAN;   (* this group was already digitized.*)
  groupWasUsedToday : BOOLEAN;   (* only defined if groupWasUsed is true. *)
  groupHasSavedChannels : BOOLEAN; (* whether group has chans in file. *)
      (* row changed by edit, add, del, or change group number *)
      (* This is only used in asking user if ok to abandon: *)
  significantChange : BOOLEAN; (* only goes TRUE in EditChangesWereMade. *)
  possibleChange    : BOOLEAN; (* potential for significant change. *)
  groupUsedWarningOverridden : BOOLEAN; (* User vetoed group use warning? *)
  editRequested     : BOOLEAN; (* Edit command or failed validation. *)
  groupFileSeq,
  chanFileSeq    : DbaseDictionary.FileSeqNum;(* to access group, chan files *)
  readyForTermProc : BOOLEAN;  (* so can install term proc before it's usable *)
  largestChanPermitted : CARDINAL;  (* different for foreign, native *)
  fornKindThisGroup : PassOptions.ForeignFileType;
  wrongFornKind : BOOLEAN; (* this group's doesn't match PassOptions. *)
  countDownRecordsSelected : CARDINAL; (* used to limit # groups to select *)




PROCEDURE ReadGroupRec( recno : LONGINT);
BEGIN
  ModBase3.ReadDBRec( digGroupDB^, recno);
END ReadGroupRec;

PROCEDURE ReadChanRec( recno : LONGINT);
BEGIN
  ModBase3.ReadDBRec( digChanDB^, recno);
END ReadChanRec;

PROCEDURE ChanIsDeleted() : BOOLEAN;
BEGIN
  RETURN ModBase3.Deleted( digChanDB^);
END ChanIsDeleted;

PROCEDURE DeleteGroupRec;
BEGIN
  ModBase3.DeleteRecord( digGroupDB^);
END DeleteGroupRec;

PROCEDURE DeleteChanRec;
BEGIN
  ModBase3.DeleteRecord( digChanDB^);
END DeleteChanRec;

PROCEDURE AppendBlankGroupRec;
BEGIN
  ModBase3.AppendBlank( digGroupDB^);
END AppendBlankGroupRec;

PROCEDURE AppendBlankChanRec;
BEGIN
  ModBase3.AppendBlank( digChanDB^);
END AppendBlankChanRec;

PROCEDURE WriteGroupRec( reindex : BOOLEAN);
BEGIN
  ModBase3.WriteDBRec( digGroupDB^);
  IF reindex THEN
    DBIndxes.AddRecord( digGroupDB^, digGroupDBX);
  END; (* if reindex *)
END WriteGroupRec;

PROCEDURE WriteChanRec( reindex : BOOLEAN);
BEGIN
  ModBase3.WriteDBRec( digChanDB^);
  IF reindex THEN
    DBIndxes.AddRecord( digChanDB^, digChanDBX);
  END; (* if reindex *)
END WriteChanRec;


PROCEDURE GetGroupField( whichField : RequiredFieldsInGroupFile;
                         VAR str : ARRAY OF CHAR);
  VAR
    ok : BOOLEAN;
BEGIN
  ModBase3.GetField( digGroupDB^, fieldNumInGroupFile[ whichField], str, ok);
END GetGroupField;

PROCEDURE GetChanField( whichField : RequiredFieldsInChanFile;
                         VAR str : ARRAY OF CHAR);
  VAR
    ok : BOOLEAN;
BEGIN
  ModBase3.GetField( digChanDB^, fieldNumInChanFile[ whichField], str, ok);
END GetChanField;


PROCEDURE ReplaceGroupField( whichField : RequiredFieldsInGroupFile;
                             str : ARRAY OF CHAR);
BEGIN
  DBFields.Replace( digGroupDB^, fieldNumInGroupFile[ whichField], str);
END ReplaceGroupField;

PROCEDURE ReplaceChanField( whichField : RequiredFieldsInChanFile;
                             str : ARRAY OF CHAR);
BEGIN
  DBFields.Replace( digChanDB^, fieldNumInChanFile[ whichField], str);
END ReplaceChanField;



PROCEDURE OpenPassDict() : BOOLEAN;
  (* Opens the pass dictionary file, checks that the group and channel *)
  (* files are defined, and gets some field numbers within them. *)
  CONST
    DictAltered = "Dictionary file has been altered; crucial ";
  VAR
    subDictionary : PDBSub.SubDict;
    subDictCodes  : PDBSub.CodeString;
    authLevel : PassOptions.AuthorizeLevelType;
    ok : BOOLEAN;

BEGIN (* procedure OpenPassDict *)
  (* Note: if the following is changed, must also change pdbmain *)
   authLevel := PassOptions.OPT.userAuthorizeLevel;
   groupFieldSet := GroupAnalFieldSet; (* for all except digi setup. *)
   CASE PDSMode.digsMode OF
      PDSMode.SetupDigi :
        groupFieldSet := GroupDigiFieldSet;
        subDictionary := PDBSub.Digi;
    | PDSMode.SetupAnal :
        subDictionary := PDBSub.Anal;
    | PDSMode.SetupForn :
        subDictionary := PDBSub.FornAnal;
    | PDSMode.SetupGenV :
        authLevel := PassGenVarsAuthLevel;
        IF PosUtils.IsBlank(PassOptions.OPT.foreignFile) THEN
          CASE PGVMode.genVMode OF
            PGVMode.SetSmoothVars : subDictionary := PDBSub.Smoo; |
            PGVMode.SetupDisp     : subDictionary := PDBSub.Anal;
          ELSE HALT;
          END;
        ELSE
          CASE PGVMode.genVMode OF
            PGVMode.SetSmoothVars : subDictionary := PDBSub.FornSmoo; |
            PGVMode.SetupDisp     : subDictionary := PDBSub.FornAnal;
          ELSE HALT;
          END;
        END; (* if PosUtils.IsBlank *)
    ELSE HALT;
  END;

  PDBSub.GetCodes( subDictionary, subDictCodes);
  ok := DbaseDictionary.OpenDictionary( passDictionary, PassDictFileName,
                         DbaseDictionary.createMissingFiles,
                         PassOptions.Danger+1, DBFEnviron, subDictCodes );
  IF NOT ok THEN
    PassError.MessageBox2(
    "Data dictionary or database missing or changed. Please ",
    "choose Tools menu, then Dictionary Maintenance, then Recall Dictionary");
    RETURN FALSE;
  END;

  IF NOT DbaseDictionary.GetFileSeqNum (passDictionary, DigGroupFileName,
                                        groupFileSeq)
  OR NOT DbaseDictionary.GetFileSeqNum (passDictionary, DigChanFileName,
                                        chanFileSeq)
  THEN
    PassError.FatalError2( DictAltered, "subfile missing");
  (**** The following has an implementation-dependent conversion of a small *)
  (***  set to a BITSET. If set had 9-16 elements, could coerce directly. *)
  ELSIF NOT DictData.FindFieldsInDict( passDictionary, groupFileSeq,
                             groupFieldString, BITSET(groupFieldSet),
                             fieldSeqInGroupFile, fieldNumInGroupFile)
    OR NOT DictData.FindFieldsInDict( passDictionary, chanFileSeq,
                             chanFieldString,BITSET(ORD(CHAR(ChannelFieldSet))),
                             fieldSeqInChanFile, fieldNumInChanFile)
  THEN
    PassError.FatalError2( DictAltered, "fields missing");
  ELSE
    DictData.GetDBFP( passDictionary, groupFileSeq, digGroupDB, digGroupDBX);
    DictData.GetDBFP( passDictionary, chanFileSeq,  digChanDB,  digChanDBX);
    DbaseDictionary.GetFileHeadBySeq(passDictionary, chanFileSeq,chanFileHead);
    DbaseDictionary.GetFileHeadBySeq(passDictionary,groupFileSeq,groupFileHead);
    nFields := DbaseDictionary.NumberOfFields( chanFileHead);
    (* set the authorization for the dictionary equal to the user's level *)
    DbaseDictionary.SetAuthorizationLevel( passDictionary, authLevel );
    RETURN TRUE;
  END; (* if NOT *)
  RETURN FALSE;
END OpenPassDict;


PROCEDURE MakeTableImage;
BEGIN
  IF NOT autoGroupName THEN
    PDSTable.RefreshTable( channelTable );
    Frames2.AddFrameToScreen( dispFile, EditBottomFrameName);
    Frames3.SaveKeepScreen( tableImage);
  END;
END MakeTableImage;

PROCEDURE RestoreTableImage;
BEGIN
  IF NOT autoGroupName THEN
    Frames3.RestoreKeepScreen( tableImage);
  END;
END RestoreTableImage;


PROCEDURE EditChangesWereMade() : BOOLEAN;
  (* Check whether any changes have actually been made to the table. *)
  (* Modifies and returns significantChange *)
BEGIN
  IF (NOT significantChange) AND possibleChange AND PDSTable.AnyChangesInTable()
  THEN
    significantChange := TRUE;
  END; (* if signficantChange *)
  (* either no edit happened, or it made no changes: *)
  RETURN significantChange;
END EditChangesWereMade;


PROCEDURE OKtoLoseTable( quitMenu : BOOLEAN ) : BOOLEAN;
  (* If quitMenu is TRUE, verify action regardless of edit changes made *)
  (* If table has changed significantly since saving, ask user if it is *)
  (* ok to lose the data in the table. *)
BEGIN
  IF EditChangesWereMade() THEN
    RETURN PassError.AskYesNo("WARNING! Changes in this group were NOT saved. ",
           "Ok to lose these changes? ");
  ELSIF quitMenu THEN
    RETURN PassError.AskYesNo( "Group is saved. Quit setup?", "");
  END;
  RETURN TRUE;
END OKtoLoseTable;


PROCEDURE ResetFlagsAndCounters;
  (* clear the variables which reflect the table and file records. *)
BEGIN
  PDSTable.ResetTableLists;
  significantChange := FALSE;
  possibleChange    := FALSE;
  groupInTable      := FALSE;
  groupWasUsed      := FALSE;
  wrongFornKind     := FALSE;
  recentChan        := 0;
  groupUsedWarningOverridden := FALSE;
END ResetFlagsAndCounters;


PROCEDURE ShowAuthLevel;
  VAR
    authName : ARRAY [0..12] OF CHAR;
BEGIN
  CASE PassOptions.OPT.userAuthorizeLevel OF
    PassOptions.Danger      : authName := "Auth=DANGER!"  ; |
    PassOptions.Maintenance : authName := "Maintenance"   ; |
    PassOptions.Normal      : authName := ""              ; |
    PassOptions.Browse      : authName := "Browse Only"   ;
  ELSE HALT;
  END; (* case PassOptions.OPT.userAuthorizeLevel *)
  ControlUtils.ChangeField( tableFrame, authName, AuthorizationFieldName,
                            FALSE);
END ShowAuthLevel;


PROCEDURE Initialize;
  (* set up empty table *)

    PROCEDURE ReadFrame( frame : ARRAY OF CHAR);
    BEGIN
      DspFiles.ReadDisplayFrame( dispFile, tableFrame, frame);
    END ReadFrame;

BEGIN
  (* Read and initialize channel table display frame. *)
  CASE PDSMode.digsMode OF
      PDSMode.SetupDigi :
        ReadFrame( ChannelTableFrameName);
        ShowAuthLevel;
    | PDSMode.SetupAnal :
        ReadFrame( ChannelTableReAnalName);
        ShowAuthLevel;
    | PDSMode.SetupForn :
        ReadFrame( ChannelTableFornName);
        ShowAuthLevel;
    | PDSMode.SetupGenV :
        ReadFrame( PGVChannelTableFrameName);
  END;

  PDSTable.InitTableLists;
  (* set up the headings in the frame. *)
  IF NOT DbaseTable.SetupTableFromDict( channelTable, tableFrame,
                                        passDictionary, DigChanFileName)
  THEN HALT;
  END; (* if NOT *)
  PDSLinks.InitLinks( channelTable );
  ResetFlagsAndCounters;
  IF NOT Frames3.InitKeepScreen( tableImage) THEN
    PassError.MemoryShortage( "table screen image", TRUE);
  END; (* if NOT *)
  MakeTableImage;
  readyForTermProc := TRUE;  (* now the term proc could work ok. *)
  IF PDSMode.digsMode = PDSMode.SetupForn THEN
    largestChanPermitted := PassTypes.MaxChanNum;
  ELSE
    largestChanPermitted := MaxNativeChanNum;
  END;
END Initialize;


PROCEDURE DeleteGroupIfEmpty;
  (* ensure that a group with no associated channels will be deleted. *)
  (* (though not in GenVmode.) *)
BEGIN
  IF groupInTable AND NOT groupHasSavedChannels AND NOT modeIsGenV THEN
    IF digGroupDB^.currentrecnum # thisGroupRecNum THEN
      ReadGroupRec( thisGroupRecNum);
    END; (* if digGroupDB^.currentrecnum *)
    DeleteGroupRec;
    groupInTable := FALSE;
  END; (* if groupInTable *)
END DeleteGroupIfEmpty;


PROCEDURE ClearTable;
BEGIN
  IF OKtoLoseTable( FALSE ) THEN
    DeleteGroupIfEmpty;
    PDSTable.DeleteAllRowsOfTable( channelTable );
    recentChan := 0;
    groupInTable := FALSE;
    significantChange := FALSE;
    possibleChange := FALSE;
    MakeTableImage;
  END; (* if OKtoLoseTable *)
END ClearTable;


PROCEDURE EmptyAndRefillTableFrame;
  (* This should be called when a new group is loaded, or when *)
  (* authorization levels or group status have changed, so that *)
  (* the fields in the table will need to have access levels changed. *)
BEGIN
  PDSTable.FillTableFrame( channelTable, tableFrame );
  DbaseTable.ResetFrameChanged( channelTable );
END EmptyAndRefillTableFrame;


PROCEDURE ChanNumToString( chan : CARDINAL; VAR string : ARRAY OF CHAR);
  VAR
    fieldHead : DbaseDictionary.FieldHeader;
BEGIN
  DbaseDictionary.GetFieldHeadBySeq( chanFileHead, fieldSeqInChanFile[C_AdChan],
                                     fieldHead);
  StrConv.CardinalToStr( chan, fieldHead.FLD.width, string);
END ChanNumToString;


PROCEDURE GetForeignKind( VAR kind : PassOptions.ForeignFileType);
BEGIN
  GetGroupField( G_FornKind, kind);
  StrEdit.CrunchBlanks( kind);
  StrEdit.CAPstr( kind);
END GetForeignKind;

CONST
  DateDelimPos1 = 2; (* YY^MM-DD *)
  DateDelimPos2 = 5; (* YY-MM^DD *)
  DateDelimPos3 = 8; (* YY-MM-DD^ *)
  DateDelim = "-"; (* arbitrary *)
VAR
  filterDateLow, filterDateHigh : DateTimeStringType;

PROCEDURE ForceDateDelims( VAR dateStr : DateTimeStringType );
BEGIN
  dateStr[DateDelimPos1] := DateDelim;
  dateStr[DateDelimPos2] := DateDelim;
  dateStr[DateDelimPos3] := 0C;
END ForceDateDelims;

PROCEDURE SetGroupFilterToAll;
BEGIN
  countDownRecordsSelected := MAX(CARDINAL);
  filterDateLow := "";
  filterDateHigh[0] := 177c;
  filterDateHigh[1] := 0c;
END SetGroupFilterToAll;

PROCEDURE SetGroupFilterToOneYear;
  (*  from today back to a year ago (a year and a day)
      **** does not work if year is 00, but that should never occur since it's already 2007
      *** and pre-Y2K bad assumptions notwithstanding this software will not be in use in 2100.
   *)
BEGIN
  MakeCurrentDateTimeString( filterDateHigh);
  ForceDateDelims(filterDateHigh);
  filterDateLow := filterDateHigh;
  IF filterDateLow[1] > "0" THEN
    DEC(filterDateLow[1]);
  ELSE
    DEC(filterDateLow[0]);
    filterDateLow[1] := "9"
  END;
END SetGroupFilterToOneYear;

PROCEDURE ListThisRec() : BOOLEAN;
  (* called by ChoiceFromDBFile for each undeleted record in the group file *)
  (* returns TRUE if the group should be listed as a choice on the screen, *)
  (* FALSE otherwise. *)
  VAR
    groupNameToTest : DTConfig.GroupNameType;
    fornKindToTest  : PassOptions.ForeignFileType;
    thisGroupDate : DateTimeStringType;
BEGIN
  IF countDownRecordsSelected = 0 THEN
    RETURN FALSE;
  END;
  ReadSleepDateTime( thisGroupDate);
  ForceDateDelims(thisGroupDate);
  IF (Strings.CompareStr(thisGroupDate, filterDateLow) < 0) OR
     (Strings.CompareStr(thisGroupDate, filterDateHigh) > 0)
  THEN
    RETURN FALSE;
  END;
  IF (PassOptions.OPT.userAuthorizeLevel < PassOptions.Maintenance) THEN
    IF modeIsDigi THEN
      (* the group file is open and positioned - just get the key value *)
      GetGroupField( G_GroupName, groupNameToTest);
      (* compare last letter of group name - must be "A" *)
      IF groupNameToTest[ GroupNameSize-1] # 'A' THEN
        RETURN FALSE
      END; (* if NOT *)
    END;
    GetForeignKind( fornKindToTest);
    IF NOT PosUtils.Equal( fornKindToTest, PassOptions.OPT.foreignFile) THEN
      RETURN FALSE;
    END;
  END; (* if PassOptions.OPT.userAuthorizeLevel *)
  DEC( countDownRecordsSelected);
  RETURN TRUE;
END ListThisRec;


PROCEDURE AskForGroupRec
          (     WhichFrame : ARRAY OF CHAR;     (* in - frame to display *)
            VAR landingZone: CARDINAL;          (* in/out - pointer bar *)
            VAR recNum     : LONGINT            (* out - group location *)
          ) : BOOLEAN;
  (* Ask user to select a group for table, sets recnum to it. *)
  (* Return FALSE if none selected *)
VAR
  keyValues : RecKeySets.RecKeySet;
  dumKeyPos : DbaseChoices.KeyPosType;
BEGIN
  ScrnUtl2.Display( menuFrame, PreGroupChoiceFrameName);
  DspFiles.ReadDisplayFrame( dispFile, menuFrame, WhichFrame );
  keyValues := RecKeySets.RecKeySet( NIL);       (**** Coercion. *)
  recNum  :=
    DbaseChoices.ChoiceFromDBFile( passDictionary, groupFileHead,
       DBOps1.sortDescending, menuFrame, keyValues, 1, dumKeyPos,
       ListThisRec, DbaseChoices.emptyKeyNumSet,
       DbaseChoices.ChoiceKeyHandler, DbaseChoices.ChoiceActionNoDelete,
       landingZone );
  RETURN recNum > 0L;
END AskForGroupRec;


PROCEDURE GroupNameOK( groupName : DTConfig.GroupNameType ) : BOOLEAN;
  (* returns TRUE if groupName is well-formed (DDDDL - D=digit, L=letter *)
  VAR
    nameIndx : CARDINAL;
    blankOK : BOOLEAN;
BEGIN
  blankOK := TRUE;
  FOR nameIndx := 0 TO GroupNameSize-2 DO
    IF PosUtils.IsNumericChar( groupName[ nameIndx ] ) THEN
      blankOK := FALSE;      (* only leading blanks allowed *)
    ELSE
      (* not a numeric char.  Last char. at least must be numeric *)
      IF (NOT blankOK) OR
         (nameIndx = GroupNameSize-2) OR
         (groupName[ nameIndx ] # ' ')
      THEN
        RETURN( FALSE );
      END; (* if NOT *)
    END; (* if PosUtils.IsNumericChar *)
  END; (* for nameIndx *)
  (* last character must be an alpha A-Z *)
  RETURN PosUtils.IsAlphaChar( groupName[ GroupNameSize-1 ] );
END GroupNameOK;


PROCEDURE ReadCheckGroupRec
          (    recNum    : LONGINT;                (* in *)
           VAR groupName : DTConfig.GroupNameType  (* out *)
          ) : BOOLEAN;
  (* Reads the group whose record number is recnum. Then tries to read *)
  (* the group name field from this group; return FALSE if corrupted. *)
BEGIN
  ReadGroupRec( recNum);
  DBMisc.GetRequiredField( digGroupDB, fieldNumInGroupFile[G_GroupName],
                           groupName );
  groupIsDigi := PosUtils.Present( "A", groupName );
  RETURN GroupNameOK( groupName );
END ReadCheckGroupRec;


PROCEDURE DateGroupWasUsed( VAR datime : DateTimeStringType) : BOOLEAN;
  (* Get the date/time field from the current group. *)
  (* Return TRUE if this field is not marked Pending. *)
BEGIN
  DBMisc.GetRequiredField( digGroupDB, fieldNumInGroupFile[G_DateTime], datime);
  StrEdit.CutTrailingChars( " ", datime);
  RETURN NOT PosUtils.EqualVal( datime, DatePendingString);
END DateGroupWasUsed;


PROCEDURE ReadSleepDateTime( VAR datime : DateTimeStringType);
BEGIN
  DBMisc.GetRequiredField( digGroupDB, fieldNumInGroupFile[G_SleepDateTime],
                           datime);
END ReadSleepDateTime;


PROCEDURE CheckSleepDateTime
  (* get and crunch and validate sleepDateTime field (actually start of recording)
     Extract time, convert to seconds, or set timeSecs to 0 if no time present.
  *)
  ( VAR datime : DateTimeStringType;
    VAR timeSecs : LONGINT
  ) : BOOLEAN;
  VAR
    ok : BOOLEAN;
    len, num, hours, minutes : CARDINAL;

  PROCEDURE Check(i1, min, max : CARDINAL);

    PROCEDURE Conv(c : CHAR) : CARDINAL;
    BEGIN
      IF NOT PosUtils.IsNumericChar( c) THEN
        ok := FALSE;
        RETURN 0;
      END;
      RETURN ORD(c) - ORD("0");
    END Conv;

  BEGIN (* procedure Check *)
    IF NOT ok THEN
      RETURN;
    END;
    num := Conv(datime[i1])*10 + Conv(datime[i1+1]);
    IF ok AND (num >= min) AND (num <= max)
      AND NOT PosUtils.IsNumericChar(datime[i1+2])
    THEN
      RETURN;
    END;
    num := 0;
    ok := FALSE;
    PassError.MessageBox2(
      "In group record, missing or invalid digitization date/time. ",
      "Should be YY-MM-DD, optionally followed by space and HH:MM:SS");
  END Check;

BEGIN (* procedure CheckSleepDateTime *)
  ReadSleepDateTime( datime);
  StrEdit.CrunchBlanks( datime);
  len := M2Strings.Length(datime);

  ok := TRUE;
  Check(0, 0, 99);
  Check(3, 1, 12);
  Check(6, 1, 31);

  timeSecs := 0L;
  IF len > 8 THEN
    Check(9, 0, 23); hours := num;
    Check(12,0, 59); minutes := num;
    num := 0;
    IF len > 14 THEN
      Check(15,0, 59);
    END;
    timeSecs := VAL(LONGINT, (hours * 60) + minutes) * 60L + VAL(LONGINT, num);
  END;
  RETURN ok;
END CheckSleepDateTime;


PROCEDURE SetDefaultSleepDateTime( VAR defaultDatime : DateTimeStringType);
  (* If a non-foreign A-group has no digiDateTime, give it the default.
    Called during LoadGroup. Requires fornKindThisGroup,  groupWasUsed,
    and groupIsDigi.
    The purpose of this is to assist the user in filling in SleepDateTime
    for groups that were digitized before this field existed.
  *)
  VAR
    digiDatime  : DateTimeStringType;
BEGIN
  IF PosUtils.IsBlank(fornKindThisGroup) AND groupWasUsed AND groupIsDigi THEN
    ReadSleepDateTime( digiDatime);
    IF PosUtils.IsBlank( digiDatime) THEN
      ReplaceGroupField( G_SleepDateTime,  defaultDatime);
      WriteGroupRec( FALSE);
    END;
  END;
END SetDefaultSleepDateTime;



PROCEDURE ProcessAllChansInGroup
          (     groupName    : DTConfig.GroupNameType;    (* in *)
                loading      : BOOLEAN           (* in - loading or removing? *)
          );
  CONST
    CorruptGroupInChan = "Corrupted group number in channel data file. ";
    CorruptChanInChan  = "Corrupted channel number in channel data file. ";
    MustBeChecked      = "This group must be carefully checked before use";
    GoAheadAndRemoveQ  = "Go ahead and remove bad channel record?";
  VAR
    recno     : LONGINT;
    chanNum   : CARDINAL;
    group2    : DTConfig.GroupNameType;
    foundGroup : BOOLEAN;              (* TRUE if group is in data file *)

  PROCEDURE ExitFromCorruptChanRecord( msg1 : ARRAY OF CHAR) : BOOLEAN;
    (* The current channel number has been detected to be corrupted; *)
    (* msg1 describes the corruption. Tell the user, and (if this is *)
    (* being used to remove a record, see if user wants to proceed. *)
    (* Return TRUE if we will not proceed. *)
  BEGIN
    IF loading THEN
      PassError.MessageBox2( msg1, MustBeChecked);
    ELSIF PassError.AskYesNo( msg1, GoAheadAndRemoveQ) THEN
      RETURN FALSE;                              (* no exit, user says go on *)
    END; (* if loading *)
    RETURN TRUE;                                 (* we'll stop processing *)
  END ExitFromCorruptChanRecord;

BEGIN (* procedure ProcessAllChansInGroup *)
  DBIndxes.FindPositionCh( digChanDBX, groupName, foundGroup );
  IF foundGroup  THEN
    recno := DBIndxes.CurrentRec( digChanDBX );
    LOOP
      ReadChanRec( recno);
      IF NOT ChanIsDeleted() THEN

        (* got a non-deleted channel record; see if group # is ok: *)
        DBMisc.GetRequiredField( digChanDB, fieldNumInChanFile[C_GroupName],
                                 group2);
        IF ((NOT GroupNameOK( group2 )) AND
           ExitFromCorruptChanRecord( CorruptGroupInChan)) OR
           (NOT PosUtils.Equal( group2, groupName ))
        THEN
          (* we've moved out of the group *)
          EXIT;
        END; (* if NOT *)

        (* We are in the group. See if channel # is ok. *)
        IF (NOT DBMisc.GetDBCardinal( digChanDB, fieldNumInChanFile[C_AdChan],
                                      chanNum)
             OR (chanNum > PassTypes.MaxChanNum) )
           AND ExitFromCorruptChanRecord( CorruptChanInChan)
        THEN
          EXIT;
        END; (* if NOT *)

        (* Now perform different operations, depending on whether this *)
        (* channel is being loaded or removed: *)
        IF loading THEN
          IF PDSTable.InFile( chanNum ) THEN
            PassError.MessageBox2(
              "Duplicate channel number in channel data file.", MustBeChecked);
            EXIT;
          END; (* if PDSTable.InFile *)
          groupHasSavedChannels := TRUE;
          IF chanNum > recentChan THEN
            recentChan := chanNum;     (* will equal last chan of new group. *)
          END; (* if chanNum *)
          PDSTable.LoadRow( chanNum, chanFileHead, recno );
                                       (* into channel info list *)
        ELSE
          DeleteChanRec;
        END; (* if loading *)
      END; (* if NOT Deleted *)
      IF NOT DBIndxes.NextRecord( digChanDBX, recno) THEN
        EXIT
      END; (* if NOT *)
    END; (* loop  *)
  END; (* if foundGroup *)
END ProcessAllChansInGroup;

CONST
  (* used in PurgeGroup and LoadGroup: *)
  DamagedGroupRecMsg =
    "The group record you selected has been damaged and cannot be read";

PROCEDURE PurgeGroup;
  (* Let user select group; then remove group and all channels in group *)
  VAR recNum  : LONGINT;
      groupNameToRemove : DTConfig.GroupNameType;
      landingZone : CARDINAL;          (* pointer bar location *)

  PROCEDURE PurgeGroupRec() : BOOLEAN;
    (* Removes the group whose record number is recNum. *)
    (* Returns FALSE if group removal is aborted. *)
    VAR
      datime   : DateTimeStringType;
      remStr   : ARRAY [0..60] OF CHAR;          (* compose removal prompt *)
      validGroup : BOOLEAN;                      (* TRUE if group ok *)
  BEGIN
    validGroup := ReadCheckGroupRec( recNum, groupNameToRemove );
    IF NOT validGroup AND
       NOT PassError.AskYesNo( DamagedGroupRecMsg, " - remove anyway?")
    THEN
      RETURN FALSE;                (* no channel removal possible *)
    ELSIF groupInTable AND PosUtils.Equal( groupNameToRemove, thisGroupName )
    THEN
      PassError.MessageBox2(
"You cannot remove a group from the database while it is loaded in the table.",
" 'Clear' the table first if you want to 'Purge' this group from the database"
      );
      RETURN FALSE;
    ELSE
      IF DateGroupWasUsed( datime) THEN
        remStr := "Group";
        StrEdit.Append( remStr, groupNameToRemove );
        IF modeIsDigi THEN
          StrEdit.Append( remStr, " was already Used (digitized).  Are you" );
        ELSE
          StrEdit.Append( remStr, " was already Used (re-analyzed).  Are you" );
        END;
        IF NOT PassError.AskYesNo( remStr,
                          " sure you wish to purge it and lose that session?")
        THEN
          RETURN FALSE;
        END; (* if NOT *)
      ELSE (* not used *)
        (* Compose the verification message with prompt string to user *)
        remStr := "Purge (remove) group";
        StrEdit.Append( remStr, groupNameToRemove );
        StrEdit.Append( remStr, "? " );
        IF NOT PassError.AskYesNo( remStr,
            "All channels in this group will be purged as well.")
        THEN
          RETURN FALSE;                  (* abort channel removal *)
        END; (* if NOT AskYesNo *)
      END; (* if DateGroupWasUsed *)
    END; (* if NOT *)
    (* and if you made it through the mess above, you get to Delete! *)
    IF validGroup THEN
      PassError.PleaseWait2("Purging group ", groupNameToRemove);
      DeleteGroupRec;
    END;
    RETURN TRUE;
  END PurgeGroupRec;

BEGIN (* procedure PurgeGroup *)
  landingZone := 0;                    (* pointer bar on first field *)
  SetGroupFilterToAll;
  WHILE AskForGroupRec( PurgeGroupFrameName, landingZone, recNum)
        AND PurgeGroupRec() DO
    ProcessAllChansInGroup( groupNameToRemove, FALSE(*removing*));
  END;
END PurgeGroup;


PROCEDURE ResetTreatAsNew;
  (* Call this proc whenever groupWasUsed changes. *)
  (* Note: if it changes to TRUE, we must also set groupWasUsedToday. *)
  (* The purpose of TreatAsNew is to permit a user with normal authoriz, *)
  (* who would normally not be able to edit a group or channel that was *)
  (* not new, to do so as long as the group has not yet been used. *)
  VAR
    treatAsNew : BOOLEAN;
BEGIN
  IF NOT modeIsGenV THEN
    treatAsNew := (PassOptions.OPT.userAuthorizeLevel = PassOptions.Normal)
                  AND NOT groupWasUsed;
    DbaseDictionary.SetTreatAsNew( passDictionary, groupFileSeq, treatAsNew);
    DbaseDictionary.SetTreatAsNew( passDictionary, chanFileSeq,  treatAsNew);
  END;
END ResetTreatAsNew;


PROCEDURE ReadAndProcessGroupRec(recNum : LONGINT);
  (* Used in LoadGroup: Reads the group whose record number is recNum. *)
  (*  Sets thisGroupNum, thisGroupRecNum, groupWasUsed, groupWasUsedToday.*)
  VAR
    datime, today   : DateTimeStringType;
BEGIN
  IF ReadCheckGroupRec( recNum, thisGroupName) THEN
    thisGroupRecNum := recNum;
    GetForeignKind( fornKindThisGroup);
    wrongFornKind :=
          NOT PosUtils.Equal( fornKindThisGroup, PassOptions.OPT.foreignFile);
    groupWasUsed := DateGroupWasUsed( datime);
    IF groupWasUsed THEN
      MakeCurrentDateTimeString( today);
      StrEdit.SetLength( today, DateStringLength);
      groupWasUsedToday := PosUtils.Present( today, datime);
      SetDefaultSleepDateTime( datime);
    END; (* if groupWasUsed *)
    ResetTreatAsNew;       (* was not in PGV; is this ok? **** *)
    groupInTable := TRUE;                      (* found it *)
  ELSE
    PassError.MessageBox1( DamagedGroupRecMsg);
    groupInTable := FALSE;
  END; (* if ReadCheckGroupRec *)
END ReadAndProcessGroupRec;

(* The following vars are only used between procs KeyHandlerForReadGroup
  and ReadGroupName.
*)
VAR
  choiceKeyHit    : BOOLEAN;
  testFrameName   : ScrnTypes.AFrameName;
  saveKeyHandler  : UserOps.AKeyHandler;

PROCEDURE KeyHandlerForReadGroup
          (     frame     : ScrnTypes.DisplayFrame;
            VAR LastKey   : CARDINAL;
            VAR NextFrame : ScrnTypes.AFrameName
          );
  (* Key handler used by proc ControlIntput.
     Modelled directly on DbaseTable.TableKeyHandler.
  *)
BEGIN
  IF PosUtils.Equal(frame^.ThisFrame, testFrameName) THEN
    IF LastKey = DbaseZoom.ChoicesKeystroke THEN
      LastKey   := UserOps.SubmitKey;
      choiceKeyHit := TRUE;
    END;
  END;
  saveKeyHandler( frame, LastKey, NextFrame);
END KeyHandlerForReadGroup;


PROCEDURE ReadGroupName
          (     frameName   : ScrnTypes.AFrameName;
            VAR groupName   : DTConfig.GroupNameType        (* in/out *)
          )                 : BOOLEAN;    (* false if user cancelled. *)
  (* get the frame to display, set default value from input value of
    groupName, pick up actual value from the frame. If it is blank, or
    if Choices key is struck, return blank.
  *)
  VAR
    nextFrame : ScrnTypes.AFrameName;         (* returned by ControlFrame *)
BEGIN
  DspFiles.ReadDisplayFrame( dispFile, menuFrame, frameName );
  ControlUtils.ChangeField( menuFrame, groupName, GroupNameField, TRUE);

  (* Process the frame with a special key handler to detect F2 Choices. *)
  choiceKeyHit := FALSE;
  testFrameName := frameName;
  saveKeyHandler := UserOps.TheKeyHandler;
  UserOps.TheKeyHandler := KeyHandlerForReadGroup;
  InputManager.ControlFrame( menuFrame, 0, '', TRUE, nextFrame );
  UserOps.TheKeyHandler := saveKeyHandler;       (* restore *)
  IF choiceKeyHit THEN
    groupName[0] := 0C;
    RETURN TRUE;
  END;

  IF PosUtils.EqualVal( nextFrame, ScrnTypes.SubmitInput ) THEN
    ControlUtils.ReadInput( menuFrame, groupName, GroupNameField);
    NormalizeGroupName( groupName);
    RETURN TRUE;
  END;
  RETURN FALSE;
END ReadGroupName;


PROCEDURE NormalizeGroupName( VAR name : DTConfig.GroupNameType);
  (* Normal form is right justified, leading blanks (not zeroes, with
    a letter in the rightmost position (default is "A").
  *)
  VAR
    lastChar : CHAR;
BEGIN
  StrEdit.CrunchBlanks( name);
  StrEdit.CutLeadingChars( "0", name);
  IF NOT PosUtils.IsBlank( name) THEN
    lastChar := name[ M2Strings.Length(name)-1];
    StrEdit.CAPstr( name);
    IF PosUtils.IsNumericChar( lastChar) THEN
      StrEdit.Append( name, "A");
    END;
  END;
  StrEdit.RightJustify( name, GroupNameSize);
END NormalizeGroupName;


PROCEDURE LoadGroup;
  (* Select a group; then load all channels for this group. *)

  VAR
    recNum   : LONGINT;

  PROCEDURE LocateGroupByName( VAR groupName : ARRAY OF CHAR) : BOOLEAN;
    VAR
      foundGroup  : BOOLEAN;
  BEGIN
    DBIndxes.FindPositionCh( digGroupDBX, groupName, foundGroup );
    IF foundGroup  THEN
      recNum := DBIndxes.CurrentRec( digGroupDBX );
    ELSE
      PassError.MessageBox3("Group ", groupName, " not found");
      RETURN FALSE;
    END;
    RETURN TRUE;
  END LocateGroupByName;


  PROCEDURE LocateAutoLoadGroup() : BOOLEAN;
  BEGIN
    RETURN LocateGroupByName( thisGroupName);
  END LocateAutoLoadGroup;


  PROCEDURE LocateManualLoadGroup() : BOOLEAN;
    (* Filtering:
      tilde (~) means list newest 100 groups (was 20).
      Y99 means load all groups with sleep year 99.
      Y means load all groups with sleep date in the past year.
      * means load all groups (as DOS memory permits).
      default is Y (was load all).
    *)
    VAR
      newGroupName, crunchedGroupName : DTConfig.GroupNameType;
      landingZone : CARDINAL;          (* where to put pointer bar *)

    PROCEDURE MakeOneYearFilter( VAR str : ARRAY OF CHAR; yearIndex : CARDINAL );
    BEGIN
      StrEdit2.Concat4( str[yearIndex], str[yearIndex+1], "-00-00","", filterDateLow);
      StrEdit2.Concat4( str[yearIndex], str[yearIndex+1], "-99-99","", filterDateHigh);
    END MakeOneYearFilter;

  BEGIN (* proc LocateManualLoadGroup *)
    newGroupName := thisGroupName;
    SetGroupFilterToAll;
    LOOP
      IF NOT ReadGroupName( LoadGroupFrameName, newGroupName) THEN
        RETURN FALSE;        (* user cancelled the command. *)
      END;
      (* group name has been normalized to 5 characters right-justified *)
      crunchedGroupName := newGroupName;
      StrEdit.CrunchBlanks(crunchedGroupName);
      CASE crunchedGroupName[0] OF
          0c: EXIT; (* Enter or F2 shows all *)
        | "~": countDownRecordsSelected := 100;
               EXIT;
        | "Y": IF PosUtils.IsNumericChar(crunchedGroupName[1]) AND
                  PosUtils.IsNumericChar(crunchedGroupName[2])
               THEN
                 MakeOneYearFilter( crunchedGroupName,1);
                 EXIT;
               ELSIF crunchedGroupName[1] = 0C THEN
                 MakeCurrentDateTimeString( filterDateHigh);
                 MakeOneYearFilter( filterDateHigh, 0);
                 EXIT;
               END;
        ELSE
          IF LocateGroupByName( newGroupName) THEN
              thisGroupName := newGroupName;
              RETURN TRUE;         (* got the group! *)
             END;
      END; (* case *)
    END; (* loop  *)
    PassError.PleaseWait1("Scanning existing groups");
    landingZone := 0;
    IF NOT AskForGroupRec( ChooseGroupFrameName, landingZone, recNum)
      OR NOT OKtoLoseTable( FALSE )
    THEN
      RETURN FALSE;
    END;
    thisGroupName := ""; (* because this is the prev name, not valid now *)
    RETURN TRUE;
  END LocateManualLoadGroup;


BEGIN (* procedure LoadGroup *)
  IF autoGroupName THEN
    IF NOT LocateAutoLoadGroup() THEN
      RETURN;
    END;
  ELSIF NOT LocateManualLoadGroup() THEN
    RETURN;
  END;
  PDSTable.DeleteAllRowsOfTable( channelTable );
  ResetFlagsAndCounters;
  ReadAndProcessGroupRec( recNum);  (* also sets thisGroupName *)
  PassError.PleaseWait2("Loading group ", thisGroupName);
  groupHasSavedChannels := FALSE;
  ProcessAllChansInGroup( thisGroupName, TRUE (* loading *));
  EmptyAndRefillTableFrame;
  MakeTableImage;
  IF groupInTable THEN
    IF wrongFornKind THEN
      PassError.MessageBox2(
      "WARNING: this group does not match your current Foreign Files Options ",
      "setting. Therefore some menu choices are turned off");
    END;
    IF modeIsDigi AND NOT groupIsDigi THEN
      PassError.MessageBox2(
      "WARNING: this group is not a digitization group (group letter 'A'). ",
      "Therefore some menu choices are turned off");
    END;
  END; (* if groupInTable *)
END LoadGroup;

PROCEDURE ChangeAuthLevelDict( newLevel : CARDINAL );
BEGIN
  PassError.PleaseWait1("Changing authorization level");
  DbaseDictionary.SetAuthorizationLevel(passDictionary, newLevel);
END ChangeAuthLevelDict;

PROCEDURE BrowseData();
  (* Allows the user to examine but not modify channel data in the table *)
  (* This is a Table Menu option *)
  VAR
    dumbool : BOOLEAN;
    notAlreadyBrowse : BOOLEAN;
BEGIN
  notAlreadyBrowse := PassOptions.OPT.userAuthorizeLevel # PassOptions.Browse;
  IF notAlreadyBrowse THEN
    ChangeAuthLevelDict(PassOptions.Browse);
  END;
  IF NOT groupInTable THEN
    LoadGroup;                       (* nice to have a group here! *)
    IF NOT groupInTable THEN
      RETURN;                         (* command cancelled *)
    END; (* if groupInTable *)
  ELSIF notAlreadyBrowse THEN
    EmptyAndRefillTableFrame;
  END; (* if *)
  RestoreTableImage;
  dumbool := DbaseTable.ControlTable( channelTable, TRUE, dumbool, dumbool);
  IF notAlreadyBrowse THEN
    (* Restore the dictionary authorization level to where it was before *)
    ChangeAuthLevelDict(PassOptions.OPT.userAuthorizeLevel );
    EmptyAndRefillTableFrame;
  END; (* if notAlreadyBrowse *)
END BrowseData;

PROCEDURE ChangeAuthLevel;
  VAR
    prevAuthLevel : CARDINAL;
BEGIN (* procedure ChangeAuthLevel *)
  prevAuthLevel := PassOptions.OPT.userAuthorizeLevel;
  PassAuthorization.SetUserAuthorizeLevel( menuFrame);
  IF PassOptions.OPT.userAuthorizeLevel # prevAuthLevel THEN
    ChangeAuthLevelDict(PassOptions.OPT.userAuthorizeLevel );
    IF groupInTable THEN
      EmptyAndRefillTableFrame;
    END; (* if *)
    ShowAuthLevel;
    MakeTableImage;
  END;
END ChangeAuthLevel;


PROCEDURE NewGroup( newGroupNumberPlease : BOOLEAN);
  (* Make a new group, and make new channel records for the group, *)
  (* modeled on the channel that is now in the table. *)
  (* If newGroupNumberPlease (Digi or Forn mode), increments the number part.*)
  (* Otherwise (Anal or Forn mode), increments the letter part. *)
  VAR
    modelGroupHere : BOOLEAN;
    originalGroupWasUsed : BOOLEAN;


  PROCEDURE ConfirmChangeFornKind() : BOOLEAN;
  BEGIN
    IF PosUtils.IsBlank(PassOptions.OPT.foreignFile) THEN
      RETURN PassError.AskYesNo(
    "The group in the table now IS foreign, but you are using it to create ",
    "a group that is NOT foreign. Are you sure you want to proceed?");
    END;

    IF PosUtils.IsBlank( fornKindThisGroup) THEN
      RETURN PassError.AskYesNo(
    "The group in the table now is NOT foreign, but you are using it to ",
    "create a group that IS foreign. Are you sure you want to proceed?");
    END;

    RETURN PassError.AskYesNo(
    "The group in the table now and the group that you are creating from it ",
    "are of different foreign file types. Are you sure you want to proceed?");
  END ConfirmChangeFornKind;



  PROCEDURE BumpUpGroupNumber( VAR groupStr : ARRAY OF CHAR );
    (* get the next group name.  Not for re-analysis groups. *)
    (* names in format DDDDL where D=digit and L=letter *)
    (* groupStr is really in-out; it must already have been validated as *)
    (* well-formed. *)

    VAR
      groupNum : CARDINAL;
      groupNumStr : DTConfig.GroupNameType;     (* holds digit type *)
  BEGIN
    (* strip off numeric portion *)
    M2Strings.Copy( groupStr, 0, GroupNumPartLen, groupNumStr );
    IF NOT StrConv.StrToCardinal( groupNumStr, 0, groupNum ) THEN
      HALT;                  (* because was assumed well-formed. *)
    END; (* if NOT *)
    (* overflow has been checked before this is called *)
    INC( groupNum );
    StrConv.CardinalToStr( groupNum, GroupNumPartLen, groupNumStr );
    (* append the "A", which is the only type of group you can have here *)
    StrEdit.Append( groupNumStr, "A" );
    M2Strings.Assign( groupNumStr, groupStr );
    RETURN;
  END BumpUpGroupNumber;


  PROCEDURE BumpAnalGroupName() : BOOLEAN;
    (* bump up the group name for analysis groups (no "A" suffix) *)
    (* returns TRUE if bump-up is successful *)
    CONST
      TooManyReAnalGroupsMsg =
        "There are too many re-analysis groups.  Limit is 25 (B-Z) ";
    VAR
      testGroupName : DTConfig.GroupNameType;
      prevGroupName : DTConfig.GroupNameType;
  BEGIN
    (* first, look for the next higher group number, with an "A" suffix. *)
    (* Note that we are not going to keep this next higher group number, *)
    (* just use it as an index key to help look for the highest letter *)
    (* on the present group number. *)
    testGroupName := thisGroupName;    (* already known to be well-formed. *)
    BumpUpGroupNumber( testGroupName);
    testGroupName[ GroupNumPartLen ] := 'A';
    IF DBMisc2.GetPrevIndexValue( digGroupDBX, testGroupName, prevGroupName) THEN
      IF ORD( prevGroupName[ GroupNumPartLen ] ) < ORD('Z') THEN
        (* prevGroupName is the highest instance of the current group *)
        INC( prevGroupName[ GroupNumPartLen ] );
        thisGroupName := prevGroupName;
      ELSE
        PassError.MessageBox1( TooManyReAnalGroupsMsg );
        RETURN FALSE;
      END; (* if ORD *)
    ELSIF ORD( thisGroupName[ GroupNumPartLen ] ) < ORD('Z') THEN
      (* either in only group or last group *)
      INC( thisGroupName[ GroupNumPartLen ] );
    ELSE
      PassError.MessageBox1( TooManyReAnalGroupsMsg );
      RETURN FALSE;
    END; (* if GetPrevIndexValue *)
    RETURN TRUE;
  END BumpAnalGroupName;


  PROCEDURE GetNextAvailableGroupNumber() : BOOLEAN;
    (* Sets thisGroupName to: 1 + the highest group number in the file. *)
    (*   (followed by the suffix "A") *)
    (* else returns FALSE (file is corrupted or highest number is in use.) *)
    CONST
      MaxGroupNum = "9999";          (* this is the "real" high number *)
      HighGroupName = "ZZZZZ";         (* guaranteed to fail - GoBottom bug *)
      FirstGroupName = "   1A";        (* don't start with zero *)
    VAR
      recno     : LONGINT;
      groupName : DTConfig.GroupNameType;
      foundGroup : BOOLEAN;
  BEGIN
    (*  Bump the last group, "A" type or not *)
    DBIndxes.FindPositionCh( digGroupDBX, HighGroupName, foundGroup );
    (* and then get the highest group, if any *)
    IF NOT DBIndxes.PrevRecord( digGroupDBX, recno) THEN
      thisGroupName := FirstGroupName;
      RETURN TRUE;
    END; (* if NOT *)
    ReadGroupRec( recno);
    DBMisc.GetRequiredField( digGroupDB, fieldNumInGroupFile[G_GroupName],
                             groupName );
    IF (NOT GroupNameOK( groupName )) OR
       PosUtils.Present( MaxGroupNum, groupName)
    THEN
      RETURN FALSE;                       (* can't be bumped up. *)
    END; (* if PosUtils.Equal *)
    BumpUpGroupNumber( groupName);        (* next group in sequence *)
    thisGroupName := groupName;           (* switch to new group *)
    RETURN TRUE;
  END GetNextAvailableGroupNumber;


  PROCEDURE CreateNewGroupRecord;
    (* Create a group record that is the same as the model one, but has *)
    (* a new group name, and "PENDING" for digitization date/time.    *)
    (* Sets thisGroupRecNum, groupWasUsed. *)
    CONST
      DefStartTime = "    0.00";       (* default analysis start time *)
    VAR
      tempRec: ARRAY [1..GroupFileRecLen] OF CHAR;
      defDuration : ARRAY [0..DurationLength] OF CHAR;
      ok : BOOLEAN;
  BEGIN
    IF modelGroupHere THEN
      (* there is a model, so use it as the basis for the new record: *)
      ReadGroupRec( thisGroupRecNum);
      LowLevel.Move( digGroupDB^.currentrec, SYSTEM.ADR(tempRec),
                     digGroupDB^.length );
      tempRec[1] := " ";     (* be sure new record won't be marked delete. *)
      AppendBlankGroupRec;
      LowLevel.Move( SYSTEM.ADR(tempRec), digGroupDB^.currentrec,
                     digGroupDB^.length );
    ELSE
      AppendBlankGroupRec;
    END; (* if modelGroupNum *)
    (* do some initialization of the new record *)
    ReplaceGroupField( G_GroupName, thisGroupName );
    ReplaceGroupField( G_DateTime,  DatePendingString);
    IF groupIsDigi THEN
      ReplaceGroupField( G_SleepDateTime, " ");
    END;
    fornKindThisGroup := PassOptions.OPT.foreignFile;
    ReplaceGroupField( G_FornKind, fornKindThisGroup);
    IF (G_StartTime IN groupFieldSet) AND (G_DurAnal IN groupFieldSet) THEN
      ReplaceGroupField( G_StartTime, DefStartTime );
      GetGroupField( G_Duration, defDuration);
      ReplaceGroupField( G_DurAnal, defDuration);
    END; (* if *)
    WriteGroupRec( TRUE);
    thisGroupRecNum := digGroupDB^.currentrecnum;
    wrongFornKind   := FALSE;
    groupWasUsed    := FALSE;
    ResetTreatAsNew;
  END CreateNewGroupRecord;


  PROCEDURE CopyChannelRecords(newGroup : DTConfig.GroupNameType);
    (**** Move CopyChannelRecords to PDSTable? *)
    (* The reason why we copy the channel records directly from the *)
    (* channel database instead of waiting for a save command to write *)
    (* them from the table, is that there may be fields in the database *)
    (* which are not in the table. For example, in analysis setup mode, *)
    (* the display height field is not in the table. *)
    VAR
      holdRecs : VirtArrays.VirtualArray;
      chan     : CARDINAL;
      tempAdr  : SYSTEM.ADDRESS;
      tempSize : CARDINAL;
      dumBool  : BOOLEAN;
      recSize  : CARDINAL;
      chanUsed : ARRAY PassTypes.ChannelRange OF BOOLEAN;

  BEGIN
    (* Read all records for this group into a virtual array. *)
    (* Note: We even read when chan > largestChanPermitted here, *)
    (* because the user should be explicitly responsible for deletions. *)
    VirtArrays.New( holdRecs, PassTypes.MaxChanNum);
    recSize := digChanDB^.length;
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      chanUsed[chan] := PDSTable.InFile( chan);
      IF chanUsed[chan] THEN
        ReadChanRec( PDSTable.FileRec( chan));
        VirtArrays.PutAdr( holdRecs, chan, digChanDB^.currentrec,recSize);
      END; (* if chanUsed *)
    END; (* for chan *)
    PDSTable.ResetTableLists;
    (* Now write new records to the database, with changed group numbers. *)
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      IF chanUsed[chan] THEN
        AppendBlankChanRec;
        dumBool := VirtArrays.GetAdr( holdRecs, chan, tempAdr, tempSize);
        LowLevel.Move( tempAdr, digChanDB^.currentrec, recSize);
        ReplaceChanField( C_GroupName, newGroup );
        WriteChanRec( TRUE);
        PDSTable.LoadRow( chan, chanFileHead, digChanDB^.currentrecnum);
          (* this could be done more efficiently, because the table is *)
          (* already set except for group number, but this is probably *)
          (* a useful check against corruption or confusion, at least *)
          (* for now. *)
      END; (* if chanUsed *)
    END; (* for chan *)
    VirtArrays.Dispose( holdRecs);
  END CopyChannelRecords;



BEGIN (* procedure NewGroup *)
  modelGroupHere := groupInTable;      (* save for CreateNewGroupRecord *)
  originalGroupWasUsed := groupWasUsed;
  IF groupInTable THEN
    IF EditChangesWereMade() THEN
      PassError.MessageBox3(
      "You cannot make a new group when the table has changes which have ",
      "not been saved. Before you can make a new group, you must either Save ",
      "the group in the table, or Clear the table and Load the group again");
      RETURN;
    END;
  ELSIF PassOptions.OPT.userAuthorizeLevel < PassOptions.Maintenance THEN
    PassError.MessageBox2(
    "In order to create a new group which is not modeled after an existing ",
    "group, you must have Maintenance authorization level");
    RETURN;
  END; (* if groupInTable *)
  IF wrongFornKind AND NOT ConfirmChangeFornKind() THEN
    RETURN;
  END; (* if NOT *)
  IF newGroupNumberPlease THEN
    IF NOT GetNextAvailableGroupNumber() THEN
      RETURN;
    END;
  ELSIF NOT BumpAnalGroupName() THEN
    RETURN;
  END;
  groupIsDigi := newGroupNumberPlease;
  CreateNewGroupRecord;      (* sets groupWasUsed *)

  IF PDSTable.nRowsInTable = 0 THEN
    possibleChange := TRUE;
    groupHasSavedChannels := FALSE;
    groupInTable := TRUE;
    AddChannel;
    IF PDSTable.nRowsInTable = 0 THEN
      RETURN;   (* rows of table are still all empty, though group exists. *)
    END; (* if PDSTable.nRowsInTable *)
  ELSE
    PassError.PleaseWait1("Creating new group and channel database records");
    CopyChannelRecords( thisGroupName); (* identical except group numbers. *)
    groupHasSavedChannels := TRUE;
    possibleChange := FALSE;
    significantChange := FALSE;
    EmptyAndRefillTableFrame;
      (* to revise authorization access, and check if new recs corrupt. *)
  END; (* if originalGroupWasUsed *)
  IF NOT autoNewAnal THEN
    MakeTableImage;
    DbaseTable.ZoomOnTableField( channelTable,1,fieldSeqInChanFile[C_GroupName]);
  END;
  RETURN;
END NewGroup;


PROCEDURE OKtoChangeGroupData() : BOOLEAN;
  (* protects against a previously used group being accidentally edited. *)
  (* But won't ask the same question repeatedly. *)
BEGIN
  IF groupUsedWarningOverridden OR NOT groupWasUsed OR modeIsGenV THEN
     (* no worry, fields protected.*)
    RETURN TRUE;
  END;

  (* If the user permits this change, then don't ask again until Save: *)
  groupUsedWarningOverridden := PassError.AskYesNo(
 "This group was used in a previous session. Any change to the group, or its ",
 "re-use, may damage that session's data. Do you want to continue anyway?");
  RETURN groupUsedWarningOverridden;
END OKtoChangeGroupData;


PROCEDURE EditChannels( validation : BOOLEAN) : BOOLEAN;
  (* Allow user to edit the table, including zooming to linked records *)
  (* in subsidiary files. If "validation", then validate first, and *)
  (* only edits if validation fails. *)
  VAR
    ok : BOOLEAN;
    frameChanged : BOOLEAN;
    abandon : BOOLEAN;
BEGIN
  IF PDSTable.nRowsInTable = 0  THEN
    RETURN TRUE;
  ELSIF modeIsGenV OR validation OR OKtoChangeGroupData() THEN
    RestoreTableImage;
    (* in a crude hack, we recheck the command line option within
     ControlTable, if there is a validation error. Much better would
     be to pass autoNewAnal as a "no edit on error" parameter *)
    ok := DbaseTable.ControlTable( channelTable, NOT validation,
                                   frameChanged, abandon);
    IF NOT ok AND autoNewAnal THEN
      RETURN FALSE; (* hasty retreat *)
    END; (* if *)
    (* Did the user actually do anything? *)
    IF frameChanged THEN
      IF abandon THEN
        PassError.PleaseWait1( "Removing edit changes");
        EmptyAndRefillTableFrame;
      ELSE
        PDSTable.UpdateDataListsFromTable( channelTable );
        possibleChange := TRUE;
        DbaseTable.ResetFrameChanged( channelTable );
      END; (* if abandon *)
    END; (* if frameChanged *)
    MakeTableImage;
    RETURN ok;
  END; (* if PDSTable.nRowsInTable *)
  RETURN FALSE;
END EditChannels;


PROCEDURE ReadChannelNumber
          ( VAR chan       : CARDINAL;         (* out - channel number *)
                frameName  : ARRAY OF CHAR;    (* frame to set default in *)
                defChan    : CARDINAL          (* default channel num.*)
                ) : BOOLEAN;
  (* get the frame to display, set default value, pick up actual value *)
  (* read the channel number from the menu frame. *)
  (* Pops the menu frame when done. CAREFUL! ****)
  VAR
    nextFrame : ScrnTypes.AFrameName;         (* returned by ControlFrame *)
BEGIN
  DspFiles.ReadDisplayFrame( dispFile, menuFrame, frameName );
  Frames2.SetCardinalField( menuFrame, ChanNumFrameField, defChan );
  (* process frame *)
  InputManager.ControlFrame( menuFrame, 0, '', TRUE, nextFrame );
  IF PosUtils.EqualVal( nextFrame, ScrnTypes.SubmitInput ) OR
     PosUtils.EqualVal( nextFrame, ScrnTypes.ContinueInput)
  THEN
    chan := Frames2.GetCardinalField( menuFrame, ChanNumFrameField);
    RETURN TRUE;
  END; (* if nextFram *)
  RETURN FALSE;
END ReadChannelNumber;


PROCEDURE DefaultDelChan( VAR chan : CARDINAL) : BOOLEAN;
  (* returns the last (highest) channel # used - default for delete chan *)
  VAR
    ch : CARDINAL;
BEGIN
  FOR ch := recentChan TO PassTypes.MinChanNum BY -1 DO
    IF PDSTable.InTable( ch)  THEN
      chan := ch;
      RETURN TRUE;
    END; (* if *)
  END; (* for ch *)
  FOR ch := PassTypes.MaxChanNum TO recentChan + 1 BY -1  DO
    IF PDSTable.InTable( ch)  THEN
      chan := ch;
      RETURN TRUE;
    END; (* if *)
  END; (* for *)
  RETURN FALSE;
END DefaultDelChan;


PROCEDURE DefaultAddChan(VAR chan : CARDINAL) : BOOLEAN;
  (* Find a free channel to use as a default for add channel command *)
  VAR
    ch : CARDINAL;
BEGIN
  FOR ch := recentChan TO largestChanPermitted DO
    IF NOT PDSTable.InTable( ch)  THEN
      chan := ch;
      RETURN TRUE;
    END; (* if *)
  END; (* for ch *)
  FOR ch := Numbers.Min(recentChan, largestChanPermitted)
            TO PassTypes.MinChanNum BY -1 DO
    IF NOT PDSTable.InTable( ch)  THEN
      chan := ch;
      RETURN TRUE;
    END; (* if *)
  END; (* for ch *)
  RETURN FALSE; (* No channels free *)
END DefaultAddChan;


PROCEDURE DelChannel;
  VAR
    usedChan, chan, frameRow : CARDINAL;
BEGIN
  WHILE DefaultDelChan( usedChan) AND OKtoChangeGroupData() AND
        ReadChannelNumber( chan, DelWhichChanName, usedChan)
  DO
    IF (chan <= PassTypes.MaxChanNum) AND PDSTable.InTable( chan) THEN
      PDSTable.DeleteOneRow( chan );
      recentChan := chan;
      possibleChange := TRUE;
      frameRow := PDSTable.FrameRowForRowID( chan );    (* 0-based index *)
      DbaseTable.DelRowInFrame( channelTable, frameRow );(* 0-based proc *)
      MakeTableImage;
    END; (* if PDSTable.InTable *)
  END; (* while *)
END DelChannel;



PROCEDURE AddChannel;
  (* Now assumes that a group is already in the table. *)
  VAR
    freeChan, chan : CARDINAL;
    frameRow, startSeqField : CARDINAL;
    chanString : DbaseDictionary.AnyFieldType;

  PROCEDURE AddEmptyChannel;
    (* add channel to table, as part of current group. *)
  BEGIN
    PDSTable.AddEmptyRow( chan, nFields );
    PDSTable.TableFieldReplace( chan, fieldSeqInChanFile[C_GroupName],
                                thisGroupName );
    PDSTable.TableFieldReplace( chan, fieldSeqInChanFile[C_AdChan], chanString);
  END AddEmptyChannel;

BEGIN
  WHILE DefaultAddChan( freeChan) AND OKtoChangeGroupData() AND
        ReadChannelNumber( chan, AddWhichChanName, freeChan) DO
    IF (chan <= largestChanPermitted) AND NOT PDSTable.InTable( chan) THEN
      ChanNumToString( chan, chanString);
      AddEmptyChannel;
      frameRow := PDSTable.FrameRowForRowID( chan);    (* 0-based index *)
      DbaseTable.AddRowToFrame( channelTable, frameRow, TRUE, startSeqField );
                                             (*0-base*)
      (* set both group and channel fields in the chan just added *)
      (**** Assumes group in column 1, channel in column 2 of table: *)
      Frames2.FrameFieldReplace( tableFrame, startSeqField, thisGroupName );
      Frames2.FrameFieldReplace( tableFrame, startSeqField+1, chanString );

      DbaseTable.MarkRowInFrame( channelTable, chan );(*for cursor position*)
      recentChan := chan;
      possibleChange := TRUE;
      MakeTableImage;
    END; (* if *)
  END; (* while *)
END AddChannel;


PROCEDURE SaveChannels(justSaving : BOOLEAN) : BOOLEAN;
  (* If table is validated, save all channels to file & return TRUE. *)
  (* If not validated, check whether to save, and return FALSE in any case. *)
  (* justSaving is false if this is called as part of Use or Test. *)
  VAR
    validated : BOOLEAN;               (* whether data are ok. *)
    chan : PassTypes.ChannelRange;

  PROCEDURE ValidateTable() : BOOLEAN;
    (* checks that table is not empty, that required fields are filled in. *)
    (* Also checks that sample frequency is reasonable. *)
    VAR
      chanNum, rowNum : CARDINAL;
  BEGIN
    IF NOT EditChannels( TRUE) THEN
      RETURN FALSE;
    END; (* if NOT *)
    IF PDSTable.nRowsInTable = 0 THEN
      PassError.MessageBox2(
          "You cannot save a group that has no channels. You may ",
          "Clear it from the table, then Purge it from the disk if you want");
      RETURN FALSE;
    END;  (* if PDSTable.nRowsInTable *)
    (* great delays are possible here; tell the user to be patient *)

    PassError.PleaseWait1("Validating channel data before saving");
    rowNum := 0;
    PassError.DisplayCountMsg( "Checking channel","","");
    FOR chanNum := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      IF PDSTable.InTable( chanNum ) THEN
        PassError.DisplayCount( chanNum);
        IF (chanNum > largestChanPermitted) AND NOT modeIsGenV THEN
          PassError.MessageBox3(
          "Only channel numbers 0 to 15 are permitted, except in Foreign ",
          "digitized data files. You should either set the Foreign file ",
          "option before beginning setup, or delete channels from the table");
          RETURN FALSE;
        END; (* if chanNum *)
        (* The following call, the first time around, will look up not only *)
        (* info from the first channel, but also from the group. *)
        (* Also, after the last call, it will do overall validation. *)
        INC(rowNum);           (* 1-based index *)
        IF NOT PDSLinks.ValidateARow( chanNum, rowNum)
        THEN
          PassError.StopWaitingPlease; (* usually but not always redundant. *)
          RETURN FALSE;
        END; (* if NOT *)
      END; (* if PDSTable.InTable *)
    END; (* for chanNum *)
    IF rowNum # PDSTable.nRowsInTable THEN
      HALT;
    END; (* if rowNum *)
    PassError.StopWaitingPlease;
    RETURN (PDSLinks.ValidateAfterChannels());
  END ValidateTable;


BEGIN (* procedure SaveChannels *)
  groupUsedWarningOverridden := FALSE;   (* Issue warning before Save *)
  IF NOT groupInTable OR NOT OKtoChangeGroupData() THEN
    RETURN FALSE;
  END; (* if NOT *)
  (* ValidateTable reads through all required/known fields in all channels. *)
  IF PassBegEnd.CheckForPirate() THEN PassError.Corruption; END;
  validated := ValidateTable();
  IF NOT validated AND autoNewAnal THEN
    RETURN FALSE; (* beat a hasty retreat *)
  END;
  IF validated OR
      PassError.AskYesNo( "This group of channels cannot be used until they ",
                "are corrected. Do you want to save them now anyway?")
  THEN
    (* save the group whether or not it was validated. *)
    (* put out a soothing message as the disk grinds away. *)
    PassError.PleaseWait1("Saving channel and group data to database files");
    groupHasSavedChannels := FALSE;
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      IF PDSTable.InTable( chan ) THEN
        groupHasSavedChannels := TRUE;
        (* make sure row has REALLY changed *)
        IF PDSTable.VerifyTableRowChanged( chan ) THEN
          (* write channel to file, either replacing or as new record: *)
          PDSTable.UpdateFileFromList( chan,chanFileHead,digChanDB,digChanDBX);
        END; (* if PDSTable.VerifyTableRowChanged *)
      ELSIF PDSTable.InFile( chan ) THEN
        (* delete record from file, since it is no longer in the table: *)
        IF modeIsGenV THEN HALT; END;  (* assertion *)
        ReadChanRec( PDSTable.FileRec( chan ));
        DeleteChanRec;
        PDSTable.SetInFile( chan, FALSE );
      END; (* if PDSTable.InTable *)
    END; (* for chan *)
    (* Update group file variables that may have changed *)
    (**** Note that the group record, if edited, will already have been *)
    (***  written to disk.  This is inconsistent with digchan handling. *)
    IF NOT modeIsGenV THEN
      DBMisc.PutDBCardinal( digGroupDB, fieldNumInGroupFile[G_NumChans],
                            PDSTable.nRowsInTable );
      DBMisc.PutDBCardinal( digGroupDB, fieldNumInGroupFile[G_NumSubj],
                            DTConfig.COI.NumSubjectsInGroup );
      WriteGroupRec( FALSE);
    END;

    significantChange := FALSE;
    possibleChange    := FALSE;
  END; (* if validated *)
  IF NOT validated THEN
    editRequested := TRUE;
  END;
  RETURN validated;
END SaveChannels;



PROCEDURE MakeCurrentDateTimeString( VAR str : ARRAY OF CHAR);
  VAR
    dateTimeNow : TimeDate.Time;
BEGIN
  TimeDate.GetTime( dateTimeNow);
  TimeDate.TimeToString( dateTimeNow, str);
END MakeCurrentDateTimeString;


PROCEDURE UpdateGroupRecord( str : ARRAY OF CHAR);
  (* Put the given string into the date/time field of the group record, *)
  (* and save the group record to disk *)
BEGIN
  IF digGroupDB^.currentrecnum # thisGroupRecNum THEN
    ReadGroupRec( thisGroupRecNum);
  END; (* if digGroupDB^.currentrecnum *)
  ReplaceGroupField( G_DateTime, str);
  WriteGroupRec( FALSE);
END UpdateGroupRecord;


PROCEDURE MarkGroupRecordAsUsed;
  (* put current date and time into group record. *)
  VAR
    dateTimeString : DateTimeStringType;
BEGIN
  MakeCurrentDateTimeString( dateTimeString);
  UpdateGroupRecord( dateTimeString);
END MarkGroupRecordAsUsed;


PROCEDURE ResetUsedGroup;
  (* put "PENDING" into group record instead of date and time. *)
BEGIN
  IF groupWasUsed THEN
    UpdateGroupRecord( DatePendingString);
    groupWasUsed := FALSE;
    ResetTreatAsNew;
    PassError.PleaseWait1( "Removing edit protection");
    EmptyAndRefillTableFrame;          (* to make fields accessible *)
  END; (* if groupWasUsed *)
END ResetUsedGroup;



PROCEDURE ProcessFileNames( chan : PassTypes.ChannelRange; row : CARDINAL)
          : BOOLEAN;
  (* Creates output filenames (if any) for dig and analysis files. *)
  (* Open a channel info output file, and write the table info to it. *)
  (* This info is ASCII, indented for each level of linking/zooming. *)
  (* If a digitization file is being saved, copy this same info to that *)
  (* file, followed by ^Z, then nulls, then ^Z *)
  CONST
    ControlZ = 32C;
    ChanStringLength = 2;
    (* Distance (FROM END of filename) of the group letter: *)
    GroupLetterPos = ChanStringLength + FileExtensionLength + 1;
  VAR
    handle : CARDINAL;
    groupString : DTConfig.GroupNameType;
    chanString, chanStr : ARRAY [0..ChanStringLength] OF CHAR;
    erms    : StringIO.ErrorMessage;
    fileNameInUse : PassTypes.LongFileName;
    reanPos : CARDINAL;      (* index in dig file name of reanalysis letter *)
    errMsg  : ARRAY [0..16] OF CHAR;   (* identifies the location of an err *)
    CTI : DTChannels.ChannelTempInfoType;


  PROCEDURE AssembleFileNames
            ( VAR pathThenName : ARRAY OF CHAR;  (* in(path)/out(full fname) *)
                  groupName    : ARRAY OF CHAR;  (* in *)
                  chanName     : ARRAY OF CHAR;  (* in *)
                  extension    : ARRAY OF CHAR   (* in *)
            );
    (* Assembles 2 copies of a path/filename by appending the given info *)
    (* to the given pathname, then copying the result to fileNameInUse. *)
  BEGIN
    StrEdit2.Concat4( pathThenName, groupName, chanName, extension,
                      fileNameInUse);
    M2Strings.Assign( fileNameInUse, pathThenName);
  END AssembleFileNames;


  PROCEDURE HeaderError( erms : StringIO.ErrorMessage ) : BOOLEAN;
    (* Displays error message and returns TRUE if error. *)
    (* Error message will use variable fileNameInUse *)
    VAR
      errStr : ARRAY [0..80] OF CHAR;
      erms2  : StringIO.ErrorMessage;
  BEGIN
    IF erms = StringIO.NoError THEN
      RETURN FALSE;
    END; (* if erms *)
    StringIO.ErrorMsgToStr( erms, errStr);
    PassError.MessageBox3( errStr, ": while trying to write file ",
                           fileNameInUse);
    IF handle # 0 THEN
      erms2 := FileIO.CloseHandle( handle);
    END;
    RETURN TRUE;
  END HeaderError;


  PROCEDURE FillOutputBlock( VAR eofPtr : CARDINAL) : BOOLEAN;
    (* Create a filler block: all nulls except starting & final Control-Z's.*)
    (* Write it after the header, to a block boundary. *)
    (* Returns the end of file pointer, after the filler block is written. *)
    VAR
      hFiller : VStorage.MemHandle;
      pFiller : POINTER TO ARRAY [0..9999] OF CHAR;
      fillSize: CARDINAL;
  BEGIN
    FileIO.SetFilePtr( handle, FileIO.FromEnd, 0L);
    (* fillsize will be at least 1. *)
    fillSize := DTConfig.COI.DigFileBufSize -
                VAL(CARDINAL, FileIO.GetFilePtr(handle)) MOD
                DTConfig.COI.DigFileBufSize;
    IF (NOT VStorage.AllocMem( hFiller, fillSize )) THEN
      RETURN( FALSE );                           (* not enough memory *)
    END; (* if  NOT VStorage.AllocMem *)
    pFiller := VStorage.LockMem( hFiller );
    LowLevel.Fill( SYSTEM.ADR(pFiller^), fillSize, 0);
    pFiller^[0]          := ControlZ;
    pFiller^[fillSize-1] := ControlZ;

    erms := FileIO.BlockWrite( handle, SYSTEM.ADR(pFiller^), fillSize );
    VStorage.UnLockMem( hFiller );
    VStorage.DeallocMem( hFiller, fillSize );
    eofPtr := VAL(CARDINAL, FileIO.GetFilePtr(handle));
    RETURN NOT (HeaderError(erms) OR HeaderError( FileIO.CloseHandle(handle)))
  END FillOutputBlock;


  PROCEDURE CloseInfoFile() : BOOLEAN;
  BEGIN
    RETURN NOT HeaderError( FileIO.CloseHandle( handle))
  END CloseInfoFile;

  PROCEDURE ReplaceCTI;
    (* put the modified ChanTemp info back where it came from. *)
    (* This must be called before any successful (TRUE) return from *)
    (* ProcessFileNames. *)
  BEGIN
    DTChannels.PutChanTemp( chan, CTI);
  END ReplaceCTI;


BEGIN (* procedure ProcessFileNames *)
  (* Start to assemble the components of the filenames GGGGGCC.XXX *)
  (* leading blanks must be turned into zeroes here. *)
  groupString := thisGroupName;
  StrEdit.ReplaceStr( " ", "0", groupString );
  StrEdit2.CardinalToZeroStr( chan, ChanStringLength, chanString);
  (* create the error message - channel string format slightly different *)
  StrConv.CardinalToStr( chan, 2, chanStr);    (* used in error messages *)
  M2Strings.Concat( " in channel ", chanStr, errMsg);

  DTChannels.GetChanTemp( chan, CTI);  (* be sure to call ReplaceCTI later! *)
  CTI.digFileHeadEnd := 0;   (* will only be set for digitization. *)
  (* note: no extension wanted on smooFileName; append it when needed. *)
  AssembleFileNames( CTI.smooFileName, groupString, chanString, "");
  (* Create analysis output filename for use only at run time. *)
  AssembleFileNames( CTI.analFileName, groupString, chanString, "");
  (* (Side effect: fileNameInUse is now set, to be used below: *)

  StrEdit.Append( CTI.analFileName, AnalDBFExtension);

  handle := 0;

  (* If we are in reanalysis, and this channel is not being reanalyzed,
     then no CHI file is needed.
  *)
  IF modeIsDigi OR
     (NOT modeIsGenV AND DTChannels.CHI.ChannelInfo[chan].OCH.doAnalysis)
  THEN
    (* Create .CHI (channel info) output file. *)
    (* Finish assembling the analysis info filename, then create the file. *)
    StrEdit.Append( fileNameInUse, AnalInfoExtension);
    IF HeaderError(FileModes.CreateWithMode( handle, fileNameInUse,
                                   FileModes.RWAccess + FileModes.ShareNone))
    THEN
      RETURN FALSE;
    END;
    PassReport.WriteReg( handle);
    IF NOT DbaseTable.DumpRowToFile( channelTable, row, handle, errMsg ) THEN
      (* undo effects of the Use command *)
      groupWasUsed := TRUE;            (* fake out Reset *)
      ResetUsedGroup;
      (* tell user what to do to get out of it *)
      PassError.MessageBox2(
        "You must fix this group by editing before it can be Used - ",
        "Use command cancelled" );
      RETURN FALSE;                    (* effect: abort use *)
    END;
    (* If digi mode, don't close CHI file yet: will copy it to DIG soon. *)
    IF NOT modeIsDigi AND NOT CloseInfoFile() THEN
      RETURN FALSE;
    END; (* if NOT *)
  END;

  IF PosUtils.IsBlank( CTI.digFileName) THEN
    ReplaceCTI;
    RETURN CloseInfoFile();           (* No digfile path, so no dig file. *)
  END;

  IF NOT PosUtils.IsBlank(PassOptions.OPT.foreignFile) THEN
    (* no validation for now; later do more. (PDSLinks checked digpath). *)
    ReplaceCTI;
    RETURN TRUE;
  END;

  (* TmpFile to guard against accidental overwriting of existing dig files. *)
  AssembleFileNames( CTI.digFileName, groupString, chanString, TmpFileExtension);

  IF modeIsDigi THEN
    (* Dig output file requested, so copy the info file to it as a header,
      then pad the header so dig data starts at even block boundary.
    *)
    FileIO.SetFilePtr( handle, FileIO.FromStart, 0L);
    IF HeaderError(Drectory.CopyFile( handle, fileNameInUse))
      OR NOT CloseInfoFile()
        (* we use FindFile to ensure that the filename is fully expanded: *)
      OR HeaderError(FileModes.FindWithMode( handle, CTI.digFileName, "",
                    FileModes.RWAccess + FileModes.ShareNone))
      OR NOT FillOutputBlock( CTI.digFileHeadEnd)
    THEN
      RETURN FALSE;
    END;
  ELSE
    (* Reanalysis mode, so there will be no dig output file; instead,
      filename must be set up to reread existing dig file. So change
      the last letter of the group in the dig filename.
    *)
    reanPos := M2Strings.Length(CTI.digFileName) - GroupLetterPos;
    CTI.digFileName[ reanPos] := "A";
  END;

  ReplaceCTI;
  RETURN TRUE;
END ProcessFileNames;


PROCEDURE AcceptChans(testing : BOOLEAN) : BOOLEAN;
  (* Perform the "Use" command. *)
  (* Validate & save channels; prepare channel info for digitization. *)
  (* If testing, does not stamp group with date and time. *)
  VAR
    chan  : PassTypes.ChannelRange;
    row   : CARDINAL;
    dumbool : BOOLEAN;
BEGIN
  IF NOT SaveChannels(FALSE) THEN
    RETURN FALSE;        (* table invalid; it may have been saved, though. *)
  END;
  (* tell the user what's going on that's taking so long *)
  IF modeIsGenV THEN
    PassError.PleaseWait1("Checking data files");
  ELSE
    PassError.PleaseWait1( "Initializing digitization and/or PAN output files");
    IF NOT testing THEN
      MarkGroupRecordAsUsed;
    END;
  END;
  (* copy the two date/time fields to COI: *)
  dumbool := DateGroupWasUsed( DTConfig.COI.AnalDateTime);
  IF testing AND modeIsDigi THEN
    DTConfig.COI.SleepDateTime := "(testing)";
  ELSIF NOT CheckSleepDateTime(DTConfig.COI.SleepDateTime, DTConfig.COI.ClockTimeSecs)
  THEN
    editRequested := TRUE;
    RETURN FALSE;
  END;
  DTConfig.COI.Testing := testing;
  row := 0;
  PassError.DisplayCountMsg("Initializing data files for channel","","");
  FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
    IF PDSTable.InTable( chan ) THEN
      PassError.DisplayCount( chan);
      INC(row);                                (* 1-based index *)
      IF NOT ProcessFileNames( chan, row) THEN
        RETURN FALSE;      (* output error on DIG file. *)
      END;
    END;
  END;

  PassError.StopWaitingPlease;
  (* Save the digitization setup parameters to the MailBox for use. *)
  PDSLinks.SaveSetupInfoForUse;
  RETURN TRUE;
END AcceptChans;



PROCEDURE ViewData;
(* Allow user to view screen without interference of TableMenu *)
BEGIN
  (* remove the table menu from the screen *)
  RestoreTableImage;
  ControlUtils.InputConst( menuFrame, ViewDataBottomName);
END ViewData;


VAR
  menuFrameName : ScrnTypes.AFrameName;(* used only in TableMenu & CommandIs *)

PROCEDURE TableMenu;
  (* Implements exclusions of menu items based on setup mode, user auth
     level, whether group was used, whether table is empty, etc.

  To make any changes, just modify the set constants below.
  If any set constants are added, must add a corresponding line in DoExclusions.
  *)
  TYPE
    ExclusionCondition = (
      emp,    (* empty table. *)
      digAn,  (* digitization group during analysis setup *)
      wrong,  (* wrong type of group loaded e.g. wrong foreign, or anal group
                 in dig setup mode. (allowed in maint/danger.) *)
      brow,   (* browse auth *)
      normU,  (* normal auth, group was used earlier *)
      normT,  (* normal auth, group used today. *)
      normN,  (* normal auth, group not used. *)
      maintU, (* maint auth, group was used. *)
      maintN, (* maint auth, group not used. *)
      dangU,  (* danger auth, group was used. *)
      dangN   (* danger auth, group not used. *)
      );
    XSet = SET OF ExclusionCondition;

(* The following are the conditions under which each of the following commands
   will be excluded from the menu (identified by the first letters of command.)
   Note that Quit, Load are never excluded.
   Browse, Clear, View
   New group number number
   Make new analysis group
   Add/Delete channel
   Edit, Save
   Test, Use
   Purge
   Reset
*)
CONST
BCVx=XSet{emp};
Nx  =XSet{                brow};
Mx  =XSet{emp,      wrong,brow};
ADx =XSet{emp,      wrong,brow,normU,normT,      maintU};
ESx =XSet{emp,digAn,      brow,normU,normT};
TUx =XSet{emp,digAn,wrong,brow,normU,normT,      maintU,       dangU};
Px  =XSet{                brow,normU,normT,normN};
Rx  =XSet{emp,digAn,wrong,brow,normU,      normN,       maintN,      dangN};


  PROCEDURE DoExclusions;
  BEGIN
    Exclude( "BCV",  BCVx );
    Exclude( "N"  ,  Nx   );
    Exclude( "M"  ,  Mx   );
    Exclude( "AD" ,  ADx  );
    Exclude( "ES" ,  ESx  );
    Exclude( "TU" ,  TUx  );
    Exclude( "P"  ,  Px   );
    Exclude( "R"  ,  Rx   );
  END DoExclusions;


  VAR
    digiOrAnal, digGroupAnalMode, wrongClassToUse : BOOLEAN;
    exclusions : ARRAY [0..30] OF CHAR;

  PROCEDURE Exclude( str : ARRAY OF CHAR; conditionsToExclude : XSet);
    (* exclude all chars of str if any indicated states exist. *)
    VAR
      zap : BOOLEAN;

    PROCEDURE Check( state : ExclusionCondition);
      (* force exclusion if a particular state's column is marked. *)
    BEGIN
      zap := zap OR (state IN conditionsToExclude);
    END Check;

  BEGIN
    zap := FALSE;

    IF NOT groupInTable THEN                     Check( emp);
    END;

    IF wrongClassToUse THEN                      Check( wrong);
    END;

    IF digiOrAnal THEN
      IF digGroupAnalMode THEN                   Check( digAn);
      END;

      CASE PassOptions.OPT.userAuthorizeLevel OF
          PassOptions.Browse :                   Check( brow);
        | PassOptions.Normal :
            IF NOT groupWasUsed THEN             Check( normN);
            ELSIF groupWasUsedToday THEN         Check( normT);
            ELSE                                 Check( normU);
            END;
        | PassOptions.Maintenance :
            IF NOT groupWasUsed THEN             Check( maintN);
            ELSE                                 Check( maintU);
            END;
        | PassOptions.Danger :
            IF NOT groupWasUsed THEN             Check( dangN);
            ELSE                                 Check( dangU);
            END;
        ELSE
          HALT;
      END; (* case  *)
    END; (* if digiOrAnal *)
    IF zap THEN
      StrEdit.Append( exclusions, str);
    END; (* if zap *)
  END Exclude;

BEGIN (* procedure TableMenu *)
  digiOrAnal := TRUE;
  digGroupAnalMode := FALSE;
  wrongClassToUse  := wrongFornKind;
  CASE PDSMode.digsMode OF
      PDSMode.SetupDigi :
        menuFrameName := ChannelMenuFrameName;
        IF NOT groupIsDigi THEN
          wrongClassToUse := TRUE;
        END; (* if NOT *)
    | PDSMode.SetupAnal :
        digGroupAnalMode := groupIsDigi AND
                   (PassOptions.OPT.userAuthorizeLevel < PassOptions.Danger);
        menuFrameName := ReAnalMenuFrameName;
    | PDSMode.SetupForn :
        menuFrameName := FornMenuFrameName;
    | PDSMode.SetupGenV :
      digiOrAnal := FALSE;
      menuFrameName := PGVChannelMenuFrameName;
  END; (* case  *)

  exclusions := "";
  DoExclusions;
  ScrnUtl2.Display( menuFrame, PreChannelMenuFrameName);
  Frames2.MenuWithExclusions( menuFrame, menuFrameName, exclusions);
END TableMenu;


PROCEDURE CommandIs( str : ARRAY OF CHAR) : BOOLEAN;
BEGIN
  RETURN PosUtils.Equal( str, menuFrameName);
END CommandIs;


PROCEDURE DigsTermProc;
BEGIN
  IF readyForTermProc THEN
    Frames3.DisposeKeepScreen( tableImage);
    PDSLinks.CleanupLists;
    DbaseDictionary.CloseDictionary( passDictionary);
    ScrnUtl2.CloseDisplayFrame( menuFrame);
  END; (* if readyForTermProc *)
END DigsTermProc;


PROCEDURE AutoMakeNewAnal(): BOOLEAN;
  VAR
    chan : CARDINAL;
    newAnalCode : DTChannels.AnalCodeType;
    chansToChange :  ARRAY [0..99] OF CHAR;
    testChan : ARRAY [0..15] OF CHAR;
    filterChans, changeThisChan : BOOLEAN;
BEGIN
  NewGroup(FALSE); (* not new group number - i.e. just new anal letter *)
  IF OsInterface.CheckCommandLineString( "/ANALCODE", newAnalCode ) THEN
    filterChans := OsInterface.CheckCommandLineString( "/CHANS", chansToChange );
    IF filterChans THEN
      StrEdit.CAPstr( chansToChange);
    ELSE
      changeThisChan := TRUE;
    END;
    FOR chan := PassTypes.MinChanNum TO PassTypes.MaxChanNum DO
      IF PDSTable.InFile( chan) THEN
        ReadChanRec( PDSTable.FileRec( chan));
        IF filterChans THEN
          GetChanField(C_Signal, testChan);
          StrEdit.CrunchBlanks(testChan);
          StrEdit.CAPstr(testChan);
          changeThisChan := PosUtils.Present(testChan, chansToChange);
        END;
        IF changeThisChan THEN
          ReplaceChanField( C_AnalCode, newAnalCode);
          WriteChanRec( FALSE); (* no need to re-index *)
        END;
      END; (* if channel exists in file *)
    END; (* for chan *)
    LoadGroup;
    RestoreTableImage; (* in case new anal code produces error during "Use" command *)
  END; (* if  newAnalCode specified *)
  RETURN TRUE
END AutoMakeNewAnal;


PROCEDURE DigSetup( (* vestigial *) overlaid : BOOLEAN);
  (* Do the digitization setup. *)
  VAR
    dumbool    : BOOLEAN;
BEGIN
  PassError.PleaseWait1("Checking identification and configuration databases");
  modeIsDigi := PDSMode.digsMode = PDSMode.SetupDigi;
  modeIsGenV := PDSMode.digsMode = PDSMode.SetupGenV;

  thisGroupName := "";

  autoNewAnal   := ((PDSMode.digsMode = PDSMode.SetupAnal) OR
                    (PDSMode.digsMode = PDSMode.SetupForn)) AND
                    OsInterface.CheckCommandLineString( "/FROMGROUP", thisGroupName );
  autoGroupName := autoNewAnal OR
                   OsInterface.CheckCommandLineString( "/USEGROUP", thisGroupName );
  IF autoGroupName THEN
    NormalizeGroupName( thisGroupName);
    DTConfig.TurnSwitch( FALSE);
  ELSIF DTConfig.Restore() THEN
    thisGroupName := DTConfig.COI.GroupName;     (* default for load. *)
    (* don't permit a non-A default group in digi setup mode. *)
    IF modeIsDigi AND (ORD(thisGroupName[ GroupNumPartLen ] ) > ORD('A')) THEN
      thisGroupName[GroupNumPartLen] := "A";
    END;
  END;

  readyForTermProc := FALSE;
  RTSMain.InstallTermProc( DigsTermProc);
  SavePMD.Install;           (* call after all term procs are installed. *)
  IF NOT OpenPassDict() THEN
    RETURN;
  END; (* if NOT *)
  tableFrame:= DspFiles.MainFrame;
  dispFile := tableFrame^.FromFile;
  ScrnTypes.InitDisplayFrame( menuFrame);
  menuFrame^.FromFile := dispFile;
  Initialize;
  IF autoGroupName THEN
    LoadGroup;
    dumbool :=
      groupInTable AND
      (NOT autoNewAnal OR AutoMakeNewAnal() ) AND
      AcceptChans(FALSE);
    RETURN;
  END; (* if autoGroupName *)
  LoadGroup;
  RestoreTableImage; (* in case no group was loaded. *)
  LOOP
    editRequested := FALSE;
    TableMenu;
    IF    CommandIs( AddChannelCommand)  THEN AddChannel;
    ELSIF CommandIs( DelChannelCommand)  THEN DelChannel;
    ELSIF CommandIs( ClearTableCommand ) THEN ClearTable;
    ELSIF CommandIs( LoadGroupCommand )  THEN LoadGroup;
    ELSIF CommandIs( BrowseCommand )     THEN BrowseData;
    ELSIF CommandIs( ViewDataCommand)    THEN ViewData;
    ELSIF CommandIs( PurgeGroupCommand)  THEN PurgeGroup;
    ELSIF CommandIs( NewGroupCommand)    THEN NewGroup(TRUE);
    ELSIF CommandIs( NewAnalGroupCommand)THEN NewGroup(FALSE);
    ELSIF CommandIs( EditChansCommand)   THEN editRequested := TRUE;
    ELSIF CommandIs( SaveChansCommand)   THEN dumbool := SaveChannels(TRUE)
    ELSIF CommandIs( ResetUsedGroupCommand) THEN ResetUsedGroup;
    ELSIF CommandIs( ChangeAuthLevelCommand) THEN ChangeAuthLevel;
    ELSIF CommandIs( AcceptChansCommand) AND AcceptChans(FALSE)  THEN EXIT;
    ELSIF CommandIs( TestChansCommand)   AND AcceptChans(TRUE)   THEN EXIT;
    ELSIF CommandIs( CancelCommand)      AND OKtoLoseTable(TRUE) THEN EXIT;
    END; (* if CommandIs *)
    RestoreTableImage;
    IF editRequested THEN
      dumbool := EditChannels(FALSE);
    END;
  END; (* loop  *)
  PassError.PleaseWait1("Finished with channel table setup. Cleaning up");
  DeleteGroupIfEmpty;
END DigSetup;


END PDSMain.
(* CRC = 42043;108 07 29 15 09 18 *)
