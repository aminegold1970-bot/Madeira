#!/usr/bin/env python3
"""The new look (Settings › Appearance › New look, NewLook.swift + PadHighlight.swift), on the host.

Cameron, Nov 9: the approved mock-up (Apple + Build Monitor blend) built into the app behind one
switch. Stage 1: the tab bar, the Library (every installed game, last played first), the game
page (Play is the only filled button, Uninstall at the bottom), the starting screen with the
Madeira island and step tiles, and one controller highlight for all of it. Wave 8's store
sidebar is gone; its blue ring (MenuPad) only runs with New look off.

Source checks only (no Swift compiler here); the PC's typecheck and the build compile it.
"""
from pathlib import Path
import json, re, struct, sys

root = Path(__file__).resolve().parents[2]
app = root / 'app/Madeira'
failures = 0


def check(condition, label):
    global failures
    print(('PASS: ' if condition else 'FAIL: ') + label)
    if not condition:
        failures += 1


look = (app / 'NewLook.swift').read_text(encoding='utf-8')
pad = (app / 'PadHighlight.swift').read_text(encoding='utf-8')
library = (app / 'Library.swift').read_text(encoding='utf-8')
menupad = (app / 'MenuPad.swift').read_text(encoding='utf-8')
pages = (app / 'SettingsPages.swift').read_text(encoding='utf-8')
project = (root / 'app/Madeira.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
catalog = json.loads((app / 'Localizable.xcstrings').read_text(encoding='utf-8'))['strings']

# 1. In the app.
for ident, name in [('A1F00A01', 'NewLook.swift'), ('A1F00A02', 'PadHighlight.swift')]:
    check(project.count(f'{ident} /* {name} in Sources */') == 2 and project.count(f'A2{ident[2:]} /* {name} */') == 3,
          f'{name} is in the app target')
check(project.count('B1F00A03 /* MadeiraIsland.png in Resources */') == 2 and project.count('B2F00A03 /* MadeiraIsland.png */') == 3,
      'the island picture is copied into the app')
png = (app / 'MadeiraIsland.png').read_bytes()
check(png[:8] == b'\x89PNG\r\n\x1a\n' and struct.unpack('>II', png[16:24]) == (2000, 1000) and png[25] == 6,
      'the island is the 2000x1000 cut-out with transparency (Cameron: "that\'s perfect")')
check('Bundle.main.url(forResource: "MadeiraIsland", withExtension: "png")' in look, 'the background loads it by that name')
check('LibrarySidebar' not in project and not (app / 'LibrarySidebar.swift').exists(), "Wave 8's store sidebar is gone")
check('struct SettingsSplit' not in pages and 'SettingsSplit(' not in library, "and its iPad Settings split")

# 2. The switch.
check('static var allowed: Bool { MadeiraConfig.flag("MADEIRA_NEW_LOOK") }' in look, 'env.MADEIRA_NEW_LOOK = 0 takes it away')
check('UserDefaults.standard.object(forKey: key) as? Bool ?? true' in look, 'on by default')
toggle = re.compile(r'if NewLook\.allowed \{\s*Toggle\("New look", isOn: \$newLookOn\)\s*\}')
check(len(toggle.findall(library)) == 1 and len(toggle.findall(pages)) == 1,
      'Settings › Appearance › New look, on the long page and the Appearance page')
check('if newLook {\n            newLookBody\n        } else {' in library, 'off, the library is the earlier page with store tabs')
check('static var enabled: Bool { !NewLook.enabled && MadeiraConfig.flag("MADEIRA_MENU_CONTROLLER") }' in menupad,
      'the old blue ring only with New look off')
check('static var enabled: Bool { NewLook.enabled && MadeiraConfig.flag("MADEIRA_NEW_LOOK_PAD") }' in pad,
      'the new highlight only with New look on; env.MADEIRA_NEW_LOOK_PAD = 0 turns it off alone')

# 3. The controller (Cameron's map).
controller = library[library.index('final class LibraryController'):library.index('enum FrontendChoice')]
check('(0x4000, "play")' in controller, 'X is sent as play')
handle = pad[pad.index('    func handle(_ command: String) {'):pad.index('    // MARK: Touch')]
check('case "accept":' in handle and 'action.send((focus, .press))' in handle, 'A selects')
check('case "back":\n            top.back?()' in handle, 'B: back, cancel or stop, whatever the layer says')
check('case "play":' in handle and 'item.play { action.send((focus, .play)) }' in handle and 'else { top.play?() }' in handle,
      'X: play or install the highlighted game, or the page\'s game')
check('case "add", "search":\n            if layers.count == 1 { search?() }' in handle, 'Y: search (from a tab)')
check('case "previous", "next":\n            if layers.count == 1 { tabs?(command == "next" ? 1 : -1) }' in handle, 'LB/RB: tabs')
check('case "pageUp", "pageDown":' in handle and 'jump(down: command == "pageDown")' in handle, 'LT/RT: a page up or down')
check('case "menu":' in handle and 'item.menu { show(); action.send((focus, .menu)) }' in handle, 'Menu: the game\'s options')
check('if moves.contains(command), show() { return }' in handle, 'the first press only shows the highlight')
check('!model.menu else { return }' in handle and 'model.current == nil || model.startingScreen' in handle,
      'in a session only the starting screen is Madeira\'s, never under the Session menu')
check('window.addGestureRecognizer(PadTouchWatch { PadHighlight.shared.hide() })' in pad, 'touch hides the highlight')
check('GamepadEventClaim.install(on: window)' in pad, "iOS's own focus never gets the pad")
pop = pad[pad.index('    func pop(_ name: String) {'):pad.index('    /// A tab became the root page')]
check('layers.remove(at: i)' in pop and 'guard wasTop else { return }' in pop and 'returnTo' in pop,
      'Back restores the highlight; closing a layer under another leaves the top one alone')

# 4. Sheets trap focus and start on the safe choice.
check('.padLayer("options", start: "op-cancel"' in library or '.padLayer("options", start: "op-cancel"' in look,
      'the cover menu starts on Cancel')
check('.padLayer("sheet", back: { dismiss() }, accept: accept)' in menupad, 'store sheets: B closes, A installs or opens')
check('if command == "accept", let accept = top.accept, !items.values.contains(where: { $0.layer == top.name })' in handle,
      'A on a sheet with nothing to highlight runs its own action')
check('.padLayer("get-help", back: nil)' in (app / 'GetHelpView.swift').read_text(encoding='utf-8'), 'Get Help keeps its own A and B')
check(".filter { $0.value.layer == layer" in pad and "items[$0]?.layer == top.name" in pad, 'the highlight never leaves the top layer')

# 5. The Library and the game page.
check('LibraryReadyGame.all(search: "")' in look and 'static func all(search: String) -> [LibraryReadyGame]' in look,
      'the Library lists every installed game, last played first')
check('struct NewLookTabBar' in look and 'case library, stores, downloads, settings, search' in look,
      'tabs: Library, Stores, Downloads, Settings and Search')
check('.fullScreenCover(item: NewLook.enabled ? $selected : .constant(nil))' in library, 'the game page fills the screen')
detail = library[library.index('extension LibraryDetail {'):library.index('// MARK: - New look: the starting screen')]
check(detail.count('NewLookColor.button') == 1 and 'filled: true' not in detail and '"gp-play"' in detail,
      'Play is the only filled button on the game page')
helpers = detail[detail.index('@ViewBuilder private var lookHelp'):]
check(helpers.index('"gp-help"') < helpers.index('"gp-uninstall"'), 'Uninstall at the bottom')
check('.padLayer("game", start: "gp-play"' in library, 'the game page starts on Play')

# 6. The starting screen.
start = library[library.index('// MARK: - New look: the starting screen'):]
check('if NewLook.enabled { NewLookBackground(startScreen: true) }' in library, 'the island behind it')
check('if NewLook.enabled { newLookLaunch(entry, geometry: geo) } else { launchView(entry, geometry: geo) }' in library,
      'the old screen stays with New look off')
for step in ['L("Get ready")', 'L("First-time setup")', 'L("Start Steam")', 'L("Open %@")']:
    check(step in start, f'step tile {step}')
check('fields["launch-client-error"] == "0"' in start, "Steam's step is done once the Dock says the launch was accepted")
check('"ln-stop"' in start and '"ln-help"' in start and 'GetHelpCenter.shared.openOnStartScreen(entry, error: dockStart.failure)' in start,
      'Stop, and Get Help first once the Dock stopped')
check('model.closeForPoolRestart()' in start and 'JITPoolAuto.startHeadline' in start, '"Not enough memory" with Close Madeira (jit-pool-notice-now)')
check('pad.move(toAny:' in start and 'B never stops by itself' in start, 'B moves to Stop; only A on Stop stops')
check('.onChange(of: model.startingScreen) { _, starting in' in library
      and 'LibraryController.shared.configure(enabled: model.enabled, ownsInput: starting)' in library,
      'the starting screen takes the controller until the game shows')
check("ownsInput: open || (NewLook.enabled && model.startingScreen)" in library, 'closing the Session menu on it keeps it')

# 7. Words in all six languages.
langs = ['de', 'es', 'ko', 'pt-BR', 'ru', 'zh-Hans']
words = ['New look', 'Library', 'Stores', 'Downloads', 'Settings', 'Search', 'Stop', 'Get ready', 'First-time setup',
         'Start Steam', 'Starting %@', 'Open %@', 'Waiting for its window…', 'While playing', 'Uninstall %@', 'Go to Stores']
missing = [w for w in words if not all(catalog.get(w, {}).get('localizations', {}).get(l, {}).get('stringUnit', {}).get('value') for l in langs)]
check(not missing, 'the new look\'s words are translated' + (f' (missing: {missing})' if missing else ''))

# 8. Markers.
check('[pad-highlight] on' in pad and '[pad-highlight] layer \\(name) opened' in pad, 'log lines (markers)')

print('check-new-look: ' + ('FAIL' if failures else 'PASS'))
sys.exit(1 if failures else 0)
