(defsystem "cl-stack-osqp"
  :version "1.0.0.0"
  :description "CFFI binding and native overlays for the OSQP quadratic programming solver"
  :author "Nikolai Matiushev"
  :license "MIT"
  :defsystem-depends-on ("asdf-native")
  :depends-on ("cffi")
  :serial t
  :pathname "src"
  :components ((:file "package")
               ;; $CL_STACK_OSQP_NATIVE, native/ (overlay), lib/<os>-<arch>/ (checkout).
               ;; Not optional and no :system fall-back: the binding is written for
               ;; this OSQP version and build, so a missing library is an error at load.
               (:native-library "osqp" :env "CL_STACK_OSQP_NATIVE"))
  :in-order-to ((test-op (test-op "cl-stack-osqp/tests")))
  ;; Overlays: lib/<os>-<arch>/ per platform, from the :native-library component.
  :properties (:cl-repo (:provides ("cl-stack-osqp"))))

(defsystem "cl-stack-osqp/tests"
  :depends-on ("cl-stack-osqp"
               (:version "rove" "0.15.1"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "smoke-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "tests failed for ~A" (component-name c)))))
