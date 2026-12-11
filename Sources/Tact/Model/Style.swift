import SwiftUI
import AppKit

// MARK: - Color

/// A Codable sRGB color.
struct RGBA: Codable, Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            Double((hex >> 16) & 0xFF) / 255,
            Double((hex >> 8) & 0xFF) / 255,
            Double(hex & 0xFF) / 255,
            alpha
        )
    }

    init(_ nsColor: NSColor) {
        let c = nsColor.usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        self.init(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent), Double(c.alphaComponent))
    }

    init(_ color: Color) {
        self.init(NSColor(color))
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }

    /// Relative luminance (WCAG).
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}

// MARK: - Style enums

enum SurfaceMaterial: String, Codable, CaseIterable, Identifiable {
    case glass, vibrancy, solid, gradient
    /// Printed paper with grain, like a CD insert (stole.cc).
    case paper
    /// Brushed metal.
    case metal
    /// The rainbow shimmer of a CD.
    case holo
    /// A slowly moving color field.
    case live
    /// A backlit LCD with dot grid and glow.
    case lcd

    var id: String { rawValue }
    var title: String {
        switch self {
        case .glass: return "Liquid Glass"
        case .vibrancy: return "Vibrancy"
        case .solid: return "Solid"
        case .gradient: return "Gradient"
        case .paper: return "Paper"
        case .metal: return "Metal"
        case .holo: return "Holo"
        case .live: return "Live"
        case .lcd: return "LCD"
        }
    }
    var symbol: String {
        switch self {
        case .glass: return "drop"
        case .vibrancy: return "square.on.square.dashed"
        case .solid: return "square.fill"
        case .gradient: return "square.bottomhalf.filled"
        case .paper: return "doc.richtext"
        case .metal: return "rectangle.stack"
        case .holo: return "opticaldisc"
        case .live: return "wand.and.stars"
        case .lcd: return "display"
        }
    }
    /// Materials that use the single color (solidColor).
    var usesColor: Bool { [.solid, .paper, .metal, .lcd].contains(self) }
    /// Materials that use the two gradient colors.
    var usesGradient: Bool { self == .gradient || self == .live }
}

enum GlassVariant: String, Codable, CaseIterable, Identifiable {
    case regular, clear
    var id: String { rawValue }
    var title: String { self == .regular ? "Regular" : "Clear" }
}

enum VibrancyKind: String, Codable, CaseIterable, Identifiable {
    case hud, popover, sidebar, menu, window
    var id: String { rawValue }
    var title: String {
        switch self {
        case .hud: return "HUD"
        case .popover: return "Popover"
        case .sidebar: return "Sidebar"
        case .menu: return "Menu"
        case .window: return "Window"
        }
    }
    var material: NSVisualEffectView.Material {
        switch self {
        case .hud: return .hudWindow
        case .popover: return .popover
        case .sidebar: return .sidebar
        case .menu: return .menu
        case .window: return .windowBackground
        }
    }
}

enum TintMode: String, Codable, CaseIterable, Identifiable {
    case off, accent, color, gradient
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return "None"
        case .accent: return "Accent color"
        case .color: return "Color"
        case .gradient: return "Gradient"
        }
    }
}

enum ContentTone: String, Codable, CaseIterable, Identifiable {
    case auto, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: return "Automatic"
        case .light: return "Light text"
        case .dark: return "Dark text"
        }
    }
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

/// A font choice. Built-in system designs use a `tact.` prefix,
/// everything else is a font family name.
struct FontChoice: Codable, Hashable, Identifiable {
    var id: String

    static let system = FontChoice(id: "tact.system")
    static let rounded = FontChoice(id: "tact.rounded")
    static let serif = FontChoice(id: "tact.serif")
    static let mono = FontChoice(id: "tact.mono")
    static let builtIns: [FontChoice] = [.system, .rounded, .serif, .mono]

    static func family(_ name: String) -> FontChoice { FontChoice(id: name) }

    var isBuiltIn: Bool { id.hasPrefix("tact.") }

    var title: String {
        switch id {
        case "tact.system": return "SF Pro (System)"
        case "tact.rounded": return "SF Pro Rounded"
        case "tact.serif": return "New York"
        case "tact.mono": return "SF Mono"
        default: return id
        }
    }

