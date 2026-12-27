import AppKit
import Combine

/// Knows when the frontmost app fills the main screen: a video in full screen
/// (YouTube in the browser, QuickTime, TV …), a game, any app in its own
/// full-screen Space. The Tact Dock stays out of the way then, completely.
@MainActor
final class FullscreenWatcher: ObservableObject {
    static let shared = FullscreenWatcher()

    @Published private(set) var isFullscreen = false

    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    private init() {}

    func start() {
        guard timer == nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.check()
                    // Entering and leaving full screen animate; look again while they settle.
                    for delay in [0.05, 0.15, 0.3, 0.5, 0.8] {
                        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self?.check() }
                    }
                }
            })
        }
        // Videos can go full screen inside the same app without any notification.
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        check()
    }

    /// For measuring: TACT_FORCE_FULLSCREEN=1 behaves as if a full-screen app ran.
    private let forced = ProcessInfo.processInfo.environment["TACT_FORCE_FULLSCREEN"] == "1"

    func check() {
        let value = forced || Self.frontmostFillsMainScreen()
        if value != isFullscreen { isFullscreen = value }
    }

    /// True when a normal window of the frontmost app covers the whole main
    /// screen, menu bar included. Maximized windows leave the menu bar free,
    /// so they don't count.
    static func frontmostFillsMainScreen() -> Bool {
        guard let screen = BarScreen.current, let primaryHeight = NSScreen.screens.first?.frame.height,
              let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              front.bundleIdentifier != "com.apple.finder",
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        // Window bounds use top-left coordinates; the main screen starts at (0, 0).
        let target = CGRect(x: screen.frame.minX, y: primaryHeight - screen.frame.maxY,
                            width: screen.frame.width, height: screen.frame.height)
        for window in windows {
            guard (window[kCGWindowOwnerPID as String] as? pid_t) == front.processIdentifier,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let dict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict as CFDictionary) else { continue }
            if bounds.minX <= target.minX + 1, bounds.minY <= target.minY + 1,
               bounds.maxX >= target.maxX - 1, bounds.maxY >= target.maxY - 1 {
                return true
            }
        }
        return false
    }
}

/// When nobody can see Tact – a full-screen app or game runs, Tact is hidden (⌃⌥⌘T),
/// the screens sleep or you switched users – animations, the equalizer's audio and
/// background checks pause, so Tact costs next to nothing.
@MainActor
final class PowerState: ObservableObject {
    static let shared = PowerState()

    @Published private(set) var reduced = false

    private var screensAsleep = false
    private var sessionInactive = false
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func start() {
        FullscreenWatcher.shared.$isFullscreen
            .sink { [weak self] _ in DispatchQueue.main.async { self?.update() } }
            .store(in: &cancellables)
        TactModel.shared.$isHidden
            .sink { [weak self] _ in DispatchQueue.main.async { self?.update() } }
            .store(in: &cancellables)
        let center = NSWorkspace.shared.notificationCenter
        let events: [(Notification.Name, (PowerState) -> Void)] = [
            (NSWorkspace.screensDidSleepNotification, { $0.screensAsleep = true }),
            (NSWorkspace.screensDidWakeNotification, { $0.screensAsleep = false }),
            (NSWorkspace.sessionDidResignActiveNotification, { $0.sessionInactive = true }),
            (NSWorkspace.sessionDidBecomeActiveNotification, { $0.sessionInactive = false })
        ]
        for (name, change) in events {
            center.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    guard let self else { return }
                    change(self)
                    self.update()
                }
                .store(in: &cancellables)
        }
    }

    private func update() {
        let value = !DemoStage.isOn && (FullscreenWatcher.shared.isFullscreen || TactModel.shared.isHidden || screensAsleep || sessionInactive)
        guard value != reduced else { return }
        reduced = value
        windowLog.notice("power: \(value ? "reduced" : "normal", privacy: .public)")
    }
}
