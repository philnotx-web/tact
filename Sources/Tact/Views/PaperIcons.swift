import SwiftUI
import AppKit

// Paper-cut icons: every motif is cut by hand from colored card and stacked
// in layers, each casting a soft shadow on the one below, like a shadow box.
// The same apps get a motif as in the crafted set; only the craft differs.

/// One paper-cut icon, on the 100 × 100 canvas.
struct PaperArt: View {
    let motif: CraftMotif
    let appIcon: NSImage
    let tint: CraftColor
    let glyph: String?
    let now: Date

    var body: some View {
        let tint = tint.papery
        switch motif {
        case .settings:
            PaperCard(Pulp.night) { PaperSettings() }
        case .mail:
            PaperCard(CraftColor(hex: 0x7FA8C9)) { PaperMail() }
        case .plane:
            PaperCard(CraftColor(hex: 0x78B2DB)) { PaperPlane() }
        case .code:
            PaperCard(Pulp.navy) { PaperCode(tint: tint) }
        case .terminal:
            PaperCard(Pulp.ink) { PaperTerminal() }
        case .launcher:
            PaperCard(CraftColor(hex: 0xEFE5D3)) { PaperLauncher() }
        case .clay:
            PaperCard(tint.darker(0.14)) { PaperBloom(tint: tint) }
        case .chat:
            PaperCard(tint.darker(0.06)) { PaperChat(tint: tint) }
        case .compass:
            PaperCard(tint) { PaperCompass(tint: tint) }
        case .vinyl:
            PaperCard(Pulp.sand) { PaperVinyl(tint: tint) }
        case .music:
            PaperCard(tint.darker(0.05)) { PaperMusic(tint: tint) }
        case .brick:
            PaperCard(CraftColor(hex: 0xEFE5D3)) { PaperBricks() }
        case .voxel:
            PaperCard(CraftColor(hex: 0x9CCBEA)) { PaperVoxel() }
        case .drawer:
            PaperCard(CraftColor(hex: 0x7FB2D6)) { PaperFolder() }
        case .box:
            PaperCard(CraftColor(hex: 0x2F5D8A)) { PaperDownloads() }
        case .bin(let full):
            PaperCard(CraftColor(hex: 0xDCD4C6)) { PaperBin(full: full) }
        case .calendar:
            PaperCard(Pulp.mustard) { PaperCalendar(date: now) }
        case .clock:
            PaperCard(Pulp.sage) { PaperClock(date: now) }
        case .notepad:
            PaperCard(Pulp.coral) { PaperNotepad() }
        case .checklist:
            PaperCard(Pulp.blue) { PaperChecklist() }
        case .lacquer:
            PaperCard(tint) { PaperGlyph(tint: tint, glyph: glyph ?? "app.fill") }
        case .original:
            PaperCard(Pulp.sand.mixed(with: tint, 0.3)) { PaperSticker(icon: appIcon) }
        }
    }
}

// MARK: - Card colors

/// Colored card, a little dusty, as paper is.
private enum Pulp {
    static let ivory = CraftColor(hex: 0xFBF7EF)
    static let cream = CraftColor(hex: 0xF3EADB)
    static let sand = CraftColor(hex: 0xE6D8BF)
    static let kraft = CraftColor(hex: 0xC79F6E)
    static let kraftLight = CraftColor(hex: 0xDDBA88)
    static let terracotta = CraftColor(hex: 0xD9683F)
    static let coral = CraftColor(hex: 0xEE8A6B)
    static let mustard = CraftColor(hex: 0xE7B33E)
    static let sage = CraftColor(hex: 0x9DB89A)
    static let teal = CraftColor(hex: 0x2F7F86)
    static let blue = CraftColor(hex: 0x3E6FB0)
    static let navy = CraftColor(hex: 0x243B5A)
    static let night = CraftColor(hex: 0x2F3A4A)
    static let slate = CraftColor(hex: 0x5B6B80)
    static let ink = CraftColor(hex: 0x23262E)
    static let blush = CraftColor(hex: 0xF2B8B0)
    static let plum = CraftColor(hex: 0x8E5C8A)
    static let red = CraftColor(hex: 0xD94A3D)
}

extension CraftColor {
    fileprivate func mixed(with other: CraftColor, _ t: Double) -> CraftColor {
        CraftColor(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }

    /// An app's color as dyed card: a touch duller than on a screen.
    fileprivate var papery: CraftColor { mixed(with: CraftColor(hex: 0xD8CBB4), 0.16) }
}

// MARK: - Paper texture

enum PaperNoise {
    /// Hand-made sheet: cloudy unevenness and short fibers, light and dark,
    /// around a neutral grey, for soft-light blending.
    static let fibers: CGImage = {
        let side = 256
        let gray = CGColorSpaceCreateDeviceGray()
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
            space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        var random = CraftRandom(seed: 23)
        for _ in 0..<70 {
            let center = CGPoint(x: random.next() * 256, y: random.next() * 256)
            let radius = 10 + random.next() * 40
            let level = random.next() < 0.5 ? 0.4 : 0.6
            let colors = [CGColor(gray: level, alpha: 0.4), CGColor(gray: level, alpha: 0)] as CFArray
            let gradient = CGGradient(colorsSpace: gray, colors: colors, locations: [0, 1])!
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        }
        context.setLineCap(.round)
        for _ in 0..<1100 {
            let start = CGPoint(x: random.next() * 256, y: random.next() * 256)
            let angle = CGFloat(random.next() * .pi * 2)
            let length = CGFloat(3 + random.next() * 12)
            let bend = CGFloat((random.next() - 0.5) * 6)
            let end = CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length)
            let control = CGPoint(x: (start.x + end.x) / 2 - sin(angle) * bend, y: (start.y + end.y) / 2 + cos(angle) * bend)
            let light = random.next() < 0.55
            context.setStrokeColor(gray: light ? 0.92 : 0.18, alpha: 0.12 + random.next() * 0.22)
            context.setLineWidth(0.35 + random.next() * 0.8)
            context.move(to: start)
            context.addQuadCurve(to: end, control: control)
            context.strokePath()
        }
        return context.makeImage()!
    }()
}

