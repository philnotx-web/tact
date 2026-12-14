import AppKit

// MARK: - Pets for the habitat
//
// Small animals seen the way old role-playing games show them: the ground from
// above, the animal from the front or the side, so it can look at you.
// Every frame is 16 × 16, drawn by hand.
//   K body   D shade   C chest, face, belly   E eyes   N nose, cheeks, inner ears
//   O one accent (collar, beak, antenna light)   X dark detail

enum PetKind: String, Codable, CaseIterable, Identifiable {
    case cat, dog, bunny, chick, claude

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cat: return "Cat"
        case .dog: return "Dog"
        case .bunny: return "Bunny"
        case .chick: return "Chick"
        case .claude: return "Claude"
        }
    }

    /// Floats instead of walking.
    var hovers: Bool { self == .claude }

    func palette(coat: CatCoat) -> [Character: UInt32] {
        switch self {
        case .cat:
            let p = coat.palette
            return ["K": p.fur, "D": p.shade, "C": p.chest, "E": p.eye, "N": p.nose, "O": p.nose, "X": 0x111111, "R": p.rim]
        case .dog:
            return ["K": 0xD9833B, "D": 0xA65E27, "C": 0xF7E6CB, "E": 0x1C1C1C, "N": 0x2B1B14, "O": 0xD8343A, "X": 0x1C1C1C, "R": 0xF0A865]
        case .bunny:
            return ["K": 0xE8E3DA, "D": 0xC4BCAF, "C": 0xFFFFFF, "E": 0x2B2B2B, "N": 0xF0A0B2, "O": 0xF0A0B2, "X": 0x2B2B2B, "R": 0xFFFFFF]
        case .chick:
            return ["K": 0xFFD34A, "D": 0xE5AE27, "C": 0xFFF1A6, "E": 0x222222, "N": 0xF7A3A0, "O": 0xF08A24, "X": 0x222222, "R": 0xFFF4C2]
        case .claude:
            return ["K": 0xD97757, "D": 0xAE5538, "C": 0xF5ECDF, "E": 0x2A1D17, "N": 0xF0A184, "O": 0xFFD36E, "X": 0x6E3A28, "R": 0xF2A487]
        }
    }
}

enum PetFrame: String, CaseIterable {
    /// Facing you.
    case front, frontStep
    /// Facing right (flipped for left).
    case side, sideStep
    case sleep
}

enum PetSprites {
    static let size = 16

    static func rows(_ pet: PetKind, _ frame: PetFrame) -> [String] {
        switch pet {
        case .cat: return cat[frame]!
        case .dog: return dog[frame]!
        case .bunny: return bunny[frame]!
        case .chick: return chick[frame]!
        case .claude: return claude[frame]!
        }
    }

    // MARK: Cat

    private static let catFront = [
        "................",
        "...K.......K....",
        "...KK.....KK....",
        "...KNK...KNK....",
        "...KKKKKKKKK....",
        "..KKKKKKKKKKK...",
        "..KKEKKKKKEKK...",
        "..KKEKKKKKEKK...",
        "..KKKKKNKKKKK...",
        "...KKKCCCKKK....",
        "....KKCCCKK.....",
        "...KKKCCCKKK....",
        "...KKDCCCDKK....",
        "...KKDCCCDKK.KK.",
        "...KKDKKKDKKKK..",
        "...KCCKKKCCK...."
    ]

    private static let cat: [PetFrame: [String]] = [
        .front: catFront,
        .frontStep: Array(catFront.dropFirst()) + ["................"],
        .side: [
            "................",
            "................",
            "................",
            "...........K.K..",
            "...........KKKK.",
            "K.........KKKEKK",
            "K.........KKKKKN",
            ".K....KKKKKKKKK.",
            ".KK.KKKKKKKKKKK.",
            "..KKKKKKKKKKKKK.",
            "...KKKKKKKKKKKK.",
            "...KKKKKKKKKKK..",
            "...KK.KK..KK.KK.",
            "...KK.DD..DD.KK.",
            "...KK.DD..DD.KK.",
            "...CC.DD..DD.CC."
        ],
        .sideStep: [
            "................",
            "................",
            "................",
            "...........K.K..",
            "...........KKKK.",
            ".K........KKKEKK",
            "K.........KKKKKN",
            "K.....KKKKKKKKK.",
            ".KK.KKKKKKKKKKK.",
            "..KKKKKKKKKKKKK.",
            "...KKKKKKKKKKKK.",
            "...KKKKKKKKKKK..",
            "..KK..KDD.DKK.KK",
            ".KK....DD.DD...K",
            ".KK...DD...DD..K",
            ".CC...DD...DD..C"
        ],
        .sleep: [
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "....K..K........",
            "...KKKKKKKKK....",
            "..KKKKKKKKKKKK..",
            "..KDDKDDKKKKKKK.",
            "..KKKNKKKKKKKKK.",
            "..KCCCKKKKKKKKK.",
            "...KKKKKKKKKKDD.",
            "....DDDDDDDDDD..",
            "................"
        ]
    ]

