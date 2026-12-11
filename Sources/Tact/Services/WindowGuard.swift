import AppKit
import SwiftUI
import ApplicationServices
import os

/// Log for window placement: `log stream --predicate 'subsystem == "app.tact"'`
let windowLog = Logger(subsystem: "app.tact", category: "windows")

/// Keeps other apps' windows above the Tact Dock, the way macOS keeps them above
/// its own Dock. When a window is stretched down to the bottom of the screen
/// (maximized, snapped to a half by BetterSnapTool, Divvy, macOS tiling…), it is
/// shortened so it ends just above the bar.
///
/// Uses the Accessibility API, so Tact needs that permission
/// (System Settings → Privacy & Security → Accessibility).
@MainActor
final class WindowGuard: ObservableObject {
    static let shared = WindowGuard()

    @Published private(set) var isTrusted = AXIsProcessTrusted()

    /// Height from the bottom of the bar's screen that windows stay out of. 0 = off.
    private(set) var reservedHeight: CGFloat = 0
    /// The screen the Tact Dock is on.
    var barScreen: NSScreen?

    private var observers: [pid_t: AXObserver] = [:]
    private var pending: [CFHashCode: DispatchWorkItem] = [:]
    private var trustTimer: Timer?
    private var started = false
    private var prompted = false

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        // Slow apps must not freeze Tact: give up on an answer after half a second.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
        // Where the hidden macOS Dock reserves room (its icon size plus its frame).
        if let screen = NSScreen.screens.first {
            let tile = CGFloat(UserDefaults(suiteName: "com.apple.dock")?.double(forKey: "tilesize") ?? 0)
            if tile > 0 { oldDockLines.insert((screen.frame.height - tile - 26).rounded()) }
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            // Give the app a moment to set up its accessibility tree.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                MainActor.assumeIsolated { self?.attach(pid: pid) }
            }
        }
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated {
                self?.detach(pid: pid)
                self?.failedPids.remove(pid)
            }
        }
        // When macOS stops reserving the old Dock's strip, windows can go lower: fit again.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.fitAllWindows() }
            }
        }
        if isTrusted { attachAll() } else { waitForTrust() }
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard !PowerState.shared.reduced else { return }
                self?.attachWindowOwners()
                self?.checkVisibleFrame()
            }
        }
    }

    private var sweepTimer: Timer?

    /// Shows the macOS dialog that leads to the Accessibility settings (once per launch).
    func requestPermission(force: Bool = false) {
        guard !AXIsProcessTrusted(), force || !prompted else { return }
        prompted = true
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        waitForTrust()
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Called by the Tact Dock whenever its height or visibility changes.
    func setReservedHeight(_ height: CGFloat) {
        let rounded = height.rounded()
        guard rounded != reservedHeight else { return }
        reservedHeight = rounded
        fitAllWindows()
    }

    // MARK: Observers

    /// The process that owns the frontmost normal window on screen.
    static func frontWindowOwner() -> pid_t? {
        let own = ProcessInfo.processInfo.processIdentifier
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        for window in windows {
            guard (window[kCGWindowLayer as String] as? Int) == 0,
                  let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  let dict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict as CFDictionary),
                  bounds.width > 120, bounds.height > 120 else { continue }
            return pid
        }
        return nil
    }

    /// Apps that macOS lists without a valid process number are found through their windows.
    private func attachWindowOwners() {
        guard AXIsProcessTrusted(),
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        var pids = Set<pid_t>()
        for window in windows where (window[kCGWindowLayer as String] as? Int) == 0 {
            if let pid = window[kCGWindowOwnerPID as String] as? pid_t { pids.insert(pid) }
        }
        for pid in pids where observers[pid] == nil && !failedPids.contains(pid) {
            attach(pid: pid, attempt: 15, fromWindow: true)
        }
    }

    /// Processes that can't be watched (system parts), so they aren't tried every time.
    private var failedPids = Set<pid_t>()

    private func waitForTrust() {
        guard trustTimer == nil else { return }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, AXIsProcessTrusted() else { return }
                self.trustTimer?.invalidate()
                self.trustTimer = nil
                self.isTrusted = true
                self.attachAll()
            }
        }
    }

    private func attachAll() {
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            attach(pid: app.processIdentifier)
        }
        fitAllWindows()
    }

    /// Watches an app's windows. Apps that are still starting up (Electron apps like
    /// Discord take a while) don't answer yet; Tact tries again for up to 30 seconds.
    private func attach(pid: pid_t, attempt: Int = 0, fromWindow: Bool = false) {
        guard AXIsProcessTrusted(), observers[pid] == nil, pid > 0, pid != ProcessInfo.processInfo.processIdentifier else { return }
        let app = NSRunningApplication(processIdentifier: pid)
        if !fromWindow {
            guard let app, !app.isTerminated, app.activationPolicy == .regular else { return }
        } else if let app, app.activationPolicy != .regular, app.bundleIdentifier?.hasPrefix("com.apple.") == true {
            failedPids.insert(pid)
            return
        }
        let appName = app?.localizedName ?? Self.processName(pid)
        var observer: AXObserver?
        guard AXObserverCreate(pid, windowGuardCallback, &observer) == .success, let observer else { return }
        let element = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        var ok = true
        for name in [kAXWindowMovedNotification, kAXWindowResizedNotification, kAXWindowCreatedNotification] {
            let result = AXObserverAddNotification(observer, element, name as CFString, refcon)
            if result != .success && result != .notificationAlreadyRegistered { ok = false }
        }
        guard ok else {
            if attempt < 15 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    self?.attach(pid: pid, attempt: attempt + 1)
                }
            } else {
                failedPids.insert(pid)
                if !fromWindow { windowLog.notice("can't watch \(appName, privacy: .public)") }
            }
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        observers[pid] = observer
        windowLog.notice("watching \(appName, privacy: .public)")
        // Fix windows that are already open.
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &value) == .success,
           let windows = value as? [AXUIElement] {
            windows.forEach(fit)
        }
    }

    private static func processName(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 1024)
        proc_name(pid, &buffer, UInt32(buffer.count))
        return String(cString: buffer)
    }

    private func detach(pid: pid_t) {
        guard let observer = observers.removeValue(forKey: pid) else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
    }

    // MARK: Fitting windows

    /// Fixes a window right away, so the wrong size barely shows, and once more
    /// after window tools that animate have settled.
    fileprivate func windowChanged(_ window: AXUIElement, moved: Bool = false) {
        // While the mouse button is down, you are moving or resizing the window
        // yourself: Tact stays out of the way and only watches for edge snapping.
        if NSEvent.pressedMouseButtons & 1 != 0 {
            if moved { dragWindow = window }
            return
        }
        guard reservedHeight > 0 else { return }
        let key = CFHash(window)
        // Tact just placed this window itself; its target is already right.
        if let last = lastSnap[key], Date().timeIntervalSince(last) < 0.8 { return }
        fit(window)
        pending[key]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.pending[key] = nil
                self?.fit(window)
                // Some apps (Electron: Discord, Slack …) apply their own size a moment later.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.fit(window) }
            }
        }
        pending[key] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    // MARK: Snapping by dragging to an edge

    /// The window you are dragging right now, if any.
    private var dragWindow: AXUIElement?
    private var dragZone: Placement?
    private var dragScreen: NSScreen?
    private var mouseMonitors: [Any] = []
    private lazy var preview = SnapPreview()

    /// Distance from an edge that counts as "at the edge", and corner size.
    private static let edgeZone: CGFloat = 3
    private static let cornerZone: CGFloat = 90

    func startEdgeSnapping() {
        guard mouseMonitors.isEmpty else { return }
        let dragged = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragMoved() }
        }
        let released = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
            MainActor.assumeIsolated { self?.dragEnded() }
        }
        mouseMonitors = [dragged, released].compactMap { $0 }
    }

    private func dragMoved() {
        guard dragWindow != nil, TactModel.shared.config.dock.edgeSnapping else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else { return }
        let frame = screen.frame
        let atLeft = mouse.x <= frame.minX + Self.edgeZone
        let atRight = mouse.x >= frame.maxX - Self.edgeZone - 1
        let atTop = mouse.y >= frame.maxY - Self.edgeZone - 1
        let nearTop = mouse.y >= frame.maxY - Self.cornerZone
        let nearBottom = mouse.y <= frame.minY + Self.cornerZone + reservedHeight

        var zone: Placement?
        if atLeft { zone = nearTop ? .topLeft : (nearBottom ? .bottomLeft : .left) }
        else if atRight { zone = nearTop ? .topRight : (nearBottom ? .bottomRight : .right) }
        else if atTop {
            if mouse.x <= frame.minX + Self.cornerZone { zone = .topLeft }
            else if mouse.x >= frame.maxX - Self.cornerZone { zone = .topRight }
            else { zone = .full }
        }

        if zone != dragZone || screen != dragScreen {
            dragZone = zone
            dragScreen = screen
            if let zone {
                preview.show(targetRect(zone, on: screen))
            } else {
                preview.hide()
            }
        }
    }

    private func dragEnded() {
        defer {
            dragWindow = nil
            dragZone = nil
            dragScreen = nil
            preview.hide()
        }
        guard let window = dragWindow else { return }
        if let zone = dragZone, let screen = dragScreen {
            let target = Self.axRect(targetRect(zone, on: screen))
            let key = CFHash(window)
            snapGeneration[key] = (snapGeneration[key] ?? 0) + 1
            lastSnap[key] = Date()
            setFrame(window, target)
            windowLog.notice("edge snap \(String(describing: zone), privacy: .public) -> \(String(describing: target), privacy: .public)")
        } else {
            // Dropped somewhere else: check once that it doesn't reach under the Dock.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.fit(window) }
        }
    }

    // MARK: Placing windows (⌘0, ⌘1, ⌘2)

    enum Placement { case full, left, right, topLeft, bottomLeft, topRight, bottomRight }

    /// The area windows may fill on a screen: below the menu bar and, on the main
    /// screen, above the Tact Dock. Cocoa coordinates.
    func usableArea(on screen: NSScreen) -> CGRect {
        var area = screen.visibleFrame
        if screen == (barScreen ?? NSScreen.screens.first), reservedHeight > 0 {
            area.origin.y = screen.frame.minY + reservedHeight
            area.size.height = screen.visibleFrame.maxY - area.origin.y
        }
        return area
    }

    /// Where a placement puts a window on a screen. Cocoa coordinates.
    func targetRect(_ placement: Placement, on screen: NSScreen) -> CGRect {
        let area = usableArea(on: screen)
        let halfWidth = (area.width / 2).rounded()
        let halfHeight = (area.height / 2).rounded()
        switch placement {
        case .full:
            return area
        case .left:
            return CGRect(x: area.minX, y: area.minY, width: halfWidth, height: area.height)
        case .right:
            return CGRect(x: area.maxX - halfWidth, y: area.minY, width: halfWidth, height: area.height)
        case .topLeft:
            return CGRect(x: area.minX, y: area.maxY - halfHeight, width: halfWidth, height: halfHeight)
        case .bottomLeft:
            return CGRect(x: area.minX, y: area.minY, width: halfWidth, height: area.height - halfHeight)
        case .topRight:
            return CGRect(x: area.maxX - halfWidth, y: area.maxY - halfHeight, width: halfWidth, height: halfHeight)
        case .bottomRight:
            return CGRect(x: area.maxX - halfWidth, y: area.minY, width: halfWidth, height: area.height - halfHeight)
        }
    }

    /// Cocoa rectangle to Accessibility (top-left of the main screen) coordinates.
    static func axRect(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Frames before Tact placed a window, so pressing the same shortcut again restores it.
    private var previousFrames: [CFHashCode: (placement: Placement, frame: CGRect)] = [:]
    /// Counts placements per window, so a check from an earlier press never undoes a newer one.
    private var snapGeneration: [CFHashCode: Int] = [:]
    /// When Tact last placed a window; its own resize events don't need fixing.
    private var lastSnap: [CFHashCode: Date] = [:]

    /// Puts the front window in place in one step, already above the Tact Dock.
    func snapFrontWindow(_ placement: Placement) {
        guard AXIsProcessTrusted() else {
            // Ask once per launch; the Dock page in Tact has a button for later.
            requestPermission()
            return
        }
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let name = front.localizedName ?? "?"
        // Apps that run from an update folder (Discord) can show up without a valid
        // process number. The front window always knows its owner.
        var pid = front.processIdentifier
        if pid <= 0, let owner = Self.frontWindowOwner() { pid = owner }
        let app = AXUIElementCreateApplication(pid)
        var value: CFTypeRef?
        var result = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value)
        if result != .success, let owner = Self.frontWindowOwner(), owner != pid {
            pid = owner
            result = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(owner), kAXFocusedWindowAttribute as CFString, &value)
        }
        let owner = AXUIElementCreateApplication(pid)
        if result != .success || value == nil {
            // Some apps only answer for their main window.
            result = AXUIElementCopyAttributeValue(owner, kAXMainWindowAttribute as CFString, &value)
        }
        if result != .success || value == nil {
            // Or only list their windows (front one first).
            var list: CFTypeRef?
            if AXUIElementCopyAttributeValue(owner, kAXWindowsAttribute as CFString, &list) == .success,
               let first = (list as? [AXUIElement])?.first {
                value = first
                result = .success
            }
        }
        guard result == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            windowLog.notice("snap \(String(describing: placement), privacy: .public): no window for \(name, privacy: .public) (AX \(result.rawValue))")
            return
        }
        let window = value as! AXUIElement
        guard bool(window, "AXFullScreen") != true, let origin = point(window), let size = size(window),
              let primary = NSScreen.screens.first else { return }

        // The screen the window is on, in Cocoa coordinates.
        let center = CGPoint(x: origin.x + size.width / 2, y: primary.frame.height - (origin.y + size.height / 2))
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? primary
        let axTarget = Self.axRect(targetRect(placement, on: screen))
        let current = CGRect(origin: origin, size: size)

        // Same shortcut again on a window Tact placed: back to where it was.
        let key = CFHash(window)
        if let previous = previousFrames[key], previous.placement == placement,
           abs(current.minX - axTarget.minX) < 3, abs(current.minY - axTarget.minY) < 3,
           abs(current.width - axTarget.width) < 3, abs(current.height - axTarget.height) < 3 {
            previousFrames[key] = nil
            setFrame(window, previous.frame)
            return
        }
        if previousFrames[key] == nil || previousFrames[key]?.placement != placement {
            previousFrames[key] = (placement, current)
        }
        let generation = (snapGeneration[key] ?? 0) + 1
        snapGeneration[key] = generation
        lastSnap[key] = Date()
        pending[key]?.cancel()
        setFrame(window, axTarget)
        windowLog.notice("snap \(String(describing: placement), privacy: .public) \(name, privacy: .public): \(String(describing: current), privacy: .public) -> \(String(describing: axTarget), privacy: .public)")

        // Check again: some apps animate or put their own size back. Only for the
        // latest press – fast 1, 2, 1, 2 must not jump back to an older target.
        for delay in [0.15, 0.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.snapGeneration[key] == generation,
                      let o = self.point(window), let s = self.size(window) else { return }
                let now = CGRect(origin: o, size: s)
                if abs(now.minY - axTarget.minY) > 3 || abs(now.height - axTarget.height) > 3
                    || abs(now.minX - axTarget.minX) > 3 || abs(now.width - axTarget.width) > 3 {
                    windowLog.notice("snap again \(name, privacy: .public): was \(String(describing: now), privacy: .public)")
                    self.setFrame(window, axTarget)
                }
            }
        }
    }

    private func setFrame(_ window: AXUIElement, _ frame: CGRect) {
        withoutEnhancedUI(window) { setFrameNow(window, frame) }
    }

    /// Chromium and Electron apps turn on "enhanced user interface" for assistive
    /// tools, which makes them animate and often ignore new sizes. It is switched off
    /// for the moment of the change, like window managers such as Rectangle do.
    private func withoutEnhancedUI(_ window: AXUIElement, _ change: () -> Void) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success else { change(); return }
        let app = AXUIElementCreateApplication(pid)
        let attribute = "AXEnhancedUserInterface" as CFString
        let enhanced = bool(app, "AXEnhancedUserInterface") == true
        if enhanced { AXUIElementSetAttributeValue(app, attribute, kCFBooleanFalse) }
        change()
        if enhanced { AXUIElementSetAttributeValue(app, attribute, kCFBooleanTrue) }
    }

    /// As few changes as possible, so the window redraws once.
    private func setFrameNow(_ window: AXUIElement, _ frame: CGRect) {
        var position = frame.origin
        var size = frame.size
        let current = point(window)
        let moves = current.map { abs($0.x - position.x) > 0.5 || abs($0.y - position.y) > 0.5 } ?? true
        // Growing to the right or down from the same corner: size alone is enough.
        if moves, let value = AXValueCreate(.cgPoint, &position) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
        }
        // The app may have clamped the position while the window was still big.
        if moves, let now = point(window), abs(now.x - position.x) > 0.5 || abs(now.y - position.y) > 0.5,
           let value = AXValueCreate(.cgPoint, &position) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
    }

    private func fitAllWindows() {
        guard reservedHeight > 0, AXIsProcessTrusted() else { return }
        for pid in observers.keys {
            let app = AXUIElementCreateApplication(pid)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement] else { continue }
            windows.forEach(fit)
        }
    }

    /// Recent adjustments per window, so Tact never fights an app that refuses a size.
    private var recentFits: [CFHashCode: [Date]] = [:]

    /// Lines where macOS reserved room for its (hidden) Dock, in top-left coordinates.
    private var oldDockLines = Set<CGFloat>()
    private var lastVisibleMinY: CGFloat?

    /// Called every few seconds: when macOS stops reserving the old Dock's strip,
    /// windows that stopped at it are lengthened down to the Tact Dock.
    private func checkVisibleFrame() {
        guard let screen = barScreen ?? NSScreen.screens.first else { return }
        let minY = screen.visibleFrame.minY
        if let last = lastVisibleMinY, abs(last - minY) > 1 { fitAllWindows() }
        lastVisibleMinY = minY
    }

    private func fit(_ window: AXUIElement) {
        guard reservedHeight > 0, let screen = barScreen ?? NSScreen.screens.first,
              let primaryHeight = NSScreen.screens.first?.frame.height,
              !Self.skippedSubroles.contains(string(window, kAXSubroleAttribute) ?? ""),
              string(window, kAXRoleAttribute) == kAXWindowRole as String,
              bool(window, "AXFullScreen") != true,
              let origin = point(window), let size = size(window) else { return }

        // Accessibility uses top-left coordinates on the primary screen.
        let screenTop = primaryHeight - screen.frame.maxY
        let screenBottom = primaryHeight - screen.frame.minY
        let limit = screenBottom - reservedHeight
        let bottom = origin.y + size.height
        let centerX = origin.x + size.width / 2
        let onMainScreen = centerX > screen.frame.minX && centerX < screen.frame.maxX
            && origin.y + 1 >= screenTop && origin.y < screenBottom
        // A window over the whole screen, menu bar included, is full screen: leave it alone.
        if origin.y <= screenTop + 1, size.height >= screen.frame.height - 1 { return }
        guard onMainScreen, origin.y < limit - 120 else { return }

        // macOS can keep reserving the old Dock's strip after it was hidden. Window tools
        // snap to that line and leave a gap above the bar; those windows are lengthened.
        let reservedByMacOS = screen.visibleFrame.minY - screen.frame.minY
        let visibleBottom = screenBottom - reservedByMacOS
        if reservedByMacOS > 20 { oldDockLines.insert(visibleBottom.rounded()) }
        // Also windows left at that line from earlier, once macOS has let it go.
        let nearOldLine = oldDockLines.contains { abs(bottom - $0) <= 3 && $0 < limit - 3 }
        let endsAtOldDockLine = nearOldLine
        // Windows that reach down to the bottom edge (maximized, snapped) are shortened.
        let reachesUnderBar = bottom > limit + 1 && bottom >= screenBottom - 12
        guard endsAtOldDockLine || reachesUnderBar else { return }

        let key = CFHash(window)
        let now = Date()
        let recent = (recentFits[key] ?? []).filter { now.timeIntervalSince($0) < 3 }
        guard recent.count < 4 else { return }
        recentFits[key] = recent + [now]

        var newSize = CGSize(width: size.width, height: limit - origin.y)
        withoutEnhancedUI(window) {
            if let value = AXValueCreate(.cgSize, &newSize) {
                AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
            }
        }
        var pid: pid_t = 0
        AXUIElementGetPid(window, &pid)
        let name = NSRunningApplication(processIdentifier: pid)?.localizedName ?? "?"
        windowLog.notice("fit \(name, privacy: .public): bottom \(Int(bottom)) -> \(Int(limit))")
    }

    /// Panels, dialogs and the like are left as they are.
    private static let skippedSubroles: Set<String> = [
        kAXDialogSubrole as String, kAXSystemDialogSubrole as String,
        kAXFloatingWindowSubrole as String, kAXSystemFloatingWindowSubrole as String
    ]

    // MARK: Accessibility helpers

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }

    private func point(_ element: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private func size(_ element: AXUIElement) -> CGSize? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }
}

