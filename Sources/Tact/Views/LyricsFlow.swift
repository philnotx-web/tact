import AppKit
import SwiftUI

/// Lyrics the way Apple Music shows them: the line being sung stands out, the others wait
/// dimmed and out of focus, and they move up one after the other when the next line begins.
/// Nothing moves in between.
struct LyricsFlow: View {
    let lines: [LyricLine]
    /// The line being sung; nil before the first.
    let index: Int?
    /// During a pause: how many of the three dots are lit.
    var dots = 0
    let typeface: FontChoice
    let size: CGFloat
    /// Where the line being sung begins, as a part of the height.
    let start: CGFloat
    /// Fades out at the top and bottom over this part of the height.
    var edge: CGFloat = 0.18
    /// Changes at once, without moving.
    var still = false
    /// A click on a line, to play from there.
    let onPick: (LyricLine) -> Void

    /// Scrolled by hand: all lines come into focus, and after a moment the song leads again.
    @State private var scrolled: CGFloat = 0
    @State private var browsing = false
    /// The wheel is turning: the lines follow at once.
    @State private var turning = false
    @State private var backToSong: Task<Void, Never>?

    /// Space between two lines, in rows.
    private static let gap: CGFloat = 0.85

    var body: some View {
        GeometryReader { geo in
            let plan = Plan(lines: lines, active: index, width: geo.size.width, font: typeface.nsFont(size: size, weight: .bold))
            let base = geo.size.height * start - (index.map { plan.tops[$0] } ?? 0) + scrolled
            LyricsStage(scene: scene(plan, base: base, in: geo.size), colour: .white)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    let hit = lines.last { !$0.isPause && base + plan.tops[$0.id] - plan.row * Self.gap / 2 <= point.y }
                    guard let hit, point.y <= base + plan.tops[hit.id] + plan.heights[hit.id] + plan.row * Self.gap / 2 else { return }
                    onPick(hit)
                    if browsing { endBrowsing() }
                }
                .overlay {
                    WheelReader { delta in
                        let top = index.map { plan.tops[$0] } ?? 0
                        scroll(delta, from: min(0, top - plan.length + geo.size.height * 0.4), to: top)
                    }
                }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(index.flatMap { lines.indices.contains($0) ? lines[$0].text : nil } ?? "Lyrics"))
    }

    private func scene(_ plan: Plan, base: CGFloat, in room: CGSize) -> LyricsStage.Scene {
        let active = index ?? -1
        let items = lines.compactMap { line -> LyricsStage.Item? in
            let y = base + plan.tops[line.id], height = plan.heights[line.id]
            // More than what is seen, so that lines slide in rather than pop up.
            guard y > -room.height * 0.5 - height, y < room.height * 1.4 else { return nil }
            let away = line.id - active, sung = away == 0
            if line.isPause {
                return LyricsStage.Item(line: line, size: size, y: y, height: plan.row, opacity: sung ? 1 : 0, turn: away)
            }
            return LyricsStage.Item(line: line, size: size, y: y, height: height,
                                    opacity: sung ? 1 : browsing ? 0.55 : 0.36,
                                    soft: sung || browsing ? 0 : min(2, 0.6 + 0.35 * CGFloat(abs(away))),
                                    scale: sung ? 1 : 0.97, turn: away)
        }
        return LyricsStage.Scene(items: items, active: index, dots: dots, typeface: typeface, width: room.width,
                                 edge: edge, still: still || turning)
    }

    // MARK: Scrolling

    private func scroll(_ delta: CGFloat, from low: CGFloat, to high: CGFloat) {
        // The first turn brings the lines into focus, the next ones move them along.
        turning = browsing
        browsing = true
        scrolled = min(max(scrolled + delta, low), high)
        backToSong?.cancel()
        backToSong = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            endBrowsing()
        }
    }

    private func endBrowsing() {
        backToSong?.cancel()
        backToSong = nil
        turning = false
        browsing = false
        scrolled = 0
    }

    /// How tall every line is at this width, and where it begins.
    private struct Plan {
        var tops: [CGFloat] = []
        var heights: [CGFloat] = []
        var length: CGFloat = 0
        let row: CGFloat

        init(lines: [LyricLine], active: Int?, width: CGFloat, font: NSFont) {
            row = LyricsInk.row(font)
            var y: CGFloat = 0
            for line in lines {
                // A pause takes up room only while it lasts.
                let open = !line.isPause || line.id == active
                let height = line.isPause ? (open ? row : 0) : LyricsInk.height(line.text, width: width, font: font)
                tops.append(y)
                heights.append(height)
                y += height + (open ? row * LyricsFlow.gap : 0)
            }
            length = y
        }
    }
}

/// Lyrics in a tile of the Dock: the line being sung, whole and as large as it fits, and
/// the next one waiting below it if there is a row left. Nothing is ever cut in half.
struct LyricsTicker: View {
    let lines: [LyricLine]
    let index: Int?
    var dots = 0
    let typeface: FontChoice
    let room: CGSize
    let side: CGFloat
    let wide: Bool
    var still = false

    /// Sizes to try, in parts of the tile, and the rows a line may take then.
    private var steps: [(size: CGFloat, rows: Int)] {
        wide ? [(0.24, 2), (0.21, 3), (0.18, 3), (0.155, 4)] : [(0.2, 3), (0.165, 4), (0.14, 5), (0.12, 6)]
    }

    var body: some View {
        LyricsStage(scene: scene)
            .frame(width: room.width, height: side)
            .accessibilityElement()
            .accessibilityLabel(Text(index.map { lines[$0].text } ?? "Lyrics"))
    }