extension View {
    /// Fibers and grain over a flat color; `seed` turns the sheet, so stacked
    /// layers don't share one pattern.
    fileprivate func paperTexture(_ seed: UInt64, strength: Double = 1) -> some View {
        let turn = Double(seed % 4) * 90
        let flip: CGFloat = seed % 8 >= 4 ? -1 : 1
        return self
            .overlay(
                Image(decorative: PaperNoise.fibers, scale: 1)
                    .resizable()
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(turn))
                    .scaleEffect(x: flip, y: 1)
                    .blendMode(.softLight)
                    .opacity(0.75 * strength)
            )
            .overlay(
                Image(decorative: CraftNoise.grain, scale: 2)
                    .resizable(resizingMode: .tile)
                    .blendMode(.overlay)
                    .opacity(0.12 * strength)
            )
    }
}

// MARK: - Cutting

/// A path drawn on the 100 × 100 canvas, scaled to wherever it is shown.
private struct CanvasShape: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        path.applying(CGAffineTransform(a: rect.width / 100, b: 0, c: 0, d: rect.height / 100, tx: rect.minX, ty: rect.minY))
    }
}

/// Scissors are never quite straight: every edge is nudged by a slow, smooth
/// wobble that depends only on where it is, so edges two pieces share stay
/// together.
private enum PaperEdge {
    static func cut(_ path: Path, amount: CGFloat, seed: UInt64) -> Path {
        guard amount > 0 else { return path }
        var random = CraftRandom(seed: seed &+ 7)
        let phases = (0..<4).map { _ in CGFloat(random.next() * 2 * .pi) }
        func nudge(_ point: CGPoint) -> CGPoint {
            let dx = sin(point.y * 0.61 + phases[0]) * 0.6 + sin(point.y * 1.7 + point.x * 0.3 + phases[1]) * 0.4
            let dy = sin(point.x * 0.57 + phases[2]) * 0.6 + sin(point.x * 1.9 + point.y * 0.27 + phases[3]) * 0.4
            return CGPoint(x: point.x + dx * amount, y: point.y + dy * amount)
        }
        var result = Path()
        var last = CGPoint.zero
        var start = CGPoint.zero
        func line(to target: CGPoint) {
            let steps = max(1, Int(hypot(target.x - last.x, target.y - last.y) / 1.5))
            for step in 1...steps {
                let t = CGFloat(step) / CGFloat(steps)
                result.addLine(to: nudge(CGPoint(x: last.x + (target.x - last.x) * t, y: last.y + (target.y - last.y) * t)))
            }
            last = target
        }
        path.cgPath.flattened(threshold: 0.3).applyWithBlock { element in
            let points = element.pointee.points
            switch element.pointee.type {
            case .moveToPoint:
                last = points[0]
                start = last
                result.move(to: nudge(last))
            case .addLineToPoint:
                line(to: points[0])
            case .addQuadCurveToPoint:
                line(to: points[1])
            case .addCurveToPoint:
                line(to: points[2])
            case .closeSubpath:
                line(to: start)
                result.closeSubpath()
            @unknown default:
                break
            }
        }
        return result
    }
}

/// One piece of card: a flat color with paper's texture, a light catching its
/// top edge and a shadow on whatever lies under it. `lift` is how far above.
private struct PaperCut: View {
    let path: Path
    let color: CraftColor
    var lift: CGFloat = 1
    var wobble: CGFloat = 0.5
    var seed: UInt64 = 1

    var body: some View {
        PaperFacets(facets: [PaperFacet(path, color)], lift: lift, wobble: wobble, seed: seed)
    }
}

private struct PaperFacet {
    let path: Path
    let color: CraftColor

    init(_ path: Path, _ color: CraftColor) {
        self.path = path
        self.color = color
    }
}

/// Several pieces cut and folded as one, like the faces of a paper plane: one
/// shadow for all of them, no shadow between them.
private struct PaperFacets: View {
    let facets: [PaperFacet]
    var lift: CGFloat = 1
    var wobble: CGFloat = 0.5
    var seed: UInt64 = 1

    var body: some View {
        let cuts = facets.map { PaperEdge.cut($0.path, amount: wobble, seed: seed) }
        ZStack {
            ForEach(cuts.indices, id: \.self) { index in
                let shape = CanvasShape(path: cuts[index])
                let bounds = cuts[index].boundingRect
                facets[index].color.color
                    .paperTexture(seed &+ UInt64(index))
                    .frame(width: 100, height: 100)
                    .clipShape(shape)
                    .overlay(
                        // The cut edge: lit along the top, darker along the bottom.
                        shape.stroke(LinearGradient(stops: [
                            .init(color: .white.opacity(0.55), location: 0),
                            .init(color: .white.opacity(0), location: 0.35),
                            .init(color: .black.opacity(0), location: 0.7),
                            .init(color: .black.opacity(0.18), location: 1)
                        ], startPoint: UnitPoint(x: 0.5, y: bounds.minY / 100), endPoint: UnitPoint(x: 0.5, y: bounds.maxY / 100)), lineWidth: 1.1)
                        .clipShape(shape)
                    )
            }
        }
        .frame(width: 100, height: 100)
        .compositingGroup()
        .shadow(color: .black.opacity(0.32), radius: 0.6 + 1.3 * lift, x: 0.25 * lift, y: 0.5 + 1.0 * lift)
    }
}

