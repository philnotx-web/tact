import AppKit

// MARK: - Pixel cat
//
// Every frame drawn by hand on a 26 × 18 grid, facing right.
//   K fur   D fur in shade (the far legs)   C chest and paws   E eyes   N nose and inner ears
// An outline and a rim of light on top edges are added when a frame is rendered.

enum CatFrame: String, CaseIterable {
    case stand, walkA, walkB, sit, sitFlick, groom1, groom2, sleep1, sleep2, dangle
}

enum CatCoat: String, Codable, CaseIterable, Identifiable {
    case black, tuxedo, gray, ginger, white

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: return "Black"
        case .tuxedo: return "Tuxedo"
        case .gray: return "Gray"
        case .ginger: return "Ginger"
        case .white: return "White"
        }
    }

    fileprivate struct Palette {
        var fur: UInt32, shade: UInt32, chest: UInt32, rim: UInt32, eye: UInt32, nose: UInt32, outline: UInt32
    }

    fileprivate var palette: Palette {
        switch self {
        case .black:
            return Palette(fur: 0x18181C, shade: 0x0C0C0F, chest: 0x18181C, rim: 0x6E6E7A, eye: 0xF2CF4E, nose: 0xD98A98, outline: 0x000000)
        case .tuxedo:
            return Palette(fur: 0x1A1A1E, shade: 0x0D0D10, chest: 0xF1EFEA, rim: 0x707080, eye: 0x9BDC6A, nose: 0xE59AA8, outline: 0x000000)
        case .gray:
            return Palette(fur: 0x8B8E97, shade: 0x6A6D76, chest: 0xC9CBD1, rim: 0xC8CBD3, eye: 0xF0C24B, nose: 0xE59AA8, outline: 0x22242A)
        case .ginger:
            return Palette(fur: 0xE08B3E, shade: 0xB4652A, chest: 0xF6D3A6, rim: 0xF8C68F, eye: 0x8EDB6A, nose: 0xE48C8C, outline: 0x3A1E0C)
        case .white:
            return Palette(fur: 0xEDEBE5, shade: 0xCCC8BF, chest: 0xFFFFFF, rim: 0xFFFFFF, eye: 0x6EC5F2, nose: 0xF0A2B2, outline: 0x4A4743)
        }
    }
}

enum CatSprites {
    static let width = 26
    static let height = 18

    private static let head: [String] = [
        "..................K....K..",
        ".................KK...KK..",
        ".................KNK.KNK..",
        "................KKKKKKKKK.",
        "................KKKKKKKKKK",
        "................KKKEKKKEKK",
        "..KK............KKKEKKKEKK",
        ".KK.............KKKKKNKKKK",
        ".K...............KKKCCKKK.",
        ".K....KKKKKKKKKKKKKCCCKK..",
        ".KK..KKKKKKKKKKKKKKKCCKK..",
        "..KKKKKKKKKKKKKKKKKKKKKK..",
        "...KKKKKKKKKKKKKKKKKKKKK..",
        "...KKKKKKKKKKKKKKKKKKKK...",
        "....KKKKKKKKKKKKKKKKKKK..."
    ]

    private static let sitBody: [String] = [
        "..........................",
        "..........................",
        "...............K....K.....",
        "..............KK...KK.....",
        "..............KNK.KNK.....",
        ".............KKKKKKKKK....",
        ".............KKKKKKKKKK...",
        ".............KKKEKKKEKK...",
        ".............KKKEKKKEKK...",
        ".............KKKKKKNKKK...",
        "..............KKKCCKKK....",
        "..........KKKKKKKCCCKK....",
        "..........KKKKKKKCCCKK....",
        ".........KKKKKKKKKCCKK....",
        ".........KKKKKKKKKKKKK...."
    ]

