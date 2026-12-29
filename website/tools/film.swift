// film: rechnet aus den 5K-Aufnahmen die fertigen Clips für die Website.
//
//   swiftc -O tools/film.swift -o /tmp/film
//   /tmp/film <clip.json> <aufnahmen-ordner> <ziel ohne endung> [--probe sekunde,…]
//
// regie.py hat die Kamera schon für jedes Bild ausgerechnet. Hier wird nur noch belichtet:
// Der Verschluss steht einen Teil des Bildes offen, in dieser Zeit wandert die Kamera weiter,
// und das ergibt die Bewegungsunschärfe. Außerhalb der Aufnahme wird gespiegelt, damit
// schnelle Schwenks über den Rand hinausdürfen.

import AVFoundation
import AppKit
import Metal
import VideoToolbox

struct Layer: Decodable {
    let s: Int          // Aufnahme
    let t: Double       // Sekunde in der Aufnahme
    let a: [Float]      // Kamera beim Öffnen: Mitte x, Mitte y, Breite (5K-Pixel), Drehung
    let b: [Float]      // Kamera beim Schließen
    let o: Float        // Deckkraft
}
struct Flicken: Decodable {
    let auf, aus: String    // Aufnahme, die einen Flicken bekommt, und Aufnahme, aus der er kommt
    let t: Double           // Sekunde in der zweiten
    let r: [Int]            // x, y, Breite, Höhe (5K-Pixel), in beiden an derselben Stelle
    let inhalt: Inhalt?     // was aus `auf` am linken Rand des Flickens wieder erscheint
    struct Inhalt: Decodable { let t: Double, x, breite: Int }
}
struct Clip: Decodable {
    let flicken: [Flicken]?
    let sources: [String]
    let fps: Int
    let frames: [[Layer]]
    let ratio: Double?  // Breite durch Höhe, sonst 16:9
    let width: Int?     // nur eine Größe, H.264
    let hevc: Int?      // Breite der HEVC-Fassung, sonst 2560
    let h264: Int?      // Breite der H.264-Fassung, sonst 1920
}
func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }

let args = CommandLine.arguments
guard args.count >= 4 else { fail("film <clip.json> <aufnahmen> <ziel>") }
let clip: Clip
do { clip = try JSONDecoder().decode(Clip.self, from: Data(contentsOf: URL(fileURLWithPath: args[1]))) } catch { fail("\(error)") }
let folder = URL(fileURLWithPath: args[2]), target = args[3]
var probes: [Int]?
if let i = args.firstIndex(of: "--probe") { probes = args[i + 1].split(separator: ",").map { Int((Double($0)! * Double(clip.fps)).rounded()) } }

let shader = """
#include <metal_stdlib>
using namespace metal;
struct U { float4 a, b; float2 src; float2 out; float opacity; int samples; };
// Gleichmäßiges Rauschen, damit die Teilbilder der Unschärfe nicht als Streifen zu sehen sind.
static float ign(float2 p) { return fract(52.9829189 * fract(dot(p, float2(0.06711056, 0.00583715)))); }
kernel void expose(texture2d<float, access::sample> src [[texture(0)]],
                   texture2d<float, access::read_write> acc [[texture(1)]],
                   constant U &u [[buffer(0)]], uint2 g [[thread_position_in_grid]]) {
    constexpr sampler s(filter::linear, mip_filter::linear, address::mirrored_repeat, max_anisotropy(4));
    if (g.x >= uint(u.out.x) || g.y >= uint(u.out.y)) return;
    float2 p = (float2(g) + 0.5 - u.out * 0.5) / u.out.x;
    float jitter = ign(float2(g));
    float3 sum = 0;
    for (int i = 0; i < u.samples; i++) {
        float k = (float(i) + jitter) / float(u.samples);
        float4 c = mix(u.a, u.b, k);
        float cs = cos(c.w), sn = sin(c.w);
        float2 q = float2(p.x * cs - p.y * sn, p.x * sn + p.y * cs) * c.z + c.xy;
        float lod = max(0.0, log2(c.z / u.out.x) - 0.35);
        float3 v = src.sample(s, q / u.src, level(lod)).rgb;
        sum += v * v;                       // in Licht mitteln, nicht in Zahlenwerten
    }
    float3 v = sum / float(u.samples);
    float3 old = acc.read(g).rgb;
    acc.write(float4(mix(old, v, u.opacity), 1), g);
}
kernel void develop(texture2d<float, access::read> acc [[texture(0)]],
                    texture2d<float, access::write> out [[texture(1)]], uint2 g [[thread_position_in_grid]]) {
    if (g.x >= out.get_width() || g.y >= out.get_height()) return;
    float n = (ign(float2(g) + 17.0) - 0.5) / 255.0;   // gegen Streifen in weichen Verläufen
    out.write(float4(sqrt(acc.read(g).rgb) + n, 1), g);
}
"""
struct U { var a, b: SIMD4<Float>; var src, out: SIMD2<Float>; var opacity: Float; var samples: Int32 }

