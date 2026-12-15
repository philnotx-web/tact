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
                display(bands: widget.size == .small ? 12 : 24, segments: widget.size == .small ? 12 : 14,
                        scale: widget.size != .small)
                    .padding(14)
                    .contentShape(Rectangle())
                    .onTapGesture { cycle() }
            case .tile(let side):
                display(bands: widget.size == .small ? 8 : 16, segments: 8, scale: false, meters: false, title: false)
                    .padding(side * 0.14)
            case .card:
                VStack(alignment: .leading, spacing: 12) {
                    display(bands: 24, segments: 14, scale: true)
                        .frame(height: 150)
                    Picker("Style", selection: Binding(
                        get: { eqStyle },
                        set: { value in model.updateWidget(widget.id) { $0.options.eqStyle = value.rawValue } }
                    )) {
                        ForEach(EqualizerStyle.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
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

    private func cycle() {
        model.updateWidget(widget.id) { $0.options.eqStyle = eqStyle.next.rawValue }
    }

    private func display(bands: Int, segments: Int, scale: Bool, meters: Bool = true, title: Bool = true) -> some View {
        let paused = preview || power.reduced || (!playing && !settling)
        let look = eqStyle
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { context in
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
