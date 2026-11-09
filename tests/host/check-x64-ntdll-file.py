#!/usr/bin/env python3
"""[x64-ntdll-file]: x64 programs that read ntdll.dll from disk get the x64-stub (arm64ec) file.

StarCraft's ClientSdk.dll opens C:\\windows\\system32\\ntdll.dll (anti-hook), reads it into its own
RWX page and calls the Nt* exports as x64 syscall stubs. A native-ARM64 session's system32\\ntdll.dll
is the plain aarch64 build (ARM64 stubs: "mov x8,#id ... blr x16"), so FEX ran ARM64 bytes as x86
(c0000005, "ClientSdk.dll failed to initialize"). C:\\windows\\sysx64 is the arm64ec farm, whose ntdll
exports are x64 stubs. The fix answers a FILE_OPEN of system32\\ntdll.dll / win32u.dll from an x64/EC
process out of sysx64 (wine/dlls/ntdll/unix/file.c, NtCreateFile).

Checks, without a Wine run:
  - the helper block is under WINE_IOS and the switch is exactly "0" (compiled and run, stub getenv);
  - the matcher (compiled against stub types) redirects only system32\\ntdll.dll / win32u.dll, any case,
    and nothing else (other dlls, subdirs, syswow64, sysx64, longer names);
  - NtCreateFile only redirects for FILE_OPEN, no RootDirectory, ios_is_arm64ec_cur() (not i386 / not
    native aarch64), falls back to the original name when the sysx64 file is missing, logs "[x64-ntdll-file] #n"
    capped at 16;
  - the prefix farm that backs it really links sysx64 to arm64ec-windows (WineProcessBridge.m).
Needs python3 and a C compiler.
"""
from pathlib import Path
import os, re, subprocess, sys, tempfile

root = Path(__file__).resolve().parents[2]
src = (root / 'wine/dlls/ntdll/unix/file.c').read_text()
bridge = (root / 'app/Madeira/WineProcessBridge.m').read_text()

# --- the helper block ---------------------------------------------------------
start = src.index('/* x64-ntdll-file: x64 programs that read ntdll.dll from disk')
begin = src.rindex('#ifdef WINE_IOS', 0, start)
end = src.index('#endif /* WINE_IOS */', start)
block = src[begin:end]
assert 'MADEIRA_X64_NTDLL_FILE' in block
assert 'e[0] == \'0\' && !e[1]' in block, 'switch is exactly "0"'
assert src.index('NtCreateFile   (NTDLL.@)') > end, 'helpers sit before NtCreateFile'

# --- the call site ------------------------------------------------------------
fn = src[src.index('NTSTATUS WINAPI NtCreateFile('):]
fn = fn[:fn.index('\n}\n')]
for need in ('!attr->RootDirectory', 'disposition == FILE_OPEN', 'ios_x64_ntdll_file_enabled()',
             'ios_x64_ntdll_redirect( attr->ObjectName, x64_buf, &x64_name )', 'ios_is_arm64ec_cur()',
             'x64_logged < 16', '[x64-ntdll-file] #%d %s -> %s', 'new_attr = *attr;', 'if (!x64_redirected)'):
    assert need in fn, need
assert fn.index('#ifdef WINE_IOS') < fn.index('ios_x64_ntdll_redirect(') < fn.index('get_nt_and_unix_names')
call = fn[fn.index('ios_x64_ntdll_redirect('):]
assert call.index('free( unix_name );') < call.index('new_attr = *attr;'), 'fallback frees the failed lookup first'

# --- compile the helpers against stub types and exercise them ------------------
prog = r'''
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef int BOOL; typedef unsigned short WCHAR; typedef unsigned short USHORT;
#define TRUE 1
#define FALSE 0
#define ARRAY_SIZE(a) (sizeof(a)/sizeof((a)[0]))
typedef struct { USHORT Length, MaximumLength; WCHAR *Buffer; } UNICODE_STRING;
static const char *g_env;
static char *stub_getenv(const char *n) { return (char *)g_env; }
#define getenv stub_getenv
''' + block.replace('#ifdef WINE_IOS', '').replace('extern int ios_is_arm64ec_cur(void);', '') + r'''
static int run(const char *name, char *out) {
    WCHAR in[200], buf[64]; UNICODE_STRING u, o; size_t n = strlen(name), i;
    for (i = 0; i < n; i++) in[i] = (unsigned char)name[i];
    u.Buffer = in; u.Length = n * 2; u.MaximumLength = u.Length + 2;
    if (!ios_x64_ntdll_redirect(&u, buf, &o)) return 0;
    for (i = 0; i < o.Length / 2; i++) out[i] = (char)o.Buffer[i];
    out[i] = 0; return 1;
}
int main(void) {
    char out[200];
    g_env = NULL; if (!ios_x64_ntdll_file_enabled()) return 1;
    if (!run("\\??\\C:\\windows\\system32\\ntdll.dll", out) || strcmp(out, "\\??\\C:\\windows\\sysx64\\ntdll.dll")) return 2;
    if (!run("\\??\\c:\\Windows\\System32\\WIN32U.DLL", out) || strcmp(out, "\\??\\C:\\windows\\sysx64\\win32u.dll")) return 3;
    if (run("\\??\\C:\\windows\\system32\\kernel32.dll", out)) return 4;
    if (run("\\??\\C:\\windows\\syswow64\\ntdll.dll", out)) return 5;
    if (run("\\??\\C:\\windows\\sysx64\\ntdll.dll", out)) return 6;
    if (run("\\??\\C:\\windows\\system32\\ntdll.dll.bak", out)) return 7;
    if (run("\\??\\C:\\windows\\system32\\drivers\\ntdll.dll", out)) return 8;
    if (run("\\??\\C:\\windows\\system32\\", out)) return 9;
    if (run("\\??\\C:\\other\\system32\\ntdll.dll", out)) return 10;
    puts("ok"); return 0;
}
'''
with tempfile.TemporaryDirectory() as d:
    c = Path(d, 't.c'); c.write_text(prog)
    exe = Path(d, 't')
    subprocess.run([os.environ.get('CC', 'cc'), '-Wall', '-Werror', '-o', str(exe), str(c)], check=True)
    r = subprocess.run([str(exe)], capture_output=True, text=True)
    assert r.returncode == 0 and r.stdout.strip() == 'ok', ('matcher test failed', r.returncode, r.stdout)
    # the switch: only "0" turns it off
    for val, want in (('0', 0), ('1', 1), ('', 1), ('00', 1), (None, 1)):
        c2 = Path(d, 's.c')
        c2.write_text(prog.split('static int run(')[0] + 'int main(void){ g_env = %s; return ios_x64_ntdll_file_enabled() == %d ? 0 : 1; }'
                      % ('NULL' if val is None else '"%s"' % val, want))
        subprocess.run([os.environ.get('CC', 'cc'), '-w', '-o', str(Path(d, 's')), str(c2)], check=True)
        assert subprocess.run([str(Path(d, 's'))]).returncode == 0, ('switch', val)

# --- the farm behind it -------------------------------------------------------
assert re.search(r'\{ "sysx64",\s+"arm64ec-windows" \}', bridge), 'sysx64 farm links the arm64ec bundle dir'

print('check-x64-ntdll-file: ok')
