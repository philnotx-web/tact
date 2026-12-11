import AppKit
import SwiftUI
import Combine

extension NSToolbarItem.Identifier {
    static let tactSegments = NSToolbarItem.Identifier("tact.segments")
}

/// The Tact window: a foldable "General" sidebar, the three segments
/// (Dock, Widgets, Menu bar) in the toolbar, a live preview in the middle
/// and the style inspector on the right. Built from native AppKit split view
/// items so sidebar and inspector behave exactly like in Apple's apps.
@MainActor
final class EditorWindowController: NSWindowController, NSToolbarDelegate {
    private let model: TactModel
    private let segmented: NSSegmentedControl
    private var cancellables = Set<AnyCancellable>()

    init(model: TactModel) {
        self.model = model
        segmented = NSSegmentedControl(labels: [], trackingMode: .selectOne, target: nil, action: nil)

        let content = NSHostingController(rootView: StudioView().withTactEnvironment())
        content.sizingOptions = []

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Tact"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.07, alpha: 1)
        window.isReleasedWhenClosed = false
        window.contentViewController = content
        window.minSize = NSSize(width: 980, height: 660)
        window.setContentSize(NSSize(width: 1180, height: 820))
        window.center()
        _ = window.setFrameAutosaveName("TactStudioWindow")

        super.init(window: window)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private static func host<V: View>(_ view: V) -> NSHostingController<V> {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = []
        return controller
    }

    @objc private func segmentChanged(_ sender: NSSegmentedControl) {
        let index = sender.selectedSegment
        guard Surface.allCases.indices.contains(index) else { return }
        model.route = .segment(Surface.allCases[index])
    }

    private func updateSegment(_ route: EditorRoute) {
        if case .segment(let surface) = route {
            segmented.selectedSegment = surface.index
        } else {
            segmented.selectedSegment = -1
        }
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .toggleSidebar,
            .sidebarTrackingSeparator,
            .flexibleSpace,
            .tactSegments,
            .flexibleSpace,
            .inspectorTrackingSeparator,
            .toggleInspector
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard itemIdentifier == .tactSegments else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.view = segmented
        item.label = "Segment"
        item.paletteLabel = "Segment"
        item.toolTip = "Choose which part of Tact to edit"
        return item
    }
}
