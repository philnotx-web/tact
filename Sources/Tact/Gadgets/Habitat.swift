import AppKit
import SwiftUI

// MARK: - Habitat
//
// A small pen seen from above: a meadow inside a wooden fence, with a basket,
// two bowls, a ball and a bush. The pets wander, sit, nap in the basket at night,
// and when the pointer comes over the pen they stop and look at you. Click one
// and it hops. Everything is drawn into one tiny picture, a few times a second.

enum HabitatScene {
    static let fence = 5

    /// The meadow, fence and props for a pen of `width` × `height` pixels.
    @MainActor
    static func image(width: Int, height: Int, withPad: Bool) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var seed: UInt64 = 0x9A55_C0DE
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        // y counts from the top, like the sprites.
        func put(_ x: Int, _ y: Int, _ rgb: UInt32, _ alpha: Double = 1) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            context.setFillColor(CGColor(srgbRed: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                                         blue: Double(rgb & 0xFF) / 255, alpha: alpha))
            context.fill(CGRect(x: x, y: height - 1 - y, width: 1, height: 1))
        }
        func draw(_ image: CGImage?, _ x: Int, _ y: Int) {
            guard let image else { return }
            context.draw(image, in: CGRect(x: x, y: height - y - image.height, width: image.width, height: image.height))
        }

        // Meadow.
        for y in 0..<height {
            for x in 0..<width {
                let r = random()
                let color: UInt32 = r < 0.68 ? 0x6DA54F : r < 0.86 ? 0x669C49 : r < 0.97 ? 0x76AE56 : 0x5D9243
                put(x, y, color)
            }
        }
        // Tufts and a few flowers.
        let inner = (minX: fence + 1, minY: fence + 2, maxX: width - fence - 2, maxY: height - fence - 2)
        for _ in 0..<(width * height / 90) {
            let x = Int(random() * Double(inner.maxX - inner.minX)) + inner.minX
            let y = Int(random() * Double(inner.maxY - inner.minY)) + inner.minY
            put(x, y, 0x89C064); put(x + 1, y - 1, 0x89C064); put(x + 2, y, 0x89C064)
        }
        for i in 0..<(width * height / 500) {
            let x = Int(random() * Double(inner.maxX - inner.minX)) + inner.minX
            let y = Int(random() * Double(inner.maxY - inner.minY)) + inner.minY
            let petal: UInt32 = [0xF6F2E6, 0xF7C6D4, 0xFFE27A][i % 3]
            put(x, y - 1, petal); put(x - 1, y, petal); put(x + 1, y, petal); put(x, y + 1, petal)
            put(x, y, 0xF2B33D)
        }
        // The fence shades the meadow along the top and the left.
        for x in fence..<(width - fence) { put(x, fence, 0x527F3B, 0.8); put(x, fence + 1, 0x527F3B, 0.4) }
        for y in fence..<(height - fence) { put(fence, y, 0x527F3B, 0.8); put(fence + 1, y, 0x527F3B, 0.4) }

        // Props.
        let wood: [Character: UInt32] = ["K": 0x9B6A3F, "D": 0x7A4F2C, "C": 0xD9705F, "N": 0xF29483, "R": 0xC48A55]
        draw(PixelArt.render(HabitatProps.basket, colors: wood, outline: true, flipped: false), fence + 3, fence + 3)
        let bowls: [Character: UInt32] = ["K": 0xA9B4BF, "D": 0x7D8893, "C": 0x5FB2E6, "N": 0xC9EBFA, "O": 0xC1613F, "X": 0x8B5A2E, "R": 0xD5DDE4]
        draw(PixelArt.render(HabitatProps.water, colors: bowls, outline: true, flipped: false), width - fence - 20, fence + 4)
        draw(PixelArt.render(HabitatProps.food, colors: bowls, outline: true, flipped: false), width - fence - 11, fence + 5)
        let bush: [Character: UInt32] = ["K": 0x3F7B35, "D": 0x2F6229, "C": 0x5E9F4C, "N": 0xD64545, "R": 0x6FB35A]
        draw(PixelArt.render(HabitatProps.bush, colors: bush, outline: true, flipped: false), width - fence - 16, height - fence - 13)
        let ball: [Character: UInt32] = ["K": 0xE0483B, "C": 0xFFFFFF, "D": 0xB33529]
        draw(PixelArt.render(HabitatProps.ball, colors: ball, outline: true, flipped: false), fence + 10, height - fence - 9)
        if withPad {
            let pad: [Character: UInt32] = ["K": 0x4A4F57, "D": 0x353940, "O": 0xFFD36E, "R": 0x6A707A]
            draw(PixelArt.render(HabitatProps.pad, colors: pad, outline: true, flipped: false), width / 2 - 5, height - fence - 8)
        }

        // The fence: a band of planks with posts, lit from the upper left.
        let plank: UInt32 = 0xB37C49, light: UInt32 = 0xD39B62, dark: UInt32 = 0x86572F, line: UInt32 = 0x3E2A1C
        for y in 0..<height {
            for x in 0..<width {
                let inBand = x < fence || y < fence || x >= width - fence || y >= height - fence
                guard inBand else { continue }
                var color = plank
                let edgeTop = y == 0 || (y == fence && x >= fence && x < width - fence)
                if y == 1 || x == 1 { color = light }
                if y == fence - 1 || x == fence - 1 || y == height - 2 || x == width - 2 { color = dark }
                if x == 0 || y == 0 || x == width - 1 || y == height - 1 { color = line }
                if edgeTop { color = line }
                // Grain.
                if color == plank, (x * 7 + y * 13) % 11 == 0 { color = 0xA87243 }
                put(x, y, color)
            }
        }
        // Inner edge of the fence.
        for x in fence..<(width - fence) { put(x, fence - 1, line); put(x, height - fence, line) }
        for y in fence..<(height - fence) { put(fence - 1, y, line); put(width - fence, y, line) }
        // Posts.
        func post(_ px: Int, _ py: Int) {
            for y in py..<(py + 6) {
                for x in px..<(px + 6) {
                    var color: UInt32 = 0x9C683A
                    if x == px || y == py || x == px + 5 || y == py + 5 { color = line }
                    else if x == px + 1 || y == py + 1 { color = 0xDCA46C }
                    else if x == px + 4 || y == py + 4 { color = 0x7C4F2B }
                    put(x, y, color)
                }
            }
        }
        var x = 0
        while x <= width - 6 { post(x, 0); post(x, height - 6); x += max(12, (width - 6) / max(1, (width - 6) / 14)) }
        post(width - 6, 0); post(width - 6, height - 6)
        var y = 0
        while y <= height - 6 { post(0, y); post(width - 6, y); y += max(12, (height - 6) / max(1, (height - 6) / 14)) }
        post(0, height - 6); post(width - 6, height - 6)
        return context.makeImage()
    }
}

