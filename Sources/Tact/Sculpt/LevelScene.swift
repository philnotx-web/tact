import CoreGraphics
import Metal
import simd

/// The models that show a level (`LevelShader`).
enum LevelKind: Int { case fader, dial, liquid, marbles, neon }

/// Three colours a level runs through from quiet to loud, linear.
struct LevelColours: Equatable {
    var low: SIMD3<Float>, mid: SIMD3<Float>, high: SIMD3<Float>
}

/// How a model lies in a view of a given size.
struct LevelPlan: Equatable {
    let kind: LevelKind
    /// The whole picture: the control's box and room around it for shadows and light.
    let size: CGSize
    let upright: Bool
    let columns: Int, rows: Int
    /// Points per unit; the control is one unit thick.
    let unit: Float
    /// Half its length, in units.
    let half: Float
    let cell: Float

    var count: Int { columns * rows }

    /// Room around a control's box for its shadow and its light.
    static func bleed(_ box: CGSize) -> CGFloat { min(14, max(4, min(box.width, box.height) * 0.2)).rounded() }

    init(kind: LevelKind, box: CGSize, bleed: CGFloat = 0, upright: Bool) {
        self.kind = kind
        self.size = CGSize(width: box.width + bleed * 2, height: box.height + bleed * 2)
        self.upright = upright
        let w = Float(box.width), h = Float(box.height)
        switch kind {
        case .dial:
            unit = min(w, h)
            half = 0.5
            (columns, rows, cell) = (1, 1, 1)
        case .marbles:
            // One row where the view is long, else three by two or three.
            let across = w / h
            let r = across > 2.2 ? 1 : across > 1.25 ? 2 : 3
            rows = r
            columns = r == 1 ? max(6, Int(across.rounded(.down))) : 3
            unit = h
            half = w / h / 2
            cell = min(w / Float(columns), h / Float(r)) / h * 0.97
        default:
            unit = upright ? w : h
            half = (upright ? h / w : w / h) / 2
            (columns, rows, cell) = (1, 1, 1)
        }
    }
}

enum LevelScene {
    /// `balls`: how brightly each marble burns and how high it is off the ground.
    static func subject(_ plan: LevelPlan, level: Float, wobble: Float, balls: [SIMD2<Float>], colours: LevelColours, dark: Bool, scale: Float) -> SculptEngine.Subject? {
        guard let state = StageEngine.ready(.level)?["levelFragment"] else { return nil }
        var u = StageUniforms()
        u.view = SIMD4(Float(plan.size.width), Float(plan.size.height), scale, 0)
        // Things that stand up lean back in the picture: their foot moves down a little.
        let drop: Float
        switch plan.kind {
        case .fader: drop = plan.upright ? 0.05 : 0.045
        case .dial: drop = 0.035
        case .liquid: drop = 0.115
        case .marbles: drop = 0.135 * plan.cell
        case .neon: drop = 0.065
        }
        u.lens = SIMD4(Float(plan.size.width) / 2, Float(plan.size.height) / 2 + drop * plan.unit, plan.unit, 0)
        u.key = SIMD4(simd_normalize(SIMD3(-0.46, 0.80, -0.42)), 1)
        u.a = SIMD4(Float(plan.kind.rawValue), plan.half, min(max(level, 0), 1), wobble)
        u.b = SIMD4(plan.upright ? 1 : 0, Float(plan.columns), Float(plan.rows), plan.cell)
        u.key0 = SIMD4(colours.low, 0); u.key1 = SIMD4(colours.mid, 0); u.key2 = SIMD4(colours.high, 0)
        u.glass = dark ? SIMD4(1, 1, 1, 1) : SIMD4(0, 0, 0, 0)
        let balls = balls.isEmpty ? [SIMD2<Float>(0, 0)] : balls
        return .stage { [u] buffer, target in
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: .onto(target)) else { return }
            var u = u
            encoder.setRenderPipelineState(state)
            encoder.setVertexBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setFragmentBytes(balls, length: MemoryLayout<SIMD2<Float>>.stride * balls.count, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
        }
    }

    /// How brightly each marble burns at a level.
    static func lit(_ level: Float, count: Int) -> [Float] {
        (0..<count).map { min(max(level * Float(count) - Float($0), 0), 1) }
    }
}
