#!/usr/bin/env bash
set -euo pipefail
ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
JOBS="${JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || echo 8)}"
SRC="$ROOT/FEX"
BUILD="$SRC/build-ios"
OUT="$BUILD/FEXCore/Source/libFEXCore.a"

required=(
  "$OUT"
  "$BUILD/FEXCore/Source/libFEXCore_Base.a"
  "$BUILD/FEXCore/Source/libJemallocLibs.a"
  "$BUILD/External/fmt/libfmt.a"
  "$BUILD/External/cephes/libcephes_128bit.a"
  "$BUILD/External/SoftFloat-3e/libsoftfloat_3e.a"
  "$BUILD/External/xxhash/cmake_unofficial/libxxhash.a"
)
check_code_read_symbols() {
  local nm_cmd symbols sym
  if command -v xcrun >/dev/null 2>&1; then
    nm_cmd=(xcrun nm)
  elif command -v nm >/dev/null 2>&1; then
    nm_cmd=(nm)
  else
    echo "ERROR: nm is required for the FEX link preflight" >&2
    exit 1
  fi
  symbols="$("${nm_cmd[@]}" -a "$OUT")"
  for sym in _FEXGuestCodeReadBegin _FEXGuestCodeReadFault; do
    if ! grep -Eq "^([0-9A-Fa-f]+[[:space:]]+)?[TtDdSsRr][[:space:]]+${sym}$" <<<"$symbols"; then
      if grep -Eq "(^|[[:space:]])U[[:space:]]+${sym}$" <<<"$symbols"; then
        echo "ERROR: FEX link preflight: $sym is undefined in $OUT (Mach-O underscore labels missing from GuestCodeRead.cpp?)" >&2
      else
        echo "ERROR: FEX link preflight: $sym is not defined in $OUT; check build/fex-patches/0053-fex-code-read-safe.patch" >&2
      fi
      exit 1
    fi
  done
  echo "FEX link preflight: GuestCodeRead Mach-O symbols defined in libFEXCore.a"
}

# The workflow validates the SDK, source pin and build recipe before restoring.
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  complete=true
  for lib in "${required[@]}"; do [[ -s "$lib" ]] || complete=false; done
  if "$complete"; then
    echo "Using the input-matched FEX iOS cache"
    check_code_read_symbols
    exit 0
  fi
fi

# Madeira's own FEX changes (build/fex-patches/README.md), as build/fex-arm64ec/build.sh does: a
# fresh FEX checkout (CI) has none of them (ml-erE282).
bash "$ROOT/build/fex-patches/apply.sh"

# Options mirror build/fex-ios/build.sh. Do not define FEX_IOS_HOST here: in
# this FEX fork it selects the code for FEX running as a Windows PE under Wine
# on iOS (xtajit.dll, xtajit64.dll), which calls Win32 APIs and symbols that
# only those modules define. The native library the app links uses __APPLE__.

cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_SYSTEM_PROCESSOR=arm64 \
  -DCMAKE_OSX_SYSROOT=iphoneos \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DBUILD_FEX_LINUX_TESTS=OFF \
  -DBUILD_THUNKS=OFF \
  -DBUILD_FEXCONFIG=OFF \
  -DBUILD_STEAM_SUPPORT=OFF \
  -DENABLE_FEX_ALLOCATOR=OFF \
  -DENABLE_ASSERTIONS=OFF \
  -DENABLE_LTO=OFF \
  -DENABLE_CCACHE=OFF \
  -DTUNE_CPU=generic \
  -DTUNE_ARCH=generic

# The Xcode project links these archives from FEX/build-ios.
cmake --build "$BUILD" --target FEXCore FEXCore_Base JemallocLibs fmt cephes_128bit softfloat_3e xxhash --parallel "$JOBS"
for lib in "${required[@]}"; do
  [[ -f "$lib" ]] || { echo "ERROR: FEX build did not produce $lib" >&2; exit 1; }
done
check_code_read_symbols
