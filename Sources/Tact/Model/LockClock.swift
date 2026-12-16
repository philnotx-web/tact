import AppKit
import SwiftUI

// MARK: - The lock screen clock
//
// Its own element on the desktop, not a widget: a large clock like the one on the
// iPhone lock screen, with everything the iPhone lets you change. Font (Classic,
// Rounded, Serif, Mono or any font on the Mac), weight and width on a slider, size,
// Glass, Solid or Vibrant with any colour and opacity, numerals, the date line above,
// a line of information below, alignment, and the subject of the wallpaper in front.

enum LockClockFont: String, Codable, CaseIterable, Identifiable {
    case classic, rounded, serif, mono, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: return "Classic"
        case .rounded: return "Rounded"
        case .serif: return "Serif"
        case .mono: return "Mono"
        case .custom: return "More"
        }
    }

    var design: NSFontDescriptor.SystemDesign {
        switch self {
        case .classic, .custom: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .mono: return .monospaced
        }
    }

    /// SF Pro can be stretched from compressed to expanded; the others keep their width.
    var hasWidth: Bool { self == .classic }
}

enum LockClockFinish: String, Codable, CaseIterable, Identifiable {
    /// Figures of Liquid Glass that refract the wallpaper.
    case glass
    /// One colour, as opaque as you like.
    case solid
    /// A colour taken from the wallpaper that glows on it.
    case vibrant

    var id: String { rawValue }
    var title: String {
        switch self {
        case .glass: return "Glass"
        case .solid: return "Solid"
        case .vibrant: return "Vibrant"
        }
    }
}

enum LockClockDate: String, Codable, CaseIterable, Identifiable {
    case full, short, weekday, date, none

    var id: String { rawValue }
    var title: String {
        switch self {
        case .full: return "Weekday and date"
        case .short: return "Short"
        case .weekday: return "Weekday"
        case .date: return "Date"
        case .none: return "None"
        }
    }

    @MainActor
    func text(_ when: Date) -> String? {
        switch self {
        case .full: return "\(Fmt.weekday(when)) \(Fmt.longDate(when))"
        case .short: return "\(Fmt.shortWeekday(when)) \(Fmt.dayMonth(when))"
        case .weekday: return Fmt.weekday(when)
        case .date: return Fmt.longDate(when)
        case .none: return nil
        }
    }
}

enum LockClockInfo: String, Codable, CaseIterable, Identifiable {
    case none, nowPlaying, nextEvent, battery

    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Nothing"
        case .nowPlaying: return "Now Playing"
        case .nextEvent: return "Next Event"
        case .battery: return "Battery"
        }
    }
    var symbol: String {
        switch self {
        case .none: return "minus"
        case .nowPlaying: return "music.note"
        case .nextEvent: return "calendar"
        case .battery: return "battery.75"
        }
    }
}

enum LockClockNumerals: String, Codable, CaseIterable, Identifiable {
    case western, arabic, devanagari, bengali

    var id: String { rawValue }
    /// How 1, 2, 3 look in this system, for the picker.
    var sample: String { convert("123") }
    var title: String {
        switch self {
        case .western: return "Western"
        case .arabic: return "Arabic"
        case .devanagari: return "Devanagari"
        case .bengali: return "Bengali"
        }
    }

    private var zero: UInt32? {
        switch self {
        case .western: return nil
        case .arabic: return 0x0660
        case .devanagari: return 0x0966
        case .bengali: return 0x09E6
        }
    }

    func convert(_ text: String) -> String {
        guard let zero else { return text }
        return String(text.unicodeScalars.map { scalar -> Character in
            guard let digit = Int(String(scalar)), scalar.isASCII, let mapped = Unicode.Scalar(zero + UInt32(digit)) else { return Character(scalar) }
            return Character(mapped)
        })
    }
}

enum LockClockAlignment: String, Codable, CaseIterable, Identifiable {
    case leading, center, trailing

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .leading: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .trailing: return "text.alignright"
        }
    }
    var horizontal: HorizontalAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
    var frame: Alignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

struct LockClockSettings: Codable, Equatable {
    var isEnabled = false
    var font: LockClockFont = .classic
    /// For `.custom`: a font family on this Mac.
    var family: String?
    /// 0 is ultralight, 1 is black.
    var weight = 0.18
    /// 0 is compressed, 1 is expanded (Classic only).
    var width = 0.2
    /// Point size of the figures.
    var size = 220.0
    var finish: LockClockFinish = .glass
    var color = RGBA(hex: 0xFFFFFF)
    var opacity = 0.92
    /// The subject of the wallpaper in front of the time.
    var depth = true
    var date: LockClockDate = .full
    var info: LockClockInfo = .none
    var numerals: LockClockNumerals = .western
    /// nil: like the Mac.
    var h24: Bool?
    var leadingZero = false
    var alignment: LockClockAlignment = .center
    /// Bottom left of the clock on screen; nil: centred near the top of the main screen.
    var origin: CodablePoint?

