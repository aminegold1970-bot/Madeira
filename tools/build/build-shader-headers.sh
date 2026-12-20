#!/usr/bin/env bash
# Compile DXMT's .metal airconv shaders to .air and embed them as C headers.
# The DXMT meson flow does this via its metalir/hexdump generators; the iOS
# static-library flow consumes the headers directly, so this step reproduces
# that generation with the same compiler, flags, and xxd embedding.
set -euo pipefail
ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
SRC="$ROOT/dxmt/src/airconv/shaders"
OUT="$ROOT/build/dxmt-ios/shader-headers"
SHADERS=(air_msad air_samplepos air_tessellation)
if [ "${GITHUB_ACTIONS:-}" = true ] && [ -s "$OUT/air_msad.air" ] && [ -s "$OUT/air_msad.h" ] \
   && [ -s "$OUT/air_samplepos.air" ] && [ -s "$OUT/air_samplepos.h" ] \
   && [ -s "$OUT/air_tessellation.air" ] && [ -s "$OUT/air_tessellation.h" ]; then
  echo "Shader headers restored from cache; skipping rebuild"
  exit 0
fi

for name in "${SHADERS[@]}"; do
  [[ -f "$SRC/$name.metal" ]] || { echo "ERROR: missing shader source $SRC/$name.metal (is the dxmt submodule checked out?)" >&2; exit 1; }
done
mkdir -p "$OUT"

# Metal 32023 (Xcode 27) added a memory-flags argument to this builtin. The
# macro __METAL_MEMORY_FLAGS_NONE__ is also defined by older toolchains that
# still have the four-argument overload, so probe the compiler instead.
# Newer dxmt sources use the standard C++ atomic_fetch_add_explicit spelling
# instead of the Metal builtin; those compile directly.
TESS_SRC="$SRC/air_tessellation.metal"
TESS_SRC_4="$SRC/.air_tessellation-$$_4arg.metal"
TESS_SRC_5="$SRC/.air_tessellation-$$_5arg.metal"
PROBE_AIR_4="$OUT/.air_tessellation-$$_4arg.air"
PROBE_AIR_5="$OUT/.air_tessellation-$$_5arg.air"
PROBE_LOG_4="$OUT/.air_tessellation-$$_4arg.log"
PROBE_LOG_5="$OUT/.air_tessellation-$$_5arg.log"
trap 'rm -f "$TESS_SRC_4" "$TESS_SRC_5" "$PROBE_AIR_4" "$PROBE_AIR_5" "$PROBE_LOG_4" "$PROBE_LOG_5"' EXIT

# iOS 16.4 target: embedded metallib/air must load on the app's min OS (iOS 16.4).
# macOS/metal3.1 builds are rejected by iOS 16 devices at runtime.
# Use ios-metal2.4 (not 3.0): A13 devices (iPhone SE 2 / iPhone12,8) do not support Metal 3.
METAL_SDK="${DXMT_METAL_SDK:-iphoneos}"
METAL_FLAGS=(-std="${DXMT_METAL_STD:-ios-metal2.4}" --target="${DXMT_METAL_TARGET:-air64-apple-ios16.4}")
# air_tessellation uses mesh/object shader address spaces not available in Metal 2.4.
# Compile it with metal3.0 for build compatibility; it is only used when tessellation is active.
TESS_METAL_FLAGS=(-std="${DXMT_TESS_METAL_STD:-metal3.0}" --target="${DXMT_METAL_TARGET:-air64-apple-ios16.4}")

if grep -q '__metal_atomic_fetch_add_explicit(out_count' "$TESS_SRC"; then
  python3 - "$TESS_SRC" "$TESS_SRC_4" "$TESS_SRC_5" <<'PY'
import sys
from pathlib import Path

source, legacy, extended = map(Path, sys.argv[1:])
s = source.read_text()
prefix = "__metal_atomic_fetch_add_explicit(out_count, 1, int(memory_order_relaxed), __METAL_MEMORY_SCOPE_THREADGROUP__"
call4 = prefix + ")"
call5 = prefix + ", __METAL_MEMORY_FLAGS_NONE__)"
if s.count(call4) + s.count(call5) != 1:
    raise SystemExit(f"expected one tessellation atomic call in {source}")
legacy.write_text(s.replace(call5, call4))
extended.write_text(s.replace(call4, call5))
PY
  if xcrun -sdk "$METAL_SDK" metal -o "$PROBE_AIR_5" -c "$TESS_SRC_5" "${TESS_METAL_FLAGS[@]}" >/dev/null 2>"$PROBE_LOG_5"; then
    TESS_SRC="$TESS_SRC_5"
    echo "Metal atomic signature: five arguments"
  elif xcrun -sdk "$METAL_SDK" metal -o "$PROBE_AIR_4" -c "$TESS_SRC_4" "${TESS_METAL_FLAGS[@]}" >/dev/null 2>"$PROBE_LOG_4"; then
    TESS_SRC="$TESS_SRC_4"
    echo "Metal atomic signature: four arguments"
  else
    echo "ERROR: Metal compiler accepts neither tessellation atomic signature" >&2
    cat "$PROBE_LOG_5" "$PROBE_LOG_4" >&2
    exit 1
  fi
fi

for name in "${SHADERS[@]}"; do
  shader_src="$SRC/$name.metal"
  flags=("${METAL_FLAGS[@]}")
  if [[ "$name" == air_tessellation ]]; then
    shader_src="$TESS_SRC"
    flags=("${TESS_METAL_FLAGS[@]}")
  fi
  echo "shader $name: compiling"
  xcrun -sdk "$METAL_SDK" metal -o "$OUT/$name.air" -c "$shader_src" "${flags[@]}"
  xxd -n "$name" -i "$OUT/$name.air" "$OUT/$name.h"
done
