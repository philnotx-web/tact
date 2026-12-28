import AppKit
import SwiftUI
import Combine

/// Puts the lock screen clock on the desktop, behind all windows, as its own element.
/// Drag it to move it (it snaps to the middle of the screen); pinch on the trackpad to
/// make it larger or smaller.
@MainActor
final class LockClockController {
    private let model: TactModel
    private var panel: TactPanel?
    private var cancellables = Set<AnyCancellable>()
    private var scheduled = false

    private static var level: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    init(model: TactModel) {
        self.model = model
        model.$config.map(\.lockClock).removeDuplicates()
            .sink { [weak self] _ in self?.schedule() }
            .store(in: &cancellables)
        model.$isHidden
            .sink { [weak self] _ in self?.schedule() }
            .store(in: &cancellables)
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

    /// Where the clock goes on screen: where you put it, kept inside the screen.
    static func frame(for settings: LockClockSettings) -> NSRect {
        let size = settings.layoutSize
        guard let screen = NSScreen.screens.first else { return NSRect(origin: .zero, size: size) }
        let area = screen.visibleFrame
        var origin: CGPoint
        if let saved = settings.origin {
            origin = CGPoint(x: saved.x, y: saved.y)
        } else {
            origin = CGPoint(x: area.midX - size.width / 2, y: area.maxY - 30 - size.height)
        }
        origin.x = min(max(origin.x, area.minX), area.maxX - size.width)
        origin.y = min(max(origin.y, area.minY), area.maxY - size.height)
        // While a video is recorded on another display, the clock goes along.
        let offset = BarScreen.homeOffset
        origin.x += offset.dx
        origin.y += offset.dy
        return NSRect(origin: origin, size: size)
    }

    private func sync() {
        let settings = model.config.lockClock
        guard settings.isEnabled, !model.isHidden else {
            panel?.orderOut(nil)
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        let body = Self.frame(for: settings)
        let frame = body.insetBy(dx: -Layout.panelMargin, dy: -Layout.panelMargin)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func makePanel() -> TactPanel {
        let panel = TactPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300))
        panel.level = Self.level
        let host = TactHostingView(rootView: AnyView(LockClockHost().withTactEnvironment()))
        host.sizingOptions = []
        host.moveHandler = { [weak self, weak panel] in
            guard let self, let panel, !self.model.config.lockClock.locked else { return }
            self.drag(panel)
        }
        panel.contentView = host
        return panel
    }

    private func drag(_ panel: NSPanel) {
        guard let screen = panel.screen ?? NSScreen.screens.first else { return }
        let area = screen.visibleFrame
        NSCursor.closedHand.push()
        let final = PanelDrag.run(panel: panel, margin: Layout.panelMargin) { content in
            // Snaps to the middle of the screen, across and up and down.
            var origin = content.origin
            var aligned = false
            if abs(content.midX - area.midX) < 14 { origin.x = area.midX - content.width / 2; aligned = true }
            if abs(content.midY - area.midY) < 14 { origin.y = area.midY - content.height / 2; aligned = true }
            return (origin, aligned)
        }
        NSCursor.pop()
        model.config.lockClock.origin = CodablePoint(x: Double(final.x + Layout.panelMargin), y: Double(final.y + Layout.panelMargin))
    }
}

/// The clock in its panel: follows the minute, knows where it is for the glass, and scales with a pinch.
struct LockClockHost: View {
    @EnvironmentObject private var model: TactModel
    @EnvironmentObject private var wallpaper: WallpaperProvider
    @ObservedObject private var backdrop = DesktopBackdrop.shared
    @State private var panelFrame: NSRect?
    @State private var pinchStart: Double?

    var body: some View {
        let settings = model.config.lockClock
        let rect = panelFrame.map { $0.insetBy(dx: Layout.panelMargin, dy: Layout.panelMargin) }
        TimelineView(.everyMinute) { context in
            LockClockFace(
                settings: settings,
                date: DemoStage.time(context.date),
                rect: rect,
                layer: rect.flatMap { backdrop.layer(for: $0) },
                vibrant: LockClockFace.vibrant(from: wallpaper.averageColor),
                info: LockClockFace.info(settings.info, now: context.date)
            )
        }
        .padding(Layout.panelMargin)
        .background(WindowFrameReader { panelFrame = $0 })
        .contentShape(Rectangle())
        .gesture(
            MagnifyGesture()
                .onChanged { value in
                    guard !settings.locked else { return }
                    let start = pinchStart ?? settings.size
                    if pinchStart == nil { pinchStart = start }
                    resize(to: start * value.magnification)
                }
                .onEnded { _ in pinchStart = nil }
        )
    }

    /// A new size that keeps the middle of the clock where it is.
    private func resize(to size: Double) {
        var clock = model.config.lockClock
        let before = LockClockController.frame(for: clock)
        clock.size = min(LockClockSettings.sizes.upperBound, max(LockClockSettings.sizes.lowerBound, size.rounded()))
        let after = clock.layoutSize
        clock.origin = CodablePoint(x: Double(before.midX - after.width / 2), y: Double(before.midY - after.height / 2))
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { model.config.lockClock = clock }
    }
}
