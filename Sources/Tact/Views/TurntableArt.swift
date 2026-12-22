import SwiftUI
import AppKit

// MARK: - Turntable
//
// The model itself is drawn by the 3D engine (`DeckScene`): case, platter, arm, knob and
// keys. This file holds what is flat: the record's picture, which Core Animation turns
// behind the window the model leaves for it, and the signs on the keys.

enum RecordKind: String, Codable, CaseIterable, Identifiable {
    case black, picture

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: return "Black vinyl"
        case .picture: return "Picture disc"
        }
    }
}

/// Matte black, lit from the upper left: a soft glow over the top, a bright hairline
/// along the lit edges and a dark one below. Prism adds a rim that splits into colors.
struct NoirMaterial<S: InsettableShape>: View {
    let shape: S
    var prism = false

    var body: some View {
        ZStack {
            shape.fill(
                LinearGradient(colors: [Color(white: 0.095), Color(white: 0.045)], startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: Color.white.opacity(0.06), radius: 14, x: 6, y: 8))
                    .shadow(.inner(color: Color.white.opacity(0.32), radius: 1.2, x: 0.8, y: 1.2))
                    .shadow(.inner(color: Color.black.opacity(0.7), radius: 3, x: -1, y: -2))
            )
            NoirGrain.view
                .opacity(0.22)
                .blendMode(.overlay)
                .clipShape(shape)
            if prism {
                shape.strokeBorder(NoirSpectrum.lit, lineWidth: 1.1)
                    .mask(
                        LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .topLeading, endPoint: .center)
                    )
                    .blur(radius: 0.4)
                shape.strokeBorder(NoirSpectrum.under, lineWidth: 0.8)
                    .mask(
                        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.7)], startPoint: .center, endPoint: .bottomTrailing)
                    )
                    .blur(radius: 0.4)
            }
        }
    }
}

/// Fine film grain for matte black surfaces.
enum NoirGrain {
    static let image: CGImage = {
        let side = 160
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var seed: UInt64 = 0xA11CE
        for y in 0..<side {
            for x in 0..<side {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                let v = Double((seed >> 33) & 0xFF) / 255
                context.setFillColor(CGColor(srgbRed: v, green: v, blue: v, alpha: 1))
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        return context.makeImage()!
    }()

    static var view: some View {
        Image(decorative: image, scale: 2)
            .resizable(resizingMode: .tile)
    }
}

// MARK: Platter and record

/// The record itself, everything that turns.
struct RecordDisc: View {
    let diameter: CGFloat
    var artwork: NSImage?
    var kind: RecordKind = .black
    var labelRadius: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.03))
            if kind == .picture {
                cover
                    .frame(width: diameter, height: diameter)
                    .clipShape(Circle())
                    .overlay(Circle().fill(Color.black.opacity(0.14)))
            }
            Grooves(diameter: diameter, picture: kind == .picture, labelRadius: labelRadius)
            if kind == .black {
                label
            }
        }
        .frame(width: diameter, height: diameter)
        .compositingGroup()
    }

    @ViewBuilder
    private var cover: some View {
        if let artwork {
            Image(nsImage: artwork)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
        } else {
            BlankLabel()
        }
    }

    private var label: some View {
        let d = labelRadius * 2
        return ZStack {
            cover
                .frame(width: d, height: d)
                .clipShape(Circle())
            // The paper label is pressed in: a soft rim and a dull finish.
            Circle()
                .fill(Color.clear.shadow(.inner(color: Color.black.opacity(0.5), radius: 2.5, x: 0, y: 0)))
            Circle()
                .strokeBorder(Color.black.opacity(0.45), lineWidth: 0.8)
        }
        .frame(width: d, height: d)
    }
}

