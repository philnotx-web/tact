import CoreGraphics
import Foundation
import simd

/// Life in the pen: the pets wander, sit, play with the ball, sleep at night, and look at
/// the pointer when it comes by. Everything moves in the units of `PenPlan`.
@MainActor
final class PenLife {
    enum Mode: Equatable { case stand, sit, sleep, play, walk(to: SIMD2<Float>, bed: Bool) }

    struct Pet {
        var kind: PetKind
        var at: SIMD2<Float>
        /// 0 looks at you, turning towards the right.
        var heading: Float = 0
        var mode = Mode.stand
        /// Seconds until it thinks of something else.
        var rest: Float = 1
        var speed: Float = 0
        var step: Float = 0
        var headTurn: Float = 0, headNod: Float = 0
        var glance: Float = 0
        var sit: Float = 0, sleep: Float = 0
        var blink: Float = 0, nextBlink: Float = 2
        var tail: Float = 0
        var high: Float = 0, rise: Float = 0, squash: Float = 0
        var dream: Float = 1
        var stuck: Float = 0
    }

    private struct Float_ { var heart: Bool; var at: SIMD3<Float>; var age: Float = 0; var drift: Float }

    private(set) var plan: PenPlan
    private(set) var light = PenLight(night: 0, dusk: 0)
    private var pets: [Pet] = []
    private var floating: [Float_] = []
    private var ball = SIMD2<Float>(0.2, 0.1), roll = SIMD2<Float>(0, 0), ballSpeed = SIMD2<Float>(0, 0)
    private var coat = CatCoat.black
    private var time: Float = 0
    /// Where the pointer is, on the picture; nil away from the pen.
    var pointer: CGPoint? { didSet { if (pointer == nil) != (oldValue == nil) { onStir?() } } }
    /// Something happened that wants to be drawn at once.
    var onStir: (() -> Void)?

    init(plan: PenPlan) {
        self.plan = plan
        ball = Self.ballPlace(plan)
    }

    private static func ballPlace(_ plan: PenPlan) -> SIMD2<Float> { SIMD2(plan.half.x * 0.30, plan.half.y * 0.52) }

    var hasClaude: Bool { pets.contains { $0.kind == .claude } }
    var ballSize: Float { plan.petSize * 0.105 }

    /// Everybody sleeps: a few frames a second are enough for their breath.
    var isCalm: Bool {
        guard pointer == nil, floating.allSatisfy({ !$0.heart }), ballSpeed == .zero else { return false }
        return pets.allSatisfy { $0.sleep > 0.98 && $0.speed < 0.01 && $0.high == 0 }
    }

    func configure(plan: PenPlan, kinds: [PetKind], coat: CatCoat) {
        self.coat = coat
        light = Self.now
        guard plan != self.plan || kinds != pets.map(\.kind) else { return }
        if plan != self.plan { ball = Self.ballPlace(plan) }
        self.plan = plan
        let old = pets
        pets = kinds.enumerated().map { i, kind in
            if let same = old.first(where: { $0.kind == kind }), abs(same.at.x) < plan.half.x, abs(same.at.y) < plan.half.y { return same }
            let share = (Float(i) + 0.5) / Float(kinds.count)
            var pet = Pet(kind: kind, at: SIMD2((share - 0.5) * plan.half.x * 1.35, plan.half.y * (i % 2 == 0 ? 0.42 : 0.22)))
            pet.heading = Float.random(in: -0.4...0.4)
            pet.rest = Float.random(in: 0.5...4)
            pet.nextBlink = Float.random(in: 0.5...4)
            pet.tail = Float.random(in: 0...6)
            if light.night > 0.7 {
                // They were asleep before you looked.
                pet.at = bed(of: i, kind)
                pet.mode = .sleep
                pet.sleep = 1
                pet.rest = Float.random(in: 40...160)
            } else if i % 2 == 1 {
                pet.mode = .sit
                pet.sit = 1
            }
            return pet
        }
        for _ in 0..<40 {
            for i in pets.indices {
                var pet = pets[i]
                keepClear(&pet, index: i)
                pets[i] = pet
            }
        }
    }

