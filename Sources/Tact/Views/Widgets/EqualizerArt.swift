import SwiftUI
import AppKit

enum EqualizerStyle: String, Codable, CaseIterable, Identifiable {
    /// White segments on the widget's own surface.
    case glass
    /// A backlit amber LCD, like stole.cc.
    case lcd
    /// Soft rounded bars.
    case bars

    var id: String { rawValue }

    var title: String {
        switch self {
        case .glass: return "Glass"
        case .lcd: return "LCD"
        case .bars: return "Bars"
        }
    }

    var next: EqualizerStyle {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    /// Reads older names too (led → glass, mirror → bars).
    static func from(_ raw: String?) -> EqualizerStyle {
        switch raw {
        case "led": return .glass
        case "mirror": return .bars
        default: return EqualizerStyle(rawValue: raw ?? "") ?? .glass
        }
    }
}

/// The meter's own motion: instant attack, gravity on the way down, peaks that hold.
final class EqualizerMeter {
    private(set) var bands: [Double] = []
    private(set) var peaks: [Double] = []
    private var holds: [Double] = []
    private(set) var levels: [Double] = [0, 0]
    private(set) var levelPeaks: [Double] = [0, 0]
    private var levelHolds: [Double] = [0, 0]
    private var last: Date?

    var isQuiet: Bool { bands.allSatisfy { $0 < 0.01 } && peaks.allSatisfy { $0 < 0.03 } && levels.allSatisfy { $0 < 0.01 } }

    func step(raw: [Double], stereo: [Double], at date: Date) {
        let dt = min(0.1, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        if bands.count != raw.count {
            bands = raw
            peaks = raw
            holds = Array(repeating: 0, count: raw.count)
        }
        for i in raw.indices {
            bands[i] = raw[i] > bands[i] ? raw[i] : max(raw[i], bands[i] - dt * 1.8)
            if bands[i] >= peaks[i] {
                peaks[i] = bands[i]
                holds[i] = 0.55
            } else {
                holds[i] -= dt
                if holds[i] <= 0 { peaks[i] = max(0, peaks[i] - dt * 0.9) }
            }
        }
        for c in 0..<2 {
            let value = stereo[c]
            levels[c] = value > levels[c] ? value : max(value, levels[c] - dt * 1.6)
            if levels[c] >= levelPeaks[c] {
                levelPeaks[c] = levels[c]
                levelHolds[c] = 0.7
            } else {
                levelHolds[c] -= dt
                if levelHolds[c] <= 0 { levelPeaks[c] = max(0, levelPeaks[c] - dt * 0.8) }
            }
        }
    }

    /// A beat that moves like music, for when the real sound can't be heard.
    static func simulate(bands: Int, at t: Double) -> (bands: [Double], stereo: [Double]) {
        let beat = 60.0 / 132
        let phase = (t / beat).truncatingRemainder(dividingBy: 1)
        let kick = exp(-phase * 7)
        let snare = Int(t / beat) % 2 == 1 ? exp(-phase * 9) : 0
        let hat = exp(-((phase + 0.5).truncatingRemainder(dividingBy: 1)) * 16)
        var out = [Double](repeating: 0, count: bands)
        for i in 0..<bands {
            let x = Double(i) / Double(max(bands - 1, 1))
            let noise = Double.random(in: 0...1)
            var v: Double
            if x < 0.28 { v = 0.4 + 0.6 * kick * (1 - x * 1.6) + 0.06 * noise }
            else if x < 0.7 { v = 0.48 + 0.2 * sin(t * 2.3 + Double(i) * 0.8) + 0.22 * snare + 0.1 * noise }
            else { v = 0.22 + 0.45 * hat + 0.18 * snare + 0.12 * noise }
            out[i] = min(1, max(0, v - x * 0.15))
        }
        let body = 0.62 + 0.22 * kick + 0.08 * snare
        return (out, [min(1, max(0, body + Double.random(in: -0.03...0.03))), min(1, max(0, body + Double.random(in: -0.03...0.03)))])
    }
}

/// Colors for one look.
struct EqualizerPalette {
    var ink: Color
    var ghost: Color
    var peak: Color
    var label: Color

    /// The amber LCD of stole.cc.
    static let lcd: EqualizerPalette = {
        let ink = Color(red: 0.15, green: 0.07, blue: 0.01)
        return EqualizerPalette(ink: ink, ghost: ink.opacity(0.09), peak: ink, label: ink.opacity(0.75))
    }()

