(in-package #:cl-stack-osqp/tests)

;;; Infeasible and unbounded problems: statuses, not conditions, each with a
;;; certificate that is checked here by arithmetic over the problem.

(deftest-parametrize primal-infeasible
    ((problem expected)
     :ids ("bounds" "rows")
     (*infeasible-bounds-qp* '(-1 1))
     (*infeasible-rows-qp* '(1 -1 0)))
  (with-solved (o status polish problem)
    (ok (eq :primal-infeasible status) "a status, nothing is signalled")
    (ok (eq :not-performed polish))
    (ok (eq :primal-infeasible (osqp:status o)))
    (ok (equal "primal infeasible" (osqp:info o :status-string)))
    (multiple-value-bind (certificate exists-p) (osqp:primal-infeasibility-certificate o)
      (ok (eq t exists-p))
      (ok (double-vector-p certificate (problem-m problem)) "one double per row")
      (let ((gap (primal-certificate-gap problem certificate)))
        (ok gap "A' v = 0, and v uses only bounds that are there")
        (ok (and gap (minusp gap))
            "the bounds it uses sum to less than 0: no point keeps every row"))
      (let ((scale (max-abs certificate)))
        (ok (vector-approx= expected
                            (map '(simple-array double-float (*))
                                 (lambda (entry) (/ entry scale))
                                 certificate)
                            1d-3)
            "up to scale, the proof worked out by hand"))
      (ok (not (eq certificate (osqp:primal-infeasibility-certificate o)))
          "a fresh vector on every call"))
    (ok (equal '(nil nil) (multiple-value-list (osqp:dual-infeasibility-certificate o)))
        "no certificate of the other kind")
    (let ((condition (signalled 'osqp:osqp-error (lambda () (osqp:solution o)))))
      (ok (typep condition 'osqp:osqp-error) "OSQP has no point to give")
      (ok (not (typep condition 'osqp:osqp-argument-error)))
      (ok (null (osqp:osqp-error-status condition)) "the C API was not asked")
      (ok (null (osqp:osqp-error-code condition)))
      (ok (equal "solution" (osqp:osqp-error-operation condition))))))

(deftest-parametrize dual-infeasible
    ((problem expected)
     :ids ("linear" "quadratic")
     (*unbounded-lp* '(1))
     (*unbounded-qp* '(0 1 0)))
  (with-solved (o status polish problem)
    (ok (eq :dual-infeasible status) "a status, nothing is signalled")
    (ok (eq :not-performed polish))
    (ok (eq :dual-infeasible (osqp:status o)))
    (ok (equal "dual infeasible" (osqp:info o :status-string)))
    (multiple-value-bind (certificate exists-p) (osqp:dual-infeasibility-certificate o)
      (ok (eq t exists-p))
      (ok (double-vector-p certificate (problem-n problem)) "one double per variable")
      (ok (dual-certificate-p problem certificate)
          "P d = 0, q'd < 0 and A d keeps every bound: the objective falls for ever")
      (let ((scale (max-abs certificate)))
        (ok (vector-approx= expected
                            (map '(simple-array double-float (*))
                                 (lambda (entry) (/ entry scale))
                                 certificate)
                            1d-3)
            "up to scale, the direction worked out by hand"))
      (ok (not (eq certificate (osqp:dual-infeasibility-certificate o)))
          "a fresh vector on every call"))
    (ok (equal '(nil nil) (multiple-value-list (osqp:primal-infeasibility-certificate o)))
        "no certificate of the other kind")
    (let ((condition (signalled 'osqp:osqp-error (lambda () (osqp:solution o)))))
      (ok (typep condition 'osqp:osqp-error) "OSQP has no point to give")
      (ok (null (osqp:osqp-error-status condition)))
      (ok (equal "solution" (osqp:osqp-error-operation condition))))))

(deftest-parametrize no-certificate-when-solved
    ((name problem x y objective) :rows *solved-problems*)
  ;; Outside the matching status OSQP fills its certificate arrays with a
  ;; marker (2143289344.0 in 1.0.0). The safe layer never returns it.
  (declare (ignore x y objective))
  (with-solved (o status polish problem)
    (ok (eq :solved status) (format nil "~A is solved" name))
    (ok (equal '(nil nil) (multiple-value-list (osqp:primal-infeasibility-certificate o))))
    (ok (equal '(nil nil) (multiple-value-list (osqp:dual-infeasibility-certificate o))))))

(deftest a-feasible-problem-after-an-infeasible-one
  ;; A handle is not spoilt by an infeasible answer: moving the bounds apart
  ;; makes the same solver solve. x >= 1 and x <= 0 become x >= 1 and x <= 3,
  ;; with q = (1): the least x is 1.
  (let ((o (make-problem *infeasible-bounds-qp* :polishing t)))
    (unwind-protect
         (progn
           (ok (eq :primal-infeasible (osqp:solve o)))
           (osqp:update-vectors o :q '(1) :u '(nil 3))
           (ok (eq :solved (osqp:solve o)))
           (ok (vector-approx= '(1) (osqp:solution o) 1d-6))
           (ok (equal '(nil nil)
                      (multiple-value-list (osqp:primal-infeasibility-certificate o)))
               "the certificate went with the status"))
      (osqp:close-osqp o))))
