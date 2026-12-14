import Foundation
import CoreGraphics

/// The three parts of Tact that can be configured separately.
enum Surface: String, Codable, CaseIterable, Identifiable {
    case dock, desktop, menuBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dock: return "Dock"
        case .desktop: return "Desktop"
        case .menuBar: return "Menu bar"
        }
    }

    var symbol: String {
        switch self {
        case .dock: return "dock.rectangle"
        case .desktop: return "square.grid.2x2"
        case .menuBar: return "menubar.rectangle"
        }
    }

    var index: Int { Surface.allCases.firstIndex(of: self) ?? 0 }
}

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case nowPlaying, clock, nextEvent, battery, focusTimer, note
    case crypto, claudeUsage, unread, equalizer
    case weather, clipboard, fileShelf, system
    case volume

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nowPlaying: return "Now Playing"
        case .clock: return "Clock"
        case .nextEvent: return "Next Event"
        case .battery: return "Battery"
        case .focusTimer: return "Focus Timer"
        case .note: return "Note"
        case .crypto: return "Crypto"
        case .claudeUsage: return "Claude Limits"
        case .unread: return "Unread"
        case .equalizer: return "Equalizer"
        case .weather: return "Weather"
        case .clipboard: return "Clipboard"
        case .fileShelf: return "File Shelf"
        case .system: return "System"
        case .volume: return "Volume"
        }
    }

    var symbol: String {
        switch self {
        case .nowPlaying: return "music.note"
        case .clock: return "clock"
        case .nextEvent: return "calendar"
        case .battery: return "battery.75"
        case .focusTimer: return "timer"
        case .note: return "note.text"
        case .crypto: return "bitcoinsign.circle"
        case .claudeUsage: return "sparkle"
        case .unread: return "bell.badge"
        case .equalizer: return "waveform"
        case .weather: return "cloud.sun"
        case .clipboard: return "doc.on.clipboard"
        case .fileShelf: return "tray"
        case .system: return "cpu"
        case .volume: return "speaker.wave.2"
        }
    }

    var blurb: String {
        switch self {
        case .nowPlaying: return "Music and videos from any app, with cover and controls."
        case .clock: return "Time, date and how much of the day is left."
        case .nextEvent: return "Countdown to your next meeting."
        case .battery: return "Charge, power source and time remaining."
        case .focusTimer: return "A calm countdown for focused work."
        case .note: return "A scratchpad that's always one click away."
        case .crypto: return "Bitcoin and other coins, with the last 24 hours."
        case .claudeUsage: return "Your Claude 5-hour and weekly limits."
        case .unread: return "Unread badges from Discord, WhatsApp, Mail and more."
        case .equalizer: return "A spectrum that dances while music plays."
        case .weather: return "Now and the next days, for the city you choose."
        case .clipboard: return "The last texts you copied, one click to copy again."
        case .fileShelf: return "Park files here and drag them out later."
        case .system: return "CPU, memory and network at a glance."
        case .volume: return "The sound, as a slider, steps or a knob, and a volume for each app that plays."
        }
    }
}

enum WidgetSize: String, Codable, CaseIterable, Identifiable {
    case small, medium

    var id: String { rawValue }

    func title(on surface: Surface) -> String {
        switch surface {
        case .dock: return self == .small ? "Square" : "Wide"
        case .desktop, .menuBar: return self == .small ? "Small" : "Medium"
        }
    }

    /// Size of the widget body on the desktop (Apple's widget proportions).
    var desktopSize: CGSize {
        self == .small ? CGSize(width: 164, height: 164) : CGSize(width: 344, height: 164)
    }
}

enum ProgressStyle: String, Codable, CaseIterable, Identifiable {
    case bar, ring, hidden
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bar: return "Bar"
        case .ring: return "Ring"
        case .hidden: return "Hidden"
        }
    }
}

/// Options that only some widget kinds use.
struct WidgetOptions: Codable, Equatable {
    var noteText: String?
    var clockSeconds: Bool?
    var clock24h: Bool?
    var timerMinutes: Int?
    var progressStyle: ProgressStyle?
    var showsAppIcon: Bool?
    /// CoinGecko ids, first one is the main coin.
    var cryptoCoins: [String]?
    /// eur, usd, chf …
    var currency: String?
    var eqStyle: String?
    /// slider, steps or knob (`VolumeStyle`).
    var volumeStyle: String?
    /// What a volume widget changes: nil for the whole Mac, else an app's bundle id.
    var volumeTarget: String?
    /// Follow the real sound (needs "System Audio Recording"). Off: a simulated beat.
    var eqLive: Bool?
    var weatherCity: String?
    var shelfFiles: [String]?
}

struct CodablePoint: Codable, Equatable {
    var x: Double
    var y: Double
}

struct WidgetInstance: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var kind: WidgetKind
    var surface: Surface
    var size: WidgetSize = .small
    var isEnabled: Bool = true
    /// Bottom-left origin of the widget body in screen coordinates (desktop only).
    var origin: CodablePoint?
    var style: StyleOverrides = StyleOverrides()
    var options: WidgetOptions = WidgetOptions()
    /// Dock only: the item this widget sits right after ("app:…" or "spacer:…").
    /// nil: with the other widgets after the apps.
    var dockAnchor: String?
}

/// A scene remembers which widgets live where.
struct TactScene: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var symbol: String
    var widgets: [WidgetInstance]

    static func defaults() -> [TactScene] {
        let work = TactScene(name: "Work", symbol: "briefcase", widgets: [
            WidgetInstance(kind: .nowPlaying, surface: .dock, size: .medium),
            WidgetInstance(kind: .nextEvent, surface: .dock),
            WidgetInstance(kind: .focusTimer, surface: .dock),
            WidgetInstance(kind: .battery, surface: .dock),
            WidgetInstance(kind: .clock, surface: .desktop),
            WidgetInstance(kind: .nextEvent, surface: .desktop, size: .medium),
            WidgetInstance(kind: .note, surface: .desktop),
            WidgetInstance(kind: .nowPlaying, surface: .menuBar),
            WidgetInstance(kind: .nextEvent, surface: .menuBar)
        ])
        let evening = TactScene(name: "Evening", symbol: "moon", widgets: [
            WidgetInstance(kind: .nowPlaying, surface: .dock, size: .medium),
            WidgetInstance(kind: .clock, surface: .dock),
            WidgetInstance(kind: .nowPlaying, surface: .desktop, size: .medium),
            WidgetInstance(kind: .clock, surface: .desktop),
            WidgetInstance(kind: .nowPlaying, surface: .menuBar)
        ])
        let present = TactScene(name: "Present", symbol: "rectangle.on.rectangle", widgets: [])
        return [work, evening, present]
    }
}
