#!/usr/bin/env bash
# Build the OSQP shared library from source into lib/<os>-<arch>/.
# Requires: a C compiler, cmake, curl, tar, sha256sum or shasum; patchelf on Linux.
# Usage: ./scripts/build-osqp.sh
# Env: DEST_DIR (optional override),
#      TARGET_ARCH (amd64|arm64, default: host; macOS cross-builds either way)
#
# Two source archives are fetched, both from the official upstream
# repositories, and each is checked against a pinned SHA-256 before it is
# unpacked: OSQP at its release tag, and QDLDL at the tag OSQP's own build
# names (OSQP's CMake would otherwise clone it with git during the build).
# Nothing else is downloaded: the build runs with FetchContent disconnected.
# To move to another release change the versions and the hashes together,
# here and in build-osqp.ps1.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OSQP_VERSION="1.0.0"
OSQP_SHA256="dd6a1c2e7e921485697d5e7cdeeb043c712526c395b3700601f51d472a7d8e48"
QDLDL_VERSION="0.1.8"
QDLDL_SHA256="ecf113fd6ad8714f16289eb4d5f4d8b27842b6775b978c39def5913f983f6daa"
JOBS="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"

uname_s="$(uname -s)"
uname_m="$(uname -m)"
case "$uname_s" in
  Linux) os=linux ;;
  Darwin) os=darwin ;;
  *) echo "unsupported OS: $uname_s (Windows: use build-osqp.ps1)" >&2; exit 1 ;;
esac
case "$uname_m" in
  x86_64|amd64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo "unsupported arch: $uname_m" >&2; exit 1 ;;
esac
cmake_extra=()
if [[ -n "${TARGET_ARCH:-}" && "$TARGET_ARCH" != "$arch" ]]; then
  [[ "$TARGET_ARCH" == amd64 || "$TARGET_ARCH" == arm64 ]] || { echo "TARGET_ARCH must be amd64 or arm64" >&2; exit 1; }
  [[ "$os" == "darwin" ]] || { echo "TARGET_ARCH=$TARGET_ARCH: cross build only on macOS" >&2; exit 1; }
  arch="$TARGET_ARCH"
  case "$arch" in amd64) cmake_extra+=(-DCMAKE_OSX_ARCHITECTURES=x86_64) ;; arm64) cmake_extra+=(-DCMAKE_OSX_ARCHITECTURES=arm64) ;; esac
fi

OUT="${DEST_DIR:-$ROOT/lib/${os}-${arch}}"
BUILD="$ROOT/build/osqp-${OSQP_VERSION}-${os}-${arch}"
OSQP_TGZ="$ROOT/build/osqp-${OSQP_VERSION}.tar.gz"
QDLDL_TGZ="$ROOT/build/qdldl-${QDLDL_VERSION}.tar.gz"
OSQP_URL="https://github.com/osqp/osqp/archive/refs/tags/v${OSQP_VERSION}.tar.gz"
QDLDL_URL="https://github.com/osqp/qdldl/archive/refs/tags/v${QDLDL_VERSION}.tar.gz"

sha256_of() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

# fetch_pinned URL FILE SHA256: download unless present, then check the hash.
# A file that does not match is deleted and nothing is unpacked.
fetch_pinned() {
  local url="$1" file="$2" want="$3" got
  if [[ ! -f "$file" ]]; then
    echo "==> download $url"
    curl -fsSL "$url" -o "$file"
  fi
  got="$(sha256_of "$file")"
  if [[ "$got" != "$want" ]]; then
    rm -f "$file"
    echo "SHA-256 mismatch for $url" >&2
    echo "  expected $want" >&2
    echo "  got      $got" >&2
    echo "The file was deleted; nothing was unpacked." >&2
    exit 1
  fi
  echo "==> sha256 ok: $(basename "$file") ($(wc -c < "$file" | tr -d ' ') bytes)"
}

