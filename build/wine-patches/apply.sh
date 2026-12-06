#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 ft7t8drgwf-wq
# Madeira Converter Exception: see LICENSE-EXCEPTION.md
#
# Applies Madeira's own Wine changes (build/wine-patches/*.patch, in order) to the
# Wine working tree before the Wine build scripts build it. The Wine submodule and
# its repository are not changed: the patches only touch the working tree, and a
# patch already applied is skipped, so every build script can call this.
# `apply.sh --revert` takes them out again.
# See build/wine-patches/README.md.
set -eu
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
S="$R/wine"
shopt -s nullglob
patches=("$R"/build/wine-patches/*.patch)
# Nothing to do without patches (and bash 3.2 under set -u rejects "${patches[@]}" when empty).
[ ${#patches[@]} -gt 0 ] || exit 0
if [ "${1:-}" = --revert ]; then
    for ((i = ${#patches[@]} - 1; i >= 0; i--)); do
        p="${patches[$i]}"
        if git -C "$S" apply --reverse --check "$p" 2>/dev/null; then
            git -C "$S" apply --reverse "$p"
            echo "wine-patches: reverted $(basename "$p")"
        fi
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
