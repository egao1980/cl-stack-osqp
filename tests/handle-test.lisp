(in-package #:cl-stack-osqp/tests)

;;; The handle of the safe layer: MAKE-OSQP is osqp_setup, CLOSE-OSQP is
;;; osqp_cleanup, WITH-OSQP closes on every exit, and a closed handle never
;;; reaches the C API.

(deftest make-and-close
  (let ((o (make-problem *demo-qp*)))
    (ok (typep o 'osqp:osqp))
    (ok (eq t (osqp:osqp-open-p o)))
    (ok (cffi:pointerp (osqp:osqp-pointer o)))
    (ok (not (cffi:null-pointer-p (osqp:osqp-pointer o))))
    (ok (eq t (osqp:close-osqp o)) "closing an open handle returns T")
    (ok (null (osqp:osqp-open-p o)))
    (ok (null (osqp:close-osqp o)) "closing again is harmless and returns NIL")
    (ok (null (osqp:osqp-open-p o)))))

(deftest dimensions
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (progn
           (ok (eql 2 (osqp:num-variables o)))
           (ok (eql 3 (osqp:num-constraints o)))
           (cffi:with-foreign-objects ((m *osqp-int*) (n *osqp-int*))
             (osqp:osqp-get-dimensions (osqp:osqp-pointer o) m n)
             (ok (eql 3 (cffi:mem-ref m *osqp-int*))
                 "the pointer is the OSQPSolver*, for raw calls")
             (ok (eql 2 (cffi:mem-ref n *osqp-int*)))))
      (osqp:close-osqp o)))
  (let ((o (make-problem *free-qp*)))
    (unwind-protect
         (progn
           (ok (eql 2 (osqp:num-variables o)))
           (ok (eql 0 (osqp:num-constraints o)) "a problem with no rows"))
      (osqp:close-osqp o)))
  (let ((o (make-problem *floor-qp*)))
    (unwind-protect
         (progn
           (ok (eql 3 (osqp:num-variables o)))
           (ok (eql 2 (osqp:num-constraints o))))
      (osqp:close-osqp o))))

(deftest handles-are-distinct
  (let ((a (make-problem *demo-qp*))
        (b (make-problem *demo-qp*)))
    (unwind-protect
         (progn
           (ok (not (eq a b)))
           (ok (not (cffi:pointer-eq (osqp:osqp-pointer a) (osqp:osqp-pointer b))))
           (osqp:close-osqp a)
           (ok (null (osqp:osqp-open-p a)))
           (ok (eq t (osqp:osqp-open-p b)) "closing one leaves the other open")
           (ok (eq :solved (osqp:solve b))))
      (osqp:close-osqp a)
      (osqp:close-osqp b))))

(deftest library-facts
  (ok (eql 1d30 (osqp:infinity)))
  (ok (equal "1.0.0" (osqp:version)))
  (ok (equal '(:direct-solver :update-matrices :derivatives) (osqp:capabilities))
      "the capabilities of this build, in the order of the bits"))

(deftest quiet-by-default
  (let ((o (make-problem *demo-qp*)))
    (unwind-protect
         (ok (null (osqp:setting o :verbose))
             ":verbose is NIL unless given: OSQP prints nothing")
      (osqp:close-osqp o))))

#-(or windows win32 mswindows)
(defun c-stdout-of (function)
  "What FUNCTION writes to the C stdout (descriptor 1), as a string."
  (let ((file (merge-pathnames (format nil "cl-stack-osqp-~36R.txt" (random (expt 36 12) (make-random-state t)))
                               (uiop:temporary-directory))))
    (flet ((flush () (cffi:foreign-funcall "fflush" :pointer (cffi:null-pointer) :int)))
      (unwind-protect
           (let ((saved (cffi:foreign-funcall "dup" :int 1 :int))
                 (handle (cffi:foreign-funcall "fopen" :string (uiop:native-namestring file)
                                                       :string "w" :pointer)))
             (finish-output)
             (flush)
             (unwind-protect
                  (progn
                    (cffi:foreign-funcall "dup2" :int (cffi:foreign-funcall "fileno" :pointer handle :int)
                                                 :int 1 :int)
                    (funcall function)
                    (flush))
               (cffi:foreign-funcall "dup2" :int saved :int 1 :int)
               (cffi:foreign-funcall "close" :int saved :int)
               (cffi:foreign-funcall "fclose" :pointer handle :int))
             (uiop:read-file-string file))
        (delete-file file)))))

;;; cl-stack-osqp#2: these lines went to the C stdout with :VERBOSE off. Not on
;;; Windows: the library has a C runtime of its own there, out of reach.
(deftest nothing-on-the-c-stdout
  #+(or windows win32 mswindows)
  (skip "the C stdout of the library cannot be redirected from here on Windows")
  #-(or windows win32 mswindows)
  (progn
    (ok (search "OSQP" (c-stdout-of (lambda () (osqp:close-osqp (make-problem *free-qp* :verbose t)))))
        "the capture works: a verbose setup prints")
    (ok (equal "" (c-stdout-of
                   (lambda ()
                     (osqp:with-osqp (o :q '(-2 0) :p-start '(0 1 2) :p-index '(0 1) :p-value '(2 2)
                                        :settings '(:polishing t))
                       (osqp:solve o)))))
        "polishing with no active constraint")
    (ok (equal "" (c-stdout-of
                   (lambda ()
                     (signalled 'osqp:osqp-error
                                (lambda () (make-problem *free-qp* :max-iter -1)))
                     (osqp:with-osqp (o :q '(-2 0) :p-start '(0 1 2) :p-index '(0 1) :p-value '(2 2))
                       (signalled 'osqp:osqp-error
                                  (lambda () (osqp:update-settings o :alpha 5)))
                       (signalled 'osqp:osqp-error
                                  (lambda () (osqp:update-matrices o :p-value '(-9 -9))))))))
        "refused calls")))

(deftest make-osqp-copies-its-arguments
  ;; OSQP copies the data at setup, so the sequences given stay the caller's
  ;; and may change afterwards.
  (let* ((q (vector 1 1))
         (u (list 1 7/10 7/10))
         (o (osqp:make-osqp :q q :l '(1 0 0) :u u
                            :p-start '(0 1) :p-index '(0 0 1) :p-value '(4 1 2)
                            :a-start '(0 2) :a-index '(0 1 0 2) :a-value '(1 1 1 1)
                            :settings *tight*)))
    (unwind-protect
         (progn
           (ok (equalp #(1 1) q) "the arguments are not modified")
           (ok (equal '(1 7/10 7/10) u))
           (setf (aref q 0) 100 (first u) -100)
           (ok (eq :solved (osqp:solve o)))
           (ok (vector-approx= '(3/10 7/10) (osqp:solution o))
               "the solver kept the data it was given"))
      (osqp:close-osqp o))))

;;; WITH-OSQP on a problem small enough to write out: minimise x^2 / 2 - x,
;;; least at x = 1 where it is -1/2.

(deftest with-osqp-returns-the-values-of-its-body
  (ok (equal '(:solved 1 2)
             (multiple-value-list
              (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
                (values (osqp:solve o) 1 2)))))
  (ok (null (multiple-value-list
             (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
               (setf *sink* o)
               (values))))))

(deftest with-osqp-passes-the-arguments-of-make-osqp
  (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1)
                     :settings '(:max-iter 123 :polishing t))
    (ok (typep o 'osqp:osqp))
    (ok (eql 1 (osqp:num-variables o)))
    (ok (eql 0 (osqp:num-constraints o)))
    (ok (eql 123 (osqp:setting o :max-iter)))
    (ok (eq t (osqp:setting o :polishing)))
    (ok (eq :solved (osqp:solve o)))
    (ok (vector-approx= '(1) (osqp:solution o) 1d-3))))

(deftest with-osqp-closes-on-normal-exit
  (let ((seen nil))
    (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
      (setf seen o)
      (ok (eq t (osqp:osqp-open-p o))))
    (ok (typep seen 'osqp:osqp))
    (ok (null (osqp:osqp-open-p seen)))))

(deftest with-osqp-closes-on-throw
  (let ((seen nil))
    (ok (eq :thrown
            (catch 'out
              (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
                (setf seen o)
                (throw 'out :thrown)))))
    (ok (typep seen 'osqp:osqp))
    (ok (null (osqp:osqp-open-p seen)))))

(deftest with-osqp-closes-on-return-from
  (let ((seen nil))
    (ok (eq :returned
            (block out
              (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
                (setf seen o)
                (return-from out :returned)))))
    (ok (typep seen 'osqp:osqp))
    (ok (null (osqp:osqp-open-p seen)))))

(deftest with-osqp-closes-on-error
  (let ((seen nil))
    (ok (eq :handled
            (handler-case
                (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
                  (setf seen o)
                  (error "an error of the caller's, mid-solve"))
              (simple-error () :handled))))
    (ok (typep seen 'osqp:osqp))
    (ok (null (osqp:osqp-open-p seen)))))

(deftest with-osqp-closes-after-an-osqp-error
  (let ((seen nil))
    (ok (eq :handled
            (handler-case
                (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
                  (setf seen o)
                  ;; no solution before a solve
                  (setf *sink* (osqp:solution o)))
              (osqp:osqp-error () :handled))))
    (ok (typep seen 'osqp:osqp))
    (ok (null (osqp:osqp-open-p seen)))))

(deftest with-osqp-does-not-run-its-body-after-a-failed-setup
  (let ((ran nil))
    (ok (eq :refused
            (handler-case
                ;; P = (-1): not convex
                (osqp:with-osqp (o :q '(0) :p-start '(0) :p-index '(0) :p-value '(-1))
                  (setf ran o))
              (osqp:osqp-error () :refused))))
    (ok (null ran))))

(deftest with-osqp-tolerates-a-close-in-its-body
  (let ((seen nil))
    (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
      (setf seen o)
      (ok (eq t (osqp:close-osqp o))))
    (ok (null (osqp:osqp-open-p seen)))))

(deftest with-osqp-nests
  (osqp:with-osqp (a :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
    (osqp:with-osqp (b :q '(-2) :p-start '(0) :p-index '(0) :p-value '(1)
                       :settings *tight*)
      (ok (eq :solved (osqp:solve b)))
      (ok (vector-approx= '(2) (osqp:solution b) 1d-6)))
    (ok (eq t (osqp:osqp-open-p a)) "the outer handle outlives the inner one")
    (ok (eq :solved (osqp:solve a)))))

(deftest call-with-osqp
  (let ((seen nil))
    (ok (equal '(:solved 7)
               (multiple-value-list
                (osqp:call-with-osqp (lambda (o)
                                       (setf seen o)
                                       (values (osqp:solve o) 7))
                                     :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1)))))
    (ok (typep seen 'osqp:osqp))
    (ok (null (osqp:osqp-open-p seen)) "closed when the function returns"))
  (let ((seen nil))
    (ok (eq :thrown
            (catch 'out
              (apply #'osqp:call-with-osqp
                     (lambda (o)
                       (setf seen o)
                       (throw 'out :thrown))
                     *demo-qp*))))
    (ok (null (osqp:osqp-open-p seen)) "and when it does not")))

(deftest many-handles-with-non-local-exits
  ;; 300 solvers made, solved and closed in a row, a third of them left by a
  ;; throw: nothing is left open and the library is still sound afterwards.
  (let ((solved 0) (handles '()))
    (dotimes (i 300)
      (catch 'out
        (osqp:with-osqp (o :q '(-1) :p-start '(0) :p-index '(0) :p-value '(1))
          (push o handles)
          (when (eq :solved (osqp:solve o))
            (incf solved))
          (when (zerop (mod i 3))
            (throw 'out nil)))))
    (ok (= 300 solved))
    (ok (= 300 (length handles)))
    (ok (notany #'osqp:osqp-open-p handles)))
  (with-solved (o status polish *demo-qp* *tight*)
    (ok (eq :solved status))
    (ok (vector-approx= '(3/10 7/10) (osqp:solution o)))))

(deftest many-failed-setups
  ;; A setup OSQP refuses leaves nothing behind: 300 in a row, then a good one.
  (let ((refused 0))
    (dotimes (i 300)
      (when (signalled 'osqp:osqp-error
                       (lambda ()
                         (osqp:make-osqp :q '(0) :p-start '(0) :p-index '(0)
                                         :p-value '(-1))))
        (incf refused)))
    (ok (= 300 refused)))
  (with-solved (o status polish *demo-qp* *tight*)
    (ok (eq :solved status))))

(deftest-parametrize closed-handle
    ((operation)
     :ids ("osqp-pointer" "num-variables" "num-constraints"
           "settings" "setting" "setf-setting" "update-settings"
           "solve" "status" "solution"
           "primal-infeasibility-certificate" "dual-infeasibility-certificate"
           "info" "info-key" "iterations" "objective-value"
           "warm-start" "cold-start" "update-vectors" "update-matrices")
     ((lambda (o) (osqp:osqp-pointer o)))
     ((lambda (o) (osqp:num-variables o)))
     ((lambda (o) (osqp:num-constraints o)))
     ((lambda (o) (osqp:settings o)))
     ((lambda (o) (osqp:setting o :max-iter)))
     ((lambda (o) (setf (osqp:setting o :max-iter) 10)))
     ((lambda (o) (osqp:update-settings o :max-iter 10)))
     ((lambda (o) (osqp:solve o)))
     ((lambda (o) (osqp:status o)))
     ((lambda (o) (osqp:solution o)))
     ((lambda (o) (osqp:primal-infeasibility-certificate o)))
     ((lambda (o) (osqp:dual-infeasibility-certificate o)))
     ((lambda (o) (osqp:info o)))
     ((lambda (o) (osqp:info o :iter)))
     ((lambda (o) (osqp:iterations o)))
     ((lambda (o) (osqp:objective-value o)))
     ((lambda (o) (osqp:warm-start o :x '(0 0))))
     ((lambda (o) (osqp:cold-start o)))
     ((lambda (o) (osqp:update-vectors o :q '(1 1))))
     ((lambda (o) (osqp:update-matrices o :p-value '(4 1 2)))))
  ;; A closed handle never reaches the C API: its solver is gone. The handle
  ;; was solved first, so only its being closed can be the reason.
  (let ((o (make-problem *demo-qp*)))
    (osqp:solve o)
    (osqp:close-osqp o)
    (let ((condition (signalled 'osqp:osqp-closed-error (lambda () (funcall operation o)))))
      (ok (typep condition 'osqp:osqp-closed-error))
      (ok (typep condition 'osqp:osqp-error))
      (ok (plusp (length (princ-to-string condition))) "it has a report"))))

(deftest-parametrize not-a-handle
    ((operation)
     :ids ("close-osqp" "osqp-open-p" "osqp-pointer" "solve" "status" "solution")
     ((lambda (x) (osqp:close-osqp x)))
     ((lambda (x) (osqp:osqp-open-p x)))
     ((lambda (x) (osqp:osqp-pointer x)))
     ((lambda (x) (osqp:solve x)))
     ((lambda (x) (osqp:status x)))
     ((lambda (x) (osqp:solution x))))
  ;; An argument of the wrong Lisp type is a TYPE-ERROR.
  (ok (typep (signalled 'type-error (lambda () (funcall operation 5))) 'type-error))
  (ok (typep (signalled 'type-error (lambda () (funcall operation "a handle"))) 'type-error)))
