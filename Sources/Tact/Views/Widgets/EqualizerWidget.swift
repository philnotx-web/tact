import SwiftUI
import AppKit

// MARK: - Equalizer
//
// After the display on stole.cc: two level meters (left, right), a spectrum of
// 24 bands from 40 Hz to 16 kHz in 14 segments each, peaks that hang for a moment
// and then fall, a scale in hertz and the title running along in a 5 × 7 dot font.
// Bars jump up at once and fall with gravity. Unlit segments stay faintly visible.

struct EqualizerWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var player: NowPlayingService
    @EnvironmentObject private var model: TactModel
    @ObservedObject private var spectrum = SpectrumService.shared
    @Environment(\.tactStyle) private var style
    @Environment(\.tactPreview) private var preview
    @Environment(\.surfaceVisible) private var visible
    @ObservedObject private var power = PowerState.shared
    @State private var meter = EqualizerMeter()
    /// Keeps drawing for a moment after the music stops, so everything falls to rest.
    @State private var settling = false

    private var useLive: Bool { (widget.options.eqLive ?? true) && spectrum.isLive }
    private var eqStyle: EqualizerStyle { EqualizerStyle.from(widget.options.eqStyle) }
    private var playing: Bool { player.info?.isPlaying == true }

    private var marquee: String {
        guard let info = player.info else { return "TACT  ·  NO SIGNAL" }
        let parts = [info.title, info.artist].filter { !$0.isEmpty }
        return parts.joined(separator: "  ·  ")
    }

    var body: some View {
        Group {
            switch form {
            case .desktop:
                Group {
                    if eqStyle.isVisualizer {
                        visualizer.padding(8)
                    } else {
                        display(bands: widget.size == .small ? 12 : 24, segments: widget.size == .small ? 12 : 14,
                                scale: widget.size != .small)
                            .padding(14)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { cycle() }
            case .tile(let side):
                if eqStyle.isVisualizer {
                    visualizer.padding(side * 0.06)
                } else {
                    display(bands: widget.size == .small ? 8 : 16, segments: 8, scale: false, meters: false, title: false)
                        .padding(side * 0.14)
                }
            case .card:
                VStack(alignment: .leading, spacing: 12) {
                    Group {
                        if eqStyle.isVisualizer { visualizer } else { display(bands: 24, segments: 14, scale: true) }
                    }
                    .frame(height: 150)
                    Picker("Style", selection: Binding(
                        get: { eqStyle },
                        set: { value in model.updateWidget(widget.id) { $0.options.eqStyle = value.rawValue } }
                    )) {
                        ForEach(EqualizerStyle.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    Toggle("Follow the real sound", isOn: Binding(
                        get: { widget.options.eqLive ?? true },
                        set: { value in model.updateWidget(widget.id) { $0.options.eqLive = value } }
                    ))
                    .font(style.font(12))
                    PlaybackControls(size: 15, spacing: 14)
                        .frame(maxWidth: .infinity)
                }
                .padding(16)
            }
        }
        .onChange(of: playing) { now in
            if !now {
                settling = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { settling = false }
            }
        }
    }

    @State private var box = VisualizerBox()

    @ViewBuilder
    private var visualizer: some View {
        if eqStyle == .columns {
            MeterView(playing: playing, live: useLive, still: preview, covered: !visible,
                      palette: CoverColors.palette(of: player.info != nil ? player.artwork : nil))
        } else {
            drawn
        }
    }

    /// One of stole.cc's visualizers, in the colours of the cover.
    private var drawn: some View {
        let paused = preview || power.reduced || !visible || (!playing && !settling)
        let look = eqStyle
        return TimelineView(.animation(minimumInterval: 1 / 24, paused: paused)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let art = player.info != nil ? player.artwork : nil
            let sound: (fine: [Double], wave: [Double]) = {
                if playing && useLive { return (spectrum.fine, spectrum.wave) }
                if playing || preview { return VisualizerBox.simulate(at: preview ? 1.3 : t) }
                return (Array(repeating: 0, count: SpectrumFineCount.value), Array(repeating: 0, count: 256))
            }()
            let _ = box.reader.update(fine: sound.fine, wave: sound.wave, playing: playing || preview,
                                      palette: CoverColors.palette(of: art), now: t)
            let viz = box.visualizer(for: look)
            let reader = box.reader
            // The time goes into the canvas: SwiftUI redraws a Canvas only when what it was
            // given changes, and the visualizer and the reader are the same objects every frame.
            Canvas { canvas, size in
                guard t > 0 else { return }
                viz.draw(canvas, size: size, a: reader, art: art)
            }
            .shadow(color: reader.colour(1).color(0.4), radius: 4)
        }
    }

    private func cycle() {
        model.updateWidget(widget.id) { $0.options.eqStyle = eqStyle.next.rawValue }
    }

    private func display(bands: Int, segments: Int, scale: Bool, meters: Bool = true, title: Bool = true) -> some View {
        let paused = preview || power.reduced || !visible || (!playing && !settling)
        let look = eqStyle
        return TimelineView(.animation(minimumInterval: 1 / 24, paused: paused)) { context in
            let date = context.date
            let raw: (bands: [Double], stereo: [Double]) = {
                if preview { return EqualizerMeter.simulate(bands: bands, at: 1.3) }
                guard playing else { return (Array(repeating: 0, count: bands), [0, 0]) }
                if useLive { return (spectrum.levels(count: bands), [spectrum.stereo.left, spectrum.stereo.right]) }
                return EqualizerMeter.simulate(bands: bands, at: date.timeIntervalSinceReferenceDate)
            }()
            let _ = meter.step(raw: raw.bands, stereo: raw.stereo, at: date)
            let lit = playing || !meter.isQuiet
            let palette = EqualizerPalette(look: look, style: style, lit: lit)
            let text = marquee
            Canvas { canvas, size in
                EqualizerDrawing(meter: meter, palette: palette, look: look, segments: segments,
                                 meters: meters, scale: scale, title: title ? text : nil,
                                 scroll: playing ? date.timeIntervalSinceReferenceDate : 0)
                    .draw(in: canvas, size: size)
            }
            .background {
                if look == .lcd { LCDPanel(lit: lit) }
            }
        }
    }
}

extension EqualizerPalette {
    init(look: EqualizerStyle, style: ResolvedStyle, lit: Bool) {
        if look == .lcd {
            self = .lcd
        } else {
            self = .glass(peak: style.spotColor.map { $0.luminance > 0.1 ? $0.color : Color.primary } ?? style.accentTint)
        }
    }
}

/// Keeps the reader and one visualizer of each kind for a widget, so their motion carries on.
final class VisualizerBox {
    let reader = MusicReader()
    private var visualizers: [EqualizerStyle: MusicVisualizer] = [:]

    func visualizer(for style: EqualizerStyle) -> MusicVisualizer {
        if let existing = visualizers[style] { return existing }
        let made: MusicVisualizer
        switch style {
        case .ring: made = RingVisualizer()
        case .waves: made = WavesVisualizer()
        case .orb: made = OrbVisualizer()
        case .terrain: made = TerrainVisualizer()
        case .ascii: made = AsciiVisualizer()
        default: made = BarsVisualizer()
        }
        visualizers[style] = made
        return made
    }

    /// A beat that moves like music, for when the real sound can't be heard.
    static func simulate(at t: Double) -> (fine: [Double], wave: [Double]) {
        let simulated = EqualizerMeter.simulate(bands: SpectrumFineCount.value, at: t)
        let beat = 60.0 / 132, phase = (t / beat).truncatingRemainder(dividingBy: 1), kick = exp(-phase * 7)
        let wave: [Double] = (0..<256).map { j -> Double in
            let carrier: Double = sin(Double(j) * 0.3 + t * 18)
            return 0.35 * carrier * (0.4 + kick) + 0.1 * sin(Double(j) * 1.7 + t * 5)
        }
        return (simulated.bands, wave)
    }
}
