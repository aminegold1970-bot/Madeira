#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""[bepinex-auto] A game folder modded with BepInEx gets winhttp=n,b (and the other Doorstop proxy names)
in WINEDLLOVERRIDES at launch (WineProcessBridge.m). Compiles the real scan + wrapper out of the source
and runs them against throw-away game folders. Off: env.MADEIRA_BEPINEX_AUTO = 0. Run from the repo root."""
import os, re, shutil, subprocess, sys, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
src = (ROOT / "app/Madeira/WineProcessBridge.m").read_text()
fail = 0
def req(c, w):
    global fail
    print(("ok   " if c else "FAIL ") + w); fail += (not c)

b0 = src.index("/* bepinex-auto begin */")
b1 = src.index("/* C:\\windows\\<farm>: links whose bundle file is gone.")
code = src[b0:b1]
off = re.search(r"static int madeira_cfg_off_word\(const char \*v\)\s*\{.*?\n\}", src, re.S).group(0)
req('MADEIRA_BEPINEX_AUTO' in code and 'madeira_cfg_off_word(sw)' in code, "off switch env.MADEIRA_BEPINEX_AUTO = 0 is read")
req(src.count("madeira_bepinex_auto(g_prefix_path, madeira_exe);") == 1, "called once before __wine_main (after the working-folder chdir)")
req(src.index("madeira_bepinex_auto(g_prefix_path, madeira_exe);") < src.index("__wine_main(argc, argv);"), "call comes before __wine_main")
req("env.MADEIRA_BEPINEX_AUTO" in (ROOT / "app/Madeira/ConfigCatalog.generated.swift").read_text(), "switch is in the config catalog")
req('"[WineProc] [bepinex-auto]' in code, "log line [bepinex-auto]")

harness = r'''
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <dirent.h>
#include <unistd.h>
''' + off + code + r'''
int main(int argc, char **argv) {
    /* argv[1] = prefix, argv[2] = exe (C:\ path), env set by the caller; prints WINEDLLOVERRIDES afterwards */
    madeira_bepinex_auto(argv[1], argv[2]);
    const char *w = getenv("WINEDLLOVERRIDES");
    printf("RESULT=%s\n", w ? w : "(unset)");
    madeira_bepinex_restore();   /* the session's end */
    w = getenv("WINEDLLOVERRIDES");
    printf("AFTER=%s\n", w ? w : "(unset)");
    return 0;
}
'''
cc = shutil.which("gcc") or shutil.which("clang")
if not cc:
    print("skip compiled part (no gcc/clang)"); sys.exit(1 if fail else 0)
tmp = Path(tempfile.mkdtemp())
(tmp / "h.c").write_text(harness)
r = subprocess.run([cc, "-Wall", "-Werror=implicit-function-declaration", "-o", str(tmp / "h"), str(tmp / "h.c")], capture_output=True, text=True)
req(r.returncode == 0, "scan and wrapper compile" + ("" if r.returncode == 0 else ": " + r.stderr[:400]))
if r.returncode:
    sys.exit(1)

def game(name, files, dirs=()):
    g = tmp / ("g_" + name) / "drive_c" / "Games" / "Foo"
    g.mkdir(parents=True)
    for f in files: (g / f).write_text("x")
    for d in dirs: (g / d).mkdir()
    return str(tmp / ("g_" + name))

def run(prefix, exe=r"C:\Games\Foo\Foo.exe", env=None):
    e = {k: v for k, v in os.environ.items() if not k.startswith(("WINEDLLOVERRIDES", "MADEIRA_"))}
    e.update(env or {})
    o = subprocess.run([str(tmp / "h"), prefix, exe], capture_output=True, text=True, env=e)
    run.after = re.search(r"AFTER=(.*)", o.stdout).group(1)
    return re.search(r"RESULT=(.*)", o.stdout).group(1), o.stderr

p = game("a", ["Foo.exe", "winhttp.dll", "doorstop_config.ini"], ["BepInEx"])
res, err = run(p)
req(res == "winhttp=n,b", "winhttp.dll + BepInEx folder + doorstop_config.ini: winhttp=n,b")
req(run.after == "(unset)", "session end: was unset before, unset again")
req("[bepinex-auto]" in err and "winhttp" in err, "logged")
res, _ = run(p, env={"WINEDLLOVERRIDES": "video64="})
req(res == "video64=;winhttp=n,b", "joins the game's own list")
req(run.after == "video64=", "session end: WINEDLLOVERRIDES is back to what it was (no leak to the next game)")
res, _ = run(p, env={"WINEDLLOVERRIDES": "winhttp=n,b;video64="})
req(res == "winhttp=n,b;video64=", "Mods page's own winhttp entry is not doubled")
res, _ = run(p, env={"WINEDLLOVERRIDES": "winhttp=d"})
req(res == "winhttp=d", "the player's own winhttp entry wins (even =d)")
res, _ = run(p, env={"WINEDLLOVERRIDES": "version,winhttp=b"})
req(res == "version,winhttp=b", "a comma list that names winhttp wins")
res, err = run(p, env={"MADEIRA_BEPINEX_AUTO": "0"})
req(res == "(unset)" and "left alone" in err, "MADEIRA_BEPINEX_AUTO=0: nothing added, logged")
res, _ = run(p, env={"MADEIRA_BEPINEX_AUTO": "off", "WINEDLLOVERRIDES": "video64="})
req(res == "video64=", "MADEIRA_BEPINEX_AUTO=off: the list is untouched")
res, _ = run(p, env={"MADEIRA_BEPINEX_AUTO": "1"})
req(res == "winhttp=n,b", "MADEIRA_BEPINEX_AUTO=1 is on")

p = game("b", ["Foo.exe", "WINHTTP.DLL"], ["bepinex"])
res, _ = run(p)
req(res == "winhttp=n,b", "names matched without case")

p = game("c", ["Foo.exe", "winhttp.dll"])
res, _ = run(p)
req(res == "(unset)", "winhttp.dll alone (no BepInEx folder, no doorstop_config.ini): untouched")

p = game("d", ["Foo.exe"], ["BepInEx"])
res, _ = run(p)
req(res == "(unset)", "BepInEx folder but no proxy dll: untouched")

p = game("e", ["Foo.exe", "version.dll", "winhttp.dll"], ["MelonLoader", "BepInEx"])
res, _ = run(p)
req(res == "(unset)", "a MelonLoader folder: left to MelonLoader's own list")

p = game("f", ["Foo.exe", "version.dll"], ["MelonLoader"])
res, _ = run(p)
req(res == "(unset)", "MelonLoader only: untouched")

p = game("g", ["Foo.exe", "version.dll", "doorstop_config.ini"])
res, _ = run(p)
req(res == "version=n,b", "doorstop with a version.dll proxy: version=n,b")

p = game("h", ["Foo.exe", "winmm.dll", "dinput8.dll", "d3d9.dll", "dxgi.dll"], ["BepInEx"])
res, _ = run(p)
req(res == "winmm=n,b;dinput8=n,b", "winmm and dinput8 proxies; d3d9/dxgi are never touched")

p = game("hh", ["Foo.exe", "winhttp.dll", "dinput8.dll", "winmm.dll", "version.dll"], ["BepInEx"])
res, _ = run(p)
req(res == "winhttp=n,b", "winhttp.dll present: only winhttp (an ASI loader's dinput8 / another mod's winmm, version stay builtin)")
for own in ("video64= ; winhttp=d", "winhttp.dll=d", "video64=;WINHTTP.DLL=n,b"):
    res, _ = run(p, env={"WINEDLLOVERRIDES": own})
    req(res == own, "the player's own entry %r is recognised (spaces, .dll, case)" % own)

p = game("i", ["Foo.exe", "winhttp.dll"], ["BepInEx"])
res, _ = run(p, exe=r"D:\Games\Foo\Foo.exe")
req(res == "(unset)", "a D:\\ program is left alone")
res, _ = run(p, exe="Foo.exe")
req(res == "(unset)", "a bare program name is left alone")
res, _ = run(p, exe=r"C:\Games\Missing\Foo.exe")
req(res == "(unset)", "a missing folder is left alone")
shutil.rmtree(tmp, ignore_errors=True)
sys.exit(1 if fail else 0)
