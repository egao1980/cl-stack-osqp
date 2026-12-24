(in-package #:cl-stack-osqp/tests)

;;; The raw layer: the exported C API one to one. osqp_foo_bar is OSQP-FOO-BAR,
;;; OSQP_FOO_BAR is +OSQP-FOO-BAR+, the structures are CFFI structures with
;;; keyword slots. Flags are returned, never signalled.

(deftest version-and-capabilities
  (ok (equal "1.0.0" (osqp:osqp-version)))
  (ok (eql 25 (osqp:osqp-capabilities)))
  (ok (eql (osqp:osqp-capabilities)
           (logior osqp:+osqp-capability-direct-solver+
                   osqp:+osqp-capability-update-matrices+
                   osqp:+osqp-capability-derivatives+))
      "a direct solver, matrix updates and derivatives: no indirect solver, no codegen"))

(defparameter *constants*
  '((osqp:+osqp-capability-direct-solver+ 1)
    (osqp:+osqp-capability-indirect-solver+ 2)
    (osqp:+osqp-capability-codegen+ 4)
    (osqp:+osqp-capability-update-matrices+ 8)
    (osqp:+osqp-capability-derivatives+ 16)
    (osqp:+osqp-solved+ 1)
    (osqp:+osqp-solved-inaccurate+ 2)
    (osqp:+osqp-primal-infeasible+ 3)
    (osqp:+osqp-primal-infeasible-inaccurate+ 4)
    (osqp:+osqp-dual-infeasible+ 5)
    (osqp:+osqp-dual-infeasible-inaccurate+ 6)
    (osqp:+osqp-max-iter-reached+ 7)
    (osqp:+osqp-time-limit-reached+ 8)
    (osqp:+osqp-non-cvx+ 9)
    (osqp:+osqp-sigint+ 10)
    (osqp:+osqp-unsolved+ 11)
    (osqp:+osqp-polish-linsys-error+ -2)
    (osqp:+osqp-polish-failed+ -1)
    (osqp:+osqp-polish-not-performed+ 0)
    (osqp:+osqp-polish-success+ 1)
    (osqp:+osqp-polish-no-active-set-found+ 2)
    (osqp:+osqp-unknown-solver+ 0)
    (osqp:+osqp-direct-solver+ 1)
    (osqp:+osqp-indirect-solver+ 2)
    (osqp:+osqp-no-preconditioner+ 0)
    (osqp:+osqp-diagonal-preconditioner+ 1)
    (osqp:+osqp-no-error+ 0)
    (osqp:+osqp-data-validation-error+ 1)
    (osqp:+osqp-settings-validation-error+ 2)
    (osqp:+osqp-linsys-solver-init-error+ 3)
    (osqp:+osqp-noncvx-error+ 4)
    (osqp:+osqp-mem-alloc-error+ 5)
    (osqp:+osqp-workspace-not-init-error+ 6)
    (osqp:+osqp-algebra-load-error+ 7)
    (osqp:+osqp-fopen-error+ 8)
    (osqp:+osqp-codegen-defines-error+ 9)
    (osqp:+osqp-data-not-initialized+ 10)
    (osqp:+osqp-func-not-implemented+ 11)
    (osqp:+osqp-adaptive-rho-update-disabled+ 0)
    (osqp:+osqp-adaptive-rho-update-iterations+ 1)
    (osqp:+osqp-adaptive-rho-update-time+ 2)
    (osqp:+osqp-adaptive-rho-update-kkt-error+ 3)
    (osqp:+osqp-infty+ 1d30))
  "The constants bound, with their values in osqp_api_constants.h at v1.0.0.")

(deftest-parametrize constant
    ((name value) :rows *constants*)
  (ok (boundp name) (format nil "~S is bound" name))
  (ok (constantp name) (format nil "~S is a constant" name))
  (ok (eql value (symbol-value name)) (format nil "~S is ~S" name value)))

