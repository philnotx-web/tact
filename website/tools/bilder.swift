import AVFoundation
import AppKit
// bilder: schneidet die Standbilder der Website, den Vergleich und die Studio-Fenster.
//
//   swiftc -O tools/bilder.swift -o /tmp/bilder && /tmp/bilder tools/vorher.webp <aufnahmen> media
let a = CommandLine.arguments
func jpg(_ w: Int, _ h: Int, _ to: String, _ q: Double = 0.88, _ draw: (CGContext) -> Void) {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let c = NSGraphicsContext(bitmapImageRep: rep)!; c.imageInterpolation = .high; draw(c.cgContext)
  try! rep.representation(using: .jpeg, properties: [.compressionFactor: q])!.write(to: URL(fileURLWithPath: a[3] + "/" + to + ".jpg"))
}
func frame(_ f: String, _ t: Double) -> CGImage {
  let g = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: "\(a[2])/\(f).mov")))
  g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
  return try! g.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 6000), actualTime: nil)
}
// macOS: 16:10 auf 16:9. Die Menüleiste bleibt oben, darunter fehlt ein Streifen Himmel.
let v = NSImage(contentsOfFile: a[1])!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let bar = 33
jpg(2000, 1125, "vorher") { c in
  c.draw(v.cropping(to: CGRect(x: 0, y: 125 + bar, width: 2000, height: 1125 - bar))!, in: CGRect(x: 0, y: 0, width: 2000, height: 1125 - bar))
  c.draw(v.cropping(to: CGRect(x: 0, y: 0, width: 2000, height: bar))!, in: CGRect(x: 0, y: 1125 - bar, width: 2000, height: bar))
}
jpg(2560, 1440, "nachher") { $0.draw(frame("start", 1.5), in: CGRect(x: 0, y: 0, width: 2560, height: 1440)) }
// Das Fenster des Studios, genau an der Kante
let r = CGRect(x: 1382, y: 532, width: 2356, height: 1634)
for (n, t) in [("dock", 1.5), ("desktop", 3.4), ("ambience", 7.0), ("look", 8.8), ("wallpaper", 14.6)] {
  jpg(1800, 1248, "s-" + n) { $0.draw(frame("ownstudio", t).cropping(to: r)!, in: CGRect(x: 0, y: 0, width: 1800, height: 1248)) }
}