/// The card's outline, cut once.
private let paperCardEdge = CanvasShape(path: PaperEdge.cut(Cut.rect(0, 0, 100, 100, 22.5), amount: 0.35, seed: 99))

/// The card every paper icon is built on: a sheet with slightly hand-cut
/// corners, its rim shading the layers inside, lying on the Dock.
private struct PaperCard<Content: View>: View {
    let color: CraftColor
    let content: Content

    init(_ color: CraftColor, @ViewBuilder content: () -> Content) {
        self.color = color
        self.content = content()
    }

    var body: some View {
        let edge = paperCardEdge
        ZStack {
            color.color.paperTexture(3)
            content
            // The box's rim: a little shade inside the top and sides.
            edge.stroke(Color.black.opacity(0.22), lineWidth: 6)
                .blur(radius: 3)
                .offset(y: 1.5)
        }
        .frame(width: 100, height: 100)
        .clipShape(edge)
        .overlay(
            edge.stroke(LinearGradient(stops: [
                .init(color: .white.opacity(0.5), location: 0),
                .init(color: .white.opacity(0), location: 0.25),
                .init(color: .black.opacity(0), location: 0.75),
                .init(color: .black.opacity(0.2), location: 1)
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1.4)
            .clipShape(edge)
        )
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 0.8, y: 0.9)
        .shadow(color: .black.opacity(0.22), radius: 4, y: 3.5)
        .scaleEffect(0.9)
        .offset(y: -2)
    }
}

// MARK: - Shapes on the canvas

private enum Cut {
    static func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
    }

    static func ring(_ cx: CGFloat, _ cy: CGFloat, _ outer: CGFloat, _ inner: CGFloat) -> Path {
        circle(cx, cy, outer).subtracting(circle(cx, cy, inner))
    }

    static func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    /// A strip of card along a line, round at the ends.
    static func stroke(_ points: [(CGFloat, CGFloat)], width: CGFloat) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        return path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    static func union(_ paths: [Path]) -> Path {
        guard var result = paths.first else { return Path() }
        for path in paths.dropFirst() { result = result.union(path) }
        return result
    }

    /// A point `radius` from the center, `degrees` clockwise from straight up.
    static func point(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat, _ degrees: Double) -> CGPoint {
        let angle = degrees * .pi / 180
        return CGPoint(x: cx + radius * CGFloat(sin(angle)), y: cy - radius * CGFloat(cos(angle)))
    }

