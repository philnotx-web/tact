import AppKit

/// Development aid: in a build made with `./build.sh --dev` and with TACT_SNAPSHOT_DIR set, Tact saves pictures of its own
/// windows (each page of the Studio or, on a first launch, of the welcome tour, and
/// the Dock bar) as PNG files, then keeps running.
@MainActor
enum DebugSnapshot {
    static func runIfRequested() {
        guard let dir = Development.value("TACT_SNAPSHOT_DIR") else { return }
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
        let studio = Welcome.shared.window.map { tour($0, to: folder) } ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + studio + 2.5) { next() }
    }

    /// Goes through the welcome tour, which then opens the Studio. Returns how long that takes.
    private static func tour(_ window: NSWindow, to folder: URL) -> Double {
        for page in WelcomePage.allCases {
            let start = 2.5 + Double(page.rawValue) * 2
            DispatchQueue.main.asyncAfter(deadline: .now() + start) { Welcome.shared.page = page }
            DispatchQueue.main.asyncAfter(deadline: .now() + start + 1.5) {
                save(window, to: folder.appendingPathComponent("welcome-\(page).png"))
            }
        }
        let end = 2.5 + Double(WelcomePage.allCases.count) * 2
        DispatchQueue.main.asyncAfter(deadline: .now() + end) { Welcome.shared.finish() }
        return end
    }

    private static func save(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}