enum HabitatProps {
    static let basket = [
        "..KKKKKKKKKK..",
        ".KRRRRRRRRRRK.",
        "KKCCCCCCCCCCKK",
        "KCCNNNNNNNNCCK",
        "KCCNNNNNNNNCCK",
        "KCCCCCCCCCCCCK",
        "DKKKKKKKKKKKKD",
        ".DDDDDDDDDDDD."
    ]
    static let water = [
        ".RRRRRR.",
        "KCCNNCCK",
        "KCCCCCCK",
        ".DDDDDD."
    ]
    static let food = [
        ".OOOOOO.",
        "OXXXXXXO",
        "OXXXXXXO",
        ".OOOOOO."
    ]
    static let bush = [
        "....RRR.RRR....",
        "..RRCCCRCCCR...",
        ".RCCKCCCCKCCR..",
        "RCCKKNCCKKCCCR.",
        "RCKKKKCCKKKNCCR",
        "CKKKKKKKKKKKKKC",
        "KKKDKKKKNKKDKKK",
        "DKDDDKKKKKDDDKD",
        ".DDDDDDDDDDDDD."
    ]
    static let ball = [
        ".KK.",
        "KCKK",
        "KKKD",
        ".DD."
    ]
    static let pad = [
        "RRRRRRRRRR",
        "KKKKOOKKKK",
        "KKKKKKKKKK",
        "DDDDDDDDDD"
    ]
}

// MARK: - Life in the pen

@MainActor
final class HabitatSim: ObservableObject {
    enum Facing { case front, left, right }
    enum Mode: Equatable { case idle, walk(x: Double, y: Double), sit, sleep, look }

