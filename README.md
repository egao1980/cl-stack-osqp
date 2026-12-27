# cl-stack-osqp

A CFFI binding of the C API of [OSQP](https://github.com/osqp/osqp) (convex
quadratic programming by ADMM), with the OSQP shared library shipped as
[cl-repository](https://github.com/egao1980/cl-repository) platform overlays.
The library is loaded at ASDF load.

The Lisp code is MIT. The bundled OSQP library is Apache-2.0, with QDLDL
(Apache-2.0) and AMD (BSD 3-clause) compiled in: see [NOTICE](NOTICE) and
[LICENSES/](LICENSES).

| | |
|--|--|
| ASDF | `cl-stack-osqp` |
| GHCR | `ghcr.io/egao1980/cl-systems/cl-stack-osqp:<osqp-ver>.<rev>` |
| Tracks | [egao1980/cl-stack#1069](https://github.com/egao1980/cl-stack/issues/1069) (OP5b) |
| Upstream | [osqp/osqp](https://github.com/osqp/osqp) **v1.0.0**, built from source |
| Contract | [optimize.md, "OP5b contract"](https://github.com/egao1980/cl-stack/blob/main/docs/capabilities/optimize.md) |

The protocol backend on top of it is `optimize-backend-osqp`
([optimize-protocol](https://github.com/egao1980/optimize-protocol)).

## Platforms

| OS | Arch | Runner |
|----|------|--------|
| linux | amd64 | `ubuntu-latest` |
| linux | arm64 | `ubuntu-24.04-arm` |
| darwin | arm64 | `macos-latest` |
| darwin | amd64 | `macos-latest`, x86_64 cross build (`TARGET_ARCH=amd64`) |
| windows | amd64 | `windows-latest` (MSVC, static C runtime) |

## Consumer

```lisp
(asdf:load-system "cl-stack-osqp")   ; finds and opens the OSQP library
```

The library is looked for in `$CL_STACK_OSQP_NATIVE`, then `native/` (the
installed overlay), then `lib/<os>-<arch>/` (a checkout). It is not optional
and there is no fall-back to a system OSQP: when it is missing, loading
signals `asdf-native:native-library-not-found`, which lists the paths tried
and offers the restarts `use-value` (a pathname) and `continue`.

## API

Package `cl-stack-osqp`. Two layers: a raw one, the C API one to one, and a
safe one over it. Every exported name has a docstring.

```lisp
;; minimise 2 x1^2 + x1 x2 + x2^2 + x1 + x2
;; subject to x1 + x2 = 1, 0 <= x1 <= 0.7, 0 <= x2 <= 0.7
(cl-stack-osqp:with-osqp (o :q '(1 1)
                            :l '(1 0 0) :u '(1 7/10 7/10)
                            :p-start '(0 1) :p-index '(0 0 1) :p-value '(4 1 2)
                            :a-start '(0 2) :a-index '(0 1 0 2) :a-value '(1 1 1 1)
                            :settings '(:polishing t))
  (cl-stack-osqp:solve o)                 ; → :SOLVED, :SUCCESS
  (cl-stack-osqp:solution o)              ; → #(0.3d0 0.7d0), #(-2.9d0 0.0d0 0.2d0)
  (cl-stack-osqp:objective-value o))      ; → 1.88d0
```

(The numbers are OSQP's, so to rounding: the last multiplier prints as
`0.19999999999999948d0`.)

The problem is OSQP's: minimise `½ xᵀ P x + qᵀ x` subject to `l <= A x <= u`.
`P` is given by its upper triangle, `P` and `A` in compressed columns.

### Safe layer

A handle that owns the solver, Lisp sequences (lists or vectors, reals of any
kind) in, fresh `(simple-array double-float (*))` out, conditions for failures.
Every call into the library runs with floating-point traps masked.

| | |
|--|--|
| `(make-osqp &key q l u p-start p-index p-value a-start a-index a-value settings)` | `osqp_setup`: OSQP has no empty solver. Returns a handle of type `osqp`. `n` is the length of `q`, `m` of `l`. Column starts have one entry per column, or one more. All of `P` NIL is a linear problem; no `l`, `u` and `A` is a problem with no rows. A bound of NIL, or of the size of `(infinity)` or more, is no bound. `settings` is a plist over OSQP's defaults, except that `:verbose` is NIL unless given. OSQP copies the data; every buffer is freed before the call returns or signals. |
| `(close-osqp o)` | `osqp_cleanup`. T, or NIL when already closed. There is no finalizer: close what you make. |
| `(osqp-open-p o)`, `(osqp-pointer o)` | Whether the handle is open; its `OSQPSolver*`, for raw calls. |
| `(with-osqp (var &rest make-osqp-arguments) &body body)`, `(call-with-osqp function &rest make-osqp-arguments)` | A fresh handle, closed on any exit; the values of the body. |
| `(without-float-traps &body body)`, `(call-without-float-traps function)` | For raw calls. |
| `(num-variables o)`, `(num-constraints o)` | `n` and `m`. |
| `(infinity)`, `(version)`, `(capabilities)` | `1d30`, `"1.0.0"`, `(:direct-solver :update-matrices :derivatives)`. |
| `(default-settings)`, `(settings o)` | A plist of all 31 settings in the order of `OSQPSettings`: OSQP's defaults, or as they stand in the solver. |
| `(setting o name)`, `(setf (setting o name) value)`, `(update-settings o &rest plist)` | One setting, or several at once. `name` is a keyword named after the C field: `:eps-abs`, `:max-iter`, `:polishing`. |
| `(solve o)` | The status and the polish status, keywords. |
| `(status o)` | `:unsolved` before the first solve. |
| `(solution o)` | `x` (one per variable) and `y` (one per row). |
| `(primal-infeasibility-certificate o)`, `(dual-infeasibility-certificate o)` | The vector and T in the matching statuses; otherwise NIL and NIL. |
| `(info o)`, `(info o key)`, `(iterations o)`, `(objective-value o)` | What OSQP measured: a plist, or one value. |
| `(warm-start o &key x y)`, `(cold-start o)` | The point the next solve starts from. |
| `(update-vectors o &key q l u)` | New cost and bounds, any subset. |
| `(update-matrices o &key p-value p-index a-value a-index)` | New values for the stored entries: the whole vector, or the positions given. The pattern cannot change. |
| `(status-keyword code)`, `(polish-status-keyword code)`, `(error-keyword code)` | Keywords for raw integers. |

**Settings.** Booleans (`:verbose :warm-starting :polishing :rho-is-vec
:scaled-termination :check-dualgap`) take a generalized boolean and read as T
or NIL. Floats take any real and read as doubles. `:linsys-solver` is `:direct`
or `:indirect`, `:cg-precond` is `:none` or `:diagonal`, `:adaptive-rho` is
`:disabled`, `:iterations`, `:time` or `:kkt-error`. The rest are integers.
`:allocate-solution` cannot be given. On a handle, the settings OSQP reads only
at setup (`:device :linsys-solver :scaling :rho-is-vec :sigma :adaptive-rho
:adaptive-rho-interval :adaptive-rho-fraction :adaptive-rho-tolerance`) cannot
change: OSQP would ignore them in silence. `:rho` goes through
`osqp_update_rho`, the others through `osqp_update_settings`.

`update-settings` and `(setf setting)` are all or nothing: when the call
signals, every setting is as it was, `:rho` included. One case is OSQP's and
not the binding's: if `osqp_update_rho` fails in its factorisation, after it
stored the new value, the old rho is put back as well as OSQP allows.

**Nothing is printed** unless `:verbose` is on (since 1.0.0.1): OSQP 1.0.0 also
writes a line for polishing that was not needed and one for each refused call,
and `scripts/quiet-osqp.cmake` takes these out of the bundled library. What they
say is in the polish status and in `osqp-error`. With `:verbose t` OSQP reports
on the C stdout, past every Lisp stream: leave it off in a program that speaks a
protocol there.

**Statuses are values**, not conditions: `:solved :solved-inaccurate
:primal-infeasible :primal-infeasible-inaccurate :dual-infeasible
:dual-infeasible-inaccurate :max-iter-reached :time-limit-reached :non-convex
:interrupted :unsolved`. Polish statuses: `:linsys-error :failed :not-performed
:success :no-active-set`. `solution` gives a point in `:solved`,
`:solved-inaccurate`, `:max-iter-reached` and `:time-limit-reached` (the last
iterate). After `update-vectors` or `update-matrices` the status is `:unsolved`
until the next `solve`.

**Info keys**: `:status :status-string :status-polish :obj-val :dual-obj-val
:prim-res :dual-res :duality-gap :iter :rho-updates :rho-estimate :setup-time
:solve-time :update-time :polish-time :run-time :primdual-int :rel-kkt-error`.

### Conditions

| Condition | When |
|--|--|
| `osqp-error` (an `error`) | The C API answered a non-zero flag: data or settings OSQP refuses, a `P` that is not positive semidefinite. Also `solution` in a status without a point. |
| `osqp-closed-error` (an `osqp-error`) | Any operation on a closed handle but `close-osqp` and `osqp-open-p`. The C API is not reached. |
| `osqp-argument-error` (an `osqp-error`) | Lengths that do not fit, an index outside a matrix, an unknown setting or info name, a setup-only setting changed on a handle. Nothing was changed. |

Readers: `osqp-error-status` (the C flag, NIL when the C API was not called),
`osqp-error-code` (its keyword, `:data-validation`, `:settings-validation`,
`:non-convex`, ...), `osqp-error-operation` (a string, `"osqp_setup"`) and
`osqp-error-message` (OSQP's own text for the flag). An argument of the wrong
Lisp type, a non-handle included, is a `type-error`. All of these are raised
before the C API is reached, except an `osqp-error` with a status. There are no
restarts.

The flags of `osqp_update_data_mat` are its own, not error codes: a non-zero
one is an `osqp-error` with that status, a NIL code and a NIL message.

What the binding does not check: that row indices are sorted or unique within
a column, and NaNs, which go to OSQP as they are.

### Raw layer

The twenty functions the shared library exports, with the header's arguments
in its order: `osqp_foo_bar` is `osqp-foo-bar`, `OSQPCscMatrix_set_data` is
`osqp-csc-matrix-set-data`, `OSQP_FOO_BAR` is the constant `+osqp-foo-bar+`.
Flags are returned, never signalled. Wrap raw calls in `without-float-traps`.

- Types: `osqp-int` (64 bits, signed), `osqp-float` (a double).
- Structures, with keyword slots named after the C fields: `osqp-csc-matrix`,
  `osqp-settings`, `osqp-info`, `osqp-solution`, `osqp-solver`,
  `osqp-codegen-defines`; `(cffi:foreign-slot-value p '(:struct cl-stack-osqp:osqp-info) :iter)`.
- Functions: `osqp-csc-matrix-set-data osqp-capabilities osqp-version
  osqp-error-message osqp-get-dimensions osqp-setup osqp-solve osqp-cleanup
  osqp-warm-start osqp-cold-start osqp-update-data-vec osqp-update-data-mat
  osqp-set-default-settings osqp-update-settings osqp-update-rho
  osqp-adjoint-derivative-compute osqp-adjoint-derivative-get-mat
  osqp-adjoint-derivative-get-vec osqp-set-default-codegen-defines
  osqp-codegen`.
- `osqp-error-message` is one function for two things: OSQP's text for a flag
  (from 1; a flag below 1 is a `type-error`, since the C function would read
  outside its table), or the text an `osqp-error` carries.

The adjoint derivatives and code generation (off in this build) are reachable
only through the raw layer, on `(osqp-pointer o)`.

## What is fetched and built

| | OSQP | QDLDL |
|--|--|--|
| Repository | https://github.com/osqp/osqp | https://github.com/osqp/qdldl |
| Tag | `v1.0.0` | `v0.1.8` (the tag OSQP v1.0.0 names) |
| Archive | `archive/refs/tags/v1.0.0.tar.gz` | `archive/refs/tags/v0.1.8.tar.gz` |
| Size | 3265246 bytes | 21149 bytes |
| SHA-256 | `dd6a1c2e7e921485697d5e7cdeeb043c712526c395b3700601f51d472a7d8e48` | `ecf113fd6ad8714f16289eb4d5f4d8b27842b6775b978c39def5913f983f6daa` |
| Licence | Apache-2.0 | Apache-2.0 |

The build scripts check each archive against its hash before unpacking it and
stop on a mismatch. OSQP's own build would clone QDLDL with git; the scripts
give it the checked archive instead and run CMake with FetchContent
disconnected, so nothing else is downloaded. No prebuilt binary is taken, and
nothing is installed outside the checkout.

Build options, the same on every platform: one shared library with the
built-in algebra (QDLDL and AMD compiled in), double precision, 64-bit
`OSQPInt` (upstream's default), printing and profiling on, the Ctrl-C handler
off (a Lisp image has its own), code generation off, no demo, no tests. On
Windows the C runtime is static, so `osqp.dll` imports only `KERNEL32.dll`.

## Build the native library locally

```bash
./scripts/build-osqp.sh                    # → lib/<os>-<arch>/libosqp.*
TARGET_ARCH=amd64 ./scripts/build-osqp.sh  # macOS: x86_64 build on an arm64 Mac
```

```powershell
.\scripts\build-osqp.ps1                   # → lib\windows-amd64\osqp.dll
```

## Tests

```bash
cl-repo test --system cl-stack-osqp
```