    // MARK: Dog (a little shiba)

    private static let dogFront = [
        "................",
        "..KK........KK..",
        "..KNK......KNK..",
        "..KNKK....KKNK..",
        "..KKKKKKKKKKKK..",
        "..KKKKKKKKKKKK..",
        "..KKEKKKKKKEKK..",
        "..KCEKKKKKKECK..",
        "..CCCCCXXCCCCC..",
        "...CCCCCCCCCC...",
        "....OOOOOOOO....",
        "....KKCCCCKK....",
        "...KKKCCCCKKK...",
        "...KKDCCCCDKK...",
        "...KKDCCCCDKK.K.",
        "...KCCKKKKCCKKK."
    ]

    private static let dog: [PetFrame: [String]] = [
        .front: dogFront,
        .frontStep: Array(dogFront.dropFirst()) + ["................"],
        .side: [
            "................",
            "................",
            "...........KK...",
            "...........KNK..",
            "..........KKKKK.",
            "..K.......KKEKKK",
            ".KK.......KKKCCX",
            ".KK.......OOCCC.",
            "..K...KKKKOKKC..",
            "..KKKKKKKKKKKK..",
            "...KKKKKKKKKKK..",
            "...KKKKKKKKKKC..",
            "...KKCCCCCCCKC..",
            "...KK.DD..DD.KK.",
            "...KK.DD..DD.KK.",
            "...CC.DD..DD.CC."
        ],
        .sideStep: [
            "................",
            "................",
            "...........KK...",
            "...........KNK..",
            "..........KKKKK.",
            ".K........KKEKKK",
            "KK........KKKCCX",
            "KK........OOCCC.",
            ".K....KKKKOKKC..",
            "..KKKKKKKKKKKK..",
            "...KKKKKKKKKKK..",
            "...KKKKKKKKKKC..",
            "..KKKCCCCCCCKCK.",
            ".KK...DD.DD...KK",
            ".KK..DD...DD..KK",
            ".CC..DD...DD..CC"
        ],
        .sleep: [
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "...KK....KK.....",
            "..KKKKKKKKKKK...",
            "..KKKKKKKKKKKKK.",
            "..KDDKKDDKKKKKKK",
            "..KCCCXCCCKKKKKK",
            "..KCCCCCCOKKKKKK",
            "...KKKKKKOKKKKK.",
            "....KKKKKKKKKK..",
            "................"
        ]
    ]

    // MARK: Bunny

    private static let bunnyFront = [
        "....KK....KK....",
        "....KN....NK....",
        "....KN....NK....",
        "....KN....NK....",
        "....KK....KK....",
        "...KKKKKKKKKK...",
        "..KKKKKKKKKKKK..",
        "..KKEKKKKKKEKK..",
        "..KKEKKKKKKEKK..",
        "..KNKKKNNKKKNK..",
        "...KKKKCCKKKK...",
        "....KKCCCCKK....",
        "...KKCCCCCCKK...",
        "...KKCCCCCCKK...",
        "...KDKCCCCKDK...",
        "...KCCKKKKCCK..."
    ]

