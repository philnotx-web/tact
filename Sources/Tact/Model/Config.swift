import Foundation

enum ShelfPlacement: String, Codable, CaseIterable, Identifiable {
    case besideDockRight, besideDockLeft, aboveDock, bottomLeft, bottomRight, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .besideDockRight: return "Right of the Dock"
        case .besideDockLeft: return "Left of the Dock"
        case .aboveDock: return "Above the Dock"
        case .bottomLeft: return "Bottom left corner"
        case .bottomRight: return "Bottom right corner"
        case .custom: return "Custom (⌥-drag)"
        }
    }
}

enum HapticKind: String, Codable, CaseIterable, Identifiable {
    case generic, alignment, levelChange, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .generic: return "Tap"
        case .alignment: return "Snap"
        case .levelChange: return "Step"
        case .off: return "Off"
        }
    }
}

enum NowPlayingSourceMode: String, Codable, CaseIterable, Identifiable {
    case automatic, mediaRemote, appleScript
    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .mediaRemote: return "All apps (MediaRemote)"
        case .appleScript: return "Music and Spotify only"
        }
    }
}

/// How Tact appears at the bottom of the screen.
enum DockMode: String, Codable, CaseIterable, Identifiable {
    /// Tact's own Dock: apps, widgets and the Trash in one bar.
    case bar
    /// A widget shelf next to the system Dock.
    case shelf
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bar: return "Tact Dock"
        case .shelf: return "Shelf beside the Dock"
        }
    }
}

/// How the Tact Dock appears and disappears.
enum BarAnimation: String, Codable, CaseIterable, Identifiable {
    case slide, bounce, pop, float, fade, instant
    var id: String { rawValue }
    var title: String {
        switch self {
        case .slide: return "Slide Up"
        case .bounce: return "Bounce"
        case .pop: return "Pop"
        case .float: return "Materialize"
        case .fade: return "Fade"
        case .instant: return "Instant"
        }
    }
    var symbol: String {
        switch self {
        case .slide: return "arrow.up.to.line"
        case .bounce: return "arrow.up.and.down"
        case .pop: return "plus.magnifyingglass"
        case .float: return "sparkles"
        case .fade: return "circle.lefthalf.filled"
        case .instant: return "bolt"
        }
    }
}

/// How an app's icon leaves the Dock when the app quits.
enum QuitAnimation: String, Codable, CaseIterable, Identifiable {
    case dissolve, fade, sink, shrink, instant
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dissolve: return "Dissolve"
        case .fade: return "Fade"
        case .sink: return "Sink"
        case .shrink: return "Shrink"
        case .instant: return "Instant"
        }
    }
    var symbol: String {
        switch self {
        case .dissolve: return "wind"
        case .fade: return "circle.lefthalf.filled"
        case .sink: return "arrow.down.to.line"
        case .shrink: return "arrow.down.right.and.arrow.up.left"
        case .instant: return "bolt"
        }
    }
}

struct DockSettings: Codable, Equatable {
    var mode: DockMode = .bar
    var isEnabled: Bool = true
    var placement: ShelfPlacement = .besideDockRight
    /// 0 = match the size of the system Dock icons.
    var tileSize: Double = 0
    var spacing: Double = 8
    var offsetX: Double = 0
    var offsetY: Double = 0
    var customOrigin: CodablePoint?
    var autoHide: Bool = false
    var magnify: Bool = true
    var keepAboveWindows: Bool = true
    var coverInDockIcon: Bool = true

    // Tact Dock
    var barIconSize: Double = 54
    var barShowsRunningApps: Bool = true
    var barShowsTrash: Bool = true
    var hideSystemDock: Bool = false
    /// Shorten maximized and snapped windows so they end above the Tact Dock.
    var keepWindowsClear: Bool = true
    var barAnimation: BarAnimation = .slide
    /// How an app's icon goes away when the app quits.
    var quitAnimation: QuitAnimation = .dissolve
    /// How icons in the 3D style move under the pointer and while their app starts.
    var hoverMotion: IconMotion = .sway
    var launchMotion: IconMotion = .spin
    /// ⌘0, ⌘1, ⌘2 place the front window above the Tact Dock.
    var snapShortcuts: Bool = true
    /// Dragging a window to a screen edge or corner snaps it there (above the Dock).
    var edgeSnapping: Bool = true
    /// Tact's own list of pinned apps (paths, "spacer" for a gap). nil: same as the macOS Dock.
    var pinnedApps: [String]?
    /// A stack with the newest files from Downloads, before the Trash.
    var barShowsDownloads: Bool = true
    /// The item the Downloads stack sits right after ("app:…", "widget:…", "separator:1").
    /// nil: at the end, before the Trash.
    var barStackAnchor: String?
    /// Where the Tact Dock sits: "main", "pointer" (moves to the screen where you
    /// push the pointer against the bottom edge) or a display's name.
    var barScreen: String = "main"
    /// Space between the bar and the bottom edge. The pointer still reaches the bar there.
    var barBottomGap: Double = 4
    /// The system Dock's own values from before Tact hid it.
    var savedAutohide: Bool?
    var savedAutohideDelay: Double?
    /// Saved Docks (look, apps, size) to switch between.
    var presets: [DockPreset] = []
    /// The preset picked last.
    var activePresetID: UUID?
}

