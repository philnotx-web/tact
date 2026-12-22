import AppKit
import SwiftUI
import simd

/// The turntable: the 3D model, and over it what has to be sharp or can be touched. The
/// front of the model faces you squarely, so writing and signs lie on it without bending.
struct TurntableModel: View {
    let plan: DeckPlan
    let finish: DeckFinish
    let spot: Color
    let artwork: NSImage?
    let playing: Bool
    let hasTrack: Bool
    let title: String
    let artist: String
    /// Changes with the song: the arm goes back to the start.
    let trackKey: String
    let progress: (Date) -> Double
    let elapsed: (Date) -> String
    let volume: Double
    var onToggle: () -> Void = {}
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    var onVolume: (Double) -> Void = { _ in }

    @Environment(\.tactStyle) private var style
    @Environment(\.surfaceVisible) private var visible
    @ObservedObject private var power = PowerState.shared
    @State private var pressed = SIMD3<Float>(0, 0, 0)
    @State private var hoveringRecord = false
    @State private var dragStart: Double?

    private var light: Bool { finish.index == 2 }
    /// Its front is black glass; on a widget's surface the writing is the widget's own.
    private var ownCase: Bool { plan.shape == .console }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Once a second is enough for the arm.
            TimelineView(.periodic(from: .now, by: playing && visible ? 1 : 3600)) { context in
                stage(context.date)
            }
            recordArea
            if plan.shape != .record {
                key(0, playing ? .pause : .play, playing ? "Pause" : "Play", onToggle)
                key(1, .previous, "Previous", onPrevious)
                key(2, .next, "Next", onNext)
                display
                knob
            }
        }
        .frame(width: plan.size.width, height: plan.size.height, alignment: .topLeading)
    }

    private func stage(_ date: Date) -> some View {
        let side = CGFloat(plan.radius * plan.camera.scale * 2).rounded()
        let picture = RecordPicture.image(diameter: side, artwork: artwork, kind: finish.picture ? .picture : .black,
                                          labelRadius: side / 2 * CGFloat(plan.label / plan.radius), lit: true)
        return DeckStage(
            plan: plan, finish: finish,
            arm: hasTrack ? plan.playAngle(progress: progress(date)) : plan.restAngle,
            down: playing || !hasTrack, volume: Float(volume), pressed: pressed,
            picture: picture, pictureSide: side, spinning: playing && visible && !power.reduced, covered: !visible
        )
        .frame(width: plan.size.width + plan.margin * 2, height: plan.size.height + plan.margin * 2)
        .offset(x: -plan.margin, y: -plan.margin)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// From the model's own picture to this view.
    private func place(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: -plan.margin, dy: -plan.margin) }

    // MARK: Record

    private var recordArea: some View {
        let c = SIMD3(plan.record.x, DeckPlan.recordTop, plan.record.y)
        func at(_ dx: Float, _ dz: Float) -> CGPoint { plan.camera.project(c + SIMD3(dx, 0, dz) * plan.radius).point }
        let left = at(-1, 0), right = at(1, 0), top = at(0, -1), bottom = at(0, 1), middle = at(0, 0)
        let rect = place(CGRect(x: left.x, y: top.y, width: right.x - left.x, height: bottom.y - top.y))
        return ZStack {
            Ellipse().fill(Color.clear)
            if hoveringRecord {
                Image(systemName: playing ? "pause.fill" : hasTrack ? "play.fill" : "music.note")
                    .font(.system(size: rect.width * 0.075, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: rect.width * 0.2, height: rect.width * 0.2)
                    .background(Circle().fill(Color.black.opacity(0.5)))
                    .offset(y: middle.y - plan.margin - rect.midY)
                    .transition(.opacity)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .contentShape(Ellipse())
        .onHover { over in withAnimation(.easeOut(duration: 0.15)) { hoveringRecord = over } }
        .onTapGesture { onToggle() }
        .position(x: rect.midX, y: rect.midY)
        .accessibilityElement()
        .accessibilityLabel(playing ? "Pause" : "Play")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
    }

    // MARK: Keys

    private func key(_ index: Int, _ glyph: DeckGlyph, _ label: String, _ action: @escaping () -> Void) -> some View {
        let rect = place(plan.frame(plan.keys[index]))
        let down = pressed[index] > 0.5
        return DeckGlyphShape(glyph: glyph)
            .fill(light ? Color(white: 0.13) : Color.white.opacity(0.86))
            .shadow(color: light ? .white.opacity(0.6) : .black.opacity(0.7), radius: 0, y: light ? 0.7 : -0.7)
            .frame(width: rect.height * 0.36, height: rect.height * 0.36)
            .scaleEffect(down ? 0.94 : 1)
            .opacity(down ? 0.7 : 1)
            .frame(width: rect.width, height: rect.height)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if pressed[index] == 0 { pressed[index] = 1 } }
                    .onEnded { drag in
                        pressed[index] = 0
                        // Let go elsewhere (or the widget was dragged away): nothing was pressed.
                        if CGRect(origin: .zero, size: rect.size).insetBy(dx: -8, dy: -8).contains(drag.location) { action() }
                    }
            )
            .position(x: rect.midX, y: rect.midY)
            .help(label)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    // MARK: Display

    private var display: some View {
        let rect = place(plan.frame(plan.glass))
        let ink: Color = ownCase ? .white : .primary
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(hasTrack ? title : "No record")
                    .font(ownCase ? .system(size: 11.5, weight: .semibold) : style.titleFont(12))
                    .foregroundStyle(ink.opacity(0.95))
                Text(hasTrack ? artist : "Play something")
                    .font(ownCase ? .system(size: 10.5) : style.font(11))
                    .foregroundStyle(ink.opacity(0.55))
            }
            .lineLimit(1)
            Spacer(minLength: 2)
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(playing ? spot : ink.opacity(0.18))
                        .frame(width: 4, height: 4)
                        .shadow(color: playing ? spot : .clear, radius: 3)
                    Text("33")
                        .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(ink.opacity(playing ? 0.75 : 0.35))
                }
                TimelineView(.periodic(from: .now, by: playing && visible ? 1 : 3600)) { context in
                    Text(elapsed(context.date))
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(ink.opacity(0.5))
                }
            }
            .fixedSize()
            .layoutPriority(1)
        }
        // Lit from within, like an OLED behind glass.
        .shadow(color: ownCase ? .white.opacity(0.22) : .clear, radius: 3)
        .padding(.horizontal, 9)
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    // MARK: Knob

    private var knob: some View {
        let spotAt = plan.camera.project(SIMD3(plan.knob.x, 0.05, plan.knob.y)).point
        let level = min(max(volume, 0), 1)
        let side = CGFloat(plan.knobRadius * plan.camera.scale) * 2 + 16
        return Circle()
            .fill(Color.clear)
            .contentShape(Circle())
            .frame(width: side, height: side)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let origin = dragStart ?? level
                        if dragStart == nil { dragStart = level }
                        onVolume(min(max(origin + Double(drag.translation.width - drag.translation.height) / 160, 0), 1))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .position(x: spotAt.x - plan.margin, y: spotAt.y - plan.margin)
            .help("Volume")
            .accessibilityElement()
            .accessibilityLabel("Volume")
            .accessibilityValue("\(Int((level * 100).rounded())) percent")
            .accessibilityAdjustableAction { onVolume(min(max(level + ($0 == .increment ? 0.06 : -0.06), 0), 1)) }
    }
}

