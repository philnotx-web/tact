import SwiftUI
import AppKit

// MARK: - Visualizers
//
// The visualizers of stole.cc's terminal (./viz --bars, --ring, --waves, --orb,
// --terrain, --ascii), drawn with Canvas. They read the music through `MusicReader`
// (bands, bass, mids, highs, kicks, the waveform) and take their colours from the
// cover of what plays: three that glow on dark glass, easing from song to song.

struct RGB: Equatable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    func color(_ alpha: Double = 1) -> Color {
        Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: alpha)
    }

    func scaled(_ k: Double) -> RGB { RGB(r * k, g * k, b * k) }
}

/// Three colours and how much of the cover each one is.
struct CoverPalette: Equatable {
    var low: RGB
    var mid: RGB
    var high: RGB
    var w: [Double]

    /// Violet to cyan, for when nothing plays or the cover can't be read.
    static let fallback = CoverPalette(low: RGB(124, 77, 255), mid: RGB(176, 92, 255), high: RGB(64, 224, 255), w: [1.0 / 3, 1.0 / 3, 1.0 / 3])

    /// A colour along the palette, k from 0 to 1: each colour takes as much of the way as it has of the cover.
    func at(_ k: Double) -> RGB {
        let k = min(1, max(0, k))
        let w0 = w[0], w1 = w[1]
        let c0 = w0 / 2, c1 = w0 + w1 / 2, c2 = w0 + w1 + (1 - w0 - w1) / 2
        let (x, y, t): (RGB, RGB, Double)
        if k <= c0 { (x, y, t) = (low, low, 0) }
        else if k <= c1 { (x, y, t) = (low, mid, (k - c0) / max(c1 - c0, 1e-6)) }
        else if k <= c2 { (x, y, t) = (mid, high, (k - c1) / max(c2 - c1, 1e-6)) }
        else { (x, y, t) = (high, high, 0) }
        let e = t * t * (3 - 2 * t)
        return RGB(x.r + (y.r - x.r) * e, x.g + (y.g - x.g) * e, x.b + (y.b - x.b) * e)
    }
}

/// Picks three colours from a cover that glow on dark: the strongest hues at least 45° apart,
/// brightened, never made more colourful than the cover is.
@MainActor
enum CoverColors {
    private static var cache: [ObjectIdentifier: CoverPalette] = [:]

    static func palette(of image: NSImage?) -> CoverPalette {
        guard let image else { return .fallback }
        let key = ObjectIdentifier(image)
        if let cached = cache[key] { return cached }
        let palette = read(image) ?? .fallback
        if cache.count > 20 { cache.removeAll() }
        cache[key] = palette
        return palette
    }

    private static func hsl(_ r: Double, _ g: Double, _ b: Double) -> (h: Double, s: Double, l: Double) {
        let r = r / 255, g = g / 255, b = b / 255
        let mx = max(r, g, b), mn = min(r, g, b), l = (mx + mn) / 2
        if mx == mn { return (0, 0, l) }
        let d = mx - mn
        let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        var h: Double
        if mx == r { h = (g - b) / d + (g < b ? 6 : 0) } else if mx == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
        h *= 60
        return (h, s, l)
    }

    private static func rgb(_ h: Double, _ s: Double, _ l: Double) -> RGB {
        func f(_ n: Double) -> Double {
            let k = (n + h / 30).truncatingRemainder(dividingBy: 12)
            let a = s * min(l, 1 - l)
            return l - a * max(-1, min(k - 3, 9 - k, 1))
        }
        return RGB((f(0) * 255).rounded(), (f(8) * 255).rounded(), (f(4) * 255).rounded())
    }

