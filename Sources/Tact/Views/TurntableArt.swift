import SwiftUI
import AppKit

// MARK: - Turntable
//
// A record player seen from above, in the Noir light: a black plinth with a lit
// edge, a platter with strobe dots, a record whose grooves catch a fixed sheen
// while it turns, and a tonearm bent from the same lit tube as the big clock.
// The arm follows the song from the outer groove to the label.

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

/// Where everything sits on the plinth, in points from its top left.
struct DeckLayout {
    let size: CGSize
    /// Without the front panel (the small size).
    let compact: Bool

    static let panelHeight: CGFloat = 58

    var deckHeight: CGFloat { compact ? size.height : size.height - Self.panelHeight }
    var margin: CGFloat { compact ? 15 : 16 }
    var recordDiameter: CGFloat { deckHeight - margin * 2 }
    var recordRadius: CGFloat { recordDiameter / 2 }
    var recordCenter: CGPoint { CGPoint(x: margin + recordRadius + 2, y: deckHeight / 2) }
    var pivot: CGPoint {
        CGPoint(x: size.width - (compact ? 30 : 44), y: compact ? 34 : 46)
    }
    var pivotRadius: CGFloat { compact ? 17 : 24 }
    /// Grooves run from here …
    var outerGroove: CGFloat { recordRadius * 0.93 }
    /// … to here.
    var innerGroove: CGFloat { recordRadius * 0.44 }
    var labelRadius: CGFloat { recordRadius * 0.36 }

    /// From the pivot to the needle, as long as the plinth allows.
    var armLength: CGFloat {
        let reach = hypot(recordCenter.x - pivot.x, recordCenter.y - pivot.y)
        let room = deckHeight - 16 - pivot.y
        return min(room, reach - innerGroove * 0.75)
    }

    /// The headshell turns in by this much, like a real offset arm.
    static let offset = -22.0 * Double.pi / 180
    static let bendAt: CGFloat = 0.8

    /// Where the needle is for an arm angle (radians, 0 = pointing right, y down).
    func needle(at angle: Double) -> CGPoint {
        let a = armLength * Self.bendAt
        let b = armLength * (1 - Self.bendAt)
        return CGPoint(
            x: pivot.x + a * cos(angle) + b * cos(angle + Self.offset),
            y: pivot.y + a * sin(angle) + b * sin(angle + Self.offset)
        )
    }

    /// Resting straight down beside the record.
    var restAngle: Double { Double.pi / 2 + 0.03 }

    /// The angle that puts the needle `radius` away from the center of the record.
    func angle(forGroove radius: CGFloat) -> Double {
        func distance(_ angle: Double) -> CGFloat {
            let p = needle(at: angle)
            return hypot(p.x - recordCenter.x, p.y - recordCenter.y)
        }
        // Swinging in from the rest, the needle gets closer to the center until it passes it;
        // only that stretch is searched, where the distance only falls.
        var closest = restAngle
        var best = distance(restAngle)
        for step in 1...180 {
            let a = restAngle + Double(step) / 180 * Double.pi
            let d = distance(a)
            if d < best { best = d; closest = a }
        }
        var low = restAngle
        var high = closest
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if distance(mid) > radius { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }

    /// Arm angle for how far the song has played.
    func playAngle(progress: Double) -> Double {
        let p = min(max(progress, 0), 1)
        return angle(forGroove: outerGroove - (outerGroove - innerGroove) * CGFloat(p))
    }

    /// The volume knob, between the record and the resting arm.
    var knobCenter: CGPoint {
        CGPoint(x: (recordCenter.x + recordRadius + pivot.x) / 2 - 2, y: deckHeight - margin - 24)
    }

    /// Under the straight part of the resting arm.
    var armRest: CGPoint {
        let a = armLength * Self.bendAt * 0.86
        return CGPoint(x: pivot.x + a * CGFloat(cos(restAngle)), y: pivot.y + a * CGFloat(sin(restAngle)))
    }
}

// MARK: - Deck

struct TurntableArt: View {
    let size: CGSize
    var compact = false
    /// Its own plinth; without it the deck sits on whatever is behind (the widget's surface).
    var plinth = true
    var artwork: NSImage?
    var record: RecordKind = .black
    var finish: NoirFinish = .graphite
    var spot: Color = Color(red: 1.0, green: 0.37, blue: 0.1)
    /// Turn of the record.
    var spin: Angle = .zero
    /// Drawn in place of the platter rim and the record when given: the live widget turns
    /// a picture of them with Core Animation (see `RecordPicture`).
    var turning: AnyView? = nil
    /// Angle of the arm in radians (see `DeckLayout`).
    var arm: Double
    /// 0 when the needle is down, 1 when the arm is lifted.
    var lift: CGFloat = 0
    var playing = false
    var title = ""
    var artist = ""
    var time = ""
    var hasTrack = false
    var onToggle: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    /// The system volume, 0…1, for the knob on the big deck.
    var volume: Double = 0.5
    var onVolume: (Double) -> Void = { _ in }

