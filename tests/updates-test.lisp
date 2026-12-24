(in-package #:cl-stack-osqp/tests)

;;; Changes that keep the factorisation's pattern: UPDATE-VECTORS (q, l, u) and
;;; UPDATE-MATRICES (the stored values of P and A). Each change of
;;; *CHANGED-PROBLEMS* is made on a solved handle and compared with a fresh
;;; handle on the changed problem and with the optimum worked out by hand.

(defun apply-update (o kind arguments)
  (ecase kind
    (:vectors (apply #'osqp:update-vectors o arguments))
    (:matrices (apply #'osqp:update-matrices o arguments))))

(deftest-parametrize update-against-a-fresh-handle
    ((name kind arguments problem x y objective) :rows *changed-problems*)
  (with-solved (o status polish *demo-qp* *tight*)
    (ok (eq :solved status))
    (ok (eq o (apply-update o kind arguments)) "the update returns the handle")
    (ok (equal '(:solved :success) (multiple-value-list (osqp:solve o)))
        (format nil "~A: solved again after the change" name))
    (multiple-value-bind (updated-x updated-y) (osqp:solution o)
      (ok (vector-approx= x updated-x) "the optimum of the changed problem")
      (ok (vector-approx= y updated-y) "its multipliers")
      (ok (approx= objective (osqp:objective-value o)) "its objective")
      (with-solved (fresh fresh-status fresh-polish problem *tight*)
        (ok (eq :solved fresh-status))
        (multiple-value-bind (fresh-x fresh-y) (osqp:solution fresh)
          (ok (vector-approx= fresh-x updated-x) "as a fresh handle on the changed problem")
          (ok (vector-approx= fresh-y updated-y))
          (ok (approx= (osqp:objective-value fresh) (osqp:objective-value o))))))))

(deftest-parametrize update-before-the-first-solve
    ((name kind arguments problem x y objective) :rows *changed-problems*)
  (declare (ignore problem))
  (let ((o (apply #'make-problem *demo-qp* *tight*)))
    (unwind-protect
         (progn
           (apply-update o kind arguments)
           (ok (eq :solved (osqp:solve o)) (format nil "~A" name))
           (multiple-value-bind (updated-x updated-y) (osqp:solution o)
             (ok (vector-approx= x updated-x))
             (ok (vector-approx= y updated-y)))
           (ok (approx= objective (osqp:objective-value o))))
      (osqp:close-osqp o))))

(deftest updates-undone
  ;; Changing back gives the first answer back.
  (with-solved (o status polish *demo-qp* *tight*)
    (osqp:update-vectors o :q '(1 -3) :l '(2 nil nil) :u '(2 nil 4/5))
    (osqp:update-matrices o :p-value '(2 1 4) :a-value '(1 1 2 1))
    (osqp:solve o)
    (osqp:update-vectors o :q '(1 1) :l '(1 0 0) :u '(1 7/10 7/10))
    (osqp:update-matrices o :p-value '(4 1 2) :a-value '(1 1 1 1))
    (ok (eq :solved (osqp:solve o)))
    (multiple-value-bind (x y) (osqp:solution o)
      (ok (vector-approx= '(3/10 7/10) x))
      (ok (vector-approx= '(-29/10 0 1/5) y)))
    (ok (approx= 47/25 (osqp:objective-value o)))))

(deftest-parametrize update-of-the-wrong-length
    ((kind arguments)
     :ids ("short-q" "long-q" "short-l" "long-u" "good-q-bad-l"
           "short-p-value" "long-p-value" "short-a-value" "long-a-value"
           "p-index-and-values-differ" "a-index-and-values-differ")
     (:vectors '(:q (1)))
     (:vectors '(:q (1 2 3)))
     (:vectors '(:l (1 0)))
     (:vectors '(:u (1 1 1 1)))
     (:vectors '(:q (1 -3) :l (1)))
     (:matrices '(:p-value (4 1)))
     (:matrices '(:p-value (4 1 2 3)))
     (:matrices '(:a-value (1 1 1)))
     (:matrices '(:a-value (1 1 1 1 1)))
     (:matrices '(:p-value (4 1) :p-index (0)))
     (:matrices '(:a-value (2) :a-index (0 1))))
  (with-solved (o status polish *demo-qp* *tight*)
    (let ((condition (signalled 'osqp:osqp-argument-error
                                (lambda () (apply-update o kind arguments)))))
      (ok (typep condition 'osqp:osqp-argument-error))
      (ok (null (osqp:osqp-error-status condition)) "the C API was not called"))
    (ok (eq :solved (osqp:solve o)))
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o)) "nothing was changed")
    (ok (approx= 47/25 (osqp:objective-value o)))))

(deftest-parametrize update-with-a-value-that-is-no-real
    ((kind arguments)
     :ids ("q" "l" "u" "p-value" "a-value")
     (:vectors '(:q (1 :a)))
     (:vectors '(:l (1 "0" 0)))
     (:vectors '(:u (1 #c(0 1) 1)))
     (:matrices '(:p-value (4 :one 2)))
     (:matrices '(:a-value (1 1 "1" 1))))
  (with-solved (o status polish *demo-qp* *tight*)
    (ok (typep (signalled 'type-error (lambda () (apply-update o kind arguments)))
               'type-error))
    (ok (eq :solved (osqp:solve o)))
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o)) "nothing was changed")))

(deftest-parametrize bounds-osqp-refuses
    ((arguments)
     :ids ("lower-above-the-stored-upper" "upper-below-the-stored-lower" "both-given")
     ('(:l (2 0 0)))
     ('(:u (0 7/10 7/10)))
     ('(:l (1 1 0) :u (1 1/2 7/10))))
  ;; A lower bound above an upper one: osqp_update_data_vec answers a flag, and
  ;; that is an OSQP-ERROR, not an argument error. OSQP keeps the old bounds.
  (with-solved (o status polish *demo-qp* *tight*)
    (let ((condition (signalled 'osqp:osqp-error
                                (lambda () (apply #'osqp:update-vectors o arguments)))))
      (ok (typep condition 'osqp:osqp-error))
      (ok (not (typep condition 'osqp:osqp-argument-error)))
      (ok (eql 1 (osqp:osqp-error-status condition)))
      (ok (eq :data-validation (osqp:osqp-error-code condition)))
      (ok (equal "osqp_update_data_vec" (osqp:osqp-error-operation condition))))
    (ok (eq :solved (osqp:solve o)) "the handle still works")
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o)) "on the bounds it had")))
