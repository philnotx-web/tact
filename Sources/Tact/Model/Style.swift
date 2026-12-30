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
    /// Barely there: a hairline and a breath of white, no blur.
    case ghost
    /// Matte black lit from the upper left, like the turntable and the big clock.
    case noir
    /// Noir with a rim that splits the light into colors.
    case prism
    /// Apple's Liquid Glass: the wallpaper behind, frosted and lit at the rim.
    case liquid
    /// A slab of mother-of-pearl with a round shoulder, modelled in 3D.
    case nacre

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
        case .ghost: return "Ghost"
        case .noir: return "Noir"
        case .prism: return "Prism"
        case .liquid: return "Liquid"
        case .nacre: return "Pearl"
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
        case .ghost: return "circle.dashed"
        case .noir: return "circle.lefthalf.filled"
        case .prism: return "rainbow"
        case .liquid: return "drop.halffull"
        case .nacre: return "cube.fill"
        }
    }
    /// Materials that use the single color (solidColor).
    var usesColor: Bool { [.solid, .paper, .metal, .lcd, .nacre].contains(self) }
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

/// How app icons are drawn on the Dock.
enum IconStyle: String, Codable, CaseIterable, Identifiable {
    case color, mono, tinted
    /// Tact's own icons: a symbol on a tile in the app's color.
    case symbols
    /// The same symbols on circles.
    case round
    /// Only the symbol, drawn like a line icon.
    case line
    /// The app's own icon on a glowing tile in its color.
    case backlit
    /// Hand-made: real materials (metal, paper, leather, clay, wood) and
    /// Tact's own motifs.
    case crafted
    /// The same motifs cut from colored card and stacked in layers.
    case papercut
    /// The app's own icon as a body: modelled from the picture, lit, and it turns.
    case sculpted

    var id: String { rawValue }
    var title: String {
        switch self {
        case .color: return "Color"
        case .mono: return "Mono"
        case .tinted: return "Tinted"
        case .symbols: return "Symbols"
        case .round: return "Round"
        case .line: return "Line"
        case .backlit: return "Backlit"
        case .crafted: return "Crafted"
        case .papercut: return "Papercut"
        case .sculpted: return "3D"
        }
    }

    /// Looks that replace the app's picture with Tact's own symbol.
    var usesSymbols: Bool { self == .symbols || self == .round || self == .line }
}

/// How the items of the Dock sit: on one sheet, each on its own key, floating
/// free, standing on a glass shelf seen in perspective, or on a polished floor
/// that mirrors them.
enum ItemLayout: String, Codable, CaseIterable, Identifiable {
    case sheet, tiles, floating, shelf, stage
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sheet: return "One sheet"
        case .tiles: return "Keys"
        case .floating: return "Floating"
        case .shelf: return "Shelf"
        case .stage: return "Stage"
        }
    }
}

/// How the Dock shows that an app is running.
enum IndicatorStyle: String, Codable, CaseIterable, Identifiable {
    case dot, line, glow, bead, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dot: return "Dot"
        case .line: return "Line"
        case .glow: return "Glow"
        case .bead: return "Bead"
        case .none: return "None"
        }
    }
}

