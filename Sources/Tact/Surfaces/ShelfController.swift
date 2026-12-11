import AppKit
import SwiftUI
import Combine

/// The Tact shelf: a glass bar with live tiles that sits next to the system Dock.
/// Click a tile to open its card, hover for controls, ⌥-drag to move it.
@MainActor
final class ShelfController {
    private let model: TactModel
    private var panel: TactPanel?
    private var cancellables = Set<AnyCancellable>()
    private var syncScheduled = false
    private var autoHideTimer: Timer?
    private var revealed = true
    private var lastInside = Date()

    init(model: TactModel) {
        self.model = model
        model.$config
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        model.$isHidden
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        FullscreenWatcher.shared.$isFullscreen
            .removeDuplicates()
            .sink { [weak self] fullscreen in
                if fullscreen { CardPresenter.shared.close(animated: false) }
                self?.scheduleSync()
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .merge(with: workspace.publisher(for: NSWorkspace.didTerminateApplicationNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // The Dock's width changed, so the tiles may need a new size.
                self?.model.objectWillChange.send()
                self?.scheduleSync()
            }
            .store(in: &cancellables)
        scheduleSync()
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
        let widgets = model.widgets(on: .dock)
        guard model.config.dock.mode == .shelf, model.config.dock.isEnabled, !model.isHidden, !widgets.isEmpty,
              !FullscreenWatcher.shared.isFullscreen,
              let screen = NSScreen.screens.first else {
            panel?.orderOut(nil)
            stopAutoHide()
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let metrics = model.shelfLayout().metrics
        let frame = NSRect(origin: origin(for: metrics, on: screen), size: metrics.panelSize)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        panel.level = model.config.dock.keepAboveWindows
            ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        if !panel.isVisible { panel.orderFrontRegardless() }
        if model.config.dock.autoHide {
            startAutoHide()
        } else {
            stopAutoHide()
        }
    }

    private func makePanel() -> TactPanel {
        let panel = TactPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 90))
        let root = ShelfView(mode: .live) { [weak self] widget in
            self?.openCard(for: widget)
        }
        let host = TactHostingView(rootView: AnyView(root.withTactEnvironment()))
        host.sizingOptions = []
        host.dragHandler = { [weak self, weak panel] event in
            guard let self, let panel else { return false }
            return self.drag(panel: panel, event: event)
        }
        panel.contentView = host
        return panel
    }

    // MARK: Placement

    private func origin(for metrics: ShelfMetrics, on screen: NSScreen) -> NSPoint {
        let settings = model.config.dock
        let screenFrame = screen.frame
        let dock = DockGeometry.current(screen: screen)
        let content = metrics.contentSize
        let bottomGap: CGFloat = (dock.isBottom && !dock.autohide && dock.bandHeight > content.height)
            ? ((dock.bandHeight - content.height) / 2).rounded()
            : 6

        var x: CGFloat
        var y: CGFloat = screenFrame.minY + bottomGap
        let aboveDockY = screenFrame.minY + (dock.isBottom ? max(dock.bandHeight, dock.tileSize + 14) : 0) + 10

        // A wide Dock can leave less room beside it than the shelf needs.
        // Move above the Dock then, instead of overlapping its icons.
        var placement = settings.placement
        var fallbackX: CGFloat?
        if let sideSpace = DockGeometry.sideSpace(screen: screen), content.width > sideSpace,
           placement == .besideDockRight || placement == .besideDockLeft {
            fallbackX = placement == .besideDockRight ? screenFrame.maxX - content.width - 16 : screenFrame.minX + 16
            placement = .aboveDock
        }

        switch placement {
        case .besideDockRight:
            x = dock.isBottom ? screenFrame.midX + dock.estimatedWidth / 2 + 10 : screenFrame.maxX - content.width - 16
        case .besideDockLeft:
            x = dock.isBottom ? screenFrame.midX - dock.estimatedWidth / 2 - 10 - content.width : screenFrame.minX + 16
        case .aboveDock:
            x = fallbackX ?? screenFrame.midX - content.width / 2
            y = aboveDockY
        case .bottomLeft:
            x = screenFrame.minX + 16
        case .bottomRight:
            x = screenFrame.maxX - content.width - 16
        case .custom:
            if let custom = settings.customOrigin {
                x = CGFloat(custom.x)
                y = CGFloat(custom.y)
            } else {
                x = screenFrame.midX - content.width / 2
            }
        }
        x += CGFloat(settings.offsetX)
        // The offset must not push a shelf beside the Dock onto its icons.
        if dock.isBottom, placement == .besideDockRight {
            x = max(x, screenFrame.midX + dock.estimatedWidth / 2 + 6)
        } else if dock.isBottom, placement == .besideDockLeft {
            x = min(x, screenFrame.midX - dock.estimatedWidth / 2 - 6 - content.width)
        }
        y += CGFloat(settings.offsetY)
        x = min(max(x, screenFrame.minX + 4), screenFrame.maxX - content.width - 4)
        y = min(max(y, screenFrame.minY + 2), screenFrame.maxY - content.height - 30)
        return NSPoint(x: x - metrics.margin, y: y - metrics.margin)
    }

    private func drag(panel: NSPanel, event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.option) else { return false }
        let bounds = (panel.screen ?? NSScreen.screens.first)?.frame ?? .zero
        NSCursor.closedHand.push()
        let final = PanelDrag.run(panel: panel, margin: Layout.panelMargin) { content in
            Magnet.snap(content, others: [], bounds: bounds, margin: 8)
        }
        NSCursor.pop()
        var dock = model.config.dock
        dock.placement = .custom
        dock.offsetX = 0
        dock.offsetY = 0
        dock.customOrigin = CodablePoint(x: Double(final.x + Layout.panelMargin), y: Double(final.y + Layout.panelMargin))
        model.config.dock = dock
        return true
    }

