(in-package #:cl-stack-osqp)

;;; Solving, the answers, warm starts and the changes that keep the
;;; factorisation's pattern. Statuses, polish statuses and missing certificates
;;; are values; the answers are read from the solver's own structures and
;;; copied into fresh Lisp vectors.

;;; --- statuses as keywords

(defparameter *status-keywords*
  #(:solved :solved-inaccurate :primal-infeasible :primal-infeasible-inaccurate
    :dual-infeasible :dual-infeasible-inaccurate :max-iter-reached
    :time-limit-reached :non-convex :interrupted :unsolved)
  "The keyword of each osqp_status_type enumerator, by its value less one.")

(defparameter *polish-status-keywords*
  #(:linsys-error :failed :not-performed :success :no-active-set)
  "The keyword of each osqp_polish_status_type enumerator, by its value plus two.")

(defun status-keyword (code)
  "The keyword of the raw status CODE, a constant from +OSQP-SOLVED+ (1) to
+OSQP-UNSOLVED+ (11): :SOLVED :SOLVED-INACCURATE :PRIMAL-INFEASIBLE
:PRIMAL-INFEASIBLE-INACCURATE :DUAL-INFEASIBLE :DUAL-INFEASIBLE-INACCURATE
:MAX-ITER-REACHED :TIME-LIMIT-REACHED :NON-CONVEX :INTERRUPTED :UNSOLVED.
Anything else is a TYPE-ERROR."
  (if (typep code '(integer 1 11))
      (svref *status-keywords* (1- code))
      (type-failure code '(integer 1 11))))

(defun polish-status-keyword (code)
  "The keyword of the raw polish status CODE, a +OSQP-POLISH-...+ constant from
-2 to 2: :LINSYS-ERROR :FAILED :NOT-PERFORMED :SUCCESS :NO-ACTIVE-SET. Anything
else is a TYPE-ERROR."
  (if (typep code '(integer -2 2))
      (svref *polish-status-keywords* (+ code 2))
      (type-failure code '(integer -2 2))))

;;; --- info

(defparameter *info*
  '((:status :status-val :status)
    (:status-string :status :string)
    (:status-polish :status-polish :polish-status)
    (:obj-val :obj-val :number)
    (:dual-obj-val :dual-obj-val :number)
    (:prim-res :prim-res :number)
    (:dual-res :dual-res :number)
    (:duality-gap :duality-gap :number)
    (:iter :iter :number)
    (:rho-updates :rho-updates :number)
    (:rho-estimate :rho-estimate :number)
    (:setup-time :setup-time :number)
    (:solve-time :solve-time :number)
    (:update-time :update-time :number)
    (:polish-time :polish-time :number)
    (:run-time :run-time :number)
    (:primdual-int :primdual-int :number)
    (:rel-kkt-error :rel-kkt-error :number))
  "The keys of INFO in the order of OSQPInfo. Rows of key, the slot of the raw
structure and how it reads: :STATUS and :POLISH-STATUS as keywords, :STRING as
the text of the array of characters, :NUMBER as the integer or double it is.")

(defun read-info (pointer entry)
  "The value of the row ENTRY of *INFO* in the OSQPInfo at POINTER."
  (destructuring-bind (key slot kind) entry
    (declare (ignore key))
    (ecase kind
      (:string
       (cffi:foreign-string-to-lisp
        (cffi:foreign-slot-pointer pointer '(:struct osqp-info) slot)
        :max-chars 31))
      (:status
       (status-keyword (cffi:foreign-slot-value pointer '(:struct osqp-info) slot)))
      (:polish-status
       (polish-status-keyword (cffi:foreign-slot-value pointer '(:struct osqp-info) slot)))
      (:number
       (cffi:foreign-slot-value pointer '(:struct osqp-info) slot)))))

(defun info (osqp &optional (key nil key-p))
  "What OSQP measured in the last solve of the handle OSQP. Without KEY a fresh
plist, in the order of the C structure; with KEY the one value. The keys:
:STATUS (the keyword), :STATUS-STRING (OSQP's text, \"solved\"), :STATUS-POLISH
(the keyword), :OBJ-VAL :DUAL-OBJ-VAL :PRIM-RES :DUAL-RES :DUALITY-GAP :ITER
:RHO-UPDATES :RHO-ESTIMATE :SETUP-TIME :SOLVE-TIME :UPDATE-TIME :POLISH-TIME
:RUN-TIME :PRIMDUAL-INT :REL-KKT-ERROR. Integers for :ITER and :RHO-UPDATES,
doubles for the rest. An unknown key is an OSQP-ARGUMENT-ERROR."
  (let* ((pointer (open-pointer osqp "info"))
         (entry (and key-p
                     (or (assoc key *info*)
                         (argument-failure "info" "~S is not a key of OSQP's info" key))))
         (info (solver-slot pointer :info)))
    (if key-p
        (read-info info entry)
        (loop for entry in *info*
              collect (first entry)
              collect (read-info info entry)))))

(defun iterations (osqp)
  "The iterations of the last solve of the handle OSQP: (INFO OSQP :ITER)."
  (info osqp :iter))

(defun objective-value (osqp)
  "The primal objective of the last solve of the handle OSQP, a double:
(INFO OSQP :OBJ-VAL)."
  (info osqp :obj-val))

;;; --- solving

(defun pointer-status (pointer)
  "The status of the OSQPSolver at POINTER, a keyword."
  (status-keyword
   (cffi:foreign-slot-value (solver-slot pointer :info) '(:struct osqp-info) :status-val)))

(defun status (osqp)
  "The status of the handle OSQP as a keyword (see STATUS-KEYWORD): :UNSOLVED
before the first solve and after UPDATE-VECTORS or UPDATE-MATRICES."
  (pointer-status (open-pointer osqp "status")))

(defun solve (osqp)
  "Solve the problem of the handle OSQP. Returns the status and the polish
status, keywords (see STATUS-KEYWORD and POLISH-STATUS-KEYWORD). An infeasible
or unbounded problem and a limit are statuses: nothing is signalled for them.
The polish status is that of the last polish: OSQP does not reset it when a
later solve runs without polishing."
  (let ((pointer (open-pointer osqp "osqp_solve")))
    (check-flag (foreign-call #'osqp-solve pointer) "osqp_solve")
    (values (pointer-status pointer)
            (polish-status-keyword
             (cffi:foreign-slot-value (solver-slot pointer :info)
                                      '(:struct osqp-info) :status-polish)))))

;;; --- answers

(defun solution-doubles (pointer slot count)
  "A fresh DOUBLE-VECTOR of the COUNT doubles of the array SLOT of the
OSQPSolution of the OSQPSolver at POINTER."
  (read-doubles (cffi:foreign-slot-value (solver-slot pointer :solution)
                                         '(:struct osqp-solution) slot)
                count))

(defun solution (osqp)
  "The point the handle OSQP found, as two fresh (SIMPLE-ARRAY DOUBLE-FLOAT (*)):
the primal values, one per variable, and the multipliers, one per row. They
are OSQP's: P x + q + A' y = 0 at the optimum, y_i <= 0 where the lower bound
of row i is active, y_i >= 0 where the upper one is. Given in the statuses
:SOLVED and :SOLVED-INACCURATE, and in :MAX-ITER-REACHED and
:TIME-LIMIT-REACHED, where it is the last iterate. In any other status OSQP has
no point to give and this signals an OSQP-ERROR (status NIL, operation
\"solution\")."
  (let* ((pointer (open-pointer osqp "solution"))
         (status (pointer-status pointer)))
    (unless (member status '(:solved :solved-inaccurate :max-iter-reached :time-limit-reached))
      (error 'osqp-error :operation "solution"
                         :detail (format nil "OSQP has no point to give in the status ~S" status)))
    (values (solution-doubles pointer :x (%osqp-n osqp))
            (solution-doubles pointer :y (%osqp-m osqp)))))

(defun certificate (osqp operation statuses slot count)
  "The certificate in the array SLOT, COUNT doubles, and T when the status of
OSQP is one of STATUSES; otherwise NIL and NIL, without reading the array."
  (let ((pointer (open-pointer osqp operation)))
    (if (member (pointer-status pointer) statuses)
        (values (solution-doubles pointer slot count) t)
        (values nil nil))))

(defun primal-infeasibility-certificate (osqp)
  "The proof that the problem of the handle OSQP has no feasible point, one
double per row in a fresh vector, and T: in the statuses :PRIMAL-INFEASIBLE and
:PRIMAL-INFEASIBLE-INACCURATE. Otherwise NIL and NIL. The certificate v is
OSQP's: A' v = 0, and the sum of u_i v_i over v_i > 0 and of l_i v_i over
v_i < 0 is negative, to the setting :EPS-PRIM-INF."
  (ensure-osqp osqp)
  (certificate osqp "primal-infeasibility-certificate"
               '(:primal-infeasible :primal-infeasible-inaccurate)
               :prim-inf-cert (%osqp-m osqp)))

(defun dual-infeasibility-certificate (osqp)
  "The proof that the problem of the handle OSQP is unbounded below, one double
per variable in a fresh vector, and T: in the statuses :DUAL-INFEASIBLE and
:DUAL-INFEASIBLE-INACCURATE. Otherwise NIL and NIL. The certificate d is
OSQP's: P d = 0, q' d < 0, and (A d)_i is 0 on a row with two finite bounds,
>= 0 where only the lower one is finite and <= 0 where only the upper one is,
to the setting :EPS-DUAL-INF."
  (ensure-osqp osqp)
  (certificate osqp "dual-infeasibility-certificate"
               '(:dual-infeasible :dual-infeasible-inaccurate)
               :dual-inf-cert (%osqp-n osqp)))

;;; --- warm starts

(defun check-length (operation name vector expected)
  "VECTOR when it has EXPECTED elements; otherwise the OSQP-ARGUMENT-ERROR of
OPERATION about the argument NAME."
  (if (= (length vector) expected)
      vector
      (argument-failure operation "~A has ~D entries, but ~D are needed"
                        name (length vector) expected)))

(defun warm-start (osqp &key x y)
  "Start the next solve of the handle OSQP from the primal values X, one per
variable, and the multipliers Y, one per row. Either may be left out. Returns
OSQP. OSQP turns the setting :WARM-STARTING on. A wrong length is an
OSQP-ARGUMENT-ERROR, a value that is no real a TYPE-ERROR."
  (let* ((operation "osqp_warm_start")
         (pointer (open-pointer osqp operation))
         (x (and x (double-vector x)))
         (y (and y (double-vector y))))
    (when x (check-length operation "x" x (%osqp-n osqp)))
    (when y (check-length operation "y" y (%osqp-m osqp)))
    (when (or x y)
      (with-foreign-arrays ((c-x 'osqp-float (length x))
                            (c-y 'osqp-float (length y)))
        (when x (fill-doubles c-x x))
        (when y (fill-doubles c-y y))
        (check-flag (foreign-call #'osqp-warm-start pointer
                                  (if x c-x (cffi:null-pointer))
                                  (if y c-y (cffi:null-pointer)))
                    operation)))
    osqp))

(defun cold-start (osqp)
  "Forget the point the handle OSQP would start its next solve from: the
iterates are set to zero. Returns OSQP."
  (foreign-call #'osqp-cold-start (open-pointer osqp "osqp_cold_start"))
  osqp)

;;; --- changes that keep the factorisation's pattern

(defun update-vectors (osqp &key q l u)
  "Replace the linear cost Q (one real per variable) and the bounds L and U
(one per row, NIL entries as in MAKE-OSQP) of the handle OSQP: any subset, L
and U together or alone. Returns OSQP. OSQP resets the status to :UNSOLVED. A
wrong length is an OSQP-ARGUMENT-ERROR and a value that is no real a
TYPE-ERROR, before the C API is reached; a lower bound above an upper one is
OSQP's to refuse, an OSQP-ERROR, and the bounds stay as they were."
  (let* ((operation "osqp_update_data_vec")
         (pointer (open-pointer osqp operation))
         (q (and q (double-vector q)))
         (l (and l (bound-vector l (- +osqp-infty+))))
         (u (and u (bound-vector u +osqp-infty+))))
    (when q (check-length operation "q" q (%osqp-n osqp)))
    (when l (check-length operation "l" l (%osqp-m osqp)))
    (when u (check-length operation "u" u (%osqp-m osqp)))
    (when (or q l u)
      (with-foreign-arrays ((c-q 'osqp-float (length q))
                            (c-l 'osqp-float (length l))
                            (c-u 'osqp-float (length u)))
        (when q (fill-doubles c-q q))
        (when l (fill-doubles c-l l))
        (when u (fill-doubles c-u u))
        (check-flag (foreign-call #'osqp-update-data-vec pointer
                                  (if q c-q (cffi:null-pointer))
                                  (if l c-l (cffi:null-pointer))
                                  (if u c-u (cffi:null-pointer)))
                    operation)))
    osqp))

(defun matrix-change (operation name values indices count)
  "Check the new VALUES of the matrix NAME, which stores COUNT entries, and the
positions INDICES they go to. Returns a DOUBLE-VECTOR of the values, or NIL
when there is nothing to change, and an INT-VECTOR of the positions, or NIL for
the whole matrix. A value or position of the wrong type is a TYPE-ERROR; what
does not fit is the OSQP-ARGUMENT-ERROR of OPERATION."
  (cond ((and (null values) (null indices))
         (values nil nil))
        ((null values)
         (argument-failure operation "positions are given for ~A without values" name))
        ((null indices)
         (let ((values (double-vector values)))
           (unless (= (length values) count)
             (argument-failure operation "~D values are given for ~A, which stores ~D entries"
                               (length values) name count))
           (values (and (plusp count) values) nil)))
        (t
         (let ((values (double-vector values))
               (indices (int-vector indices)))
           (unless (= (length values) (length indices))
             (argument-failure operation "~D values are given for ~D positions of ~A"
                               (length values) (length indices) name))
           (unless (<= (length indices) count)
             (argument-failure operation "~D positions are given for ~A, which stores ~D entries"
                               (length indices) name count))
           (dotimes (i (length indices))
             (unless (< -1 (aref indices i) count)
               (argument-failure operation "the position ~D is outside the ~D entries of ~A"
                                 (aref indices i) count name)))
           (if (zerop (length values))
               (values nil nil)
               (values values indices))))))

(defun update-matrices (osqp &key p-value p-index a-value a-index)
  "Change values of the stored entries of P (its upper triangle) and A of the
handle OSQP, in their stored order; the sparsity pattern cannot change.
P-VALUE alone is the whole vector of values; with P-INDEX, the positions to
change (from 0), it has one value per position. A-VALUE and A-INDEX likewise.
Returns OSQP. OSQP resets the status to :UNSOLVED. A wrong length, a position
outside the stored entries and positions given without values are an
OSQP-ARGUMENT-ERROR, a value that is no real a TYPE-ERROR, before the C API is
reached. A non-zero flag of osqp_update_data_mat (a failed factorisation) is an
OSQP-ERROR with that status and a NIL code: its flags are its own, not error
codes."
  (let* ((operation "osqp_update_data_mat")
         (pointer (open-pointer osqp operation)))
    (multiple-value-bind (p-values p-indices)
        (matrix-change operation "P" p-value p-index (%osqp-p-count osqp))
      (multiple-value-bind (a-values a-indices)
          (matrix-change operation "A" a-value a-index (%osqp-a-count osqp))
        (when (or p-values a-values)
          (with-foreign-arrays ((c-p-values 'osqp-float (length p-values))
                                (c-p-indices 'osqp-int (length p-indices))
                                (c-a-values 'osqp-float (length a-values))
                                (c-a-indices 'osqp-int (length a-indices)))
            (when p-values (fill-doubles c-p-values p-values))
            (when p-indices (fill-ints c-p-indices p-indices))
            (when a-values (fill-doubles c-a-values a-values))
            (when a-indices (fill-ints c-a-indices a-indices))
            ;; Nothing for a matrix is a null pointer for its values, never a
            ;; count of 0 with values: OSQP reads that count as all of them.
            (let ((flag (foreign-call #'osqp-update-data-mat pointer
                                      (if p-values c-p-values (cffi:null-pointer))
                                      (if p-indices c-p-indices (cffi:null-pointer))
                                      (length p-values)
                                      (if a-values c-a-values (cffi:null-pointer))
                                      (if a-indices c-a-indices (cffi:null-pointer))
                                      (length a-values))))
              (unless (zerop flag)
                (flag-failure flag operation :coded nil)))))))
    osqp))