    struct Pet {
        var kind: PetKind
        var x: Double
        var y: Double
        var facing: Facing = .front
        var mode: Mode = .idle
        var ticks = 20
        var hop = 0
        var blink = 0
    }

    private struct Puff {
        var image: CGImage?
        var x: Double
        var y: Double
        var age = 0
    }

    @Published private(set) var frame: CGImage?

    private(set) var width = 72
    private(set) var height = 72
    private var kinds: [PetKind] = []
    private var coat: CatCoat = .black
    private var pets: [Pet] = []
    private var puffs: [Puff] = []
    private var background: CGImage?
    private var timer: Timer?
    private var tick = 0
    /// Where the pointer is over the pen, in pixels.
    var pointer: CGPoint?

    private static let fps = 8.0

    private var bounds: (minX: Double, minY: Double, maxX: Double, maxY: Double) {
        let f = Double(HabitatScene.fence)
        return (f + 9, f + 15, Double(width) - f - 9, Double(height) - f - 2)
    }

    func configure(kinds: [PetKind], width: Int, height: Int, coat: CatCoat) {
        guard kinds != self.kinds || width != self.width || height != self.height || coat != self.coat || background == nil else { return }
        let sizeChanged = width != self.width || height != self.height
        self.width = width
        self.height = height
        self.coat = coat
        background = HabitatScene.image(width: width, height: height, withPad: kinds.contains(.claude))
        if kinds != self.kinds || sizeChanged {
            self.kinds = kinds
            let b = bounds
            pets = kinds.enumerated().map { index, kind in
                let share = (Double(index) + 0.5) / Double(max(kinds.count, 1))
                return Pet(kind: kind, x: b.minX + (b.maxX - b.minX) * share, y: b.minY + (b.maxY - b.minY) * (0.45 + 0.3 * share),
                           ticks: Int.random(in: 10...40))
            }
        }
        render()
    }

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1 / Self.fps, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !PowerState.shared.reduced else { return }
                self.step()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// A click on a pet: it hops and a heart floats up. A sleeping one wakes.
    func tap(at point: CGPoint) {
        guard let index = pets.indices.min(by: {
            hypot(pets[$0].x - point.x, pets[$0].y - 7 - point.y) < hypot(pets[$1].x - point.x, pets[$1].y - 7 - point.y)
        }), hypot(pets[index].x - point.x, pets[index].y - 7 - point.y) < 12 else { return }
        if pets[index].mode == .sleep {
            pets[index].mode = .sit
            pets[index].ticks = 40
        }
        pets[index].hop = 6
        pets[index].facing = .front
        puffs.append(Puff(image: PixelArt.particle(PetSprites.heart, color: 0xF0566A), x: pets[index].x, y: pets[index].y - 18))
        render()
    }