    static func gear(_ cx: CGFloat, _ cy: CGFloat, outer: CGFloat, depth: CGFloat, teeth: Int, turn: Double) -> Path {
        let root = outer - depth
        let step = 360 / Double(teeth)
        var path = Path()
        for tooth in 0..<teeth {
            let middle = turn + Double(tooth) * step
            let corners: [(CGFloat, Double)] = [
                (root, -0.27), (outer, -0.16), (outer, 0.16), (root, 0.27), (root, 0.5)
            ]
            for (index, corner) in corners.enumerated() {
                let point = point(cx, cy, corner.0, middle + corner.1 * step)
                if tooth == 0 && index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        path.closeSubpath()
        return path
    }

    /// Round petals around a center, like a paper flower or a sun.
    static func bloom(_ cx: CGFloat, _ cy: CGFloat, inner: CGFloat, outer: CGFloat, petals: Int, turn: Double) -> Path {
        let step = 360 / Double(petals)
        // A quadratic petal peaks halfway between its ends and its control.
        let reach = 2 * outer - inner * CGFloat(cos(step / 2 * .pi / 180))
        var path = Path()
        path.move(to: point(cx, cy, inner, turn))
        for petal in 0..<petals {
            let from = turn + Double(petal) * step
            path.addQuadCurve(to: point(cx, cy, inner, from + step), control: point(cx, cy, reach, from + step / 2))
        }
        path.closeSubpath()
        return path
    }

    /// Hills of cloud along the bottom of the card.
    static func clouds(_ bumps: [(CGFloat, CGFloat, CGFloat)], floor: CGFloat) -> Path {
        union(bumps.map { circle($0.0, $0.1, $0.2) } + [rect(-10, floor, 120, 30)])
    }
}

extension Path {
    fileprivate func turned(_ degrees: Double, around x: CGFloat, _ y: CGFloat) -> Path {
        applying(CGAffineTransform(translationX: x, y: y)
            .rotated(by: degrees * .pi / 180)
            .translatedBy(x: -x, y: -y))
    }

    fileprivate func scaled(_ factor: CGFloat, around x: CGFloat, _ y: CGFloat) -> Path {
        applying(CGAffineTransform(translationX: x, y: y)
            .scaledBy(x: factor, y: factor)
            .translatedBy(x: -x, y: -y))
    }

    fileprivate func moved(_ dx: CGFloat, _ dy: CGFloat) -> Path {
        applying(CGAffineTransform(translationX: dx, y: dy))
    }
}

// MARK: - System Settings: a tunnel of gears

private struct PaperSettings: View {
    var body: some View {
        ZStack {
            PaperCut(path: Cut.gear(50, 50, outer: 42, depth: 6.5, teeth: 10, turn: 0).subtracting(Cut.circle(50, 50, 28)),
                     color: Pulp.slate, seed: 1)
            PaperCut(path: Cut.gear(50, 50, outer: 32, depth: 5.5, teeth: 8, turn: 11).subtracting(Cut.circle(50, 50, 19)),
                     color: CraftColor(hex: 0x8C9AAE), seed: 2)
            PaperCut(path: Cut.gear(50, 50, outer: 22, depth: 4.5, teeth: 6, turn: 26).subtracting(Cut.circle(50, 50, 9.5)),
                     color: CraftColor(hex: 0xCBD3DD), seed: 3)
            PaperCut(path: Cut.circle(50, 50, 5.5), color: Pulp.mustard, lift: 0.8, seed: 4)
        }
    }
}

// MARK: - Mail: an open envelope with a letter

private struct PaperMail: View {
    var body: some View {
        ZStack {
            // The flap, opened up behind the letter.
            PaperCut(path: Cut.poly([(12, 36), (50, 12), (88, 36)]), color: CraftColor(hex: 0xCDB894), lift: 0.5, seed: 1)
            PaperCut(path: Cut.rect(12, 33, 76, 51, 4), color: CraftColor(hex: 0xD8C7A8), lift: 0.8, seed: 2)
            PaperCut(path: Cut.rect(22, 18, 56, 50, 2.5), color: Pulp.ivory, lift: 0.9, seed: 3)
            PaperCut(path: Cut.union([
                Cut.rect(30, 26, 34, 3, 1.5), Cut.rect(30, 33, 40, 3, 1.5), Cut.rect(30, 40, 26, 3, 1.5)
            ]), color: CraftColor(hex: 0xCFC3AE), lift: 0.1, wobble: 0.15, seed: 4)
            PaperCut(path: Cut.poly([(12, 37), (47, 61), (12, 84)]), color: CraftColor(hex: 0xEADCC2), lift: 0.7, seed: 5)
            PaperCut(path: Cut.poly([(88, 37), (53, 61), (88, 84)]), color: CraftColor(hex: 0xEADCC2), lift: 0.7, seed: 6)
            PaperCut(path: Cut.poly([(12, 84), (50, 53), (88, 84)]), color: CraftColor(hex: 0xF4EADA), lift: 1, seed: 7)
            PaperCut(path: Cut.circle(50, 60, 7.5), color: Pulp.red, lift: 0.9, seed: 8)
            PaperCut(path: Cut.circle(50, 60, 4.2), color: CraftColor(hex: 0xB8382D), lift: 0.15, seed: 9)
        }
    }
}

// MARK: - Telegram: a paper plane over the clouds

private struct PaperPlane: View {
    var body: some View {
        ZStack {
            PaperCut(path: Cut.circle(76, 24, 10), color: CraftColor(hex: 0xF3D27A), lift: 0.4, seed: 1)
            PaperCut(path: Cut.clouds([(10, 72, 12), (32, 66, 14), (54, 72, 11), (76, 64, 15), (98, 70, 12)], floor: 72),
                     color: CraftColor(hex: 0xB7D7EE), lift: 0.6, seed: 2)
            PaperCut(path: Cut.clouds([(4, 84, 11), (24, 80, 13), (46, 85, 12), (68, 79, 14), (92, 84, 12)], floor: 84),
                     color: Pulp.ivory, lift: 0.9, seed: 3)
            // The trail it leaves.
            PaperCut(path: {
                var trail = Path()
                trail.move(to: CGPoint(x: 6, y: 90))
                trail.addQuadCurve(to: CGPoint(x: 30, y: 62), control: CGPoint(x: 12, y: 66))
                return trail.strokedPath(StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [4.5, 4.5]))
            }(), color: Pulp.ivory, lift: 0.3, wobble: 0.15, seed: 4)
            PaperFacets(facets: [
                PaperFacet(Cut.poly([(14, 50), (82, 22), (42, 59)]), Pulp.ivory),
                PaperFacet(Cut.poly([(42, 59), (82, 22), (55, 80)]), CraftColor(hex: 0xD5E1EA)),
                PaperFacet(Cut.poly([(42, 59), (55, 80), (48, 65)]), CraftColor(hex: 0xA9BCCB))
            ], lift: 1.5, wobble: 0.4, seed: 5)
        }
    }
}

// MARK: - Code editors: a window with lines of colored strips

private struct PaperCode: View {
    let tint: CraftColor

    private var rows: [[(CGFloat, CGFloat, CraftColor)]] {
        [
            [(20, 18, Pulp.terracotta), (41, 22, CraftColor(hex: 0x4F9AA0))],
            [(27, 32, tint.lighter(0.1))],
            [(27, 14, Pulp.mustard), (44, 24, Pulp.sage)],
            [(34, 26, Pulp.coral)],
            [(20, 12, Pulp.terracotta)]
        ]
    }

    var body: some View {
        let window = Cut.rect(12, 15, 76, 70, 8)
        ZStack {
            PaperCut(path: window, color: Pulp.ivory, lift: 1.2, seed: 1)
            PaperCut(path: window.intersection(Cut.rect(12, 15, 76, 14)), color: Pulp.sand, lift: 0.2, wobble: 0.2, seed: 2)
            ForEach(0..<3, id: \.self) { index in
                PaperCut(path: Cut.circle(21 + CGFloat(index) * 8, 22, 2.6),
                         color: [Pulp.coral, Pulp.mustard, Pulp.sage][index], lift: 0.2, wobble: 0.1, seed: 3)
            }
            ForEach(rows.indices, id: \.self) { row in
                ForEach(rows[row].indices, id: \.self) { piece in
                    let strip = rows[row][piece]
                    PaperCut(path: Cut.rect(strip.0, 37 + CGFloat(row) * 9.5, strip.1, 4.6, 2.3),
                             color: strip.2, lift: 0.35, wobble: 0.2, seed: UInt64(10 + row * 3 + piece))
                }
            }
        }
    }
}

// MARK: - Terminals: a prompt cut twice, a little out of register

private struct PaperTerminal: View {
    var body: some View {
        let prompt = Cut.stroke([(27, 35), (42, 48), (27, 61)], width: 8).union(Cut.rect(48, 57, 25, 7.5, 3.75))
        ZStack {
            PaperCut(path: Cut.rect(12, 14, 76, 72, 10), color: CraftColor(hex: 0x30353F), lift: 0.6, seed: 1)
            PaperCut(path: prompt.moved(2.6, 2.6), color: Pulp.teal, lift: 0.4, seed: 2)
            PaperCut(path: prompt, color: CraftColor(hex: 0xB5DB7A), lift: 1, seed: 3)
        }
    }
}

// MARK: - Apps: squares of card, set down by hand

private struct PaperLauncher: View {
    private static let colors: [CraftColor] = [
        Pulp.terracotta, Pulp.mustard, Pulp.sage,
        Pulp.teal, Pulp.coral, Pulp.blue,
        Pulp.plum, Pulp.blush, Pulp.navy
    ]
    private static let turns: [Double] = [-4, 3, -2, 5, -3, 2, 3, -5, 4]

