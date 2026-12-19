//
//  PerformanceMode.swift
//  Madeira
//
//  madeira-bcd: Performance mode for the best frame rate.
//
//  Settings › Performance mode writes a curated set of existing madeira.cfg
//  keys (Fastsync, the display held at its maximum rate, Eco off, leaner
//  diagnostics, the Direct3D 12 fast switches). Turning it off restores the
//  values it replaced. Game details › Performance mode sets the same direct
//  switches in the game's own config file (keeping every other line, such as
//  dxmt options) and the entry's display, frame-rate and compatibility fields.
//

import Foundation
import SwiftUI

enum PerformanceMode {
    /// Global madeira.cfg keys. A nil value removes the key (Fastsync is the
    /// default with neither sync key set); the previous values are saved in
    /// UserDefaults and put back when Performance mode is turned off.
    static let globalValues: [(key: String, value: String?)] = [
        ("inproc-sync", nil),
        ("env.MADEIRA_FASTSYNC", nil),
        ("env.MADEIRA_PROMOTE", "1"),
        ("env.MADEIRA_PANEL_IDLE", nil),
        ("eco", "0"),
        ("env.MADEIRA_LEAN_DIAG", "1"),
        ("quiet-log", "1"),
        ("fence-chain", "6"),
        ("fence-early", "1"),
        ("indirect-fast", "1"),
        ("ring-share", "1"),
        ("pso-async", "1"),
        ("pso-archive", "1"),
        ("pso-warm", "2"),
        ("d3d12-shader-pack", "1"),
        ("async-submit", "1"),
    ]

    /// Per-game lines written into the game's own config file, so they beat
    /// the global file for this game only.
    static let gameProfileValues: [(key: String, value: String)] = [
        ("eco", "0"),
        ("quiet-log", "1"),
        ("fence-chain", "6"),
        ("fence-early", "1"),
        ("indirect-fast", "1"),
        ("ring-share", "1"),
        ("pso-async", "1"),
        ("pso-archive", "1"),
        ("pso-warm", "2"),
        ("d3d12-shader-pack", "1"),
        ("async-submit", "1"),
        ("env.MADEIRA_LEAN_DIAG", "1"),
    ]

    private static let snapshotKey = "madeira.performanceMode.snapshot"

    private struct Snapshot: Codable {
        var values: [String: String]
        var absent: [String]
    }

    /// True while every global key holds its Performance mode value.
    static var isEnabled: Bool {
        globalValues.allSatisfy { item in
            let current = MadeiraConfig.get(item.key)
            if let wanted = item.value { return current == wanted }
            return current == nil || current == ""
        }
    }

    /// Turns Performance mode on. The first time, the current values are saved
    /// so turning it off puts back exactly what was there.
    static func enable() {
        if loadSnapshot() == nil {
            var snapshot = Snapshot(values: [:], absent: [])
            for item in globalValues {
                if let old = MadeiraConfig.get(item.key) { snapshot.values[item.key] = old }
                else { snapshot.absent.append(item.key) }
            }
            if let data = try? JSONEncoder().encode(snapshot) {
                UserDefaults.standard.set(data, forKey: snapshotKey)
            }
        }
        for item in globalValues { MadeiraConfig.set(item.key, item.value) }
        LogStore.shared.log("[performance-mode] on")
    }

    /// Turns Performance mode off, restoring the saved values (or removing the
    /// keys when there is no snapshot, which leaves their defaults).
    static func disable() {
        if let snapshot = loadSnapshot() {
            let absent = Set(snapshot.absent)
            for item in globalValues {
                if absent.contains(item.key) { MadeiraConfig.set(item.key, nil) }
                else if let old = snapshot.values[item.key] { MadeiraConfig.set(item.key, old) }
                else { MadeiraConfig.set(item.key, nil) }
            }
        } else {
            for item in globalValues { MadeiraConfig.set(item.key, nil) }
        }
        UserDefaults.standard.removeObject(forKey: snapshotKey)
        LogStore.shared.log("[performance-mode] off")
    }

    private static func loadSnapshot() -> Snapshot? {
        guard let data = UserDefaults.standard.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    /// This screen's shape at the light budget (ResolutionChoices's first
    /// budget), the internal resolution Performance mode renders at.
    static var gameResolution: String {
        let size = ResolutionChoices.shape(ResolutionChoices.screen, pixels: ResolutionChoices.budgets[0].pixels)
        return "\(size.w)x\(size.h)"
    }

    /// Sets a game's fields for the best frame rate and merges the fast
    /// switches into its own config file.
    static func apply(to entry: inout LibraryEntry, profile: GameProfile) {
        entry.resolution = gameResolution
        entry.metalFXUpscale = 2
        entry.fpsMode = 0
        entry.x87Precision = .reduced
        entry.fastSync = true
        entry.semaphoreFastPath = true
        entry.frameGeneration = nil
        entry.cpuCount = nil
        entry.anisotropyLimit = nil
        profile.text = merge(profile.text, values: gameProfileValues)
    }

    /// Replaces or appends the given keys in a game's config text, keeping its
    /// comments and every other line (compatibility options such as dxmt).
    static func merge(_ text: String, values: [(key: String, value: String)]) -> String {
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" }).map(String.init)
        if lines.last == "" { lines.removeLast() }
        let keys = Set(values.map { $0.key })
        lines.removeAll { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("#"), let eq = trimmed.firstIndex(of: "=") else { return false }
            let k = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            return keys.contains(k)
        }
        for item in values { lines.append("\(item.key) = \(item.value)") }
        return lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
    }
}

/// Settings › Performance mode: one toggle for the global frame-rate settings.
struct PerformanceModeSettings: View {
    @State private var on = PerformanceMode.isEnabled

    var body: some View {
        Section {
            Toggle("Performance mode", isOn: Binding(get: { on }, set: { enabled in
                on = enabled
                if enabled { PerformanceMode.enable() } else { PerformanceMode.disable() }
            }))
        } header: { Text("Performance mode") } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Sets every game up for the best frame rate: Fastsync, the display held at its maximum rate, Eco mode off, leaner diagnostics, quieter logging, and the Direct3D 12 fast switches (fence-chain 6, fence-early, indirect-fast, ring-share, pso-async, pso-archive, pso-warm 2, d3d12-shader-pack and async-submit).")
                Text("Turning it off puts back the values it replaced. Restart Madeira (close it from the app switcher) for sync and launch changes to apply.")
            }
        }
        .onAppear { on = PerformanceMode.isEnabled }
    }
}
