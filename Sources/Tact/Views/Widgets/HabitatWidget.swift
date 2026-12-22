import SwiftUI
import AppKit

// MARK: - Widget

/// The pets' pen: a small 3D world (`PenView`), or drawn in pixels like an old game.
struct HabitatWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var model: TactModel
    @StateObject private var sim = HabitatSim()
    @Environment(\.tactStyle) private var style
    @Environment(\.surfaceVisible) private var visible

    static let pixel: CGFloat = 3

    private var kinds: [PetKind] {
        let list = (widget.options.pets ?? [PetKind.cat.rawValue, PetKind.claude.rawValue]).compactMap(PetKind.init)
        return list.isEmpty ? [.cat] : list
    }

    /// The pen in pixels for a size: at 3 points a pixel it fills a standard widget.
    static func pen(_ size: WidgetSize) -> (width: Int, height: Int) {
        size == .small ? (54, 54) : (114, 54)
    }

    private var isPixel: Bool { widget.options.petLook == "pixel" }

    var body: some View {
        if isPixel { pixels } else { model3D }
    }

    @ViewBuilder
    private var model3D: some View {
        let coat = model.config.gadgets.catCoat
        switch form {
        case .desktop:
            PenView(kinds: kinds, coat: coat, size: widget.desktopSize, margin: Layout.panelMargin)
                .id(widget.size)
        case .tile(let side):
            PetPortrait(kind: kinds[0], coat: coat, side: side)
        case .card:
            PenView(kinds: kinds, coat: coat, size: CGSize(width: Layout.cardWidth - 16, height: 150), margin: 8)
                .padding(8)
        }
    }

    @ViewBuilder
    private var pixels: some View {
        switch form {
        case .desktop:
            let pen = Self.pen(widget.size)
            // Edge to edge, like a photo widget.
            scene(width: pen.width, height: pen.height, pixel: Self.pixel, radius: style.radius(22) - 1)
        case .tile(let side):
            tile(side)
        case .card:
            scene(width: 114, height: 54, pixel: 2.4, radius: 12)
                .padding(14)
        }
    }

    private func scene(width: Int, height: Int, pixel: CGFloat, radius: CGFloat) -> some View {
        let night: Bool = {
            let hour = Calendar.current.component(.hour, from: Date())
            return hour >= 22 || hour < 6
        }()
        return ZStack {
            if let frame = sim.frame {
                Image(decorative: frame, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .colorMultiply(night ? Color(red: 0.5, green: 0.56, blue: 0.82) : .white)
            }
        }
        .frame(width: CGFloat(width) * pixel, height: CGFloat(height) * pixel)
        .clipShape(RoundedRectangle(cornerRadius: max(4, radius), style: .continuous))
        .overlay {
            // A fine light edge, like glass over a photo.
            RoundedRectangle(cornerRadius: max(4, radius), style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.45), Color.white.opacity(0.08), Color.white.opacity(0.25)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let location): sim.pointer = CGPoint(x: location.x / pixel, y: location.y / pixel)
            case .ended: sim.pointer = nil
            }
        }
        .onTapGesture { location in
            sim.tap(at: CGPoint(x: location.x / pixel, y: location.y / pixel))
        }
        .onAppear {
            sim.configure(kinds: kinds, width: width, height: height, coat: model.config.gadgets.catCoat)
            sim.start()
        }
        .onDisappear { sim.stop() }
        // Nobody sees the pen while windows cover it: the pets rest.
        .onChange(of: visible) { shown in if shown { sim.start() } else { sim.stop() } }
        .onChange(of: kinds) { _ in
            sim.configure(kinds: kinds, width: width, height: height, coat: model.config.gadgets.catCoat)
        }
        .onChange(of: widget.size) { _ in
            let pen = Self.pen(widget.size)
            sim.configure(kinds: kinds, width: pen.width, height: pen.height, coat: model.config.gadgets.catCoat)
        }
        .onChange(of: model.config.gadgets.catCoat) { coat in
            sim.configure(kinds: kinds, width: width, height: height, coat: coat)
        }
    }

    /// In the Dock, in pixels: the first pet, looking at you, on a patch of meadow.
    private func tile(_ side: CGFloat) -> some View {
        ZStack {
            RadialGradient(colors: [Color(red: 0.47, green: 0.7, blue: 0.35), Color(red: 0.36, green: 0.57, blue: 0.26)],
                           center: .center, startRadius: 0, endRadius: side * 0.7)
            if let image = PixelArt.pet(kinds[0], .front, coat: model.config.gadgets.catCoat, blink: false, flipped: false) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: side * 0.72, height: side * 0.72)
            }
        }
        .frame(width: side, height: side)
    }
}