    private static func read(_ image: NSImage) -> CoverPalette? {
        let side = 32
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.interpolationQuality = .medium
        context.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        let px = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        let buckets = 24
        var weight = [Double](repeating: 0, count: buckets), count = [Double](repeating: 0, count: buckets)
        var sum = [[Double]](repeating: [0, 0, 0, 0], count: buckets)
        var greys = [0.0, 0, 0, 0], colourful = 0, n = 0
        var lums: [(Double, Double, Double, Double)] = []
        for i in stride(from: 0, to: side * side * 4, by: 4) {
            let r = Double(px[i]), g = Double(px[i + 1]), b = Double(px[i + 2])
            let (h, s, l) = hsl(r, g, b)
            n += 1
            lums.append((l, r, g, b))
            let v = l < 0.08 || l > 0.95 ? 0 : s * (1 - abs(l - 0.5) * 1.4)
            if v < 0.12 {
                if l > 0.12 { greys[0] += r; greys[1] += g; greys[2] += b; greys[3] += 1 }
                continue
            }
            colourful += 1
            let bucket = Int(h / (360 / Double(buckets))) % buckets
            weight[bucket] += v * v
            count[bucket] += 1
            sum[bucket][0] += h * v; sum[bucket][1] += s * v; sum[bucket][2] += l * v; sum[bucket][3] += v
        }
        guard n > 0 else { return nil }
        if Double(colourful) < Double(n) * 0.04 {
            // Hardly any colour: its own tones, lifted.
            lums.sort { $0.0 < $1.0 }
            func avg(_ from: Double, _ to: Double) -> (Double, Double, Double) {
                let a = Int(Double(lums.count) * from), b = max(a + 1, Int(Double(lums.count) * to))
                let part = lums[a..<min(b, lums.count)]
                let c = part.reduce((0.0, 0.0, 0.0)) { ($0.0 + $1.1, $0.1 + $1.2, $0.2 + $1.3) }
                return (c.0 / Double(part.count), c.1 / Double(part.count), c.2 / Double(part.count))
            }
            func lift(_ c: (Double, Double, Double), _ l: Double) -> RGB { let x = hsl(c.0, c.1, c.2); return rgb(x.h, min(0.22, x.s * 1.2), l) }
            return CoverPalette(low: lift(avg(0.3, 0.65), 0.5), mid: lift(avg(0.65, 0.9), 0.68), high: lift(avg(0.9, 1), 0.86), w: [0.55, 0.3, 0.15])
        }
        var picked: [(rgb: RGB, share: Double)] = []
        for bucket in (0..<buckets).sorted(by: { weight[$0] > weight[$1] }) {
            guard weight[bucket] > 0, picked.count < 3 else { break }
            let w = sum[bucket][3]
            let h = sum[bucket][0] / w, s = sum[bucket][1] / w, l = sum[bucket][2] / w
            let near = picked.contains { p in let ph = hsl(p.rgb.r, p.rgb.g, p.rgb.b).h; return min(abs(ph - h), 360 - abs(ph - h)) < 45 }
            if near { continue }
            let share = count[bucket] + count[(bucket + 1) % buckets] + count[(bucket + buckets - 1) % buckets]
            let glowing = rgb(h, s >= 0.35 ? min(1, s * 1.2) : s * 1.1, max(0.45, min(0.66, l)))
            picked.append((glowing, share))
        }
        if greys[3] > Double(n) * 0.2 {
            let (gh, gs, gl) = hsl(greys[0] / greys[3], greys[1] / greys[3], greys[2] / greys[3])
            if picked.count == 3 { picked.removeLast() }
            picked.append((rgb(gh, min(0.25, gs), max(0.5, min(0.82, gl))), greys[3]))
        }
        guard !picked.isEmpty else { return nil }
        while picked.count < 3 {
            let (h, s, l) = hsl(picked[0].rgb.r, picked[0].rgb.g, picked[0].rgb.b)
            picked.append((rgb(h, s, picked.count == 1 ? max(0.38, l * 0.7) : min(0.8, l * 1.25)), picked[0].share * 0.15))
        }
        picked.sort { $0.share > $1.share }
        let total = max(picked.reduce(0) { $0 + $1.share }, 1)
        var w = picked.map { max(0.04, $0.share / total) }
        let wt = w.reduce(0, +)
        w = w.map { $0 / wt }
        return CoverPalette(low: picked[0].rgb, mid: picked[1].rgb, high: picked[2].rgb, w: w)
    }
}

// MARK: - Reading the music

/// What the music is doing right now, eased for the smooth visualizers (after stole.cc's audio.js).
final class MusicReader {
    private(set) var live = 0.0
    private(set) var playing = false
    private(set) var bass = 0.0, mid = 0.0, high = 0.0, loud = 0.0, beat = 0.0
    private(set) var wave = [Double](repeating: 0, count: 256)
    private(set) var palette = CoverPalette.fallback
    private(set) var now = 0.0
    private(set) var dt = 1.0 / 30
    private var fine: [Double] = []
    private var bassAvg = 0.0, lastBeat = -9.0
    /// True for the first frame after a pause: everything is set at once instead of easing.
    private var jumped = true

    private func ease(_ from: Double, _ to: Double, _ up: Double, _ down: Double) -> Double {
        from + (to - from) * (1 - exp(-dt * (to > from ? up : down)))
    }

    /// Index into the 96 fine bands (40 Hz – 15 kHz) for a frequency.
    private func index(_ hz: Double) -> Int {
        let count = SpectrumFineCount.value
        return max(0, min(count - 1, Int(Double(count) * log(hz / 40) / log(375))))
    }

    private func raw(_ lo: Double, _ hi: Double) -> Double {
        guard !fine.isEmpty else { return 0 }
        let a = index(lo), b = max(a, index(hi))
        return fine[a...b].max() ?? 0
    }

    private func avg(_ lo: Double, _ hi: Double) -> Double {
        guard !fine.isEmpty else { return 0 }
        let a = index(lo), b = max(a, index(hi))
        return fine[a...b].reduce(0, +) / Double(b - a + 1)
    }

