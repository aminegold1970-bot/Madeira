// SPDX-License-Identifier: GPL-3.0-or-later
// Madeira Converter Exception: see LICENSE-EXCEPTION.md

import SwiftUI
import UIKit

// The new look (Settings › Appearance › New look, on by default): Apple's structure (a tab
// bar, large titles, grouped rows) with the Madeira island behind it, and one controller
// highlight on every screen (PadHighlight.swift).
//
// Tabs: Library (every installed game, last played first), Stores, Downloads (a % badge
// while something downloads), Settings, and Search. On an iPhone held upright the tab bar
// floats at the bottom; sideways and on iPad it sits at the top.
// Off (the switch, or env.MADEIRA_NEW_LOOK = 0): the library as it was before.

enum NewLook {
    static let key = "madeiraNewLook"
    /// madeira.cfg env.MADEIRA_NEW_LOOK = 0 keeps the old look whatever the switch says.
    static var allowed: Bool { MadeiraConfig.flag("MADEIRA_NEW_LOOK") }
    static var enabled: Bool { allowed && (UserDefaults.standard.object(forKey: key) as? Bool ?? true) }
    /// A game whose page opens to start it at once (X on a cover): LibraryDetail reads and clears it.
    @MainActor static var autoPlay: UUID?
}

// MARK: - Colors

enum NewLookColor {
    private static func pair(_ dark: UInt32, _ light: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            let v = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
    /// The filled button (Play): white text passes 4.5:1 on both.
    static let button = pair(0x0A6CFF, 0x0060DF)
    static let link = pair(0x5AA9FF, 0x0058C0)
    static let green = pair(0x30D158, 0x15622A)
    static let orange = pair(0xFF9F0A, 0xA84300)
    static let red = pair(0xFF6961, 0xC4001A)
    static let page = pair(0x000000, 0xF2F2F7)
    static func ring(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.353, green: 0.663, blue: 1) : Color(red: 0, green: 0.345, blue: 0.753)
    }
}

/// A card or group of rows: a blurred material with a hairline edge.
struct NewLookCard: ViewModifier {
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
    }
}

/// The floating navigation (tab bar, search, back): a thicker glass with a soft shadow.
struct NewLookGlass: ViewModifier {
    var radius: CGFloat
    func body(content: Content) -> some View {
        content
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
    }
}

extension View {
    func newLookCard(_ radius: CGFloat = 22) -> some View { modifier(NewLookCard(radius: radius)) }
    func newLookGlass(_ radius: CGFloat) -> some View { modifier(NewLookGlass(radius: radius)) }
}

// MARK: - Background

/// The Madeira island (the banner art from the Madeira repository, text taken out), faded at
/// its cut edges and dimmed so text on it stays readable. Behind every new-look page.
struct NewLookBackground: View {
    @Environment(\.colorScheme) private var scheme
    /// `startScreen`: the starting screen, always dark.
    var startScreen = false
    static let image: UIImage? = Bundle.main.url(forResource: "MadeiraIsland", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let upright = h > w
            // Where the island sits: over the title on an upright phone, top right otherwise.
            let scale: CGFloat = upright && w < 600 ? 1.05 : max(1.3, w / 860)
            let size = CGSize(width: 600 * scale, height: 300 * scale)
            let origin = upright && w < 600 ? CGPoint(x: -150, y: 58) : CGPoint(x: w * (upright ? 0.22 : 0.38), y: -140)
            let dark = scheme == .dark || startScreen
            ZStack(alignment: .topLeading) {
                (startScreen ? Color.black : NewLookColor.page)
                if let image = Self.image {
                    Image(uiImage: image).resizable().interpolation(.high)
                        .frame(width: size.width, height: size.height)
                        // Dimmed inside the island's own shape only.
                        .overlay {
                            (dark ? Color.black.opacity(0.68) : Color(uiColor: .systemGroupedBackground).opacity(0.6))
                                .mask(Image(uiImage: image).resizable())
                        }
                        // The cut-off edges fade out: the left, the top and the bottom.
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.3)],
                                             startPoint: .leading, endPoint: .trailing))
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                                     .init(color: .black, location: 0.62), .init(color: .clear, location: 0.96)],
                                             startPoint: .top, endPoint: .bottom))
                        .opacity(dark ? 1 : 0.75)
                        .rotationEffect(.degrees(upright && w < 600 ? -8 : -5))
                        .shadow(color: .black.opacity(dark ? 0.5 : 0.15), radius: 18, y: 18)
                        .offset(x: origin.x, y: origin.y)
                }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Tabs

