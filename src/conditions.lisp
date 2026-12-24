(in-package #:cl-stack-osqp)

;;; The conditions of the safe layer. The raw layer signals nothing: it returns
;;; OSQP's flags. There are no restarts: none of these failures has a recovery
;;; the binding could perform.

(define-condition osqp-error (error)
  ((status :initarg :status :initform nil :reader osqp-error-status
           :documentation "The flag the C API answered, an integer, or NIL when the C API was not called.")
   (code :initarg :code :initform nil :reader osqp-error-code
         :documentation "The keyword of the flag (see ERROR-KEYWORD), or NIL.")
   (operation :initarg :operation :initform nil :reader osqp-error-operation
              :documentation "The name of the C function that failed, a string such as \"osqp_setup\", or of the operation of the safe layer that refused.")
   (message :initarg :message :initform nil :reader osqp-error-text
            :documentation "OSQP's own text for the flag, or NIL. Read with OSQP-ERROR-MESSAGE.")
   (detail :initarg :detail :initform nil :reader osqp-error-detail
           :documentation "What was wrong in the binding's own words, a string, or NIL when the flag says it all."))
  (:documentation "The root of the conditions of the safe layer: the C API answered a
non-zero flag (data or settings OSQP refuses, a P that is not positive
semidefinite), there is no solution to give, or the safe layer refused the call
itself. OSQP-ERROR-STATUS is the C flag, or NIL when the C API was not called;
OSQP-ERROR-CODE its keyword; OSQP-ERROR-OPERATION the C function's name;
OSQP-ERROR-MESSAGE OSQP's own text for the flag.")
  (:report (lambda (condition stream)
             (format stream "OSQP: ~A failed~@[ with status ~D~]~@[: ~A~]~@[: ~A~]"
                     (or (osqp-error-operation condition) "an operation")
                     (osqp-error-status condition)
                     (osqp-error-text condition)
                     (osqp-error-detail condition)))))

(setf (documentation 'osqp-error-status 'function)
      "The flag the C API answered for the OSQP-ERROR CONDITION, an integer, or NIL
when the C API was not called."
      (documentation 'osqp-error-code 'function)
      "The keyword of the flag of the OSQP-ERROR CONDITION, one of those of
ERROR-KEYWORD, or NIL: with a NIL status, and for a flag that is not an error
code of OSQP's (those of osqp_update_data_mat)."
      (documentation 'osqp-error-operation 'function)
      "The operation that signalled the OSQP-ERROR CONDITION, a string: the name of
the C function that failed, such as \"osqp_setup\", or of the operation of the
safe layer that refused, such as \"solution\".")

(define-condition osqp-closed-error (osqp-error)
  ()
  (:documentation "An operation on an OSQP handle that CLOSE-OSQP has closed. The C
API is not called: the status is NIL."))

(define-condition osqp-argument-error (osqp-error)
  ()
  (:documentation "Arguments the safe layer refuses before the C API is reached:
sequences whose lengths do not fit each other or the problem, an index outside
a matrix, an unknown setting or info name, a setup-only setting changed on a
handle. The status is NIL and nothing was changed."))

(defun type-failure (datum expected-type)
  "Signal a TYPE-ERROR for DATUM. Not CHECK-TYPE: that would offer STORE-VALUE,
and this version has no restarts."
  (error 'type-error :datum datum :expected-type expected-type))

(defun argument-failure (operation control &rest arguments)
  "Signal the OSQP-ARGUMENT-ERROR of OPERATION with a detail made by FORMAT from
CONTROL and ARGUMENTS."
  (error 'osqp-argument-error :operation operation
                              :detail (apply #'format nil control arguments)))

(defparameter *error-keywords*
  #(:data-validation :settings-validation :linsys-solver-init :non-convex
    :mem-alloc :workspace-not-init :algebra-load :fopen :codegen-defines
    :data-not-initialized :func-not-implemented)
  "The keyword of each osqp_error_type enumerator, by its value less one.")

(defun flag-keyword (flag)
  "The keyword of the error flag FLAG, or NIL when FLAG is not one of OSQP's
error codes: for the signallers, which must not fail on an unexpected flag."
  (and (typep flag '(integer 1 11))
       (svref *error-keywords* (1- flag))))

(defun error-keyword (code)
  "The keyword of the raw error flag CODE, a +OSQP-...-ERROR+ constant from 1 to
11: :DATA-VALIDATION :SETTINGS-VALIDATION :LINSYS-SOLVER-INIT :NON-CONVEX
:MEM-ALLOC :WORKSPACE-NOT-INIT :ALGEBRA-LOAD :FOPEN :CODEGEN-DEFINES
:DATA-NOT-INITIALIZED :FUNC-NOT-IMPLEMENTED. Anything else is a TYPE-ERROR."
  (or (flag-keyword code)
      (type-failure code '(integer 1 11))))
