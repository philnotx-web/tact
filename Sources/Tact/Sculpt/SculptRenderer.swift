import Accelerate
import CoreGraphics
import Foundation
import Metal
import QuartzCore
import simd

/// What a body is made of.
enum SculptMaterial: String, Codable, CaseIterable, Identifiable {
    case nacre, porcelain, metal, glass, jelly, clay

    var id: String { rawValue }
    var title: String {
        switch self {
        case .nacre: return "Pearl"
        case .porcelain: return "Porcelain"
        case .metal: return "Metal"
        case .glass: return "Glass"
        case .jelly: return "Jelly"
        case .clay: return "Clay"
        }
    }

    var index: Float { Float(Self.allCases.firstIndex(of: self)!) }

    /// Roughness that suits it.
    var roughness: Float {
        switch self {
        case .nacre: return 0.30
        case .porcelain: return 0.10
        case .metal: return 0.08
        case .glass: return 0.10
        case .jelly: return 0.10
        case .clay: return 0.8
        }
    }
}

/// The skin of a body: material, one or two colours, how it catches the light.
struct SculptLook: Equatable, Hashable {
    var material: SculptMaterial = .nacre
    /// sRGB.
    var colorA = SIMD3<Float>(0.96, 0.95, 0.94)
    var colorB = SIMD3<Float>(0.96, 0.95, 0.94)
    /// Radians; 0 runs from left to right, π/2 from top to bottom.
    var angle: Float = .pi / 2
    var roughness: Float?
    /// How strongly the skin plays in colours.
    var film: Float = 1
    var opacity: Float = 1
    /// How much the shadow on the wallpaper shows.
    var shadow: Float = 1

    static func linear(_ c: SIMD3<Float>) -> SIMD3<Float> { SIMD3(pow(c.x, 2.2), pow(c.y, 2.2), pow(c.z, 2.2)) }
}

/// Matches `U` in the shader.
struct SculptUniforms {
    var view = SIMD4<Float>(), inst = SIMD4<Float>()
    var r0 = SIMD4<Float>(1, 0, 0, 0), r1 = SIMD4<Float>(0, 1, 0, 0), r2 = SIMD4<Float>(0, 0, 1, 0)
    var light = SIMD4<Float>(), tintA = SIMD4<Float>(), tintB = SIMD4<Float>()
    var mat = SIMD4<Float>(), field = SIMD4<Float>(), wall = SIMD4<Float>(), span = SIMD4<Float>(), extra = SIMD4<Float>()

    mutating func set(_ look: SculptLook) {
        tintA = SIMD4(SculptLook.linear(look.colorA), tintA.w)
        tintB = SIMD4(SculptLook.linear(look.colorB), look.angle)
        mat = SIMD4(look.material.index, look.roughness ?? look.material.roughness, look.film, look.opacity)
    }

    mutating func turn(_ m: simd_float3x3) {
        let t = m.transpose
        r0 = SIMD4(t.columns.0, 0); r1 = SIMD4(t.columns.1, 0); r2 = SIMD4(t.columns.2, 0)
    }

    /// Where the light comes from: up on the left, unless the pointer moves it.
    static func key(_ shift: SIMD2<Float> = .zero) -> SIMD4<Float> {
        SIMD4(simd_normalize(SIMD3(-0.46 + shift.x * 0.5, 0.66 + shift.y * 0.4, 0.60)), 1.9)
    }
}

/// Turn left/right (yaw), nod (pitch) and lean (roll), in radians.
func sculptTurn(yaw: Float, pitch: Float, roll: Float = 0) -> simd_float3x3 {
    let y = simd_float3x3(simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)))
    let x = simd_float3x3(simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0)))
    let z = simd_float3x3(simd_quatf(angle: roll, axis: SIMD3(0, 0, 1)))
    return x * y * z
}

