# Madeira's Wine patches

Changes to Wine that Madeira needs and that live in this repository, not in
the Wine submodule's repository. `apply.sh` applies them, in file-name order,
to the Wine working tree before the Wine build scripts compile it; it skips a
patch that is already applied, and `apply.sh --revert` takes them out. The
Wine submodule pin does not change.

| Patch | What it fixes |
|---|---|
| `0001-ios17-os-sync-wait-availability.patch` | Guards `os_sync_wait_on_address` with `iOS 17.4` availability so older iOS does not call a NULL weak symbol (pc=0 fault storm) |

A patch must apply on the current Wine pin. When the pin moves, rebase the
patches onto it (or drop a patch the new pin already covers).