/// A label for when nothing plays: the Tact mark, a dot resting on a line, on dark paper.
private struct BlankLabel: View {
    var body: some View {
        GeometryReader { proxy in
            let s = min(proxy.size.width, proxy.size.height)
            ZStack {
                RadialGradient(colors: [Color(white: 0.2), Color(white: 0.1)], center: .center, startRadius: 0, endRadius: s * 0.6)
                Capsule()
                    .fill(Color(white: 0.75))
                    .frame(width: s * 0.3, height: max(1.5, s * 0.035))
                    .offset(y: s * 0.12)
                Circle()
                    .fill(Color(red: 1.0, green: 0.4, blue: 0.12))
                    .frame(width: s * 0.1, height: s * 0.1)
                    .offset(y: s * 0.02)
                Circle()
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.6)
                    .padding(s * 0.08)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// Concentric grooves, with quiet bands between the tracks and a smooth run-out.
private struct Grooves: View {
    let diameter: CGFloat
    let picture: Bool
    let labelRadius: CGFloat

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let outer = diameter / 2
            func ring(_ r: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            }
            // The raised lip at the very edge.
            context.stroke(ring(outer - 0.6), with: .color(Color.white.opacity(0.16)), lineWidth: 0.8)
            context.stroke(ring(outer - 2.2), with: .color(Color.black.opacity(0.6)), lineWidth: 1.6)

            var seed: UInt64 = 0xD15C
            func random() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 11) / Double(1 << 53)
            }
            let start = outer * 0.95
            let end = outer * 0.43
            // Tracks: quiet gaps at a few radii.
            let gaps: [CGFloat] = [0.86, 0.77, 0.66, 0.57, 0.5].map { outer * $0 }
            let step: CGFloat = max(0.55, diameter / 340)
            var r = start
            while r > end {
                let inGap = gaps.contains { abs($0 - r) < step * 1.6 }
                if !inGap {
                    let alpha = (picture ? 0.05 : 0.07) + random() * 0.05
                    context.stroke(ring(r), with: .color(Color.white.opacity(alpha)), lineWidth: step * 0.5)
                    context.stroke(ring(r - step * 0.5), with: .color(Color.black.opacity(picture ? 0.12 : 0.3)), lineWidth: step * 0.45)
                } else {
                    context.stroke(ring(r), with: .color(Color.white.opacity(picture ? 0.02 : 0.035)), lineWidth: step)
                }
                r -= step
            }
            // The run-out: wide, smooth, with one locked groove at the label.
            if !picture {
                context.stroke(ring(labelRadius + 1.5), with: .color(Color.white.opacity(0.09)), lineWidth: 0.6)
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

enum DeckGlyph { case play, pause, previous, next }

/// Play, pause and skip, drawn with soft corners to match the tubes.
struct DeckGlyphShape: Shape {
    let glyph: DeckGlyph

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func triangle(_ x: CGFloat, _ width: CGFloat, pointingRight: Bool) -> Path {
            let points = pointingRight
                ? [CGPoint(x: x, y: rect.minY), CGPoint(x: x + width, y: rect.midY), CGPoint(x: x, y: rect.maxY)]
                : [CGPoint(x: x + width, y: rect.minY), CGPoint(x: x, y: rect.midY), CGPoint(x: x + width, y: rect.maxY)]
            return TubePath.run(points, radius: w * 0.14, closed: true)
        }
        var path = Path()
        switch glyph {
        case .play:
            path.addPath(triangle(rect.minX + w * 0.12, w * 0.82, pointingRight: true))
        case .pause:
            path.addRoundedRect(in: CGRect(x: rect.minX + w * 0.12, y: rect.minY, width: w * 0.28, height: h), cornerSize: CGSize(width: w * 0.08, height: w * 0.08))
            path.addRoundedRect(in: CGRect(x: rect.minX + w * 0.6, y: rect.minY, width: w * 0.28, height: h), cornerSize: CGSize(width: w * 0.08, height: w * 0.08))
        case .next:
            path.addPath(triangle(rect.minX, w * 0.45, pointingRight: true))
            path.addPath(triangle(rect.minX + w * 0.4, w * 0.45, pointingRight: true))
            path.addRoundedRect(in: CGRect(x: rect.maxX - w * 0.13, y: rect.minY + h * 0.06, width: w * 0.13, height: h * 0.88), cornerSize: CGSize(width: w * 0.05, height: w * 0.05))
        case .previous:
            path.addRoundedRect(in: CGRect(x: rect.minX, y: rect.minY + h * 0.06, width: w * 0.13, height: h * 0.88), cornerSize: CGSize(width: w * 0.05, height: w * 0.05))
            path.addPath(triangle(rect.minX + w * 0.15, w * 0.45, pointingRight: false))
            path.addPath(triangle(rect.minX + w * 0.55, w * 0.45, pointingRight: false))
        }
        return path
    }
}

// MARK: - Turning picture

/// The record as one still picture, so Core Animation can turn it without SwiftUI drawing
/// anything while it spins.
@MainActor
enum RecordPicture {
    static func side(_ diameter: CGFloat) -> CGFloat { diameter + 16 }

    private static var cache: [String: CGImage] = [:]

    /// `lit` leaves the light to the 3D model and adds faint streaks, so one sees it spin.
    static func image(diameter: CGFloat, artwork: NSImage?, kind: RecordKind, labelRadius: CGFloat, lit: Bool = false) -> CGImage? {
        let art = artwork.map { String(UInt(bitPattern: ObjectIdentifier($0).hashValue)) } ?? "none"
        let key = "\(Int(diameter))|\(art)|\(kind.rawValue)|\(Int(labelRadius))|\(lit)"
        if let cached = cache[key] { return cached }
        let side = lit ? diameter : side(diameter)
        let disc = RecordDisc(diameter: diameter, artwork: artwork, kind: kind, labelRadius: labelRadius)
        let view = ZStack {
            if lit {
                disc
                if kind == .black { RecordStreaks(diameter: diameter, labelRadius: labelRadius) }
            } else {
                disc.shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)
            }
        }
        .frame(width: side, height: side)
        let renderer = ImageRenderer(content: view)
        renderer.scale = max(2, NSScreen.screens.map(\.backingScaleFactor).max() ?? 2)
        guard let image = renderer.cgImage else { return nil }
        if cache.count > 12 { cache.removeAll() }
        cache[key] = image
        return image
    }
}

/// Uneven pressing: pale rays that turn with the record.
private struct RecordStreaks: View {
    let diameter: CGFloat
    let labelRadius: CGFloat