    static var now: PenLight {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return PenLight(hour: Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60)
    }

    // MARK: Places

    /// What stands in the way: middle and radius.
    private func obstacles(for kind: PetKind?, bed toBed: Bool) -> [SIMD3<Float>] {
        var list: [SIMD3<Float>] = [
            SIMD3(plan.house.x, plan.house.y, 0.44 * plan.house.z), SIMD3(plan.tree.x, plan.tree.y, 0.13 * plan.tree.z),
            SIMD3(plan.bowls.x, plan.bowls.y, 0.20), SIMD3(plan.lantern.x, plan.lantern.y, 0.05)
        ]
        if let bed = plan.bed, !toBed { list.append(SIMD3(bed.x, bed.y, 0.27)) }
        if hasClaude, kind != .claude { list.append(SIMD3(plan.pad.x, plan.pad.y, 0.20)) }
        return list
    }

    private var room: (low: SIMD2<Float>, high: SIMD2<Float>) {
        let r = 0.26 * plan.petSize
        return (SIMD2(-plan.half.x + r + 0.10, -plan.half.y + r + 0.12), SIMD2(plan.half.x - r - 0.10, plan.half.y - r - 0.02))
    }

    private func bed(of index: Int, _ kind: PetKind) -> SIMD2<Float> {
        if kind == .claude { return plan.pad }
        let sleepers = pets.isEmpty ? index : pets.prefix(index).filter { $0.kind != .claude }.count
        if let bed = plan.bed {
            // The first has the basket, the others lie down around it.
            return [bed, bed + SIMD2(0.52, 0.28), bed + SIMD2(-0.18, 0.60), bed + SIMD2(0.95, 0.62)][min(sleepers, 3)]
        }
        let door = SIMD2(plan.house.x, plan.house.y)
        return [door + SIMD2(0.28, 0.62), door + SIMD2(0.78, 0.50), door + SIMD2(0.72, 1.02), door + SIMD2(0.10, 1.10)][min(sleepers, 3)]
    }

    private func inBed(_ pet: Pet) -> Bool { plan.bed.map { simd_length(pet.at - $0) < 0.46 } ?? false }

    private func keepClear(_ pet: inout Pet, index: Int) {
        let toBed: Bool = { if case .walk(_, true) = pet.mode { return true } else { return pet.mode == .sleep } }()
        let own = 0.17 * plan.petSize
        // Gently, a little for every picture: nobody is thrown aside.
        func push(_ from: SIMD2<Float>, _ least: Float, _ share: Float) {
            let d = pet.at - from, far = simd_length(d)
            guard far < least else { return }
            pet.at += (far > 0.001 ? d / far : SIMD2(0, 1)) * min((least - far) * share, 0.022)
        }
        if pet.mode != .sleep {
            for j in pets.indices where j != index { push(pets[j].at, 0.46 * plan.petSize, 0.3) }
        }
        // Things that stand there have the last word.
        for o in obstacles(for: pet.kind, bed: toBed || inBed(pet)) { push(SIMD2(o.x, o.y), o.z + own, 1) }
        pet.at = simd_clamp(pet.at, room.low, room.high)
    }

    // MARK: Clicks

