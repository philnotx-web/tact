import AppKit
import simd

/// Turns an app's icon into a relief: its tile becomes a cushion with a round shoulder,
/// and whatever is painted on the tile rises from it.
enum SculptIcon {
    static let resolution = 288

    struct Relief {
        let field: SculptField
        let art: CGImage
    }

    /// `icon` fills a square with a little air around the tile, as macOS draws icons.
    static func relief(of icon: CGImage) -> Relief? {
        let n = resolution
        guard let context = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        // The icon's own drop shadow would become part of the body, so only its solid parts count.
        context.draw(icon, in: CGRect(x: 0, y: 0, width: n, height: n))
        guard let art = context.makeImage(), let data = context.data else { return nil }
        let px = data.bindMemory(to: UInt8.self, capacity: n * n * 4)
        var color = [SIMD3<Float>](repeating: .zero, count: n * n), solid = [Float](repeating: 0, count: n * n)
        for i in 0..<n * n {
            let a = Float(px[i * 4 + 3]) / 255
            solid[i] = min(max((a - 0.55) / 0.4, 0), 1)
            if a > 0.02 { color[i] = SIMD3(Float(px[i * 4]), Float(px[i * 4 + 1]), Float(px[i * 4 + 2])) / 255 / a }
        }

        let step = 1 / Float(n)
        var body = SculptField(coverage: solid, width: n, height: n, step: step)
        let figure = figureMask(color: color, solid: solid, body: body, n: n)
        let raised = SculptField(coverage: figure, width: n, height: n, step: step)

        // The cushion: a round shoulder that levels off.
        let shoulder: Float = 0.085
        // The distance steps from pixel to pixel; smoothed, the shoulder has no notches.
        var rim = body.texels.map(\.y)
        for _ in 0..<2 {
            rim = SculptField.blurred(rim, width: n, height: n, radius: 3, down: false)
            rim = SculptField.blurred(rim, width: n, height: n, radius: 3, down: true)
        }
        for i in body.texels.indices {
            let near = min(max(-body.texels[i].y / 0.012, 0), 1)
            let depth = -body.texels[i].y * (1 - near) - rim[i] * near
            var h: Float = 0
            if body.texels[i].y < 0, depth > 0 {
                let k = min(depth / shoulder, 1)
                h = shoulder * (1 - (1 - k) * (1 - k)).squareRoot() * 0.95
                // A touch of dome over the whole tile.
                h += 0.020 * (body.texels[i].x * 2).squareRoot() / max(body.top, 0.01)
            }
            // Small parts rise as tubes, large ones level off so letters stay flat on top.
            let r = (raised.texels[i].x * 2).squareRoot()
            h += 0.062 * (1 - exp(-r / 0.048)) * min(max(depth / 0.03, 0), 1)
            body.texels[i].x = h * h / 2
        }
        body.measure(reach: 0.028)
        return Relief(field: body, art: art)
    }

    /// Where the icon differs from the ground of its tile. The ground may be a gradient:
    /// it is taken from the rim and carried across.
    private static func figureMask(color: [SIMD3<Float>], solid: [Float], body: SculptField, n: Int) -> [Float] {
        // A plane per colour through the pixels just inside the outline: c = a + b·x + c·y.
        var picks: [(x: Float, y: Float, c: SIMD3<Float>)] = []
        for y in stride(from: 0, to: n, by: 2) { for x in stride(from: 0, to: n, by: 2) {
            let i = y * n + x, d = -body.texels[i].y
            if d > 0.035, d < 0.075 { picks.append((Float(x) / Float(n) - 0.5, Float(y) / Float(n) - 0.5, color[i])) }
        } }
        guard picks.count > 60 else { return [Float](repeating: 0, count: n * n) }
        var weight = [Float](repeating: 1, count: picks.count)
        var fit = simd_float3x3()
        for _ in 0..<6 {
            var m = simd_float3x3(diagonal: SIMD3(repeating: 1e-3)), r = simd_float3x3()
            for (k, p) in picks.enumerated() {
                let v = SIMD3<Float>(1, p.x, p.y) * weight[k]
                let b = SIMD3<Float>(1, p.x, p.y)
                m += simd_float3x3(columns: (v * b.x, v * b.y, v * b.z))
                r += simd_float3x3(columns: (v * p.c.x, v * p.c.y, v * p.c.z))
            }
            fit = m.inverse * r
            // Figures that reach the rim count less each time.
            for (k, p) in picks.enumerated() {
                let e = simd_length(p.c - SIMD3<Float>(1, p.x, p.y) * fit)
                weight[k] = 1 / (1 + (e / 0.06) * (e / 0.06))
            }
        }
        var mask = [Float](repeating: 0, count: n * n)
        for y in 0..<n { for x in 0..<n {
            let i = y * n + x
            guard solid[i] > 0.5, -body.texels[i].y > 0.012 else { continue }
            let ground = SIMD3<Float>(1, Float(x) / Float(n) - 0.5, Float(y) / Float(n) - 0.5) * fit
            let e = simd_length(color[i] - ground)
            mask[i] = min(max((e - 0.13) / 0.14, 0), 1)
        } }
        // Soft photographs and textures would turn into gravel: calm the mask.
        mask = SculptField.blurred(mask, width: n, height: n, radius: 2, down: false)
        mask = SculptField.blurred(mask, width: n, height: n, radius: 2, down: true)
        return mask.map { min(max(($0 - 0.38) / 0.24, 0), 1) }
    }
}
