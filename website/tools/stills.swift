// stills: Standbilder aus den 5K-Aufnahmen für die Website.
//
//   swiftc -O tools/stills.swift -o /tmp/tact-stills && /tmp/tact-stills tools/stills.txt
//
// Jede Zeile von stills.txt: Aufnahme Sekunde MitteX MitteY Breite Seitenverhältnis Name
// (Pixel der Aufnahme, oben links 0,0). Ergebnis: media/<Name>.jpg, höchstens 1800 px breit.

import AVFoundation
import AppKit

let args = CommandLine.arguments
let list = URL(fileURLWithPath: args[1])
let base = list.deletingLastPathComponent()
let source = base.appendingPathComponent("../../build/captures/v2")
let output = base.appendingPathComponent("../media")

for line in try! String(contentsOf: list, encoding: .utf8).split(separator: "\n") {
    let p = line.split(separator: " ").map(String.init)
    guard p.count == 7, !p[0].hasPrefix("#") else { continue }
    autoreleasepool {
        let asset = AVURLAsset(url: source.appendingPathComponent(p[0] + ".mov"))
        let gen = AVAssetImageGenerator(asset: asset)
        gen.requestedTimeToleranceBefore = .zero
        gen.requestedTimeToleranceAfter = .zero
        guard let frame = try? gen.copyCGImage(at: CMTime(seconds: Double(p[1])!, preferredTimescale: 600), actualTime: nil) else {
            print("✗", p[6]); return
        }
        let cx = Double(p[2])!, cy = Double(p[3])!
        var w = Double(p[4])!
        var h = w / Double(p[5])!
        w = min(w, Double(frame.width)); h = min(h, Double(frame.height))
        let x = min(max(cx - w / 2, 0), Double(frame.width) - w)
        let y = min(max(cy - h / 2, 0), Double(frame.height) - h)
        let cut = frame.cropping(to: CGRect(x: x, y: y, width: w, height: h))!
        let outW = Int(min(1800, w)), outH = Int(Double(outW) * h / w)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: outW, pixelsHigh: outH, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        NSGraphicsContext.current?.cgContext.draw(cut, in: CGRect(x: 0, y: 0, width: outW, height: outH))
        NSGraphicsContext.restoreGraphicsState()
        let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86])!
        try! data.write(to: output.appendingPathComponent(p[6] + ".jpg"))
        print("✓", p[6], outW, "×", outH)
    }
}
