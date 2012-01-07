IMPLEMENTATION MODULE DTDigFile;
(*
System:     PASS
Last Edit:  September 16, 1989 9:22 AM 
Author:     Jonathan March
Language:   Logitech Modula-2

Description: 
  Define the format of a record in a Digitization file.
  One record contains data (samples) from only one digitization channel.
  Each record is fixed length, but, because the data are compressed, contains
    a variable number of samples.
  Each record can be decompressed without reference to any other record.

Revision History:
 September 16, 1989 - empty implementation; the juice is in the DEF.
  
*)
END DTDigFile. (* implementation module *)


(*             *)(* CRC = 42131; 89 09 16 09 22 30 *)