    /// White segments on any surface, peaks in the highlight color.
    static func glass(peak: Color) -> EqualizerPalette {
        EqualizerPalette(ink: Color.primary.opacity(0.92), ghost: Color.primary.opacity(0.065), peak: peak, label: Color.primary.opacity(0.45))
    }
}

/// The backlit amber display of stole.cc: off it is grey-green, on it glows.
struct LCDPanel: View {
    let lit: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack {
            shape.fill(Color(red: 0.70, green: 0.70, blue: 0.63))
            shape.fill(LinearGradient(colors: [Color(red: 1, green: 0.75, blue: 0.45), Color(red: 1, green: 0.61, blue: 0.24)],
                                      startPoint: .top, endPoint: .bottom))
                .opacity(lit ? 1 : 0)
            shape.fill(
                Color.clear
                    .shadow(.inner(color: Color.black.opacity(0.22), radius: 7, x: 0, y: 6))
                    .shadow(.inner(color: Color.black.opacity(0.25), radius: 0.5, x: 0, y: 0))
            )
        }
        .shadow(color: Color(red: 1, green: 0.54, blue: 0.19).opacity(lit ? 0.42 : 0), radius: 16, y: 6)
        .padding(-8)
        .animation(.easeInOut(duration: 0.6), value: lit)
    }
}

/// Draws meters, spectrum, scale and marquee into one Canvas.
struct EqualizerDrawing {
    let meter: EqualizerMeter
    let palette: EqualizerPalette
    let look: EqualizerStyle
    let segments: Int
    let meters: Bool
    let scale: Bool
    let title: String?
    let scroll: Double

    func draw(in canvas: GraphicsContext, size: CGSize) {
        var y: CGFloat = 0
        let width = size.width
        let titleHeight: CGFloat = title == nil ? 0 : 7 * DotFont.pitch
        let scaleHeight: CGFloat = scale ? 13 : 0
        if meters {
            for c in 0..<2 {
                drawLevel(c, in: canvas, rect: CGRect(x: 0, y: y, width: width, height: 6))
                y += 9
            }
            y += 6
        }
        let spectrumHeight = size.height - y - scaleHeight - (title == nil ? 0 : titleHeight + 9)
        drawSpectrum(in: canvas, rect: CGRect(x: 0, y: y, width: width, height: max(10, spectrumHeight)))
        y += max(10, spectrumHeight)
        if scale {
            drawScale(in: canvas, rect: CGRect(x: 0, y: y + 4, width: width, height: 9))
            y += scaleHeight
        }
        if let title {
            y += 9
            DotFont.draw(title, in: canvas, origin: CGPoint(x: 0, y: y), width: width, scroll: scroll,
                         ink: palette.ink, ghost: look == .lcd ? palette.ghost : Color.clear)
        }
    }

    private func drawLevel(_ channel: Int, in canvas: GraphicsContext, rect: CGRect) {
        let cells = 16
        let labelWidth: CGFloat = 11
        canvas.draw(Text(channel == 0 ? "L" : "R").font(.system(size: 7.5, weight: .heavy, design: .monospaced)).foregroundColor(palette.label),
                    at: CGPoint(x: rect.minX, y: rect.midY), anchor: .leading)
        let gap: CGFloat = 2
        let cellWidth = (rect.width - labelWidth - gap * CGFloat(cells - 1)) / CGFloat(cells)
        let lit = Int((meter.levels[channel] * Double(cells)).rounded())
        let peak = meter.levelPeaks[channel] > 0.03 ? min(cells - 1, Int(ceil(meter.levelPeaks[channel] * Double(cells))) - 1) : -1
        for i in 0..<cells {
            let cell = CGRect(x: rect.minX + labelWidth + CGFloat(i) * (cellWidth + gap), y: rect.minY, width: cellWidth, height: rect.height)
            let on = i < lit || i == peak
            canvas.fill(Path(roundedRect: cell, cornerRadius: 1), with: .color(on ? (i == peak && i >= lit ? palette.peak : palette.ink) : palette.ghost))
        }
    }