    private var layout: DeckLayout { DeckLayout(size: size, compact: compact) }
    private var corner: CGFloat { compact ? 26 : 30 }

    var body: some View {
        let layout = layout
        ZStack(alignment: .topLeading) {
            if plinth { DeckPlinth(size: size, corner: corner, finish: finish) }
            platter(layout)
            record(layout)
            if !compact, layout.pivot.x - (layout.recordCenter.x + layout.recordRadius) > 64 {
                DeckKnob(value: volume, light: finish == .light, spot: spot, onChange: onVolume)
                    .position(layout.knobCenter)
            }
            Tonearm(layout: layout, angle: arm, lift: lift, finish: finish, spot: spot)
                .allowsHitTesting(false)
            if !compact {
                FrontPanel(
                    width: size.width, finish: finish, spot: spot, playing: playing, hasTrack: hasTrack,
                    title: title, artist: artist, time: time,
                    onToggle: onToggle, onPrevious: onPrevious, onNext: onNext
                )
                .offset(y: layout.deckHeight - 4)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func platter(_ layout: DeckLayout) -> some View {
        let well = layout.recordDiameter + 18
        return ZStack {
            // The well the platter sits in.
            Circle()
                .fill(Color.black.opacity(0.55).shadow(.inner(color: Color.black, radius: 5, x: 2, y: 3)))
            Circle()
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.6)
                .offset(x: 0.6, y: 0.8)
            // Platter rim with strobe dots, turning with the record.
            if let turning {
                turning
                    .frame(width: RecordPicture.side(layout.recordDiameter), height: RecordPicture.side(layout.recordDiameter))
            } else {
                StrobeRim(diameter: layout.recordDiameter + 9, finish: finish)
                    .rotationEffect(spin)
            }
        }
        .frame(width: well, height: well)
        .position(layout.recordCenter)
    }

    private func record(_ layout: DeckLayout) -> some View {
        let d = layout.recordDiameter
        return ZStack {
            if turning == nil {
                RecordDisc(diameter: d, artwork: artwork, kind: record, labelRadius: layout.labelRadius)
                    .rotationEffect(spin)
            }
            RecordSheen(diameter: d, labelRadius: record == .black ? layout.labelRadius : 0, finish: finish, kind: record)
                .allowsHitTesting(false)
            Spindle(size: max(7, d * 0.04))
        }
        .frame(width: d, height: d)
        .shadow(color: Color.black.opacity(turning == nil ? 0.55 : 0), radius: 3, x: 1, y: 2)
        .contentShape(Circle())
        .onTapGesture { onToggle() }
        .position(layout.recordCenter)
    }
}

// MARK: Plinth

private struct DeckPlinth: View {
    let size: CGSize
    let corner: CGFloat
    let finish: NoirFinish

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            switch finish {
            case .light:
                // Brushed aluminium: the streaks again, lying down and turned grey.
                ZStack {
                    LinearGradient(colors: [Color(white: 0.86), Color(white: 0.66)], startPoint: .top, endPoint: .bottom)
                    NoirStreaks.view
                        .rotationEffect(.degrees(90))
                        .frame(width: size.height * 1.02, height: size.width * 1.02)
                        .saturation(0)
                        .blendMode(.overlay)
                        .opacity(0.28)
                    LinearGradient(colors: [Color.white.opacity(0.25), .clear, Color.white.opacity(0.12), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .blendMode(.screen)
                }
                .frame(width: size.width, height: size.height)
                .clipShape(shape)
                shape.fill(
                    Color.clear
                        .shadow(.inner(color: Color.white.opacity(0.9), radius: 1.2, x: 0.8, y: 1.2))
                        .shadow(.inner(color: Color.black.opacity(0.35), radius: 4, x: -1.5, y: -2.5))
                )
            default:
                NoirMaterial(shape: shape, prism: finish == .prism)
            }
        }
        .frame(width: size.width, height: size.height)
        .background {
            shape.fill(Color.black.opacity(0.55))
                .blur(radius: 9)
                .offset(y: 7)
            shape.fill(Color.black.opacity(0.45))
                .blur(radius: 1.5)
                .offset(y: 1.5)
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

struct StrobeRim: View {
    let diameter: CGFloat
    let finish: NoirFinish

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = diameter / 2
            // Machined aluminium edge.
            let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            context.stroke(ring, with: .color(Color(white: finish == .light ? 0.55 : 0.32)), lineWidth: 3.2)
            context.stroke(ring, with: .color(Color.white.opacity(0.22)), lineWidth: 0.6)
            // Strobe dots that stand still at the right speed under mains light.
            let count = 90
            for i in 0..<count {
                let a = Double(i) / Double(count) * 2 * .pi
                let p = CGPoint(x: c.x + (r + 0.2) * CGFloat(cos(a)), y: c.y + (r + 0.2) * CGFloat(sin(a)))
                let dot = Path(ellipseIn: CGRect(x: p.x - 0.75, y: p.y - 0.75, width: 1.5, height: 1.5))
                context.fill(dot, with: .color(Color(white: i % 2 == 0 ? 0.82 : 0.12)))
            }
        }
        .frame(width: diameter + 6, height: diameter + 6)
    }
}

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

/// Light on the grooves. It does not turn, so the record seems to turn under it.
private struct RecordSheen: View {
    let diameter: CGFloat
    let labelRadius: CGFloat
    let finish: NoirFinish
    let kind: RecordKind

    var body: some View {
        let strength = kind == .picture ? 0.6 : 1.0
        ZStack {
            switch finish {
            case .prism:
                // Grooves split light like a grating.
                AngularGradient(stops: [
                    .init(color: .clear, location: 0.02),
                    .init(color: Color(red: 1.0, green: 0.5, blue: 0.15).opacity(0.5), location: 0.08),
                    .init(color: Color(red: 1.0, green: 0.95, blue: 0.5).opacity(0.55), location: 0.12),
                    .init(color: Color(red: 0.4, green: 0.95, blue: 1.0).opacity(0.55), location: 0.16),
                    .init(color: Color(red: 0.4, green: 0.3, blue: 1.0).opacity(0.45), location: 0.21),
                    .init(color: .clear, location: 0.28),
                    .init(color: .clear, location: 0.52),
                    .init(color: Color(red: 1.0, green: 0.5, blue: 0.15).opacity(0.35), location: 0.58),
                    .init(color: Color(red: 1.0, green: 0.95, blue: 0.5).opacity(0.4), location: 0.62),
                    .init(color: Color(red: 0.4, green: 0.95, blue: 1.0).opacity(0.4), location: 0.66),
                    .init(color: Color(red: 0.4, green: 0.3, blue: 1.0).opacity(0.3), location: 0.71),
                    .init(color: .clear, location: 0.78)
                ], center: .center, angle: .degrees(160))
            default:
                AngularGradient(stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: Color.white.opacity(0.26), location: 0.12),
                    .init(color: .clear, location: 0.26),
                    .init(color: .clear, location: 0.5),
                    .init(color: Color.white.opacity(0.14), location: 0.62),
                    .init(color: .clear, location: 0.76)
                ], center: .center, angle: .degrees(160))
            }
        }
        .blur(radius: diameter * 0.012)
        .opacity(strength)
        .blendMode(.plusLighter)
        .mask {
            ZStack {
                Circle().fill(Color.white)
                Circle().fill(Color.black).frame(width: labelRadius * 2 + 2, height: labelRadius * 2 + 2)
            }
            .compositingGroup()
            .luminanceToAlpha()
        }
        .frame(width: diameter, height: diameter)
    }
}

private struct Spindle: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(
                RadialGradient(colors: [Color(white: 0.95), Color(white: 0.55), Color(white: 0.25)],
                               center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7)
            )
            .frame(width: size, height: size)
            .shadow(color: Color.black.opacity(0.6), radius: 1, x: 0.5, y: 1)
    }
}

