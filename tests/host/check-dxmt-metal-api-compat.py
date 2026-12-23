#!/usr/bin/env python3
"""Keep DXMT's iOS 16.4 startup path free of a strong newer-than-16.4 Metal import."""

import ast
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


def added_removed(name):
    text = (ROOT / "build/dxmt-patches-ios" / name).read_text()
    added = "\n".join(line[1:] for line in text.splitlines() if line.startswith("+"))
    removed = "\n".join(line[1:] for line in text.splitlines() if line.startswith("-"))
    return added, removed


added, removed = added_removed("0002-ios16-metal-copy-all-devices.patch")
assert 'dlsym(RTLD_DEFAULT, "MTLCopyAllDevices")' in added
assert "MTLCopyAllDevices();" in removed
assert "MTLCopyAllDevices();" not in added
assert "MTLCreateSystemDefaultDevice()" in added
assert "[[NSArray alloc] initWithObjects:device, nil]" in added
assert "[device release]" in added

# iOS 16.5 dyld aborted launch on the strong MTLResidencySetDescriptor class
# import even though the @available guard never reaches that branch there.
added, removed = added_removed("0003-ios16-residency-set-class.patch")
patch_text = (ROOT / "build/dxmt-patches-ios/0003-ios16-residency-set-class.patch").read_text()
assert added.count('objc_lookUpClass("MTLResidencySetDescriptor")') == 2
assert removed.count("[[MTLResidencySetDescriptor alloc] init]") == 2
assert "[[MTLResidencySetDescriptor alloc] init]" not in added
assert added.count("[[descriptorClass alloc] init]") == 2
# Both winemetal residency-set entry points must be covered: the legacy
# Madeira slot and the newer Unix-call CREATES wrapper. The dxmt update added
# the second one while patch 0003 only matched the first, which brought the
# strong import back into Madeira.debug.dylib.
assert "CREATES(_MTLDevice_newResidencySet)" in patch_text
assert "_MadeiraMTLDevice_newResidencySet" in patch_text
# The guard itself stays as upstream wrote it; only the class reference moves
# behind a runtime lookup.
assert "iOS 18.0" in patch_text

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

# The runtime shader compiler is built into the PE d3d9/d3d11 DLLs, so this
# patch is shared (not iOS-only) and every DXMT consumer gets it.
airconv_patch = (ROOT / "build/dxmt-patches/0002-ios16-airconv-metal-version.patch").read_text()
added_airconv = "\n".join(line[1:] for line in airconv_patch.splitlines() if line.startswith("+"))
for needle in [
    'air64-apple-ios16.4.0',
    "MTLBPlatform_iOS = 0x0001",
    "MTLBOS_iOS = 0x82",
    "OSVersionMajor = 16",
    "airVersionMinor = 5",
    "languageVersionMinor = 0",
    "[airconv] metallib platform=iOS os=16.4 air=2.5 metal=3.0",
    "metal_version_ = std::min(WMTMetal310, metal_version_);",
]:
    assert needle in added_airconv, needle
assert "air64-apple-macosx" not in added_airconv
assert "-  M.setTargetTriple(\"air64-apple-macosx14.0.0\");" in airconv_patch

# The iOS 16.5 runtime Metal 2.4 fallback source must declare every custom
# namespace it imports. Build 21 moved the command constants into the
# namespace-less fallback string but kept `using namespace dxmt;`, so the
# device compiler rejected the whole command library with
# "program_source:17:17: error: expected namespace name" and every D3D game
# aborted before its first frame.
fallback_patch = (ROOT / "build/dxmt-patches-ios/0004-ios16-command-library-source-fallback.patch").read_text()
in_source = False
source_parts = []
for line in fallback_patch.splitlines():
    if line.startswith("+static const char dxmt_command_source_ios[]"):
        in_source = True
        continue
    if in_source and not line.startswith("+"):
        break
    if not in_source or line == "+":
        continue
    literal = re.match(r'^\+  (".*")\s*;?$', line)
    assert literal, f"unexpected fallback source line: {line!r}"
    source_parts.append(ast.literal_eval(literal.group(1)))
fallback_source = "".join(source_parts)
ns_open = fallback_source.index("namespace dxmt {")
ns_close = fallback_source.index("} // namespace dxmt", ns_open)
ns_use = fallback_source.index("using namespace dxmt;", ns_close)
for constant in (
    "kCustomBufferArgumentIndex0",
    "kCustomBufferArgumentIndex1",
    "kPresentFCIndex_BackbufferSizeMatched",
    "kPresentFCIndex_GammaEnabled",
):
    pos = fallback_source.index(constant)
    assert ns_open < pos < ns_close, f"{constant} must be inside namespace dxmt"
assert ns_close < ns_use, "using namespace dxmt must follow its namespace declaration"
assert fallback_source.count("using namespace dxmt;") == 1
print("DXMT Metal API compatibility patch keeps the iOS 16.4 path launch-safe")
