import AppKit
import SwiftUI
import Combine

/// One panel per desktop widget, sitting on the desktop below all windows.
/// Drag a widget to move it (⌥-drag also over text); it snaps to margins and neighbors.
@MainActor
final class DesktopController {
    private let model: TactModel
    private var panels: [UUID: TactPanel] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var syncScheduled = false

    private static var desktopLevel: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    init(model: TactModel) {
        self.model = model
        model.$config
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        model.$isHidden
            .sink { [weak self] _ in self?.scheduleSync() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.scheduleSync() }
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

    /// How far all widgets are moved to fit the screen they are shown on. Positions are kept
    /// as they were placed; on a smaller screen (a lower resolution) the whole layout moves
    /// down and left together until it fits, and on the larger screen it is back where it was.
    private var shift = CGVector(dx: 0, dy: 0)

    private func fitShift(for widgets: [WidgetInstance]) -> CGVector {
        let rects = widgets.compactMap { widget -> CGRect? in
            guard let origin = widget.origin else { return nil }
            return CGRect(origin: CGPoint(x: origin.x, y: origin.y), size: widget.desktopSize)
        }
        guard let screen = NSScreen.screens.first, let first = rects.first else { return .zero }
        let union = rects.dropFirst().reduce(first) { $0.union($1) }
        let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        var dx: CGFloat = 0, dy: CGFloat = 0
        if union.maxY > area.maxY { dy = area.maxY - union.maxY }
        if union.maxX > area.maxX { dx = area.maxX - union.maxX }
        // Never push the layout off the other edge.
        if union.minY + dy < area.minY { dy = min(0, area.minY - union.minY) }
        if union.minX + dx < area.minX { dx = min(0, area.minX - union.minX) }
        return CGVector(dx: dx, dy: dy)
    }

    private func sync() {
        let visible = model.config.desktop.isEnabled && !model.isHidden
        let widgets = visible ? model.widgets(on: .desktop) : []
        let ids = Set(widgets.map(\.id))
        shift = fitShift(for: widgets)
        // While a video is recorded on another display, the layout goes along.
        let offset = BarScreen.homeOffset
        shift.dx += offset.dx
        shift.dy += offset.dy

        for (id, panel) in panels where !ids.contains(id) {
            panel.orderOut(nil)
            panels[id] = nil
        }

        var needsPlacement: [WidgetInstance] = []
        for widget in widgets {
            let panel = panels[widget.id] ?? makePanel(for: widget.id)
            panels[widget.id] = panel
            let size = widget.desktopSize
            let panelSize = NSSize(width: size.width + Layout.panelMargin * 2, height: size.height + Layout.panelMargin * 2)
            if let origin = widget.origin {
                let frame = NSRect(
                    x: CGFloat(origin.x) + shift.dx - Layout.panelMargin,
                    y: CGFloat(origin.y) + shift.dy - Layout.panelMargin,
                    width: panelSize.width,
                    height: panelSize.height
                )
                if panel.frame != frame { panel.setFrame(frame, display: true) }
            } else {
                needsPlacement.append(widget)
            }
            if !panel.isVisible && widget.origin != nil { panel.orderFrontRegardless() }
        }
        if !needsPlacement.isEmpty { place(needsPlacement) }
    }

    private func makePanel(for id: UUID) -> TactPanel {
        let panel = TactPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200))
        panel.level = Self.desktopLevel
        let host = TactHostingView(rootView: AnyView(DesktopWidgetHost(widgetID: id).withTactEnvironment()))
        host.sizingOptions = []
        host.dragHandler = { [weak self, weak panel] event in
            guard let self, let panel, event.modifierFlags.contains(.option) else { return false }
            return self.drag(panel: panel, widgetID: id)
        }
        // A plain drag moves the widget too (⌥ still works everywhere, also over text).
        host.moveHandler = { [weak self, weak panel] in
            guard let self, let panel else { return }
            _ = self.drag(panel: panel, widgetID: id)
        }
        panel.contentView = host
        return panel
    }

    /// Gives widgets without a position a spot in a column on the left of the main screen.
    private func place(_ widgets: [WidgetInstance]) {
        guard let screen = NSScreen.screens.first else { return }
        let area = screen.visibleFrame.insetBy(dx: 28, dy: 28)
        var occupied = model.widgets(on: .desktop).compactMap { widget -> CGRect? in
            guard let origin = widget.origin else { return nil }
            // Where it is shown on this screen.
            return CGRect(origin: CGPoint(x: origin.x + shift.dx, y: origin.y + shift.dy), size: widget.desktopSize)
        }
        var updates: [(UUID, CodablePoint)] = []
        for widget in widgets {
            let size = widget.desktopSize
            var x = area.minX
            var y = area.maxY - size.height
            var found = false
            while !found && x + size.width <= area.maxX {
                y = area.maxY - size.height
                while y >= area.minY {
                    let candidate = CGRect(x: x, y: y, width: size.width, height: size.height)
                    if !occupied.contains(where: { $0.insetBy(dx: -8, dy: -8).intersects(candidate) }) {
                        found = true
                        break
                    }
                    y -= 20
                }
                if !found { x += 180 }
            }
            if !found {
                x = area.minX
                y = area.maxY - size.height
            }
            occupied.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            updates.append((widget.id, CodablePoint(x: Double(x - shift.dx), y: Double(y - shift.dy))))
        }
        for (id, point) in updates {
            model.updateWidget(id) { $0.origin = point }
        }
    }

    private func drag(panel: NSPanel, widgetID: UUID) -> Bool {
        guard !model.config.desktop.lockPositions else { return false }
        let snapEnabled = model.config.desktop.snapToNeighbors
        let others = panels
            .filter { $0.key != widgetID }
            .map { $0.value.frame.insetBy(dx: Layout.panelMargin, dy: Layout.panelMargin) }
        let bounds = (panel.screen ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        NSCursor.closedHand.push()
        let final = PanelDrag.run(panel: panel, margin: Layout.panelMargin) { content in
            snapEnabled ? Magnet.snap(content, others: others, bounds: bounds) : (origin: content.origin, aligned: false)
        }
        NSCursor.pop()
        // Stored as placed, without the shift that fits the layout to this screen.
        let origin = CodablePoint(x: Double(final.x + Layout.panelMargin - shift.dx), y: Double(final.y + Layout.panelMargin - shift.dy))
        model.updateWidget(widgetID) { $0.origin = origin }
        return true
    }
}