    func font(size: CGFloat, weight: Font.Weight) -> Font {
        switch id {
        case "tact.system": return .system(size: size, weight: weight, design: .default)
        case "tact.rounded": return .system(size: size, weight: weight, design: .rounded)
        case "tact.serif": return .system(size: size, weight: weight, design: .serif)
        case "tact.mono": return .system(size: size, weight: weight, design: .monospaced)
        default: return Font.custom(id, size: size).weight(weight)
        }
    }

    func nsFont(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        switch id {
        case "tact.system":
            return base
        case "tact.rounded":
            if let d = base.fontDescriptor.withDesign(.rounded), let f = NSFont(descriptor: d, size: size) { return f }
            return base
        case "tact.serif":
            if let d = base.fontDescriptor.withDesign(.serif), let f = NSFont(descriptor: d, size: size) { return f }
            return base
        case "tact.mono":
            return NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        default:
            let bold = weight.rawValue >= NSFont.Weight.semibold.rawValue
            if let f = NSFontManager.shared.font(withFamily: id, traits: [], weight: bold ? 9 : 5, size: size) {
                return f
            }
            return base
        }
    }
}

// MARK: - Overrides and resolved style

/// One level of style changes. `nil` means "inherit from the level above".
/// Levels: macOS defaults → All (global) → segment (Dock, Widgets, Menu bar) → single widget.
struct StyleOverrides: Codable, Equatable {
    var material: SurfaceMaterial?
    var glassVariant: GlassVariant?
    var vibrancy: VibrancyKind?
    var solidColor: RGBA?
    var gradientStart: RGBA?
    var gradientEnd: RGBA?
    var gradientAngle: Double?
    var tintMode: TintMode?
    var tintColor: RGBA?
    var tintStrength: Double?
    var roundness: Double?
    var borderOpacity: Double?
    var shadow: Bool?
    var typeface: FontChoice?
    var textScale: Double?
    var boldTitles: Bool?
    var tone: ContentTone?
    /// Highlight color for progress, rings and the equalizer. nil = system accent.
    var spotColor: RGBA?
    /// Film grain over the surface, 0…0.3.
    var grain: Double?

    var isEmpty: Bool { self == StyleOverrides() }

    var setCount: Int {
        let flags: [Bool] = [
            material != nil, glassVariant != nil, vibrancy != nil, solidColor != nil,
            gradientStart != nil, gradientEnd != nil, gradientAngle != nil, tintMode != nil,
            tintColor != nil, tintStrength != nil, roundness != nil, borderOpacity != nil,
            shadow != nil, typeface != nil, textScale != nil, boldTitles != nil, tone != nil,
            spotColor != nil, grain != nil
        ]
        return flags.filter { $0 }.count
    }

    func applied(to base: ResolvedStyle) -> ResolvedStyle {
        var s = base
        if let v = material { s.material = v }
        if let v = glassVariant { s.glassVariant = v }
        if let v = vibrancy { s.vibrancy = v }
        if let v = solidColor { s.solidColor = v }
        if let v = gradientStart { s.gradientStart = v }
        if let v = gradientEnd { s.gradientEnd = v }
        if let v = gradientAngle { s.gradientAngle = v }
        if let v = tintMode { s.tintMode = v }
        if let v = tintColor { s.tintColor = v }
        if let v = tintStrength { s.tintStrength = v }
        if let v = roundness { s.roundness = v }
        if let v = borderOpacity { s.borderOpacity = v }
        if let v = shadow { s.shadow = v }
        if let v = typeface { s.typeface = v }
        if let v = textScale { s.textScale = v }
        if let v = boldTitles { s.boldTitles = v }
        if let v = tone { s.tone = v }
        if let v = spotColor { s.spotColor = v }
        if let v = grain { s.grain = v }
        return s
    }
}

