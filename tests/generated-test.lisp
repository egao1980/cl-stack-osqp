(in-package #:cl-stack-osqp/tests)

;;; Generated strictly convex problems of 200 variables and 300 rows whose
;;; optimum, multipliers and objective are known by construction (GENERATED-QP;
;;; the construction itself is checked in fixtures-test.lisp).

(deftest-parametrize generated-problem
    ((seed) :rows (mapcar #'list *generated-seeds*))
  ;; Polished, OSQP meets the known answer to *POLISHED-TOLERANCE*: measured
  ;; errors are below 1d-11 in x, y and the objective.
  (multiple-value-bind (problem x y objective) (generated-qp 200 300 seed)
    (with-solved (o status polish problem '(:polishing t))
      (ok (eq :solved status))
      (ok (eq :success polish))
      (ok (eql 200 (osqp:num-variables o)))
      (ok (eql 300 (osqp:num-constraints o)))
      (multiple-value-bind (solved-x solved-y) (osqp:solution o)
        (ok (vector-approx= x solved-x) "the optimum known by construction")
        (ok (vector-approx= y solved-y) "its multipliers")
        (ok (optimal-p problem solved-x solved-y 1d-8)
            "the optimality conditions hold, by arithmetic over the problem"))
      (ok (approx= objective (osqp:objective-value o)))
      (ok (approx= objective (osqp:info o :dual-obj-val)) "no duality gap"))))

(deftest-parametrize generated-problem-unpolished
    ((seed) :rows (mapcar #'list *generated-seeds*))
  ;; At OSQP's defaults the answer is near the optimum only: measured errors
  ;; are up to 1.1d-2 in x and 4d-6, relative, in the objective.
  (multiple-value-bind (problem x y objective) (generated-qp 200 300 seed)
    (declare (ignore y))
    (with-solved (o status polish problem)
      (ok (eq :solved status))
      (ok (eq :not-performed polish))
      (ok (vector-approx= x (osqp:solution o) 5d-2))
      (ok (approx= objective (osqp:objective-value o) 1d-4))
      (ok (feasible-p problem (osqp:solution o) 5d-2)))))

(deftest generated-problem-warm-started
  ;; From the known answer a solve has nothing to do.
  (multiple-value-bind (problem x y) (generated-qp 200 300 1)
    (let ((cold (iterations-to-solve problem *every-iteration*))
          (warm (iterations-to-solve problem *every-iteration*
                                     (lambda (o) (osqp:warm-start o :x x :y y)))))
      (ok (< warm cold) (format nil "~D iterations from the answer, ~D from cold" warm cold))
      (ok (<= warm 5)))))
