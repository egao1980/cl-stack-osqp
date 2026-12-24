(in-package #:cl-stack-osqp/tests)

;;; Solving through the safe layer: statuses are values, the answers are fresh
;;; vectors of doubles, and what OSQP measured is in INFO. The expected optima
;;; are those of *SOLVED-PROBLEMS*, shown right by arithmetic in
;;; fixtures-test.lisp.

(deftest-parametrize polished-solve
    ((name problem x y objective) :rows *solved-problems*)
  ;; With polishing and tolerances of 1d-9 OSQP reaches the exact optimum to
  ;; *POLISHED-TOLERANCE*.
  (with-solved (o status polish problem *tight*)
    (ok (eq :solved status) (format nil "~A is solved" name))
    (ok (eq (if (zerop (problem-m problem)) :no-active-set :success) polish)
        "polished; with no rows there is no active set to polish on")
    (ok (eq :solved (osqp:status o)))
    (multiple-value-bind (solved-x solved-y) (osqp:solution o)
      (ok (vector-approx= x solved-x) (format nil "~A: the optimum" name))
      (ok (vector-approx= y solved-y) (format nil "~A: the multipliers" name))
      (ok (optimal-p problem solved-x solved-y 1d-8)
          "the optimality conditions hold, by arithmetic over the problem"))
    (ok (approx= objective (osqp:objective-value o)) (format nil "~A: the objective" name))))

(deftest-parametrize default-solve
    ((name problem x y objective) :rows *solved-problems*)
  ;; At OSQP's defaults (tolerances of 1d-3, no polishing) the answer is the
  ;; optimum to *DEFAULT-TOLERANCE* only.
  (with-solved (o status polish problem)
    (ok (eq :solved status) (format nil "~A is solved" name))
    (ok (eq :not-performed polish))
    (multiple-value-bind (solved-x solved-y) (osqp:solution o)
      (ok (vector-approx= x solved-x *default-tolerance*))
      (ok (vector-approx= y solved-y *default-tolerance*)))
    (ok (approx= objective (osqp:objective-value o) *default-tolerance*))
    (ok (and (plusp (osqp:iterations o))
             (zerop (mod (osqp:iterations o) 25)))
        "termination is checked every 25 iterations")))

(deftest solve-returns-the-status-and-the-polish-status
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (ok (equal '(:solved :not-performed) (multiple-value-list (osqp:solve o))))
      (osqp:close-osqp o)))
  (let ((o (make-problem *demo-qp* :polishing t)))
    (unwind-protect
         (ok (equal '(:solved :success) (multiple-value-list (osqp:solve o))))
      (osqp:close-osqp o)))
  (let ((o (make-problem *free-qp* :polishing t)))
    (unwind-protect
         (ok (equal '(:solved :no-active-set) (multiple-value-list (osqp:solve o))))
      (osqp:close-osqp o))))

(deftest before-the-first-solve
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (progn
           (ok (eq :unsolved (osqp:status o)))
           (ok (eq :unsolved (osqp:info o :status)))
           (ok (equal "unsolved" (osqp:info o :status-string)))
           (ok (eq :not-performed (osqp:info o :status-polish)))
           (ok (eql 0 (osqp:iterations o)))
           (let ((condition (signalled 'osqp:osqp-error (lambda () (osqp:solution o)))))
             (ok (typep condition 'osqp:osqp-error) "no solution to give yet")
             (ok (null (osqp:osqp-error-status condition)))
             (ok (equal "solution" (osqp:osqp-error-operation condition))))
           (ok (equal '(nil nil)
                      (multiple-value-list (osqp:primal-infeasibility-certificate o))))
           (ok (equal '(nil nil)
                      (multiple-value-list (osqp:dual-infeasibility-certificate o)))))
      (osqp:close-osqp o))))

(defparameter *info-keys*
  '(:status :status-string :status-polish :obj-val :dual-obj-val :prim-res
    :dual-res :duality-gap :iter :rho-updates :rho-estimate :setup-time
    :solve-time :update-time :polish-time :run-time :primdual-int :rel-kkt-error))

(deftest info-after-a-solve
  (with-solved (o status polish *demo-qp* *tight*)
    (let ((info (osqp:info o)))
      (ok (equal *info-keys* (plist-keys info)) "every key, in the order of the C structure")
      (ok (eq :solved (getf info :status)))
      (ok (equal "solved" (getf info :status-string)) "OSQP's own text")
      (ok (eq :success (getf info :status-polish)))
      (ok (typep (getf info :iter) '(integer 1)))
      (ok (typep (getf info :rho-updates) '(integer 0)))
      (ok (loop for key in '(:obj-val :dual-obj-val :prim-res :dual-res :duality-gap
                             :rho-estimate :setup-time :solve-time :update-time
                             :polish-time :run-time :primdual-int :rel-kkt-error)
                always (typep (getf info key) 'double-float))
          "doubles for the rest")
      (ok (approx= 47/25 (getf info :obj-val)))
      (ok (approx= 47/25 (getf info :dual-obj-val)) "no gap at the optimum")
      (ok (<= 0 (getf info :prim-res) 1d-9) "the norm of the primal residual")
      (ok (<= 0 (getf info :dual-res) 1d-9) "the norm of the dual residual")
      (ok (approx= (getf info :duality-gap)
                   (- (getf info :obj-val) (getf info :dual-obj-val))
                   1d-12)
          "the primal less the dual objective")
      (ok (every (lambda (key) (<= 0 (getf info key)))
                 '(:setup-time :solve-time :update-time :polish-time :run-time)))
      (ok (loop for key in *info-keys*
                always (equal (getf info key) (osqp:info o key)))
          "one value by key")
      (ok (eql (getf info :iter) (osqp:iterations o)))
      (ok (eql (getf info :obj-val) (osqp:objective-value o))))))

(deftest info-at-default-settings
  ;; What OSQP measured, not what is true of the exact optimum: the demo
  ;; problem stops after 25 iterations with residuals near its 1d-3.
  (with-solved (o status polish *demo-qp*)
    (ok (eql 25 (osqp:iterations o)))
    (ok (< 0 (osqp:info o :prim-res) 1d-2))
    (ok (< 0 (osqp:info o :dual-res) 1d-2))
    (ok (< 0 (abs (osqp:info o :duality-gap)) 1d-2))
    (ok (approx= (osqp:info o :duality-gap)
                 (- (osqp:info o :obj-val) (osqp:info o :dual-obj-val))
                 1d-12))
    (ok (eq :not-performed (osqp:info o :status-polish)))
    (ok (eql 0d0 (osqp:info o :polish-time)))))

(deftest unknown-info
  (with-solved (o status polish *demo-qp*)
    (let ((condition (signalled 'osqp:osqp-argument-error
                                (lambda () (osqp:info o :no-such-info)))))
      (ok (typep condition 'osqp:osqp-argument-error))
      (ok (null (osqp:osqp-error-status condition))))))

(deftest solution-vectors-are-fresh
  (with-solved (o status polish *demo-qp* *tight*)
    (multiple-value-bind (x1 y1) (osqp:solution o)
      (ok (double-vector-p x1 2) "one double per variable")
      (ok (double-vector-p y1 3) "one double per row")
      (fill x1 99d0)
      (fill y1 99d0)
      (multiple-value-bind (x2 y2) (osqp:solution o)
        (ok (not (eq x1 x2)))
        (ok (not (eq y1 y2)))
        (ok (vector-approx= '(3/10 7/10) x2) "the caller's vector is not the solver's")
        (ok (vector-approx= '(-29/10 0 1/5) y2)))))
  (with-solved (o status polish *free-qp* *tight*)
    (multiple-value-bind (x y) (osqp:solution o)
      (ok (double-vector-p x 2))
      (ok (double-vector-p y 0) "no rows: an empty vector of doubles"))))

(deftest sequences-and-reals-of-any-kind
  ;; Vectors as well as lists, integers, ratios and floats of both kinds, and
  ;; column starts with the closing entry.
  (osqp:with-osqp (o :q #(1 1.0) :l #(1 0 0.0d0) :u (vector 1 7/10 0.7d0)
                     :p-start #(0 1 3) :p-index #(0 0 1) :p-value #(4 1.0 2)
                     :a-start '(0 2 4) :a-index #(0 1 0 2) :a-value #(1 1 1.0d0 1)
                     :settings *tight*)
    (ok (eq :solved (osqp:solve o)))
    (multiple-value-bind (x y) (osqp:solution o)
      (ok (vector-approx= '(3/10 7/10) x))
      (ok (vector-approx= '(-29/10 0 1/5) y))))
  (osqp:with-osqp (o :q '(1 1) :l '(1 0 0) :u '(1 0.7 0.7)
                     :p-start '(0 1) :p-index '(0 0 1) :p-value '(4 1 2)
                     :a-start '(0 2) :a-index '(0 1 0 2) :a-value '(1 1 1 1)
                     :settings *tight*)
    (ok (eq :solved (osqp:solve o)))
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o) 1d-6)
        "a single float is coerced: 0.7 is 0.7 to seven digits")))

(deftest a-bound-of-infinity-is-no-bound
  ;; *BUDGET-QP* with OSQP's infinity, and more, where it has NIL.
  (let ((problem (replace-keys *budget-qp*
                               :l (list (- (osqp:infinity)) 0 0)
                               :u (list 2 (osqp:infinity) 1d31))))
    (with-solved (o status polish problem *tight*)
      (ok (eq :solved status))
      (multiple-value-bind (x y) (osqp:solution o)
        (ok (vector-approx= '(1/4 7/4) x))
        (ok (vector-approx= '(3/2 0 0) y)))
      (ok (approx= -49/8 (osqp:objective-value o))))))

(deftest-parametrize status-keyword
    ((code keyword)
     (1 :solved) (2 :solved-inaccurate) (3 :primal-infeasible)
     (4 :primal-infeasible-inaccurate) (5 :dual-infeasible)
     (6 :dual-infeasible-inaccurate) (7 :max-iter-reached)
     (8 :time-limit-reached) (9 :non-convex) (10 :interrupted) (11 :unsolved))
  (ok (eq keyword (osqp:status-keyword code))))

(deftest-parametrize polish-status-keyword
    ((code keyword)
     (-2 :linsys-error) (-1 :failed) (0 :not-performed) (1 :success) (2 :no-active-set))
  (ok (eq keyword (osqp:polish-status-keyword code))))

(deftest-parametrize error-keyword
    ((code keyword)
     (1 :data-validation) (2 :settings-validation) (3 :linsys-solver-init)
     (4 :non-convex) (5 :mem-alloc) (6 :workspace-not-init) (7 :algebra-load)
     (8 :fopen) (9 :codegen-defines) (10 :data-not-initialized)
     (11 :func-not-implemented))
  (ok (eq keyword (osqp:error-keyword code))))

(deftest keywords-of-the-raw-constants
  (ok (eq :solved (osqp:status-keyword osqp:+osqp-solved+)))
  (ok (eq :non-convex (osqp:status-keyword osqp:+osqp-non-cvx+)))
  (ok (eq :interrupted (osqp:status-keyword osqp:+osqp-sigint+)))
  (ok (eq :unsolved (osqp:status-keyword osqp:+osqp-unsolved+)))
  (ok (eq :no-active-set
          (osqp:polish-status-keyword osqp:+osqp-polish-no-active-set-found+)))
  (ok (eq :non-convex (osqp:error-keyword osqp:+osqp-noncvx-error+)))
  (ok (eq :func-not-implemented (osqp:error-keyword osqp:+osqp-func-not-implemented+))))
