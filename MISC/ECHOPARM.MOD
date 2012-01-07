MODULE EchoParm;
(*
System:     General utility
Last Edit:  October 7, 1989 7:00 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Echo the command line parameters to standard output.
  Differs from DOS echo in that no CRLF is generated after echo.
  Useful in generating temporary files from within batch files.

Revision History:
  October 7, 1989 - first draft
*)
FROM EnvironUtils IMPORT GetProgParams;
FROM StringIO     IMPORT outp, WriteStr;

VAR
  paramstr : ARRAY [0..80] OF CHAR;

BEGIN (* module EchoParm *) 
  GetProgParams( paramstr);
  WriteStr( outp, paramstr);
END EchoParm. (* module *)

