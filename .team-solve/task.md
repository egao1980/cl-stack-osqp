---
system: cl-stack-osqp
test-system: cl-stack-osqp/tests
brief: ../lane-cl-stack-optimize-osqp-7a4c/docs/capabilities/optimize.md
---

# cl-stack-osqp 1.0.0.0: the binding

Implement `cl-stack-osqp` 1.0.0.0 as the brief's section **"OP5b contract: cl-stack-osqp 1.0.0.0"** says. Everything in that section is a locked decision. The model is `cl-stack-highs` (the section "OP5a contract: cl-stack-highs 1.16.1.0" just above it, and the repository `egao1980/cl-stack-highs`).

## The slice

In `src/`, in the package `cl-stack-osqp`:

- **Raw layer.** The foreign types `osqp-int` and `osqp-float`; the six CFFI structures with keyword slots; the 20 functions the library exports, one to one; the constants. Flags are returned, never signalled.
- **Safe layer.** The handle (`make-osqp`, `close-osqp`, `osqp-open-p`, `osqp-pointer`, `with-osqp`, `call-with-osqp`), `without-float-traps` and `call-without-float-traps`, the dimensions and library facts, settings, `solve`, `status`, `solution`, the two certificates, `info`, warm and cold starts, `update-vectors`, `update-matrices`, and the three keyword functions.
- **Conditions.** `osqp-error`, `osqp-closed-error`, `osqp-argument-error` and the readers. An argument of the wrong Lisp type is a `type-error`. No restarts.
- **Exports**, each with a docstring. The package exports nothing today.
- **README**: write its API section.

The native library is already built and loaded at ASDF load by the asdf-native component (`lib/<os>-<arch>/`); the new source files join the system's `:components`.

## Not edited

`tests/`, this file and the brief. No assertion is deleted or skipped.

## The tests

`cl-stack-osqp/tests` (Rove, 481 cases in 11 files) is the specification of the slice.

- The tests write every symbol of the binding as `osqp:name`, with one colon, through a package-local nickname. A name that is not exported is a reader error when its file is loaded, so the suite loads only once every name it uses is exported. It uses 110 names: the 43 constants and 20 raw functions of the contract, `osqp-int`, `osqp-float`, the six structure names, and the safe layer and conditions as the contract lists them.
- `tests/fixtures-test.lisp` checks the test data by exact arithmetic and calls nothing of the binding. `tests/smoke-test.lisp` is stage A. Both pass before the implementation.
- Expected values were measured on the pinned library (OSQP 1.0.0, Windows x86-64, SBCL 2.6.11) and worked out by hand independently; the tolerances are in `tests/support.lisp`.

## Points the tests fix where the contract leaves room

- `osqp-error-message` is one name for two things in the contract: the raw `osqp_error_message` (a flag in, a string out) and the reader of the message on an `osqp-error`. The tests call it both ways.
- `update-settings` is all or nothing: when any setting of a call is refused (by OSQP, as a setup-only name, as an unknown name or as a mistyped value, `:rho` included), `(settings osqp)` afterwards equals what it was before.
- A keyword outside an enumeration (`:cg-precond :jacobi`), or an integer in its place, is a `type-error`.
- A non-handle given where a handle is expected is a `type-error`.
