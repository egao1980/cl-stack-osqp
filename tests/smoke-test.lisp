(in-package #:cl-stack-osqp/tests)

;;; Stage A: the system loads, which means the OSQP shared library was found
;;; and opened at ASDF load, and the library answers a call.

(deftest library-is-loaded
  (ok (asdf-native:native-library-loaded-path "cl-stack-osqp" "osqp")
      "the native-library component recorded the path it loaded")
  (ok (cffi:foreign-symbol-pointer "osqp_version")
      "osqp_version is a symbol of the loaded library"))

(deftest library-version
  (ok (string= "1.0.0"
               (cffi:foreign-funcall "osqp_version" :string))
      "the loaded library is OSQP 1.0.0"))