    private var scene: LyricsStage.Scene {
        let now = index.map { lines[$0] }
        let next = lines.indices.contains((index ?? -1) + 1) ? lines[(index ?? -1) + 1] : nil
        let normal = steps[0].size * side, row = LyricsInk.row(typeface.nsFont(size: normal, weight: .bold))
        let gap = normal * 0.16
        var items: [LyricsStage.Item] = []
        var single = true
        if let now {
            if now.isPause {
                items.append(.init(line: now, size: normal, rows: 1, y: 0, height: row, opacity: 1))
            } else {
                let best = fit(now.text)
                single = best.rows == 1
                items.append(.init(line: now, size: best.size, rows: best.rows, y: 0, height: best.height, opacity: 1))
            }
        }
        if single, let next, !next.isPause {
            // As many rows as are left, the last one shortened.
            let rows = wide ? 1 : 2
            let height = min(LyricsInk.height(next.text, width: room.width, font: typeface.nsFont(size: normal, weight: .bold)), row * CGFloat(rows))
            items.append(.init(line: next, size: normal, rows: rows, y: items.isEmpty ? 0 : row + gap, height: height, opacity: 0.38, turn: 1))
        }
        // The block sits in the middle; before the first line, the one to come does.
        let length = items.last.map { $0.y + $0.height } ?? 0
        for i in items.indices { items[i].y += (side - length) / 2 }
        return LyricsStage.Scene(items: items, active: index, dots: dots, typeface: typeface, width: room.width, softness: 0,
                                 travel: side * 0.4, still: still)
    }

    /// The largest size at which the line fits; the smallest one shortens it.
    private func fit(_ text: String) -> (size: CGFloat, rows: Int, height: CGFloat) {
        for step in steps {
            let font = typeface.nsFont(size: step.size * side, weight: .bold)
            // A word wider than the tile would be broken in two.
            let longest = text.split(separator: " ").map { LyricsInk.width(String($0), font: font) }.max() ?? 0
            guard longest <= room.width else { continue }
            let height = LyricsInk.height(text, width: room.width, font: font)
            let rows = max(1, Int((height / LyricsInk.row(font)).rounded()))
            if rows <= step.rows, height <= side * 0.92 { return (step.size * side, rows, height) }
        }
        let last = steps[steps.count - 1]
        let row = LyricsInk.row(typeface.nsFont(size: last.size * side, weight: .bold))
        let rows = max(1, min(last.rows, Int(side * 0.9 / row)))
        return (last.size * side, rows, row * CGFloat(rows))
    }
}

/// Reads the scroll wheel in points and lets every click through.
private struct WheelReader: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

    func makeNSView(context: Context) -> Reader {
        let view = Reader()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ view: Reader, context: Context) { view.onScroll = onScroll }

    final class Reader: NSView {
        var onScroll: ((CGFloat) -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .scrollWheel ? super.hitTest(point) : nil
        }

        override func scrollWheel(with event: NSEvent) {
            onScroll?(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 14))
        }
    }
}

/// The colours of the cover, far out of focus: a tiny picture, made once per song.
struct LyricsBackdrop: View {
    let artwork: NSImage?
    @State private var picture: NSImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.24), Color(white: 0.12)], startPoint: .top, endPoint: .bottom)
            if let picture {
                Image(nsImage: picture)
                    .resizable()
                    .interpolation(.high)
                    .id(ObjectIdentifier(picture))
                    .transition(.opacity)
            }
        }
        .allowsHitTesting(false)
        .onAppear { picture = artwork.flatMap(Self.colours) }
        .onChange(of: artwork) { _, new in
            withAnimation(.easeInOut(duration: 0.9)) { picture = new.flatMap(Self.colours) }
        }
    }

    @MainActor private static var last: (artwork: NSImage, picture: NSImage)?

    @MainActor static func colours(of artwork: NSImage) -> NSImage? {
        if let last, last.artwork === artwork { return last.picture }
        let side = 96
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let small = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let cover = artwork.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        small.interpolationQuality = .high
        let full = CGRect(x: 0, y: 0, width: side, height: side)
        small.draw(cover, in: full)
        // The cover again, turned and enlarged, off to two corners: the colours swirl instead of repeating it.
        for (x, y, turn, scale) in [(0.95, 0.85, 2.3, 1.15), (0.1, 0.05, -1.1, 0.95)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            small.saveGState()
            small.translateBy(x: CGFloat(side) * x, y: CGFloat(side) * y)
            small.rotate(by: turn)
            small.setAlpha(0.75)
            small.draw(cover, in: CGRect(x: -CGFloat(side) * scale / 2, y: -CGFloat(side) * scale / 2, width: CGFloat(side) * scale, height: CGFloat(side) * scale))
            small.restoreGState()
        }
        guard let mixed = small.makeImage() else { return nil }
        let soft = CIImage(cgImage: mixed).clampedToExtent()
            .applyingGaussianBlur(sigma: 13)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.25, kCIInputContrastKey: 0.9, kCIInputBrightnessKey: -0.02])
            .cropped(to: full)
        // White words have to stand out, also on a white cover.
        let light = average(soft)
        let dim = min(0.8, max(0.2, 1 - 0.115 / max(light, 0.01)))
        let shade = CIImage(color: CIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: dim)).cropped(to: full)
        guard let result = CIContext().createCGImage(shade.composited(over: soft), from: full, format: .RGBA8, colorSpace: space) else { return nil }
        let picture = NSImage(cgImage: result, size: NSSize(width: side, height: side))
        last = (artwork, picture)
        return picture
    }

    private static func average(_ image: CIImage) -> CGFloat {
        let one = image.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(one, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return (0.3 * CGFloat(pixel[0]) + 0.59 * CGFloat(pixel[1]) + 0.11 * CGFloat(pixel[2])) / 255
    }
}
