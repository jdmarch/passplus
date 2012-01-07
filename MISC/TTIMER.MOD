MODULE TTimer2;

FROM EnvironUtils IMPORT GetTime;
FROM InOut IMPORT WriteString, WriteLn;

VAR
	TimeString : ARRAY [0..20] OF CHAR;
	hr, min, sec, hund : CARDINAL;

BEGIN
	GetTime(hr, min, sec, hund, TimeString);
	WriteString(TimeString);
	WriteLn;

END TTimer2.
