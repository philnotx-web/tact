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
        case .ghost:
            self.background {
                ZStack {
                    shape.fill(Color.primary.opacity(0.045))
                    GrainLayer(amount: style.grain).clipShape(shape)
                }
            }
        case .noir, .prism:
            self.background { NoirMaterial(shape: shape, prism: style.material == .prism) }
        case .liquid:
            self.background { LiquidGlass(shape: shape) }
        case .nacre:
            self.background { NacreMaterial(color: style.solidColor, radius: shape.cornerSize.height) }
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

    /// App icons in the Dock's icon style: in color, grey, or tinted with the highlight.
    @ViewBuilder
    func iconTreatment(_ style: ResolvedStyle) -> some View {
        switch style.iconStyle {
        case .color:
            self
        case .mono:
            self.grayscale(1).contrast(1.06)
        case .tinted:
            self.grayscale(1).contrast(1.15).colorMultiply(style.accentTint).brightness(0.05)
        case .symbols, .round, .line, .backlit, .crafted, .papercut, .sculpted:
            // Drawn by `DockIcon` itself.
            self
        }
    }

    /// What an item of the Dock sits on: nothing (one sheet for all), its own key,
    /// or, floating, its own piece of the Dock's material.
    @ViewBuilder
    func itemBackdrop(_ style: ResolvedStyle, size: CGFloat, inset: CGFloat, appearance: AppearanceMode) -> some View {
        let radius = style.radius(size * 0.27)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        switch style.itemLayout {
        case .sheet, .shelf, .stage:
            self
        case .tiles:
            self.background {
                shape.fill(Color.primary.opacity(0.08))
                    .overlay(shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                    .padding(-inset)
            }
        case .floating:
            self.background {
                Color.clear
                    .tactSurface(style, radius: radius, appearance: appearance)
                    .padding(-inset)
            }
        }
    }

    /// On the glass shelf, an item's faint mirror image below it; on the
    /// polished floor of the stage a shorter one, as seen at a low angle.
    @ViewBuilder
    func shelfReflection(_ style: ResolvedStyle, size: CGFloat) -> some View {
        switch style.itemLayout {
        case .shelf:
            reflected(squash: 1, reach: 0.45, opacity: 0.28)
        case .stage:
            reflected(squash: 0.42, reach: 0.42, opacity: 0.34)
        default:
            self
        }
    }

    /// A mirror image hanging from the bottom edge: the lower `reach` of the
    /// item, flipped and squashed to `squash` of its height.
    private func reflected(squash: CGFloat, reach: CGFloat, opacity: Double) -> some View {
        self.background(alignment: .bottom) {
            self
                .mask {
                    LinearGradient(colors: [.clear, .black], startPoint: UnitPoint(x: 0.5, y: 1 - reach), endPoint: .bottom)
                }
                .scaleEffect(x: 1, y: -squash, anchor: .bottom)
                .opacity(opacity)
                .offset(y: 1)
                .allowsHitTesting(false)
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
                if style.isSculpted {
                    // Pressed into the surface: shade under the upper edge, light on the lower one.
                    shape.fill(Color.primary.opacity(0.05)
                        .shadow(.inner(color: .black.opacity(0.30), radius: 3, y: 1.5))
                        .shadow(.inner(color: .white.opacity(0.35), radius: 0.8, y: -0.8)))
                } else {
                    shape.fill(Color.primary.opacity(0.07))
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(style.isSculpted ? 0 : 0.10), lineWidth: 0.5)
            }
        }
    }
}
