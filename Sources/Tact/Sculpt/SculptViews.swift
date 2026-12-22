import AppKit
import SwiftUI
import simd

// MARK: - Mother-of-pearl

/// A surface cut from mother-of-pearl: a slab with a round shoulder, drawn once per size.
struct NacreMaterial: View {
    let color: RGBA
    let radius: CGFloat

    var body: some View {
        GeometryReader { geo in NacreFace(size: geo.size, radius: radius, color: color) }
    }
}

/// While a surface changes its size, the last picture stretches along; the right one is cut
/// once it has settled. (Cutting one for every step made the Dock stutter as it grew.)
private struct NacreFace: View {
    let size: CGSize
    let radius: CGFloat
    let color: RGBA
    @State private var last: (color: RGBA, image: CGImage)?

    var body: some View {
        let key = NacreSlab.key(size: size, radius: radius, color: color)
        Group {
            if let image = NacreSlab.kept(key) ?? (last?.color == color ? last?.image : nil) ?? NacreSlab.image(size: size, radius: radius, color: color) {
                Image(decorative: image, scale: 2).resizable()
            } else {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(color.color)
            }
        }
        .task(id: key) {
            if last != nil, NacreSlab.kept(key) == nil {
                try? await Task.sleep(nanoseconds: 90_000_000)
                guard !Task.isCancelled else { return }
            }
            if let image = NacreSlab.image(size: size, radius: radius, color: color) { last = (color, image) }
        }
    }
}

@MainActor
enum NacreSlab {
    private static var cache: [(key: String, image: CGImage)] = []

    static func key(size: CGSize, radius: CGFloat, color: RGBA) -> String {
        "\(Int(size.width * 2))x\(Int(size.height * 2))|\(Int(radius * 2))|\(color.hexValue)"
    }

    static func kept(_ key: String) -> CGImage? { cache.first { $0.key == key }?.image }

    static func image(size: CGSize, radius: CGFloat, color: RGBA) -> CGImage? {
        guard size.width > 2, size.height > 2, let engine = SculptEngine.shared else { return nil }
        let w = Float(size.width), h = Float(size.height)
        let key = key(size: size, radius: radius, color: color)
        if let hit = kept(key) { return hit }
        var u = SculptUniforms()
        u.view = SIMD4(w, h, 2, 0)
        u.span = SIMD4(0, 0, w, h)
        // Flat faces look at you, so the lamp stands nearer to you than for round bodies.
        u.light = SIMD4(simd_normalize(SIMD3(-0.25, 0.62, 0.86)), color.luminance < 0.3 ? 0.9 : 2.2)
        u.set(SculptLook(material: .nacre, colorA: color.simd, colorB: color.simd, film: 0.9))
        let short = min(w, h)
        // Each surface shows another part of the shell.
        u.extra = SIMD4(min(Float(radius), short / 2), min(max(short * 0.07, 2), 9), max(short, 60), Float(Int(w * 7 + h * 13) % 40))
        guard let image = engine.image(.slab, u, width: Int((w * 2).rounded()), height: Int((h * 2).rounded())) else { return nil }
        cache.append((key, image))
        if cache.count > 40 { cache.removeFirst() }
        return image
    }
}

// MARK: - Free forms

/// The shapes a sculpture can have.
enum SculptForm: String, Codable, CaseIterable, Identifiable {
    case drop, knot, orrery

    var id: String { rawValue }
    var title: String {
        switch self {
        case .drop: return "Drop"
        case .knot: return "Knot"
        case .orrery: return "Orrery"
        }
    }
    var index: Float {
        switch self {
        case .drop: return 0
        case .knot: return 1
        case .orrery: return 2
        }
    }
}

/// The weather, modelled.
enum WeatherModel {
    static func form(_ symbol: String) -> Float {
        if symbol.hasPrefix("sun") { return 10 }
        if symbol.hasPrefix("moon") { return 16 }
        if symbol.hasPrefix("cloud.sun") { return 11 }
        if symbol.hasPrefix("cloud.moon") { return 17 }
        if symbol.hasPrefix("cloud.bolt") { return 15 }
        if symbol.hasPrefix("cloud.snow") { return 14 }
        if symbol.hasPrefix("cloud.rain") || symbol.hasPrefix("cloud.drizzle") { return 13 }
        if symbol.hasPrefix("cloud.fog") { return 18 }
        return 12
    }

    /// How large it stands in its square: a cloud alone needs less room than the sun's rays.
    static func zoom(_ form: Float) -> CGFloat {
        switch form {
        case 10: return 0.52
        case 16: return 0.66
        case 12: return 0.76
        case 11, 17: return 0.66
        default: return 0.60
        }
    }

    static func look(_ form: Float) -> SculptLook {
        // Rain clouds are a shade darker.
        let grey: Float = form == 13 || form == 15 ? 0.80 : 0.97
        return SculptLook(material: .nacre, colorA: SIMD3(grey, grey, grey + 0.02), colorB: SIMD3(grey, grey, grey + 0.02), film: 0.8)
    }

    private static var cache: [String: CGImage] = [:]

    /// A still picture, for small places.
    @MainActor
    static func image(_ symbol: String, size: CGFloat) -> CGImage? {
        let kind = form(symbol), key = "\(kind)|\(Int(size))"
        if let hit = cache[key] { return hit }
        var u = SculptUniforms()
        let s = Float(size)
        u.view = SIMD4(s, s, 2, 1.3)
        u.light = SculptUniforms.key()
        u.set(look(kind))
        u.inst = SIMD4(s / 2, s / 2, s * Float(zoom(kind)), 1)
        u.turn(sculptTurn(yaw: -0.12, pitch: 0.08))
        u.extra.x = kind
        guard let image = SculptEngine.shared?.image(.form, u, width: Int(s * 2), height: Int(s * 2)) else { return nil }
        cache[key] = image
        return image
    }
}