enum NewLookTab: Int, CaseIterable {
    case library, stores, downloads, settings, search
    var title: String {
        switch self {
        case .library: return L("Library")
        case .stores: return L("Stores")
        case .downloads: return L("Downloads")
        case .settings: return L("Settings")
        case .search: return L("Search")
        }
    }
    var symbol: String {
        switch self {
        case .library: return "square.grid.2x2"
        case .stores: return "bag"
        case .downloads: return "arrow.down.circle"
        case .settings: return "gearshape"
        case .search: return "magnifyingglass"
        }
    }
    /// LB and RB go round the four tabs (Search is Y).
    func step(_ by: Int) -> NewLookTab {
        let ring: [NewLookTab] = [.library, .stores, .downloads, .settings]
        let index = ring.firstIndex(of: self) ?? 0
        return ring[(index + by + ring.count) % ring.count]
    }
}

/// The tab bar: four tabs in one glass capsule and Search in its own circle. `top`: sideways
/// and on iPad, at the top of the screen.
struct NewLookTabBar: View {
    @Binding var tab: NewLookTab
    let top: Bool
    /// Tapping the tab that is open: back to its first page.
    var reselect: (NewLookTab) -> Void = { _ in }
    @ObservedObject private var downloads = NewLookDownloads.shared
    @ObservedObject private var pad = PadHighlight.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 2) {
                if pad.shown && top { shoulder("LB") }
                ForEach([NewLookTab.library, .stores, .downloads, .settings], id: \.self) { item in
                    tabButton(item)
                }
                if pad.shown && top { shoulder("RB") }
            }
            .padding(5)
            .newLookGlass(top ? 30 : 34)
            Button { pick(.search) } label: {
                Image(systemName: NewLookTab.search.symbol).font(.system(size: 21, weight: .semibold))
                    .frame(width: top ? 56 : 66, height: top ? 56 : 66)
                    .foregroundStyle(tab == .search ? NewLookColor.link : Color.primary)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .newLookGlass(top ? 28 : 33)
            .accessibilityLabel(NewLookTab.search.title)
            .accessibilityAddTraits(tab == .search ? .isSelected : [])
            .padItem("tab-search", cornerRadius: 28) { pick(.search) }
        }
    }
    private func pick(_ item: NewLookTab) {
        if item == tab { reselect(item) } else { tab = item }
    }
    private func shoulder(_ name: String) -> some View {
        Text(verbatim: name).font(.system(size: 11, weight: .heavy))
            .padding(.horizontal, 5).frame(minWidth: 30, minHeight: 22)
            .background(Color.primary, in: RoundedRectangle(cornerRadius: 7))
            .foregroundStyle(Color(uiColor: .systemBackground))
            .accessibilityHidden(true)
    }
    private func tabButton(_ item: NewLookTab) -> some View {
        let on = tab == item
        let label = Group {
            if top {
                HStack(spacing: 8) {
                    Image(systemName: item.symbol).font(.system(size: 17, weight: .semibold))
                    Text(item.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 46)
            } else {
                VStack(spacing: 2) {
                    Image(systemName: item.symbol).font(.system(size: 21, weight: .semibold))
                    Text(item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 56)
            }
        }
        return Button { pick(item) } label: {
            label
                .foregroundStyle(on ? NewLookColor.link : Color.primary)
                .background(on ? NewLookColor.link.opacity(0.18) : .clear, in: Capsule())
                .overlay(alignment: top ? .topTrailing : .top) {
                    if item == .downloads, let badge = downloads.badge {
                        Text(verbatim: badge).font(.system(size: 11, weight: .bold)).monospacedDigit()
                            .padding(.horizontal, 5).frame(minWidth: 20, minHeight: 18)
                            .background(NewLookColor.button, in: Capsule()).foregroundStyle(.white)
                            .offset(x: top ? 2 : 18, y: top ? -6 : 2)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(item == .downloads ? (downloads.badge ?? "") : "")
        .accessibilityAddTraits(on ? .isSelected : [])
        .padItem("tab-\(item.rawValue)", cornerRadius: 28) { pick(item) }
    }
}

/// The buttons the controller has here, under the screen while the highlight shows.
struct NewLookHints: View {
    let items: [(String, String)]
    var body: some View {
        HStack(spacing: 6) {
            ForEach(items.indices, id: \.self) { index in
                let (button, word) = items[index]
                HStack(spacing: 5) {
                    Text(verbatim: button).font(.system(size: 11, weight: .heavy))
                        .padding(.horizontal, 5).frame(minWidth: 22, minHeight: 22)
                        .background(Color.primary, in: Capsule())
                        .foregroundStyle(Color(uiColor: .systemBackground))
                    Text(word).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .newLookGlass(20)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

// MARK: - Downloads

/// Every store's downloads in one list, and the Downloads tab's % badge.
@MainActor final class NewLookDownloads: ObservableObject {
    static let shared = NewLookDownloads()
    struct Row: Identifiable {
        let id: String
        let title: String
        let store: String
        let fraction: Double
        let done: UInt64
        let total: UInt64
        /// "Downloading", "Waiting", "Paused" or why it failed.
        let state: String
        let failed: Bool
        let active: Bool
    }
    @Published private(set) var rows: [Row] = []
    /// "43%" while something downloads, nil otherwise.
    @Published private(set) var badge: String?
    private var timer: Timer?

    private init() {
        refresh()
        let timer = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { NewLookDownloads.shared.refresh() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private static func words(_ queued: Bool, _ paused: Bool, _ failure: String?) -> (String, Bool, Bool) {
        if let failure { return (failure, true, false) }
        if paused { return (L("Paused"), false, false) }
        if queued { return (L("Waiting"), false, false) }
        return (L("Downloading"), false, true)
    }

    func refresh() {
        var list: [Row] = []
        let steam = SteamOwnedLibrary.shared
        for (id, d) in steam.downloads {
            var failure: String?; if case .failed(let m) = d.state { failure = m }
            let w = Self.words(d.state == .queued, d.state == .paused, failure)
            list.append(Row(id: "steam:\(id)", title: steam.game(id)?.name ?? "Steam \(id)", store: "Steam",
                            fraction: d.progress.fraction, done: d.progress.doneBytes, total: d.progress.totalBytes,
                            state: w.0, failed: w.1, active: w.2))
        }
        let epic = EpicLibrary.shared
        for (app, d) in epic.downloads {
            var failure: String?; if case .failed(let m) = d.state { failure = m }
            let w = Self.words(d.state == .queued, d.state == .paused, failure)
            list.append(Row(id: "epic:" + app, title: epic.owned.first { $0.appName == app }?.title ?? app, store: "Epic Games",
                            fraction: d.progress.fraction, done: d.progress.doneBytes, total: d.progress.totalBytes,
                            state: w.0, failed: w.1, active: w.2))
        }
        let gog = GOGLibrary.shared
        for (id, d) in gog.downloads {
            var failure: String?; if case .failed(let m) = d.state { failure = m }
            let w = Self.words(d.state == .queued, d.state == .paused, failure)
            list.append(Row(id: "gog:" + id, title: gog.owned.first { $0.id == id }?.title ?? id, store: "GOG",
                            fraction: d.progress.fraction, done: d.progress.doneBytes, total: d.progress.totalBytes,
                            state: w.0, failed: w.1, active: w.2))
        }
        let itch = ItchLibrary.shared
        for (id, d) in itch.downloads {
            var failure: String?; if case .failed(let m) = d.state { failure = m }
            let w = Self.words(d.state == .queued, d.state == .paused, failure)
            let title = (itch.owned.first(where: { $0.id == id }) ?? itch.added.first(where: { $0.id == id }))?.title ?? "itch.io \(id)"
            list.append(Row(id: "itch:\(id)", title: title, store: "itch.io",
                            fraction: d.progress.fraction, done: d.progress.doneBytes, total: d.progress.totalBytes,
                            state: w.0, failed: w.1, active: w.2))
        }
        let ea = EALibrary.shared
        for (id, d) in ea.downloads {
            var failure: String?; if case .failed(let m) = d.state { failure = m }
            let w = Self.words(d.state == .queued, d.state == .paused, failure)
            list.append(Row(id: "ea:" + id, title: ea.owned.first { $0.id == id }?.title ?? id, store: "EA app",
                            fraction: d.progress.fraction, done: d.progress.doneBytes, total: d.progress.totalBytes,
                            state: w.0, failed: w.1, active: w.2))
        }
        list.sort { a, b in
            if a.active != b.active { return a.active }
            return a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
        // The badge: every running or waiting download's bytes together.
        let counted = list.filter { !$0.failed && $0.total > 0 }
        let total = counted.reduce(UInt64(0)) { $0 + $1.total }
        let done = counted.reduce(UInt64(0)) { $0 + min($1.done, $1.total) }
        let badge: String? = list.contains(where: { $0.active }) && total > 0
            ? "\(min(99, Int(Double(done) / Double(total) * 100)))%"
            : (list.contains(where: { $0.failed }) ? "!" : nil)
        let ids = list.map(\.id) + list.map(\.state)
        if ids != rows.map(\.id) + rows.map(\.state) || list.map(\.done) != rows.map(\.done) { rows = list }
        if badge != self.badge { self.badge = badge }
    }
}

/// The Downloads tab: what is downloading, waiting, paused or failed, with its progress.
/// (Pause, resume and remove stay on each store's own game sheet until the Stores redesign.)
struct NewLookDownloadsPage: View {
    @ObservedObject private var downloads = NewLookDownloads.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            NewLookTitle(title: L("Downloads"), note: downloads.rows.isEmpty ? "" : String(format: L("%@ in the list"), String(downloads.rows.count)))
            if downloads.rows.isEmpty {
                Text("Nothing is downloading. Games you install from a store show up here.")
                    .font(.body).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).newLookCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(downloads.rows.enumerated()), id: \.element.id) { index, row in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(row.title).font(.headline).lineLimit(2)
                                Spacer(minLength: 8)
                                Text(row.total > 0 && !row.failed ? "\(Int(row.fraction * 100))%" : "")
                                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                            }
                            Text(row.store + " · " + row.state).font(.subheadline)
                                .foregroundStyle(row.failed ? NewLookColor.red : Color.secondary).lineLimit(3)
                            if !row.failed { ProgressView(value: row.fraction).tint(NewLookColor.link) }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .bottom) {
                            if index < downloads.rows.count - 1 { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5).padding(.leading, 16) }
                        }
                        .accessibilityElement(children: .combine)
                        .padItem("dl-\(row.id)", cornerRadius: 16) {}
                    }
                }
                .newLookCard()
            }
        }
    }
}

// MARK: - Library

/// A page's large title and the line under it.
struct NewLookTitle<Trailing: View>: View {
    let title: String
    var note: String = ""
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 12) {
                Text(title).font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                trailing()
            }
            if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}
extension NewLookTitle where Trailing == EmptyView {
    init(title: String, note: String = "") { self.init(title: title, note: note) { EmptyView() } }
}

/// "Ready · 212 GB free" (green) when JIT is on; "JIT is off" (orange) opens Enable JIT.
struct NewLookStatusPill: View {
    let enableJIT: () -> Void
    @ObservedObject private var jit = LibraryJITState.shared
    @State private var free: Int64?
    var body: some View {
        let on = jit.enabled
        let text = on ? (free.map { L("Ready") + " · " + String(format: L("%@ free"), ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) } ?? L("Ready"))
                      : L("JIT is off")
        Button { if !on { enableJIT() } } label: {
            HStack(spacing: 8) {
                Circle().fill(on ? NewLookColor.green : NewLookColor.orange).frame(width: 9, height: 9)
                Text(text).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 14).frame(minHeight: 36)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .disabled(on)
        .accessibilityHint(on ? "" : L("Enable JIT"))
        .padItem("status", cornerRadius: 18) { if !on { enableJIT() } }
        .task {
            free = (try? LibraryModel.documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
                .volumeAvailableCapacityForImportantUsage
        }
    }
}

/// The Library tab: every installed game from every store and the games you added, last
/// played first, with a chip per store.
struct NewLookLibraryPage: View {
    let width: CGFloat
    let enableJIT: () -> Void
    let open: (LibraryEntry) -> Void
    let play: (LibraryEntry) -> Void
    let options: (LibraryEntry) -> Void
    let add: () -> Void
    let stores: () -> Void
    @ObservedObject private var library = LibraryModel.shared
    @ObservedObject private var steamGames = SteamGamesModel.shared
    @ObservedObject private var steam = SteamOwnedLibrary.shared
    @ObservedObject private var gog = GOGLibrary.shared
    @ObservedObject private var epic = EpicLibrary.shared
    @ObservedObject private var itch = ItchLibrary.shared
    @ObservedObject private var ea = EALibrary.shared
    @AppStorage("madeiraNewLookStore") private var store = ""

    var body: some View {
        let all = LibraryReadyGame.all(search: "")
        let storeNames = all.reduce(into: [String]()) { if !$0.contains($1.store) { $0.append($1.store) } }
            .sorted { a, b in a == L("Other games") ? false : b == L("Other games") ? true : a < b }
        let picked = storeNames.contains(store) ? store : ""
        let games = picked.isEmpty ? all : all.filter { $0.store == picked }
        VStack(alignment: .leading, spacing: 16) {
            NewLookTitle(title: L("Library"), note: all.isEmpty ? "" : (games.count == 1 ? L("1 game · last played first") : String(format: L("%@ games · last played first"), String(games.count)))) {
                NewLookStatusPill(enableJIT: enableJIT)
            }
            if all.isEmpty {
                VStack(spacing: 14) {
                    Text("Nothing installed yet").font(.title2.bold())
                    Text("Sign in to a store and install a game, or add a game you copied in.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 340)
                    Button(action: stores) {
                        Text("Go to Stores").font(.headline).frame(maxWidth: 320, minHeight: 50)
                            .background(NewLookColor.button, in: Capsule()).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .padItem("first-stores", cornerRadius: 25, press: stores)
                    addButton
                }
                .frame(maxWidth: .infinity).padding(.vertical, 28)
            } else {
                if storeNames.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            chip("", L("All"), on: picked.isEmpty)
                            ForEach(storeNames, id: \.self) { name in chip(name, name, on: picked == name) }
                        }
                        .padding(.vertical, 6).padding(.horizontal, 2)
                    }
                }
                grid(games)
                addButton.padding(.top, 8)
            }
        }
    }

    private func chip(_ value: String, _ title: String, on: Bool) -> some View {
        Button { store = value } label: {
            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .foregroundStyle(on ? Color(uiColor: .systemBackground) : Color.primary)
                .background {
                    if on { Capsule().fill(Color.primary) } else { Capsule().fill(.regularMaterial) }
                }
                .overlay(Capsule().strokeBorder(Color.primary.opacity(on ? 0 : 0.14), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .padItem("chip-\(value.isEmpty ? "all" : value)", cornerRadius: 22) { store = value }
    }

    private var addButton: some View {
        Button(action: add) {
            Label("Add a game", systemImage: "plus").font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).frame(minHeight: 44)
                .foregroundStyle(NewLookColor.link)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .padItem("add-game", cornerRadius: 22, press: add)
    }

    private func grid(_ games: [LibraryReadyGame]) -> some View {
        let minimum: CGFloat = width < 600 ? 104 : 132
        let spacing: CGFloat = 12
        let columns = max(2, Int((width + spacing) / (minimum + spacing)))
        let ids = games.map { "g-" + $0.id }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns),
                         alignment: .leading, spacing: 18) {
            ForEach(games) { game in
                Button { open(game.entry) } label: { NewLookCover(game: game) }
                    .buttonStyle(LibraryCardButtonStyle())
                    .contextMenu {
                        Button { play(game.entry) } label: { Label("Play", systemImage: "play.fill") }
                        Button { open(game.entry) } label: { Label("Game page", systemImage: "info.circle") }
                    }
                    .padItem("g-" + game.id, cornerRadius: 16, grid: "library",
                             play: { play(game.entry) }, menu: { options(game.entry) }) { open(game.entry) }
            }
        }
        .onAppear { PadHighlight.shared.setGrid("library", ids: ids, columns: columns) }
        .onChange(of: ids) { _, new in PadHighlight.shared.setGrid("library", ids: new, columns: columns) }
        .onChange(of: columns) { _, new in PadHighlight.shared.setGrid("library", ids: ids, columns: new) }
        .onDisappear { PadHighlight.shared.removeGrid("library") }
    }
}

/// A cover, the game's name, and its store and when it was played.
struct NewLookCover: View {
    let game: LibraryReadyGame
    @Environment(\.libraryCardPressed) private var pressed
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LibraryArtwork(entry: game.entry).aspectRatio(2.0 / 3.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.3), radius: 9, y: 6)
                .scaleEffect(pressed ? 0.95 : 1)
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: pressed)
            Text(game.entry.title).font(.subheadline.weight(.semibold)).lineLimit(2).foregroundStyle(.primary)
            Text(game.note).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(L("Opens the game's page"))
    }
}

/// Menu on a cover: Play, the game's page, or Cancel (the safe choice, highlighted first).
struct NewLookOptionsSheet: View {
    let entry: LibraryEntry
    let play: () -> Void
    let open: () -> Void
    let close: () -> Void
    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45).ignoresSafeArea().onTapGesture(perform: close)
                .accessibilityLabel(L("Cancel")).accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 12) {
                Text(entry.title).font(.title2.bold()).lineLimit(2)
                NewLookSheetButton(id: "op-play", title: L("Play"), symbol: "play.fill", filled: true, action: play)
                NewLookSheetButton(id: "op-page", title: L("Game page"), symbol: "info.circle", action: open)
                NewLookSheetButton(id: "op-cancel", title: L("Cancel"), symbol: nil, action: close)
            }
            .padding(20)
            .frame(maxWidth: 520)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .padding(12)
        }
        .padLayer("options", start: "op-cancel", back: close)
        .accessibilityAddTraits(.isModal)
    }
}

