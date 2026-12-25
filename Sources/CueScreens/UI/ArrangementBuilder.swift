import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// A song section dragged within the arrangement builder.
    static let cueScreensSection = UTType(exportedAs: "com.churchfront.cuescreens.section", conformingTo: .data)
}

/// A section dragged from the available sections (`from` nil) or from the song order.
struct SectionDrag: Codable {
    var groupID: UUID
    var from: Int?
    func provider() -> NSItemProvider {
        let provider = NSItemProvider()
        let data = try? JSONEncoder().encode(self)
        provider.registerDataRepresentation(forTypeIdentifier: UTType.cueScreensSection.identifier, visibility: .ownProcess) { done in
            done(data, nil)
            return nil
        }
        return provider
    }
}

/// An inline song order: choose an arrangement, then edit its section chips above the slides.
struct ArrangementBuilder: View {
    @Binding var presentation: Presentation
    @State private var expanded = false
    @State private var renaming = false
    @State private var dropAt: Int?
    @FocusState private var nameFocused: Bool

    private var index: Int? { presentation.arrangements.firstIndex { $0.id == presentation.arrangementID } }
    private var ids: [UUID] { index.map { presentation.arrangements[$0].groupIDs } ?? presentation.groups.map(\.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    expanded.toggle()
                    if !expanded { renaming = false; nameFocused = false; dropAt = nil }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                        Caps("Arrangement")
                    }
                }
                .buttonStyle(.plain)
                .help(expanded ? "Collapse arrangement" : "Expand arrangement")
                .accessibilityLabel(expanded ? "Collapse arrangement" : "Expand arrangement")
                Picker("Arrangement", selection: Binding(get: { presentation.arrangementID }, set: { presentation.arrangementID = $0; renaming = false })) {
                    Text("As written").tag(UUID?.none)
                    ForEach(presentation.arrangements) { Text($0.name).tag(Optional($0.id)) }
                }
                .labelsHidden().frame(maxWidth: 180)
                if renaming, let ai = index {
                    TextField("Arrangement name", text: $presentation.arrangements[ai].name)
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 180)
                        .focused($nameFocused)
                        .onSubmit { renaming = false }
                }
                Menu {
                    Button("New arrangement") { make([]) }
                    if let ai = index {
                        Divider()
                        Button("Rename") { expanded = true; renaming = true; nameFocused = true }
                        Button("Duplicate") {
                            var a = presentation.arrangements[ai]
                            a.id = UUID(); a.name += " copy"
                            presentation.arrangements.append(a)
                            presentation.arrangementID = a.id
                        }
                        Button("Delete arrangement", role: .destructive) {
                            presentation.arrangements.remove(at: ai)
                            presentation.arrangementID = nil
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("New, rename, duplicate or delete an arrangement")
                Spacer(minLength: 0)
            }
            .font(Signal.sans(12))
            if expanded {
                HStack(spacing: 8) {
                    rowLabel("Sections")
                    palette
                }
                HStack(spacing: 8) {
                    rowLabel("Order")
                    timeline
                }
            }
        }
        .onChange(of: nameFocused) { _, focused in if !focused { renaming = false } }
    }

    private func make(_ ids: [UUID]) {
        presentation.makeArrangement(ids)
        expanded = true
        renaming = true
        nameFocused = true
    }

    private func rowLabel(_ title: String) -> some View {
        Text(title).font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
            .frame(width: 48, alignment: .leading)
    }

    private var palette: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(presentation.groups) { g in
                    SectionChip(group: g, slides: g.slides.count)
                        .accessibilityElement(children: .combine)
                        .onTapGesture { insert(SectionDrag(groupID: g.id, from: nil), at: ids.count) }
                        .onDrag { SectionDrag(groupID: g.id, from: nil).provider() } preview: { SectionChip(group: g, slides: g.slides.count) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { insert(SectionDrag(groupID: g.id, from: nil), at: ids.count) }
                        .help("Click to add to the order, or drag into place below")
                }
            }
            .padding(.vertical, 2)
        }
        .frame(height: 34)
        .accessibilityLabel("Available sections")
    }

    private var timeline: some View {
        GeometryReader { geometry in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(ids.enumerated()), id: \.offset) { i, id in
                        if let g = presentation.groups.first(where: { $0.id == id }) {
                            HStack(spacing: 0) {
                                insertMark(i)
                                SectionChip(group: g, slides: g.slides.count, removable: true) {
                                    presentation.removeArrangementSection(at: i)
                                }
                                .onDrag { SectionDrag(groupID: id, from: i).provider() } preview: { SectionChip(group: g, slides: g.slides.count) }
                                .contextMenu {
                                    Button("Repeat section") { insert(SectionDrag(groupID: id, from: nil), at: i + 1) }
                                    if i > 0 { Button("Move left") { insert(SectionDrag(groupID: id, from: i), at: i - 1) } }
                                    if i < ids.count - 1 { Button("Move right") { insert(SectionDrag(groupID: id, from: i), at: i + 2) } }
                                    Divider()
                                    Button("Remove", role: .destructive) { presentation.removeArrangementSection(at: i) }
                                }
                            }
                            .onDrop(of: [.cueScreensSection], isTargeted: dropTarget(i)) { drop($0, at: i) }
                        }
                    }
                    HStack(spacing: 0) {
                        insertMark(ids.count)
                        if ids.isEmpty {
                            Text("Drag sections here to build the arrangement")
                                .font(Signal.sans(11)).foregroundStyle(Signal.inkSubtle)
                        }
                        Spacer(minLength: 24)
                    }
                    .frame(minWidth: ids.isEmpty ? 240 : 36, maxWidth: .infinity, minHeight: 34)
                    .background(RoundedRectangle(cornerRadius: 6).strokeBorder(Brand.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .contentShape(Rectangle())
                    .onDrop(of: [.cueScreensSection], isTargeted: dropTarget(ids.count)) { drop($0, at: ids.count) }
                }
                .frame(minWidth: geometry.size.width, alignment: .leading)
                .padding(.vertical, 2)
            }
        }
        .frame(height: 38)
        .help("Drag sections to reorder. Right-click a section to repeat or remove it.")
    }

    private func insertMark(_ i: Int) -> some View {
        RoundedRectangle(cornerRadius: 1).fill(dropAt == i ? Signal.accent : .clear)
            .frame(width: 3, height: 26)
    }

    private func insert(_ item: SectionDrag, at: Int) {
        presentation.insertArrangementSection(item.groupID, from: item.from, at: at)
    }

    private func dropTarget(_ position: Int) -> Binding<Bool> {
        Binding(get: { dropAt == position }, set: { on in
            if on { dropAt = position } else if dropAt == position { dropAt = nil }
        })
    }

    private func drop(_ providers: [NSItemProvider], at position: Int) -> Bool {
        dropAt = nil
        guard providers.count == 1, let provider = providers.first else { return false }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.cueScreensSection.identifier) { data, _ in
            guard let data, let item = try? JSONDecoder().decode(SectionDrag.self, from: data) else { return }
            Task { @MainActor in
                insert(item, at: position)
            }
        }
        return true
    }
}

/// A section as a colored chip, with its slide count.
struct SectionChip: View {
    var group: SlideGroup
    var slides: Int
    var removable = false
    var onRemove: () -> Void = {}

    var body: some View {
        HStack(spacing: 5) {
            Text(group.name).font(Signal.sans(12, .bold)).lineLimit(1)
            Text("\(slides)").font(Signal.mono(10)).opacity(0.7)
            if removable {
                Button(action: onRemove) { Image(systemName: "xmark").font(.system(size: 8, weight: .bold)) }
                    .buttonStyle(.plain).help("Remove from this arrangement")
            }
        }
        .foregroundStyle(group.color.textOn)
        .padding(.horizontal, 9).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 6).fill(group.color.color))
        .contentShape(Rectangle())
    }
}
