import SwiftUI

/// Full themes use the same object canvas and inspectors as slides. Their text
/// slot assignments are explicit so captions can remain static while lyrics change.
struct ThemeLayoutEditor: View {
    @Binding var theme: Theme
    @State private var selection: Set<UUID> = []
    @State private var snapping = true
    @State private var previewStart: Date?
    @State private var editingMedia = false

    private var plainTheme: Theme { var t = theme; t.layout = nil; return t }
    private var slide: Binding<Slide> {
        Binding(get: {
            var slide = Slide()
            slide.elements = theme.layout?.elements ?? []
            if let id = theme.layout?.textSlots.first, let index = slide.elements.firstIndex(where: { $0.id == id }) {
                slide.elements[index].box = theme.textBox
                slide.elements[index].style = theme.text
            }
            return slide
        }, set: { value in
            theme.layout?.elements = value.elements
            theme.layout?.textSlots.removeAll { id in !value.elements.contains { $0.id == id } }
            if let id = theme.layout?.textSlots.first, let primary = value.elements.first(where: { $0.id == id }) {
                theme.textBox = primary.box; theme.text = primary.style ?? theme.text
            }
        })
    }
    private var selectedIndex: Int? { slide.wrappedValue.elements.firstIndex { selection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                TextField("Theme name", text: $theme.name).font(.title2)
                Button("Preview") { previewStart = Date() }
            }
            CanvasToolbar(slide: slide, selection: $selection, snapping: $snapping, canUndo: false, canRedo: false,
                          undo: {}, redo: {}, previewBuild: { previewStart = Date() })
            HStack(alignment: .top) {
                LayersPanel(slide: slide, selection: $selection).frame(width: 180)
                SlideCanvasEditor(slide: slide, theme: plainTheme, selection: $selection, previewStart: previewStart, snapping: snapping)
                    .aspectRatio(16 / 9, contentMode: .fit)
            }
            .frame(minHeight: 220, maxHeight: .infinity)
            ScrollView {
                if let i = selectedIndex {
                    if slide.wrappedValue.elements[i].kind == .text {
                        slotAssignment(slide.wrappedValue.elements[i].id)
                    }
                    ObjectInspector(element: slide.elements[i], theme: plainTheme,
                                    onDelete: { var value = slide.wrappedValue; value.elements.remove(at: i); slide.wrappedValue = value; selection = [] },
                                    onEditMedia: { editingMedia = true }, previewBuild: { previewStart = Date() })
                } else {
                    Text("Choose an object to edit its text, artwork, media or effects.").foregroundStyle(.secondary)
                    DefaultSongThemeControl()
                }
            }
            .frame(height: 240)
        }
        .padding(16)
        .screensSheet(isPresented: $editingMedia) {
            if let i = selectedIndex, let media = slide.wrappedValue.elements[i].media {
                MediaEditorSheet(media: Binding(get: { slide.wrappedValue.elements[i].media ?? media }, set: { slide.wrappedValue.elements[i].media = $0 }))
            } else { Text("Use the object’s Fill with control to choose its media.").padding() }
        }
    }

    private func slotAssignment(_ id: UUID) -> some View {
        Picker("Text source", selection: Binding(get: { theme.layout?.textSlots.firstIndex(of: id) ?? -1 }, set: { slot in
            guard var layout = theme.layout else { return }
            layout.textSlots.removeAll { $0 == id }
            if slot >= 0 { layout.textSlots.insert(id, at: min(slot, layout.textSlots.count)) }
            theme.layout = layout
            if let first = layout.textSlots.first, let primary = layout.elements.first(where: { $0.id == first }) {
                theme.textBox = primary.box; theme.text = primary.style ?? theme.text
            }
        })) {
            Text("Static theme text").tag(-1)
            ForEach(0..<max(1, theme.layout?.elements.filter { $0.kind == .text }.count ?? 1), id: \.self) { index in
                Text("Presentation text box \(index + 1)").tag(index)
            }
        }
        .padding(.horizontal, 14)
    }
}

#if DEBUG
#Preview("Theme layout editor") {
    @Previewable @State var theme: Theme = {
        var theme = Theme(name: "Sample theme")
        let title = SlideElement(text: "Welcome\nThere is a place for you here")
        theme.layout = ThemeLayout(elements: [title], textSlots: [title.id])
        return theme
    }()

    ScreensPreview { ThemeLayoutEditor(theme: $theme) }
        .frame(width: 1160, height: 820)
}
#endif