/// A fully resolved style. The defaults are the "true macOS" look.
struct ResolvedStyle: Equatable {
    var material: SurfaceMaterial = .glass
    var glassVariant: GlassVariant = .regular
    var vibrancy: VibrancyKind = .hud
    var solidColor: RGBA = RGBA(hex: 0x1C1C1E)
    var gradientStart: RGBA = RGBA(hex: 0x5E5CE6)
    var gradientEnd: RGBA = RGBA(hex: 0x40C8E0)
    var gradientAngle: Double = 135
    var tintMode: TintMode = .off
    var tintColor: RGBA = RGBA(hex: 0x0A84FF)
    var tintStrength: Double = 0.22
    var roundness: Double = 1.0
    var borderOpacity: Double = 0.18
    var shadow: Bool = true
    var typeface: FontChoice = .system
    var textScale: Double = 1.0
    var boldTitles: Bool = true
    var tone: ContentTone = .auto
    var spotColor: RGBA?
    var grain: Double = 0

    static let macOS = ResolvedStyle()

    /// The highlight color widgets use for progress, rings and the equalizer.
    var accentTint: Color {
        if let spotColor { return spotColor.color }
        if tintMode == .color { return tintColor.color }
        return .accentColor
    }

    func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        typeface.font(size: size * CGFloat(textScale), weight: weight)
    }

    func titleFont(_ size: CGFloat) -> Font {
        font(size, boldTitles ? .semibold : .regular)
    }

    func radius(_ base: CGFloat) -> CGFloat {
        max(0, base * CGFloat(roundness))
    }

    var linearGradient: LinearGradient {
        // CSS convention: 0° points up, 90° points right.
        let rad = gradientAngle * .pi / 180
        let dx = sin(rad) / 2
        let dy = -cos(rad) / 2
        return LinearGradient(
            colors: [gradientStart.color, gradientEnd.color],
            startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
            endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
        )
    }

    var tintFill: AnyShapeStyle? {
        switch tintMode {
        case .off: return nil
        case .accent: return AnyShapeStyle(Color.accentColor.opacity(tintStrength))
        case .color: return AnyShapeStyle(tintColor.color.opacity(tintStrength))
        case .gradient: return AnyShapeStyle(linearGradient.opacity(tintStrength))
        }
    }

    /// The color scheme content should use so text stays readable.
    func preferredScheme(appearance: AppearanceMode) -> ColorScheme? {
        switch tone {
        case .light: return .dark
        case .dark: return .light
        case .auto: break
        }
        switch material {
        case .solid, .paper, .metal:
            return solidColor.luminance < 0.3 ? .dark : .light
        case .lcd:
            return .light
        case .holo:
            return .light
        case .gradient, .live:
            return (gradientStart.luminance + gradientEnd.luminance) / 2 < 0.3 ? .dark : .light
        case .glass, .vibrancy:
            break
        }
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// True when the system Liquid Glass material (macOS 26+) renders this style.
    var usesNativeGlass: Bool {
        guard material == .glass else { return false }
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }
}

// MARK: - Themes

struct ThemePreset: Identifiable {
    let id: String
    let name: String
    let overrides: StyleOverrides

    var resolved: ResolvedStyle { overrides.applied(to: .macOS) }

    static let all: [ThemePreset] = [macOS, clearGlass, graphite, aurora, paper, midnight]
        + editions + [holo, liveAurora, lcd]

    /// The eight editions of stole.cc: printed paper with grain and one spot color.
    static let editions: [ThemePreset] = [
        edition("silver", "Silver", paper: 0xDCE1E5, spot: 0xFF5F1A, grain: 0.07, font: .mono),
        edition("black", "Black", paper: 0x0E1013, spot: 0xFF7433, grain: 0.09, font: .mono),
        edition("ice", "Ice", paper: 0xCDDDE8, spot: 0xF0287A, grain: 0.06, font: .mono),
        edition("bootleg", "Bootleg", paper: 0xE8E8E5, spot: 0xD42A1F, grain: 0.16, font: .mono),
        edition("ultraviolet", "Ultraviolet", paper: 0x1C0F33, spot: 0xFF52D9, grain: 0.09, font: .rounded),
        edition("anaglyph", "Anaglyph", paper: 0xA8121F, spot: 0x3FD0FF, grain: 0.12, font: .mono),
        edition("pinknoise", "Pink Noise", paper: 0x0C0A0D, spot: 0xFF3796, grain: 0.09, font: .mono),
        aero
    ]

