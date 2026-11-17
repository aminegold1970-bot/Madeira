#!/usr/bin/env python3
"""respawn-guard: a program that starts a copy of itself more than 3 times in 60 s is stopped at the 4th.
Compiles the guard's pure parts (path compare, window count) on the host and checks the wiring."""
import pathlib, re, subprocess, sys, tempfile
root = pathlib.Path(__file__).resolve().parents[2]
src = (root / 'build/ntdll-unix/process_ios.c').read_text()
ok = True
def check(name, cond):
    global ok
    print(('PASS ' if cond else 'FAIL ') + name); ok &= bool(cond)

i = src.index('/* respawn-guard (pending-prs/respawn-guard)')
j = src.index('int madeira_respawn_guard_image(', i)
block = src[i:j]
check('off switch MADEIRA_RESPAWN_GUARD = 0', 'getenv( "MADEIRA_RESPAWN_GUARD" )' in block and "e[0] == '0' && !e[1]" in block)
check('limit 3 in 60 s', '#define IOS_RESPAWN_LIMIT  3' in block and '#define IOS_RESPAWN_WINDOW 60.0' in block)
check('only a spawn of the spawning process\'s own image counts',
      'ios_respawn_same_image( &self->ImagePathName, image )' in block)
check('logged once', 'if (!ios_respawn_logged) log = ios_respawn_logged = 1;' in block and '[respawn-guard] image=%s spawns=%d stopped' in block)
nt = src[src.index('NTSTATUS WINAPI NtCreateUserProcess('):]
call = nt.index('if (ios_respawn_guard_stop( &params->ImagePathName )) return STATUS_ACCESS_DENIED;')
body = nt[nt.index('{'):]
check('refused before anything is allocated or opened', call < nt.index('alloc_object_attributes(') and nt.index('if (!process_attr) process_attr = &empty_attr;') < call)
check('reset and getter exported', 'void madeira_respawn_guard_reset( void )' in src and 'int madeira_respawn_guard_image( char *buf, int len )' in src)

lib = (root / 'app/Madeira/Library.swift').read_text()
dsp = (root / 'app/Madeira/DockStartProgram.swift').read_text()
hdr = (root / 'app/Madeira/Madeira-Bridging-Header.h').read_text()
check('bridging header', 'int madeira_respawn_guard_image(char *buf, int len);' in hdr and 'void madeira_respawn_guard_reset(void);' in hdr)
check('begin resets it', 'wine_exit_status_reset(); RespawnGuard.reset()' in lib)
check('finish tells the player first', 'if let note = RespawnGuard.finish(activeEntry) { error = note }   // respawn-guard\n        else if sawProcess, let next = steamRunRequest()' in lib)
check('a Steam starts choice is cleared, not files moved during the session', 'DockStartProgram.setChosen(appID, nil)' in dsp and 'moveItem' not in dsp[dsp.index('enum RespawnGuard'):])
cat = (root / 'build/tools/gen-config-catalog.py').read_text()
check('catalog lists the switch, on by default', '"env.MADEIRA_RESPAWN_GUARD": {' in cat and '"default": "1"' in cat[cat.index('"env.MADEIRA_RESPAWN_GUARD"'):cat.index('"env.MADEIRA_RESPAWN_GUARD"') + 300])

