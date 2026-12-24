(in-package #:cl-stack-osqp)

;;; The mechanism under the safe layer: floating-point traps, the handle, the
;;; funnel every call of the C API goes through, and foreign memory.
;;;
;;; Every operation checks in the same order: the handle's type (TYPE-ERROR),
;;; that it is open (OSQP-CLOSED-ERROR), names (OSQP-ARGUMENT-ERROR), the types
;;; of the values (TYPE-ERROR), lengths and index ranges (OSQP-ARGUMENT-ERROR),
;;; and only then foreign memory and C. So a condition of one of those kinds
;;; means the solver was not touched.

;;; --- floating-point traps

(defun call-without-float-traps (function)
  "Call FUNCTION, a function of no arguments, with floating-point traps masked,
and return its values. What WITHOUT-FLOAT-TRAPS expands into, and what every
call of the safe layer into the library runs under: OSQP computes with
infinities, which a Lisp with traps enabled (SBCL) turns into ARITHMETIC-ERRORs
inside the C call. On an implementation without such traps, or whose way to
mask them is not known to this binding, FUNCTION is simply called."
  #+sbcl
  (sb-int:with-float-traps-masked (:underflow :overflow :inexact :invalid :divide-by-zero)
    (funcall function))
  #-sbcl
  (funcall function))

;;; --- the handle

(defstruct (osqp (:constructor %make-osqp (pointer n m p-count a-count))
                 (:conc-name %osqp-)
                 (:copier nil)
                 (:predicate nil))
  "An OSQP solver owned by Lisp: the handle of the safe layer. Made by
MAKE-OSQP or WITH-OSQP, which is osqp_setup, and released by CLOSE-OSQP. There
is no finalizer: a handle that is dropped without being closed leaks its
solver."
  (pointer nil)
  (n 0 :type (integer 0) :read-only t)
  (m 0 :type (integer 0) :read-only t)
  (p-count 0 :type (integer 0) :read-only t)
  (a-count 0 :type (integer 0) :read-only t))

(defmethod print-object ((osqp osqp) stream)
  (print-unreadable-object (osqp stream :type t :identity t)
    (format stream "~:[closed~;open~] ~D variable~:P, ~D row~:P"
            (%osqp-pointer osqp) (%osqp-n osqp) (%osqp-m osqp))))

(defun ensure-osqp (object)
  "OBJECT when it is an OSQP handle; a TYPE-ERROR otherwise."
  (if (typep object 'osqp)
      object
      (type-failure object 'osqp)))

(defun open-pointer (osqp operation)
  "The OSQPSolver* of the open handle OSQP. A non-handle is a TYPE-ERROR; a
closed handle signals OSQP-CLOSED-ERROR for OPERATION, so that it never reaches
the C API."
  (or (%osqp-pointer (ensure-osqp osqp))
      (error 'osqp-closed-error :operation operation :detail "the handle is closed")))

(defun osqp-pointer (osqp)
  "The OSQPSolver* of the handle OSQP, a foreign pointer, for raw calls on a
safe handle. It is dead once the handle is closed. A closed handle signals
OSQP-CLOSED-ERROR."
  (open-pointer osqp "osqp-pointer"))

(defun osqp-open-p (osqp)
  "T when the handle OSQP is open, NIL when CLOSE-OSQP has closed it."
  (and (%osqp-pointer (ensure-osqp osqp)) t))

;;; --- the funnel

(defun foreign-call (function &rest arguments)
  "Call the raw FUNCTION on ARGUMENTS with floating-point traps masked and
return what it returns. Every call of the safe layer into the library goes
through here."
  (call-without-float-traps (lambda () (apply function arguments))))

(defun flag-failure (flag operation &key (coded t))
  "Signal the OSQP-ERROR of the non-zero FLAG that the C function OPERATION
answered. With CODED the flag is one of OSQP's error codes: the condition
carries its keyword and OSQP's text for it. Without, the flag is the function's
own (osqp_update_data_mat) and code and text are NIL."
  (error 'osqp-error
         :status flag
         :operation operation
         :code (and coded (flag-keyword flag))
         :message (and coded (plusp flag) (%osqp-error-message flag))))

(defun check-flag (flag operation)
  "FLAG when it is 0; otherwise the OSQP-ERROR of FLAG and OPERATION."
  (if (zerop flag)
      flag
      (flag-failure flag operation)))

(defun close-osqp (osqp)
  "Free the solver of the handle OSQP with osqp_cleanup. Returns T, or NIL when
the handle was closed already, which is harmless. The handle is marked closed
before the solver is freed, so nothing can free it twice."
  (let ((pointer (%osqp-pointer (ensure-osqp osqp))))
    (when pointer
      (setf (%osqp-pointer osqp) nil)
      (foreign-call #'osqp-cleanup pointer)
      t)))

(defun solver-slot (pointer name)
  "The pointer in the slot NAME (:SETTINGS, :SOLUTION or :INFO) of the
OSQPSolver at POINTER."
  (cffi:foreign-slot-value pointer '(:struct osqp-solver) name))

;;; --- foreign memory

(defun allocate-zeroed (type count)
  "Foreign memory for COUNT elements of TYPE (for one when COUNT is 0: never
a zero-length allocation), on the heap and zeroed."
  (let* ((count (max 1 count))
         (pointer (cffi:foreign-alloc type :count count)))
    (dotimes (i (* count (cffi:foreign-type-size type)))
      (setf (cffi:mem-aref pointer :uint8 i) 0))
    pointer))

(defmacro with-foreign-arrays (bindings &body body)
  "Run BODY with each VAR of BINDINGS, a list of (VAR TYPE COUNT), bound to
zeroed foreign memory for COUNT elements of TYPE, freed on any exit. TYPE and
COUNT are evaluated."
  (if (null bindings)
      `(progn ,@body)
      (destructuring-bind ((var type count) &rest more) bindings
        `(let ((,var (allocate-zeroed ,type ,count)))
           (unwind-protect (with-foreign-arrays ,more ,@body)
             (cffi:foreign-free ,var))))))

(defun copy-bytes (from to count)
  "Copy COUNT bytes of foreign memory from FROM to TO."
  (dotimes (i count)
    (setf (cffi:mem-aref to :uint8 i) (cffi:mem-aref from :uint8 i))))

(deftype double-vector ()
  "What the safe layer returns for an array of doubles."
  '(simple-array double-float (*)))

(deftype int-vector ()
  "A vector of integers that fit OSQP-INT."
  '(simple-array (signed-byte 64) (*)))

(defun to-double (value)
  "The real VALUE as a DOUBLE-FLOAT. A non-real, and a rational beyond the range
of doubles, are a TYPE-ERROR."
  (typecase value
    (double-float value)
    (float (coerce value 'double-float))
    (rational
     (if (<= most-negative-double-float value most-positive-double-float)
         (coerce value 'double-float)
         (type-failure value `(real ,most-negative-double-float
                                    ,most-positive-double-float))))
    (t (type-failure value 'real))))

(defun convert-sequence (sequence element-type convert)
  "A fresh simple vector of ELEMENT-TYPE holding CONVERT of each element of
SEQUENCE, a list or a vector. Anything else is a TYPE-ERROR."
  (unless (typep sequence 'sequence)
    (type-failure sequence 'sequence))
  (let ((result (make-array (length sequence) :element-type element-type))
        (index 0))
    (map nil (lambda (element)
               (setf (aref result index) (funcall convert element))
               (incf index))
         sequence)
    result))

(defun double-vector (sequence)
  "A fresh DOUBLE-VECTOR of the reals of SEQUENCE, a list or a vector, each
coerced to a double. Anything else is a TYPE-ERROR."
  (convert-sequence sequence 'double-float #'to-double))

(defun bound-vector (sequence missing)
  "A fresh DOUBLE-VECTOR of the bounds of SEQUENCE: an element NIL stands for
MISSING, OSQP's infinity of that side, and a real of the size of OSQP's
infinity or more is that infinity, compared before it is coerced. Anything else
is a TYPE-ERROR."
  (convert-sequence
   sequence 'double-float
   (lambda (element)
     (cond ((null element) missing)
           ((not (realp element)) (type-failure element '(or real null)))
           ((>= element +osqp-infty+) +osqp-infty+)
           ((<= element (- +osqp-infty+)) (- +osqp-infty+))
           (t (coerce element 'double-float))))))

(defun int-vector (sequence)
  "A fresh INT-VECTOR of the integers of SEQUENCE, a list or a vector.
Anything else, an integer that does not fit OSQP-INT included, is a TYPE-ERROR."
  (convert-sequence sequence '(signed-byte 64)
                    (lambda (element)
                      (if (typep element '(signed-byte 64))
                          element
                          (type-failure element '(signed-byte 64))))))

(defun fill-doubles (pointer vector)
  "Copy the DOUBLE-VECTOR VECTOR to the foreign doubles at POINTER."
  (declare (type double-vector vector))
  (dotimes (i (length vector))
    (setf (cffi:mem-aref pointer 'osqp-float i) (aref vector i))))

(defun fill-ints (pointer vector)
  "Copy the INT-VECTOR VECTOR to the foreign OSQP-INTs at POINTER."
  (declare (type int-vector vector))
  (dotimes (i (length vector))
    (setf (cffi:mem-aref pointer 'osqp-int i) (aref vector i))))

(defun read-doubles (pointer count)
  "A fresh DOUBLE-VECTOR of the COUNT foreign doubles at POINTER."
  (let ((result (make-array count :element-type 'double-float)))
    (dotimes (i count)
      (setf (aref result i) (cffi:mem-aref pointer 'osqp-float i)))
    result))
