import AppKit
import SwiftUI
import Combine

/// The Tact window ("Studio"): a rail with the pages on the left, the page on the right.
@MainActor
final class EditorWindowController: NSWindowController {
    private let model: TactModel

    init(model: TactModel) {
        self.model = model

        let content = NSHostingController(rootView: StudioView().withTactEnvironment())
        content.sizingOptions = []

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Tact"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 1)
        window.isReleasedWhenClosed = false
        window.contentViewController = content
        window.minSize = NSSize(width: 980, height: 660)
        window.setContentSize(NSSize(width: 1180, height: 820))
        window.center()
        _ = window.setFrameAutosaveName("TactStudioWindow")

        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
