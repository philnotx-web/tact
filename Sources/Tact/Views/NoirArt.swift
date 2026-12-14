import SwiftUI
import AppKit

// MARK: - Noir
//
// Things drawn only with light: thick tubes in black, lit from the upper left,
// with a thin bright rim, a soft spill on whatever lies behind and a shadow that
// sinks into it. Three finishes: Graphite (soft grey light on black), Prism
// (a dispersed rainbow on the rims) and Light (tubes that glow, made of fine
// vertical streaks).

enum NoirFinish: String, Codable, CaseIterable, Identifiable {
    case graphite, prism, light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .graphite: return "Graphite"
        case .prism: return "Prism"
        case .light: return "Light"
        }
    }
}

// MARK: - Tube center lines

/// Straight runs joined by round bends: the skeleton every tube is drawn from.
enum TubePath {
    /// A run through `points`; every corner becomes a bend of up to `radius`.
    /// A single point makes a ball.
    static func run(_ points: [CGPoint], radius: CGFloat, closed: Bool = false) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        guard points.count > 1 else {
            path.move(to: first)
            path.addLine(to: CGPoint(x: first.x + 0.01, y: first.y))
            return path
        }
        let n = points.count
        func length(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }
        // A run shared by two bends gives each of them half of its length.
        func bend(_ i: Int) -> CGFloat {
            let p = points[i]
            let prev = points[(i - 1 + n) % n]
            let next = points[(i + 1) % n]
            let prevShared = closed || i - 1 > 0
            let nextShared = closed || i + 1 < n - 1
            return max(0, min(radius,
                              length(prev, p) * (prevShared ? 0.5 : 1),
                              length(p, next) * (nextShared ? 0.5 : 1)))
        }
        if closed {
            let start = CGPoint(x: (points[0].x + points[1].x) / 2, y: (points[0].y + points[1].y) / 2)
            path.move(to: start)
            for k in 1...n {
                let i = k % n
                path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % n], radius: bend(i))
            }
            path.addLine(to: start)
            path.closeSubpath()
        } else {
            path.move(to: first)
            for i in 1..<(n - 1) {
                path.addArc(tangent1End: points[i], tangent2End: points[i + 1], radius: bend(i))
            }
            path.addLine(to: points[n - 1])
        }
        return path
    }
}

/// Digits and a colon bent from one tube, like neon or a paper clip.
enum TubeGlyphs {
    private struct Run {
        var points: [CGPoint]
        var closed = false
        init(_ points: [(CGFloat, CGFloat)], closed: Bool = false) {
            self.points = points.map { CGPoint(x: $0.0, y: $0.1) }
            self.closed = closed
        }
    }

    /// Width of a character cell for a cell height; digits share one width so the time does not jump.
    static func advance(_ c: Character, height: CGFloat) -> CGFloat {
        c == ":" ? height * 0.26 : height * 0.58
    }

    // Each run lives in a 0…1 box with y going down.
    private static func runs(_ c: Character) -> [Run] {
        switch c {
        case "0": return [Run([(0, 0), (1, 0), (1, 1), (0, 1)], closed: true)]
        case "1": return [Run([(0.18, 0.1), (0.62, 0), (0.62, 1)])]
        case "2": return [Run([(0, 0), (1, 0), (1, 0.5), (0, 0.5), (0, 1), (1, 1)])]
        case "3": return [Run([(0, 0), (1, 0), (1, 1), (0, 1)]), Run([(0.32, 0.5), (1, 0.5)])]
        case "4": return [Run([(0, 0), (0, 0.56), (1, 0.56)]), Run([(1, 0), (1, 1)])]
        case "5": return [Run([(1, 0), (0, 0), (0, 0.5), (1, 0.5), (1, 1), (0, 1)])]
        case "6": return [Run([(1, 0), (0, 0), (0, 1), (1, 1), (1, 0.5), (0, 0.5)])]
        case "7": return [Run([(0, 0), (1, 0), (1, 1)])]
        case "8": return [Run([(0, 0), (1, 0), (1, 0.5), (0, 0.5)], closed: true),
                          Run([(0, 0.5), (1, 0.5), (1, 1), (0, 1)], closed: true)]
        case "9": return [Run([(1, 0.5), (0, 0.5), (0, 0), (1, 0), (1, 1), (0, 1)])]
        case ":": return [Run([(0.5, 0.3)]), Run([(0.5, 0.72)])]
        default: return []
        }
    }

    /// The center lines of one character inside `box`, for a tube of the given diameter.
    /// `bend` is the corner radius as a share of half the inner width (1 = round ends).
    static func path(_ c: Character, in box: CGRect, tube: CGFloat, bend: CGFloat = 1) -> Path {
        let inner = box.insetBy(dx: tube / 2, dy: tube / 2)
        let radius = bend * inner.width / 2
        var path = Path()
        for run in runs(c) {
            let points = run.points.map { CGPoint(x: inner.minX + $0.x * inner.width, y: inner.minY + $0.y * inner.height) }
            path.addPath(TubePath.run(points, radius: radius, closed: run.closed))
        }
        return path
    }