    /// On a pet: it leaps for joy. On the ball: it rolls. On the lawn: everybody comes.
    func tap(at point: CGPoint) {
        func reach(_ p: SIMD3<Float>, _ r: Float) -> Bool {
            let c = plan.camera.project(p)
            return hypot(c.point.x - point.x, c.point.y - point.y) < CGFloat(r * plan.camera.scale)
        }
        defer { onStir?() }
        let k = plan.petSize
        if let i = pets.indices.filter({ reach(SIMD3(pets[$0].at.x, 0.34 * k, pets[$0].at.y), 0.36 * k) }).max(by: { pets[$0].at.y < pets[$1].at.y }) {
            if pets[i].mode == .sleep || pets[i].sleep > 0 { pets[i].mode = .sit } else if case .walk = pets[i].mode { pets[i].mode = .stand }
            pets[i].rest = 3
            pets[i].rise = 1.55
            pets[i].high = max(pets[i].high, 0.001)
            floating.append(Float_(heart: true, at: SIMD3(pets[i].at.x, 0.72 * k, pets[i].at.y), drift: Float.random(in: 0...6)))
            return
        }
        if reach(SIMD3(ball.x, ballSize, ball.y), ballSize * 1.8) {
            let away = Float.random(in: 0...(2 * .pi))
            ballSpeed = SIMD2(cos(away), sin(away) * 0.7) * 1.7
            return
        }
        let g = plan.camera.ground(point)
        guard abs(g.x) < plan.half.x, abs(g.z) < plan.half.y else { return }
        let goal = simd_clamp(SIMD2(g.x, g.z), room.low, room.high)
        for i in pets.indices {
            let around = Float(i) / Float(max(pets.count, 1)) * 2 * .pi
            pets[i].mode = .walk(to: goal + SIMD2(cos(around), sin(around)) * (pets.count > 1 ? 0.40 * k : 0), bed: false)
            pets[i].stuck = 0
        }
    }

    // MARK: Time

    func advance(_ dt: Float) {
        time += dt
        if Int(time) != Int(time - dt), Int(time) % 20 == 0 { light = Self.now }
        let look = pointer.map { plan.camera.ground($0, y: 0.25) }
        for i in pets.indices {
            var pet = pets[i]
            move(&pet, index: i, dt: dt, look: look)
            keepClear(&pet, index: i)
            pets[i] = pet
        }
        moveBall(dt)
        for i in floating.indices {
            floating[i].age += dt
            floating[i].at.y += dt * (floating[i].heart ? 0.34 : 0.17)
        }
        floating.removeAll { $0.age > ($0.heart ? 1.5 : 2.4) }
    }

    private func glide(_ value: inout Float, to goal: Float, _ rate: Float, _ dt: Float) {
        value += (goal - value) * min(1, rate * dt)
        if abs(goal - value) < 0.003 { value = goal }
    }

    private func turn(_ from: Float, to: Float) -> Float { remainder(to - from, 2 * .pi) }

    private func pace(_ kind: PetKind) -> Float {
        switch kind {
        case .cat: return 0.36
        case .dog: return 0.42
        case .bunny: return 0.46
        case .chick: return 0.27
        case .claude: return 0.30
        }
    }