    var body: some View {
        ZStack {
            ForEach(0..<9, id: \.self) { index in
                let x = 26 + CGFloat(index % 3) * 24
                let y = 26 + CGFloat(index / 3) * 24
                PaperCut(path: Cut.rect(x - 9, y - 9, 18, 18, 5).turned(Self.turns[index], around: x, y),
                         color: Self.colors[index], lift: 0.9, wobble: 0.35, seed: UInt64(index + 1))
            }
        }
    }
}

// MARK: - Claude: a paper flower in the app's warm color

private struct PaperBloom: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            PaperCut(path: Cut.bloom(50, 50, inner: 27, outer: 43, petals: 12, turn: 0), color: tint, seed: 1)
            PaperCut(path: Cut.bloom(50, 50, inner: 19, outer: 32, petals: 10, turn: 18), color: tint.lighter(0.25), seed: 2)
            PaperCut(path: Cut.bloom(50, 50, inner: 11, outer: 21, petals: 8, turn: 8), color: tint.lighter(0.5), seed: 3)
            PaperCut(path: Cut.circle(50, 50, 6.5), color: Pulp.ivory, lift: 0.8, seed: 4)
        }
    }
}

// MARK: - Chat apps: two speech bubbles

private struct PaperChat: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            PaperCut(path: Cut.rect(36, 15, 52, 38, 13).union(Cut.poly([(66, 48), (84, 66), (79, 45)])),
                     color: tint.lighter(0.5), lift: 0.8, seed: 1)
            PaperCut(path: Cut.rect(12, 38, 58, 42, 15).union(Cut.poly([(21, 74), (12, 91), (37, 78)])),
                     color: Pulp.ivory, lift: 1.2, seed: 2)
            ForEach(0..<3, id: \.self) { index in
                PaperCut(path: Cut.circle(28 + CGFloat(index) * 13, 59, 4.3),
                         color: tint.lighter(Double(index) * 0.18), lift: 0.35, wobble: 0.2, seed: UInt64(3 + index))
            }
        }
    }
}

// MARK: - Browsers: a folded compass rose

private struct PaperCompass: View {
    let tint: CraftColor

    /// A point of the rose, cut in two halves: one lit, one in shade.
    private func point(_ degrees: Double, length: CGFloat, width: CGFloat, light: CraftColor, dark: CraftColor) -> [PaperFacet] {
        let tip = Cut.point(50, 50, length, degrees)
        let left = Cut.point(50, 50, width, degrees - 45)
        let right = Cut.point(50, 50, width, degrees + 45)
        return [
            PaperFacet(Cut.poly([(50, 50), (tip.x, tip.y), (left.x, left.y)]), light),
            PaperFacet(Cut.poly([(50, 50), (tip.x, tip.y), (right.x, right.y)]), dark)
        ]
    }

    var body: some View {
        ZStack {
            PaperCut(path: Cut.circle(50, 50, 38), color: Pulp.ivory, lift: 1, seed: 1)
            PaperCut(path: Cut.circle(50, 50, 31), color: tint.lighter(0.72), lift: 0.25, wobble: 0.3, seed: 2)
            PaperFacets(facets: [45.0, 135, 225, 315].flatMap {
                point($0, length: 24, width: 5, light: Pulp.slate, dark: Pulp.navy)
            }, lift: 0.6, wobble: 0.3, seed: 3)
            PaperFacets(facets: [0.0, 180].flatMap {
                point($0, length: 33, width: 7, light: tint.lighter(0.08), dark: tint.darker(0.38))
            } + [90.0, 270].flatMap {
                point($0, length: 33, width: 7, light: CraftColor(hex: 0xE9DCC4), dark: CraftColor(hex: 0xB9A888))
            }, lift: 1.1, wobble: 0.3, seed: 4)
            PaperCut(path: Cut.circle(50, 50, 4), color: Pulp.mustard, lift: 0.5, wobble: 0.2, seed: 5)
        }
    }
}

// MARK: - Spotify, Last.fm: a record sliding out of its sleeve

private struct PaperVinyl: View {
    let tint: CraftColor

    var body: some View {
        ZStack {
            PaperCut(path: Cut.circle(64, 50, 29), color: CraftColor(hex: 0x1F2126), lift: 1.1, seed: 1)
            PaperCut(path: Cut.ring(64, 50, 25, 23.8).union(Cut.ring(64, 50, 20, 18.8)),
                     color: CraftColor(hex: 0x3A3D45), lift: 0.05, wobble: 0.15, seed: 2)
            PaperCut(path: Cut.circle(64, 50, 11), color: tint, lift: 0.3, wobble: 0.25, seed: 3)
            PaperCut(path: Cut.circle(64, 50, 2), color: Pulp.ivory, lift: 0.1, wobble: 0, seed: 4)
            PaperCut(path: Cut.rect(10, 20, 52, 60, 3), color: tint.lighter(0.55), lift: 1.4, seed: 5)
            PaperCut(path: Cut.circle(36, 50, 15), color: tint, lift: 0.4, seed: 6)
            PaperCut(path: Cut.circle(36, 50, 7.5), color: Pulp.cream, lift: 0.3, seed: 7)
        }
    }
}

