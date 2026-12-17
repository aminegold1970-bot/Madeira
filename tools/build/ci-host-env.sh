#!/usr/bin/env bash
# Host tools for the Intel macOS CI runners. Source this file; it only changes
# PATH for the current shell.
#
# The macos-26-intel image already carries cmake, ninja, pkgconf, autoconf,
# automake, libtool, flex, p7zip and LLVM 20/22, but no Meson, Bison 3, glslang
# or llvm@21. Installing Meson through Homebrew drags in python@3.15, which
# builds from source and then fails to link on this image. Use a small venv for
# Meson and the image's own tools everywhere else.

ROOT="${ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
CI="${GITHUB_ACTIONS:-false}"

if [[ "$CI" != true ]]; then
    return 0 2>/dev/null || exit 0
fi

# Meson, Mako, PyYAML and Ninja for the Mesa/DXMT/wine meson builds.
VENV="$ROOT/toolchains/ci-venv"
if [[ ! -x "$VENV/bin/meson" ]]; then
    python3 -m venv "$VENV"
    "$VENV/bin/pip" install -q --disable-pip-version-check \
        meson==1.9.1 mako==1.3.10 pyyaml==6.0.3 packaging==25.0 ninja==1.13.0
fi
export PATH="$VENV/bin:$PATH"

# Mesa's GLSL grammar needs Bison 3; the image ships Apple's 2.3.
if ! bison --version 2>/dev/null | head -1 | grep -q ' 3\.'; then
    brew install bison
fi
if brew --prefix bison >/dev/null 2>&1; then
    export PATH="$(brew --prefix bison)/bin:$PATH"
fi

# LLVM 22 is preinstalled; provide llvm-objdump/llvm-objcopy for the recipes
# that probe for them. (The iOS LLVM build is cached separately.)
if [[ -d /usr/local/opt/llvm@22/bin ]]; then
    export PATH="/usr/local/opt/llvm@22/bin:$PATH"
fi

# prepare-vcruntime.sh asks for 7zz; p7zip provides 7z under the same CLI.
if ! command -v 7zz >/dev/null 2>&1 && command -v 7z >/dev/null 2>&1; then
    mkdir -p "$ROOT/toolchains/bin"
    ln -sf "$(command -v 7z)" "$ROOT/toolchains/bin/7zz"
    export PATH="$ROOT/toolchains/bin:$PATH"
fi

# glslang is only needed when the vulkan-pe runtime is rebuilt (its cache is
# reused otherwise). Homebrew builds it and SPIRV-Tools from source on Intel.
if [[ "${MADEIRA_CI_NEED_GLSLANG:-}" == 1 ]] && ! command -v glslangValidator >/dev/null 2>&1; then
    brew install glslang
fi
