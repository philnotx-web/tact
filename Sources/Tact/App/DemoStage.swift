import AppKit
import CoreMedia
import SwiftUI

/// What is on show while videos are recorded (TACT_DEMO=1): made-up songs with covers of
/// our own, steady numbers, a tidy Dock and desktop. Nothing personal, nobody else's
/// covers, and the same picture every time.
@MainActor
enum DemoStage {
    nonisolated static let isOn = ProcessInfo.processInfo.environment["TACT_DEMO"] == "1"

    struct Song {
        let title: String
        let artist: String
        let cover: String
        let duration: Double
        let elapsed: Double
    }

    static let songs = [
        Song(title: "Afterglow", artist: "Nightbus", cover: "cover3", duration: 214, elapsed: 74),
        Song(title: "Embers", artist: "Low Season", cover: "cover1", duration: 187, elapsed: 41),
        Song(title: "Currents", artist: "Harbor", cover: "cover2", duration: 242, elapsed: 128),
        Song(title: "Nacre", artist: "Slow Room", cover: "cover4", duration: 201, elapsed: 90)
    ]

    /// Wallpapers and covers sit next to the app: build/wallpapers.
    nonisolated static var folder: URL {
        Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("wallpapers")
    }

    static func wallpaper(_ name: String) -> URL { folder.appendingPathComponent("tact-\(name)-5120x2880.png") }

    static let apps: [String] = [
        "/System/Cryptexes/App/System/Applications/Safari.app", "/System/Applications/Mail.app", "/System/Applications/Messages.app",
        "/System/Applications/Calendar.app", "/System/Applications/Notes.app", "/System/Applications/Photos.app",
        "/System/Applications/Music.app", "/Applications/Visual Studio Code.app", "/Applications/Claude.app",
        "/System/Applications/System Settings.app"
    ]
    static let running: Set<String> = [
        "com.apple.finder", "com.apple.Safari", "com.apple.Music", "com.apple.MobileSMS", "com.microsoft.VSCode"
    ]
    /// The only app that may come and go in the Dock (the scene "quit").
    static let guest = "com.apple.calculator"
    static let badges = [
        BadgeService.Badge(name: "Mail", path: "/System/Applications/Mail.app", label: "3"),
        BadgeService.Badge(name: "Messages", path: "/System/Applications/Messages.app", label: "1")
    ]

    static func config() -> TactConfig {
        var nowPlaying = WidgetInstance(kind: .nowPlaying, surface: .dock, size: .medium)
        nowPlaying.options.progressStyle = .ring
        var volume = WidgetInstance(kind: .volume, surface: .dock, size: .medium)
        volume.options.volumeStyle = VolumeStyle.liquid.rawValue
        let claude = WidgetInstance(kind: .claudeUsage, surface: .dock)
        let crypto = WidgetInstance(kind: .crypto, surface: .dock)

        func desk(_ kind: WidgetKind, _ size: WidgetSize, _ x: Double, _ y: Double, _ set: (inout WidgetOptions) -> Void = { _ in }) -> WidgetInstance {
            var w = WidgetInstance(kind: kind, surface: .desktop, size: size)
            w.origin = CodablePoint(x: x, y: y)
            set(&w.options)
            return w
        }
        let desktop = [
            desk(.turntable, .medium, 64, 1036) { $0.recordKind = "black"; $0.noirFinish = "graphite" },
            desk(.nowPlaying, .medium, 64, 856) { $0.progressStyle = .bar },
            desk(.equalizer, .medium, 64, 676) { $0.eqStyle = EqualizerStyle.columns.rawValue; $0.eqLive = false },
            desk(.sculpture, .medium, 2152, 1036) { $0.sculptForm = "orrery" },
            desk(.habitat, .medium, 2152, 856) { $0.pets = ["cat", "dog", "bunny"] },
            desk(.claudeUsage, .small, 2152, 676),
            desk(.crypto, .small, 2332, 676)
        ]
        let scene = TactScene(name: "Work", symbol: "briefcase", widgets: [nowPlaying, volume, claude, crypto] + desktop)
        var c = TactConfig(scenes: [scene], activeSceneID: scene.id)
        c.dock.pinnedApps = apps
        c.dock.barIconSize = 84
        c.dock.barBottomGap = 14
        c.dock.barShowsRunningApps = false
        c.dock.barShowsDownloads = false
        c.dock.barShowsTrash = true
        c.dock.hideSystemDock = TactModel.shared.config.dock.hideSystemDock
        c.dock.savedAutohide = TactModel.shared.config.dock.savedAutohide
        c.dock.savedAutohideDelay = TactModel.shared.config.dock.savedAutohideDelay
        c.dock.magnify = true
        c.dock.barAnimation = .bounce
        c.general.openEditorAtLaunch = false
        c.general.hapticsEnabled = false
        c.general.appearance = .light
        c.menuBar.isEnabled = false
        c.lockClock.isEnabled = true
        // On from the start, felt more than seen; the scene "ambience" turns it up.
        c.ambience.isEnabled = true
        c.ambience.effect = .dust
        c.ambience.amount = 0.4
        c.ambience.visibility = 0.4
        c.ambience.tint = .white
        c.lockClock.date = .none
        c.lockClock.depth = false
        c.lockClock.size = 330
        c.lockClock.h24 = true
        c.lockClock.leadingZero = true
        return c
    }

