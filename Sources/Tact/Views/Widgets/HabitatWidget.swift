import SwiftUI
import AppKit

// MARK: - Widget

struct HabitatWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var model: TactModel
    @StateObject private var sim = HabitatSim()
    @ObservedObject private var power = PowerState.shared

    static let pixel: CGFloat = 3

    private var kinds: [PetKind] {
        let list = (widget.options.pets ?? [PetKind.cat.rawValue, PetKind.claude.rawValue]).compactMap(PetKind.init)
        return list.isEmpty ? [.cat] : list
    }

    /// The pen in pixels for a size.
    static func pen(_ size: WidgetSize) -> (width: Int, height: Int) {
        size == .small ? (72, 72) : (120, 72)
    }

    var body: some View {
        switch form {
        case .desktop:
            let pen = Self.pen(widget.size)
            scene(width: pen.width, height: pen.height, pixel: Self.pixel)
                .padding(8)
        case .tile(let side):
            tile(side)
        case .card:
            scene(width: 120, height: 72, pixel: 2)
                .padding(16)
        }
    }

    private func scene(width: Int, height: Int, pixel: CGFloat) -> some View {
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
        .clipShape(RoundedRectangle(cornerRadius: pixel * 3, style: .continuous))
        .overlay {
            // Set into the widget like a little diorama.
            RoundedRectangle(cornerRadius: pixel * 3, style: .continuous)
                .fill(Color.clear.shadow(.inner(color: Color.black.opacity(0.45), radius: 3, x: 1, y: 2)))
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

    /// In the Dock: the first pet, looking at you, on a patch of meadow.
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
