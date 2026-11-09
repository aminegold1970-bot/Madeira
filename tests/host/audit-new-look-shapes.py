#!/usr/bin/env python3
"""Shape and spacing audit for the new look (Cameron, Nov 9: "it seems sloppy").

Polished apps draw every corner, gap and text size from a few fixed values. This lists every
corner radius, padding/spacing and fixed font size in the new-look code, says which are off the
scale below, and checks that shapes drawn inside other shapes are concentric (inner radius =
outer radius - the gap between them, Apple's Liquid Glass rule).

Not a pass/fail test: it prints a report. `--strict` exits 1 when anything is off the scale.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

root = Path(__file__).resolve().parents[2]
app = root / 'app' / 'Madeira'

# The scale (points). Capsule (fully round) is always fine for pills, buttons and bars.
RADII = {10: 'small: chips, badges, icons', 16: 'covers, rows, small cards', 22: 'cards and grouped lists',
         28: 'big buttons and floating glass bars'}
SPACING = {2, 4, 6, 8, 12, 16, 20, 24, 28, 32, 40, 48}

# Where the new look lives: all of NewLook.swift and PadHighlight.swift, and the new-look parts of Library.swift.
def new_look_lines():
    for name in ['NewLook.swift', 'PadHighlight.swift']:
        for n, line in enumerate((app / name).read_text(encoding='utf-8').splitlines(), 1):
            yield name, n, line
    lines = (app / 'Library.swift').read_text(encoding='utf-8').splitlines()
    start = next(i for i, l in enumerate(lines) if l.startswith('// MARK: - New look (NewLook.swift)'))
    for n in range(start, len(lines)):
        yield 'Library.swift', n + 1, lines[n]

radius_re = re.compile(r'(?:cornerRadius:\s*|newLookGlass\(|newLookCard\()([^,)\n]+)')
pad_re = re.compile(r'\.padding\((?:\.[a-zA-Z]+,\s*)?(-?[0-9.]+)\)')
spacing_re = re.compile(r'spacing:\s*(-?[0-9.]+)')
font_re = re.compile(r'\.system\(size:\s*([0-9.]+)')

radii, pads, fonts = defaultdict(list), defaultdict(list), defaultdict(list)
for file, n, line in new_look_lines():
    code = line.split('//')[0]
    for m in radius_re.finditer(code):
        expr = m.group(1).strip()
        nums = re.findall(r'\b\d+(?:\.\d+)?\b', expr)
        if 'radius' in expr and not nums:
            continue  # a parameter passed through
        for v in nums or [expr]:
            radii[v].append(f'{file}:{n}')
    for m in pad_re.finditer(code):
        pads[m.group(1)].append(f'{file}:{n}')
    for m in spacing_re.finditer(code):
        pads[m.group(1)].append(f'{file}:{n}')
    for m in font_re.finditer(code):
        fonts[m.group(1)].append(f'{file}:{n}')

def num(v):
    try:
        return float(v)
    except ValueError:
        return None

off = 0
print('CORNER RADII (scale: ' + ', '.join(f'{k} {v}' for k, v in RADII.items()) + '; Capsule)')
for v, where in sorted(radii.items(), key=lambda kv: (num(kv[0]) is None, num(kv[0]) or 0)):
    ok = num(v) is not None and num(v) in RADII
    off += 0 if ok else len(where)
    print(f"  {'ok ' if ok else 'OFF'} {v:>6} x{len(where):<3} {', '.join(where[:6])}{' ...' if len(where) > 6 else ''}")

print('\nPADDING AND SPACING (scale: ' + ', '.join(str(s) for s in sorted(SPACING)) + ')')
for v, where in sorted(pads.items(), key=lambda kv: num(kv[0]) or 0):
    ok = abs(num(v) or 0) in SPACING or num(v) == 0
    off += 0 if ok else len(where)
    print(f"  {'ok ' if ok else 'OFF'} {v:>6} x{len(where):<3} {', '.join(where[:6])}{' ...' if len(where) > 6 else ''}")

print('\nFIXED FONT SIZES (better: text styles like .headline, which follow the user\'s text size)')
for v, where in sorted(fonts.items(), key=lambda kv: num(kv[0]) or 0):
    print(f"  {v:>6} x{len(where):<3} {', '.join(where[:6])}{' ...' if len(where) > 6 else ''}")

# Concentric: a glass bar of radius R with .padding(p) inside it should hold shapes of radius R - p.
print('\nCONCENTRIC CHECKS')
look = (app / 'NewLook.swift').read_text(encoding='utf-8')
bar = re.search(r'\.padding\((\d+)\)\s*\n\s*\.newLookGlass\(top \? (\d+) : (\d+)\)', look)
if bar:
    p, r_top, r_bottom = map(int, bar.groups())
    for name, r in [('top bar', r_top), ('bottom bar', r_bottom)]:
        print(f'  tab bar ({name}): radius {r}, inset {p} -> a selected tab inside should be radius {r - p}'
              ' (a Capsule of the tab\'s own height is only concentric when the tab is exactly the bar\'s height - 2 x inset)')
else:
    print('  tab bar: pattern not found (check by hand)')

print(f'\n{off} values off the scale.')
sys.exit(1 if off and '--strict' in sys.argv else 0)