    /// Your own settings, minus what must not be on a video.
    static func own(_ user: TactConfig) -> TactConfig {
        var c = user
        c.general.openEditorAtLaunch = false
        c.general.hapticsEnabled = false
        c.menuBar.isEnabled = false
        for s in c.scenes.indices {
            for w in c.scenes[s].widgets.indices where c.scenes[s].widgets[w].kind == .equalizer {
                c.scenes[s].widgets[w].options.eqLive = false       // nothing real is playing
            }
        }
        return c
    }

    /// Words of our own for the made-up songs, a line every few seconds.
    static let lyrics: [LyricLine] = [
        "Low tide, the harbor lights are thin", "I hear the water pull you in", "Every wave writes down your name",
        "And washes it away again", "Oh, let the currents carry me", "Out past the edge of what I see",
        "Blue on blue, a slower sea", "Let the currents carry me", "Salt on the window, sun on the floor",
        "Nobody waiting at the door", "I left my watch on the wooden pier", "Time doesn't matter much out here",
        "Oh, let the currents carry me", "Out past the edge of what I see", "Blue on blue, a slower sea", "Let the currents carry me"
    ].enumerated().map { LyricLine(id: $0.offset, time: 104 + Double($0.offset) * 3.4, text: $0.element) }

    /// Every clock on a video says 9:41: takes from different hours fit together, and no
    /// minute passes in the middle of a loop.
    nonisolated static func time(_ date: Date) -> Date {
        guard isOn else { return date }
        return Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: date) ?? date
    }

    /// Appointments of our own: nothing from the calendar shows on a video.
    static let events: [CalendarEventInfo] = [("Coffee with Mia", 25.0, 45.0), ("Design review", 140, 60)].map { title, start, length in
        let begins = Date().addingTimeInterval(start * 60)
        return CalendarEventInfo(id: title, title: title, start: begins, end: begins.addingTimeInterval(length * 60),
                                 location: nil, color: RGBA(hex: 0x5B8DEF), url: nil)
    }

    static let clipboard = ["https://tact.my", "Dinner on Friday, 7 pm?", "#5B4BD6"]

    static func play(_ index: Int) {
        let song = songs[index % songs.count]
        NowPlayingService.shared.demo(
            NowPlayingInfo(title: song.title, artist: song.artist, album: "", bundleID: "com.apple.Music", isPlaying: true,
                           rate: 1, duration: song.duration, elapsed: song.elapsed, timestamp: Date()),
            artwork: NSImage(contentsOf: folder.appendingPathComponent(song.cover + ".png"))
        )
    }
}

/// Notes what happens when, and where the pointer is, so that the edit can follow it.
/// Times are the host clock, the same clock the recorder stamps its pictures with.
@MainActor
final class DemoLog {
    static let shared = DemoLog()

    private var events: [[String: Any]] = []
    private var pointer: [[Double]] = []
    private var timer: Timer?
    private var screen: NSScreen?

    private static func now() -> Double { CMClockGetTime(CMClockGetHostTimeClock()).seconds }

    /// Points on the recorded screen, counted from its top left.
    private func local(_ p: NSPoint) -> [Double] {
        guard let f = screen?.frame else { return [0, 0] }
        return [Double(p.x - f.minX), Double(f.maxY - p.y)]
    }

    func begin(on screen: NSScreen) {
        events = []
        pointer = []
        self.screen = screen
        timer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.pointer.append([Self.now()] + self.local(NSEvent.mouseLocation))
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func mark(_ name: String, _ rect: NSRect? = nil) {
        var event: [String: Any] = ["t": Self.now(), "name": name]
        if let rect {
            let a = local(NSPoint(x: rect.minX, y: rect.maxY))
            event["rect"] = [a[0], a[1], Double(rect.width), Double(rect.height)]
        }
        events.append(event)
    }

    func end(_ scene: String) {
        timer?.invalidate()
        timer = nil
        guard let path = ProcessInfo.processInfo.environment["TACT_DEMO_LOG"] else { return }
        let url = URL(fileURLWithPath: path).appendingPathComponent("\(scene).json")
        let data = try? JSONSerialization.data(withJSONObject: ["events": events, "pointer": pointer])
        try? data?.write(to: url)
    }
}
