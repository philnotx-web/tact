import AppKit

/// Entry point. Tact uses the AppKit life cycle so it can own its panels,
/// status items and the editor window directly.
@main
struct TactMain {
    @MainActor
    static func main() {
        Web.forgetOldRequests()
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}