    // MARK: Cards

    private func openCard(for widget: WidgetInstance) {
        guard let panel else { return }
        let (widgets, metrics) = model.shelfLayout()
        guard let index = widgets.firstIndex(where: { $0.id == widget.id }) else { return }
        let anchor = NSRect(
            x: panel.frame.minX + metrics.margin + metrics.tileOffset(index),
            y: panel.frame.minY + metrics.margin,
            width: metrics.widths[index],
            height: metrics.contentSize.height
        )
        let id = widget.id
        CardPresenter.shared.toggle(key: "dock-\(id)", anchor: anchor, edge: .above, anchorWindow: panel) {
            AnyView(CardContent(widgetID: id).withTactEnvironment())
        }
    }

    // MARK: Auto-hide

    private func startAutoHide() {
        guard autoHideTimer == nil else { return }
        setRevealed(false, animated: false)
        autoHideTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.autoHideTick() }
        }
    }

    private func stopAutoHide() {
        if autoHideTimer != nil {
            autoHideTimer?.invalidate()
            autoHideTimer = nil
        }
        if !revealed { setRevealed(true, animated: false) }
    }

    private func autoHideTick() {
        guard let panel, let screen = NSScreen.screens.first else { return }
        let mouse = NSEvent.mouseLocation
        let body = panel.frame.insetBy(dx: Layout.panelMargin, dy: Layout.panelMargin)
        if !revealed {
            let hotZone = NSRect(x: body.minX - 40, y: screen.frame.minY, width: body.width + 80, height: 5)
            if hotZone.contains(mouse) { setRevealed(true, animated: true) }
        } else {
            let keepZone = body.insetBy(dx: -28, dy: -28)
            if keepZone.contains(mouse) || CardPresenter.shared.isPresenting {
                lastInside = Date()
            } else if Date().timeIntervalSince(lastInside) > 0.7 {
                setRevealed(false, animated: true)
            }
        }
    }

    private func setRevealed(_ value: Bool, animated: Bool) {
        revealed = value
        lastInside = Date()
        guard let panel else { return }
        panel.ignoresMouseEvents = !value
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                panel.animator().alphaValue = value ? 1 : 0
            }
        } else {
            panel.alphaValue = value ? 1 : 0
        }
    }
}