/// A full-width sheet button: filled (blue) for the main choice, soft otherwise.
struct NewLookSheetButton: View {
    let id: String
    let title: String
    var symbol: String?
    var filled = false
    var destructive = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title).fontWeight(.semibold)
            }
            .font(.body)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(filled || destructive ? Color.white : NewLookColor.link)
            .background {
                if filled { Capsule().fill(NewLookColor.button) }
                else if destructive { Capsule().fill(NewLookColor.red) }
                else { Capsule().fill(Color.primary.opacity(0.08)) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padItem(id, cornerRadius: 25, press: action)
    }
}

// MARK: - Search

/// The Search tab: your installed games by name. (Searching the stores and Settings comes
/// with their redesign.)
struct NewLookSearchPage: View {
    @Binding var text: String
    let open: (LibraryEntry) -> Void
    @FocusState private var field: Bool
    @ObservedObject private var library = LibraryModel.shared
    var body: some View {
        let query = text.trimmingCharacters(in: .whitespaces)
        let games = query.isEmpty ? [] : LibraryReadyGame.all(search: query)
        VStack(alignment: .leading, spacing: 16) {
            NewLookTitle(title: L("Search"))
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(L("Search your games"), text: $text)
                    .focused($field).submitLabel(.search)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                if !text.isEmpty {
                    Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .buttonStyle(.plain).accessibilityLabel(L("Clear"))
                }
            }
            .padding(.horizontal, 16).frame(minHeight: 50)
            .newLookCard(25)
            .padItem("search-field", cornerRadius: 25) { field = true }
            if !query.isEmpty {
                if games.isEmpty {
                    Text("No installed games match.").foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                            Button { open(game.entry) } label: {
                                HStack(spacing: 12) {
                                    LibraryArtwork(entry: game.entry).frame(width: 46, height: 69)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(game.entry.title).font(.headline).lineLimit(2).foregroundStyle(.primary)
                                        Text(game.note).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 16).padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .overlay(alignment: .bottom) {
                                if index < games.count - 1 { Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5).padding(.leading, 74) }
                            }
                            .padItem("sr-" + game.id, cornerRadius: 16) { open(game.entry) }
                        }
                    }
                    .newLookCard()
                }
            }
        }
        .onAppear { if text.isEmpty, !PadHighlight.shared.shown { field = true } }
    }
}

