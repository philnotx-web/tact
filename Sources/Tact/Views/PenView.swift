import AppKit
import SwiftUI
import simd

/// The pen with everybody in it, live.
struct PenView: View {
    let kinds: [PetKind]
    let coat: CatCoat
    let plan: PenPlan

    @Environment(\.surfaceVisible) private var visible
    @Environment(\.tactPreview) private var preview
    @State private var life: PenLife

    init(kinds: [PetKind], coat: CatCoat, size: CGSize, margin: CGFloat) {
        self.kinds = kinds
        self.coat = coat
        let plan = PenPlan(size: size, margin: margin)
        self.plan = plan
        _life = State(initialValue: PenLife(plan: plan))
    }

    private func onPicture(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + plan.margin, y: p.y + plan.margin) }

    var body: some View {
        PenStage(life: life, plan: plan, kinds: kinds, coat: coat, covered: !visible || preview)
            .frame(width: plan.size.width + plan.margin * 2, height: plan.size.height + plan.margin * 2)
            .padding(-plan.margin)
            .frame(width: plan.size.width, height: plan.size.height)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let at): life.pointer = onPicture(at)
                case .ended: life.pointer = nil
                }
            }
            .onTapGesture { at in life.tap(at: onPicture(at)) }
            .accessibilityElement()
            .accessibilityLabel("Pets: " + kinds.map(\.title).joined(separator: ", "))
    }
}

private struct PenStage: NSViewRepresentable {
    let life: PenLife
    let plan: PenPlan
    let kinds: [PetKind]
    let coat: CatCoat
    let covered: Bool

    func makeNSView(context: Context) -> PenLayerView { PenLayerView(frame: .zero) }

    func updateNSView(_ view: PenLayerView, context: Context) {
        life.configure(plan: plan, kinds: kinds, coat: coat)
        view.life = life
        view.covered = covered
        view.render()
        view.wake()
    }
}

@MainActor
final class PenLayerView: SculptLayerView {
    private let scene = PenScene()

    override init(frame: NSRect) {
        super.init(frame: frame)
        scene.onWorld = { [weak self] in self?.render() }
    }

    required init?(coder: NSCoder) { fatalError() }

    var life: PenLife? {
        didSet {
            guard life !== oldValue else { return }
            life?.onStir = { [weak self] in
                self?.fps = 30
                self?.wake()
            }
        }
    }

    override func advance(_ dt: Double) -> Bool {
        guard let life else { return false }
        life.advance(Float(dt))
        // Asleep they only breathe.
        fps = life.isCalm ? 12 : 30
        return true
    }

    override func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? {
        guard let life else { return nil }
        guard StageEngine.ready(.pen, onReady: { [weak self] in self?.render(); self?.wake() }) != nil,
              let subject = scene.subject(life.plan, life.light, pad: life.hasClaude, actors: life.actors(), scale: scale) else { return nil }
        return SculptEngine.Frame(subject: subject, uniforms: SculptUniforms())
    }
}

/// One pet looking at you, for the Dock: drawn once and kept.
struct PetPortrait: View {
    let kind: PetKind
    let coat: CatCoat
    let side: CGFloat
    @State private var image: CGImage?
    private static var kept: [String: CGImage] = [:]

    private var key: String { "\(kind.rawValue)|\(coat.rawValue)|\(Int(side.rounded()))" }

    var body: some View {
        ZStack {
            Color(red: 0.36, green: 0.60, blue: 0.22)
            if let image = Self.kept[key] ?? image {
                Image(decorative: image, scale: 2).resizable()
            }
        }
        .frame(width: side, height: side)
        .task(id: key) {
            guard Self.kept[key] == nil else { return }
            let key = key, scale: Float = 2
            guard await StageEngine.loaded(.pen) != nil, let engine = SculptEngine.shared else { return }
            let plan = PenPlan(portrait: side.rounded())
            var actor = PenActor(PenLife.shape(kind), at: SIMD3(0, 0.008, 0), heading: -0.24, size: 1)
            actor.head.x = 0.16
            actor.more.x = 1.1
            PenLife.dress(&actor, kind, coat)
            let pixels = Int((side.rounded() * CGFloat(scale)).rounded())
            let ready = actor
            let made = await Task.detached(priority: .utility) { () -> CGImage? in
                guard let subject = PenScene().subject(plan, PenLight(night: 0, dusk: 0), pad: false, actors: [ready], scale: scale, wait: true) else { return nil }
                return await engine.picture(subject, SculptUniforms(), width: pixels, height: pixels)
            }.value
            guard let made else { return }
            if Self.kept.count > 24 { Self.kept.removeAll() }
            Self.kept[key] = made
            image = made
        }
    }
}