// MARK: Tonearm

/// The arm, its pivot and rest. Animating `angle` swings the arm; the light stays put.
struct Tonearm: View, Animatable {
    let layout: DeckLayout
    var angle: Double
    var lift: CGFloat
    let finish: NoirFinish
    let spot: Color

    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(angle, lift) }
        set { angle = newValue.first; lift = newValue.second }
    }

    private var tube: CGFloat { layout.compact ? 5 : 6.5 }

    var body: some View {
        let p = layout.pivot
        ZStack(alignment: .topLeading) {
            rest
            base
            // Shadow of the arm on the plinth and the record, higher when lifted.
            armBody
                .foregroundStyle(Color.black)
                .opacity(0.55 - 0.2 * Double(lift))
                .blur(radius: 1.6 + 3 * lift)
                .offset(x: 2.5 + 5 * lift, y: 4 + 7 * lift)
            counterweight
            TubeArt(path: armPath, tube: tube, finish: finish == .light ? .graphite : finish, spill: false)
            headshell
            pivotCap(p)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    // Center line: straight from the pivot, then turned in at the head.
    private var armPath: Path {
        let p = layout.pivot
        let a = layout.armLength * DeckLayout.bendAt
        let bend = CGPoint(x: p.x + a * CGFloat(cos(angle)), y: p.y + a * CGFloat(sin(angle)))
        let head = layout.needle(at: angle)
        // Stop the tube where the headshell starts.
        let toward = CGPoint(x: head.x - bend.x, y: head.y - bend.y)
        let shorten: CGFloat = 0.45
        let end = CGPoint(x: bend.x + toward.x * shorten, y: bend.y + toward.y * shorten)
        return TubePath.run([p, bend, end], radius: tube * 2.2)
    }

    private var armBody: some View {
        ZStack {
            armPath.stroke(style: StrokeStyle(lineWidth: tube, lineCap: .round, lineJoin: .round))
            headshellShape.fill()
            counterweightShape.fill()
        }
    }

    // A small plate at the head, holding the cartridge, with a finger lift.
    private var headshellShape: Path {
        let head = layout.needle(at: angle)
        let a = angle + DeckLayout.offset
        let length = tube * 3.6
        let width = tube * 2.0
        let local = Path(roundedRect: CGRect(x: -length * 0.75, y: -width / 2, width: length, height: width), cornerRadius: tube * 0.5)
        return local.applying(CGAffineTransform(rotationAngle: CGFloat(a)).concatenating(CGAffineTransform(translationX: head.x, y: head.y)))
    }

    private var headshell: some View {
        let head = layout.needle(at: angle)
        let a = angle + DeckLayout.offset
        let lift = CGPoint(x: head.x + tube * 1.6 * CGFloat(cos(a + .pi / 2)) - tube * 1.4 * CGFloat(cos(a)),
                           y: head.y + tube * 1.6 * CGFloat(sin(a + .pi / 2)) - tube * 1.4 * CGFloat(sin(a)))
        let liftEnd = CGPoint(x: lift.x + tube * 1.5 * CGFloat(cos(a + .pi / 2)), y: lift.y + tube * 1.5 * CGFloat(sin(a + .pi / 2)))
        return ZStack {
            headshellShape.fill(
                Color(white: 0.09)
                    .shadow(.inner(color: Color.white.opacity(0.55), radius: 0.8, x: 0.6, y: 0.9))
                    .shadow(.inner(color: Color.black.opacity(0.8), radius: 1.2, x: -0.6, y: -0.9))
            )
            // The cartridge: the one spot of color.
            cartridgeShape.fill(
                spot.shadow(.inner(color: Color.white.opacity(0.6), radius: 0.7, x: 0.5, y: 0.7))
                    .shadow(.inner(color: Color.black.opacity(0.45), radius: 1, x: -0.5, y: -0.8))
            )
            TubeArt(path: TubePath.run([lift, liftEnd], radius: 0), tube: tube * 0.42, finish: .graphite, spill: false)
        }
    }

    private var cartridgeShape: Path {
        let head = layout.needle(at: angle)
        let a = angle + DeckLayout.offset
        let local = Path(roundedRect: CGRect(x: -tube * 1.1, y: -tube * 0.62, width: tube * 1.9, height: tube * 1.24), cornerRadius: tube * 0.3)
        return local.applying(CGAffineTransform(rotationAngle: CGFloat(a)).concatenating(CGAffineTransform(translationX: head.x, y: head.y)))
    }

    // Behind the pivot, a weight balancing the arm.
    private var counterweightShape: Path {
        let p = layout.pivot
        let back = angle + .pi
        let start = CGPoint(x: p.x + layout.pivotRadius * 0.55 * CGFloat(cos(back)), y: p.y + layout.pivotRadius * 0.55 * CGFloat(sin(back)))
        let length = tube * 3.4
        let width = tube * 2.5
        let local = Path(roundedRect: CGRect(x: 0, y: -width / 2, width: length, height: width), cornerRadius: width * 0.3)
        return local.applying(CGAffineTransform(rotationAngle: CGFloat(back)).concatenating(CGAffineTransform(translationX: start.x, y: start.y)))
    }

    private var counterweight: some View {
        ZStack {
            counterweightShape.fill(
                LinearGradient(colors: [Color(white: 0.2), Color(white: 0.06)], startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: Color.white.opacity(0.5), radius: 1.2, x: 0.8, y: 1.1))
                    .shadow(.inner(color: Color.black.opacity(0.7), radius: 1.5, x: -0.8, y: -1.1))
            )
            // Knurled rings.
            counterweightShape.stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        }
    }

    private var base: some View {
        let p = layout.pivot
        let r = layout.pivotRadius
        return ZStack {
            Circle()
                .fill(
                    Color(white: 0.06)
                        .shadow(.inner(color: Color.white.opacity(0.28), radius: 1.2, x: 0.8, y: 1.2))
                        .shadow(.inner(color: Color.black.opacity(0.8), radius: 2, x: -1, y: -1.5))
                )
            // Machined rings.
            ForEach(1..<5) { i in
                Circle()
                    .strokeBorder(Color.white.opacity(0.035 + 0.01 * Double(i)), lineWidth: 0.5)
                    .padding(r * 0.16 * CGFloat(i))
            }
        }
        .frame(width: r * 2, height: r * 2)
        .shadow(color: Color.black.opacity(0.5), radius: 2, x: 1, y: 2)
        .position(p)
    }

    private func pivotCap(_ p: CGPoint) -> some View {
        let r = layout.pivotRadius * 0.42
        return Circle()
            .fill(
                RadialGradient(colors: [Color(white: 0.3), Color(white: 0.07)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: r * 1.3)
                    .shadow(.inner(color: Color.white.opacity(0.45), radius: 0.8, x: 0.6, y: 0.9))
            )
            .frame(width: r * 2, height: r * 2)
            .shadow(color: Color.black.opacity(0.6), radius: 1.5, x: 0.8, y: 1.5)
            .position(p)
    }

    // A small post with a cradle the arm lies in when it rests.
    private var rest: some View {
        let rest = layout.armRest
        let r = tube * 1.25
        let across = CGFloat(layout.restAngle) + .pi / 2
        let dx = cos(across) * r * 0.9, dy = sin(across) * r * 0.9
        return ZStack(alignment: .topLeading) {
            Circle()
                .fill(
                    Color(white: 0.07)
                        .shadow(.inner(color: Color.white.opacity(0.3), radius: 0.8, x: 0.6, y: 0.9))
                        .shadow(.inner(color: Color.black.opacity(0.8), radius: 1, x: -0.5, y: -0.8))
                )
                .frame(width: r * 2, height: r * 2)
                .shadow(color: Color.black.opacity(0.5), radius: 1.5, x: 1, y: 1.5)
                .position(rest)
            // The two prongs of the cradle.
            TubeArt(path: TubePath.run([CGPoint(x: rest.x - dx, y: rest.y - dy)], radius: 0), tube: tube * 0.6, finish: .graphite, spill: false)
            TubeArt(path: TubePath.run([CGPoint(x: rest.x + dx, y: rest.y + dy)], radius: 0), tube: tube * 0.6, finish: .graphite, spill: false)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }
}

// MARK: Knob

/// A machined knob for the volume. Drag up or down; the ticks around it light up to the level.
struct DeckKnob: View {
    let value: Double
    var light = false
    let spot: Color
    let onChange: (Double) -> Void
    @State private var start: Double?
    @State private var hovering = false

    private let diameter: CGFloat = 30
    private let sweep = 270.0

    var body: some View {
        let level = min(max(value, 0), 1)
        let turn = -sweep / 2 + sweep * level
        ZStack {
            // Ticks around the knob.
            ForEach(0..<13) { i in
                let share = Double(i) / 12
                let lit = share <= level + 0.001 && level > 0.001
                // Lit ticks are near white with a glow in the accent, readable whatever the accent is.
                Capsule()
                    .fill(lit ? Color.white.opacity(0.92) : Color.white.opacity(light ? 0.35 : 0.14))
                    .frame(width: 1.6, height: 4)
                    .shadow(color: lit ? spot : .clear, radius: 2.5)
                    .offset(y: -(diameter / 2 + 6))
                    .rotationEffect(.degrees(-sweep / 2 + sweep * share))
            }
            // Recess, then the knob with a conic brushed top.
            Circle()
                .fill(Color.black.opacity(0.6).shadow(.inner(color: .black, radius: 2, x: 0.8, y: 1.2)))
                .frame(width: diameter + 5, height: diameter + 5)
            Circle()
                .fill(
                    AngularGradient(colors: [
                        Color(white: 0.17), Color(white: 0.34), Color(white: 0.14), Color(white: 0.08),
                        Color(white: 0.26), Color(white: 0.12), Color(white: 0.17)
                    ], center: .center)
                    .shadow(.inner(color: Color.white.opacity(0.45), radius: 0.8, x: 0.6, y: 0.9))
                    .shadow(.inner(color: Color.black.opacity(0.7), radius: 1.6, x: -0.8, y: -1.2))
                )
                .frame(width: diameter, height: diameter)
                .shadow(color: Color.black.opacity(0.6), radius: 2, x: 1, y: 2.5)
            // The pointer, a short lit tube.
            Capsule()
                .fill(Color.white.opacity(hovering || start != nil ? 0.95 : 0.78))
                .frame(width: 2.2, height: diameter * 0.3)
                .offset(y: -diameter * 0.24)
                .rotationEffect(.degrees(turn))
        }
        .frame(width: diameter + 18, height: diameter + 18)
        .contentShape(Circle())
        .onHover { hovering = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let origin = start ?? level
                    if start == nil { start = level }
                    let delta = Double(-drag.translation.height + drag.translation.width) / 160
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { onChange(min(max(origin + delta, 0), 1)) }
                }
                .onEnded { _ in start = nil }
        )
        .help("Volume")
    }
}

// MARK: Front panel

/// A strip of black glass along the front: start/stop, skip, and what plays.
private struct FrontPanel: View {
    let width: CGFloat
    let finish: NoirFinish
    let spot: Color
    let playing: Bool
    let hasTrack: Bool
    let title: String
    let artist: String
    let time: String
    let onToggle: () -> Void
    let onPrevious: () -> Void
    let onNext: () -> Void

    var body: some View {
        let light = finish == .light
        HStack(spacing: 8) {
            DeckKey(glyph: playing ? .pause : .play, wide: true, light: light, action: onToggle)
            DeckKey(glyph: .previous, light: light, action: onPrevious)
            DeckKey(glyph: .next, light: light, action: onNext)
            // The display.
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(hasTrack ? title : "No record")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .lineLimit(1)
                    Text(hasTrack ? artist : "Play something on your Mac")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.48))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 3) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(playing ? spot : Color.white.opacity(0.12))
                            .frame(width: 4, height: 4)
                            .shadow(color: playing ? spot : .clear, radius: 3)
                        Text("33")
                            .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(playing ? 0.7 : 0.3))
                    }
                    Text(time)
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.42))
                }
                .fixedSize()
                .layoutPriority(1)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        Color.black.opacity(light ? 0.82 : 0.6)
                            .shadow(.inner(color: Color.black, radius: 3, x: 1, y: 2))
                            .shadow(.inner(color: Color.white.opacity(0.1), radius: 0.6, x: -0.5, y: -0.8))
                    )
                    .overlay {
                        // A faint reflection across the glass.
                        LinearGradient(colors: [Color.white.opacity(0.07), .clear], startPoint: .top, endPoint: .center)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: width, height: DeckLayout.panelHeight)
    }
}