let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!
let library = try! device.makeLibrary(source: shader, options: nil)
let expose = try! device.makeComputePipelineState(function: library.makeFunction(name: "expose")!)
let develop = try! device.makeComputePipelineState(function: library.makeFunction(name: "develop")!)
var cacheRef: CVMetalTextureCache?
CVMetalTextureCacheCreate(nil, nil, device, nil, &cacheRef)
let cache = cacheRef!

func wrap(_ b: CVPixelBuffer) -> (MTLTexture, CVMetalTexture) {
    var t: CVMetalTexture?
    CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, .bgra8Unorm, CVPixelBufferGetWidth(b), CVPixelBufferGetHeight(b), 0, &t)
    return (CVMetalTextureGetTexture(t!)!, t!)
}

/// Liest eine Aufnahme vorwärts; ein Sprung öffnet sie neu.
final class Source {
    let asset: AVURLAsset, track: AVAssetTrack
    var reader: AVAssetReader?, output: AVAssetReaderTrackOutput?
    var pending: CMSampleBuffer?, shown = -1.0
    var mip: MTLTexture?
    var size = SIMD2<Float>(0, 0)
    var flicken: [(MTLTexture, [Int])] = []
    init(_ url: URL) {
        asset = AVURLAsset(url: url)
        guard let t = asset.tracks(withMediaType: .video).first else { fail("kein Video: \(url.path)") }
        track = t
    }
    func open(at t: Double) {
        reader?.cancelReading()
        let r = try! AVAssetReader(asset: asset)
        r.timeRange = CMTimeRange(start: CMTime(seconds: max(0, t - 1.2), preferredTimescale: 6000), duration: .positiveInfinity)
        let o = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferMetalCompatibilityKey as String: true])
        o.alwaysCopiesSampleData = false
        r.add(o); r.startReading()
        reader = r; output = o; pending = nil; shown = -1
    }
    /// Lädt das Bild, das zur Zeit t zu sehen war, samt Verkleinerungsstufen.
    func texture(at t: Double) -> MTLTexture {
        if reader == nil || t < shown - 0.001 || t > shown + 2.5 { open(at: t) }
        var newest: CMSampleBuffer?
        while true {
            if pending == nil { pending = output!.copyNextSampleBuffer() }
            guard let next = pending else { break }
            let pts = CMSampleBufferGetPresentationTimeStamp(next).seconds
            if pts <= t + 0.002 || (mip == nil && newest == nil) || (shown < 0 && newest == nil) { newest = next; shown = max(pts, 0); pending = nil } else { break }
        }
        if let newest, let image = CMSampleBufferGetImageBuffer(newest) {
            let (full, keep) = wrap(image)
            if mip == nil {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: full.width, height: full.height, mipmapped: true)
                d.usage = [.shaderRead]; d.storageMode = .private
                mip = device.makeTexture(descriptor: d)
                size = SIMD2(Float(full.width), Float(full.height))
            }
            let c = queue.makeCommandBuffer()!, e = c.makeBlitCommandEncoder()!
            e.copy(from: full, sourceSlice: 0, sourceLevel: 0, sourceOrigin: .init(), sourceSize: MTLSize(width: full.width, height: full.height, depth: 1),
                   to: mip!, destinationSlice: 0, destinationLevel: 0, destinationOrigin: .init())
            for (tex, r) in flicken {
                e.copy(from: tex, sourceSlice: 0, sourceLevel: 0, sourceOrigin: .init(), sourceSize: MTLSize(width: r[2], height: r[3], depth: 1),
                       to: mip!, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: r[0], y: r[1], z: 0))
            }
            e.generateMipmaps(for: mip!)
            e.endEncoding()
            c.addCompletedHandler { _ in _ = keep }
            c.commit(); c.waitUntilCompleted()
        }
        return mip!
    }
}