(defparameter *raw-functions*
  '((osqp:osqp-csc-matrix-set-data "OSQPCscMatrix_set_data")
    (osqp:osqp-capabilities "osqp_capabilities")
    (osqp:osqp-version "osqp_version")
    (osqp:osqp-error-message "osqp_error_message")
    (osqp:osqp-get-dimensions "osqp_get_dimensions")
    (osqp:osqp-setup "osqp_setup")
    (osqp:osqp-solve "osqp_solve")
    (osqp:osqp-cleanup "osqp_cleanup")
    (osqp:osqp-warm-start "osqp_warm_start")
    (osqp:osqp-cold-start "osqp_cold_start")
    (osqp:osqp-update-data-vec "osqp_update_data_vec")
    (osqp:osqp-update-data-mat "osqp_update_data_mat")
    (osqp:osqp-set-default-settings "osqp_set_default_settings")
    (osqp:osqp-update-settings "osqp_update_settings")
    (osqp:osqp-update-rho "osqp_update_rho")
    (osqp:osqp-adjoint-derivative-compute "osqp_adjoint_derivative_compute")
    (osqp:osqp-adjoint-derivative-get-mat "osqp_adjoint_derivative_get_mat")
    (osqp:osqp-adjoint-derivative-get-vec "osqp_adjoint_derivative_get_vec")
    (osqp:osqp-set-default-codegen-defines "osqp_set_default_codegen_defines")
    (osqp:osqp-codegen "osqp_codegen"))
  "Every raw function with the C function it binds: all the library exports.")

(deftest-parametrize raw-function
    ((name c-name) :rows *raw-functions*)
  (ok (cffi:foreign-symbol-pointer c-name) (format nil "the library has ~A" c-name))
  (ok (fboundp name) (format nil "~S is a function" name)))

(deftest foreign-types
  (ok (= 8 (cffi:foreign-type-size *osqp-int*)) "OSQPInt is 64 bits")
  (ok (= 8 (cffi:foreign-type-size *osqp-float*)) "OSQPFloat is a double")
  (cffi:with-foreign-object (cell :int64)
    (setf (cffi:mem-ref cell *osqp-int*) -5000000000)
    (ok (eql -5000000000 (cffi:mem-ref cell *osqp-int*)) "signed, beyond 32 bits")
    (setf (cffi:mem-ref cell *osqp-float*) 1.5d0)
    (ok (eql 1.5d0 (cffi:mem-ref cell :double)))))

