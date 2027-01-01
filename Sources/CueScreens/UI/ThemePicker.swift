import SwiftUI

/// Shared by the song grid and both editor modes. Browsing never changes the presentation.
struct ThemePicker: View {
    @Binding var presentation: Presentation
    var beforeApply: () -> Void = {}
    @State private var open = false
    var store = Store.shared

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "textformat")
                Text("Theme: \(store.baseTheme(for: presentation).name)").lineLimit(1)
                if presentation.themeID == nil { Text("Default").foregroundStyle(Signal.inkSubtle) }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(Signal.sans(12, .medium))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: Signal.rSM).fill(Signal.surfaceRaised))
        }
        .buttonStyle(.plain)
        .help("Choose, preview, create or edit a theme")
        .accessibilityLabel("Theme: \(store.baseTheme(for: presentation).name)")
        .screensPopover(isPresented: $open) {
            ThemeChooser(presentation: $presentation, beforeApply: beforeApply, close: { open = false })
        }
    }
}

struct ThemeChooser: View {
    @Binding var presentation: Presentation
    var beforeApply: () -> Void = {}
    var close: () -> Void
    @State private var selected: UUID?
    @State private var formatting: ThemeFormatting = .keep
    @State private var editing: ThemeEditTarget?
    var store = Store.shared
    var ui = UIState.shared

    private struct ThemeEditTarget: Identifiable { var id: UUID }

    private var theme: Theme {
        store.theme(selected) ?? store.typeTheme(presentation.kind) ?? store.defaultTheme
    }
    private var canEdit: Bool { ui.gate(.editSlides) == .open && !Store.readOnly }
    private var canEditLibrary: Bool { ui.gate(.editLibrary) == .open && !Store.readOnly }
    private var preview: Presentation {
        var p = presentation
        p.applyTheme(selected, formatting: formatting, fullLayout: theme.layout != nil)
        return p
    }
    private var previewSlide: Slide {
        let slides = preview.groups.flatMap(\.slides)
        return slides.first { $0.id == ui.selectedSlideID && $0.elements.contains { $0.kind == .text } }
            ?? slides.first { $0.elements.contains { $0.kind == .text } }
            ?? .text("Your lyrics appear here")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Choose a theme").font(Signal.sans(17, .semibold))
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
            }
            HStack(alignment: .top, spacing: 16) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        choice(nil, name: "Default \(presentation.kind.title) Theme", detail: store.typeTheme(presentation.kind)?.name ?? store.defaultTheme.name)
                        ForEach(store.show.themes) { t in
                            choice(t.id, name: t.name, detail: "\(t.text.font) · \(Int(t.text.size)) pt")
                        }
                    }
                }
                .frame(width: 190, height: 245)
                VStack(alignment: .leading, spacing: 8) {
                    CanvasFit(transparent: true) {
                        SlideCanvas(slide: previewSlide, theme: store.withBuild(theme, of: preview))
                    }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(width: 320)
                    Text("\(theme.name) · Preview with your lyrics").font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
                    HStack {
                        Button("Create Theme…", action: createTheme).disabled(!canEditLibrary)
                        Button("Edit Theme…") {
                            editing = ThemeEditTarget(id: theme.id)
                        }.disabled(!canEditLibrary)
                    }
                    ThemeImportButton { themes in selected = themes.first?.id }
                        .disabled(!canEditLibrary)
                    Text("Editing a theme updates every presentation using it.")
                        .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
                }
            }
            Divider()
            Picker("Formatting", selection: $formatting) {
                ForEach(ThemeFormatting.allCases, id: \.self) { option in
                    Text(option == .replace && presentation.kind != .song ? "Apply theme to all text" : option.rawValue).tag(option)
                }
            }.pickerStyle(.radioGroup)
            Text(formatting == .keep
                 ? "Custom fonts, word formatting and text positions stay as they are. Text already following the theme updates."
                 : "Resets text styles, word formatting and text box fills on every slide. Single text boxes use the theme’s position; slides with multiple text boxes keep their layout.")
                .font(Signal.bodySm).foregroundStyle(Signal.inkMuted).fixedSize(horizontal: false, vertical: true)
            if presentation.customLyricBoxCount > 0 {
                Text(presentation.customLyricBoxCount == 1 ? "1 text box has custom formatting." : "\(presentation.customLyricBoxCount) text boxes have custom formatting.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
            }
            if presentation.kind == .song {
                Divider()
                DefaultSongThemeControl()
            }
            HStack {
                Text("Applies to every section, including unused arrangements.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
                Spacer()
                Button("Apply Theme") {
                    guard canEdit, selected == nil || store.theme(selected) != nil else { return }
                    beforeApply()
                    var p = presentation
                    p.applyTheme(selected, formatting: formatting, fullLayout: theme.layout != nil)
                    store.performOperatorEdit { presentation = p }
                    close()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canEdit || (selected != nil && store.theme(selected) == nil))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18).frame(width: 560)
        .background(Signal.bg).foregroundStyle(Signal.ink)
        .onAppear { selected = presentation.themeID }
        .screensSheet(item: $editing) { target in
            ThemeEditorSheet(themeID: target.id, close: { editing = nil })
        }
    }

    private func choice(_ id: UUID?, name: String, detail: String) -> some View {
        Button { selected = id } label: {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: selected == id ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected == id ? Signal.accent : Signal.inkSubtle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(Signal.sans(12, .semibold))
                    Text(detail).font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
                }
                Spacer(minLength: 0)
            }
            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Signal.rSM).fill(selected == id ? Signal.accentSoft : Signal.surfaceRaised))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected == id ? .isSelected : [])
    }

    private func createTheme() {
        guard canEditLibrary else { return }
        var t = theme
        t.id = UUID()
        let base = "\(theme.name) copy"
        t.name = base
        var suffix = 2
        while store.show.themes.contains(where: { $0.name == t.name }) {
            t.name = "\(base) \(suffix)"; suffix += 1
        }
        store.performOperatorEdit { store.editShow { $0.themes.append(t) } }
        selected = t.id
        editing = ThemeEditTarget(id: t.id)
    }
}

