import SwiftUI
import UniformTypeIdentifiers

struct BibleWorkspace: View {
    @State private var reference = ""
    @State private var verseNumbers = false
    @State private var maxChars = 220.0
    @FocusState private var focused: Bool
    var store = Store.shared

    @State private var translations = [Bible.kjv]
    @AppStorage("BibleSheet.translation") private var selected = "KJV"
    @State private var book = ""
    @State private var chapter = 1
    private var canEdit: Bool { UIState.shared.gate(.editLibrary) == .open }
    private var canShow: Bool { UIState.shared.gate(.fireSlides) == .open }
    @State private var browsing = false
    @State private var importing = false
    @State private var importError: String?

    private var bible: Bible {
        translations.first { $0.abbreviation == selected } ?? .kjv
    }

    @State private var template = ScriptureTemplate.presets[0]
    @State private var draft: ScriptureTemplate?
    @State private var previewIndex = 0
    @State private var deck: Presentation?
    @State private var problem: String?
    @State private var liveID: UUID?
    @AppStorage("BibleWorkspace.template") private var preferred = ""
    private var templates: [ScriptureTemplate] { ScriptureTemplate.presets + store.show.scriptureTemplates }
    private var active: ScriptureTemplate { draft ?? template }
    private var slides: [PlaySlide] { deck?.ordered() ?? [] }
    private var mayDesign: Bool { UIState.shared.gate(.editSlides) == .open && canEdit }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Label("Bible", systemImage: "book.closed").font(Signal.heading)
                Picker("Translation", selection: $selected) {
                    ForEach(translations, id: \.abbreviation) { item in
                        Text("\(item.translation) (\(item.abbreviation))").tag(item.abbreviation)
                    }
                }.labelsHidden().frame(maxWidth: 360)
                if canEdit {
                    Button("Download…") { browsing = true }.help("Download a Bible translation for offline use")
                    Button("Import Bible…") { importing = true }.help("Import a Bible translation from JSON")
                }
                Spacer()
                Button("Back to service") { UIState.shared.showBible = false }
                    .help("Leave Bible without clearing live scripture")
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14).background(Signal.chrome)
            Hairline()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                        LabelText("Passage", size: 11)
                        TextField("John 3:16, Psalm 23, 1 Cor 13:4-7; Matthew 11:28-30", text: $reference)
                            .textFieldStyle(.roundedBorder).font(Signal.sans(16)).focused($focused)
                            .onSubmit { focused = false }
                        VStack(alignment: .leading) {
                            Menu(book.isEmpty ? "Book" : book) {
                                ForEach(bible.books.indices, id: \.self) { i in
                                    Button(bible.books[i].name) {
                                        book = bible.books[i].name
                                        chapter = 1
                                        reference = book + " 1:1"
                                    }
                                }
                            }.frame(maxWidth: .infinity).help("Choose a book of the Bible")
                            if let item = bible.books.first(where: { $0.name == book }),
                               item.chapters.indices.contains(chapter - 1) {
                                Menu("Chapter \(chapter)") {
                                    ForEach(item.chapters.indices, id: \.self) { c in
                                        Button(String(c + 1)) {
                                            chapter = c + 1
                                            reference = "\(book) \(chapter):1-\(item.chapters[c].count)"
                                        }
                                    }
                                }.frame(maxWidth: .infinity).help("Preview a chapter of \(book)")
                                Menu("Verse") {
                                    ForEach(item.chapters[chapter - 1].indices, id: \.self) { v in
                                        Button(String(v + 1)) { reference = "\(book) \(chapter):\(v + 1)" }
                                            .disabled(item.chapters[chapter - 1][v] == nil)
                                    }
                                }.frame(maxWidth: .infinity).help("Choose a verse in \(book) \(chapter)")
                }
            }
                        Toggle("Verse numbers", isOn: $verseNumbers).toggleStyle(.checkbox)
                        HStack {
                            Text("Characters per slide")
                            Spacer()
                            Text(String(Int(maxChars))).monospacedDigit()
                        }
                        Slider(value: $maxChars, in: 100...420, step: 20)
                            .help("Set the approximate amount of text per slide")
                        Divider()
                    gallery
                    Spacer(minLength: 0)
                }
                .padding(14).frame(width: 274).background(Signal.surface)
                Hairline(vertical: true)
                VStack(spacing: 0) {
                    monitor
                    Hairline()
                    strip
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if draft != nil {
                    Hairline(vertical: true)
                    BibleTemplateInspector(template: Binding(get: { draft ?? template }, set: { draft = $0 }),
                                           cancel: { draft = nil }, save: saveTemplate)
                        .frame(width: 318).background(Signal.surface)
                }
            }
            Hairline()
            actions.padding(12).background(Signal.chrome)
        }
        .onAppear {
            focused = true
            template = templates.first { $0.name == preferred } ?? template
            refresh()
            do {
                translations = [Bible.kjv] + (try BibleImport.installed(in: store.root))
                selected = bible.abbreviation
            }
            catch { importError = error.localizedDescription }
        }
        .onChange(of: selected) { book = ""; chapter = 1 }
        .screensSheet(isPresented: $browsing) {
            BibleDownloadSheet(root: store.root, installed: translations.map { $0.abbreviation.lowercased() }) { item in
                translations.append(item)
                selected = item.abbreviation
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let imported = try BibleImport.install(Data(contentsOf: url), in: store.root)
                translations.append(imported)
                selected = imported.abbreviation
            } catch { importError = error.localizedDescription }
        }
        .alert("Bible import failed", isPresented: Binding(
            get: { importError != nil }, set: { if !$0 { importError = nil } }
        )) {
            Button("OK") { importError = nil }
        } message: { Text(importError ?? "") }
        .onChange(of: reference) { refresh() }
        .onChange(of: selected) { refresh() }
        .onChange(of: maxChars) { refresh() }
        .onChange(of: verseNumbers) { refresh() }
        .onChange(of: active) { refresh(reset: false) }
    }

    private func refresh(reset: Bool = true) {
        liveID = nil
        if reset { previewIndex = 0 }
        do {
            let passages = try bible.passages(reference)
            deck = bible.presentation(passages, maxChars: Int(maxChars), verseNumbers: verseNumbers, template: active)
            problem = nil
        } catch {
            deck = nil
            problem = reference.isEmpty ? nil : error.localizedDescription
        }
    }

    private var gallery: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                LabelText("Templates", size: 11)
                Spacer()
                if mayDesign {
                    Button("New…") {
                        var copy = template
                        copy.id = UUID()
                        copy.name = "New template"
                        draft = copy
                    }.help("Create a template from the current layout").disabled(draft != nil)
                }
            }
            Picker("Template", selection: Binding(get: { template.id }, set: { id in
                if let item = templates.first(where: { $0.id == id }) {
                    template = item
                    preferred = item.name
                }
            })) {
                ForEach(templates) { item in Text(item.name).tag(item.id) }
            }.labelsHidden().disabled(draft != nil)
            ForEach(templates.prefix(3)) { item in
                Button {
                    template = item
                    preferred = item.name
                } label: {
                    HStack(spacing: 8) {
                        if let slide = slides.first?.slide, let body = slide.elements.first, let label = slide.elements.last {
                            let sample = Slide(elements: [
                                SlideElement(text: body.text, box: item.theme.textBox, style: item.theme.text),
                                SlideElement(text: label.text, box: item.citationBox, style: item.citation)
                            ])
                            thumbnail(sample, item.theme).frame(width: 92, height: 52)
                        } else {
                            thumbnail(item.slide(text: "Verse text", label: "Reference", translation: selected), item.theme).frame(width: 92, height: 52)
                        }
                        HStack {
                            Text(item.name).lineLimit(1)
                            Spacer()
                            if item.id == template.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(Signal.accent) }
                        }
                    }
                    .padding(8)
                    .background(template.id == item.id ? Signal.accentSoft : Signal.surfaceRaised, in: RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain).help("Preview " + item.name).disabled(draft != nil)
            }
            if mayDesign {
                Button("Edit template…") {
                    var copy = template
                    if !store.show.scriptureTemplates.contains(where: { $0.id == template.id }) {
                        copy.id = UUID()
                        copy.name += " copy"
                    }
                    draft = copy
                }.disabled(draft != nil).help("Edit a saved template or customize a copy of a preset")
            }
        }
    }

    private func thumbnail(_ slide: Slide, _ theme: Theme) -> some View {
        CanvasFit(transparent: theme.background.a == 0) {
            SlideCanvas(slide: slide, theme: theme, showsSlideMedia: true)
        }.aspectRatio(16.0 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private var monitor: some View {
        VStack(spacing: 10) {
            HStack {
                LabelText(draft == nil ? "Preview" : "Editing template", size: 11)
                Spacer()
                Text(active.name).foregroundStyle(Signal.inkMuted)
            }
            if let deck, let slide = slides.first(where: { $0.index == previewIndex }) {
                thumbnail(slide.slide, store.theme(for: deck))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack {
                    Text(slide.slide.label + " · " + selected).font(Signal.heading)
                    Spacer()
                    Text("\(previewIndex + 1) of \(slides.count)").monospacedDigit()
                }
            } else if let draft {
                thumbnail(draft.slide(text: "Verse text", label: "Reference", translation: selected), draft.theme)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "book").font(.system(size: 34)).foregroundStyle(Signal.accent)
                    Text(problem ?? "Find a passage").font(Signal.heading)
                    Text("Type a reference such as John 3:16 or choose a book and chapter.")
                        .foregroundStyle(Signal.inkMuted)
                }.multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(18).frame(maxHeight: .infinity)
    }

    private var strip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(draft == nil ? "Click a slide to show it live" : "Slide previews").foregroundStyle(Signal.inkMuted)
            if slides.isEmpty {
                Color.clear.frame(height: 150)
            } else {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(slides, id: \.index) { item in
                        let isLive = liveID != nil && Live.shared.slide?.presentationID == liveID && Live.shared.slide?.index == item.index
                        Button { send(item.index) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                thumbnail(item.slide, active.theme).frame(width: 192, height: 108)
                                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(isLive ? Signal.program : (item.index == previewIndex ? Signal.accent : Signal.line), lineWidth: 2))
                                Text("\(item.index + 1)   \(item.slide.label)").font(Signal.bodySm)
                            }.padding(3)
                        }.buttonStyle(.plain).disabled(!canShow || draft != nil)
                            .help("Show \(item.slide.label) (\(selected)) live")
                            .accessibilityLabel("Show \(item.slide.label) live")
                    }
                }
            }.frame(height: 150)
            }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Signal.surfaceSunken)
    }

    private var actions: some View {
        HStack {
            if let cue = Live.shared.slide, let live = store.liveScripture, live.id == cue.presentationID {
                Text("Live · \(live.name) · \(cue.index + 1)/\(live.ordered().count)").lineLimit(1).foregroundStyle(Signal.program)
                Button("Clear scripture") { Live.shared.perform(.clear(.slide)) }.disabled(!canShow).help("Clear live scripture")
            }
            Spacer()
            if canEdit && draft == nil {
                Button("Make slides") { make(addToService: false) }.disabled(deck == nil).help("Save to the library")
                Button("Add to service") { make(addToService: true) }.disabled(deck == nil).help("Save and insert into the service")
            }
            Button("Show preview live") { send(previewIndex) }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!canShow || deck == nil || draft != nil)
                .help("Send the preview to the live slide layer (Command Return)")
        }
    }

    private func send(_ index: Int) {
        guard canShow, draft == nil, let deck else { return }
        previewIndex = index
        liveID = deck.id
        Live.shared.showScripture(deck, index: index)
    }

    private func saveTemplate() {
        guard mayDesign, var item = draft else { return }
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        item.theme.name = item.name
        store.editShow { show in
            if let i = show.scriptureTemplates.firstIndex(where: { $0.id == item.id }) {
                show.scriptureTemplates[i] = item
            } else { show.scriptureTemplates.append(item) }
        }
        template = item
        preferred = item.name
        draft = nil
    }

    private func make(addToService: Bool) {
        guard canEdit, let deck else { return }
        UIState.shared.presentationID = BibleTools.save(deck, addToService: addToService).id
        UIState.shared.showBible = false
    }
}