// MARK: - Stage

/// The model over the turning record.
struct DeckStage: NSViewRepresentable {
    let plan: DeckPlan
    let finish: DeckFinish
    let arm: Float
    let down: Bool
    let volume: Float
    let pressed: SIMD3<Float>
    let picture: CGImage?
    let pictureSide: CGFloat
    let spinning: Bool
    let covered: Bool

    func makeNSView(context: Context) -> DeckStageView { DeckStageView(frame: .zero) }

    func updateNSView(_ view: DeckStageView, context: Context) { view.show(self) }
}

final class DeckStageView: NSView {
    private let record = SpinningPictureView(frame: .zero)
    private let model = DeckLayerView(frame: .zero)
    private var shown: (plan: DeckPlan, side: CGFloat)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [record, model] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
        // Until the model is there, a record without its table would look odd.
        record.isHidden = true
        model.onFirstPicture = { [weak self] in self?.record.isHidden = false }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ stage: DeckStage) {
        if shown?.plan != stage.plan || shown?.side != stage.pictureSide {
            shown = (stage.plan, stage.pictureSide)
            let units = stage.finish.picture ? stage.plan.radius - 0.004 : stage.plan.radius
            let t = stage.plan.recordTransform(diameter: stage.pictureSide, over: units)
            // Layers count upwards from the bottom, the plan downwards from the top.
            let high = stage.plan.size.height + stage.plan.margin * 2, w = t.m44
            var m = CATransform3DIdentity
            m.m11 = t.m11 / w; m.m12 = 0; m.m14 = 0
            m.m21 = -t.m21 / w; m.m22 = (t.m22 - high * t.m24) / w; m.m24 = -t.m24 / w
            m.m41 = t.m41 / w; m.m42 = high - t.m42 / w; m.m44 = 1
            record.pose = (stage.pictureSide, m)
        }
        record.update(image: stage.picture, spinning: stage.spinning, rpm: 100.0 / 3)
        model.show(stage)
    }
}