    private static let bunny: [PetFrame: [String]] = [
        .front: bunnyFront,
        .frontStep: Array(bunnyFront.dropFirst()) + ["................"],
        .side: [
            "................",
            ".........KK.....",
            "........KNNK....",
            "........KNNK....",
            ".........KNK....",
            ".........KKKK...",
            "........KKKKKK..",
            "........KKKEKKK.",
            "........KKKKKKN.",
            "...KKKKKKKKKKK..",
            "..CKKKKKKKKKKK..",
            ".CCKKKKKKKKKK...",
            "..KKKKKKKKKKK...",
            "..KKKKKKKKKKCC..",
            "..KKKKKKKDDCC...",
            "..CCCCCC..DCC..."
        ],
        .sideStep: [
            "................",
            "................",
            ".........KK.....",
            "........KNNK....",
            "........KNNK....",
            ".........KNK....",
            "........KKKKK...",
            "........KKKKKK..",
            "........KKKEKKK.",
            "...KKKKKKKKKKKN.",
            "..CKKKKKKKKKKK..",
            ".CCKKKKKKKKKK...",
            "..KKKKKKKKKKK...",
            "...KKKKKKKKKKCC.",
            "..CCCC....DDCC..",
            ".CCC.......DC..."
        ],
        .sleep: [
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "..........KK....",
            "....KKKKKKNNKK..",
            "...KKKKKKKKKNNK.",
            "..KKKKKKKKKKKKK.",
            ".CKKKKKKKDDKKKK.",
            "CCKKKKKKKKKKKNK.",
            ".KKKKKKKKKKKKK..",
            "..CCCCCCCCCCC...",
            "................"
        ]
    ]

    // MARK: Chick

    private static let chickFront = [
        "................",
        "................",
        "................",
        ".......KK.......",
        "......KKK.......",
        ".....KKKKKK.....",
        "....KKKKKKKK....",
        "....KEKKKKEK....",
        "....KKKOOKKK....",
        "...KNKKOOKKNK...",
        "...DKKKKKKKKD...",
        "..DDKKCCCCKKDD..",
        "...DKKCCCCKKD...",
        "....KKKKKKKK....",
        ".....KKKKKK.....",
        "......O..O......"
    ]

    private static let chick: [PetFrame: [String]] = [
        .front: chickFront,
        .frontStep: Array(chickFront.dropFirst()) + [".....OO..OO....."],
        .side: [
            "................",
            "................",
            "................",
            "........KK......",
            ".......KKKK.....",
            "......KKKKKK....",
            "......KKKKEKO...",
            "......KKKKKKOO..",
            "..K..KKKKKKN....",
            "..KKKKKDDDKK....",
            "..KKKKDDDDKK....",
            "...KKKKDDKKK....",
            "...KKKKKKKC.....",
            "....KKKKKK......",
            "......O.O.......",
            ".....OO.OO......"
        ],
        .sideStep: [
            "................",
            "................",
            "................",
            "................",
            "........KK......",
            ".......KKKK.....",
            "......KKKKKK....",
            "......KKKKEKO...",
            "..K...KKKKKKOO..",
            "..KKKKKKKKKN....",
            "..KKKKKDDDKK....",
            "..KKKKDDDDKK....",
            "...KKKKDDKKK....",
            "....KKKKKKC.....",
            ".....O...O......",
            "....OO..OO......"
        ],
        .sleep: [
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            "................",
            ".......KK.......",
            ".....KKKKKK.....",
            "....KKKKKKKK....",
            "....KDDKKDDK....",
            "...DKKKOOKKKD...",
            "...DDKKKKKKDD...",
            "....KKKKKKKK....",
            "................"
        ]
    ]

    // MARK: Claude, a small bot that hovers

    private static let claudeFront = [
        ".......O........",
        ".......X........",
        ".......X........",
        "...KKKKKKKKKK...",
        "..KKKKKKKKKKKK..",
        "..KCCCCCCCCCCK..",
        "..KCCECCCCECCK..",
        "..KCCECCCCECCK..",
        "..KCNCCCCCCNCK..",
        "..KCCCCEECCCCK..",
        "..KKKKKKKKKKKK..",
        ".DKKKKKKKKKKKKD.",
        ".DKKKKOOKKKKKKD.",
        "..KKKKKKKKKKKK..",
        "...DDDDDDDDDD...",
        "................"
    ]