    private static func edition(_ id: String, _ name: String, paper: UInt32, spot: UInt32, grain: Double, font: FontChoice) -> ThemePreset {
        var o = StyleOverrides()
        o.material = .paper
        o.solidColor = RGBA(hex: paper)
        o.spotColor = RGBA(hex: spot)
        o.grain = grain
        o.typeface = font
        o.roundness = 0.7
        o.borderOpacity = 0.14
        o.textScale = 0.95
        return ThemePreset(id: id, name: name, overrides: o)
    }

    /// Aero: clear glass with a green-blue glow, after stole.cc's Aero edition.
    static let aero: ThemePreset = {
        var o = StyleOverrides()
        o.material = .glass
        o.glassVariant = .clear
        o.tintMode = .gradient
        o.gradientStart = RGBA(hex: 0x7FD3E6)
        o.gradientEnd = RGBA(hex: 0x0F9A43)
        o.gradientAngle = 180
        o.tintStrength = 0.3
        o.spotColor = RGBA(hex: 0x0F9A43)
        o.borderOpacity = 0.4
        return ThemePreset(id: "aero", name: "Aero", overrides: o)
    }()

    static let holo: ThemePreset = {
        var o = StyleOverrides()
        o.material = .holo
        o.typeface = .rounded
        o.spotColor = RGBA(hex: 0x8A5CF6)
        o.borderOpacity = 0.3
        return ThemePreset(id: "holo", name: "Holo", overrides: o)
    }()

    static let liveAurora: ThemePreset = {
        var o = StyleOverrides()
        o.material = .live
        o.gradientStart = RGBA(hex: 0x3A1C71)
        o.gradientEnd = RGBA(hex: 0x00C6A7)
        o.spotColor = RGBA(hex: 0x7CF5D2)
        o.typeface = .rounded
        o.tone = .light
        o.grain = 0.05
        return ThemePreset(id: "live", name: "Live Aurora", overrides: o)
    }()

    static let lcd: ThemePreset = {
        var o = StyleOverrides()
        o.material = .lcd
        o.solidColor = RGBA(hex: 0xB8F6FF)
        o.spotColor = RGBA(hex: 0x03222C)
        o.typeface = .mono
        o.roundness = 0.5
        o.tone = .dark
        return ThemePreset(id: "lcd", name: "LCD", overrides: o)
    }()

    static let macOS = ThemePreset(id: "macos", name: "macOS", overrides: StyleOverrides())

    static let clearGlass: ThemePreset = {
        var o = StyleOverrides()
        o.material = .glass
        o.glassVariant = .clear
        o.borderOpacity = 0.3
        return ThemePreset(id: "clear", name: "Clear Glass", overrides: o)
    }()

    static let graphite: ThemePreset = {
        var o = StyleOverrides()
        o.material = .vibrancy
        o.vibrancy = .hud
        o.tone = .light
        o.roundness = 0.9
        return ThemePreset(id: "graphite", name: "Graphite", overrides: o)
    }()

    static let aurora: ThemePreset = {
        var o = StyleOverrides()
        o.material = .gradient
        o.gradientStart = RGBA(hex: 0x5E5CE6)
        o.gradientEnd = RGBA(hex: 0x40C8E0)
        o.gradientAngle = 135
        o.typeface = .rounded
        o.roundness = 1.15
        o.tone = .light
        return ThemePreset(id: "aurora", name: "Aurora", overrides: o)
    }()

    static let paper: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0xF4F1EA)
        o.typeface = .serif
        o.roundness = 0.75
        o.borderOpacity = 0.12
        o.tone = .dark
        return ThemePreset(id: "paper", name: "Paper", overrides: o)
    }()

    static let midnight: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0x0E0F13)
        o.typeface = .mono
        o.textScale = 0.95
        o.tone = .light
        o.borderOpacity = 0.25
        return ThemePreset(id: "midnight", name: "Midnight", overrides: o)
    }()
}

/// The file format for exported themes (.json).
struct ThemeFile: Codable {
    var name: String
    var global: StyleOverrides
    var dock: StyleOverrides
    var desktop: StyleOverrides
    var menuBar: StyleOverrides
    var version: Int = 1
}
