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
    case nowPlaying, lyrics, clock, nextEvent, battery, focusTimer, note
    case crypto, claudeUsage, unread, equalizer
    case weather, clipboard, fileShelf, system
    case volume
    case turntable, bigClock
    case habitat
    case wallClock
    case sculpture

    var id: String { rawValue }

    /// Offered when adding a widget. The wallpaper clock is the clock element now.
    var isAddable: Bool { self != .wallClock }

    /// Drawn without a card behind it on the desktop: the widget is the object itself.
    var isFreestanding: Bool { self == .turntable || self == .bigClock || self == .wallClock || self == .sculpture }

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
        case .turntable: return "Turntable"
        case .bigClock: return "Big Clock"
        case .habitat: return "Pets"
        case .wallClock: return "Wallpaper Clock"
        case .sculpture: return "Sculpture"
        case .lyrics: return "Lyrics"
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
        case .turntable: return "opticaldisc"
        case .bigClock: return "clock.fill"
        case .habitat: return "pawprint.fill"
        case .wallClock: return "lock.display"
        case .sculpture: return "cube.transparent"
        case .lyrics: return "quote.bubble"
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
        case .volume: return "The sound, as a slider, a fader, a hi-fi knob, liquid, marbles and more, and a volume for each app that plays."
        case .turntable: return "What plays, on a record that turns. The arm follows the song."
        case .lyrics: return "The words of the song that plays, line by line as they are sung."
        case .bigClock: return "The time in tubes of light, big, right on your wallpaper."
        case .habitat: return "A small meadow with a cottage where your pets live: cat, dog, bunny, chick and Claude."
        case .sculpture: return "A 3D object for your desk: a drop that beats with the music, a knot, or an orrery that tells the time."
        case .wallClock: return "The lock screen clock: tall glass figures behind the subject of your wallpaper."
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
    /// slider, fader, hifi, liquid … (`VolumeStyle`).
    var volumeStyle: String?
    /// The colours it runs through (`VolumeColour`); nil: the theme's.
    var volumeColour: String?
    /// What a volume widget changes: nil for the whole Mac, else an app's bundle id.
    var volumeTarget: String?
    /// Follow the real sound (needs "System Audio Recording"). Off: a simulated beat.
    var eqLive: Bool?
    var weatherCity: String?
    var shelfFiles: [String]?
    /// graphite, prism or light (`NoirFinish`), for the turntable and the big clock.
    var noirFinish: String?
    /// black or picture (`RecordKind`).
    var recordKind: String?
    /// Big clock: the weekday and date under the time.
    var clockDate: Bool?
    /// Who lives in the pen (`PetKind`).
    var pets: [String]?
    /// Pets: "model" (3D, default) or "pixel".
    var petLook: String?
    /// Turntable: "widget" sits on the widget's surface (default), "noir" brings its own black plinth.
    var deckPlinth: String?
    /// Wallpaper clock: figures of Liquid Glass (else solid white).
    var wallGlass: Bool?
    /// Wallpaper clock: the wallpaper's subject stands in front of the time.
    var clockDepth: Bool?
    /// Sculpture: drop, knot or orrery (`SculptForm`), its material (`SculptMaterial`) and colour.
    var sculptForm: String?
    var sculptMaterial: String?
    var sculptColor: RGBA?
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

extension WidgetInstance {
    /// Drawn without the widget's surface behind it. The turntable sits on the surface
    /// like every other widget, unless it has its own black plinth. The pets' pen is a
    /// block of meadow of its own, unless it is drawn in pixels.
    var isFreestanding: Bool {
        switch kind {
        case .turntable: return options.deckPlinth == "noir"
        case .habitat: return options.petLook != "pixel"
        default: return kind.isFreestanding
        }
    }

    /// How wide its tile in the Dock is. A line of a song needs more room than most.
    func tileWidth(_ side: CGFloat) -> CGFloat {
        guard size == .medium else { return side }
        return kind == .lyrics ? (side * 3.2).rounded() : ShelfMetrics.wideWidth(side)
    }

    /// Size of the widget body on the desktop.
    var desktopSize: CGSize {
        switch kind {
        case .sculpture:
            return size == .small ? CGSize(width: 164, height: 164) : CGSize(width: 344, height: 344)
        case .turntable:
            // On the widget grid: a small square, or two rows tall like a large widget.
            return size == .small ? CGSize(width: 164, height: 164) : CGSize(width: 344, height: 344)
        case .lyrics:
            // A large square, or like the full-screen player: cover and words side by side.
            return size == .small ? CGSize(width: 344, height: 344) : CGSize(width: 704, height: 344)
        case .bigClock:
            return BigClockMetrics(digitHeight: size == .small ? 104 : 190, date: options.clockDate ?? true).size
        case .wallClock:
            return WallClockMetrics(fontSize: WallClockMetrics.fontSize(for: size), date: options.clockDate ?? true).size
        default:
            return size.desktopSize
        }
    }
}

/// Room the big clock needs: four digits and a colon in tubes, and the date line.
struct BigClockMetrics {
    let digitHeight: CGFloat
    let date: Bool

    var tube: CGFloat { (digitHeight * 0.165).rounded() }
    /// Around the digits, for their light and shadow.
    var pad: CGFloat { (tube * 1.1).rounded() }
    var dateSize: CGFloat { max(11, (digitHeight * 0.085).rounded()) }
    var dateGap: CGFloat { (digitHeight * 0.16).rounded() }
    var digitsWidth: CGFloat {
        let h = digitHeight
        return 4 * h * 0.58 + h * 0.26 + 4 * h * 0.17
    }
    var size: CGSize {
        CGSize(width: (digitsWidth + pad * 2).rounded(),
               height: (digitHeight + pad * 2 + (date ? dateGap + dateSize : 0)).rounded())
    }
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