    static let rows: [CatFrame: [String]] = [
        .stand: head + [
            "....KK.DD.......DD.KK.....",
            "....KK.DD.......DD.KK.....",
            "....CC.DD.......DD.CC....."
        ],
        .walkA: head + [
            "....KK.DD.......DD.KK.....",
            "...KK...DD.....DD...KK....",
            "..CC.....DD...DD.....CC..."
        ],
        .walkB: head + [
            "....DD.KK.......KK.DD.....",
            "...DD...KK.....KK...DD....",
            "..DD.....CC...CC.....DD..."
        ],
        .sit: sitBody + [
            ".........KKKKKKKKK.KK.....",
            "..K......KKKKKKKKK.KK.....",
            "..KKKKKKKKKKKKKKKKCKKC...."
        ],
        .sitFlick: sitBody + [
            "..K......KKKKKKKKK.KK.....",
            ".K.......KKKKKKKKK.KK.....",
            "..KKKKKKKKKKKKKKKKCKKC...."
        ],
        .groom1: [
            "..........................",
            "..........................",
            "...............K....K.....",
            "..............KK...KK.....",
            "..............KNK.KNK.....",
            ".............KKKKKKKKK....",
            ".............KKKKKKKKKK...",
            ".............KKKDKKKDKK...",
            ".............KKKKKKKKKKK..",
            ".............KKKKKKNNKCC..",
            "..............KKKCCKKCC...",
            "............KKKKKCCCKC....",
            "..........KKKKKKKCCCKK....",
            ".........KKKKKKKKKCCKK....",
            ".........KKKKKKKKKKKKK....",
            ".........KKKKKKKKK..K.....",
            "..K......KKKKKKKKK..K.....",
            "..KKKKKKKKKKKKKKKKC.KC...."
        ],
        .groom2: [
            "..........................",
            "..........................",
            "..........................",
            "...............K....K.....",
            "..............KK...KK.....",
            "..............KNK.KNK.....",
            ".............KKKKKKKKK....",
            ".............KKKKKKKKKK...",
            ".............KKKDKKKDKK...",
            ".............KKKKKKKKKCC..",
            "..............KKKCCKKCC...",
            "............KKKKKCCCKC....",
            "..........KKKKKKKCCCKK....",
            ".........KKKKKKKKKCCKK....",
            ".........KKKKKKKKKKKKK....",
            ".........KKKKKKKKK..K.....",
            ".K.......KKKKKKKKK..K.....",
            "..KKKKKKKKKKKKKKKKC.KC...."
        ],
        .sleep1: [
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..................K...K...",
            ".................KK..KKK..",
            "........KKKKKKKKKKKKKKKK..",
            "......KKKKKKKKKKKKKKKKKKK.",
            ".....KKKKKKKKKKKKDDKKDDKK.",
            "....KKKKKKKKKKKKKKKKKKNKK.",
            "....KKKKKKKKKKKKKKKKKCCK..",
            "...DDDDDDDDDDDKKKKKKCCC..."
        ],
        .sleep2: [
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..........................",
            "..................K...K...",
            ".................KK..KKK..",
            ".........KKKKKKKKKKKKKKK..",
            ".......KKKKKKKKKKKKKKKKK..",
            "......KKKKKKKKKKKKKKKKKKK.",
            ".....KKKKKKKKKKKKDDKKDDKK.",
            "....KKKKKKKKKKKKKKKKKKNKK.",
            "....KKKKKKKKKKKKKKKKKCCK..",
            "...DDDDDDDDDDDKKKKKKCCC..."
        ],
        .dangle: [
            "..........K...K...........",
            ".........KK...KK..........",
            ".........KKKKKKK..........",
            "........KKEKKKEKK.........",
            "........KKEKKKEKK.........",
            "........KKKKNKKKK.........",
            ".........KKCCCKK..........",
            "..........KCCCK...........",
            ".........KKKCKKK..........",
            "........KKKKKKKKK.........",
            "........KKKKKKKKK.........",
            "........KKKKKKKKK.........",
            ".........KKKKKKK..........",
            "........KK.KKK.KK.........",
            "........CC..K..CC.........",
            "............K.............",
            ".............K............",
            "............KK............"
        ]
    ]