/// The same editor surface is used by the picker presentation and layout previews.
struct ThemeEditorSheet: View {
    let themeID: UUID
    var close: () -> Void
    private let store = Store.shared
    private var canEditLibrary: Bool { UIState.shared.gate(.editLibrary) == .open && !Store.readOnly }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Theme changes are saved automatically and update presentations using this theme.")
                    .font(Signal.bodySm).foregroundStyle(Signal.inkMuted)
                Spacer()
                Button("Done") { close() }.keyboardShortcut(.defaultAction)
            }.padding(14)
            Divider()
            if let i = store.show.themes.firstIndex(where: { $0.id == themeID }) {
                ScreensPane {
                    ThemeEditor(theme: store.showBinding.themes[i])
                        .disabled(!canEditLibrary)
                }
            } else {
                Text("This theme has been deleted.").padding()
            }
        }
        .frame(width: 1000, height: 700)
        .screensWindowRoot()
    }
}

/// A library default changes only songs which follow it; individual song choices stay intact.
struct DefaultSongThemeControl: View {
    var store = Store.shared
    var ui = UIState.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Picker("Default Song Theme", selection: Binding(
                get: { store.typeTheme(.song)?.id ?? store.defaultTheme.id },
                set: { id in
                    guard ui.gate(.editLibrary) == .open, !Store.readOnly else { return }
                    store.performOperatorEdit { store.setTypeTheme(.song, id) }
                })) {
                    ForEach(store.show.themes) { Text($0.name).tag($0.id) }
                }
                .disabled(ui.gate(.editLibrary) != .open || Store.readOnly)
            Text("Library-wide: updates songs using Default. Keeps their custom formatting.")
                .font(Signal.bodySm).foregroundStyle(Signal.inkSubtle)
        }
    }
}

#if DEBUG
#Preview("Theme picker") {
    ScreensPreview {
        ThemePicker(presentation: Store.shared.binding(PreviewLibrary.songID))
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .frame(width: 1280, height: 900)
}

#Preview("Theme chooser") {
    ScreensPreview {
        ThemeChooser(presentation: Store.shared.binding(PreviewLibrary.songID), close: {})
    }
}
#endif