/// The outline of progress rings (battery, timer, limits).
enum RingShape: String, Codable, CaseIterable, Identifiable {
    case circle, hexagon, square
    var id: String { rawValue }
    var title: String {
        switch self {
        case .circle: return "Circle"
        case .hexagon: return "Hexagon"
        case .square: return "Square"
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
    var iconStyle: IconStyle?
    var itemLayout: ItemLayout?
    var ringShape: RingShape?
    var indicator: IndicatorStyle?

    var isEmpty: Bool { self == StyleOverrides() }

    var setCount: Int {
        let flags: [Bool] = [
            material != nil, glassVariant != nil, vibrancy != nil, solidColor != nil,
            gradientStart != nil, gradientEnd != nil, gradientAngle != nil, tintMode != nil,
            tintColor != nil, tintStrength != nil, roundness != nil, borderOpacity != nil,
            shadow != nil, typeface != nil, textScale != nil, boldTitles != nil, tone != nil,
            spotColor != nil, grain != nil, iconStyle != nil, itemLayout != nil, ringShape != nil,
            indicator != nil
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
        if let v = iconStyle { s.iconStyle = v }
        if let v = itemLayout { s.itemLayout = v }
        if let v = ringShape { s.ringShape = v }
        if let v = indicator { s.indicator = v }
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
    var iconStyle: IconStyle = .color
    var itemLayout: ItemLayout = .sheet
    var ringShape: RingShape = .circle
    var indicator: IndicatorStyle = .dot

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
        case .solid, .paper, .metal, .nacre:
            return solidColor.luminance < 0.3 ? .dark : .light
        case .lcd:
            return .light
        case .holo:
            return .light
        case .noir, .prism, .liquid:
            return .dark
        case .gradient, .live:
            return (gradientStart.luminance + gradientEnd.luminance) / 2 < 0.3 ? .dark : .light
        case .glass, .vibrancy, .ghost:
            break
        }
        switch appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Rings, bars and wells are modelled to match the surface.
    var isSculpted: Bool { material == .nacre }
    /// How far bars and rings stand out of the surface: fully on pearl, a little on surfaces
    /// that are something you could touch, not at all on flat colour, paper and screens.
    var relief: Double {
        switch material {
        case .nacre: return 1
        case .solid, .gradient, .paper, .lcd, .ghost: return 0
        default: return 0.6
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

    /// Looks that differ in more than color: material, corners, icons, the running
    /// lights and how the items sit. Several after Linux docks.
    static let all: [ThemePreset] = [macOS, pearl, abalone, vitrine, ghost, obsidian, prism, showroom, gallery, atelier, kraft, glyph, ember, shelf, nightfall, daylight, graphite, keys, cyber, aero, lcd]

    /// Everything has a body: surfaces of mother-of-pearl, icons in relief, beads for running apps.
    static let pearl: ThemePreset = {
        var o = StyleOverrides()
        o.material = .nacre
        o.solidColor = RGBA(hex: 0xF7F4F2)
        o.tone = .dark
        o.roundness = 1.1
        o.borderOpacity = 0
        o.iconStyle = .sculpted
        o.indicator = .bead
        o.typeface = .rounded
        o.spotColor = RGBA(hex: 0xF0603C)
        return ThemePreset(id: "pearl", name: "Pearl", overrides: o)
    }()

    /// The dark side of the shell: blue-black that glows green and violet.
    static let abalone: ThemePreset = {
        var o = StyleOverrides()
        o.material = .nacre
        o.solidColor = RGBA(hex: 0x141924)
        o.tone = .light
        o.roundness = 1.1
        o.borderOpacity = 0
        o.iconStyle = .sculpted
        o.indicator = .bead
        o.typeface = .rounded
        o.spotColor = RGBA(hex: 0x62E0C8)
        return ThemePreset(id: "abalone", name: "Abalone", overrides: o)
    }()

    /// Liquid Glass as Apple draws it: the wallpaper refracted, white type, rims that catch the light.
    static let vitrine: ThemePreset = {
        var o = StyleOverrides()
        o.material = .liquid
        o.tone = .light
        o.roundness = 1
        o.borderOpacity = 0
        o.typeface = .system
        o.indicator = .dot
        o.spotColor = RGBA(hex: 0x2997FF)
        return ThemePreset(id: "vitrine", name: "Vitrine", overrides: o)
    }()

    /// Matte black lit from the upper left: the turntable's plinth for every surface.
    static let obsidian: ThemePreset = {
        var o = StyleOverrides()
        o.material = .noir
        o.tone = .light
        o.roundness = 0.9
        o.borderOpacity = 0
        o.indicator = .glow
        o.spotColor = RGBA(hex: 0xFF6A21)
        return ThemePreset(id: "obsidian", name: "Obsidian", overrides: o)
    }()

    /// The same black with a rim that breaks the light into colors.
    static let prism: ThemePreset = {
        var o = StyleOverrides()
        o.material = .prism
        o.tone = .light
        o.roundness = 0.9
        o.borderOpacity = 0
        o.indicator = .line
        o.spotColor = RGBA(hex: 0x6FDCFF)
        return ThemePreset(id: "prism", name: "Prism", overrides: o)
    }()

    static let macOS = ThemePreset(id: "macos", name: "macOS", overrides: StyleOverrides())

    /// Nearly invisible: every item floats on its own breath of glass.
    static let ghost: ThemePreset = {
        var o = StyleOverrides()
        o.material = .ghost
        o.borderOpacity = 0.5
        o.shadow = false
        o.itemLayout = .floating
        return ThemePreset(id: "ghost", name: "Ghost", overrides: o)
    }()

    /// Hand-made icons on a piano-black floor that mirrors them.
    static let showroom: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0x0D0D10)
        o.tone = .light
        o.roundness = 0.75
        o.borderOpacity = 0.16
        o.itemLayout = .stage
        o.iconStyle = .crafted
        o.indicator = .glow
        o.spotColor = RGBA(hex: 0xFFB45E)
        return ThemePreset(id: "showroom", name: "Showroom", overrides: o)
    }()

    /// The same hand-made icons on a white lacquered floor.
    static let gallery: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0xF1F0EC)
        o.tone = .dark
        o.roundness = 0.75
        o.borderOpacity = 0.24
        o.itemLayout = .stage
        o.iconStyle = .crafted
        o.indicator = .dot
        o.spotColor = RGBA(hex: 0xC2410C)
        o.typeface = .serif
        return ThemePreset(id: "gallery", name: "Gallery", overrides: o)
    }()

    /// Paper-cut icons on a sheet of cream drawing paper.
    static let atelier: ThemePreset = {
        var o = StyleOverrides()
        o.material = .paper
        o.solidColor = RGBA(hex: 0xEFE7D8)
        o.grain = 0.14
        o.tone = .dark
        o.roundness = 0.8
        o.borderOpacity = 0.2
        o.iconStyle = .papercut
        o.indicator = .dot
        o.spotColor = RGBA(hex: 0xD9683F)
        o.typeface = .serif
        return ThemePreset(id: "atelier", name: "Atelier", overrides: o)
    }()

    /// The same paper cuts, each on its own piece of brown kraft card.
    static let kraft: ThemePreset = {
        var o = StyleOverrides()
        o.material = .paper
        o.solidColor = RGBA(hex: 0xB48C62)
        o.grain = 0.2
        o.tone = .dark
        o.roundness = 0.8
        o.borderOpacity = 0.22
        o.itemLayout = .floating
        o.iconStyle = .papercut
        o.indicator = .line
        o.spotColor = RGBA(hex: 0x243B5A)
        o.typeface = .rounded
        return ThemePreset(id: "kraft", name: "Kraft", overrides: o)
    }()

    /// Tact's own icons: symbols on tiles in each app's color, on a dark outlined
    /// bar with orange lights.
    static let glyph: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0x141414)
        o.tone = .light
        o.roundness = 1.15
        o.borderOpacity = 0.38
        o.iconStyle = .symbols
        o.indicator = .dot
        o.spotColor = RGBA(hex: 0xF97316)
        o.typeface = .rounded
        return ThemePreset(id: "glyph", name: "Glyph", overrides: o)
    }()

    /// After Ubuntu's launcher: warm dark glass, each icon backlit in its own
    /// color, glowing orange lights.
    static let ember: ThemePreset = {
        var o = StyleOverrides()
        o.material = .vibrancy
        o.vibrancy = .hud
        o.tintMode = .gradient
        o.gradientStart = RGBA(hex: 0x77216F)
        o.gradientEnd = RGBA(hex: 0x2C001E)
        o.gradientAngle = 180
        o.tintStrength = 0.6
        o.tone = .light
        o.roundness = 0.5
        o.iconStyle = .backlit
        o.indicator = .glow
        o.spotColor = RGBA(hex: 0xE95420)
        return ThemePreset(id: "ember", name: "Ember", overrides: o)
    }()

    /// A glass shelf in perspective, the icons standing on it with reflections.
    static let shelf: ThemePreset = {
        var o = StyleOverrides()
        o.material = .glass
        o.glassVariant = .clear
        o.itemLayout = .shelf
        o.indicator = .glow
        o.borderOpacity = 0.55
        o.spotColor = RGBA(hex: 0x9FD8FF)
        return ThemePreset(id: "shelf", name: "Shelf", overrides: o)
    }()

    /// Compact and dark, a violet line under each running app.
    static let nightfall: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0x1B1B20)
        o.tone = .light
        o.roundness = 0.55
        o.borderOpacity = 0.1
        o.indicator = .line
        o.spotColor = RGBA(hex: 0x8B5CF6)
        return ThemePreset(id: "nightfall", name: "Nightfall", overrides: o)
    }()

    /// Flat and light like a Linux panel: nearly square corners, line icons and
    /// a blue line under running apps.
    static let daylight: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0xEFF0F1)
        o.tone = .dark
        o.roundness = 0.28
        o.borderOpacity = 0.2
        o.iconStyle = .line
        o.indicator = .line
        o.spotColor = RGBA(hex: 0x3DAEE9)
        return ThemePreset(id: "daylight", name: "Daylight", overrides: o)
    }()

    /// Dark frosted glass with grey icons: calm, nothing shouts.
    static let graphite: ThemePreset = {
        var o = StyleOverrides()
        o.material = .vibrancy
        o.vibrancy = .hud
        o.tone = .light
        o.roundness = 0.9
        o.iconStyle = .mono
        o.spotColor = RGBA(hex: 0xD1D1D6)
        return ThemePreset(id: "graphite", name: "Graphite", overrides: o)
    }()

    /// Every app on its own key, like a keyboard.
    static let keys: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0xE4E4E0)
        o.itemLayout = .tiles
        o.roundness = 0.45
        o.typeface = .mono
        o.spotColor = RGBA(hex: 0xFF5F1A)
        o.tone = .dark
        o.borderOpacity = 0.2
        o.grain = 0.04
        return ThemePreset(id: "keys", name: "Keys", overrides: o)
    }()

    /// Sharp corners, hexagons and neon-tinted icons on black.
    static let cyber: ThemePreset = {
        var o = StyleOverrides()
        o.material = .solid
        o.solidColor = RGBA(hex: 0x06080B)
        o.spotColor = RGBA(hex: 0x00F0FF)
        o.roundness = 0
        o.ringShape = .hexagon
        o.iconStyle = .tinted
        o.typeface = .mono
        o.borderOpacity = 0.5
        o.tone = .light
        o.grain = 0.03
        return ThemePreset(id: "cyber", name: "Cyber", overrides: o)
    }()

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

    static let lcd: ThemePreset = {
        var o = StyleOverrides()
        o.material = .lcd
        o.solidColor = RGBA(hex: 0xB8F6FF)
        o.spotColor = RGBA(hex: 0x03222C)
        o.typeface = .mono
        o.roundness = 0.5
        o.tone = .dark
        o.ringShape = .square
        return ThemePreset(id: "lcd", name: "LCD", overrides: o)
    }()
}

