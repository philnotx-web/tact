import AppKit
import SwiftUI
import CoreImage
import Vision

/// The wallpaper exactly as it lies on each screen, for things drawn on the desktop:
/// a frosted copy for Liquid Glass (desktop widgets refract what is really behind
/// them) and the picture's subject cut out by Vision, so the wallpaper clock can sit
/// behind it like the clock on an iPhone lock screen.
@MainActor
final class DesktopBackdrop: ObservableObject {
    static let shared = DesktopBackdrop()

    struct Layer {
        /// The screen, in screen points.
        let frame: NSRect
        /// Blurred, brighter and more saturated: the inside of the glass.
        let frost: CGImage
        /// The wallpaper itself at up to 2560 pixels, for what refracts it sharply.
        var picture: CGImage?
        /// The subject of the picture on a clear background, if Vision found one.
        var subject: CGImage?
    }

    @Published private(set) var layers: [Layer] = []

    private var keys: [String] = []
    private var timer: Timer?
    private var working = false

    private init() {}

    func start() {
        guard timer == nil else { return }
        refresh()
        // Changing the wallpaper sends no notification; looking every few seconds costs nothing.
        timer = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard !PowerState.shared.reduced else { return }
                self?.refresh()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(force: true) }
        }
    }

    /// The layer of the screen a rect (in screen points) is on.
    func layer(for rect: NSRect) -> Layer? {
        layers.first { $0.frame.contains(NSPoint(x: rect.midX, y: rect.midY)) } ?? layers.first
    }

    struct Request: Sendable {
        let url: URL
        let frame: NSRect
        let scale: CGFloat
        let scaling: Int
        let clipping: Bool
        let fill: [CGFloat]
        var key: String { "\(url.path)|\(frame)|\(scale)|\(scaling)|\(clipping)" }
    }

    func refresh(force: Bool = false) {
        guard !working else { return }
        let requests: [Request] = NSScreen.screens.compactMap { screen in
            guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
            let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
            let scaling = (options[.imageScaling] as? NSNumber)?.intValue ?? Int(NSImageScaling.scaleProportionallyUpOrDown.rawValue)
            let clipping = (options[.allowClipping] as? NSNumber)?.boolValue ?? true
            let color = (options[.fillColor] as? NSColor)?.usingColorSpace(.sRGB)
            let fill: [CGFloat] = color.map { [$0.redComponent, $0.greenComponent, $0.blueComponent] } ?? [0, 0, 0]
            return Request(url: url, frame: screen.frame, scale: screen.backingScaleFactor, scaling: scaling, clipping: clipping, fill: fill)
        }
        let newKeys = requests.map(\.key)
        guard force || newKeys != keys else { return }
        keys = newKeys
        working = true
        Task.detached(priority: .utility) {
            let made = requests.compactMap { Self.make($0) }
            await MainActor.run {
                self.layers = made
                self.working = false
            }
        }
    }

    // MARK: Making a layer

    nonisolated static func make(_ request: Request) -> Layer? {
        guard let source = CGImageSourceCreateWithURL(request.url as CFURL, nil) else { return nil }
        let pixelSize = CGSize(width: request.frame.width * request.scale, height: request.frame.height * request.scale)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(max(pixelSize.width, pixelSize.height) * 1.6),
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let screen = place(picture, in: pixelSize, request: request) else { return nil }
        guard let frost = frost(screen, scale: request.scale) else { return nil }
        return Layer(frame: request.frame, frost: frost, picture: reduced(screen), subject: subject(of: screen))
    }

    /// Draws the picture the way macOS does on this screen: fill, fit, stretch or centered.
    nonisolated private static func place(_ picture: CGImage, in size: CGSize, request: Request) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(srgbRed: request.fill[0], green: request.fill[1], blue: request.fill[2], alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.interpolationQuality = .high
        let w = CGFloat(picture.width), h = CGFloat(picture.height)
        var rect: CGRect
        switch NSImageScaling(rawValue: UInt(request.scaling)) {
        case .scaleAxesIndependently:
            rect = CGRect(origin: .zero, size: size)
        case .scaleNone:
            // Center: the picture at its own size (in points).
            let drawn = CGSize(width: w * request.scale / max(request.scale, 1), height: h * request.scale / max(request.scale, 1))
            rect = CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
        default:
            let factor = request.clipping ? max(size.width / w, size.height / h) : min(size.width / w, size.height / h)
            let drawn = CGSize(width: w * factor, height: h * factor)
            rect = CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2, width: drawn.width, height: drawn.height)
        }
        context.draw(picture, in: rect)
        return context.makeImage()
    }

    nonisolated private static func reduced(_ image: CGImage) -> CGImage? {
        let k = min(1, 2560 / CGFloat(max(image.width, image.height)))
        guard k < 1 else { return image }
        let w = Int(CGFloat(image.width) * k), h = Int(CGFloat(image.height) * k)
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }

    /// The inside of the glass, after vitrine: blurred, saturated, a touch brighter.
    nonisolated private static func frost(_ image: CGImage, scale: CGFloat) -> CGImage? {
        let input = CIImage(cgImage: image)
        let shrink: CGFloat = 0.25
        let small = input.transformed(by: CGAffineTransform(scaleX: shrink, y: shrink))
        let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: Double(22 * scale * shrink))
        let colored = blurred.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: 1.6,
            kCIInputBrightnessKey: 0.04,
            kCIInputContrastKey: 1.08
        ])
        return CIContext().createCGImage(colored.cropped(to: small.extent), from: small.extent)
    }

    /// The picture's subject, if there is one, on a clear background.
    nonisolated private static func subject(of image: CGImage) -> CGImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }
            let masked = try observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler,
                                                             croppedToInstancesExtent: false)
            let ci = CIImage(cvPixelBuffer: masked)
            return CIContext().createCGImage(ci, from: ci.extent)
        } catch {
            return nil
        }
    }
}

