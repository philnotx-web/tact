import AppKit
import SwiftUI

/// Shows the expanded card above a shelf tile or below a menu bar item.
/// Works like a popover, but never activates Tact or steals focus.
@MainActor
final class CardPresenter {
    static let shared = CardPresenter()

    enum Edge { case above, below }

    private var panel: TactPanel?
    private var key: String?
    private weak var anchorWindow: NSWindow?
    private var monitors: [Any] = []

    private init() {}

    var isPresenting: Bool { panel?.isVisible == true }

    func toggle(key: String, anchor: NSRect, edge: Edge, anchorWindow: NSWindow?, content: () -> AnyView) {
        if self.key == key, isPresenting {
            close()
            return
        }
        close(animated: false)

        // The card grows or shrinks with its content (an app starts playing in
        // the volume card), keeping the edge next to its tile in place.
        let root = AnyView(
            content()
                .fixedSize()
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: CardSizeKey.self, value: geo.size)
                    }
                }
                .onPreferenceChange(CardSizeKey.self) { [weak self] size in
                    MainActor.assumeIsolated { self?.fit(size) }
                }
        )
        let host = TactHostingView(rootView: root)
        // Measured first: without sizing options the view reports a size of zero.
        let size = host.fittingSize
        host.sizingOptions = []
        let panel = TactPanel(contentRect: NSRect(origin: .zero, size: size))
        panel.level = .popUpMenu
        panel.contentView = host

        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.screens.first
        var origin = NSPoint(
            x: anchor.midX - size.width / 2,
            y: edge == .above
                ? anchor.maxY - Layout.cardMargin + 8
                : anchor.minY - size.height + Layout.cardMargin - 6
        )
        if let visible = screen?.visibleFrame {
            let minX = visible.minX - Layout.cardMargin + 8
            let maxX = visible.maxX - size.width + Layout.cardMargin - 8
            origin.x = min(max(origin.x, minX), max(minX, maxX))
            origin.y = max(origin.y, visible.minY - Layout.cardMargin)
        }
        let offset: CGFloat = edge == .above ? -6 : 6
        panel.setFrameOrigin(NSPoint(x: origin.x, y: origin.y + offset))
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrameOrigin(origin)
        }

        self.panel = panel
        self.key = key
        self.edge = edge
        self.anchorWindow = anchorWindow
        installMonitors()
    }

    private var edge: Edge = .above

    /// A new content size: the card keeps its tile-side edge and its center.
    private func fit(_ size: CGSize) {
        guard let panel, size.width > 1, size.height > 1 else { return }
        var frame = panel.frame
        guard abs(frame.width - size.width) > 0.5 || abs(frame.height - size.height) > 0.5 else { return }
        if edge == .below { frame.origin.y += frame.height - size.height }
        frame.origin.x += (frame.width - size.width) / 2
        frame.size = size
        panel.setFrame(frame, display: true)
    }

    func close(animated: Bool = true) {
        removeMonitors()
        key = nil
        guard let panel else { return }
        self.panel = nil
        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.12
                panel.animator().alphaValue = 0
            }, completionHandler: {
                MainActor.assumeIsolated { panel.orderOut(nil) }
            })
        } else {
            panel.orderOut(nil)
        }
    }

    private func installMonitors() {
        removeMonitors()
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        if let global { monitors.append(global) }
        let local = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self else { return }
                if event.window !== self.panel && event.window !== self.anchorWindow {
                    self.close()
                }
            }
            return event
        }
        if let local { monitors.append(local) }
    }

    private func removeMonitors() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
    }
}

private struct CardSizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}
