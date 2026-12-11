import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ServiceManagement

/// The sections of the Settings page.
enum SettingsSection: String, CaseIterable, Identifiable {
    case scenes, fonts, themes, haptics, shortcuts, system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .scenes: return "Scenes"
        case .fonts: return "Fonts"
        case .themes: return "Import & Export"
        case .haptics: return "Haptics"
        case .shortcuts: return "Shortcuts"
        case .system: return "System"
        }
    }

    var symbol: String {
        switch self {
        case .scenes: return "square.stack.3d.up"
        case .fonts: return "textformat"
        case .themes: return "square.and.arrow.up.on.square"
        case .haptics: return "hand.tap"
        case .shortcuts: return "command"
        case .system: return "gearshape"
        }
    }
}

struct SettingsPage: View {
    @State private var section: SettingsSection = .scenes

    var body: some View {
        ChipPicker(options: SettingsSection.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) }, selection: $section)
        switch section {
        case .scenes: ScenesSettings()
        case .fonts: FontsSettings()
        case .themes: ThemeFilesSettings()
        case .haptics: HapticsSettings()
        case .shortcuts: ShortcutsSettings()
        case .system: SystemSettings()
        }
    }
}

// MARK: - Scenes

private struct ScenesSettings: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        StudioCard(title: "Your scenes", caption: "A scene remembers which widgets are where. Switch with ⌃⌥⌘S. An empty scene hides everything – good for presenting.") {
            VStack(spacing: 8) {
                ForEach(model.config.scenes) { scene in
                    SceneCard(scene: scene)
                }
            }
            HStack {
                Button("New Scene") { model.addScene() }
                Button("Duplicate Current") { model.duplicateScene(model.config.activeSceneID) }
            }
            .controlSize(.small)
        }
    }
}

private struct SceneCard: View {
    let scene: TactScene
    @EnvironmentObject private var model: TactModel
    private let symbols = ["briefcase", "moon", "sun.max", "house", "headphones", "gamecontroller", "paintbrush", "rectangle.on.rectangle", "sparkles", "leaf"]

    private var isActive: Bool { model.config.activeSceneID == scene.id }

    private var summary: String {
        let dock = scene.widgets.filter { $0.surface == .dock }.count
        let desktop = scene.widgets.filter { $0.surface == .desktop }.count
        let menu = scene.widgets.filter { $0.surface == .menuBar }.count
        if dock + desktop + menu == 0 { return "Empty – hides everything" }
        return "\(dock) Dock · \(desktop) Desktop · \(menu) Menu Bar"
    }

    var body: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(symbols, id: \.self) { symbol in
                    Button { model.setSceneSymbol(scene.id, to: symbol) } label: { Label(symbol, systemImage: symbol) }
                }
            } label: {
                Image(systemName: scene.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(isActive ? 0.2 : 0.07)))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: Binding(get: { scene.name }, set: { model.renameScene(scene.id, to: $0) }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, weight: .semibold))
                Text(summary).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer()
            if isActive {
                Text("Active")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.15)))
            } else {
                Button("Use") { model.activateScene(scene.id) }.controlSize(.small)
            }
            Button { model.deleteScene(scene.id) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .disabled(model.config.scenes.count <= 1)
                .help("Delete scene")
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(isActive ? 0.09 : 0.04)))
    }
}

// MARK: - Fonts

private struct FontsSettings: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var fonts: FontLibrary
    @State private var query = ""
    @State private var importError: String?

    private var current: FontChoice { model.resolvedStyle(for: .global).typeface }

    private var filtered: [String] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return Array(fonts.families.prefix(60)) }
        return Array(fonts.families.filter { $0.localizedCaseInsensitiveContains(trimmed) }.prefix(60))
    }

    var body: some View {
        StudioCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("21:43").font(current.font(size: 44, weight: .medium)).monospacedDigit()
                Text("The quick brown fox jumps over the lazy dog").font(current.font(size: 15, weight: .regular)).foregroundStyle(.secondary)
            }
        }
        StudioCard(title: "Built in") {
            FontGrid(choices: FontChoice.builtIns, current: current, select: select)
        }
        StudioCard(title: "Your fonts", caption: importError ?? ".otf, .ttf and .ttc files are copied into Tact and only used by Tact.") {
            if !fonts.imported.isEmpty {
                FontGrid(choices: fonts.imported.map { .family($0.family) }, current: current, select: select) { choice in
                    if let font = fonts.imported.first(where: { $0.family == choice.id }) { remove(font) }
                }
            }
            Button("Import Font…") { importFonts() }.controlSize(.small)
        }
        StudioCard(title: "On this Mac") {
            TextField("Search fonts", text: $query).textFieldStyle(.roundedBorder).frame(maxWidth: 260)
            FontGrid(choices: filtered.map { .family($0) }, current: current, select: select)
        }
    }

    private func select(_ choice: FontChoice) {
        model.config.globalStyle.typeface = choice == .system ? nil : choice
    }

    private func importFonts() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.font]
        panel.allowsMultipleSelection = true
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
        if let lastFamily { model.config.globalStyle.typeface = .family(lastFamily) }
    }

    private func remove(_ font: ImportedFont) {
        fonts.remove(font)
        model.config.importedFonts.removeAll { $0 == font.fileName }
        if model.config.globalStyle.typeface == .family(font.family) { model.config.globalStyle.typeface = nil }
    }
}