    private func move(_ pet: inout Pet, index: Int, dt: Float, look: SIMD3<Float>?) {
        let k = plan.petSize
        // Blinks.
        if pet.blink > 0 { pet.blink = max(0, pet.blink - dt / 0.16) } else {
            pet.nextBlink -= dt
            if pet.nextBlink < 0 { pet.blink = 1; pet.nextBlink = Float.random(in: 1.8...5.5) }
        }
        // A leap.
        if pet.high > 0 {
            pet.high += pet.rise * dt
            pet.rise -= 6.4 * dt
            pet.squash = -min(abs(pet.rise) * 0.05, 0.09)
            if pet.high <= 0 { pet.high = 0; pet.rise = 0; pet.squash = 0.16 }
        } else { glide(&pet.squash, to: 0, 11, dt) }

        var goal: SIMD2<Float>?
        var toBed = false
        switch pet.mode {
        case .walk(let to, let bed):
            goal = to
            toBed = bed
        case .play:
            pet.rest -= dt
            goal = ball
            if pet.rest < 0 { pet.mode = .stand; pet.rest = 1; goal = nil }
        default: break
        }
        var speed: Float = 0
        if let goal {
            var way = goal - pet.at
            let far = simd_length(way)
            if far < (toBed ? 0.05 : 0.09) || pet.stuck > 2.5 {
                pet.stuck = 0
                if toBed, far < 0.3 {
                    pet.mode = .sleep
                    pet.rest = Float.random(in: 60...240)
                } else {
                    pet.mode = Float.random(in: 0...1) < 0.45 ? .sit : .stand
                    pet.rest = Float.random(in: 2.5...9)
                }
            } else {
                way /= far
                // Around what stands in the way.
                for o in obstacles(for: pet.kind, bed: toBed || inBed(pet)) {
                    let d = pet.at - SIMD2(o.x, o.y), near = simd_length(d), ring = o.z + 0.36 * k
                    guard near < ring, near > 0.001, simd_dot(d, way) < 0 else { continue }
                    let side: SIMD2<Float> = SIMD2(-d.y, d.x) / near
                    let hand: Float = simd_dot(side, way) >= 0 ? 1 : -1, push: Float = (ring - near) / ring * 3.2
                    let out: SIMD2<Float> = side * hand + d * (0.35 / near)
                    way += out * push
                }
                let want = atan2(way.x, way.y), off = turn(pet.heading, to: want)
                pet.heading += min(max(off * dt * 6, -4.2 * dt), 4.2 * dt)
                // First it turns, then it goes.
                speed = pace(pet.kind) * k * max(0, 1 - abs(off) / 1.3) * (pet.mode == .play ? 1.35 : 1) * min(1, far / 0.12 + 0.35)
            }
        } else {
            pet.rest -= dt
            if pet.rest < 0, look == nil || pet.mode == .sleep { decide(&pet, index: index) }
        }
        // It has to be up before it walks.
        let up = max(pet.sit, pet.sleep)
        glide(&pet.speed, to: up > 0.25 ? 0 : speed, 7, dt)
        glide(&pet.sit, to: pet.mode == .sit ? 1 : 0, 5, dt)
        glide(&pet.sleep, to: pet.mode == .sleep ? 1 : 0, 3, dt)
        let before = pet.at
        var forward = pet.speed
        if pet.kind == .bunny {
            // Leaps: on in the air, a pause on the ground.
            forward *= sin(pet.step) > 0 ? 1.75 : 0.25
            if pet.speed > 0.01 { pet.step += dt * 9.5 }
        } else {
            let stride: Float = pet.kind == .chick ? 0.070 : pet.kind == .claude ? 0.060 : 0.085
            pet.step += pet.speed * dt * .pi / (2 * stride * k)
        }
        pet.at += SIMD2(sin(pet.heading), cos(pet.heading)) * forward * dt
        if goal != nil, speed > 0.05, simd_length(pet.at - before) < 0.15 * speed * dt { pet.stuck += dt }
        pet.tail += dt * (pet.kind == .dog ? (look != nil || pet.high > 0 ? 15 : pet.speed > 0.05 ? 10 : 5) : 3)

        // Where it looks.
        var head: Float = 0, nod: Float = 0
        if let look, pet.sleep < 0.3 {
            let want = atan2(look.x - pet.at.x, look.z - pet.at.y + 0.35)
            head = turn(pet.heading, to: want)
            // The body follows when the neck does not reach.
            if goal == nil, abs(head) > 0.75 { pet.heading += head * min(1, dt * 2.6) }
            nod = 0.14
        } else if goal == nil, pet.sleep < 0.3 {
            // Around, and most of the time at you.
            if Float.random(in: 0...1) < dt * 0.45 { pet.glance = Bool.random() ? 0 : Float.random(in: -0.8...0.8) }
            head = pet.glance
            let toYou = turn(pet.heading, to: 0)
            if abs(toYou) > 0.7 { pet.heading += toYou * min(1, dt * 1.4) }
        }
        glide(&pet.headTurn, to: min(max(head, -0.95), 0.95), 6, dt)
        glide(&pet.headNod, to: nod, 5, dt)

        if pet.sleep > 0.9 {
            pet.dream -= dt
            if pet.dream < 0 {
                pet.dream = Float.random(in: 2.6...4.2)
                floating.append(Float_(heart: false, at: SIMD3(pet.at.x + 0.10, 0.34 * k, pet.at.y + 0.1), drift: Float.random(in: 0...6)))
            }
        }
    }

