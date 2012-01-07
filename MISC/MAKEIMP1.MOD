MODULE MakeImport;
(*
System:			Programming tool
Last Edit:  September 11, 1986 6:24 PM
Author:			Jonathan March
Language:		Logitech Modula-2/86 Version 2

Description:	given the name of a Modula-2/86 .SYM file, this
program produces a text file containing a commented IMPORT list
including all the identifiers exported by the .DEF file which 
yielded the .SYM file. The default extension of the output file is
.IMP. The comments are either (* const *), (* type *), (* var *),
or (* procedure *). After the last identifier is a blank line.

The syntax is:
			M2 MAKEIMPO ntab1 ntab2 tabsize lasttab ntab3 infile outfile,
where ntab1 is the number of tabs to precede the IMPORT (suggest 1),
			ntab2 is the number of tabs to precede each identifier (suggest 2),
			tabsize is the tab spacing in the first part of each line,
			lasttab is the last evenly spaced tab location to pass before comments,
			tab3 is the number of additional tabs after lasttab before comments.
For example, if tabs are set at 3 5 7 ... 19 21 30 40 50 ..., then
the following would be appropriate values to make the comments all line
up at column 40:  M2 MAKEIMPO 1 2 2 21 2 infile outfile

Revision History:
	 September 10, 1986 - first draft
	 September 11, 1986 - specifiable setting of tabs on output.
	 September 11, 1986 - fix bug; when module imports, structure is complex;
	 		need to go search for export list.

*)
	IMPORT ASCII;
	IMPORT Terminal;
		
	FROM ErrorCode IMPORT
		SetErrorCode,			(* procedure	*)
		ExitToOS;					(* procedure	*)
	FROM FileSystem IMPORT
		File,							(* type		*)
		Length,						(* procedure	*)
		ReadNBytes,				(* procedure	*)
		done;						        	(* enumeration value -- NB: added by hand	*)
	FROM InOut IMPORT
		CloseOutput,			(* procedure	*)
		Write,						(* procedure	*)
		WriteLn,					(* procedure	*)
		WriteString;			(* procedure	*)
	IMPORT InOut;
	FROM Parameter IMPORT
		Cardinal,					(* procedure	*)
		InputFile,				(* procedure	*)
		OutputFile;				(* procedure	*)
	FROM Storage IMPORT
		ALLOCATE,					(* procedure	*)
		Available;				(* procedure	*)
	FROM SYSTEM IMPORT ADDRESS;


	(* the following constants refer to the structure of Logitech .SYM files:	*)	
	CONST
		StampOffset = 3;        	(* offset of date/time stamp	*)
		IDoffset		=	13;  	(* offset of module name		*)
		StringCode	=	22C;      	(* precedes any identifier string	*)
		WordCode		=	6C;       	(* precedes any word value		*)
		ExportCode	=	4C;       	(* precedes list of exported identifiers	*)
		ConstCode		=	5C;       	(* means next identifier is a constant, etc...	*)
		TypeCode		=	11C;
		ProcCode		=	20C;
		VarCode			=	17C;

	CONST
		LongestID		=	80;       	(* longest identifier expected by program	*)
		EOF = 32C;			        	(* control-Z	*)

	TYPE
		Buffer			=	ARRAY [0..0FFFEh] OF CHAR;
		BufferPointer = POINTER TO Buffer;
		BUFINDEX		= CARDINAL;


	PROCEDURE Tab(n : INTEGER);
	BEGIN (* procedure Tab *)
		REPEAT
			Write(ASCII.ht);
			DEC(n);
		UNTIL  n<=0;		        	(* always does at least 1 tab.	*)
	END Tab; (* procedure  *)


	PROCEDURE FatalError(str : ARRAY OF CHAR);
	BEGIN (* procedure FatalError *)
		Terminal.WriteString(str);
		Terminal.WriteLn;
		Terminal.WriteString("Program ending unsuccessfully");
		Terminal.WriteLn;
		Terminal.WriteLn;
		SetErrorCode(1);
		ExitToOS;
	END FatalError; (* procedure  *)

	
	PROCEDURE InvalidFile;
	BEGIN (* procedure InvalidFile *)
		FatalError("Not a valid SYM file");
	END InvalidFile; (* procedure  *)

