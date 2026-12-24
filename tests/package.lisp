(defpackage #:cl-stack-osqp/tests
  (:use #:cl #:rove)
  ;; Not :use, and no :import-from: every symbol of the binding is written
  ;; osqp:name, with one colon. So a symbol the package does not export is a
  ;; reader error when the file is loaded, never a silent internal or local one:
  ;; the tests can only reach the public interface.
  (:local-nicknames (#:osqp #:cl-stack-osqp)))