// MARK: - Game page parts

/// A group of rows on the game page, with its heading.
struct NewLookSection<Content: View>: View {
    let title: String?
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.title3.bold()).padding(.horizontal, 4).accessibilityAddTraits(.isHeader) }
            VStack(spacing: 0) { content() }.newLookCard()
        }
    }
}

/// A colored rounded-square icon, as in Settings.
struct NewLookBadge: View {
    let symbol: String
    let color: Color
    var body: some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Installed games

/// Every installed game of every store and the games you added, most recently played first.
struct LibraryReadyGame: Identifiable {
    let id: String
    let entry: LibraryEntry
    let store: String

    /// "Steam · Played yesterday", "Epic Games · Not played yet".
    var note: String {
        guard let played = entry.lastPlayed else { return store + " · " + L("Not played yet") }
        let calendar = Calendar.current
        if calendar.isDateInToday(played) { return store + " · " + L("Played today") }
        if calendar.isDateInYesterday(played) { return store + " · " + L("Played yesterday") }
        return store + " · " + played.formatted(.dateTime.month(.abbreviated).day())
    }

    /// The games you added (Other games): listed in the library and from no store.
    @MainActor static func added() -> [LibraryEntry] {
        LibraryModel.shared.entries.filter { entry in
            entry.desktop != true && entry.listedInLibrary && entry.steamAppID == nil && entry.epicAppName == nil
                && entry.gogProductID == nil && entry.itchGameID == nil && entry.eaOfferID == nil
        }
    }

