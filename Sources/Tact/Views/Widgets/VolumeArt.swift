import AppKit
import SwiftUI
import simd

// MARK: - Styles

/// How the volume widget looks.
enum VolumeStyle: String, Codable, CaseIterable, Identifiable {
    /// A bar that fills up, like Control Center: drag it straight.
    case slider
    /// 3D models (`LevelShader`): a mixing desk's fader, a hi-fi knob, a tube of liquid,
    /// glass marbles, a neon tube.
    case fader, hifi, liquid, marbles, neon
    /// A meter with a needle.
    case vu
    /// Two rows of LEDs, like on an amplifier.
    case led
    /// A sound wave that fills up.
    case wave
    /// Dots that grow.
    case dots
    /// Bars that rise in steps.
    case steps
    /// A plain rotary knob.
    case knob

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slider: return "Slider"
        case .fader: return "Fader"
        case .hifi: return "Hi-Fi"
        case .liquid: return "Liquid"
        case .marbles: return "Marbles"
        case .neon: return "Neon"
        case .vu: return "VU Meter"
        case .led: return "LED"
        case .wave: return "Wave"
        case .dots: return "Dots"
        case .steps: return "Steps"
        case .knob: return "Knob"
        }
    }

    /// What it is like to use, which decides how a widget lays it out.
    enum Family {
        case slider, bar, round, face
    }

    var family: Family {
        switch self {
        case .slider: return .slider
        case .knob, .hifi: return .round
        case .vu: return .face
        default: return .bar
        }
    }

    /// Stands upright on a square tile.
    var stands: Bool { self == .fader || self == .liquid || self == .neon }

    /// Room at both ends the control does not travel through, for a control this thick.
    func inset(_ thickness: CGFloat) -> CGFloat {
        switch self {
        case .fader: return thickness * 0.25
        case .liquid: return thickness * 0.08
        case .neon: return thickness * 0.13
        default: return 0
        }
    }

    var model3D: Bool { model != nil }

    fileprivate var model: LevelKind? {
        switch self {
        case .fader: return .fader
        case .hifi: return .dial
        case .liquid: return .liquid
        case .marbles: return .marbles
        case .neon: return .neon
        default: return nil
        }
    }
}

// MARK: - Colours

/// The colours a volume runs through.
enum VolumeColour: String, CaseIterable, Identifiable {
    /// The theme's highlight; LEDs are green to red, the meter has a paper face.
    case automatic
    /// From the cover of what plays.
    case cover
    case signal, sunset, aurora, berry, ice, gold, mono

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .cover: return "Cover"
        case .signal: return "Signal"
        case .sunset: return "Sunset"
        case .aurora: return "Aurora"
        case .berry: return "Berry"
        case .ice: return "Ice"
        case .gold: return "Gold"
        case .mono: return "Mono"
        }
    }
}

/// Three colours from quiet to loud.
struct VolumePalette: Equatable {
    var low: RGB, mid: RGB, high: RGB

    init(_ low: RGB, _ mid: RGB, _ high: RGB) { self.low = low; self.mid = mid; self.high = high }

    private init(_ low: UInt32, _ mid: UInt32, _ high: UInt32) {
        func rgb(_ h: UInt32) -> RGB { RGB(Double((h >> 16) & 255), Double((h >> 8) & 255), Double(h & 255)) }
        self.init(rgb(low), rgb(mid), rgb(high))
    }

    static let signal = VolumePalette(0x30D158, 0xFFD426, 0xFF453A)

    @MainActor
    static func make(_ colour: VolumeColour, look: VolumeStyle, accent: Color, artwork: NSImage?, dark: Bool) -> VolumePalette {
        switch colour {
        case .automatic: return look == .led ? signal : of(accent)
        case .cover:
            guard let artwork else { return of(accent) }
            let p = CoverColors.palette(of: artwork)
            return VolumePalette(p.low, p.mid, p.high)
        case .signal: return signal
        case .sunset: return VolumePalette(0xFF9F0A, 0xFF5E5E, 0xE0459B)
        case .aurora: return VolumePalette(0x30D5C8, 0x34C8FF, 0x7D6BFF)
        case .berry: return VolumePalette(0xFF6482, 0xE255C8, 0x8E5BFF)
        case .ice: return VolumePalette(0x5AC8FA, 0x9BE3FF, 0xE6F7FF)
        case .gold: return VolumePalette(0xB9782A, 0xF0B94A, 0xFFE3A0)
        case .mono: return dark ? VolumePalette(0xB8B8BE, 0xDCDCE0, 0xFFFFFF) : VolumePalette(0x6A6A70, 0x48484C, 0x1C1C1E)
        }
    }

