(in-package #:cl-stack-osqp)

;;; The two macros of the public interface. They are syntax only: each expands
;;; into a call of the function that does the work (CALL-WITH-OSQP in
;;; handle.lisp, CALL-WITHOUT-FLOAT-TRAPS in handle.lisp).

(defmacro with-osqp ((var &rest make-osqp-arguments) &body body)
  "Run BODY with VAR bound to a fresh OSQP handle, closed on any exit from BODY.
MAKE-OSQP-ARGUMENTS are the keyword arguments of MAKE-OSQP, evaluated. Returns
the values of BODY. When the setup is refused MAKE-OSQP signals and BODY does
not run."
  `(call-with-osqp (lambda (,var) ,@body) ,@make-osqp-arguments))

(defmacro without-float-traps (&body body)
  "Run BODY with floating-point traps masked, for calls of the raw layer: OSQP
computes with infinities, which a Lisp with traps enabled (SBCL) turns into
ARITHMETIC-ERRORs inside the C call. Returns the values of BODY. The safe
layer does this itself."
  `(call-without-float-traps (lambda () ,@body)))