(* allocates buffer and reads entire file into it, or program terminates.	*)
PROCEDURE ReadSmallFileIntoBuffer(VAR f : File;	(* in/out	*)
											VAR bp : BufferPointer;	(* out	*)
											VAR FileSize : CARDINAL);	(* out	*)
		VAR
			SizeHigh,
			ActuallyRead: CARDINAL;
	BEGIN (* procedure ReadSmallFileIntoBuffer *)
		Length(f, SizeHigh, FileSize);
		IF SizeHigh # 0
		THEN
			FatalError("Input file is too large to process (64 K maximum)");
		ELSIF NOT Available(FileSize)
		THEN
			FatalError("Not enough RAM memory available to process input file");
		END ; (* if SizeHigh *)
		ALLOCATE(bp, FileSize);
		ReadNBytes(f, bp, FileSize, ActuallyRead);
		IF (FileSize # ActuallyRead) OR (f.res # done)
		THEN
			FatalError("Error reading input file");
		END ; (* if FileSize *)
	END ReadSmallFileIntoBuffer; (* procedure  *)

	
	PROCEDURE CheckSymFile(bp : BufferPointer;	(* in	*)
										FileSize : CARDINAL);	(* in	*)
		VAR
			i : CARDINAL;

	BEGIN (* procedure CheckSymFile *)
		(* 	*) 
		FOR i:=0 TO 9 BY 3  DO
			IF bufptr^[i] # WordCode
			THEN InvalidFile
			END ; (* if bufptr *)
		END ; (* for i *)
		(* There must be a StringCode at IDoffset (name of module).	*)
		IF   (bufptr^[IDoffset-1] # StringCode)
		THEN InvalidFile
		END ; (* if bufptr *)
	END CheckSymFile; (* procedure  *)



	VAR
		bufptr : BufferPointer;
		ThisID, NextID, IDfound : BUFINDEX;
		IDlength,
		FileSize : CARDINAL;
		ExportStartPattern : ARRAY [0..2] OF CHAR;
		MoreExports : BOOLEAN;
		ntabs1, ntabs2, ntabs3 : [0..10];
		TabSize : [1..20];
		LastSmallTab : [1..90];


	(* Write an identifier in the buffer, starting with specified index pos,	*)
	(* and going until a terminating 0 is found.	*)
	PROCEDURE WriteIdent(BufIndex : BUFINDEX);
	BEGIN (* procedure WriteIdent *)
		WHILE bufptr^[BufIndex] # 0C DO
			Write(bufptr^[BufIndex]);
			INC(BufIndex);
		END ; (* while bufptr *)
	END WriteIdent; (* procedure  *)
	

	(* scan the buffer, starting at bufptr^[StartIndex], to find sequence	*)
	(* of characters starting at PatternArray[PatternOffset], of length	*)
	(* PatternLength. Program terminates if not found. Else returns index	*)
	(* in buffer where matching sequence was found.			*)
	PROCEDURE ScanBuf(StartIndex : BUFINDEX;		(* in	*)
										VAR PatternArray : ARRAY OF CHAR;	(* in	*)
										PatternOffset : CARDINAL;		(* in	*)
										PatternLength : CARDINAL;		(* in	*)
										ErrorMessage  : ARRAY OF CHAR)	(* in	*)
										: BUFINDEX;
		VAR
			i,
			TargetSize : CARDINAL;
	BEGIN (* procedure ScanBuf *)
		LOOP
			IF FileSize-PatternLength<=StartIndex-1
			THEN
				FatalError(ErrorMessage)
			END ; (* if TargetSize *)
			TargetSize:=FileSize-PatternLength-StartIndex+1;
			LOOP
				FOR i:=0 TO TargetSize-1  DO
					IF bufptr^[StartIndex+i]=PatternArray[PatternOffset]
					THEN
						INC(StartIndex,i);
						EXIT
					END ; (* if bufptr *)
				END ; (* for i *)
				FatalError(ErrorMessage)
			END ; (* loop  *)
							
			LOOP
				FOR i:=1 TO PatternLength-1  DO
					IF PatternArray[PatternOffset+i] # bufptr^[StartIndex+i]
					THEN			        	(* not a match, keep searching	*)
						INC(StartIndex);
						EXIT
					END ; (* if PatternArray *)
				END ; (* for i *)
				(* if we got through the FOR loop,then it matches. Return index.	*)
				RETURN StartIndex
			END ; (* loop  *)
		END ; (* loop  *)
	END ScanBuf; (* procedure  *)


	PROCEDURE FindTerminator(StartIndex : BUFINDEX) : BUFINDEX;
		VAR
			Terminator : CHAR;
	BEGIN (* procedure FindTerminator *)
		Terminator := 0C;
		RETURN ScanBuf(StartIndex, Terminator, 0, 1,
										"Input file is corrupted. String has no terminator");
	END FindTerminator; (* procedure  *)



BEGIN (* module	*) 
	(* determine tab settings	*)		     (* recommended value:	*)
	Cardinal("Number of tabs on IMPORT line       ", ntabs1);	(* 1	*)
	Cardinal("Number of tabs on identifier lines  ", ntabs2);	(* 2	*)
	Cardinal("Spacing of initial tabs             ", TabSize);	(* 2	*)
	Cardinal("Location of last initial tab needed ", LastSmallTab);	(* 21	*)
	Cardinal("Number of add'l tabs before comment ", ntabs3);	(* 2	*)

	(* open, read, and check input file. *)
	InputFile("Input symbol file ", "SYM");
	ReadSmallFileIntoBuffer(InOut.in, bufptr, FileSize);
	CheckSymFile(bufptr, FileSize);

	(* find the terminator of this module name	*)
	NextID := FindTerminator(IDoffset);

	(* locate the place where the name of this module is repeated	*)
	IDlength:= NextID - StampOffset + 1;
	NextID := IDlength + ScanBuf(NextID, bufptr^, StampOffset, IDlength,
										"Input file is corrupted; module name not repeated");


	
	(* locate start of export list	*) 
	ExportStartPattern[0] := 0C;
	ExportStartPattern[1] := ExportCode;
	ExportStartPattern[2] := StringCode;
	NextID:= 2 + ScanBuf(NextID, ExportStartPattern, 0, 3,
								"Module does not export any identifiers");

	(* open output file, and output "FROM xxxx IMPORT"	*)
	OutputFile("Output import text file", "IMP");
	Tab(ntabs1); WriteString("FROM ");
	WriteIdent(IDoffset);
	WriteString(" IMPORT");
	WriteLn;
	
	REPEAT
		(* Look for terminating 0 of exported identifier.			*) 
		(* The next ID (if any) will follow it, beginning with the StringCode 	*)
		ThisID:=NextID;
		NextID:=1 + FindTerminator(ThisID+2);
		IDlength:= NextID - ThisID;	(* includes StringCode and 0	*)
		MoreExports:= bufptr^[NextID] = StringCode;

		(* output the name of the exported identifier	*) 
		Tab(ntabs2); WriteIdent(ThisID+1);
		IF MoreExports
		THEN
			Write(",");
		ELSE
			Write(";");
		END ; (* if MoreExports *)
		(* output enough tabs to get past small tabs	plus 1 more tab stop *)
		Tab( (  INTEGER(LastSmallTab)-INTEGER(IDlength+1)  )
					DIV INTEGER(TabSize)
					- INTEGER(ntabs2) + INTEGER(ntabs3)
				);
		
		(* now look for the recurrence of the identifier that tells what	*)
		(* kind of identifier it is (i.e. not just a reference to it.)	*)
		IDfound:=ThisID;
		LOOP
			IDfound:=ScanBuf(IDfound + IDlength, bufptr^, ThisID, IDlength,
							"Identifier not defined or bug in this program.");
			CASE bufptr^[IDfound-1]  OF
					ConstCode :	WriteString("(* const"); Tab(2); EXIT
				|	TypeCode	:	WriteString("(* type"); Tab(2); EXIT
				|	ProcCode	:	WriteString("(* procedure"); Tab(1); EXIT
				| VarCode		:	WriteString("(* var"); Tab(2); EXIT
			ELSE
				;					(* just a reference, not the description, so keep looking	*)
			END ; (* case bufptr *)
		END ; (* loop  *)
		WriteString("*)");
		WriteLn;
	UNTIL  NOT MoreExports;
	WriteLn;
	Write(EOF);
	CloseOutput;
	Terminal.WriteLn;
	SetErrorCode(0);
	ExitToOS;
END  MakeImport. (* main module *)