enum DeckGlyph { case play, pause, previous, next }

private struct DeckKey: View {
    let glyph: DeckGlyph
    var wide = false
    var light = false
    let action: () -> Void
    @State private var hovering = false
    @State private var pressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(colors: light ? [Color(white: 0.9), Color(white: 0.7)] : [Color(white: 0.16), Color(white: 0.07)],
                               startPoint: .top, endPoint: .bottom)
                    .shadow(.inner(color: Color.white.opacity(light ? 0.9 : 0.35), radius: 0.8, x: 0.5, y: 0.9))
                    .shadow(.inner(color: Color.black.opacity(pressed ? 0.7 : 0.45), radius: pressed ? 3 : 1.4, x: -0.5, y: pressed ? 1 : -1))
            )
            DeckGlyphShape(glyph: glyph)
                .fill(light ? Color(white: 0.15) : Color.white.opacity(hovering ? 0.95 : 0.72))
                .frame(width: 11, height: 11)
        }
        .frame(width: wide ? 40 : 30, height: 30)
        .shadow(color: Color.black.opacity(pressed ? 0.2 : 0.5), radius: pressed ? 0.5 : 1.5, x: 0, y: pressed ? 0.5 : 1.5)
        .scaleEffect(pressed ? 0.97 : 1)
        .contentShape(shape)
        .onHover { hovering = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !pressed { withAnimation(.easeOut(duration: 0.08)) { pressed = true } } }
                .onEnded { _ in
                    withAnimation(.easeOut(duration: 0.15)) { pressed = false }
                    action()
                }
        )
    }
}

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