/// Where a desktop widget's body is on screen, so its glass can show what lies behind it.
private struct BackdropRectKey: EnvironmentKey {
    static let defaultValue: NSRect? = nil
}

extension EnvironmentValues {
    var backdropRect: NSRect? {
        get { self[BackdropRectKey.self] }
        set { self[BackdropRectKey.self] = newValue }
    }
}

/// A screen-sized picture placed so that the part behind `rect` shows in this view.
struct ScreenAligned: View {
    let image: CGImage
    /// The screen the picture covers, in screen points.
    let screen: NSRect
    /// This view on screen, in screen points.
    let rect: NSRect

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .frame(width: screen.width, height: screen.height)
            .offset(x: screen.minX - rect.minX, y: rect.maxY - screen.maxY)
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .clipped()
    }
}

/// Liquid Glass after vitrine: what lies behind, magnified a little, frosted, brighter
/// and more saturated; a white veil, a sheen, a soft inner band along the edge and a
/// rim that catches the light at the top left and the bottom right.
struct LiquidGlass<S: InsettableShape>: View {
    let shape: S
    @Environment(\.backdropRect) private var rect
    @ObservedObject private var backdrop = DesktopBackdrop.shared

    var body: some View {
        ZStack {
            if let rect, let layer = backdrop.layer(for: rect) {
                ScreenAligned(image: layer.frost, screen: layer.frame, rect: rect)
                    .scaleEffect(1.08)
            } else {
                // Not on the desktop (the Dock, a card): the real blur of what is behind.
                VisualEffectBackground(material: .hudWindow)
            }
            Color.white.opacity(0.1)
            LinearGradient(stops: [
                .init(color: Color.white.opacity(0.22), location: 0),
                .init(color: Color.white.opacity(0.04), location: 0.5),
                .init(color: Color.white.opacity(0.1), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            shape.strokeBorder(Color.white.opacity(0.3), lineWidth: 7)
                .blur(radius: 3)
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                LinearGradient(stops: [
                    .init(color: Color.white.opacity(0.9), location: 0),
                    .init(color: Color.white.opacity(0.18), location: 0.3),
                    .init(color: Color.white.opacity(0.08), location: 0.7),
                    .init(color: Color.white.opacity(0.6), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 1.2
            )
        }
    }
}