/// C callback for AXObserver. Runs on the main run loop.
private func windowGuardCallback(_ observer: AXObserver, _ element: AXUIElement, _ notification: CFString, _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let guardian = Unmanaged<WindowGuard>.fromOpaque(refcon).takeUnretainedValue()
    let moved = (notification as String) == kAXWindowMovedNotification
    MainActor.assumeIsolated { guardian.windowChanged(element, moved: moved) }
}

/// The outline that shows where a dragged window will land.
@MainActor
final class SnapPreview {
    private var panel: TactPanel?
    private var visible = false

    func show(_ rect: CGRect) {
        let panel = self.panel ?? make()
        self.panel = panel
        let frame = rect.insetBy(dx: 6, dy: 6)
        if !visible {
            visible = true
            panel.setFrame(frame.insetBy(dx: frame.width * 0.04, dy: frame.height * 0.04), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.16
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 1
        }
    }

    func hide() {
        guard visible, let panel else { return }
        visible = false
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                if !self.visible { panel.orderOut(nil) }
            }
        })
    }

    private func make() -> TactPanel {
        let panel = TactPanel(contentRect: .zero)
        panel.ignoresMouseEvents = true
        panel.level = .floating
        let view = ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.accentColor.opacity(0.12))
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.55), lineWidth: 2)
        }
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        panel.contentView = host
        return panel
    }
}