mkdir -p "$ROOT/build"
fetch_pinned "$OSQP_URL" "$OSQP_TGZ" "$OSQP_SHA256"
fetch_pinned "$QDLDL_URL" "$QDLDL_TGZ" "$QDLDL_SHA256"

rm -rf "$BUILD"
mkdir -p "$BUILD/src" "$BUILD/qdldl"
tar -xzf "$OSQP_TGZ" -C "$BUILD/src" --strip-components=1
tar -xzf "$QDLDL_TGZ" -C "$BUILD/qdldl" --strip-components=1
cmake -DSRC="$BUILD/src" -P "$ROOT/scripts/quiet-osqp.cmake"

# The options are the same on every platform: the built-in algebra (QDLDL and
# AMD compiled in, one library file), doubles, 64-bit OSQPInt (upstream's
# default), no Ctrl-C handler (a Lisp image has its own), no code generation,
# no demo, no tests.
echo "==> cmake/build OSQP ${OSQP_VERSION} -> $OUT"
cmake -S "$BUILD/src" -B "$BUILD/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$BUILD/prefix" \
  -DCMAKE_INSTALL_LIBDIR=lib \
  -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
  -DFETCHCONTENT_SOURCE_DIR_QDLDL="$BUILD/qdldl" \
  -DOSQP_BUILD_SHARED_LIB=ON \
  -DOSQP_BUILD_STATIC_LIB=OFF \
  -DOSQP_BUILD_DEMO_EXE=OFF \
  -DOSQP_BUILD_UNITTESTS=OFF \
  -DOSQP_ALGEBRA_BACKEND=builtin \
  -DOSQP_USE_FLOAT=OFF \
  -DOSQP_USE_LONG=ON \
  -DOSQP_ENABLE_PRINTING=ON \
  -DOSQP_ENABLE_PROFILING=ON \
  -DOSQP_ENABLE_INTERRUPT=OFF \
  -DOSQP_CODEGEN=OFF \
  ${cmake_extra[@]+"${cmake_extra[@]}"}
cmake --build "$BUILD/build" -j"$JOBS"
cmake --install "$BUILD/build"

rm -rf "$OUT"
mkdir -p "$OUT"
shopt -s nullglob
libs=(
  "$BUILD/prefix/lib"/libosqp.so*
  "$BUILD/prefix/lib"/libosqp*.dylib
)
if ((${#libs[@]} == 0)); then
  echo "libosqp shared library not found under $BUILD/prefix" >&2
  ls -la "$BUILD/prefix/lib" 2>/dev/null || true
  exit 1
fi
cp -a "${libs[@]}" "$OUT/"

if [[ "$os" == "linux" ]]; then
  if [[ ! -e "$OUT/libosqp.so" ]]; then
    cand="$(ls -1 "$OUT"/libosqp.so.* 2>/dev/null | head -1 || true)"
    [[ -n "$cand" ]] && ln -sfn "$(basename "$cand")" "$OUT/libosqp.so"
  fi
  if command -v patchelf >/dev/null; then
    for f in "$OUT"/libosqp.so*; do
      [[ -f "$f" && ! -L "$f" ]] || continue
      patchelf --set-rpath '$ORIGIN' "$f"
    done
  fi
elif [[ "$os" == "darwin" ]]; then
  if [[ ! -e "$OUT/libosqp.dylib" ]]; then
    cand="$(ls -1 "$OUT"/libosqp.*.dylib 2>/dev/null | head -1 || true)"
    [[ -n "$cand" ]] && ln -sfn "$(basename "$cand")" "$OUT/libosqp.dylib"
  fi
  if command -v install_name_tool >/dev/null; then
    for f in "$OUT"/libosqp*.dylib; do
      [[ -f "$f" && ! -L "$f" ]] || continue
      install_name_tool -id "@loader_path/$(basename "$f")" "$f" 2>/dev/null || true
    done
  fi
fi

echo "==> staged:"
ls -la "$OUT"
echo "OK: OSQP ${OSQP_VERSION} -> ${os}/${arch}"
