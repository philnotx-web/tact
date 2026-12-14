import AppKit
import SwiftUI
import Combine

/// A pixel cat that lives on top of the Dock (or the bottom of the screen without one).
/// It wanders, sits, grooms, naps when you are away, comes over to look at the pointer,
/// dances while music plays and now and then says something. Click to pet it, drag to
/// pick it up.
@MainActor
final class CatController {
    private let model: TactModel
    private let bar: BarController
    private var cancellables = Set<AnyCancellable>()
    private var panel: NSPanel?
    private var stage: CatStageView?
    private var timer: Timer?

    enum Mode: Equatable {
        case idle, walk(target: CGFloat, run: Bool), sit, groom, sleep, watch, held, falling
    }

    // Where the cat is: left edge of the sprite and the line its feet stand on, in screen points.
    private var x: CGFloat = 0
    private var y: CGFloat = 0
    private var placed = false
    private var facingLeft = false
    private var mode: Mode = .idle
    private var ticksLeft = 30
    private var tick = 0
    private var blinkTicks = 0
    private var flickTicks = 0
    private var fallSpeed: CGFloat = 0
    private var nextLine = 400
    private var bubbleTicks = 0
    private var pets: [Date] = []
    private var lastPointer = NSEvent.mouseLocation
    private var pointerStill = 0

    private static let fps = 10.0

    private var settings: GadgetSettings { model.config.gadgets }
    private var scale: CGFloat { CGFloat(min(max(settings.catSize, 2), 4)) }
    /// The sprite with its one-pixel outline on each side.
    private var spriteSize: CGSize { CGSize(width: CGFloat(CatSprites.width + 2) * scale, height: CGFloat(CatSprites.height + 2) * scale) }
    private static let panelSize = CGSize(width: 260, height: 170)

