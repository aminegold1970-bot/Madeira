#!/usr/bin/env python3
"""Keep detachDebugger() idempotent when no debugger is attached.

Build 21's quit log showed Step 6 issuing jit26_detach()'s BRK #0xf00d after
the early detach (and in a TrollStore JIT run that never had a debugger
attached). With no debugger to service it, Wine's task exception handler
logged EXC_BREAKPOINT / [mach_exc] UNHANDLED before trap_handler skipped the
instruction. Only a P_TRACED debugger can service the protocol; detach must
still set MADEIRA_DETACHED in every path so in-process waiters wake up.
"""

from pathlib import Path


root = Path(__file__).resolve().parents[2]
app = root / "app/Madeira"
helper = (app / "StikJITHelper.swift").read_text()


def function(source, signature):
    start = source.index(signature)
    brace = source.index("{", start)
    depth = 1
    end = brace + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


def require(condition, label):
    if not condition:
        raise AssertionError(label)
    print(f"PASS: {label}")


detach = function(helper, "static func detachDebugger()")
guard_at = detach.index("guard isDebuggerAttached() else")
guard_body_end = detach.index("return", guard_at)
detach_brk = detach.index("jit26_detach()")
require(guard_at < guard_body_end < detach_brk,
        "detachDebugger checks P_TRACED (isDebuggerAttached) before issuing jit26_detach")
require(detach.count("jit26_detach()") == 1,
        "detachDebugger issues the jit26_detach BRK in exactly one place")
require(detach.index('setenv("MADEIRA_DETACHED", "1", 1)', guard_at) < guard_body_end,
        "the no-debugger branch still signals MADEIRA_DETACHED before returning")
require(detach.count('setenv("MADEIRA_DETACHED", "1", 1)') == 2,
        "both the attached and already-detached paths set MADEIRA_DETACHED")
probe_at = detach.index("madeira_pool_addr_probe")
require(probe_at > guard_body_end and probe_at < detach_brk,
        "the debugger-only pool-addr probe stays on the attached path, before jit26_detach")

swift_calls = []
for path in app.glob("*.swift"):
    text = path.read_text()
    if "jit26_detach(" in text:
        swift_calls.append((path.name, text.count("jit26_detach(")))
require(swift_calls == [("StikJITHelper.swift", 1)],
        "StikJITHelper.detachDebugger is the only Swift caller of jit26_detach")

print("check-jit-detach: PASS")