(defparameter *structures*
  (list (list "osqp-csc-matrix" *csc-matrix-struct* 64 8
              '(:m :n :p :i :x :nzmax :nz :owned))
        (list "osqp-settings" *settings-struct* 248 8
              '(:device :linsys-solver :allocate-solution :verbose :profiler-level
                :warm-starting :scaling :polishing :rho :rho-is-vec :sigma :alpha
                :cg-max-iter :cg-tol-reduction :cg-tol-fraction :cg-precond
                :adaptive-rho :adaptive-rho-interval :adaptive-rho-fraction
                :adaptive-rho-tolerance :max-iter :eps-abs :eps-rel :eps-prim-inf
                :eps-dual-inf :scaled-termination :check-termination :check-dualgap
                :time-limit :delta :polish-refine-iter))
        (list "osqp-info" *info-struct* 168 32
              '(:status :status-val :status-polish :obj-val :dual-obj-val :prim-res
                :dual-res :duality-gap :iter :rho-updates :rho-estimate :setup-time
                :solve-time :update-time :polish-time :run-time :primdual-int
                :rel-kkt-error))
        (list "osqp-solution" *solution-struct* 32 8
              '(:x :y :prim-inf-cert :dual-inf-cert))
        (list "osqp-solver" *solver-struct* 32 8
              '(:settings :solution :info :work))
        (list "osqp-codegen-defines" *codegen-defines-struct* 48 8
              '(:embedded-mode :float-type :printing-enable :profiling-enable
                :interrupt-enable :derivatives-enable)))
  "Rows of name, CFFI type, size in bytes, size of the first field, and the
slots in the order of the C fields. With 64-bit integers, doubles and pointers
every field after the first lies 8 bytes after the one before: the two enum
fields of the settings are 4-byte ints followed by padding.")

(deftest-parametrize structure-layout
    ((name type size first-size slots) :rows *structures*)
  (ok (= size (cffi:foreign-type-size type)) (format nil "~A is ~D bytes" name size))
  (ok (null (set-exclusive-or slots (cffi:foreign-slot-names type)))
      (format nil "the slots of ~A are keywords named after the C fields" name))
  (ok (equal (loop for nil in slots
                   for k from 0
                   collect (if (zerop k) 0 (+ first-size (* 8 (1- k)))))
             (loop for slot in slots collect (cffi:foreign-slot-offset type slot)))
      (format nil "the fields of ~A lie where C puts them" name)))

(deftest structure-details
  (ok (= 32 (cffi:foreign-slot-count *info-struct* :status))
      "the status of osqp-info is an array of 32 characters")
  (ok (= 4 (cffi:foreign-type-size (cffi:foreign-slot-type *settings-struct* :linsys-solver)))
      "linsys_solver is a C int")
  (ok (= 4 (cffi:foreign-type-size (cffi:foreign-slot-type *settings-struct* :cg-precond)))
      "cg_precond is a C int"))

(defparameter *raw-defaults*
  '((:device 0) (:linsys-solver 1) (:allocate-solution 1) (:verbose 1)
    (:profiler-level 0) (:warm-starting 1) (:scaling 10) (:polishing 0)
    (:rho 0.1d0) (:rho-is-vec 1) (:sigma 1d-6) (:alpha 1.6d0)
    (:cg-max-iter 20) (:cg-tol-reduction 10) (:cg-tol-fraction 0.15d0)
    (:cg-precond 1) (:adaptive-rho 1) (:adaptive-rho-interval 50)
    (:adaptive-rho-fraction 0.4d0) (:adaptive-rho-tolerance 5d0)
    (:max-iter 4000) (:eps-abs 1d-3) (:eps-rel 1d-3) (:eps-prim-inf 1d-4)
    (:eps-dual-inf 1d-4) (:scaled-termination 0) (:check-termination 25)
    (:check-dualgap 1) (:time-limit 1d10) (:delta 1d-6) (:polish-refine-iter 3))
  "What osqp_set_default_settings writes, from osqp_api_constants.h at v1.0.0
for a build with doubles and the built-in algebra.")

(deftest-parametrize raw-default-setting
    ((slot value) :rows *raw-defaults*)
  (cffi:with-foreign-object (settings *settings-struct*)
    (ok (null (multiple-value-list (osqp:osqp-set-default-settings settings)))
        "osqp-set-default-settings returns nothing")
    (ok (eql value (cffi:foreign-slot-value settings *settings-struct* slot))
        (format nil "~S defaults to ~S" slot value))))

(deftest-parametrize raw-error-message
    ((flag text)
     (1 "Problem data validation.")
     (2 "Solver settings validation.")
     (3 "Linear system solver initialization.")
     (5 "Memory allocation.")
     (6 "Solver workspace not initialized.")
     (11 "Function not implemented."))
  (ok (equal text (osqp:osqp-error-message flag))
      (format nil "flag ~D is ~S" flag text)))

(deftest raw-error-message-of-a-non-convex-problem
  (ok (search "non-convex" (osqp:osqp-error-message osqp:+osqp-noncvx-error+))))

(defun set-doubles (pointer values)
  (loop for value in values
        for i from 0
        do (setf (cffi:mem-aref pointer :double i) (coerce value 'double-float))))

(defun set-ints (pointer values)
  (loop for value in values
        for i from 0
        do (setf (cffi:mem-aref pointer *osqp-int* i) value)))

(defun get-doubles (pointer count)
  (loop for i below count collect (cffi:mem-aref pointer :double i)))

(defun slot (pointer type name)
  (cffi:foreign-slot-value pointer type name))

(defun (setf slot) (value pointer type name)
  (setf (cffi:foreign-slot-value pointer type name) value))

(deftest raw-csc-matrix-set-data
  (cffi:with-foreign-objects ((matrix *csc-matrix-struct*)
                              (x :double 4) (i *osqp-int* 4) (p *osqp-int* 3))
    (ok (null (multiple-value-list (osqp:osqp-csc-matrix-set-data matrix 3 2 4 x i p)))
        "it returns nothing")
    ;; M m n nzmax x i p
    (ok (eql 3 (slot matrix *csc-matrix-struct* :m)))
    (ok (eql 2 (slot matrix *csc-matrix-struct* :n)))
    (ok (eql 4 (slot matrix *csc-matrix-struct* :nzmax)))
    (ok (eql -1 (slot matrix *csc-matrix-struct* :nz)) "-1: compressed columns")
    (ok (eql 0 (slot matrix *csc-matrix-struct* :owned)) "the arrays stay the caller's")
    (ok (cffi:pointer-eq x (slot matrix *csc-matrix-struct* :x)))
    (ok (cffi:pointer-eq i (slot matrix *csc-matrix-struct* :i)))
    (ok (cffi:pointer-eq p (slot matrix *csc-matrix-struct* :p)))))

(deftest raw-solve
  ;; *DEMO-QP* through the raw functions and structures alone: the argument
  ;; order of OSQPCscMatrix_set_data and osqp_setup, the slots of the solver,
  ;; its info, solution and settings, and every update function.
  (cffi:with-foreign-objects ((settings *settings-struct*)
                              (p *csc-matrix-struct*) (a *csc-matrix-struct*)
                              (solver-out :pointer)
                              (q :double 2) (l :double 3) (u :double 3)
                              (p-x :double 3) (p-i *osqp-int* 3) (p-p *osqp-int* 3)
                              (a-x :double 4) (a-i *osqp-int* 4) (a-p *osqp-int* 3)
                              (m-out *osqp-int*) (n-out *osqp-int*))
    (osqp:osqp-set-default-settings settings)
    (setf (slot settings *settings-struct* :verbose) 0
          (slot settings *settings-struct* :polishing) 1
          (slot settings *settings-struct* :eps-abs) 1d-9
          (slot settings *settings-struct* :eps-rel) 1d-9)
    (set-doubles q '(1 1))
    (set-doubles l '(1 0 0))
    (set-doubles u '(1 7/10 7/10))
    (set-doubles p-x '(4 1 2))
    (set-ints p-i '(0 0 1))
    (set-ints p-p '(0 1 3))
    (set-doubles a-x '(1 1 1 1))
    (set-ints a-i '(0 1 0 2))
    (set-ints a-p '(0 2 4))
    (osqp:osqp-csc-matrix-set-data p 2 2 3 p-x p-i p-p)
    (osqp:osqp-csc-matrix-set-data a 3 2 4 a-x a-i a-p)
    (setf (cffi:mem-ref solver-out :pointer) (cffi:null-pointer))
    ;; solverp P q A l u m n settings
    (ok (eql 0 (osqp:without-float-traps
                 (osqp:osqp-setup solver-out p q a l u 3 2 settings))))
    (let ((solver (cffi:mem-ref solver-out :pointer)))
      (ok (not (cffi:null-pointer-p solver)))
      (unwind-protect
           (let ((info (slot solver *solver-struct* :info))
                 (solution (slot solver *solver-struct* :solution))
                 (solver-settings (slot solver *solver-struct* :settings)))
             (flet ((status-string ()
                      (cffi:foreign-string-to-lisp
                       (cffi:foreign-slot-pointer info *info-struct* :status)))
                    (solve ()
                      (osqp:without-float-traps (osqp:osqp-solve solver))))
               (ok (null (multiple-value-list (osqp:osqp-get-dimensions solver m-out n-out))))
               (ok (eql 3 (cffi:mem-ref m-out *osqp-int*)) "m first")
               (ok (eql 2 (cffi:mem-ref n-out *osqp-int*)) "then n")
               (ok (eql osqp:+osqp-unsolved+ (slot info *info-struct* :status-val)))
               (ok (equal "unsolved" (status-string)))
               (ok (eql 1 (slot solver-settings *settings-struct* :polishing))
                   "the solver has its own copy of the settings")
               (ok (eql 0 (solve)))
               (ok (eql osqp:+osqp-solved+ (slot info *info-struct* :status-val)))
               (ok (equal "solved" (status-string)))
               (ok (eql osqp:+osqp-polish-success+ (slot info *info-struct* :status-polish)))
               (ok (approx= 47/25 (slot info *info-struct* :obj-val)))
               (ok (plusp (slot info *info-struct* :iter)))
               (ok (every #'approx= '(3/10 7/10)
                          (get-doubles (slot solution *solution-struct* :x) 2)))
               (ok (every #'approx= '(-29/10 0 1/5)
                          (get-doubles (slot solution *solution-struct* :y) 3)))
               (ok (every (lambda (entry) (eql 2143289344d0 entry))
                          (get-doubles (slot solution *solution-struct* :prim-inf-cert) 3))
                   "no certificate: OSQP 1.0.0 fills the array with its marker, OSQP_NAN")
               (ok (every (lambda (entry) (eql 2143289344d0 entry))
                          (get-doubles (slot solution *solution-struct* :dual-inf-cert) 2)))
               ;; settings and rho
               (setf (slot settings *settings-struct* :max-iter) 50)
               (ok (eql 0 (osqp:osqp-update-settings solver settings)))
               (ok (eql 50 (slot solver-settings *settings-struct* :max-iter)))
               (ok (eql 0 (osqp:without-float-traps (osqp:osqp-update-rho solver 0.2d0))))
               (ok (eql 0.2d0 (slot solver-settings *settings-struct* :rho)))
               (setf (slot settings *settings-struct* :max-iter) 4000)
               (ok (eql 0 (osqp:osqp-update-settings solver settings)))
               ;; q_new l_new u_new: the change named q in *CHANGED-PROBLEMS*
               (set-doubles q '(1 -3))
               (ok (eql 0 (osqp:without-float-traps
                            (osqp:osqp-update-data-vec solver q (cffi:null-pointer)
                                                       (cffi:null-pointer)))))
               (ok (eql 0 (solve)))
               (ok (every #'approx= '(3/10 7/10)
                          (get-doubles (slot solution *solution-struct* :x) 2)))
               (ok (every #'approx= '(-29/10 0 21/5)
                          (get-doubles (slot solution *solution-struct* :y) 3)))
               (ok (approx= -23/25 (slot info *info-struct* :obj-val)))
               ;; back to q = (1 1), then Px_new Px_new_idx P_new_n Ax_new Ax_new_idx
               ;; A_new_n: the change named p-values
               (set-doubles q '(1 1))
               (ok (eql 0 (osqp:without-float-traps
                            (osqp:osqp-update-data-vec solver q (cffi:null-pointer)
                                                       (cffi:null-pointer)))))
               (set-doubles p-x '(2 1 4))
               (ok (eql 0 (osqp:without-float-traps
                            (osqp:osqp-update-data-mat solver p-x (cffi:null-pointer) 3
                                                       (cffi:null-pointer) (cffi:null-pointer) 0))))
               (ok (eql 0 (solve)))
               (ok (every #'approx= '(7/10 3/10)
                          (get-doubles (slot solution *solution-struct* :x) 2)))
               (ok (approx= 47/25 (slot info *info-struct* :obj-val)))
               ;; x y
               (set-doubles q '(7/10 3/10))
               (set-doubles l '(-29/10 1/5 0))
               (ok (eql 0 (osqp:without-float-traps (osqp:osqp-warm-start solver q l))))
               (ok (null (multiple-value-list (osqp:osqp-cold-start solver)))
                   "osqp-cold-start returns nothing")
               (ok (eql 0 (solve)))
               (ok (eql osqp:+osqp-solved+ (slot info *info-struct* :status-val)))))
        (ok (eql 0 (osqp:osqp-cleanup solver)))))))

(deftest-parametrize raw-setup-flag
    ((p-value lower upper eps-abs flag)
     :ids ("accepted" "lower-above-upper" "non-convex" "negative-tolerance")
     (1 0 1 1d-3 0)
     (1 1 0 1d-3 1)
     (-1 0 1 1d-3 4)
     (1 0 1 -1d0 2))
  ;; One variable, one row: minimise p x^2 / 2 subject to lower <= x <= upper.
  ;; The raw layer returns OSQP's flag; nothing is signalled.
  (cffi:with-foreign-objects ((settings *settings-struct*)
                              (p *csc-matrix-struct*) (a *csc-matrix-struct*)
                              (solver-out :pointer)
                              (q :double 1) (l :double 1) (u :double 1)
                              (p-x :double 1) (p-i *osqp-int* 1) (p-p *osqp-int* 2)
                              (a-x :double 1) (a-i *osqp-int* 1) (a-p *osqp-int* 2))
    (osqp:osqp-set-default-settings settings)
    (setf (slot settings *settings-struct* :verbose) 0
          (slot settings *settings-struct* :eps-abs) eps-abs)
    (set-doubles q '(0))
    (set-doubles l (list lower))
    (set-doubles u (list upper))
    (set-doubles p-x (list p-value))
    (set-ints p-i '(0))
    (set-ints p-p '(0 1))
    (set-doubles a-x '(1))
    (set-ints a-i '(0))
    (set-ints a-p '(0 1))
    (osqp:osqp-csc-matrix-set-data p 1 1 1 p-x p-i p-p)
    (osqp:osqp-csc-matrix-set-data a 1 1 1 a-x a-i a-p)
    (setf (cffi:mem-ref solver-out :pointer) (cffi:null-pointer))
    (let ((returned (osqp:without-float-traps
                      (osqp:osqp-setup solver-out p q a l u 1 1 settings))))
      (ok (eql flag returned) (format nil "osqp_setup answers ~D" flag))
      (when (eql 0 returned)
        (ok (eql 0 (osqp:osqp-cleanup (cffi:mem-ref solver-out :pointer))))))))

(deftest raw-derivatives-and-codegen
  ;; On a safe handle through OSQP-POINTER: the functions the safe layer does
  ;; not cover.
  (with-solved (o status polish *demo-qp* *tight*)
    (cffi:with-foreign-objects ((defines *codegen-defines-struct*)
                                (dx :double 2) (dy :double 3)
                                (dq :double 2) (dl :double 3) (du :double 3))
      (let ((solver (osqp:osqp-pointer o)))
        (set-doubles dx '(1 1))
        (set-doubles dy '(0 0 0))
        (osqp:without-float-traps
          (ok (eql 0 (osqp:osqp-adjoint-derivative-compute solver dx dy)))
          (ok (eql 0 (osqp:osqp-adjoint-derivative-get-vec solver dq dl du))))
        (ok (every (lambda (entry) (typep entry 'double-float)) (get-doubles dq 2)))
        (ok (null (multiple-value-list (osqp:osqp-set-default-codegen-defines defines)))
            "osqp-set-default-codegen-defines returns nothing")
        (ok (eql 1 (slot defines *codegen-defines-struct* :embedded-mode)))
        (ok (eql 0 (slot defines *codegen-defines-struct* :float-type)))
        (ok (eql osqp:+osqp-func-not-implemented+
                 (osqp:osqp-codegen solver "" "unused_" defines))
            "code generation is off in this build")))))

(deftest without-float-traps
  (ok (equal '(1 2) (multiple-value-list (osqp:without-float-traps (values 1 2))))
      "the values of the body")
  (ok (equal '(3) (multiple-value-list (osqp:call-without-float-traps (lambda () 3)))))
  (ok (eq :thrown (catch 'out (osqp:without-float-traps (throw 'out :thrown))))))
