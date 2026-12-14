import SwiftUI

/// A saved Dock: its look, which apps it holds and in what order, and its size.
/// Switching presets swaps all of that at once (Gaming, Work, Coding …).
struct DockPreset: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var style: StyleOverrides
    /// Paths of the pinned apps, "spacer" for a gap.
    var pinnedApps: [String]
    var iconSize: Double
    var magnify: Bool
    var showsRunningApps: Bool
    var showsDownloads: Bool
    var showsTrash: Bool
}

extension TactModel {
    var dockPresets: [DockPreset] { config.dock.presets }

    /// The preset you picked last, while the Dock still looks like it.
    var activeDockPreset: DockPreset? {
        config.dock.presets.first { $0.id == config.dock.activePresetID }
    }

    /// The Dock as it is right now, under a name.
    func currentDock(named name: String) -> DockPreset {
        DockPreset(
            name: name,
            style: config.segmentStyles.dock,
            pinnedApps: DockAppsService.shared.currentPinnedPaths,
            iconSize: config.dock.barIconSize,
            magnify: config.dock.magnify,
            showsRunningApps: config.dock.barShowsRunningApps,
            showsDownloads: config.dock.barShowsDownloads,
            showsTrash: config.dock.barShowsTrash
        )
    }

    /// Whether the Dock is still exactly as the preset left it.
    func dockMatches(_ preset: DockPreset) -> Bool {
        var current = currentDock(named: preset.name)
        current.id = preset.id
        return current == preset
    }

    func saveDockPreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let preset = currentDock(named: trimmed.isEmpty ? "Preset \(config.dock.presets.count + 1)" : trimmed)
        config.dock.presets.append(preset)
        config.dock.activePresetID = preset.id
    }

    /// Puts the Dock as it is now into an existing preset.
    func updateDockPreset(_ id: UUID) {
        guard let index = config.dock.presets.firstIndex(where: { $0.id == id }) else { return }
        var preset = currentDock(named: config.dock.presets[index].name)
        preset.id = id
        config.dock.presets[index] = preset
        config.dock.activePresetID = id
    }

    func renameDockPreset(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let index = config.dock.presets.firstIndex(where: { $0.id == id }) else { return }
        config.dock.presets[index].name = trimmed
    }

    func deleteDockPreset(_ id: UUID) {
        config.dock.presets.removeAll { $0.id == id }
        if config.dock.activePresetID == id { config.dock.activePresetID = nil }
    }

    /// Switches the Dock to a preset: look, apps and size together. Apps that
    /// leave go the way the Quit setting says, new ones pop in.
    func applyDockPreset(_ id: UUID) {
        guard let preset = config.dock.presets.first(where: { $0.id == id }) else { return }
        withAnimation(.snappy(duration: 0.35)) {
            var c = config
            c.segmentStyles.dock = preset.style
            c.dock.pinnedApps = preset.pinnedApps
            c.dock.barIconSize = preset.iconSize
            c.dock.magnify = preset.magnify
            c.dock.barShowsRunningApps = preset.showsRunningApps
            c.dock.barShowsDownloads = preset.showsDownloads
            c.dock.barShowsTrash = preset.showsTrash
            c.dock.activePresetID = id
            config = c
        }
        DockAppsService.shared.settingsChanged()
    }
}
