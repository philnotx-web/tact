// bilder: schneidet die Standbilder der Website aus den 5K-Aufnahmen.
//
//   swiftc -O tools/bilder.swift -o /tmp/bilder && /tmp/bilder <aufnahmen> media
//
// Jede Zeile: Bild, Aufnahme, Sekunde, Ausschnitt in 5K-Pixeln (x y b h), Breite des Bildes.
import AVFoundation
import AppKit

var liste: [(String, String, Double, [Double], Double)] = [
    ("hell", "hero", 1.9, [0, 0, 5120, 2880], 2400),
    ("dunkel", "desk", 0.6, [0, 0, 5120, 2880], 2400),
    ("k-musik", "hero", 2.35, [60, 800, 860, 484], 1040),
    ("k-claude", "cards", 16.2, [3522, 2180, 640, 640], 640),
]
let fenster: [Double] = [1300, 460, 2520, 1740]
for (name, t, b) in [("dock", 0.9, 1600.0), ("look", 16.55, 1600), ("desktop", 3.9, 1000), ("ambience", 9.6, 1000), ("wallpaper", 20.1, 1000), ("menubar", 6.7, 1000)] {
    liste.append(("s-" + name, "studio", t, fenster, b))
}
for (name, t) in [("macos", 2.45), ("keys", 4.22), ("ember", 5.93), ("kraft", 7.63), ("pearl", 11.25), ("gallery", 13.06), ("atelier", 14.78),
                  ("daylight", 16.55), ("vitrine", 20.07), ("aero", 21.79), ("shelf", 23.55), ("lcd", 25.32), ("ghost", 27.12), ("abalone", 30.71),
                  ("prism", 32.52), ("showroom", 34.31), ("glyph", 36.04), ("cyber", 37.75), ("nightfall", 39.56), ("obsidian", 41.3)] {
    liste.append(("l-" + name, "looks", t, [720, 1640, 3680, 1240], 2000))
    liste.append(("t-" + name, "looks", t, [2590, 2570, 440, 290], 264))
}

let args = CommandLine.arguments
guard args.count > 2 else { print("bilder <aufnahmen> <ziel> [bild …]"); exit(1) }
let nur = Set(args.dropFirst(3))
for (name, film, t, r, breite) in liste where nur.isEmpty || nur.contains(name) {
    let g = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: "\(args[1])/\(film).mov")))
    g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
    let bild = try g.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 6000), actualTime: nil)
    let teil = bild.cropping(to: CGRect(x: r[0], y: r[1], width: r[2], height: r[3]))!
    let hoehe = r[3] * breite / r[2]
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(breite), pixelsHigh: Int(hoehe), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let c = NSGraphicsContext(bitmapImageRep: rep)!
    c.imageInterpolation = .high
    c.cgContext.draw(teil, in: CGRect(x: 0, y: 0, width: breite, height: hoehe))
    try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86])!.write(to: URL(fileURLWithPath: "\(args[2])/\(name).jpg"))
}