    private static let claude: [PetFrame: [String]] = [
        .front: claudeFront,
        .frontStep: claudeFront.map { $0.replacingOccurrences(of: "O", with: "N") },
        .side: [
            "........O.......",
            "........X.......",
            "........X.......",
            "....KKKKKKKKK...",
            "...KKKKKKKKKKK..",
            "...KKKKKKKKCCC..",
            "...KKKKKKKKCEC..",
            "...KKKKKKKKCEC..",
            "...KKKKKKKKCCN..",
            "...KKKKKKKKCCC..",
            "...KKKKKKKKKKK..",
            "..DKKKKKKKKKKK..",
            "..DKKKKKKKKKKD..",
            "...KKKKKKKKKK...",
            "....DDDDDDDDD...",
            "................"
        ],
        .sideStep: [
            "........N.......",
            "........X.......",
            "........X.......",
            "....KKKKKKKKK...",
            "...KKKKKKKKKKK..",
            "...KKKKKKKKCCC..",
            "...KKKKKKKKCEC..",
            "...KKKKKKKKCEC..",
            "...KKKKKKKKCCN..",
            "...KKKKKKKKCCC..",
            "...KKKKKKKKKKK..",
            "..DKKKKKKKKKKK..",
            "..DKKKKKKKKKKD..",
            "...KKKKKKKKKK...",
            "....DDDDDDDDD...",
            "................"
        ],
        .sleep: [
            "................",
            "................",
            "................",
            "................",
            ".......X........",
            ".......X........",
            "...KKKKKKKKKK...",
            "..KKKKKKKKKKKK..",
            "..KCCCCCCCCCCK..",
            "..KCDDCCCCDDCK..",
            "..KCCCCCCCCCCK..",
            "..KCCCCXXCCCCK..",
            "..KKKKKKKKKKKK..",
            ".DKKKKKKKKKKKKD.",
            "..DDDDDDDDDDDD..",
            "................"
        ]
    ]

    /// Little things that float up: a heart and a z.
    static let heart = [".N.N.", "NNNNN", "NNNNN", ".NNN.", "..N.."]
    static let zee = ["RRRR", "..R.", ".R..", "RRRR"]
}

/// Turns the letter grids into small images with an outline and a rim of light.
@MainActor
enum PixelArt {
    private static var cache: [String: CGImage] = [:]

    static func pet(_ pet: PetKind, _ frame: PetFrame, coat: CatCoat, blink: Bool, flipped: Bool) -> CGImage? {
        let key = "\(pet.rawValue)|\(frame.rawValue)|\(coat.rawValue)|\(blink)|\(flipped)"
        if let image = cache[key] { return image }
        var colors = pet.palette(coat: coat)
        if blink { colors["E"] = colors["D"] }
        let image = render(PetSprites.rows(pet, frame), colors: colors, outline: true, flipped: flipped)
        cache[key] = image
        return image
    }

    static func particle(_ rows: [String], color: UInt32) -> CGImage? {
        let key = "particle|\(rows.joined())|\(color)"
        if let image = cache[key] { return image }
        let image = render(rows, colors: ["N": color, "R": color], outline: false, flipped: false)
        cache[key] = image
        return image
    }

    /// Letters map to colors; "." is empty. With `outline`, a dark one-pixel edge goes
    /// around everything, and top edges of the body (K) catch the rim color (R).
    static func render(_ rows: [String], colors: [Character: UInt32], outline: Bool, flipped: Bool) -> CGImage? {
        let h = rows.count
        let w = rows.map(\.count).max() ?? 0
        let margin = outline ? 1 : 0
        let width = w + margin * 2, height = h + margin * 2
        var grid = [[(UInt32, Double)?]](repeating: [(UInt32, Double)?](repeating: nil, count: width), count: height)
        var body = [[Bool]](repeating: [Bool](repeating: false, count: width), count: height)
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() {
                guard let color = colors[c] else { continue }
                let px = (flipped ? (w - 1 - x) : x) + margin
                grid[y + margin][px] = (color, 1)
                body[y + margin][px] = c == "K"
            }
        }
        if outline {
            if let rim = colors["R"] {
                var lit = grid
                for y in 1..<height {
                    for x in 0..<width where body[y][x] && grid[y - 1][x] == nil {
                        lit[y][x] = (rim, 1)
                    }
                }
                grid = lit
            }
            var outlined = grid
            for y in 0..<height {
                for x in 0..<width where grid[y][x] == nil {
                    let touches = [(0, -1), (0, 1), (-1, 0), (1, 0)].contains { dx, dy in
                        let nx = x + dx, ny = y + dy
                        return nx >= 0 && ny >= 0 && nx < width && ny < height && grid[ny][nx] != nil
                    }
                    if touches { outlined[y][x] = (0x14100E, 0.6) }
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
                context.setFillColor(CGColor(srgbRed: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                                             blue: Double(rgb & 0xFF) / 255, alpha: alpha))
                context.fill(CGRect(x: x, y: height - 1 - y, width: 1, height: 1))
            }
        }
        return context.makeImage()
    }
}
