#!/usr/bin/env python3
"""The library's store sidebar (app/Madeira/LibrarySidebar.swift and Library.swift), on the host.

Source checks: the file is in the app target; the switch MADEIRA_LIBRARY_SIDEBAR picks
the sidebar before the other layouts; the shelves are Ready to play, the stores, then
Other games last; names show only wide and sideways, otherwise the icon rail with ≡;
Windows desktop and Settings sit at the bottom; each store's page is that store's own
section, and the keys the sidebar unfolds are the keys those sections store their folds
under; Group by is hidden with the sidebar; the docs and the log line.
"""
from pathlib import Path
import re, sys

root = Path(__file__).resolve().parents[2]
app = root / 'app/Madeira'
failures = 0


def require(condition, label):
    global failures
    print(('PASS: ' if condition else 'FAIL: ') + label)
    if not condition:
        failures += 1


side = (app / 'LibrarySidebar.swift').read_text()
library = (app / 'Library.swift').read_text()
project = (root / 'app/Madeira.xcodeproj/project.pbxproj').read_text()
docs = (root / 'docs/LIBRARY.md').read_text()

require(project.count('A1000D51 /* LibrarySidebar.swift in Sources */') == 2 and
        project.count('A2000D51 /* LibrarySidebar.swift */') == 3, 'LibrarySidebar.swift is in the app target')
require('static var enabled: Bool { MadeiraConfig.flag("MADEIRA_LIBRARY_SIDEBAR") }' in side, 'the switch, on by default')
require(re.search(r'if sidebarShown \{ sidebarLibrary \}\s*else if LibraryGridArm\.zoomable', library) is not None
        and 'private var sidebarShown: Bool { LibrarySidebar.enabled && sidebarOn }' in library,
        'the sidebar (switch and Appearance setting) comes before the zoomable and original pages')
pages = (app / 'SettingsPages.swift').read_text()
for name, text in [('Appearance page', pages), ('long Settings page', library)]:
    require('@AppStorage(LibrarySidebar.settingKey) private var sidebarOn = true' in text
            and re.search(r'if LibrarySidebar\.enabled \{\s*Toggle\("Store sidebar", isOn: \$sidebarOn\)', text) is not None,
            f'{name}: the Store sidebar toggle, on by default, only while the switch allows it')
require('static let settingKey = "madeiraLibrarySidebar"' in side, 'the setting\'s key')

cases = re.search(r'enum LibraryShelf[^{]*\{\s*case ([^\n]+)', side)
require(cases is not None and [c.strip() for c in cases.group(1).split(',')] == ['ready', 'steam', 'epic', 'gog', 'itch', 'ea', 'other'],
        'shelves in order: Ready to play, Steam, Epic, GOG, itch.io, EA, Other games')
available = side[side.index('static var available'):side.index('static func current')]
require(available.index('[.ready]') < available.index('.steam') < available.index('.epic') < available.index('.gog')
        < available.index('.itch') < available.index('.ea') < available.index('shelves.append(.other)'),
        'Other games is always the last shelf')
require('size.width >= 900 && size.width > size.height' in side, 'names only wide and sideways; the icon rail otherwise')
require('accessibilityLabel("Show store names")' in side and 'drawer = true' in side, '≡ on the rail slides the full list out')
require('L("Windows desktop")' in side and 'L("Settings")' in side, 'Windows desktop and Settings at the bottom of the list')
require('settings: { switchTab(to: 1) }' in library, 'Settings in the sidebar opens the Settings tab')

page = library[library.index('private var sidebarLibrary'):library.index('/// The Desktop button at the top of the page')]
for section in ['SteamGamesSection(', 'EpicGamesSection(', 'GOGGamesSection(', 'ItchGamesSection(', 'EAGamesSection(', 'LibraryReadyGames(']:
    require(section in page, f'a page uses {section[:-1]}')
require('LibrarySheets(' in page, 'game pages and Add a game open from the sidebar page')

# The fold keys the sidebar resets are the ones the sections read.
unfold = side[side.index('func unfold()'):side.index('/// A shelf\'s square icon')]
keys = re.findall(r'forKey: "([^"]+)"', unfold)
sources = ''.join((app / f).read_text() for f in ['SteamGames.swift', 'GOGGames.swift', 'EpicGames.swift', 'ItchGames.swift', 'EAGames.swift', 'Library.swift'])
missing = [k for k in keys if f'@AppStorage("{k}")' not in sources]
require(len(keys) == 11 and not missing, 'the unfolded keys are the sections\' own' + (f' (missing: {missing})' if missing else ''))

require(re.search(r'if !sidebarShown \{\s*Picker\("Group by"', library) is not None, 'Group by is hidden with the sidebar')
require('[library-sidebar] shelf=' in side, 'the log line')
require('MADEIRA_LIBRARY_SIDEBAR' in docs and 'Appearance › **Store sidebar**' in docs and '**Ready to play**' in docs, 'docs/LIBRARY.md: the sidebar and its switch')

print('check-library-sidebar: ' + ('FAIL' if failures else 'PASS'))
sys.exit(1 if failures else 0)
