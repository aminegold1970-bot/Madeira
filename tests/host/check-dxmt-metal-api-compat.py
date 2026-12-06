#!/usr/bin/env python3
"""Keep DXMT's iOS 16.4 startup path free of a strong iOS-18 Metal import."""

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PATCH = ROOT / "build/dxmt-patches-ios/0002-ios16-metal-copy-all-devices.patch"
text = PATCH.read_text()
added = "\n".join(line[1:] for line in text.splitlines() if line.startswith("+"))
removed = "\n".join(line[1:] for line in text.splitlines() if line.startswith("-"))

assert 'dlsym(RTLD_DEFAULT, "MTLCopyAllDevices")' in added
assert "MTLCopyAllDevices();" in removed
assert "MTLCopyAllDevices();" not in added
assert "MTLCreateSystemDefaultDevice()" in added
assert "[[NSArray alloc] initWithObjects:device, nil]" in added
assert "[device release]" in added

script = (ROOT / "build/dxmt-patches/apply.sh").read_text()
ios_build = (ROOT / "build/dxmt-ios/build.sh").read_text()
i386_build = (ROOT / "build/wine-i386/build.sh").read_text()
windows_build = (ROOT / "build/windows-runtime/build.sh").read_text()
workflow = (ROOT / ".github/workflows/build.yml").read_text()
runtime = (ROOT / "tools/build/runtime-components.json").read_text()

assert "--common" in script and "--ios" in script
assert "dxmt-patches-ios" in script
assert "apply.sh\" --ios" in ios_build
assert "apply.sh\" --common" in i386_build
assert "apply.sh\" --common" in windows_build
# iOS-only DXMT patches must affect dxmt-ios cache key, but not unrelated Windows/i386 caches.
assert "build/dxmt-patches/*.patch" in workflow
dxmt_ios_line = [l for l in workflow.splitlines() if "key: plan19-" in l and "dxmt-ios-" in l and "hashFiles('build/dxmt-ios/build.sh'" in l][0]
assert "build/dxmt-patches-ios/**" in dxmt_ios_line
i386_lines = [l for l in workflow.splitlines() if "i386-windows-" in l and "hashFiles(" in l]
assert i386_lines and all("build/dxmt-patches-ios" not in l for l in i386_lines)
windows_runtime_manifest = runtime.split('"windows"', 1)[1].split('"dock"', 1)[0]
assert '"build/dxmt-patches/*.patch"' in windows_runtime_manifest
assert "dxmt-patches-ios" not in windows_runtime_manifest
print("DXMT Metal API compatibility patch keeps the iOS 16.4 path launch-safe")
