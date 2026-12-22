import CoreGraphics
import Metal
import simd

/// Where the columns of the equalizer stand for a given size.
struct MeterPlan: Equatable {
    let size: CGSize
    let count: Int
    let step: Float
    /// Tallest column, in units; the row is two units wide.
    let high: Float
    let camera: StageCamera
    static let turn: Float = 0.46

    init(size: CGSize) {
        self.size = size
        let w = Float(size.width), h = Float(size.height)
        count = max(7, min(20, Int((w / 19).rounded())))
        step = 2 / Float(count)
        var c = StageCamera()
        c.tilt = 1.14
        c.distance = 7
        c.scale = w * 0.475
        c.target = .zero
        c.center = SIMD2(w * 0.505, h * 0.74)
        camera = c
        high = h * 0.60 / c.scale / sin(c.tilt)
    }
}

enum MeterScene {
    /// `bars`: height of each column and of the cap above it, 0…1.
    static func subject(_ plan: MeterPlan, bars: [SIMD2<Float>], colours: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>), beat: Float, scale: Float) -> SculptEngine.Subject? {
        guard bars.count == plan.count, let state = StageEngine.ready(.meter)?["meterFragment"] else { return nil }
        var u = StageUniforms()
        u.view = SIMD4(Float(plan.size.width), Float(plan.size.height), scale, 0)
        plan.camera.apply(to: &u)
        u.key = SIMD4(simd_normalize(SIMD3(0.38, 0.72, 0.58)), 1.6)
        u.a = SIMD4(Float(plan.count), plan.step, plan.step * 0.355, plan.high * 1.12)
        u.b = SIMD4(MeterPlan.turn, plan.step * 0.355, beat, 0)
        u.key0 = SIMD4(colours.0, 0); u.key1 = SIMD4(colours.1, 0); u.key2 = SIMD4(colours.2, 0)
        let stub = plan.step * 0.30
        let heights = bars.map { SIMD2(stub + $0.x * (plan.high - stub), stub + $0.y * (plan.high - stub)) }
        return .stage { [u] buffer, target in
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: .onto(target)) else { return }
            var u = u
            encoder.setRenderPipelineState(state)
            encoder.setVertexBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setFragmentBytes(heights, length: MemoryLayout<SIMD2<Float>>.stride * heights.count, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
        }
    }
}
