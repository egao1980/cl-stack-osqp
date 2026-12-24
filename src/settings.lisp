(in-package #:cl-stack-osqp)

;;; Settings: keywords named after the fields of OSQPSettings, which are the
;;; slot names of the raw structure. One table drives every entry point. The
;;; solver's own structure is the only truth: nothing is cached in Lisp (OSQP
;;; changes warm_starting and rho by itself), and a structure given to C always
;;; starts as one C made, with only the given settings written over it.

(defparameter *settings*
  '((:device :integer :setup)
    (:linsys-solver (:direct 1 :indirect 2) :setup)
    (:allocate-solution :boolean nil)
    (:verbose :boolean t)
    (:profiler-level :integer t)
    (:warm-starting :boolean t)
    (:scaling :integer :setup)
    (:polishing :boolean t)
    (:rho :float t)
    (:rho-is-vec :boolean :setup)
    (:sigma :float :setup)
    (:alpha :float t)
    (:cg-max-iter :integer t)
    (:cg-tol-reduction :integer t)
    (:cg-tol-fraction :float t)
    (:cg-precond (:none 0 :diagonal 1) t)
    (:adaptive-rho (:disabled 0 :iterations 1 :time 2 :kkt-error 3) :setup)
    (:adaptive-rho-interval :integer :setup)
    (:adaptive-rho-fraction :float :setup)
    (:adaptive-rho-tolerance :float :setup)
    (:max-iter :integer t)
    (:eps-abs :float t)
    (:eps-rel :float t)
    (:eps-prim-inf :float t)
    (:eps-dual-inf :float t)
    (:scaled-termination :boolean t)
    (:check-termination :integer t)
    (:check-dualgap :boolean t)
    (:time-limit :float t)
    (:delta :float t)
    (:polish-refine-iter :integer t))
  "The settings in the order of OSQPSettings. Rows of name, kind and when the
setting may be given. The kind is :INTEGER, :BOOLEAN, :FLOAT, or for an
enumeration the plist of its keywords and their C values. When: T at setup and
on a handle, :SETUP at setup only (OSQP ignores a later change in silence), NIL
never (the handle needs the solution OSQP allocates).")

(defun setting-entry (name operation)
  "The row of *SETTINGS* for NAME; an unknown name is the OSQP-ARGUMENT-ERROR
of OPERATION."
  (or (assoc name *settings*)
      (argument-failure operation "~S is not a setting of OSQP" name)))

