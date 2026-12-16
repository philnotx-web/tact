import SwiftUI
import AppKit

// MARK: - Ambience

struct AmbiencePage: View {
    @EnvironmentObject private var model: TactModel
    private var ambience: Binding<AmbienceSettings> { $model.config.ambience }

    var body: some View {
        StudioCard {
            DividedStack {
                StudioToggle(title: "Show on your desktop",
                             caption: "Over your wallpaper, under widgets and windows. It never takes a click, and it rests while Tact saves power.",
                             isOn: ambience.isEnabled)
            }
        }
        AmbiencePreview(settings: model.config.ambience)
        StudioCard(title: "Effect") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(AmbienceEffect.allCases) { effect in
                    let selected = model.config.ambience.effect == effect
                    Button {
                        model.config.ambience.effect = effect
                        if !model.config.ambience.isEnabled { model.config.ambience.isEnabled = true }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: effect.symbol)
                                .font(.system(size: 20, weight: .medium))
                                .frame(height: 28)
                            Text(effect.title).font(.system(size: 11, weight: selected ? .semibold : .regular))
                        }
                        .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.85))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected ? Color.accentColor : Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(selected ? 0.25 : 0.06), lineWidth: 0.6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(effect.blurb)
                }
            }
            Text(model.config.ambience.effect.blurb)
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        HStack(alignment: .top, spacing: 18) {
            StudioCard(title: "Motion") {
                VStack(alignment: .leading, spacing: 14) {
                    StudioSlider(title: "Amount", value: ambience.amount, low: "circle.dotted", high: "circle.grid.3x3.fill",
                                 valueText: "\(Int((model.config.ambience.amount * 100).rounded())) %")
                    StudioSlider(title: "Speed", value: ambience.speed, low: "tortoise", high: "hare",
                                 valueText: "\(Int((model.config.ambience.speed * 100).rounded())) %")
                    StudioSlider(title: "Visibility", value: ambience.visibility, low: "eye.slash", high: "eye",
                                 valueText: "\(Int((model.config.ambience.visibility * 100).rounded())) %")
                }
            }
            StudioCard(title: "Colour", caption: model.config.ambience.effect == .embers ? "Embers keep the colours of fire." : nil) {
                VStack(alignment: .leading, spacing: 12) {
                    ChipPicker(options: AmbienceTint.allCases.map { .init(value: $0, title: $0.title) }, selection: ambience.tint)
                    if model.config.ambience.tint == .custom {
                        StudioRow(title: "Colour") {
                            ColorPicker("", selection: Binding(
                                get: { model.config.ambience.color.color },
                                set: { model.config.ambience.color = RGBA(NSColor($0)) }
                            ), supportsOpacity: false)
                            .labelsHidden()
                        }
                    }
                }
            }
        }
    }
}

/// The effect live, on your wallpaper.
private struct AmbiencePreview: View {
    let settings: AmbienceSettings
    @EnvironmentObject private var wallpaper: WallpaperProvider

    var body: some View {
        ZStack {
            Color.black
                .overlay {
                    if let image = wallpaper.image {
                        Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    }
                }
            AmbienceRepresentable(settings: settings, tint: AmbienceController.tint(for: settings))
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 0.7)
        }
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }
}

private struct AmbienceRepresentable: NSViewRepresentable {
    let settings: AmbienceSettings
    let tint: NSColor

    func makeNSView(context: Context) -> AmbienceView {
        AmbienceView(frame: .zero)
    }

    func updateNSView(_ view: AmbienceView, context: Context) {
        var shown = settings
        shown.isEnabled = true
        view.show(shown, tint: tint)
    }
}