    /// One colour with a little life in it: deeper where it is quiet, brighter where it is loud.
    private static func of(_ color: Color) -> VolumePalette {
        guard let c = NSColor(color).usingColorSpace(.sRGB) else { return signal }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        func shift(_ dh: CGFloat, _ ks: CGFloat, _ kb: CGFloat) -> RGB {
            let hue = (h + dh + 1).truncatingRemainder(dividingBy: 1)
            let n = NSColor(colorSpace: .sRGB, hue: hue, saturation: min(1, s * ks), brightness: min(1, b * kb), alpha: 1)
            return RGB(Double(n.redComponent) * 255, Double(n.greenComponent) * 255, Double(n.blueComponent) * 255)
        }
        return VolumePalette(shift(0.018, 1.05, 0.86), shift(0, 1, 1), shift(-0.030, 0.78, 1.10))
    }

    func at(_ k: Double) -> RGB {
        let k = min(1, max(0, k)), (a, b, t) = k < 0.5 ? (low, mid, k * 2) : (mid, high, k * 2 - 1)
        return RGB(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t)
    }

    var gradient: Gradient { Gradient(colors: [low.color(), mid.color(), high.color()]) }

    fileprivate var linear: LevelColours {
        func l(_ c: RGB) -> SIMD3<Float> { SculptLook.linear(SIMD3(Float(c.r), Float(c.g), Float(c.b)) / 255) }
        return LevelColours(low: l(low), mid: l(mid), high: l(high))
    }
}

// MARK: - Art

/// The volume in any style, in whatever space it gets. It only shows; what surrounds it
/// takes the drags.
struct VolumeArt: View {
    let look: VolumeStyle
    let level: Double
    let palette: VolumePalette
    /// The meter's face: paper, or dark with glowing marks.
    var paper = true
    var upright = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.surfaceVisible) private var visible

    var body: some View {
        Group {
            if let kind = look.model {
                GeometryReader { geo in
                    // The picture reaches past the control's box, so shadows and light fade out.
                    let bleed = LevelPlan.bleed(geo.size)
                    LevelModel(kind: kind, level: level, upright: upright, colours: palette.linear, dark: scheme == .dark, covered: !visible, bleed: bleed)
                        .frame(width: geo.size.width + bleed * 2, height: geo.size.height + bleed * 2)
                        .offset(x: -bleed, y: -bleed)
                }
            } else {
                switch look {
                case .vu: VolumeMeterFace(level: level, palette: palette, paper: paper)
                case .led: VolumeLEDs(level: level, palette: palette)
                case .wave: VolumeWave(level: level, palette: palette)
                case .dots: VolumeDots(level: level, palette: palette)
                case .steps: VolumeSteps(level: level, palette: palette)
                case .knob: VolumeKnob(level: level, palette: palette)
                default: LevelFill(level: level, palette: palette, axis: upright ? .vertical : .horizontal) { EmptyView() }
                }
            }
        }
        // A drag sets the level directly; anything else eases in.
        .transaction { if $0.disablesAnimations { $0.animation = nil } }
        .animation(look == .vu ? .spring(response: 0.36, dampingFraction: 0.58) : .smooth(duration: 0.18), value: level)
    }
}