/// The platter rim and the record as one still picture, so Core Animation can turn it
/// without SwiftUI drawing anything while it spins.
@MainActor
enum RecordPicture {
    static func side(_ diameter: CGFloat) -> CGFloat { diameter + 16 }

    private static var cache: [String: CGImage] = [:]

    static func image(diameter: CGFloat, artwork: NSImage?, kind: RecordKind, finish: NoirFinish,
                      labelRadius: CGFloat, rim: Bool = true) -> CGImage? {
        let art = artwork.map { String(UInt(bitPattern: ObjectIdentifier($0).hashValue)) } ?? "none"
        let key = "\(Int(diameter))|\(art)|\(kind.rawValue)|\(finish.rawValue)|\(Int(labelRadius))|\(rim)"
        if let cached = cache[key] { return cached }
        let side = side(diameter)
        let view = ZStack {
            if rim { StrobeRim(diameter: diameter + 9, finish: finish) }
            RecordDisc(diameter: diameter, artwork: artwork, kind: kind, labelRadius: labelRadius)
                .shadow(color: Color.black.opacity(0.55), radius: 3, x: 0, y: 0)
        }
        .frame(width: side, height: side)
        let renderer = ImageRenderer(content: view)
        renderer.scale = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        guard let image = renderer.cgImage else { return nil }
        if cache.count > 12 { cache.removeAll() }
        cache[key] = image
        return image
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
        layer?.addSublayer(disc)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        disc.bounds = bounds
        disc.position = CGPoint(x: bounds.midX, y: bounds.midY)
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
