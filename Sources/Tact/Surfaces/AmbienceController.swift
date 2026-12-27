import AppKit
import Combine

/// Lays the ambience over the wallpaper of the main screen: below the widgets and the
/// clock, never taking a click. Stops when Tact is hidden or saves power.
@MainActor
final class AmbienceController {
    private let model: TactModel
    private var panel: NSPanel?
    private var view: AmbienceView?
    private var cancellables = Set<AnyCancellable>()
    private var scheduled = false

    init(model: TactModel) {
        self.model = model
        model.$config.map(\.ambience).removeDuplicates()
            .sink { [weak self] _ in self?.schedule() }
            .store(in: &cancellables)
        model.$isHidden.sink { [weak self] _ in self?.schedule() }.store(in: &cancellables)
        PowerState.shared.$reduced.sink { [weak self] _ in self?.schedule() }.store(in: &cancellables)
        WallpaperProvider.shared.$averageColor.sink { [weak self] _ in self?.schedule() }.store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.schedule() }
            .store(in: &cancellables)
        schedule()
    }

    private func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.scheduled = false
                self?.sync()
            }
        }
    }

    /// The colour the effect takes.
    static func tint(for settings: AmbienceSettings) -> NSColor {
        switch settings.tint {
        case .white: return .white
        case .custom: return NSColor(srgbRed: settings.color.r, green: settings.color.g, blue: settings.color.b, alpha: 1)
        case .wallpaper:
            guard let average = WallpaperProvider.shared.averageColor else { return NSColor(white: 0.95, alpha: 1) }
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            NSColor(srgbRed: average.r, green: average.g, blue: average.b, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return NSColor(hue: h, saturation: min(0.4, s * 1.4 + 0.05), brightness: 1, alpha: 1)
        }
    }

    private func sync() {
        let settings = model.config.ambience
        guard settings.isEnabled, !model.isHidden, !PowerState.shared.reduced, let screen = BarScreen.home else {
            view?.clear()
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        if panel.frame != screen.frame { panel.setFrame(screen.frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
        // Screen recordings seem to leave out what sits at the level of the desktop icons: there it
        // moves up to the clock and the widgets, behind them.
        if DemoStage.isOn {
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            panel.orderBack(nil)
        }
        view?.frame = NSRect(origin: .zero, size: screen.frame.size)
        // Effects that rise from the bottom start at the very bottom of the screen, behind the Dock.
        view?.show(settings, tint: Self.tint(for: settings), floor: 0)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        // On the desktop, under the widgets and the clock.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = AmbienceView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        panel.contentView = view
        self.view = view
        return panel
    }
}