/// Two rows of LEDs. The dark ones stay faintly visible.
struct VolumeLEDs: View, Animatable {
    var level: Double
    let palette: VolumePalette
    @Environment(\.colorScheme) private var scheme

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let rows = size.height > 20 ? 2 : 1
            let gap = max(1.5, size.height * 0.07), high = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            let count = max(8, min(26, Int(size.width / max(6, high * 0.46))))
            let step = size.width / CGFloat(count), wide = step * 0.72
            for row in 0..<rows {
                // The right channel is a touch behind the left one.
                let lit = level * Double(count) - (row == 1 && level > 0.02 && level < 0.98 ? 0.55 : 0)
                for i in 0..<count {
                    let on = min(1, max(0, lit - Double(i)))
                    let color = palette.at((Double(i) + 0.5) / Double(count))
                    let rect = CGRect(x: step * CGFloat(i) + (step - wide) / 2, y: CGFloat(row) * (high + gap), width: wide, height: high)
                    let shape = Path(roundedRect: rect, cornerRadius: min(wide, high) * 0.24, style: .continuous)
                    c.fill(shape, with: .color(scheme == .dark ? color.scaled(0.30).color(0.62) : color.color(0.20)))
                    guard on > 0 else { continue }
                    if scheme == .dark {
                        c.fill(Path(roundedRect: rect.insetBy(dx: -step * 0.22, dy: -gap * 0.6), cornerRadius: wide * 0.5), with: .color(color.color(0.22 * on)))
                    }
                    c.fill(shape, with: .linearGradient(Gradient(colors: [mixed(color, 0.42).color(on), color.color(on), color.scaled(0.80).color(on)]),
                                                        startPoint: CGPoint(x: 0, y: rect.minY), endPoint: CGPoint(x: 0, y: rect.maxY)))
                    // A lamp behind the plastic.
                    let lamp = rect.insetBy(dx: wide * 0.22, dy: high * 0.30)
                    c.fill(Path(ellipseIn: lamp), with: .color(.white.opacity(0.34 * on)))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func mixed(_ c: RGB, _ k: Double) -> RGB { RGB(c.r + (255 - c.r) * k, c.g + (255 - c.g) * k, c.b + (255 - c.b) * k) }
}

/// A sound wave, coloured up to the level.
struct VolumeWave: View, Animatable {
    var level: Double
    let palette: VolumePalette

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let count = max(9, Int(size.width / 5.2)), step = size.width / CGFloat(count), wide = max(2, step * 0.58)
            var quiet = Path(), loud = Path()
            for i in 0..<count {
                let h = max(wide, size.height * Self.height(i, of: count))
                let bar = CGRect(x: step * (CGFloat(i) + 0.5) - wide / 2, y: (size.height - h) / 2, width: wide, height: h)
                quiet.addRoundedRect(in: bar, cornerSize: CGSize(width: wide / 2, height: wide / 2))
                loud.addRoundedRect(in: bar, cornerSize: CGSize(width: wide / 2, height: wide / 2))
            }
            c.fill(quiet, with: .color(.primary.opacity(0.16)))
            let edge = size.width * CGFloat(level)
            guard edge > 0.5 else { return }
            c.clip(to: Path(CGRect(x: 0, y: 0, width: edge, height: size.height)))
            c.fill(loud, with: .linearGradient(palette.gradient, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            // Light from above on every bar.
            c.fill(loud, with: .linearGradient(Gradient(colors: [.white.opacity(0.34), .white.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.55)))
        }
        .accessibilityHidden(true)
    }

    /// A phrase of music: swells, with quick beats in it, growing towards the end.
    private static func height(_ i: Int, of count: Int) -> CGFloat {
        let x = Double(i)
        let k = x / Double(count - 1)
        let swell: Double = 0.45 + 0.55 * abs(sin(k * 6.6 + 0.5))
        let beat: Double = 0.55 + 0.45 * abs(sin(x * 1.9) * cos(x * 0.73 + 1.1))
        let rise: Double = 0.55 + 0.45 * k
        return CGFloat(min(1, 0.10 + swell * beat * rise * 1.12))
    }
}

/// A field of dots that rises to the right and lights up.
struct VolumeDots: View, Animatable {
    var level: Double
    let palette: VolumePalette

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let rows = max(4, min(7, Int(size.height / 7))), cell = size.height / CGFloat(rows)
            let columns = max(5, Int(size.width / cell)), step = size.width / CGFloat(columns)
            for i in 0..<columns {
                let k = Double(i) / Double(columns - 1), tall = 1 + k * Double(rows - 1)
                let on = min(1, max(0, level * Double(columns) - Double(i)))
                for j in 0..<rows {
                    // The top dot of a column is as large as there is room left.
                    let share = min(1, max(0, tall - Double(j)))
                    let r = min(cell, step) * 0.40 * CGFloat(0.22 + 0.78 * share) * (0.90 + 0.10 * CGFloat(on))
                    let at = CGPoint(x: step * (CGFloat(i) + 0.5), y: size.height - cell * (CGFloat(j) + 0.5))
                    let dot = Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2))
                    c.fill(dot, with: .color(.primary.opacity(share > 0 ? 0.15 : 0.08)))
                    if on > 0, share > 0 { c.fill(dot, with: .color(palette.at(k).color(on))) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A meter with a needle, from the front of an old amplifier.
struct VolumeMeterFace: View, Animatable {
    var level: Double
    let palette: VolumePalette
    let paper: Bool

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let w = size.width, h = size.height, box = CGRect(origin: .zero, size: size)
            let radius = min(w, h) * 0.16, face = Path(roundedRect: box, cornerRadius: radius, style: .continuous)
            c.clip(to: face)
            if paper {
                c.fill(face, with: .linearGradient(Gradient(colors: [Color(red: 0.99, green: 0.95, blue: 0.84), Color(red: 0.93, green: 0.85, blue: 0.66)]),
                                                   startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                // The bulb behind it.
                c.fill(face, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.80, blue: 0.42).opacity(0.75), .clear]),
                                                   center: CGPoint(x: w / 2, y: h * 1.05), startRadius: 0, endRadius: max(w * 0.5, h) * 0.95))
            } else {
                c.fill(face, with: .linearGradient(Gradient(colors: [Color(white: 0.10), Color(white: 0.035)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
                c.fill(face, with: .radialGradient(Gradient(colors: [palette.mid.color(0.30), .clear]), center: CGPoint(x: w / 2, y: h), startRadius: 0, endRadius: max(w * 0.5, h)))
            }
            let ink = paper ? Color(red: 0.16, green: 0.11, blue: 0.07) : Color.white.opacity(0.72)
            let red = paper ? Color(red: 0.80, green: 0.14, blue: 0.08) : palette.high.color()

            // A wide face has a flat arc, a square one a round one.
            let wide = w > h * 1.6
            // The numbers at both ends stay on the face.
            let type = max(6.5, h * 0.105), half = min(w * 0.40, w / 2 - type - h * 0.09 - 3)
            let sag = min(h * 0.26, half * (wide ? 0.46 : 0.32)), R = (half * half + sag * sag) / (2 * sag)
            let top = h * (wide ? 0.34 : 0.38), pivot = CGPoint(x: w / 2, y: top + R), reach = asin(min(1, half / R))
            func spot(_ k: Double, _ r: CGFloat) -> CGPoint {
                let a = -reach + 2 * reach * CGFloat(k)
                return CGPoint(x: pivot.x + sin(a) * r, y: pivot.y - cos(a) * r)
            }
            func arc(_ from: Double, _ to: Double, _ r: CGFloat) -> Path {
                var p = Path()
                for i in 0...24 {
                    let q = spot(from + (to - from) * Double(i) / 24, r)
                    if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                }
                return p
            }
            let line = max(0.8, h * 0.014)
            c.stroke(arc(0, 0.8, R), with: .color(ink), lineWidth: line)
            c.stroke(arc(0.8, 1, R - line), with: .color(red), style: StrokeStyle(lineWidth: line * 3.2))
            let count = wide ? 20 : 10, parts = wide ? 5 : 2
            for i in 0...count {
                let k = Double(i) / Double(count), major = i % (count / parts) == 0
                var tick = Path()
                tick.move(to: spot(k, R)); tick.addLine(to: spot(k, R + h * (major ? 0.095 : 0.055)))
                c.stroke(tick, with: .color(k > 0.79 ? red : ink), lineWidth: major ? line * 1.5 : line)
                if major, h > 44 {
                    let text = Text("\(Int((k * 100).rounded()))").font(.system(size: type, weight: .semibold, design: .rounded)).foregroundColor(k > 0.79 ? red : ink)
                    c.draw(text, at: spot(k, R + h * 0.165))
                }
            }
            c.draw(Text("VOL").font(.system(size: max(6.5, h * 0.12), weight: .bold, design: .serif)).foregroundColor(ink.opacity(0.8)), at: CGPoint(x: w / 2, y: h * 0.66))

            // The needle and its shadow on the paper.
            let tip = spot(level, R + h * 0.03), foot = CGPoint(x: pivot.x + (tip.x - pivot.x) * 0, y: pivot.y)
            var needle = Path(); needle.move(to: foot); needle.addLine(to: tip)
            c.stroke(needle.offsetBy(dx: h * 0.022, dy: h * 0.022), with: .color(.black.opacity(paper ? 0.20 : 0.5)), style: StrokeStyle(lineWidth: max(1.2, h * 0.022), lineCap: .round))
            c.stroke(needle, with: .color(paper ? Color(red: 0.10, green: 0.07, blue: 0.06) : palette.at(level).color()), style: StrokeStyle(lineWidth: max(1.1, h * 0.020), lineCap: .round))

            // The cover plate at the bottom, and glass over everything.
            let plate = CGRect(x: 0, y: h * 0.86, width: w, height: h * 0.14)
            c.fill(Path(plate), with: .linearGradient(Gradient(colors: [Color(white: 0.20), Color(white: 0.05)]), startPoint: CGPoint(x: 0, y: plate.minY), endPoint: CGPoint(x: 0, y: plate.maxY)))
            c.fill(Path(CGRect(x: 0, y: plate.minY, width: w, height: max(0.5, h * 0.008))), with: .color(.white.opacity(0.30)))
            let screw = CGRect(x: w / 2 - h * 0.05, y: plate.midY - h * 0.05, width: h * 0.10, height: h * 0.10)
            c.fill(Path(ellipseIn: screw), with: .linearGradient(Gradient(colors: [Color(white: 0.85), Color(white: 0.40)]), startPoint: CGPoint(x: 0, y: screw.minY), endPoint: CGPoint(x: 0, y: screw.maxY)))
            var sheen = Path()
            sheen.move(to: .zero); sheen.addLine(to: CGPoint(x: w * 0.52, y: 0)); sheen.addLine(to: CGPoint(x: w * 0.30, y: h)); sheen.addLine(to: CGPoint(x: 0, y: h)); sheen.closeSubpath()
            c.fill(sheen, with: .linearGradient(Gradient(colors: [.white.opacity(paper ? 0.30 : 0.10), .white.opacity(0.02)]), startPoint: .zero, endPoint: CGPoint(x: w * 0.3, y: h)))
            c.stroke(Path(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: radius - 1, style: .continuous),
                     with: .linearGradient(Gradient(colors: [.black.opacity(0.55), .black.opacity(0.15), .white.opacity(0.30)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)), lineWidth: 2)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Models

/// A 3D model showing a level. It draws when the level changes and rests otherwise.
struct LevelModel: NSViewRepresentable {
    let kind: LevelKind
    let level: Double
    let upright: Bool
    let colours: LevelColours
    let dark: Bool
    let covered: Bool
    let bleed: CGFloat

    func makeNSView(context: Context) -> LevelLayerView { LevelLayerView(frame: .zero) }

    func updateNSView(_ view: LevelLayerView, context: Context) {
        view.covered = covered
        view.show(self, direct: context.transaction.disablesAnimations)
    }
}

@MainActor
final class LevelLayerView: SculptLayerView {
    private var look: LevelModel?
    private var plan: LevelPlan?
    private var shown: Float = 0, goal: Float = 0
    /// The liquid's surface sways after a change.
    private var sway: Float = 0, push: Float = 0
    /// How brightly each marble burns, how high it hops and how fast.
    private var lit: [Float] = [], hop: [Float] = [], leap: [Float] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        fps = 60
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ new: LevelModel, direct: Bool) {
        let first = look == nil
        let same = look.map { $0.kind == new.kind && $0.level == new.level && $0.upright == new.upright && $0.colours == new.colours && $0.dark == new.dark && $0.bleed == new.bleed } ?? false
        guard !same else { return }
        if look?.kind != new.kind { plan = nil }
        look = new
        let level = Float(min(1, max(0, new.level)))
        if !first { push += (level - goal) * 11 }
        goal = level
        if first || !canMove { settle() } else if direct { shown = goal }
        render()
        wake()
    }

    override func settle() {
        shown = goal
        sway = 0; push = 0
        lit = LevelScene.lit(shown, count: plan?.count ?? 0)
        hop = lit.map { _ in 0 }
        leap = hop
    }

    override func advance(_ dt: Double) -> Bool {
        let dt = Float(dt)
        shown += (goal - shown) * (1 - exp(-dt * 20))
        if abs(goal - shown) < 0.0008 { shown = goal }
        var moving = shown != goal
        switch look?.kind {
        case .liquid:
            // In small steps: the spring is stiff.
            for _ in 0..<4 {
                push += (-190 * sway - 7.5 * push) * dt / 4
                sway += push * dt / 4
            }
            sway = min(max(sway, -1), 1)
            if abs(sway) < 0.004, abs(push) < 0.06 { sway = 0; push = 0 } else { moving = true }
        case .marbles:
            let want = LevelScene.lit(shown, count: lit.count)
            for i in lit.indices {
                // One that lights up or goes out hops.
                if (want[i] > 0.5) != (lit[i] > 0.5), hop[i] == 0 { leap[i] = 1.35 }
                lit[i] = want[i]
                guard leap[i] != 0 || hop[i] > 0 else { continue }
                hop[i] += leap[i] * dt
                leap[i] -= 11 * dt
                if hop[i] <= 0 { hop[i] = 0; leap[i] = abs(leap[i]) > 0.6 ? abs(leap[i]) * 0.36 : 0 }
                moving = true
            }
        default: break
        }
        return moving
    }

    override func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? {
        guard let look, StageEngine.ready(.level, onReady: { [weak self] in self?.render(); self?.wake() }) != nil else { return nil }
        let box = CGSize(width: max(1, CGFloat(size.x) - look.bleed * 2), height: max(1, CGFloat(size.y) - look.bleed * 2))
        let now = LevelPlan(kind: look.kind, box: box, bleed: look.bleed, upright: look.upright)
        if plan != now {
            plan = now
            if lit.count != now.count { settle() }
        }
        guard let subject = LevelScene.subject(now, level: shown, wobble: sway, balls: zip(lit, hop).map { SIMD2($0, $1) },
                                               colours: look.colours, dark: look.dark, scale: scale) else { return nil }
        return SculptEngine.Frame(subject: subject, uniforms: SculptUniforms())
    }
}

// MARK: - Choosing

/// Small pictures of every style: in a row to scroll through, or as a grid.
struct VolumeStylePicker: View {
    let selected: VolumeStyle
    let palette: (VolumeStyle) -> VolumePalette
    let paper: Bool
    var grid = false
    let onSelect: (VolumeStyle) -> Void

    @Environment(\.tactStyle) private var style

    var body: some View {
        if grid {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72, maximum: 96), spacing: 8)], spacing: 10) {
                ForEach(VolumeStyle.allCases) { sample($0) }
            }
        } else {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(VolumeStyle.allCases) { sample($0).frame(width: 72).id($0) }
                    }
                    .padding(.vertical, 2)
                    .padding(.horizontal, 16)
                }
                .onAppear { reader.scrollTo(selected, anchor: .center) }
            }
        }
    }

    private func sample(_ look: VolumeStyle) -> some View {
        Button {
            onSelect(look)
        } label: {
            VStack(spacing: 4) {
                VolumeArt(look: look, level: 0.64, palette: palette(look), paper: paper)
                    .padding(.horizontal, look == .vu ? 0 : 7)
                    .padding(.vertical, look.family == .round ? 2 : look == .vu ? 0 : look == .slider ? 12 : look.stands ? 6 : 11)
                    .frame(height: 46)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.primary.opacity(0.07)))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(look == selected ? style.accentTint : Color.primary.opacity(0.08), lineWidth: look == selected ? 2 : 0.5)
                    }
                Text(look.title)
                    .font(.system(size: 10, weight: look == selected ? .semibold : .regular))
                    .foregroundStyle(look == selected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(look.title)
        .accessibilityAddTraits(look == selected ? .isSelected : [])
    }
}

/// The colours as little discs.
struct VolumeColourPicker: View {
    let selected: VolumeColour
    let palette: (VolumeColour) -> VolumePalette
    /// Over the whole width there is.
    var spread = false
    let onSelect: (VolumeColour) -> Void

    var body: some View {
        HStack(spacing: spread ? 0 : 9) {
            ForEach(VolumeColour.allCases) { colour in
                if spread, colour != .automatic { Spacer(minLength: 0) }
                Button {
                    onSelect(colour)
                } label: {
                    Circle()
                        .fill(LinearGradient(gradient: palette(colour).gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                        .overlay {
                            if colour == .automatic { Text("A").font(.system(size: 9, weight: .bold)).foregroundStyle(.white) }
                            if colour == .cover { Image(systemName: "music.note").font(.system(size: 8, weight: .bold)).foregroundStyle(.white) }
                        }
                        .frame(width: 18, height: 18)
                        .padding(3)
                        .overlay(Circle().strokeBorder(Color.primary.opacity(colour == selected ? 0.75 : 0), lineWidth: 1.5))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(colour.title)
                .accessibilityLabel(colour.title)
                .accessibilityAddTraits(colour == selected ? .isSelected : [])
            }
        }
    }
}
