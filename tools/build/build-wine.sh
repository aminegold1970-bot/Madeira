#!/usr/bin/env bash
set -euo pipefail
ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
JOBS="${JOBS:-$(sysctl -n hw.ncpu 2>/dev/null || echo 8)}"
WINE="$ROOT/wine"
MINGW="$ROOT/toolchains/llvm-mingw-20260421-ucrt-macos-universal/bin"
export PATH="$MINGW:$PATH"

[[ -x "$WINE/configure" ]] || { echo "ERROR: wine submodule is missing" >&2; exit 1; }

# CI restores these trees from a cache whose key already covers the Wine pin,
# this recipe and the MinGW toolchain. Re-running make after a restore would
# re-run configure and rebuild tools only because the checkout refreshed the
# source mtimes, so trust the restored trees when both completion markers are
# present. A cache saved from an interrupted build never carries the markers.
MACOS_MARK="$WINE/build-macos/.madeira-wine-host-cache-ok"
ARM64EC_MARK="$WINE/build-arm64ec/.madeira-wine-host-cache-ok"
if [[ "${GITHUB_ACTIONS:-}" == true && -f "$MACOS_MARK" && -f "$ARM64EC_MARK" ]]; then
  echo "Wine host build trees restored from cache; skipping rebuild"
  exit 0
fi

# Native macOS build tree. Madeira's iOS unix-side libraries consume config.h,
# generated headers, and host build outputs from here. aarch64 is the native
# PE architecture used by the tracked Wine/DXMT side.
if [[ ! -f "$WINE/build-macos/Makefile" ]]; then
  echo "Configuring Wine (macOS/aarch64)..."
  mkdir -p "$WINE/build-macos"
  (
    cd "$WINE/build-macos"
    # Wine defaults these programs to HOST_ARCH. The farm ships the aarch64
    # builds of conhost/rpcss/services/wineboot, so enable them explicitly:
    # on an Intel host the aarch64 cross tree would otherwise omit their rules.
    ../configure --enable-archs=aarch64 --disable-tests --without-x \
      --without-freetype --without-gnutls --enable-winegstreamer \
      --enable-conhost=aarch64 --enable-plugplay=aarch64 --enable-rpcss=aarch64 \
      --enable-services=aarch64 --enable-spoolsv=aarch64 --enable-termsv=aarch64 \
      --enable-wineboot=aarch64 --enable-winemenubuilder=aarch64 --enable-wuauserv=aarch64
  )
fi

# The iOS static libraries only consume config.h, the build tools and the
# widl-generated headers, so build just those instead of every PE module.
make -C "$WINE/build-macos" -j"$JOBS" tools/all tools/widl/all tools/winebuild/all include/all

# Madeira's ntdll iOS build currently includes generated dwrite headers from a
# directory named build-arm64ec. Configure that tree reproducibly and build only
# the generated headers required by the iOS static libraries. The shared
# windows-runtime stage rebuilds the PE half before packaging.
if [[ ! -f "$WINE/build-arm64ec/Makefile" ]]; then
  echo "Configuring Wine (ARM64EC headers)..."
  mkdir -p "$WINE/build-arm64ec"
  (
    cd "$WINE/build-arm64ec"
    ../configure --enable-archs=arm64ec --without-x --disable-tests \
      --without-freetype --without-gnutls --enable-winegstreamer
  )
fi

make -C "$WINE/build-arm64ec" -j"$JOBS" include/dwrite.h include/dwrite_3.h

touch "$MACOS_MARK" "$ARM64EC_MARK"