    /// A whole string laid out from `origin`, each cell `height` tall with `gap` between cells.
    static func line(_ text: String, height: CGFloat, tube: CGFloat, gap: CGFloat, bend: CGFloat = 1,
                     origin: CGPoint = .zero) -> (path: Path, width: CGFloat) {
        var path = Path()
        var x = origin.x
        for (index, c) in text.enumerated() {
            if index > 0 { x += gap }
            let width = advance(c, height: height)
            path.addPath(self.path(c, in: CGRect(x: x, y: origin.y, width: width, height: height), tube: tube, bend: bend))
            x += width
        }
        return (path, x - origin.x)
    }
}

// MARK: - Drawing a tube

/// The area a tube covers: its center lines stroked to full width with round ends.
struct TubeShape: Shape {
    let path: Path
    let tube: CGFloat

    func path(in rect: CGRect) -> Path {
        path.strokedPath(StrokeStyle(lineWidth: tube, lineCap: .round, lineJoin: .round))
    }
}

/// Draws center lines as lit tubes in one of the finishes.
/// Leave about one tube of room on every side for the light and the shadow.
///
/// The light is drawn with inner shadows of the whole tube outline, so where two
/// runs meet they share one surface and no rim leaks into a neighbor.
struct TubeArt: View {
    let path: Path
    let tube: CGFloat
    var finish: NoirFinish = .graphite
    /// Light and shadow falling on the background.
    var spill: Bool = true

    var body: some View {
        let shape = TubeShape(path: path, tube: tube)
        ZStack {
            if spill { ground(shape, tube) }
            switch finish {
            case .graphite: graphite(shape, tube)
            case .prism: prism(shape, tube)
            case .light: light(shape, tube)
            }
        }
    }

    /// What the tube does to the ground: a soft shadow that sinks it in, and the light it lets past.
    @ViewBuilder
    private func ground(_ shape: TubeShape, _ w: CGFloat) -> some View {
        shape.fill(Color.black.opacity(0.45))
            .scaleEffect(1.0)
            .offset(x: w * 0.06, y: w * 0.28)
            .blur(radius: w * 0.9)
        shape.fill(Color.black.opacity(0.5))
            .offset(x: w * 0.04, y: w * 0.16)
            .blur(radius: w * 0.22)
        switch finish {
        case .graphite:
            shape.fill(Color.white.opacity(0.09))
                .offset(y: w * 0.25)
                .blur(radius: w * 0.7)
        case .prism:
            shape.fill(Color.white.opacity(0.34))
                .offset(x: w * 0.03, y: w * 0.3)
                .blur(radius: w * 0.38)
        case .light:
            EmptyView()
        }
    }

    // Graphite: black, lit from the upper left by a big soft light.
    private func graphite(_ shape: TubeShape, _ w: CGFloat) -> some View {
        shape.fill(
            Color(white: 0.028)
                .shadow(.inner(color: Color.white.opacity(0.1), radius: w * 0.12, x: -w * 0.16, y: -w * 0.2))
                .shadow(.inner(color: Color(white: 0.46), radius: w * 0.2, x: w * 0.2, y: w * 0.26))
                .shadow(.inner(color: Color(white: 0.92), radius: w * 0.025, x: w * 0.035, y: w * 0.05))
        )
    }

    /// A mask that is white along the lit (or the far) inner edge of the tube.
    private func rim(_ shape: TubeShape, _ w: CGFloat, lit: Bool, width: CGFloat, softness: CGFloat) -> some View {
        let sign: CGFloat = lit ? 1 : -1
        return shape.fill(
            Color.black.shadow(.inner(color: .white, radius: w * softness, x: sign * w * width, y: sign * w * width * 1.25))
        )
        .luminanceToAlpha()
    }

    // Prism: black glass whose rims split the light into colors.
    @ViewBuilder
    private func prism(_ shape: TubeShape, _ w: CGFloat) -> some View {
        shape.fill(Color(white: 0.012))
        NoirSpectrum.lit
            .mask(rim(shape, w, lit: true, width: 0.13, softness: 0.05))
        NoirSpectrum.under
            .mask(rim(shape, w, lit: false, width: 0.09, softness: 0.04))
            .opacity(0.85)
        shape.fill(
            Color.clear
                .shadow(.inner(color: Color.white.opacity(0.95), radius: w * 0.012, x: w * 0.025, y: w * 0.035))
        )
    }