    init(model: TactModel, bar: BarController) {
        self.model = model
        self.bar = bar
        model.$config.map(\.gadgets).removeDuplicates()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.sync() } }
            .store(in: &cancellables)
        model.$isHidden
            .sink { [weak self] _ in DispatchQueue.main.async { self?.sync() } }
            .store(in: &cancellables)
        PowerState.shared.$reduced
            .sink { [weak self] _ in DispatchQueue.main.async { self?.sync() } }
            .store(in: &cancellables)
    }

    private func sync() {
        let on = settings.cat && !model.isHidden && !PowerState.shared.reduced
        if on {
            let panel = self.panel ?? makePanel()
            self.panel = panel
            stage?.coat = settings.coat
            stage?.scale = scale
            panel.orderFrontRegardless()
            if timer == nil {
                timer = Timer.scheduledTimer(withTimeInterval: 1 / Self.fps, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.step() }
                }
            }
            step()
        } else {
            timer?.invalidate()
            timer = nil
            panel?.orderOut(nil)
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        let stage = CatStageView(frame: NSRect(origin: .zero, size: Self.panelSize))
        stage.coat = settings.coat
        stage.scale = scale
        stage.onPet = { [weak self] in self?.pet() }
        stage.onGrab = { [weak self] in self?.grab() }
        stage.onDrag = { [weak self] point in self?.drag(to: point) }
        stage.onDrop = { [weak self] in self?.drop() }
        panel.contentView = stage
        self.stage = stage
        return panel
    }

    // MARK: Floor

    private struct Floor {
        var y: CGFloat
        var minX: CGFloat
        var maxX: CGFloat
        var level: NSWindow.Level
    }

    private func floor() -> Floor {
        if let glass = bar.restingSurface {
            let level = NSWindow.Level(rawValue: (bar.level?.rawValue ?? Int(CGWindowLevelForKey(.dockWindow))) + 1)
            return Floor(y: glass.maxY, minX: glass.minX + 16, maxX: glass.maxX - 16, level: level)
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: x + 1, y: y + 1)) } ?? NSScreen.screens.first
        let area = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return Floor(y: area.minY, minX: area.minX + 12, maxX: area.maxX - 12,
                     level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1))
    }

    // MARK: Life

    private func step() {
        guard let panel, let stage else { return }
        tick += 1
        let floor = floor()
        let width = spriteSize.width
        let lowestX = floor.minX - scale
        let highestX = floor.maxX - width + scale
        if !placed {
            x = lowestX + (highestX - lowestX) * CGFloat.random(in: 0.55...0.85)
            y = floor.y
            placed = true
        }
        if panel.level != floor.level { panel.level = floor.level }

        let pointer = NSEvent.mouseLocation
        if hypot(pointer.x - lastPointer.x, pointer.y - lastPointer.y) < 1 { pointerStill += 1 } else { pointerStill = 0 }
        lastPointer = pointer
        let center = x + width / 2

        if blinkTicks > 0 { blinkTicks -= 1 } else if Double.random(in: 0...1) < 0.012 { blinkTicks = 2 }
        if flickTicks > 0 { flickTicks -= 1 } else if Double.random(in: 0...1) < 0.02 { flickTicks = 4 }
        if bubbleTicks > 0 {
            bubbleTicks -= 1
            if bubbleTicks == 0 { stage.say(nil) }
        }

        switch mode {
        case .held:
            break
        case .falling:
            fallSpeed += 2.4
            y -= fallSpeed
            if y <= floor.y {
                y = floor.y
                fallSpeed = 0
                x = min(max(x, lowestX), highestX)
                set(.idle, for: 12)
                if Double.random(in: 0...1) < 0.5 { say(["hmph.", "rude.", "*lands perfectly*", "again!"].randomElement()!) }
            }
        case .walk(let target, let run):
            let speed = (run ? 2 : 1) * scale
            if abs(target - x) <= speed {
                x = target
                decide(floor: floor)
            } else {
                facingLeft = target < x
                x += target < x ? -speed : speed
            }
        default:
            y = floor.y
            ticksLeft -= 1
            if ticksLeft <= 0 { decide(floor: floor) }
        }

        // Keep it on the floor it stands on (the Dock can move or change size).
        if mode != .held && mode != .falling {
            y = floor.y
            x = min(max(x, lowestX), highestX)
            curiosity(pointer: pointer, center: center, floor: floor, lowestX: lowestX, highestX: highestX)
        }

        talk()
        render(floor: floor)
    }

    /// The pointer near the Dock is the most interesting thing there is.
    private func curiosity(pointer: NSPoint, center: CGFloat, floor: Floor, lowestX: CGFloat, highestX: CGFloat) {
        guard mode != .sleep, pointer.y > floor.y - 20, pointer.y < floor.y + 170,
              pointer.x > floor.minX - 40, pointer.x < floor.maxX + 40 else {
            if mode == .watch { set(.sit, for: 30) }
            return
        }
        let dx = pointer.x - center
        if abs(dx) < 46 {
            if case .walk = mode { set(.watch, for: 40) }
            if mode == .idle || mode == .watch || mode == .sit || mode == .groom {
                facingLeft = dx < 0
                if mode != .watch { set(.watch, for: 40) }
            }
        } else if abs(dx) < 520, pointerStill < 30, tick % 5 == 0, mode != .groom || Double.random(in: 0...1) < 0.2 {
            let goal = min(max(pointer.x - spriteSize.width / 2 - (dx > 0 ? 34 : -34), lowestX), highestX)
            mode = .walk(target: goal.rounded(), run: abs(dx) > 260)
        }
    }

    private func decide(floor: Floor) {
        // Seconds since you last touched mouse or keyboard (any input event).
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour >= 23 || hour < 6
        if idle > 120 || (night && Double.random(in: 0...1) < 0.3) {
            set(.sleep, for: Int.random(in: 400...1200))
            return
        }
        let roll = Double.random(in: 0...1)
        switch roll {
        case ..<0.42:
            let lowest = floor.minX - scale, highest = floor.maxX - spriteSize.width + scale
            let span = max(highest - lowest, 1)
            var goal = x + CGFloat.random(in: -span * 0.5...span * 0.5)
            goal = min(max(goal, lowest), highest)
            mode = .walk(target: (goal / scale).rounded() * scale, run: Double.random(in: 0...1) < 0.12)
        case ..<0.7:
            set(.sit, for: Int.random(in: 50...160))
        case ..<0.82:
            set(.groom, for: Int.random(in: 30...70))
        case ..<0.95:
            set(.idle, for: Int.random(in: 20...60))
        default:
            set(.sleep, for: Int.random(in: 300...700))
        }
    }

    private func set(_ mode: Mode, for ticks: Int) {
        self.mode = mode
        ticksLeft = ticks
    }

    // MARK: Drawing

    private func render(floor: Floor) {
        guard let panel, let stage else { return }
        let music = NowPlayingService.shared.info?.isPlaying == true
        var frame: CatFrame
        var bob: CGFloat = 0
        var blink = blinkTicks > 0
        switch mode {
        case .walk(_, let run):
            let cycle: [CatFrame] = [.walkA, .stand, .walkB, .stand]
            let index = run ? tick % 4 : (tick / 2) % 4
            frame = cycle[index]
            if frame == .stand { bob = scale }
        case .idle:
            frame = .stand
        case .sit, .watch:
            if music && mode == .sit {
                // A small head bob to the music.
                frame = (tick / 3) % 2 == 0 ? .sit : .sitFlick
                bob = (tick / 3) % 2 == 0 ? 0 : -scale
                blink = blink || (tick / 12) % 3 == 0
            } else {
                frame = flickTicks > 0 ? .sitFlick : .sit
            }
        case .groom:
            frame = (tick / 4) % 2 == 0 ? .groom1 : .groom2
        case .sleep:
            frame = (tick / 14) % 2 == 0 ? .sleep1 : .sleep2
            if tick % 28 == 0 { stage.puff(.zee, facingLeft: facingLeft) }
        case .held, .falling:
            frame = .dangle
        }
        stage.show(frame, blink: blink, flipped: facingLeft)

        // The panel is wider than the cat; the cat stands at the bottom, in the middle.
        let size = Self.panelSize
        let origin = NSPoint(x: (x + spriteSize.width / 2 - size.width / 2).rounded(),
                             y: (y - scale + bob).rounded())
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }

        // Only the cat itself takes clicks; everything around it stays clickable.
        let pointer = NSEvent.mouseLocation
        let catRect = NSRect(x: origin.x + (size.width - spriteSize.width) / 2, y: origin.y,
                             width: spriteSize.width, height: spriteSize.height)
        let over = catRect.insetBy(dx: scale * 2, dy: scale).contains(pointer)
        let ignore = !(over || mode == .held)
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    // MARK: Talking

    private func talk() {
        guard settings.catTalks, mode != .held, mode != .falling else { return }
        nextLine -= 1
        guard nextLine <= 0 else { return }
        nextLine = Int.random(in: 600...1500)
        if mode == .sleep {
            if Double.random(in: 0...1) < 0.3 { say(["zzz…", "*dreams of tuna*", "mrr…"].randomElement()!) }
            return
        }
        say(line())
    }

    private func line() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        var lines = ["mrrp.", "meow", "…", "i was here first", "nice wallpaper", "pet me", "zoomies soon", "is it dinner yet?",
                     "this dock is warm", "*stares at the cursor*", "you work too much"]
        if let info = NowPlayingService.shared.info, info.isPlaying {
            let title = info.title.count > 22 ? String(info.title.prefix(21)) + "…" : info.title
            lines = ["♪ ♪ ♪", "this one's good", "turn it up", "\(title)? nice.", "*bobs head*"]
        } else if hour >= 23 || hour < 5 {
            lines = ["it's late…", "go to bed", "*yawns*", "five more minutes"]
        } else if hour < 10 {
            lines += ["good morning", "breakfast?", "coffee first"]
        }
        if !FocusTimerService.shared.isIdle { lines = ["shh. focus.", "you got this", "*guards your focus*"] }
        let battery = BatteryService.shared
        if battery.hasBattery, battery.level < 0.15, !battery.isCharging { lines = ["the battery is hungry too", "plug me in"] }
        return lines.randomElement()!
    }

    private func say(_ text: String) {
        guard settings.catTalks || ["♥", "purrr"].contains(text) else { return }
        stage?.say(text)
        bubbleTicks = 38
    }

    // MARK: Hands

    private func pet() {
        if mode == .sleep {
            set(.sit, for: 40)
            say(["…?", "i was sleeping", "mrrh"].randomElement()!)
            return
        }
        pets.append(Date())
        pets = pets.filter { Date().timeIntervalSince($0) < 6 }
        stage?.puff(.heart, facingLeft: facingLeft)
        blinkTicks = 8
        if pets.count >= 5 {
            say(["ok that's enough", "hey!", "too much"].randomElement()!)
            pets.removeAll()
            mode = .walk(target: x + (facingLeft ? 1 : -1) * 120 * scale / 3, run: true)
        } else {
            if mode != .sit { set(.sit, for: 50) }
            say(["purrr", "♥", "mrrp!", "more"].randomElement()!)
        }
    }

    private func grab() {
        mode = .held
        stage?.say(nil)
    }

    private func drag(to point: NSPoint) {
        guard mode == .held else { return }
        // Held by the scruff: the top middle of the sprite follows the pointer.
        x = point.x - spriteSize.width / 2
        y = point.y - spriteSize.height + scale * 3
        if let floor = Optional(floor()) { render(floor: floor) }
    }

    private func drop() {
        guard mode == .held else { return }
        fallSpeed = 0
        mode = .falling
    }
}