// MARK: - Apple Music: a note over rings of sound

private struct PaperMusic: View {
    let tint: CraftColor

    var body: some View {
        let head1 = Path(ellipseIn: CGRect(x: 27, y: 64, width: 18, height: 12.5)).turned(-20, around: 36, 70)
        let head2 = Path(ellipseIn: CGRect(x: 55, y: 56, width: 18, height: 12.5)).turned(-20, around: 64, 62)
        let note = Cut.union([
            head1, head2,
            Cut.rect(40.5, 30, 5, 40),
            Cut.rect(68.5, 21, 5, 40),
            Cut.poly([(40.5, 28), (73.5, 18), (73.5, 27.5), (40.5, 37.5)])
        ])
        ZStack {
            PaperCut(path: Cut.circle(50, 54, 46), color: tint.lighter(0.14), lift: 0.7, seed: 1)
            PaperCut(path: Cut.circle(50, 54, 35), color: tint.lighter(0.28), lift: 0.7, seed: 2)
            PaperCut(path: Cut.circle(50, 54, 24), color: tint.lighter(0.42), lift: 0.7, seed: 3)
            PaperCut(path: note, color: Pulp.ivory, lift: 1.4, seed: 4)
        }
    }
}

// MARK: - Roblox: two toy bricks

private struct PaperBricks: View {
    var body: some View {
        ZStack {
            PaperCut(path: Cut.union([
                Cut.rect(14, 56, 72, 26, 3),
                Cut.rect(20, 49, 13, 9, 2), Cut.rect(43.5, 49, 13, 9, 2), Cut.rect(67, 49, 13, 9, 2)
            ]), color: Pulp.red, seed: 1)
            PaperCut(path: Cut.union([
                Cut.rect(27, 31, 46, 23, 3),
                Cut.rect(33, 24, 12, 9, 2), Cut.rect(55, 24, 12, 9, 2)
            ]).turned(-7, around: 50, 42), color: Pulp.blue, lift: 1.3, seed: 2)
        }
    }
}

// MARK: - Block games: a grass block folded from card

private struct PaperVoxel: View {
    private static let drip: [(CGFloat, CGFloat)] = [
        (16, 33), (50, 50), (50, 59), (44, 56), (44, 61), (38, 58), (38, 53), (32, 50),
        (32, 55), (26, 52), (26, 47), (21, 44.5), (21, 49.5), (16, 47)
    ]

    var body: some View {
        ZStack {
            PaperFacets(facets: [
                PaperFacet(Cut.poly([(50, 16), (84, 33), (50, 50), (16, 33)]), CraftColor(hex: 0x7FB84E)),
                PaperFacet(Cut.poly([(16, 33), (50, 50), (50, 88), (16, 71)]), CraftColor(hex: 0x9C6A3A)),
                PaperFacet(Cut.poly([(50, 50), (84, 33), (84, 71), (50, 88)]), CraftColor(hex: 0x7A4D24))
            ], lift: 1.3, wobble: 0.35, seed: 1)
            PaperCut(path: Cut.poly(Self.drip), color: CraftColor(hex: 0x6FA843), lift: 0.25, wobble: 0.25, seed: 2)
            PaperCut(path: Cut.poly(Self.drip.map { (100 - $0.0, $0.1) }), color: CraftColor(hex: 0x5E9238), lift: 0.25, wobble: 0.25, seed: 3)
            PaperCut(path: Cut.union([
                Cut.rect(24, 62, 5, 5).turned(27, around: 26.5, 64.5),
                Cut.rect(36, 72, 5, 5).turned(27, around: 38.5, 74.5),
                Cut.rect(66, 66, 5, 5).turned(-27, around: 68.5, 68.5),
                Cut.rect(58, 78, 5, 5).turned(-27, around: 60.5, 80.5)
            ]), color: CraftColor(hex: 0x5E3B1C), lift: 0.12, wobble: 0.15, seed: 4)
        }
    }
}

// MARK: - Finder: a kraft folder full of papers

private struct PaperFolder: View {
    var body: some View {
        ZStack {
            PaperCut(path: Cut.rect(12, 26, 76, 56, 6).union(Cut.rect(12, 19, 32, 14, 5)), color: Pulp.kraft, lift: 0.9, seed: 1)
            PaperCut(path: Cut.rect(20, 17, 58, 44, 2).turned(-5, around: 49, 39), color: Pulp.ivory, lift: 0.5, seed: 2)
            PaperCut(path: Cut.rect(24, 21, 56, 40, 2).turned(6, around: 52, 41), color: Pulp.blush, lift: 0.5, seed: 3)
            PaperCut(path: Cut.rect(10, 40, 80, 44, 6), color: Pulp.kraftLight, lift: 1.1, seed: 4)
            PaperCut(path: Cut.rect(37, 54, 26, 10, 2), color: Pulp.ivory, lift: 0.3, wobble: 0.25, seed: 5)
        }
    }
}

// MARK: - Downloads: arrows within arrows