/// The file format for exported themes (.json).
extension StyleOverrides {
    /// The same look with every number in bounds. A theme file can come from anyone, and a
    /// radius of a billion would hang Tact at every start.
    var inBounds: StyleOverrides {
        var o = self
        func hold(_ key: WritableKeyPath<StyleOverrides, Double?>, _ range: ClosedRange<Double>) {
            if let value = o[keyPath: key] { o[keyPath: key] = Outside.number(value, in: range, else: range.lowerBound) }
        }
        hold(\.gradientAngle, -360...360)
        hold(\.tintStrength, 0...1)
        hold(\.roundness, 0...4)
        hold(\.borderOpacity, 0...1)
        hold(\.textScale, 0.5...2)
        hold(\.grain, 0...1)
        for key in [\StyleOverrides.solidColor, \.gradientStart, \.gradientEnd, \.tintColor, \.spotColor] {
            guard let color = o[keyPath: key] else { continue }
            func part(_ value: Double) -> Double { Outside.number(value, in: 0...1, else: 0) }
            o[keyPath: key] = RGBA(part(color.r), part(color.g), part(color.b), part(color.a))
        }
        if let name = o.typeface?.id { o.typeface = FontChoice(id: Outside.text(name, limit: 200)) }
        return o
    }
}

struct ThemeFile: Codable {
    var name: String
    var global: StyleOverrides
    var dock: StyleOverrides
    var desktop: StyleOverrides
    var menuBar: StyleOverrides
    var version: Int = 1
}
