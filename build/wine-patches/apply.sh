#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 ft7t8drgwf-wq
# Madeira Converter Exception: see LICENSE-EXCEPTION.md
#
# Applies Madeira's own Wine changes (build/wine-patches/*.patch, in order, plus
# patches/wine-opengl-winios.patch) to the Wine working tree before the Wine build
# scripts build it. The Wine submodule and
# its repository are not changed: the patches only touch the working tree, and a
# patch already applied is skipped, so every build script can call this.
# `apply.sh --revert` takes them out again.
# See build/wine-patches/README.md.
set -eu
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
S="$R/wine"
shopt -s nullglob
patches=("$R"/build/wine-patches/*.patch)
# The wow64 opengl32 thunks are generated code kept in a separate, larger patch
# (patches/wine-opengl-winios.patch). The unix side compiled into this app reads
# a 32-bit caller's TEB32 through it: without the conversion the guest address
# (0x7ffc2000) is dereferenced as a host pointer and opengl32.dll initialization
# faults (status c0000142). It also keeps the fixed low image base on x86 only.
if [ -f "$R/patches/wine-opengl-winios.patch" ]; then
    patches+=("$R/patches/wine-opengl-winios.patch")
fi
# Nothing to do without patches (and bash 3.2 under set -u rejects "${patches[@]}" when empty).
[ ${#patches[@]} -gt 0 ] || exit 0
# The patches are a stack: a later patch can change a line an earlier one adds
# (0004 rewrites the [cpu-count-random] block 0003 adds), so one patch's own
# reverse-check fails once the whole stack is applied even though nothing is
# missing. Every build script calls this file, and the i386 job calls build.sh
# twice (Wine farm, then DXMT), so the second call must recognize the full
# stack. The stamp lives in the Wine git dir and names the exact patches and
# pin that were applied; --revert removes it.
STAMP="$(git -C "$S" rev-parse --absolute-git-dir)/madeira-wine-patches.stamp"
patch_signature() {
    {
        git -C "$S" rev-parse HEAD
        for p in "${patches[@]}"; do
            printf '%s %s\n' "$(basename "$p")" "$(git hash-object "$p")"
        done
    } | git hash-object --stdin
}
signature="$(patch_signature)"
if [ "${1:-}" = --revert ]; then
    for ((i = ${#patches[@]} - 1; i >= 0; i--)); do
        p="${patches[$i]}"
        if git -C "$S" apply --reverse --check "$p" 2>/dev/null; then
            git -C "$S" apply --reverse "$p"
            echo "wine-patches: reverted $(basename "$p")"
        fi
    done
    rm -f "$STAMP"
    exit 0
fi
if [ -f "$STAMP" ] && [ "$(cat "$STAMP" 2>/dev/null || true)" = "$signature" ]; then
    for p in "${patches[@]}"; do
        echo "wine-patches: already applied $(basename "$p")"
    done
    exit 0
fi
for p in "${patches[@]}"; do
    if git -C "$S" apply --reverse --check "$p" 2>/dev/null; then
        echo "wine-patches: already applied $(basename "$p")"
    elif git -C "$S" apply --check "$p" 2>/dev/null; then
        git -C "$S" apply "$p"
        echo "wine-patches: applied $(basename "$p")"
    else
        echo "wine-patches: $(basename "$p") does not apply to this Wine checkout" >&2
        git -C "$S" apply --check "$p"
    fi
done
printf '%s\n' "$signature" > "$STAMP"
