import AppKit

/// Estimates where the system Dock is, using the Dock's own preferences.
/// macOS has no public API for the Dock's frame, so placement can be
/// fine-tuned with the offset sliders or by ⌥-dragging the shelf.
@MainActor
enum DockGeometry {
    struct Info {
        var isBottom: Bool
        var tileSize: CGFloat
        var autohide: Bool
        var estimatedWidth: CGFloat
        /// Height of the strip at the bottom of the screen the Dock reserves.
        var bandHeight: CGFloat
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: "com.apple.dock") }

    static func current(screen: NSScreen) -> Info {
        let d = defaults
        let orientation = d?.string(forKey: "orientation") ?? "bottom"
        let storedTile = CGFloat(d?.double(forKey: "tilesize") ?? 0)
        let tileSize = storedTile > 0 ? storedTile : 48
        let autohide = d?.bool(forKey: "autohide") ?? false

        let apps = (d?.array(forKey: "persistent-apps") as? [[String: Any]]) ?? []
        let others = (d?.array(forKey: "persistent-others") ?? []).count
        let showRecents = (d?.object(forKey: "show-recents") as? Bool) ?? true

        var persistentIDs = Set<String>()
        for app in apps {
            if let tile = app["tile-data"] as? [String: Any], let id = tile["bundle-identifier"] as? String {
                persistentIDs.insert(id)
            }
        }
        let running = NSWorkspace.shared.runningApplications.filter { app in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier else { return false }
            return !persistentIDs.contains(id) && id != "com.apple.finder"
        }.count
        let recents = showRecents ? min((d?.array(forKey: "recent-apps") ?? []).count, 3) : 0

        let count = apps.count + others + running + recents + 2 // Finder + Trash
        let separators: CGFloat = (running + recents) > 0 ? 2 : 1
        let width = CGFloat(count) * (tileSize + 4) + separators * 14 + 16
        let band = max(0, screen.visibleFrame.minY - screen.frame.minY)

        return Info(isBottom: orientation == "bottom", tileSize: tileSize, autohide: autohide, estimatedWidth: width, bandHeight: band)
    }

    /// Free width on each side of a bottom Dock, or nil when the Dock is on a side edge.
    static func sideSpace(screen: NSScreen) -> CGFloat? {
        let dock = current(screen: screen)
        guard dock.isBottom else { return nil }
        return (screen.frame.width - dock.estimatedWidth) / 2 - 14
    }

    /// A shelf tile size that visually matches the Dock icons.
    static func matchingTileSide() -> CGFloat {
        let stored = CGFloat(defaults?.double(forKey: "tilesize") ?? 0)
        let base = stored > 0 ? stored : 48
        return min(max((base - 4).rounded(), 36), 96)
    }
}
