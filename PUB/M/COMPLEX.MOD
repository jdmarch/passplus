IMPLEMENTATION MODULE Complex; 
  (* This approach is similar to ALGOL or FORTRAN *) 
  FROM MathLib0 IMPORT pi, sqrt, arctan, sin, cos; 
  PROCEDURE AssembleComplex(x, y : REAL; VAR q : Complex); 
    (* Create a complex number from two real numbers *) 
    BEGIN 
      q.Re := x; 
      q.Im := y; 
    END AssembleComplex; 
  PROCEDURE ComplexAdd(w, z : Complex; VAR q : Complex); 
    (* Add two complex numbers *) 
    BEGIN 
      q.Re := w.Re+z.Re; 
      q.Im := w.Im+z.Im; 
    END ComplexAdd; 
  PROCEDURE ComplexSubtract(w, z : Complex; VAR q : Complex); 
    (* Subtract one complex number from another *) 
    BEGIN 
      q.Re := w.Re-z.Re; 
      q.Im := w.Im-z.Im; 
    END ComplexSubtract; 
  PROCEDURE ComplexMultiply(w, z : Complex; VAR q : Complex); 
    (* Multiply two complex numbers *) 
    BEGIN 
      q.Re := w.Re*z.Re-w.Im*z.Im; 
      q.Im := w.Re*z.Im+w.Im*z.Re; 
    END ComplexMultiply; 
  PROCEDURE ScalarMultiply(r : REAL; w : Complex; VAR q : Complex); 
    (* Multiply a complex number by a real scalar: 
             (u+iv)*s = u*s + iv*s *) 
    BEGIN 
      q.Re := r*w.Re; 
      q.Im := r*w.Im; 
    END ScalarMultiply; 
  PROCEDURE ComplexDivide(w, z : Complex; VAR q : Complex); 
    (* COLLECTED ALGORITHMS FROM CACM 
       (Communications of the Association of Computing Machinery) 
       Algorithm 116                                                        
       Complex Division                                                    
       Robert L. Smith   
       Stanford University, Stanford Calif. 
       ComplexDivide (w,z) yields the complex quotient of w divided by 
       z.  The method used here tends to avoid arithmetic overflow or 
       underflow.  Such spills could otherwise occur when squaring the 
       component parts of the denominator if the usual methods are used.  
       ***************************************************************** 
       For additional information see: 
           Stewart, G. W.  A Note on Complex Division. 
           ACM Trans. Math. Softw. 3, 11  (Sept. 1985) 238-241          *) 
    VAR 
      r, den : REAL; 
    BEGIN 
      IF ABS(z.Re)>=ABS(z.Im) THEN 
        r := z.Im/z.Re; 
        den := z.Re+r*z.Im; 
        q.Re := (w.Re+w.Im*r)/den; 
        q.Im := (w.Im-w.Re*r)/den; 
      ELSE 
        r := z.Re/z.Im; 
        den := z.Im+r*z.Re; 
        q.Re := (w.Re*r+w.Im)/den; 
        q.Im := (w.Im*r-w.Re)/den;
      END;
    END ComplexDivide;
  BEGIN
  END Complex.
