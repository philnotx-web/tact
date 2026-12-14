import AppKit
import SwiftUI
import Combine

/// The Tact Dock: a panel at the bottom of the screen with apps, widgets and the Trash.
/// Optionally hides the system Dock while it is shown.
///
/// The panel stays in place while the bar is hidden (full screen, auto-hide, ⌃⌥⌘T):
/// only its content disappears, so it can come back the moment it is needed.
@MainActor
final class BarController {
    private let model: TactModel
    private let apps = DockAppsService.shared
    private let visibility = BarVisibility()
    private var panel: TactPanel?
    private var cancellables = Set<AnyCancellable>()
    private var syncScheduled = false
    private var autoHideTimer: Timer?
    private var revealed = true
    private var lastInside = Date()
    private var metrics: BarMetrics?
    private var pointerMonitors: [Any] = []
    private var pointerTimer: Timer?

    static let previewAnimation = Notification.Name("TactPreviewBarAnimation")

    init(model: TactModel) {
        self.model = model
        model.$config
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        model.$config
            .map(\.dock.barShowsRunningApps)
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.apps.settingsChanged() }
            .store(in: &cancellables)
        model.$isHidden
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateVisibility() }
            .store(in: &cancellables)
        FullscreenWatcher.shared.$isFullscreen
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] fullscreen in
                if fullscreen { CardPresenter.shared.close(animated: false) }
                // Right away, no waiting for the next sync.
                self?.updateVisibility()
            }
            .store(in: &cancellables)
        apps.objectWillChange
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: Self.previewAnimation)
            .sink { [weak self] _ in self?.playPreview() }
            .store(in: &cancellables)
        DemoDirector.shared.bar = self
        scheduleSync()
    }

    /// Whether the settings ask for the system Dock to be hidden right now.
    private var wantsSystemDockHidden: Bool {
        let dock = model.config.dock
        return dock.mode == .bar && dock.isEnabled && dock.hideSystemDock
    }

    /// Brings the system Dock back when Tact quits. It is hidden again at the next launch.
    func prepareForQuit() {
        if wantsSystemDockHidden || model.config.dock.savedAutohide != nil {
            SystemDock.restore(from: model.config.dock, waiting: true)
        }
    }

    private func scheduleSync() {
        guard !syncScheduled else { return }
        syncScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.syncScheduled = false
                self?.sync()
            }
        }
    }

    private func sync() {
        syncSystemDock()
        let settings = model.config.dock
        guard settings.mode == .bar, settings.isEnabled, let screen = BarScreen.current else {
            panel?.orderOut(nil)
            stopAutoHide()
            WindowGuard.shared.setReservedHeight(0)
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let metrics = BarLayout.make(model: model, apps: apps, fitting: BarLayout.liveFitWidth).metrics
        self.metrics = metrics
        let frame = NSRect(origin: origin(for: metrics, on: screen), size: metrics.panelSize)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.level = settings.keepAboveWindows
            ? NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        if settings.autoHide { startAutoHide() } else { stopAutoHide() }
        updateVisibility()

        // Like the system Dock: a bar that stays visible keeps windows above it,
        // also while it is out of the way for a full-screen app.
        let keepClear = settings.keepWindowsClear && !settings.autoHide
        let barTop = frame.minY - screen.frame.minY + metrics.gap + metrics.glassHeight
        WindowGuard.shared.barScreen = screen
        WindowGuard.shared.setReservedHeight(keepClear ? barTop + 4 : 0)
    }

    private var hideToken = 0

    /// Shows or hides the bar. Never shown over a full-screen app.
    ///
    /// The content animates in SwiftUI; the window itself is hidden too, because
    /// Liquid Glass ignores SwiftUI opacity and would leave an empty bar behind.
    private func updateVisibility() {
        guard let panel else { return }
        let fullscreen = FullscreenWatcher.shared.isFullscreen
        let shown = !demoHidden && !model.isHidden && !fullscreen && (!model.config.dock.autoHide || revealed)
        let style = model.config.dock.barAnimation
        hideToken += 1
        updatePointer()

        if shown {
            let wasHidden = !panel.isVisible || panel.alphaValue < 1
            if !panel.isVisible { panel.orderFrontRegardless() }
            if style == .fade && wasHidden {
                panel.alphaValue = 0
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.22
                    panel.animator().alphaValue = 1
                }
            } else {
                panel.alphaValue = 1
            }
            visibility.set(true, animated: true)
        } else if fullscreen {
            // Gone at once and completely.
            visibility.set(false, animated: false)
            panel.alphaValue = 0
            panel.orderOut(nil)
        } else {
            visibility.set(false, animated: true)
            if style == .fade {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.22
                    panel.animator().alphaValue = 0
                }
            } else {
                let token = hideToken
                DispatchQueue.main.asyncAfter(deadline: .now() + (style == .instant ? 0 : 0.32)) { [weak self] in
                    guard let self, self.hideToken == token else { return }
                    panel.alphaValue = 0
                }
            }
        }
    }

    // MARK: Pointer

    /// The glass on screen while the bar shows, for things that sit on top of it (the cat).
    var restingSurface: NSRect? {
        guard let panel, panel.isVisible, panel.alphaValue > 0.5, !demoHidden, !model.isHidden,
              !FullscreenWatcher.shared.isFullscreen, !model.config.dock.autoHide || revealed else { return nil }
        return interactiveRect
    }

    /// The level of the bar, so something can sit right above it.
    var level: NSWindow.Level? { panel?.level }

    /// The panel is taller than the glass (room for magnified icons and labels).
    /// It only takes clicks where the bar really is, so the windows behind the
    /// empty part stay clickable.
    private var interactiveRect: NSRect? {
        guard let panel, let metrics else { return nil }
        return NSRect(
            x: panel.frame.minX + metrics.margin,
            y: panel.frame.minY,
            width: panel.frame.width - metrics.margin * 2,
            height: metrics.gap + metrics.glassHeight
        )
    }

    private func startPointerTracking() {
        guard pointerMonitors.isEmpty else { return }
        watchMenus()
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePointer() }
        }) {
            pointerMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.updatePointer() }
            return event
        }) {
            pointerMonitors.append(local)
        }
        // Safety net for moves no monitor reports.
        pointerTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePointer() }
        }
    }

    private func updatePointer() {
        followPointerIfNeeded()
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        let inside = visibility.shown && (visibility.dragging || (interactiveRect?.contains(mouse) ?? false))
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        visibility.setPointerInside(inside)
        // While a right-click menu is open, the icon it belongs to stays magnified.
        guard !menuOpen else { return }
        visibility.setHovered(inside && !visibility.dragging ? item(at: mouse) : nil)
    }

    /// While a right-click menu is open the hover stays where it was; when it
    /// closes, the hover follows the pointer from where it really is.
    private var menuOpen = false

    private func watchMenus() {
        let center = NotificationCenter.default
        center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuOpen = true }
        }
        center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.menuOpen = false
                self?.updatePointer()
            }
        }
    }

    /// The bar item at a screen point: its icon plus half the gap to each neighbour.
    private func item(at point: NSPoint) -> String? {
        guard let panel else { return nil }
        let (entries, metrics) = BarLayout.make(model: model, apps: apps, fitting: BarLayout.liveFitWidth)
        let left = panel.frame.minX + metrics.margin
        for (index, entry) in entries.enumerated() {
            switch entry {
            case .spacer, .separator: continue
            default: break
            }
            let minX = left + metrics.offset(index) - metrics.spacing / 2
            if point.x >= minX, point.x < minX + metrics.widths[index] + metrics.spacing {
                return entry.id
            }
        }
        return nil
    }

    /// "Follows the pointer": like the macOS Dock, the bar moves to a screen when
    /// you push the pointer against that screen's bottom edge.
    private func followPointerIfNeeded() {
        guard model.config.dock.barScreen == "pointer", NSScreen.screens.count > 1 else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }),
              mouse.y <= screen.frame.minY + 2, screen != BarScreen.current else { return }
        BarScreen.followed = screen
        scheduleSync()
    }

    /// The Studio's "Try it" button: hide the bar and bring it back.
    private func playPreview() {
        guard panel != nil, visibility.shown else { return }
        visibility.set(false, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            self?.updateVisibility()
        }
    }

    private func syncSystemDock() {
        if wantsSystemDockHidden {
            guard !SystemDock.isHiddenByTact else { return }
            var dock = model.config.dock
            SystemDock.hide(saving: &dock)
            if dock != model.config.dock { model.config.dock = dock }
            resyncAfterDockRestart()
        } else if model.config.dock.savedAutohide != nil {
            SystemDock.restore(from: model.config.dock)
            var dock = model.config.dock
            dock.savedAutohide = nil
            dock.savedAutohideDelay = nil
            model.config.dock = dock
            resyncAfterDockRestart()
        }
    }

    /// The screen's usable area changes once the Dock has restarted.
    private func resyncAfterDockRestart() {
        for delay in [2.0, 4.0, 6.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.scheduleSync() }
        }
    }

    private func makePanel() -> TactPanel {
        let panel = TactPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 120))
        var root = DockBarView(mode: .live, visibility: visibility) { [weak self] widget in
            self?.openCard(for: widget)
        }
        root.onStackTap = { [weak self] in self?.openDownloads() }
        let host = TactHostingView(rootView: AnyView(root.withTactEnvironment().environmentObject(visibility)))
        host.sizingOptions = []
        panel.contentView = host
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = true
        startPointerTracking()
        return panel
    }

    /// Centered, ending at the bottom edge of the screen (above the system Dock if that is visible).
    private func origin(for metrics: BarMetrics, on screen: NSScreen) -> NSPoint {
        let frame = screen.frame
        let dock = DockGeometry.current(screen: screen)
        let systemDockVisible = dock.isBottom && dock.bandHeight > 20 && !SystemDock.autohideIsOn
        let bottom = systemDockVisible ? screen.visibleFrame.minY : frame.minY
        let x = (frame.midX - metrics.contentSize.width / 2).rounded()
        return NSPoint(x: x - metrics.margin, y: bottom)
    }

    // MARK: Cards

    private func openCard(for widget: WidgetInstance) {
        guard let panel else { return }
        let (entries, metrics) = BarLayout.make(model: model, apps: apps, fitting: BarLayout.liveFitWidth)
        guard let index = entries.firstIndex(where: { $0.id == "widget:" + widget.id.uuidString }) else { return }
        let anchor = NSRect(
            x: panel.frame.minX + metrics.margin + metrics.offset(index),
            y: panel.frame.minY + metrics.gap,
            width: metrics.widths[index],
            height: metrics.glassHeight
        )
        let id = widget.id
        CardPresenter.shared.toggle(key: "bar-\(id)", anchor: anchor, edge: .above, anchorWindow: panel) {
            AnyView(CardContent(widgetID: id).withTactEnvironment())
        }
    }

    /// The folder opens in Finder right away; the newest files are in its right-click menu.
    private func openDownloads() {
        CardPresenter.shared.close(animated: true)
        NSWorkspace.shared.open(DockAppsService.downloadsURL)
    }

    // MARK: Demo mode (recording videos)

    private var demoHidden = false

    /// Hides or shows the bar like ⌃⌥⌘T does, without touching the other surfaces.
    func demoSetHidden(_ hidden: Bool, animated: Bool) {
        demoHidden = hidden
        if hidden, !animated, let panel {
            hideToken += 1
            visibility.set(false, animated: false)
            panel.alphaValue = 0
            return
        }
        updateVisibility()
    }

    func demoRefresh() {
        scheduleSync()
    }

    /// Every item of the bar with its frame on screen (Cocoa coordinates).
    func demoItems() -> [(id: String, rect: NSRect)] {
        guard let panel else { return [] }
        let (entries, metrics) = BarLayout.make(model: model, apps: apps, fitting: BarLayout.liveFitWidth)
        return entries.indices.map { index in
            let rect = NSRect(
                x: panel.frame.minX + metrics.margin + metrics.offset(index),
                y: panel.frame.minY + metrics.gap,
                width: metrics.widths[index],
                height: metrics.glassHeight
            )
            return (entries[index].id, rect)
        }
    }

    // MARK: Auto-hide

    private func startAutoHide() {
        guard autoHideTimer == nil else { return }
        revealed = false
        autoHideTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.autoHideTick() }
        }
    }

    private func stopAutoHide() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        revealed = true
    }

    private func autoHideTick() {
        guard let panel, let screen = BarScreen.current, !FullscreenWatcher.shared.isFullscreen else { return }
        let mouse = NSEvent.mouseLocation
        let body = NSRect(
            x: panel.frame.minX + Layout.panelMargin,
            y: panel.frame.minY,
            width: panel.frame.width - Layout.panelMargin * 2,
            height: panel.frame.height - Layout.panelMargin
        )
        if !revealed {
            let hotZone = NSRect(x: body.minX - 40, y: screen.frame.minY, width: body.width + 80, height: 3)
            if hotZone.contains(mouse) { setRevealed(true) }
        } else if body.insetBy(dx: -24, dy: -10).contains(mouse) || CardPresenter.shared.isPresenting {
            lastInside = Date()
        } else if Date().timeIntervalSince(lastInside) > 0.7 {
            setRevealed(false)
        }
    }

    private func setRevealed(_ value: Bool) {
        revealed = value
        lastInside = Date()
        updateVisibility()
    }
}
