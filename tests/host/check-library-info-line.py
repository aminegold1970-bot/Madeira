#!/usr/bin/env python3
"""The library's top row shows the installed Madeira and the free space (LibraryInfoLine).
Players asked for both on the front screen. Read from the sources.

1. The row right of Desktop (desktopButton, used by both library layouts) ends with it.
2. It shows BuildStamp.text and the free space of LibraryModel.drive, read off the main
   thread when the library appears and every 30 s; env.MADEIRA_LIBRARY_INFO = 0 hides it.
3. "%@ free" is translated; the catalog lists the switch.
"""
from pathlib import Path
import json, sys

root = Path(__file__).resolve().parents[2]
lib = (root / "app/Madeira/Library.swift").read_text(encoding="utf-8")
grid = (root / "app/Madeira/LibraryGridPage.swift").read_text(encoding="utf-8")
cat = (root / "app/Madeira/ConfigCatalog.generated.swift").read_text(encoding="utf-8")
strings = json.loads((root / "app/Madeira/Localizable.xcstrings").read_text(encoding="utf-8"))["strings"]
ok = True


def check(what, cond):
    global ok
    print(("ok   " if cond else "FAIL ") + what)
    ok &= bool(cond)


start = lib.index("    private var desktopButton: some View {")
row = lib[start:lib.index("\n    }\n", start)]
check("the Desktop row ends with the info line", row.rstrip().endswith("Spacer(minLength: 8)\n            LibraryInfoLine()\n        }"))
check("both layouts show the Desktop row",
      "desktop: { AnyView(desktopButton) }" in lib and "desktopButton\n" in lib and "return desktop()" in grid)
start = lib.index("struct LibraryInfoLine: View {")
view = lib[start:lib.index("\n}\n", start)]
check("the build and the free space", 'Text(verbatim: "Madeira \\(BuildStamp.text)")' in view and "freeText(free)" in view)
check("free space of the games' drive, off the main thread",
      "LibraryModel.drive" in view and "DispatchQueue.global(qos: .utility).async" in view and "drive.freeSpace" in view)
check("on appear and every 30 s", "onAppear { update() }" in view and "Timer.publish(every: 30" in view)
check("switch", 'MadeiraConfig.flag("MADEIRA_LIBRARY_INFO")' in view and "if Self.shown {" in view)
check('"%@ free" translated', "%@ free" in strings and len(strings["%@ free"]["localizations"]) >= 6)
check("catalog lists the switch", 'key: "env.MADEIRA_LIBRARY_INFO"' in cat)

print("PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