    private func drawSpectrum(in canvas: GraphicsContext, rect: CGRect) {
        let count = meter.bands.count
        guard count > 0 else { return }
        let gap: CGFloat = count > 16 ? 3 : 4
        let column = (rect.width - gap * CGFloat(count - 1)) / CGFloat(count)
        if look == .bars {
            for i in 0..<count {
                let height = max(column, rect.height * CGFloat(meter.bands[i]))
                let bar = CGRect(x: rect.minX + CGFloat(i) * (column + gap), y: rect.maxY - height, width: column, height: height)
                canvas.fill(Path(roundedRect: bar, cornerRadius: column / 2), with: .color(palette.ghost))
                canvas.fill(Path(roundedRect: bar, cornerRadius: column / 2), with: .color(palette.ink))
            }
            return
        }
        let pitch = rect.height / CGFloat(segments)
        let segment = max(1, pitch * 0.62)
        for i in 0..<count {
            let x = rect.minX + CGFloat(i) * (column + gap)
            let lit = Int((meter.bands[i] * Double(segments)).rounded())
            let peak = meter.peaks[i] > 0.03 ? min(segments - 1, Int(ceil(meter.peaks[i] * Double(segments))) - 1) : -1
            for s in 0..<segments {
                let cell = CGRect(x: x, y: rect.maxY - CGFloat(s) * pitch - segment, width: column, height: segment)
                let color: Color
                if s < lit { color = palette.ink }
                else if s == peak && peak >= lit { color = palette.peak }
                else { color = palette.ghost }
                canvas.fill(Path(roundedRect: cell, cornerRadius: 0.8), with: .color(color))
            }
        }
    }

    private func drawScale(in canvas: GraphicsContext, rect: CGRect) {
        // Where a frequency falls on the 40 Hz – 16 kHz scale.
        func x(_ hz: Double) -> CGFloat { rect.minX + rect.width * CGFloat(log(hz / 40) / log(400)) }
        let marks: [(Double, String)] = [(40, "40"), (100, "100"), (250, "250"), (1000, "1K"), (4000, "4K"), (16000, "16K")]
        for (index, mark) in marks.enumerated() {
            let anchor: UnitPoint = index == 0 ? .leading : (index == marks.count - 1 ? .trailing : .center)
            canvas.draw(Text(mark.1).font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundColor(palette.label),
                        at: CGPoint(x: x(mark.0), y: rect.midY), anchor: anchor)
        }
    }
}

/// A 5 × 7 dot font, like the character LCDs in hi-fi gear, that scrolls along.
enum DotFont {
    static let dot: CGFloat = 1.7
    static let pitch: CGFloat = 2.2

    static func draw(_ text: String, in canvas: GraphicsContext, origin: CGPoint, width: CGFloat, scroll: Double,
                     ink: Color, ghost: Color) {
        let columns = Int(width / pitch)
        let line = columnsOf("  " + text.uppercased() + "     ")
        guard !line.isEmpty else { return }
        // Short text stands still; long text runs along at 14 dots a second.
        let fits = line.count <= columns
        let offset = fits ? 0 : Int(scroll * 14) % line.count
        for c in 0..<columns {
            let bits: UInt8 = fits ? (c < line.count ? line[c] : 0) : line[(c + offset) % line.count]
            for row in 0..<7 {
                let on = bits & (1 << UInt8(6 - row)) != 0
                let rect = CGRect(x: origin.x + CGFloat(c) * pitch, y: origin.y + CGFloat(row) * pitch, width: dot, height: dot)
                if on { canvas.fill(Path(roundedRect: rect, cornerRadius: 0.4), with: .color(ink)) }
                else if ghost != .clear { canvas.fill(Path(roundedRect: rect, cornerRadius: 0.4), with: .color(ghost)) }
            }
        }
    }

    /// Each column of the text as seven bits, top row first; one empty column between letters.
    private static var cache: [String: [UInt8]] = [:]
    private static func columnsOf(_ text: String) -> [UInt8] {
        if let cached = cache[text] { return cached }
        var out: [UInt8] = []
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).uppercased()
        for ch in folded {
            let rows = glyphs[ch] ?? glyphs["?"]!
            for col in 0..<5 {
                var bits: UInt8 = 0
                for (r, row) in rows.enumerated() where row & (1 << UInt8(4 - col)) != 0 {
                    bits |= 1 << UInt8(6 - r)
                }
                out.append(bits)
            }
            out.append(0)
        }
        if cache.count > 40 { cache.removeAll() }
        cache[text] = out
        return out
    }

    private static func g(_ rows: String...) -> [UInt8] { rows.map { UInt8($0, radix: 2)! } }