    func update(fine: [Double], wave input: [Double], playing: Bool, palette target: CoverPalette, now: Double) {
        jumped = self.now == 0 || now - self.now > 0.5
        dt = min(0.05, max(0.001, now - self.now))
        if self.now == 0 { dt = 1.0 / 30 }
        self.now = now
        self.fine = fine
        self.playing = playing
        live = ease(live, playing ? 1 : 0, 4, 2.5)
        let L = live
        func idle(_ k: Double) -> Double { max(0, 0.12 + 0.08 * sin(now * (1.1 + k) + k * 3)) * (1 - L) }
        bass = ease(bass, avg(35, 140) * L + idle(0), 22, 7)
        mid = ease(mid, avg(250, 2000) * L + idle(1), 18, 6)
        high = ease(high, min(1, avg(3000, 12000) * 1.6) * L + idle(2) * 0.6, 18, 6)
        loud = min(1, (bass + mid + high) / 2.2)
        bassAvg += (bass - bassAvg) * (1 - exp(-dt * 1.6))
        if playing && bass - bassAvg > 0.12 && now - lastBeat > 0.22 { beat = 1; lastBeat = now }
        beat *= exp(-dt * 5)
        for i in 0..<256 {
            let v = input.count == 256 && L > 0.01 ? input[i] : 0
            wave[i] = v * L + (1 - L) * 0.25 * sin(now * 1.6 + Double(i) * 0.09) * sin(now * 0.7 + Double(i) * 0.022)
        }
        func mix(_ a: RGB, _ b: RGB) -> RGB { RGB(ease(a.r, b.r, 3, 3), ease(a.g, b.g, 3, 3), ease(a.b, b.b, 3, 3)) }
        // After a pause (or at the very start) the colours are simply the cover's; while it plays they glide.
        if jumped { palette = target; return }
        palette = CoverPalette(low: mix(palette.low, target.low), mid: mix(palette.mid, target.mid), high: mix(palette.high, target.high),
                               w: zip(palette.w, target.w).map { ease($0, $1, 3, 3) })
    }

    /// `out.count` bands, log-spaced from 40 Hz to 15 kHz, rising fast and falling slowly; they breathe when it's quiet.
    func bands(_ out: inout [Double], up: Double = 28, down: Double = 7) {
        let n = out.count, f0 = log(40.0), f1 = log(15000.0), L = live
        for i in 0..<n {
            let lo = exp(f0 + (f1 - f0) * Double(i) / Double(n)), hi = exp(f0 + (f1 - f0) * Double(i + 1) / Double(n))
            var v = raw(lo, hi)
            v = pow(max(0, (v - 0.1) / 0.9), 1.4) * (0.82 + 0.36 * Double(i) / Double(n))
            let idle = (0.1 + 0.07 * sin(now * 1.4 - Double(i) * 0.3) + 0.04 * sin(now * 2.7 + Double(i) * 0.8)) * (1 - L)
            let target = max(0, min(1, v * L + idle))
            out[i] = jumped ? target : ease(out[i], target, up, down)
        }
    }

    func colour(_ k: Double) -> RGB { palette.at(k) }
}

/// The fine band count, readable outside the main actor.
enum SpectrumFineCount { static let value = 96 }

// MARK: - The visualizers

protocol MusicVisualizer: AnyObject {
    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?)
}

/// ./viz --bars: rounded bars rising from a line, a softer copy hanging below like a
/// reflection, caps that fall back faster and faster, and the waveform along the line.
final class BarsVisualizer: MusicVisualizer {
    private var bands: [Double] = [], caps: [Double] = [], capV: [Double] = []

    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?) {
        let w = size.width, h = size.height
        let n = max(20, min(72, Int(w / 5.2)))
        if bands.count != n { bands = .init(repeating: 0, count: n); caps = bands; capV = bands }
        a.bands(&bands, up: 34, down: 8)
        let mid = h * 0.64, top = h * 0.54, pad = w * 0.03
        let step = (w - pad * 2) / CGFloat(n), bw = max(2, step * 0.62)
        let gradient = Gradient(stops: [
            .init(color: a.colour(0).color(0.95), location: 0),
            .init(color: a.colour(0.55).color(0.95), location: 0.55),
            .init(color: a.colour(1).color(1), location: 1)
        ])
        let reflection = Gradient(colors: [a.colour(0.2).color(0.35), a.colour(0.2).color(0)])
        let capColor = a.colour(1).color(0.92)
        for i in 0..<n {
            let v = bands[i], x = pad + step * (CGFloat(i) + 0.5)
            let hh = h * 0.03 + CGFloat(v) * top
            if hh >= CGFloat(caps[i]) { caps[i] = Double(hh); capV[i] = 0 } else {
                capV[i] += a.dt * Double(top) * 1.8
                caps[i] = max(Double(hh), caps[i] - capV[i] * a.dt)
            }
            var bar = Path(); bar.move(to: CGPoint(x: x, y: mid - bw / 2)); bar.addLine(to: CGPoint(x: x, y: mid - hh + bw / 2))
            c.stroke(bar, with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: mid), endPoint: CGPoint(x: 0, y: mid - top)),
                     style: StrokeStyle(lineWidth: bw, lineCap: .round))
            var below = Path(); below.move(to: CGPoint(x: x, y: mid + bw / 2 + 3)); below.addLine(to: CGPoint(x: x, y: mid + hh * 0.5))
            c.stroke(below, with: .linearGradient(reflection, startPoint: CGPoint(x: 0, y: mid), endPoint: CGPoint(x: 0, y: mid + hh * 0.5 + 1)),
                     style: StrokeStyle(lineWidth: bw, lineCap: .round))
            let r = bw * 0.38
            c.fill(Path(ellipseIn: CGRect(x: x - r, y: mid - CGFloat(caps[i]) - bw * 0.9 - r, width: r * 2, height: r * 2)), with: .color(capColor))
        }
        var line = Path()
        for j in 0...128 {
            let p = CGPoint(x: pad + (w - pad * 2) * CGFloat(j) / 128, y: mid + 1 + CGFloat(a.wave[min(255, j * 2)]) * h * 0.06)
            if j == 0 { line.move(to: p) } else { line.addLine(to: p) }
        }
        c.stroke(line, with: .color(a.colour(0.8).color(0.55)), lineWidth: 1.1)
    }
}