struct WeatherPicture: View {
    let symbol: String
    let size: CGFloat

    var body: some View {
        if let image = WeatherModel.image(symbol, size: size) {
            Image(decorative: image, scale: 2).frame(width: size, height: size)
        } else {
            Image(systemName: symbol).symbolRenderingMode(.multicolor).font(.system(size: size * 0.7))
        }
    }
}

/// A free form that lives: it turns, flows, rains.
struct SculptFormView: NSViewRepresentable {
    let form: Float
    let look: SculptLook
    /// Share of the view's shorter side that makes one unit.
    var zoom: CGFloat = 0.42
    var fps: Double = 24
    var spins = false
    var pulses = false
    @Environment(\.surfaceVisible) private var visible
    /// Glass shows the wallpaper: drawn anew when that arrives or changes, even at rest.
    @ObservedObject private var backdrop = DesktopBackdrop.shared

    func makeNSView(context: Context) -> SculptFormNSView { SculptFormNSView(frame: .zero) }

    func updateNSView(_ view: SculptFormNSView, context: Context) {
        view.form = form
        view.look = look
        view.zoom = zoom
        view.fps = fps
        view.spins = spins
        view.pulses = pulses
        view.follows = true
        view.covered = !visible
        view.render()
        view.wake()
    }
}

@MainActor
final class SculptFormNSView: SculptLayerView {
    var form: Float = 0
    var look = SculptLook()
    var zoom: CGFloat = 0.42
    var spins = false
    var pulses = false
    private var time = Double.random(in: 0...20)
    private var beat = 0.0

    override func advance(_ dt: Double) -> Bool {
        time += dt
        if pulses {
            var target = 0.0
            if NowPlayingService.shared.info?.isPlaying == true {
                let spectrum = SpectrumService.shared
                target = spectrum.isLive ? min(1, (spectrum.levels.prefix(6).max() ?? 0) * 1.2)
                    : pow(max(0, sin(time * .pi * 1.9)), 6) * 0.7
            }
            // Up at once, down slowly, like a membrane.
            beat += (target - beat) * (target > beat ? 0.6 : 0.16)
        }
        return true
    }

    override func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? {
        // The clock of a long session would lose precision in the shader.
        var u = uniforms(size: size, scale: scale, look: look, time: Float(time.truncatingRemainder(dividingBy: 3600)))
        u.inst = SIMD4(size.x / 2, size.y / 2, Float(zoom) * min(size.x, size.y), 1)
        let face = facing(CGPoint(x: bounds.midX, y: bounds.midY))
        u.turn(sculptTurn(yaw: face.yaw + (spins ? Float(time * 0.35).truncatingRemainder(dividingBy: 2 * .pi) : 0), pitch: face.pitch + (spins ? 0.25 : 0)))
        let now = Date(), day = Calendar.current.startOfDay(for: now)
        u.extra = SIMD4(form, Float(beat), Float(now.timeIntervalSince(day)), 0)
        var wall: MTLTexture?
        if look.material == .glass, let window {
            // Where this view lies on the wallpaper.
            let corner = window.convertPoint(toScreen: convert(NSPoint.zero, to: nil))
            let own = NSRect(x: corner.x, y: corner.y - bounds.height, width: bounds.width, height: bounds.height)
            let backdrop = DesktopBackdrop.shared.layer(for: own)
            wall = SculptWall.texture(backdrop)
            if wall != nil { u.wall = SculptWall.mapping(backdrop, rect: own) }
        }
        return SculptEngine.Frame(subject: .form, uniforms: u, wall: wall)
    }
}

// MARK: - The sculpture widget

/// An object on your desk: a drop that beats with the music, a knot, or an orrery whose
/// beads ride the hours, minutes and seconds.
struct SculptureWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm
    @Environment(\.tactStyle) private var style

    private var shape: SculptForm { SculptForm(rawValue: widget.options.sculptForm ?? "") ?? .drop }

    private var look: SculptLook {
        let material = SculptMaterial(rawValue: widget.options.sculptMaterial ?? "") ?? .nacre
        let color = widget.options.sculptColor ?? RGBA(hex: 0x161B26)
        let second: SIMD3<Float>
        if shape == .orrery, let spot = style.spotColor { second = spot.simd } else { second = shape == .orrery ? SIMD3(0.98, 0.42, 0.24) : color.simd }
        return SculptLook(material: material, colorA: color.simd, colorB: second, film: 1.6)
    }

    private func object(_ side: CGFloat) -> some View {
        SculptFormView(form: shape.index, look: look, zoom: shape == .orrery ? 0.50 : 0.46,
                       fps: shape == .orrery ? 20 : 30, spins: shape == .knot, pulses: shape == .drop)
            .frame(width: side, height: side)
            .background(alignment: .bottom) {
                // It floats a little above the desk.
                Ellipse()
                    .fill(RadialGradient(colors: [.black.opacity(0.34), .clear], center: .center, startRadius: 0, endRadius: side * 0.3))
                    .frame(width: side * 0.62, height: side * 0.62)
                    .scaleEffect(y: 0.22)
                    .offset(y: side * 0.27)
            }
    }

    var body: some View {
        switch form {
        case .desktop:
            let size = widget.desktopSize
            object(min(size.width, size.height))
        case .tile(let side):
            object(side)
        case .card:
            VStack(spacing: 8) {
                object(200)
                Text(shape.title).font(style.titleFont(13)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(16)
        }
    }
}
