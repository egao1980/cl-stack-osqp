(in-package #:cl-stack-osqp/tests)

;;; Settings: keywords named after the fields of OSQPSettings. Booleans read as
;;; T or NIL, floats as doubles, the three enumerations as keywords, the rest
;;; as integers.

(defparameter *default-settings*
  '(:device 0 :linsys-solver :direct :allocate-solution t :verbose t
    :profiler-level 0 :warm-starting t :scaling 10 :polishing nil
    :rho 0.1d0 :rho-is-vec t :sigma 1d-6 :alpha 1.6d0
    :cg-max-iter 20 :cg-tol-reduction 10 :cg-tol-fraction 0.15d0
    :cg-precond :diagonal :adaptive-rho :iterations :adaptive-rho-interval 50
    :adaptive-rho-fraction 0.4d0 :adaptive-rho-tolerance 5d0
    :max-iter 4000 :eps-abs 1d-3 :eps-rel 1d-3 :eps-prim-inf 1d-4
    :eps-dual-inf 1d-4 :scaled-termination nil :check-termination 25
    :check-dualgap t :time-limit 1d10 :delta 1d-6 :polish-refine-iter 3)
  "OSQP's defaults as the safe layer reads them, in the order of the C structure:
*RAW-DEFAULTS* with the booleans and enumerations translated.")

(defparameter *handle-defaults* (replace-keys *default-settings* :verbose nil)
  "The settings of a handle made with none given: OSQP's, but quiet.")

(defun call-with-demo (function &rest settings)
  "Call FUNCTION with a fresh handle on *DEMO-QP*, closed afterwards."
  (let ((o (apply #'make-problem *demo-qp* settings)))
    (unwind-protect (funcall function o)
      (osqp:close-osqp o))))

(defmacro with-demo ((o &rest settings) &body body)
  `(call-with-demo (lambda (,o) ,@body) ,@settings))

(defun plain-osqp-error-p (condition)
  "An OSQP-ERROR raised for a flag of the C API: not one of its subclasses."
  (and (typep condition 'osqp:osqp-error)
       (not (typep condition 'osqp:osqp-argument-error))
       (not (typep condition 'osqp:osqp-closed-error))))

(deftest default-settings
  (ok (equal *default-settings* (osqp:default-settings))
      "every setting with OSQP's default, in the order of the C structure")
  (ok (= 31 (length (plist-keys (osqp:default-settings))))))

(deftest settings-of-a-fresh-handle
  (with-demo (o)
    (ok (equal *handle-defaults* (osqp:settings o))
        "OSQP's defaults, except that :verbose is NIL")))

(deftest-parametrize default-setting
    ((name value)
     :rows (loop for (name value) on *handle-defaults* by #'cddr
                 collect (list name value)))
  (with-demo (o)
    (ok (eql value (osqp:setting o name)) (format nil "~S is ~S" name value))))

(deftest settings-given-at-setup
  ;; Every setting but :allocate-solution may be given to MAKE-OSQP, the ones
  ;; OSQP reads only at setup among them. Reals of any kind are accepted.
  (let ((given '(:device 0 :linsys-solver :direct :verbose nil :profiler-level 1
                 :warm-starting nil :scaling 0 :polishing t :rho 1/2
                 :rho-is-vec nil :sigma 1d-5 :alpha 5/4
                 :cg-max-iter 30 :cg-tol-reduction 5 :cg-tol-fraction 1/4
                 :cg-precond :none :adaptive-rho :disabled :adaptive-rho-interval 30
                 :adaptive-rho-fraction 1/2 :adaptive-rho-tolerance 3
                 :max-iter 123 :eps-abs 1d-5 :eps-rel 1d-5 :eps-prim-inf 1d-5
                 :eps-dual-inf 1d-5 :scaled-termination t :check-termination 5
                 :check-dualgap nil :time-limit 10 :delta 1d-5 :polish-refine-iter 5))
        (read '(:device 0 :linsys-solver :direct :allocate-solution t :verbose nil
                :profiler-level 1 :warm-starting nil :scaling 0 :polishing t
                :rho 0.5d0 :rho-is-vec nil :sigma 1d-5 :alpha 1.25d0
                :cg-max-iter 30 :cg-tol-reduction 5 :cg-tol-fraction 0.25d0
                :cg-precond :none :adaptive-rho :disabled :adaptive-rho-interval 30
                :adaptive-rho-fraction 0.5d0 :adaptive-rho-tolerance 3d0
                :max-iter 123 :eps-abs 1d-5 :eps-rel 1d-5 :eps-prim-inf 1d-5
                :eps-dual-inf 1d-5 :scaled-termination t :check-termination 5
                :check-dualgap nil :time-limit 10d0 :delta 1d-5 :polish-refine-iter 5)))
    (let ((o (apply #'make-problem *demo-qp* given)))
      (unwind-protect
           (progn
             (ok (equal read (osqp:settings o)))
             (ok (eq :solved (osqp:solve o)) "and the solver works with them"))
        (osqp:close-osqp o)))))

(deftest-parametrize adaptive-rho-at-setup
    ((value) (:disabled) (:iterations) (:time) (:kkt-error))
  (with-demo (o :adaptive-rho value)
    (ok (eq value (osqp:setting o :adaptive-rho)))
    (ok (eq :solved (osqp:solve o)))))

(deftest-parametrize setting-round-trip
    ((name given read)
     (:max-iter 77 77)
     (:eps-abs 1/1000000 1d-6)
     (:eps-rel 1d-5 1d-5)
     (:eps-prim-inf 1/100000 1d-5)
     (:eps-dual-inf 1d-6 1d-6)
     (:rho 1/2 0.5d0)
     (:rho 2 2d0)
     (:alpha 1 1d0)
     (:time-limit 5 5d0)
     (:delta 1d-5 1d-5)
     (:cg-tol-fraction 1/4 0.25d0)
     (:polishing t t)
     (:polishing 5 t)
     (:warm-starting nil nil)
     (:scaled-termination :yes t)
     (:check-dualgap nil nil)
     (:verbose nil nil)
     (:check-termination 10 10)
     (:check-termination 0 0)
     (:polish-refine-iter 4 4)
     (:cg-max-iter 30 30)
     (:cg-tol-reduction 5 5)
     (:profiler-level 1 1)
     (:cg-precond :none :none)
     (:cg-precond :diagonal :diagonal))
  (with-demo (o)
    (ok (eql given (setf (osqp:setting o name) given)) "SETF returns the value given")
    (ok (eql read (osqp:setting o name)) (format nil "~S reads as ~S" name read))
    (ok (equal (replace-keys *handle-defaults* name read) (osqp:settings o))
        "and no other setting changed")))

(deftest update-settings
  (with-demo (o)
    (ok (eq o (osqp:update-settings o :max-iter 50 :eps-abs 1d-5 :rho 3/10 :polishing t))
        "it returns the handle")
    (ok (equal (replace-keys *handle-defaults*
                             :max-iter 50 :eps-abs 1d-5 :rho 0.3d0 :polishing t)
               (osqp:settings o))
        "several settings at once")
    (ok (eq o (osqp:update-settings o)) "none at all is allowed")
    (ok (eql 50 (osqp:setting o :max-iter)))))

(deftest settings-changed-on-a-handle-take-effect
  (with-demo (o :eps-abs 1d-9 :eps-rel 1d-9)
    (setf (osqp:setting o :max-iter) 5)
    (ok (eq :max-iter-reached (osqp:solve o)))
    (ok (eql 5 (osqp:iterations o)))
    (osqp:update-settings o :max-iter 4000 :polishing t)
    (ok (equal '(:solved :success) (multiple-value-list (osqp:solve o))))
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o)))))

(deftest-parametrize unknown-setting
    ((operation)
     :ids ("make-osqp" "setting" "setf-setting" "update-settings" "update-settings-after-a-good-one")
     ((lambda (o) (declare (ignore o)) (make-problem *demo-qp* :no-such-setting 1)))
     ((lambda (o) (osqp:setting o :no-such-setting)))
     ((lambda (o) (setf (osqp:setting o :no-such-setting) 1)))
     ((lambda (o) (osqp:update-settings o :no-such-setting 1)))
     ((lambda (o) (osqp:update-settings o :max-iter 99 :no-such-setting 1))))
  (with-demo (o)
    (let ((condition (signalled 'osqp:osqp-argument-error (lambda () (funcall operation o)))))
      (ok (typep condition 'osqp:osqp-argument-error))
      (ok (null (osqp:osqp-error-status condition)) "the C API was not called")
      (ok (equal *handle-defaults* (osqp:settings o)) "nothing was changed"))))

(deftest-parametrize mistyped-setting
    ((name value)
     (:max-iter 1.5)
     (:max-iter "100")
     (:max-iter nil)
     (:check-termination 2.0d0)
     (:eps-abs "small")
     (:eps-abs :small)
     (:rho nil)
     (:alpha #c(1 1))
     (:cg-precond :jacobi)
     (:cg-precond 1)
     (:cg-precond "none"))
  ;; A value of the wrong Lisp type is a TYPE-ERROR before the C API is
  ;; reached, at setup and on a handle alike.
  (ok (typep (signalled 'type-error (lambda () (make-problem *demo-qp* name value)))
             'type-error)
      (format nil "MAKE-OSQP refuses ~S for ~S" value name))
  (with-demo (o)
    (ok (typep (signalled 'type-error (lambda () (setf (osqp:setting o name) value)))
               'type-error)
        (format nil "(SETF SETTING) refuses ~S for ~S" value name))
    (ok (typep (signalled 'type-error
                          (lambda () (osqp:update-settings o :polishing t name value)))
               'type-error))
    (ok (equal *handle-defaults* (osqp:settings o)) "nothing was changed")))

(deftest-parametrize mistyped-setup-setting
    ((name value)
     (:linsys-solver :cholesky)
     (:linsys-solver 1)
     (:adaptive-rho :sometimes)
     (:adaptive-rho 1)
     (:scaling 2.5)
     (:sigma "small")
     (:device :gpu))
  (ok (typep (signalled 'type-error (lambda () (make-problem *demo-qp* name value)))
             'type-error)
      (format nil "MAKE-OSQP refuses ~S for ~S" value name)))

(deftest-parametrize setting-refused-at-setup
    ((name value)
     (:eps-abs -1)
     (:eps-rel -1)
     (:eps-prim-inf -1)
     (:eps-dual-inf 0)
     (:rho 0)
     (:rho -1)
     (:sigma 0)
     (:alpha 0)
     (:alpha 2)
     (:max-iter 0)
     (:scaling -1)
     (:time-limit 0)
     (:delta 0)
     (:polish-refine-iter -1)
     (:check-termination -1)
     (:adaptive-rho-interval -1)
     (:adaptive-rho-fraction 0)
     (:adaptive-rho-tolerance 1/2)
     (:linsys-solver :indirect))
  ;; A value of the right type that OSQP refuses: osqp_setup answers
  ;; OSQP_SETTINGS_VALIDATION_ERROR. (:indirect: this build has no indirect
  ;; solver.)
  (let ((condition (signalled 'osqp:osqp-error (lambda () (make-problem *demo-qp* name value)))))
    (ok (plain-osqp-error-p condition)
        (format nil "OSQP refuses ~S for ~S" value name))
    (ok (eql 2 (osqp:osqp-error-status condition)))
    (ok (eq :settings-validation (osqp:osqp-error-code condition)))
    (ok (equal "osqp_setup" (osqp:osqp-error-operation condition)))))

(deftest-parametrize setting-refused-on-a-handle
    ((name value)
     (:eps-abs -1)
     (:eps-rel -1)
     (:eps-prim-inf 0)
     (:max-iter 0)
     (:alpha 0)
     (:alpha 3)
     (:time-limit -1)
     (:delta 0)
     (:polish-refine-iter -1)
     (:check-termination -1)
     (:cg-max-iter 0))
  (with-demo (o)
    (let ((condition (signalled 'osqp:osqp-error
                                (lambda () (setf (osqp:setting o name) value)))))
      (ok (plain-osqp-error-p condition)
          (format nil "OSQP refuses ~S for ~S" value name))
      (ok (eql 2 (osqp:osqp-error-status condition)))
      (ok (eq :settings-validation (osqp:osqp-error-code condition)))
      (ok (equal "osqp_update_settings" (osqp:osqp-error-operation condition)))
      (ok (equal *handle-defaults* (osqp:settings o))
          "a change that signals leaves the settings as they were"))))

(deftest-parametrize rho-refused-on-a-handle
    ((value) (0) (-1))
  ;; :rho goes through osqp_update_rho.
  (with-demo (o)
    (let ((condition (signalled 'osqp:osqp-error
                                (lambda () (setf (osqp:setting o :rho) value)))))
      (ok (plain-osqp-error-p condition))
      (ok (integerp (osqp:osqp-error-status condition)))
      (ok (equal "osqp_update_rho" (osqp:osqp-error-operation condition)))
      (ok (equal *handle-defaults* (osqp:settings o))))))

(deftest-parametrize update-settings-is-all-or-nothing
    ((settings)
     :ids ("refused-after-accepted" "refused-before-accepted"
           "rho-refused-after-accepted" "rho-accepted-then-refused"
           "setup-only-after-accepted" "mistyped-after-accepted")
     ('(:max-iter 99 :eps-rel -1))
     ('(:eps-rel -1 :max-iter 99))
     ('(:eps-rel 1d-4 :max-iter 99 :rho -2))
     ('(:rho 3/10 :eps-rel -1))
     ('(:max-iter 99 :scaling 5))
     ('(:max-iter 99 :eps-abs "small")))
  (with-demo (o)
    (ok (typep (signalled 'error (lambda () (apply #'osqp:update-settings o settings)))
               '(or osqp:osqp-error type-error)))
    (ok (equal *handle-defaults* (osqp:settings o))
        "a change that signals leaves the settings as they were")))

(deftest-parametrize setup-only-setting
    ((name value)
     (:device 0)
     (:linsys-solver :direct)
     (:allocate-solution t)
     (:scaling 5)
     (:rho-is-vec nil)
     (:sigma 1d-5)
     (:adaptive-rho :disabled)
     (:adaptive-rho-interval 10)
     (:adaptive-rho-fraction 1/2)
     (:adaptive-rho-tolerance 2))
  ;; OSQP reads these at setup only and would ignore a later change in silence:
  ;; on a handle they are an OSQP-ARGUMENT-ERROR. They can still be read.
  (with-demo (o)
    (ok (eql (getf *handle-defaults* name) (osqp:setting o name)))
    (let ((condition (signalled 'osqp:osqp-argument-error
                                (lambda () (setf (osqp:setting o name) value)))))
      (ok (typep condition 'osqp:osqp-argument-error)
          (format nil "~S cannot change on a handle" name))
      (ok (null (osqp:osqp-error-status condition))))
    (ok (typep (signalled 'osqp:osqp-argument-error
                          (lambda () (osqp:update-settings o name value)))
               'osqp:osqp-argument-error))
    (ok (equal *handle-defaults* (osqp:settings o)) "nothing was changed")))

(deftest-parametrize allocate-solution-cannot-be-given
    ((value) (t) (nil))
  ;; The handle needs the solution OSQP allocates.
  (let ((condition (signalled 'osqp:osqp-argument-error
                              (lambda () (make-problem *demo-qp* :allocate-solution value)))))
    (ok (typep condition 'osqp:osqp-argument-error))
    (ok (null (osqp:osqp-error-status condition)))))
