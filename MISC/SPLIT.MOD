(*
Title:    A simple file splitting utility - Split
LastEdit: 5/28/86 incorporate Parameter module.
          5/27/86 original
Author:   jd march
System:   Utilities
Short description:
Program reads a text file, splitting it into an arbitrary number of
consecutive output subfiles based on line count.
The parameters are the input filename, and (repeated) # of lines and
output filename.
         Two methods of parameter entry:
          a) Parameters entered at the prompts
             If there are no parameters on the command line, or
             too few parameters, the program will prompt for them
             and wait for the user input.
              C>m2 split filein.dat<cr>
              Text file splitting utility
              File to be split <in> filein.dat
              lines to copy <count> 200<cr>
              New subfile     <out> file1.dat<cr>
              200 lines copied 
              lines to copy <count> 300<cr>
              New subfile     <out> file2.dat<cr>
              280 lines copied.
              End of input file.
              C>
          b) Parameters on the command line in the same order.
             The parameters are displayed as in method a),
             after the program header.
                C>m2 split filein.dat 200 file1.dat 300 file2.dat <cr>
*)

MODULE Split;

FROM InOut IMPORT
  CloseInput,
  CloseOutput,
  Read,                                (* from data file *)
  Write,                               (* to data file *)
  Done,
  EOL,
  in;                                  (* data input file *)
FROM FileSystem IMPORT
  Again;                               (* replaces char in buffer *)
FROM Terminal IMPORT                   (* for user interface *)
  WriteString,
  WriteLn;
FROM CardinalIO IMPORT
  WriteCardinal;
IMPORT Parameter;



CONST DefaultExtension = "";           (* No default file extensions *)

VAR Ch:          CHAR;
  LinesToCopy,                         (* user input: # lines to copy *)
  LinesCopied: CARDINAL;               (* counts lines copied *)


BEGIN (* main of Split *)
  (* Write a program header message on terminal *)
  WriteString("Text File Splitting Utility");
  WriteLn;

  (* Handle program parameters:                                
     The following code will get the parameters from either the
     command line or from the prompts (terminated by <CR> or <space>)
  *)
  Parameter.InputFile("File to be split <", DefaultExtension);

  REPEAT  (* one loop for each output section *)
    Parameter.Cardinal("Lines to copy <count> ", LinesToCopy);
    Parameter.OutputFile("New subfile     <", DefaultExtension);

    LinesCopied:=0;
    LOOP (* copy characters until output full or input empty *)
      (* The reason why the read precedes the check of line count
         is so that if there is no more data in input file, then
         the user will not be asked to specify another output file.
      *)
      Read(Ch);                        (* read input data *)
      IF (NOT Done) OR (LinesCopied >=LinesToCopy)
      THEN EXIT END;                   (* end of this output file  *)
      Write(Ch);                       (* Else copy data to output *)
      IF Ch = EOL THEN INC(LinesCopied) END; 
    END (* loop of characters *);
    (* Save the extra character that was read *)
    Again(in);

    WriteCardinal(LinesCopied,0);
    WriteString(" lines copied.");
    WriteLn;
    CloseOutput;
  UNTIL in.eof;                        (* quit when input EOF *)
  CloseInput;
  WriteString("End of Input File");
  WriteLn;
END Split.