/// Ein Ausschnitt als Bytes (BGRA).
func lies(_ t: MTLTexture, _ r: [Int]) -> [UInt8] {
    let b = device.makeBuffer(length: r[2] * r[3] * 4, options: .storageModeShared)!
    let c = queue.makeCommandBuffer()!, e = c.makeBlitCommandEncoder()!
    e.copy(from: t, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: r[0], y: r[1], z: 0), sourceSize: MTLSize(width: r[2], height: r[3], depth: 1),
           to: b, destinationOffset: 0, destinationBytesPerRow: r[2] * 4, destinationBytesPerImage: b.length)
    e.endEncoding(); c.commit(); c.waitUntilCompleted()
    return Array(UnsafeBufferPointer(start: b.contents().assumingMemoryBound(to: UInt8.self), count: b.length))
}
/// Der leere Hintergrund, und darauf, was an anderer Stelle zu sehen war: nur der Unterschied zum Hintergrund dort zieht um.
func flicken(_ f: Flicken) -> MTLTexture {
    let leer = Source(folder.appendingPathComponent(f.aus + ".mov")).texture(at: f.t), r = f.r
    var bild = lies(leer, r)
    if let i = f.inhalt {
        let dort = [i.x, r[1], i.breite, r[3]]
        let mit = lies(Source(folder.appendingPathComponent(f.auf + ".mov")).texture(at: i.t), dort), ohne = lies(leer, dort)
        for y in 0..<r[3] { for x in 0..<i.breite { for k in 0..<3 {
            let q = (y * i.breite + x) * 4 + k, z = (y * r[2] + x) * 4 + k
            bild[z] = UInt8(max(0, min(255, Int(bild[z]) + Int(mit[q]) - Int(ohne[q]))))
        } } }
    }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: r[2], height: r[3], mipmapped: false)
    let t = device.makeTexture(descriptor: d)!
    t.replace(region: MTLRegionMake2D(0, 0, r[2], r[3]), mipmapLevel: 0, withBytes: bild, bytesPerRow: r[2] * 4)
    return t
}

let sources = clip.sources.map { Source(folder.appendingPathComponent($0 + ".mov")) }
for f in clip.flicken ?? [] {
    guard let i = clip.sources.firstIndex(of: f.auf) else { continue }
    sources[i].flicken.append((flicken(f), f.r))
}

/// Ein Ziel: Größe und Codec.
final class Film {
    let w: Int, h: Int, writer: AVAssetWriter?, input: AVAssetWriterInput?, adaptor: AVAssetWriterInputPixelBufferAdaptor?
    let acc: MTLTexture
    let url: URL
    init(_ w: Int, _ codec: AVVideoCodecType, _ mbps: Double, _ url: URL, write: Bool) {
        self.w = w; h = Int((Double(w) / (clip.ratio ?? 16.0 / 9) / 2).rounded()) * 2; self.url = url
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private
        acc = device.makeTexture(descriptor: d)!
        guard write else { writer = nil; input = nil; adaptor = nil; return }
        try? FileManager.default.removeItem(at: url)
        writer = try! AVAssetWriter(outputURL: url, fileType: .mp4)
        writer!.shouldOptimizeForNetworkUse = true
        var comp: [String: Any] = [AVVideoAverageBitRateKey: mbps * 1e6, AVVideoExpectedSourceFrameRateKey: clip.fps, AVVideoMaxKeyFrameIntervalKey: clip.fps * 2]
        comp[AVVideoProfileLevelKey] = codec == .h264 ? AVVideoProfileLevelH264HighAutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel as String
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codec, AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: comp])
        input!.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input!, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
            kCVPixelBufferMetalCompatibilityKey as String: true])
        writer!.add(input!); writer!.startWriting(); writer!.startSession(atSourceTime: .zero)
    }
    func render(_ layers: [(MTLTexture, SIMD2<Float>, Layer)], into out: CVPixelBuffer) {
        let c = queue.makeCommandBuffer()!, e = c.makeComputeCommandEncoder()!
        let group = MTLSize(width: 16, height: 16, depth: 1), grid = MTLSize(width: (w + 15) / 16, height: (h + 15) / 16, depth: 1)
        for (i, (tex, size, l)) in layers.enumerated() {
            let a = SIMD4<Float>(l.a[0], l.a[1], l.a[2], l.a[3]), b = SIMD4<Float>(l.b[0], l.b[1], l.b[2], l.b[3])
            // Wie weit wandert ein Bildpunkt während der Belichtung? Danach richtet sich die Zahl der Teilbilder.
            let scale = Float(w) / min(a.z, b.z)
            let way = max(abs(a.x - b.x) * scale, abs(a.y - b.y) * scale) + abs(a.z / b.z - 1) * Float(w) / 2 + abs(a.w - b.w) * Float(w) / 2
            var u = U(a: a, b: b, src: size, out: SIMD2(Float(w), Float(h)), opacity: i == 0 ? 1 : l.o, samples: Int32(min(96, max(6, way * 1.1))))
            e.setComputePipelineState(expose)
            e.setTexture(tex, index: 0); e.setTexture(acc, index: 1)
            e.setBytes(&u, length: MemoryLayout<U>.stride, index: 0)
            e.dispatchThreadgroups(grid, threadsPerThreadgroup: group)
        }
        let (tex, keep) = wrap(out)
        e.setComputePipelineState(develop)
        e.setTexture(acc, index: 0); e.setTexture(tex, index: 1)
        e.dispatchThreadgroups(grid, threadsPerThreadgroup: group)
        e.endEncoding()
        c.addCompletedHandler { _ in _ = keep }
        c.commit(); c.waitUntilCompleted()
    }
}