/// ./viz --ring: the spectrum round a circle, the cover turning in the middle like a record,
/// the waveform as a trembling ring, and sparks thrown off on every kick.
final class RingVisualizer: MusicVisualizer {
    private var bands: [Double] = [], caps: [Double] = []
    private var sparks: [(x: Double, y: Double, vx: Double, vy: Double, life: Double, age: Double, k: Double)] = []
    private var turn = 0.0

    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?) {
        let n = 64
        if bands.count != n { bands = .init(repeating: 0, count: n); caps = bands }
        a.bands(&bands, up: 32, down: 7)
        let dt = a.dt, w = size.width, h = size.height
        let s = min(w, h), cx = w / 2, cy = h / 2
        let r = s * 0.2 * (1 + 0.07 * a.bass + 0.05 * a.beat)
        turn += dt * (0.25 + a.mid * 0.6)
        let rot = turn * 0.15

        c.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [a.colour(0.5).color(0.16 + 0.22 * a.bass), a.colour(0.5).color(0)]),
            center: CGPoint(x: cx, y: cy), startRadius: r * 0.5, endRadius: r * 3.2))

        // The cover, round, turning, with grooves.
        c.drawLayer { layer in
            layer.translateBy(x: cx, y: cy)
            layer.rotate(by: .radians(turn))
            let disc = Path(ellipseIn: CGRect(x: -r * 0.8, y: -r * 0.8, width: r * 1.6, height: r * 1.6))
            layer.clip(to: disc)
            if let art {
                layer.opacity = 0.92
                layer.draw(Image(nsImage: art), in: CGRect(x: -r * 0.8, y: -r * 0.8, width: r * 1.6, height: r * 1.6))
                layer.opacity = 1
            } else {
                layer.fill(disc, with: .color(a.colour(0.2).color(0.35)))
            }
            var groove = r * 0.3
            while groove < r * 0.8 {
                layer.stroke(Path(ellipseIn: CGRect(x: -groove, y: -groove, width: groove * 2, height: groove * 2)), with: .color(.black.opacity(0.18)), lineWidth: 0.6)
                groove += r * 0.045
            }
        }
        c.fill(Path(ellipseIn: CGRect(x: cx - r * 0.06, y: cy - r * 0.06, width: r * 0.12, height: r * 0.12)), with: .color(Color(white: 0.04).opacity(0.9)))

        // The waveform as a ring.
        var ring = Path()
        for j in 0...128 {
            let ang = Double(j) / 128 * .pi * 2 + rot
            let rr = r * 0.9 + CGFloat(a.wave[(j * 2) % 256]) * r * 0.16
            let p = CGPoint(x: cx + CGFloat(cos(ang)) * rr, y: cy + CGFloat(sin(ang)) * rr)
            if j == 0 { ring.move(to: p) } else { ring.addLine(to: p) }
        }
        c.stroke(ring, with: .color(a.colour(0.85).color(0.85)), lineWidth: 1.4)

        // The spectrum, out from the circle, the same on both sides, bass at the top.
        let bw = max(1.5, (.pi * r / CGFloat(n)) * 0.62)
        for i in 0..<n {
            let v = bands[i]
            caps[i] = max(v, caps[i] - dt * 0.35)
            let len = s * (0.012 + CGFloat(v) * 0.26)
            let col = a.colour(0.15 + 0.6 * v + 0.25 * Double(i) / Double(n))
            for side in [1.0, -1.0] {
                let ang = -Double.pi / 2 + side * (Double(i) + 0.5) / Double(n) * .pi + rot * 0.2
                let ca = CGFloat(cos(ang)), sa = CGFloat(sin(ang)), r0 = r * 1.04
                var spoke = Path()
                spoke.move(to: CGPoint(x: cx + ca * r0, y: cy + sa * r0))
                spoke.addLine(to: CGPoint(x: cx + ca * (r0 + len), y: cy + sa * (r0 + len)))
                c.stroke(spoke, with: .color(col.color(0.55 + 0.45 * v)), style: StrokeStyle(lineWidth: bw, lineCap: .round))
                let rc = r0 + s * (0.012 + CGFloat(caps[i]) * 0.26) + bw * 1.4, cr = bw * 0.42
                c.fill(Path(ellipseIn: CGRect(x: cx + ca * rc - cr, y: cy + sa * rc - cr, width: cr * 2, height: cr * 2)),
                       with: .color(a.colour(1).color(0.5 + 0.5 * caps[i])))
                if a.beat > 0.9, v > 0.55, Double.random(in: 0...1) < 0.25, sparks.count < 160 {
                    let sp = Double(s) * (0.25 + Double.random(in: 0...0.35))
                    sparks.append((Double(cx + ca * (r0 + len)), Double(cy + sa * (r0 + len)), Double(ca) * sp, Double(sa) * sp,
                                   0.6 + Double.random(in: 0...0.6), 0, v))
                }
            }
        }
        for k in sparks.indices.reversed() {
            sparks[k].age += dt
            if sparks[k].age > sparks[k].life { sparks.remove(at: k); continue }
            let f = 1 - sparks[k].age / sparks[k].life
            sparks[k].x += sparks[k].vx * dt; sparks[k].y += sparks[k].vy * dt
            sparks[k].vx *= exp(-dt * 1.5); sparks[k].vy *= exp(-dt * 1.5)
            let pr = 1 + 1.4 * f
            c.fill(Path(ellipseIn: CGRect(x: sparks[k].x - pr, y: sparks[k].y - pr, width: pr * 2, height: pr * 2)),
                   with: .color(a.colour(0.6 + 0.4 * sparks[k].k).color(f)))
        }
        // A faint dotted orbit turning the other way.
        let orbit = r * 2.25 + CGFloat(a.high) * s * 0.03
        c.stroke(Path(ellipseIn: CGRect(x: cx - orbit, y: cy - orbit, width: orbit * 2, height: orbit * 2)),
                 with: .color(a.colour(0.4).color(0.28)),
                 style: StrokeStyle(lineWidth: 1, dash: [2, 9], dashPhase: CGFloat(turn * 20)))
    }
}

