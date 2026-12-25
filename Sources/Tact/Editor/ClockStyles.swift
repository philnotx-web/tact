import SwiftUI
import AppKit

/// Gradient presets as swatches, the two colours, a swap and the direction.
struct ClockGradientControls: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        let clock = model.config.lockClock
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 8) {
                ForEach(ClockGradient.presets) { preset in
                    let selected = clock.gradientStart.hexValue == preset.start && clock.gradientEnd.hexValue == preset.end
                    Button {
                        withAnimation(.snappy) {
                            model.config.lockClock.gradientStart = RGBA(hex: preset.start)
                            model.config.lockClock.gradientEnd = RGBA(hex: preset.end)
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Circle()
                                .fill(LinearGradient(colors: [RGBA(hex: preset.start).color, RGBA(hex: preset.end).color],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 24, height: 24)
                                .overlay(Circle().strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
                                .padding(3)
                                .overlay(Circle().strokeBorder(selected ? Color.white : Color.clear, lineWidth: 2))
                            Text(preset.name).font(.system(size: 9.5)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 14) {
                colorWell("From", \.gradientStart)
                colorWell("To", \.gradientEnd)
                Button {
                    let s = model.config.lockClock
                    model.config.lockClock.gradientStart = s.gradientEnd
                    model.config.lockClock.gradientEnd = s.gradientStart
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                }
                .buttonStyle(.borderless)
                .help("Swap the colours")
                Spacer()
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(clock.gradient)
                    .frame(width: 54, height: 24)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.2), lineWidth: 0.6))
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Direction").font(.system(size: 13))
                    Spacer()
                    Text("\(Int(clock.gradientAngle))°").font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Image(systemName: "arrow.right").foregroundStyle(.secondary).frame(width: 20)
                    Slider(value: $model.config.lockClock.gradientAngle, in: 0...360, step: 15).controlSize(.small)
                    Image(systemName: "arrow.clockwise").foregroundStyle(.secondary).frame(width: 20)
                }
            }
        }
    }

    private func colorWell(_ title: String, _ key: WritableKeyPath<LockClockSettings, RGBA>) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 12)).foregroundStyle(.secondary)
            ColorPicker("", selection: Binding(
                get: { model.config.lockClock[keyPath: key].color },
                set: { model.config.lockClock[keyPath: key] = RGBA(NSColor($0)) }
            ), supportsOpacity: false)
            .labelsHidden()
        }
    }
}

/// Ready-made looks, like the gallery of Lock Screens: one click sets font, weight, width and colour.
struct ClockStylesSection: View {
    @EnvironmentObject private var model: TactModel
    /// The glass samples show the wallpaper once it is there.
    @ObservedObject private var backdrop = DesktopBackdrop.shared
    @EnvironmentObject private var wallpaper: WallpaperProvider

    var body: some View {
        StudioCard(title: "Styles") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 10) {
                ForEach(ClockStyle.all) { style in
                    let preview = styled(style)
                    let selected = matches(preview)
                    Button {
                        withAnimation(.snappy) {
                            var clock = model.config.lockClock
                            style.apply(&clock)
                            model.config.lockClock = clock
                        }
                    } label: {
                        VStack(spacing: 6) {
                            sample(preview)
                                .frame(height: 46)
                                .frame(maxWidth: .infinity)
                                .background {
                                    // The wallpaper fills the tile and stays inside it.
                                    Color.black
                                        .overlay {
                                            if let image = wallpaper.blurred ?? wallpaper.image {
                                                Image(nsImage: image).fillsFrame()
                                            }
                                        }
                                        .overlay(Color.black.opacity(0.35))
                                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                }
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(selected ? Color.accentColor : Color.white.opacity(0.08), lineWidth: selected ? 2 : 0.6))
                            Text(style.name)
                                .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? .primary : .secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func styled(_ style: ClockStyle) -> LockClockSettings {
        var clock = model.config.lockClock
        style.apply(&clock)
        return clock
    }

    private func matches(_ s: LockClockSettings) -> Bool {
        let c = model.config.lockClock
        guard c.font == s.font, c.finish == s.finish, abs(c.weight - s.weight) < 0.01, abs(c.width - s.width) < 0.01 else { return false }
        switch s.finish {
        case .solid: return c.color.hexValue == s.color.hexValue
        case .sculpted: return c.sculptMaterial == s.sculptMaterial && c.sculptTwoColors == s.sculptTwoColors
            && (s.sculptTwoColors ? c.gradientStart.hexValue == s.gradientStart.hexValue : c.color.hexValue == s.color.hexValue)
        case .gradient: return c.gradientStart.hexValue == s.gradientStart.hexValue && c.gradientEnd.hexValue == s.gradientEnd.hexValue
        default: return true
        }
    }

    /// "9:41" in the style, small.
    private func sample(_ s: LockClockSettings) -> some View {
        let text = Text(s.numerals.convert("9:41")).font(Font(s.nsFont(size: 30)))
        return Group {
            switch s.finish {
            case .glass:
                text.foregroundStyle(Color.white.opacity(0.35).shadow(.inner(color: Color.white.opacity(0.95), radius: 0.6, x: 0.6, y: 0.8)))
            case .solid:
                text.foregroundStyle(s.color.color)
            case .gradient:
                text.foregroundStyle(s.gradient)
            case .vibrant:
                text.foregroundStyle(LockClockFace.vibrant(from: wallpaper.averageColor)).blendMode(.plusLighter)
            case .sculpted:
                if let image = SculptSample.image(s.numerals.convert("9:41"), settings: s, size: CGSize(width: 92, height: 42)) {
                    Image(decorative: image, scale: 2)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, 6)
    }
}
