import AppKit
import Combine
import SwiftUI

/// An app shown in the Tact Dock.
struct DockApp: Identifiable, Equatable {
    /// Bundle identifier, or the app's path when it has none.
    let id: String
    let name: String
    let url: URL
    let bundleID: String?
    let isPinned: Bool
}

/// One slot of the app part of the Tact Dock.
enum DockSlot: Identifiable, Equatable {
    case app(DockApp)
    case spacer(Int)

    var id: String {
        switch self {
        case .app(let app): return "app:" + app.id
        case .spacer(let n): return "spacer:\(n)"
        }
    }
}

/// Mirrors the apps of the system Dock (Finder, pinned apps, running apps)
/// and opens, hides and quits them for the Tact Dock.
@MainActor
final class DockAppsService: ObservableObject {
    static let shared = DockAppsService()

    /// Finder, then the apps pinned in the system Dock, then other running apps.
    @Published private(set) var slots: [DockSlot] = []
    @Published private(set) var runningIDs: Set<String> = []
    @Published private(set) var frontmostID: String?
    @Published private(set) var trashIsFull = false

    private var pinned: [DockSlot] = []
    private var prefsDate: Date?
    private var iconCache: [String: NSImage] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var timer: Timer?
    private var started = false

    private static let finderID = "com.apple.finder"
    private static let finderURL = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")
    private static let dockPrefs = URL(fileURLWithPath: NSHomeDirectory())
        .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
    private static let trashURL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".Trash")

    private init() {}

    func start() {
        guard !started else { return }
        started = true
        reloadPinned()
        refreshRunning()
        refreshTrash()

        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        for name in names {
            center.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refreshRunning() }
                .store(in: &cancellables)
        }
        // The system Dock has no change notification: watch its preferences file.
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard !PowerState.shared.reduced else { return }
                self?.reloadPinnedIfChanged()
                self?.refreshTrash()
            }
        }
    }

    // MARK: Reading the system Dock

    private func reloadPinnedIfChanged() {
        let date = (try? FileManager.default.attributesOfItem(atPath: Self.dockPrefs.path))?[.modificationDate] as? Date
        guard date != prefsDate else { return }
        reloadPinned()
        refreshRunning()
    }

    private func reloadPinned() {
        prefsDate = (try? FileManager.default.attributesOfItem(atPath: Self.dockPrefs.path))?[.modificationDate] as? Date
        if let own = TactModel.shared.config.dock.pinnedApps {
            pinned = Self.slots(fromPaths: own)
            return
        }
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        let entries = (CFPreferencesCopyAppValue("persistent-apps" as CFString, domain) as? [[String: Any]]) ?? []

        var result: [DockSlot] = []
        var spacerCount = 0
        for entry in entries {
            if let type = entry["tile-type"] as? String, type.contains("spacer") {
                spacerCount += 1
                result.append(.spacer(spacerCount))
                continue
            }
            guard let tile = entry["tile-data"] as? [String: Any] else { continue }
            let bundleID = tile["bundle-identifier"] as? String
            var url: URL?
            if let file = tile["file-data"] as? [String: Any], let string = file["_CFURLString"] as? String {
                let type = file["_CFURLStringType"] as? Int ?? 15
                url = type == 0 ? URL(fileURLWithPath: string) : URL(string: string)
            }
            if url == nil || !FileManager.default.fileExists(atPath: url!.path), let bundleID {
                url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            }
            guard let url, bundleID != Self.finderID else { continue }
            let label = (tile["file-label"] as? String) ?? Self.displayName(of: url)
            result.append(.app(DockApp(id: bundleID ?? url.path, name: label, url: url, bundleID: bundleID, isPinned: true)))
        }
        pinned = result
    }

    /// Slots from Tact's own list of app paths.
    private static func slots(fromPaths paths: [String]) -> [DockSlot] {
        var result: [DockSlot] = []
        var spacers = 0
        for path in paths {
            if path == "spacer" {
                spacers += 1
                result.append(.spacer(spacers))
                continue
            }
            let url = URL(fileURLWithPath: path)
            guard FileManager.default.fileExists(atPath: path) else { continue }
            let bundleID = Bundle(url: url)?.bundleIdentifier
            guard bundleID != finderID else { continue }
            result.append(.app(DockApp(id: bundleID ?? path, name: displayName(of: url), url: url, bundleID: bundleID, isPinned: true)))
        }
        return result
    }

    // MARK: Tact's own app list

    /// The pinned apps as paths, copied from the macOS Dock the first time you change them.
    /// The order while an icon is being dragged; saved once it is let go, so
    /// every step of a drag doesn't rewrite the settings (and redraw everything
    /// that follows them).
    private var draftList: [String]?

    /// The pinned apps as they are now (paths, "spacer" for a gap), also while
    /// Tact follows the macOS Dock.
    var currentPinnedPaths: [String] { ownList }

    private var ownList: [String] {
        if let draftList { return draftList }
        if let own = TactModel.shared.config.dock.pinnedApps { return own }
        return pinned.map { slot in
            switch slot {
            case .app(let app): return app.url.path
            case .spacer: return "spacer"
            }
        }
    }

    private func save(_ list: [String]) {
        TactModel.shared.config.dock.pinnedApps = list
        pinned = Self.slots(fromPaths: list)
        refreshRunning()
    }

    func isPinned(_ app: DockApp) -> Bool {
        ownList.contains(app.url.path) || app.id == Self.finderID
    }

    /// "Keep in Dock": pins a running app, at the end or at a position among the pinned apps.
    func pin(_ app: DockApp, at index: Int? = nil) {
        var list = ownList
        list.removeAll { $0 == app.url.path }
        if let index, index <= list.count { list.insert(app.url.path, at: max(0, index)) } else { list.append(app.url.path) }
        save(list)
    }

    /// Adds an app you dropped on the Dock.
    func pin(url: URL) {
        guard url.pathExtension == "app" else { return }
        var list = ownList
        guard !list.contains(url.path), Bundle(url: url)?.bundleIdentifier != Self.finderID else { return }
        list.append(url.path)
        save(list)
    }

    func unpin(_ app: DockApp) {
        var list = ownList
        list.removeAll { $0 == app.url.path }
        save(list)
    }

    /// Moves a pinned app past its neighbour (for dragging in the Dock).
    func movePinned(_ app: DockApp, by offset: Int, saving: Bool = true) {
        var list = ownList
        guard let i = list.firstIndex(of: app.url.path), list.indices.contains(i + offset) else { return }
        list.swapAt(i, i + offset)
        if saving {
            draftList = nil
            save(list)
        } else {
            draftList = list
            pinned = Self.slots(fromPaths: list)
            refreshRunning()
        }
    }

    /// Saves the order a drag left behind.
    func commitPinnedOrder() {
        guard let list = draftList else { return }
        draftList = nil
        save(list)
    }

    /// Back to the macOS Dock's apps.
    func followMacOSDock() {
        TactModel.shared.config.dock.pinnedApps = nil
        reloadPinned()
        refreshRunning()
    }

    // MARK: Windows

    /// The process of a running app. Apps that run from an update folder (Discord)
    /// have no valid number in the app list; their windows know it.
    func pid(for app: DockApp) -> pid_t? {
        if let running = runningApp(app), running.processIdentifier > 0 { return running.processIdentifier }
        guard let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let prefix = app.url.deletingLastPathComponent().path
        let name = app.url.deletingPathExtension().lastPathComponent
        for window in windows {
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t,
                  (window[kCGWindowOwnerName as String] as? String) == name else { continue }
            var buffer = [CChar](repeating: 0, count: 4096)
            if proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 {
                let path = String(cString: buffer)
                if path.contains(".app/") && (path.hasPrefix(app.url.path) || path.contains("/\(name).app/") || path.hasPrefix(prefix)) {
                    return pid
                }
            }
        }
        return nil
    }

    struct AppWindow {
        let element: AXUIElement
        let title: String
        let minimized: Bool
    }

    /// The app's windows, for the menu (needs Accessibility).
    func windows(of app: DockApp) -> [AppWindow] {
        guard AXIsProcessTrusted(), let pid = pid(for: app) else { return [] }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else { return [] }
        return elements.compactMap { element in
            var role: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &role)
            guard (role as? String) == kAXStandardWindowSubrole as String else { return nil }
            var title: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXTitleAttribute as CFString, &title)
            var minimized: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXMinimizedAttribute as CFString, &minimized)
            let text = (title as? String).flatMap { $0.isEmpty ? nil : $0 } ?? app.name
            return AppWindow(element: element, title: text, minimized: (minimized as? NSNumber)?.boolValue ?? false)
        }
    }

    /// Brings one window to the front (un-minimizes it if needed).
    func focus(_ window: AppWindow, of app: DockApp) {
        if window.minimized {
            AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(window.element, kAXMainAttribute as CFString, kCFBooleanTrue)
        if let pid = pid(for: app), let running = NSRunningApplication(processIdentifier: pid) {
            running.activate()
        } else {
            open(app)
        }
    }

    // MARK: Files

    /// Opens dropped files with an app.
    func open(_ urls: [URL], with app: DockApp) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: app.url, configuration: configuration) { _, _ in }
    }

    /// Moves dropped files to the Trash (you can put them back from there).
    func moveToTrash(_ urls: [URL]) {
        NSWorkspace.shared.recycle(urls) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self.refreshTrash() } }
        }
    }

    static let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")

    /// The newest files in Downloads (read only when you open the stack).
    func newestDownloads(limit: Int = 15) -> [URL] {
        let keys: [URLResourceKey] = [.addedToDirectoryDateKey, .contentModificationDateKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: Self.downloadsURL, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        func date(_ url: URL) -> Date {
            let values = try? url.resourceValues(forKeys: Set(keys))
            return values?.addedToDirectoryDate ?? values?.contentModificationDate ?? .distantPast
        }
        return Array(items.sorted { date($0) > date($1) }.prefix(limit))
    }

    /// Back to the stage's own list, after a scene moved or removed apps.
    func demoReset() {
        guard DemoStage.isOn else { return }
        reloadPinned()
        refreshRunning()
    }

    private func refreshRunning() {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let ids = Set(apps.compactMap(Self.key(for:)))
        let front = NSWorkspace.shared.frontmostApplication.flatMap(Self.key(for:))

        let finder = DockApp(id: Self.finderID, name: "Finder", url: Self.finderURL, bundleID: Self.finderID, isPinned: true)
        var list: [DockSlot] = [.app(finder)] + pinned
        var known = Set(list.compactMap { slot -> String? in
            if case .app(let app) = slot { return app.id }
            return nil
        })
        let pinnedPaths = Set(pinned.compactMap { slot -> String? in
            if case .app(let app) = slot { return app.url.standardizedFileURL.path }
            return nil
        })
        if TactModel.shared.config.dock.barShowsRunningApps {
            for running in apps {
                guard let key = Self.key(for: running), !known.contains(key), !DemoStage.isOn || key == DemoStage.guest,
                      let url = running.bundleURL,
                      !pinnedPaths.contains(url.standardizedFileURL.path) else { continue }
                known.insert(key)
                let name = running.localizedName ?? Self.displayName(of: url)
                list.append(.app(DockApp(id: key, name: name, url: url, bundleID: running.bundleIdentifier, isPinned: false)))
            }
        }
        // Pinned apps match running ones by path too, for apps without a bundle id.
        var running = ids
        for slot in list {
            if case .app(let app) = slot, app.bundleID == nil,
               apps.contains(where: { $0.bundleURL?.standardizedFileURL.path == app.url.standardizedFileURL.path }) {
                running.insert(app.id)
            }
        }

        if DemoStage.isOn { running = running.intersection([DemoStage.guest]).union(DemoStage.running) }

        // Icons that come and go (an app starting or quitting) move the way the
        // Quit setting says, the rest of the Dock closes up around them. A new
        // order alone (dragging) keeps the caller's animation.
        let membership = { (list: [DockSlot]) in Set(list.map(Self.slotKey)) }
        if membership(list) != membership(slots) || running != runningIDs {
            withAnimation(TactModel.shared.config.dock.quitAnimation.animation) {
                if list != slots { slots = list }
                if running != runningIDs { runningIDs = running }
            }
        } else if list != slots {
            slots = list
        }
        if front != frontmostID { frontmostID = front }
    }

    /// Called when a setting that changes the list (running apps on/off) changes.
    func settingsChanged() {
        reloadPinned()
        refreshRunning()
    }

    private func refreshTrash() {
        // Reading ~/.Trash can be refused (privacy). Then the empty icon is shown.
        let items = (try? FileManager.default.contentsOfDirectory(atPath: Self.trashURL.path)) ?? []
        let full = items.contains { $0 != ".DS_Store" }
        if full != trashIsFull { trashIsFull = full }
    }

    private static func slotKey(_ slot: DockSlot) -> String {
        switch slot {
        case .app(let app): return "app:" + app.id
        case .spacer(let n): return "spacer:\(n)"
        }
    }

    private static func key(for app: NSRunningApplication) -> String? {
        app.bundleIdentifier ?? app.bundleURL?.path
    }

    private static func displayName(of url: URL) -> String {
        FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    // MARK: State

    func isRunning(_ app: DockApp) -> Bool {
        runningIDs.contains(app.id) || (app.bundleID != nil && runningIDs.contains(app.bundleID!))
    }

    func isHidden(_ app: DockApp) -> Bool {
        runningApp(app)?.isHidden ?? false
    }

    func icon(for app: DockApp) -> NSImage {
        if let cached = iconCache[app.url.path] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: app.url.path)
        iconCache[app.url.path] = icon
        return icon
    }

    var trashIcon: NSImage {
        let name = trashIsFull ? NSImage.trashFullName : NSImage.trashEmptyName
        return NSImage(named: name) ?? NSWorkspace.shared.icon(forFile: Self.trashURL.path)
    }

    private func runningApp(_ app: DockApp) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { running in
            if let id = app.bundleID { return running.bundleIdentifier == id }
            return running.bundleURL?.standardizedFileURL.path == app.url.standardizedFileURL.path
        }
    }

    // MARK: Actions

    /// Opens the app, or brings it to the front (with a new window if it has none).
    func open(_ app: DockApp) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: app.url, configuration: configuration) { _, _ in }
    }

    func setHidden(_ app: DockApp, _ hidden: Bool) {
        guard let running = runningApp(app) else { return }
        if hidden { running.hide() } else { running.unhide(); running.activate() }
    }

    func quit(_ app: DockApp) {
        runningApp(app)?.terminate()
    }

    func forceQuit(_ app: DockApp) {
        runningApp(app)?.forceTerminate()
    }

    /// Places Finder's Dock menu offers: the folders you open most.
    static var finderPlaces: [(title: String, url: URL)] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var places: [(String, URL)] = [
            ("Downloads", downloadsURL),
            ("Desktop", home.appendingPathComponent("Desktop")),
            ("Documents", home.appendingPathComponent("Documents")),
            ("Applications", URL(fileURLWithPath: "/Applications")),
            (home.lastPathComponent, home)
        ]
        let iCloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        if fm.fileExists(atPath: iCloud.path) { places.append(("iCloud Drive", iCloud)) }
        return places.filter { fm.fileExists(atPath: $0.1.path) }
    }

    /// Opens a folder in a Finder window and brings Finder to the front.
    func openInFinder(_ url: URL) {
        NSWorkspace.shared.open(url)
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
    }

    func showInFinder(_ app: DockApp) {
        NSWorkspace.shared.activateFileViewerSelecting([app.url])
    }

    func openTrash() {
        NSWorkspace.shared.open(Self.trashURL)
    }
}