    @MainActor static func all(search: String) -> [LibraryReadyGame] {
        let library = LibraryModel.shared
        var games: [LibraryReadyGame] = []
        // Steam: every game Steam lists as fully installed, not while it updates.
        if MadeiraDock.enabled {
            for game in SteamGamesModel.shared.games where game.installed && SteamOwnedLibrary.shared.downloads[game.id] == nil {
                games.append(.init(id: "steam:\(game.id)", entry: library.steamEntry(game), store: "Steam"))
            }
        }
        if EpicLibrary.enabled {
            for (app, game) in EpicLibrary.shared.installed where EpicLibrary.shared.downloads[app] == nil {
                games.append(.init(id: "epic:" + app, entry: library.epicEntry(game), store: "Epic Games"))
            }
        }
        if GOGLibrary.enabled {
            for (product, game) in GOGLibrary.shared.installed where GOGLibrary.shared.downloads[product] == nil {
                games.append(.init(id: "gog:" + product, entry: library.gogEntry(game), store: "GOG"))
            }
        }
        if ItchLibrary.enabled {
            for (id, game) in ItchLibrary.shared.installed where ItchLibrary.shared.downloads[id] == nil {
                games.append(.init(id: "itch:\(id)", entry: library.itchEntry(game), store: "itch.io"))
            }
        }
        if EALibrary.enabled {
            for (offer, game) in EALibrary.shared.installed where EALibrary.shared.downloads[offer] == nil {
                games.append(.init(id: "ea:" + offer, entry: library.eaEntry(game), store: "EA app"))
            }
        }
        // The games you added.
        for entry in added() {
            games.append(.init(id: "entry:" + entry.id.uuidString, entry: entry, store: L("Other games")))
        }
        let query = search.trimmingCharacters(in: .whitespaces)
        return games
            .filter { query.isEmpty || $0.entry.title.localizedCaseInsensitiveContains(query) }
            .sorted {
                if $0.entry.lastPlayed != $1.entry.lastPlayed { return ($0.entry.lastPlayed ?? .distantPast) > ($1.entry.lastPlayed ?? .distantPast) }
                return $0.entry.title.localizedStandardCompare($1.entry.title) == .orderedAscending
            }
    }
}

// MARK: - Starting screen

/// One step of a start on the new look's starting screen (LibraryHUD.newLookLaunch).
struct NewLookStep: Identifiable {
    enum State { case done, active, waiting, failed }
    let id: String
    let title: String
    var detail: String?
    let symbol: String
    var state: State
}

/// A step tile: its badge, what it is, and done (a tick), running (a spinner), waiting or failed.
struct NewLookStepTile: View {
    let step: NewLookStep
    var body: some View {
        HStack(spacing: 12) {
            NewLookBadge(symbol: step.symbol, color: Color(white: 0.39))
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title).font(.body.weight(.semibold)).lineLimit(2)
                if let detail = step.detail, !detail.isEmpty {
                    Text(detail).font(.footnote).foregroundStyle(.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            switch step.state {
            case .done:
                Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(NewLookColor.green)
                    .accessibilityLabel(L("Done"))
            case .active:
                ProgressView().tint(.white).accessibilityLabel(L("In progress"))
            case .waiting:
                Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 2).frame(width: 20, height: 20)
                    .accessibilityLabel(L("Waiting"))
            case .failed:
                Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(NewLookColor.red)
                    .accessibilityLabel(L("Stopped"))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(minHeight: 54)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill))
        .accessibilityElement(children: .combine)
    }
    private var fill: Color {
        switch step.state {
        case .active: return NewLookColor.link.opacity(0.2)
        case .failed: return NewLookColor.red.opacity(0.18)
        default: return Color.white.opacity(0.08)
        }
    }
}