func buffer(_ w: Int, _ h: Int) -> CVPixelBuffer {
    var b: CVPixelBuffer?
    CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, [kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &b)
    return b!
}
func save(_ b: CVPixelBuffer, _ path: String, quality: Double) {
    let ci = CIImage(cvPixelBuffer: b, options: [.colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    let ctx = CIContext()
    let rep = NSBitmapImageRep(cgImage: ctx.createCGImage(ci, from: ci.extent)!)
    try! rep.representation(using: .jpeg, properties: [.compressionFactor: quality])!.write(to: URL(fileURLWithPath: path))
}

let began = Date()
if let probes {
    let film = Film(960, .h264, 1, URL(fileURLWithPath: "/dev/null"), write: false)
    for n in probes where n < clip.frames.count {
        let out = buffer(film.w, film.h)
        film.render(clip.frames[n].map { (sources[$0.s].texture(at: $0.t), sources[$0.s].size, $0) }, into: out)
        save(out, String(format: "%@-%05d.jpg", target, n), quality: 0.85)
    }
    exit(0)
}
let env = ProcessInfo.processInfo.environment
let rate = Double(env["MBPS"] ?? "") ?? 9
// HEVC in 1440p für Safari und Chrome, H.264 in 1080p für alle anderen.
let films = clip.width.map { [Film($0, .h264, rate, URL(fileURLWithPath: target + ".mp4"), write: true)] } ?? [Film(clip.hevc ?? 2560, .hevc, rate, URL(fileURLWithPath: target + ".hevc.mp4"), write: true),
             Film(clip.h264 ?? 1920, .h264, rate * 0.8, URL(fileURLWithPath: target + ".mp4"), write: true)]
let poster = Int((Double(env["POSTER"] ?? "") ?? 0) * Double(clip.fps))
for (n, layers) in clip.frames.enumerated() {
    autoreleasepool {
        let ready = layers.map { (sources[$0.s].texture(at: $0.t), sources[$0.s].size, $0) }
        for film in films {
            while !film.input!.isReadyForMoreMediaData { usleep(1000) }
            var b: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, film.adaptor!.pixelBufferPool!, &b)
            film.render(ready, into: b!)
            film.adaptor!.append(b!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(clip.fps)))
            if n == poster, film === films.last! { save(b!, target + ".jpg", quality: 0.82) }
        }
    }
    if n % 60 == 0 { CVMetalTextureCacheFlush(cache, 0) }
}
for film in films {
    film.input!.markAsFinished()
    let done = DispatchSemaphore(value: 0)
    film.writer!.finishWriting { done.signal() }
    done.wait()
    if film.writer!.status != .completed { fail("\(film.url.lastPathComponent): \(film.writer!.error!)") }
    let size = (try? FileManager.default.attributesOfItem(atPath: film.url.path)[.size] as? Int) ?? 0
    print(String(format: "✓ %@ %.1f s, %d×%d, %.1f MB", film.url.lastPathComponent, Double(clip.frames.count) / Double(clip.fps), film.w, film.h, Double(size) / 1e6))
}
print(String(format: "  %.0f s gerechnet", Date().timeIntervalSince(began)))