/// Hides the system Dock while the Tact Dock replaces it, and brings it back.
/// The Dock's own auto-hide is turned on with a very long delay, so it never
/// slides in. The user's previous values are kept and restored.
@MainActor
enum SystemDock {
    private static let domain = "com.apple.dock" as CFString
    private static let hiddenDelay = 1000.0

    private static func value(_ key: String) -> Any? {
        CFPreferencesAppSynchronize(domain)
        return CFPreferencesCopyAppValue(key as CFString, domain)
    }

    /// Writes through /usr/bin/defaults: the Dock picks up values written this way
    /// at its next start. Values set with CFPreferences from here reach it much later.
    private static func write(_ key: String, bool value: Bool) {
        run("/usr/bin/defaults", ["write", "com.apple.dock", key, "-bool", value ? "true" : "false"])
    }

    private static func write(_ key: String, float value: Double?) {
        if let value {
            run("/usr/bin/defaults", ["write", "com.apple.dock", key, "-float", String(value)])
        } else {
            run("/usr/bin/defaults", ["delete", "com.apple.dock", key])
        }
    }

    /// True when the system Dock is hidden the way Tact hides it.
    static var isHiddenByTact: Bool {
        let autohide = value("autohide") as? Bool ?? false
        let delay = (value("autohide-delay") as? NSNumber)?.doubleValue ?? 0
        return autohide && delay >= hiddenDelay - 1
    }

