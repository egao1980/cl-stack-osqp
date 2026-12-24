(in-package #:cl-stack-osqp/tests)

;;; Helpers of the tests. The problems are plain data and the arithmetic over
;;; them is exact (integers and rationals), so what a test expects is worked
;;; out independently of OSQP. Nothing here calls the binding except the
;;; fixtures at the end.

(defvar *sink* nil
  "Receives the value of a form whose call must not be deleted as unused.")

(defparameter *polished-tolerance* 1d-9
  "For answers OSQP polished, or reached with :eps-abs and :eps-rel of 1d-9:
measured errors on these problems are below 1d-10. Relative above 1.")

(defparameter *default-tolerance* 2d-2
  "For answers at OSQP's default settings (:eps-abs and :eps-rel 1d-3, no
polishing): measured errors on these problems are below 8d-3.")

(defparameter *tight* '(:polishing t :eps-abs 1d-9 :eps-rel 1d-9)
  "Settings with which OSQP meets *POLISHED-TOLERANCE* on the small problems.")

(defun approx= (a b &optional (tolerance *polished-tolerance*))
  (<= (abs (- a b)) (* tolerance (max 1 (abs a) (abs b)))))

(defun vector-approx= (expected actual &optional (tolerance *polished-tolerance*))
  "EXPECTED is a sequence of reals; ACTUAL must be a (simple-array double-float
(*)) of the same length, equal to it entry by entry within TOLERANCE."
  (and (typep actual '(simple-array double-float (*)))
       (= (length expected) (length actual))
       (every (lambda (e a) (approx= e a tolerance)) expected actual)))

(defun double-vector-p (object length)
  (and (typep object '(simple-array double-float (*)))
       (= length (length object))))

(defun plist-keys (plist)
  (loop for key in plist by #'cddr collect key))

;;; A problem is a plist of the keyword arguments of MAKE-OSQP: minimise
;;; 1/2 x'Px + q'x subject to l <= Ax <= u, P by its upper triangle and A whole,
;;; both in compressed columns. A bound of NIL is no bound.

(defun problem-n (problem) (length (getf problem :q)))
(defun problem-m (problem) (length (getf problem :l)))

(defun csc-dense (rows columns start index value)
  "The compressed-column matrix as a dense ROWS x COLUMNS array of reals."
  (let ((dense (make-array (list rows columns) :initial-element 0))
        (start (coerce start 'vector))
        (index (coerce index 'vector))
        (value (coerce value 'vector)))
    (when (plusp (length value))
      (dotimes (j columns)
        (loop for k from (aref start j)
                below (if (< (1+ j) (length start)) (aref start (1+ j)) (length value))
              do (setf (aref dense (aref index k) j) (aref value k)))))
    dense))

(defun problem-a (problem)
  "A as a dense m x n array."
  (csc-dense (problem-m problem) (problem-n problem)
             (getf problem :a-start) (getf problem :a-index) (getf problem :a-value)))

(defun problem-p (problem)
  "P as a dense symmetric n x n array, from its upper triangle."
  (let* ((n (problem-n problem))
         (upper (csc-dense n n (getf problem :p-start) (getf problem :p-index)
                           (getf problem :p-value)))
         (full (make-array (list n n))))
    (dotimes (i n full)
      (dotimes (j n)
        (setf (aref full i j) (if (<= i j) (aref upper i j) (aref upper j i)))))))

(defun dot (a b)
  (let ((sum 0))
    (map nil (lambda (x y) (incf sum (* x y))) a b)
    sum))

(defun matrix-times (matrix x)
  "MATRIX x: a list, one number per row."
  (let ((x (coerce x 'vector)))
    (loop for i below (array-dimension matrix 0)
          collect (loop for j below (array-dimension matrix 1)
                        sum (* (aref matrix i j) (aref x j))))))

(defun transpose-times (matrix y)
  "MATRIX' y: a list, one number per column."
  (let ((y (coerce y 'vector)))
    (loop for j below (array-dimension matrix 1)
          collect (loop for i below (array-dimension matrix 0)
                        sum (* (aref matrix i j) (aref y i))))))

(defun max-abs (numbers)
  (reduce #'max numbers :key #'abs :initial-value 0))

(defun objective (problem x)
  "1/2 x'Px + q'x."
  (+ (/ (dot x (matrix-times (problem-p problem) x)) 2)
     (dot (getf problem :q) x)))

(defun stationarity-residual (problem x y)
  "The largest absolute entry of P x + q + A' y, which is 0 at an optimum with
its multipliers."
  (max-abs (mapcar #'+
                   (matrix-times (problem-p problem) x)
                   (coerce (getf problem :q) 'list)
                   (transpose-times (problem-a problem) y))))

(defun feasible-p (problem x &optional (tolerance 1d-6))
  "l <= A x <= u within TOLERANCE."
  (every (lambda (activity lower upper)
           (and (or (null lower) (>= activity (- lower tolerance)))
                (or (null upper) (<= activity (+ upper tolerance)))))
         (matrix-times (problem-a problem) x)
         (getf problem :l)
         (getf problem :u)))

(defun multiplier-signs-p (problem x y &optional (tolerance 1d-6))
  "OSQP's sign rule: a negative multiplier only where the row is at its lower
bound, a positive one only where it is at its upper bound."
  (every (lambda (activity lower upper multiplier)
           (cond ((< multiplier (- tolerance))
                  (and lower (approx= lower activity tolerance)))
                 ((> multiplier tolerance)
                  (and upper (approx= upper activity tolerance)))
                 (t t)))
         (matrix-times (problem-a problem) x)
         (getf problem :l)
         (getf problem :u)
         y))

(defun optimal-p (problem x y &optional (tolerance 1d-6))
  "The optimality conditions of a convex problem, by arithmetic: X is feasible,
P x + q + A' y = 0 and Y obeys the sign rule, all within TOLERANCE."
  (and (feasible-p problem x tolerance)
       (<= (stationarity-residual problem x y) tolerance)
       (multiplier-signs-p problem x y tolerance)))

(defun primal-certificate-gap (problem v &optional (epsilon 1d-3))
  "How far V (one number per row) proves PROBLEM infeasible, or NIL when it is no
proof. V is scaled to a largest entry of 1 and entries within EPSILON of 0 count
as 0. It is a proof when A' v = 0 within EPSILON, every bound it uses is finite,
and the sum of u_i v_i over v_i > 0 and of l_i v_i over v_i < 0 is negative:
that sum is returned. (v'Ax would have to be at most that sum, and is 0.)"
  (let ((scale (max-abs v)))
    (when (plusp scale)
      (let ((v (map 'list (lambda (entry)
                            (let ((scaled (/ entry scale)))
                              (if (<= (abs scaled) epsilon) 0 scaled)))
                    v)))
        (and (<= (max-abs (transpose-times (problem-a problem) v)) epsilon)
             (every (lambda (entry lower upper)
                      (cond ((plusp entry) upper)
                            ((minusp entry) lower)
                            (t t)))
                    v (getf problem :l) (getf problem :u))
             (let ((sum (loop for entry in v
                              for lower in (coerce (getf problem :l) 'list)
                              for upper in (coerce (getf problem :u) 'list)
                              sum (cond ((plusp entry) (* upper entry))
                                        ((minusp entry) (* lower entry))
                                        (t 0)))))
               (and (minusp sum) sum)))))))

(defun dual-certificate-p (problem d &optional (epsilon 1d-3))
  "D (one number per variable) proves PROBLEM unbounded below: scaled to a
largest entry of 1, P d = 0 within EPSILON, q'd is negative, and (A d)_i is 0 on
a row with two bounds, not negative where there is only a lower bound and not
positive where there is only an upper one. From a feasible point the direction D
can then be followed for ever, and the objective falls without limit."
  (let ((scale (max-abs d)))
    (when (plusp scale)
      (let ((d (map 'list (lambda (entry) (/ entry scale)) d)))
        (and (<= (max-abs (matrix-times (problem-p problem) d)) epsilon)
             (< (dot (getf problem :q) d) (- epsilon))
             (every (lambda (change lower upper)
                      (and (or (null lower) (>= change (- epsilon)))
                           (or (null upper) (<= change epsilon))))
                    (matrix-times (problem-a problem) d)
                    (getf problem :l)
                    (getf problem :u)))))))

(defun replace-keys (plist &rest changes)
  "A copy of PLIST with the keys of CHANGES replaced."
  (let ((new (copy-list plist)))
    (loop for (key value) on changes by #'cddr
          do (setf (getf new key) value))
    new))

;;; The problems. What each docstring claims is checked by arithmetic in
;;; fixtures-test.lisp, without OSQP.

(defparameter *demo-qp*
  '(:q (1 1) :l (1 0 0) :u (1 7/10 7/10)
    :p-start (0 1) :p-index (0 0 1) :p-value (4 1 2)
    :a-start (0 2) :a-index (0 1 0 2) :a-value (1 1 1 1))
  "OSQP's own demo: minimise 2 x1^2 + x1 x2 + x2^2 + x1 + x2 subject to
x1 + x2 = 1, 0 <= x1 <= 0.7, 0 <= x2 <= 0.7. On the line the objective is
2 x1^2 - x1 + 2, least at x1 = 1/4, where x2 = 3/4 is above its bound: so
x2 = 0.7, x1 = 0.3. Optimum (3/10 7/10), multipliers (-29/10 0 1/5), 47/25.")

(defparameter *budget-qp*
  '(:q (-2 -5) :l (nil 0 0) :u (2 nil nil)
    :p-start (0 1) :p-index (0 1) :p-value (2 2)
    :a-start (0 2) :a-index (0 1 0 2) :a-value (1 1 1 1))
  "minimise x1^2 + x2^2 - 2 x1 - 5 x2 subject to x1 + x2 <= 2, x1 >= 0, x2 >= 0:
rows with one bound each. The free minimum (1 5/2) breaks the first row; on it
the optimum is (1/4 7/4), multipliers (3/2 0 0), objective -49/8.")

(defparameter *floor-qp*
  '(:q (0 0 0) :l (3 2) :u (3 nil)
    :p-start (0 1 2 3) :p-index (0 1 2) :p-value (1 1 1)
    :a-start (0 2 3 4) :a-index (0 1 0 0) :a-value (1 1 1 1))
  "minimise (x1^2 + x2^2 + x3^2) / 2 subject to x1 + x2 + x3 = 3 and x1 >= 2: an
equality and an active lower bound. Optimum (2 1/2 1/2), multipliers
(-1/2 -3/2), objective 9/4.")

(defparameter *diet-lp*
  '(:q (2 3) :l (4 6 0 0) :u (nil nil nil nil)
    :a-start (0 3) :a-index (0 1 2 0 1 3) :a-value (1 1 1 1 3 1))
  "A linear problem, P = 0: minimise 2x + 3y subject to x + y >= 4,
x + 3y >= 6, x >= 0, y >= 0. Optimum (3 1), multipliers (-3/2 -1/2 0 0),
objective 9.")

(defparameter *free-qp*
  '(:q (-3 -3) :p-start (0 1) :p-index (0 0 1) :p-value (2 1 2))
  "A problem with no rows: minimise x1^2 + x1 x2 + x2^2 - 3 x1 - 3 x2. The
gradient vanishes at (1 1): objective -3, no multipliers.")

(defparameter *solved-problems*
  (list (list "demo" *demo-qp* '(3/10 7/10) '(-29/10 0 1/5) 47/25)
        (list "budget" *budget-qp* '(1/4 7/4) '(3/2 0 0) -49/8)
        (list "floor" *floor-qp* '(2 1/2 1/2) '(-1/2 -3/2) 9/4)
        (list "diet" *diet-lp* '(3 1) '(-3/2 -1/2 0 0) 9)
        (list "free" *free-qp* '(1 1) '() -3))
  "Rows of name, problem, optimum, multipliers and objective, all exact.")

(defparameter *changed-problems*
  (list (list "q" :vectors '(:q (1 -3))
              (replace-keys *demo-qp* :q '(1 -3))
              '(3/10 7/10) '(-29/10 0 21/5) -23/25)
        (list "u" :vectors '(:u (1 1 1))
              (replace-keys *demo-qp* :u '(1 1 1))
              '(1/4 3/4) '(-11/4 0 0) 15/8)
        (list "l" :vectors '(:l (1 2/5 0))
              (replace-keys *demo-qp* :l '(1 2/5 0))
              '(2/5 3/5) '(-13/5 -3/5 0) 48/25)
        (list "l-and-u" :vectors '(:l (2 nil nil) :u (2 nil 4/5))
              (replace-keys *demo-qp* :l '(2 nil nil) :u '(2 nil 4/5))
              '(6/5 4/5) '(-33/5 0 14/5) 162/25)
        (list "p-values" :matrices '(:p-value (2 1 4))
              (replace-keys *demo-qp* :p-value '(2 1 4))
              '(7/10 3/10) '(-29/10 1/5 0) 47/25)
        (list "p-entry" :matrices '(:p-value (0) :p-index (1))
              (replace-keys *demo-qp* :p-value '(4 0 2))
              '(1/3 2/3) '(-7/3 0 0) 5/3)
        (list "a-values" :matrices '(:a-value (1 1 2 1))
              (replace-keys *demo-qp* :a-value '(1 1 2 1))
              '(0 1/2) '(-1 -1/2 0) 3/4)
        (list "a-entry" :matrices '(:a-value (2) :a-index (2))
              (replace-keys *demo-qp* :a-value '(1 1 2 1))
              '(0 1/2) '(-1 -1/2 0) 3/4)
        (list "p-and-a" :matrices '(:p-value (2 1 4) :a-value (1 1 2 1))
              (replace-keys *demo-qp* :p-value '(2 1 4) :a-value '(1 1 2 1))
              '(0 1/2) '(-3/2 0 0) 1))
  "Changes to *DEMO-QP*. Rows of name, the kind of update (:vectors for
UPDATE-VECTORS, :matrices for UPDATE-MATRICES), its arguments, the changed
problem written out, and that problem's optimum, multipliers and objective,
worked out by hand as for *DEMO-QP*.")

(defparameter *infeasible-bounds-qp*
  '(:q (0) :l (1 nil) :u (nil 0)
    :a-start (0) :a-index (0 1) :a-value (1 1))
  "x >= 1 and x <= 0 as two rows. The proof is (-1 1) up to scale: the rows
cancel, and 0 * 1 + 1 * -1 is negative.")

(defparameter *infeasible-rows-qp*
  '(:q (1 1) :l (nil 3 0) :u (1 nil 5)
    :p-start (0 1) :p-index (0 1) :p-value (1 1)
    :a-start (0 3) :a-index (0 1 2 0 1) :a-value (1 1 1 1 1))
  "x + y <= 1 and x + y >= 3, with 0 <= x <= 5 beside them and a quadratic
objective. The proof is (1 -1 0) up to scale: 1 * 1 + 3 * -1 = -2.")

(defparameter *unbounded-lp*
  '(:q (-1) :l (0) :u (nil)
    :a-start (0) :a-index (0) :a-value (1))
  "minimise -x subject to x >= 0, P = 0: the direction (1) falls for ever.")

(defparameter *unbounded-qp*
  '(:q (0 -1 0) :l (0 -1 2) :u (nil 1 2)
    :p-start (0 1 1 1) :p-index (0) :p-value (1)
    :a-start (0 1 2 3) :a-index (1 0 2) :a-value (1 1 1))
  "minimise x1^2 / 2 - x2 subject to x2 >= 0, -1 <= x1 <= 1, x3 = 2: P is
singular and the direction (0 1 0) keeps every row and falls for ever.")

;;; A generated problem with a known optimum.

(defun make-generator (seed)
  "A function of N returning the next pseudo-random integer in [0, N): a linear
congruential generator, the same sequence on every Lisp."
  (let ((state seed))
    (lambda (n)
      (setf state (mod (+ (* state 1103515245) 12345) 2147483648))
      (mod (ash state -8) n))))

(defun generated-qp (num-variables num-rows seed)
  "A strictly convex problem with integer data, built backwards from its
answer. Values: the problem, its optimum, its multipliers, its objective.

P is tridiagonal with a diagonal of 5 to 9 and off-diagonal entries of 1 or 2
in absolute value: strictly diagonally dominant, so positive definite, and the
optimum is the only one. Each row of A has three entries. The optimum x and the
multipliers y are drawn first; a row with a negative multiplier gets its lower
bound at its activity, one with a positive multiplier its upper bound, an
equality either sign, and a row with a zero multiplier bounds strictly around
its activity. Then q = -(P x + A' y), so the optimality conditions hold at
(x, y) exactly."
  (assert (> num-variables 121))
  (let* ((next (make-generator seed))
         (n num-variables)
         (m num-rows)
         (x (make-array n))
         (y (make-array m))
         (l (make-array m))
         (u (make-array m))
         (columns (make-array n :initial-element '()))
         (p-start '()) (p-index '()) (p-value '()))
    (flet ((sign (value) (if (zerop (funcall next 2)) value (- value))))
      (dotimes (j n)
        (setf (aref x j) (- (funcall next 11) 5)))
      (dotimes (j n)
        (push (length p-value) p-start)
        (when (plusp j)
          (push (1- j) p-index)
          (push (sign (1+ (funcall next 2))) p-value))
        (push j p-index)
        (push (+ 5 (funcall next 5)) p-value))
      (dotimes (i m)
        (let* ((base (funcall next n))
               (second (+ base 1 (funcall next 60)))
               (third (+ second 1 (funcall next 60)))
               (activity 0))
          (dolist (column (list base second third))
            (let ((column (mod column n))
                  (value (sign (1+ (funcall next 3)))))
              (push (cons i value) (aref columns column))
              (incf activity (* value (aref x column)))))
          (let ((below (- activity 1 (funcall next 4)))
                (above (+ activity 1 (funcall next 4)))
                (multiplier (1+ (funcall next 4))))
            (case (funcall next 6)
              (0 (setf (aref y i) (- multiplier)
                       (aref l i) activity
                       (aref u i) (if (zerop (funcall next 2)) nil above)))
              (1 (setf (aref y i) multiplier
                       (aref l i) (if (zerop (funcall next 2)) nil below)
                       (aref u i) activity))
              (2 (setf (aref y i) (sign multiplier)
                       (aref l i) activity
                       (aref u i) activity))
              (t (setf (aref y i) 0
                       (aref l i) below
                       (aref u i) above)))))))
    (let ((a-start '()) (a-index '()) (a-value '()))
      (dotimes (j n)
        (push (length a-value) a-start)
        (loop for (row . value) in (reverse (aref columns j))
              do (push row a-index)
                 (push value a-value)))
      (let* ((problem (list :q (make-list n :initial-element 0)
                            :l (coerce l 'list) :u (coerce u 'list)
                            :p-start (reverse p-start) :p-index (reverse p-index)
                            :p-value (reverse p-value)
                            :a-start (reverse a-start) :a-index (reverse a-index)
                            :a-value (reverse a-value)))
             (q (mapcar (lambda (px aty) (- (+ px aty)))
                        (matrix-times (problem-p problem) x)
                        (transpose-times (problem-a problem) y)))
             (problem (replace-keys problem :q q)))
        (values problem (coerce x 'list) (coerce y 'list) (objective problem x))))))

(defparameter *generated-seeds* '(1 2 3 4 5)
  "The seeds of the generated problems of 200 variables and 300 rows.")

;;; Fixtures: these call the safe layer.

(defparameter *osqp-int* 'osqp:osqp-int
  "The names of the foreign types, in variables: CFFI resolves a literal type
name when it compiles the form.")
(defparameter *osqp-float* 'osqp:osqp-float)
(defparameter *csc-matrix-struct* '(:struct osqp:osqp-csc-matrix))
(defparameter *settings-struct* '(:struct osqp:osqp-settings))
(defparameter *info-struct* '(:struct osqp:osqp-info))
(defparameter *solution-struct* '(:struct osqp:osqp-solution))
(defparameter *solver-struct* '(:struct osqp:osqp-solver))
(defparameter *codegen-defines-struct* '(:struct osqp:osqp-codegen-defines))

(defun make-problem (problem &rest settings)
  "A fresh handle on PROBLEM with SETTINGS, a plist. The caller closes it."
  (apply #'osqp:make-osqp :settings settings problem))

(defun call-with-solved (problem settings function)
  "Call FUNCTION with a handle on PROBLEM made with SETTINGS and solved, and the
two values of SOLVE. The handle is closed afterwards."
  (apply #'osqp:call-with-osqp
         (lambda (o)
           (multiple-value-bind (status polish) (osqp:solve o)
             (funcall function o status polish)))
         :settings settings
         problem))

(defmacro with-solved ((o status polish problem &optional settings) &body body)
  "Run BODY with O bound to a handle that has solved PROBLEM with SETTINGS, and
STATUS and POLISH to the values of SOLVE."
  `(call-with-solved ,problem ,settings
                     (lambda (,o ,status ,polish)
                       (declare (ignorable ,o ,status ,polish))
                       ,@body)))

(defun signalled (type function)
  "Call FUNCTION; the error of TYPE it signals, or NIL when it returns or signals
an error of another type."
  (handler-case (progn (setf *sink* (funcall function)) nil)
    (error (c) (and (typep c type) c))))