/// ./viz --waves: the spectrum over time as ridges going back into the distance, each hiding
/// what is behind it.
final class WavesVisualizer: MusicVisualizer {
    private let count = 64, rows = 26, rate = 20.0
    private var bands: [Double] = []
    private var history: [[Double]] = []
    private var head = 0, acc = 0.0

    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?) {
        if bands.count != count {
            bands = .init(repeating: 0, count: count)
            history = .init(repeating: .init(repeating: 0, count: count), count: rows)
        }
        a.bands(&bands, up: 30, down: 9)
        acc += a.dt
        while acc >= 1 / rate {
            acc -= 1 / rate
            head = (head + 1) % rows
            for i in 0..<count {
                history[head][i] = (bands[max(0, i - 1)] + 2 * bands[i] + bands[min(count - 1, i + 1)]) / 4
            }
        }
        for i in 0..<count { history[head][i] = max(history[head][i] * 0.9, bands[i]) }
        let w = size.width, h = size.height
        let horizon = h * 0.16, near = h * 0.94
        let sway = 0.03 * sin(a.now * 0.2)
        var xs = [CGFloat](repeating: 0, count: count), ys = xs
        c.drawLayer { layer in
            for r in stride(from: rows - 1, through: 0, by: -1) {
                let row = history[(head - r + rows) % rows]
                let z = Double(r) / Double(rows - 1)
                let s = 1 / (1 + z * 2.4)
                let base = horizon + (near - horizon) * CGFloat((s - 1 / 3.4) / (1 - 1 / 3.4))
                let half = w * 0.47 * CGFloat(0.45 + 0.55 * s), cx = w / 2 + CGFloat(sway * z) * w
                let amp = h * 0.42 * CGFloat(s)
                for i in 0..<count {
                    xs[i] = cx + (CGFloat(i) / CGFloat(count - 1) - 0.5) * 2 * half
                    ys[i] = base - CGFloat(row[i]) * amp * CGFloat(0.6 + 0.4 * sin(Double(i) / Double(count) * .pi))
                }
                var shape = Path()
                shape.move(to: CGPoint(x: xs[0], y: base))
                for i in 0..<count { shape.addLine(to: CGPoint(x: xs[i], y: ys[i])) }
                shape.addLine(to: CGPoint(x: xs[count - 1], y: base + 3))
                shape.addLine(to: CGPoint(x: xs[0], y: base + 3))
                shape.closeSubpath()
                layer.blendMode = .destinationOut
                layer.fill(shape, with: .color(.black))
                layer.blendMode = .normal
                var ridge = Path()
                for i in 0..<count { if i == 0 { ridge.move(to: CGPoint(x: xs[i], y: ys[i])) } else { ridge.addLine(to: CGPoint(x: xs[i], y: ys[i])) } }
                let fade = pow(1 - z, 1.2)
                layer.stroke(ridge, with: .color(a.colour(0.25 + 0.75 * (1 - z)).color(0.12 + 0.88 * fade)),
                             lineWidth: r == 0 ? 2 : CGFloat(0.7 + 0.9 * fade))
            }
        }
    }
}

