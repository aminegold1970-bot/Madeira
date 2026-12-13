# Madeira's DXMT patches

Changes to DXMT (the `dxmt` submodule) that live in this repository until
they are in DXMT's own repository. `apply.sh` applies them, in file-name
order, to the `dxmt` working tree before `build/dxmt-ios/build.sh` (the
native Direct3D 9 frontend in `libdxmt_combined.a`),
`build/wine-i386/build.sh` (the 32-bit DLLs) and
`build/windows-runtime/build.sh` (the 64-bit DLLs) build DXMT; it skips a
patch that is already applied, and `apply.sh --revert` takes them out. The
`dxmt` submodule pin does not change.

| Patch | What it fixes |
|---|---|
| `0001-d3d9-index-range-per-draw.patch` | A 32-bit Direct3D 9 indexed draw copies only the index bytes it reads, instead of the whole index buffer before every draw after a lock (Call of Duty: Black Ops drew at 2 to 20 FPS). `env.MADEIRA_D3D9_INDEX_RANGE = 0` goes back to the whole copy. Checked by `tests/host/check-d3d9-index-range.py` |
| `../dxmt-patches-ios/0002-ios16-metal-copy-all-devices.patch` | Avoids a launch-time strong import of `MTLCopyAllDevices` (iOS 18+) on the app's iOS 16.4+ DXMT unix path. It resolves the API at runtime and falls back to the system-default Metal device on older iOS. Checked by `tests/host/check-dxmt-metal-api-compat.py` |
| `0004-command-library-source-fallback.patch` | iOS 16.5/A13: a prebuilt `dxmt_command.metallib` from a newer toolchain can be rejected with `MTLLibraryErrorDomain` "library format is not supported...", which aborted every Direct3D 9/10/11 game (`Failed to create internal command library`). When the device rejects the metallib, `_MTLDevice_newLibrary` compiles the embedded `dxmt_command.metal` source with the device compiler (Metal 2.4) instead. Applies to both the native unix `winemetal` and the PE `d3d9`/`d3d11` DLLs because they reach the same unix entry point. |

A patch must apply on the current `dxmt` pin. When the pin moves, rebase the
patches onto it (or drop a patch the new pin already covers).
