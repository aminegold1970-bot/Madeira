#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  echo "usage: $0 <meson-native-file>" >&2
  exit 2
fi

out=$1
clang="$(xcrun --find clang)"
clangxx="$(xcrun --find clang++)"
[[ -x "$clang" && -x "$clangxx" ]] || {
  echo "Xcode host Clang not found: $clang / $clangxx" >&2
  exit 1
}

mkdir -p "$(dirname "$out")"
cat > "$out" <<EOF
[binaries]
c = '$clang'
cpp = '$clangxx'
EOF