/// Fonts as tiles that show themselves.
private struct FontGrid: View {
    let choices: [FontChoice]
    let current: FontChoice
    let select: (FontChoice) -> Void
    var remove: ((FontChoice) -> Void)? = nil

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
            ForEach(choices) { choice in
                Button { select(choice) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Aa").font(choice.font(size: 24, weight: .medium))
                        Text(choice.title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(choice == current ? 0.16 : 0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(choice == current ? 0.6 : 0.08), lineWidth: choice == current ? 1.5 : 0.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if let remove { Button("Remove Font", role: .destructive) { remove(choice) } }
                }
            }
        }
    }
}

// MARK: - Import & export

private struct ThemeFilesSettings: View {
    @EnvironmentObject private var model: TactModel
    @State private var message: String?

    var body: some View {
        StudioCard(title: "Share your look", caption: message ?? "A theme file holds the look for everything, the Dock, the desktop and the menu bar.") {
            HStack {
                Button("Export Current Look…") { export() }
                Button("Import Theme…") { importTheme() }
            }
            .controlSize(.small)
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType.json]
        panel.nameFieldStringValue = "My Tact Theme.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try encoder.encode(model.makeThemeFile(name: url.deletingPathExtension().lastPathComponent)).write(to: url, options: .atomic)
            message = "Saved \(url.lastPathComponent)."
        } catch {
            message = "Couldn't save the theme."
        }
    }

    private func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let file = try JSONDecoder().decode(ThemeFile.self, from: Data(contentsOf: url))
            model.importTheme(file)
            message = "Applied \(file.name)."
        } catch {
            message = "That file isn't a Tact theme."
        }
    }
}

// MARK: - Haptics

private struct HapticsSettings: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        StudioCard(title: "Haptics", caption: "A gentle tap from the Force Touch trackpad. You feel it while a finger rests on the trackpad.") {
            StudioToggle(title: "Haptic feedback", isOn: $model.config.general.hapticsEnabled)
            VStack(alignment: .leading, spacing: 12) {
                HapticChoice(title: "Something snaps into place", selection: $model.config.general.hapticSnap)
                HapticChoice(title: "Surfaces or scenes change", selection: $model.config.general.hapticSurface)
                HapticChoice(title: "The focus timer finishes", selection: $model.config.general.hapticTimer)
            }
            .disabled(!model.config.general.hapticsEnabled)
            .opacity(model.config.general.hapticsEnabled ? 1 : 0.4)
        }
    }
}

private struct HapticChoice: View {
    let title: String
    @Binding var selection: HapticKind

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(.secondary)
            HStack {
                ChipPicker(options: HapticKind.allCases.map { .init(value: $0, title: $0.title) }, selection: $selection)
                Button("Feel It") { Haptics.play(selection, force: true) }
                    .controlSize(.small)
                    .disabled(selection == .off)
            }
        }
    }
}

// MARK: - Shortcuts

private struct ShortcutsSettings: View {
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
        StudioCard(title: "Tact", caption: "These work in every app.") {
            rows(HotKeyAction.allCases.filter { !$0.isSnap })
        }
        StudioCard(title: "Windows", caption: "Place the front window above the Dock in one step.") {
            rows(HotKeyAction.allCases.filter(\.isSnap))
        }
    }

    private func rows(_ actions: [HotKeyAction]) -> some View {
        VStack(spacing: 10) {
            ForEach(actions) { action in
                HStack(spacing: 12) {
                    Image(systemName: action.symbol).frame(width: 22).foregroundStyle(.secondary)
                    Text(action.title).font(.system(size: 13))
                    Spacer()
                    Text(action.display)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.white.opacity(0.1)))
                    Toggle(action.title, isOn: enabled(action)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
            }
        }
    }
}

// MARK: - System