    // Light: the tube is a curtain of streaks, bright at the top.
    @ViewBuilder
    private func light(_ shape: TubeShape, _ w: CGFloat) -> some View {
        NoirStreaks.view
            .mask(shape)
            .blur(radius: w * 0.55)
            .opacity(0.9)
        ZStack {
            NoirStreaks.view
            LinearGradient(stops: [
                .init(color: .white, location: 0),
                .init(color: Color(white: 0.78), location: 0.45),
                .init(color: Color(white: 0.3), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            .blendMode(.multiply)
        }
        .mask(shape)
        shape.fill(
            Color.clear
                .shadow(.inner(color: Color.black.opacity(0.6), radius: w * 0.14, x: -w * 0.16, y: -w * 0.2))
                .shadow(.inner(color: Color.white.opacity(0.9), radius: w * 0.03, x: w * 0.04, y: w * 0.05))
        )
    }
}

/// The colors the Prism rims split into, laid out across one glyph.
enum NoirSpectrum {
    static let lit = LinearGradient(stops: [
        .init(color: Color(red: 1.0, green: 0.38, blue: 0.1), location: 0.0),
        .init(color: Color(red: 1.0, green: 0.8, blue: 0.22), location: 0.22),
        .init(color: Color(red: 1.0, green: 0.98, blue: 0.92), location: 0.45),
        .init(color: Color(red: 0.45, green: 0.92, blue: 1.0), location: 0.68),
        .init(color: Color(red: 0.25, green: 0.42, blue: 1.0), location: 1.0)
    ], startPoint: .leading, endPoint: .trailing)

    static let under = LinearGradient(stops: [
        .init(color: Color(red: 0.3, green: 0.35, blue: 1.0), location: 0.0),
        .init(color: Color(red: 0.7, green: 0.3, blue: 0.95), location: 0.35),
        .init(color: Color(red: 1.0, green: 0.45, blue: 0.25), location: 0.7),
        .init(color: Color(red: 1.0, green: 0.85, blue: 0.3), location: 1.0)
    ], startPoint: .leading, endPoint: .trailing)
}

/// A line of tube glyphs. Prism lays its colors out per glyph, the others over the whole line.
struct TubeText: View {
    let text: String
    let height: CGFloat
    var finish: NoirFinish = .graphite
    var spill = true

    var tube: CGFloat { (height * 0.165).rounded() }
    var gap: CGFloat { height * 0.17 }
    /// Room around the glyphs for light and shadow.
    var pad: CGFloat { tube * 1.4 }

    static func width(of text: String, height: CGFloat) -> CGFloat {
        let chars = Array(text)
        let gap = height * 0.17
        return chars.reduce(0) { $0 + TubeGlyphs.advance($1, height: height) } + gap * CGFloat(max(0, chars.count - 1))
    }

    var body: some View {
        let width = Self.width(of: text, height: height)
        Group {
            if finish == .prism {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                        TubeArt(
                            path: TubeGlyphs.path(cell.char, in: CGRect(x: pad, y: pad, width: cell.width, height: height), tube: tube),
                            tube: tube, finish: finish, spill: spill
                        )
                        .frame(width: cell.width + pad * 2, height: height + pad * 2)
                        .offset(x: cell.x)
                    }
                }
            } else {
                TubeArt(
                    path: TubeGlyphs.line(text, height: height, tube: tube, gap: gap, origin: CGPoint(x: pad, y: pad)).path,
                    tube: tube, finish: finish, spill: spill
                )
            }
        }
        .frame(width: width + pad * 2, height: height + pad * 2, alignment: .topLeading)
        .padding(-pad)
    }

    private var cells: [(char: Character, x: CGFloat, width: CGFloat)] {
        var x: CGFloat = 0
        var out: [(Character, CGFloat, CGFloat)] = []
        for (index, c) in text.enumerated() {
            if index > 0 { x += gap }
            let width = TubeGlyphs.advance(c, height: height)
            out.append((c, x, width))
            x += width
        }
        return out
    }
}

/// Vertical streaks of light, mostly cold white with a few warm and cyan threads.
enum NoirStreaks {
    static let image: CGImage = {
        let width = 1600
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(data: nil, width: width, height: 1, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var seed: UInt64 = 0x5EED_1234
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        // A slow swell of brightness with hairlines on top, like light through a pleated curtain.
        var swell = 0.8
        var x = 0
        while x < width {
            swell += (random() - 0.5) * 0.12
            swell = min(1, max(0.55, swell))
            let span = 1 + Int(random() * random() * 3)
            var value = swell * (0.82 + random() * 0.18)
            let roll = random()
            if roll < 0.08 { value = 1 } else if roll < 0.13 { value *= 0.45 }
            var color = (r: 0.84 * value, g: 0.9 * value, b: 1.0 * value)
            let tint = random()
            if tint < 0.018 {
                color = (1.0 * value, 0.56 * value, 0.22 * value)
            } else if tint < 0.026 {
                color = (1.0 * value, 0.3 * value, 0.26 * value)
            } else if tint < 0.045 {
                color = (0.55 * value, 0.92 * value, 1.0 * value)
            }
            context.setFillColor(CGColor(srgbRed: color.r, green: color.g, blue: color.b, alpha: 1))
            context.fill(CGRect(x: x, y: 0, width: span, height: 1))
            x += span
        }
        return context.makeImage()!
    }()

    static var view: some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .interpolation(.medium)
    }
}
