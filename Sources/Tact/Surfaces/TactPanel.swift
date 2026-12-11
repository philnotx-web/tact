import AppKit
import SwiftUI

/// A borderless, transparent, non-activating panel. Every Tact surface
/// (desktop widgets, the Dock shelf, cards) lives in one of these.
final class TactPanel: NSPanel {
    var allowsKey = true

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        animationBehavior = .none
        // ⌘H hides Tact's window, never the Dock, widgets or cards.
        canHide = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Hosting view that accepts the first click (no need to activate Tact first)
/// and lets a controller take over ⌥-drags to move the panel.
final class TactHostingView<Content: View>: NSHostingView<Content> {
    /// Return true when the event started a drag and was handled.
    var dragHandler: ((NSEvent) -> Bool)?
    /// Moves the panel with a plain drag: starts once the pointer has moved a few
    /// points, so clicks on buttons inside still work. Not over text you can edit.
    var moveHandler: (() -> Void)?

    private var pressLocation: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if let handler = dragHandler, handler(event) { return }
        let point = convert(event.locationInWindow, from: nil)
        pressLocation = (moveHandler != nil && !(hitTest(point) is NSTextView)) ? event.locationInWindow : nil
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if let start = pressLocation, let move = moveHandler {
            let distance = hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y)
            if distance > 4 {
                pressLocation = nil
                // Let go of the press far away, so no button inside counts it as a click.
                if let cancel = NSEvent.mouseEvent(
                    with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000), modifierFlags: [],
                    timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 0
                ) {
                    super.mouseUp(with: cancel)
                }
                move()
                return
            }
        }
        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        pressLocation = nil
        super.mouseUp(with: event)
    }
}

/// Magnetic alignment for dragged widgets: screen margins and the edges of other widgets.
enum Magnet {
    static func snap(
        _ rect: CGRect,
        others: [CGRect],
        bounds: CGRect,
        margin: CGFloat = 20,
        gap: CGFloat = 16,
        threshold: CGFloat = 9
    ) -> (origin: CGPoint, aligned: Bool) {
        var xs: [CGFloat] = [bounds.minX + margin, bounds.maxX - margin - rect.width]
        var ys: [CGFloat] = [bounds.minY + margin, bounds.maxY - margin - rect.height]
        for o in others {
            xs.append(contentsOf: [o.minX, o.maxX - rect.width, o.maxX + gap, o.minX - gap - rect.width])
            ys.append(contentsOf: [o.minY, o.maxY - rect.height, o.maxY + gap, o.minY - gap - rect.height])
        }
        var origin = rect.origin
        var aligned = false
        if let bestX = xs.min(by: { abs($0 - rect.minX) < abs($1 - rect.minX) }), abs(bestX - rect.minX) <= threshold {
            origin.x = bestX
            aligned = true
        }
        if let bestY = ys.min(by: { abs($0 - rect.minY) < abs($1 - rect.minY) }), abs(bestY - rect.minY) <= threshold {
            origin.y = bestY
            aligned = true
        }
        return (origin, aligned)
    }
}

/// Runs a manual drag loop for a borderless panel. Calls `update` with the proposed
/// content-rect origin (panel origin + margin) and returns the final panel origin.
@MainActor
enum PanelDrag {
    static func run(
        panel: NSPanel,
        margin: CGFloat,
        snap: (CGRect) -> (origin: CGPoint, aligned: Bool)
    ) -> NSPoint {
        let startMouse = NSEvent.mouseLocation
        let startOrigin = panel.frame.origin
        var wasAligned = false
        while true {
            guard let event = panel.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) else { break }
            let mouse = NSEvent.mouseLocation
            let proposed = NSPoint(x: startOrigin.x + mouse.x - startMouse.x, y: startOrigin.y + mouse.y - startMouse.y)
            let content = CGRect(
                x: proposed.x + margin,
                y: proposed.y + margin,
                width: panel.frame.width - margin * 2,
                height: panel.frame.height - margin * 2
            )
            let result = snap(content)
            panel.setFrameOrigin(NSPoint(x: result.origin.x - margin, y: result.origin.y - margin))
            if result.aligned && !wasAligned {
                Haptics.play(TactModel.shared.config.general.hapticSnap)
            }
            wasAligned = result.aligned
            if event.type == .leftMouseUp { break }
        }
        return panel.frame.origin
    }
}