private struct PaperDownloads: View {
    var body: some View {
        let arrow = Cut.rect(37, 10, 26, 40, 3).union(Cut.poly([(15, 44), (85, 44), (50, 79)]))
        ZStack {
            PaperCut(path: arrow, color: CraftColor(hex: 0x4D7DB0), seed: 1)
            PaperCut(path: arrow.scaled(0.7, around: 50, 52), color: CraftColor(hex: 0x7EA6CF), seed: 2)
            PaperCut(path: arrow.scaled(0.42, around: 50, 55), color: CraftColor(hex: 0xC6D8EB), seed: 3)
            PaperCut(path: Cut.rect(18, 84, 64, 6.5, 3.25), color: Pulp.mustard, lift: 0.6, seed: 4)
        }
    }
}

// MARK: - Trash: a slatted bin, crumpled paper when full

private struct PaperBin: View {
    let full: Bool

    private func crumple(_ cx: CGFloat, _ cy: CGFloat, _ radius: CGFloat, seed: UInt64) -> Path {
        var random = CraftRandom(seed: seed)
        return Cut.poly((0..<11).map { corner in
            let point = Cut.point(cx, cy, radius * CGFloat(0.82 + random.next() * 0.3), Double(corner) * 360 / 11)
            return (point.x, point.y)
        })
    }

    var body: some View {
        ZStack {
            if full {
                PaperCut(path: crumple(37, 21, 12, seed: 1), color: CraftColor(hex: 0xF6F1E7), lift: 0.8, wobble: 0.8, seed: 1)
                PaperCut(path: crumple(62, 18, 13, seed: 2), color: CraftColor(hex: 0xF2E4C9), lift: 0.8, wobble: 0.8, seed: 2)
                PaperCut(path: crumple(50, 26, 9, seed: 7), color: Pulp.blush, lift: 0.9, wobble: 0.7, seed: 7)
                PaperCut(path: Cut.union([
                    Cut.stroke([(31, 16), (37, 21), (34, 26)], width: 0.9),
                    Cut.stroke([(55, 13), (62, 19), (69, 15)], width: 0.9),
                    Cut.stroke([(58, 23), (65, 20)], width: 0.9)
                ]), color: CraftColor(hex: 0xC9B99A), lift: 0, wobble: 0.1, seed: 3)
            }
            PaperCut(path: Cut.poly([(24, 34), (76, 34), (70, 86), (30, 86)]), color: CraftColor(hex: 0x6F7C8A), seed: 4)
            PaperCut(path: Cut.union([
                Cut.rect(34.5, 41, 3.5, 39, 1.75).turned(4, around: 36, 60),
                Cut.rect(43.5, 41, 3.5, 39, 1.75).turned(1.3, around: 45, 60),
                Cut.rect(52.5, 41, 3.5, 39, 1.75).turned(-1.3, around: 54, 60),
                Cut.rect(61.5, 41, 3.5, 39, 1.75).turned(-4, around: 63, 60)
            ]), color: CraftColor(hex: 0x95A1AE), lift: 0.15, wobble: 0.2, seed: 5)
            PaperCut(path: Cut.rect(20, 28, 60, 8, 4), color: CraftColor(hex: 0x55616E), lift: 1.2, seed: 6)
        }
    }
}

// MARK: - Calendar: today's page

private struct PaperCalendar: View {
    let date: Date

    var body: some View {
        let page = Cut.rect(16, 18, 68, 66, 6)
        ZStack {
            PaperCut(path: page.turned(4, around: 50, 53), color: Pulp.sand, lift: 0.7, seed: 1)
            PaperCut(path: page, color: Pulp.ivory, lift: 1.1, seed: 2)
            PaperCut(path: page.intersection(Cut.rect(16, 18, 68, 21)), color: Pulp.red, lift: 0.3, wobble: 0.25, seed: 3)
            PaperCut(path: Cut.circle(32, 18, 3).union(Cut.circle(68, 18, 3)), color: Pulp.ink, lift: 0.6, wobble: 0.1, seed: 4)
            Text(date.formatted(.dateTime.weekday(.wide)).uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .kerning(0.6)
                .foregroundStyle(Pulp.ivory.color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: 60)
                .position(x: 50, y: 30)
            Text(date.formatted(.dateTime.day()))
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(Pulp.ink.color)
                .shadow(color: .black.opacity(0.3), radius: 1.2, y: 1.2)
                .position(x: 50, y: 62)
        }
        .frame(width: 100, height: 100)
    }
}

// MARK: - Clock: paper hands on a paper face

private struct PaperClock: View {
    let date: Date

    var body: some View {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = Double(parts.minute ?? 0)
        let hour = Double((parts.hour ?? 0) % 12) + minute / 60
        let ticks = Cut.union((0..<12).map { tick in
            let main = tick % 3 == 0
            return Cut.rect(main ? 48.4 : 49, main ? 15 : 16, main ? 3.2 : 2, main ? 7 : 4.5, 1)
                .turned(Double(tick) * 30, around: 50, 50)
        })
        ZStack {
            PaperCut(path: Cut.circle(50, 50, 39), color: Pulp.ivory, lift: 1.1, seed: 1)
            PaperCut(path: Cut.ring(50, 50, 39, 35.5), color: Pulp.sand, lift: 0.2, wobble: 0.25, seed: 2)
            PaperCut(path: ticks, color: Pulp.ink, lift: 0.2, wobble: 0.12, seed: 3)
            PaperCut(path: Cut.rect(47.5, 30, 5, 24, 2.5).turned(hour * 30, around: 50, 50), color: Pulp.navy, lift: 0.9, wobble: 0.2, seed: 4)
            PaperCut(path: Cut.rect(48, 19, 4, 35, 2).turned(minute * 6, around: 50, 50), color: Pulp.terracotta, lift: 1.2, wobble: 0.2, seed: 5)
            PaperCut(path: Cut.circle(50, 50, 3.8), color: Pulp.mustard, lift: 1.3, wobble: 0.1, seed: 6)
        }
    }
}

// MARK: - Notes: a torn-off pad and a pencil

private struct PaperNotepad: View {
    private var pad: Path {
        var points: [(CGFloat, CGFloat)] = []
        var x: CGFloat = 22
        var high = true
        while x <= 78 {
            points.append((x, high ? 16 : 19.5))
            high.toggle()
            x += 4
        }
        points.append((78, 86))
        points.append((22, 86))
        return Cut.poly(points)
    }

