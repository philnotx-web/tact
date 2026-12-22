import CoreGraphics
import Foundation
import Metal
import simd

/// Matches `S` in the stage shaders.
struct StageUniforms {
    var view = SIMD4<Float>(), cam = SIMD4<Float>(), lens = SIMD4<Float>(), key = SIMD4<Float>(), spot = SIMD4<Float>()
    var a = SIMD4<Float>(), b = SIMD4<Float>(), c = SIMD4<Float>(), d = SIMD4<Float>(), e = SIMD4<Float>(), f = SIMD4<Float>(), g = SIMD4<Float>()
    var key0 = SIMD4<Float>(), key1 = SIMD4<Float>(), key2 = SIMD4<Float>(), glass = SIMD4<Float>()
}

/// How a scene is seen: from above, leaning to the front by `tilt`. In world units x runs
/// to the right, y up, z towards you.
struct StageCamera: Equatable {
    var target = SIMD3<Float>(0, 0, 0)
    var distance: Float = 8
    /// 0 looks straight down.
    var tilt: Float = 0
    /// Where the target lies in the view, and points per unit there.
    var center = SIMD2<Float>(0, 0)
    var scale: Float = 100

    var up: SIMD3<Float> { SIMD3(0, sin(tilt), -cos(tilt)) }
    var eye: SIMD3<Float> { SIMD3(0, cos(tilt), sin(tilt)) }

    /// A point of the world on screen, and how much larger things are there.
    func project(_ p: SIMD3<Float>) -> (point: CGPoint, zoom: CGFloat) {
        let r = p - target
        let zoom = distance / (distance - simd_dot(r, eye))
        return (CGPoint(x: CGFloat(center.x + r.x * zoom * scale), y: CGFloat(center.y - simd_dot(r, up) * zoom * scale)), CGFloat(zoom))
    }

    /// Where the ray through a point of the view meets the plane at height `y`.
    func ground(_ point: CGPoint, y: Float = 0) -> SIMD3<Float> {
        let q = (SIMD2(Float(point.x), Float(point.y)) - center) / scale
        let from = target + eye * distance
        let ray = SIMD3(q.x, 0, 0) - up * q.y - eye * distance
        return from + ray * ((y - from.y) / ray.y)
    }

    func apply(to u: inout StageUniforms) {
        u.cam = SIMD4(target, distance)
        u.lens = SIMD4(center.x, center.y, scale, tilt)
    }
}

/// The scenes of the 3D engine (turntable, pen, equalizer, volume), each with its own shader. They are compiled
/// when the first widget needs them, away from the main thread.
final class StageEngine: @unchecked Sendable {
    enum Kind: String, CaseIterable { case deck, pen, meter, level }

    private static let lock = NSLock()
    private static var made: [Kind: StageEngine] = [:]
    private static let queue = DispatchQueue(label: "app.tact.sculpt.stage", qos: .userInitiated)

    let pipelines: [String: MTLRenderPipelineState]

    subscript(_ name: String) -> MTLRenderPipelineState? { pipelines[name] }

    /// Nil until it is ready; `onReady` is called on the main thread then.
    static func ready(_ kind: Kind, onReady: (@MainActor () -> Void)? = nil) -> StageEngine? {
        if let engine = lock.withLock({ made[kind] }) { return engine }
        guard let onReady else { return nil }
        queue.async {
            _ = load(kind)
            DispatchQueue.main.async { MainActor.assumeIsolated { onReady() } }
        }
        return nil
    }

    /// The same for tasks.
    static func loaded(_ kind: Kind) async -> StageEngine? {
        await withCheckedContinuation { waiting in queue.async { waiting.resume(returning: load(kind)) } }
    }

    /// Compiles it if need be, and waits for it.
    static func load(_ kind: Kind) -> StageEngine? {
        if let engine = lock.withLock({ made[kind] }) { return engine }
        guard let base = SculptEngine.shared, let engine = StageEngine(kind, base) else { return nil }
        lock.withLock { made[kind] = engine }
        return engine
    }

    private init?(_ kind: Kind, _ base: SculptEngine) {
        let source: String, fragments: [(name: String, vertex: String, format: MTLPixelFormat)]
        switch kind {
        case .deck:
            source = StageShader.deck
            fragments = [("deckFragment", "stageVertex", SculptEngine.format)]
        case .pen:
            source = StageShader.pen
            fragments = PenScene.passes
        case .meter:
            source = StageShader.meter
            fragments = [("meterFragment", "stageVertex", SculptEngine.format)]
        case .level:
            source = StageShader.level
            fragments = [("levelFragment", "stageVertex", SculptEngine.format)]
        }
        var states: [String: MTLRenderPipelineState] = [:]
        do {
            let library = try base.device.makeLibrary(source: SculptShader.common + source, options: nil)
            for f in fragments {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = library.makeFunction(name: f.vertex)
                d.fragmentFunction = library.makeFunction(name: f.name)
                let c = d.colorAttachments[0]!
                c.pixelFormat = f.format
                if f.format == SculptEngine.format {
                    c.isBlendingEnabled = true
                    c.sourceRGBBlendFactor = .one
                    c.sourceAlphaBlendFactor = .one
                    c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                    c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                }
                states[f.name] = try base.device.makeRenderPipelineState(descriptor: d)
            }
        } catch {
            NSLog("Tact: the shader of the \(kind.rawValue) did not compile: \(error)")
            return nil
        }
        pipelines = states
    }
}

extension MTLRenderPassDescriptor {
    static func onto(_ target: MTLTexture) -> MTLRenderPassDescriptor {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        return pass
    }
}