    static func hide(saving settings: inout DockSettings) {
        guard !isHiddenByTact else { return }
        if settings.savedAutohide == nil {
            settings.savedAutohide = value("autohide") as? Bool ?? false
            settings.savedAutohideDelay = (value("autohide-delay") as? NSNumber)?.doubleValue
        }
        write("autohide", bool: true)
        write("autohide-delay", float: hiddenDelay)
        restartDock(waiting: false)
    }

    /// The system Dock's own auto-hide, read fresh. The screen's visible frame
    /// can keep reserving the Dock's strip for a while after it starts hiding.
    static var autohideIsOn: Bool {
        value("autohide") as? Bool ?? false
    }

    /// Restores the values saved by `hide`. Does nothing if Tact didn't hide the Dock.
    /// `waiting` blocks until the Dock has restarted, for use while Tact quits.
    static func restore(from settings: DockSettings, waiting: Bool = false) {
        guard isHiddenByTact else { return }
        write("autohide", bool: settings.savedAutohide ?? false)
        write("autohide-delay", float: settings.savedAutohideDelay)
        restartDock(waiting: waiting)
    }

    /// Restarts the Dock so it reads its settings again. A Dock restarted right
    /// after the write can still see the old values, so this waits a moment first.
    private static func restartDock(waiting: Bool) {
        let delay = 0.3
        if waiting {
            Thread.sleep(forTimeInterval: delay)
            killDock()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            killDock()
        }
    }

    private nonisolated static func killDock() {
        run("/usr/bin/killall", ["Dock"])
    }

    private nonisolated static func run(_ tool: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}
