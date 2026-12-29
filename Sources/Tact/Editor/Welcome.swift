import SwiftUI
import AppKit

// MARK: - The first launch
//
// A thank-you and a short tour, in a window of its own: the Dock, the desktop, the
// menu bar and the two permissions. The stages show the real thing on your wallpaper.
// macOS asks for permissions only from the last page, never on top of the thank-you.

enum WelcomePage: Int, CaseIterable, Identifiable {
    case thanks, dock, desktop, menuBar, permissions
    var id: Int { rawValue }
}

@MainActor
final class Welcome: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = Welcome()
    private static let key = "TactOnboardingDone"

    /// Not seen yet, so it opens with Tact. Never while videos are recorded.
    static var isDue: Bool { !UserDefaults.standard.bool(forKey: key) && !DemoStage.isOn }

    @Published var page: WelcomePage = .thanks
    /// Opens the Studio when the tour ends.
    var openStudio: () -> Void = {}
    private(set) var window: NSWindow?

    func show() {
        page = .thanks
        if window == nil { window = makeWindow() }
        WallpaperProvider.shared.refresh()
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func finish() {
        window?.close()
        openStudio()
    }

    /// Closing the window early counts as seen, too.
    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: Self.key)
        window?.contentViewController = nil
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let content = NSHostingController(rootView: WelcomeView().withTactEnvironment())
        content.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: WelcomeView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to Tact"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 1)
        window.isReleasedWhenClosed = false
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.contentViewController = content
        window.setContentSize(WelcomeView.size)
        window.delegate = self
        return window
    }
}

// MARK: - Window content

struct WelcomeView: View {
    static let size = NSSize(width: 720, height: 560)
    private static let stageHeight: CGFloat = 310

    @ObservedObject private var welcome = Welcome.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if welcome.page == .thanks {
                ThanksPage { go(to: .dock) }
                    .transition(.opacity)
            } else {
                tour.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.container, edges: .top)
        .background(StudioBackdrop())
        .environment(\.colorScheme, .dark)
        .tint(Color(red: 0.24, green: 0.56, blue: 1))
    }

    private var tour: some View {
        VStack(spacing: 0) {
            ZStack {
                switch welcome.page {
                case .dock: DockStage().transition(.opacity)
                case .desktop: DesktopStage().transition(.opacity)
                case .menuBar: MenuBarStage().transition(.opacity)
                case .thanks, .permissions: EmptyView()
                }
            }
            .frame(height: welcome.page == .permissions ? 96 : Self.stageHeight)
            .frame(maxWidth: .infinity)
            .clipped()

            VStack(alignment: .leading, spacing: 20) {
                switch welcome.page {
                case .dock: DockNotes()
                case .desktop:
                    title("Your desktop")
                    HintRow(hints: [
                        Hint("Drag", "moves a widget"),
                        Hint("⌥ Drag", "moves a note"),
                        Hint(HotKeyAction.toggleVisibility.display, "hides everything")
                    ])
                case .menuBar:
                    title("The menu bar")
                    HintRow(hints: [
                        Hint("Click", "opens a widget"),
                        Hint("The tact icon", "has scenes and the Studio"),
                        Hint(HotKeyAction.openEditor.display, "opens the Studio")
                    ])
                case .permissions: PermissionNotes()
                case .thanks: EmptyView()
                }
            }
            .padding(.horizontal, 40)
            .padding(.top, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            footer
        }
    }

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(WelcomePage.allCases.dropFirst()) { page in
                    Circle()
                        .fill(Color.white.opacity(page == welcome.page ? 0.9 : 0.22))
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityHidden(true)
            HStack {
                Button("Back") { step(-1) }
                Spacer()
                if welcome.page == .permissions {
                    Button("Open the Studio") { welcome.finish() }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") { step(1) }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 40)
        .padding(.bottom, 28)
    }

    private func step(_ offset: Int) {
        if let page = WelcomePage(rawValue: welcome.page.rawValue + offset) { go(to: page) }
    }

    private func go(to page: WelcomePage) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { welcome.page = page }
    }
}

private func title(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 28, weight: .bold))
        .tracking(-0.5)
}

// MARK: - Thank you

private struct ThanksPage: View {
    let start: () -> Void
    @State private var arrived = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            TactMark(size: 124)
            Text("Thanks for downloading tact.")
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.8)
                .padding(.top, 34)
                .opacity(arrived ? 1 : 0)
                .offset(y: arrived ? 0 : 10)
            Spacer()
            VStack(spacing: 14) {
                Button("Take a Look Around", action: start)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.extraLarge)
                Button("Skip") { Welcome.shared.finish() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
            .opacity(arrived ? 1 : 0)
            .padding(.bottom, 40)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            guard !reduceMotion else { return arrived = true }
            withAnimation(.smooth(duration: 0.6).delay(0.75)) { arrived = true }
        }
    }
}

