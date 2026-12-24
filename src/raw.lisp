(in-package #:cl-stack-osqp)

;;; The raw layer: include/public/osqp_api_{functions,types,constants}.h of
;;; OSQP v1.0.0, one to one, for the twenty functions the shared library
;;; exports. osqp_foo_bar is OSQP-FOO-BAR, OSQP_FOO_BAR is +OSQP-FOO-BAR+.
;;; Arguments are the header's, in its order. Flags are returned, never
;;; signalled. Callers wrap their calls in WITHOUT-FLOAT-TRAPS.

;;; --- types

(cffi:defctype osqp-int :int64
  "OSQPInt of osqp_api_types.h: 64 bits, signed, in the library this binding is
built for (OSQP_USE_LONG).")

(cffi:defctype osqp-float :double
  "OSQPFloat of osqp_api_types.h: a double in the library this binding is built
for.")

(cffi:defcstruct osqp-csc-matrix
  "OSQPCscMatrix: a matrix in compressed columns. :M rows, :N columns, :P the
column starts (N + 1 OSQP-INTs), :I the row indices, :X the values, :NZMAX the
number of entries, :NZ -1 for compressed columns, :OWNED 1 when OSQP allocated
the arrays. Filled by OSQP-CSC-MATRIX-SET-DATA."
  (:m osqp-int)
  (:n osqp-int)
  (:p :pointer)
  (:i :pointer)
  (:x :pointer)
  (:nzmax osqp-int)
  (:nz osqp-int)
  (:owned osqp-int))

(cffi:defcstruct osqp-settings
  "OSQPSettings: the settings of a solver, slots named after the C fields. The
booleans are OSQP-INTs, :LINSYS-SOLVER and :CG-PRECOND are C ints. Filled by
OSQP-SET-DEFAULT-SETTINGS."
  (:device osqp-int)
  (:linsys-solver :int)
  (:allocate-solution osqp-int)
  (:verbose osqp-int)
  (:profiler-level osqp-int)
  (:warm-starting osqp-int)
  (:scaling osqp-int)
  (:polishing osqp-int)
  (:rho osqp-float)
  (:rho-is-vec osqp-int)
  (:sigma osqp-float)
  (:alpha osqp-float)
  (:cg-max-iter osqp-int)
  (:cg-tol-reduction osqp-int)
  (:cg-tol-fraction osqp-float)
  (:cg-precond :int)
  (:adaptive-rho osqp-int)
  (:adaptive-rho-interval osqp-int)
  (:adaptive-rho-fraction osqp-float)
  (:adaptive-rho-tolerance osqp-float)
  (:max-iter osqp-int)
  (:eps-abs osqp-float)
  (:eps-rel osqp-float)
  (:eps-prim-inf osqp-float)
  (:eps-dual-inf osqp-float)
  (:scaled-termination osqp-int)
  (:check-termination osqp-int)
  (:check-dualgap osqp-int)
  (:time-limit osqp-float)
  (:delta osqp-float)
  (:polish-refine-iter osqp-int))

(cffi:defcstruct osqp-info
  "OSQPInfo: what OSQP measured in the last solve. :STATUS is an array of 32
characters, OSQP's text for :STATUS-VAL."
  (:status :char :count 32)
  (:status-val osqp-int)
  (:status-polish osqp-int)
  (:obj-val osqp-float)
  (:dual-obj-val osqp-float)
  (:prim-res osqp-float)
  (:dual-res osqp-float)
  (:duality-gap osqp-float)
  (:iter osqp-int)
  (:rho-updates osqp-int)
  (:rho-estimate osqp-float)
  (:setup-time osqp-float)
  (:solve-time osqp-float)
  (:update-time osqp-float)
  (:polish-time osqp-float)
  (:run-time osqp-float)
  (:primdual-int osqp-float)
  (:rel-kkt-error osqp-float))

(cffi:defcstruct osqp-solution
  "OSQPSolution: four arrays of OSQP-FLOATs owned by the solver. :X the primal
values and :DUAL-INF-CERT, one per variable; :Y the multipliers and
:PRIM-INF-CERT, one per row."
  (:x :pointer)
  (:y :pointer)
  (:prim-inf-cert :pointer)
  (:dual-inf-cert :pointer))

(cffi:defcstruct osqp-solver
  "OSQPSolver: what OSQP-SETUP makes. :SETTINGS, :SOLUTION and :INFO point to
an OSQP-SETTINGS, an OSQP-SOLUTION and an OSQP-INFO owned by the solver; :WORK
is OSQP's private workspace."
  (:settings :pointer)
  (:solution :pointer)
  (:info :pointer)
  (:work :pointer))

(cffi:defcstruct osqp-codegen-defines
  "OSQPCodegenDefines: the options of OSQP-CODEGEN. Filled by
OSQP-SET-DEFAULT-CODEGEN-DEFINES."
  (:embedded-mode osqp-int)
  (:float-type osqp-int)
  (:printing-enable osqp-int)
  (:profiling-enable osqp-int)
  (:interrupt-enable osqp-int)
  (:derivatives-enable osqp-int))

;;; --- constants

(defconstant +osqp-capability-direct-solver+ 1 "OSQP_CAPABILITY_DIRECT_SOLVER, a bit of OSQP-CAPABILITIES")
(defconstant +osqp-capability-indirect-solver+ 2 "OSQP_CAPABILITY_INDIRECT_SOLVER, a bit of OSQP-CAPABILITIES")
(defconstant +osqp-capability-codegen+ 4 "OSQP_CAPABILITY_CODEGEN, a bit of OSQP-CAPABILITIES")
(defconstant +osqp-capability-update-matrices+ 8 "OSQP_CAPABILITY_UPDATE_MATRICES, a bit of OSQP-CAPABILITIES")
(defconstant +osqp-capability-derivatives+ 16 "OSQP_CAPABILITY_DERIVATIVES, a bit of OSQP-CAPABILITIES")

(defconstant +osqp-solved+ 1 "OSQP_SOLVED, a status")
(defconstant +osqp-solved-inaccurate+ 2 "OSQP_SOLVED_INACCURATE, a status")
(defconstant +osqp-primal-infeasible+ 3 "OSQP_PRIMAL_INFEASIBLE, a status")
(defconstant +osqp-primal-infeasible-inaccurate+ 4 "OSQP_PRIMAL_INFEASIBLE_INACCURATE, a status")
(defconstant +osqp-dual-infeasible+ 5 "OSQP_DUAL_INFEASIBLE, a status")
(defconstant +osqp-dual-infeasible-inaccurate+ 6 "OSQP_DUAL_INFEASIBLE_INACCURATE, a status")
(defconstant +osqp-max-iter-reached+ 7 "OSQP_MAX_ITER_REACHED, a status")
(defconstant +osqp-time-limit-reached+ 8 "OSQP_TIME_LIMIT_REACHED, a status")
(defconstant +osqp-non-cvx+ 9 "OSQP_NON_CVX, a status")
(defconstant +osqp-sigint+ 10 "OSQP_SIGINT, a status")
(defconstant +osqp-unsolved+ 11 "OSQP_UNSOLVED, a status")

(defconstant +osqp-polish-linsys-error+ -2 "OSQP_POLISH_LINSYS_ERROR, a polish status")
(defconstant +osqp-polish-failed+ -1 "OSQP_POLISH_FAILED, a polish status")
(defconstant +osqp-polish-not-performed+ 0 "OSQP_POLISH_NOT_PERFORMED, a polish status")
(defconstant +osqp-polish-success+ 1 "OSQP_POLISH_SUCCESS, a polish status")
(defconstant +osqp-polish-no-active-set-found+ 2 "OSQP_POLISH_NO_ACTIVE_SET_FOUND, a polish status")

(defconstant +osqp-unknown-solver+ 0 "OSQP_UNKNOWN_SOLVER, a linear system solver")
(defconstant +osqp-direct-solver+ 1 "OSQP_DIRECT_SOLVER, a linear system solver")
(defconstant +osqp-indirect-solver+ 2 "OSQP_INDIRECT_SOLVER, a linear system solver")

(defconstant +osqp-no-preconditioner+ 0 "OSQP_NO_PRECONDITIONER, a preconditioner of the indirect solver")
(defconstant +osqp-diagonal-preconditioner+ 1 "OSQP_DIAGONAL_PRECONDITIONER, a preconditioner of the indirect solver")

(defconstant +osqp-no-error+ 0 "OSQP_NO_ERROR, an error flag")
(defconstant +osqp-data-validation-error+ 1 "OSQP_DATA_VALIDATION_ERROR, an error flag")
(defconstant +osqp-settings-validation-error+ 2 "OSQP_SETTINGS_VALIDATION_ERROR, an error flag")
(defconstant +osqp-linsys-solver-init-error+ 3 "OSQP_LINSYS_SOLVER_INIT_ERROR, an error flag")
(defconstant +osqp-noncvx-error+ 4 "OSQP_NONCVX_ERROR, an error flag")
(defconstant +osqp-mem-alloc-error+ 5 "OSQP_MEM_ALLOC_ERROR, an error flag")
(defconstant +osqp-workspace-not-init-error+ 6 "OSQP_WORKSPACE_NOT_INIT_ERROR, an error flag")
(defconstant +osqp-algebra-load-error+ 7 "OSQP_ALGEBRA_LOAD_ERROR, an error flag")
(defconstant +osqp-fopen-error+ 8 "OSQP_FOPEN_ERROR, an error flag")
(defconstant +osqp-codegen-defines-error+ 9 "OSQP_CODEGEN_DEFINES_ERROR, an error flag")
(defconstant +osqp-data-not-initialized+ 10 "OSQP_DATA_NOT_INITIALIZED, an error flag")
(defconstant +osqp-func-not-implemented+ 11 "OSQP_FUNC_NOT_IMPLEMENTED, an error flag")

(defconstant +osqp-adaptive-rho-update-disabled+ 0 "OSQP_ADAPTIVE_RHO_UPDATE_DISABLED, a value of the setting adaptive_rho")
(defconstant +osqp-adaptive-rho-update-iterations+ 1 "OSQP_ADAPTIVE_RHO_UPDATE_ITERATIONS, a value of the setting adaptive_rho")
(defconstant +osqp-adaptive-rho-update-time+ 2 "OSQP_ADAPTIVE_RHO_UPDATE_TIME, a value of the setting adaptive_rho")
(defconstant +osqp-adaptive-rho-update-kkt-error+ 3 "OSQP_ADAPTIVE_RHO_UPDATE_KKT_ERROR, a value of the setting adaptive_rho")

(defconstant +osqp-infty+ 1d30 "OSQP_INFTY: a bound of this size or more is no bound.")

;;; --- functions

(cffi:defcfun ("OSQPCscMatrix_set_data" osqp-csc-matrix-set-data) :void
  "OSQPCscMatrix_set_data: make the OSQP-CSC-MATRIX at MATRIX an M by N matrix
of NZMAX entries over the arrays X (values), I (row indices) and P (column
starts). The pointers are assigned, nothing is copied. Returns nothing."
  (matrix :pointer)
  (m osqp-int)
  (n osqp-int)
  (nzmax osqp-int)
  (x :pointer)
  (i :pointer)
  (p :pointer))

(cffi:defcfun ("osqp_capabilities" osqp-capabilities) osqp-int
  "osqp_capabilities: the capabilities of this build, the +OSQP-CAPABILITY-...+
bits or'ed together.")

(cffi:defcfun ("osqp_version" osqp-version) :string
  "osqp_version: the version of the library, a string.")

(cffi:defcfun ("osqp_error_message" %osqp-error-message) :string
  "osqp_error_message itself. The C function indexes its table with ERROR-FLAG
less one and does not check for a flag below 1: OSQP-ERROR-MESSAGE does."
  (error-flag osqp-int))

(defun osqp-error-message (flag-or-condition)
  "osqp_error_message: OSQP's own text for an error flag, a string. One function
for two things: given a flag, an integer from 1 (flags above the last are the
last), it is the raw C function; given an OSQP-ERROR it is the reader of the
text the condition carries, NIL when the C API was not called or the flag is not
one of OSQP's error codes. A flag below 1, for which the C function would read
outside its table, and anything else are a TYPE-ERROR."
  (typecase flag-or-condition
    (osqp-error (osqp-error-text flag-or-condition))
    ((integer 1 #.(1- (expt 2 63))) (%osqp-error-message flag-or-condition))
    (t (type-failure flag-or-condition '(or osqp-error (integer 1 #.(1- (expt 2 63))))))))

(cffi:defcfun ("osqp_get_dimensions" osqp-get-dimensions) :void
  "osqp_get_dimensions: write the number of rows of SOLVER to the OSQP-INT at M
and of variables to the one at N. Returns nothing."
  (solver :pointer)
  (m :pointer)
  (n :pointer))

(cffi:defcfun ("osqp_setup" osqp-setup) osqp-int
  "osqp_setup: validate the problem and the settings, allocate a solver and
factorise. SOLVERP points to the pointer that receives the OSQPSolver*; P and A
to OSQP-CSC-MATRIX structures (P by its upper triangle); Q, L and U to arrays
of OSQP-FLOATs; M is the number of rows, N of variables; SETTINGS points to an
OSQP-SETTINGS. OSQP copies the data. Returns an error flag, 0 when all is well.
After some failures a solver is still stored at SOLVERP and needs OSQP-CLEANUP."
  (solverp :pointer)
  (p :pointer)
  (q :pointer)
  (a :pointer)
  (l :pointer)
  (u :pointer)
  (m osqp-int)
  (n osqp-int)
  (settings :pointer))

(cffi:defcfun ("osqp_solve" osqp-solve) osqp-int
  "osqp_solve: solve the problem of SOLVER. The answer is in its OSQP-INFO and
OSQP-SOLUTION. Returns an error flag, 0 when all is well: an infeasible problem
or a limit is a status, not a flag."
  (solver :pointer))

(cffi:defcfun ("osqp_cleanup" osqp-cleanup) osqp-int
  "osqp_cleanup: free SOLVER and everything it owns. Returns an error flag."
  (solver :pointer))

(cffi:defcfun ("osqp_warm_start" osqp-warm-start) osqp-int
  "osqp_warm_start: start the next solve of SOLVER from the primal values at X
and the multipliers at Y, arrays of OSQP-FLOATs; either may be the null pointer.
Turns the setting warm_starting on. Returns an error flag."
  (solver :pointer)
  (x :pointer)
  (y :pointer))

(cffi:defcfun ("osqp_cold_start" osqp-cold-start) :void
  "osqp_cold_start: set the iterates of SOLVER to zero. Returns nothing."
  (solver :pointer))

(cffi:defcfun ("osqp_update_data_vec" osqp-update-data-vec) osqp-int
  "osqp_update_data_vec: replace the linear cost and the bounds of SOLVER by
the arrays of OSQP-FLOATs at Q-NEW, L-NEW and U-NEW; each may be the null
pointer. Returns an error flag: +OSQP-DATA-VALIDATION-ERROR+ for a lower bound
above an upper one."
  (solver :pointer)
  (q-new :pointer)
  (l-new :pointer)
  (u-new :pointer))

(cffi:defcfun ("osqp_update_data_mat" osqp-update-data-mat) osqp-int
  "osqp_update_data_mat: change values of P (its upper triangle) and A in
SOLVER, keeping their patterns. PX-NEW holds P-NEW-N new values for the
positions at PX-NEW-IDX, or for all of P when that is the null pointer (a count
of 0 then means all); AX-NEW, AX-NEW-IDX and A-NEW-N likewise for A. Returns 0,
1 when the count is out of bounds for P, 2 for A, or the flag of the
factorisation: these are not error codes."
  (solver :pointer)
  (px-new :pointer)
  (px-new-idx :pointer)
  (p-new-n osqp-int)
  (ax-new :pointer)
  (ax-new-idx :pointer)
  (a-new-n osqp-int))

(cffi:defcfun ("osqp_set_default_settings" osqp-set-default-settings) :void
  "osqp_set_default_settings: write OSQP's defaults to the OSQP-SETTINGS at
SETTINGS. Returns nothing."
  (settings :pointer))

(cffi:defcfun ("osqp_update_settings" osqp-update-settings) osqp-int
  "osqp_update_settings: validate the OSQP-SETTINGS at NEW-SETTINGS as a whole,
then copy them to SOLVER. The settings OSQP reads only at setup and rho are
ignored in silence. SOLVER must not be the null pointer. Returns an error flag."
  (solver :pointer)
  (new-settings :pointer))

(cffi:defcfun ("osqp_update_rho" osqp-update-rho) osqp-int
  "osqp_update_rho: set the setting rho of SOLVER to RHO-NEW, limited to OSQP's
range, and refactorise. Returns 1 for a RHO-NEW that is not positive, otherwise
the flag of the factorisation."
  (solver :pointer)
  (rho-new osqp-float))

(cffi:defcfun ("osqp_adjoint_derivative_compute" osqp-adjoint-derivative-compute) osqp-int
  "osqp_adjoint_derivative_compute: prepare the adjoint derivatives of the
solved SOLVER for the arrays of OSQP-FLOATs at DX (one per variable) and DY
(one per row). Returns an error flag."
  (solver :pointer)
  (dx :pointer)
  (dy :pointer))

(cffi:defcfun ("osqp_adjoint_derivative_get_mat" osqp-adjoint-derivative-get-mat) osqp-int
  "osqp_adjoint_derivative_get_mat: write the adjoint derivatives with respect
to P and A to the OSQP-CSC-MATRIX structures at DP and DA, after
OSQP-ADJOINT-DERIVATIVE-COMPUTE. Returns an error flag."
  (solver :pointer)
  (dp :pointer)
  (da :pointer))

(cffi:defcfun ("osqp_adjoint_derivative_get_vec" osqp-adjoint-derivative-get-vec) osqp-int
  "osqp_adjoint_derivative_get_vec: write the adjoint derivatives with respect
to q, l and u to the arrays of OSQP-FLOATs at DQ, DL and DU, after
OSQP-ADJOINT-DERIVATIVE-COMPUTE. Returns an error flag."
  (solver :pointer)
  (dq :pointer)
  (dl :pointer)
  (du :pointer))

(cffi:defcfun ("osqp_set_default_codegen_defines" osqp-set-default-codegen-defines) :void
  "osqp_set_default_codegen_defines: write the default options to the
OSQP-CODEGEN-DEFINES at DEFINES. Returns nothing."
  (defines :pointer))

(cffi:defcfun ("osqp_codegen" osqp-codegen) osqp-int
  "osqp_codegen: generate C sources for SOLVER in the directory OUTPUT-DIR, with
PREFIX before the names, by the OSQP-CODEGEN-DEFINES at DEFINES. Returns an
error flag: +OSQP-FUNC-NOT-IMPLEMENTED+ in this build, where code generation is
off."
  (solver :pointer)
  (output-dir :string)
  (prefix :string)
  (defines :pointer))
