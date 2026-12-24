(in-package #:cl-stack-osqp)

;;; Making a handle, which is osqp_setup, and the facts of the library.

(defun column-starts (operation name rows columns starts indices values)
  "Check the compressed columns of the matrix NAME, ROWS by COLUMNS, given as
the INT-VECTORs STARTS and INDICES and the DOUBLE-VECTOR VALUES, and return
its COLUMNS + 1 column starts as an INT-VECTOR. STARTS has one entry per
column, or one more, the number of entries; none at all is allowed for a matrix
without entries. What does not fit is the OSQP-ARGUMENT-ERROR of OPERATION:
lengths, and what OSQP itself does not check and would read out of bounds on
(starts that do not begin at 0, decrease or pass the number of entries, a row
index outside the matrix)."
  (declare (type int-vector starts indices) (type double-vector values))
  (let ((count (length values))
        (given (length starts))
        (result (make-array (1+ columns) :element-type '(signed-byte 64) :initial-element 0)))
    (unless (= (length indices) count)
      (argument-failure operation "~A has ~D row indices and ~D values"
                        name (length indices) count))
    (cond ((and (zerop given) (zerop count)))
          ((= given columns)
           (replace result starts)
           (setf (aref result columns) count))
          ((= given (1+ columns))
           (replace result starts)
           (unless (= (aref result columns) count)
             (argument-failure operation "the column starts of ~A end at ~D, but it has ~D entries"
                               name (aref result columns) count)))
          (t
           (argument-failure operation "~A has ~D column starts for ~D columns: ~D or ~D are needed"
                             name given columns columns (1+ columns))))
    (unless (zerop (aref result 0))
      (argument-failure operation "the column starts of ~A begin at ~D, not at 0"
                        name (aref result 0)))
    (dotimes (column columns)
      (unless (<= (aref result column) (aref result (1+ column)) count)
        (argument-failure operation "the column starts of ~A decrease or pass its ~D entries at column ~D"
                          name count column)))
    (dotimes (position count)
      (unless (< -1 (aref indices position) rows)
        (argument-failure operation "the row index ~D of ~A is outside its ~D rows"
                          (aref indices position) name rows)))
    result))

(defun make-osqp (&key q l u p-start p-index p-value a-start a-index a-value settings)
  "Set up a solver for the problem

  minimise  1/2 x' P x + q' x   subject to   l <= A x <= u

and return its OSQP handle: this is osqp_setup, OSQP has no empty solver. Q
gives the number of variables n, L the number of rows m, which U must share. P
is given by its upper triangle in compressed columns: P-START has one entry per
column, or one more, the number of entries; P-INDEX the row indices; P-VALUE
the values. All three NIL is P = 0, a linear problem. A likewise, m by n; all
three NIL is a matrix without entries, and with no L and U a problem with no
rows. Sequences are lists or vectors, numbers any reals. A bound of NIL, or of
the size of (INFINITY) or more, is no bound on that side.

SETTINGS is a plist over OSQP's defaults (see DEFAULT-SETTINGS), with one
difference: :VERBOSE is NIL unless given, so OSQP prints nothing.
:ALLOCATE-SOLUTION cannot be given.

A value of the wrong Lisp type is a TYPE-ERROR; lengths that do not fit each
other, an index outside a matrix and an unknown setting are an
OSQP-ARGUMENT-ERROR; both before the C API is reached. What OSQP refuses (a
lower bound above an upper one, a P that is not upper triangular or not
positive semidefinite, a setting out of range) is an OSQP-ERROR with the flag
of osqp_setup. OSQP copies the data: the arguments stay the caller's, and every
buffer is freed before this function returns or signals. Close the handle with
CLOSE-OSQP: there is no finalizer."
  (let* ((operation "osqp_setup")
         (changes (parse-settings settings operation t))
         (q (double-vector q))
         (l (bound-vector l (- +osqp-infty+)))
         (u (bound-vector u +osqp-infty+))
         (p-values (double-vector p-value))
         (p-rows (int-vector p-index))
         (p-starts (int-vector p-start))
         (a-values (double-vector a-value))
         (a-rows (int-vector a-index))
         (a-starts (int-vector a-start))
         (n (length q))
         (m (length l))
         (p-count (length p-values))
         (a-count (length a-values)))
    (unless (= (length u) m)
      (argument-failure operation "l has ~D entries and u has ~D" m (length u)))
    (let ((p-starts (column-starts operation "P" n n p-starts p-rows p-values))
          (a-starts (column-starts operation "A" m n a-starts a-rows a-values)))
      (with-foreign-arrays ((c-q 'osqp-float n)
                            (c-l 'osqp-float m)
                            (c-u 'osqp-float m)
                            (c-p-values 'osqp-float p-count)
                            (c-p-rows 'osqp-int p-count)
                            (c-p-starts 'osqp-int (1+ n))
                            (c-a-values 'osqp-float a-count)
                            (c-a-rows 'osqp-int a-count)
                            (c-a-starts 'osqp-int (1+ n))
                            (c-p '(:struct osqp-csc-matrix) 1)
                            (c-a '(:struct osqp-csc-matrix) 1)
                            (c-settings '(:struct osqp-settings) 1)
                            (c-solver :pointer 1))
        (fill-doubles c-q q)
        (fill-doubles c-l l)
        (fill-doubles c-u u)
        (fill-doubles c-p-values p-values)
        (fill-ints c-p-rows p-rows)
        (fill-ints c-p-starts p-starts)
        (fill-doubles c-a-values a-values)
        (fill-ints c-a-rows a-rows)
        (fill-ints c-a-starts a-starts)
        (multiple-value-bind (flag solver)
            (call-without-float-traps
             (lambda ()
               (osqp-set-default-settings c-settings)
               (setf (cffi:foreign-slot-value c-settings '(:struct osqp-settings) :verbose) 0)
               (write-settings c-settings changes)
               (osqp-csc-matrix-set-data c-p n n p-count c-p-values c-p-rows c-p-starts)
               (osqp-csc-matrix-set-data c-a m n a-count c-a-values c-a-rows c-a-starts)
               (let* ((flag (osqp-setup c-solver c-p c-q c-a c-l c-u m n c-settings))
                      (solver (cffi:mem-ref c-solver :pointer)))
                 ;; After a failure past its validation (a P that is not
                 ;; convex) OSQP has stored a half-built solver: free it.
                 (unless (or (zerop flag) (cffi:null-pointer-p solver))
                   (osqp-cleanup solver))
                 (values flag solver))))
          (if (zerop flag)
              (%make-osqp solver n m p-count a-count)
              (flag-failure flag operation)))))))

(defun call-with-osqp (function &rest make-osqp-arguments)
  "Call FUNCTION with a fresh OSQP handle made by MAKE-OSQP from
MAKE-OSQP-ARGUMENTS, close the handle on any exit and return the values of
FUNCTION. What WITH-OSQP expands into. When the setup is refused MAKE-OSQP
signals and FUNCTION is not called."
  (let ((osqp (apply #'make-osqp make-osqp-arguments)))
    (unwind-protect (funcall function osqp)
      (close-osqp osqp))))

(defun num-variables (osqp)
  "The number of variables of the problem of the handle OSQP."
  (open-pointer osqp "num-variables")
  (%osqp-n osqp))

(defun num-constraints (osqp)
  "The number of rows (constraints) of the problem of the handle OSQP."
  (open-pointer osqp "num-constraints")
  (%osqp-m osqp))

(defun infinity ()
  "OSQP's infinity, 1d30: a bound of this size or more is no bound."
  +osqp-infty+)

(defun version ()
  "The version of the OSQP library, a string: \"1.0.0\"."
  (osqp-version))

(defun capabilities ()
  "The capabilities of this build of OSQP, a list of keywords in the order of
the bits: :DIRECT-SOLVER :INDIRECT-SOLVER :CODEGEN :UPDATE-MATRICES
:DERIVATIVES."
  (let ((bits (osqp-capabilities)))
    (loop for (bit keyword) in `((,+osqp-capability-direct-solver+ :direct-solver)
                                 (,+osqp-capability-indirect-solver+ :indirect-solver)
                                 (,+osqp-capability-codegen+ :codegen)
                                 (,+osqp-capability-update-matrices+ :update-matrices)
                                 (,+osqp-capability-derivatives+ :derivatives))
          when (logtest bit bits) collect keyword)))