    private func decide(_ pet: inout Pet, index: Int) {
        let roll = Float.random(in: 0...1), low = room.low, high = room.high
        if light.night > 0.7, pet.mode != .sleep, roll < 0.75 {
            pet.mode = .walk(to: bed(of: index, pet.kind), bed: true)
            pet.stuck = 0
            return
        }
        switch roll {
        case ..<0.46:
            pet.mode = .walk(to: SIMD2(Float.random(in: low.x...high.x), Float.random(in: low.y...high.y)), bed: false)
            pet.stuck = 0
        case ..<0.64 where pet.kind != .claude:
            pet.mode = .play
            pet.rest = Float.random(in: 4...8)
        case ..<0.86:
            pet.mode = .sit
            pet.rest = Float.random(in: 4...12)
        case ..<0.95:
            pet.mode = .stand
            pet.rest = Float.random(in: 2...5)
        default:
            // A nap.
            pet.mode = .walk(to: bed(of: index, pet.kind), bed: true)
            pet.stuck = 0
        }
    }

    private func moveBall(_ dt: Float) {
        let r = ballSize
        for pet in pets {
            // The head reaches further than the body.
            let chest = pet.at + SIMD2(sin(pet.heading), cos(pet.heading)) * 0.10 * plan.petSize
            let d = ball - chest, far = simd_length(d), touch = r + 0.23 * plan.petSize
            if far < touch, far > 0.001 {
                ball += d / far * min(touch - far, 0.03)
                let nose = SIMD2(sin(pet.heading), cos(pet.heading))
                if pet.speed > 0.05 { ballSpeed = simd_normalize(d / far + nose * 0.8) * (pet.mode == .play ? 1.05 : 0.55) }
            }
        }
        // It also stays inside when somebody merely pushes it aside.
        if simd_length(ballSpeed) > 0.01 { ball += ballSpeed * dt } else { ballSpeed = .zero }
        for o in obstacles(for: nil, bed: false) {
            let d = ball - SIMD2(o.x, o.y), far = simd_length(d), least = o.z + r
            if far < least, far > 0.001 {
                let n = d / far
                ball = SIMD2(o.x, o.y) + n * least
                let into = simd_dot(ballSpeed, n)
                if into < 0 { ballSpeed -= n * into * 1.6 }
            }
        }
        let low = -plan.half + SIMD2(repeating: r + 0.14), high = plan.half - SIMD2(repeating: r + 0.10)
        for a in 0..<2 {
            if ball[a] < low[a] { ball[a] = low[a]; ballSpeed[a] = abs(ballSpeed[a]) * 0.65 }
            if ball[a] > high[a] { ball[a] = high[a]; ballSpeed[a] = -abs(ballSpeed[a]) * 0.65 }
        }
        roll += SIMD2(-ballSpeed.x, ballSpeed.y) * dt / r
        ballSpeed *= exp(-1.25 * dt)
    }

    // MARK: Picture

    static func dress(_ actor: inout PenActor, _ kind: PetKind, _ coat: CatCoat) {
        func linear(_ hex: UInt32, _ w: Float = 0) -> SIMD4<Float> {
            SIMD4(SculptLook.linear(SIMD3(Float((hex >> 16) & 0xFF), Float((hex >> 8) & 0xFF), Float(hex & 0xFF)) / 255), w)
        }
        let dark = SIMD4<Float>(0.012, 0.009, 0.008, 0)
        switch kind {
        case .cat:
            let p = coat.palette, black = coat == .black || coat == .tuxedo
            // Black fur keeps enough light to show its shape. `w`: too dark for red cheeks.
            actor.fur = linear(black ? 0x292930 : p.fur, black ? 1 : 0)
            actor.belly = linear(coat == .black ? 0x34343C : p.chest)
            actor.eye = linear(p.eye)
        case .dog:
            actor.fur = linear(0xD9833B); actor.belly = linear(0xF7E6CB); actor.accent = linear(0xD8343A)
            actor.eye = dark; actor.eye.w = 1
        case .bunny:
            actor.fur = linear(0xE8E3DA); actor.belly = linear(0xFFFFFF); actor.eye = dark
        case .chick:
            actor.fur = linear(0xFFD34A); actor.belly = linear(0xFFF1A6); actor.accent = linear(0xF08A24); actor.eye = dark
        case .claude:
            actor.fur = linear(0xD97757); actor.accent = linear(0xFFC24A); actor.eye = dark
        }
    }

