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
| `0002-ios16-airconv-metal-version.patch` | airconv's runtime DXBC/DXSO compiler stamped macOS AIR metadata (`air64-apple-macosx...`, `MTLBPlatform_macOS`, AIR 2.6/3.1) into every shader metallib. iOS 16.5 loaded the library but returned nil from `newFunction` for every entry point, so the first Direct3D 11 draw aborted with a nil vertex function. Stamp the iOS 16.4 values an Xcode-built `default.metallib` uses: AIR 2.5, Metal 3.0, `air64-apple-ios16.4.0`, platform `MTLBPlatform_iOS`, OS `MTLBOS_iOS`, OS 16.4. Also clamp DXMT's macOS-version guess (iOS 16 was read as macOS 16) so the converter does not select the Metal 3.2 feature path. Checked by `tests/host/check-dxmt-metal-api-compat.py` |
| `0003-bc-single-mip-half-res.patch` | On GPUs without native BC sampling, a single-mip BC texture has no top mip for `d3d11.mipClampBC` to drop. With that option set, a large (Width or Height >= 1024), plain, 2D, single-level, SRV-only DEFAULT/IMMUTABLE BC texture is decoded at half resolution instead (`bc_decode_image_half`'s 2x2 box filter) into a half-size physical Metal texture, while its D3D descriptor and SRVs stay logical at full size. Small Life's 63 single-mip 2048x2048 BC3 textures shrink from ~1GB of decoded RGBA8 to ~252MB. Streamed full-level uploads decode at half resolution too; copies and partial updates involving such a texture are dropped with a one-time log line. |
| `../dxmt-patches-ios/0002-ios16-metal-copy-all-devices.patch` | Avoids a launch-time strong import of `MTLCopyAllDevices` (iOS 18+) on the app's iOS 16.4+ DXMT unix path. It resolves the API at runtime and falls back to the system-default Metal device on older iOS. Checked by `tests/host/check-dxmt-metal-api-compat.py` |
| `../dxmt-patches-ios/0003-ios16-residency-set-class.patch` | Avoids a launch-time strong class reference to `MTLResidencySetDescriptor` (iOS 18+) on the iOS 16.4+ path; the class is looked up at runtime only inside the existing availability guard. Checked by `tests/host/check-dxmt-metal-api-compat.py` |
| `../dxmt-patches-ios/0004-ios16-command-library-source-fallback.patch` | A prebuilt `dxmt_command.metallib` from a newer toolchain can be rejected by iOS with `MTLLibraryErrorDomain` "library format is not supported...", which aborted every Direct3D 9/10/11 game. When the device rejects it, the unix `_MTLDevice_newLibrary` entry point compiles the embedded `dxmt_command.metal` source with the device compiler (Metal 2.4) instead. Applies to the native unix `winemetal` and the PE `d3d9`/`d3d11` DLLs because they reach the same entry point. |
| `../dxmt-patches-ios/0005-ios16-airconv-bitcode-reader.patch` | iOS 16.5's Metal compiler reads airconv's AIR bitcode with a reader that aborts on the LLVM 15 `willreturn`/`nofree`/`nosync`/`mustprogress` attributes ("Unknown attribute kind (70)") and on `fneg`/`freeze` ("Invalid value"), surfacing as `AGXMetalA13 Code=3 "Compiler encountered an internal error"`. The metallib writer serializes a clone with those hints dropped and `fneg` lowered to `-0.0 - x`, which parses on the device. Checked by `tests/host/check-dxmt-metal-api-compat.py`. |
| `../dxmt-patches-ios/0006-ios16-airconv-metallib-dump.patch` | Temporary diagnostics for the remaining `AGXMetalA13 Code=3` pipeline failures: with `DXMT_AIRCONV_DUMP` set, `MetallibWriter::Write` also saves the exact metallib passed to `newLibraryWithData` (up to 4096 modules, named by stage and entry point), and a failed PSO logs the VS/PS entry points, target/depth formats, sample count, topology and blend state. The app sets the dump directory to `Documents/dxmt-dump` and clears it per launch. |

A patch must apply on the current `dxmt` pin. When the pin moves, rebase the
patches onto it (or drop a patch the new pin already covers).