/// Draws the model whenever the arm, a key or the knob moves. The arm behaves like one with a
/// lift: up, across, down.
@MainActor
final class DeckLayerView: SculptLayerView {
    private var plan: DeckPlan?
    private var finish = DeckFinish()
    private var pose = DeckPose(arm: .pi / 2)
    private var goal = DeckPose(arm: .pi / 2)
    private var down = false
    private var swing: Float = 0
    private var started = false
    private var shown = false
    /// Pictures that are gone at once are drawn with less care.
    private var moving = false
    var onFirstPicture: (() -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        fps = 60
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ stage: DeckStage) {
        let changed = plan != stage.plan || finish != stage.finish
        plan = stage.plan
        finish = stage.finish
        covered = stage.covered
        goal.arm = stage.arm
        goal.volume = stage.volume
        goal.pressed = stage.pressed
        down = stage.down
        if !started {
            started = true
            settle()
        }
        // By itself the arm creeps on far too little to see: it is drawn once it has moved a bit.
        let creeps = abs(goal.arm - pose.arm) < 0.02
        if creeps, abs(goal.arm - pose.arm) < 0.0008, goal.volume == pose.volume, goal.pressed == pose.pressed, pose.lift == (down ? 0 : 1), !changed { return }
        if creeps { pose.arm = goal.arm; swing = 0 }
        if !canMove { settle() }
        render()
        wake()
    }

    override func settle() {
        pose = goal
        moving = false
        pose.lift = down ? 0 : 1
        swing = 0
    }

    override func advance(_ dt: Double) -> Bool {
        let dt = Float(dt)
        let away = goal.arm - pose.arm
        let travels = abs(away) > 0.004 || abs(swing) > 0.02
        // The lift works first; the arm swings once it is up.
        let lift: Float = travels || !down ? 1 : 0
        let rise = lift > pose.lift ? dt * 4.5 : dt * 2.2
        pose.lift += min(max(lift - pose.lift, -rise), rise)
        if travels, pose.lift > 0.7 {
            // A spring without overshoot.
            let pull: Float = 5.2
            swing += (away * pull * pull - swing * 2 * pull) * dt
            pose.arm += swing * dt
        } else if !travels {
            pose.arm = goal.arm
            swing = 0
        }
        pose.volume += (goal.volume - pose.volume) * min(1, dt * 22)
        if abs(goal.volume - pose.volume) < 0.002 { pose.volume = goal.volume }
        for i in 0..<3 {
            pose.pressed[i] += (goal.pressed[i] - pose.pressed[i]) * min(1, dt * 28)
            if abs(goal.pressed[i] - pose.pressed[i]) < 0.02 { pose.pressed[i] = goal.pressed[i] }
        }
        moving = travels || pose.lift != lift || pose.volume != goal.volume || pose.pressed != goal.pressed
        fps = (window?.backingScaleFactor ?? 1) > 1.5 ? 40 : 60
        return moving
    }

    override func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? {
        guard let plan else { return nil }
        guard StageEngine.ready(.deck, onReady: { [weak self] in self?.render(); self?.wake() }) != nil,
              let subject = DeckScene.subject(DeckScene.uniforms(plan, pose, finish, scale: scale, moving: moving)) else { return nil }
        if !shown {
            shown = true
            onFirstPicture?()
        }
        return SculptEngine.Frame(subject: subject, uniforms: SculptUniforms())
    }
}
