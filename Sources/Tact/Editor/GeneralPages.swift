import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ServiceManagement

struct GeneralPageView: View {
    let page: GeneralPage

    var body: some View {
        switch page {
        case .appearance: AppearancePage()
        case .fonts: FontsPage()
        case .themes: ThemesPage()
        case .scenes: ScenesPage()
        case .haptics: HapticsPage()
        case .shortcuts: ShortcutsPage()
        case .system: SystemPage()
        }
    }
}

private struct PageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.title2.weight(.semibold))
            Text(subtitle)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Appearance

private struct AppearancePage: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Form {
            Section {
                PageHeader(title: "Appearance", subtitle: "The base look for the Dock shelf, desktop widgets and menu bar panels. Every segment and widget can change it again.")
                AppearanceHero(style: model.resolvedStyle(for: .global))
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            Section("Light and dark") {
                Picker("Surfaces", selection: $model.config.general.appearance) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }
            StyleSections(scope: .global)
            Section {
                Button("Reset Everything to macOS Defaults", role: .destructive) {
                    model.resetAllStyles()
                }
            } footer: {
                Text("Removes style changes on every level, including single widgets.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Sample widgets on the wallpaper, drawn with a given style.
private struct AppearanceHero: View {
    let style: ResolvedStyle

    var body: some View {
        ZStack {
            WallpaperBackdrop()
            HStack(spacing: 18) {
                WidgetView(widget: WidgetInstance(kind: .clock, surface: .desktop), form: .desktop, styleOverride: style)
                WidgetView(widget: WidgetInstance(kind: .nowPlaying, surface: .desktop, size: .medium), form: .desktop, styleOverride: style)
            }
            .scaleEffect(0.82)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Fonts

private struct FontsPage: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var fonts: FontLibrary
    @State private var query = ""
    @State private var importError: String?

    private var filtered: [String] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return fonts.families }
        return fonts.families.filter { $0.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        let current = model.resolvedStyle(for: .global)
        Form {
            Section {
                PageHeader(title: "Fonts", subtitle: "Pick the typeface for all Tact surfaces, or import your own. SF Pro keeps the native look.")
                VStack(alignment: .leading, spacing: 6) {
                    Text("21:43")
                        .font(current.font(40, .medium))
                        .monospacedDigit()
                    Text("The quick brown fox jumps over the lazy dog")
                        .font(current.font(15))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            }
            Section("Built in") {
                ForEach(FontChoice.builtIns) { choice in
                    FontRow(choice: choice)
                }
            }
            Section {
                if fonts.imported.isEmpty {
                    Text("No imported fonts.")
                        .foregroundStyle(.secondary)
                }
                ForEach(fonts.imported) { font in
                    FontRow(choice: .family(font.family)) {
                        removeFont(font)
                    }
                }
                Button("Import Font…") { importFonts() }
            } header: {
                Text("Imported")
            } footer: {
                if let importError {
                    Text(importError).foregroundStyle(.red)
                } else {
                    Text(".otf, .ttf and .ttc files are copied into Tact and only used by Tact.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Installed on this Mac") {
                TextField("Search fonts", text: $query)
                ForEach(filtered.prefix(80), id: \.self) { family in
                    FontRow(choice: .family(family))
                }
                if filtered.count > 80 {
                    Text("\(filtered.count - 80) more. Refine your search to see them.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func importFonts() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.font]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.prompt = "Import"
        guard panel.runModal() == .OK else { return }
        importError = nil
        var lastFamily: String?
        for url in panel.urls {
            do {
                let font = try fonts.importFont(from: url)
                model.config.importedFonts.append(font.fileName)
                lastFamily = font.family
            } catch {
                importError = "Couldn't import \(url.lastPathComponent)."
            }
        }
        if let family = lastFamily {
            model.config.globalStyle.typeface = .family(family)
        }
    }

    private func removeFont(_ font: ImportedFont) {
        fonts.remove(font)
        model.config.importedFonts.removeAll { $0 == font.fileName }
        if model.config.globalStyle.typeface == .family(font.family) {
            model.config.globalStyle.typeface = nil
        }
    }
}

private struct FontRow: View {
    let choice: FontChoice
    var onRemove: (() -> Void)? = nil
    @EnvironmentObject private var model: TactModel

    private var isSelected: Bool {
        model.resolvedStyle(for: .global).typeface == choice
    }

    var body: some View {
        HStack {
            Button {
                model.config.globalStyle.typeface = choice == .system ? nil : choice
            } label: {
                HStack {
                    Text(choice.title)
                        .font(choice.font(size: 14, weight: .regular))
                        .lineLimit(1)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("Remove this font")
            }
        }
    }
}

// MARK: - Themes

private struct ThemesPage: View {
    @EnvironmentObject private var model: TactModel
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Themes", subtitle: "A theme sets the base look. Changes you made to a segment or a widget stay on top.")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 16)], spacing: 16) {
                    ForEach(ThemePreset.all) { preset in
                        ThemeCard(preset: preset, isActive: model.config.globalStyle == preset.overrides) {
                            model.apply(preset)
                        }
                    }
                }
                Divider()
                HStack(spacing: 12) {
                    Button("Export Current Look…") { exportTheme() }
                    Button("Import Theme…") { importTheme() }
                    if let message {
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(24)
        }
    }

    private func exportTheme() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.json]
        panel.nameFieldStringValue = "My Tact Theme.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let file = model.makeThemeFile(name: url.deletingPathExtension().lastPathComponent)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(file).write(to: url, options: .atomic)
            message = "Saved \(url.lastPathComponent)."
        } catch {
            message = "Couldn't save the theme."
        }
    }

    private func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let file = try JSONDecoder().decode(ThemeFile.self, from: data)
            model.importTheme(file)
            message = "Applied \(file.name)."
        } catch {
            message = "That file isn't a Tact theme."
        }
    }
}

private struct ThemeCard: View {
    let preset: ThemePreset
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    WallpaperBackdrop()
                    WidgetView(
                        widget: WidgetInstance(kind: .clock, surface: .desktop),
                        form: .desktop,
                        styleOverride: preset.resolved
                    )
                    .scaleEffect(0.62)
                }
                .frame(height: 130)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .allowsHitTesting(false)
                HStack {
                    Text(preset.name)
                        .font(.headline)
                    Spacer()
                    if isActive {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isActive ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isActive ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Scenes

private struct ScenesPage: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Form {
            Section {
                PageHeader(title: "Scenes", subtitle: "A scene remembers which widgets are on the Dock shelf, the desktop and in the menu bar. Switch with ⌃⌥⌘S or from the Tact menu.")
            }
            Section("Your scenes") {
                ForEach(model.config.scenes) { scene in
                    SceneRow(scene: scene)
                }
            }
            Section {
                HStack {
                    Button("New Empty Scene") { model.addScene() }
                    Button("Duplicate Current Scene") { model.duplicateScene(model.config.activeSceneID) }
                }
            } footer: {
                Text("Tip: an empty scene works as a presentation mode – everything disappears.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct SceneRow: View {
    let scene: TactScene
    @EnvironmentObject private var model: TactModel

    private let symbols = ["briefcase", "moon", "sun.max", "house", "headphones", "gamecontroller", "paintbrush", "rectangle.on.rectangle", "sparkles", "leaf"]

    private var isActive: Bool { model.config.activeSceneID == scene.id }

    private var summary: String {
        let dock = scene.widgets.filter { $0.surface == .dock }.count
        let desktop = scene.widgets.filter { $0.surface == .desktop }.count
        let menu = scene.widgets.filter { $0.surface == .menuBar }.count
        if dock + desktop + menu == 0 { return "Empty – hides everything" }
        return "\(dock) Dock · \(desktop) Desktop · \(menu) Menu bar"
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                model.activateScene(scene.id)
            } label: {
                Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
            .help("Use this scene")
            Menu {
                ForEach(symbols, id: \.self) { symbol in
                    Button {
                        model.setSceneSymbol(scene.id, to: symbol)
                    } label: {
                        Label(symbol, systemImage: symbol)
                    }
                }
            } label: {
                Image(systemName: scene.symbol)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: Binding(
                    get: { scene.name },
                    set: { model.renameScene(scene.id, to: $0) }
                ))
                .textFieldStyle(.plain)
                .font(.body.weight(.medium))
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(role: .destructive) {
                model.deleteScene(scene.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .disabled(model.config.scenes.count <= 1)
            .help("Delete scene")
        }
    }
}

// MARK: - Haptics

private struct HapticsPage: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        Form {
            Section {
                PageHeader(title: "Haptics", subtitle: "Tact can answer with a gentle tap from the trackpad. You feel it, you don't see it.")
            }
            Section {
                Toggle("Haptic feedback", isOn: $model.config.general.hapticsEnabled)
            } footer: {
                Text("Needs a Force Touch trackpad. You feel it while a finger rests on the trackpad.")
                    .foregroundStyle(.secondary)
            }
            Section("Moments") {
                HapticRow(title: "A widget snaps into place", selection: $model.config.general.hapticSnap)
                HapticRow(title: "Surfaces or scenes change", selection: $model.config.general.hapticSurface)
                HapticRow(title: "The focus timer finishes", selection: $model.config.general.hapticTimer)
            }
            .disabled(!model.config.general.hapticsEnabled)
        }
        .formStyle(.grouped)
    }
}

private struct HapticRow: View {
    let title: String
    @Binding var selection: HapticKind

    var body: some View {
        LabeledContent(title) {
            HStack {
                Picker(title, selection: $selection) {
                    ForEach(HapticKind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .labelsHidden()
                .frame(width: 110)
                Button("Feel It") { Haptics.play(selection, force: true) }
                    .disabled(selection == .off)
            }
        }
    }
}

// MARK: - Shortcuts

private struct ShortcutsPage: View {
    @EnvironmentObject private var model: TactModel

    private func enabled(_ action: HotKeyAction) -> Binding<Bool> {
        Binding(
            get: { !model.config.general.disabledHotKeys.contains(action.rawValue) },
            set: { isOn in
                var disabled = Set(model.config.general.disabledHotKeys)
                if isOn { disabled.remove(action.rawValue) } else { disabled.insert(action.rawValue) }
                model.config.general.disabledHotKeys = disabled.sorted()
            }
        )
    }

    var body: some View {
        Form {
            Section {
                PageHeader(title: "Shortcuts", subtitle: "These work in every app. No Accessibility permission needed.")
            }
            Section("Global shortcuts") {
                ForEach(HotKeyAction.allCases) { action in
                    LabeledContent {
                        HStack(spacing: 10) {
                            Text(action.display)
                                .font(.system(.body, design: .rounded).weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.08))
                                }
                            Toggle(action.title, isOn: enabled(action))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }
                    } label: {
                        Label(action.title, systemImage: action.symbol)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - System

private struct SystemPage: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var player: NowPlayingService
    @EnvironmentObject private var calendar: CalendarService
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                PageHeader(title: "System", subtitle: "Permissions, behavior and where Tact keeps its settings.")
            }
            Section {
                LabeledContent("Source") {
                    Text(player.source.title)
                        .foregroundStyle(.secondary)
                }
                Picker("Read from", selection: $model.config.general.nowPlayingSource) {
                    ForEach(NowPlayingSourceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Button("Restart Now Playing") { player.restart() }
            } header: {
                Text("Now Playing")
            } footer: {
                Text(player.statusMessage)
                    .foregroundStyle(.secondary)
            }
            .onChange(of: model.config.general.nowPlayingSource) { _, _ in
                player.restart()
            }

            Section("Calendar") {
                LabeledContent("Access") {
                    Text(calendar.access.title)
                        .foregroundStyle(.secondary)
                }
                if calendar.access == .notDetermined {
                    Button("Allow Calendar Access") { calendar.requestAccess() }
                }
                if calendar.access == .denied {
                    Button("Open Privacy Settings") { calendar.openPrivacySettings() }
                }
            }

            Section {
                Toggle("Open this window when Tact starts", isOn: $model.config.general.openEditorAtLaunch)
                Toggle("Show Tact in the Dock", isOn: $model.config.general.showsInDock)
                Toggle("Open at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
            } header: {
                Text("Behavior")
            } footer: {
                if let loginError {
                    Text(loginError).foregroundStyle(.red)
                } else {
                    Text("Without the Dock icon, open Tact from its menu bar icon or with ⌃⌥⌘E.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("About") {
                LabeledContent("Version") { Text(version).foregroundStyle(.secondary) }
                Button("Show Settings File in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([model.storageURL])
                }
                Button("Reset Tact", role: .destructive) { model.resetEverything() }
                Text("Now Playing uses MediaRemoteAdapter by Jonas van den Berg (BSD 3-Clause License).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = "macOS didn't allow this: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