/// Tact's icon coming to life: the line draws itself, then the dot drops onto it,
/// with a tap you can feel on the trackpad. Measures from website/media/icon.svg.
private struct TactMark: View {
    let size: CGFloat
    @State private var line = false
    @State private var dot = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let unit = size / 29.5
        let ink = Color(red: 0.114, green: 0.114, blue: 0.133)
        RoundedRectangle(cornerRadius: 8.5 * unit, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.994), Color(red: 0.878, green: 0.882, blue: 0.902)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .topLeading) {
                Capsule().fill(ink)
                    .frame(width: 16.4 * unit, height: 3.2 * unit)
                    .scaleEffect(x: line ? 1 : 0.2)
                    .opacity(line ? 1 : 0)
                    .offset(x: 6.35 * unit, y: 19.15 * unit)
            }
            .overlay(alignment: .topLeading) {
                Circle().fill(ink)
                    .frame(width: 8.8 * unit, height: 8.8 * unit)
                    .offset(x: 12.55 * unit, y: (dot ? 8.95 : -10) * unit)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8.5 * unit, style: .continuous))
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else {
                    line = true
                    dot = true
                    return
                }
                withAnimation(.smooth(duration: 0.45).delay(0.15)) { line = true }
                withAnimation(.bouncy(duration: 0.55, extraBounce: 0.12).delay(0.45)) { dot = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) { Haptics.play(.levelChange) }
            }
    }
}

// MARK: - Stages

/// The end of the Tact Dock with its widgets, large; the rest runs out of the window.
private struct DockStage: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var apps: DockAppsService
    private let icon: CGFloat = 54

    var body: some View {
        GeometryReader { geo in
            let width = BarLayout.make(model: model, apps: apps, fitting: nil, icon: icon).metrics.panelSize.width
            ZStack {
                WallpaperBackdrop(alignment: .bottom)
                DockBarView(mode: .preview, previewIcon: icon)
                    .fixedSize()
                    .frame(width: geo.size.width, height: geo.size.height, alignment: width > geo.size.width ? .bottomTrailing : .bottom)
            }
        }
        .environment(\.tactPreview, true)
        .allowsHitTesting(false)
    }
}

/// Your first few desktop widgets, as large as they fit side by side.
private struct DesktopStage: View {
    @EnvironmentObject private var model: TactModel
    private let gap: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let shown = fitting(into: geo.size.width * 1.2)
            let width = shown.map(\.desktopSize.width).reduce(0, +) + gap * CGFloat(max(shown.count - 1, 0))
            let height = shown.map(\.desktopSize.height).max() ?? 1
            let scale = min(1, (geo.size.width - 80) / max(width, 1), (geo.size.height - 70) / height)
            ZStack {
                WallpaperBackdrop()
                HStack(spacing: gap) {
                    ForEach(shown) { widget in
                        WidgetView(widget: widget, form: .desktop)
                            .frame(width: widget.desktopSize.width, height: widget.desktopSize.height)
                    }
                }
                .fixedSize()
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .environment(\.tactPreview, true)
        .allowsHitTesting(false)
    }

    private func fitting(into width: CGFloat) -> [WidgetInstance] {
        var left = width
        return model.widgets(on: .desktop).filter { widget in
            guard left >= widget.desktopSize.width else { return false }
            left -= widget.desktopSize.width + gap
            return true
        }
    }
}

/// The right end of the menu bar, large, with the card of its first widget open.
private struct MenuBarStage: View {
    var body: some View {
        ZStack(alignment: .top) {
            WallpaperBackdrop(alignment: .top)
            FakeMenuBar(closeUp: true)
        }
        .environment(\.tactPreview, true)
        .allowsHitTesting(false)
    }
}

// MARK: - Notes

private struct Hint: Identifiable {
    var id: String { gesture }
    let gesture: String
    let effect: String

    init(_ gesture: String, _ effect: String) {
        self.gesture = gesture
        self.effect = effect
    }
}

/// Three gestures side by side: what you do, and what it does.
private struct HintRow: View {
    let hints: [Hint]

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            ForEach(hints) { hint in
                VStack(alignment: .leading, spacing: 3) {
                    Text(hint.gesture).font(.system(size: 14, weight: .semibold))
                    Text(hint.effect).font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct DockNotes: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        title("Your Dock")
        HintRow(hints: [
            Hint("Click", "opens a widget"),
            Hint("Right-click", "swaps a widget"),
            Hint("Drag", "puts apps in order")
        ])
        StudioToggle(title: "Hide the macOS Dock", isOn: $model.config.dock.hideSystemDock)
    }
}

private struct PermissionNotes: View {
    @EnvironmentObject private var calendar: CalendarService
    @ObservedObject private var guardian = WindowGuard.shared

    var body: some View {
        title("Two permissions")
        DividedStack {
            row("Accessibility", "Windows above the Dock, ⌘0 to ⌘8, badges",
                symbol: "accessibility", tint: (Color(red: 0.23, green: 0.61, blue: 1), Color(red: 0.04, green: 0.37, blue: 0.88)),
                granted: guardian.isTrusted) {
                guardian.requestPermission(force: true)
                guardian.openAccessibilitySettings()
            }
            row("Calendar", "Your next event",
                symbol: "calendar", tint: (Color(red: 1, green: 0.42, blue: 0.4), Color(red: 0.88, green: 0.2, blue: 0.2)),
                granted: calendar.access == .granted) {
                if calendar.access == .notDetermined { calendar.requestAccess() } else { calendar.openPrivacySettings() }
            }
        }
    }

    private func row(_ name: String, _ detail: String, symbol: String, tint: (Color, Color),
                     granted: Bool, allow: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            SymbolTile(symbol: symbol, tint: tint, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.green)
            } else {
                Button("Allow…", action: allow)
            }
        }
        .padding(.vertical, 8)
    }
}