/// ./viz --orb: a wireframe globe the music pushes out of shape: the middle swells with the
/// bass, the caps bristle with the highs; a glow in its core and a ring of dots around it.
final class OrbVisualizer: MusicVisualizer {
    private let lat = 22, lon = 46, bandCount = 48
    private var bands: [Double] = []
    private var spike: [Double] = []
    private var spin = 0.0, orbit = 0.0

    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?) {
        let n = (lat + 1) * lon
        if bands.count != bandCount {
            bands = .init(repeating: 0, count: bandCount)
            spike = (0..<n).map { i in let r = sin(Double(i) * 78.233 + 1.7) * 43758.5453; return 0.45 + 1.1 * (r - floor(r)) }
        }
        a.bands(&bands, up: 30, down: 8)
        let dt = a.dt, t = a.now
        spin += dt * (0.25 + a.mid * 0.5)
        orbit += dt * (0.4 + a.high * 2.2)
        let yaw = spin, pitch = 0.42 + 0.12 * sin(t * 0.27)
        let cyw = cos(yaw), syw = sin(yaw), cp = cos(pitch), sp = sin(pitch)
        let s = Double(min(size.width, size.height)), radius = s * 0.3 * (1 + 0.06 * a.beat)
        let cx = Double(size.width) / 2, cy = Double(size.height) / 2, d = 3.4

        c.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [a.colour(0.7).color(0.25 + 0.35 * a.bass), a.colour(0.3).color(0)]),
            center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: radius * 1.4))

        var sx = [Double](repeating: 0, count: n), sy = sx, sz = sx, dv = sx
        for i in 0...lat {
            let th = Double(i) / Double(lat) * .pi, st = sin(th), ct = cos(th)
            let bin = min(bandCount - 1, Int(abs(ct) * Double(bandCount - 1)))
            for j in 0..<lon {
                let k = i * lon + j, ph = Double(j) / Double(lon) * .pi * 2
                let v = bands[(bin + j % 3) % bandCount] * spike[k] * (0.3 + 0.7 * st)
                let rr = 1 + 0.38 * v + 0.1 * a.bass * st + 0.025 * sin(ph * 3 + t * 2)
                dv[k] = v
                var x = st * cos(ph) * rr, y = ct * rr, z = st * sin(ph) * rr
                (x, z) = (x * cyw + z * syw, -x * syw + z * cyw)
                (y, z) = (y * cp - z * sp, y * sp + z * cp)
                let q = d / (d + z)
                sx[k] = cx + x * radius * q
                sy[k] = cy - y * radius * q
                sz[k] = z
            }
        }
        let hb = 6
        var paths = [Path](repeating: Path(), count: hb * 2)
        func seg(_ p: Int, _ q: Int) {
            let vv = (dv[p] + dv[q]) / 2, back = sz[p] + sz[q] > 0 ? 1 : 0
            let b = max(0, min(hb - 1, Int(vv * Double(hb) * 0.9)))
            paths[b * 2 + back].move(to: CGPoint(x: sx[p], y: sy[p]))
            paths[b * 2 + back].addLine(to: CGPoint(x: sx[q], y: sy[q]))
        }
        for i in 0...lat {
            for j in 0..<lon {
                let k = i * lon + j
                seg(k, i * lon + (j + 1) % lon)
                if i < lat { seg(k, k + lon) }
            }
        }
        for b in 0..<hb {
            let col = a.colour(0.15 + 0.85 * Double(b) / Double(hb - 1))
            c.stroke(paths[b * 2 + 1], with: .color(col.color(0.16)), lineWidth: 0.5)
            c.stroke(paths[b * 2], with: .color(col.color(0.45 + 0.5 * Double(b) / Double(hb - 1))), lineWidth: 0.7 + CGFloat(b) * 0.16)
        }
        for dot in 0..<100 {
            let ang = Double(dot) / 100 * .pi * 2 + orbit
            var x = cos(ang) * 1.6, y = 0.0, z = sin(ang) * 1.6
            (y, z) = (y * cos(1.2) - z * sin(1.2), y * sin(1.2) + z * cos(1.2))
            (x, y) = (x * cos(0.3) - y * sin(0.3), x * sin(0.3) + y * cos(0.3))
            let q = d / (d + z)
            let lit = 0.25 + 0.75 * bands[min(bandCount - 1, Int(Double(dot) / 100 * Double(bandCount)))]
            let pr = (z > 0 ? 0.8 : 1.4) * q * (1 + lit)
            c.fill(Path(ellipseIn: CGRect(x: cx + x * radius * q - pr, y: cy - y * radius * q - pr, width: pr * 2, height: pr * 2)),
                   with: .color(a.colour(0.6 + 0.4 * lit).color((z > 0 ? 0.25 : 0.8) * lit)))
        }
    }
}