    /// Small particles: a heart and a z.
    static let heart: [String] = [
        ".NN.NN.",
        "NNNNNNN",
        "NNNNNNN",
        ".NNNNN.",
        "..NNN..",
        "...N..."
    ]
    static let zee: [String] = [
        "RRRR",
        "..R.",
        ".R..",
        "RRRR"
    ]
}

/// Renders frames to small images, cached; the screen scales them up with nearest-neighbor.
@MainActor
enum CatArt {
    private static var cache: [String: CGImage] = [:]

    static func image(_ frame: CatFrame, coat: CatCoat, blink: Bool = false, flipped: Bool = false) -> CGImage? {
        let key = "\(frame.rawValue)|\(coat.rawValue)|\(blink)|\(flipped)"
        if let image = cache[key] { return image }
        guard let rows = CatSprites.rows[frame] else { return nil }
        let image = render(rows, coat: coat, blink: blink, flipped: flipped, outline: true)
        cache[key] = image
        return image
    }

    static func particle(_ rows: [String], coat: CatCoat) -> CGImage? {
        let key = "particle|\(rows.joined())|\(coat.rawValue)"
        if let image = cache[key] { return image }
        let image = render(rows, coat: coat, blink: false, flipped: false, outline: false)
        cache[key] = image
        return image
    }

    private static func render(_ rows: [String], coat: CatCoat, blink: Bool, flipped: Bool, outline: Bool) -> CGImage? {
        let palette = coat.palette
        let h = rows.count
        let w = rows.map(\.count).max() ?? 0
        let margin = outline ? 1 : 0
        let width = w + margin * 2, height = h + margin * 2
        // Grid of colors with alpha; nil is empty.
        var grid = [[(UInt32, Double)?]](repeating: [(UInt32, Double)?](repeating: nil, count: width), count: height)
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() {
                let px = flipped ? (w - 1 - x) : x
                var color: UInt32?
                switch c {
                case "K": color = palette.fur
                case "D": color = palette.shade
                case "C": color = palette.chest
                case "E": color = blink ? palette.shade : palette.eye
                case "N": color = palette.nose
                case "R": color = palette.rim
                default: color = nil
                }
                if let color { grid[y + margin][px + margin] = (color, 1) }
            }
        }
        if outline {
            // A rim of light where fur meets the sky above it …
            var lit = grid
            for y in 1..<height {
                for x in 0..<width {
                    if let cell = grid[y][x], grid[y - 1][x] == nil, cell.0 == palette.fur {
                        lit[y][x] = (palette.rim, 1)
                    }
                }
            }
            grid = lit
            // … and a soft dark outline so it reads on any wallpaper.
            var outlined = grid
            for y in 0..<height {
                for x in 0..<width where grid[y][x] == nil {
                    let neighbors = [(0, -1), (0, 1), (-1, 0), (1, 0)].contains { dx, dy in
                        let nx = x + dx, ny = y + dy
                        return nx >= 0 && ny >= 0 && nx < width && ny < height && grid[ny][nx] != nil
                    }
                    if neighbors { outlined[y][x] = (palette.outline, 0.55) }
                }
            }
            grid = outlined
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for y in 0..<height {
            for x in 0..<width {
                guard let (rgb, alpha) = grid[y][x] else { continue }
                let r = Double((rgb >> 16) & 0xFF) / 255, g = Double((rgb >> 8) & 0xFF) / 255, b = Double(rgb & 0xFF) / 255
                context.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: alpha))
                // CoreGraphics counts rows from the bottom.
                context.fill(CGRect(x: x, y: height - 1 - y, width: 1, height: 1))
            }
        }
        return context.makeImage()
    }
}
