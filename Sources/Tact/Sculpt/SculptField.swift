import CoreGraphics
import CoreText
import Foundation
import Metal

/// The height of a body over its plane, worked out from a flat figure.
///
/// The figure is blown up like a balloon pinned at its outline: the Poisson equation with
/// zero at the rim. A stroke becomes a perfectly round tube, a disc a lens, and where
/// strokes meet the body swells a little, as a real one would.
struct SculptField {
    /// Pixels of the grid.
    let width: Int, height: Int
    /// Units per pixel. One unit is the height of the figure.
    let step: Float
    /// Per pixel: half the square of the height, distance to the outline (outside positive),
    /// the tallest height nearby, unused.
    var texels: [SIMD4<Float>]
    /// The tallest point, in units.
    var top: Float

    var halfExtent: SIMD2<Float> { SIMD2(Float(width), Float(height)) * step / 2 }

    /// From coverage (0…1 per pixel, first row on top).
    init(coverage: [Float], width: Int, height: Int, step: Float) {
        self.width = width
        self.height = height
        self.step = step
        let u = Self.inflate(coverage, width: width, height: height)
        let d = Self.distance(coverage, width: width, height: height)
        texels = (0..<width * height).map { i in SIMD4(max(u[i], 0) * step * step, d[i] * step, 0, 0) }
        top = 0
        measure()
    }

    /// Fills in the tallest height nearby (for the shade at the foot of a relief) and the top.
    mutating func measure(reach: Float = 0.035) {
        var h = texels.map { ($0.x * 2).squareRoot() }
        top = h.max() ?? 0
        let r = max(1, Int(reach / step))
        // A box blur, twice, across and down.
        for _ in 0..<2 {
            h = Self.blurred(h, width: width, height: height, radius: r, down: false)
            h = Self.blurred(h, width: width, height: height, radius: r, down: true)
        }
        for i in texels.indices { texels[i].z = h[i] }
    }

    static func blurred(_ a: [Float], width: Int, height: Int, radius r: Int, down: Bool) -> [Float] {
        var out = a
        let lines = down ? width : height, length = down ? height : width
        let stride = down ? width : 1, jump = down ? 1 : width
        a.withUnsafeBufferPointer { a in
            for line in 0..<lines {
                let base = line * jump
                var sum: Float = 0
                for k in -r...r { sum += a[base + min(max(k, 0), length - 1) * stride] }
                for x in 0..<length {
                    out[base + x * stride] = sum / Float(2 * r + 1)
                    sum += a[base + min(x + r + 1, length - 1) * stride] - a[base + max(x - r, 0) * stride]
                }
            }
        }
        return out
    }

    // MARK: Balloon

