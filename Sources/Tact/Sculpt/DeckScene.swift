import CoreGraphics
import Foundation
import Metal
import simd

/// The turntable's measures, in units of half the console's width, and where they lie on screen.
struct DeckPlan: Equatable {
    enum Shape: Equatable {
        /// A console of its own on the desk.
        case console
        /// Its parts stand on the widget's surface.
        case surface
        /// Only the record and the arm, for the small widget.
        case record
    }

    let shape: Shape
    let size: CGSize
    /// Around the widget, for the shadow.
    let margin: CGFloat
    let camera: StageCamera

    let back: Float, edge: Float, fascia: Float, height: Float
    let record: SIMD2<Float>, radius: Float, label: Float
    let pivot: SIMD2<Float>, reach: Float
    let knob = SIMD2<Float>(0.80, 0.50)
    let knobRadius: Float = 0.092
    static let offset: Float = -0.40
    static let recordTop: Float = 0.086

    init(shape: Shape, size: CGSize, margin: CGFloat, picture: Bool = false) {
        self.shape = shape
        self.size = size
        self.margin = margin
        var camera = StageCamera()
        let w = Float(size.width), h = Float(size.height), m = Float(margin)
        switch shape {
        case .console, .surface:
            camera.tilt = shape == .console ? 0.60 : 0.16
            back = shape == .console ? 1.03 : 0.93
            edge = shape == .console ? 0.79 : 0.71
            fascia = 0.335
            height = fascia * sin(camera.tilt) + 0.085
            radius = shape == .console ? 0.735 : 0.70
            record = SIMD2(-0.175, (edge - back) / 2 - 0.01)
            pivot = SIMD2(0.785, -back + 0.30)
            camera.distance = 12
            camera.scale = w * (shape == .console ? 0.475 : 0.468)
        case .record:
            camera.tilt = 0.30
            back = 1; edge = 1; fascia = 0; height = 0
            radius = 0.80
            record = SIMD2(-0.10, 0.05)
            pivot = SIMD2(0.80, -0.70)
            camera.distance = 10
            camera.scale = w * 0.455
        }
        label = radius * 0.345
        let span = simd_length(record - pivot)
        reach = span - radius * 0.27
        // The model in the middle of the widget.
        camera.center = SIMD2(m + w / 2, m + h / 2)
        if shape != .record {
            let top = camera.project(SIMD3(0, 0, -back)).point.y
            let drop = shape == .console ? fascia * sin(camera.tilt) + 0.06 : fascia * sin(camera.tilt)
            let low = camera.project(SIMD3(0, -drop, edge + fascia * cos(camera.tilt))).point.y
            camera.center.y += m + h / 2 - Float(top + low) / 2
        }
        self.camera = camera
    }

    // MARK: Arm

    /// Where the needle is for an arm angle (0 points right, turning towards you).
    func needle(at angle: Float) -> SIMD2<Float> {
        let a = reach * 0.80, b = reach * 0.20
        return pivot + SIMD2(a * cos(angle) + b * cos(angle + -Self.offset * -1), a * sin(angle) + b * sin(angle + -Self.offset * -1))
    }

    var restAngle: Float { .pi / 2 + (shape == .record ? 0.02 : 0.05) }

    /// The angle that puts the needle `groove` away from the middle of the record.
    func angle(forGroove groove: Float) -> Float {
        func distance(_ angle: Float) -> Float { simd_length(needle(at: angle) - record) }
        var closest = restAngle, best = distance(restAngle)
        for step in 1...120 {
            let a = restAngle + Float(step) / 120 * 1.6
            let d = distance(a)
            if d < best { best = d; closest = a }
        }
        var low = restAngle, high = closest
        for _ in 0..<30 {
            let mid = (low + high) / 2
            if distance(mid) > groove { low = mid } else { high = mid }
        }
        return (low + high) / 2
    }

    func playAngle(progress: Double) -> Float {
        let p = Float(min(max(progress, 0), 1))
        return angle(forGroove: radius * (0.94 - (0.94 - 0.43) * p))
    }

    // MARK: Front

    /// How large a unit on the sloping front is on screen: it faces you, so nothing is bent there.
    var frontScale: CGFloat { camera.project(SIMD3(0, 0, edge)).zoom * CGFloat(camera.scale) }
    var frontTop: CGPoint { camera.project(SIMD3(0, 0, edge)).point }