/// One relief in a picture: a field and how it stands.
struct SculptPiece {
    var field: MTLTexture
    var halfExtent: SIMD2<Float>
    var top: Float
    /// Middle in points, first row on top; points per unit.
    var center: SIMD2<Float>
    var scale: Float
    /// Height over the plane against the balloon's own.
    var depth: Float = 1
    var turn = matrix_identity_float3x3
    var art: MTLTexture?
    var artAmount: Float = 0
    var opacity: Float = 1
}

/// The Metal side: compiled once, shared by everything.
final class SculptEngine {
    static let shared = SculptEngine()

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let relief: MTLRenderPipelineState, shadow: MTLRenderPipelineState
    private let form: MTLRenderPipelineState, slab: MTLRenderPipelineState
    let blank: MTLTexture
    static let format = MTLPixelFormat.bgra8Unorm

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        do {
            let library = try device.makeLibrary(source: SculptShader.source, options: nil)
            func pipeline(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = library.makeFunction(name: vertex)
                d.fragmentFunction = library.makeFunction(name: fragment)
                let c = d.colorAttachments[0]!
                c.pixelFormat = Self.format
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: d)
            }
            relief = try pipeline("reliefVertex", "reliefFragment")
            shadow = try pipeline("reliefVertex", "shadowFragment")
            form = try pipeline("formVertex", "formFragment")
            slab = try pipeline("formVertex", "slabFragment")
        } catch {
            NSLog("Tact: the 3D shader did not compile: \(error)")
            return nil
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: 1, height: 1, mipmapped: false)
        d.usage = .shaderRead
        blank = device.makeTexture(descriptor: d)!
        var grey: UInt32 = 0xFF404040
        blank.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &grey, bytesPerRow: 4)
    }

    // MARK: Textures

    /// `fine` keeps full precision, for large bodies that mirror the studio.
    func texture(_ field: SculptField, fine: Bool = true) -> MTLTexture? {
        let full = fine && device.supports32BitFloatFiltering
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: full ? .rgba32Float : .rgba16Float, width: field.width, height: field.height, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        if !full {
            var half = [UInt16](repeating: 0, count: field.width * field.height * 4)
            let ok = field.texels.withUnsafeBytes { from in
                half.withUnsafeMutableBytes { to -> Bool in
                    var a = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: from.baseAddress!), height: vImagePixelCount(field.height), width: vImagePixelCount(field.width * 4), rowBytes: field.width * 16)
                    var b = vImage_Buffer(data: to.baseAddress!, height: vImagePixelCount(field.height), width: vImagePixelCount(field.width * 4), rowBytes: field.width * 8)
                    return vImageConvert_PlanarFtoPlanar16F(&a, &b, 0) == kvImageNoError
                }
            }
            guard ok else { return nil }
            t.replace(region: MTLRegionMake2D(0, 0, field.width, field.height), mipmapLevel: 0, withBytes: half, bytesPerRow: field.width * 8)
            return t
        }
        field.texels.withUnsafeBytes {
            t.replace(region: MTLRegionMake2D(0, 0, field.width, field.height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: field.width * 16)
        }
        return t
    }

    func texture(_ image: CGImage, longest: Int = 2048, mipmapped: Bool = false) -> MTLTexture? {
        let k = min(1, CGFloat(longest) / CGFloat(max(image.width, image.height)))
        let w = max(1, Int(CGFloat(image.width) * k)), h = max(1, Int(CGFloat(image.height) * k))
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: w, height: h, mipmapped: mipmapped)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: context.data!, bytesPerRow: w * 4)
        if mipmapped, let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: t)
            blit.endEncoding()
            buffer.commit()
        }
        return t
    }

    // MARK: Drawing

    enum Subject {
        case pieces([SculptPiece])
        /// A free form: middle and points per unit are in the uniforms.
        case form
        case slab
    }

    private func encode(_ subject: Subject, _ base: SculptUniforms, wall: MTLTexture?, to target: MTLTexture, in buffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        func draw(_ state: MTLRenderPipelineState, _ u: SculptUniforms, field: MTLTexture? = nil, art: MTLTexture? = nil) {
            var u = u
            encoder.setRenderPipelineState(state)
            encoder.setVertexBytes(&u, length: MemoryLayout<SculptUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<SculptUniforms>.stride, index: 0)
            encoder.setFragmentTexture(field ?? blank, index: 0)
            encoder.setFragmentTexture(art ?? blank, index: 1)
            encoder.setFragmentTexture(wall ?? blank, index: 2)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        switch subject {
        case .form: draw(form, base)
        case .slab: draw(slab, base)
        case .pieces(let pieces):
            let all = pieces.map { piece -> (SculptPiece, SculptUniforms) in
                var u = base
                u.inst = SIMD4(piece.center.x, piece.center.y, piece.scale, piece.depth)
                u.field = SIMD4(piece.halfExtent.x, piece.halfExtent.y, piece.top, 0.16)
                u.tintA.w = piece.artAmount
                u.mat.w *= piece.opacity
                u.turn(piece.turn)
                return (piece, u)
            }
            if base.extra.w > 0 { for (piece, u) in all { draw(shadow, u, field: piece.field) } }
            for (piece, u) in all { draw(relief, u, field: piece.field, art: piece.art) }
        }
        encoder.endEncoding()
    }

    /// One frame for the screen. `pixels` is the size of the picture.
    struct Frame {
        var subject: Subject
        var uniforms: SculptUniforms
        var wall: MTLTexture?
        var pixels: CGSize = .zero
    }

    /// Draws straight onto the screen; false when the screen takes no picture. Waits for
    /// the screen, up to a second behind other windows, so never on the main thread.
    func present(_ frame: Frame, on layer: CAMetalLayer) -> Bool {
        dispatchPrecondition(condition: .notOnQueue(.main))
        if layer.drawableSize != frame.pixels { layer.drawableSize = frame.pixels }
        guard let drawable = layer.nextDrawable(), let buffer = queue.makeCommandBuffer() else { return false }
        encode(frame.subject, frame.uniforms, wall: frame.wall, to: drawable.texture, in: buffer)
        buffer.present(drawable)
        buffer.commit()
        return true
    }

    /// Draws a still picture and waits for it: for pictures that are made once and kept.
    func image(_ subject: Subject, _ uniforms: SculptUniforms, wall: MTLTexture? = nil, width: Int, height: Int) -> CGImage? {
        guard let (target, buffer) = draft(subject, uniforms, wall: wall, width: width, height: height) else { return nil }
        buffer.commit()
        buffer.waitUntilCompleted()
        return Self.read(target)
    }

    /// Draws a picture without holding anyone up, for everything that moves.
    func picture(_ subject: Subject, _ uniforms: SculptUniforms, wall: MTLTexture? = nil, width: Int, height: Int) async -> CGImage? {
        guard let (target, buffer) = draft(subject, uniforms, wall: wall, width: width, height: height) else { return nil }
        return await withCheckedContinuation { waiting in
            buffer.addCompletedHandler { _ in waiting.resume(returning: Self.read(target)) }
            buffer.commit()
        }
    }

    private func draft(_ subject: Subject, _ uniforms: SculptUniforms, wall: MTLTexture?, width: Int, height: Int) -> (MTLTexture, MTLCommandBuffer)? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: max(1, width), height: max(1, height), mipmapped: false)
        d.usage = [.renderTarget]
        d.storageMode = .shared
        guard let target = device.makeTexture(descriptor: d), let buffer = queue.makeCommandBuffer() else { return nil }
        encode(subject, uniforms, wall: wall, to: target, in: buffer)
        return (target, buffer)
    }

    private static func read(_ target: MTLTexture) -> CGImage? {
        let width = target.width, height = target.height, row = width * 4
        var data = Data(count: row * height)
        data.withUnsafeMutableBytes {
            target.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
