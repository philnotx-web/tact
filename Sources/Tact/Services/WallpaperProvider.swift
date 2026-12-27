import AppKit
import CoreImage
import ImageIO

/// Loads a downscaled copy of the current wallpaper for the editor previews.
@MainActor
final class WallpaperProvider: ObservableObject {
    static let shared = WallpaperProvider()

    @Published private(set) var image: NSImage?
    @Published private(set) var averageColor: RGBA?
    /// A small, heavily blurred copy for window backgrounds.
    @Published private(set) var blurred: NSImage?

    private var lastURL: URL?

    private init() {}

    func refresh() {
        guard let screen = BarScreen.demoDisplayID.flatMap({ id in NSScreen.screens.first { $0.displayID == id } }) ?? NSScreen.screens.first,
              let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return }
        guard url != lastURL || image == nil else { return }
        lastURL = url
        // Off the main thread: if the wallpaper sits in a protected folder, opening
        // it blocks until the user answers the macOS permission prompt.
        Task.detached(priority: .userInitiated) {
            let cgImage = Self.thumbnail(of: url)
            let average = cgImage.flatMap(Self.averageColor)
            let blurred = cgImage.flatMap(Self.blur)
            await self.apply(cgImage, average: average, blurred: blurred, from: url)
        }
    }

    private func apply(_ cgImage: CGImage?, average: RGBA?, blurred: NSImage?, from url: URL) {
        guard url == lastURL else { return }
        guard let cgImage else {
            image = nil
            return
        }
        image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
        averageColor = average
        self.blurred = blurred
    }

    private nonisolated static func blur(_ image: CGImage) -> NSImage? {
        let input = CIImage(cgImage: image)
        let scale = 320 / CGFloat(max(image.width, image.height))
        let small = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(small.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(14, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: small.extent),
              let cg = Darkroom.develop(output, small.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    private nonisolated static func thumbnail(of url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 1800,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private nonisolated static func averageColor(of image: CGImage) -> RGBA? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = context.data else { return nil }
        let pixel = data.bindMemory(to: UInt8.self, capacity: 4)
        return RGBA(Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255)
    }
}
