import AppKit

/// Development aid: with TACT_SNAPSHOT_DIR set, Tact saves pictures of its own
/// windows (each Studio page and the Dock bar) as PNG files, then keeps running.
@MainActor
enum DebugSnapshot {
    static func runIfRequested() {
        guard let dir = ProcessInfo.processInfo.environment["TACT_SNAPSHOT_DIR"] else { return }
        let folder = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var pages = StudioPage.allCases.makeIterator()

        func next() {
            guard let page = pages.next() else {
                for (i, window) in NSApp.windows.enumerated() where window is TactPanel && window.isVisible {
                    save(window, to: folder.appendingPathComponent("panel-\(i).png"))
                }
                return
            }
            StudioState.shared.page = page
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if let window = NSApp.windows.first(where: { !($0 is TactPanel) && $0.isVisible }) {
                    save(window, to: folder.appendingPathComponent("studio-\(page.rawValue).png"))
                }
                next()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { next() }
    }

    private static func save(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