    private var isNight: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 22 || hour < 6
    }

    private func step() {
        tick += 1
        let b = bounds
        let night = isNight
        for i in pets.indices {
            var pet = pets[i]
            if pet.blink > 0 { pet.blink -= 1 } else if Double.random(in: 0...1) < 0.025 { pet.blink = 2 }
            if pet.hop > 0 { pet.hop -= 1 }

            if let pointer, pet.mode != .sleep {
                // Somebody is looking: stop and look back.
                let dx = pointer.x - pet.x
                pet.facing = abs(dx) < 10 ? .front : (dx < 0 ? .left : .right)
                if case .walk = pet.mode { pet.mode = .look }
                if pet.mode == .idle || pet.mode == .sit { pet.mode = .look }
                pet.ticks = 12
            } else {
                switch pet.mode {
                case .walk(let tx, let ty):
                    let dx = tx - pet.x, dy = ty - pet.y
                    let distance = hypot(dx, dy)
                    if distance < 1 {
                        pet.mode = Double.random(in: 0...1) < 0.5 ? .sit : .idle
                        pet.ticks = Int.random(in: 20...70)
                        pet.facing = .front
                    } else {
                        let speed = pet.kind == .chick ? 0.75 : 1.0
                        pet.x += dx / distance * min(speed, distance)
                        pet.y += dy / distance * min(speed, distance)
                        if abs(dx) > abs(dy) * 0.6 { pet.facing = dx < 0 ? .left : .right } else { pet.facing = .front }
                    }
                default:
                    pet.ticks -= 1
                    if pet.ticks <= 0 { decide(&pet, night: night, bounds: b) }
                }
            }
            if pet.mode == .sleep, tick % 20 == i * 3 % 20 {
                puffs.append(Puff(image: PixelArt.particle(PetSprites.zee, color: 0xFFFFFF), x: pet.x + 4, y: pet.y - 12))
            }
            pets[i] = pet
        }
        for i in puffs.indices { puffs[i].age += 1; puffs[i].y -= 0.6 }
        puffs.removeAll { $0.age > 14 }
        render()
    }

    private func decide(_ pet: inout Pet, night: Bool, bounds b: (minX: Double, minY: Double, maxX: Double, maxY: Double)) {
        if night {
            // Bedtime: off to the basket (or the charging pad for the bot).
            let bed = bedSpot(for: pet.kind)
            if hypot(bed.x - pet.x, bed.y - pet.y) > 2 {
                pet.mode = .walk(x: bed.x, y: bed.y)
            } else {
                pet.mode = .sleep
                pet.ticks = 200
                pet.facing = .front
            }
            return
        }
        let roll = Double.random(in: 0...1)
        if roll < 0.55 {
            pet.mode = .walk(x: Double.random(in: b.minX...b.maxX).rounded(), y: Double.random(in: b.minY...b.maxY).rounded())
        } else if roll < 0.8 {
            pet.mode = .sit
            pet.facing = .front
            pet.ticks = Int.random(in: 30...90)
        } else if roll < 0.93 {
            pet.mode = .idle
            pet.ticks = Int.random(in: 15...40)
        } else {
            pet.mode = .sleep
            pet.facing = .front
            pet.ticks = Int.random(in: 120...300)
        }
    }

    private func bedSpot(for kind: PetKind) -> (x: Double, y: Double) {
        let f = Double(HabitatScene.fence)
        if kind == .claude { return (Double(width) / 2, Double(height) - f - 4) }
        let index = Double(pets.firstIndex { $0.kind == kind } ?? 0)
        return (f + 10 + index * 3, f + 13 + index)
    }

    // MARK: Drawing

    private func render() {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        context.interpolationQuality = .none
        if let background { context.draw(background, in: CGRect(x: 0, y: 0, width: width, height: height)) }
        for pet in pets.sorted(by: { $0.y < $1.y }) {
            let feetX = pet.x.rounded(), feetY = pet.y.rounded()
            // A soft shadow under every pet; the bot floats, so its shadow is smaller.
            let shadowWidth: Double = pet.kind.hovers ? 8 : (pet.mode == .sleep ? 12 : 10)
            context.setFillColor(CGColor(gray: 0, alpha: 0.22))
            context.fillEllipse(in: CGRect(x: feetX - shadowWidth / 2, y: Double(height) - feetY - 1.5, width: shadowWidth, height: 3))

            var frame: PetFrame
            let walking: Bool = { if case .walk = pet.mode { return true } else { return false } }()
            switch pet.mode {
            case .sleep: frame = .sleep
            default:
                let side = pet.facing != .front
                let stepping = walking && (tick / 2) % 2 == 1
                frame = side ? (stepping ? .sideStep : .side) : (stepping ? .frontStep : .front)
                if pet.kind == .claude, !walking, (tick / 6) % 2 == 1 { frame = side ? .sideStep : .frontStep }
            }
            guard let image = PixelArt.pet(pet.kind, frame, coat: coat, blink: pet.blink > 0, flipped: pet.facing == .left) else { continue }
            var lift = 0.0
            if pet.hop > 0 { lift = [0, 2, 4, 5, 4, 2, 0][min(pet.hop, 6)] }
            if pet.kind.hovers && pet.mode != .sleep { lift += 2 + ((tick / 4) % 2 == 0 ? 0 : 1) }
            let rect = CGRect(x: feetX - Double(image.width) / 2, y: Double(height) - feetY + lift - 1,
                              width: Double(image.width), height: Double(image.height))
            context.draw(image, in: rect.integral)
        }
        for puff in puffs {
            guard let image = puff.image else { continue }
            context.setAlpha(puff.age > 9 ? 1 - Double(puff.age - 9) / 5 : 1)
            context.draw(image, in: CGRect(x: puff.x.rounded() - Double(image.width) / 2, y: Double(height) - puff.y.rounded(),
                                           width: Double(image.width), height: Double(image.height)))
            context.setAlpha(1)
        }
        frame = context.makeImage()
    }
}

