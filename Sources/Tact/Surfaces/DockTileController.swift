import AppKit
import SwiftUI
import Combine

/// Draws the current cover (with progress) into Tact's own icon in the system Dock.
@MainActor
final class DockTileController {
    private let model: TactModel
    private var cancellables = Set<AnyCancellable>()
    private var timer: Timer?
    private var lastKey = ""
    private var updateScheduled = false

    init(model: TactModel) {
        self.model = model
        let player = NowPlayingService.shared
        player.$info
            .sink { [weak self] _ in self?.scheduleUpdate() }
            .store(in: &cancellables)
        player.$artwork
            .sink { [weak self] _ in self?.scheduleUpdate() }
            .store(in: &cancellables)
        model.$config
            .sink { [weak self] _ in self?.scheduleUpdate() }
            .store(in: &cancellables)
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard !PowerState.shared.reduced else { return }
                self?.update()
            }
        }
        scheduleUpdate()
    }

    private func scheduleUpdate() {
        guard !updateScheduled else { return }
        updateScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.updateScheduled = false
                self?.update()
            }
        }
    }

    private func update() {
        let player = NowPlayingService.shared
        // Only for the shelf next to the macOS Dock. With the Tact Dock the app keeps
        // its normal icon (also in the ⌘Tab switcher).
        guard model.config.dock.coverInDockIcon, model.config.dock.mode == .shelf,
              model.config.general.showsInDock,
              let info = player.info,
              let artwork = player.artwork else {
            if !lastKey.isEmpty {
                NSApp.dockTile.contentView = nil
                NSApp.dockTile.display()
                lastKey = ""
            }
            return
        }
        let progress = info.progress(at: Date())
        let key = "\(info.title)|\(info.isPlaying)|\(Int(progress * 48))|\(ObjectIdentifier(artwork).hashValue)"
        guard key != lastKey else { return }
        lastKey = key

        let renderer = ImageRenderer(content: DockTileArtwork(artwork: artwork, progress: progress, isPlaying: info.isPlaying))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return }
        let imageView = NSImageView(image: image)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        NSApp.dockTile.contentView = imageView
        NSApp.dockTile.display()
    }
}
