(* Sorting routines from Algorithms + Data Structures = Programs by Wirth *)
MODULE	Sort ;

FROM	InOut
	IMPORT	WriteLn, WriteString, WriteInt ;

CONST
  Max = 25000 ;

VAR
  a : ARRAY[1..Max] OF CARDINAL ;
  I : CARDINAL ;

PROCEDURE QuickSort(l, r : CARDINAL) ;
VAR
	i, j, x, w : CARDINAL ;
BEGIN
	i := l ; j := r ; x := a[(l+r) DIV 2] ;
	REPEAT
		WHILE a[i] < x DO
			i := i + 1 ;
		END ;
		WHILE x < a[j] DO
			j := j - 1 ;
		END ;
		IF i <= j THEN
			w := a[i] ; a[i] := a[j] ; a[j] := w ;
			i := i + 1 ; j := j - 1 ;
		END ;
	UNTIL i > j ;
	IF l < j THEN
		QuickSort(l, j) ;
	END ;
	IF i < r THEN
		QuickSort(i, r) ;
	END ;
END	QuickSort ;

PROCEDURE BubbleSort(min, max : CARDINAL) ;
VAR
   i, j, temp : CARDINAL ;
BEGIN
	FOR i := 2 TO Max DO
		FOR j := Max TO i BY -1 DO
			IF a[j-1] > a[j] THEN
				temp := a[j] ;
				a[j] := a[j-1] ;
				a[j-1] := temp ;
			END ;
		END ;
	END ;
END	BubbleSort ;

PROCEDURE HeapSort(min, n : CARDINAL) ;
VAR l, r, x : CARDINAL ;

PROCEDURE Sift() ;
VAR	i, j : CARDINAL ;
		Done : BOOLEAN ;
BEGIN
	i := l ;  j := 2 * i ;  x := a[i] ;
	Done := FALSE ;
	WHILE (j <= r) AND (Done = FALSE) DO
		IF j < r THEN
			IF a[j] < a[j+1] THEN
				j := j + 1 ;
			END ;
		END ;
		IF x >= a[j] THEN
			Done := TRUE ;
		ELSE
			a[i] := a[j] ;  i := j ;  j := 2 * i ;
		END ;
	END ;
	a[i] := x ;
END	Sift ;

BEGIN
	l := (n DIV 2) + 1 ;  r := n ;
	WHILE l > 1 DO
		l := l - 1 ;
		Sift()
	END ;
	WHILE r > 1 DO
		x := a[1] ;  a[1] := a[r] ;
		a[r] := x ;  r := r - 1 ;
		Sift()
	END ;
END	HeapSort ;

BEGIN
	FOR I := Max TO 1 BY -1 DO
		a[I] := I
	END ;
	WriteString('Beginning Quicksort...') ; WriteLn() ;
	QuickSort(1, Max) ;

	FOR I := 1 TO Max DO
		a[I] := I
	END ;
	WriteString('Beginning Heapsort...') ; WriteLn() ;
	HeapSort(1, Max) ;

(*	FOR I := 1 TO Max DO*)
(*		a[I] := I*)
(*	END ;*)
(*	WriteString('Beginning Bubblesort...') ; WriteLn() ;*)
(*	BubbleSort(1, Max) ;*)
END	Sort.