    static let sizes: ClosedRange<Double> = 60...640

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LockClockSettings()
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        isEnabled = read(.isEnabled, d.isEnabled)
        font = read(.font, d.font)
        family = read(.family, d.family)
        weight = read(.weight, d.weight)
        width = read(.width, d.width)
        size = read(.size, d.size)
        finish = read(.finish, d.finish)
        color = read(.color, d.color)
        opacity = read(.opacity, d.opacity)
        depth = read(.depth, d.depth)
        date = read(.date, d.date)
        info = read(.info, d.info)
        numerals = read(.numerals, d.numerals)
        h24 = read(.h24, d.h24)
        leadingZero = read(.leadingZero, d.leadingZero)
        alignment = read(.alignment, d.alignment)
        origin = read(.origin, d.origin)
    }
}

// MARK: - Type and measures

extension LockClockSettings {
    /// The font of the figures (or, smaller and bolder, of the lines above and below).
    func nsFont(size: CGFloat, weightBoost: Double = 0) -> NSFont {
        let w = min(1, max(0, weight + weightBoost))
        if font == .custom, let family,
           let custom = NSFontManager.shared.font(withFamily: family, traits: [], weight: Int(1 + w * 13), size: size) {
            return custom
        }
        var descriptor = NSFont.systemFont(ofSize: size).fontDescriptor
        if let designed = descriptor.withDesign(font.design) { descriptor = designed }
        var traits: [NSFontDescriptor.TraitKey: Any] = [.weight: -0.8 + w * 1.42]
        if font.hasWidth { traits[.width] = -0.3 + width * 0.5 }
        descriptor = descriptor.addingAttributes([.traits: traits])
        return NSFont(descriptor: descriptor, size: size) ?? NSFont.systemFont(ofSize: size, weight: .thin)
    }

    var timeFont: NSFont { nsFont(size: CGFloat(size)) }
    var lineSize: CGFloat { max(12, (CGFloat(size) * 0.085).rounded()) }
    var lineFont: NSFont { nsFont(size: lineSize, weightBoost: 0.4) }

    @MainActor
    func time(_ date: Date) -> String {
        var text = Fmt.clock(date, seconds: false, h24: h24)
        if leadingZero, let colon = text.firstIndex(of: ":"), text.distance(from: text.startIndex, to: colon) == 1 { text = "0" + text }
        return numerals.convert(text)
    }

    /// Everything the clock needs room for.
    var layoutSize: CGSize {
        let time = (numerals.convert("88:88") as NSString).size(withAttributes: [.font: timeFont])
        let line = ("Wednesday 30 September" as NSString).size(withAttributes: [.font: lineFont])
        let pad = (CGFloat(size) * 0.06).rounded()
        var height = ceil(time.height)
        if date != .none { height += ceil(line.height) }
        if info != .none { height += ceil(line.height) + lineSize * 0.4 }
        return CGSize(width: ceil(max(time.width, date == .none && info == .none ? 0 : line.width)) + pad * 2, height: height + pad * 2)
    }

    var padding: CGFloat { (CGFloat(size) * 0.06).rounded() }
}

// MARK: - Moving over from the widget

extension TactModel {
    /// The wallpaper clock used to be a widget. It becomes the clock element, where it was.
    @discardableResult
    func adoptWallpaperClockWidgets() -> Bool {
        var found: WidgetInstance?
        for s in config.scenes.indices {
            if let widget = config.scenes[s].widgets.first(where: { $0.kind == .wallClock }) { found = found ?? widget }
            config.scenes[s].widgets.removeAll { $0.kind == .wallClock }
        }
        guard let widget = found else { return false }
        var clock = config.lockClock
        clock.isEnabled = true
        clock.size = widget.size == .small ? 150 : 270
        clock.origin = widget.origin
        clock.depth = widget.options.clockDepth ?? true
        clock.finish = (widget.options.wallGlass ?? true) ? .glass : .solid
        clock.h24 = widget.options.clock24h
        if widget.options.clockDate == false { clock.date = .none }
        config.lockClock = clock
        return true
    }
}

extension RGBA {
    /// The colour as 0xRRGGBB, for comparing with a swatch.
    var hexValue: UInt32 {
        func byte(_ v: Double) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return byte(r) << 16 | byte(g) << 8 | byte(b)
    }
}