/// ./viz --terrain: the music as a landscape: a wireframe plain seen from above, rising in
/// spikes where the sound is. Older sound lies further out, so rings travel outwards; kicks
/// fling points up and send a ring across the plain.
final class TerrainVisualizer: MusicVisualizer {
    private let nx = 40, nz = 30, bandCount = 40, historyRows = 110, rate = 45.0, per = 20.0
    private var history: [[Double]] = []
    private var head = 0, acc = 0.0
    private var bands: [Double] = []
    private var spike: [Double] = [], kick: [Double] = [], kickV: [Double] = []
    private var rings: [(born: Double, s: Double)] = []
    private var energy = 0.0, lastBeat = 0.0, swellAt = -99.0
    private let x0 = -2.6, x1 = 2.6, z0 = 0.3, z1 = 6.4

    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?) {
        let n = nx * nz
        if bands.count != bandCount {
            bands = .init(repeating: 0, count: bandCount)
            history = .init(repeating: .init(repeating: 0, count: bandCount), count: historyRows)
            spike = (0..<n).map { i in let r = sin(Double(i) * 12.9898 + 4.1) * 43758.5453; return 0.5 + (r - floor(r)) }
            kick = .init(repeating: 0, count: n); kickV = kick
        }
        a.bands(&bands, up: 30, down: 8)
        let dt = a.dt, t = a.now
        acc += dt
        while acc >= 1 / rate { acc -= 1 / rate; head = (head + 1) % historyRows; history[head] = bands }
        energy += (a.loud - energy) * (1 - exp(-dt / 3))
        let cxp = 0.6 * sin(t * 0.071), czp = 2.85 + 0.35 * sin(t * 0.047 + 1)
        if t - swellAt > 9 + 6 * sin(t * 0.13) { swellAt = t }
        let swell = (t - swellAt) * 1.4 - 1
        let beat = a.beat > 0.92 && t - lastBeat > 0.2
        if beat && a.bass > 0.3 { rings.append((t, 0.35 + a.bass * 0.5)); if rings.count > 6 { rings.removeFirst() } }
        rings.removeAll { t - $0.born > 3.2 }
        if beat {
            lastBeat = t
            for _ in 0..<(6 + Int(a.bass * 14)) {
                let ang = Double.random(in: 0...(2 * .pi)), r = 0.25 + Double.random(in: 0...1.4)
                let ix = Int((((cxp + cos(ang) * r) - x0) / (x1 - x0) * Double(nx - 1)).rounded())
                let iz = Int((((czp + sin(ang) * r) - z0) / (z1 - z0) * Double(nz - 1)).rounded())
                guard ix >= 0, ix < nx, iz >= 0, iz < nz else { continue }
                kickV[iz * nx + ix] += 2.5 + Double.random(in: 0...3) * a.bass
            }
        }
        let w = Double(size.width), h = Double(size.height)
        let yaw = 0.22 * sin(t * 0.06), cyw = cos(yaw), syw = sin(yaw)
        let pitch = 0.4, cp = cos(pitch), spp = sin(pitch)
        let ey = 1.25 + a.beat * 0.025, ez = -0.55
        let f = max(w, h * 1.3) * 0.72, hx = w / 2, hy = max(h * 0.4, f * 0.36 + 10)
        func project(_ x: Double, _ y: Double, _ z: Double) -> (Double, Double, Double) {
            let py = y - ey, pz = z - ez
            let camZ = py * -spp + pz * cp, camY = py * cp + pz * spp
            let k = f / max(0.05, camZ)
            return (hx + x * k, hy - camY * k, camZ)
        }
        var sx = [Double](repeating: 0, count: n), sy = sx, hz = sx, dz = sx
        let speed = rate / per
        for iz in 0..<nz {
            for ix in 0..<nx {
                let i = iz * nx + ix
                let x = x0 + (x1 - x0) * Double(ix) / Double(nx - 1), z = z0 + (z1 - z0) * Double(iz) / Double(nz - 1)
                let dx = x - cxp, dzc = z - czp, dist = hypot(dx, dzc)
                let back = min(historyRows - 1, Int(dist * per))
                let row = history[(head - back + historyRows) % historyRows]
                let ang = abs(atan2(dzc, dx)) / .pi
                let bin = min(bandCount - 1, Int(ang * Double(bandCount) * 0.62 + dist * 4.5))
                var y = row[bin] * 0.62 * exp(-dist * 0.52) * spike[i]
                y += a.bass * 0.75 * exp(-pow(dist / 0.45, 2)) * spike[i]
                y += a.high * 0.06 * sin(Double(i) * 1.7 + t * 23) * min(1, dist / 2.2) * spike[i]
                for ring in rings {
                    let ra = t - ring.born, off = dist - ra * speed
                    if off > -0.6 && off < 0.6 { y += ring.s * 0.34 * exp(-ra / 1.4) * exp(-(off * off) / 0.05) * (0.55 + 0.45 * spike[i]) }
                }
                let sw = z - z0 - swell * (z1 - z0)
                y += 0.16 * (0.4 + energy) * exp(-(sw * sw) / 0.12) * (0.6 + 0.4 * sin(x * 3 + t))
                kickV[i] += (-90 * kick[i] - 9 * kickV[i]) * dt
                kick[i] += kickV[i] * dt
                y += max(-0.1, kick[i]) * 0.5
                y = 0.85 * tanh(y / 0.85)
                y += 0.03 * sin(x * 2.7 + t * 0.9) * sin(z * 2.1 - t * 0.6)
                hz[i] = y
                let rx = cxp + dx * cyw - dzc * syw, rz = czp + dx * syw + dzc * cyw
                let p = project(rx, y, rz)
                sx[i] = p.0; sy[i] = p.1; dz[i] = p.2
            }
        }
        let reach = min(1, 0.55 + energy * 0.7)
        func place(_ k: Double) -> Double { 0.04 + k * (reach - 0.04) }
        let hb = 8, db = 3
        var paths = [Path](repeating: Path(), count: hb * db)
        func seg(_ i: Int, _ j: Int) {
            let hh = (hz[i] + hz[j]) / 2, dd = (dz[i] + dz[j]) / 2
            let b = min(hb - 1, max(0, Int(hh * 2.4 * Double(hb))))
            let e = min(db - 1, max(0, Int((dd - 0.6) / 6.2 * Double(db))))
            paths[b * db + e].move(to: CGPoint(x: sx[i], y: sy[i]))
            paths[b * db + e].addLine(to: CGPoint(x: sx[j], y: sy[j]))
        }
        for iz in 0..<nz {
            for ix in 0..<nx {
                let i = iz * nx + ix
                if ix < nx - 1 { seg(i, i + 1) }
                if iz < nz - 1 { seg(i, i + nx) }
            }
        }
        for b in 0..<hb {
            let k = Double(b) / Double(hb - 1)
            let col = a.colour(place(k))
            let lum = 0.26 + 0.8 * pow(k, 1.1), sat = 0.55 + 0.45 * k
            let grey = (col.r + col.g + col.b) / 3
            let tone = RGB((grey + (col.r - grey) * sat) * lum, (grey + (col.g - grey) * sat) * lum, (grey + (col.b - grey) * sat) * lum)
            for e in 0..<db {
                let fade = pow(1 - Double(e) / Double(db), 1.3)
                c.stroke(paths[b * db + e], with: .color(tone.color((0.5 + 0.5 * k) * (0.3 + 0.7 * fade))),
                         lineWidth: CGFloat(0.6 + k * 1.0 + Double(db - e) * 0.12))
            }
        }
    }
}

