import SwiftUI
import AppKit

/// The foldable sidebar with everything that affects all three segments.
struct SidebarView: View {
    @EnvironmentObject private var model: TactModel

    private var selection: Binding<EditorRoute?> {
        Binding<EditorRoute?>(
            get: {
                if case .general = model.route { return model.route }
                return nil
            },
            set: { newValue in
                if let newValue { model.route = newValue }
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            List(selection: selection) {
                Section("General") {
                    ForEach(GeneralPage.allCases) { page in
                        Label(page.title, systemImage: page.symbol)
                            .tag(EditorRoute.general(page))
                    }
                }
            }
            .listStyle(.sidebar)
            Divider()
            SceneFooter()
        }
    }
}

private struct SceneFooter: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: model.activeScene.symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Picker("Scene", selection: Binding(
                get: { model.config.activeSceneID },
                set: { model.activateScene($0) }
            )) {
                ForEach(model.config.scenes) { scene in
                    Text(scene.name).tag(scene.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            Button {
                model.isHidden.toggle()
                Haptics.play(model.config.general.hapticSurface)
            } label: {
                Image(systemName: model.isHidden ? "eye.slash" : "eye")
            }
            .buttonStyle(.borderless)
            .help(model.isHidden ? "Show Tact surfaces (⌃⌥⌘T)" : "Hide Tact surfaces (⌃⌥⌘T)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

/// The middle column: a segment editor or a general page.
struct DetailView: View {
    @EnvironmentObject private var model: TactModel

    var body: some View {
        switch model.route {
        case .segment(let surface):
            SegmentEditor(surface: surface)
        case .general(let page):
            GeneralPageView(page: page)
        }
    }
}
