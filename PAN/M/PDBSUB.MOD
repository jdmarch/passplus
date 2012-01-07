IMPLEMENTATION MODULE PDBSub;
(*
System:     Pass Plus
Last Edit:  May 9, 1994 8:45 PM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Defines the various subdictionaries that are available in the
  Pass data dictionary.

Revision History:
  December 24, 1992 - new. Replaces unmaintainable duplicated constants
    in PassDigSetup and PassDicBuild.
  December 28, 1992 - separate enum values for each foreign mode.
  April 29, 1994 - Add enums: SummaryGroup, FornSummaryGroup, VisualParms, 
    CycTotParms, AutoSmoothParms.
    VisualParms, CycTotParms, AutoSmoothParms.
    New 1-letter dictionary codes Z,C,S added.
  May 9, 1994 - now want montage in all table modes, so can always look at 
    data even if set up for something different.

*)
  (*  A subdictionary is composed of numerous fields.
      Each field can have associated with it one or more 1-letter codes.
      Likewise, each subdirectory has a string of codes.
      A field is in the subdictionary if their code strings intersect.

      The meaning of the 1-letter codes is:

      (* Channel table dictionaries: *)
      A : common to all channel table sub dictionaries.
      N : common to all channel table native modes.
      F : common to all channel table foreign modes.

      D : Digitization Setup (Native only).
      R : Re-Analysis (Native only) (changes auth level for sensitive fields).

      M : fields for Montage display (now from chan table; soon from sum params).

      V : Output Var Selection only.

      (* Summary setup parameter dictionaries: *)
      Z : Visual scoring setup parameters.
      C : Cycle total setup parameters.
      S : Auto smooth setup parameters.
  *)


PROCEDURE GetCodes( which : SubDict; VAR codes : CodeString);
  (* For any subdictionary type, return string of codes which defines it. *)
BEGIN (* procedure GetCodes *)
  CASE which OF
    Digi    : codes := "ANDM" ;|
    Anal    : codes := "ANRM" ;|
    FornAnal: codes := "AFM"   ;|

    Smoo    : codes := "ANRMV"  ;|
    FornSmoo: codes := "AFMV"   ;|

    VisualParms     : codes := "Z";|
    CycTotParms     : codes := "T";|
    AutoSmoothParms : codes := "S";|

    (* The following will soon be obsolete, when montage gets specified
       not in the channel table but in the summary parameter screen:
       Actually 5/4 they are now identical to Anal and FornAnal, so
       are obsolete already.
    Disp    : codes := "ANRM" ;|
    FornDisp: codes := "AFM"  ;
    *)

  ELSE
    HALT;
  END; (* case which *)
END GetCodes; (* procedure *)

END PDBSub. (* implementation module *)
(* CRC = 16076; 94 05 09 20 45 28 *)
