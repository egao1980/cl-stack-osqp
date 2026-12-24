(in-package #:cl-stack-osqp/tests)

;;; The fixtures themselves, by exact arithmetic and with no call to OSQP: every
;;; optimum, multiplier, objective and proof the other files expect of the
;;; library is first shown to be right for its problem. These pass whatever the
;;; binding does.

(deftest-parametrize fixture-optimum
    ((name problem x y objective) :rows *solved-problems*)
  (ok (feasible-p problem x 0) (format nil "~A: the optimum keeps every row" name))
  (ok (zerop (stationarity-residual problem x y))
      (format nil "~A: P x + q + A' y = 0" name))
  (ok (multiplier-signs-p problem x y 0)
      (format nil "~A: the multipliers obey the sign rule" name))
  (ok (= objective (objective problem x)) (format nil "~A: the objective" name)))

(deftest-parametrize fixture-changed-optimum
    ((name kind arguments problem x y objective) :rows *changed-problems*)
  (ok (member kind '(:vectors :matrices)))
  (ok (evenp (length arguments)))
  (ok (optimal-p problem x y 0)
      (format nil "~A: the optimality conditions hold exactly" name))
  (ok (= objective (objective problem x)) (format nil "~A: the objective" name)))

(deftest fixture-infeasibility-proofs
  (ok (eql -1 (primal-certificate-gap *infeasible-bounds-qp* '(-1 1))))
  (ok (eql -1 (primal-certificate-gap *infeasible-bounds-qp* '(-3 3)))
      "a proof at any positive scale")
  (ok (null (primal-certificate-gap *infeasible-bounds-qp* '(1 -1)))
      "the opposite sign uses bounds that are not there")
  (ok (eql -2 (primal-certificate-gap *infeasible-rows-qp* '(1 -1 0))))
  (ok (null (primal-certificate-gap *infeasible-rows-qp* '(1 1 0)))
      "the rows do not cancel")
  (ok (null (primal-certificate-gap *demo-qp* '(1 0 0)))
      "a feasible problem has no proof")
  (ok (null (primal-certificate-gap *infeasible-bounds-qp* '(0 0)))))

(deftest fixture-unbounded-directions
  (ok (dual-certificate-p *unbounded-lp* '(1)))
  (ok (dual-certificate-p *unbounded-lp* '(7)) "at any positive scale")
  (ng (dual-certificate-p *unbounded-lp* '(-1)) "the other way leaves the row")
  (ok (dual-certificate-p *unbounded-qp* '(0 1 0)))
  (ng (dual-certificate-p *unbounded-qp* '(1 1 0)) "P d is not 0")
  (ng (dual-certificate-p *unbounded-qp* '(0 1 1)) "the equality row moves")
  (ng (dual-certificate-p *unbounded-qp* '(0 -1 0)) "the objective rises")
  (ng (dual-certificate-p *demo-qp* '(1 -1)) "a bounded problem has none"))

(deftest-parametrize fixture-generated
    ((seed) :rows (mapcar #'list *generated-seeds*))
  (multiple-value-bind (problem x y objective) (generated-qp 200 300 seed)
    (ok (= 200 (problem-n problem) (length x)))
    (ok (= 300 (problem-m problem) (length y)))
    (ok (every #'integerp (getf problem :q)) "integer data")
    (ok (optimal-p problem x y 0) "the optimality conditions hold exactly")
    (ok (= objective (objective problem x)))
    (let ((p (problem-p problem)))
      (ok (loop for i below 200
                always (> (aref p i i)
                          (loop for j below 200
                                unless (= i j) sum (abs (aref p i j)))))
          "P is strictly diagonally dominant: positive definite, one optimum"))
    (ok (<= 100 (count 0 y :test-not #'eql) 200)
        "about half of the rows are active")
    (ok (some #'null (getf problem :l)) "rows without a lower bound")
    (ok (some #'null (getf problem :u)) "rows without an upper bound")
    (ok (some #'eql (getf problem :l) (getf problem :u)) "equalities")
    (ok (equal (list problem x y objective)
               (multiple-value-list (generated-qp 200 300 seed)))
        "the same problem from the same seed")))
