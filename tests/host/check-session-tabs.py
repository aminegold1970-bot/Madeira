#!/usr/bin/env python3
"""The Session menu's tabs (session-tabs): the MADEIRA_SESSION_TABS switch is read, the classic
layout (one page and three sub-pages) is still there for the off switch, and the three tabs exist."""
import os, re, sys
R = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
lib = open(os.path.join(R, "app/Madeira/Library.swift")).read()
gen = open(os.path.join(R, "app/Madeira/ConfigCatalog.generated.swift")).read()
ok = True
def check(cond, what):
    global ok
    print(("ok   " if cond else "FAIL ") + what)
    ok &= bool(cond)

check('MadeiraConfig.flag("MADEIRA_SESSION_TABS")' in lib, "the switch is read (default on)")
check('env.MADEIRA_SESSION_TABS' in gen, "the switch is in the config catalog")
check('if sessionTabs { sessionTabsMenu } else { classicMenu }' in lib, "the switch picks the tabs or the classic menu")
for name in ("classicMenu", "sessionMainScroll", "sessionSubPage", "touchLookRows", "overlayRows", "moreRows"):
    check(re.search(r'\b(var|func) ' + name + r'\b', lib), f"the classic layout keeps {name}")
check('goSession("touch")' in lib and 'goSession("overlay")' in lib and 'goSession("more")' in lib,
      "the classic main page still opens its three sub-pages")
case = re.search(r'enum SessionTab\b.*?\n}\n', lib, re.S)
check(case, "SessionTab exists")
body = case.group(0) if case else ""
for tab in ("Controls", "Display", "Power"):
    check(f'"{tab}"' in body, f"the {tab} tab exists")
check(re.search(r'case controls, display, power', body) and 'sessionTab = SessionTab.controls' in lib.replace("@State private var ", ""),
      "Controls is the default tab")
check('.pickerStyle(.segmented)' in lib[lib.index("private var sessionTabsMenu"):lib.index("private var sessionTabRows") if "private var sessionTabRows" in lib else None],
      "the tabs are a segmented picker")
check('command == "previous" || command == "next"' in lib, "LB / RB switch tabs")
check('private var sessionPageKey' in lib and 'guard key == sessionPageKey' in lib, "the card fits the page of the tab on show")
print("PASS: session tabs wired" if ok else "FAIL: session tabs")
sys.exit(0 if ok else 1)