# compile the compare + counting with stubs
cmp_fn = block[block.index('static int ios_respawn_same_image('):block.index('static int ios_respawn_guard_stop(')]
stop_fn = block[block.index('static int ios_respawn_guard_stop('):]
prog = r"""
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>
typedef unsigned short WCHAR;
typedef struct { unsigned short Length, MaximumLength; WCHAR *Buffer; } UNICODE_STRING;
typedef struct { UNICODE_STRING ImagePathName; } RTL_USER_PROCESS_PARAMETERS;
typedef struct { RTL_USER_PROCESS_PARAMETERS *ProcessParameters; } PEB;
typedef struct { PEB *Peb; } TEB;
static TEB teb; static PEB peb; static RTL_USER_PROCESS_PARAMETERS pp;
static TEB *NtCurrentTeb(void) { return &teb; }
static double fake_now;
static double ios_child_now(void) { return fake_now; }
#define IOS_CHILD_PATH 256
#define ERR(...) printf(__VA_ARGS__)
static void ios_child_path_text( char *out, const UNICODE_STRING *image )
{ unsigned i, n = 0; for (i = 0; i < image->Length / 2 && n < IOS_CHILD_PATH - 1; i++) out[n++] = (char)image->Buffer[i]; out[n] = 0; }
#define IOS_RESPAWN_LIMIT  3
#define IOS_RESPAWN_WINDOW 60.0
static pthread_mutex_t ios_respawn_lock = PTHREAD_MUTEX_INITIALIZER;
static char ios_respawn_image[IOS_CHILD_PATH], ios_respawn_tripped[IOS_CHILD_PATH];
static double ios_respawn_at[IOS_RESPAWN_LIMIT];
static int ios_respawn_count, ios_respawn_logged;
""" + cmp_fn + stop_fn + r"""
static UNICODE_STRING us(const char *s, WCHAR *buf) { int n = strlen(s); for (int i = 0; i < n; i++) buf[i] = s[i]; UNICODE_STRING u = { n * 2, n * 2, buf }; return u; }
int main(void)
{
    WCHAR a[300], b[300]; int r[8];
    teb.Peb = &peb; peb.ProcessParameters = &pp;
    pp.ImagePathName = us("C:\\Games\\FNV\\FalloutNVLauncher.exe", a);
    UNICODE_STRING self = us("\\??\\c:\\games\\fnv\\falloutnvlauncher.exe", b);
    for (int i = 0; i < 5; i++) { fake_now = i; r[i] = ios_respawn_guard_stop(&self); }
    printf("seq %d%d%d%d%d\n", r[0], r[1], r[2], r[3], r[4]);
    WCHAR c[300]; UNICODE_STRING other = us("C:\\Games\\FNV\\FalloutNV.exe", c);
    printf("other %d\n", ios_respawn_guard_stop(&other));
    /* a new image starts its own count; spawns spaced over 60 s never stop */
    pp.ImagePathName = us("C:\\x\\a.exe", a); UNICODE_STRING s2 = us("C:\\x\\a.exe", b);
    int any = 0; for (int i = 0; i < 10; i++) { fake_now = 1000 + i * 31; any |= ios_respawn_guard_stop(&s2); }
    printf("spaced %d\n", any);
    setenv("MADEIRA_RESPAWN_GUARD", "0", 1);
    pp.ImagePathName = us("C:\\y\\b.exe", a); UNICODE_STRING s3 = us("C:\\y\\b.exe", b);
    any = 0; for (int i = 0; i < 10; i++) { fake_now = 5000 + i; any |= ios_respawn_guard_stop(&s3); }
    printf("off %d\n", any);
    return 0;
}
"""
with tempfile.TemporaryDirectory() as d:
    c = pathlib.Path(d) / 'g.c'; c.write_text(prog)
    cc = subprocess.run(['cc', '-std=gnu11', '-Wall', '-Werror', '-Wno-unused-function', '-o', str(pathlib.Path(d) / 'g'), str(c), '-lpthread'], capture_output=True, text=True)
    check('guard compiles on the host', cc.returncode == 0)
    if cc.returncode: print(cc.stderr[:1500])
    else:
        out = subprocess.run([str(pathlib.Path(d) / 'g')], capture_output=True, text=True).stdout
        check('3 self-starts pass, the 4th and 5th are refused, logged once', 'seq 00011' in out and out.count('[respawn-guard]') == 1)
        check('a different program never counts', 'other 0' in out)
        check('starts spaced over 60 s are never refused', 'spaced 0' in out)
        check('MADEIRA_RESPAWN_GUARD=0: nothing refused', 'off 0' in out)
sys.exit(0 if ok else 1)