    /// Middle and half size on the front, in units: the three keys and the display.
    var keys: [SIMD4<Float>] {
        let y = fascia * 0.50, h: Float = 0.094
        return [SIMD4(-0.765, y, 0.128, h), SIMD4(-0.515, y, 0.092, h), SIMD4(-0.300, y, 0.092, h)]
    }
    var glass: SIMD4<Float> { SIMD4(0.352, fascia * 0.50, 0.538, 0.108) }

    /// A part of the front as a rectangle in the view.
    func frame(_ r: SIMD4<Float>) -> CGRect {
        let s = frontScale, o = frontTop
        return CGRect(x: o.x + CGFloat(r.x - r.z) * s, y: o.y + CGFloat(r.y - r.w) * s, width: CGFloat(r.z * 2) * s, height: CGFloat(r.w * 2) * s)
    }

    /// Lays a flat picture on the record: from its own points, measured from the middle, to the view.
    func recordTransform(diameter: CGFloat, over units: Float) -> (m11: CGFloat, m21: CGFloat, m22: CGFloat, m24: CGFloat, m41: CGFloat, m42: CGFloat, m44: CGFloat) {
        let k = units * 2 / Float(diameter)
        let c = SIMD3(record.x, Self.recordTop, record.y) - camera.target
        let up = camera.up, eye = camera.eye, d = camera.distance, f = d * camera.scale
        // w = d - (c + k v z)·eye, x = f (c.x + k u) + cx w, y = -f (c + k v z)·up + cy w
        let w0 = d - simd_dot(c, eye), wv = -k * eye.z
        let y0 = -f * simd_dot(c, up), yv = -f * k * up.z
        return (CGFloat(f * k), CGFloat(camera.center.x * wv), CGFloat(yv + camera.center.y * wv), CGFloat(wv),
                CGFloat(f * c.x + camera.center.x * w0), CGFloat(y0 + camera.center.y * w0), CGFloat(w0))
    }
}

/// How the turntable stands right now.
struct DeckPose: Equatable {
    var arm: Float
    /// 0 on the record, 1 lifted.
    var lift: Float = 0
    var volume: Float = 0.5
    /// How far each key is pressed.
    var pressed = SIMD3<Float>(0, 0, 0)
}

struct DeckFinish: Equatable {
    /// 0 graphite, 1 prism, 2 light.
    var index: Float = 0
    /// Linear colour of the cartridge and the lit ticks.
    var spot = SIMD3<Float>(1.0, 0.12, 0.01)
    var picture = false
}

enum DeckScene {
    static func uniforms(_ plan: DeckPlan, _ pose: DeckPose, _ finish: DeckFinish, scale: Float, moving: Bool = false) -> StageUniforms {
        var u = StageUniforms()
        u.view = SIMD4(Float(plan.size.width + plan.margin * 2), Float(plan.size.height + plan.margin * 2), scale, moving ? (scale > 1.5 ? 2 : 4) : 8)
        plan.camera.apply(to: &u)
        u.key = SIMD4(simd_normalize(SIMD3(-0.52, 0.86, -0.42)), 1.9)
        u.spot = SIMD4(finish.spot, 0)
        u.a = SIMD4(pose.arm, pose.lift, pose.volume, 0)
        u.b = SIMD4(finish.index, plan.shape == .console ? 1 : 0, finish.picture ? 1 : 0, plan.shape == .record ? 1 : 0)
        u.c = SIMD4(pose.pressed, 0)
        u.d = SIMD4(plan.record.x, plan.record.y, plan.radius, plan.label)
        u.e = SIMD4(plan.pivot.x, plan.pivot.y, plan.reach, DeckPlan.offset)
        u.f = SIMD4(plan.back, plan.edge, plan.fascia, plan.height)
        let rest = plan.pivot.x + cos(plan.restAngle) * plan.reach * 0.60
        u.g = SIMD4(plan.knob.x, plan.knob.y, plan.knobRadius, rest)
        let keys = plan.keys
        u.key0 = keys[0]; u.key1 = keys[1]; u.key2 = keys[2]; u.glass = plan.glass
        return u
    }

    static func subject(_ u: StageUniforms) -> SculptEngine.Subject? {
        guard let state = StageEngine.ready(.deck)?["deckFragment"] else { return nil }
        return .stage { buffer, target in
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: .onto(target)) else { return }
            var u = u
            encoder.setRenderPipelineState(state)
            encoder.setVertexBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<StageUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
        }
    }
}