    var body: some View {
        let stops: [Gradient.Stop] = [0, 0.75, 0.1, 0.5, 0, 0, 0.35, 0.05, 0.9, 0.2, 0, 0.45, 0].enumerated().map {
            Gradient.Stop(color: Color.white.opacity($0.element * 0.55), location: Double($0.offset) / 12)
        }
        Path { path in
            path.addEllipse(in: CGRect(x: 0, y: 0, width: diameter, height: diameter))
            path.addEllipse(in: CGRect(x: 0, y: 0, width: diameter, height: diameter).insetBy(dx: diameter / 2 - labelRadius, dy: diameter / 2 - labelRadius))
        }
        .fill(AngularGradient(stops: stops, center: .center), style: FillStyle(eoFill: true))
        .frame(width: diameter, height: diameter)
    }
}

/// Turns a picture at 33⅓ rpm on the render server. Starting and stopping ease in and out
/// like a real platter.
struct SpinningPicture: NSViewRepresentable {
    let image: CGImage?
    let spinning: Bool
    var rpm: Double = 100.0 / 3

    func makeNSView(context: Context) -> SpinningPictureView {
        let view = SpinningPictureView()
        view.update(image: image, spinning: spinning, rpm: rpm)
        return view
    }

    func updateNSView(_ view: SpinningPictureView, context: Context) {
        view.update(image: image, spinning: spinning, rpm: rpm)
    }
}

final class SpinningPictureView: NSView {
    private let disc = CALayer()
    /// Lies under the disc; tilts it when the record is seen at an angle.
    private let plate = CALayer()
    /// Side of the picture on the plate, and how the plate is seen. Nil: flat, filling the view.
    var pose: (side: CGFloat, transform: CATransform3D)? { didSet { place() } }
    private var spinning = false
    private var angle: CGFloat = 0
    private var speed: CGFloat = 0

    private static let key = "transform.rotation.z"

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        disc.contentsGravity = .resizeAspect
        disc.minificationFilter = .trilinear
        plate.anchorPoint = .zero
        plate.addSublayer(disc)
        layer?.addSublayer(plate)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        place()
    }

    private func place() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let pose {
            disc.bounds = CGRect(x: 0, y: 0, width: pose.side, height: pose.side)
            disc.position = .zero
            plate.transform = pose.transform
        } else {
            disc.bounds = bounds
            disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
        }
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        disc.contentsScale = window?.backingScaleFactor ?? 2
    }

    func update(image: CGImage?, spinning: Bool, rpm: Double) {
        if let image, disc.contents == nil || (disc.contents as! CGImage) !== image {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            disc.contents = image
            CATransaction.commit()
        }
        speed = CGFloat(rpm / 60 * 2 * .pi)
        guard spinning != self.spinning else { return }
        self.spinning = spinning
        // Where the platter is right now. Core Animation's angle runs clockwise on screen when negative.
        let now = (disc.presentation()?.value(forKeyPath: Self.key) as? CGFloat) ?? angle
        disc.removeAllAnimations()
        if spinning {
            let rampTime: CFTimeInterval = 0.7
            let rampEnd = now - speed * CGFloat(rampTime) / 2
            let ramp = CABasicAnimation(keyPath: Self.key)
            ramp.fromValue = now
            ramp.toValue = rampEnd
            ramp.duration = rampTime
            ramp.timingFunction = CAMediaTimingFunction(name: .easeIn)
            ramp.fillMode = .forwards
            ramp.isRemovedOnCompletion = false
            disc.add(ramp, forKey: "ramp")
            let turn = CABasicAnimation(keyPath: Self.key)
            turn.fromValue = rampEnd
            turn.toValue = rampEnd - 2 * .pi
            turn.duration = 2 * .pi / Double(speed)
            turn.repeatCount = .infinity
            // Smooth at this speed, and a 240 Hz screen need not redraw for it every time.
            turn.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            turn.beginTime = disc.convertTime(CACurrentMediaTime(), from: nil) + rampTime
            disc.add(turn, forKey: "turn")
            angle = now
        } else {
            let coast: CFTimeInterval = 1.4
            let end = now - speed * CGFloat(coast) / 2
            let stop = CABasicAnimation(keyPath: Self.key)
            stop.fromValue = now
            stop.toValue = end
            stop.duration = coast
            stop.timingFunction = CAMediaTimingFunction(name: .easeOut)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            disc.setValue(end, forKeyPath: Self.key)
            CATransaction.commit()
            disc.add(stop, forKey: "stop")
            angle = end
        }
    }
}