    static func shape(_ kind: PetKind) -> PenActor.Shape {
        switch kind {
        case .cat: return .cat
        case .dog: return .dog
        case .bunny: return .bunny
        case .chick: return .chick
        case .claude: return .claude
        }
    }

    func actors() -> [PenActor] {
        let k = plan.petSize
        var list: [PenActor] = pets.map { pet in
            var ground: Float = 0.008
            // In the basket it lies on the cushion, on the pad on top of it.
            if let bed = plan.bed { ground += 0.075 * max(0, 1 - simd_length(pet.at - bed) / 0.24) }
            if pet.kind == .claude { ground += 0.040 * min(1, max(0, (0.32 - simd_length(pet.at - plan.pad)) / 0.10)) }
            var a = PenActor(Self.shape(pet.kind), at: SIMD3(pet.at.x, ground + pet.high, pet.at.y), heading: pet.heading, size: k)
            a.pose = SIMD4(a.pose.x, pet.step.truncatingRemainder(dividingBy: 2 * .pi * 100), min(1, pet.speed / (pace(pet.kind) * k * 0.7)), pet.sit)
            a.head = SIMD4(pet.headTurn, pet.headNod, sin(min(pet.blink, 1) * .pi), pet.sleep)
            a.more = SIMD4(pet.tail.truncatingRemainder(dividingBy: 4 * .pi * 20), k, pet.squash, 1)
            Self.dress(&a, pet.kind, coat)
            return a
        }
        var toy = PenActor(.ball, at: SIMD3(ball.x, ballSize + 0.005, ball.y), size: ballSize)
        toy.head = SIMD4(0.4 + roll.x, 0.5 + roll.y, 0, 0)
        toy.fur = SIMD4(0.72, 0.065, 0.045, 0)
        list.append(toy)
        for f in floating {
            let life = f.age / (f.heart ? 1.5 : 2.4)
            var a = PenActor(f.heart ? .heart : .zee, at: f.at + SIMD3(sin(f.age * 2.6 + f.drift) * 0.035, 0, 0.05),
                             heading: sin(f.age * 3 + f.drift) * 0.5, size: k * (f.heart ? 0.085 : 0.030 + 0.022 * life) * min(1, f.age * 6))
            a.fur = f.heart ? SIMD4(0.90, 0.075, 0.13, 0) : SIMD4(0.92, 0.94, 1.0, 0)
            a.more.w = min(1, (1 - life) * 2.5)
            list.append(a)
        }
        let dim = max(light.night, light.dusk * 0.6)
        if dim > 0.05 {
            var halo = PenActor(.firefly, at: SIMD3(plan.lantern.x, plan.lantern.z, plan.lantern.y), size: 0.34)
            halo.fur = SIMD4(1.0, 0.62, 0.26, 0)
            halo.more.w = 0.55 * dim
            list.append(halo)
        }
        if light.night > 0.4 {
            for i in 0..<(plan.half.x > 1.5 ? 6 : 4) {
                let f = Float(i), t = time * (0.16 + 0.03 * f)
                let p = SIMD3(sin(t * 1.3 + f * 2.1) * plan.half.x * 0.85, 0.30 + 0.16 * sin(t * 2.3 + f), cos(t + f * 1.7) * plan.half.y * 0.75)
                var a = PenActor(.firefly, at: p, size: 0.062)
                a.fur = SIMD4(0.86, 1.0, 0.36, 0)
                a.more.w = light.night * max(0, sin(time * 1.1 + f * 2.7)) * 0.9
                list.append(a)
            }
        }
        return list
    }
}
