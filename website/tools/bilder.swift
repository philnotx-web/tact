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
jpg(2560, 1440, "nachher") { $0.draw(frame("layout", 1), in: CGRect(x: 0, y: 0, width: 2560, height: 1440)) }
// Das Fenster des Studios, genau an der Kante
let r = CGRect(x: 1382, y: 522, width: 2356, height: 1634)
for (n, t) in [("dock", 0.9), ("look", 16.55), ("desktop", 3.9), ("ambience", 9.6), ("wallpaper", 20.1), ("menubar", 6.7)] {
  jpg(1800, 1248, "s-" + n) { $0.draw(frame("studio", t).cropping(to: r)!, in: CGRect(x: 0, y: 0, width: 1800, height: 1248)) }
}
// Platzhalter für die Menüleiste, bis es eine Aufnahme davon gibt
jpg(1800, 1200, "f-menubar", 0.86) { $0.draw(frame("studio", 6.7).cropping(to: CGRect(x: 1160, y: 440, width: 2760, height: 1840))!, in: CGRect(x: 0, y: 0, width: 1800, height: 1200)) }