    private static let glyphs: [Character: [UInt8]] = [
        "A": g("01110", "10001", "10001", "11111", "10001", "10001", "10001"),
        "B": g("11110", "10001", "10001", "11110", "10001", "10001", "11110"),
        "C": g("01110", "10001", "10000", "10000", "10000", "10001", "01110"),
        "D": g("11100", "10010", "10001", "10001", "10001", "10010", "11100"),
        "E": g("11111", "10000", "10000", "11110", "10000", "10000", "11111"),
        "F": g("11111", "10000", "10000", "11110", "10000", "10000", "10000"),
        "G": g("01110", "10001", "10000", "10111", "10001", "10001", "01111"),
        "H": g("10001", "10001", "10001", "11111", "10001", "10001", "10001"),
        "I": g("01110", "00100", "00100", "00100", "00100", "00100", "01110"),
        "J": g("00111", "00010", "00010", "00010", "00010", "10010", "01100"),
        "K": g("10001", "10010", "10100", "11000", "10100", "10010", "10001"),
        "L": g("10000", "10000", "10000", "10000", "10000", "10000", "11111"),
        "M": g("10001", "11011", "10101", "10101", "10001", "10001", "10001"),
        "N": g("10001", "10001", "11001", "10101", "10011", "10001", "10001"),
        "O": g("01110", "10001", "10001", "10001", "10001", "10001", "01110"),
        "P": g("11110", "10001", "10001", "11110", "10000", "10000", "10000"),
        "Q": g("01110", "10001", "10001", "10001", "10101", "10010", "01101"),
        "R": g("11110", "10001", "10001", "11110", "10100", "10010", "10001"),
        "S": g("01111", "10000", "10000", "01110", "00001", "00001", "11110"),
        "T": g("11111", "00100", "00100", "00100", "00100", "00100", "00100"),
        "U": g("10001", "10001", "10001", "10001", "10001", "10001", "01110"),
        "V": g("10001", "10001", "10001", "10001", "10001", "01010", "00100"),
        "W": g("10001", "10001", "10001", "10101", "10101", "10101", "01010"),
        "X": g("10001", "10001", "01010", "00100", "01010", "10001", "10001"),
        "Y": g("10001", "10001", "10001", "01010", "00100", "00100", "00100"),
        "Z": g("11111", "00001", "00010", "00100", "01000", "10000", "11111"),
        "0": g("01110", "10001", "10011", "10101", "11001", "10001", "01110"),
        "1": g("00100", "01100", "00100", "00100", "00100", "00100", "01110"),
        "2": g("01110", "10001", "00001", "00010", "00100", "01000", "11111"),
        "3": g("11111", "00010", "00100", "00010", "00001", "10001", "01110"),
        "4": g("00010", "00110", "01010", "10010", "11111", "00010", "00010"),
        "5": g("11111", "10000", "11110", "00001", "00001", "10001", "01110"),
        "6": g("00110", "01000", "10000", "11110", "10001", "10001", "01110"),
        "7": g("11111", "00001", "00010", "00100", "01000", "01000", "01000"),
        "8": g("01110", "10001", "10001", "01110", "10001", "10001", "01110"),
        "9": g("01110", "10001", "10001", "01111", "00001", "00010", "01100"),
        " ": g("00000", "00000", "00000", "00000", "00000", "00000", "00000"),
        "-": g("00000", "00000", "00000", "11111", "00000", "00000", "00000"),
        "·": g("00000", "00000", "00000", "00100", "00000", "00000", "00000"),
        ".": g("00000", "00000", "00000", "00000", "00000", "01100", "01100"),
        ",": g("00000", "00000", "00000", "00000", "01100", "00100", "01000"),
        "!": g("00100", "00100", "00100", "00100", "00100", "00000", "00100"),
        "?": g("01110", "10001", "00001", "00010", "00100", "00000", "00100"),
        ":": g("00000", "01100", "01100", "00000", "01100", "01100", "00000"),
        "'": g("01100", "00100", "01000", "00000", "00000", "00000", "00000"),
        "\u{2019}": g("01100", "00100", "01000", "00000", "00000", "00000", "00000"),
        "\"": g("01010", "01010", "01010", "00000", "00000", "00000", "00000"),
        "&": g("01100", "10010", "10100", "01000", "10101", "10010", "01101"),
        "/": g("00000", "00001", "00010", "00100", "01000", "10000", "00000"),
        "(": g("00010", "00100", "01000", "01000", "01000", "00100", "00010"),
        ")": g("01000", "00100", "00010", "00010", "00010", "00100", "01000"),
        "[": g("01110", "01000", "01000", "01000", "01000", "01000", "01110"),
        "]": g("01110", "00010", "00010", "00010", "00010", "00010", "01110"),
        "+": g("00000", "00100", "00100", "11111", "00100", "00100", "00000"),
        "#": g("01010", "01010", "11111", "01010", "11111", "01010", "01010"),
        "$": g("00100", "01111", "10100", "01110", "00101", "11110", "00100"),
        "%": g("11000", "11001", "00010", "00100", "01000", "10011", "00011"),
        "*": g("00000", "00100", "10101", "01110", "10101", "00100", "00000"),
        "_": g("00000", "00000", "00000", "00000", "00000", "00000", "11111")
    ]
}