/// ./viz --ascii: the spectrum in glowing characters: bars of ':', '+', '#' with '=' on top,
/// caps of '-', a dim reflection below and the waveform drawn with '/', '\' and '-'.
final class AsciiVisualizer: MusicVisualizer {
    private var levels: [Double] = [], peaks: [Double] = [], peakV: [Double] = []

    func draw(_ c: GraphicsContext, size: CGSize, a: MusicReader, art: NSImage?) {
        let cellW: CGFloat = 5.4, cellH: CGFloat = 9
        let cols = max(10, Int(size.width / cellW)), rows = max(8, Int(size.height / cellH))
        let nBars = max(8, cols / 2)
        if levels.count != nBars { levels = .init(repeating: 0, count: nBars); peaks = levels; peakV = levels }
        a.bands(&levels, up: 30, down: 9)
        let base = Int(Double(rows) * 0.7), top = 1, barH = Double(base - top)
        let reflH = Int(barH * 0.22)
        let glyphs = Dictionary(uniqueKeysWithValues: [":", "+", "#", "=", ".", "-", "_", "/", "\\", "|"].map { ch in
            (ch, c.resolve(Text(ch).font(.system(size: 8.5, weight: .bold, design: .monospaced))))
        })
        func put(_ ch: String, _ x: Int, _ y: Int, _ color: RGB, _ alpha: Double = 1) {
            guard x >= 0, x < cols, y >= 0, y < rows, var g = glyphs[ch] else { return }
            g.shading = .color(color.color(alpha))
            c.draw(g, at: CGPoint(x: CGFloat(x) * cellW + cellW / 2, y: CGFloat(y) * cellH + cellH / 2))
        }
        let left = (cols - nBars * 2 + 1) / 2
        for i in 0..<nBars {
            let h = levels[i] * barH
            if h >= peaks[i] { peaks[i] = h; peakV[i] = 0 } else {
                peakV[i] += a.dt * barH * 1.6
                peaks[i] = max(h, peaks[i] - peakV[i] * a.dt)
            }
            let full = Int(h), x = left + i * 2
            for r in 0..<full {
                let k = Double(r) / barH
                let ch = r == full - 1 ? "=" : k > 0.66 ? "#" : k > 0.33 ? "+" : ":"
                put(ch, x, base - 1 - r, a.colour(k))
            }
            let pr = Int(peaks[i])
            if peaks[i] > 0.6 && pr > full { put("-", x, base - 1 - pr, RGB(230, 236, 248)) }
            let rh = min(reflH, Int(h * 0.4))
            for r in 0..<max(0, rh) {
                put(r < rh / 2 ? ":" : ".", x, base + 1 + r, a.colour(Double(r) / barH), 0.32 * (1 - Double(r) / Double(max(reflH, 1))))
            }
        }
        for x in left..<min(cols, left + nBars * 2 - 1) { put("_", x, base, RGB(70, 78, 96)) }
        // The waveform along the bottom.
        let waveY = min(rows - 2, base + reflH + 2), waveA = max(1, (rows - 1 - waveY))
        var prev: Int?
        for x in 1..<(cols - 1) {
            let v = a.wave[min(255, (x - 1) * 256 / max(cols - 2, 1))]
            let y = waveY - Int((min(1, abs(v) * 1.6) * Double(waveA)).rounded()) * (v < 0 ? -1 : 1)
            let col = a.colour(min(1, max(0, 0.5 + v)))
            let ch = prev == nil || prev == y ? "-" : (prev! > y ? "/" : "\\")
            put(ch, x, y, col, 0.55 + 0.45 * a.live)
            prev = y
        }
    }
}
