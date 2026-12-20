#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 ft7t8drgwf-wq
# Madeira Converter Exception: see LICENSE-EXCEPTION.md
#
# Applies this repository's DXMT changes to the dxmt checkout before DXMT
# consumers build it. Shared fixes live in build/dxmt-patches/*.patch and are
# applied by default. iOS-only fixes live in build/dxmt-patches-ios/*.patch
# and are applied only with --ios, so they do not invalidate unrelated
# Wine/Windows runtime caches.
#
# The dxmt submodule and its repository are not changed: the patches only
# touch the working tree, and a patch already applied is skipped, so every
# build script can call this. `apply.sh --revert` takes them out again.
set -eu
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
S="$R/dxmt"
shopt -s nullglob
mode="${1:---common}"
case "$mode" in
    --revert)
        patches=("$R"/build/dxmt-patches/*.patch "$R"/build/dxmt-patches-ios/*.patch)
        [ ${#patches[@]} -gt 0 ] || exit 0
        for ((i = ${#patches[@]} - 1; i >= 0; i--)); do
            p="${patches[$i]}"
            if git -C "$S" apply --reverse --check "$p" 2>/dev/null; then
                git -C "$S" apply --reverse "$p"
                echo "dxmt-patches: reverted $(basename "$p")"
            fi
        done
        exit 0
        ;;
    --common)
        patches=("$R"/build/dxmt-patches/*.patch)
        ;;
    --ios|--all)
        patches=("$R"/build/dxmt-patches/*.patch "$R"/build/dxmt-patches-ios/*.patch)
        ;;
    *)
        echo "dxmt-patches: unknown mode $mode" >&2
        exit 2
        ;;
esac
# Nothing to do without patches (and bash 3.2 under set -u rejects "${patches[@]}" when empty).
[ ${#patches[@]} -gt 0 ] || exit 0
# Patches stack on the same files, so a lower one cannot be reverse-checked while a
# later one is in (204: 0009 and 0010 change lines of 0001). Test from the top down
# in a scratch copy of the touched files, reversing each one found there.
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
git -C "$scratch" init -q
while IFS= read -r f; do
    [ -f "$S/$f" ] || continue
    mkdir -p "$scratch/$(dirname "$f")"
    cp "$S/$f" "$scratch/$f"
done < <(sed -n 's#^+++ b/\([^\t]*\).*#\1#p' "${patches[@]}" | sort -u)
applied=()
for ((i = ${#patches[@]} - 1; i >= 0; i--)); do
    applied[$i]=0
    if git -C "$scratch" apply --reverse --check "${patches[$i]}" 2>/dev/null; then
        git -C "$scratch" apply --reverse "${patches[$i]}"
        applied[$i]=1
    fi
done
for i in "${!patches[@]}"; do
    p="${patches[$i]}"
    if [ "${applied[$i]}" = 1 ]; then
        echo "dxmt-patches: $(basename "$p") already applied"
    elif git -C "$S" apply --check "$p" 2>/dev/null; then
        git -C "$S" apply "$p"
        echo "dxmt-patches: applied $(basename "$p")"
    else
        echo "dxmt-patches: $(basename "$p") does not apply on dxmt $(git -C "$S" rev-parse --short HEAD)" >&2
        exit 1
    fi
done