    /// The pencil, drawn lying along the x axis, then turned onto the pad.
    private func pencil(_ path: Path) -> Path {
        path.applying(CGAffineTransform(translationX: 58, y: 63).rotated(by: -42 * .pi / 180).translatedBy(x: -30, y: 0))
    }

    var body: some View {
        ZStack {
            PaperCut(path: Cut.rect(20, 16, 56, 70, 3).turned(-6, around: 48, 51), color: Pulp.ivory, lift: 0.6, seed: 1)
            PaperCut(path: pad, color: CraftColor(hex: 0xF6E3A1), lift: 1, wobble: 0.3, seed: 2)
            PaperCut(path: Cut.union((0..<5).map { Cut.rect(30, 32 + CGFloat($0) * 9, 40, 1.8, 0.9) }),
                     color: CraftColor(hex: 0xD8C27A), lift: 0.05, wobble: 0.12, seed: 3)
            PaperCut(path: Cut.rect(26, 22, 1.6, 60, 0.8), color: Pulp.blush, lift: 0.05, wobble: 0.12, seed: 4)
            PaperFacets(facets: [
                PaperFacet(pencil(Cut.rect(0, -5, 9, 10, 2.5)), CraftColor(hex: 0xE88A8A)),
                PaperFacet(pencil(Cut.rect(8, -5, 6, 10)), CraftColor(hex: 0xB9BFC6)),
                PaperFacet(pencil(Cut.rect(14, -5, 34, 10)), CraftColor(hex: 0xE7A93E)),
                PaperFacet(pencil(Cut.rect(14, -5, 34, 3.4)), CraftColor(hex: 0xF2C86A)),
                PaperFacet(pencil(Cut.poly([(48, -5), (60, 0), (48, 5)])), CraftColor(hex: 0xE8C9A0)),
                PaperFacet(pencil(Cut.poly([(56, -1.7), (60, 0), (56, 1.7)])), Pulp.ink)
            ], lift: 1.4, wobble: 0.2, seed: 5)
        }
    }
}

// MARK: - Reminders: a checklist with a strip of tape

private struct PaperChecklist: View {
    private static let dots = [Pulp.terracotta, Pulp.mustard, Pulp.sage]
    private static let lengths: [CGFloat] = [30, 24, 34]

    var body: some View {
        ZStack {
            PaperCut(path: Cut.rect(16, 14, 68, 74, 6), color: Pulp.ivory, lift: 1.1, seed: 1)
            ForEach(0..<3, id: \.self) { row in
                let y = 34 + CGFloat(row) * 19
                if row < 2 {
                    PaperCut(path: Cut.circle(30, y, 6.5), color: Self.dots[row], lift: 0.5, wobble: 0.25, seed: UInt64(2 + row))
                    PaperCut(path: Cut.stroke([(27, y), (29.5, y + 2.8), (33.5, y - 2.8)], width: 2.2),
                             color: Pulp.ivory, lift: 0.25, wobble: 0.1, seed: 5)
                } else {
                    PaperCut(path: Cut.ring(30, y, 6.5, 4.4), color: Self.dots[row], lift: 0.5, wobble: 0.25, seed: 4)
                }
                PaperCut(path: Cut.rect(42, y - 2.5, Self.lengths[row], 5, 2.5), color: CraftColor(hex: 0xD9CDB8),
                         lift: 0.2, wobble: 0.2, seed: UInt64(6 + row))
            }
            PaperCut(path: Cut.rect(39, 8, 22, 10, 1).turned(-4, around: 50, 13), color: Pulp.kraftLight, lift: 1.3, wobble: 0.6, seed: 9)
        }
    }
}

// MARK: - Other apps with a symbol: the symbol over squares of card

private struct PaperGlyph: View {
    let tint: CraftColor
    let glyph: String

    var body: some View {
        ZStack {
            PaperCut(path: Cut.rect(12, 12, 76, 76, 20), color: tint.lighter(0.14), lift: 0.8, seed: 1)
            PaperCut(path: Cut.rect(22, 22, 56, 56, 15), color: tint.lighter(0.28), lift: 0.8, seed: 2)
            Image(systemName: glyph)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(Pulp.ivory.color)
                .shadow(color: .black.opacity(0.35), radius: 1.6, y: 1.6)
        }
    }
}

// MARK: - Any other app: its own icon as a cut-out sticker

private struct PaperSticker: View {
    let icon: NSImage

    var body: some View {
        let picture = CraftRaster.picture(icon).map { Image(decorative: $0, scale: 1) } ?? Image(nsImage: icon)
        picture
            .resizable()
            .interpolation(.high)
            .frame(width: 82, height: 82)
            // A white paper margin around its outline.
            .shadow(color: Pulp.ivory.color, radius: 0, x: 1.8)
            .shadow(color: Pulp.ivory.color, radius: 0, x: -1.8)
            .shadow(color: Pulp.ivory.color, radius: 0, y: 1.8)
            .shadow(color: Pulp.ivory.color, radius: 0, y: -1.8)
            .compositingGroup()
            .shadow(color: .black.opacity(0.32), radius: 1.8, y: 1.6)
            .frame(width: 100, height: 100)
    }
}
