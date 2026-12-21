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
    /// Two colours running into each other.
    case gradient
    /// Real bodies: every figure is modelled, lit and turns to the pointer.
    case sculpted

    var id: String { rawValue }
    var title: String {
        switch self {
        case .glass: return "Glass"
        case .solid: return "Solid"
        case .vibrant: return "Vibrant"
        case .gradient: return "Gradient"
        case .sculpted: return "3D"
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
    /// Neither dragging nor pinching moves or resizes it.
    var locked = false
    var gradientStart = RGBA(hex: 0xFF9A5A)
    var gradientEnd = RGBA(hex: 0xFF3F81)
    /// Direction of the gradient in degrees: 90 runs from top to bottom.
    var gradientAngle = 90.0
    /// A living texture inside the digits.
    var texture: ClockTexture = .none
    /// How strongly the texture shows: 1 covers the colour completely.
    var textureStrength = 1.0
    var textureSpeed = 0.45
    /// How soft the edges of the digits are: 0 crisp, 1 blurred.
    var softness = 0.2
    /// Light from above and shade below inside the digits, and a soft glow behind them.
    var dimension = true
    /// 3D: what the figures are made of, how far they bulge, how swollen their strokes are,
    /// one colour or two, and whether they turn to the pointer.
    var sculptMaterial: SculptMaterial = .nacre
    var sculptDepth = 0.5
    var sculptFullness = 0.0
    var sculptTwoColors = false
    var sculptFollows = true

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
        locked = read(.locked, d.locked)
        gradientStart = read(.gradientStart, d.gradientStart)
        gradientEnd = read(.gradientEnd, d.gradientEnd)
        gradientAngle = read(.gradientAngle, d.gradientAngle)
        texture = read(.texture, d.texture)
        textureStrength = read(.textureStrength, d.textureStrength)
        textureSpeed = read(.textureSpeed, d.textureSpeed)
        softness = read(.softness, d.softness)
        dimension = read(.dimension, d.dimension)
        sculptMaterial = read(.sculptMaterial, d.sculptMaterial)
        sculptDepth = read(.sculptDepth, d.sculptDepth)
        sculptFullness = read(.sculptFullness, d.sculptFullness)
        sculptTwoColors = read(.sculptTwoColors, d.sculptTwoColors)
        sculptFollows = read(.sculptFollows, d.sculptFollows)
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

// MARK: - Gradients and styles

struct ClockGradient: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let start: UInt32
    let end: UInt32

    static let presets: [ClockGradient] = [
        ClockGradient(name: "Sunset", start: 0xFFB36B, end: 0xFF3F81),
        ClockGradient(name: "Peach", start: 0xFFE0B5, end: 0xFD6585),
        ClockGradient(name: "Fire", start: 0xF9D423, end: 0xF83600),
        ClockGradient(name: "Gold", start: 0xFFF1B8, end: 0xC8A24B),
        ClockGradient(name: "Mint", start: 0xF9F586, end: 0x96FBC4),
        ClockGradient(name: "Aurora", start: 0x38F9D7, end: 0x43E97B),
        ClockGradient(name: "Ocean", start: 0x00F2FE, end: 0x4FACFE),
        ClockGradient(name: "Ice", start: 0xFFFFFF, end: 0xA6C8FF),
        ClockGradient(name: "Lavender", start: 0xE2D1FF, end: 0x7F7FD5),
        ClockGradient(name: "Berry", start: 0xFF6A88, end: 0x8E2DE2),
        ClockGradient(name: "Neon", start: 0x00E5FF, end: 0xFF2BD6),
        ClockGradient(name: "Mono", start: 0xFFFFFF, end: 0x8E8E93)
    ]
}

extension LockClockSettings {
    /// The fill of a gradient, running in its direction.
    var gradient: LinearGradient {
        let a = gradientAngle * .pi / 180
        let dx = cos(a) / 2, dy = sin(a) / 2
        // Eased in between, so the colours melt into each other instead of meeting in a straight ramp.
        let start = NSColor(srgbRed: gradientStart.r, green: gradientStart.g, blue: gradientStart.b, alpha: 1)
        let end = NSColor(srgbRed: gradientEnd.r, green: gradientEnd.g, blue: gradientEnd.b, alpha: 1)
        let stops = (0...8).map { i -> Gradient.Stop in
            let x = CGFloat(i) / 8
            let k = x * x * (3 - 2 * x)
            return .init(color: Color(nsColor: start.blended(withFraction: k, of: end) ?? start), location: x)
        }
        return LinearGradient(stops: stops,
                              startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                              endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}

/// Ready-made looks for the clock, like the Lock Screen gallery: font, weight, width and colour in one go.
struct ClockStyle: Identifiable {
    var id: String { name }
    let name: String
    let apply: (inout LockClockSettings) -> Void

    private static func make(_ name: String, font: LockClockFont, weight: Double, width: Double = 0.2,
                             finish: LockClockFinish, color: UInt32 = 0xFFFFFF, gradient: ClockGradient? = nil,
                             angle: Double = 90) -> ClockStyle {
        ClockStyle(name: name) { s in
            s.font = font
            s.family = nil
            s.weight = weight
            s.width = width
            s.finish = finish
            s.color = RGBA(hex: color)
            s.opacity = finish == .glass ? s.opacity : 0.95
            if let gradient {
                s.gradientStart = RGBA(hex: gradient.start)
                s.gradientEnd = RGBA(hex: gradient.end)
                s.gradientAngle = angle
            }
        }
    }

    /// Figures with a body.
    private static func body(_ name: String, _ material: SculptMaterial, font: LockClockFont = .rounded, weight: Double,
                             width: Double = 0.2, color: UInt32 = 0xFFFFFF, to second: UInt32? = nil,
                             depth: Double = 0.5, fullness: Double = 0) -> ClockStyle {
        ClockStyle(name: name) { s in
            s.font = font
            s.family = nil
            s.weight = weight
            s.width = width
            s.finish = .sculpted
            s.opacity = 1
            s.sculptMaterial = material
            s.sculptDepth = depth
            s.sculptFullness = fullness
            s.color = RGBA(hex: color)
            s.sculptTwoColors = second != nil
            if let second {
                s.gradientStart = RGBA(hex: color)
                s.gradientEnd = RGBA(hex: second)
                s.gradientAngle = 90
            }
        }
    }

    static func gradient(_ name: String) -> ClockGradient { ClockGradient.presets.first { $0.name == name }! }

    static let all: [ClockStyle] = [
        body("Pearl", .nacre, weight: 0.74, color: 0xF7F4F2),
        body("Abalone", .nacre, weight: 0.74, color: 0x161B26),
        body("Chrome", .metal, font: .classic, weight: 0.6, width: 0.45, color: 0xF1F2F4),
        body("Balloon", .porcelain, weight: 0.9, color: 0xFF7A45, to: 0xFF3D7F, depth: 0.7, fullness: 0.35),
        body("Jelly", .jelly, weight: 0.8, color: 0x59C2FF, to: 0x9B6BFF, depth: 0.6, fullness: 0.15),
        body("Crystal", .glass, font: .classic, weight: 0.55, width: 0.3),
        make("Glass", font: .classic, weight: 0.18, width: 0.2, finish: .glass),
        make("Tall", font: .classic, weight: 0.08, width: 0, finish: .solid),
        make("Bold", font: .rounded, weight: 0.85, finish: .solid),
        make("Serif", font: .serif, weight: 0.35, finish: .solid, color: 0xFFF3D6),
        make("Mono", font: .mono, weight: 0.5, finish: .solid, color: 0x63E6E2),
        make("Wide", font: .classic, weight: 0.55, width: 1, finish: .solid),
        make("Sunset", font: .classic, weight: 0.6, width: 0.1, finish: .gradient, gradient: gradient("Sunset")),
        make("Aurora", font: .rounded, weight: 0.35, finish: .gradient, gradient: gradient("Aurora"), angle: 45),
        make("Neon", font: .mono, weight: 0.7, finish: .gradient, gradient: gradient("Neon"), angle: 0),
        make("Gold", font: .serif, weight: 0.6, finish: .gradient, gradient: gradient("Gold")),
        make("Vibrant", font: .classic, weight: 0.25, width: 0.3, finish: .vibrant),
        make("Ocean", font: .rounded, weight: 0.12, finish: .gradient, gradient: gradient("Ocean"), angle: 120)
    ]
}
