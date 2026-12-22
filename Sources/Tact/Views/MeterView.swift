import AppKit
import SwiftUI
import simd

/// The equalizer as a row of glass columns (`MeterScene`), in the colours of the cover.
struct MeterView: NSViewRepresentable {
    let playing: Bool
    /// The real sound can be heard; otherwise a beat that moves like music.
    let live: Bool
    /// One picture for the editor, nothing moves.
    let still: Bool
    let covered: Bool
    let palette: CoverPalette

    func makeNSView(context: Context) -> MeterLayerView { MeterLayerView(frame: .zero) }

    func updateNSView(_ view: MeterLayerView, context: Context) {
        view.set(playing: playing, live: live, still: still, palette: palette)
        view.covered = covered || still
    }
}

@MainActor
final class MeterLayerView: SculptLayerView {
    private let reader = MusicReader()
    private var plan: MeterPlan?
    private var bands: [Double] = []
    private var caps: [Double] = [], falling: [Double] = []
    private var playing = false, live = false, still = false
    private var palette = CoverPalette.fallback
    /// When the music stopped: the columns sink, then the pictures end.
    private var stopped = 0.0

    func set(playing: Bool, live: Bool, still: Bool, palette: CoverPalette) {
        let changed = playing != self.playing || palette != self.palette || still != self.still
        if self.playing, !playing { stopped = CACurrentMediaTime() }
        self.playing = playing
        self.live = live
        self.still = still
        self.palette = palette
        guard changed || bands.isEmpty else { return }
        if stopped == 0 { stopped = CACurrentMediaTime() }
        if still || bands.isEmpty { listen(at: 1.3) }
        render()
        wake()
    }

    override func advance(_ dt: Double) -> Bool {
        let now = CACurrentMediaTime()
        listen(at: now)
        return playing || now - stopped < 2.5
    }

    private func listen(at time: Double) {
        let sound: (fine: [Double], wave: [Double])
        if playing, live, !still { sound = (SpectrumService.shared.fine, SpectrumService.shared.wave) }
        else if playing || still { sound = VisualizerBox.simulate(at: time) }
        else { sound = (Array(repeating: 0, count: SpectrumFineCount.value), []) }
        reader.update(fine: sound.fine, wave: sound.wave, playing: playing || still, palette: palette, now: time)
        let count = plan?.count ?? 16
        if bands.count != count {
            bands = .init(repeating: 0, count: count)
            caps = bands
            falling = bands
        }
        reader.bands(&bands, up: 34, down: 8)
        for i in bands.indices {
            if bands[i] >= caps[i] { caps[i] = bands[i]; falling[i] = 0 } else {
                // They hang for a moment, then fall faster and faster.
                falling[i] += reader.dt * 1.8
                caps[i] = max(bands[i], caps[i] - falling[i] * reader.dt)
            }
        }
    }

    override func picture(size: SIMD2<Float>, scale: Float) -> SculptEngine.Frame? {
        guard StageEngine.ready(.meter, onReady: { [weak self] in self?.render(); self?.wake() }) != nil else { return nil }
        let size = CGSize(width: CGFloat(size.x), height: CGFloat(size.y))
        if plan?.size != size {
            plan = MeterPlan(size: size)
            if bands.count != plan?.count { listen(at: still ? 1.3 : CACurrentMediaTime()) }
        }
        guard let plan else { return nil }
        func linear(_ c: RGB) -> SIMD3<Float> { SculptLook.linear(SIMD3(Float(c.r), Float(c.g), Float(c.b)) / 255) }
        let bars = zip(bands, caps).map { SIMD2(Float(min(1, $0)), Float(min(1.05, $1))) }
        guard let subject = MeterScene.subject(plan, bars: bars, colours: (linear(reader.colour(0)), linear(reader.colour(0.55)), linear(reader.colour(1))),
                                               beat: Float(reader.beat), scale: scale) else { return nil }
        return SculptEngine.Frame(subject: subject, uniforms: SculptUniforms())
    }
}

/// The cover as a pane of glass with an edge: it stands off the widget, throws a shadow in
/// its own colour and leans towards the pointer. Nothing moves until the pointer comes.
struct CoverSlab: View {
    let image: NSImage?
    let side: CGFloat
    let cornerRadius: CGFloat
    /// Where the pointer is on the cover, -1…1 each way.
    @State private var lean = CGSize.zero
    @State private var near = false
    @ObservedObject private var power = PowerState.shared

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }
    private var glow: Color {
        image == nil ? .black.opacity(0.28) : CoverColors.palette(of: image).low.scaled(0.55).color(0.55)
    }

    var body: some View {
        ArtworkView(image: image, cornerRadius: cornerRadius)
            .overlay {
                // Light over the glass; it wanders as the cover leans.
                shape.fill(LinearGradient(
                    stops: [.init(color: .white.opacity(near ? 0.30 : 0.16), location: 0), .init(color: .white.opacity(0.03), location: 0.42), .init(color: .clear, location: 0.43)],
                    startPoint: UnitPoint(x: 0.05 + lean.width * 0.25, y: lean.height * 0.25), endPoint: UnitPoint(x: 0.95 + lean.width * 0.25, y: 1 + lean.height * 0.25)
                ))
                .blendMode(.plusLighter)
            }
            .overlay {
                // The cut edge: bright above, dark below.
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.10), .black.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
            .frame(width: side, height: side)
            .shadow(color: .black.opacity(0.30), radius: 1.5, y: 1)
            .shadow(color: glow, radius: side * (near ? 0.085 : 0.055), x: -lean.width * side * 0.03, y: side * (near ? 0.065 : 0.045) - lean.height * side * 0.02)
            .rotation3DEffect(.degrees(Double(-lean.height) * 9), axis: (1, 0, 0), perspective: 0.55)
            .rotation3DEffect(.degrees(Double(lean.width) * 9), axis: (0, 1, 0), perspective: 0.55)
            .scaleEffect(near ? 1.025 : 1)
            .frame(width: side, height: side)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard !power.reduced else { return }
                switch phase {
                case .active(let p):
                    withAnimation(.easeOut(duration: near ? 0.12 : 0.28)) {
                        near = true
                        lean = CGSize(width: min(1, max(-1, p.x / side * 2 - 1)), height: min(1, max(-1, p.y / side * 2 - 1)))
                    }
                case .ended:
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.72)) { near = false; lean = .zero }
                }
            }
    }
}
