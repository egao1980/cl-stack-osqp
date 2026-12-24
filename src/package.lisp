(defpackage #:cl-stack-osqp
  (:use #:cl)
  (:documentation "CFFI binding of the C API of OSQP 1.0.0: a raw layer, the exported
C API one to one (OSQP-FOO-BAR for osqp_foo_bar, +OSQP-FOO-BAR+ for
OSQP_FOO_BAR), and a safe layer over it: a handle that owns the solver, Lisp
sequences in, fresh Lisp vectors out, conditions for failures.")
  (:export
   ;; --- raw layer: foreign types and structures
   #:osqp-int
   #:osqp-float
   #:osqp-csc-matrix
   #:osqp-settings
   #:osqp-info
   #:osqp-solution
   #:osqp-solver
   #:osqp-codegen-defines
   ;; --- raw layer: constants
   #:+osqp-capability-direct-solver+
   #:+osqp-capability-indirect-solver+
   #:+osqp-capability-codegen+
   #:+osqp-capability-update-matrices+
   #:+osqp-capability-derivatives+
   #:+osqp-solved+
   #:+osqp-solved-inaccurate+
   #:+osqp-primal-infeasible+
   #:+osqp-primal-infeasible-inaccurate+
   #:+osqp-dual-infeasible+
   #:+osqp-dual-infeasible-inaccurate+
   #:+osqp-max-iter-reached+
   #:+osqp-time-limit-reached+
   #:+osqp-non-cvx+
   #:+osqp-sigint+
   #:+osqp-unsolved+
   #:+osqp-polish-linsys-error+
   #:+osqp-polish-failed+
   #:+osqp-polish-not-performed+
   #:+osqp-polish-success+
   #:+osqp-polish-no-active-set-found+
   #:+osqp-unknown-solver+
   #:+osqp-direct-solver+
   #:+osqp-indirect-solver+
   #:+osqp-no-preconditioner+
   #:+osqp-diagonal-preconditioner+
   #:+osqp-no-error+
   #:+osqp-data-validation-error+
   #:+osqp-settings-validation-error+
   #:+osqp-linsys-solver-init-error+
   #:+osqp-noncvx-error+
   #:+osqp-mem-alloc-error+
   #:+osqp-workspace-not-init-error+
   #:+osqp-algebra-load-error+
   #:+osqp-fopen-error+
   #:+osqp-codegen-defines-error+
   #:+osqp-data-not-initialized+
   #:+osqp-func-not-implemented+
   #:+osqp-adaptive-rho-update-disabled+
   #:+osqp-adaptive-rho-update-iterations+
   #:+osqp-adaptive-rho-update-time+
   #:+osqp-adaptive-rho-update-kkt-error+
   #:+osqp-infty+
   ;; --- raw layer: functions
   #:osqp-csc-matrix-set-data
   #:osqp-capabilities
   #:osqp-version
   #:osqp-error-message
   #:osqp-get-dimensions
   #:osqp-setup
   #:osqp-solve
   #:osqp-cleanup
   #:osqp-warm-start
   #:osqp-cold-start
   #:osqp-update-data-vec
   #:osqp-update-data-mat
   #:osqp-set-default-settings
   #:osqp-update-settings
   #:osqp-update-rho
   #:osqp-adjoint-derivative-compute
   #:osqp-adjoint-derivative-get-mat
   #:osqp-adjoint-derivative-get-vec
   #:osqp-set-default-codegen-defines
   #:osqp-codegen
   ;; --- safe layer: the handle
   #:osqp
   #:make-osqp
   #:close-osqp
   #:osqp-open-p
   #:osqp-pointer
   #:with-osqp
   #:call-with-osqp
   #:without-float-traps
   #:call-without-float-traps
   #:num-variables
   #:num-constraints
   #:infinity
   #:version
   #:capabilities
   ;; --- safe layer: settings
   #:default-settings
   #:settings
   #:setting
   #:update-settings
   ;; --- safe layer: solving and answers
   #:solve
   #:status
   #:solution
   #:primal-infeasibility-certificate
   #:dual-infeasibility-certificate
   #:info
   #:iterations
   #:objective-value
   ;; --- safe layer: warm starts and changes
   #:warm-start
   #:cold-start
   #:update-vectors
   #:update-matrices
   #:status-keyword
   #:polish-status-keyword
   #:error-keyword
   ;; --- conditions
   #:osqp-error
   #:osqp-closed-error
   #:osqp-argument-error
   #:osqp-error-status
   #:osqp-error-code
   #:osqp-error-operation))