    /// Solves ∇²u = -1 inside the figure, from coarse to fine.
    private static func inflate(_ mask: [Float], width: Int, height: Int) -> [Float] {
        var levels: [(mask: [Float], w: Int, h: Int)] = [(mask, width, height)]
        while min(levels.last!.w, levels.last!.h) > 12 {
            let (m, w, h) = levels.last!
            let nw = (w + 1) / 2, nh = (h + 1) / 2
            var next = [Float](repeating: 0, count: nw * nh)
            for y in 0..<nh { for x in 0..<nw {
                let x0 = x * 2, y0 = y * 2, x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1)
                next[y * nw + x] = (m[y0 * w + x0] + m[y0 * w + x1] + m[y1 * w + x0] + m[y1 * w + x1]) / 4
            } }
            levels.append((next, nw, nh))
        }
        var u: [Float] = []
        var pw = 0, ph = 0
        for level in levels.reversed() {
            let (m, w, h) = level
            var v = [Float](repeating: 0, count: w * h)
            if !u.isEmpty {
                // Twice the grid, four times the value.
                for y in 0..<h { for x in 0..<w {
                    let fx = max(0, (Float(x) + 0.5) / 2 - 0.5), fy = max(0, (Float(y) + 0.5) / 2 - 0.5)
                    let x0 = min(Int(fx), pw - 1), y0 = min(Int(fy), ph - 1)
                    let x1 = min(x0 + 1, pw - 1), y1 = min(y0 + 1, ph - 1)
                    let tx = fx - Float(x0), ty = fy - Float(y0)
                    let a = u[y0 * pw + x0] * (1 - tx) + u[y0 * pw + x1] * tx
                    let b = u[y1 * pw + x0] * (1 - tx) + u[y1 * pw + x1] * tx
                    v[y * w + x] = (a * (1 - ty) + b * ty) * 4 * m[y * w + x]
                } }
            }
            let rounds = u.isEmpty ? 200 : 46
            v.withUnsafeMutableBufferPointer { v in
                m.withUnsafeBufferPointer { m in
                    for _ in 0..<rounds {
                        for parity in 0...1 {
                            for y in 1..<max(h - 1, 2) where h > 2 {
                                var x = 1 + (y + parity) % 2
                                let row = y * w
                                while x < w - 1 {
                                    let i = row + x
                                    let c = m[i]
                                    if c > 0.02 {
                                        let fresh = (v[i - 1] + v[i + 1] + v[i - w] + v[i + w] + 1) / 4 * c
                                        v[i] += (fresh - v[i]) * 1.6
                                        if v[i] < 0 { v[i] = 0 }
                                    }
                                    x += 2
                                }
                            }
                        }
                    }
                }
            }
            u = v; pw = w; ph = h
        }
        return u
    }

    // MARK: Distance

    /// Signed distance to the outline in pixels, after Felzenszwalb and Huttenlocher.
    private static func distance(_ mask: [Float], width: Int, height: Int) -> [Float] {
        func squared(_ inside: Bool) -> [Float] {
            var f = mask.map { m -> Float in
                let c = inside ? 1 - m : m
                if c >= 0.999 { return 0 }
                if c <= 0.001 { return 1e9 }
                let d = max(0, 0.5 - c)
                return d * d
            }
            var line = [Float](repeating: 0, count: max(width, height))
            for x in 0..<width {
                for y in 0..<height { line[y] = f[y * width + x] }
                let r = pass(line, height)
                for y in 0..<height { f[y * width + x] = r[y] }
            }
            for y in 0..<height {
                for x in 0..<width { line[x] = f[y * width + x] }
                let r = pass(line, width)
                for x in 0..<width { f[y * width + x] = r[x] }
            }
            return f
        }
        let out = squared(false), within = squared(true)
        return out.indices.map { min(out[$0], 1e8).squareRoot() - min(within[$0], 1e8).squareRoot() }
    }

    private static func pass(_ f: [Float], _ n: Int) -> [Float] {
        var d = [Float](repeating: 0, count: n)
        var v = [Int](repeating: 0, count: n), z = [Float](repeating: 0, count: n + 1)
        var k = 0
        z[0] = -1e20; z[1] = 1e20
        for q in 1..<n {
            var s: Float
            repeat {
                let p = v[k]
                s = ((f[q] + Float(q * q)) - (f[p] + Float(p * p))) / Float(2 * q - 2 * p)
                if s > z[k] { break }
                k -= 1
            } while k >= 0
            k += 1
            v[k] = q
            z[k] = s
            z[k + 1] = 1e20
        }
        k = 0
        for q in 0..<n {
            while z[k + 1] < Float(q) { k += 1 }
            let p = v[k]
            d[q] = Float((q - p) * (q - p)) + f[p]
        }
        return d
    }
}

// MARK: - Figures

extension SculptField {
    /// A figure from an outline. `box` is the part of the outline's plane that counts, `unit`
    /// how much of it makes one unit; `resolution` pixels make one unit.
    init(path: CGPath, box: CGRect, unit: CGFloat, resolution: Int, margin: CGFloat = 0.06) {
        let scale = CGFloat(resolution) / unit
        let pad = (margin * CGFloat(resolution)).rounded(.up)
        let w = Int((box.width * scale).rounded(.up) + pad * 2), h = Int((box.height * scale).rounded(.up) + pad * 2)
        let coverage = Self.coverage(width: w, height: h) { context in
            context.translateBy(x: pad, y: pad)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -box.minX, y: -box.minY)
            context.addPath(path)
            context.fillPath()
        }
        self.init(coverage: coverage, width: w, height: h, step: 1 / Float(resolution))
    }

    /// Coverage of whatever `draw` fills in white; first row on top.
    static func coverage(width: Int, height: Int, _ draw: (CGContext) -> Void) -> [Float] {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [Float](repeating: 0, count: width * height) }
        context.setFillColor(gray: 1, alpha: 1)
        draw(context)
        let data = context.data!.bindMemory(to: UInt8.self, capacity: width * height)
        return (0..<width * height).map { Float(data[$0]) / 255 }
    }
}
