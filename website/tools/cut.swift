// cut: schneidet aus den Rohaufnahmen von tact-capture fertige Clips für die Website.
//
//   swiftc -O tools/cut.swift -o /tmp/tact-cut && /tmp/tact-cut tools/edits.json [name …]
//
// Eine Schnittliste (JSON) beschreibt pro Clip eine Folge von Einstellungen ("shots").
// Jede Einstellung nimmt ein Stück aus einer Aufnahme und fährt die Kamera über
// Keyframes: [Sekunde in der Einstellung, Mitte x, Mitte y, Breite] in Pixeln der
// Aufnahme (oben links ist 0,0). Zwischen zwei Keyframes wird weich beschleunigt und
// gebremst. "speed" spielt schneller ab. Harte Schnitte zwischen den Einstellungen.

import AVFoundation
import CoreImage
import Foundation

struct Shot: Decodable {
    let src: String
    let at: Double
    let dur: Double
    var speed: Double?
    var keys: [[Double]]
    var ease: String?
}

struct Clip: Decodable {
    let name: String
    var width: Int?
    var height: Int?
    var fps: Int?
    var mbps: Double?
    let shots: [Shot]
}

struct EditList: Decodable {
    let source: String
    let output: String
    let clips: [Clip]
}

func fail(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }

func easeInOut(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
func easeOut(_ t: Double) -> Double { 1 - pow(1 - t, 4) }
func easeExpo(_ t: Double) -> Double { t >= 1 ? 1 : 1 - pow(2, -10 * t) }

/// Kamera zur Zeit t: Mitte und Breite, zwischen den Keyframes geglättet.
func camera(_ keys: [[Double]], _ t: Double, ease: String?) -> (Double, Double, Double) {
    guard let first = keys.first else { return (0, 0, 0) }
    if keys.count == 1 || t <= first[0] { return (first[1], first[2], first[3]) }
    for i in 1..<keys.count {
        let a = keys[i - 1], b = keys[i]
        if t <= b[0] {
            let raw = (t - a[0]) / max(0.0001, b[0] - a[0])
            let e: Double
            switch ease {
            case "out": e = easeOut(raw)
            case "expo": e = easeExpo(raw)
            case "linear": e = raw
            default: e = easeInOut(raw)
            }
            // Breite geometrisch, damit ein Zoom gleichmäßig wirkt.
            let w = a[3] * pow(b[3] / a[3], e)
            return (a[1] + (b[1] - a[1]) * e, a[2] + (b[2] - a[2]) * e, w)
        }
    }
    let last = keys[keys.count - 1]
    return (last[1], last[2], last[3])
}

final class SourceReader {
    let reader: AVAssetReader
    let output: AVAssetReaderTrackOutput
    var current: CVPixelBuffer?
    var currentTime = -Double.infinity
    var pending: CMSampleBuffer?

    init(url: URL, from: Double) throws {
        let asset = AVURLAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first else { fail("kein Video in \(url.path)") }
        reader = try AVAssetReader(asset: asset)
        let start = max(0, from - 3)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), duration: .positiveInfinity)
        output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        reader.startReading()
    }

    /// Das letzte Bild, das zur Zeit t schon zu sehen war (Aufnahmen haben keine feste Bildrate).
    func frame(at t: Double) -> CVPixelBuffer? {
        while true {
            if pending == nil { pending = output.copyNextSampleBuffer() }
            guard let next = pending else { break }
            let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(next))
            if pts <= t + 0.0005 || current == nil {
                if let buffer = CMSampleBufferGetImageBuffer(next) { current = buffer; currentTime = pts }
                pending = nil
                if pts > t { break }
            } else {
                break
            }
        }
        return current
    }
}

let args = CommandLine.arguments
guard args.count >= 2 else { fail("cut <edits.json> [clip …]") }
let listURL = URL(fileURLWithPath: args[1])
let base = listURL.deletingLastPathComponent()
let list: EditList
do { list = try JSONDecoder().decode(EditList.self, from: Data(contentsOf: listURL)) } catch { fail("Schnittliste: \(error)") }
let only = Set(args.dropFirst(2))
let sourceDir = URL(fileURLWithPath: list.source, relativeTo: base)
let outputDir = URL(fileURLWithPath: list.output, relativeTo: base)
try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let context = CIContext(options: [.cacheIntermediates: false, .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
let space = CGColorSpace(name: CGColorSpace.sRGB)!

for clip in list.clips where only.isEmpty || only.contains(clip.name) {
    let W = clip.width ?? 1920, H = clip.height ?? 1080, fps = clip.fps ?? 60
    let url = outputDir.appendingPathComponent(clip.name + ".mp4")
    try? FileManager.default.removeItem(at: url)
    let writer = try! AVAssetWriter(outputURL: url, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: W, AVVideoHeightKey: H,
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: (clip.mbps ?? 6) * 1_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoMaxKeyFrameIntervalKey: fps,
        ],
    ])
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H,
        kCVPixelBufferMetalCompatibilityKey as String: true,
    ])
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    var frameIndex = 0
    let began = Date()
    for shot in clip.shots {
        let src = sourceDir.appendingPathComponent(shot.src)
        let reader = try! SourceReader(url: src, from: shot.at)
        let speed = shot.speed ?? 1
        let frames = max(1, Int((shot.dur * Double(fps)).rounded()))
        for k in 0..<frames { autoreleasepool {
            let local = Double(k) / Double(fps)
            guard let buffer = reader.frame(at: shot.at + local * speed) else { return }
            let image = CIImage(cvPixelBuffer: buffer)
            let sw = image.extent.width, sh = image.extent.height
            var (cx, cy, cw) = camera(shot.keys, local, ease: shot.ease)
            var ch = cw * Double(H) / Double(W)
            // Nie über den Rand der Aufnahme hinaus.
            if cw > sw { cw = sw; ch = cw * Double(H) / Double(W) }
            if ch > sh { ch = sh; cw = ch * Double(W) / Double(H) }
            cx = min(max(cx, cw / 2), sw - cw / 2)
            cy = min(max(cy, ch / 2), sh - ch / 2)
            // CoreImage zählt von unten.
            let x0 = cx - cw / 2, y0 = (sh - cy) - ch / 2
            let s = Double(W) / cw
            let placed = image
                .transformed(by: CGAffineTransform(translationX: -x0, y: -y0).concatenating(CGAffineTransform(scaleX: s, y: s)))
                .cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.002) }
            var out: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &out)
            guard let out else { fail("kein Puffer") }
            context.render(placed, to: out, bounds: CGRect(x: 0, y: 0, width: W, height: H), colorSpace: space)
            adaptor.append(out, withPresentationTime: CMTime(value: CMTimeValue(frameIndex), timescale: CMTimeScale(fps)))
            frameIndex += 1
        } }
        reader.reader.cancelReading()
        context.clearCaches()
    }
    input.markAsFinished()
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    done.wait()
    if writer.status != .completed { fail("\(clip.name): \(writer.error.map { "\($0)" } ?? "Fehler")") }
    let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    print(String(format: "✓ %@  %.1f s, %d×%d, %.1f MB, %.0f s Rechenzeit", clip.name, Double(frameIndex) / Double(fps), W, H, Double(size) / 1e6, Date().timeIntervalSince(began)))
}