private struct SystemSettings: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var player: NowPlayingService
    @EnvironmentObject private var calendar: CalendarService
    @ObservedObject private var guardian = WindowGuard.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(short) (\(build))"
    }

    var body: some View {
        StudioCard(title: "Start") {
            VStack(spacing: 14) {
                StudioToggle(title: "Open at login", caption: loginError, isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                StudioToggle(title: "Open this window when Tact starts", isOn: $model.config.general.openEditorAtLaunch)
                StudioToggle(title: "Show Tact in the ⌘Tab switcher", caption: "Without it, open Tact from its menu bar icon or with ⌃⌥⌘E.", isOn: $model.config.general.showsInDock)
                HStack {
                    Spacer()
                    Button("Run the Setup Assistant Again") { OnboardingState.shared.show() }.controlSize(.small)
                }
            }
        }
        StudioCard(title: "Permissions") {
            VStack(spacing: 10) {
                PermissionRow(title: "Accessibility", detail: "Windows above the Dock, ⌘0–8, badges, window lists", granted: guardian.isTrusted) {
                    guardian.requestPermission(force: true)
                    guardian.openAccessibilitySettings()
                }
                PermissionRow(title: "Calendar", detail: "Next Event widget", granted: calendar.access == .granted) {
                    if calendar.access == .notDetermined { calendar.requestAccess() } else { calendar.openPrivacySettings() }
                }
            }
        }
        StudioCard(title: "Now Playing", caption: player.statusMessage) {
            ChipPicker(options: NowPlayingSourceMode.allCases.map { .init(value: $0, title: $0.title) }, selection: $model.config.general.nowPlayingSource)
            Button("Restart Now Playing") { player.restart() }.controlSize(.small)
        }
        .onChange(of: model.config.general.nowPlayingSource) { _, _ in player.restart() }
        StudioCard(title: "About", caption: "Tact \(version). Now Playing uses MediaRemoteAdapter by Jonas van den Berg (BSD 3-Clause).") {
            HStack {
                Button("Show Settings File") { NSWorkspace.shared.activateFileViewerSelecting([model.storageURL]) }
                Button("Reset Tact", role: .destructive) { model.resetEverything() }
            }
            .controlSize(.small)
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "macOS didn't allow this: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private struct PermissionRow: View {
    let title: String
    let detail: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: granted ? "checkmark.seal.fill" : "lock.shield")
                .foregroundStyle(granted ? Color.green : Color.orange)
                .font(.system(size: 16))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Text("Allowed").font(.system(size: 11.5)).foregroundStyle(.secondary)
            } else {
                Button("Allow…", action: action).controlSize(.small)
            }
        }
    }
}

// MARK: - Setup assistant

@MainActor
final class OnboardingState: ObservableObject {
    static let shared = OnboardingState()
    private static let key = "TactOnboardingDone"

    @Published var isShown = !UserDefaults.standard.bool(forKey: key)

    func show() { isShown = true }

    func finish() {
        UserDefaults.standard.set(true, forKey: Self.key)
        withAnimation(.easeOut(duration: 0.2)) { isShown = false }
    }
}

/// A few steps on first launch: what Tact is, the permissions it needs, the Dock.
struct OnboardingView: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var calendar: CalendarService
    @ObservedObject private var guardian = WindowGuard.shared
    @ObservedObject private var state = OnboardingState.shared
    @State private var step = 0

    private let steps = 4

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(0..<steps, id: \.self) { i in
                        Capsule().fill(Color.white.opacity(i <= step ? 0.9 : 0.2)).frame(width: i == step ? 22 : 8, height: 6)
                    }
                    Spacer()
                    Button("Skip") { state.finish() }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
                Group {
                    switch step {
                    case 0: page("Welcome to Tact", "A calm layer for your Dock, desktop and menu bar. Here are three quick things to set up – each takes a click.", symbol: "sparkles")
                    case 1:
                        page("Let Tact place windows", "With Accessibility access, windows stay above the Tact Dock, ⌘0–⌘8 place them in one step and the Dock shows app badges.", symbol: "macwindow.on.rectangle")
                        status(granted: guardian.isTrusted, button: "Open Accessibility Settings") {
                            guardian.requestPermission(force: true)
                            guardian.openAccessibilitySettings()
                        }
                    case 2:
                        page("Your next meeting", "Allow the calendar and the Next Event widget counts down to your next appointment.", symbol: "calendar")
                        status(granted: calendar.access == .granted, button: "Allow Calendar") { calendar.requestAccess() }
                    default:
                        page("One Dock", "Hide the macOS Dock so only the Tact Dock is there. It comes back when you quit Tact or turn this off.", symbol: "dock.rectangle")
                        StudioToggle(title: "Hide the macOS Dock", isOn: $model.config.dock.hideSystemDock)
                    }
                }
                HStack {
                    if step > 0 { Button("Back") { withAnimation { step -= 1 } } }
                    Spacer()
                    Button(step == steps - 1 ? "Done" : "Continue") {
                        if step == steps - 1 { state.finish() } else { withAnimation { step += 1 } }
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(26)
            .frame(width: 460)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThickMaterial))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.4), radius: 30, y: 12)
        }
    }

    private func page(_ title: String, _ text: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 30, weight: .medium))
            Text(title).font(.system(size: 22, weight: .bold, design: .rounded))
            Text(text).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func status(granted: Bool, button: String, action: @escaping () -> Void) -> some View {
        HStack {
            if granted {
                Label("Allowed", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
            } else {
                Button(button, action: action)
            }
            Spacer()
        }
    }
}
