# Madeira's Wine patches

Changes to Wine that Madeira needs and that live in this repository, not in
the Wine submodule's repository. `apply.sh` applies them, in file-name order,
to the Wine working tree before the Wine build scripts compile it. It also
applies the large generated wow64 `opengl32` patch kept at
`patches/wine-opengl-winios.patch`. It skips a patch that is already applied,
and `apply.sh --revert` takes them out. The Wine submodule pin does not change.

| Patch | What it fixes |
|---|---|
| `0001-ios17-os-sync-wait-availability.patch` | Guards `os_sync_wait_on_address` with `iOS 17.4` availability so older iOS does not call a NULL weak symbol (pc=0 fault storm) |
| `0002-ios-lazy-gdi-init.patch` | Initializes `gdi_lock`, the shared GDI handle table, fonts and fixed-slot stock objects once and lazily on the first GDI call, so a DLL's `DllMain` (`comctl32` calling `CreateBitmap`/`CreatePatternBrush` before user32's `init_user()` runs `gdi_init()`) cannot dereference a NULL `gdi_shared`; the later `gdi_init()` is a no-op |
| `0003-wine-216-changes.patch` | The 0.2.216 Wine source changes not yet in the public `camhoc/wine` `claude/tree-215` pin (`cb03706`): the msi-ca-wait custom action server fix (`dlls/msi/custom.c`), `futex-fastpath-1` off by default (`MADEIRA_FUTEX_FASTPATH`, `dlls/ntdll/sync.c`), and `cpu-count-random` (`MADEIRA_CPU_COUNT_RANDOM`, `dlls/ntdll/unix/system.c`) |
| `0004-wine-231-changes.patch` | The 0.2.231 Wine changes after 0.2.216 (`local-changes-0.2.231/wine.diff` and the `madeira-0.2.221` service manager fix): overlapped/sleep system APC and futex/lock fixes, DirectInput cdecl callbacks, DirectSound/mf/mfreadwrite/winhttp/wintrust/wow64/ws2_32/XAudio2/VKD3D changes, win32u font/vulkan fixes, and `MADEIRA_SCM_WOW64_NATIVE` through sysnative (`dlls/sechost/service.c`); 35 source files |
| `../../patches/wine-opengl-winios.patch` | Generates wow64 `opengl32` thunks that convert guest pointers with `ios_wow_host_ptr()` (a 32-bit caller's TEB32 was dereferenced as a host pointer, so `opengl32.dll` initialization faulted with status `c0000142`), and limits the fixed low image base to the x86 builds |

A patch must apply on the current Wine pin. When the pin moves, rebase the
patches onto it (or drop a patch the new pin already covers).
