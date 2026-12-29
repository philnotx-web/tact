import SwiftUI
import AppKit

struct NoteWidget: View {
    let widget: WidgetInstance
    let form: WidgetForm

    @EnvironmentObject private var model: TactModel
    @Environment(\.tactStyle) private var style

    private var text: Binding<String> {
        Binding(
            get: { model.widget(id: widget.id)?.options.noteText ?? "" },
            set: { value in model.updateWidget(widget.id) { $0.options.noteText = value } }
        )
    }

    var body: some View {
        switch form {
        case .desktop, .card:
            editor
        case .tile(let side):
            tile(side)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetCaption(symbol: "note.text", text: "Note")
            ZStack(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text("Write something…")
                        .font(style.font(13))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 1)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: text)
                    .font(style.font(13))
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.never)
                    .background(Color.clear)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(height: form == .card ? 200 : nil)
    }

    private func tile(_ side: CGFloat) -> some View {
        let note = model.widget(id: widget.id)?.options.noteText ?? ""
        return HStack(spacing: side * 0.12) {
            Image(systemName: "note.text")
                .font(.system(size: side * 0.32, weight: .regular))
                .foregroundStyle(.secondary)
            if widget.size == .medium {
                Text(note.isEmpty ? "Empty note" : note)
                    .font(style.font(max(9, side * 0.17)))
                    .foregroundStyle(note.isEmpty ? HierarchicalShapeStyle.tertiary : HierarchicalShapeStyle.primary)
                    .lineLimit(3)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, side * 0.16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