/// Scripture for the assistant, text commands and the sheet.
@MainActor
enum BibleTools {
    typealias Outcome = AssistantTools.Outcome

    /// Saves a scripture presentation, reusing one with the same name.
    static func save(_ p: Presentation, addToService: Bool) -> Presentation {
        let store = Store.shared
        var p = p
        if let existing = store.presentations.first(where: { $0.name == p.name }) { p.id = existing.id }
        store.update(p)
        if addToService, let pl = store.currentPlaylist,
           !pl.items.contains(where: { if case .presentation(let id) = $0.kind { return id == p.id } else { return false } }) {
            store.editShow { s in
                if let i = s.playlists.firstIndex(where: { $0.id == pl.id }) { s.playlists[i].items.append(PlaylistItem(kind: .presentation(p.id))) }
            }
        }
        return p
    }

    nonisolated(unsafe) static let definitions: [[String: Any]] = [[
        "name": "bible", "eager_input_streaming": true,
        "description": """
            The King James Version is built in (public domain in most countries). lookup returns the verses for a reference \
            ("John 3:16", "Psalm 23", "1 Cor 13:4-7; Matthew 11:28-30"). slides makes a scripture presentation \
            (a slide per screenful, the reference on each), optionally added to the upcoming service or shown now. \
            For other translations the church provides the text.
            """,
        "input_schema": ["type": "object", "properties": [
            "action": ["type": "string", "enum": ["lookup", "slides"]],
            "reference": ["type": "string"],
            "name": ["type": "string", "description": "Presentation name; defaults to the reference"],
            "verse_numbers": ["type": "boolean"],
            "max_chars": ["type": "integer", "description": "About how many characters a slide holds; 220 by default"],
            "add_to_service": ["type": "boolean"],
            "show": ["type": "boolean"],
        ], "required": ["action", "reference"]],
    ]]

    static func run(_ input: [String: Any]) throws -> Outcome {
        let ref = input["reference"] as? String ?? ""
        let passages = try Bible.kjv.passages(ref)
        if input["action"] as? String == "slides" {
            let p = Bible.kjv.presentation(passages, name: input["name"] as? String, maxChars: input["max_chars"] as? Int ?? 220,
                                           verseNumbers: input["verse_numbers"] as? Bool ?? false)
            let saved = save(p, addToService: input["add_to_service"] as? Bool ?? false)
            if input["show"] as? Bool ?? false { Live.shared.perform(.triggerSlide(presentation: saved.id, index: 0), source: "assistant") }
            let n = saved.groups.reduce(0) { $0 + $1.slides.count }
            return Outcome(text: "Made \(saved.name), \(n) slides.", summary: "Scripture: \(passages.map(\.reference).joined(separator: "; "))")
        }
        let text = passages.map { p in p.reference + " (KJV)\n" + p.verses.map { "\($0.verse) \($0.text)" }.joined(separator: " ") }
        return Outcome(text: text.joined(separator: "\n\n"))
    }
}