(defun kind-type (kind)
  "The type specifier of the Lisp values a setting of KIND takes."
  (case kind
    (:integer '(signed-byte 64))
    (:float 'real)
    (:boolean 't)
    (t `(member ,@(loop for keyword in kind by #'cddr collect keyword)))))

(defun encode-setting (kind value)
  "The C value of the Lisp VALUE of a setting of KIND: an integer that fits
OSQP-INT, 1 or 0 for a generalized boolean, a double for any real, the code of
a keyword of an enumeration. Anything else is a TYPE-ERROR."
  (case kind
    (:integer (if (typep value '(signed-byte 64))
                  value
                  (type-failure value (kind-type kind))))
    (:float (to-double value))
    (:boolean (if value 1 0))
    (t (or (and (keywordp value) (getf kind value))
           (type-failure value (kind-type kind))))))

(defun decode-setting (kind raw)
  "The Lisp value of the C value RAW of a setting of KIND: an integer, T or NIL,
a double, or the keyword of an enumeration (RAW itself if OSQP holds a code
outside it)."
  (case kind
    ((:integer :float) raw)
    (:boolean (not (zerop raw)))
    (t (loop for (keyword code) on kind by #'cddr
             when (= code raw) return keyword
             finally (return raw)))))

(defun read-setting (pointer entry)
  "The Lisp value of the setting of the row ENTRY in the OSQPSettings at
POINTER."
  (destructuring-bind (name kind when) entry
    (declare (ignore when))
    (decode-setting kind (cffi:foreign-slot-value pointer '(:struct osqp-settings) name))))

(defun read-settings (pointer)
  "A fresh plist of every setting of the OSQPSettings at POINTER, in the order
of the C structure."
  (loop for entry in *settings*
        collect (first entry)
        collect (read-setting pointer entry)))

(defun parse-settings (plist operation setup-p)
  "Check the settings PLIST given to OPERATION and return them as a list of
(name . C value), the first occurrence of a name only, as GETF reads a plist.
Nothing foreign is touched. First the shape: PLIST is a list (TYPE-ERROR) of
even length (OSQP-ARGUMENT-ERROR). Then every name: an unknown one,
:ALLOCATE-SOLUTION, and without SETUP-P a setup-only one are
OSQP-ARGUMENT-ERRORs. Then every value: one of the wrong Lisp type is a
TYPE-ERROR."
  (loop for tail = plist then (cddr tail)
        until (null tail)
        do (cond ((not (consp tail)) (type-failure plist 'list))
                 ((null (cdr tail))
                  (argument-failure operation "the settings ~S have no value for ~S"
                                    plist (car tail)))
                 ((not (consp (cdr tail))) (type-failure plist 'list))))
  (let ((entries (loop for (name) on plist by #'cddr
                       collect (setting-entry name operation))))
    (dolist (entry entries)
      (destructuring-bind (name kind when) entry
        (declare (ignore kind))
        (cond ((null when)
               (argument-failure operation "~S cannot be given: the handle needs the solution OSQP allocates" name))
              ((and (eq when :setup) (not setup-p))
               (argument-failure operation "~S is read by OSQP at setup only: it cannot change on a handle" name)))))
    (let ((changes '()))
      (loop for (nil value) on plist by #'cddr
            for entry in entries
            for raw = (encode-setting (second entry) value)
            do (unless (assoc (first entry) changes)
                 (push (cons (first entry) raw) changes)))
      (nreverse changes))))

(defun write-settings (pointer changes)
  "Write CHANGES, a list of (name . C value) from PARSE-SETTINGS, to the
OSQPSettings at POINTER."
  (loop for (name . raw) in changes
        do (setf (cffi:foreign-slot-value pointer '(:struct osqp-settings) name) raw)))

(defun default-settings ()
  "OSQP's default settings: a fresh plist of every setting and its default, in
the order of the C structure. A handle made by MAKE-OSQP differs in one:
:VERBOSE is NIL there unless given."
  (with-foreign-arrays ((defaults '(:struct osqp-settings) 1))
    (foreign-call #'osqp-set-default-settings defaults)
    (read-settings defaults)))

(defun settings (osqp)
  "The settings of the handle OSQP as they stand in the solver: a fresh plist of
every setting, in the order of the C structure. Booleans read as T or NIL,
floats as doubles, enumerations as keywords."
  (read-settings (solver-slot (open-pointer osqp "settings") :settings)))

(defun setting (osqp name)
  "The value of the setting NAME, a keyword named after the field of
OSQPSettings (:EPS-ABS, :MAX-ITER, :POLISHING ...), as it stands in the solver
of the handle OSQP. SETF-able, see UPDATE-SETTINGS. An unknown name is an
OSQP-ARGUMENT-ERROR."
  (let ((pointer (open-pointer osqp "setting")))
    (read-setting (solver-slot pointer :settings) (setting-entry name "setting"))))

(defun update-settings (osqp &rest plist)
  "Change settings of the handle OSQP, several at once: PLIST is a plist of
setting names and values. Returns OSQP. :RHO goes through osqp_update_rho, the
others through osqp_update_settings.

All or nothing: when the call signals, every setting is as it was. An unknown
name, :ALLOCATE-SOLUTION and a setting OSQP reads only at setup (:DEVICE
:LINSYS-SOLVER :SCALING :RHO-IS-VEC :SIGMA :ADAPTIVE-RHO :ADAPTIVE-RHO-INTERVAL
:ADAPTIVE-RHO-FRACTION :ADAPTIVE-RHO-TOLERANCE) are an OSQP-ARGUMENT-ERROR; a
value of the wrong Lisp type is a TYPE-ERROR; both before the C API is reached.
A value OSQP refuses is an OSQP-ERROR with the status and the name of the C
function that refused it. (The one exception is OSQP's: when osqp_update_rho
fails in its factorisation, after it stored the new rho, the old rho is put
back as well as OSQP allows.)"
  (let* ((operation "osqp_update_settings")
         (pointer (open-pointer osqp operation))
         (changes (parse-settings plist operation nil))
         (rho (cdr (assoc :rho changes)))
         (others (remove :rho changes :key #'car)))
    (when changes
      (let ((live (solver-slot pointer :settings))
            (size (cffi:foreign-type-size '(:struct osqp-settings))))
        (with-foreign-arrays ((snapshot '(:struct osqp-settings) 1)
                              (candidate '(:struct osqp-settings) 1))
          (copy-bytes live snapshot size)
          (when others
            ;; osqp_update_settings validates the whole candidate before it
            ;; copies anything: refused, nothing has changed.
            (copy-bytes live candidate size)
            (write-settings candidate others)
            (check-flag (foreign-call #'osqp-update-settings pointer candidate) operation))
          (when rho
            (let ((flag (foreign-call #'osqp-update-rho pointer rho)))
              (unless (zerop flag)
                ;; Put back what the first step changed. The snapshot is what
                ;; the solver held, so OSQP cannot refuse it.
                (when others
                  (foreign-call #'osqp-update-settings pointer snapshot))
                ;; A rho that is not positive is refused before it is stored.
                ;; A failed factorisation comes after: put the old rho back.
                (let ((old-rho (cffi:foreign-slot-value snapshot '(:struct osqp-settings) :rho)))
                  (unless (eql old-rho (cffi:foreign-slot-value live '(:struct osqp-settings) :rho))
                    (foreign-call #'osqp-update-rho pointer old-rho)))
                (flag-failure flag "osqp_update_rho")))))))
    osqp))

(defun (setf setting) (value osqp name)
  "Change the setting NAME of the handle OSQP to VALUE, as UPDATE-SETTINGS of
that one setting. Returns VALUE as given."
  (update-settings osqp name value)
  value)
