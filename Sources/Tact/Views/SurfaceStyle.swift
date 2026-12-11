import SwiftUI
import AppKit

/// NSVisualEffectView that blurs whatever is behind the window (desktop, other apps).
struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.state = .active
        view.material = material
        view.blendingMode = blending
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
    }
}

/// Optional tint layer that sits inside the glass, under the content.
struct TintLayer: View {
    let style: ResolvedStyle

    var body: some View {
        ZStack {
            if let fill = style.tintFill {
                Rectangle().fill(fill)
            }
            GrainLayer(amount: style.grain, dark: true)
        }
    }
}

struct OptionalColorScheme: ViewModifier {
    let scheme: ColorScheme?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let scheme {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

/// The background, border, shadow and contrast of every Tact surface.
struct TactSurface: ViewModifier {
    let style: ResolvedStyle
    let cornerRadius: CGFloat
    let appearance: AppearanceMode
    let elevated: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let borderAlpha = style.usesNativeGlass ? style.borderOpacity * 0.3 : style.borderOpacity * 0.6
        return content
            .surfaceMaterial(style, shape: shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(borderAlpha), lineWidth: 0.75)
            }
            .surfaceShadow(enabled: elevated && style.shadow && !style.usesNativeGlass)
            .modifier(OptionalColorScheme(scheme: style.preferredScheme(appearance: appearance)))
    }
}

extension View {
    func tactSurface(_ style: ResolvedStyle, radius: CGFloat, appearance: AppearanceMode, elevated: Bool = true) -> some View {
        modifier(TactSurface(style: style, cornerRadius: radius, appearance: appearance, elevated: elevated))
    }

    @ViewBuilder
    func surfaceMaterial(_ style: ResolvedStyle, shape: RoundedRectangle) -> some View {
        switch style.material {
        case .glass:
            self.liquidGlass(style, shape: shape)
        case .vibrancy:
            self.background {
                ZStack {
                    VisualEffectBackground(material: style.vibrancy.material)
                    TintLayer(style: style)
                }
                .clipShape(shape)
            }
        case .solid:
            self.background {
                ZStack {
                    shape.fill(style.solidColor.color)
                    GrainLayer(amount: style.grain, dark: style.solidColor.luminance < 0.3).clipShape(shape)
                }
            }
        case .gradient:
            self.background {
                ZStack {
                    shape.fill(style.linearGradient)
                    GrainLayer(amount: style.grain).clipShape(shape)
                }
            }
        case .paper:
            self.background { PaperMaterial(color: style.solidColor, grain: style.grain).clipShape(shape) }
        case .metal:
            self.background { MetalMaterial(color: style.solidColor, grain: style.grain).clipShape(shape) }
        case .holo:
            self.background { HoloMaterial(grain: style.grain).clipShape(shape) }
        case .lcd:
            self.background { LCDMaterial(color: style.solidColor).clipShape(shape) }
        case .live:
            self.background {
                LiveMaterial(start: style.gradientStart, end: style.gradientEnd, spot: style.spotColor, grain: style.grain)
                    .clipShape(shape)
            }
        }
    }

    /// Native Liquid Glass on macOS 26+, a close vibrancy-based look before that.
    @ViewBuilder
    func liquidGlass(_ style: ResolvedStyle, shape: RoundedRectangle) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            self
                .background {
                    TintLayer(style: style).clipShape(shape)
                }
                .glassEffect(style.glassVariant == .clear ? Glass.clear : Glass.regular, in: shape)
        } else {
            self.legacyGlass(style, shape: shape)
        }
        #else
        self.legacyGlass(style, shape: shape)
        #endif
    }

    func legacyGlass(_ style: ResolvedStyle, shape: RoundedRectangle) -> some View {
        self.background {
            ZStack {
                VisualEffectBackground(material: style.glassVariant == .clear ? .underWindowBackground : .hudWindow)
                TintLayer(style: style)
                LinearGradient(
                    colors: [Color.white.opacity(0.20), Color.white.opacity(0.0)],
                    startPoint: .top,
                    endPoint: .center
                )
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.42), Color.white.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
            }
        }
    }

    @ViewBuilder
    func surfaceShadow(enabled: Bool) -> some View {
        if enabled {
            self.compositingGroup()
                .shadow(color: Color.black.opacity(0.22), radius: 12, x: 0, y: 5)
        } else {
            self
        }
    }

    /// Tiles on the shelf sit on the shelf's own glass. They only get their own
    /// material when the widget has its own material override.
    @ViewBuilder
    func tileSurface(_ style: ResolvedStyle, radius: CGFloat, ownMaterial: Bool, appearance: AppearanceMode) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if ownMaterial {
            self.clipShape(shape)
                .tactSurface(style, radius: radius, appearance: appearance, elevated: false)
        } else {
            self.background {
                shape.fill(Color.primary.opacity(0.07))
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            }
        }
    }
}
