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
