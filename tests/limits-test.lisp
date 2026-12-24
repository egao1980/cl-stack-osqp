(in-package #:cl-stack-osqp/tests)

;;; Limits and warm starts. A limit is a status with the last iterate, not a
;;; condition; a warm start changes how many iterations a solve takes, never
;;; its answer.

(deftest-parametrize iteration-limit
    ((limit) (1) (2) (5) (10) (20) (40))
  ;; Tolerances of 1d-12 are out of reach in so few iterations, so the limit
  ;; is what stops the solve, after exactly that many.
  (with-solved (o status polish *demo-qp* (list :max-iter limit :eps-abs 1d-12 :eps-rel 1d-12))
    (ok (eq :max-iter-reached status) "a status, nothing is signalled")
    (ok (eq :not-performed polish))
    (ok (eq :max-iter-reached (osqp:status o)))
    (ok (equal "maximum iterations reached" (osqp:info o :status-string)))
    (ok (eql limit (osqp:iterations o)))
    (multiple-value-bind (x y) (osqp:solution o)
      (ok (double-vector-p x 2) "the last iterate is returned")
      (ok (double-vector-p y 3)))
    (ok (equal '(nil nil) (multiple-value-list (osqp:primal-infeasibility-certificate o))))
    (ok (equal '(nil nil) (multiple-value-list (osqp:dual-infeasibility-certificate o))))))

(deftest raising-the-iteration-limit
  (with-solved (o status polish *demo-qp* '(:max-iter 5 :eps-abs 1d-9 :eps-rel 1d-9 :polishing t))
    (ok (eq :max-iter-reached status))
    (ok (eq :max-iter-reached (osqp:solve o)) "five more are still too few")
    (ok (eql 5 (osqp:iterations o)) "the count is that of the last solve")
    (setf (osqp:setting o :max-iter) 4000)
    (ok (equal '(:solved :success) (multiple-value-list (osqp:solve o))))
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o)))
    (ok (approx= 47/25 (osqp:objective-value o)))))

(deftest time-limit
  ;; A limit of a nanosecond has passed before the first iteration ends.
  (with-solved (o status polish *diet-lp* '(:time-limit 1d-9))
    (ok (eq :time-limit-reached status) "a status, nothing is signalled")
    (ok (eq :time-limit-reached (osqp:status o)))
    (ok (equal "run time limit reached" (osqp:info o :status-string)))
    (multiple-value-bind (x y) (osqp:solution o)
      (ok (double-vector-p x 2) "the last iterate is returned")
      (ok (double-vector-p y 4)))
    (setf (osqp:setting o :time-limit) 100)
    (ok (eq :solved (osqp:solve o)) "with time to spare it solves")))

;;; Warm starts, with termination checked at every iteration so that the
;;; counts are exact. Measured on OSQP 1.0.0: 60 iterations from cold on
;;; *DEMO-QP* at tolerances of 1d-6, 1 from the solution.

(defparameter *every-iteration* '(:check-termination 1 :eps-abs 1d-6 :eps-rel 1d-6))

(defun iterations-to-solve (problem settings &optional prepare)
  "The iterations a fresh handle on PROBLEM takes to solve, after PREPARE, a
function of the handle, was called. Second value: the optimum found."
  (apply #'osqp:call-with-osqp
         (lambda (o)
           (when prepare (funcall prepare o))
           (assert (eq :solved (osqp:solve o)))
           (values (osqp:iterations o) (osqp:solution o)))
         :settings settings
         problem))

(deftest-parametrize warm-start-from-the-solution
    ((name problem x y objective) :rows (remove "free" *solved-problems* :key #'first :test #'equal))
  (declare (ignore objective))
  (let ((cold (iterations-to-solve problem *every-iteration*)))
    (multiple-value-bind (warm solved-x)
        (iterations-to-solve problem *every-iteration*
                             (lambda (o) (osqp:warm-start o :x x :y y)))
      (ok (< warm cold)
          (format nil "~A: ~D iterations from the solution, ~D from cold" name warm cold))
      (ok (<= warm 5) "started at the optimum there is nothing left to do")
      (ok (vector-approx= x solved-x 1d-5) "the answer is the same"))))

(deftest warm-start-returns-the-handle-and-takes-either-part
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (progn
           (ok (eq o (osqp:warm-start o :x '(3/10 7/10) :y '(-29/10 0 1/5))))
           (ok (eq o (osqp:warm-start o :x #(0.3d0 0.7d0))) "x alone")
           (ok (eq o (osqp:warm-start o :y '(-29/10 0 1/5))) "y alone")
           (ok (eq o (osqp:warm-start o)) "neither")
           (ok (eq :unsolved (osqp:status o)) "a warm start is not a solve")
           (ok (eq :solved (osqp:solve o)))
           (ok (vector-approx= '(3/10 7/10) (osqp:solution o) *default-tolerance*)))
      (osqp:close-osqp o))))

(deftest a-second-solve-starts-from-the-first
  (let ((o (apply #'make-problem *demo-qp* *every-iteration*)))
    (unwind-protect
         (let ((first (progn (osqp:solve o) (osqp:iterations o)))
               (second (progn (osqp:solve o) (osqp:iterations o))))
           (ok (< second first)
               (format nil "~D iterations, then ~D: :warm-starting is on by default"
                       first second))
           (ok (eq :solved (osqp:status o))))
      (osqp:close-osqp o))))

(deftest cold-start
  ;; With rho fixed a solve from cold takes the same iterations every time.
  (let ((o (apply #'make-problem *demo-qp* :adaptive-rho :disabled *every-iteration*)))
    (unwind-protect
         (let* ((first (progn (osqp:solve o) (osqp:iterations o)))
                (warm (progn (osqp:solve o) (osqp:iterations o)))
                (returned (osqp:cold-start o))
                (cold (progn (osqp:solve o) (osqp:iterations o))))
           (ok (eq o returned) "cold-start returns the handle")
           (ok (< warm first))
           (ok (= cold first)
               (format nil "~D iterations from cold, ~D warm, ~D after cold-start"
                       first warm cold)))
      (osqp:close-osqp o)))
  (let ((cold (iterations-to-solve *demo-qp* *every-iteration*))
        (forgotten (iterations-to-solve *demo-qp* *every-iteration*
                                        (lambda (o)
                                          (osqp:warm-start o :x '(3/10 7/10) :y '(-29/10 0 1/5))
                                          (osqp:cold-start o)))))
    (ok (= cold forgotten) "a cold start forgets a warm start")))

(deftest warm-starting-off
  ;; Without :warm-starting every solve starts from cold.
  (let ((o (apply #'make-problem *demo-qp* :warm-starting nil :adaptive-rho :disabled
                  *every-iteration*)))
    (unwind-protect
         (let ((first (progn (osqp:solve o) (osqp:iterations o)))
               (second (progn (osqp:solve o) (osqp:iterations o))))
           (ok (= first second)))
      (osqp:close-osqp o))))

(deftest-parametrize warm-start-of-the-wrong-length
    ((arguments)
     :ids ("short-x" "long-x" "short-y" "long-y" "good-x-bad-y")
     ('(:x (1)))
     ('(:x (1 2 3)))
     ('(:y (1 2)))
     ('(:y (1 2 3 4)))
     ('(:x (1 2) :y (1))))
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (let ((condition (signalled 'osqp:osqp-argument-error
                                     (lambda () (apply #'osqp:warm-start o arguments)))))
           (ok (typep condition 'osqp:osqp-argument-error))
           (ok (null (osqp:osqp-error-status condition)) "the C API was not called"))
      (osqp:close-osqp o))))

(deftest warm-start-with-a-value-that-is-no-real
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (progn
           (ok (typep (signalled 'type-error (lambda () (osqp:warm-start o :x '(1 :a))))
                      'type-error))
           (ok (typep (signalled 'type-error (lambda () (osqp:warm-start o :y '(1 "2" 3))))
                      'type-error)))
      (osqp:close-osqp o))))
