#!/usr/bin/env python3
"""Keep DXMT's iOS 16.4 startup path free of a strong iOS-18 Metal import."""

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
PATCH = ROOT / "build/dxmt-patches/0002-ios16-metal-copy-all-devices.patch"
text = PATCH.read_text()
added = "\n".join(line[1:] for line in text.splitlines() if line.startswith("+"))
removed = "\n".join(line[1:] for line in text.splitlines() if line.startswith("-"))

assert 'dlsym(RTLD_DEFAULT, "MTLCopyAllDevices")' in added
assert "MTLCopyAllDevices();" in removed
assert "MTLCopyAllDevices();" not in added
assert "MTLCreateSystemDefaultDevice()" in added
assert "[[NSArray alloc] initWithObjects:device, nil]" in added
assert "[device release]" in added
print("DXMT Metal API compatibility patch keeps the iOS 16.4 path launch-safe")
