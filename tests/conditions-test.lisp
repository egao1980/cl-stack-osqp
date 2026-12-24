(in-package #:cl-stack-osqp/tests)

;;; Conditions: OSQP-ERROR for a flag of the C API or a solution that is not
;;; there, OSQP-ARGUMENT-ERROR for arguments that do not fit each other (the C
;;; API is not called), OSQP-CLOSED-ERROR for a closed handle (handle-test), and
;;; TYPE-ERROR for an argument of the wrong Lisp type.

(deftest condition-types
  (ok (subtypep 'osqp:osqp-error 'error))
  (ok (subtypep 'osqp:osqp-closed-error 'osqp:osqp-error))
  (ok (subtypep 'osqp:osqp-argument-error 'osqp:osqp-error))
  (ng (subtypep 'osqp:osqp-closed-error 'osqp:osqp-argument-error))
  (ng (subtypep 'osqp:osqp-argument-error 'osqp:osqp-closed-error))
  (ng (subtypep 'osqp:osqp-error 'type-error)))

(deftest-parametrize setup-refused
    ((problem status code)
     :ids ("non-convex" "lower-above-upper" "p-below-the-diagonal")
     ;; P = (-1)
     ('(:q (0) :p-start (0) :p-index (0) :p-value (-1)) 4 :non-convex)
     ;; 1 <= x <= 0
     ('(:q (0) :l (1) :u (0) :a-start (0) :a-index (0) :a-value (1)) 1 :data-validation)
     ;; P with an entry in row 1 of column 0: not an upper triangle
     ('(:q (0 0) :p-start (0 2) :p-index (0 1 1) :p-value (1 1 1)) 1 :data-validation))
  (let ((condition (signalled 'osqp:osqp-error (lambda () (make-problem problem)))))
    (ok (typep condition 'osqp:osqp-error))
    (ok (not (typep condition 'osqp:osqp-argument-error)) "OSQP itself refused")
    (ok (not (typep condition 'osqp:osqp-closed-error)))
    (ok (eql status (osqp:osqp-error-status condition)) "the flag osqp_setup answered")
    (ok (eq code (osqp:osqp-error-code condition)) "and its keyword")
    (ok (equal "osqp_setup" (osqp:osqp-error-operation condition)))
    (ok (equal (osqp:osqp-error-message status) (osqp:osqp-error-message condition))
        "OSQP's own text for the flag")
    (let ((report (princ-to-string condition)))
      (ok (search "osqp_setup" report) "the report names the operation")
      (ok (search (osqp:osqp-error-message condition) report) "and carries the message"))))

(deftest non-convex-message
  (let ((condition (signalled 'osqp:osqp-error
                              (lambda ()
                                (osqp:make-osqp :q '(0) :p-start '(0) :p-index '(0)
                                                :p-value '(-1))))))
    (ok (search "non-convex" (osqp:osqp-error-message condition)))))

(deftest an-indefinite-p-is-non-convex
  ;; P = ((1 2) (2 1)) has the eigenvalue -1.
  (let ((condition (signalled 'osqp:osqp-error
                              (lambda ()
                                (osqp:make-osqp :q '(0 0) :p-start '(0 1) :p-index '(0 0 1)
                                                :p-value '(1 2 1))))))
    (ok (typep condition 'osqp:osqp-error))
    (ok (eq :non-convex (osqp:osqp-error-code condition)))))

(deftest no-solution-to-give
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (let ((condition (signalled 'osqp:osqp-error (lambda () (osqp:solution o)))))
           (ok (typep condition 'osqp:osqp-error))
           (ok (not (typep condition 'osqp:osqp-argument-error)))
           (ok (null (osqp:osqp-error-status condition)) "the C API was not called")
           (ok (null (osqp:osqp-error-code condition)) "so there is no code")
           (ok (null (osqp:osqp-error-message condition)) "and no text of OSQP's")
           (ok (equal "solution" (osqp:osqp-error-operation condition)))
           (ok (search "solution" (princ-to-string condition))
               "the report names the operation"))
      (osqp:close-osqp o))))

(deftest-parametrize lengths-that-do-not-fit
    ((arguments)
     :ids ("l-and-u" "p-index-and-value" "p-start-too-short" "p-start-too-long"
           "p-start-does-not-end-at-the-count" "p-without-starts"
           "a-index-and-value" "a-start-too-short" "a-start-too-long"
           "a-start-does-not-end-at-the-count")
     ('(:q (1 1) :l (0) :u (1 2)
        :a-start (0 1) :a-index (0 0) :a-value (1 1)))
     ('(:q (1 1) :p-start (0 1) :p-index (0 1) :p-value (1)))
     ('(:q (1 1) :p-start (0) :p-index (0 1) :p-value (1 1)))
     ('(:q (1 1) :p-start (0 1 2 2) :p-index (0 1) :p-value (1 1)))
     ('(:q (1 1) :p-start (0 1 3) :p-index (0 1) :p-value (1 1)))
     ('(:q (1 1) :p-index (0 1) :p-value (1 1)))
     ('(:q (1 1) :l (0) :u (1) :a-start (0 1) :a-index (0 0) :a-value (1)))
     ('(:q (1 1) :l (0) :u (1) :a-start (0) :a-index (0 0) :a-value (1 1)))
     ('(:q (1 1) :l (0) :u (1) :a-start (0 1 2 2) :a-index (0 0) :a-value (1 1)))
     ('(:q (1 1) :l (0) :u (1) :a-start (0 1 1) :a-index (0 0) :a-value (1 1))))
  ;; Two variables. Each plist is wrong in one length only.
  (let ((condition (signalled 'osqp:osqp-argument-error
                              (lambda () (apply #'osqp:make-osqp arguments)))))
    (ok (typep condition 'osqp:osqp-argument-error))
    (ok (typep condition 'osqp:osqp-error))
    (ok (null (osqp:osqp-error-status condition)) "the C API was not reached")
    (ok (null (osqp:osqp-error-code condition)))
    (ok (null (osqp:osqp-error-message condition)))
    (ok (stringp (osqp:osqp-error-operation condition)))
    (ok (plusp (length (princ-to-string condition))) "it has a report")))

(deftest the-same-lengths-fit-when-right
  ;; The problems of LENGTHS-THAT-DO-NOT-FIT with the one length put right:
  ;; minimise (x1^2 + x2^2) / 2 + x1 + x2 subject to 0 <= x1 + x2 <= 1.
  (osqp:with-osqp (o :q '(1 1) :l '(0) :u '(1)
                     :p-start '(0 1 2) :p-index '(0 1) :p-value '(1 1)
                     :a-start '(0 1 2) :a-index '(0 0) :a-value '(1 1)
                     :settings *tight*)
    (ok (eq :solved (osqp:solve o)))
    ;; The free minimum (-1 -1) breaks the row; on x1 + x2 = 0 the optimum is
    ;; (0 0) with the multiplier -1.
    (multiple-value-bind (x y) (osqp:solution o)
      (ok (vector-approx= '(0 0) x))
      (ok (vector-approx= '(-1) y)))))

(deftest-parametrize arguments-of-the-wrong-type
    ((arguments)
     :ids ("q-entry" "q-not-a-sequence" "l-entry" "u-entry" "p-value-entry"
           "p-index-entry" "a-value-entry" "a-start-entry")
     ('(:q (1 :x)))
     ('(:q 5))
     ('(:q (1) :l ("a") :u (1) :a-start (0) :a-index (0) :a-value (1)))
     ('(:q (1) :l (0) :u (:big) :a-start (0) :a-index (0) :a-value (1)))
     ('(:q (1) :p-start (0) :p-index (0) :p-value ("x")))
     ('(:q (1) :p-start (0) :p-index (0.5) :p-value (1)))
     ('(:q (1) :l (0) :u (1) :a-start (0) :a-index (0) :a-value (#c(1 1))))
     ('(:q (1) :l (0) :u (1) :a-start (:zero) :a-index (0) :a-value (1))))
  (ok (typep (signalled 'type-error (lambda () (apply #'osqp:make-osqp arguments)))
             'type-error)
      "a TYPE-ERROR, raised before the C API is reached"))

(deftest-parametrize error-message-of-a-flag-and-of-a-condition
    ((flag)
     (1) (2) (4))
  ;; OSQP-ERROR-MESSAGE is the raw osqp_error_message on a flag and the reader
  ;; of the message on a condition.
  (ok (stringp (osqp:osqp-error-message flag)))
  (ok (plusp (length (osqp:osqp-error-message flag)))))

(deftest statuses-are-not-conditions
  ;; An infeasible problem, an unbounded one and a limit all return.
  (ok (null (signalled 'error (lambda () (with-solved (o status polish *infeasible-rows-qp*) status)))))
  (ok (null (signalled 'error (lambda () (with-solved (o status polish *unbounded-lp*) status)))))
  (ok (null (signalled 'error (lambda ()
                                (with-solved (o status polish *demo-qp* '(:max-iter 1))
                                  status))))))