// MARK: - Stage

/// The panel's content: the sprite, its speech bubble and the hearts and z's it gives off.
final class CatStageView: NSView {
    enum Puff { case heart, zee }

    var coat: CatCoat = .black { didSet { if coat != oldValue { redraw() } } }
    var scale: CGFloat = 3 { didSet { if scale != oldValue { layoutSprite(); redraw() } } }
    var onPet: () -> Void = {}
    var onGrab: () -> Void = {}
    var onDrag: (NSPoint) -> Void = { _ in }
    var onDrop: () -> Void = {}

    private let sprite = CALayer()
    private var bubble: NSHostingView<CatBubble>?
    private var current: (CatFrame, Bool, Bool) = (.stand, false, false)
    private var downAt: NSPoint?
    private var dragging = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = CALayer()
        wantsLayer = true
        sprite.magnificationFilter = .nearest
        sprite.contentsGravity = .resize
        layer?.addSublayer(sprite)
        layoutSprite()
    }

    required init?(coder: NSCoder) { fatalError() }

    private var spriteFrame: CGRect {
        let w = CGFloat(CatSprites.width + 2) * scale, h = CGFloat(CatSprites.height + 2) * scale
        return CGRect(x: (bounds.width - w) / 2, y: 0, width: w, height: h)
    }

    private func layoutSprite() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.frame = spriteFrame
        CATransaction.commit()
    }

    func show(_ frame: CatFrame, blink: Bool, flipped: Bool) {
        guard current != (frame, blink, flipped) || sprite.contents == nil else { return }
        current = (frame, blink, flipped)
        redraw()
    }

    private func redraw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = CatArt.image(current.0, coat: coat, blink: current.1, flipped: current.2)
        CATransaction.commit()
    }

    func say(_ text: String?) {
        guard let text else {
            if let bubble {
                NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; bubble.animator().alphaValue = 0 },
                                                     completionHandler: { [weak bubble] in bubble?.removeFromSuperview() })
                self.bubble = nil
            }
            return
        }
        bubble?.removeFromSuperview()
        let view = NSHostingView(rootView: CatBubble(text: text))
        let size = view.fittingSize
        let top = spriteFrame.maxY - scale * 2
        view.frame = NSRect(x: ((bounds.width - size.width) / 2).rounded(), y: top, width: size.width, height: size.height)
        view.alphaValue = 0
        addSubview(view)
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; view.animator().alphaValue = 1 }
        bubble = view
    }

    /// A heart or a z that floats up and fades.
    func puff(_ kind: Puff, facingLeft: Bool) {
        guard let layer else { return }
        let rows = kind == .heart ? CatSprites.heart : CatSprites.zee
        let image = CatArt.particle(rows, coat: kind == .heart ? .ginger : coat == .white ? .gray : .white)
        let particle = CALayer()
        particle.contents = image
        particle.magnificationFilter = .nearest
        let w = CGFloat(rows[0].count) * scale * 0.67, h = CGFloat(rows.count) * scale * 0.67
        let head = spriteFrame
        let startX = facingLeft ? head.minX + head.width * 0.25 : head.minX + head.width * 0.72
        particle.frame = CGRect(x: startX - w / 2, y: head.minY + head.height * (kind == .zee ? 0.45 : 0.7), width: w, height: h)
        layer.addSublayer(particle)
        let rise = CABasicAnimation(keyPath: "position.y")
        rise.byValue = 34
        let drift = CABasicAnimation(keyPath: "position.x")
        drift.byValue = (facingLeft ? -1 : 1) * 10
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.15, 0.6, 1]
        let group = CAAnimationGroup()
        group.animations = [rise, drift, fade]
        group.duration = 1.6
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        particle.add(group, forKey: "puff")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { particle.removeFromSuperlayer() }
    }

    // MARK: Mouse

    override func hitTest(_ point: NSPoint) -> NSView? {
        spriteFrame.insetBy(dx: scale * 2, dy: scale).contains(convert(point, from: superview)) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        downAt = NSEvent.mouseLocation
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        let point = NSEvent.mouseLocation
        if !dragging, let start = downAt, hypot(point.x - start.x, point.y - start.y) > 4 {
            dragging = true
            NSCursor.closedHand.push()
            onGrab()
        }
        if dragging { onDrag(point) }
    }

    override func mouseUp(with event: NSEvent) {
        if dragging {
            NSCursor.pop()
            onDrop()
        } else {
            onPet()
        }
        dragging = false
        downAt = nil
    }
}

/// What the cat says, on a small dark card with a lit edge.
struct CatBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(Color.white.opacity(0.92))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        Color(white: 0.07).opacity(0.94)
                            .shadow(.inner(color: Color.white.opacity(0.22), radius: 0.6, x: 0.4, y: 0.8))
                    )
                    .shadow(color: Color.black.opacity(0.45), radius: 4, y: 2)
            }
            .fixedSize()
            .padding(6)
    }
}

extension GadgetSettings {
    var coat: CatCoat { catCoat }
}