extension DockSettings {
    /// Reads every key if present, so configs from older versions keep working.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let decoded = try? c.decodeIfPresent(T.self, forKey: key) { value = decoded }
        }
        read(.mode, &mode)
        read(.isEnabled, &isEnabled)
        read(.placement, &placement)
        read(.tileSize, &tileSize)
        read(.spacing, &spacing)
        read(.offsetX, &offsetX)
        read(.offsetY, &offsetY)
        customOrigin = try? c.decodeIfPresent(CodablePoint.self, forKey: .customOrigin)
        read(.autoHide, &autoHide)
        read(.magnify, &magnify)
        read(.keepAboveWindows, &keepAboveWindows)
        read(.coverInDockIcon, &coverInDockIcon)
        read(.barIconSize, &barIconSize)
        read(.barShowsRunningApps, &barShowsRunningApps)
        read(.barShowsTrash, &barShowsTrash)
        read(.hideSystemDock, &hideSystemDock)
        read(.keepWindowsClear, &keepWindowsClear)
        read(.barAnimation, &barAnimation)
        read(.quitAnimation, &quitAnimation)
        read(.hoverMotion, &hoverMotion)
        read(.launchMotion, &launchMotion)
        read(.snapShortcuts, &snapShortcuts)
        read(.edgeSnapping, &edgeSnapping)
        pinnedApps = try? c.decodeIfPresent([String].self, forKey: .pinnedApps)
        read(.barShowsDownloads, &barShowsDownloads)
        barStackAnchor = try? c.decodeIfPresent(String.self, forKey: .barStackAnchor)
        read(.barScreen, &barScreen)
        read(.barBottomGap, &barBottomGap)
        savedAutohide = try? c.decodeIfPresent(Bool.self, forKey: .savedAutohide)
        savedAutohideDelay = try? c.decodeIfPresent(Double.self, forKey: .savedAutohideDelay)
        read(.presets, &presets)
        activePresetID = try? c.decodeIfPresent(UUID.self, forKey: .activePresetID)
    }
}

struct DesktopSettings: Codable, Equatable {
    var isEnabled: Bool = true
    var snapToNeighbors: Bool = true
    var lockPositions: Bool = false
}

struct MenuBarSettings: Codable, Equatable {
    var isEnabled: Bool = true
    var showsTactIcon: Bool = true
    var showsIcons: Bool = true
    var maxLength: Int = 28
    var useStyleFont: Bool = false
}

struct GeneralSettings: Codable, Equatable {
    var appearance: AppearanceMode = .system
    var hapticsEnabled: Bool = true
    var hapticSnap: HapticKind = .alignment
    var hapticSurface: HapticKind = .levelChange
    var hapticTimer: HapticKind = .generic
    var showsInDock: Bool = true
    var openEditorAtLaunch: Bool = true
    var disabledHotKeys: [String] = []
    var nowPlayingSource: NowPlayingSourceMode = .automatic
}

struct SegmentStyles: Codable, Equatable {
    var dock = StyleOverrides()
    var desktop = StyleOverrides()
    var menuBar = StyleOverrides()

    subscript(_ surface: Surface) -> StyleOverrides {
        get {
            switch surface {
            case .dock: return dock
            case .desktop: return desktop
            case .menuBar: return menuBar
            }
        }
        set {
            switch surface {
            case .dock: dock = newValue
            case .desktop: desktop = newValue
            case .menuBar: menuBar = newValue
            }
        }
    }
}

/// Everything Tact stores. Saved as JSON in ~/Library/Application Support/Tact/config.json
struct TactConfig: Codable, Equatable {
    var version: Int = 1
    var globalStyle = StyleOverrides()
    var segmentStyles = SegmentStyles()
    var scenes: [TactScene]
    var activeSceneID: UUID
    var dock = DockSettings()
    var desktop = DesktopSettings()
    var menuBar = MenuBarSettings()
    var general = GeneralSettings()
    var importedFonts: [String] = []
    /// Looks you saved yourself.
    var savedLooks: [SavedLook] = []
    /// Little extras like the pixel cat.
    var gadgets = GadgetSettings()
    /// The lock screen clock on the desktop.
    var lockClock = LockClockSettings()
    /// Quiet motion over the wallpaper.
    var ambience = AmbienceSettings()

    static func makeDefault() -> TactConfig {
        let scenes = TactScene.defaults()
        return TactConfig(scenes: scenes, activeSceneID: scenes[0].id)
    }
}

extension TactConfig {
    /// Reads every key if present, so a config from an older version, without
    /// the newer keys, still loads instead of starting over.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            scenes: try c.decode([TactScene].self, forKey: .scenes),
            activeSceneID: try c.decode(UUID.self, forKey: .activeSceneID)
        )
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let decoded = try? c.decodeIfPresent(T.self, forKey: key) { value = decoded }
        }
        read(.version, &version)
        read(.globalStyle, &globalStyle)
        read(.segmentStyles, &segmentStyles)
        read(.dock, &dock)
        read(.desktop, &desktop)
        read(.menuBar, &menuBar)
        read(.general, &general)
        read(.importedFonts, &importedFonts)
        read(.savedLooks, &savedLooks)
        read(.gadgets, &gadgets)
        read(.lockClock, &lockClock)
        read(.ambience, &ambience)
    }
}

/// Extras that live on the desktop but are not widgets.
struct GadgetSettings: Codable, Equatable {
    /// A pixel cat that walks along the Dock.
    var cat = false
    var catCoat: CatCoat = .black
    /// Now and then it says something in a bubble.
    var catTalks = true
    /// Pixel size in points: 2, 3 or 4.
    var catSize = 3

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cat = (try? c.decodeIfPresent(Bool.self, forKey: .cat)) ?? false
        catCoat = (try? c.decodeIfPresent(CatCoat.self, forKey: .catCoat)) ?? .black
        catTalks = (try? c.decodeIfPresent(Bool.self, forKey: .catTalks)) ?? true
        catSize = (try? c.decodeIfPresent(Int.self, forKey: .catSize)) ?? 3
    }
}
